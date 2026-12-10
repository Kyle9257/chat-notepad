/**
 * 对话记事本（chat-notepad）的 DeepSeek Harness 侧桥接。
 *
 * 界面仍然是对面那个原生置顶小窗（Python + PySide6 + Qt Quick，由仓库的 Windows 便携包提供）；
 * 本插件只做两件事：把「什么时候该开窗、怎么写规划」的纪律注册成 skill，把窗口的命令行
 * 包成一个模型可调用的 `chat_notepad` 工具。数据文件沿用 Chat Notepad 的 JSON 格式，一个会话一份。
 *
 * 只有 Windows 才有窗口，本文件不 import 任何 DSH 包，避免插件加载失败。
 * @module chat-notepad
 */

import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

/** Cordis 插件名。 */
export const name = 'chat-notepad'
/** 需要的能力：skill 目录 + 工具注册表。 */
export const inject = ['skills', 'tools']

/** Skill 名（kebab-case，DSH 的 skill 命名规则）。 */
const SKILL_NAME = 'chat-notepad'
/** Skill 正文：沿用仓库里 Codex 与 DSH 共用的一份 markdown。 */
const SKILL_BODY_URL = new URL('./skills/chat-notepad/SKILL.md', import.meta.url)
/** 相对资源根：`references/` 里的文档按它解析。 */
const RESOURCE_BASE = {
  kind: 'directory',
  path: fileURLToPath(new URL('./skills/chat-notepad/', import.meta.url)),
}
/** 与打包内置 skill 同级，优先于用户目录里的同名 skill。 */
const BUNDLED_RANK = 600
const INVOCATION = { modelInvocable: true, userInvocable: true }
const SKILL_DESCRIPTION = '对话记事本：在对话旁弹出一个始终置顶的 Windows 桌面小窗，实时显示目标、待办分级与完成进度，'
  + '避免长对话里步骤被消息淹没。任务拆出 ≥4 步、跨多轮、多文件改造，或用户抱怨“步骤记不住 / 消息刷过去了 / 要往上翻”时主动开启；'
  + '用户说“开启记事本 / 打开对话记事本 / 弹个记事本”时直接开启。每个对话独立窗口与独立数据，支持四级风险分级。'

/** 工具动作与 CLI 子命令的对应关系，同时是给模型看的动作清单。 */
const ACTIONS = ['open', 'plan', 'add', 'sub', 'level', 'start', 'done', 'todo', 'note', 'list', 'close', 'windows']

/** 未安装桌面程序时返回给模型的处置说明。 */
const INSTALL_HINT = '没找到 Chat Notepad 桌面程序（%LOCALAPPDATA%\\ChatNotepad）。'
  + '它的界面是本地 Python + Qt 窗口，需要先安装 Windows 便携包：'
  + '到 https://github.com/Kyle9257/chat-notepad/releases/latest/download/chat-notepad-windows-x64.zip 下载便携包，'
  + '解压后运行包内 install_portable.ps1；或用环境变量 CHAT_NOTEPAD_EXE 指向 chat-notepad.exe。'
  + '本插件的全部动作都经由这个命令行，装好之前窗口和清单都不会出现。'

/**
 * 会话数据文件所在目录：一个会话一份 JSON，与工作区无关，换项目也不串。
 * @returns 数据目录的绝对路径。
 */
function dataDirectory() {
  const base = process.env.LOCALAPPDATA || join(homedir(), 'AppData', 'Local')
  return join(base, 'ChatNotepad', 'data', 'sessions')
}

/**
 * 与便携包 CLI 一致的会话短码：sha256(session) 前 8 位十六进制。
 * @param sessionId - DSH 会话 id。
 * @returns 8 位短码。
 */
function sessionShortId(sessionId) {
  return createHash('sha256').update(sessionId, 'utf8').digest('hex').slice(0, 8)
}

/**
 * 定位便携包里的 chat-notepad.exe：环境变量 → 安装目录的 active.txt → versions 下最新版本。
 * @returns 可执行文件路径，未安装时返回 undefined。
 */
