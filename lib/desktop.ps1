param(
  [Parameter(Position = 0)]
  [string]$Mode = 'input'
)

$ErrorActionPreference = 'Stop'

$source = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class DshDesktopInput
{
    private const uint INPUT_MOUSE = 0;
    private const uint INPUT_KEYBOARD = 1;

    private const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_UNICODE = 0x0004;

    private const uint MOUSEEVENTF_MOVE = 0x0001;
    private const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    private const uint MOUSEEVENTF_LEFTUP = 0x0004;
    private const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    private const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    private const uint MOUSEEVENTF_MIDDLEDOWN = 0x0020;
    private const uint MOUSEEVENTF_MIDDLEUP = 0x0040;
    private const uint MOUSEEVENTF_XDOWN = 0x0080;
    private const uint MOUSEEVENTF_XUP = 0x0100;
    private const uint MOUSEEVENTF_WHEEL = 0x0800;
    private const uint MOUSEEVENTF_HWHEEL = 0x1000;
    private const uint MOUSEEVENTF_ABSOLUTE = 0x8000;
    private const uint MOUSEEVENTF_VIRTUALDESK = 0x4000;

    private const ushort VK_SHIFT = 0x0010;
    private const ushort VK_LSHIFT = 0x00A0;
    private const ushort VK_LWIN = 0x005B;
    private const ushort VK_RWIN = 0x005C;
    private const ushort VK_LCONTROL = 0x00A2;
    private const ushort VK_RCONTROL = 0x00A3;
    private const ushort VK_LMENU = 0x00A4;
    private const ushort VK_RMENU = 0x00A5;
    private const ushort VK_RETURN = 0x000D;
    private const ushort VK_TAB = 0x0009;

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MOUSEINPUT
    {
        public int dx;
        public int dy;
        public uint mouseData;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct INPUTUNION
    {
        [FieldOffset(0)]
        public MOUSEINPUT mi;
        [FieldOffset(0)]
        public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT
    {
        public uint type;
        public INPUTUNION u;
    }

    private sealed class KeyDef
    {
        public ushort Vk;
        public bool Extended;
        public KeyDef(ushort vk, bool extended)
        {
            Vk = vk;
            Extended = extended;
        }
    }

    public sealed class DesktopState
    {
        public int CursorX;
        public int CursorY;
        public int ScreenX;
        public int ScreenY;
        public int ScreenWidth;
        public int ScreenHeight;
        public bool HasForeground;
        public string ForegroundTitle = "";
        public int ForegroundPid;
        public int WindowX;
        public int WindowY;
        public int WindowWidth;
        public int WindowHeight;
        public int ClientX;
        public int ClientY;
        public int ClientWidth;
        public int ClientHeight;
        public uint SystemDpi;
    }

    private static readonly Dictionary<string, KeyDef> KeyMap = BuildKeyMap();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int nIndex);

    [DllImport("user32.dll")]
    private static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    private static extern bool GetClientRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    private static extern bool ClientToScreen(IntPtr hWnd, ref POINT lpPoint);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern short VkKeyScanW(char ch);

    [DllImport("user32.dll")]
    private static extern bool SetProcessDpiAwarenessContext(IntPtr value);

    [DllImport("user32.dll")]
    private static extern bool SetProcessDPIAware();

    [DllImport("user32.dll")]
    private static extern uint GetDpiForSystem();

    [DllImport("winmm.dll")]
    private static extern uint timeBeginPeriod(uint uPeriod);

    private static uint GetSystemDpi()
    {
        try
        {
            uint dpi = GetDpiForSystem();
            if (dpi >= 48 && dpi <= 768)
            {
                return dpi;
            }
        }
        catch
        {
            // Older Windows versions without GetDpiForSystem fall back to 96.
        }
        return 96;
    }

    private static Dictionary<string, KeyDef> BuildKeyMap()
    {
        Dictionary<string, KeyDef> map = new Dictionary<string, KeyDef>(StringComparer.OrdinalIgnoreCase);
        Add(map, "enter", 0x0D, false);
        Add(map, "return", 0x0D, false);
        Add(map, "esc", 0x1B, false);
        Add(map, "escape", 0x1B, false);
        Add(map, "tab", 0x09, false);
        Add(map, "space", 0x20, false);
        Add(map, "spacebar", 0x20, false);
        Add(map, "backspace", 0x08, false);
        Add(map, "delete", 0x2E, true);
        Add(map, "del", 0x2E, true);
        Add(map, "insert", 0x2D, true);
        Add(map, "ins", 0x2D, true);
        Add(map, "home", 0x24, true);
        Add(map, "end", 0x23, true);
        Add(map, "pageup", 0x21, true);
        Add(map, "pgup", 0x21, true);
        Add(map, "pagedown", 0x22, true);
        Add(map, "pgdn", 0x22, true);
        Add(map, "left", 0x25, true);
        Add(map, "arrowleft", 0x25, true);
        Add(map, "up", 0x26, true);
        Add(map, "arrowup", 0x26, true);
        Add(map, "right", 0x27, true);
        Add(map, "arrowright", 0x27, true);
        Add(map, "down", 0x28, true);
        Add(map, "arrowdown", 0x28, true);
        Add(map, "capslock", 0x14, false);
        Add(map, "caps", 0x14, false);
        Add(map, "numlock", 0x90, true);
        Add(map, "scrolllock", 0x91, false);
        Add(map, "printscreen", 0x2C, true);
        Add(map, "prtsc", 0x2C, true);
        Add(map, "pause", 0x13, false);
        Add(map, "break", 0x13, false);
        Add(map, "apps", 0x5D, true);
        Add(map, "contextmenu", 0x5D, true);
        Add(map, "menu", 0x5D, true);
        Add(map, "sleep", 0x5F, false);
        Add(map, "help", 0x2F, true);
        Add(map, "clear", 0x0C, false);
        Add(map, "select", 0x29, false);
        Add(map, "execute", 0x2B, false);

        Add(map, "ctrl", VK_LCONTROL, false);
        Add(map, "control", VK_LCONTROL, false);
        Add(map, "lctrl", VK_LCONTROL, false);
        Add(map, "leftctrl", VK_LCONTROL, false);
        Add(map, "rctrl", VK_RCONTROL, true);
        Add(map, "rightctrl", VK_RCONTROL, true);
        Add(map, "shift", VK_LSHIFT, false);
        Add(map, "lshift", VK_LSHIFT, false);
        Add(map, "leftshift", VK_LSHIFT, false);
        Add(map, "rshift", 0xA1, false);
        Add(map, "rightshift", 0xA1, false);
        Add(map, "alt", VK_LMENU, false);
        Add(map, "lalt", VK_LMENU, false);
        Add(map, "leftalt", VK_LMENU, false);
        Add(map, "ralt", VK_RMENU, true);
        Add(map, "rightalt", VK_RMENU, true);
        Add(map, "altgr", VK_RMENU, true);
        Add(map, "win", VK_LWIN, true);
        Add(map, "windows", VK_LWIN, true);
        Add(map, "lwin", VK_LWIN, true);
        Add(map, "super", VK_LWIN, true);
        Add(map, "meta", VK_LWIN, true);
        Add(map, "rwin", VK_RWIN, true);

        for (int i = 1; i <= 24; i++)
        {
            Add(map, "f" + i.ToString(), (ushort)(0x70 + i - 1), false);
        }

        for (char c = 'a'; c <= 'z'; c++)
        {
            Add(map, c.ToString(), (ushort)Char.ToUpperInvariant(c), false);
        }
        for (char c = '0'; c <= '9'; c++)
        {
            Add(map, c.ToString(), (ushort)c, false);
        }

        for (int i = 0; i <= 9; i++)
        {
            Add(map, "num" + i.ToString(), (ushort)(0x60 + i), false);
            Add(map, "numpad" + i.ToString(), (ushort)(0x60 + i), false);
        }
        Add(map, "multiply", 0x6A, false);
        Add(map, "nummultiply", 0x6A, false);
        Add(map, "add", 0x6B, false);
        Add(map, "numadd", 0x6B, false);
        Add(map, "subtract", 0x6D, false);
        Add(map, "numsubtract", 0x6D, false);
        Add(map, "decimal", 0x6E, false);
        Add(map, "numdecimal", 0x6E, false);
        Add(map, "divide", 0x6F, false);
        Add(map, "numdivide", 0x6F, false);

        Add(map, "plus", 0xBB, false);
        Add(map, "+", 0xBB, false);
        Add(map, "equals", 0xBB, false);
        Add(map, "=", 0xBB, false);
        Add(map, "minus", 0xBD, false);
        Add(map, "-", 0xBD, false);
        Add(map, "comma", 0xBC, false);
        Add(map, ",", 0xBC, false);
        Add(map, "period", 0xBE, false);
        Add(map, "dot", 0xBE, false);
        Add(map, ".", 0xBE, false);
        Add(map, "slash", 0xBF, false);
        Add(map, "/", 0xBF, false);
        Add(map, "backslash", 0xDC, false);
        Add(map, "\\", 0xDC, false);
        Add(map, "semicolon", 0xBA, false);
        Add(map, ";", 0xBA, false);
        Add(map, "quote", 0xDE, false);
        Add(map, "apostrophe", 0xDE, false);
        Add(map, "'", 0xDE, false);
        Add(map, "backtick", 0xC0, false);
        Add(map, "grave", 0xC0, false);
        Add(map, "`", 0xC0, false);
        Add(map, "leftbracket", 0xDB, false);
        Add(map, "lbracket", 0xDB, false);
        Add(map, "[", 0xDB, false);
        Add(map, "rightbracket", 0xDD, false);
        Add(map, "rbracket", 0xDD, false);
        Add(map, "]", 0xDD, false);

        Add(map, "volumeup", 0xAF, false);
        Add(map, "volup", 0xAF, false);
        Add(map, "volumedown", 0xAE, false);
        Add(map, "voldown", 0xAE, false);
        Add(map, "volumemute", 0xAD, false);
        Add(map, "mute", 0xAD, false);
        Add(map, "medianext", 0xB0, false);
        Add(map, "nexttrack", 0xB0, false);
        Add(map, "mediaprev", 0xB1, false);
        Add(map, "prevtrack", 0xB1, false);
        Add(map, "mediastop", 0xB2, false);
        Add(map, "mediaplaypause", 0xB3, false);
        Add(map, "playpause", 0xB3, false);
        Add(map, "browserback", 0xA6, false);
        Add(map, "browserforward", 0xA7, false);
        Add(map, "browserrefresh", 0xA8, false);
        Add(map, "browserstop", 0xA9, false);
        Add(map, "browsersearch", 0xAA, false);
        Add(map, "browserfavorites", 0xAB, false);
        Add(map, "browserhome", 0xAC, false);

        return map;
    }

    private static void Add(Dictionary<string, KeyDef> map, string name, int vk, bool extended)
    {
        map[NormalizeKeyName(name)] = new KeyDef((ushort)vk, extended);
    }

    private static string NormalizeKeyName(string name)
    {
        string value = name.Trim().ToLowerInvariant();
        if (value.Length > 1)
        {
            value = value.Replace(" ", "").Replace("_", "").Replace("-", "");
        }
        return value;
    }

    private static KeyDef ResolveKey(string token)
    {
        string norm = NormalizeKeyName(token);
        KeyDef def;
        if (KeyMap.TryGetValue(norm, out def))
        {
            return def;
        }
        throw new ArgumentException(
            "Unknown key \"" + token + "\". Use key names such as ctrl, shift, alt, win, enter, tab, esc, f1-f24, left, right, up, down, pageup, pagedown, home, end, delete, backspace, space, letters and digits. Use the type action for text."
        );
    }

    private static string[] SplitChord(string chord)
    {
        if (chord == null)
        {
            throw new ArgumentException("keys is required.");
        }
        string value = chord.Trim();
        if (value.Length == 0)
        {
            throw new ArgumentException("keys must not be empty.");
        }
        if (value == "+")
        {
            return new string[] { "plus" };
        }
        if (value.EndsWith("++", StringComparison.Ordinal))
        {
            value = value.Substring(0, value.Length - 2) + "+plus";
        }
        string[] parts = value.Split('+');
        List<string> tokens = new List<string>();
        for (int i = 0; i < parts.Length; i++)
        {
            string part = parts[i].Trim();
            if (part.Length > 0)
            {
                tokens.Add(part);
            }
        }
        if (tokens.Count == 0)
        {
            throw new ArgumentException("keys must contain at least one key.");
        }
        return tokens.ToArray();
    }

    private static KeyDef[] ResolveChord(string chord)
    {
        string[] tokens = SplitChord(chord);
        KeyDef[] result = new KeyDef[tokens.Length];
        for (int i = 0; i < tokens.Length; i++)
        {
            result[i] = ResolveKey(tokens[i]);
        }
        return result;
    }

    public static void Initialize()
    {
        try
        {
            timeBeginPeriod(1);
        }
        catch
        {
        }
        try
        {
            if (!SetProcessDpiAwarenessContext(new IntPtr(-4)))
            {
                SetProcessDPIAware();
            }
        }
        catch
        {
            try
            {
                SetProcessDPIAware();
            }
            catch
            {
            }
        }
    }

    private static INPUT MakeKeyInput(ushort vk, ushort scan, uint flags)
    {
        INPUT value = new INPUT();
        value.type = INPUT_KEYBOARD;
        value.u.ki.wVk = vk;
        value.u.ki.wScan = scan;
        value.u.ki.dwFlags = flags;
        value.u.ki.time = 0;
        value.u.ki.dwExtraInfo = IntPtr.Zero;
        return value;
    }

    private static INPUT MakeVkInput(ushort vk, bool extended, bool up)
    {
        uint flags = 0;
        if (extended)
        {
            flags |= KEYEVENTF_EXTENDEDKEY;
        }
        if (up)
        {
            flags |= KEYEVENTF_KEYUP;
        }
        return MakeKeyInput(vk, 0, flags);
    }

    private static void Send(INPUT[] inputs)
    {
        if (inputs == null || inputs.Length == 0)
        {
            return;
        }
        uint sent = SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(INPUT)));
        if (sent != (uint)inputs.Length)
        {
            int err = Marshal.GetLastWin32Error();
            throw new InvalidOperationException(
                "SendInput failed (" + sent + " of " + inputs.Length + " events, Win32 error " + err + "). The desktop may be locked or an elevated window may be blocking input."
            );
        }
    }

    private static void SendVkDown(ushort vk, bool extended)
    {
        Send(new INPUT[] { MakeVkInput(vk, extended, false) });
    }

    private static void SendVkUp(ushort vk, bool extended)
    {
        Send(new INPUT[] { MakeVkInput(vk, extended, true) });
    }

    private static void SendChordEvents(KeyDef[] keys, int holdMs)
    {
        INPUT[] down = new INPUT[keys.Length];
        INPUT[] up = new INPUT[keys.Length];
        for (int i = 0; i < keys.Length; i++)
        {
            down[i] = MakeVkInput(keys[i].Vk, keys[i].Extended, false);
            up[keys.Length - 1 - i] = MakeVkInput(keys[i].Vk, keys[i].Extended, true);
        }
        if (holdMs <= 0)
        {
            INPUT[] all = new INPUT[down.Length + up.Length];
            Array.Copy(down, 0, all, 0, down.Length);
            Array.Copy(up, 0, all, down.Length, up.Length);
            Send(all);
        }
        else
        {
            Send(down);
            Thread.Sleep(holdMs);
            Send(up);
        }
    }

    public static void PressKeys(string chord, int repeat, int holdMs, int intervalMs)
    {
        if (repeat < 1)
        {
            throw new ArgumentException("repeat must be at least 1.");
        }
        if (repeat > 200)
        {
            throw new ArgumentException("repeat must be at most 200.");
        }
        if (holdMs < 0 || intervalMs < 0)
        {
            throw new ArgumentException("holdMs and intervalMs must not be negative.");
        }
        KeyDef[] keys = ResolveChord(chord);
        for (int r = 0; r < repeat; r++)
        {
            SendChordEvents(keys, holdMs);
            if (r < repeat - 1 && intervalMs > 0)
            {
                Thread.Sleep(intervalMs);
            }
        }
    }

    public static void HoldKeys(string chord, bool down)
    {
        KeyDef[] keys = ResolveChord(chord);
        INPUT[] events = new INPUT[keys.Length];
        if (down)
        {
            for (int i = 0; i < keys.Length; i++)
            {
                events[i] = MakeVkInput(keys[i].Vk, keys[i].Extended, false);
            }
        }
        else
        {
            for (int i = 0; i < keys.Length; i++)
            {
                KeyDef key = keys[keys.Length - 1 - i];
                events[i] = MakeVkInput(key.Vk, key.Extended, true);
            }
        }
        Send(events);
    }

    private static void SendUnicodeChar(char c)
    {
        INPUT[] inputs = new INPUT[2];
        inputs[0] = MakeKeyInput(0, (ushort)c, KEYEVENTF_UNICODE);
        inputs[1] = MakeKeyInput(0, (ushort)c, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP);
        Send(inputs);
    }

    private static void PressPlainVk(ushort vk)
    {
        INPUT[] inputs = new INPUT[2];
        inputs[0] = MakeVkInput(vk, false, false);
        inputs[1] = MakeVkInput(vk, false, true);
        Send(inputs);
    }

    public static void TypeText(string text, int intervalMs, string mode)
    {
        if (text == null)
        {
            text = "";
        }
        if (intervalMs < 0)
        {
            throw new ArgumentException("intervalMs must not be negative.");
        }
        if (string.IsNullOrEmpty(mode))
        {
            mode = "text";
        }
        if (!string.Equals(mode, "text", StringComparison.OrdinalIgnoreCase) &&
            !string.Equals(mode, "keys", StringComparison.OrdinalIgnoreCase))
        {
            throw new ArgumentException("type mode must be \"text\" or \"keys\".");
        }
        bool physicalKeys = string.Equals(mode, "keys", StringComparison.OrdinalIgnoreCase);
        for (int i = 0; i < text.Length; i++)
        {
            char c = text[i];
            if (c == '\r')
            {
                if (i + 1 < text.Length && text[i + 1] == '\n')
                {
                    i++;
                }
                PressPlainVk(VK_RETURN);
                if (intervalMs > 0)
                {
                    Thread.Sleep(intervalMs);
                }
                continue;
            }
            if (c == '\n')
            {
                PressPlainVk(VK_RETURN);
                if (intervalMs > 0)
                {
                    Thread.Sleep(intervalMs);
                }
                continue;
            }
            if (c == '\t')
            {
                PressPlainVk(VK_TAB);
                if (intervalMs > 0)
                {
                    Thread.Sleep(intervalMs);
                }
                continue;
            }
            if (physicalKeys && c >= 32 && c < 127)
            {
                // AutoHotkey default Send-style mode: translate printable ASCII
                // through the current keyboard layout and press physical keys.
                short scan = VkKeyScanW(c);
                if (scan != -1)
                {
                    int shiftState = (scan >> 8) & 0xFF;
                    if (shiftState <= 1)
                    {
                        ushort vk = (ushort)(scan & 0xFF);
                        bool shiftHeld = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
                        bool pressShift = shiftState == 1 && !shiftHeld;
                        if (pressShift)
                        {
                            SendVkDown(VK_LSHIFT, false);
                        }
                        PressPlainVk(vk);
                        if (pressShift)
                        {
                            SendVkUp(VK_LSHIFT, false);
                        }
                        if (intervalMs > 0)
                        {
                            Thread.Sleep(intervalMs);
                        }
                        continue;
                    }
                }
            }
            // Default AutoHotkey SendText-style text mode: send every printable
            // character as Unicode input instead of translating it through the
            // active keyboard layout or IME. This keeps literal text exact even
            // while a Chinese/Japanese/Korean IME is composing, and sends
            // surrogate pairs code-unit by code-unit as SendInput expects.
            SendUnicodeChar(c);
            if (intervalMs > 0)
            {
                Thread.Sleep(intervalMs);
            }
        }
    }

    private static int GetVirtualX() { return GetSystemMetrics(76); }
    private static int GetVirtualY() { return GetSystemMetrics(77); }
    private static int GetVirtualWidth() { return GetSystemMetrics(78); }
    private static int GetVirtualHeight() { return GetSystemMetrics(79); }

    private static void EnsureInteractiveDesktop()
    {
        if (GetVirtualWidth() <= 0 || GetVirtualHeight() <= 0)
        {
            throw new InvalidOperationException("No interactive desktop is available (screen metrics are zero).");
        }
    }

    private static void EnsurePoint(int x, int y)
    {
        EnsureInteractiveDesktop();
        int vx = GetVirtualX();
        int vy = GetVirtualY();
        int vw = GetVirtualWidth();
        int vh = GetVirtualHeight();
        if (x < vx || y < vy || x >= vx + vw || y >= vy + vh)
        {
            throw new ArgumentOutOfRangeException(
                "x/y",
                "Point (" + x + "," + y + ") is outside the virtual desktop bounds (" + vx + "," + vy + ")-(" + (vx + vw - 1) + "," + (vy + vh - 1) + ")."
            );
        }
    }

    private static void SendAbsoluteMove(int x, int y)
    {
        EnsureInteractiveDesktop();
        int vx = GetVirtualX();
        int vy = GetVirtualY();
        int vw = GetVirtualWidth();
        int vh = GetVirtualHeight();
        int nx = (int)Math.Round((x - vx) * 65535.0 / Math.Max(1, vw - 1));
        int ny = (int)Math.Round((y - vy) * 65535.0 / Math.Max(1, vh - 1));
        INPUT[] inputs = new INPUT[1];
        inputs[0].type = INPUT_MOUSE;
        inputs[0].u.mi.dx = nx;
        inputs[0].u.mi.dy = ny;
        inputs[0].u.mi.mouseData = 0;
        inputs[0].u.mi.dwFlags = MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK;
        inputs[0].u.mi.time = 0;
        inputs[0].u.mi.dwExtraInfo = IntPtr.Zero;
        Send(inputs);
    }

    public static void MoveTo(int x, int y, int durationMs)
    {
        EnsurePoint(x, y);
        if (durationMs < 0)
        {
            throw new ArgumentException("durationMs must not be negative.");
        }
        POINT current;
        if (!GetCursorPos(out current))
        {
            throw new InvalidOperationException("GetCursorPos failed.");
        }
        if (durationMs == 0)
        {
            SendAbsoluteMove(x, y);
            return;
        }
        int steps = durationMs / 12;
        if (steps < 2)
        {
            steps = 2;
        }
        if (steps > 120)
        {
            steps = 120;
        }
        int sleepMs = durationMs / steps;
        if (sleepMs < 1)
        {
            sleepMs = 1;
        }
        for (int i = 1; i <= steps; i++)
        {
            double t = (double)i / (double)steps;
            double eased = t * t * (3.0 - 2.0 * t);
            int nx = (int)Math.Round(current.X + (x - current.X) * eased);
            int ny = (int)Math.Round(current.Y + (y - current.Y) * eased);
            SendAbsoluteMove(nx, ny);
            if (i < steps)
            {
                Thread.Sleep(sleepMs);
            }
        }
        SendAbsoluteMove(x, y);
    }

    private static void SendMouseButton(string button, bool down)
    {
        if (button == null)
        {
            throw new ArgumentException("button is required.");
        }
        string name = button.Trim().ToLowerInvariant();
        uint flags;
        uint data = 0;
        if (name == "left")
        {
            flags = down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP;
        }
        else if (name == "right")
        {
            flags = down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP;
        }
        else if (name == "middle")
        {
            flags = down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP;
        }
        else if (name == "x1" || name == "back")
        {
            flags = down ? MOUSEEVENTF_XDOWN : MOUSEEVENTF_XUP;
            data = 1;
        }
        else if (name == "x2" || name == "forward")
        {
            flags = down ? MOUSEEVENTF_XDOWN : MOUSEEVENTF_XUP;
            data = 2;
        }
        else
        {
            throw new ArgumentException("Unknown mouse button \"" + button + "\". Use left, right, middle, x1, or x2.");
        }
        INPUT[] inputs = new INPUT[1];
        inputs[0].type = INPUT_MOUSE;
        inputs[0].u.mi.dx = 0;
        inputs[0].u.mi.dy = 0;
        inputs[0].u.mi.mouseData = data;
        inputs[0].u.mi.dwFlags = flags;
        inputs[0].u.mi.time = 0;
        inputs[0].u.mi.dwExtraInfo = IntPtr.Zero;
        Send(inputs);
    }

    public static void HoldMouse(string button, bool down)
    {
        SendMouseButton(button, down);
    }

    public static void Click(string button, int count, int holdMs, int intervalMs)
    {
        if (count < 1)
        {
            throw new ArgumentException("count must be at least 1.");
        }
        if (count > 10)
        {
            throw new ArgumentException("count must be at most 10.");
        }
        if (holdMs < 0 || intervalMs < 0)
        {
            throw new ArgumentException("holdMs and intervalMs must not be negative.");
        }
        for (int i = 0; i < count; i++)
        {
            SendMouseButton(button, true);
            try
            {
                if (holdMs > 0)
                {
                    Thread.Sleep(holdMs);
                }
            }
            finally
            {
                SendMouseButton(button, false);
            }
            if (i < count - 1 && intervalMs > 0)
            {
                Thread.Sleep(intervalMs);
            }
        }
    }

    public static void Drag(string button, int startX, int startY, bool hasStart, int toX, int toY, int durationMs)
    {
        EnsurePoint(toX, toY);
        if (durationMs < 0)
        {
            throw new ArgumentException("durationMs must not be negative.");
        }
        if (hasStart)
        {
            MoveTo(startX, startY, 0);
        }
        SendMouseButton(button, true);
        try
        {
            MoveTo(toX, toY, durationMs);
        }
        finally
        {
            SendMouseButton(button, false);
        }
    }

    public static void Scroll(int delta, int horizontal)
    {
        if (delta == 0 && horizontal == 0)
        {
            throw new ArgumentException("scroll requires a non-zero delta or horizontal value.");
        }
        List<INPUT> events = new List<INPUT>();
        if (delta != 0)
        {
            INPUT item = new INPUT();
            item.type = INPUT_MOUSE;
            item.u.mi.mouseData = unchecked((uint)(delta * 120));
            item.u.mi.dwFlags = MOUSEEVENTF_WHEEL;
            item.u.mi.time = 0;
            item.u.mi.dwExtraInfo = IntPtr.Zero;
            events.Add(item);
        }
        if (horizontal != 0)
        {
            INPUT item = new INPUT();
            item.type = INPUT_MOUSE;
            item.u.mi.mouseData = unchecked((uint)(horizontal * 120));
            item.u.mi.dwFlags = MOUSEEVENTF_HWHEEL;
            item.u.mi.time = 0;
            item.u.mi.dwExtraInfo = IntPtr.Zero;
            events.Add(item);
        }
        Send(events.ToArray());
    }

    public static void ReleaseAll()
    {
        List<INPUT> events = new List<INPUT>();
        ushort[] keys = new ushort[] { VK_LSHIFT, 0xA1, VK_LCONTROL, VK_RCONTROL, VK_LMENU, VK_RMENU, VK_LWIN, VK_RWIN };
        for (int i = 0; i < keys.Length; i++)
        {
            bool extended = keys[i] == VK_RCONTROL || keys[i] == VK_RMENU || keys[i] == VK_LWIN || keys[i] == VK_RWIN;
            events.Add(MakeVkInput(keys[i], extended, true));
        }
        string[] buttons = new string[] { "left", "right", "middle", "x1", "x2" };
        for (int i = 0; i < buttons.Length; i++)
        {
            string name = buttons[i];
            uint flags;
            uint data = 0;
            if (name == "left") { flags = MOUSEEVENTF_LEFTUP; }
            else if (name == "right") { flags = MOUSEEVENTF_RIGHTUP; }
            else if (name == "middle") { flags = MOUSEEVENTF_MIDDLEUP; }
            else if (name == "x1") { flags = MOUSEEVENTF_XUP; data = 1; }
            else { flags = MOUSEEVENTF_XUP; data = 2; }
            INPUT item = new INPUT();
            item.type = INPUT_MOUSE;
            item.u.mi.mouseData = data;
            item.u.mi.dwFlags = flags;
            item.u.mi.time = 0;
            item.u.mi.dwExtraInfo = IntPtr.Zero;
            events.Add(item);
        }
        Send(events.ToArray());
    }

    public static DesktopState GetState()
    {
        DesktopState state = new DesktopState();
        state.SystemDpi = GetSystemDpi();
        POINT point;
        if (GetCursorPos(out point))
        {
            state.CursorX = point.X;
            state.CursorY = point.Y;
        }
        state.ScreenX = GetVirtualX();
        state.ScreenY = GetVirtualY();
        state.ScreenWidth = GetVirtualWidth();
        state.ScreenHeight = GetVirtualHeight();
        IntPtr window = GetForegroundWindow();
        state.HasForeground = window != IntPtr.Zero;
        if (window != IntPtr.Zero)
        {
            StringBuilder title = new StringBuilder(1024);
            GetWindowText(window, title, title.Capacity);
            state.ForegroundTitle = title.ToString();
            uint pid;
            GetWindowThreadProcessId(window, out pid);
            state.ForegroundPid = unchecked((int)pid);
            RECT rect;
            if (GetWindowRect(window, out rect))
            {
                state.WindowX = rect.Left;
                state.WindowY = rect.Top;
                state.WindowWidth = rect.Right - rect.Left;
                state.WindowHeight = rect.Bottom - rect.Top;
            }
            RECT client;
            if (GetClientRect(window, out client))
            {
                POINT origin;
                origin.X = 0;
                origin.Y = 0;
                ClientToScreen(window, ref origin);
                state.ClientX = origin.X;
                state.ClientY = origin.Y;
                state.ClientWidth = client.Right - client.Left;
                state.ClientHeight = client.Bottom - client.Top;
            }
        }
        return state;
    }
}
'@

