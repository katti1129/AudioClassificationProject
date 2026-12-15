using System;
using System.IO;
using System.Linq;
using TMPro;
using UnityEditor;
using UnityEngine;
using UnityEngine.TextCore.LowLevel;

namespace AmbulanceAR.Editor
{
    public static class JapaneseHudFontSetup
    {
        public const string FontPath = "Assets/AmbulanceAR/Resources/AmbulanceJapaneseHUD.asset";

        [MenuItem("Ambulance AR/Prepare Japanese HUD font")]
        public static void Prepare()
        {
            AssetDatabase.Refresh();
            var font = AssetDatabase.LoadAssetAtPath<TMP_FontAsset>(FontPath);
            string characters = new string(Enumerable.Range(32, 95).Select(c => (char)c).ToArray()) + HudJapaneseText.Characters;
            if (!font)
            {
                var source = AssetDatabase.LoadAssetAtPath<Font>("Assets/AmbulanceAR/Fonts/NotoSansCJKjp-Medium.otf");
                if (!source) throw new InvalidOperationException("Japanese font source is missing");
                font = TMP_FontAsset.CreateFontAsset(source, 64, 8, GlyphRenderMode.SDFAA, 2048, 2048);
                font.name = "Ambulance Japanese HUD";
                if (!font.TryAddCharacters(characters, out string missing))
                    throw new InvalidOperationException("Japanese HUD glyphs missing: " + missing);
                font.atlasPopulationMode = AtlasPopulationMode.Static;
                Directory.CreateDirectory(Path.GetDirectoryName(FontPath));
                AssetDatabase.CreateAsset(font, FontPath);
                AssetDatabase.AddObjectToAsset(font.material, font);
                foreach (var texture in font.atlasTextures) AssetDatabase.AddObjectToAsset(texture, font);
                EditorUtility.SetDirty(font);
                AssetDatabase.SaveAssets();
            }
            if (!font.HasCharacters(characters, out uint[] absent))
                throw new InvalidOperationException("Japanese HUD atlas is incomplete: " + string.Join(",", absent));
            Debug.Log("JAPANESE_HUD_FONT_READY " + font.characterTable.Count + " characters");
        }
    }
}
