using UnityEngine;
using UnityEngine.UI;

namespace AmbulanceAR
{
    // Geometry instead of font glyphs: the bundled font does not contain U+21BB.
    [RequireComponent(typeof(CanvasRenderer))]
    public sealed class HudDirectionIcon : MaskableGraphic
    {
        [Tooltip("Size of the folded rear-source arrow in HUD units.")]
        // 【大きさ】後方アイコン(折り返し矢印)の大きさ(HUD単位、1単位 = 1mm)
        public Vector2 behindSize = new Vector2(300, 280);
        [Tooltip("Offset from the Source Guidance label. Kept below the siren warning.")]
        // 【配置】後方アイコンの位置:案内ラベルから (0, -150)。警告の下に出す
        public Vector2 behindPosition = new Vector2(0, -150);
        DirectionCue cue;
        public void Present(DirectionCue value, Color tint)
        {
            cue = value; color = tint;
            // 【大きさ】後方は behindSize、左右は 32×32
            rectTransform.sizeDelta = value == DirectionCue.Behind
                ? new Vector2(Mathf.Max(1, behindSize.x), Mathf.Max(1, behindSize.y)) : new Vector2(32, 32);
            // 【配置】後方は behindPosition、右は (165, 0)、左は (-165, 0)(案内ラベルの左右)
            rectTransform.anchoredPosition = value == DirectionCue.Behind
                ? behindPosition : new Vector2(value == DirectionCue.Right ? 165 : -165, 0);
            SetVerticesDirty();
        }

        protected override void OnPopulateMesh(VertexHelper mesh)
        {
            mesh.Clear();
            void Triangle(Vector2 a, Vector2 b, Vector2 c)
            {
                int index = mesh.currentVertCount;
                mesh.AddVert(a, color, Vector2.zero); mesh.AddVert(b, color, Vector2.zero); mesh.AddVert(c, color, Vector2.zero);
                mesh.AddTriangle(index, index + 1, index + 2);
            }
            void Line(Vector2 a, Vector2 b)
            {
                var n = new Vector2(-(b - a).y, (b - a).x).normalized * 1.5f;
                Triangle(a - n, a + n, b + n); Triangle(a - n, b + n, b - n);
            }
            if (cue == DirectionCue.None) return;
            if (cue == DirectionCue.Behind)
            {
                PopulateFoldedArrow(mesh);
            }
            else
            {
                float sign = cue == DirectionCue.Right ? 1 : -1;
                Line(new Vector2(-12 * sign, 0), new Vector2(5 * sign, 0));
                Triangle(new Vector2(13 * sign, 0), new Vector2(3 * sign, 8), new Vector2(3 * sign, -8));
            }
        }

        // Camera-following ribbon: dark underside, curved front, broad downward tip.
        // Generated geometry needs no texture, font glyph or external image asset.
        void PopulateFoldedArrow(VertexHelper mesh)
        {
            Rect rect = rectTransform.rect;
            Vector2 Point(Vector2 p) => rect.center + Vector2.Scale(p, rect.size);
            Color Shade(float brightness) => new Color(color.r * brightness, color.g * brightness, color.b * brightness, color.a);
            void Tri(Vector2 a, Vector2 b, Vector2 c, Color tint)
            {
                int index = mesh.currentVertCount;
                mesh.AddVert(Point(a), tint, Vector2.zero);
                mesh.AddVert(Point(b), tint, Vector2.zero);
                mesh.AddVert(Point(c), tint, Vector2.zero);
                mesh.AddTriangle(index, index + 1, index + 2);
            }
            Vector2 Curve(Vector2 a, Vector2 b, Vector2 c, Vector2 d, float t)
            {
                float u = 1 - t;
                return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d;
            }
            Vector2 Left(float t) => Curve(new Vector2(-.28f, .46f), new Vector2(-.12f, .46f),
                new Vector2(-.07f, .22f), new Vector2(-.07f, .02f), t);
            Vector2 Right(float t) => Curve(new Vector2(.02f, .46f), new Vector2(.27f, .46f),
                new Vector2(.31f, .22f), new Vector2(.31f, .02f), t);
            Vector2 Back(float t) => new Vector2(-.48f + .4f * t, .14f + .32f * Mathf.Sin(t * Mathf.PI));
            const int segments = 32;
            for (int i = 0; i < segments; i++)
                Tri(new Vector2(-.28f, .14f), Back((i + 1f) / segments), Back(i / (float)segments), Shade(.42f));
            // Small extrusion below the head makes the folded shape legible on black AR backgrounds.
            var a = new Vector2(-.25f, .02f); var b = new Vector2(.49f, .02f); var tip = new Vector2(.12f, -.46f);
            Vector2 depth = new Vector2(0, -.03f);
            Tri(a + depth, b + depth, tip + depth, Shade(.6f));
            for (int i = 0; i < segments; i++)
            {
                float t0 = i / (float)segments, t1 = (i + 1f) / segments;
                var tint = Shade(Mathf.Lerp(1, .85f, t0));
                Tri(Left(t0), Right(t0), Right(t1), tint);
                Tri(Left(t0), Right(t1), Left(t1), tint);
            }
            Tri(a, b, tip, Shade(.85f));
        }
    }
}
