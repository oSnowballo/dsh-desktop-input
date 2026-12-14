# DSH Desktop Input

A DeepSeek Harness bundle that exposes real Windows keyboard and mouse input to the agent as two tools:

- `desktop_input` — send ordered keyboard/mouse actions through the Win32 `SendInput` API.
- `desktop_state` — read the cursor position, virtual-desktop bounds, and the foreground window (title, process, window/client rectangles) without changing anything.

## Requirements

- Windows 10 or newer.
- Windows PowerShell 5.1 (`powershell.exe`), included with Windows.
- DeepSeek Harness Desktop (or any DSH installation that supports Host bundles).

No third-party packages or network access are needed.

## Development and originality

The source code, documentation, and icon in this repository were written entirely by AI (DeepSeek) from scratch for the project owner. 本项目全部源代码、文档和图标均由 AI（DeepSeek）从零编写，未复制任何第三方代码。 No third-party source code was copied. The design of the `type` action was informed by the documented behavior of AutoHotkey's `Send` and `SendText` commands, but AutoHotkey code, assets, and binaries are not included; the implementation calls the documented Windows Win32 APIs directly.

## Installation

Clone the repository and build a self-contained tarball:

```powershell
git clone https://github.com/oSnowballo/dsh-desktop-input.git
cd dsh-desktop-input
npm pack
```

Then install the tarball into the current DSH profile from a DSH session (the version in the filename is the one built):

```text
plugin_manager install_bundle target: "C:/path/to/dsh-desktop-input/local-dsh-desktop-input-1.1.0.tgz"
```

Installing the tarball makes the profile own the packaged copy instead of linking the workspace directory. Restart DSH if the install result asks for it, then verify that the tools are registered and enabled:

```text
plugin_manager list_bundles
cordis_inspect_query platform: "host" provider: "Tool" method: "listTools"
```

## AI preference

The bundle registers a system-prompt section named `desktop-input:preference` and marks the tool descriptions as preferred. When the user asks to simulate or perform Windows mouse, keyboard, or desktop input, the agent is told to use `desktop_state` and `desktop_input` first, and not to synthesize OS-level mouse or keyboard events through another tool when these tools can do it. Other tools stay available for non-input work, browser DOM operations, and explicit user requests.

This preference is active in every session that loads the bundle; no per-session prompt is needed.

## Usage

Typical flow:

1. Call `desktop_state` to see the active window and its client rectangle.
2. Click inside the target window to focus it, or use a keyboard shortcut.
3. Use `desktop_input` actions in order.

Example steps:

```json
[
  { "action": "click", "x": 620, "y": 410 },
  { "action": "key", "keys": "ctrl+a" },
  { "action": "type", "text": "hello from DSH" },
  { "action": "key", "keys": "enter" }
]
```

### Coordinates

Coordinates are physical pixels on the Windows virtual desktop, with `(0, 0)` at the top-left of the primary screen. `desktop_state` reports `screen.x/y/width/height`, and the foreground window's `window` and `client` rectangles use the same coordinate space. The helper sets per-monitor DPI awareness before injecting input, so scaling should not shift coordinates on mixed-DPI displays.

### Key syntax

| Input | Meaning |
| --- | --- |
| `a`, `5`, `f5` | A single key |
| `ctrl+shift+s` | A chord; keys are pressed in order and released in reverse |
| `alt+tab`, `win+r`, `ctrl+alt+delete` | Common shortcuts |
| `enter`, `tab`, `esc`, `space`, `backspace`, `delete`, `up`, `down` | Navigation keys |
| `plus` | The `+` key (use `ctrl+plus` for zoom-in) |
| `shift+a` | Uppercase A via physical keys |
| `num0`–`num9`, `add`, `subtract`, `multiply`, `divide`, `decimal` | Numpad keys |

A literal `+` between key names separates a chord. To type a plus character as text, use `type` with `"+"`, or use `plus` inside a chord.

`type` is modeled on AutoHotkey: its default `mode: "text"` mirrors `SendText` / Text mode and sends literal text as Unicode characters through `SendInput`, so the active IME never steals spaces, letters, or Chinese punctuation. `mode: "keys"` mirrors AutoHotkey's default `Send` and presses layout-aware physical keys for printable ASCII (with Unicode fallback for other characters); use it only for apps that reject Unicode input, since the IME can intercept those keys. Keys and shortcuts still use real virtual-key events. If a Chinese IME globally swallows `ctrl+a` (a known Microsoft Pinyin/Sogou conflict), that shortcut behaves exactly as it does for physical typing; switch the IME to English or use `shift+home`/`shift+end` for selection.

### Actions

