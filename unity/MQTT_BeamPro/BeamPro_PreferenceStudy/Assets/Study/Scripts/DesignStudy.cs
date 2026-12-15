using System;
using System.IO;
using TMPro;
using UnityEngine;
using UnityEngine.InputSystem;
namespace PreferenceStudy
{
    public sealed class DesignStudy : MonoBehaviour
    {
        public Camera head;
        public TMP_FontAsset font;
        public Material arrowMaterial;
        public DesignTrials Session {get;private set;}
        public string Error {get;private set;}="";
        ProductionStudyView view;
        void Start()
        {
            try { Session=new DesignTrials(Path.Combine(Application.persistentDataPath,"Preferences")); }
            catch(Exception e) { Error=e.Message; Debug.LogException(e); }
            if(!head) head=Camera.main;
            view=gameObject.AddComponent<ProductionStudyView>();view.Initialize(head,font,arrowMaterial);
            Refresh();gameObject.AddComponent<StudyWifiServer>().study=this;
        }
        void Update()
        {
            var k=Keyboard.current; if(k==null || Session==null || Session.Complete) return;
            if(k.digit1Key.wasPressedThisFrame) Apply("select",0);
            else if(k.digit2Key.wasPressedThisFrame) Apply("select",1);
            else if(k.digit3Key.wasPressedThisFrame) Apply("select",2);
            else if(k.enterKey.wasPressedThisFrame) Apply("confirm",0);
        }
        public string Apply(string action,int choice)
        {
            if(Session==null) return "storage_unavailable";
            try
            {
                if(action=="select") Session.Select(choice);
                else if(action=="confirm") { if(!Session.Confirm()) return "view_all_options_first"; }
                else return "unknown_action";
                Error=""; Refresh(); return "ok";
            }
            catch(Exception e) { Error=e.Message; return "error: "+e.Message; }
        }
        public void Refresh()
        {
            if(view) view.Show(Session);
        }
    }
}
