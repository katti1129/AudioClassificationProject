using UnityEngine;
using UnityEngine.UI;
namespace PreferenceStudy
{
    [RequireComponent(typeof(CanvasRenderer))]
    public sealed class RearTurnIcon:MaskableGraphic
    {
        protected override void OnPopulateMesh(VertexHelper mesh)
        {
            mesh.Clear();
            Vector2 Point(float angle,float radius)=>rectTransform.rect.center+new Vector2(Mathf.Cos(angle*Mathf.Deg2Rad),Mathf.Sin(angle*Mathf.Deg2Rad))*radius;
            float r=Mathf.Min(rectTransform.rect.width,rectTransform.rect.height)*.36f;
            void Tri(Vector2 a,Vector2 b,Vector2 c){int i=mesh.currentVertCount;mesh.AddVert(a,color,Vector2.zero);mesh.AddVert(b,color,Vector2.zero);mesh.AddVert(c,color,Vector2.zero);mesh.AddTriangle(i,i+1,i+2);}
            for(int i=0;i<24;i++)
            {
                float a=90+i*270f/24,b=90+(i+1)*270f/24;
                Tri(Point(a,r),Point(a,r*.78f),Point(b,r));Tri(Point(b,r),Point(a,r*.78f),Point(b,r*.78f));
            }
            var tip=Point(360,r*.89f);
            Tri(tip+new Vector2(0,r*.6f),tip+new Vector2(-r*.42f,-r*.1f),tip+new Vector2(r*.42f,-r*.1f));
        }
    }
}
