// Presentation copied from BeamPro_Final; no MQTT or detector dependency.
namespace PreferenceStudy.Production
{
    public static class HudJapaneseText
    {
        public const string Quiet = "周囲は静かです";
        public const string Sound = "周囲で音を検知しています";
        public const string Unavailable = "音響情報を取得できません";
        public const string Ambulance = "救急車";
        public const string Siren = "サイレンを検知しました";
        public const string Unknown = "音の方向を確認できません";
        public const string Tracking = "頭の向きを取得できません";
        public const string CheckArrow = "矢印の方向を確認してください";
        public const string Left = "左を向いてください";
        public const string Right = "右を向いてください";
        public const string Behind = "後ろを確認してください";
        public const string Live = "音響情報を受信中";
        public const string Waiting = "音響情報の受信待ち";
        public const string Connecting = "接続中";
        public const string Retrying = "再接続中";
        public const string Disconnected = "未接続";
        public const string Simulation = "表示のシミュレーション";
        public const string CheckConnection = "接続状況を確認してください";
        public const string Confidence = "信頼度";
        public const string Doa = "音の方向";
        public static string Characters => Quiet + Sound + Unavailable + Ambulance + Siren + Unknown + Tracking +
            CheckArrow + Left + Right + Behind + Live + Waiting + Connecting + Retrying + Disconnected +
            Simulation + CheckConnection + Confidence + Doa + "←→°";

        public static string Guidance(DirectionCue cue) => cue == DirectionCue.Left ? "← " + Left :
            cue == DirectionCue.Right ? Right + " →" : cue == DirectionCue.Behind ? Behind : "";

        public static string Connection(string connection)
        {
            if (connection == "MQTT: live" || connection == "live") return Live;
            if (connection == "EDITOR SIMULATION") return Simulation;
            if (connection == "MQTT: STALE / waiting" || connection == "MQTT: subscribed") return Waiting;
            if (connection == "MQTT: connecting") return Connecting;
            if (connection != null && connection.Contains("retrying")) return Retrying;
            if (connection == "MQTT: idle" || connection == "MQTT: disconnected") return Disconnected;
            return CheckConnection;
        }
    }
}
