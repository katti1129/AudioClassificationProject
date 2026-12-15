using System;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using MQTTnet;
using MQTTnet.Client;
using Newtonsoft.Json.Linq;
using UnityEngine;

namespace AmbulanceAR
{
    // Separate MQTT session: never changes acoustic packets or the existing receiver.
    public sealed class JetsonControlClient : MonoBehaviour
    {
        public AmbulanceMqttSubscriber subscriber;
        public bool simulation;
        public float statusTimeout = 3;
        public string State { get; private set; } = "offline";
        public string Detail { get; private set; } = "Waiting for Jetson controller";
        public string SessionId { get; private set; } = "";
        public bool ProcessRunning { get; private set; }
        public bool Connected => connected;
        public bool Available => simulation || (connected && ReceiveClock.Now - receivedAt < statusTimeout);
        public bool CanStart => Available && pendingId == null && !ProcessRunning && (State == "idle" || State == "error");
        public bool CanStop => Available && pendingId == null && ProcessRunning && State != "stopping";
        public bool Pending => pendingId != null;
        public event Action<bool> SimulationChanged;
        public string DisplayState => !Available ? "OFFLINE" : Pending ? "REQUEST SENT" : State.ToUpperInvariant();
        readonly object gate = new object();
        volatile bool connected;
        volatile string connectionDetail = "Not connected";
        public string ConnectionDetail => connectionDetail;
        string incoming;
        double incomingAt, receivedAt = double.NegativeInfinity, pendingAt;
        int incomingEpoch, epoch, seenEpoch;
        string pendingId;
        CancellationTokenSource cancellation;
        Task loop;
        IMqttClient client;
        string commandTopic;
        string sendError;

        public void Begin()
        {
            if (simulation) { State = "idle"; Detail = "EDITOR DEMO - no commands sent"; SessionId = "editor"; return; }
            if (loop != null || !subscriber) return;
            string host = subscriber.brokerHost, topic = subscriber.topic;
            int port = subscriber.brokerPort;
            commandTopic = topic + "/control/command";
            cancellation = new CancellationTokenSource();
            loop = Task.Run(() => ConnectLoop(host, port, topic + "/control/status", cancellation.Token));
        }

        public void RequestStart() => Request("start");
        public void RequestStop() => Request("stop");
        void Request(string command)
        {
            Tick();
            if (command == "start" ? !CanStart : !CanStop)
            {
                Debug.Log("[JetsonControl] Request ignored: " + command + "; state=" + DisplayState);
                return;
            }
            if (simulation)
            {
                ProcessRunning = command == "start";
                State = ProcessRunning ? "running" : "idle";
                Detail = "EDITOR DEMO - no commands sent";
                SimulationChanged?.Invoke(ProcessRunning);
                return;
            }
            pendingId = Guid.NewGuid().ToString("N"); pendingAt = ReceiveClock.Now;
            string payload = new JObject { ["version"] = 1, ["session_id"] = SessionId,
                ["request_id"] = pendingId, ["command"] = command }.ToString(Newtonsoft.Json.Formatting.None);
            Debug.Log("[JetsonControl] Sending " + command + "; request=" + pendingId);
            _ = Send(payload);
        }

        async Task Send(string payload)
        {
            try
            {
                if (client == null || !client.IsConnected) throw new InvalidOperationException();
                await client.PublishAsync(new MqttApplicationMessageBuilder().WithTopic(commandTopic)
                    .WithPayload(payload).WithQualityOfServiceLevel(MQTTnet.Protocol.MqttQualityOfServiceLevel.AtMostOnce)
                    .WithRetainFlag(false).Build(), cancellation.Token).ConfigureAwait(false);
                Debug.Log("[JetsonControl] Publish completed (QoS 0); awaiting controller acknowledgement");
            }
            catch (Exception error)
            {
                Debug.Log("[JetsonControl] Publish failed: " + error.GetType().Name);
                lock (gate) sendError = "Command not sent; check connection";
            }
        }

