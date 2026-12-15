using TMPro;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.UI;
using Unity.XR.XREAL;

namespace AmbulanceAR
{
    // Self-contained world-space panel. Uses the SDK's controller pose/trigger directly;
    // does not require replacing the scene's input modules or importing SDK sample scenes.
    public sealed class JetsonControlPanel : MonoBehaviour
    {
        public JetsonControlClient control;
        public Transform head;
        public Vector3 panelPosition = new Vector3(0, -.24f, 1.4f);
        public RectTransform Panel { get; private set; }
        public RectTransform StartButton { get; private set; }
        public RectTransform StopButton { get; private set; }
        TMP_Text title, detail;
        Image startImage, stopImage, cursor;
        bool previousPressed;
        int pointerDevice = -1;
        bool queuedPhoneTap;
        double lastClick = double.NegativeInfinity, nextTouchpadSearch;
        JetsonControlTouchpad phoneTouchpad;

        public void QueuePhoneTap() => queuedPhoneTap = true;

        public bool BindPhoneTouchpad(Transform root)
        {
            if (phoneTouchpad) return true;
            foreach (var button in root.GetComponentsInChildren<XREALButton>(true))
            {
                if (!button.IsButton || button.name != "Trigger") continue;
                phoneTouchpad = button.gameObject.AddComponent<JetsonControlTouchpad>();
                phoneTouchpad.panel = this;
                return true;
            }
            return false;
        }

        public void Build(TMP_FontAsset font)
        {
            if (Panel || !head) return;
            Panel = new GameObject("Jetson Control HUD", typeof(RectTransform), typeof(Canvas)).GetComponent<RectTransform>();
            Panel.SetParent(head, false); Panel.localPosition = panelPosition; Panel.localScale = Vector3.one * .001f;
            Panel.sizeDelta = new Vector2(620, 160);
            Panel.GetComponent<Canvas>().renderMode = RenderMode.WorldSpace;
            Image Box(string name, Vector2 position, Vector2 size, Color color)
            {
                var image = new GameObject(name, typeof(RectTransform)).AddComponent<Image>();
                image.transform.SetParent(Panel, false); image.rectTransform.anchoredPosition = position;
                image.rectTransform.sizeDelta = size; image.color = color; image.raycastTarget = false; return image;
            }
            TMP_Text Label(string name, Vector2 position, Vector2 size, float fontSize)
            {
                var text = new GameObject(name, typeof(RectTransform)).AddComponent<TextMeshProUGUI>();
                text.transform.SetParent(Panel, false); text.font = font; text.fontSize = fontSize;
                text.alignment = TextAlignmentOptions.Center; text.rectTransform.anchoredPosition = position;
                text.rectTransform.sizeDelta = size; text.raycastTarget = false; text.richText = false; return text;
            }
            Box("Background", Vector2.zero, Panel.sizeDelta, new Color(.025f, .045f, .065f, .8f));
            title = Label("Control State", new Vector2(0, 53), new Vector2(600, 30), 23);
            detail = Label("Control Detail", new Vector2(0, -56), new Vector2(600, 36), 17);
            startImage = Box("Start Detection", new Vector2(-148, 0), new Vector2(270, 58), Color.gray);
            stopImage = Box("Stop Detection", new Vector2(148, 0), new Vector2(270, 58), Color.gray);
            StartButton = startImage.rectTransform; StopButton = stopImage.rectTransform;
            Label("Start Label", new Vector2(-148, 0), new Vector2(265, 50), 24).text = "START DETECTION";
            Label("Stop Label", new Vector2(148, 0), new Vector2(265, 50), 24).text = "STOP DETECTION";
            cursor = Box("Controller Pointer", Vector2.zero, new Vector2(10, 10), Color.white);
            cursor.gameObject.SetActive(false);
        }

        void LateUpdate()
        {
            if (!Panel || !control) return;
            title.text = (control.simulation ? "EDITOR DEMO: " : "JETSON: ") + control.DisplayState;
            detail.text = control.Detail;
            double now = ReceiveClock.Now;
#if !UNITY_EDITOR
            if (!phoneTouchpad && now >= nextTouchpadSearch)
            {
                nextTouchpadSearch = now + 1;
                var virtualController = FindFirstObjectByType<XREALVirtualController>();
                if (virtualController) BindPhoneTouchpad(virtualController.transform);
            }
            if (phoneTouchpad) phoneTouchpad.PollTouch();
#endif
            bool valid = TryPointer(out Ray ray, out bool pressed, out bool pressedThisFrame, out int deviceId);
            ProcessPointerInput(ray, valid, pressed, pressedThisFrame, deviceId, now);
        }

