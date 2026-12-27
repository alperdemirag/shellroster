# Testing and contributions

Start with the [platform notes](docs/behavior.md) and the [privacy checklist](SECURITY.md). For a bug report, describe the smallest reproducible sequence using fictional accounts and generic paths. Report which shell and operating system were tested and whether sharing was enabled.

## Local checks

Run from the repository root with Python 3.11 or later. The test runner uses the Python standard library. It detects zsh and PowerShell on the command search path, runs available suites in temporary homes and prints a result for each shell.

```shell
python3 tests/smoke.py
```

On Windows, use `py -3.11 tests/smoke.py` if that is the installed Python launcher. A skipped shell has no test result. The substitute Codex CLI needs no live account. The suite checks the menu, account ordering, quota presentation, account state changes and history routing. It does not validate a live sign-in or a complete native filesystem migration.

## Manual checks for a change

1. Use a disposable OS account or VM. Check setup twice and verify that a single loader remains. Test an existing shell profile with unrelated settings.
2. Open two terminals in different directories, select different test accounts, then check the active account in each. Move the fourth account to the second position. Check cancellation and persistence in a new terminal.
3. With test data only, exercise backup, cancellation, sharing and restoration. Verify the backup and original folders. Never open the same conversation for writing twice.
4. Check the behavior with unavailable quota data, a narrow terminal and a local time zone different from UTC.
5. Run `codex profiles disable` twice. Check that `codex` and `codex resume --all` reach the original CLI in a new tab. Upgrade while disabled. Run `codex profiles enable` and check that the picker has kept its order and sharing state.
6. Try `codex profiles uninstall` with Enter alone and confirm that the loader and links remain. Repeat with **Y**. Verify the original CLI, unrelated startup settings, account data and backups. Check both separate and shared profiles.

Keep shell commands and relative links consistent across all six README files. Preserve the Windows script's UTF-8 byte order mark for Windows PowerShell 5.1. Use fictional data in tests and illustrations. Check the complete staged diff before publishing changes.

This repository currently has no license file.