| Action | Fields | Notes |
| --- | --- | --- |
| `key` | `keys`, optional `repeat`, `holdMs`, `intervalMs` | Press a chord. `repeat` is 1–200. |
| `type` | `text`, optional `intervalMs`, `mode` | Default `mode: "text"` is AutoHotkey `SendText`-style: every printable character goes through `SendInput` with `KEYEVENTF_UNICODE`, so the active IME or keyboard layout cannot rewrite it. Chinese, ASCII, spaces, and emoji all arrive exactly. `mode: "keys"` is AutoHotkey default `Send`-style: printable ASCII is pressed as physical layout keys (some games/apps need this, but an active IME may intercept it); non-ASCII falls back to Unicode. `\n`/`\r\n` presses Enter and `\t` presses Tab. Use `key` for physical shortcuts. |
| `key_down` / `key_up` | `keys` | Hold or release keys across steps and calls. |
| `move` | `x`/`y` or `dx`/`dy`, optional `durationMs` | Absolute or relative pointer movement. |
| `click` | optional `x`/`y`, `button`, `count`, `holdMs`, `intervalMs` | Buttons: `left`, `right`, `middle`, `x1`, `x2`. `count` is 1–10. |
| `drag` | optional start `x`/`y`, required `toX`/`toY`, `button`, `durationMs` | Smooth drag with the button held. |
| `scroll` | `delta`, `horizontal`, optional `x`/`y` | Wheel notches (120 units); positive `delta` scrolls up, positive `horizontal` scrolls right. |
| `mouse_down` / `mouse_up` | `button` | Hold or release a mouse button, e.g. around a `move`. |
| `wait` | `ms` | Pause, 0–60000 ms. |
| `release_all` | none | Release modifier keys and mouse buttons left held by error or cancellation. |

A call is limited to 200 steps, 20000 characters of text per `type` step, and an estimated duration of 120 seconds. Split longer sequences into multiple calls.

### Holding modifiers

`key_down`/`key_up` and `mouse_down`/`mouse_up` are stateful across steps and calls, which supports gestures such as Ctrl-click or Shift-click:

```json
[
  { "action": "key_down", "keys": "ctrl" },
  { "action": "click", "x": 300, "y": 220 },
  { "action": "key_up", "keys": "ctrl" }
]
```

`type` deliberately acts like AutoHotkey's text mode: it inserts literal characters rather than pressing layout keys, so it is the reliable choice on systems with a Chinese/Japanese/Korean IME. For a physical shortcut such as copy or select-all, use `key` with the modifier (for example `key "ctrl+c"`), or hold the modifier with `key_down` around the other key actions. `type` is for text, not for triggering shortcuts.

## Output

Both tools return a JSON string. Example:

```json
{
  "ok": true,
  "actions": 3,
  "cursor": { "x": 620, "y": 410 },
  "foreground": {
    "title": "Notepad",
    "pid": 1234,
    "process": "notepad",
    "window": { "x": 100, "y": 80, "width": 900, "height": 600 },
    "client": { "x": 108, "y": 111, "width": 884, "height": 561 }
  }
}
```

`desktop_state` returns `ok`, `cursor`, `screen`, and `foreground` (including `client`).

## Limitations

- Input only affects the interactive desktop. It may be rejected by elevated/UAC windows, the secure desktop, or applications that block injected input. If a call returns a Windows error, the tool reports it.
- Keyboard names use US ANSI-style virtual-key codes; `type` is Unicode-based and independent of the keyboard layout and IME. Other layouts may need different key names for punctuation shortcuts.
- `type` sends Unicode characters, so some games or applications that only accept raw physical scan-code input may ignore it; use `key`/`key_down`/`key_up` for those cases.
- The tool runs Windows PowerShell for each call (startup cost is usually a few hundred milliseconds), plus the C# helper compilation. It is not intended for precise real-time timing.
- `drag` past the screen edge may not be able to effect a drop on a window whose taskbar button is needed; move over the taskbar button first.
- There is no built-in screenshot or image-recognition support. Pair with another tool for visual grounding.
- Cancelling a call kills the PowerShell helper. If keys or mouse buttons were already held, call `release_all`, `key_up`, or `mouse_up`.
- The helper only supports Windows. On other platforms both tools return an error.

## Files

| File | Purpose |
| --- | --- |
| `index.js` | Tool definitions, validation, and PowerShell bridge |
| `lib/desktop.ps1` | SendInput helper and C# P/Invoke code |
| `cordis.patch.yml` | Host bundle row |
| `package.json` | Bundle metadata and exports |
| `locale/en.json`, `locale/zh.json` | Tool/bundle labels |
| `icon.svg` | Original bundle icon |

## Development check

From this directory:

```powershell
$request = '{"mode":"state"}'
$request | powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\lib\desktop.ps1 state
```

To test input in isolation, open Notepad and call `desktop_state` to find its client area, then click and type with `desktop_input`. Prefer safe, reversible actions during verification.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).