function resolveExecutable() {
  const override = process.env.CHAT_NOTEPAD_EXE
  if (override && existsSync(override)) return override
  if (process.platform !== 'win32') return undefined
  const root = join(process.env.LOCALAPPDATA || join(homedir(), 'AppData', 'Local'), 'ChatNotepad')
  const activePath = join(root, 'active.txt')
  if (existsSync(activePath)) {
    const version = readFileSync(activePath, 'ascii').trim()
    const executable = join(root, 'versions', version, 'chat-notepad.exe')
    if (version && existsSync(executable)) return executable
  }
  return undefined
}

/**
 * 执行一次 CLI 调用，把 stdout 与 stderr 合成一段文本。
 * @param executable - chat-notepad.exe 路径。
 * @param argv - 位置动作与选项。
 * @returns 退出码与输出文本。
 */
function runCli(executable, argv) {
  return new Promise(resolve => {
    const child = spawn(executable, argv, { windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] })
    let output = ''
    const timer = setTimeout(() => {
      child.kill()
      output += '\n（命令超时，已终止）'
    }, 20000)
    child.stdout.setEncoding('utf8')
    child.stderr.setEncoding('utf8')
    child.stdout.on('data', chunk => { output += chunk })
    child.stderr.on('data', chunk => { output += chunk })
    child.on('error', error => {
      clearTimeout(timer)
      resolve({ code: 1, output: `${output}\n${error.message}`.trim() })
    })
    child.on('close', code => {
      clearTimeout(timer)
      resolve({ code: code ?? 1, output: output.trim() })
    })
  })
}

/**
 * 把一次工具调用翻译成 CLI 参数序列；`plan` 会拆成「写目标」和「写清单」两次调用。
 * @param action - 动作名。
 * @param args - 模型参数。
 * @returns 待执行的参数列表，空数组表示没有可执行内容。
 */
function planCommands(action, args) {
  const text = typeof args.text === 'string' ? args.text : ''
  const target = typeof args.target === 'string' ? args.target : ''
  const goal = typeof args.goal === 'string' ? args.goal : ''
  const tasks = Array.isArray(args.tasks) ? args.tasks.map(item => String(item)).filter(item => item.trim()) : []
  switch (action) {
    case 'open':
      return [['open', '--title', typeof args.title === 'string' && args.title.trim() ? args.title.trim() : '对话记事本']]
    case 'plan': {
      const commands = []
      if (goal.trim()) commands.push(['goal', goal.trim()])
      if (tasks.length > 0) commands.push(['addmany', tasks.join('\n')])
      return commands
    }
    case 'add':
      return [['add', text]]
    case 'sub':
      return [['sub', target, text]]
    case 'level':
      return [['level', target, String(args.level)]]
    case 'start':
      return [['do', target]]
    case 'done':
      return [['done', target]]
    case 'todo':
      return [['todo', target]]
    case 'note':
      return [['note', text]]
    case 'list':
      return [['list']]
    case 'close':
      return [['close']]
    case 'windows':
      return [['windows']]
    default:
      throw new Error(`未知动作 ${JSON.stringify(action)}，可用：${ACTIONS.join(' / ')}`)
  }
}

