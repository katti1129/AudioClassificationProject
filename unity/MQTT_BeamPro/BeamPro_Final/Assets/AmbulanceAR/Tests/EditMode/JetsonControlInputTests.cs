using NUnit.Framework;
using UnityEditor;
using UnityEngine;
using UnityEngine.EventSystems;

namespace AmbulanceAR.Tests
{
    public class JetsonControlInputTests
    {
        GameObject root;
        JetsonControlClient control;
        JetsonControlPanel panel;
        Ray start, stop;

        [SetUp]
        public void Setup()
        {
            root = new GameObject("Input test");
            var head = new GameObject("Head").transform; head.SetParent(root.transform);
            control = root.AddComponent<JetsonControlClient>(); control.simulation = true; control.Begin();
            panel = root.AddComponent<JetsonControlPanel>(); panel.control = control; panel.head = head;
            panel.Build(TMPro.TMP_Settings.defaultFontAsset);
            start = new Ray(head.position, panel.StartButton.position - head.position);
            stop = new Ray(head.position, panel.StopButton.position - head.position);
            panel.ProcessPointerInput(start, true, false, false, 1, 0);
        }

        [TearDown]
        public void Cleanup() => Object.DestroyImmediate(root);

        [Test]
        public void ShortSdkTapWorksEvenWhenButtonAlreadyReleased()
        {
            panel.ProcessPointerInput(start, true, false, true, 1, 1);
            Assert.AreEqual("running", control.State);
            panel.ProcessPointerInput(stop, true, false, true, 1, 2);
            Assert.AreEqual("idle", control.State);
        }

        [Test]
        public void NativePadEventStartsWithoutSdkEchoAndDuplicateDoesNotStop()
        {
            var events = new GameObject("Events", typeof(EventSystem)); events.transform.SetParent(root.transform);
            var pad = new GameObject("Pad", typeof(RectTransform)); pad.transform.SetParent(root.transform);
            var relay = pad.AddComponent<JetsonControlTouchpad>(); relay.panel = panel;
            relay.OnPointerDown(new PointerEventData(events.GetComponent<EventSystem>()) { button = PointerEventData.InputButton.Left });
            panel.ProcessPointerInput(start, true, false, false, 1, 1);
            Assert.AreEqual("running", control.State);
            panel.ProcessPointerInput(stop, true, true, true, 1, 1.1);
            Assert.AreEqual("running", control.State, "Same tap's delayed SDK echo must not press STOP");
        }

        [Test]
        public void TapWithoutTrackingIsDiscardedAndNeverReplayed()
        {
            panel.QueuePhoneTap(); panel.ProcessPointerInput(start, false, false, false, -1, 1);
            panel.ProcessPointerInput(start, true, false, false, 1, 2);
            Assert.AreEqual("idle", control.State);
        }

        [Test]
        public void OnlySdkCentralPadIsBoundAndRawTouchIsLimitedToItsRectangle()
        {
            var prefab = AssetDatabase.LoadAssetAtPath<GameObject>("Packages/com.xreal.xr/Runtime/Prefabs/XREALVirtualController.prefab");
            Assert.NotNull(prefab);
            var phone = Object.Instantiate(prefab, root.transform);
            Assert.True(panel.BindPhoneTouchpad(phone.transform));
            Assert.True(panel.BindPhoneTouchpad(phone.transform), "Repeated binding does not add another relay");
            var relays = phone.GetComponentsInChildren<JetsonControlTouchpad>(true);
            Assert.AreEqual(1, relays.Length); Assert.AreEqual("Trigger", relays[0].name);
            var canvas = relays[0].GetComponentInParent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceOverlay;
            Canvas.ForceUpdateCanvases();
            var rect = (RectTransform)relays[0].transform;
            Vector2 center = RectTransformUtility.WorldToScreenPoint(null, rect.position);
            Assert.False(relays[0].ProcessTouchPress(center, false), "Held touch is not another tap");
            Assert.False(relays[0].ProcessTouchPress(new Vector2(-10000, -10000), true), "Outside pad cannot select AR buttons");
            Assert.True(relays[0].ProcessTouchPress(center, true));
            panel.ProcessPointerInput(start, true, false, false, 1, 1);
            Assert.AreEqual("running", control.State);
        }
    }
}
