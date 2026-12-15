using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem;

namespace AmbulanceAR
{
    // Attached only to the SDK's central Trigger pad, never Home or App.
    public sealed class JetsonControlTouchpad : MonoBehaviour, IPointerDownHandler
    {
        public JetsonControlPanel panel;

        public void OnPointerDown(PointerEventData data)
        {
            if (data.button == PointerEventData.InputButton.Left && panel) panel.QueuePhoneTap();
        }

        public void PollTouch()
        {
            var touch = Touchscreen.current?.primaryTouch;
            if (touch != null) ProcessTouchPress(touch.position.ReadValue(), touch.press.wasPressedThisFrame);
        }

        public bool ProcessTouchPress(Vector2 screenPosition, bool pressedThisFrame)
        {
            if (!pressedThisFrame || !isActiveAndEnabled || !panel) return false;
            var canvas = GetComponentInParent<Canvas>();
            if (!canvas || !canvas.isActiveAndEnabled) return false;
            var camera = canvas.renderMode == RenderMode.ScreenSpaceOverlay ? null : canvas.worldCamera;
            if (canvas.renderMode != RenderMode.ScreenSpaceOverlay && !camera) return false;
            if (!RectTransformUtility.RectangleContainsScreenPoint((RectTransform)transform, screenPosition, camera)) return false;
            panel.QueuePhoneTap();
            return true;
        }
    }
}
