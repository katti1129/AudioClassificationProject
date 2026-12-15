using System;
using System.Collections;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Threading.Tasks;
using MQTTnet;
using MQTTnet.Client;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.TestTools;

namespace AmbulanceAR.Tests
{
    public class JetsonControlTests
    {
        [Test]
        public void PanelRayClicksOnlyEnabledButtonsAndDemoNeverNeedsNetwork()
        {
            var go = new GameObject("Control panel test");
            try
            {
                var head = new GameObject("Head").transform; head.SetParent(go.transform);
                var control = go.AddComponent<JetsonControlClient>(); control.simulation = true; control.Begin();
                var panel = go.AddComponent<JetsonControlPanel>(); panel.control = control; panel.head = head;
                panel.Build(TMPro.TMP_Settings.defaultFontAsset);
                var startRay = new Ray(head.position, panel.StartButton.position - head.position);
                var stopRay = new Ray(head.position, panel.StopButton.position - head.position);
                Assert.True(panel.PresentPointer(startRay, true, false)); Assert.AreEqual("idle", control.State);
                panel.PresentPointer(startRay, false, true); Assert.AreEqual("idle", control.State);
                panel.PresentPointer(stopRay, true, true); Assert.AreEqual("idle", control.State);
                panel.PresentPointer(startRay, true, true); Assert.AreEqual("running", control.State);
                Assert.False(control.CanStart); Assert.True(control.CanStop);
                panel.PresentPointer(stopRay, true, true); Assert.AreEqual("idle", control.State);
                Assert.False(panel.PresentPointer(new Ray(head.position, Vector3.back), true, true));
            }
            finally { UnityEngine.Object.DestroyImmediate(go); }
        }

        [Test]
        public void InvalidStatusCannotEnableCommands()
        {
            var go = new GameObject("Control parsing");
            try
            {
                var control = go.AddComponent<JetsonControlClient>();
                foreach (string json in new[] { "{}", "[]", "null", "{bad", "{\"version\":1,\"state\":\"running\"}" })
                    Assert.False(control.AcceptStatus(json, ReceiveClock.Now));
                Assert.False(control.CanStart); Assert.False(control.CanStop);
            }
            finally { UnityEngine.Object.DestroyImmediate(go); }
        }

        static IEnumerator WaitFor(Func<bool> predicate, string reason, JetsonControlClient control = null)
        {
            double deadline = ReceiveClock.Now + 15;
            while (ReceiveClock.Now < deadline)
            {
                if (control) control.Tick();
                if (predicate()) yield break;
                yield return null;
            }
            Assert.Fail(reason + (control ? $" state={control.State}, available={control.Available}, network={control.ConnectionDetail}, session={control.SessionId}" : ""));
        }

