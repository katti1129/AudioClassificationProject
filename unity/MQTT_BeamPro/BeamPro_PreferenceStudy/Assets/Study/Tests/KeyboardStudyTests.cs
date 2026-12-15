using System.Collections;
using System.IO;
using NUnit.Framework;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;
using UnityEngine.TestTools;

namespace PreferenceStudy.Tests
{
    public class KeyboardStudyTests
    {
        [UnityTest] public IEnumerator KeyboardChangesConditionsAndSavesOnlyAfterAllPreviews()
        {
            EditorSceneManager.OpenScene("Assets/Study/Scenes/PreferenceStudyScene.unity");
            yield return new EnterPlayMode(); yield return null;
            var app=Object.FindFirstObjectByType<StudyApp>();
            var original=InputSystem.settings;
            var settings=Object.Instantiate(original);
            settings.editorInputBehaviorInPlayMode=InputSettings.EditorInputBehaviorInPlayMode.AllDeviceInputAlwaysGoesToGameView;
            settings.backgroundBehavior=InputSettings.BackgroundBehavior.IgnoreFocus;
            InputSystem.settings=settings;
            var keyboard=InputSystem.AddDevice<Keyboard>();
            InputSystem.EnableDevice(keyboard);
            Assert.True(app.keyboardControls);
            try
            {
                yield return Press(keyboard,Key.Enter);
                Assert.AreEqual(AudioScene.Quiet,app.Session.State);
                yield return Press(keyboard,Key.Digit2);
                Assert.AreEqual(DisplayCondition.Icon,app.Session.Condition);
                yield return Press(keyboard,Key.Numpad3);
                Assert.AreEqual(DisplayCondition.Text,app.Session.Condition);
                yield return Press(keyboard,Key.Digit1);
                Assert.AreEqual(DisplayCondition.IconAndText,app.Session.Condition);
                Assert.True(app.Session.CanConfirm);
                UnityEngine.EventSystems.EventSystem.current.SetSelectedGameObject(GameObject.Find("Choice 2"));
                yield return Press(keyboard,Key.Enter);
                Assert.AreEqual(AudioScene.Sound,app.Session.State);
                Assert.AreEqual(2,File.ReadAllLines(app.Session.CsvPath).Length);
                app.keyboardControls=false;
                yield return Press(keyboard,Key.Digit3);
                Assert.AreEqual(DisplayCondition.IconAndText,app.Session.Condition);
            }
            finally
            {
                File.Delete(app.Session.CsvPath);
                InputSystem.RemoveDevice(keyboard); InputSystem.settings=original; Object.Destroy(settings);
            }
            yield return new ExitPlayMode();
        }
        static IEnumerator Press(Keyboard keyboard,Key key)
        {
            InputSystem.QueueStateEvent(keyboard,new KeyboardState(key)); yield return null; yield return null;
            InputSystem.QueueStateEvent(keyboard,new KeyboardState()); yield return null; yield return null;
        }
        [UnityTearDown] public IEnumerator Cleanup()
        {
            if(Application.isPlaying) yield return new ExitPlayMode();
            EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
        }
    }
}
