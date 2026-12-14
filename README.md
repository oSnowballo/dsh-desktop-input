# DSH 桌面输入（DSH Desktop Input）

一个为 DeepSeek Harness 提供真实 Windows 键盘、鼠标输入和桌面截图能力的插件包，定位为 DSH 官方 Computer Use（自动电脑操作）的后备方案：官方优先，只有官方不可用、无法处理目标窗口或卡住时才使用本插件。它向 AI 暴露三个工具：

- `desktop_input` —— 通过 Win32 `SendInput` API 按顺序发送键盘/鼠标操作。
- `desktop_state` —— 读取光标位置、虚拟桌面范围、系统 DPI 以及前台窗口信息（标题、进程、窗口/客户区矩形），不改变任何状态。
- `desktop_screenshot` —— 在 DPI 感知（per-monitor DPI awareness）进程中截取完整虚拟桌面并保存为 PNG，返回路径、图像物理分辨率、物理屏幕范围、系统 DPI、光标和前台窗口信息。

## 运行要求

- Windows 10 或更高版本。
- Windows PowerShell 5.1（`powershell.exe`，Windows 自带）。
- DeepSeek Harness Desktop（或任何支持 Host bundle 的 DSH 安装）。

不需要第三方依赖，也不需要联网。

## 开发与原创声明

本项目全部源代码、文档和图标均由 AI（DeepSeek）从零编写，未复制任何第三方代码。`type` 动作的设计参考了 AutoHotkey `Send` / `SendText` 的公开文档行为，但本项目不包含 AutoHotkey 的代码、资源或二进制文件；实际实现直接调用 Windows Win32 API。

## 安装

克隆仓库并构建自包含的压缩包：

```powershell
git clone https://github.com/oSnowballo/dsh-desktop-input.git
cd dsh-desktop-input
npm pack
```

然后在 DSH 会话中把压缩包安装到当前 profile（文件名中的版本号就是构建出的版本）：

```text
plugin_manager install_bundle target: "C:/path/to/dsh-desktop-input/local-dsh-desktop-input-1.4.0.tgz"
```

安装压缩包后，profile 会保存一份自己的包副本，而不是通过链接引用工作目录。如果安装结果要求重启，请重启 DSH，然后确认工具已注册并启用：

```text
plugin_manager list_bundles
cordis_inspect_query platform: "host" provider: "Tool" method: "listTools"
```

## 与官方 Computer Use 的配合（后备定位）

本插件定位为 DSH 官方 Computer Use（自动电脑操作）的后备输入方案。插件注册了名为 `desktop-input:preference` 的系统提示段，要求 AI：

1. **先使用官方 Computer Use**（当前会话提供时，例如 `cua_run_code` 和 `cua` 对象）来观察、操作 Windows 桌面。
2. 只有在以下情况才回退到 `desktop_state`、`desktop_screenshot` 和 `desktop_input`：
   - 当前会话没有提供或启用官方 Computer Use；
   - 已经尝试官方方式，但明确卡住、无法读取或控制目标应用或窗口，或者缺少所需的系统级输入能力；
   - 用户明确要求使用本插件。
3. 官方第一次调用失败时不要立刻回退：先检查返回结果，用官方 Computer Use 重新观察，并尝试合理的官方替代做法。官方恢复可用后，应切回官方方式。
4. 如果官方 Computer Use 因为应用未授权、用户拒绝或撤销授权，或者仍在等待授权而不可用，**不能用本插件绕过它**；应停下并向用户说明，除非用户在知情后明确要求使用本插件。

回退后，先用 `desktop_state` 查看光标、屏幕范围、DPI 和前台窗口；需要看屏幕时调用 `desktop_screenshot`（DPI 感知的完整虚拟桌面，不要使用在缩放显示器上可能只截到左上角一块的临时 PowerShell/WinForms 截图脚本）；最后用 `desktop_input` 执行按键、鼠标和文本操作。

该提示同时要求 AI 遵守 DSH 的权限设置，不能为了绕过逐次确认而改用其他工具合成输入或截取屏幕。它会在加载此插件的每个会话中生效，无需额外提示。

## 权限与逐次确认

本插件不维护自己的权限开关，而是直接跟随 DSH 左下角的当前权限设置。每次调用工具前，插件会读取当前会话的有效权限预设：

