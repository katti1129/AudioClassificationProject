using System;
using System.IO;
using System.Linq;
using TMPro;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEditor.Build.Reporting;
using UnityEngine;
using Unity.XR.XREAL;
namespace PreferenceStudy.Editor
{
    public static class DesignStudySetup
    {
        public const string Scene="Assets/Study/Scenes/DesignStudyScene.unity";
        [MenuItem("AR Preference Study/4. Prepare Wi-Fi design comparison")]
        public static void Prepare()
        {
            StudyProjectSetup.Prepare();
            const string fp="Assets/Study/Resources/ProductionDesignJapanese.asset";
            var font=AssetDatabase.LoadAssetAtPath<TMP_FontAsset>(fp);
            if(!font)
            {
                var source=AssetDatabase.LoadAssetAtPath<Font>("Assets/Study/Fonts/NotoSansCJKjp-Medium.otf");
                font=TMP_FontAsset.CreateFontAsset(source,64,8,UnityEngine.TextCore.LowLevel.GlyphRenderMode.SDFAA,2048,2048);
                string chars=new string(Enumerable.Range(32,95).Select(x=>(char)x).ToArray())+PreferenceStudy.Production.HudJapaneseText.Characters+"比較が終わりました保存できません";
                if(!font.TryAddCharacters(chars,out string missing)) throw new Exception(missing);
                font.atlasPopulationMode=AtlasPopulationMode.Static;AssetDatabase.CreateAsset(font,fp);
                AssetDatabase.AddObjectToAsset(font.material,font);foreach(var texture in font.atlasTextures)AssetDatabase.AddObjectToAsset(texture,font);
            }
            var scene=EditorSceneManager.OpenScene(File.Exists(Scene)?Scene:StudyProjectSetup.ScenePath);
            var old=UnityEngine.Object.FindFirstObjectByType<StudyApp>(); if(old) UnityEngine.Object.DestroyImmediate(old.gameObject);
            var app=UnityEngine.Object.FindFirstObjectByType<DesignStudy>();if(!app)app=new GameObject("Wi-Fi Design Study").AddComponent<DesignStudy>();
            const string materialPath="Assets/Study/Resources/ProductionArrow.mat";
            var material=AssetDatabase.LoadAssetAtPath<Material>(materialPath);
            if(!material)
            {
                var shader=Shader.Find("Universal Render Pipeline/Lit");
                if(!shader)throw new Exception("URP Lit shader is missing in the project.");
                material=new Material(shader){name="Production Arrow Emissive"};
                material.EnableKeyword("_EMISSION");material.SetColor("_EmissionColor",Color.red*.5f);material.SetFloat("_Smoothness",.45f);
                AssetDatabase.CreateAsset(material,materialPath);
            }
            material.globalIlluminationFlags=MaterialGlobalIlluminationFlags.BakedEmissive;
            material.SetColor("_EmissionColor",Color.red*.5f);
            material.EnableKeyword("_EMISSION");
            EditorUtility.SetDirty(material);
            app.head=Camera.main;app.font=font;app.arrowMaterial=material;EditorSceneManager.SaveScene(scene,Scene);
#if UNITY_ANDROID
            var settings=AssetDatabase.LoadAssetAtPath<XREALSettings>("Assets/Study/Settings/XREALSettings.asset");
            settings.VirtualController=AssetDatabase.LoadAssetAtPath<GameObject>("Packages/com.xreal.xr/Runtime/Prefabs/XREALVirtualController.prefab");EditorUtility.SetDirty(settings);
#endif
            EditorBuildSettings.scenes=new[]{new EditorBuildSettingsScene(Scene,true)};AssetDatabase.SaveAssets();
        }
        [MenuItem("AR Preference Study/5. Build Wi-Fi design comparison APK")]
        public static void Build()
        {
            Prepare();Directory.CreateDirectory("Builds");Directory.CreateDirectory("Artifacts");
            var r=BuildPipeline.BuildPlayer(new BuildPlayerOptions{scenes=new[]{Scene},locationPathName="Builds/ARDesignStudy-Wifi.apk",target=BuildTarget.Android,options=BuildOptions.Development});
            File.WriteAllText("Artifacts/design-build-result.txt",$"{r.summary.result}\nErrors: {r.summary.totalErrors}\nWarnings: {r.summary.totalWarnings}");
            if(r.summary.result!=BuildResult.Succeeded)throw new Exception("Build failed");
        }
    }
}
