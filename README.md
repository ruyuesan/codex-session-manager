# Codex Session Manager

一个运行于 Windows 的 [Codex](https://openai.com/codex/) 会话管理工具，通过交互菜单或命令行快速浏览、归档、恢复和删除会话。

## 功能

- 浏览全部或仅归档的 Codex 会话
- 按标题或会话 ID 搜索会话
- 将活动会话归档
- 将归档会话恢复到活动列表
- 永久删除会话，并在执行前要求二次确认
- 在 `%CODEX_HOME%` 或用户 Codex 数据目录中记录操作日志
- 支持交互菜单和指定会话 ID 的命令行操作

> 删除操作不可恢复。本工具不会为删除操作创建备份。

## 环境要求

- Windows
- PowerShell
- 已安装 Codex，并且可以在当前环境中找到 `codex.exe` 或 `codex`
- 可读取 Codex 的 `session_index.jsonl`

程序按以下顺序查找可执行文件：

1. `CODEXMENU_CODEX_EXE` 环境变量
2. `PATH` 中的 `codex.exe` 或 `codex`
3. `%LOCALAPPDATA%\OpenAI\Codex\bin`

## 安装

克隆或下载本仓库，然后在仓库目录中运行：

```bat
codexmenu.cmd
```

也可以把 `codexmenu.cmd` 和 `codexmenu-main.ps1` 放入 `PATH` 中的同一个目录，使其可以从任意位置调用：

```bat
copy codexmenu.cmd C:\Tools\
copy codexmenu-main.ps1 C:\Tools\
setx PATH "%PATH%;C:\Tools"
```

重新打开终端后即可运行：

```bat
codexmenu
```

如果 `codex.exe` 不在 `PATH` 中，也可以单独指定：

```bat
set CODEXMENU_CODEX_EXE=C:\path\to\codex.exe
codexmenu
```

## 使用方法

直接运行不带参数的命令即可打开交互菜单：

```bat
codexmenu
```

菜单支持按编号选择会话，并支持以下操作：

- 浏览活动会话
- 浏览归档会话
- 归档活动会话
- 恢复归档会话
- 永久删除会话
- 打开旧版本留下的备份目录

在会话选择界面中：

- 输入编号选择会话
- 输入 `/关键词` 按标题或会话 ID 搜索
- 输入 `A` 显示全部会话
- 输入 `0` 返回上一层或取消选择

## 命令行

```bat
codexmenu [list|archived|archive|restore|delete|backups|help] [会话 ID]
```

| 命令 | 说明 |
| --- | --- |
| `codexmenu` | 打开交互菜单 |
| `codexmenu list` | 列出全部会话 |
| `codexmenu archived` | 列出归档会话 |
| `codexmenu archive` | 交互选择并归档活动会话 |
| `codexmenu archive <会话 ID>` | 直接归档指定活动会话 |
| `codexmenu restore` | 交互选择并恢复归档会话 |
| `codexmenu restore <会话 ID>` | 直接恢复指定归档会话 |
| `codexmenu delete` | 交互选择并永久删除会话 |
| `codexmenu delete <会话 ID>` | 直接永久删除指定会话 |
| `codexmenu backups` | 打开旧版本遗留的备份目录 |
| `codexmenu help` | 显示帮助 |

示例：

```bat
codexmenu list
codexmenu archived
codexmenu archive 123e4567-e89b-12d3-a456-426614174000
codexmenu restore 123e4567-e89b-12d3-a456-426614174000
codexmenu delete 123e4567-e89b-12d3-a456-426614174000
```

归档和恢复会调用 Codex CLI 对应的 `archive` 或 `unarchive` 命令；删除会调用带 `--force` 的 `delete` 命令。

## 数据目录

工具按以下候选位置查找 Codex 数据目录：

1. 环境变量 `CODEX_HOME`
2. `%USERPROFILE%\.codex`
3. `%HOME%\.codex`

只有包含 `session_index.jsonl` 的候选目录才会被接受。

相关文件和目录：

```text
<Codex 数据目录>\
├── session_index.jsonl       会话索引
├── archived_sessions\        归档会话文件
├── codexmenu.log             本工具的操作日志
└── codexmenu-backups\        旧版本遗留的备份目录
```

操作日志为 JSON Lines 格式，每次归档、恢复或删除操作都会记录操作时间、会话 ID、标题和成功状态。

## 安全说明

- 归档和恢复操作会进行确认
- 删除操作要求输入大写的 `DELETE`
- 删除操作不会创建备份，删除后无法通过此工具恢复
- 请确保会话 ID 正确，并优先使用归档功能代替删除

## 文件说明

- `codexmenu.cmd`：Windows 命令入口，负责设置 UTF-8 输出并调用 PowerShell 脚本
- `codexmenu-main.ps1`：会话索引读取、交互菜单、Codex CLI 调用和日志记录的主要实现
