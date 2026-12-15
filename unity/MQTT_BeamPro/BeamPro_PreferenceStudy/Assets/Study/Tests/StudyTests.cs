using System;
using System.IO;
using System.Linq;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.UI;
using TMPro;

namespace PreferenceStudy.Tests
{
    public class StudyTests
    {
        string folder;
        [Test] public void ControllerPrefabHasPersistentCallbacksAboveTrigger()
        {
            var prefab=UnityEditor.AssetDatabase.LoadAssetAtPath<GameObject>("Assets/Study/Prefabs/StudyVirtualController.prefab");
            Assert.NotNull(prefab);
            var manager=prefab.GetComponentInChildren<StudyPhonePanel>(true);
            Assert.NotNull(manager);
            Assert.AreEqual("Buttons",manager.transform.parent.name);
            Assert.AreEqual(manager.transform.parent.childCount-1,manager.transform.GetSiblingIndex());
            string[] methods={"SelectIconAndText","SelectIcon","SelectText","ConfirmAnswer"};
            var buttons=manager.choices.Concat(new[]{manager.confirm}).ToArray();
            for(int i=0;i<buttons.Length;i++)
            {
                Assert.AreEqual(1,buttons[i].onClick.GetPersistentEventCount());
                Assert.AreEqual(manager,buttons[i].onClick.GetPersistentTarget(0));
                Assert.AreEqual(methods[i],buttons[i].onClick.GetPersistentMethodName(0));
            }
            Assert.True(manager.transform.parent.Find("Trigger").gameObject.activeSelf);
            var settings=UnityEditor.AssetDatabase.LoadAssetAtPath<UnityEngine.Object>("Assets/Study/Settings/XREALSettings.asset");
            var expected=UnityEditor.EditorBuildSettings.scenes[0].path.EndsWith("DesignStudyScene.unity")
                ? UnityEditor.AssetDatabase.LoadAssetAtPath<GameObject>("Packages/com.xreal.xr/Runtime/Prefabs/XREALVirtualController.prefab") : prefab;
            Assert.AreEqual(expected,new UnityEditor.SerializedObject(settings).FindProperty("VirtualController").objectReferenceValue);
        }
        [SetUp] public void Setup() { folder=Path.Combine(Path.GetTempPath(),"StudyTests-"+Guid.NewGuid()); }
        [TearDown] public void Cleanup() { if(Directory.Exists(folder)) Directory.Delete(folder,true); }
        [Test] public void RequiresAllThreePreviewsBeforeAnswer()
        {
            var s=new StudySession(folder,0);
            Assert.False(s.Confirm()); s.Preview(DisplayCondition.Icon); Assert.False(s.Confirm());
            s.Preview(DisplayCondition.Text); Assert.True(s.CanConfirm); Assert.True(s.Confirm());
            Assert.AreEqual(AudioScene.Sound,s.State); Assert.False(s.CanConfirm);
        }
        [Test] public void SavesFourAnswersAndDoesNotOverwritePreviousSession()
        {
            var s=new StudySession(folder,0);
            for(int state=0;state<4;state++)
            {
                Assert.AreEqual((AudioScene)state,s.State);
                s.Preview(DisplayCondition.IconAndText); s.Preview(DisplayCondition.Icon); s.Preview(DisplayCondition.Text);
                Assert.True(s.Confirm());
            }
            Assert.True(s.Complete); Assert.False(s.Confirm());
            var rows=File.ReadAllLines(s.CsvPath); Assert.AreEqual(5,rows.Length);
            StringAssert.Contains(",Siren,Text,",rows[3]);
            var another=new StudySession(folder,0); Assert.AreNotEqual(s.CsvPath,another.CsvPath);
            Assert.AreEqual(5,File.ReadAllLines(s.CsvPath).Length);
        }
        [Test] public void AllSixOrdersAreUniquePermutations()
        {
            var orders=Enumerable.Range(0,6).Select(i=>new StudySession(folder,i).Order).ToArray();
            Assert.AreEqual(6,orders.Select(o=>string.Join("",o)).Distinct().Count());
            foreach(var order in orders) CollectionAssert.AreEquivalent(new[]{0,1,2},order);
        }
        [Test] public void InvalidConditionCannotCorruptAnswer()
        { var s=new StudySession(folder,0); Assert.Throws<ArgumentOutOfRangeException>(()=>s.Preview((DisplayCondition)9)); }
        [Test] public void FailedSaveDoesNotAdvanceState()
        {
            var s=new StudySession(folder,0); s.Preview(DisplayCondition.Icon); s.Preview(DisplayCondition.Text);
            File.Delete(s.CsvPath); Directory.Delete(folder);
            Assert.Throws<DirectoryNotFoundException>(()=>s.Confirm()); Assert.AreEqual(AudioScene.Quiet,s.State);
        }
        [TestCase(AudioScene.Quiet)] [TestCase(AudioScene.Sound)] [TestCase(AudioScene.Siren)] [TestCase(AudioScene.Unavailable)]
        public void PictogramsProduceVisibleGeometry(AudioScene state)
        {
            var go=new GameObject("Icon",typeof(RectTransform));
            try
            {
                go.GetComponent<RectTransform>().sizeDelta=new Vector2(145,145);
                var icon=go.AddComponent<StateIcon>(); icon.SetState(state,Color.white);
                using(var vh=new VertexHelper())
                {
                    typeof(StateIcon).GetMethod("OnPopulateMesh",System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic,
                        null,new[]{typeof(VertexHelper)},null).Invoke(icon,new object[]{vh});
                    Assert.Greater(vh.currentVertCount,20);
                }
            }
            finally { UnityEngine.Object.DestroyImmediate(go); }
        }
        [Test] public void FontIncludesAllVisibleJapaneseLabels()
        {
            var font=Resources.Load<TMP_FontAsset>("StudyJapanese"); Assert.NotNull(font);
            foreach(var text in StudySession.Labels.Concat(StudySession.Conditions)) Assert.True(font.HasCharacters(text),text);
        }
    }
}
