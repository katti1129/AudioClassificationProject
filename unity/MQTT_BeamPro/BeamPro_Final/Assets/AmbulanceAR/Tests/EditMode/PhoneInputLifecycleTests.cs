using System.Collections;
using System.Reflection;
using NUnit.Framework;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;
using UnityEngine.TestTools;

namespace AmbulanceAR.Tests
{
    public class PhoneInputLifecycleTests
    {
        // Test-only injection into the installed Input System's focus notification.
        // Production code uses only the public InputSettings API.
        static void Focus(bool value)
        {
            var manager = typeof(InputSystem).GetField("s_Manager", BindingFlags.Static | BindingFlags.NonPublic).GetValue(null);
            manager.GetType().GetMethod("OnFocusChanged", BindingFlags.Instance | BindingFlags.NonPublic)
                .Invoke(manager, new object[] { value });
        }

        // Editor updates report enabled=true even when player input is disabled.
        static bool DisabledInPlayer(InputDevice device) => (bool)typeof(InputDevice)
            .GetProperty("disabledWhileInBackground", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(device);

        [UnityTest]
        public IEnumerator TouchscreenAndUiButtonsWorkAfterFocusLoss()
        {
            EditorSceneManager.OpenScene("Assets/AmbulanceAR/Scenes/AmbulanceARScene.unity");
            Object.FindFirstObjectByType<LatencyMeasurementController>().measureLatency = false;
            yield return new EnterPlayMode();
            yield return null;
            var original = InputSystem.settings;
            var settings = Object.Instantiate(original);
            var background = Application.runInBackground;
            Touchscreen touchscreen = null;
            try
            {
                Application.runInBackground = true;
                settings.editorInputBehaviorInPlayMode = InputSettings.EditorInputBehaviorInPlayMode.AllDeviceInputAlwaysGoesToGameView;
                settings.backgroundBehavior = InputSettings.BackgroundBehavior.ResetAndDisableNonBackgroundDevices;
                InputSystem.settings = settings;
                InputSystem.RegisterLayout("{\"name\":\"PhoneFocusTestTouchscreen\",\"extend\":\"Touchscreen\",\"canRunInBackground\":false}");
                touchscreen = (Touchscreen)InputSystem.AddDevice("PhoneFocusTestTouchscreen");
                Assert.False(touchscreen.canRunInBackground);
                Focus(true);
                Focus(false);
                Assert.True(DisabledInPlayer(touchscreen), "Default policy disables player touchscreen input on focus loss");
                Focus(true);
                PhoneInputRuntime.Configure(settings);
                Focus(false);
                Assert.False(DisabledInPlayer(touchscreen), "Phone policy must retain touchscreen input while XR continues running");

                var panel = Object.FindFirstObjectByType<JetsonPhoneControlPanel>();
                var control = panel.control;
                control.RequestStop(); panel.Refresh();
                // Verify real Input System -> EventSystem -> Button events, not onClick.Invoke.
                // Disable the direct polling fallback so it cannot mask a broken UI event path.
                panel.enabled = false;
                Canvas.ForceUpdateCanvases();
                var start = RectTransformUtility.WorldToScreenPoint(null, panel.StartButton.transform.position);
                var stop = RectTransformUtility.WorldToScreenPoint(null, panel.StopButton.transform.position);
                InputSystem.QueueStateEvent(touchscreen, new TouchState { touchId = 1, phase = UnityEngine.InputSystem.TouchPhase.Began, position = start });
                yield return null; yield return null;
                InputSystem.QueueStateEvent(touchscreen, new TouchState { touchId = 1, phase = UnityEngine.InputSystem.TouchPhase.Ended, position = start });
                yield return null; yield return null;
                Assert.AreEqual("running", control.State, "Touching START must invoke the command through UI events");
                InputSystem.QueueStateEvent(touchscreen, new TouchState { touchId = 2, phase = UnityEngine.InputSystem.TouchPhase.Began, position = stop });
                yield return null; yield return null;
                InputSystem.QueueStateEvent(touchscreen, new TouchState { touchId = 2, phase = UnityEngine.InputSystem.TouchPhase.Ended, position = stop });
                yield return null; yield return null;
                Assert.AreEqual("idle", control.State);
            }
            finally
            {
                Focus(true);
                if (touchscreen != null) InputSystem.RemoveDevice(touchscreen);
                InputSystem.RemoveLayout("PhoneFocusTestTouchscreen");
                InputSystem.settings = original;
                Object.DestroyImmediate(settings);
                Application.runInBackground = background;
            }
            yield return new ExitPlayMode();
        }

        [UnityTearDown]
        public IEnumerator Cleanup()
        {
            if (Application.isPlaying) yield return new ExitPlayMode();
            EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        }
    }
}