        void ResetConnection()
        {
            lock (gate) { connected = false; incoming = null; epoch++; }
        }
        async Task ConnectLoop(string host, int port, string statusTopic, CancellationToken token)
        {
            var factory = new MqttFactory();
            using (client = factory.CreateMqttClient())
            {
                client.DisconnectedAsync += _ => { ResetConnection(); return Task.CompletedTask; };
                client.ApplicationMessageReceivedAsync += args =>
                {
                    var packet = args.ApplicationMessage;
                    if (packet.Topic == statusTopic && !packet.Retain && packet.PayloadSegment.Count <= 4096)
                        lock (gate)
                        {
                            incoming = Encoding.UTF8.GetString(packet.PayloadSegment);
                            incomingAt = ReceiveClock.Now; incomingEpoch = epoch;
                        }
                    return Task.CompletedTask;
                };
                var options = new MqttClientOptionsBuilder().WithTcpServer(host, port)
                    .WithClientId("beam-control-" + Guid.NewGuid().ToString("N")).WithCleanSession()
                    .WithKeepAlivePeriod(TimeSpan.FromSeconds(5)).WithTimeout(TimeSpan.FromSeconds(5)).Build();
                try
                {
                    while (!token.IsCancellationRequested)
                    {
                        if (!client.IsConnected)
                        {
                            ResetConnection();
                            connectionDetail = "Connecting";
                            try
                            {
                                await client.ConnectAsync(options, token).ConfigureAwait(false);
                                await client.SubscribeAsync(factory.CreateSubscribeOptionsBuilder()
                                    .WithTopicFilter(f => f.WithTopic(statusTopic)).Build(), token).ConfigureAwait(false);
                                connected = true;
                                connectionDetail = "Subscribed";
                            }
                            catch (OperationCanceledException) when (token.IsCancellationRequested) { break; }
                            catch (Exception error)
                            {
                                ResetConnection();
                                connectionDetail = error.GetType().Name;
                                if (client.IsConnected)
                                    try { await client.DisconnectAsync().ConfigureAwait(false); }
                                    catch (Exception) { /* Retry even if the broken socket cannot close cleanly. */ }
                            }
                        }
                        await Task.Delay(1000, token).ConfigureAwait(false);
                    }
                }
                catch (OperationCanceledException) { }
                catch (Exception error) { connectionDetail = "Stopped: " + error.GetType().Name; lock (gate) sendError = "Controller connection stopped"; }
                finally { ResetConnection(); }
            }
        }

        void Update() => Tick();
        public void Tick()
        {
            string json, error; double at; int packetEpoch, currentEpoch;
            lock (gate)
            {
                json = incoming; at = incomingAt; packetEpoch = incomingEpoch; currentEpoch = epoch;
                incoming = null; error = sendError; sendError = null;
            }
            if (seenEpoch != currentEpoch)
            { seenEpoch = currentEpoch; receivedAt = double.NegativeInfinity; pendingId = null; SessionId = ""; }
            if (json != null && packetEpoch == currentEpoch) AcceptStatus(json, at);
            if (error != null) { Detail = error; pendingId = null; }
            if (pendingId != null && ReceiveClock.Now - pendingAt > 5)
            { pendingId = null; Detail = "No acknowledgement; check Jetson before retrying"; }
            if (!Available) { State = "offline"; Detail = "Waiting for Jetson controller"; pendingId = null; }
        }

        public bool AcceptStatus(string json, double at)
        {
            try
            {
                if (json == null || json.Length > 4096) return false;
                var data = JObject.Parse(json);
                if (data["version"]?.Type != JTokenType.Integer || (int)data["version"] != 1 ||
                    data["session_id"]?.Type != JTokenType.String || data["state"]?.Type != JTokenType.String ||
                    data["process_running"]?.Type != JTokenType.Boolean || data["request_id"]?.Type != JTokenType.String ||
                    data["detail"]?.Type != JTokenType.String) return false;
                string session = (string)data["session_id"], state = (string)data["state"];
                if (session.Length < 1 || session.Length > 64 ||
                    (state != "idle" && state != "starting" && state != "running" && state != "stopping" && state != "error" && state != "offline")) return false;
                if (SessionId != session || (string)data["request_id"] == pendingId) pendingId = null;
                SessionId = session; State = state; ProcessRunning = (bool)data["process_running"];
                Detail = ((string)data["detail"]).Substring(0, Math.Min(160, ((string)data["detail"]).Length));
                receivedAt = state == "offline" ? double.NegativeInfinity : at;
                return true;
            }
            catch (Exception) { return false; }
        }

        void OnDestroy()
        {
            cancellation?.Cancel();
            if (loop != null) _ = loop.ContinueWith(_ => cancellation.Dispose());
        }
    }
}