function Get-PropValue {
  param($Object, [string]$Name)
  if ($null -eq $Object) { return $null }
  $property = $Object.PSObject.Properties[$Name]
  if ($null -eq $property) { return $null }
  return $property.Value
}

function Get-IntValue {
  param($Object, [string]$Name, [int]$Default)
  $value = Get-PropValue -Object $Object -Name $Name
  if ($null -eq $value) { return $Default }
  return [int]$value
}

function Get-StringValue {
  param($Object, [string]$Name, [string]$Default)
  $value = Get-PropValue -Object $Object -Name $Name
  if ($null -eq $value) { return $Default }
  return [string]$value
}

function Get-ProcessNameForPid {
  param([int]$ProcessId)
  if ($ProcessId -le 0) { return $null }
  try {
    $process = Get-Process -Id $ProcessId -ErrorAction Stop
    return $process.ProcessName
  }
  catch {
    return $null
  }
}

function Build-DpiObject {
  param([DshDesktopInput+DesktopState]$State)
  $dpi = if ($State.SystemDpi -gt 0) { [int]$State.SystemDpi } else { 96 }
  return [ordered]@{
    system = $dpi
    scale = [math]::Round($dpi / 96.0, 3)
  }
}

function Build-StateObject {
  param([DshDesktopInput+DesktopState]$State, [switch]$Detailed)
  $cursor = [ordered]@{
    x = $State.CursorX
    y = $State.CursorY
  }
  $screen = [ordered]@{
    x = $State.ScreenX
    y = $State.ScreenY
    width = $State.ScreenWidth
    height = $State.ScreenHeight
  }
  $dpi = Build-DpiObject -State $State
  $foreground = [ordered]@{
    title = $State.ForegroundTitle
    pid = $State.ForegroundPid
    process = (Get-ProcessNameForPid -ProcessId $State.ForegroundPid)
  }
  if ($Detailed) {
    $foreground.window = [ordered]@{
      x = $State.WindowX
      y = $State.WindowY
      width = $State.WindowWidth
      height = $State.WindowHeight
    }
    $foreground.client = [ordered]@{
      x = $State.ClientX
      y = $State.ClientY
      width = $State.ClientWidth
      height = $State.ClientHeight
    }
  }
  else {
    $foreground.window = [ordered]@{
      x = $State.WindowX
      y = $State.WindowY
      width = $State.WindowWidth
      height = $State.WindowHeight
    }
  }
  return [ordered]@{
    cursor = $cursor
    screen = $screen
    dpi = $dpi
    foreground = $foreground
  }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $utf8

try {
  Add-Type -TypeDefinition $source -Language CSharp
  [DshDesktopInput]::Initialize()

  $stdin = [Console]::OpenStandardInput()
  $reader = New-Object System.IO.StreamReader($stdin, $utf8, $false)
  $raw = $reader.ReadToEnd()
  if ([string]::IsNullOrWhiteSpace($raw)) {
    throw 'No request payload was received.'
  }
  $request = $raw | ConvertFrom-Json
  $requestedMode = Get-StringValue -Object $request -Name 'mode' -Default $Mode

  $stateBefore = [DshDesktopInput]::GetState()
  if ($stateBefore.ScreenWidth -le 0 -or $stateBefore.ScreenHeight -le 0) {
    throw 'No interactive desktop is available (screen metrics are zero).'
  }

  if ($requestedMode -eq 'state') {
    $result = [ordered]@{ ok = $true }
    $body = Build-StateObject -State $stateBefore -Detailed
    foreach ($key in $body.Keys) { $result[$key] = $body[$key] }
    $json = $result | ConvertTo-Json -Depth 8 -Compress
    [Console]::Out.WriteLine($json)
    exit 0
  }

  if ($requestedMode -eq 'screenshot') {
    Add-Type -AssemblyName System.Drawing
    $width = [int]$stateBefore.ScreenWidth
    $height = [int]$stateBefore.ScreenHeight
    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $targetPath = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "dsh-desktop-$timestamp-$suffix.png")
    $bitmap = $null
    $graphics = $null
    try {
      $bitmap = New-Object System.Drawing.Bitmap -ArgumentList $width, $height
      $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
      $graphics.CopyFromScreen($stateBefore.ScreenX, $stateBefore.ScreenY, 0, 0, $bitmap.Size, [System.Drawing.CopyPixelOperation]::SourceCopy)
      $bitmap.Save($targetPath, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
      if ($null -ne $graphics) { $graphics.Dispose() }
      if ($null -ne $bitmap) { $bitmap.Dispose() }
    }
    $body = Build-StateObject -State $stateBefore -Detailed
    $result = [ordered]@{
      ok = $true
      path = $targetPath
      image = [ordered]@{
        width = $width
        height = $height
      }
      screen = $body.screen
      dpi = $body.dpi
      cursor = $body.cursor
      foreground = $body.foreground
      note = 'The PNG is the complete virtual desktop in physical pixels. Image pixel (x,y) maps to desktop coordinate (screen.x + x, screen.y + y). If your viewer downscales the image, scale by image.width / displayed width.'
    }
    $json = $result | ConvertTo-Json -Depth 8 -Compress
    [Console]::Out.WriteLine($json)
    exit 0
  }

  if ($requestedMode -ne 'input') {
    throw "Unsupported mode '$requestedMode'."
  }

  $stepsValue = Get-PropValue -Object $request -Name 'steps'
  if ($null -eq $stepsValue) {
    throw 'steps is required.'
  }
  $steps = @($stepsValue)
  if ($steps.Count -eq 0) {
    throw 'steps must contain at least one action.'
  }
  if ($steps.Count -gt 200) {
    throw 'A single call supports at most 200 steps. Split the sequence into smaller calls.'
  }

  foreach ($step in $steps) {
    if ($null -eq $step) { throw 'Each step must be an object.' }
    $action = (Get-StringValue -Object $step -Name 'action' -Default '').Trim().ToLowerInvariant()

    switch ($action) {
      'key' {
        $keys = Get-PropValue -Object $step -Name 'keys'
        if ($null -eq $keys) { throw 'key requires keys.' }
        $repeat = Get-IntValue -Object $step -Name 'repeat' -Default 1
        $holdMs = Get-IntValue -Object $step -Name 'holdMs' -Default 15
        $intervalMs = Get-IntValue -Object $step -Name 'intervalMs' -Default 0
        [DshDesktopInput]::PressKeys([string]$keys, $repeat, $holdMs, $intervalMs)
      }
      'type' {
        $textValue = Get-PropValue -Object $step -Name 'text'
        if ($null -eq $textValue) { throw 'type requires text.' }
        $text = [string]$textValue
        if ($text.Length -gt 20000) { throw 'text is limited to 20000 characters per step.' }
        $intervalMs = Get-IntValue -Object $step -Name 'intervalMs' -Default 0
        $modeValue = Get-PropValue -Object $step -Name 'mode'
        $mode = if ($null -eq $modeValue) { 'text' } else { [string]$modeValue }
        if ($mode -ne 'text' -and $mode -ne 'keys') {
          throw 'type mode must be "text" or "keys".'
        }
        [DshDesktopInput]::TypeText($text, $intervalMs, $mode)
      }
      'key_down' {
        $keys = Get-PropValue -Object $step -Name 'keys'
        if ($null -eq $keys) { throw 'key_down requires keys.' }
        [DshDesktopInput]::HoldKeys([string]$keys, $true)
      }
      'key_up' {
        $keys = Get-PropValue -Object $step -Name 'keys'
        if ($null -eq $keys) { throw 'key_up requires keys.' }
        [DshDesktopInput]::HoldKeys([string]$keys, $false)
      }
      'move' {
        $durationMs = Get-IntValue -Object $step -Name 'durationMs' -Default 0
        if ($durationMs -lt 0 -or $durationMs -gt 60000) { throw 'durationMs must be between 0 and 60000.' }
        $hasX = $null -ne (Get-PropValue -Object $step -Name 'x')
        $hasY = $null -ne (Get-PropValue -Object $step -Name 'y')
        $hasDx = $null -ne (Get-PropValue -Object $step -Name 'dx')
        $hasDy = $null -ne (Get-PropValue -Object $step -Name 'dy')
        if ($hasX -and $hasY) {
          $targetX = Get-IntValue -Object $step -Name 'x' -Default 0
          $targetY = Get-IntValue -Object $step -Name 'y' -Default 0
          [DshDesktopInput]::MoveTo($targetX, $targetY, $durationMs)
        }
        elseif ($hasDx -or $hasDy) {
          if ($hasX -or $hasY) { throw 'move accepts either x/y or dx/dy, not both.' }
          $dx = Get-IntValue -Object $step -Name 'dx' -Default 0
          $dy = Get-IntValue -Object $step -Name 'dy' -Default 0
          $current = [DshDesktopInput]::GetState()
          [DshDesktopInput]::MoveTo($current.CursorX + $dx, $current.CursorY + $dy, $durationMs)
        }
        else {
          throw 'move requires x and y, or dx and dy.'
        }
      }
      'click' {
        $hasX = $null -ne (Get-PropValue -Object $step -Name 'x')
        $hasY = $null -ne (Get-PropValue -Object $step -Name 'y')
        if ($hasX -or $hasY) {
          if (-not ($hasX -and $hasY)) { throw 'click requires both x and y when either is provided.' }
          $targetX = Get-IntValue -Object $step -Name 'x' -Default 0
          $targetY = Get-IntValue -Object $step -Name 'y' -Default 0
          [DshDesktopInput]::MoveTo($targetX, $targetY, 0)
        }
        $button = Get-StringValue -Object $step -Name 'button' -Default 'left'
        $count = Get-IntValue -Object $step -Name 'count' -Default 1
        $holdMs = Get-IntValue -Object $step -Name 'holdMs' -Default 30
        $intervalMs = Get-IntValue -Object $step -Name 'intervalMs' -Default 80
        [DshDesktopInput]::Click($button, $count, $holdMs, $intervalMs)
      }
      'drag' {
        $toX = Get-IntValue -Object $step -Name 'toX' -Default ([int]::MinValue)
        $toY = Get-IntValue -Object $step -Name 'toY' -Default ([int]::MinValue)
        if ($toX -eq [int]::MinValue -or $toY -eq [int]::MinValue) { throw 'drag requires toX and toY.' }
        $hasX = $null -ne (Get-PropValue -Object $step -Name 'x')
        $hasY = $null -ne (Get-PropValue -Object $step -Name 'y')
        if ($hasX -xor $hasY) { throw 'drag requires both x and y when a start point is provided.' }
        $button = Get-StringValue -Object $step -Name 'button' -Default 'left'
        $durationMs = Get-IntValue -Object $step -Name 'durationMs' -Default 250
        if ($durationMs -lt 0 -or $durationMs -gt 60000) { throw 'durationMs must be between 0 and 60000.' }
        if ($hasX -and $hasY) {
          $startX = Get-IntValue -Object $step -Name 'x' -Default 0
          $startY = Get-IntValue -Object $step -Name 'y' -Default 0
          [DshDesktopInput]::Drag($button, $startX, $startY, $true, $toX, $toY, $durationMs)
        }
        else {
          [DshDesktopInput]::Drag($button, 0, 0, $false, $toX, $toY, $durationMs)
        }
      }
      'scroll' {
        $hasX = $null -ne (Get-PropValue -Object $step -Name 'x')
        $hasY = $null -ne (Get-PropValue -Object $step -Name 'y')
        if ($hasX -or $hasY) {
          if (-not ($hasX -and $hasY)) { throw 'scroll requires both x and y when either is provided.' }
          $targetX = Get-IntValue -Object $step -Name 'x' -Default 0
          $targetY = Get-IntValue -Object $step -Name 'y' -Default 0
          [DshDesktopInput]::MoveTo($targetX, $targetY, 0)
        }
        $delta = Get-IntValue -Object $step -Name 'delta' -Default 0
        $horizontal = Get-IntValue -Object $step -Name 'horizontal' -Default 0
        [DshDesktopInput]::Scroll($delta, $horizontal)
      }
      'mouse_down' {
        $button = Get-StringValue -Object $step -Name 'button' -Default 'left'
        [DshDesktopInput]::HoldMouse($button, $true)
      }
      'mouse_up' {
        $button = Get-StringValue -Object $step -Name 'button' -Default 'left'
        [DshDesktopInput]::HoldMouse($button, $false)
      }
      'wait' {
        $ms = Get-IntValue -Object $step -Name 'ms' -Default 100
        if ($ms -lt 0 -or $ms -gt 60000) { throw 'ms must be between 0 and 60000.' }
        Start-Sleep -Milliseconds $ms
      }
      'release_all' {
        [DshDesktopInput]::ReleaseAll()
      }
      default {
        throw "Unknown action '$action'."
      }
    }
  }

  $stateAfter = [DshDesktopInput]::GetState()
  $result = [ordered]@{
    ok = $true
    actions = $steps.Count
  }
  $body = Build-StateObject -State $stateAfter
  $result.cursor = $body.cursor
  $result.foreground = $body.foreground
  $json = $result | ConvertTo-Json -Depth 8 -Compress
  [Console]::Out.WriteLine($json)
  exit 0
}
catch {
  $errorResult = [ordered]@{
    ok = $false
    error = $_.Exception.Message
    type = $_.Exception.GetType().Name
  }
  $json = $errorResult | ConvertTo-Json -Depth 4 -Compress
  [Console]::Out.WriteLine($json)
  exit 1
}
