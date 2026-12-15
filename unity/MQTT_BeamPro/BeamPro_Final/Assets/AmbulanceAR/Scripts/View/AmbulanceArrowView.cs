using System.Collections.Generic;
using UnityEngine;

namespace AmbulanceAR
{
    public sealed class AmbulanceArrowView : MonoBehaviour
    {
        // 【配置】前方3D矢印の頭からの水平距離(m)。シーン上の値が優先される
        [Min(.3f)] public float radius = 1.8f;
        // 【配置】前方3D矢印の目線からの高さ(m)。負の値で目線より下
        // ※ 35°傾いているので、矢印の先端は中心より約 0.32m(脈動の最大時 0.38m)高くなる
        public float heightOffset = -.25f;
        // 【配置】矢印の先端を持ち上げる角度(°)。上面を見せるため
        [Range(0, 60)] public float tiltDegrees = 35;
        // 【大きさ】矢印の基本倍率(メッシュは幅 0.74m × 長さ 1.03m)
        [Min(.1f)] public float baseScale = 1;
        // 【大きさ】脈動時の最大倍率(baseScale × 1.2 まで大きくなる)
        [Range(1, 2)] public float pulseScale = 1.2f;
        [Min(.1f)] public float pulseSeconds = 1;
        [Min(0)] public float emissionIntensity = 1.5f;
        public Color lowConfidenceColor = new Color32(180, 193, 207, 255);
        public Color mediumConfidenceColor = new Color32(255, 196, 79, 255);
        public Color highConfidenceColor = new Color32(255, 85, 79, 255);
        public MeshRenderer arrowRenderer;
        MaterialPropertyBlock properties;
        public static Color ConfidenceColor(float percent) => percent >= 80 ? new Color32(255, 85, 79, 255) :
            percent >= 50 ? new Color32(255, 196, 79, 255) : new Color32(180, 193, 207, 255);

        public void Present(bool visible, Vector3 headPosition, Vector3 worldDirection, float confidence, float time)
        {
            arrowRenderer.enabled = visible;
            if (!visible) return;
            // 【配置】位置 = 頭(目)の位置 + 音源方向 × radius + 上方向 × heightOffset
            // 頭の位置が基準なので、身長や姿勢によらず目線からの相対位置は同じになる
            transform.position = headPosition + worldDirection * radius + Vector3.up * heightOffset;
            // Raise the tip to expose the broad top face; preserve its world azimuth.
            // 【配置】向き:音源方向を向け、tiltDegrees だけ先端を上げる
            transform.rotation = Quaternion.LookRotation(worldDirection, Vector3.up) * Quaternion.Euler(-tiltDegrees, 0, 0);
            float pulse = 1 + (pulseScale - 1) * .5f * (1 - Mathf.Cos(time * 2 * Mathf.PI / Mathf.Max(.1f, pulseSeconds)));
            // 【大きさ】baseScale に脈動 (1 〜 pulseScale) を掛ける
            transform.localScale = Vector3.one * (baseScale * pulse);
            if (properties == null) properties = new MaterialPropertyBlock();
            Color color = confidence >= 80 ? highConfidenceColor : confidence >= 50 ? mediumConfidenceColor : lowConfidenceColor;
            properties.SetColor("_BaseColor", color);
            properties.SetColor("_EmissionColor", color * emissionIntensity);
            arrowRenderer.SetPropertyBlock(properties);
        }

        public static Mesh CreateMesh()
        {
            // A flat extruded arrow in XZ, 0.13 m thick, +Z tip. Top-view outline
            // matches the web mock (0.74 m wide, 1.03 m long). Flat normals keep
            // the side thickness legible. No external mesh or texture asset.
            Vector2[] outline = { new Vector2(-.14f, -.48f), new Vector2(.14f, -.48f),
                new Vector2(.14f, .05f), new Vector2(.37f, .05f), new Vector2(0, .55f),
                new Vector2(-.37f, .05f), new Vector2(-.14f, .05f) };
            int[] face = { 0, 1, 2, 0, 2, 6, 6, 2, 4, 2, 3, 4, 6, 4, 5 };
            var vertices = new List<Vector3>();
            var triangles = new List<int>();
            void Triangle(Vector3 a, Vector3 b, Vector3 c)
            { int n = vertices.Count; vertices.Add(a); vertices.Add(b); vertices.Add(c); triangles.Add(n); triangles.Add(n + 1); triangles.Add(n + 2); }
            Vector3 Point(int index, float y) => new Vector3(outline[index].x, y, outline[index].y);
            for (int i = 0; i < face.Length; i += 3)
            {
                Triangle(Point(face[i], .065f), Point(face[i + 2], .065f), Point(face[i + 1], .065f));
                Triangle(Point(face[i], -.065f), Point(face[i + 1], -.065f), Point(face[i + 2], -.065f));
            }
            for (int i = 0; i < outline.Length; i++)
            {
                int j = (i + 1) % outline.Length;
                Triangle(Point(i, -.065f), Point(j, .065f), Point(j, -.065f));
                Triangle(Point(i, -.065f), Point(i, .065f), Point(j, .065f));
            }
            var mesh = new Mesh { name = "HorizontalAmbulanceArrow" };
            mesh.SetVertices(vertices); mesh.SetTriangles(triangles, 0); mesh.RecalculateNormals(); mesh.RecalculateBounds();
            return mesh;
        }
    }
}
