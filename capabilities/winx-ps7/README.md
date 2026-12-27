# WinX-PS7 RC5

[下载 WinX-PS7-RC5.zip](https://github.com/youling/ai-use/releases/download/winx-ps7-rc5/WinX-PS7-RC5.zip) · [发布记录](https://github.com/youling/ai-use/releases/tag/winx-ps7-rc5)

适合希望在 Windows 10 或 11 上通过 Win+X 打开 PowerShell 7 的用户。RC5 已通过隔离复审，[七项实机验收](../../agent-craft/BACKLOG.md#craft-004-winx-ps7)仍待完成。

## 使用

1. 下载上面的 ZIP 并解压。在解压目录打开 PowerShell，先运行 `.\WinX-PS7-RC5.cmd /test`。自检会模拟失败，以最后的结果和 `$LASTEXITCODE` 为准。退出码应为 0。
2. 关闭正在编辑终端配置的窗口。确认希望修改当前用户的默认终端配置后，双击 `WinX-PS7-RC5.cmd`。脚本联网检查 PowerShell 官方稳定版，按需安装或升级，可能弹出管理员授权提示。系统自带的 Windows PowerShell 5.1 会保留。
3. Windows 11 优先修改 Windows Terminal 的默认配置，也会影响直接打开 Terminal。缺少 Terminal 时会尝试用 WinGet 安装。旧菜单方案会询问是否修改启动脚本和菜单，可能影响其他从资源管理器打开的交互窗口。Windows 10 在 Restricted 或 AllSigned 策略下会提前退出。
4. 从 Win+X 分别打开普通和管理员窗口，在新窗口执行以下命令核对版本、程序路径和权限。请勿只在原窗口验证。

```powershell
$PSVersionTable.PSVersion
(Get-Process -Id $PID).Path
([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
```

## 撤销

在解压目录运行 `.\WinX-PS7-RC5.cmd /undo` 撤销配置。已安装的软件会保留。若文件被占用，请解除占用后重试。配置有新编辑时，先另存并核对差异。请保留 `%LOCALAPPDATA%\WinX-PowerShell7\restore.json`。

只有遇到菜单冲突且确认接受当前菜单时，才运行 `.\WinX-PS7-RC5.cmd /undo-keep-menu`。该选项仍会检查启动脚本的变动。