/** 注册给模型的 `chat_notepad` 工具。 */
const notepadTool = {
  name: 'chat_notepad',
  description: '驱动对话记事本的置顶桌面小窗：开窗、写目标与待办（每行按风险带 ! / !! / !!! 前缀）、'
    + '推进状态、记速记、读清单、关窗。一个对话一个窗口，会话身份由宿主提供，不需要传 id。'
    + '动作用 open 开窗，plan 写目标+清单，add / sub 加条目，start / done / todo 切状态，'
    + 'level 改分级，note 记速记，list 读当前真实进度，close 关窗，windows 列出所有已登记窗口。',
  parameters: {
    type: 'object',
    additionalProperties: false,
    required: ['action'],
    properties: {
      action: {
        type: 'string',
        enum: ACTIONS,
        description: 'open 开窗 | plan 写目标与清单 | add 加顶层条目 | sub 加二级条目 | level 改分级 | '
          + 'start 设为进行中 | done 标记完成 | todo 退回待办 | note 记速记 | list 读清单 | close 关窗 | windows 列出窗口',
      },
      title: { type: 'string', description: 'open 时的窗口标题，通常是当前对话主题。' },
      goal: { type: 'string', description: 'plan 的目标，一句话说清本轮要交付什么。' },
      tasks: {
        type: 'array',
        items: { type: 'string' },
        description: 'plan 的顶层待办，一条一行；按风险加前缀：! 中度、!! 核心、!!! 重构，无前缀为一般。',
      },
      text: { type: 'string', description: 'add / sub / note 的正文；sub 时是子项文本。' },
      target: { type: 'string', description: 'sub / level / start / done / todo 的目标：条目 6 位 id 或一级序号。' },
      level: { type: 'integer', enum: [1, 2, 3, 4], description: 'level 的目标分级：1 一般、2 中度、3 核心、4 重构。' },
    },
  },
  output: {
    schema: {
      type: 'object',
      additionalProperties: false,
      required: ['ok', 'output'],
      properties: {
        ok: { type: 'boolean', description: '命令是否成功退出。' },
        output: { type: 'string', description: '记事本命令的原始输出，包含条目 id 与真实进度。' },
      },
    },
    render: (_args, value) => [{ type: 'text', text: value.output }],
  },
  /**
   * 把一次调用翻译成 CLI 调用，并把结果原样交给模型（`list` 的输出就是唯一可信的进度来源）。
   * @param args - 模型参数。
   * @param exec - 执行上下文，提供会话身份。
   * @returns `{ ok, output }`。
   */
  async execute(args, exec) {
    const action = String(args.action)
    if (!ACTIONS.includes(action)) {
      throw new Error(`未知动作 ${JSON.stringify(action)}，可用：${ACTIONS.join(' / ')}`)
    }
    if (process.platform !== 'win32') {
      return { ok: false, output: '对话记事本的界面是 Windows 桌面窗口，当前宿主不是 Windows，无法开窗。' }
    }
    const sessionId = exec.agent?.id
    if (!sessionId) throw new Error('chat_notepad 需要会话身份：这次调用没有归属的 agent session。')
    const commands = planCommands(action, args)
    if (commands.length === 0) throw new Error('这个动作没有可执行内容：plan 至少要给 goal 或 tasks 之一。')
    const executable = resolveExecutable()
    if (!executable) return { ok: false, output: INSTALL_HINT }
    const directory = dataDirectory()
    mkdirSync(directory, { recursive: true })
    const dataPath = join(directory, `${sessionShortId(sessionId)}.json`)
    const base = ['--data', dataPath, '--session', sessionId]
    const collected = []
    for (const argv of commands) {
      const result = await runCli(executable, [...argv, ...base])
      collected.push(result.output)
      if (result.code !== 0) {
        return { ok: false, output: collected.filter(Boolean).join('\n') || `命令以退出码 ${result.code} 结束。` }
      }
    }
    return { ok: true, output: collected.filter(Boolean).join('\n') || '（命令没有输出）' }
  },
}

/** 打包内置的 chat-notepad skill。 */
const provider = {
  name: SKILL_NAME,
  list: () => Promise.resolve([{
    name: SKILL_NAME,
    description: SKILL_DESCRIPTION,
    invocation: INVOCATION,
    provider: SKILL_NAME,
    source: 'bundled',
    resourceBase: RESOURCE_BASE,
    rank: BUNDLED_RANK,
    locator: SKILL_BODY_URL,
  }]),
  /**
   * 读取 skill 正文；YAML frontmatter 只服务于 Codex 侧发现，这里剥掉再交给模型。
   * @returns 完整 skill 定义。
   */
  async get() {
    const raw = readFileSync(SKILL_BODY_URL, 'utf8')
    const content = raw.replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n/, '')
    return {
      name: SKILL_NAME,
      description: SKILL_DESCRIPTION,
      invocation: INVOCATION,
      provider: SKILL_NAME,
      source: 'bundled',
      resourceBase: RESOURCE_BASE,
      content,
      metadata: { version: '2.1.2', author: 'Kyle' },
    }
  },
}

/**
 * 注册 skill 提供方与 `chat_notepad` 工具。
 * @param ctx - 插件上下文。
 */
export function apply(ctx) {
  ctx.skills.registerProvider(() => provider)
  ctx.tools.register(notepadTool)
}