        [UnityTest]
        public IEnumerator ArCommandsStartAndStopPythonThroughRealMqttAndReconnect()
        {
            var ancestor = new DirectoryInfo(Application.dataPath);
            while (ancestor != null && !Directory.Exists(Path.Combine(ancestor.FullName, "mqtt_xreal_system/Jetson_Final"))) ancestor = ancestor.Parent;
            if (ancestor == null) Assert.Ignore("Repository required");
            string repo = ancestor.FullName;
            string python = Path.Combine(repo, "mqtt_xreal_system/Jetson_Final/.venv-latency/Scripts/python.exe");
            if (!File.Exists(python)) Assert.Ignore("Python environment with paho-mqtt required");
            string directory = Path.Combine(Application.temporaryCachePath, "control-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(directory);
            var reservation = new TcpListener(IPAddress.Loopback, 0); reservation.Start();
            int port = ((IPEndPoint)reservation.LocalEndpoint).Port; reservation.Stop();
            var factory = new MqttFactory();
            using (var observer = factory.CreateMqttClient())
            {
                System.Diagnostics.Process broker = null;
                System.Diagnostics.Process StartProcess(string module) => System.Diagnostics.Process.Start(
                    new System.Diagnostics.ProcessStartInfo(python, "-m " + module + " " + port + " \"" + directory + "\"")
                    { WorkingDirectory = repo, UseShellExecute = false, CreateNoWindow = true,
                        WindowStyle = System.Diagnostics.ProcessWindowStyle.Hidden });
                System.Diagnostics.Process service = null;
                var go = new GameObject("Remote control loopback"); go.SetActive(false);
                try
                {
                    broker = StartProcess("mqtt_xreal_system.Jetson_Final.tests.control_test_broker");
                    yield return WaitFor(() => File.Exists(Path.Combine(directory, "broker-ready")), "Broker start (requires amqtt==0.11.4 in test Python)");
                    Task task;
                    var subscriber = go.AddComponent<AmbulanceMqttSubscriber>(); subscriber.connectOnStart = false;
                    subscriber.brokerHost = "127.0.0.1"; subscriber.brokerPort = port; subscriber.topic = "test/control/state";
                    var control = go.AddComponent<JetsonControlClient>(); control.subscriber = subscriber; control.Begin();
                    go.SetActive(true);
                    service = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(python,
                        "-m mqtt_xreal_system.Jetson_Final.tests.control_loopback_service " + port + " \"" + directory + "\"")
                    { WorkingDirectory = repo, UseShellExecute = false, CreateNoWindow = true, WindowStyle = System.Diagnostics.ProcessWindowStyle.Hidden });
                    yield return WaitFor(() => control.CanStart, "Supervisor idle heartbeat", control);
                    control.RequestStart(); Assert.True(control.Pending); Assert.AreEqual("idle", control.State);
                    yield return WaitFor(() => control.State == "running" && control.CanStop, "Python ready after START", control);
                    Assert.True(File.Exists(Path.Combine(directory, "health.json")));
                    control.RequestStop();
                    yield return WaitFor(() => control.State == "idle" && control.CanStart, "Child exits before STOP acknowledged", control);

                    // A stored command with an obsolete session cannot start a child, even on live delivery.
                    task = Task.Run(() => observer.ConnectAsync(new MqttClientOptionsBuilder().WithTcpServer("127.0.0.1", port).Build()));
                    yield return WaitFor(() => task.IsCompleted, "Observer connect"); task.GetAwaiter().GetResult();
                    string oldSession = control.SessionId;
                    string retained = "{\"version\":1,\"session_id\":\"obsolete-session\",\"request_id\":\"retained\",\"command\":\"start\"}";
                    task = observer.PublishAsync(new MqttApplicationMessageBuilder().WithTopic(subscriber.topic + "/control/command")
                        .WithPayload(retained).WithRetainFlag(true).Build());
                    yield return WaitFor(() => task.IsCompleted, "Publish retained command"); task.GetAwaiter().GetResult();
                    task = Task.Run(() => observer.DisconnectAsync()); yield return WaitFor(() => task.IsCompleted, "Observer disconnect"); task.GetAwaiter().GetResult();
                    // Kill the independent broker process: actual socket loss, then restart on the same port.
                    broker.Kill(); broker.WaitForExit(5000); broker.Dispose(); broker = null;
                    yield return WaitFor(() => !control.Connected, "MQTT socket disconnect observed", control);
                    Assert.False(control.Available, "Control buttons disabled on disconnect");
                    File.Delete(Path.Combine(directory, "broker-ready"));
                    broker = StartProcess("mqtt_xreal_system.Jetson_Final.tests.control_test_broker");
                    yield return WaitFor(() => File.Exists(Path.Combine(directory, "broker-ready")), "Broker restart");
                    yield return WaitFor(() => control.Available && control.SessionId != oldSession, "Reconnected with new command session", control);
                    Assert.False(control.ProcessRunning, "Reconnection and stale retained commands must not start the detector");
                    yield return WaitFor(() => control.CanStart, "Idle after reconnect", control);
                    control.RequestStart();
                    yield return WaitFor(() => control.State == "running" && control.CanStop, "New session command works", control);
                    control.RequestStop();
                    yield return WaitFor(() => control.CanStart, "Final child stopped", control);
                }
                finally
                {
                    File.WriteAllText(Path.Combine(directory, "shutdown"), "stop");
                    if (service != null) { if (!service.WaitForExit(5000)) service.Kill(); service.Dispose(); }
                    if (File.Exists(Path.Combine(directory, "service.log"))) Debug.Log(File.ReadAllText(Path.Combine(directory, "service.log")));
                    UnityEngine.Object.DestroyImmediate(go);
                    if (broker != null) { if (!broker.HasExited) broker.Kill(); broker.WaitForExit(5000); broker.Dispose(); }
                }
            }
        }
    }
}
