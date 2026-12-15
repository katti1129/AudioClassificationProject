using UnityEngine;

namespace AmbulanceAR
{
    [DefaultExecutionOrder(100)]
    public sealed class AmbulanceSystemController : MonoBehaviour
    {
        public AmbulanceMqttSubscriber subscriber;
        public AmbulanceDirectionController direction;
        public HeadPoseHistory poses;
        public AmbulanceArrowView arrow;
        public AmbulanceAlertView alert;
        public LatencyMeasurementController latencyMeasurement;
        [Tooltip("Show START/STOP on the Beam Pro phone display. Editor Simulation never sends commands.")]
        public bool enableRemoteControl = true;
        [Min(.1f)] public float staleTimeout = 1.5f;
        [Tooltip("Front guidance half-angle, not optical FOV. Use 45 for four equal 90-degree sectors; rear starts at 135.")]
        // 【配置】正面 ±この角度(°)なら3D矢印、それより外なら HUD の左右・後方アイコンで案内する
        [Range(1, 89)] public float visibleHalfAngle = 45;
        public StateFreshness State { get; } = new StateFreshness();
        int lastEpoch = -1;
        bool wasTracked;
#if UNITY_EDITOR
        public bool editorSimulation = true;
        public bool simulatedDetected = true;
        public bool simulateSilence;
        [Range(0, 359)] public float simulatedRawDoa = 270;
        [Range(0, 100)] public float simulatedConfidence = 98;
        [Range(-180, 180)] public float simulatedHeadYaw;
        public bool lockSimulatedWorldSource = true;
        [Range(0, 359)] public float simulatedWorldBearing;
        public bool simulateUnknown;
        public bool pauseSimulatedPackets;
        double nextSimulation;
        bool wasSimulation;
        long simulatedTimestamp;

        void Awake()
        {
            if (editorSimulation)
            {
                subscriber.connectOnStart = false;
                var driver = poses.head.GetComponent<UnityEngine.InputSystem.XR.TrackedPoseDriver>();
                if (driver) driver.enabled = false;
            }
        }
#endif
        void Start()
        {
            if (!enableRemoteControl || !subscriber || !poses || !poses.head || !alert) return;
            if (!UnityEngine.EventSystems.EventSystem.current)
            {
                var events = new GameObject("Control Event System", typeof(UnityEngine.EventSystems.EventSystem));
                events.transform.SetParent(transform, false);
                events.AddComponent<UnityEngine.InputSystem.UI.InputSystemUIInputModule>().AssignDefaultActions();
            }
            var control = gameObject.AddComponent<JetsonControlClient>();
            control.subscriber = subscriber;
#if UNITY_EDITOR
            control.simulation = editorSimulation;
#endif
            control.Begin();
#if UNITY_EDITOR
            if (editorSimulation)
            {
                control.SimulationChanged += running =>
                {
                    pauseSimulatedPackets = !running;
                    State.Clear(); direction.Clear(); alert.ResetState();
                };
                control.RequestStart();
            }
#endif
            var panel = gameObject.AddComponent<JetsonPhoneControlPanel>();
            panel.control = control; panel.Build(alert.warningText.font);
        }
        void LateUpdate() => ProcessFrame();

