using UnityEngine;
using UnityEngine.UI;
namespace PreferenceStudy
{
    [RequireComponent(typeof(CanvasRenderer))]
    public sealed class DesignArrow:MaskableGraphic
    {
        public string direction="front";
        protected override void OnPopulateMesh(VertexHelper v)
        {
            v.Clear(); float s=Mathf.Min(rectTransform.rect.width,rectTransform.rect.height);
            Vector2 P(float x,float y)
            {
                var p=new Vector2(x,y);
                if(direction=="left") p=new Vector2(-y,x);
                if(direction=="right") p=new Vector2(y,-x);
                return rectTransform.rect.center+p*s;
            }
            void Tri(Vector2 a,Vector2 b,Vector2 c,Color tint) { int n=v.currentVertCount; v.AddVert(a,tint,Vector2.zero);v.AddVert(b,tint,Vector2.zero);v.AddVert(c,tint,Vector2.zero);v.AddTriangle(n,n+1,n+2); }
            void Quad(Vector2 a,Vector2 b,Vector2 c,Vector2 d,Color tint) {Tri(a,b,c,tint);Tri(a,c,d,tint);}
            if(direction=="front")
            {
                var polygon=new[]{new Vector2(-.1f,-.45f),new Vector2(.1f,-.45f),new Vector2(.1f,.08f),new Vector2(.4f,.08f),new Vector2(0,.48f),new Vector2(-.4f,.08f),new Vector2(-.1f,.08f)};
                Vector3 V(Vector2 p,float z)=>Quaternion.Euler(35,0,0)*new Vector3(p.x*s,p.y*s,z*s);
                void T(Vector3 a,Vector3 b,Vector3 c,Color tint){int n=v.currentVertCount;v.AddVert(a,tint,Vector2.zero);v.AddVert(b,tint,Vector2.zero);v.AddVert(c,tint,Vector2.zero);v.AddTriangle(n,n+1,n+2);}
                for(int i=0;i<polygon.Length;i++)
                {
                    var a=polygon[i];var b=polygon[(i+1)%polygon.Length];
                    T(V(Vector2.zero,-.06f),V(a,-.06f),V(b,-.06f),color);
                    T(V(a,-.06f),V(a,.06f),V(b,.06f),color*.6f);
                    T(V(a,-.06f),V(b,.06f),V(b,-.06f),color*.6f);
                    T(V(Vector2.zero,.06f),V(b,.06f),V(a,.06f),color*.6f);
                }
                return;
            }
            if(direction=="behind")
            {
                // Curved ribbon and downward tip, matching the rear cue rather than a font symbol.
                for(int i=0;i<20;i++)
                {
                    float a=Mathf.PI-i*Mathf.PI/20,b=Mathf.PI-(i+1)*Mathf.PI/20;
                    Vector2 Q(float angle,float radius)=>new Vector2(-.1f+Mathf.Cos(angle)*radius,.03f+Mathf.Sin(angle)*radius)*s;
                    Quad(Q(a,.38f),Q(b,.38f),Q(b,.18f),Q(a,.18f),i<8?color*.55f:color);
                }
                Quad(new Vector2(.08f,.03f)*s,new Vector2(.28f,.03f)*s,new Vector2(.28f,-.15f)*s,new Vector2(.08f,-.15f)*s,color);
                Tri(new Vector2(-.08f,-.12f)*s,new Vector2(.44f,-.12f)*s,new Vector2(.18f,-.48f)*s,color);return;
            }
            Quad(P(-.1f,-.45f),P(-.1f,.1f),P(.1f,.1f),P(.1f,-.45f),color);
            Tri(P(-.4f,.08f),P(0,.48f),P(.4f,.08f),color);
        }
    }
}
