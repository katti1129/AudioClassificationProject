using TMPro;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering.Universal;
using UnityEngine.UI;
using Unity.XR.XREAL;

namespace AmbulanceAR
{
    // Reuses the SDK's non-XR phone display. No head pose or AR pointer is used for selection.
    public sealed class JetsonPhoneControlPanel : MonoBehaviour
    {
        public JetsonControlClient control;
        public RectTransform Panel { get; private set; }
        public Button StartButton { get; private set; }
        public Button StopButton { get; private set; }
        public Canvas PhoneCanvas { get; private set; }
        TMP_FontAsset font;
        TMP_Text status, detail;
        GameObject originalPad, originalLogo, editorCanvas;
        bool padWasActive, logoWasActive;
        Button pressedButton;
        double nextSearch;

        public void Build(TMP_FontAsset typeface, bool editorPreview = true)
        {
            font = typeface;
#if UNITY_EDITOR
            if (editorPreview) BuildEditorPreview();
#endif
        }

        public bool BindPhoneDisplay(Transform sdkRoot)
        {
            if (Panel) return true;
            var camera = sdkRoot.GetComponentInChildren<Camera>(true);
            if (!camera) return false;
            foreach (var button in sdkRoot.GetComponentsInChildren<XREALButton>(true))
            {
                if (!button.IsButton || button.name != "Trigger") continue;
                var pad = (RectTransform)button.transform;
                PhoneCanvas = button.GetComponentInParent<Canvas>();
                if (!PhoneCanvas) return false;
                camera.stereoTargetEye = StereoTargetEyeMask.None;
                camera.GetUniversalAdditionalCameraData().allowXRRendering = false;
                camera.gameObject.SetActive(true);
                camera.enabled = true;
                PhoneCanvas.renderMode = RenderMode.ScreenSpaceCamera;
                PhoneCanvas.worldCamera = camera;
                if (!PhoneCanvas.GetComponent<GraphicRaycaster>()) PhoneCanvas.gameObject.AddComponent<GraphicRaycaster>();
                Panel = Rect("Jetson Phone Controls", pad.parent, pad.sizeDelta, pad.anchoredPosition);
                Panel.anchorMin = pad.anchorMin; Panel.anchorMax = pad.anchorMax; Panel.pivot = pad.pivot;
                Panel.anchoredPosition3D = pad.anchoredPosition3D;
                Panel.localRotation = pad.localRotation; Panel.localScale = pad.localScale;
                originalPad = pad.gameObject; padWasActive = originalPad.activeSelf; originalPad.SetActive(false);
                foreach (var child in sdkRoot.GetComponentsInChildren<Transform>(true))
                    if (child.name == "Logo")
                    { originalLogo = child.gameObject; logoWasActive = originalLogo.activeSelf; originalLogo.SetActive(false); break; }
                Populate();
                LogInputState("Bound phone canvas");
                return true;
            }
            return false;
        }

        void BuildEditorPreview()
        {
            if (Panel) return;
            editorCanvas = new GameObject("Beam Pro Display Preview", typeof(RectTransform), typeof(Canvas), typeof(GraphicRaycaster));
            editorCanvas.layer = 5;
            PhoneCanvas = editorCanvas.GetComponent<Canvas>();
            PhoneCanvas.renderMode = RenderMode.ScreenSpaceOverlay; PhoneCanvas.sortingOrder = 100;
            Panel = Rect("Jetson Phone Controls", editorCanvas.transform, new Vector2(555, 549), new Vector2(-20, 20));
            Panel.anchorMin = Panel.anchorMax = new Vector2(1, 0); Panel.pivot = new Vector2(1, 0);
            Panel.localScale = Vector3.one * .65f;
            Populate();
        }

        static RectTransform Rect(string name, Transform parent, Vector2 size, Vector2 position)
        {
            var rect = new GameObject(name, typeof(RectTransform)).GetComponent<RectTransform>();
            rect.gameObject.layer = 5; rect.SetParent(parent, false);
            rect.sizeDelta = size; rect.anchoredPosition = position;
            return rect;
        }

        TMP_Text Label(string name, Vector2 position, Vector2 size, float fontSize, string text)
        {
            var label = Rect(name, Panel, size, position).gameObject.AddComponent<TextMeshProUGUI>();
            label.font = font; label.fontSize = fontSize; label.alignment = TextAlignmentOptions.Center;
            label.text = text; label.richText = false; label.raycastTarget = false;
            return label;
        }

