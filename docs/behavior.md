# What a profile controls

[Back to ShellRoster](../README.md) · [Privacy checklist](../SECURITY.md) · [Test guide](../CONTRIBUTING.md)

## Choosing an account

In an interactive shell, `codex` opens the picker. The selected profile supplies `CODEX_HOME` for the child process. Another terminal can choose a different home, even for a different project. Use separate working trees when two sessions might edit the same files. The picker does not isolate access to files owned by your operating system account.

The main profile is normally `~/.codex`. Moving a row changes its display order only. ShellRoster keeps existing profile directories, including the legacy `~/.codex-2` when present. It stores local menu data under `~/.codex-hesaplar` for compatibility with earlier installations. The Windows menu uses the `powershell` subdirectory.

Use **Add account** to sign in through Codex. Check the account shown by the sign-in page, especially if a browser is already signed in. Use `/exit` to end a session and keep the login. After `/logout`, refresh the list. Other terminals using the same credentials may need to sign in again. A sign-out does not delete local history.

The picker handles interactive launches and `codex resume`. Most other invocations, including `codex login status`, go directly to the installed CLI with the shell's current environment. A previous menu choice does not select an account for later scripted commands. Check for existing environment overrides if the wrong identity appears. Never paste their values into an issue.

## Quota and local time

The menu asks the installed Codex app server for account and rate-limit information. Codex may contact its service. The menu can show a weekly window alone, multiple windows or an unavailable status. Reset times come from the reported timestamps and the machine's local time zone. Refresh requests another reading. It cannot change an allowance, a reset time, a subscription or an organization's policy.

## Sharing on one computer

Start with separate profiles. Enable sharing only when all profiles, including future additions, are allowed to access the same files, instructions and history. Keep separate profiles for unrelated clients or employers.

1. Close all active Codex sessions with `/exit`.
2. Run `codex profiles backup`. Keep the printed directory private and check the verification result. Make a separate backup of any custom storage or configuration.
3. Run `codex profiles share` and read the proposed changes. Press Enter without typing anything to cancel. Confirm with **Y** and Enter to create a fresh backup and proceed.
4. Run `codex profiles status` and inspect the active links before starting Codex again.

| Resource | Behavior while sharing |
| --- | --- |
| Sessions and archives | Eligible records from other profiles are copied into the main history. Profile folders then point to common storage. |
| SQLite and writer locks | Shared launches use the main database location and common thread locks. Individual database files are not merged row by row. |
| Skills, plugin cache and instructions | Linked files can change behavior across profiles. Review their sources first. Only eligible instruction files and rules participate. |
| Credentials and MCP | Sign-ins and connection settings remain per profile. Service access and plugin availability can vary by account. |

> [!WARNING]
> A resumed conversation can send earlier messages, code and tool output to the selected account. Backups can contain sensitive information. A shared file change may affect every linked profile, even if you later undo sharing.

### Platform differences

| | macOS | Windows |
| --- | --- | --- |
| Local integration | zsh, system Perl and standard modules. SQLite backup needs `sqlite3` or Python with SQLite. | Windows PowerShell 5.1 or PowerShell 7 with native Codex. Advanced features require Python 3.11+ and sharing requires local link support. |
| Native shared history | Python 3.9+ and a local Unix socket. | A local WebSocket on the loopback interface with a temporary authentication token. |
| Model and plugin choices | Selected main profile preferences apply at launch. | Selected main profile preferences apply at launch. |
| Permissions and project trust | Shared launches may apply the main profile's approval, sandbox and project trust choices. Review them **before** enabling sharing. | Separate by default. After sharing, `codex profiles sync-settings` lets you review and approve these choices. Repeat to revoke. Changed choices require a new review. |

With sharing **off** on macOS, `codex profiles compare` previews differences. After confirmation, `codex profiles sync-settings` can copy selected preferences, link skills and ask Codex to install missing plugins from approved sources. Review sources, rules and permission changes first. This operation is independent of history sharing. With sharing **on**, the macOS compare, diagnose and sync commands display link status.

## Finding a conversation

