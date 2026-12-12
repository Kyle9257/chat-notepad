import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import test from 'node:test'

import { packageAuthor, packageVersion } from '../lib/package-meta.js'

const root = fileURLToPath(new URL('..', import.meta.url))
const read = file => readFileSync(`${root}/${file}`, 'utf8')

/** 从 SKILL.md 的 frontmatter 里取 `metadata.version`。 */
function skillVersion() {
  const frontmatter = read('skills/chat-notepad/SKILL.md').split(/^---$/m)[1] ?? ''
  const match = frontmatter.match(/^\s+version:\s*"([^"]+)"/m)
  return match?.[1]
}

test('展示元数据取自 package.json，不再写死版本', () => {
  const manifest = JSON.parse(read('package.json'))
  assert.equal(packageVersion, manifest.version)
  assert.equal(packageAuthor, manifest.author?.name ?? manifest.author)
})

test('所有清单与 skill frontmatter 的版本一致', () => {
  const manifest = JSON.parse(read('package.json'))
  const pyproject = read('pyproject.toml').match(/^version\s*=\s*"([^"]+)"/m)?.[1]
  const marketplace = JSON.parse(read('.agents/plugins/marketplace.json'))
  const versions = {
    'package.json': manifest.version,
    'plugin.json': JSON.parse(read('plugin.json')).version,
    '.codex-plugin/plugin.json': JSON.parse(read('.codex-plugin/plugin.json')).version,
    'pyproject.toml': pyproject,
    '.agents/plugins/marketplace.json': marketplace.plugins?.[0]?.version,
    'skills/chat-notepad/SKILL.md': skillVersion(),
  }
  for (const [file, version] of Object.entries(versions)) {
    assert.equal(version, manifest.version, `${file} 的版本与 package.json 不一致`)
  }
})