| DSH 当前权限 | 本插件的行为 |
| --- | --- |
| 完全权限（Full access） | 不额外询问，直接执行。DSH 自身的其他安全限制仍然有效。 |
| 仅可查看、工作区内修改、自动审查或自定义等非完全权限 | 每次调用 `desktop_input`、`desktop_state` 或 `desktop_screenshot` 前，都通过 DSH 的审批机制请求确认；即使连续调用、动作内容相同，也要逐次确认。 |

确认由 DSH 的审批流程处理，不是弹窗之外的旁路：拒绝、取消或无法审批时，本次调用不会执行；每次允许只对当前这一次调用有效。如果 DSH 启用了自动审查，是否还需要你手动确认由该流程决定。如果当前权限状态无法确定（例如自定义预设无法匹配或没有会话上下文），插件会按“非完全权限”处理，请求确认。

这意味着只要左下角不是“完全权限”，AI 每执行一次桌面控制或桌面截图都需要先经过 DSH 的审批。要停止逐次确认，请把 DSH 权限切换为“完全权限”；要恢复确认，切回其他权限即可。本插件不会修改、提升或绕过 DSH 的权限设置。

## 使用

典型流程：

1. 先调用 `desktop_state` 查看当前活动窗口、DPI 信息和屏幕范围。
2. 需要根据屏幕内容定位时，调用 `desktop_screenshot`，打开返回的 PNG 并结合 `image`/`screen`/`dpi` 计算物理坐标。
3. 点击目标窗口内部使其获得焦点，或使用快捷键。
4. 按顺序通过 `desktop_input` 执行动作。

示例步骤：

```json
[
  { "action": "click", "x": 620, "y": 410 },
  { "action": "key", "keys": "ctrl+a" },
  { "action": "type", "text": "hello from DSH" },
  { "action": "key", "keys": "enter" }
]
```

### 坐标

坐标为 Windows 虚拟桌面上的物理像素，`(0, 0)` 位于主屏幕左上角。`desktop_state` 返回 `screen.x/y/width/height`，前台窗口的 `window` 和 `client` 矩形使用相同坐标系。辅助程序在注入输入前会启用 per-monitor DPI awareness（按显示器 DPI 感知），因此在混合 DPI 的显示器上，缩放不会导致坐标偏移。`desktop_state` 和 `desktop_screenshot` 都返回 `dpi.system`（系统 DPI，未缩放为 96）与 `dpi.scale`（`system / 96`）；例如 125% 缩放时是 `system: 120, scale: 1.25`。

### 截图与坐标

`desktop_screenshot` 截取完整虚拟桌面（不是单个窗口），保存到系统临时目录，并返回：

- `path`：PNG 文件的绝对路径；用 DSH 的图像读取工具打开。
- `image.width` / `image.height`：图像的实际像素尺寸（完整虚拟桌面的物理分辨率）。
- `screen`：虚拟桌面的物理范围；图像像素 `(0, 0)` 对应 `(screen.x, screen.y)`。
- `dpi.system` / `dpi.scale`：系统 DPI 与缩放比例（例如 120 / 1.25）。
- `cursor`、`foreground`：截图时刻的光标位置和前台窗口信息。

点击坐标换算：

- 如果图像查看器按 100% 显示：`点击X = screen.x + 图像X`，`点击Y = screen.y + 图像Y`。
- 如果查看器缩小显示（例如 1920×1200 显示为 1536×960）：先用 `image.width / 显示宽度` 缩放，再映射到屏幕坐标。
- 如果看到的是裁剪后的局部图，不要直接按比例换算；请使用 `desktop_screenshot` 返回的完整 PNG。
- PNG 不包含硬件光标；需要光标位置请读取 `desktop_state.cursor`。

1.3.0 之前的版本没有内置截图。用 DPI 不感知的外部 PowerShell/WinForms 脚本截 1920×1200、125% 缩放的屏幕时，可能只得到左上角 1536×960 的裁剪图；把这张裁剪图当成完整屏幕并乘以 1.25，会导致点击偏移。内置截图在启用 DPI 感知的辅助进程中执行，因此返回完整物理分辨率图像。

### 按键语法

