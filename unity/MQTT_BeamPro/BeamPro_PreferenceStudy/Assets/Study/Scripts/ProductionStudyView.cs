using TMPro;
using UnityEngine;
using UnityEngine.UI;
using PreferenceStudy.Production;
namespace PreferenceStudy
{
    // Baseline geometry, colors and layout from BeamPro_Final's scene and setup.
    // Only the factor under comparison varies. Directions remain simulated.
    public sealed class ProductionStudyView : MonoBehaviour
    {
        public AmbulanceArrowView WorldArrow {get;private set;}
        public HudDirectionIcon CueIcon {get;private set;}
        public TMP_Text Warning {get;private set;}
        public TMP_Text Status {get;private set;}
        public TMP_Text Guidance {get;private set;}
        Camera head;
        TMP_FontAsset font;
        TMP_Text connection;
        RectTransform hud,notice,ambulance;
        StateIcon ambientIcon;
        RearTurnIcon rearTurn;
        float sideRotation;
        Mesh mesh;
        Material material;
        bool frontVisible;
        // 【配置】前方3D矢印の目線からの高さ(m)の既定値。arrow_position 以外の設問ではこの値を使う
        float frontHeight=-.25f;
        readonly Color quiet=new Color(.55f,.7f,.6f),sound=new Color(.95f,.92f,.75f),siren=new Color(1,.22f,.12f);
        public void Initialize(Camera camera,TMP_FontAsset japanese,Material arrowMaterial)
        {
            head=camera;font=japanese;
            // 【配置】HUD全体:カメラの子として、目の前 1.4m・上 0.24m に置く(1単位 = 1mm)
            hud=StudyApp.Rect("Production HUD",head.transform,new Vector2(900,230),Vector2.zero);
            hud.localPosition=new Vector3(0,.24f,1.4f);hud.localScale=Vector3.one*.001f;
            var canvas=hud.gameObject.AddComponent<Canvas>();canvas.renderMode=RenderMode.WorldSpace;canvas.worldCamera=head;
            // 【配置】接続状態テキスト:HUD内 (0, 95)
            connection=Text("Connection",hud,new Vector2(900,45),new Vector2(0,95),20);
            connection.text=HudJapaneseText.Live;connection.color=new Color(.65f,.75f,.8f);
            // 【配置】通知(警告・状態)のまとまり:HUD中央 (0, 0)。設問によって Show() で動かす
            notice=StudyApp.Rect("Notice",hud,new Vector2(900,150),Vector2.zero);
            // 【配置】警告テキスト:通知内 (50, 0)。救急車アイコンの右側
            Warning=Text("Ambulance",notice,new Vector2(820,135),new Vector2(50,0),40);Warning.color=siren;
            Status=Text("Acoustic Status",notice,new Vector2(850,44),Vector2.zero,26);
            // 【配置】救急車アイコン:通知内 (-370, 0)。警告テキストの左側
            ambulance=StudyApp.Rect("Ambulance icon",notice,new Vector2(100,60),new Vector2(-370,0));
            Part("Body",0,0,58,34,Color.white);Part("Cab",37,-4,22,26,Color.white);
            Part("Window",36,0,14,11,Color.black);Part("Light",0,21,18,7,Color.red);
            Part("Cross vertical",0,0,5,20,Color.red);Part("Cross horizontal",0,0,20,5,Color.red);
            Part("Wheel left",-18,-21,13,10,Color.gray);Part("Wheel right",35,-21,13,10,Color.gray);
            // 【配置】環境音の状態アイコン:通知内 (-370, 0)
            ambientIcon=StudyApp.Rect("Ambient comparison icon",notice,new Vector2(60,60),new Vector2(-370,0)).gameObject.AddComponent<StateIcon>();
            ambientIcon.raycastTarget=false;
            // 【配置】方向案内ラベル:HUD内 (0, -82)。警告の下
            Guidance=Text("Source Guidance",hud,new Vector2(850,44),new Vector2(0,-82),30);Guidance.color=siren;
            // 【配置】方向アイコン(左右・後方):案内ラベルの子。左右は ±165、後方は HudDirectionIcon.behindPosition
            CueIcon=StudyApp.Rect("Direction Icon",Guidance.transform,new Vector2(32,32),Vector2.zero).gameObject.AddComponent<HudDirectionIcon>();CueIcon.raycastTarget=false;
            // 【配置】後方の「振り返り」アイコン:案内ラベルの左 (-205, 0)
            rearTurn=StudyApp.Rect("Rear Turn Icon",Guidance.transform,new Vector2(32,32),new Vector2(-205,0)).gameObject.AddComponent<RearTurnIcon>();rearTurn.color=siren;rearTurn.raycastTarget=false;
            var go=new GameObject("Production World Arrow");mesh=AmbulanceArrowView.CreateMesh();go.AddComponent<MeshFilter>().sharedMesh=mesh;
            // Serialized scene reference includes the shader and emission variant in the APK.
            if(!arrowMaterial)throw new System.InvalidOperationException("Arrow material missing. Run Prepare Wi-Fi design comparison before building.");
            material=new Material(arrowMaterial);
            var renderer=go.AddComponent<MeshRenderer>();renderer.sharedMaterial=material;
            WorldArrow=go.AddComponent<AmbulanceArrowView>();WorldArrow.arrowRenderer=renderer;
            var light=new GameObject("Production Arrow Key Light").AddComponent<Light>();light.transform.SetParent(transform);light.type=LightType.Directional;light.intensity=1;light.transform.rotation=Quaternion.Euler(45,-30,0);
        }
        TMP_Text Text(string name,Transform parent,Vector2 size,Vector2 position,float points)
        {
            var t=StudyApp.Rect(name,parent,size,position).gameObject.AddComponent<TextMeshProUGUI>();t.font=font;t.fontSize=points;t.alignment=TextAlignmentOptions.Center;t.raycastTarget=false;return t;
        }
        void Part(string name,float x,float y,float w,float h,Color color)
        {
            var image=StudyApp.Rect(name,ambulance,new Vector2(w,h),new Vector2(x,y)).gameObject.AddComponent<Image>();image.color=color;image.raycastTarget=false;
        }
        public void Show(DesignTrials session)
        {
            frontVisible=false;sideRotation=0;rearTurn.gameObject.SetActive(false);WorldArrow.arrowRenderer.enabled=false;
            Warning.gameObject.SetActive(false);Status.gameObject.SetActive(false);ambulance.gameObject.SetActive(false);ambientIcon.gameObject.SetActive(false);Guidance.gameObject.SetActive(false);
            notice.gameObject.SetActive(true);connection.gameObject.SetActive(true);
            // 【配置】通知の位置を毎回 HUD中央にリセットしてから、設問ごとに上書きする
            notice.anchoredPosition=Vector2.zero;
            if(session==null||session.Complete){Status.gameObject.SetActive(true);Status.color=Color.white;Status.text=session==null?"保存できません":"比較が終わりました";return;}
            var t=session.Current;int c=session.Choice;
            bool isSiren=t.state==AudioScene.Siren;
            bool compareArrow=t.group.StartsWith("arrow_")||t.group=="behind_style"||t.group=="side_style";
            int format=t.group=="format"?c:isSiren?0:2;
            // 【配置・設問 notice_position】通知の位置:c=0 左上 (-180,-40) / c=1 右上 (180,-40) / c=2 下中央 (0,-300)
            if(t.group=="notice_position")notice.anchoredPosition=new[]{new Vector2(-180,-40),new Vector2(180,-40),new Vector2(0,-300)}[c];
            // Keep the warning clear of every candidate position, unchanged across this comparison.
            // 【配置・設問 arrow_position】通知を上 (0, 80) に固定して、矢印の候補位置と重ならないようにする
            if(t.group=="arrow_position")notice.anchoredPosition=new Vector2(0,80);
            // 【配置・設問 format】アイコンのみ (format==1) なら中央 (0,0)、それ以外はテキストの左 (-370,0)
            ambulance.anchoredPosition=format==1?Vector2.zero:new Vector2(-370,0);
            ambientIcon.rectTransform.anchoredPosition=format==1?Vector2.zero:new Vector2(-370,0);
            if(isSiren)
            {
                Warning.gameObject.SetActive(format!=1);ambulance.gameObject.SetActive(format!=2);
                // 【配置】警告テキスト:テキストのみ (format==2) なら中央、それ以外はアイコン分右へ (50,0)。notice_position では幅を 440 に縮める
                Warning.rectTransform.anchoredPosition=new Vector2(format==2?0:50,0);
                Warning.rectTransform.sizeDelta=new Vector2(t.group=="notice_position"?440:820,135);
                // 【配置・設問 notice_position】救急車アイコンを (-180, 0) に寄せる
                if(t.group=="notice_position")ambulance.anchoredPosition=new Vector2(-180,0);
                Warning.text="<b>"+HudJapaneseText.Ambulance+"</b>\n<size=65%>"+HudJapaneseText.Siren+(compareArrow&&t.direction=="front"?"\n"+HudJapaneseText.CheckArrow:"")+"</size>";
            }
            else
            {
                Status.gameObject.SetActive(format!=1);Status.text=t.state==AudioScene.Quiet?HudJapaneseText.Quiet:HudJapaneseText.Sound;Status.color=t.state==AudioScene.Quiet?quiet:sound;
                ambientIcon.gameObject.SetActive(format!=2);ambientIcon.SetState(t.state,Status.color);
                return;
            }
            if(!compareArrow)return;
            if(t.group=="arrow_position"&&t.direction=="front"){notice.gameObject.SetActive(false);connection.gameObject.SetActive(false);}
            // 【大きさ・設問 arrow_size】倍率:c=0 0.65 / c=1 1.0 / c=2 1.35(前方3D矢印は下で別の値)
            float multiplier=t.group=="arrow_size"?new[]{.65f,1f,1.35f}[c]:1;
            if(t.direction=="front" || (t.group=="side_style"&&c==1))
            {
                frontVisible=true;
                // 【大きさ・設問 arrow_size 前方】3D矢印の倍率:0.4 / 0.65 / 1.0
                if(t.group=="arrow_size"&&t.direction=="front")multiplier=new[]{.4f,.65f,1f}[c];
                // 【配置・設問 side_style】中央の3D矢印を 0.65倍にし、視線軸まわりに左 +90° / 右 -90° 回す
                if(t.group=="side_style"){multiplier=.65f;sideRotation=t.direction=="left"?90:-90;}
                WorldArrow.baseScale=multiplier;
                // 【配置・設問 arrow_position 前方】3D矢印の目線からの高さ(m):c=0 upper +0.15 / c=1 center +0.05 / c=2 lower -0.25
                // ※ 35°傾いているので、矢印の先端は中心より約 0.32m(脈動の最大時 0.38m)高くなる
                frontHeight=t.group=="arrow_position"?new[]{.15f,.05f,-.25f}[c]:-.25f;
                RenderArrow();return;
            }
            Guidance.gameObject.SetActive(true);
            var cue=t.direction=="left"?DirectionCue.Left:t.direction=="right"?DirectionCue.Right:DirectionCue.Behind;
            // 【配置】方向案内ラベルの既定位置 (0, -82)
            Guidance.rectTransform.anchoredPosition=new Vector2(0,-82);
            Guidance.text=cue==DirectionCue.Left?HudJapaneseText.Left:cue==DirectionCue.Right?HudJapaneseText.Right:"";
            CueIcon.gameObject.SetActive(true);CueIcon.transform.localScale=Vector3.one;
            CueIcon.Present(cue,siren);
            if(cue==DirectionCue.Behind)
            {
                CueIcon.rectTransform.sizeDelta=new Vector2(300,280)*multiplier;
                // 【配置・設問 arrow_position 後方】後方アイコンのY:c=0 center -150 / c=1 lower -300
                if(t.group=="arrow_position")CueIcon.rectTransform.anchoredPosition=new Vector2(0,c==0?-150:-300);
                if(t.group=="behind_style"&&c==0){CueIcon.gameObject.SetActive(false);rearTurn.gameObject.SetActive(true);Guidance.text=HudJapaneseText.Behind;}
            }
            else
            {
                // Side arrows are fixed-unit geometry in the detector; transform scaling preserves that shape.
                CueIcon.transform.localScale=Vector3.one*multiplier;
                // 【配置・設問 arrow_position 左右】案内ラベル(+左右アイコン)のY:c=0 upper 20 / c=1 center -82 / c=2 lower -220
                if(t.group=="arrow_position")Guidance.rectTransform.anchoredPosition=new Vector2(0,new[]{20f,-82f,-220f}[c]);
            }
        }
        void LateUpdate(){RenderArrow();}
        void RenderArrow()
        {
            if(!WorldArrow)return;
            // 【配置】前方3D矢印:視線の水平方向に置く(頭のピッチは無視)。距離・傾きは AmbulanceArrowView (radius 1.8m, tilt 35°)
            var direction=Vector3.ProjectOnPlane(head.transform.forward,Vector3.up).normalized;
            if(direction.sqrMagnitude<.01f)direction=Vector3.forward;
            WorldArrow.heightOffset=frontHeight;
            // 【配置】位置 = 頭の位置 + 方向×radius + 上方向×heightOffset(AmbulanceArrowView.cs の Present)
            WorldArrow.Present(frontVisible,head.transform.position,direction,90,Time.time);
            if(frontVisible&&sideRotation!=0)WorldArrow.transform.rotation=Quaternion.AngleAxis(sideRotation,head.transform.forward)*WorldArrow.transform.rotation;
        }
        void OnDestroy(){if(hud)Destroy(hud.gameObject);if(WorldArrow)Destroy(WorldArrow.gameObject);if(mesh)Destroy(mesh);if(material)Destroy(material);}
    }
}
