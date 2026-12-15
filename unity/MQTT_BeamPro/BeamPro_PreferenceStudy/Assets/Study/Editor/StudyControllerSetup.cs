using System.Linq;
using TMPro;
using UnityEditor;
using UnityEditor.Events;
using UnityEngine;
using UnityEngine.Events;
using UnityEngine.Rendering.Universal;
using UnityEngine.UI;

namespace PreferenceStudy.Editor
{
    public static class StudyControllerSetup
    {
        public const string PrefabPath="Assets/Study/Prefabs/StudyVirtualController.prefab";
        public static void Prepare()
        {
            if(AssetDatabase.LoadAssetAtPath<GameObject>(PrefabPath))
            {
                var existing=PrefabUtility.LoadPrefabContents(PrefabPath);
                try { DisableEditorLayout(existing); PrefabUtility.SaveAsPrefabAsset(existing,PrefabPath); }
                finally { PrefabUtility.UnloadPrefabContents(existing); }
                return;
            }
            var root=PrefabUtility.LoadPrefabContents("Packages/com.xreal.xr/Runtime/Prefabs/XREALVirtualController.prefab");
            try
            {
                root.name="StudyVirtualController";
                DisableEditorLayout(root);
                var buttons=root.GetComponentsInChildren<Transform>(true).Single(t=>t.name=="Buttons");
                var trigger=(RectTransform)buttons.Find("Trigger");
                // Keep SDK buttons intact. The custom UI is the LAST sibling, above the trigger.
                var rect=StudyApp.Rect("Study pad",buttons,trigger.sizeDelta,trigger.anchoredPosition);
                rect.anchorMin=trigger.anchorMin; rect.anchorMax=trigger.anchorMax; rect.pivot=trigger.pivot;
                rect.anchoredPosition3D=trigger.anchoredPosition3D; rect.localScale=trigger.localScale;
                rect.localRotation=trigger.localRotation; rect.SetAsLastSibling();
                rect.gameObject.AddComponent<Image>().color=new Color(.035f,.05f,.07f);
                var manager=rect.gameObject.AddComponent<StudyPhonePanel>();
                var font=AssetDatabase.LoadAssetAtPath<TMP_FontAsset>("Assets/Study/Resources/StudyJapanese.asset");
                TMP_Text Label(string name,Transform parent,Vector2 size,Vector2 pos,float points,string value)
                {
                    var text=StudyApp.Rect(name,parent,size,pos).gameObject.AddComponent<TextMeshProUGUI>();
                    text.font=font; text.fontSize=points; text.alignment=TextAlignmentOptions.Center;
                    text.text=value; text.richText=false; text.raycastTarget=false; return text;
                }
                Button MakeButton(string name,float y,string caption,UnityAction callback)
                {
                    var r=StudyApp.Rect(name,rect,new Vector2(495,71),new Vector2(0,y));
                    var img=r.gameObject.AddComponent<Image>();
                    var b=r.gameObject.AddComponent<Button>(); b.targetGraphic=img;
                    var nav=b.navigation; nav.mode=Navigation.Mode.None; b.navigation=nav;
                    Label(name+" Label",r,new Vector2(480,65),Vector2.zero,27,caption);
                    UnityEventTools.AddPersistentListener(b.onClick,callback);
                    return b;
                }
                manager.heading=Label("Heading",rect,new Vector2(530,50),new Vector2(0,235),26,"");
                Label("Instruction",rect,new Vector2(530,45),new Vector2(0,188),21,"３つを比べて好みの表示を選択");
                manager.choices=new[]{
                    MakeButton("Choice 0",125,StudySession.Conditions[0],manager.SelectIconAndText),
                    MakeButton("Choice 1",40,StudySession.Conditions[1],manager.SelectIcon),
                    MakeButton("Choice 2",-45,StudySession.Conditions[2],manager.SelectText)};
                manager.confirm=MakeButton("Confirm",-137,"この表示を選んで次へ",manager.ConfirmAnswer);
                manager.message=Label("Feedback",rect,new Vector2(520,78),new Vector2(0,-224),20,"");
                var camera=root.GetComponentInChildren<Camera>(true);
                camera.stereoTargetEye=StereoTargetEyeMask.None;
                camera.GetUniversalAdditionalCameraData().allowXRRendering=false;
                camera.gameObject.SetActive(true);
                foreach(var canvas in root.GetComponentsInChildren<Canvas>(true))
                { canvas.renderMode=RenderMode.ScreenSpaceCamera; canvas.worldCamera=camera; }
                PrefabUtility.SaveAsPrefabAsset(root,PrefabPath);
            }
            finally { PrefabUtility.UnloadPrefabContents(root); }
        }
        static void DisableEditorLayout(GameObject root)
        {
            // SDK 3.0's Editor-only layout mixes pixel/world units in ScreenSpaceCamera.
            // Keep the actual phone layout in Editor too; this component has no Android behavior.
            foreach(var layout in root.GetComponentsInChildren<Unity.XR.XREAL.XREALControllerLayout>(true)) layout.enabled=false;
        }
    }
}
