/**
 * 读取插件包清单里对外展示的元数据。
 *
 * 版本号只在 `package.json` 维护；skill / 工具展示的版本从这里取，
 * 避免像 2.1.2 那样把版本写死在代码里，发版后界面仍显示旧版本。
 *
 * @module chat-notepad/package-meta
 */

import { readFileSync } from 'node:fs'

const manifest = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'))

/** 当前插件版本，与 `package.json` 的 `version` 一致。 */
export const packageVersion = manifest.version

/** 作者名；`author` 既可能是字符串，也可能是 `{ name }`。 */
export const packageAuthor = typeof manifest.author === 'string'
  ? manifest.author
  : manifest.author?.name ?? ''
