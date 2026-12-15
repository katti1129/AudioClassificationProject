using NUnit.Framework;
using TMPro;
using UnityEngine;

namespace AmbulanceAR.Tests
{
    public class JapaneseHudTests
    {
        GameObject root;
        AmbulanceAlertView view;
        [SetUp]
        public void Setup()
        {
            root = new GameObject("Japanese HUD test");
            view = root.AddComponent<AmbulanceAlertView>();
            TMP_Text Text(string name)
            {
                var text = new GameObject(name).AddComponent<TextMeshPro>();
                text.transform.SetParent(root.transform); return text;
            }
            view.warningText = Text("Warning"); view.warningRoot = view.warningText.gameObject;
            view.statusText = Text("Status"); view.connectionText = Text("Connection"); view.guidanceText = Text("Guidance");
        }
        [TearDown] public void Cleanup() => Object.DestroyImmediate(root);
        static AmbulanceState State(string name, float doa = 270) =>
            new AmbulanceState { class_name = name, detected = name == "siren", doa_deg = doa, confidence_pct = 98 };

        [TestCase("silence", "周囲は静かです")]
        [TestCase("other", "周囲で音を検知しています")]
        public void AmbientLabelsAreJapanese(string name, string expected)
        {
            view.Present(State(name), true, true, "MQTT: live", now: 0);
            view.Present(State(name), true, true, "MQTT: live", now: 1);
            Assert.AreEqual(expected, view.statusText.text);
            Assert.AreEqual(HudJapaneseText.Live, view.connectionText.text);
            Assert.False(view.warningRoot.activeSelf);
        }

        [TestCase(DirectionCue.None, "矢印の方向を確認してください")]
        [TestCase(DirectionCue.Left, "左を向いてください")]
        [TestCase(DirectionCue.Right, "右を向いてください")]
        public void SirenAndGuidanceAreJapanese(DirectionCue cue, string expected)
        {
            view.Present(State("siren"), true, true, "MQTT: live", cue, 0);
            Assert.That(view.warningText.text, Does.Contain("救急車").And.Contain("サイレンを検知しました"));
            Assert.That(cue == DirectionCue.None ? view.warningText.text : view.guidanceText.text, Does.Contain(expected));
            Assert.True(view.warningRoot.activeSelf);
        }

        [Test]
        public void UnknownTrackingLossAndStaleHaveJapaneseMessages()
        {
            view.Present(State("siren", -1), true, true, "MQTT: live", now: 0);
            Assert.That(view.warningText.text, Does.Contain(HudJapaneseText.Unknown));
            Assert.False(view.guidanceText.gameObject.activeSelf);
            view.Present(State("siren"), true, false, "MQTT: live", now: .1);
            Assert.That(view.warningText.text, Does.Contain(HudJapaneseText.Tracking));
            view.Present(State("siren"), false, true, "MQTT: STALE / waiting", now: 2);
            Assert.AreEqual(HudJapaneseText.Unavailable, view.statusText.text);
            Assert.AreEqual(HudJapaneseText.Waiting, view.connectionText.text);
            Assert.False(view.warningRoot.activeSelf);
        }

        [Test]
        public void BundledStaticFontContainsEveryJapaneseMessage()
        {
            var font = Resources.Load<TMP_FontAsset>("AmbulanceJapaneseHUD");
            Assert.NotNull(font, "Build the bundled Japanese font before running the app");
            Assert.AreEqual(AtlasPopulationMode.Static, font.atlasPopulationMode);
            Assert.True(font.HasCharacters(HudJapaneseText.Characters, out uint[] missing), "Some Japanese HUD glyphs are missing");
            view.Present(State("siren"), true, true, "MQTT: live", now: 0);
            Assert.AreEqual(font, view.warningText.font);
            Assert.AreEqual(font, view.connectionText.font);
            Assert.AreEqual(font, view.guidanceText.font);
            Assert.AreEqual(font, view.statusText.font);
        }
    }
}
