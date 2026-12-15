using NUnit.Framework;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering.Universal;

namespace AmbulanceAR.Tests
{
    public class JetsonPhoneControlTests
    {
        GameObject root, sdk;
        JetsonControlClient control;
        JetsonPhoneControlPanel panel;

        [SetUp]
        public void Setup()
        {
            root = new GameObject("Phone control test");
            control = root.AddComponent<JetsonControlClient>(); control.simulation = true; control.Begin();
            panel = root.AddComponent<JetsonPhoneControlPanel>(); panel.control = control;
            panel.Build(TMPro.TMP_Settings.defaultFontAsset, false);
            sdk = Object.Instantiate(AssetDatabase.LoadAssetAtPath<GameObject>("Packages/com.xreal.xr/Runtime/Prefabs/XREALVirtualController.prefab"), root.transform);
            Assert.True(panel.BindPhoneDisplay(sdk.transform));
            Canvas.ForceUpdateCanvases();
        }

        [TearDown]
        public void Cleanup() => Object.DestroyImmediate(root);

        Vector2 Center(UnityEngine.UI.Button button) => RectTransformUtility.WorldToScreenPoint(panel.PhoneCanvas.worldCamera, button.transform.position);

        [Test]
        public void ButtonsUseNonXrPhoneCameraAndKeepHomeAndApp()
        {
            Assert.AreEqual(RenderMode.ScreenSpaceCamera, panel.PhoneCanvas.renderMode);
            var camera = panel.PhoneCanvas.worldCamera;
            Assert.AreEqual(StereoTargetEyeMask.None, camera.stereoTargetEye);
            Assert.False(camera.GetUniversalAdditionalCameraData().allowXRRendering);
            var parent = panel.Panel.parent;
            Assert.False(parent.Find("Trigger").gameObject.activeSelf);
            var logo = System.Array.Find(sdk.GetComponentsInChildren<Transform>(true), child => child.name == "Logo");
            Assert.NotNull(logo); Assert.False(logo.gameObject.activeSelf);
            Assert.True(parent.Find("Home").gameObject.activeSelf);
            Assert.True(parent.Find("App").gameObject.activeSelf);
            Assert.IsNull(root.GetComponent<JetsonControlPanel>());
        }

        [Test]
        public void DirectButtonsStartStopWithoutHeadPoseOrPointer()
        {
            Assert.True(panel.StartButton.interactable); Assert.False(panel.StopButton.interactable);
            panel.StartButton.onClick.Invoke();
            Assert.AreEqual("running", control.State);
            Assert.False(panel.StartButton.interactable); Assert.True(panel.StopButton.interactable);
            panel.StopButton.onClick.Invoke();
            Assert.AreEqual("idle", control.State);
        }

        [Test]
        public void TouchMustBeginAndEndOnSameEnabledButton()
        {
            var start = Center(panel.StartButton); var stop = Center(panel.StopButton);
            panel.ProcessScreenTouch(start, false, true);
            Assert.AreEqual("idle", control.State, "Release alone cannot start");
            panel.ProcessScreenTouch(start, true, false);
            panel.ProcessScreenTouch(stop, false, true);
            Assert.AreEqual("idle", control.State, "Dragging out cancels selection");
            panel.ProcessScreenTouch(start, true, false);
            panel.ProcessScreenTouch(start, false, true, true);
            Assert.AreEqual("idle", control.State, "Canceled touch must not start");
            panel.ProcessScreenTouch(start, true, false); panel.ProcessScreenTouch(start, false, true);
            Assert.AreEqual("running", control.State);
            panel.ProcessScreenTouch(stop, true, false); panel.ProcessScreenTouch(stop, false, true);
            Assert.AreEqual("idle", control.State);
        }

        [Test]
        public void OfflineButtonsCannotSendCommands()
        {
            control.simulation = false; panel.Refresh();
            Assert.False(panel.StartButton.interactable); Assert.False(panel.StopButton.interactable);
            panel.StartButton.onClick.Invoke();
            Assert.False(control.Pending); Assert.False(control.ProcessRunning);
        }
    }
}
