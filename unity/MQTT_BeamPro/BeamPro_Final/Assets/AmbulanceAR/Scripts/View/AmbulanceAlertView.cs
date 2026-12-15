using TMPro;
using UnityEngine;

namespace AmbulanceAR
{
    public sealed class AmbulanceAlertView : MonoBehaviour
    {
        public GameObject warningRoot;
        public TMP_Text warningText;
        public TMP_Text connectionText;
        public TMP_Text statusText;
        public TMP_Text guidanceText;
        public HudDirectionIcon guidanceIcon;
        [Tooltip("Use Japanese messages for the wearer. Disable to use the original English HUD.")]
        public bool useJapanese = true;
        TMP_FontAsset japaneseFont;
        [Min(0)] public float statusStableSeconds = .75f;
        public Color quietColor = new Color(.55f, .7f, .6f);
        public Color soundColor = new Color(.95f, .92f, .75f);
        public Color sirenColor = new Color(1, .22f, .12f);
        public Color unavailableColor = new Color(.6f, .65f, .7f);
        readonly AcousticStatusFilter filter = new AcousticStatusFilter();
        public AcousticStatus DisplayedStatus => filter.Current;
        [Tooltip("Research debug only: raw DOA / confidence, hidden from wearer by default.")]
        public bool showDebugDetails;

        public void ResetState() => filter.Reset();

        void ApplyJapaneseFont()
        {
            if (!useJapanese) return;
            if (!japaneseFont) japaneseFont = Resources.Load<TMP_FontAsset>("AmbulanceJapaneseHUD");
            if (!japaneseFont) return;
            if (warningText && warningText.font != japaneseFont) warningText.font = japaneseFont;
            if (connectionText && connectionText.font != japaneseFont) connectionText.font = japaneseFont;
            if (statusText && statusText.font != japaneseFont) statusText.font = japaneseFont;
            if (guidanceText && guidanceText.font != japaneseFont) guidanceText.font = japaneseFont;
        }

        public void Present(AmbulanceState state, bool fresh, bool tracked, string connection,
            DirectionCue cue = DirectionCue.None, double now = -1)
        {
            ApplyJapaneseFont();
            connectionText.text = (useJapanese ? HudJapaneseText.Connection(connection) : connection) +
                (tracked ? "" : useJapanese ? " | " + HudJapaneseText.Tracking : " | HEAD TRACKING UNAVAILABLE");
            var status = filter.Update(state, fresh, now < 0 ? ReceiveClock.Now : now, statusStableSeconds);
            bool detected = status == AcousticStatus.Siren;
            warningRoot.SetActive(detected);
            if (statusText)
            {
                statusText.gameObject.SetActive(!detected);
                statusText.text = useJapanese ?
                    (status == AcousticStatus.Quiet ? HudJapaneseText.Quiet : status == AcousticStatus.Sound ? HudJapaneseText.Sound : HudJapaneseText.Unavailable) :
                    (status == AcousticStatus.Quiet ? "SURROUNDINGS QUIET" : status == AcousticStatus.Sound ? "SOUND DETECTED" : "AUDIO STATUS UNAVAILABLE");
                statusText.color = status == AcousticStatus.Quiet ? quietColor :
                    status == AcousticStatus.Sound ? soundColor : unavailableColor;
            }
            if (guidanceText)
            {
                bool guide = detected && tracked && state.doa_deg >= 0 && cue != DirectionCue.None;
                guidanceText.gameObject.SetActive(guide);
                string label = guide ? (useJapanese ? HudJapaneseText.Guidance(cue) : SourceGuidance.Label(cue)) : "";
                guidanceText.text = guidanceIcon ? label.Replace("←", "").Replace("→", "").Replace("↻", "").Trim() : label;
                // Keep the label object active (it owns the icon), but replace rear text with a large ribbon.
                if (guidanceIcon && cue == DirectionCue.Behind) guidanceText.text = "";
                guidanceText.color = sirenColor;
                if (guidanceIcon) guidanceIcon.Present(guide ? cue : DirectionCue.None, sirenColor);
            }
            if (!detected) return;
            warningText.color = sirenColor;
            if (useJapanese)
                warningText.text = "<b>" + HudJapaneseText.Ambulance + "</b>\n<size=65%>" + HudJapaneseText.Siren +
                    (state.doa_deg < 0 ? "\n" + HudJapaneseText.Unknown : !tracked ? "\n" + HudJapaneseText.Tracking :
                        cue == DirectionCue.None ? "\n" + HudJapaneseText.CheckArrow : "") + "</size>";
            else
                warningText.text = "<b>AMBULANCE</b>\n<size=65%>SIREN DETECTED" +
                    (state.doa_deg < 0 ? "  |  DIRECTION UNKNOWN" : !tracked ? "  |  HEAD TRACKING UNAVAILABLE" :
                        cue == DirectionCue.None ? "  |  CHECK ARROW DIRECTION" : "") + "</size>";
            if (showDebugDetails)
                warningText.text += useJapanese ?
                    $"\n<size=55%>{HudJapaneseText.Confidence}: {state.confidence_pct:F1}%  {HudJapaneseText.Doa}: {state.doa_deg:F0}°</size>" :
                    $"\n<size=55%>Confidence: {state.confidence_pct:F1}%  DOA: {state.doa_deg:F0} deg</size>";
        }
    }
}
