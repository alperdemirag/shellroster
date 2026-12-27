# ShellRoster for Codex CLI

**English** · [Français](README.fr.md) · [Español](README.es.md) · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · [Türkçe](README.tr.md)

**Choose a saved Codex account for each terminal.** Run `codex`, pick a profile with the arrow keys, and press Enter. Open a second tab for another project and choose a different profile. The first tab keeps its session.

![ShellRoster menu showing three fictional accounts, remaining weekly quota and local reset times](assets/terminal.svg)

*Illustration with sample data. The menu is in English. ShellRoster is an independent project for [OpenAI Codex CLI](https://developers.openai.com/codex/cli/).*

## Get started

Install Codex CLI in the shell you plan to use. Check `codex --version` and `codex login status`. If necessary, run `codex login` once before installing ShellRoster. Download the repository ZIP, extract it, and open a terminal in the folder containing this README.

Check `codex --help` for `--no-daemon` before using the macOS picker or sharing on Windows.

### macOS · zsh

Review [ShellRoster.zsh](macos/ShellRoster.zsh), then source it in an interactive zsh session.

```zsh
source ./macos/ShellRoster.zsh
codex
```

The installer uses the system Perl, places the menu in `~/.codex-menu.zsh`, and adds one line to your zsh startup file. The experimental shared `/resume` view uses Python 3.9+.

### Windows · PowerShell

Use Windows PowerShell 5.1 or PowerShell 7 with a native Windows installation of Codex CLI. Review [ShellRoster.ps1](windows/ShellRoster.ps1). If Windows marks the verified download as blocked, run `Unblock-File -LiteralPath .\windows\ShellRoster.ps1` for this file only.

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

The installer registers the menu in the current user's profile for this PowerShell host. Backups, diagnostics and sharing need Python 3.11+ on Windows. WSL has its own environment.

## Use the picker

| Key | Action |
| --- | --- |
| ↑ / ↓ · Enter | Select a profile or action and open it |
| E · Enter | Add an account using the Codex browser sign-in |
| S · Enter | Reorder accounts when two or more are visible |
| R · Enter | Read the latest quota and local reset times |
| G · Enter | Browse history across project folders |
| O · Enter | Open the shared history picker. Windows requires sharing first |
| Esc | Exit the picker or cancel a move |

**Move profile 4 to position 2.** Choose **Reorder**, highlight profile 4, press Enter, move up twice and press Enter again. The new order is 1, 4, 2, 3. The original main profile stays in `~/.codex`.

Only quota windows reported by Codex appear. Refresh reads the current values. Closing Codex with `/exit` preserves the login. Using `/logout` can affect other tabs on the same profile.

## Optional shared history · experimental

Profiles start separate. Keep them separate for personal and work data unless you have permission to share both. Sharing applies to local profiles on this computer, including profiles added later. It does not sync a Mac with a Windows PC.

> [!WARNING]
> Continuing a conversation under another account may send its previous content to that account. Shared files include conversations, archives, local databases, skills and the plugin cache. Editing or deleting shared files can affect every linked profile. Logins and MCP connection settings stay separate.

Add a second account, exit all active Codex sessions with `/exit`, and return to your shell. Review the scope and confirm with `Y` and Enter. The tool backs up local conversation files and selected databases before linking profiles.

```shell
codex profiles share
codex profiles status
```

Run `codex` and use `/resume` inside Codex. Check the folder and archive filters if a conversation is missing. Close the original session before resuming the same conversation elsewhere. When the native view is unavailable, try `codex profiles history`. For plugin or terminal issues, use `codex profiles plain` to skip the local bridge.

## Maintenance

| Command | Purpose |
| --- | --- |
| `codex profiles help` | Show commands for your platform |
| `codex profiles status` | Check profile and sharing state |
| `codex profiles backup` | Create and check a local history backup |
| `codex profiles diagnose` · `codex profiles compare` | Inspect local profile differences where supported |
| `codex profiles unshare` | Restore the previous profile folders. Shared-period history stays in the main profile |
| `codex profiles disable` | Skip the picker and launch the installed Codex CLI directly |
| `codex profiles enable` | Bring the picker back without reinstalling |
| `codex profiles uninstall` | Restore separate profile folders and remove the menu from this shell’s startup file |

**Upgrading from 5.4?** Repeat the installation above with the 5.5 script for your shell. Open a new terminal and check that `codex profiles help` lists all three new commands.

**Pause the menu.** Run `codex profiles disable` in your terminal. Future `codex` and `codex resume` commands use the shell’s default Codex environment, even in new tabs. Existing sessions and shared folders stay as they are. Run `codex profiles enable` to bring the picker back.

**Remove the menu.** Close Codex sessions with `/exit`. For a fresh history backup, run `codex profiles backup`. Run `codex profiles uninstall` and confirm with `Y` and Enter. Enter alone cancels. The command keeps saved accounts, conversations and backups. Shared conversations stay in the main profile. Reopen your terminals. To use ShellRoster again, repeat the installation.

On Windows, repeat removal in each PowerShell host where you installed it. If the picker stays disabled after reinstalling, run `codex profiles enable`.

Read the [platform notes](docs/behavior.md) before changing settings. For issue reports, follow the [privacy checklist](SECURITY.md). [Testing and contributions](CONTRIBUTING.md) · No license has been added.
