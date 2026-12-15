using System;
using System.IO;
using TMPro;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.UI;
using UnityEngine.InputSystem;
using UnityEngine.UI;

namespace PreferenceStudy
{
    // Handle shortcut keys before EventSystem Submit; the frame guard prevents double actions.
    [DefaultExecutionOrder(-100)]
    public sealed class StudyApp : MonoBehaviour
    {
        [Tooltip("0–5: condition order. Increment between participants to balance presentation order.")]
        [Range(0,5)] public int orderIndex;
        public Camera headCamera;
        public GameObject phoneControllerPrefab;
        public bool keyboardControls = true;
        public TMP_FontAsset font;
        [Range(.8f,3)] public float hudDistance = 1.4f;
        public Color quietColor = new Color(.55f,.76f,.63f);
        public Color soundColor = new Color(1,.87f,.52f);
        public Color sirenColor = new Color(1,.43f,.12f);
        public Color unavailableColor = new Color(.64f,.68f,.72f);
        public StudySession Session { get; private set; }
        public string Message { get; private set; } = "";
        public bool Ready => Session != null;
        StateIcon icon;
        TMP_Text stateText, instruction, commonArrow;
        RectTransform display;
        int lastActionFrame = -1;
        double lastConfirm = -10;
        EventSystem studyEvents;
        bool originalNavigation;

        void Start()
        {
            if (!EventSystem.current)
            {
                var events = new GameObject("Study Input", typeof(EventSystem), typeof(InputSystemUIInputModule));
                events.GetComponent<InputSystemUIInputModule>().AssignDefaultActions();
            }
            studyEvents=EventSystem.current;
            originalNavigation=studyEvents.sendNavigationEvents;
            studyEvents.sendNavigationEvents=originalNavigation && !keyboardControls;
            if (!headCamera) headCamera = Camera.main;
            font = font ? font : Resources.Load<TMP_FontAsset>("StudyJapanese");
            BuildHud();
            NewSession();
#if UNITY_EDITOR
            // Android uses XREALSettings; Editor instantiates the same prefab for testing.
            if (!FindFirstObjectByType<StudyPhonePanel>() && phoneControllerPrefab)
            {
                var controller=Instantiate(phoneControllerPrefab);
                var phoneCamera=controller.GetComponentInChildren<Camera>(true);
                // Keep the simulated glasses view visible while showing the phone preview in a corner.
                if(phoneCamera) { phoneCamera.rect=new Rect(.75f,0,.25f,.6f); phoneCamera.depth=10; }
            }
#endif
        }

        public void NewSession()
        {
            try { Session = new StudySession(Path.Combine(Application.persistentDataPath,"Preferences"), orderIndex); Message = ""; }
            catch (Exception ex) { Message = "保存できません。空き容量を確認してください"; Debug.LogException(ex); }
            Refresh();
        }

        void Update()
        {
            if(studyEvents) studyEvents.sendNavigationEvents=originalNavigation && !keyboardControls;
            var keyboard=Keyboard.current;
            if (!keyboardControls || keyboard==null || !Ready || Session.Complete) return;
            // One action per press. Selecting a condition takes priority over submitting an answer.
            if (keyboard.digit1Key.wasPressedThisFrame || keyboard.numpad1Key.wasPressedThisFrame) Select(0);
            else if (keyboard.digit2Key.wasPressedThisFrame || keyboard.numpad2Key.wasPressedThisFrame) Select(1);
            else if (keyboard.digit3Key.wasPressedThisFrame || keyboard.numpad3Key.wasPressedThisFrame) Select(2);
            else if (keyboard.enterKey.wasPressedThisFrame || keyboard.numpadEnterKey.wasPressedThisFrame) Confirm();
        }

        void OnDestroy()
        {
            if(studyEvents) studyEvents.sendNavigationEvents=originalNavigation;
        }

        public void Select(int value)
        {
            if (!Ready || Session.Complete || lastActionFrame == Time.frameCount) return;
            lastActionFrame = Time.frameCount;
            Session.Preview((DisplayCondition)value); Message = ""; Refresh();
        }

        public void Confirm()
        {
            if (!Ready || !Session.CanConfirm || lastActionFrame == Time.frameCount || Time.unscaledTimeAsDouble-lastConfirm < .5) return;
            lastActionFrame = Time.frameCount; lastConfirm = Time.unscaledTimeAsDouble;
            try { Session.Confirm(); Message = Session.Complete ? "回答を保存しました" : "回答を保存しました。次の場面です"; }
            catch (Exception ex) { Message = "保存できません。空き容量を確認してください"; Debug.LogException(ex); }
            Refresh();
        }

        void BuildHud()
        {
            display = Rect("Comparison HUD", headCamera.transform, new Vector2(820,360), Vector2.zero);
            display.gameObject.layer = 0; display.localPosition = new Vector3(0,0,hudDistance);
            display.localScale = Vector3.one * .001f;
            var canvas = display.gameObject.AddComponent<Canvas>(); canvas.renderMode=RenderMode.WorldSpace; canvas.worldCamera=headCamera;
            icon = Rect("State pictogram",display,new Vector2(145,145),new Vector2(0,30)).gameObject.AddComponent<StateIcon>();
            icon.raycastTarget=false;
            stateText = Label("State text",display,new Vector2(700,65),new Vector2(0,-70),42,"");
            instruction = Label("Study instruction",display,new Vector2(800,80),new Vector2(0,150),22,"表示比較・模擬表示");
            instruction.color=new Color(.6f,.65f,.7f);
            // Direction cue is held constant across all three conditions.
            commonArrow = Label("Common direction cue",display,new Vector2(150,70),new Vector2(0,-150),62,"↑");
        }

        public void Refresh()
        {
            if (!display) return;
            if (!Ready || Session.Complete)
            {
                icon.gameObject.SetActive(false); commonArrow.gameObject.SetActive(false);
                stateText.gameObject.SetActive(true); stateText.text=Ready ? "比較が終わりました" : "保存先を確認してください";
                stateText.color=Color.white; return;
            }
            var state=Session.State; var condition=Session.Condition;
            Color tint = state == AudioScene.Quiet ? quietColor : state == AudioScene.Sound ? soundColor : state == AudioScene.Siren ? sirenColor : unavailableColor;
            icon.SetState(state,tint); icon.gameObject.SetActive(condition != DisplayCondition.Text);
            stateText.gameObject.SetActive(condition != DisplayCondition.Icon);
            stateText.text=StudySession.Labels[(int)state]; stateText.color=tint;
            stateText.rectTransform.anchoredPosition = new Vector2(0,condition==DisplayCondition.Text ? 30 : -70);
            commonArrow.color=tint; commonArrow.gameObject.SetActive(state==AudioScene.Siren);
        }

        public static RectTransform Rect(string name,Transform parent,Vector2 size,Vector2 pos)
        {
            var rect=new GameObject(name,typeof(RectTransform)).GetComponent<RectTransform>();
            rect.SetParent(parent,false); rect.gameObject.layer=parent.gameObject.layer;
            rect.sizeDelta=size; rect.anchoredPosition=pos; return rect;
        }
        public TMP_Text Label(string name,Transform parent,Vector2 size,Vector2 pos,float points,string value)
        {
            var t=Rect(name,parent,size,pos).gameObject.AddComponent<TextMeshProUGUI>();
            t.font=font; t.fontSize=points; t.alignment=TextAlignmentOptions.Center; t.text=value;
            t.richText=false; t.raycastTarget=false; return t;
        }
    }
}