        public void ProcessPointerInput(Ray ray, bool valid, bool pressed, bool pressedThisFrame, int deviceId, double now)
        {
            bool deviceChanged = deviceId != pointerDevice;
            pointerDevice = deviceId;
            bool click = queuedPhoneTap || (!deviceChanged && (pressedThisFrame || (pressed && !previousPressed)));
            queuedPhoneTap = false; // Never replay a tap after tracking recovers.
            previousPressed = pressed;
            // A phone tap may arrive both directly and as an SDK trigger echo.
            bool accepted = valid && click && now - lastClick >= .35;
            if (accepted) lastClick = now;
            PresentPointer(ray, valid, accepted);
        }

        bool TryPointer(out Ray ray, out bool pressed, out bool pressedThisFrame, out int deviceId)
        {
            ray = default; pressed = false; pressedThisFrame = false; deviceId = -1;
#if UNITY_EDITOR
            if (Mouse.current != null && head.TryGetComponent<Camera>(out var camera))
            {
                ray = camera.ScreenPointToRay(Mouse.current.position.ReadValue());
                pressed = Mouse.current.leftButton.isPressed;
                pressedThisFrame = Mouse.current.leftButton.wasPressedThisFrame; deviceId = Mouse.current.deviceId;
                return true;
            }
#endif
            var controller = InputSystem.GetDevice<XREALController>(UnityEngine.InputSystem.CommonUsages.RightHand)
                ?? InputSystem.GetDevice<XREALController>(UnityEngine.InputSystem.CommonUsages.LeftHand);
            if (controller == null || !controller.isTracked.isPressed ||
                (controller.trackingState.ReadValue() & (int)UnityEngine.XR.InputTrackingState.Rotation) == 0) return false;
            var origin = head.parent;
            Quaternion rotation = (origin ? origin.rotation : Quaternion.identity) * controller.deviceRotation.ReadValue();
            Vector3 position = (controller.trackingState.ReadValue() & (int)UnityEngine.XR.InputTrackingState.Position) != 0
                ? (origin ? origin.TransformPoint(controller.devicePosition.ReadValue()) : controller.devicePosition.ReadValue())
                : head.position + head.rotation * new Vector3(.2f, -.25f, 0);
            ray = new Ray(position, rotation * Vector3.forward);
            pressed = controller.TriggerButton.isPressed;
            pressedThisFrame = controller.TriggerButton.wasPressedThisFrame; deviceId = controller.deviceId;
            return true;
        }

        public bool PresentPointer(Ray ray, bool valid, bool click)
        {
            bool hit = false, onStart = false, onStop = false;
            if (valid && Panel && Vector3.Dot(ray.direction, Panel.forward) > 0 &&
                new Plane(Panel.forward, Panel.position).Raycast(ray, out float distance) && distance < 5)
            {
                Vector3 local = Panel.InverseTransformPoint(ray.GetPoint(distance));
                hit = Panel.rect.Contains(new Vector2(local.x, local.y));
                if (hit)
                {
                    cursor.rectTransform.anchoredPosition = new Vector2(local.x, local.y);
                    onStart = StartButton.rect.Contains((Vector2)StartButton.InverseTransformPoint(ray.GetPoint(distance)));
                    onStop = StopButton.rect.Contains((Vector2)StopButton.InverseTransformPoint(ray.GetPoint(distance)));
                }
            }
            cursor.gameObject.SetActive(hit);
            startImage.color = control.CanStart ? (onStart ? new Color(.15f, .65f, .4f) : new Color(.05f, .35f, .22f)) : new Color(.13f, .15f, .17f);
            stopImage.color = control.CanStop ? (onStop ? new Color(.8f, .3f, .12f) : new Color(.45f, .15f, .08f)) : new Color(.13f, .15f, .17f);
            if (click && hit)
            {
                if (onStart) control.RequestStart();
                if (onStop) control.RequestStop();
            }
            return hit;
        }

        void OnDestroy()
        {
            if (phoneTouchpad)
            {
                if (Application.isPlaying) Destroy(phoneTouchpad);
                else DestroyImmediate(phoneTouchpad);
            }
            if (!Panel) return;
            if (Application.isPlaying) Destroy(Panel.gameObject);
            else DestroyImmediate(Panel.gameObject);
        }
    }
}
