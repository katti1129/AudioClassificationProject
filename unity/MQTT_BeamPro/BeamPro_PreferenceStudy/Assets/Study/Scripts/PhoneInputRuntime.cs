using UnityEngine;
using UnityEngine.InputSystem;

namespace PreferenceStudy
{
    // XREAL uses separate phone/glasses activities. Losing Unity window focus must not
    // disable the phone touchscreen while the app continues receiving/rendering data.
    public static class PhoneInputRuntime
    {
#if UNITY_ANDROID && !UNITY_EDITOR
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void Initialize()
        {
            Application.runInBackground = true;
            // Runtime copy: never write the project's Input Settings asset.
            InputSystem.settings = Object.Instantiate(InputSystem.settings);
            Configure(InputSystem.settings);
            foreach (var device in InputSystem.devices)
                if ((device is Touchscreen || device is Mouse) && !device.enabled)
                    InputSystem.EnableDevice(device);
            Debug.Log("[PhoneInput] Initialized; focus=" + Application.isFocused +
                ", background=" + InputSystem.settings.backgroundBehavior);
        }
#endif

        public static void Configure(InputSettings settings)
        {
            settings.backgroundBehavior = InputSettings.BackgroundBehavior.IgnoreFocus;
        }
    }
}
