# 动作、命令行与数据格式

## 动作与命令行一一对应

DeepSeek Harness 里用 `chat_notepad` 工具；其他 host 用同一个便携包的命令行。两者落到同一份数据与同一个窗口。

| `chat_notepad` 动作 | 参数 | 命令行等价写法 |
|---|---|---|
| `open` | `title` | `chat-notepad.cmd open --title "<标题>"` |
| `plan` | `goal`、`tasks[]` | `goal "<目标>"` + `addmany`（多行文本一次传入） |
| `add` | `text` | `add "<文本>"` |
| `sub` | `target`、`text` | `sub <id\|序号> "<文本>"` |
| `level` | `target`、`level` | `level <id\|序号> <1-3>` |
| `start` | `target` | `do <id\|序号>` |
| `done` | `target` | `done <id\|序号>` |
| `todo` | `target` | `todo <id\|序号>` |
| `note` | `text` | `note "<文本>"`（`+` 开头为追加） |
| `list` | — | `list`（加 `--json` 输出结构化数据） |
| `close` | — | `close` |
| `windows` | — | `windows` |

命令行还支持 `closeall`、`tab quick|plan`、`clear`、`clear-done`、`rm`、`title` 以及 `qcmd-*` 快捷命令族；这些没有对应的 `chat_notepad` 动作，需要时直接调命令行。

## 序号与 id

- **6 位 id**（如 `3803a6`）：稳定的条目标识，跨轮次引用它。
- **一级序号**（1、2、3…）：只数顶层条目，会随顺序变化，适合刚写完清单时。
- `target` 两种都接受；含二级条目时优先用 id。

## `list` 输出

```
GOAL: 排查登录接口超时
[x] 1. 定位超时发生在哪一层  (id:fce6b3)
[>] 2. 修复连接池未释放  (id:3803a6)
    [ ] 1- 补：确认连接池上限  (id:a1b2c3)
[ ] 3. 回归测试  (id:78a87d)
PROGRESS: 1/5
SESSION: d9245d6c-...
TITLE: 修复登录超时
DATA: C:\Users\<user>\AppData\Local\ChatNotepad\data\sessions\d9245d6c.json
```

`[x]` 完成、`[>]` 进行中、`[ ]` 待办；二级条目缩进四个空格。`PROGRESS` 的分母包含二级条目。

## 数据文件

一个会话一个 JSON，DeepSeek Harness 侧位于 `%LOCALAPPDATA%\ChatNotepad\data\sessions\<短码>.json`，短码是 `sha256(会话 id)` 的前 8 位。Codex 侧位于工作区的 `.codex\chat-notepad\sessions\<短码>.json`。

```json
{
  "session": "d9245d6c-...",
  "title": "修复登录超时",
  "goal": "排查登录接口超时",
  "steps": [
    { "id": "fce6b3", "text": "定位超时发生在哪一层", "status": "done", "parent": "", "level": 1 },
    { "id": "3803a6", "text": "修复连接池未释放", "status": "doing", "parent": "", "level": 3 },
    { "id": "a1b2c3", "text": "补：确认连接池上限", "status": "todo", "parent": "3803a6", "level": 3 }
  ],
  "notes": ""
}
```

- `status` 只有 `todo` / `doing` / `done` 三种；读入时非法值按 `todo` 处理。
- `level` 1–3；旧数据中的 4 会归一到 3，越界输入会被拒绝。
- `parent` 为空表示顶层条目；指向不存在的顶层条目时会被当作顶层。
- 同目录下的 `.pid`、`.lock`、`.close`、`.tab` 是窗口协调文件，不要手写。
