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

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { createUserMessage } from '@deepseek-ai/dsh-llm'
import { dataDirectory, INSTALL_HINT, resolveExecutable, runForConversation, syncContext } from './lib/desktop-cli.js'
import { contextPayload, requireConversationContext } from './lib/host-context.js'
import { packageAuthor, packageVersion } from './lib/package-meta.js'
import { registerSessionSync } from './lib/session-sync.js'
import { registerWindowEventBridge } from './lib/window-events.js'

/** Cordis 插件名。 */
export const name = 'chat-notepad'
/** 需要的能力：skill 目录 + 工具注册表。 */
export const inject = ['skills', 'tools', 'sessions', 'agents']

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
  + '用户说“开启记事本 / 打开对话记事本 / 弹个记事本”时直接开启。每个对话独立窗口与独立数据，支持三级风险分级。'

/** 工具动作与 CLI 子命令的对应关系，同时是给模型看的动作清单。 */
const ACTIONS = ['open', 'plan', 'add', 'sub', 'level', 'start', 'done', 'todo', 'note', 'list', 'close', 'windows']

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
        description: 'plan 的顶层待办，一条一行；按风险加前缀：! 中度、!! 高风险，无前缀为一般；旧的 !!! 前缀会按高风险处理。',
      },
      text: { type: 'string', description: 'add / sub / note 的正文；sub 时是子项文本。' },
      target: { type: 'string', description: 'sub / level / start / done / todo 的目标：条目 6 位 id 或一级序号。' },
      level: { type: 'integer', enum: [1, 2, 3], description: 'level 的目标分级：1 一般、2 中度、3 高风险。' },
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
    const context = requireConversationContext(exec)
    const commands = planCommands(action, args)
    if (commands.length === 0) throw new Error('这个动作没有可执行内容：plan 至少要给 goal 或 tasks 之一。')
    const executable = resolveExecutable()
    if (!executable) return { ok: false, output: INSTALL_HINT }
    const title = typeof args.title === 'string' ? args.title.trim() : ''
    const contextResult = await syncContext(executable, context, contextPayload(context, {
      title,
      status: 'working',
      activity: action === 'open' ? '记事本已连接当前对话' : `正在同步 ${action}`,
    }))
    if (contextResult.code !== 0) return { ok: false, output: contextResult.output }
    const collected = []
    for (const argv of commands) {
      const result = await runForConversation(executable, context.conversationId, argv)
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
      metadata: { version: packageVersion, author: packageAuthor },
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
  const executable = resolveExecutable()
  if (executable) {
    ctx.effect(() => registerSessionSync(ctx, executable), 'chat-notepad: conversation lifecycle sync')
    ctx.effect(
      () => registerWindowEventBridge(ctx, dataDirectory(), createUserMessage),
      'chat-notepad: desktop window events',
    )
  }
}
