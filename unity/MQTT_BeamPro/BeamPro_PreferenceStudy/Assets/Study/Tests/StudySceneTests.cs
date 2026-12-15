using System.Collections;
using System.IO;
using System.Linq;
using NUnit.Framework;
using TMPro;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.TestTools;
using UnityEngine.UI;

namespace PreferenceStudy.Tests
{
    public class StudySceneTests
    {
        [UnityTest]
        public IEnumerator AllStatesAndConditionsRenderAndPhoneButtonsSaveAnswers()
        {
            EditorSceneManager.OpenScene("Assets/Study/Scenes/PreferenceStudyScene.unity");
            yield return new EnterPlayMode();
            yield return null;
            var app=Object.FindFirstObjectByType<StudyApp>(); Assert.NotNull(app); Assert.True(app.Ready);
            string csv=app.Session.CsvPath;
            var panel=Object.FindFirstObjectByType<StudyPhonePanel>(); Assert.NotNull(panel);
            var icon=Object.FindFirstObjectByType<StateIcon>(FindObjectsInactive.Include);
            var texts=Object.FindObjectsByType<TMP_Text>(FindObjectsInactive.Include,FindObjectsSortMode.None);
            var label=texts.Single(t=>t.name=="State text"); var arrow=texts.Single(t=>t.name=="Common direction cue");
            var buttons=Object.FindObjectsByType<Button>(FindObjectsSortMode.None);
            var confirm=buttons.Single(b=>b.name=="Confirm");
            for(int state=0;state<4;state++)
            {
                Assert.AreEqual((AudioScene)state,app.Session.State);
                for(int condition=0;condition<3;condition++)
                {
                    buttons.Single(b=>b.name=="Choice "+condition).onClick.Invoke();
                    yield return null;
                    Assert.AreEqual((DisplayCondition)condition,app.Session.Condition);
                    Assert.AreEqual(condition!=2,icon.gameObject.activeSelf);
                    Assert.NotNull(icon.GetComponent<CanvasRenderer>());
                    Assert.AreEqual(condition!=1,label.gameObject.activeSelf);
                    Assert.AreEqual(state==2,arrow.gameObject.activeSelf);
                    Assert.AreEqual(StudySession.Labels[state],label.text);
                    Canvas.ForceUpdateCanvases();
                    Capture(app.headCamera,state+"-"+condition);
                }
                Assert.True(confirm.interactable);
                confirm.onClick.Invoke(); confirm.onClick.Invoke(); // Same-frame duplicate must not record twice.
                yield return new WaitForSecondsRealtime(.55f);
                Assert.AreEqual(state+2,File.ReadAllLines(csv).Length);
            }
            Assert.True(app.Session.Complete); Assert.False(icon.gameObject.activeSelf); Assert.False(arrow.gameObject.activeSelf);
            File.Delete(csv);
            yield return new ExitPlayMode();
        }

        static void Capture(Camera camera,string name)
        {
            Directory.CreateDirectory("Artifacts/Previews");
            var texture=new RenderTexture(1280,720,24); var previous=camera.targetTexture; var active=RenderTexture.active;
            var image=new Texture2D(1280,720,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture=texture;
                // Rebuild TMP batches for the offscreen camera (the Game view already rendered this frame).
                foreach(var text in camera.GetComponentsInChildren<TMP_Text>())
                { text.SetAllDirty(); text.ForceMeshUpdate(true,true); }
                Canvas.ForceUpdateCanvases();
                camera.Render(); RenderTexture.active=texture;
                image.ReadPixels(new Rect(0,0,1280,720),0,0); image.Apply();
                File.WriteAllBytes("Artifacts/Previews/"+name+".png",image.EncodeToPNG());
            }
            finally { camera.targetTexture=previous; RenderTexture.active=active; Object.Destroy(image); texture.Release(); Object.Destroy(texture); }
        }
    }
}
