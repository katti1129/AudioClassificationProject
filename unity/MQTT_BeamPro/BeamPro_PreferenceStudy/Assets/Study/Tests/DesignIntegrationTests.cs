using System.Collections;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;
using NUnit.Framework;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.TestTools;
namespace PreferenceStudy.Tests
{
    public class DesignIntegrationTests
    {
        [Test] public void SceneIncludesArrowMaterialAndShaderForPlayerBuild()
        {
            EditorSceneManager.OpenScene("Assets/Study/Scenes/DesignStudyScene.unity");
            var app=Object.FindFirstObjectByType<DesignStudy>();
            Assert.NotNull(app.arrowMaterial);
            Assert.NotNull(app.arrowMaterial.shader);
            Assert.AreEqual("Universal Render Pipeline/Lit",app.arrowMaterial.shader.name);
            Assert.True(app.arrowMaterial.IsKeywordEnabled("_EMISSION"));
            var dependencies=UnityEditor.AssetDatabase.GetDependencies("Assets/Study/Scenes/DesignStudyScene.unity",true);
            CollectionAssert.Contains(dependencies,UnityEditor.AssetDatabase.GetAssetPath(app.arrowMaterial));
            CollectionAssert.Contains(dependencies,UnityEditor.AssetDatabase.GetAssetPath(app.arrowMaterial.shader));
        }
        static Task<string> Send(string line)=>Task.Run(()=>{
            using(var c=new TcpClient("127.0.0.1",19123))
            { c.ReceiveTimeout=3000;var bytes=Encoding.UTF8.GetBytes(line+"\n");c.GetStream().Write(bytes,0,bytes.Length);return new StreamReader(c.GetStream()).ReadLine(); }
        });
        [UnityTest] public IEnumerator NetworkCommandsRenderAllComparisonsAndRejectDuplicateConfirm()
        {
            EditorSceneManager.OpenScene("Assets/Study/Scenes/DesignStudyScene.unity");yield return new EnterPlayMode();yield return null;yield return null;
            var app=Object.FindFirstObjectByType<DesignStudy>();var server=Object.FindFirstObjectByType<StudyWifiServer>();
            var bad=Send("{\"action\":\"status\"}");while(!bad.IsCompleted)yield return null;
            StringAssert.Contains("unauthorized",bad.Result);
            var malformed=Send("not json");while(!malformed.IsCompleted)yield return null;StringAssert.Contains("malformed_request",malformed.Result);
            while(!app.Session.Complete)
            {
                int trial=app.Session.Index;
                for(int c=0;c<app.Session.Current.options.Length;c++)
                {
                    var request=new StudyWifiServer.Request{token=server.Token,session=app.Session.Id,trial=trial,action="select",choice=c};
                    var task=Send(JsonUtility.ToJson(request));while(!task.IsCompleted)yield return null;
                    Assert.AreEqual("ok",JsonUtility.FromJson<StudyWifiServer.Reply>(task.Result).result);Assert.AreEqual(c,app.Session.Choice);
                    var view=app.GetComponent<ProductionStudyView>();
                    var current=app.Session.Current;
                    Assert.AreEqual((current.state==AudioScene.Siren && current.direction=="front" && current.group.StartsWith("arrow_")) || (current.group=="side_style"&&c==1),view.WorldArrow.arrowRenderer.enabled);
                    if(current.state==AudioScene.Quiet) Assert.AreEqual(Production.HudJapaneseText.Quiet,view.Status.text);
                    if(current.state==AudioScene.Sound) Assert.AreEqual(Production.HudJapaneseText.Sound,view.Status.text);
                    if(current.state==AudioScene.Siren) StringAssert.Contains(Production.HudJapaneseText.Siren,view.Warning.text);
                    if(current.group=="arrow_size"&&c==1)
                    {
                        Assert.AreEqual(1.8f,view.WorldArrow.radius);Assert.AreEqual(35,view.WorldArrow.tiltDegrees);
                        if(current.direction=="behind")Assert.AreEqual(new Vector2(300,280),view.CueIcon.rectTransform.sizeDelta);
                        if(current.direction=="front")Assert.AreEqual(.65f,view.WorldArrow.baseScale);
                    }
                    yield return null;yield return null;
                    Canvas.ForceUpdateCanvases();Capture(app.head,trial+"-"+c);
                }
                var confirm=new StudyWifiServer.Request{token=server.Token,session=app.Session.Id,trial=trial,action="confirm"};
                var one=Send(JsonUtility.ToJson(confirm));while(!one.IsCompleted)yield return null;Assert.AreEqual("ok",JsonUtility.FromJson<StudyWifiServer.Reply>(one.Result).result);
                var twice=Send(JsonUtility.ToJson(confirm));while(!twice.IsCompleted)yield return null;Assert.AreEqual("stale_request",JsonUtility.FromJson<StudyWifiServer.Reply>(twice.Result).result);
            }
            Assert.AreEqual(16,File.ReadAllLines(app.Session.CsvPath).Length);File.Delete(app.Session.CsvPath);
            yield return new ExitPlayMode();
        }
        static void Capture(Camera camera,string name)
        {
            Directory.CreateDirectory("Artifacts/DesignPreviews");var rt=new RenderTexture(1280,720,24);var old=camera.targetTexture;var active=RenderTexture.active;
            var image=new Texture2D(1280,720,TextureFormat.RGB24,false);
            try {camera.targetTexture=rt;foreach(var g in camera.GetComponentsInChildren<UnityEngine.UI.Graphic>())g.SetAllDirty();foreach(var t in camera.GetComponentsInChildren<TMPro.TMP_Text>()){t.ForceMeshUpdate(true,true);}Canvas.ForceUpdateCanvases();camera.Render();RenderTexture.active=rt;image.ReadPixels(new Rect(0,0,1280,720),0,0);image.Apply();File.WriteAllBytes("Artifacts/DesignPreviews/"+name+".png",image.EncodeToPNG());}
            finally {camera.targetTexture=old;RenderTexture.active=active;rt.Release();Object.Destroy(rt);Object.Destroy(image);}
        }
        [UnityTearDown]public IEnumerator Cleanup(){if(Application.isPlaying)yield return new ExitPlayMode();EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);}
    }
}
