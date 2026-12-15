using System;
using System.IO;
using NUnit.Framework;
namespace PreferenceStudy.Tests
{
    public class DesignTrialTests
    {
        string folder;
        [SetUp] public void Setup(){folder=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());}
        [TearDown] public void Cleanup(){if(Directory.Exists(folder))Directory.Delete(folder,true);}
        [Test] public void FifteenComparisonsSaveOnlyAfterEveryOptionWasViewed()
        {
            var s=new DesignTrials(folder);Assert.AreEqual(15,s.Trials.Count);
            while(!s.Complete)
            {
                Assert.False(s.Confirm());int count=s.Current.options.Length;
                for(int i=0;i<count;i++)s.Select(i);
                Assert.True(s.Confirm());
            }
            Assert.False(s.Confirm());Assert.AreEqual(16,File.ReadAllLines(s.CsvPath).Length);
        }
        [Test] public void NoArrowTrialsForQuietOrOtherAndRearHasTwoOptions()
        {
            var s=new DesignTrials(folder);
            foreach(var t in s.Trials)if(t.group.StartsWith("arrow")||t.group=="behind_style")Assert.AreEqual(AudioScene.Siren,t.state);
            Assert.AreEqual(2,s.Trials[7].options.Length);Assert.AreEqual(2,s.Trials[8].options.Length);
            Assert.AreEqual("side_style",s.Trials[7].group);
            Assert.AreEqual("text_turn_arrow",s.Trials[14].options[0]);
            Assert.AreEqual(2,s.Trials[13].options.Length);Assert.AreEqual(2,s.Trials[14].options.Length);
            Assert.Throws<ArgumentOutOfRangeException>(()=>s.Select(3));
        }
    }
}
