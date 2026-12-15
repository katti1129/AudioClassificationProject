using UnityEngine;
using UnityEngine.UI;

namespace PreferenceStudy
{
    // Code-native pictograms. No emoji/font dependency and identical geometry on both devices.
    [RequireComponent(typeof(CanvasRenderer))]
    public sealed class StateIcon : MaskableGraphic
    {
        public AudioScene State;
        public void SetState(AudioScene state, Color tint) { State = state; color = tint; SetVerticesDirty(); }
        protected override void OnPopulateMesh(VertexHelper vh)
        {
            vh.Clear();
            void Box(float x, float y, float w, float h, Color c)
            {
                var r = rectTransform.rect; float s = Mathf.Min(r.width, r.height) / 100f;
                int i = vh.currentVertCount;
                vh.AddVert(r.center + new Vector2(x-w/2,y-h/2)*s,c,Vector2.zero);
                vh.AddVert(r.center + new Vector2(x-w/2,y+h/2)*s,c,Vector2.zero);
                vh.AddVert(r.center + new Vector2(x+w/2,y+h/2)*s,c,Vector2.zero);
                vh.AddVert(r.center + new Vector2(x+w/2,y-h/2)*s,c,Vector2.zero);
                vh.AddTriangle(i,i+1,i+2); vh.AddTriangle(i,i+2,i+3);
            }
            if (State == AudioScene.Siren)
            {
                Box(-12,2,53,37,color); Box(27,-3,25,27,color);
                Box(27,4,14,10,Color.black); Box(-12,26,15,7,color);
                Box(-25,-23,13,10,color); Box(25,-23,13,10,color);
                // Medical cross is a cut-out; silhouette stays clear in monochrome.
                Box(-12,2,5,21,Color.black); Box(-12,2,21,5,Color.black);
                Box(45,14,4,12,color);
                return;
            }
            // Microphone with stem and cradle.
            Box(-20,13,17,32,color);
            Box(-34,3,4,22,color); Box(-6,3,4,22,color);
            Box(-20,-9,32,4,color); Box(-20,-19,4,20,color); Box(-20,-30,22,4,color);
            if (State == AudioScene.Quiet) Box(23,0,32,4,color);
            else if (State == AudioScene.Sound)
            { Box(10,0,5,16,color); Box(23,0,5,37,color); Box(36,0,5,25,color); }
            else
            { Box(6,0,9,4,color); Box(22,0,9,4,color); Box(39,10,5,23,color); Box(39,-10,5,5,color); }
        }
    }
}
