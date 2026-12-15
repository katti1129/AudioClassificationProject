using System;
using System.Globalization;
using System.IO;
using System.Text;

namespace PreferenceStudy
{
    public enum AudioScene { Quiet, Sound, Siren, Unavailable }
    public enum DisplayCondition { IconAndText, Icon, Text }

    // Offline comparison: all conditions show exactly the same simulated state.
    public sealed class StudySession
    {
        public static readonly string[] Labels = { "静かです", "周囲に音", "サイレン", "情報なし" };
        public static readonly string[] Conditions = { "アイコン＋短い文字", "アイコン", "文字" };
        public AudioScene State { get; private set; }
        public DisplayCondition Condition { get; private set; }
        public bool Complete { get; private set; }
        public int ViewedMask { get; private set; }
        public bool CanConfirm => !Complete && ViewedMask == 7;
        public string CsvPath { get; }
        public string SessionId { get; }
        public readonly int[] Order;
        readonly StringBuilder viewOrder = new StringBuilder();

        public StudySession(string directory, int orderIndex)
        {
            // Six permutations allow balanced ordering across participants.
            int[][] orders = { new[]{0,1,2}, new[]{1,2,0}, new[]{2,0,1}, new[]{0,2,1}, new[]{2,1,0}, new[]{1,0,2} };
            Order = (int[])orders[((orderIndex % 6) + 6) % 6].Clone();
            SessionId = DateTime.UtcNow.ToString("yyyyMMdd-HHmmss-fff", CultureInfo.InvariantCulture) + "-" + Guid.NewGuid().ToString("N").Substring(0,8);
            Directory.CreateDirectory(directory);
            CsvPath = Path.Combine(directory, "preference-" + SessionId + ".csv");
            File.WriteAllText(CsvPath, "session_id,utc_timestamp,state,preferred_condition,button_order,view_order\n", new UTF8Encoding(true));
            Preview((DisplayCondition)Order[0]);
        }

        public void Preview(DisplayCondition condition)
        {
            if (Complete) return;
            if ((int)condition < 0 || (int)condition > 2) throw new ArgumentOutOfRangeException(nameof(condition));
            Condition = condition;
            ViewedMask |= 1 << (int)condition;
            if (viewOrder.Length > 0) viewOrder.Append('>');
            viewOrder.Append(condition);
        }

        public bool Confirm()
        {
            if (!CanConfirm) return false;
            // Commit the record before advancing; a write failure cannot silently lose an answer.
            File.AppendAllText(CsvPath, SessionId + "," + DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
                + "," + State + "," + Condition + "," + string.Join("-", Order) + "," + viewOrder + "\n", Encoding.UTF8);
            if (State == AudioScene.Unavailable) Complete = true;
            else
            {
                State = (AudioScene)((int)State + 1);
                ViewedMask = 0; viewOrder.Clear();
                Preview((DisplayCondition)Order[0]);
            }
            return true;
        }
    }
}