| 输入 | 含义 |
| --- | --- |
| `a`, `5`, `f5` | 单个按键 |
| `ctrl+shift+s` | 组合键；按键按顺序按下，再按相反顺序释放 |
| `alt+tab`, `win+r`, `ctrl+alt+delete` | 常用快捷键 |
| `enter`, `tab`, `esc`, `space`, `backspace`, `delete`, `up`, `down` | 导航键 |
| `plus` | `+` 键（放大用 `ctrl+plus`） |
| `shift+a` | 通过物理按键输入大写 A |
| `num0`–`num9`, `add`, `subtract`, `multiply`, `divide`, `decimal` | 小键盘按键 |

键名之间的字面 `+` 表示组合键。若要输入加号字符，请使用 `type` 并传入 `"+"`，或在组合键中使用 `plus`。

`type` 的设计参考 AutoHotkey：默认 `mode: "text"` 对应 `SendText` / 文本模式，通过 `SendInput` 以 Unicode 字符发送字面文本，因此当前输入法不会吞掉空格、字母或中文标点。`mode: "keys"` 对应 AutoHotkey 默认的 `Send`，对可打印 ASCII 字符按当前键盘布局发送物理按键（其他字符回退到 Unicode）；只建议在拒绝 Unicode 输入的应用中使用，因为输入法可能拦截这些按键。按键和快捷键仍然发送真实的虚拟键事件。如果中文输入法全局拦截 `ctrl+a`（已知的微软拼音/搜狗冲突），该快捷键的表现会和物理键盘一致；可以切换到英文输入法，或使用 `shift+home`/`shift+end` 选择文本。

### 动作

| 动作 | 字段 | 说明 |
| --- | --- | --- |
| `key` | `keys`，可选 `repeat`、`holdMs`、`intervalMs` | 按下一个组合键。`repeat` 为 1–200。 |
| `type` | `text`，可选 `intervalMs`、`mode` | 默认 `mode: "text"`，即 AutoHotkey `SendText` 风格：每个可打印字符都通过带 `KEYEVENTF_UNICODE` 的 `SendInput` 发送，因此输入法或键盘布局无法改写。中文、ASCII、空格和 emoji 都会原样到达。`mode: "keys"` 为 AutoHotkey 默认 `Send` 风格：可打印 ASCII 按当前布局发送物理按键（部分游戏/应用需要，但输入法可能拦截）；非 ASCII 回退到 Unicode。`\n`/`\r\n` 会按 Enter，`\t` 会按 Tab。快捷键请使用 `key`。 |
| `key_down` / `key_up` | `keys` | 跨步骤、跨调用保持按下或释放按键。 |
| `move` | `x`/`y` 或 `dx`/`dy`，可选 `durationMs` | 绝对或相对移动指针。 |
| `click` | 可选 `x`/`y`、`button`、`count`、`holdMs`、`intervalMs` | 按钮：`left`、`right`、`middle`、`x1`、`x2`。`count` 为 1–10。 |
| `drag` | 可选起点 `x`/`y`，必填 `toX`/`toY`，`button`、`durationMs` | 按住按钮平滑拖动。 |
| `scroll` | `delta`、`horizontal`，可选 `x`/`y` | 滚轮格数（120 单位）；`delta` 为正向上滚动，`horizontal` 为正向右滚动。 |
| `mouse_down` / `mouse_up` | `button` | 按住或释放鼠标按钮，例如在 `move` 前后使用。 |
| `wait` | `ms` | 暂停，0–60000 毫秒。 |
| `release_all` | 无 | 释放因错误或取消而仍处于按下状态的修饰键和鼠标按钮。 |

单次调用最多 200 步、每个 `type` 步骤最多 20000 个字符，预计总时长不超过 120 秒。更长的操作请拆成多次调用。

### 保持修饰键

`key_down`/`key_up` 和 `mouse_down`/`mouse_up` 的状态会跨步骤、跨调用保持，适用于 Ctrl+点击或 Shift+点击等手势：

```json
[
  { "action": "key_down", "keys": "ctrl" },
  { "action": "click", "x": 300, "y": 220 },
  { "action": "key_up", "keys": "ctrl" }
]
```

`type` 的行为刻意设计成 AutoHotkey 的文本模式：它插入字面字符，而不是按布局键，因此在中文/日文/韩文输入法环境中是可靠的输入方式。若要执行复制、全选之类的物理快捷键，请使用带修饰键的 `key`（例如 `key "ctrl+c"`），或在其他按键动作前后用 `key_down` 保持修饰键。`type` 用于输入文本，不用于触发快捷键。