        void Populate()
        {
            Panel.gameObject.AddComponent<Image>().color = new Color(.035f, .055f, .08f, 1);
            Label("Heading", new Vector2(0, 212), new Vector2(510, 42), 28,
                control.simulation ? "BEAM PRO / EDITOR DEMO" : "AUDIO DETECTION");
            status = Label("Jetson State", new Vector2(0, 155), new Vector2(510, 48), 34, "");
            detail = Label("Jetson Detail", new Vector2(0, -224), new Vector2(490, 65), 21, "");
            Button MakeButton(string name, float y, string text, Color color, bool start)
            {
                var rect = Rect(name, Panel, new Vector2(480, 116), new Vector2(0, y));
                var image = rect.gameObject.AddComponent<Image>(); image.color = Color.white;
                var result = rect.gameObject.AddComponent<Button>(); result.targetGraphic = image;
                var colors = result.colors; colors.normalColor = color;
                colors.highlightedColor = color * 1.15f; colors.pressedColor = color * .7f;
                colors.disabledColor = new Color(.16f, .18f, .21f, 1); result.colors = colors;
                var navigation = result.navigation; navigation.mode = Navigation.Mode.None; result.navigation = navigation;
                var label = Label(name + " Label", Vector2.zero, new Vector2(460, 106), 32, text);
                label.transform.SetParent(rect, false);
                result.onClick.AddListener(() => Submit(start));
                return result;
            }
            StartButton = MakeButton("Start Detection", 48, "START DETECTION", new Color(.06f, .52f, .3f), true);
            StopButton = MakeButton("Stop Detection", -96, "STOP DETECTION", new Color(.72f, .22f, .1f), false);
            Refresh();
        }

        public void Refresh()
        {
            if (!Panel || !control) return;
            status.text = "JETSON: " + control.DisplayState;
            detail.text = control.Detail;
            StartButton.interactable = control.CanStart; StopButton.interactable = control.CanStop;
        }

        void Submit(bool start)
        {
            if (!control) return;
            Debug.Log("[PhoneInput] Button submitted: " + (start ? "start" : "stop"));
            if (start) control.RequestStart(); else control.RequestStop();
            Refresh();
        }

        void LateUpdate()
        {
            if (!Panel && ReceiveClock.Now >= nextSearch)
            {
                nextSearch = ReceiveClock.Now + 1;
                var sdk = FindFirstObjectByType<XREALVirtualController>();
                if (sdk) BindPhoneDisplay(sdk.transform);
            }
            Refresh();
            // Also handle the physical touchscreen directly when UI events are not routed by the SDK.
            var touch = Touchscreen.current?.primaryTouch;
            if (touch != null) ProcessScreenTouch(touch.position.ReadValue(), touch.press.wasPressedThisFrame,
                touch.press.wasReleasedThisFrame, touch.phase.ReadValue() == UnityEngine.InputSystem.TouchPhase.Canceled);
        }

        Button ButtonAt(Vector2 position)
        {
            if (!Panel || !PhoneCanvas || !PhoneCanvas.isActiveAndEnabled) return null;
            var camera = PhoneCanvas.renderMode == RenderMode.ScreenSpaceOverlay ? null : PhoneCanvas.worldCamera;
            if (PhoneCanvas.renderMode != RenderMode.ScreenSpaceOverlay && !camera) return null;
            foreach (var button in new[] { StartButton, StopButton })
                if (button.IsActive() && button.interactable && RectTransformUtility.RectangleContainsScreenPoint(
                    (RectTransform)button.transform, position, camera)) return button;
            return null;
        }

        public void ProcessScreenTouch(Vector2 position, bool down, bool up, bool canceled = false)
        {
            if (canceled) { pressedButton = null; return; }
            if (down)
            {
                pressedButton = ButtonAt(position);
                Debug.Log("[PhoneInput] Touch down " + position + "; hit=" +
                    (pressedButton ? pressedButton.name : "none"));
            }
            if (!up) return;
            var pressed = pressedButton; pressedButton = null;
            if (pressed && pressed == ButtonAt(position)) Submit(pressed == StartButton);
        }

        void OnApplicationFocus(bool focused)
        {
            pressedButton = null;
            LogInputState("Focus=" + focused);
        }

        void OnApplicationPause(bool paused)
        {
            pressedButton = null;
            LogInputState("Paused=" + paused);
        }

        void LogInputState(string reason)
        {
            Debug.Log("[PhoneInput] " + reason + "; screen=" + Screen.width + "x" + Screen.height +
                "; focus=" + Application.isFocused + "; background=" + InputSystem.settings.backgroundBehavior);
            foreach (var device in InputSystem.devices)
                if (device is Touchscreen || device is Mouse)
                    Debug.Log("[PhoneInput] " + device.name + "; enabled=" + device.enabled + "; layout=" + device.layout);
        }

        void OnDestroy()
        {
            if (originalPad) originalPad.SetActive(padWasActive);
            if (originalLogo) originalLogo.SetActive(logoWasActive);
            var target = editorCanvas ? editorCanvas : Panel ? Panel.gameObject : null;
            if (target) { if (Application.isPlaying) Destroy(target); else DestroyImmediate(target); }
        }
    }
}
