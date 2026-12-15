using System;
using System.IO;
using System.Linq;
using TMPro;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEditor.XR.Management;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.XR;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.UI;
using UnityEngine.XR.Management;
using Unity.XR.CoreUtils;
using Unity.XR.XREAL;

namespace PreferenceStudy.Editor
{
    public static class StudyProjectSetup
    {
        public const string Root = "Assets/Study";
        public const string ScenePath = Root + "/Scenes/PreferenceStudyScene.unity";

        [MenuItem("AR Preference Study/1. Configure Android and XREAL")]
        public static void Configure()
        {
            foreach (string folder in new[] { "Scenes", "Prefabs", "Materials", "Settings" }) Directory.CreateDirectory(Root + "/" + folder);
            AssetDatabase.Refresh();
            // This project creates its own UI actions and does not use the detection project's action asset.
            EditorBuildSettings.RemoveConfigObject("com.unity.input.settings.actions");
            PlayerSettings.SetApplicationIdentifier(NamedBuildTarget.Android, "jp.research.ambulancear.preference");
            PlayerSettings.productName = "AR Preference Study";
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            PlayerSettings.Android.forceInternetPermission = false;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.OpenGLES3 });
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
            PlayerSettings.SetMobileMTRendering(NamedBuildTarget.Android, false);
            PlayerSettings.runInBackground = true;
            QualitySettings.vSyncCount = 0;

            // These are optional Multi Resume AARs. The SDK's build processor copies
            // the matching Unity variant into Assets only when that feature is on.
            // Disable direct package imports to avoid duplicate classes/launchers.
            foreach (string name in new[] { "nractivitylife-release", "nractivitylife_6-release" })
            {
                string path = "Packages/com.xreal.xr/Runtime/Plugins/Android/" + name + ".aar";
                var plugin = AssetImporter.GetAtPath(path) as PluginImporter;
                if (!plugin) throw new BuildFailedException("Missing XREAL activity plugin: " + path);
                bool enabled = false;
                if (plugin.GetCompatibleWithAnyPlatform() || plugin.GetCompatibleWithEditor()
                    || plugin.GetCompatibleWithPlatform(BuildTarget.Android) != enabled)
                {
                    plugin.SetCompatibleWithAnyPlatform(false);
                    plugin.SetCompatibleWithEditor(false);
                    plugin.SetCompatibleWithPlatform(BuildTarget.Android, enabled);
                    plugin.SaveAndReimport();
                }
            }

