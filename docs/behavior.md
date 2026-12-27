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

## Troubleshooting and reversal

Check `codex --help` for `--no-daemon`. The macOS picker and Windows shared launches require this option. The local bridge also depends on the installed CLI's app-server and remote interface. Updates to these interfaces can affect compatibility. If plugins or the terminal behave unexpectedly, test `codex profiles plain`. This skips the bridge for that launch. Existing links remain active.

If setup was interrupted, keep the backups and previous profile folders. Close Codex, inspect `codex profiles status`, then run `codex profiles unshare` and review the prompt. This restores the original folder layout. Imported conversations and new shared work stay in the main profile. There is no automatic split of new data between accounts. If a link has changed unexpectedly, stop and inspect it before moving or deleting any files.

The macOS loader lives in `${ZDOTDIR:-$HOME}/.zshrc`. On Windows the installer uses `$PROFILE.CurrentUserCurrentHost`. Removing the loader keeps local histories, backups and account data. Follow the [removal instructions](../README.md#maintenance) after unlinking.

## Verification scope

The offline tests use simulated accounts and a substitute CLI. Development checks ran in Linux with zsh and PowerShell 7. Native macOS, Windows PowerShell 5.1, Windows filesystem junctions and live account sign-in have not been verified by those checks. Try a disposable environment before sharing important work.
