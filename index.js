import { spawn } from 'node:child_process'
import { existsSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const helperPath = fileURLToPath(new URL('./lib/desktop.ps1', import.meta.url))

const ACTIONS = new Set([
  'key',
  'type',
  'key_down',
  'key_up',
  'move',
  'click',
  'drag',
  'scroll',
  'mouse_down',
  'mouse_up',
  'wait',
  'release_all',
])

function powershellPath() {
  const root = process.env.SystemRoot || process.env.windir || 'C:\\Windows'
  const candidate = path.join(root, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe')
  return existsSync(candidate) ? candidate : 'powershell.exe'
}

function validateNumber(step, index, name, { min = 0, max = 60000 } = {}) {
  const value = step[name]
  if (value === undefined) return 0
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) {
    throw new Error(`Step ${index + 1}: ${name} must be a number between ${min} and ${max}.`)
  }
  return value
}

function validateSteps(steps) {
  if (!Array.isArray(steps) || steps.length === 0) {
    throw new Error('steps must contain at least one action.')
  }
  if (steps.length > 200) {
    throw new Error('A single call supports at most 200 steps. Split the sequence into smaller calls.')
  }
  let estimatedMs = 0
  for (let index = 0; index < steps.length; index++) {
    const step = steps[index]
    if (step === null || typeof step !== 'object' || Array.isArray(step)) {
      throw new Error(`Step ${index + 1} must be an object.`)
    }
    if (!ACTIONS.has(step.action)) {
      throw new Error(`Step ${index + 1}: unknown action "${String(step.action)}".`)
    }
    if (step.keys !== undefined && typeof step.keys !== 'string') {
      throw new Error(`Step ${index + 1}: keys must be a string.`)
    }
    if (step.button !== undefined && !['left', 'right', 'middle', 'x1', 'x2'].includes(step.button)) {
      throw new Error(`Step ${index + 1}: button must be left, right, middle, x1, or x2.`)
    }
    switch (step.action) {
      case 'key': {
        if (typeof step.keys !== 'string' || step.keys.trim() === '') {
          throw new Error(`Step ${index + 1}: key requires keys.`)
        }
        const repeat = step.repeat ?? 1
        if (!Number.isInteger(repeat) || repeat < 1 || repeat > 200) {
          throw new Error(`Step ${index + 1}: repeat must be an integer between 1 and 200.`)
        }
        const holdMs = validateNumber(step, index, 'holdMs', { max: 10000 })
        const intervalMs = validateNumber(step, index, 'intervalMs', { max: 10000 })
        estimatedMs += repeat * ((step.holdMs === undefined ? 15 : holdMs) + intervalMs)
        break
      }
      case 'type': {
        if (typeof step.text !== 'string') {
          throw new Error(`Step ${index + 1}: type requires text.`)
        }
        if (step.text.length > 20000) {
          throw new Error(`Step ${index + 1}: text is limited to 20000 characters per step.`)
        }
        const intervalMs = validateNumber(step, index, 'intervalMs', { max: 60000 })
        if (step.mode !== undefined && step.mode !== 'text' && step.mode !== 'keys') {
          throw new Error(`Step ${index + 1}: type mode must be "text" or "keys".`)
        }
        estimatedMs += step.text.length * intervalMs
        break
      }
      case 'key_down':
      case 'key_up': {
        if (typeof step.keys !== 'string' || step.keys.trim() === '') {
          throw new Error(`Step ${index + 1}: ${step.action} requires keys.`)
        }
        break
      }
      case 'move': {
        const durationMs = validateNumber(step, index, 'durationMs', { max: 60000 })
        estimatedMs += durationMs
        const hasX = step.x !== undefined
        const hasY = step.y !== undefined
        const hasDx = step.dx !== undefined
        const hasDy = step.dy !== undefined
        if (hasX || hasY) {
          if (!(hasX && hasY)) {
            throw new Error(`Step ${index + 1}: move requires both x and y when either is provided.`)
          }
          validateNumber(step, index, 'x', { min: -1000000, max: 1000000 })
          validateNumber(step, index, 'y', { min: -1000000, max: 1000000 })
        } else if (hasDx || hasDy) {
          validateNumber(step, index, 'dx', { min: -1000000, max: 1000000 })
          validateNumber(step, index, 'dy', { min: -1000000, max: 1000000 })
        } else {
          throw new Error(`Step ${index + 1}: move requires x and y, or dx and dy.`)
        }
        break
      }
      case 'click': {
        const count = step.count ?? 1
        if (!Number.isInteger(count) || count < 1 || count > 10) {
          throw new Error(`Step ${index + 1}: count must be an integer between 1 and 10.`)
        }
        const holdMs = validateNumber(step, index, 'holdMs', { max: 60000 })
        const intervalMs = validateNumber(step, index, 'intervalMs', { max: 60000 })
        estimatedMs += count * (step.holdMs === undefined ? 30 : holdMs) + (count - 1) * (step.intervalMs === undefined ? 80 : intervalMs)
        const hasX = step.x !== undefined
        const hasY = step.y !== undefined
        if (hasX !== hasY) {
          throw new Error(`Step ${index + 1}: click requires both x and y when either is provided.`)
        }
        if (hasX) {
          validateNumber(step, index, 'x', { min: -1000000, max: 1000000 })
          validateNumber(step, index, 'y', { min: -1000000, max: 1000000 })
        }
        break
      }
      case 'drag': {
        if (step.toX === undefined || step.toY === undefined) {
          throw new Error(`Step ${index + 1}: drag requires toX and toY.`)
        }
        validateNumber(step, index, 'toX', { min: -1000000, max: 1000000 })
        validateNumber(step, index, 'toY', { min: -1000000, max: 1000000 })
        const hasX = step.x !== undefined
        const hasY = step.y !== undefined
        if (hasX !== hasY) {
          throw new Error(`Step ${index + 1}: drag requires both x and y when a start point is provided.`)
        }
        if (hasX) {
          validateNumber(step, index, 'x', { min: -1000000, max: 1000000 })
          validateNumber(step, index, 'y', { min: -1000000, max: 1000000 })
        }
        const durationMs = validateNumber(step, index, 'durationMs', { max: 60000 })
        estimatedMs += step.durationMs === undefined ? 250 : durationMs
        break
      }
      case 'scroll': {
        const delta = validateNumber(step, index, 'delta', { min: -10000, max: 10000 })
        const horizontal = validateNumber(step, index, 'horizontal', { min: -10000, max: 10000 })
        if (delta === 0 && horizontal === 0) {
          throw new Error(`Step ${index + 1}: scroll requires a non-zero delta or horizontal value.`)
        }
        const hasX = step.x !== undefined
        const hasY = step.y !== undefined
        if (hasX !== hasY) {
          throw new Error(`Step ${index + 1}: scroll requires both x and y when either is provided.`)
        }
        if (hasX) {
          validateNumber(step, index, 'x', { min: -1000000, max: 1000000 })
          validateNumber(step, index, 'y', { min: -1000000, max: 1000000 })
        }
        break
      }
      case 'wait': {
        estimatedMs += validateNumber(step, index, 'ms', { max: 60000 })
        break
      }
      case 'mouse_down':
      case 'mouse_up':
      case 'release_all':
        break
    }
  }
  if (estimatedMs > 120000) {
    throw new Error('The estimated duration exceeds 120 seconds. Split the sequence into smaller calls.')
  }
}

function parseHelperOutput(stdout, stderr, code) {
  const text = stdout.replace(/^\uFEFF/, '').trim()
  const lines = text.split(/\r?\n/).filter((line) => line.trim() !== '')
  let parsed
  for (let i = lines.length - 1; i >= 0; i--) {
    const line = lines[i].trim()
    if (!line.startsWith('{')) continue
    try {
      parsed = JSON.parse(line)
      break
    } catch {
      // Keep looking for the JSON result line.
    }
  }
  if (parsed !== undefined) {
    if (parsed.ok !== true) {
      throw new Error(parsed.error || 'Desktop input helper failed.')
    }
    if (code !== 0) {
      throw new Error(`Desktop input helper exited with code ${code}.`)
    }
    return JSON.stringify(parsed)
  }
  const detail = [stderr.trim(), text].filter(Boolean).join('\n').trim()
  const clipped = detail.length > 2000 ? `${detail.slice(0, 2000)}...` : detail
  throw new Error(
    `Desktop input helper failed${code === null ? '' : ` with exit code ${code}`}${clipped ? `: ${clipped}` : '.'}`,
  )
}

function runHelper(mode, payload, signal, activeChildren) {
  if (process.platform !== 'win32') {
    return Promise.reject(new Error('Desktop input is only available on Windows.'))
  }
  const input = JSON.stringify({ mode, ...payload })
  return new Promise((resolve, reject) => {
    let child
    try {
      child = spawn(
        powershellPath(),
        [
          '-NoLogo',
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          helperPath,
          mode,
        ],
        {
          stdio: ['pipe', 'pipe', 'pipe'],
          windowsHide: true,
        },
      )
    } catch (error) {
      reject(new Error(`Failed to start Windows PowerShell: ${error.message}`))
      return
    }
    activeChildren.add(child)
    let stdout = ''
    let stderr = ''
    let settled = false

    const cleanup = () => {
      activeChildren.delete(child)
      if (signal) signal.removeEventListener('abort', onAbort)
    }
    const finish = (callback) => {
      if (settled) return
      settled = true
      cleanup()
      callback()
    }
    const onAbort = () => {
      if (settled) return
      try {
        child.kill()
      } catch {
        // The process may already have exited.
      }
      finish(() => reject(new Error('Desktop input was cancelled. If a key or mouse button was held, call desktop_input with release_all.')))
    }

    child.stdout.setEncoding('utf8')
    child.stderr.setEncoding('utf8')
    child.stdout.on('data', (chunk) => {
      stdout += chunk
    })
    child.stderr.on('data', (chunk) => {
      stderr += chunk
    })
    child.on('error', (error) => {
      finish(() => reject(new Error(`Failed to start Windows PowerShell: ${error.message}`)))
    })
    child.on('close', (code) => {
      finish(() => {
        try {
          resolve(parseHelperOutput(stdout, stderr, code))
        } catch (error) {
          reject(error)
        }
      })
    })
    child.stdin.on('error', () => {
      // The helper may exit before reading all input; close/error handlers report the real failure.
    })
    if (signal) {
      if (signal.aborted) {
        onAbort()
        return
      }
      signal.addEventListener('abort', onAbort, { once: true })
    }
    child.stdin.end(input, 'utf8')
  })
}

const inputTool = {
  name: 'desktop_input',
  description:
    'Fallback tool for simulated Windows keyboard and mouse input. Use DSH\'s official Computer Use first; call this tool only when official Computer Use is unavailable, cannot access or control the target app or window, or is clearly stuck, or when the user explicitly asks for this tool. Never use it to bypass official Computer Use app authorization. Actions run in order against whatever window is active; click a window or use a keyboard shortcut to focus it first. Coordinates are physical pixels on the virtual desktop, with (0,0) at the top-left of the primary screen; call desktop_state to read the cursor, screen bounds, and the foreground window and client rectangles before acting, and desktop_screenshot for a DPI-aware full-screen image before choosing coordinates. key syntax examples: "ctrl+shift+s", "alt+tab", "win+r", "enter", "f5"; separate keys with "+" and use "plus" for the plus key. type inserts literal Unicode text (AutoHotkey SendText-style) by default, so the active IME or keyboard layout cannot rewrite it; set mode:"keys" for AutoHotkey default Send-style physical layout keys. newline/tab press Enter/Tab. Use key for shortcuts. key_down/key_up hold keys across steps and calls; pair them, for example key_down ctrl, click, key_up ctrl. move accepts x/y or dx/dy. drag accepts an optional start x/y and required toX/toY. scroll uses delta (positive up) and horizontal (positive right) in wheel notches. release_all releases modifier keys and mouse buttons. Some elevated, UAC, or secure-desktop windows reject injected input; if a sequence fails while keys or buttons are held, call release_all or the matching key_up/mouse_up.',
  parameters: {
    type: 'object',
    properties: {
      steps: {
        type: 'array',
        description: 'Ordered input actions. Each step is one object with an action field and the fields that action uses.',
        items: {
          type: 'object',
          additionalProperties: false,
          required: ['action'],
          properties: {
            action: {
              type: 'string',
              enum: ['key', 'type', 'key_down', 'key_up', 'move', 'click', 'drag', 'scroll', 'mouse_down', 'mouse_up', 'wait', 'release_all'],
              description:
                'Action to perform: key (press a chord), type (type text), key_down/key_up (hold or release keys), move, click, drag, scroll, mouse_down/mouse_up, wait, or release_all.',
            },
          keys: {
            type: 'string',
            description:
              'Key or chord for key, key_down, and key_up, e.g. "ctrl+shift+s", "alt+tab", "enter", "f5", "a". Use "plus" for the plus key. key_down/key_up may name multiple keys to hold or release together.',
          },
          text: {
            type: 'string',
            description: 'Text for type. Newlines become Enter and tabs become Tab; other characters are typed as Unicode text by default (mode "text").',
          },
          x: { type: 'number', description: 'Target or start X coordinate in physical pixels on the virtual desktop.' },
          y: { type: 'number', description: 'Target or start Y coordinate in physical pixels on the virtual desktop.' },
          dx: { type: 'number', description: 'Relative horizontal movement for move, in pixels.' },
          dy: { type: 'number', description: 'Relative vertical movement for move, in pixels.' },
          toX: { type: 'number', description: 'Drag end X coordinate in physical pixels.' },
          toY: { type: 'number', description: 'Drag end Y coordinate in physical pixels.' },
          button: {
            type: 'string',
            enum: ['left', 'right', 'middle', 'x1', 'x2'],
            description: 'Mouse button for click, drag, mouse_down, and mouse_up. Defaults to left.',
          },
          count: { type: 'integer', description: 'Number of clicks for click (1-10). Defaults to 1.' },
          repeat: { type: 'integer', description: 'Number of key presses for key (1-200). Defaults to 1.' },
          durationMs: {
            type: 'integer',
            description: 'Movement or drag duration in milliseconds. move defaults to 0; drag defaults to 250; range 0-60000.',
          },
          holdMs: {
            type: 'integer',
            description: 'How long to hold a key or mouse button down per press in milliseconds. key defaults to 15; click defaults to 30.',
          },
          intervalMs: {
            type: 'integer',
            description: 'Delay between repeated key presses/clicks or between typed characters in milliseconds. Defaults to 0 for key/type and 80 for click.',
          },
          mode: {
            type: 'string',
            enum: ['text', 'keys'],
            description: 'type mode. "text" (default, AutoHotkey SendText-style) sends every printable character as Unicode so the IME/layout cannot rewrite it. "keys" (AutoHotkey default Send-style) presses physical layout keys for printable ASCII, which some games/apps require but which an active IME may intercept. Non-ASCII always uses Unicode input.',
          },
          delta: { type: 'integer', description: 'Vertical wheel notches for scroll; positive scrolls up.' },
          horizontal: { type: 'integer', description: 'Horizontal wheel notches for scroll; positive scrolls right.' },
          ms: { type: 'integer', description: 'Wait duration in milliseconds for wait, from 0 to 60000. Defaults to 100.' },
        },
      },
    },
    },
    required: ['steps'],
    additionalProperties: false,
  },
  output: {
    schema: { type: 'string' },
    render: (_args, value) => [{ type: 'text', text: value }],
  },
  async execute(args, exec) {
    validateSteps(args.steps)
    return runHelper('input', { steps: args.steps }, exec?.signal, activeChildren)
  },
}

const stateTool = {
  name: 'desktop_state',
  description:
    'Fallback Windows desktop inspection: read the current desktop state without changing it, including cursor position, virtual desktop bounds, system DPI, and the foreground window title, process, and window/client rectangles. Use this tool when falling back from official Computer Use as described in desktop-input:preference. All coordinates are physical pixels; use the screen rectangle to choose valid desktop_input coordinates and the client rectangle to target a window. Call desktop_screenshot when you need to see the desktop.',
  parameters: {
    type: 'object',
    properties: {},
    additionalProperties: false,
  },
  output: {
    schema: { type: 'string' },
    render: (_args, value) => [{ type: 'text', text: value }],
  },
  async execute(_args, exec) {
    return runHelper('state', {}, exec?.signal, activeChildren)
  },
}

const screenshotTool = {
  name: 'desktop_screenshot',
  description:
    'Fallback full-desktop screenshot: capture the complete Windows virtual desktop to a PNG at physical pixel resolution using DPI-aware capture instead of ad-hoc PowerShell or WinForms screenshots. Use this when falling back from official Computer Use as described in desktop-input:preference. Returns the PNG file path, image width/height, physical screen bounds, system DPI, cursor, and foreground window. Open the returned path with your image-reading tool. The PNG is the whole desktop, not a crop: image pixel (x,y) maps to desktop_input coordinate (screen.x + x, screen.y + y). If your image viewer downscales the image, scale coordinates by image.width / displayed width. The PNG does not include the hardware cursor; use desktop_state for the cursor. Files are written to the OS temp folder and may be cleaned up automatically.',
  parameters: {
    type: 'object',
    properties: {},
    additionalProperties: false,
  },
  output: {
    schema: { type: 'string' },
    render: (_args, value) => [{ type: 'text', text: value }],
  },
  async execute(_args, exec) {
    return runHelper('screenshot', {}, exec?.signal, activeChildren)
  },
}

const activeChildren = new Set()

const DESKTOP_INPUT_PREFERENCE = [
  '## Desktop input fallback (official Computer Use first)',
  'DSH\'s built-in official Computer Use capability (for example the `cua_run_code` tool and its `cua` object, when available in this session) is the primary way to inspect and operate the Windows desktop. Use official Computer Use first for GUI tasks.',
  'Use `desktop_state`, `desktop_screenshot`, and `desktop_input` only as a fallback: (1) when official Computer Use is not available or enabled in this session; (2) when you have tried the official path and it is clearly stuck, cannot access or control the target app or window, or lacks a required system-level input; or (3) when the user explicitly asks for these tools. Do not fall back merely because the first official call failed: inspect the result, re-observe with official Computer Use, and try a reasonable official alternative first. Once official Computer Use can make progress again, return to it.',
  'Never use these tools to bypass a denial, revocation, or pending approval from official Computer Use app authorization. If the user has not authorized the app or has denied access, stop and ask the user; do not fall back to this plugin unless the user explicitly asks for it after being told why.',
  'When falling back, briefly say why. Use `desktop_state` first, `desktop_screenshot` when you need to see the desktop, and `desktop_input` for ordered actions. `desktop_screenshot` is DPI-aware and captures the complete virtual desktop at physical pixel resolution. Its image pixel (x,y) maps to desktop_input coordinate (screen.x + x, screen.y + y). If your image viewer displays a smaller version, scale by image.width / displayed width; do not apply scaling to a crop. The PNG does not include the hardware cursor; desktop_state reports it. Do not use ad-hoc PowerShell or WinForms screenshots when desktop_screenshot is available.',
  'Calls to `desktop_input`, `desktop_state`, and `desktop_screenshot` follow DSH\'s current permission setting: outside Full access, every call requires approval through DSH. Never try to bypass that approval by switching to another tool or method.',
].join('\n')

const DESKTOP_TOOL_NAMES = new Set(['desktop_input', 'desktop_state', 'desktop_screenshot'])

const APPROVAL_DISPLAY_REASON = {
  en: 'The current DSH permission is not Full access. This plugin asks for your approval before every desktop call. Allow this call?',
  zh: '当前 DSH 权限不是“完全权限”。本插件会在每次桌面调用前请求你的确认。是否允许本次调用？',
  ja: '現在の DSH 権限は「フルアクセス」ではありません。このプラグインはデスクトップ呼び出しごとに確認します。この呼び出しを許可しますか？',
  es: 'El permiso actual de DSH no es Acceso total. Este complemento pregunta antes de cada llamada de escritorio. ¿Permitir esta llamada?',
  fr: 'L’autorisation DSH actuelle n’est pas Accès complet. Ce plugin demande votre accord avant chaque appel au bureau. Autoriser cet appel ?',
  de: 'Die aktuelle DSH-Berechtigung ist nicht „Vollzugriff“. Dieses Plugin fragt vor jedem Desktop-Aufruf nach. Diesen Aufruf erlauben?',
  ru: 'Текущее разрешение DSH — не «Полный доступ». Этот плагин запрашивает подтверждение перед каждым вызовом рабочего стола. Разрешить этот вызов?',
  pt: 'A permissão atual do DSH não é Acesso total. Este plugin pergunta antes de cada chamada da área de trabalho. Permitir esta chamada?',
}

function effectivePermission(ctx, exec) {
  const session = exec?.agent?.session
  if (!session) return undefined
  try {
    const name = ctx.permissionPresets.current(session)
    return { name, spec: ctx.permissionPresets.resolve(name) }
  } catch {
    // If the permission state cannot be determined, ask rather than bypass.
    return undefined
  }
}

function isFullAccess(permission) {
  return permission?.spec?.sandbox === 'danger-full-access' && permission.spec.approval === 'never'
}

export const inject = ['tools', 'systemPrompt', 'permissionPresets']

export function apply(ctx) {
  ctx.effect(() => () => {
    for (const child of activeChildren) {
      try {
        child.kill()
      } catch {
        // Ignore a process that has already exited.
      }
    }
  })
  ctx.systemPrompt.section({
    name: 'desktop-input:preference',
    order: 9500,
    text: DESKTOP_INPUT_PREFERENCE,
    interpolate: false,
  })
  ctx.on('tools/pre-execute', async (exec, next) => {
    if (!DESKTOP_TOOL_NAMES.has(exec?.name)) return next()
    const decision = await next()
    if (decision?.kind !== 'allow') return decision
    const permission = effectivePermission(ctx, exec)
    if (isFullAccess(permission)) return decision
    return {
      kind: 'ask',
      reason: permission
        ? `The effective DSH permission preset "${permission.name}" is not Full access; ${exec.name} requires approval before every call.`
        : `${exec.name} requires approval because the effective DSH permission could not be confirmed as Full access.`,
      displayReason: APPROVAL_DISPLAY_REASON,
    }
  })
  ctx.tools.register(inputTool)
  ctx.tools.register(stateTool)
  ctx.tools.register(screenshotTool)
}
