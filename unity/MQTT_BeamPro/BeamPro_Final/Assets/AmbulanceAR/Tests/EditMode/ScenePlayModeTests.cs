using System.Collections;
using NUnit.Framework;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.TestTools;

namespace AmbulanceAR.Tests
{
    public class ScenePlayModeTests
    {
        [UnityTest]
        public IEnumerator SavedSceneRunsSimulationThroughUnityLifecycle()
        {
            EditorSceneManager.OpenScene("Assets/AmbulanceAR/Scenes/AmbulanceARScene.unity");
            // Display tests must not start a real telemetry connection when a researcher saved measurement ON.
            Object.FindFirstObjectByType<LatencyMeasurementController>().measureLatency = false;
            yield return new EnterPlayMode();
            yield return new WaitForSecondsRealtime(.25f);
            var system = Object.FindFirstObjectByType<AmbulanceSystemController>();
            Assert.NotNull(system);
            Assert.NotNull(system.GetComponent<JetsonPhoneControlPanel>());
            Assert.IsNull(system.GetComponent<JetsonControlPanel>());
            Assert.IsNull(system.poses.head.Find("Jetson Control HUD"));
            Assert.NotNull(system.latencyMeasurement);
            Assert.False(system.latencyMeasurement.measureLatency);
            Assert.IsNull(system.latencyMeasurement.CsvPath);
            Assert.True(system.editorSimulation);
            Assert.AreEqual(45, system.visibleHalfAngle);
            Assert.True(system.arrow.arrowRenderer.enabled);
            Assert.True(system.alert.warningRoot.activeInHierarchy);
            Assert.NotNull(system.arrow.GetComponent<MeshFilter>().sharedMesh);
            Assert.IsNull(system.arrow.transform.parent);
            Assert.False(system.alert.showDebugDetails);
            Assert.That(system.alert.transform.localPosition.y, Is.GreaterThan(0));
            Assert.NotNull(system.alert.guidanceText.transform.Find("Direction Icon").GetComponent<CanvasRenderer>());

            system.simulatedHeadYaw = 180;
            yield return new WaitForSecondsRealtime(.25f);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.True(system.alert.guidanceIcon.gameObject.activeInHierarchy);
            Assert.AreEqual("", system.alert.guidanceText.text);
            Assert.AreEqual(system.alert.guidanceIcon.behindSize, system.alert.guidanceIcon.rectTransform.sizeDelta);
            system.simulatedHeadYaw = 120;
            yield return new WaitForSecondsRealtime(.25f);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.That(system.alert.guidanceText.text, Does.Contain(HudJapaneseText.Left));
            system.simulatedHeadYaw = 90;
            yield return new WaitForSecondsRealtime(.25f);
            Assert.Greater(Vector3.Dot(system.direction.WorldDirection, Vector3.forward), .999f);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.That(system.alert.guidanceText.text, Does.Contain(HudJapaneseText.Left));
            system.simulatedHeadYaw = 40;
            yield return new WaitForSecondsRealtime(.25f);
            Assert.False(system.alert.guidanceText.gameObject.activeSelf);
            Assert.True(system.arrow.arrowRenderer.enabled);
            system.simulatedHeadYaw = 0;
            yield return new WaitForSecondsRealtime(.2f);
            Assert.False(system.alert.guidanceText.gameObject.activeSelf);
            Assert.True(system.arrow.arrowRenderer.enabled);
            system.simulateUnknown = true;
            yield return new WaitForSecondsRealtime(.2f);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.True(system.alert.warningRoot.activeInHierarchy);
            Assert.That(system.alert.warningText.text, Does.Contain(HudJapaneseText.Unknown));
            system.simulatedDetected = false;
            yield return new WaitForSecondsRealtime(1.0f);
            Assert.False(system.alert.warningRoot.activeInHierarchy);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.AreEqual(HudJapaneseText.Sound, system.alert.statusText.text);
            system.simulateSilence = true;
            yield return new WaitForSecondsRealtime(1.0f);
            Assert.AreEqual(HudJapaneseText.Quiet, system.alert.statusText.text);
            Assert.False(system.arrow.arrowRenderer.enabled);
            system.simulatedDetected = true;
            system.simulateUnknown = false;
            yield return new WaitForSecondsRealtime(.2f);
            Assert.True(system.arrow.arrowRenderer.enabled);
            system.pauseSimulatedPackets = true;
            yield return new WaitForSecondsRealtime(1.6f);
            Assert.False(system.arrow.arrowRenderer.enabled);
            Assert.False(system.alert.warningRoot.activeInHierarchy);
            Assert.AreEqual(HudJapaneseText.Unavailable, system.alert.statusText.text);
            yield return new ExitPlayMode();
        }

        [UnityTearDown]
        public IEnumerator LeavePlayMode()
        {
            if (Application.isPlaying) yield return new ExitPlayMode();
            EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        }
    }
}