## 输出

三个工具都返回一个 JSON 字符串。示例：

```json
{
  "ok": true,
  "actions": 3,
  "cursor": { "x": 620, "y": 410 },
  "foreground": {
    "title": "记事本",
    "pid": 1234,
    "process": "notepad",
    "window": { "x": 100, "y": 80, "width": 900, "height": 600 },
    "client": { "x": 108, "y": 111, "width": 884, "height": 561 }
  }
}
```

`desktop_state` 返回 `ok`、`cursor`、`screen`、`dpi` 和 `foreground`（含 `client`）。

`desktop_screenshot` 返回 `ok`、`path`、`image`、`screen`、`dpi`、`cursor`、`foreground` 和 `note`，例如：

```json
{
  "ok": true,
  "path": "C:\\Users\\name\\AppData\\Local\\Temp\\dsh-desktop-20261214-202755-3eae9651.png",
  "image": { "width": 1920, "height": 1200 },
  "screen": { "x": 0, "y": 0, "width": 1920, "height": 1200 },
  "dpi": { "system": 120, "scale": 1.25 },
  "cursor": { "x": 1636, "y": 482 },
  "foreground": { "title": "Microsoft Edge", "pid": 1234, "process": "msedge" },
  "note": "The PNG is the complete virtual desktop in physical pixels. ..."
}
```

## 限制

- 输入只会作用于交互式桌面。管理员权限/UAC 窗口、安全桌面或阻止注入输入的应用可能会拒绝输入。如果调用返回 Windows 错误，工具会报告该错误。
- 键名使用 US ANSI 风格的虚拟键码；`type` 基于 Unicode，不受键盘布局和输入法影响。其他键盘布局可能需要不同的键名来触发标点快捷键。
- `type` 发送的是 Unicode 字符，因此只接受原始物理扫描码输入的部分游戏或应用可能忽略它；这类场景请使用 `key`/`key_down`/`key_up`。
- 工具每次调用都会启动 Windows PowerShell（启动开销通常为几百毫秒），并编译 C# 辅助代码。它不适合需要精确实时时序的场景。
- `drag` 拖过屏幕边缘时，如果目标窗口需要通过任务栏按钮激活，可能无法完成放置；请先移动到任务栏按钮上。
- `desktop_screenshot` 返回完整虚拟桌面的 PNG 和元数据，但不提供按窗口裁剪、OCR 或图像识别；查看图像请使用 DSH 的图像读取工具，并注意物理坐标与查看器缩放比例。
- 取消调用会终止 PowerShell 辅助进程。如果按键或鼠标按钮已经被按下，请调用 `release_all`、`key_up` 或 `mouse_up`。
- 辅助程序仅支持 Windows。在其他平台上三个工具都会返回错误。

## 文件

| 文件 | 用途 |
| --- | --- |
| `index.js` | 三个工具的定义、参数校验、权限确认和 PowerShell 桥接 |
| `lib/desktop.ps1` | SendInput、状态读取、DPI 感知全屏截图辅助程序与 C# P/Invoke 代码 |
| `cordis.patch.yml` | Host bundle 配置项 |
| `package.json` | bundle 元数据与导出配置 |
| `locale/en.json`、`locale/zh.json` | 工具和 bundle 的显示文本 |
| `icon.svg` | 原创 bundle 图标 |

## 开发检查

在本目录下：

```powershell
$request = '{"mode":"state"}'
$request | powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\lib\desktop.ps1 state

$shotRequest = '{"mode":"screenshot"}'
$shotRequest | powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\lib\desktop.ps1 screenshot
```

首次状态调用会编译 C# 辅助代码，因此可能比后续调用慢，这是正常现象。截图调用返回的 `path` 指向完整虚拟桌面的 PNG；检查 `image.width/height` 与 `screen` 是否符合当前物理分辨率。

如需单独测试输入，打开记事本，调用 `desktop_state` 找到其客户区，然后用 `desktop_input` 点击并输入。验证时建议使用安全、可撤销的操作。

## 许可证

本项目采用 CC0 1.0 Universal（公有领域贡献）协议，详见 [LICENSE](LICENSE) 或 [知识共享官方页面](https://creativecommons.org/publicdomain/zero/1.0/)。
