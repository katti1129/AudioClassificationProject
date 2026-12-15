using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
namespace PreferenceStudy
{
    public sealed class DesignTrial
    {
        public string group, direction;
        public AudioScene state;
        public string[] options;
        public DesignTrial(string g, AudioScene s, string d, params string[] o) { group=g; state=s; direction=d; options=o; }
    }
    public sealed class DesignTrials
    {
        public readonly List<DesignTrial> Trials=new List<DesignTrial>();
        public readonly string Id=Guid.NewGuid().ToString("N"), CsvPath;
        public int Index {get;private set;}
        public int Choice {get;private set;}
        public int Seen {get;private set;}
        public bool Complete=>Index==Trials.Count;
        public DesignTrial Current=>Complete?null:Trials[Index];
        public bool CanConfirm=>!Complete && Seen==(1<<Current.options.Length)-1;
        readonly List<int> history=new List<int>();
        public DesignTrials(string directory)
        {
            foreach(var state in new[]{AudioScene.Quiet,AudioScene.Sound,AudioScene.Siren})
                Trials.Add(new DesignTrial("format",state,"front","icon_text","icon","text"));
            foreach(var state in new[]{AudioScene.Quiet,AudioScene.Sound,AudioScene.Siren})
                Trials.Add(new DesignTrial("notice_position",state,"front","upper_left","upper_right","lower_center"));
            foreach(var dir in new[]{"front","left","right","behind"})
                Trials.Add(dir=="left"||dir=="right"
                    ?new DesignTrial("side_style",AudioScene.Siren,dir,"small_cue","central_mesh")
                    :new DesignTrial("arrow_size",AudioScene.Siren,dir,"small","medium","large"));
            foreach(var dir in new[]{"front","left","right","behind"})
                Trials.Add(new DesignTrial("arrow_position",AudioScene.Siren,dir,dir=="behind"?new[]{"center","lower"}:new[]{"upper","center","lower"}));
            Trials.Add(new DesignTrial("behind_style",AudioScene.Siren,"behind","text_turn_arrow","folded_arrow"));
            Directory.CreateDirectory(directory); CsvPath=Path.Combine(directory,"design-"+DateTime.UtcNow.ToString("yyyyMMdd-HHmmss")+"-"+Id+".csv");
            File.WriteAllText(CsvPath,"session,utc,trial,group,state,direction,choice,view_order\n",new UTF8Encoding(true));
            Select(0);
        }
        public void Select(int choice)
        {
            if(Complete || choice<0 || choice>=Current.options.Length) throw new ArgumentOutOfRangeException(nameof(choice));
            Choice=choice; Seen|=1<<choice; history.Add(choice+1);
        }
        public bool Confirm()
        {
            if(!CanConfirm) return false;
            File.AppendAllText(CsvPath,$"{Id},{DateTime.UtcNow:o},{Index+1},{Current.group},{Current.state},{Current.direction},{Current.options[Choice]},{string.Join(">",history)}\n");
            Index++; Seen=0; history.Clear(); if(!Complete) Select(0); return true;
        }
    }
}
