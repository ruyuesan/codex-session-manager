# CodexMenu

`codexmenu` 是一个 PowerShell 会话管理工具，用于补足 Codex Desktop 界面中的会话操作。

## 功能

- 浏览活动和已归档会话
- 按标题或会话 ID 搜索
- 归档会话
- 恢复已归档会话
- 永久删除会话，不创建本地备份

## 文件结构

```text
CodexMenu/
├── codexmenu-main.ps1       # 主程序
├── codexmenu.cmd            # 项目内启动器
├── install.ps1              # 注册全局 codexmenu 命令
├── README.md
└── tests/
    └── test-codexmenu.ps1   # 隔离环境集成测试
```

## 安装命令入口

在项目目录运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

安装脚本会在已经在当前用户 `PATH` 中的 WindowsApps 目录创建
`codexmenu.cmd` 桥接文件。桥接文件只负责调用本目录中的启动器，实际程序
和源码始终保存在本目录。

## 使用

```powershell
codexmenu
codexmenu list
codexmenu archived
codexmenu archive
codexmenu restore
codexmenu delete
codexmenu help
```

永久删除调用 Codex CLI 的 `codex delete --force`，需要输入 `DELETE` 确认。
工具不会复制或保留已删除会话。

## 数据位置

Codex 会话数据仍由 Codex 管理：

```text
%USERPROFILE%\.codex
```

`codexmenu.log` 位于该目录中，只记录操作时间、会话 ID、标题和结果。

## 测试

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\test-codexmenu.ps1
```

测试使用临时目录和模拟 Codex CLI，不会修改真实会话。
