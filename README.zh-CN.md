# ShellRoster for Codex CLI

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **简体中文** · [日本語](README.ja.md) · [Türkçe](README.tr.md)

**每个终端都可以单独选择已登录的 Codex 账号。** 运行 `codex`，用方向键选择配置文件，按 Enter 确认。处理另一个项目时，可以新开一个标签页，选择其他配置文件。原标签页中的会话会继续运行。

![ShellRoster 菜单示例，展示三个虚构账号的每周剩余额度和按当地时间显示的重置时间](assets/terminal.svg)

*图中使用示例数据。菜单界面为英文。ShellRoster 是为 [OpenAI Codex CLI](https://developers.openai.com/codex/cli/) 开发的独立项目。*

## 开始使用

在准备使用的 Shell 中安装 Codex CLI，运行 `codex --version` 和 `codex login status` 检查版本和登录状态。如果尚未登录，请在安装 ShellRoster 之前运行一次 `codex login`。下载仓库的 ZIP 压缩包并解压，然后在本 README 所在的目录中打开终端。

使用 macOS 菜单或启用 Windows 共享功能前，请确认 `codex --help` 中列出了 `--no-daemon`。

### macOS · zsh

检查 [ShellRoster.zsh](macos/ShellRoster.zsh) 的内容，然后在交互式 zsh 会话中运行以下命令。

```zsh
source ./macos/ShellRoster.zsh
codex
```

安装程序使用 macOS 自带的 Perl，将菜单保存到 `~/.codex-menu.zsh`，并在 zsh 启动文件中添加一行。通过 `/resume` 查看共享历史记录是实验性功能，需要 Python 3.9 或更高版本。

### Windows · PowerShell

请在 Windows 上原生安装 Codex CLI，并使用 Windows PowerShell 5.1 或 PowerShell 7。检查 [ShellRoster.ps1](windows/ShellRoster.ps1) 的内容。如果已确认文件安全，但 Windows 仍阻止其运行，请执行 `Unblock-File -LiteralPath .\windows\ShellRoster.ps1`，仅解除对此文件的限制。

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

安装程序会在当前用户对应的 PowerShell 宿主配置文件中注册菜单。Windows 上的备份、诊断和共享功能需要 Python 3.11 或更高版本。WSL 使用独立的环境。

## 菜单操作

| 按键 | 操作 |
| --- | --- |
| ↑ / ↓ · Enter | 选择配置文件或菜单项并确认 |
| E · Enter | 通过 Codex 的浏览器登录流程添加账号 |
| S · Enter | 当菜单中显示至少两个账号时，调整账号顺序 |
| R · Enter | 获取最新的剩余额度和按当地时间显示的重置时间 |
| G · Enter | 查看所有项目目录中的历史记录 |
| O · Enter | 打开共享历史记录菜单。Windows 需先启用共享 |
| Esc | 退出菜单或取消移动 |

**要把第 4 个账号移到第 2 位**，请选择 **Reorder**，将光标移到第 4 个账号，按 Enter。按两次 ↑，再按 Enter 保存。新的顺序是 1、4、2、3。主配置文件仍保存在 `~/.codex`。

菜单只显示 Codex 返回的额度周期。**Refresh** 只读取最新数据。使用 `/exit` 退出 Codex 会保留登录状态。使用 `/logout` 可能会影响使用同一配置文件的其他标签页。

## 共享历史记录（可选实验性功能）

默认情况下，各配置文件相互独立。只有在个人数据和工作数据都获准共享时，才应开启共享。共享范围包括这台电脑上的本地配置文件，也包括之后添加的配置文件。此功能不会在 Mac 和 Windows 电脑之间同步数据。

> [!WARNING]
> 换用其他账号继续对话时，之前的对话内容可能会发送到该账号。共享内容包括对话、归档记录、本地数据库、技能和插件缓存。编辑或删除共享文件可能会影响所有已关联的配置文件。每个配置文件仍单独保存登录信息和 MCP 连接设置。

添加第二个账号后，使用 `/exit` 关闭所有正在运行的 Codex 会话，返回 Shell。运行第一条命令后，请仔细查看共享范围。确认无误后输入 `Y` 并按 Enter。ShellRoster 会先备份本地对话文件和相关数据库，再关联配置文件。

```shell
codex profiles share
codex profiles status
```

运行 `codex`，然后在 Codex 中输入 `/resume`。如果找不到某段对话，请检查目录和归档筛选条件。在另一个终端中继续同一段对话前，请先关闭原会话。如果 Codex 内置的历史记录界面不可用，可以尝试 `codex profiles history`。如果插件或终端出现问题，可以使用 `codex profiles plain` 跳过本地桥接直接启动 Codex。

## 维护

| 命令 | 用途 |
| --- | --- |
| `codex profiles help` | 查看当前平台支持的命令 |
| `codex profiles status` | 检查配置文件和共享状态 |
| `codex profiles backup` | 创建并验证本地历史记录备份 |
| `codex profiles diagnose` · `codex profiles compare` | 在支持的平台上检查本地配置文件之间的差异 |
| `codex profiles unshare` | 恢复原有的配置目录。共享期间的历史记录保留在主配置文件中 |
| `codex profiles disable` | 跳过账号选择菜单，直接启动已安装的 Codex CLI |
| `codex profiles enable` | 重新启用选择菜单，无需重新安装 |
| `codex profiles uninstall` | 恢复各自独立的配置目录，并从当前 Shell 的启动文件中移除菜单 |

**从 5.4 升级。** 使用适合当前 Shell 的 5.5 版脚本，重新执行上面的安装步骤。打开新终端，运行 `codex profiles help`，确认能看到这三条新命令。

**暂时关闭菜单。** 在终端运行 `codex profiles disable`。之后，即使打开新标签页，`codex` 和 `codex resume` 也会直接使用当前 Shell 的默认 Codex 配置。已打开的会话和共享目录保持不变。运行 `codex profiles enable` 即可恢复菜单。

**卸载菜单。** 用 `/exit` 关闭所有 Codex 会话。如需备份最新的历史记录，请先运行 `codex profiles backup`。然后运行 `codex profiles uninstall`，输入 `Y` 并按回车键确认。直接按回车键可取消操作。已保存的账号、对话和备份都会保留。共享期间的对话仍保存在主配置目录中。请重新打开终端。如需再次使用 ShellRoster，请重新安装。

在 Windows 上，请在每个安装过菜单的 PowerShell 宿主程序中分别卸载。如果重新安装后菜单仍处于关闭状态，请运行 `codex profiles enable`。

更改设置前，请阅读[各平台注意事项](docs/behavior.md)。报告问题时，请遵循[隐私检查清单](SECURITY.md)。[测试与贡献指南](CONTRIBUTING.md) · 尚未添加许可证。
