using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace LelaRemoteWin
{
    internal static class NativeInput
    {
        public const int INPUT_MOUSE = 0;
        public const int INPUT_KEYBOARD = 1;

        public const uint MOUSEEVENTF_MOVE = 0x0001;
        public const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
        public const uint MOUSEEVENTF_LEFTUP = 0x0004;
        public const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
        public const uint MOUSEEVENTF_RIGHTUP = 0x0010;
        public const uint MOUSEEVENTF_MIDDLEDOWN = 0x0020;
        public const uint MOUSEEVENTF_MIDDLEUP = 0x0040;
        public const uint MOUSEEVENTF_WHEEL = 0x0800;
        public const uint MOUSEEVENTF_HWHEEL = 0x1000;

        public const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
        public const uint KEYEVENTF_KEYUP = 0x0002;
        public const uint KEYEVENTF_UNICODE = 0x0004;

        [StructLayout(LayoutKind.Sequential)]
        public struct INPUT
        {
            public int type;
            public InputUnion U;
        }

        [StructLayout(LayoutKind.Explicit)]
        public struct InputUnion
        {
            [FieldOffset(0)] public MOUSEINPUT mi;
            [FieldOffset(0)] public KEYBDINPUT ki;
            [FieldOffset(0)] public HARDWAREINPUT hi;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct MOUSEINPUT
        {
            public int dx;
            public int dy;
            public uint mouseData;
            public uint dwFlags;
            public uint time;
            public IntPtr dwExtraInfo;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct KEYBDINPUT
        {
            public ushort wVk;
            public ushort wScan;
            public uint dwFlags;
            public uint time;
            public IntPtr dwExtraInfo;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct HARDWAREINPUT
        {
            public uint uMsg;
            public ushort wParamL;
            public ushort wParamR;
        }

        [DllImport("user32.dll", SetLastError = true)]
        public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool DestroyIcon(IntPtr hIcon);

        public static void MoveMouse(int dx, int dy)
        {
            var inp = new INPUT[1];
            inp[0].type = INPUT_MOUSE;
            inp[0].U.mi.dx = dx;
            inp[0].U.mi.dy = dy;
            inp[0].U.mi.dwFlags = MOUSEEVENTF_MOVE;
            SendInput(1, inp, Marshal.SizeOf(typeof(INPUT)));
        }

        public static void ClickMouse(int btn, int act)
        {
            uint downFlag = MOUSEEVENTF_LEFTDOWN;
            uint upFlag = MOUSEEVENTF_LEFTUP;
            if (btn == 1) { downFlag = MOUSEEVENTF_RIGHTDOWN; upFlag = MOUSEEVENTF_RIGHTUP; }
            else if (btn == 2) { downFlag = MOUSEEVENTF_MIDDLEDOWN; upFlag = MOUSEEVENTF_MIDDLEUP; }

            var list = new List<INPUT>();
            if (act == 0 || act == 1)
            {
                var d = new INPUT { type = INPUT_MOUSE };
                d.U.mi.dwFlags = downFlag;
                list.Add(d);
            }
            if (act == 0 || act == 2)
            {
                var u = new INPUT { type = INPUT_MOUSE };
                u.U.mi.dwFlags = upFlag;
                list.Add(u);
            }
            if (list.Count > 0) SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
        }

        public static void ScrollMouse(int dx, int dy)
        {
            var list = new List<INPUT>();
            if (dy != 0)
            {
                var v = new INPUT { type = INPUT_MOUSE };
                v.U.mi.dwFlags = MOUSEEVENTF_WHEEL;
                v.U.mi.mouseData = unchecked((uint)(dy * 120));
                list.Add(v);
            }
            if (dx != 0)
            {
                var h = new INPUT { type = INPUT_MOUSE };
                h.U.mi.dwFlags = MOUSEEVENTF_HWHEEL;
                h.U.mi.mouseData = unchecked((uint)(dx * 120));
                list.Add(h);
            }
            if (list.Count > 0) SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
        }

        public static void SendUnicodeText(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            var list = new List<INPUT>(text.Length * 2);
            foreach (char ch in text)
            {
                var down = new INPUT { type = INPUT_KEYBOARD };
                down.U.ki.wScan = ch;
                down.U.ki.dwFlags = KEYEVENTF_UNICODE;
                list.Add(down);

                var up = new INPUT { type = INPUT_KEYBOARD };
                up.U.ki.wScan = ch;
                up.U.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
                list.Add(up);
            }
            SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
        }

        private static bool IsExtendedVk(ushort vk)
        {
            return vk == 0x21 || vk == 0x22 || vk == 0x23 || vk == 0x24 ||
                   vk == 0x25 || vk == 0x26 || vk == 0x27 || vk == 0x28 ||
                   vk == 0x2D || vk == 0x2E || vk == 0x5B || vk == 0x5C ||
                   vk == 0x5D || vk == 0xA3 || vk == 0xA5 || vk == 0x6F;
        }

        public static void SendVk(ushort vk, bool down, bool up)
        {
            uint ext = IsExtendedVk(vk) ? KEYEVENTF_EXTENDEDKEY : 0u;
            var list = new List<INPUT>(2);
            if (down)
            {
                var d = new INPUT { type = INPUT_KEYBOARD };
                d.U.ki.wVk = vk;
                d.U.ki.dwFlags = ext;
                list.Add(d);
            }
            if (up)
            {
                var u = new INPUT { type = INPUT_KEYBOARD };
                u.U.ki.wVk = vk;
                u.U.ki.dwFlags = ext | KEYEVENTF_KEYUP;
                list.Add(u);
            }
            if (list.Count > 0) SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
        }

        public static void SendNamedKey(string name)
        {
            if (string.IsNullOrEmpty(name)) return;
            ushort vk = 0;
            switch (name.ToLowerInvariant())
            {
                case "up": vk = 0x26; break;
                case "down": vk = 0x28; break;
                case "left": vk = 0x25; break;
                case "right": vk = 0x27; break;
                case "ok":
                case "enter": vk = 0x0D; break;
                case "esc": vk = 0x1B; break;
                case "bs": vk = 0x08; break;
                case "tab": vk = 0x09; break;
                case "del": vk = 0x2E; break;
                case "back": vk = 0xA6; break;       // VK_BROWSER_BACK
                case "home": vk = 0x5B; break;       // VK_LWIN (Start menu / Home)
                case "menu": vk = 0x5D; break;       // VK_APPS
                case "vol_up": vk = 0xAF; break;
                case "vol_down": vk = 0xAE; break;
                case "mute": vk = 0xAD; break;
                case "play_pause": vk = 0xB3; break;
                case "next": vk = 0xB0; break;
                case "prev": vk = 0xB1; break;
            }
            if (vk != 0) SendVk(vk, true, true);
        }

        private static ushort HidToVk(int k)
        {
            if (k >= 0x04 && k <= 0x1D) return (ushort)(0x41 + (k - 0x04)); // A..Z
            if (k >= 0x1E && k <= 0x26) return (ushort)(0x31 + (k - 0x1E)); // 1..9
            if (k == 0x27) return 0x30; // 0
            switch (k)
            {
                case 0x28: return 0x0D; // Enter
                case 0x29: return 0x1B; // Esc
                case 0x2A: return 0x08; // Backspace
                case 0x2B: return 0x09; // Tab
                case 0x2C: return 0x20; // Space
                case 0x2D: return 0xBD; // -
                case 0x2E: return 0xBB; // =
                case 0x2F: return 0xDB; // [
                case 0x30: return 0xDD; // ]
                case 0x31: return 0xDC; // \
                case 0x33: return 0xBA; // ;
                case 0x34: return 0xDE; // '
                case 0x35: return 0xC0; // `
                case 0x36: return 0xBC; // ,
                case 0x37: return 0xBE; // .
                case 0x38: return 0xBF; // /
                case 0x39: return 0x14; // Caps Lock
                case 0x3A: case 0x3B: case 0x3C: case 0x3D: case 0x3E: case 0x3F:
                case 0x40: case 0x41: case 0x42: case 0x43: case 0x44: case 0x45:
                    return (ushort)(0x70 + (k - 0x3A)); // F1..F12
                case 0x49: return 0x2D; // Insert
                case 0x4A: return 0x24; // Home
                case 0x4B: return 0x21; // PageUp
                case 0x4C: return 0x2E; // Delete
                case 0x4D: return 0x23; // End
                case 0x4E: return 0x22; // PageDown
                case 0x4F: return 0x27; // Right
                case 0x50: return 0x25; // Left
                case 0x51: return 0x28; // Down
                case 0x52: return 0x26; // Up
            }
            return 0;
        }

        public static void SendHid(int mod, int hidKey)
        {
            ushort vk = HidToVk(hidKey);
            if (vk == 0) return;

            var mods = new List<ushort>();
            if ((mod & 0x01) != 0) mods.Add(0xA2); // LCtrl
            if ((mod & 0x02) != 0) mods.Add(0xA0); // LShift
            if ((mod & 0x04) != 0) mods.Add(0xA4); // LAlt
            if ((mod & 0x08) != 0) mods.Add(0x5B); // LWin
            if ((mod & 0x10) != 0) mods.Add(0xA3); // RCtrl
            if ((mod & 0x20) != 0) mods.Add(0xA1); // RShift
            if ((mod & 0x40) != 0) mods.Add(0xA5); // RAlt (AltGr)
            if ((mod & 0x80) != 0) mods.Add(0x5C); // RWin

            foreach (ushort m in mods) SendVk(m, true, false);
            SendVk(vk, true, true);
            for (int i = mods.Count - 1; i >= 0; i--) SendVk(mods[i], false, true);
        }
    }

    internal sealed class Config
    {
        public int Port = 8765;
        public string Token = "";

        private static string ConfigPath()
        {
            string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LelaRemote");
            Directory.CreateDirectory(dir);
            return Path.Combine(dir, "config.ini");
        }

        public static Config Load()
        {
            var cfg = new Config();
            try
            {
                string p = ConfigPath();
                if (!File.Exists(p)) return cfg;
                foreach (string line in File.ReadAllLines(p, Encoding.UTF8))
                {
                    int eq = line.IndexOf('=');
                    if (eq <= 0) continue;
                    string k = line.Substring(0, eq).Trim();
                    string v = line.Substring(eq + 1).Trim();
                    if (k == "port") { int n; if (int.TryParse(v, out n) && n > 0 && n <= 65535) cfg.Port = n; }
                    else if (k == "token") cfg.Token = v;
                }
            }
            catch { }
            return cfg;
        }

        public void Save()
        {
            try
            {
                File.WriteAllLines(ConfigPath(), new[] { "port=" + Port, "token=" + Token }, Encoding.UTF8);
            }
            catch { }
        }

        public static bool IsAutostartEnabled()
        {
            try
            {
                using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", false))
                {
                    return key != null && key.GetValue("LelaRemote") != null;
                }
            }
            catch { return false; }
        }

        public static void SetAutostart(bool enable)
        {
            try
            {
                using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", true))
                {
                    if (key == null) return;
                    if (enable) key.SetValue("LelaRemote", "\"" + Application.ExecutablePath + "\" --minimized");
                    else key.DeleteValue("LelaRemote", false);
                }
            }
            catch { }
        }
    }

    internal sealed class TapDiagEvent
    {
        public DateTime Time;
        public double Sh, Pw, Pow, Ma, Gd, Ax, Th, Hx, Hy, Hz;
        public bool Ok, Cal;
        public string Rsn;
        public Point CursorPos;
    }

    internal sealed class TapCalibForm : Form
    {
        private static readonly PointF[] TARGET_NORM = new[]
        {
            new PointF(0.50f, 0.50f),
            new PointF(0.14f, 0.18f),
            new PointF(0.86f, 0.18f),
            new PointF(0.86f, 0.82f),
            new PointF(0.14f, 0.82f),
            new PointF(0.50f, 0.16f),
            new PointF(0.88f, 0.50f),
            new PointF(0.50f, 0.84f),
            new PointF(0.12f, 0.50f)
        };

        private const int TARGET_RADIUS = 40;
        private const int HIT_TOLERANCE = 72;

        private readonly Func<double, double, double, double, double, bool, bool> _sendCalFn;
        private readonly List<TapDiagEvent> _events = new List<TapDiagEvent>();
        private readonly List<int> _hitOffsets = new List<int>();
        private int _targetIdx = 0;
        private bool _done = false;
        private string _lastFlashMsg = "";
        private int _lastFlashOk = 0; // 0=none, 1=hit, 2=reject
        private int _flashUntilTick = 0;
        private int _targetShownTick = Environment.TickCount;

        private readonly Label _hudTitle;
        private readonly Label _hudDiag;
        private readonly Button _btnSkip;
        private readonly Button _btnRestart;
        private readonly Button _btnApply;
        private readonly Button _btnClose;

        public int CurrentTargetIndex { get { return _done ? -1 : _targetIdx; } }

        public Point CurrentTargetScreenPoint()
        {
            if (_done || _targetIdx < 0 || _targetIdx >= TARGET_NORM.Length) return Point.Empty;
            PointF p = TARGET_NORM[_targetIdx];
            return new Point((int)(ClientSize.Width * p.X), (int)(ClientSize.Height * p.Y));
        }

        public TapCalibForm(Func<double, double, double, double, double, bool, bool> sendCalFn)
        {
            _sendCalFn = sendCalFn;
            Text = "LelaRemote Zielscheiben-Test & Tap-Kalibrierung";
            FormBorderStyle = FormBorderStyle.None;
            WindowState = FormWindowState.Maximized;
            TopMost = true;
            DoubleBuffered = true;
            KeyPreview = true;
            BackColor = Color.FromArgb(15, 23, 42);
            ForeColor = Color.White;

            var hud = new Panel
            {
                Dock = DockStyle.Top,
                Height = 76,
                BackColor = Color.FromArgb(24, 34, 56),
                Padding = new Padding(16, 10, 16, 10)
            };

            _hudTitle = new Label
            {
                Left = 18, Top = 10, Width = 560, Height = 26,
                Font = new Font("Segoe UI", 12f, FontStyle.Bold),
                ForeColor = Color.White,
                Text = "Ziel 1 / 9 · Ziele auf den Kreis und klopfe zum Klicken"
            };
            _hudDiag = new Label
            {
                Left = 18, Top = 38, Width = 860, Height = 24,
                Font = new Font("Consolas", 9.5f),
                ForeColor = Color.FromArgb(148, 163, 184),
                Text = "Warte auf Klopf-Signale vom Tab5... (Desktop-Log: %APPDATA%\\LelaRemote\\tap_session.csv)"
            };

            _btnClose = MakeHudBtn("Schließen (ESC)", Color.FromArgb(71, 85, 105), 140);
            _btnClose.Click += (s, e) => Close();

            _btnApply = MakeHudBtn("An Gerät senden", Color.FromArgb(22, 163, 74), 170);
            _btnApply.Enabled = false;
            _btnApply.Click += OnApplyCalibration;

            _btnRestart = MakeHudBtn("Neu starten", Color.FromArgb(51, 65, 85), 120);
            _btnRestart.Click += (s, e) => ResetSession();

            _btnSkip = MakeHudBtn("Überspringen", Color.FromArgb(51, 65, 85), 120);
            _btnSkip.Click += (s, e) => AdvanceTarget();

            hud.Resize += (s, e) =>
            {
                int x = hud.ClientSize.Width - 16;
                x -= _btnClose.Width; _btnClose.Location = new Point(x, 18); x -= 10;
                x -= _btnApply.Width; _btnApply.Location = new Point(x, 18); x -= 10;
                x -= _btnRestart.Width; _btnRestart.Location = new Point(x, 18); x -= 10;
                x -= _btnSkip.Width; _btnSkip.Location = new Point(x, 18);
                _hudDiag.Width = Math.Max(320, x - 30);
            };

            hud.Controls.AddRange(new Control[] { _hudTitle, _hudDiag, _btnSkip, _btnRestart, _btnApply, _btnClose });
            Controls.Add(hud);

            KeyDown += (s, e) => { if (e.KeyCode == Keys.Escape) Close(); };
            MouseDown += OnCanvasMouseDown;
        }

        private static Button MakeHudBtn(string text, Color bg, int w)
        {
            var b = new Button
            {
                Text = text,
                Width = w,
                Height = 38,
                BackColor = bg,
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat,
                Font = new Font("Segoe UI", 9.5f, FontStyle.Bold)
            };
            b.FlatAppearance.BorderSize = 0;
            return b;
        }

        private void ResetSession()
        {
            _events.Clear();
            _hitOffsets.Clear();
            _targetIdx = 0;
            _done = false;
            _lastFlashMsg = "";
            _lastFlashOk = 0;
            _targetShownTick = Environment.TickCount;
            _btnApply.Enabled = false;
            _btnSkip.Enabled = true;
            RefreshHud();
            Invalidate();
        }

        private void AdvanceTarget()
        {
            if (_done) return;
            _targetIdx++;
            _targetShownTick = Environment.TickCount;
            if (_targetIdx >= TARGET_NORM.Length)
            {
                _done = true;
                _btnSkip.Enabled = false;
            }
            RefreshHud();
            Invalidate();
        }

        public void OnTapDiag(TapDiagEvent ev)
        {
            if (IsDisposed) return;
            _events.Add(ev);
            _btnApply.Enabled = (_events.Count >= 3);

            string line = string.Format(CultureInfo.InvariantCulture,
                "{0} | sh={1:F3}g | preW={2:F1}°/s | postW={3:F1}°/s | min|a|={4:F2}g | gd={5:F4} | ({6})",
                ev.Ok ? "OK" : ("GEFILTERT: " + ev.Rsn),
                ev.Sh, ev.Pw, ev.Pow, ev.Ma, ev.Gd,
                ev.Cal ? string.Format(CultureInfo.InvariantCulture, "Schwelle {0:F2}g", ev.Th) : "Standard");
            _hudDiag.Text = line;
            _hudDiag.ForeColor = ev.Ok ? Color.FromArgb(74, 222, 128) : Color.FromArgb(251, 191, 36);

            if (!ev.Ok)
            {
                _lastFlashMsg = "Verworfen (" + ev.Rsn + ", " + ev.Sh.ToString("F2", CultureInfo.InvariantCulture) + "g)";
                _lastFlashOk = 2;
                _flashUntilTick = Environment.TickCount + 1400;
            }
            RefreshHud();
            Invalidate();
        }

        private void OnCanvasMouseDown(object sender, MouseEventArgs e)
        {
            if (_done || e.Button != MouseButtons.Left) return;
            Point center = CurrentTargetScreenPoint();
            double dist = Math.Sqrt(Math.Pow(e.X - center.X, 2) + Math.Pow(e.Y - center.Y, 2));
            if (dist <= HIT_TOLERANCE)
            {
                int offPx = (int)Math.Round(dist);
                _hitOffsets.Add(offPx);
                _lastFlashMsg = string.Format("Treffer! Abweichung {0} px", offPx);
                _lastFlashOk = 1;
                _flashUntilTick = Environment.TickCount + 1000;
                AdvanceTarget();
            }
            else
            {
                _lastFlashMsg = string.Format("Daneben ({0} px vom Zentrum)", (int)Math.Round(dist));
                _lastFlashOk = 2;
                _flashUntilTick = Environment.TickCount + 900;
                Invalidate();
            }
        }

        private void RefreshHud()
        {
            int okCnt = 0, rejCnt = 0;
            foreach (var ev in _events) { if (ev.Ok) okCnt++; else rejCnt++; }
            if (_done)
            {
                _hudTitle.Text = string.Format("Test abgeschlossen · {0}/9 Treffer · {1} OK / {2} gefiltert",
                    _hitOffsets.Count, okCnt, rejCnt);
            }
            else
            {
                _hudTitle.Text = string.Format("Ziel {0} / 9 · Treffer: {1} · Erkannte Klopfer: {2} · Gefiltert: {3}",
                    _targetIdx + 1, _hitOffsets.Count, okCnt, rejCnt);
            }
        }

        private void ComputeRecommendedCal(out double medSh, out double thresh, out double ax, out double ay, out double az, out int usedSamples)
        {
            var valid = new List<TapDiagEvent>();
            foreach (var ev in _events)
            {
                if (ev.Sh >= 0.10 && ev.Sh <= 2.1 && ev.Ma >= 0.85 && ev.Gd >= 0.97)
                {
                    valid.Add(ev);
                }
            }
            if (valid.Count < 3) valid = new List<TapDiagEvent>(_events);
            usedSamples = valid.Count;
            if (valid.Count == 0)
            {
                medSh = 0.25; thresh = 0.13; ax = 1; ay = 0; az = 0;
                return;
            }

            var peaks = new List<double>();
            foreach (var ev in valid) peaks.Add(ev.Sh);
            peaks.Sort();
            medSh = peaks[peaks.Count / 2];
            thresh = Math.Max(0.10, Math.Min(1.05, 0.55 * medSh));

            double sx = valid[0].Hx, sy = valid[0].Hy, sz = valid[0].Hz;
            for (int i = 1; i < valid.Count; i++)
            {
                double dot = valid[i].Hx * sx + valid[i].Hy * sy + valid[i].Hz * sz;
                double sgn = (dot < 0) ? -1.0 : 1.0;
                sx += sgn * valid[i].Hx;
                sy += sgn * valid[i].Hy;
                sz += sgn * valid[i].Hz;
            }
            double norm = Math.Sqrt(sx * sx + sy * sy + sz * sz);
            if (norm > 0.1) { ax = sx / norm; ay = sy / norm; az = sz / norm; }
            else { ax = 1; ay = 0; az = 0; }
        }

        private void OnApplyCalibration(object sender, EventArgs e)
        {
            double med, th, ax, ay, az;
            int used;
            ComputeRecommendedCal(out med, out th, out ax, out ay, out az, out used);
            bool ack = _sendCalFn(med, th, ax, ay, az, false);
            MessageBox.Show(this,
                string.Format(CultureInfo.InvariantCulture,
                    "Kalibrierung aus {0} Impulsen berechnet und ans Gerät gesendet{1}:\n\n" +
                    "Median-Impuls: {2:F3} g\nNeue Basisschwelle: {3:F3} g\n3D-Achse: ({4:F2}, {5:F2}, {6:F2})",
                    used, ack ? " (ACK bestätigt)" : " (UDP gesendet)", med, th, ax, ay, az),
                "LelaRemote Kalibrierung", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;

            if (_flashUntilTick != 0 && unchecked(_flashUntilTick - Environment.TickCount) > 0 && !string.IsNullOrEmpty(_lastFlashMsg))
            {
                using (var f = new Font("Segoe UI", 13f, FontStyle.Bold))
                using (var b = new SolidBrush(_lastFlashOk == 1 ? Color.FromArgb(74, 222, 128) : Color.FromArgb(251, 191, 36)))
                {
                    SizeF sz = g.MeasureString(_lastFlashMsg, f);
                    g.DrawString(_lastFlashMsg, f, b, (ClientSize.Width - sz.Width) / 2f, 92);
                }
            }

            if (_done)
            {
                double med, th, ax, ay, az;
                int used;
                ComputeRecommendedCal(out med, out th, out ax, out ay, out az, out used);

                int okCnt = 0;
                var reasons = new Dictionary<string, int>();
                foreach (var ev in _events)
                {
                    if (ev.Ok) okCnt++;
                    else
                    {
                        int c; reasons.TryGetValue(ev.Rsn, out c);
                        reasons[ev.Rsn] = c + 1;
                    }
                }
                double avgOff = 0;
                if (_hitOffsets.Count > 0)
                {
                    foreach (int o in _hitOffsets) avgOff += o;
                    avgOff /= _hitOffsets.Count;
                }
                var rList = new List<string>();
                foreach (var kv in reasons) rList.Add(kv.Key + ":" + kv.Value);

                Rectangle card = new Rectangle((ClientSize.Width - 620) / 2, (ClientSize.Height - 280) / 2 + 20, 620, 280);
                using (var cb = new SolidBrush(Color.FromArgb(30, 41, 59)))
                using (var cp = new Pen(Color.FromArgb(56, 189, 248), 2))
                {
                    g.FillRectangle(cb, card);
                    g.DrawRectangle(cp, card);
                }
                using (var ft = new Font("Segoe UI", 16f, FontStyle.Bold))
                using (var fb = new Font("Segoe UI", 11.5f))
                using (var tw = new SolidBrush(Color.White))
                using (var tm = new SolidBrush(Color.FromArgb(203, 213, 225)))
                {
                    g.DrawString("Zielscheiben-Auswertung abgeschlossen", ft, tw, card.X + 24, card.Y + 22);
                    string body = string.Format(CultureInfo.InvariantCulture,
                        "Treffer auf Ziel: {0} / 9   (Ø Abstand: {1:F1} px)\n" +
                        "Klopf-Events: {2} akzeptiert, {3} verworfen\n" +
                        "Filtergründe: {4}\n\n" +
                        "Empfohlene Kalibrierung ({5} Samples):\n" +
                        "Median = {6:F3} g  ·  Basisschwelle = {7:F3} g  ·  Achse = ({8:F2}, {9:F2}, {10:F2})\n\n" +
                        "Klicke oben auf \"An Gerät senden\" oder lies %APPDATA%\\LelaRemote\\tap_session.csv aus.",
                        _hitOffsets.Count, avgOff, okCnt, _events.Count - okCnt,
                        rList.Count > 0 ? string.Join(", ", rList.ToArray()) : "keine",
                        used, med, th, ax, ay, az);
                    g.DrawString(body, fb, tm, new RectangleF(card.X + 24, card.Y + 66, card.Width - 48, 195));
                }
                return;
            }

            Point pt = CurrentTargetScreenPoint();
            using (var penOut = new Pen(Color.FromArgb(56, 189, 248), 3f))
            using (var penTol = new Pen(Color.FromArgb(90, 56, 189, 248), 1.5f) { DashStyle = DashStyle.Dash })
            using (var fillMid = new SolidBrush(Color.FromArgb(22, 163, 74)))
            using (var fillCenter = new SolidBrush(Color.FromArgb(250, 204, 21)))
            {
                g.DrawEllipse(penTol, pt.X - HIT_TOLERANCE, pt.Y - HIT_TOLERANCE, HIT_TOLERANCE * 2, HIT_TOLERANCE * 2);
                g.DrawEllipse(penOut, pt.X - TARGET_RADIUS, pt.Y - TARGET_RADIUS, TARGET_RADIUS * 2, TARGET_RADIUS * 2);
                g.FillEllipse(fillMid, pt.X - 18, pt.Y - 18, 36, 36);
                g.FillEllipse(fillCenter, pt.X - 6, pt.Y - 6, 12, 12);
                using (var fl = new Font("Segoe UI", 11f, FontStyle.Bold))
                using (var wb = new SolidBrush(Color.White))
                {
                    g.DrawString("#" + (_targetIdx + 1), fl, wb, pt.X - 12, pt.Y + TARGET_RADIUS + 8);
                }
            }
        }
    }

    internal sealed class TrayApp : ApplicationContext
    {
        private const int DISCOVERY_BEACON_PORT = 8766;
        private readonly NotifyIcon _tray;
        private readonly ToolStripMenuItem _statusItem;
        private readonly ToolStripMenuItem _ipItem;
        private readonly JavaScriptSerializer _json = new JavaScriptSerializer();
        private Config _cfg;
        private UdpClient _udp;
        private Thread _thread;
        private Thread _beaconThread;
        private volatile bool _running = true;
        private volatile bool _exiting = false;
        private volatile bool _listenerOk = false;
        private string _lastStatusText = "Starte...";
        private string _lastPeer = "noch keine";
        private long _packetCount = 0;
        private int _lastUiTick = 0;

        private Form _statusForm;
        private TapCalibForm _calibForm;
        private volatile IPAddress _lastTab5Ip;
        private Panel _bannerPanel;
        private Label _bannerLbl;
        private Label _formIpLbl;
        private Label _activityLbl;
        private TextBox _txtPort;
        private TextBox _txtTok;
        private CheckBox _chkAuto;

        public TrayApp(bool startMinimized, bool openCalib)
        {
            _cfg = Config.Load();

            var menu = new ContextMenuStrip();
            _ipItem = new ToolStripMenuItem("IP: " + PrimaryLanIps() + " · Port " + _cfg.Port) { Enabled = false };
            _statusItem = new ToolStripMenuItem("Status: Bereit") { Enabled = false };
            menu.Items.Add(_ipItem);
            menu.Items.Add(_statusItem);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Zielscheiben-Test & Kalibrierung...", null, OnOpenCalib);
            menu.Items.Add("Status / Einstellungen...", null, OnShowStatus);
            menu.Items.Add("Firewall-Hinweis", null, OnFirewallHint);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Beenden", null, OnExit);

            _tray = new NotifyIcon
            {
                Icon = CreateTrayIcon(),
                Text = "LelaRemote Windows Companion (Port " + _cfg.Port + ")",
                ContextMenuStrip = menu,
                Visible = true
            };
            _tray.DoubleClick += OnShowStatus;
            _tray.MouseClick += (s, e) => { if (e.Button == MouseButtons.Left) ShowStatusForm(); };

            BuildStatusForm();
            StartListener();
            if (openCalib)
            {
                ShowCalibForm();
            }
            else if (!startMinimized)
            {
                ShowStatusForm();
            }
        }

        private static Icon CreateTrayIcon()
        {
            using (var bmp = new Bitmap(32, 32))
            {
                using (var g = Graphics.FromImage(bmp))
                {
                    g.Clear(Color.FromArgb(14, 165, 233));
                    using (var b = new SolidBrush(Color.White))
                    {
                        g.FillPolygon(b, new[] { new Point(9, 6), new Point(9, 25), new Point(15, 20), new Point(22, 24) });
                    }
                }
                IntPtr hIcon = bmp.GetHicon();
                try
                {
                    using (Icon tmp = Icon.FromHandle(hIcon))
                    {
                        return (Icon)tmp.Clone();
                    }
                }
                finally
                {
                    NativeInput.DestroyIcon(hIcon);
                }
            }
        }

        private static bool IsVirtualOrTunnel(NetworkInterface ni)
        {
            if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback ||
                ni.NetworkInterfaceType == NetworkInterfaceType.Tunnel) return true;
            string n = (ni.Name + " " + ni.Description).ToLowerInvariant();
            return n.Contains("vethernet") || n.Contains("wsl") || n.Contains("hyper-v") ||
                   n.Contains("default switch") || n.Contains("nordlynx") || n.Contains("bluetooth") ||
                   n.Contains("loopback") || n.Contains("wireguard") || n.Contains("tap-");
        }

        private static string PrimaryLanIps()
        {
            var primary = new List<string>();
            var fallback = new List<string>();
            try
            {
                foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus != OperationalStatus.Up) continue;
                    if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                    bool virt = IsVirtualOrTunnel(ni);
                    foreach (var ua in ni.GetIPProperties().UnicastAddresses)
                    {
                        if (ua.Address.AddressFamily == AddressFamily.InterNetwork)
                        {
                            string ip = ua.Address.ToString();
                            if (!virt) primary.Add(ip);
                            else fallback.Add(ip);
                        }
                    }
                }
            }
            catch { }
            var list = primary.Count > 0 ? primary : fallback;
            return list.Count > 0 ? string.Join(", ", list.ToArray()) : "127.0.0.1";
        }

        private void StartListener()
        {
            StopListener();
            _running = true;
            try
            {
                _udp = new UdpClient(_cfg.Port);
                _udp.EnableBroadcast = true;
                _listenerOk = true;
                _thread = new Thread(ListenLoop) { IsBackground = true };
                _thread.Start();
                _beaconThread = new Thread(BeaconLoop) { IsBackground = true };
                _beaconThread.Start();
                UpdateStatus("Läuft auf UDP " + _cfg.Port);
            }
            catch (Exception ex)
            {
                _listenerOk = false;
                UpdateStatus("Fehler Port " + _cfg.Port + ": " + ex.Message);
            }
        }

        private void StopListener()
        {
            _running = false;
            try { if (_udp != null) _udp.Close(); } catch { }
            _udp = null;
        }

        private void BeaconLoop()
        {
            while (_running)
            {
                try
                {
                    bool hasTok = !string.IsNullOrEmpty(_cfg.Token);
                    string payload = "{\"c\":\"beacon\",\"os\":\"win\",\"name\":" + _json.Serialize(Environment.MachineName) +
                                     ",\"port\":" + _cfg.Port + ",\"auth\":" + (hasTok ? "true" : "false") + "}";
                    byte[] bytes = Encoding.UTF8.GetBytes(payload);

                    foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
                    {
                        if (ni.OperationalStatus != OperationalStatus.Up) continue;
                        if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback ||
                            ni.NetworkInterfaceType == NetworkInterfaceType.Tunnel) continue;
                        foreach (var ua in ni.GetIPProperties().UnicastAddresses)
                        {
                            if (ua.Address.AddressFamily != AddressFamily.InterNetwork || ua.IPv4Mask == null) continue;
                            try
                            {
                                byte[] ipB = ua.Address.GetAddressBytes();
                                byte[] mkB = ua.IPv4Mask.GetAddressBytes();
                                if (ipB.Length != 4 || mkB.Length != 4) continue;
                                byte[] bcB = new byte[4];
                                for (int i = 0; i < 4; i++) bcB[i] = (byte)(ipB[i] | ~mkB[i]);
                                var bcastEp = new IPEndPoint(new IPAddress(bcB), DISCOVERY_BEACON_PORT);
                                using (var bc = new UdpClient(new IPEndPoint(ua.Address, 0)))
                                {
                                    bc.EnableBroadcast = true;
                                    bc.Send(bytes, bytes.Length, bcastEp);
                                }
                            }
                            catch { }
                        }
                    }
                }
                catch { }

                for (int i = 0; i < 15 && _running; i++)
                {
                    Thread.Sleep(200);
                }
            }
        }

        private void RefreshUiNow()
        {
            string lanIps = PrimaryLanIps();
            _statusItem.Text = "Status: " + _lastStatusText;
            _ipItem.Text = "IP: " + lanIps + " · Port " + _cfg.Port;
            _tray.Text = "LelaRemote (" + (_listenerOk ? "AKTIV · UDP " + _cfg.Port : "FEHLER") + ")";

            if (_statusForm != null && !_statusForm.IsDisposed)
            {
                if (_listenerOk)
                {
                    _bannerPanel.BackColor = Color.FromArgb(22, 163, 74);
                    _bannerLbl.Text = "●  AKTIV – Wartet auf Tab5 (UDP " + _cfg.Port + ")";
                }
                else
                {
                    _bannerPanel.BackColor = Color.FromArgb(220, 38, 38);
                    _bannerLbl.Text = "●  FEHLER – " + _lastStatusText;
                }
                _formIpLbl.Text = "LAN-IP: " + lanIps + "  ·  UDP " + _cfg.Port + " (Beacon " + DISCOVERY_BEACON_PORT + ")";
                long cnt = Interlocked.Read(ref _packetCount);
                _activityLbl.Text = "Letzte Aktivität: " + _lastPeer + "  ·  Pakete: " + cnt;
            }
        }

        private void UpdateStatus(string text)
        {
            _lastStatusText = text;
            try
            {
                if (_statusForm != null && !_statusForm.IsDisposed && _statusForm.IsHandleCreated && _statusForm.InvokeRequired)
                {
                    _statusForm.BeginInvoke(new Action(RefreshUiNow));
                    return;
                }
                if (_tray.ContextMenuStrip != null && _tray.ContextMenuStrip.InvokeRequired)
                {
                    _tray.ContextMenuStrip.BeginInvoke(new Action(RefreshUiNow));
                    return;
                }
                RefreshUiNow();
            }
            catch { }
        }

        private void NotePacketActivity(IPEndPoint ep)
        {
            Interlocked.Increment(ref _packetCount);
            int now = Environment.TickCount;
            if (unchecked(now - _lastUiTick) < 250) return;
            _lastUiTick = now;
            _lastPeer = ep.Address + " (" + DateTime.Now.ToString("HH:mm:ss") + ")";
            try
            {
                if (_statusForm != null && !_statusForm.IsDisposed && _statusForm.IsHandleCreated && _statusForm.InvokeRequired)
                {
                    _statusForm.BeginInvoke(new Action(RefreshUiNow));
                }
                else if (_tray.ContextMenuStrip != null && _tray.ContextMenuStrip.InvokeRequired)
                {
                    _tray.ContextMenuStrip.BeginInvoke(new Action(RefreshUiNow));
                }
            }
            catch { }
        }

        private void ListenLoop()
        {
            var ep = new IPEndPoint(IPAddress.Any, 0);
            while (_running && _udp != null)
            {
                try
                {
                    byte[] data = _udp.Receive(ref ep);
                    string raw = Encoding.UTF8.GetString(data);
                    HandlePacket(raw, ep);
                }
                catch (SocketException)
                {
                    if (!_running) break;
                }
                catch (ObjectDisposedException)
                {
                    break;
                }
                catch { }
            }
        }

        private static int GetInt(Dictionary<string, object> d, string k, int def)
        {
            object v;
            if (!d.TryGetValue(k, out v) || v == null) return def;
            try { return Convert.ToInt32(v); } catch { return def; }
        }

        private static string GetStr(Dictionary<string, object> d, string k)
        {
            object v;
            return (d.TryGetValue(k, out v) && v != null) ? v.ToString() : "";
        }

        private static double GetDbl(Dictionary<string, object> d, string k, double def)
        {
            object v;
            if (!d.TryGetValue(k, out v) || v == null) return def;
            try { return Convert.ToDouble(v, CultureInfo.InvariantCulture); } catch { return def; }
        }

        private bool SendTapCalToTab5(double med, double thresh, double ax, double ay, double az, bool reset)
        {
            IPAddress ip = _lastTab5Ip;
            if (ip == null) return false;
            try
            {
                string msg = reset
                    ? "{\"c\":\"settapcal\",\"reset\":1"
                    : string.Format(CultureInfo.InvariantCulture,
                        "{{\"c\":\"settapcal\",\"med\":{0:F3},\"th\":{1:F3},\"ax\":{2:F3},\"ay\":{3:F3},\"az\":{4:F3}",
                        med, thresh, ax, ay, az);
                if (!string.IsNullOrEmpty(_cfg.Token))
                {
                    msg += ",\"t\":" + _json.Serialize(_cfg.Token);
                }
                msg += "}";
                byte[] bytes = Encoding.UTF8.GetBytes(msg);
                using (var cli = new UdpClient())
                {
                    cli.Client.ReceiveTimeout = 450;
                    cli.Send(bytes, bytes.Length, new IPEndPoint(ip, DISCOVERY_BEACON_PORT));
                    var ackEp = new IPEndPoint(IPAddress.Any, 0);
                    byte[] rx = cli.Receive(ref ackEp);
                    string rxStr = Encoding.UTF8.GetString(rx);
                    return rxStr.Contains("tapcal_ack");
                }
            }
            catch { return false; }
        }

        private void LogTapDiagCsv(TapDiagEvent ev)
        {
            try
            {
                string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LelaRemote");
                Directory.CreateDirectory(dir);
                string csvPath = Path.Combine(dir, "tap_session.csv");
                bool needHeader = !File.Exists(csvPath);

                int tIdx = -1;
                int tx = 0, ty = 0;
                double dist = -1.0;
                if (_calibForm != null && !_calibForm.IsDisposed)
                {
                    tIdx = _calibForm.CurrentTargetIndex;
                    Point tp = _calibForm.CurrentTargetScreenPoint();
                    tx = tp.X; ty = tp.Y;
                    if (tIdx >= 0) dist = Math.Sqrt(Math.Pow(ev.CursorPos.X - tx, 2) + Math.Pow(ev.CursorPos.Y - ty, 2));
                }

                var sb = new StringBuilder();
                if (needHeader)
                {
                    sb.AppendLine("ts,target_idx,target_x,target_y,cursor_x,cursor_y,dist_px,sh,prew,postw,mina,gd,ax,ok,rsn,th,cal,hx,hy,hz");
                }
                sb.AppendFormat(CultureInfo.InvariantCulture,
                    "{0},{1},{2},{3},{4},{5},{6:F1},{7:F3},{8:F1},{9:F1},{10:F3},{11:F4},{12:F2},{13},{14},{15:F3},{16},{17:F3},{18:F3},{19:F3}\n",
                    ev.Time.ToString("yyyy-MM-ddTHH:mm:ss.fff"),
                    tIdx, tx, ty, ev.CursorPos.X, ev.CursorPos.Y, dist,
                    ev.Sh, ev.Pw, ev.Pow, ev.Ma, ev.Gd, ev.Ax,
                    ev.Ok ? 1 : 0, ev.Rsn, ev.Th, ev.Cal ? 1 : 0, ev.Hx, ev.Hy, ev.Hz);
                File.AppendAllText(csvPath, sb.ToString(), Encoding.UTF8);
            }
            catch { }
        }

        private void HandlePacket(string raw, IPEndPoint ep)
        {
            Dictionary<string, object> obj;
            try
            {
                obj = _json.Deserialize<Dictionary<string, object>>(raw);
            }
            catch { return; }
            if (obj == null) return;

            string cmd = GetStr(obj, "c");
            bool hasTok = !string.IsNullOrEmpty(_cfg.Token);
            if (cmd == "ping" && GetInt(obj, "discover", 0) == 1)
            {
                string reply = "{\"c\":\"pong\",\"os\":\"win\",\"name\":" + _json.Serialize(Environment.MachineName) +
                               ",\"port\":" + _cfg.Port + ",\"auth\":" + (hasTok ? "true" : "false") + "}";
                byte[] bytes = Encoding.UTF8.GetBytes(reply);
                try { _udp.Send(bytes, bytes.Length, ep); } catch { }
                NotePacketActivity(ep);
                return;
            }

            if (hasTok)
            {
                string tok = GetStr(obj, "t");
                if (tok != _cfg.Token) return;
            }

            _lastTab5Ip = ep.Address;

            if (cmd == "ping")
            {
                string reply = "{\"c\":\"pong\",\"os\":\"win\",\"name\":" + _json.Serialize(Environment.MachineName) +
                               ",\"port\":" + _cfg.Port + ",\"auth\":" + (hasTok ? "true" : "false") + "}";
                byte[] bytes = Encoding.UTF8.GetBytes(reply);
                try { _udp.Send(bytes, bytes.Length, ep); } catch { }
                NotePacketActivity(ep);
            }
            else if (cmd == "tapdiag")
            {
                var ev = new TapDiagEvent
                {
                    Time = DateTime.Now,
                    Sh = GetDbl(obj, "sh", 0),
                    Pw = GetDbl(obj, "pw", 0),
                    Pow = GetDbl(obj, "pow", 0),
                    Ma = GetDbl(obj, "ma", 1),
                    Gd = GetDbl(obj, "gd", 1),
                    Ax = GetDbl(obj, "ax", 1),
                    Th = GetDbl(obj, "th", 0.48),
                    Hx = GetDbl(obj, "hx", 1),
                    Hy = GetDbl(obj, "hy", 0),
                    Hz = GetDbl(obj, "hz", 0),
                    Ok = GetInt(obj, "ok", 0) != 0,
                    Cal = GetInt(obj, "cal", 0) != 0,
                    Rsn = GetStr(obj, "rsn"),
                    CursorPos = Cursor.Position
                };
                LogTapDiagCsv(ev);
                if (_calibForm != null && !_calibForm.IsDisposed && _calibForm.IsHandleCreated)
                {
                    try { _calibForm.BeginInvoke(new Action<TapDiagEvent>(_calibForm.OnTapDiag), ev); } catch { }
                }
                NotePacketActivity(ep);
            }
            else if (cmd == "move")
            {
                NativeInput.MoveMouse(GetInt(obj, "dx", 0), GetInt(obj, "dy", 0));
                NotePacketActivity(ep);
            }
            else if (cmd == "click")
            {
                NativeInput.ClickMouse(GetInt(obj, "b", 0), GetInt(obj, "a", 0));
                NotePacketActivity(ep);
            }
            else if (cmd == "scroll")
            {
                NativeInput.ScrollMouse(GetInt(obj, "dx", 0), GetInt(obj, "dy", 0));
                NotePacketActivity(ep);
            }
            else if (cmd == "text")
            {
                NativeInput.SendUnicodeText(GetStr(obj, "s"));
                NotePacketActivity(ep);
            }
            else if (cmd == "key")
            {
                NativeInput.SendNamedKey(GetStr(obj, "n"));
                NotePacketActivity(ep);
            }
            else if (cmd == "hid")
            {
                NativeInput.SendHid(GetInt(obj, "m", 0), GetInt(obj, "k", 0));
                NotePacketActivity(ep);
            }
        }

        private void BuildStatusForm()
        {
            _statusForm = new Form
            {
                Text = "LelaRemote Windows Companion",
                FormBorderStyle = FormBorderStyle.FixedDialog,
                MaximizeBox = false,
                StartPosition = FormStartPosition.CenterScreen,
                ClientSize = new Size(430, 376),
                BackColor = Color.FromArgb(24, 28, 36),
                ForeColor = Color.White,
                Icon = _tray.Icon
            };

            _bannerPanel = new Panel { Left = 14, Top = 14, Width = 402, Height = 44, BackColor = Color.FromArgb(22, 163, 74) };
            _bannerLbl = new Label
            {
                Text = "●  AKTIV",
                Dock = DockStyle.Fill,
                TextAlign = ContentAlignment.MiddleLeft,
                Padding = new Padding(12, 0, 8, 0),
                Font = new Font("Segoe UI", 10.5f, FontStyle.Bold),
                ForeColor = Color.White
            };
            _bannerPanel.Controls.Add(_bannerLbl);

            _formIpLbl = new Label
            {
                Text = "LAN-IP: ...",
                Left = 14, Top = 70, Width = 402, Height = 22,
                Font = new Font("Segoe UI", 9.5f, FontStyle.Bold),
                ForeColor = Color.FromArgb(148, 210, 255)
            };
            _activityLbl = new Label
            {
                Text = "Letzte Aktivität: noch keine  ·  Pakete: 0",
                Left = 14, Top = 96, Width = 402, Height = 22,
                Font = new Font("Segoe UI", 9f),
                ForeColor = Color.FromArgb(203, 213, 225)
            };

            var lblPort = new Label { Text = "UDP-Port:", Left = 14, Top = 138, Width = 110, ForeColor = Color.White };
            _txtPort = new TextBox { Text = _cfg.Port.ToString(), Left = 130, Top = 135, Width = 110 };

            var lblTok = new Label { Text = "Token (optional):", Left = 14, Top = 172, Width = 110, ForeColor = Color.White };
            _txtTok = new TextBox { Text = _cfg.Token, Left = 130, Top = 169, Width = 286 };

            _chkAuto = new CheckBox
            {
                Text = "Mit Windows starten (minimiert im Tray)",
                Left = 14, Top = 210, Width = 400,
                Checked = Config.IsAutostartEnabled(),
                ForeColor = Color.White
            };

            var btnCalib = new Button { Text = "Zielscheiben-Test & Tap-Kalibrierung...", Left = 14, Top = 250, Width = 402, Height = 38, BackColor = Color.FromArgb(22, 163, 74), ForeColor = Color.White, FlatStyle = FlatStyle.Flat, Font = new Font("Segoe UI", 9.5f, FontStyle.Bold) };
            btnCalib.FlatAppearance.BorderSize = 0;
            btnCalib.Click += OnOpenCalib;

            var btnSave = new Button { Text = "Speichern", Left = 14, Top = 312, Width = 120, Height = 38, BackColor = Color.FromArgb(14, 165, 233), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
            btnSave.FlatAppearance.BorderSize = 0;
            btnSave.Click += (s, e) =>
            {
                int p;
                if (!int.TryParse(_txtPort.Text.Trim(), out p) || p < 1 || p > 65535) p = 8765;
                _cfg.Port = p;
                _cfg.Token = _txtTok.Text.Trim();
                _cfg.Save();
                Config.SetAutostart(_chkAuto.Checked);
                StartListener();
            };

            var btnMin = new Button { Text = "In Tray minimieren", Left = 146, Top = 312, Width = 152, Height = 38, BackColor = Color.FromArgb(51, 65, 85), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
            btnMin.FlatAppearance.BorderSize = 0;
            btnMin.Click += (s, e) => MinimizeToTray();

            var btnExit = new Button { Text = "Beenden", Left = 310, Top = 312, Width = 106, Height = 38, BackColor = Color.FromArgb(185, 28, 28), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
            btnExit.FlatAppearance.BorderSize = 0;
            btnExit.Click += OnExit;

            _statusForm.Controls.AddRange(new Control[]
            {
                _bannerPanel, _formIpLbl, _activityLbl,
                lblPort, _txtPort, lblTok, _txtTok, _chkAuto,
                btnCalib, btnSave, btnMin, btnExit
            });

            _statusForm.FormClosing += (s, e) =>
            {
                if (!_exiting)
                {
                    e.Cancel = true;
                    MinimizeToTray();
                }
            };
        }

        private void MinimizeToTray()
        {
            if (_statusForm != null && !_statusForm.IsDisposed) _statusForm.Hide();
            _tray.ShowBalloonTip(2500, "LelaRemote aktiv", "Läuft im Hintergrund weiter (Klick auf Tray-Icon öffnet Status).", ToolTipIcon.Info);
        }

        private void ShowStatusForm()
        {
            if (_statusForm == null || _statusForm.IsDisposed) BuildStatusForm();
            _txtPort.Text = _cfg.Port.ToString();
            _txtTok.Text = _cfg.Token;
            _chkAuto.Checked = Config.IsAutostartEnabled();
            RefreshUiNow();
            _statusForm.Show();
            _statusForm.WindowState = FormWindowState.Normal;
            _statusForm.BringToFront();
            _statusForm.Activate();
        }

        private void ShowCalibForm()
        {
            if (_calibForm == null || _calibForm.IsDisposed)
            {
                _calibForm = new TapCalibForm(SendTapCalToTab5);
            }
            _calibForm.Show();
            _calibForm.BringToFront();
            _calibForm.Activate();
        }

        private void OnOpenCalib(object sender, EventArgs e)
        {
            ShowCalibForm();
        }

        private void OnShowStatus(object sender, EventArgs e)
        {
            ShowStatusForm();
        }

        private void OnFirewallHint(object sender, EventArgs e)
        {
            MessageBox.Show(
                "Falls das Tab5 den PC nicht erreicht, Windows Defender Firewall für UDP-Port " + _cfg.Port +
                " im privaten/öffentlichen Netzwerk freigeben:\n\nnetsh advfirewall firewall add rule name=\"LelaRemote\" dir=in action=allow protocol=UDP localport=" + _cfg.Port,
                "LelaRemote Firewall", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        private void OnExit(object sender, EventArgs e)
        {
            _exiting = true;
            _tray.Visible = false;
            StopListener();
            if (_statusForm != null && !_statusForm.IsDisposed)
            {
                try { _statusForm.Close(); _statusForm.Dispose(); } catch { }
            }
            if (_tray.Icon != null)
            {
                try { _tray.Icon.Dispose(); } catch { }
            }
            _tray.Dispose();
            Application.Exit();
        }
    }

    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            bool startMinimized = false;
            bool openCalib = false;
            if (args != null)
            {
                foreach (string a in args)
                {
                    if (string.Equals(a, "--minimized", StringComparison.OrdinalIgnoreCase))
                        startMinimized = true;
                    else if (string.Equals(a, "--calibrate", StringComparison.OrdinalIgnoreCase))
                        openCalib = true;
                }
            }
            bool createdNew;
            using (var mutex = new Mutex(true, "Local\\LelaRemoteWin_SingleInstance", out createdNew))
            {
                if (!createdNew)
                {
                    MessageBox.Show("LelaRemote läuft bereits (siehe Statusfenster oder System-Tray).", "LelaRemote", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new TrayApp(startMinimized, openCalib));
            }
        }
    }
}