- Open the original project directory and run `codex`. After choosing the account, use `/resume` in Codex. Check project and archive filters.
- For all project folders, use **G** and Enter or `codex resume --all`. For a known local thread, use `codex resume THREAD_ID`. Keep real IDs private.
- Try **O** and Enter or `codex profiles history` for the alternative list. Windows requires sharing first. On macOS, a one-time cross-profile resume can also be available without permanent sharing. Review its prompt carefully.
- Close the previous writer before continuing the same conversation in another terminal. A missing listing can reflect a filter, an unreadable record or a CLI version difference. Preserve the original files.

## Pause the menu or return to the original CLI

Run these commands at a **shell prompt**, after leaving the Codex interface. Install the 5.5 script in the shell you use, reopen older tabs and run `codex profiles help` to check your version.

| Goal | Command | Result |
| --- | --- | --- |
| Start the CLI directly | `codex profiles disable` | Skips automatic selection for `codex` and `codex resume`. Other profile commands still work. |
| Show the picker again | `codex profiles enable` | Restores the saved list and order on the next launch. |
| Keep the picker and separate the data | `codex profiles unshare` | Restores the original folders after confirmation. |
| Return to the installed CLI | `codex profiles uninstall` | Ends sharing if needed and removes the startup entry after confirmation. Reinstall to register the menu again. |

The picker setting persists across new tabs and updates on the same platform. It has no effect on a running session. While disabled, the native CLI inherits your shell’s environment, including any `CODEX_HOME` override. It may open a different account from the one you last selected. Verify the active account before continuing work. Run `codex profiles status` to check the picker and sharing separately.

### Uninstall safely

1. Close active Codex sessions with `/exit`. Keep your sign-ins. If you need a new history snapshot, run `codex profiles backup` and check the result.
2. In the terminal where you installed ShellRoster, run `codex profiles uninstall`. Read the prompt. Press Enter alone to cancel or type `Y` and press Enter to continue.
3. If profiles are linked, ShellRoster restores their original folders before removing its startup entry. Keep the original folders and backups if a check fails. Resolve the reported problem before retrying.
4. Reopen your terminals. Check `type -a codex` in zsh or `Get-Command codex` in PowerShell. The ShellRoster function should be gone. Use `codex --version` to check that your original CLI is still available.

The uninstaller preserves sign-ins, local accounts, order, conversations and backups. Imported and shared-period conversations stay in the main profile. It does not undo earlier settings copies or plugin installations, erase files from the main profile, or uninstall Codex itself.

- **macOS** uses the managed line in `${ZDOTDIR:-$HOME}/.zshrc`. ShellRoster backs up the startup file before removing its line. It archives the old helper beside `~/.codex-menu.zsh`. A fresh install after removal starts with the picker enabled.
- **Windows** uses `$PROFILE.CurrentUserCurrentHost`. If you installed the menu in multiple hosts, run uninstall in each one. They share a helper, picker preference and local profile data, so these stay on disk. A reinstall may require `codex profiles enable` if the picker was disabled. Restoring shared folders needs Python 3.11+. The older `-Mode Remove` option remains available after you turn off sharing.

## Troubleshooting and reversal

Check `codex --help` for `--no-daemon`. The macOS picker and Windows shared launches require this option. The local bridge also depends on the installed CLI's app-server and remote interface. Updates to these interfaces can affect compatibility. If plugins or the terminal behave unexpectedly, test `codex profiles plain`. This skips the bridge for that launch. Existing links remain active.

If setup was interrupted, keep the backups and previous profile folders. Close Codex, inspect `codex profiles status`, then run `codex profiles unshare` and review the prompt. This restores the original folder layout. Imported conversations and new shared work stay in the main profile. There is no automatic split of new data between accounts. If a link has changed unexpectedly, stop and inspect it before moving or deleting any files.

See [maintenance](../README.md#maintenance) for the upgrade and removal commands.

## Verification scope

The offline tests use simulated accounts and a substitute CLI. Development checks ran in Linux with zsh and PowerShell 7. Native macOS, Windows PowerShell 5.1, Windows filesystem junctions and live account sign-in have not been verified by those checks. Try a disposable environment before sharing important work.
