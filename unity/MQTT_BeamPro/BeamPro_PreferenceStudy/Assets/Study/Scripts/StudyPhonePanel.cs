using TMPro;
using UnityEngine;
using UnityEngine.UI;
namespace PreferenceStudy
{
    // Persistent OnClick callbacks on the custom Virtual Controller prefab.
    public sealed class StudyPhonePanel : MonoBehaviour
    {
        public TMP_Text heading, message;
        public Button[] choices;
        public Button confirm;
        StudyApp app;
        bool ordered;
        void Start() { BindApp(); }
        void BindApp()
        {
            if (!app) app=FindFirstObjectByType<StudyApp>();
            if (!app || !app.Ready || ordered) return;
            for(int position=0;position<3;position++)
                ((RectTransform)choices[app.Session.Order[position]].transform).anchoredPosition=new Vector2(0,125-position*85);
            ordered=true;
            Debug.Log("[StudyInput] Prefab UI ready; focus="+Application.isFocused);
        }
        public void SelectIconAndText() { Select(0); }
        public void SelectIcon() { Select(1); }
        public void SelectText() { Select(2); }
        void Select(int condition)
        {
            BindApp(); Debug.Log("[StudyInput] OnClick condition="+condition);
            if(app) app.Select(condition);
            Refresh();
        }
        public void ConfirmAnswer()
        {
            BindApp(); Debug.Log("[StudyInput] OnClick confirm; ready="+(app && app.Ready && app.Session.CanConfirm));
            if(app) app.Confirm();
            Refresh();
        }
        void Refresh()
        {
            if (!app || !heading) return;
            if (!app.Ready) { heading.text="保存先を確認してください"; message.text=app.Message; confirm.interactable=false; return; }
            var s=app.Session;
            heading.text=s.Complete ? "回答を保存しました" : ((int)s.State+1)+" / 4　"+StudySession.Labels[(int)s.State];
            for(int i=0;i<choices.Length;i++)
            {
                choices[i].interactable=!s.Complete;
                var colors=choices[i].colors; colors.normalColor=(int)s.Condition==i ? new Color(.06f,.48f,.5f) : new Color(.15f,.2f,.26f);
                colors.highlightedColor=colors.normalColor*1.2f; colors.pressedColor=colors.normalColor*.7f; choices[i].colors=colors;
            }
            confirm.interactable=s.CanConfirm;
            var c=confirm.colors; c.normalColor=new Color(.14f,.43f,.25f); c.disabledColor=new Color(.16f,.17f,.19f); confirm.colors=c;
            message.text=s.Complete ? "終了です。アプリを閉じてください" : !s.CanConfirm ? "すべての表示を確認すると回答できます" : app.Message.Length>0 ? app.Message : "選択中の表示で回答を保存します";
        }

        void LateUpdate() { BindApp(); Refresh(); }
    }
}