            var perTarget = AssetDatabase.LoadAssetAtPath<XRGeneralSettingsPerBuildTarget>(Root + "/Settings/XRGeneralSettings.asset");
            if (!perTarget)
            {
                perTarget = ScriptableObject.CreateInstance<XRGeneralSettingsPerBuildTarget>();
                AssetDatabase.CreateAsset(perTarget, Root + "/Settings/XRGeneralSettings.asset");
            }
            EditorBuildSettings.AddConfigObject(XRGeneralSettings.k_SettingsKey, perTarget, true);
            if (!perTarget.HasManagerSettingsForBuildTarget(BuildTargetGroup.Android))
                perTarget.CreateDefaultManagerSettingsForBuildTarget(BuildTargetGroup.Android);
            var general = perTarget.SettingsForBuildTarget(BuildTargetGroup.Android);
            general.InitManagerOnStart = true;
            var manager = perTarget.ManagerSettingsForBuildTarget(BuildTargetGroup.Android);
            manager.automaticLoading = manager.automaticRunning = true;
            var loader = AssetDatabase.LoadAssetAtPath<XREALXRLoader>(Root + "/Settings/XREALLoader.asset");
            if (!loader) { loader = ScriptableObject.CreateInstance<XREALXRLoader>(); AssetDatabase.CreateAsset(loader, Root + "/Settings/XREALLoader.asset"); }
            manager.TrySetLoaders(new System.Collections.Generic.List<XRLoader> { loader });
            var settings = AssetDatabase.LoadAssetAtPath<XREALSettings>(Root + "/Settings/XREALSettings.asset");
            if (!settings) { settings = ScriptableObject.CreateInstance<XREALSettings>(); AssetDatabase.CreateAsset(settings, Root + "/Settings/XREALSettings.asset"); }
            settings.InitialTrackingType = TrackingType.MODE_6DOF;
            settings.SupportDevices = new System.Collections.Generic.List<XREALDeviceCategory> { XREALDeviceCategory.XREAL_DEVICE_CATEGORY_REALITY };
            settings.StereoRendering = StereoRenderingMode.SinglePassInstanced;
#if UNITY_ANDROID
            settings.InitialInputSource = InputSource.Controller;
            settings.VirtualController = AssetDatabase.LoadAssetAtPath<GameObject>(
                StudyControllerSetup.PrefabPath);
            settings.SupportMultiResume = false;
            settings.AddtionalPermissions = new System.Collections.Generic.List<string> { "INTERNET", "CAMERA" };
#endif
            EditorBuildSettings.AddConfigObject(XREALSettings.k_SettingsKey, settings, true);
            foreach (var asset in new UnityEngine.Object[] { perTarget, general, manager, settings }) EditorUtility.SetDirty(asset);
            AssetDatabase.SaveAssets();
        }


        [MenuItem("AR Preference Study/2. Prepare scene and Japanese font")]
        public static void Prepare()
        {
            Configure();
            PrepareFont();
            StudyControllerSetup.Prepare();
            Configure();
            if (!File.Exists(ScenePath))
            {
                var scene=EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                var origin=new GameObject("XR Origin").AddComponent<XROrigin>();
                var floor=new GameObject("Camera Offset"); floor.transform.SetParent(origin.transform,false);
                var head=new GameObject("Main Camera"); head.tag="MainCamera"; head.transform.SetParent(floor.transform,false);
                var camera=head.AddComponent<Camera>(); camera.clearFlags=CameraClearFlags.SolidColor; camera.backgroundColor=Color.black;
                camera.nearClipPlane=.05f; camera.farClipPlane=100;
                // Phone UI is layer 5 and must never appear on the glasses.
                camera.cullingMask=~(1<<5);
                camera.GetUniversalAdditionalCameraData().renderPostProcessing=false;
                origin.Camera=camera; origin.Origin=origin.gameObject; origin.CameraFloorOffsetObject=floor;
                origin.RequestedTrackingOriginMode=XROrigin.TrackingOriginMode.Device; origin.CameraYOffset=0;
                var driver=head.AddComponent<TrackedPoseDriver>();
                driver.positionInput=new InputActionProperty(new InputAction("Head Position",InputActionType.Value,"<XRHMD>/centerEyePosition",expectedControlType:"Vector3"));
                driver.rotationInput=new InputActionProperty(new InputAction("Head Rotation",InputActionType.Value,"<XRHMD>/centerEyeRotation",expectedControlType:"Quaternion"));
                driver.trackingStateInput=new InputActionProperty(new InputAction("Head Tracking",InputActionType.Value,"<XRHMD>/trackingState",expectedControlType:"Integer"));
                var study=new GameObject("Offline Preference Study").AddComponent<StudyApp>(); study.headCamera=camera;
                study.font=AssetDatabase.LoadAssetAtPath<TMP_FontAsset>(Root+"/Resources/StudyJapanese.asset");
                EditorSceneManager.SaveScene(scene,ScenePath);
            }
            var existing=EditorSceneManager.OpenScene(ScenePath);
            var app=UnityEngine.Object.FindFirstObjectByType<StudyApp>();
            app.phoneControllerPrefab=AssetDatabase.LoadAssetAtPath<GameObject>(StudyControllerSetup.PrefabPath);
            EditorUtility.SetDirty(app); EditorSceneManager.SaveScene(existing);
            EditorBuildSettings.scenes=new[]{new EditorBuildSettingsScene(ScenePath,true)};
            AssetDatabase.SaveAssets();
            Debug.Log("PREFERENCE_STUDY_READY");
        }
        static void PrepareFont()
        {
            string path=Root+"/Resources/StudyJapanese.asset";
            string corpus=new string(Enumerable.Range(32,95).Select(c=>(char)c).ToArray()) + "↑";
            foreach(var name in new[]{"StudyApp.cs","StudySession.cs","StudyPhonePanel.cs","StateIcon.cs"}) corpus+=File.ReadAllText(Root+"/Scripts/"+name);
            corpus=new string(corpus.Where(c=>!char.IsControl(c)).Distinct().ToArray());
            var font=AssetDatabase.LoadAssetAtPath<TMP_FontAsset>(path);
            if(!font)
            {
                var source=AssetDatabase.LoadAssetAtPath<Font>(Root+"/Fonts/NotoSansCJKjp-Medium.otf");
                font=TMP_FontAsset.CreateFontAsset(source,64,8,UnityEngine.TextCore.LowLevel.GlyphRenderMode.SDFAA,2048,2048);
                if(!font.TryAddCharacters(corpus,out string missing)) throw new Exception("Missing font glyphs: "+missing);
                font.atlasPopulationMode=AtlasPopulationMode.Static; AssetDatabase.CreateAsset(font,path);
                AssetDatabase.AddObjectToAsset(font.material,font);
                foreach(var texture in font.atlasTextures) AssetDatabase.AddObjectToAsset(texture,font);
            }
            if(!font.HasCharacters(corpus,out uint[] absent)) throw new Exception("Incomplete font: "+string.Join(",",absent));
            EditorUtility.SetDirty(font); AssetDatabase.SaveAssets();
        }
        [MenuItem("AR Preference Study/3. Build Beam Pro APK")]
        public static void BuildApk()
        {
            Prepare(); Directory.CreateDirectory("Builds"); Directory.CreateDirectory("Artifacts");
            var result=BuildPipeline.BuildPlayer(new BuildPlayerOptions{scenes=new[]{ScenePath},locationPathName="Builds/ARPreferenceStudy.apk",target=BuildTarget.Android,options=BuildOptions.Development});
            File.WriteAllText("Artifacts/build-result.txt",$"{result.summary.result}\nErrors: {result.summary.totalErrors}\nWarnings: {result.summary.totalWarnings}\nBytes: {result.summary.totalSize}\n");
            if(result.summary.result!=BuildResult.Succeeded) throw new BuildFailedException("Preference study build failed");
        }
    }
}
