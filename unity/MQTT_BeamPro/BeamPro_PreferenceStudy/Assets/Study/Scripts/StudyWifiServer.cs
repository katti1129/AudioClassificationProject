using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Sockets;
using System.Text;
using UnityEngine;
namespace PreferenceStudy
{
    // Bounded, non-blocking reads on the Unity thread. No key injection or UI focus required.
    public sealed class StudyWifiServer:MonoBehaviour
    {
        [Serializable] public class Request { public string token,session,action; public int trial,choice; }
        [Serializable] public class Reply { public string result,session,group,state,direction,error; public int trial,total,choice,seen; public bool complete,canConfirm; public string[] options; }
        public DesignStudy study;
        public int port=19123;
        public string Token {get;private set;}
        TcpListener listener;
        bool paired;
        sealed class Peer { public TcpClient client; public string text=""; public float since; }
        readonly List<Peer> peers=new List<Peer>();
        readonly byte[] buffer=new byte[1024];
        void Start()
        {
            Token=UnityEngine.Random.Range(100000,1000000).ToString();
            try { listener=new TcpListener(IPAddress.Any,port);listener.Start(4); Debug.Log("[StudyWifi] port="+port+" pairing="+Token); }
            catch(Exception e) { Debug.LogError("[StudyWifi] "+e.Message);listener=null; }
        }
        public Reply Handle(Request r)
        {
            var s=study.Session;
            if(r==null || r.token!=Token) return new Reply{result="unauthorized"};
            paired=true;
            string result="ok";
            if(r.action!="status")
            {
                if(s==null || r.session!=s.Id || r.trial!=s.Index) result="stale_request";
                else result=study.Apply(r.action,r.choice);
            }
            return new Reply{result=result,session=s?.Id,trial=s?.Index??0,total=s?.Trials.Count??0,choice=s?.Choice??0,seen=s?.Seen??0,
                complete=s?.Complete??false,canConfirm=s?.CanConfirm??false,group=s?.Current?.group,state=s?.Current?.state.ToString(),
                direction=s?.Current?.direction,options=s?.Current?.options,error=study.Error};
        }
        void Update()
        {
            if(listener==null) return;
            try { if(listener.Pending() && peers.Count<4) peers.Add(new Peer{client=listener.AcceptTcpClient(),since=Time.realtimeSinceStartup}); }
            catch(SocketException) { return; }
            for(int i=peers.Count-1;i>=0;i--)
            {
                var p=peers[i];bool close=false;
                try
                {
                    if(Time.realtimeSinceStartup-p.since>3) close=true;
                    else if(p.client.Available>0)
                    {
                        int n=p.client.GetStream().Read(buffer,0,Math.Min(buffer.Length,p.client.Available));
                        p.text+=Encoding.UTF8.GetString(buffer,0,n);
                        if(p.text.Length>1024) close=true;
                        else if(p.text.Contains("\n"))
                        {
                            Reply reply;
                            try { reply=Handle(JsonUtility.FromJson<Request>(p.text.Substring(0,p.text.IndexOf('\n')))); }
                            catch(Exception) { reply=new Reply{result="malformed_request"}; }
                            byte[] bytes=Encoding.UTF8.GetBytes(JsonUtility.ToJson(reply)+"\n");
                            p.client.SendTimeout=100;p.client.GetStream().Write(bytes,0,bytes.Length);close=true;
                        }
                    }
                }
                catch(Exception) { close=true; }
                if(close) {p.client.Close();peers.RemoveAt(i);}
            }
        }
        void OnGUI()
        {
            // Connection help disappears once the PC has paired, before comparisons begin.
            if(!paired)
            {
                var old=GUI.matrix;float scale=Mathf.Max(1,Screen.width/900f);
                GUI.matrix=Matrix4x4.Scale(new Vector3(scale,scale,1));
                var style=new GUIStyle(GUI.skin.label){fontSize=22,wordWrap=true};
                float top=Screen.height/scale*.2f;
                GUI.Box(new Rect(10,top,880,110),GUIContent.none);
                GUI.Label(new Rect(20,top+10,850,90),"Wi-Fi study | Port "+port+" | Pairing code: "+Token+"\n"+Addresses(),style);
                GUI.matrix=old;
            }
        }
        public static string Addresses()
        {
            try { return string.Join(" / ",Array.ConvertAll(Array.FindAll(Dns.GetHostAddresses(Dns.GetHostName()),a=>a.AddressFamily==AddressFamily.InterNetwork),a=>a.ToString())); }
            catch { return "See Beam Pro Wi-Fi settings for IP address"; }
        }
        void OnDestroy() {listener?.Stop();foreach(var p in peers)p.client.Close();peers.Clear();}
    }
}