        public void ProcessFrame()
        {
            double now = ReceiveClock.Now;
            bool simulation = false;
#if UNITY_EDITOR
            simulation = editorSimulation;
            if (simulation != wasSimulation)
            {
                State.Clear(); direction.Clear(); alert.ResetState();
                var driver = poses.head.GetComponent<UnityEngine.InputSystem.XR.TrackedPoseDriver>();
                if (driver) driver.enabled = !simulation;
                if (!simulation) subscriber.Begin();
                wasSimulation = simulation;
            }
            if (simulation)
            {
                // 【配置】エディタのシミュレーション時だけ、頭の高さを 1.6m に固定する
                poses.head.localPosition = new Vector3(0, 1.6f, 0);
                poses.head.localRotation = Quaternion.Euler(0, simulatedHeadYaw, 0);
            }
#endif
            poses.Sample(now, simulation);
            if (!poses.Tracked || !wasTracked) direction.Clear();
            wasTracked = poses.Tracked;
            if (!simulation)
            {
                if (subscriber.Epoch != lastEpoch)
                { State.Clear(); direction.Clear(); alert.ResetState(); lastEpoch = subscriber.Epoch; }
                while (subscriber.TryDequeue(out var packet))
                {
                    if (packet.Epoch != subscriber.Epoch || now - packet.ReceivedAt >= staleTimeout) continue;
                    if (State.Accept(packet.Json, packet.ReceivedAt)) ApplyDirection(packet.ReceivedAt);
                }
            }
#if UNITY_EDITOR
            else if (!pauseSimulatedPackets && now >= nextSimulation)
            {
                nextSimulation = now + .1;
                if (lockSimulatedWorldSource)
                {
                    float local = AmbulanceDirectionController.Normalize360(simulatedWorldBearing - simulatedHeadYaw);
                    float signed = local - direction.doaOffsetDeg;
                    simulatedRawDoa = AmbulanceDirectionController.Normalize360(direction.invertDoa ? -signed : signed);
                }
                var sample = new AmbulanceState { detected = simulatedDetected, class_name = simulatedDetected ? "siren" : simulateSilence ? "silence" : "other",
                    confidence_pct = simulatedConfidence, doa_deg = simulateUnknown ? -1 : simulatedRawDoa,
                    rms = .041f, inference_ms = 23.8f, timestamp_ms = ++simulatedTimestamp };
                if (State.Accept(JsonUtility.ToJson(sample), now)) ApplyDirection(now);
            }
#endif
            bool connected = simulation || subscriber.Connected;
            bool fresh = connected && State.Fresh(now, staleTimeout);
            bool detected = fresh && AcousticStatusFilter.IsSiren(State.Current);
            if (!fresh || !detected) direction.Clear();
            direction.Step(Time.unscaledDeltaTime);
            bool knownDirection = detected && poses.Tracked && direction.HasDirection;
            var cue = knownDirection ? SourceGuidance.Evaluate(direction.WorldDirection, poses.head.forward, poses.head.right, visibleHalfAngle) : DirectionCue.None;
            // 【配置】前方3D矢印:ヘッドセットの現在位置を基準に置く(配置の式は AmbulanceArrowView.Present)
            arrow.Present(knownDirection && cue == DirectionCue.None, poses.head.position,
                direction.HasDirection ? direction.WorldDirection : Vector3.forward,
                State.Current?.confidence_pct ?? 0, Time.unscaledTime);
            string status = !connected ? subscriber.Status : fresh ? (simulation ? "EDITOR SIMULATION" : "MQTT: live") : "MQTT: STALE / waiting";
            alert.Present(State.Current, fresh, poses.Tracked, status, cue, now);
            if (latencyMeasurement && latencyMeasurement.measureLatency)
                latencyMeasurement.ObservePresentation(!simulation && fresh ? State.Current.timestamp_ms : 0,
                    State.ReceivedAt, !simulation && detected && alert.warningRoot.activeInHierarchy,
                    !simulation && knownDirection && cue == DirectionCue.None && arrow.arrowRenderer.enabled,
                    State.Current?.confidence_pct ?? double.NaN);
        }
        void ApplyDirection(double receivedAt)
        {
            if (!AcousticStatusFilter.IsSiren(State.Current) || State.Current.doa_deg < 0) { direction.Clear(); return; }
            if (poses.TryAt(receivedAt, out var yaw)) direction.Accept(State.Current.doa_deg, yaw);
            else direction.Clear();
        }
#if UNITY_EDITOR
        void OnGUI()
        {
            if (!editorSimulation) return;
            GUILayout.BeginArea(new Rect(12, 12, 290, 390), GUI.skin.box);
            GUILayout.Label("AMBULANCE / EDITOR SIMULATION");
            simulatedDetected = GUILayout.Toggle(simulatedDetected, "Siren detected");
            if (!simulatedDetected) simulateSilence = GUILayout.Toggle(simulateSilence, "Quiet (off = ordinary sound)");
            lockSimulatedWorldSource = GUILayout.Toggle(lockSimulatedWorldSource, "Fixed world source (DOA follows head)");
            GUILayout.Label($"Head Yaw: {simulatedHeadYaw:F0}");
            simulatedHeadYaw = GUILayout.HorizontalSlider(simulatedHeadYaw, -180, 180);
            GUILayout.Label($"Raw DOA: {simulatedRawDoa:F0}");
            if (!lockSimulatedWorldSource) simulatedRawDoa = GUILayout.HorizontalSlider(simulatedRawDoa, 0, 359);
            GUILayout.Label($"Confidence: {simulatedConfidence:F1}%");
            simulatedConfidence = GUILayout.HorizontalSlider(simulatedConfidence, 0, 100);
            GUILayout.BeginHorizontal();
            string[] names = { "Front", "Right", "Back", "Left" };
            float[] raw = { 270, 180, 90, 0 };
            for (int i = 0; i < names.Length; i++) if (GUILayout.Button(names[i]))
            { simulatedWorldBearing = i * 90; simulatedRawDoa = raw[i]; }
            GUILayout.EndHorizontal();
            simulateUnknown = GUILayout.Toggle(simulateUnknown, "Unknown DOA");
            pauseSimulatedPackets = GUILayout.Toggle(pauseSimulatedPackets, "Stop packets (stale after 1.5s)");
            alert.showDebugDetails = GUILayout.Toggle(alert.showDebugDetails, "Show HUD debug values");
            GUILayout.Label("Preset = world bearing when locked.\nTurn head to 180 to see a back source.");
            GUILayout.EndArea();
        }
#endif
    }
}
