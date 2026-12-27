"""Offline smoke tests for ShellRoster. Run with python3 tests/smoke.py.

Only the Python standard library is used. Each available shell runs in a fresh
temporary home with a private command search path. The local Codex substitute
answers account and quota requests without an account or a network connection.
Interactive confirmation checks use a POSIX pseudo-terminal, including for
PowerShell. On Windows, the suite also checks refusal of redirected input.
"""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time


HERE = Path(__file__).resolve()
ROOT = HERE.parents[1]


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def fake_cli(args):
    """Supply deterministic account data and record launches in the test home."""
    home = Path(os.environ["SR_TEST_HOME"]).resolve(strict=True)
    profile = Path(os.environ.get("CODEX_HOME") or home / ".codex").resolve()
    check(home in profile.parents, "Profile is outside the temporary home")
    fixture = profile / "fixture"
    if args == ["--version"]:
        print("codex-cli test")
    elif args == ["--help"]:
        print("--no-daemon")
    elif args == ["login"]:
        if (home / "cancel-login").exists():
            return 1
        fixture.write_text("added", encoding="ascii")
    elif "app-server" in args:
        (home / "queried").touch()
        name = fixture.read_text(encoding="ascii") if fixture.exists() else "out"
        for line in sys.stdin:
            query = json.loads(line)
            method = query["method"]
            if method == "initialized":
                continue
            reply = {"id": query["id"]}
            if method == "initialize":
                reply["result"] = {"userAgent": "fixture"}
            elif method == "account/read":
                check(not query.get("params", {}).get("refreshToken"), "Unexpected refresh")
                account = {"type": "chatgpt", "email": name + "@example.com"}
                reply["result"] = {"account": None if name == "out" else account}
            elif method == "account/rateLimits/read":
                if name == "offline":
                    reply["error"] = {"code": -1, "message": "Fixture failure"}
                else:
                    window = {"usedPercent": 25, "windowDurationMins": 10080,
                              "resetsAt": 1735689600}
                    reply["result"] = {"rateLimits": {"limitId": "codex",
                                                      "secondary": window}}
            else:
                raise RuntimeError("Unexpected method: " + method)
            print(json.dumps(reply), flush=True)
    else:
        with (home / "launches").open("a", encoding="utf-8") as log:
            log.write(json.dumps([fixture.read_text(encoding="ascii"), args]) + "\n")
    return 0


def sandbox(home):
    """Pass only necessary platform variables. Never inherit a CLI search path."""
    binary = home / "bin"
    binary.mkdir()
    env = {k: os.environ[k] for k in ("SystemRoot", "WINDIR", "ComSpec", "PATHEXT",
                                      "PROCESSOR_ARCHITECTURE") if k in os.environ}
    for key in ("HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "ZDOTDIR", "TMPDIR",
                "TEMP", "TMP", "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME"):
        env[key] = str(home)
    env.update(PATH=str(binary), SR_TEST_HOME=str(home), SR_PY=sys.executable,
               SR_TEST=str(HERE), LANG="en_US.UTF-8", TZ="UTC", TERM="xterm-256color",
               POWERSHELL_TELEMETRY_OPTOUT="1", POWERSHELL_UPDATECHECK="Off",
               DOTNET_CLI_TELEMETRY_OPTOUT="1")
    if os.name == "nt":
        env.update(HOMEDRIVE=home.drive, HOMEPATH=str(home)[len(home.drive):])
        app = binary / "codex.cmd"
        app.write_text('@echo off\n"%SR_PY%" -I "%SR_TEST%" --fixture %*\n', encoding="ascii")
    else:
        # Make only the utilities used by the installer visible to child shells.
        for tool in ("basename", "cat", "chmod", "cmp", "cp", "date", "dirname", "grep",
                     "id", "mkdir", "mktemp", "mv", "perl", "readlink", "rm", "rmdir", "sed", "sh", "stty",
                     "touch", "uname", "which", "zsh"):
            exe = shutil.which(tool)
            if exe:
                (binary / tool).symlink_to(Path(exe).resolve())
        (binary / "python3").symlink_to(sys.executable)
        app = binary / "codex.exe"
        app.write_text(f'#!{shutil.which("sh")}\nexec "$SR_PY" -I "$SR_TEST" --fixture "$@"\n',
                       encoding="utf-8")
        app.chmod(0o700)
        (binary / "codex").symlink_to(app.name)
    env["SR_APP"] = str(app)
    for directory, label in ((".codex", "first"), (".codex-2", "second")):
        d = home / directory
        d.mkdir()
        (d / "fixture").write_text(label, encoding="ascii")
    return env


PS_SETUP = r"""
$ErrorActionPreference = 'Stop'
Set-Variable -Name HOME -Value $env:SR_TEST_HOME -Scope Global -Force
if ($HOME -ne $env:SR_TEST_HOME) { throw 'Unexpected home directory' }
$profileFile = Join-Path $HOME 'test-profile.ps1'
$PROFILE = [pscustomobject]@{ CurrentUserCurrentHost = $profileFile }
# POSIX systems resolve "codex" without an executable extension. Supply the
# same application path that Windows command discovery would have returned.
function global:Get-Command {
    param($Name, $CommandType, [switch]$All, $ErrorAction)
    if ($Name -eq 'codex' -and $CommandType -eq 'Application') {
        return [pscustomobject]@{ Path = $env:SR_APP }
    }
    Microsoft.PowerShell.Core\Get-Command @PSBoundParameters
}
function Require($ok, $message) { if (-not $ok) { throw $message } }
$file = $env:SR_FILE
"""

POWERSHELL = PS_SETUP + r"""
$original = '# Existing profile' + [Environment]::NewLine
[IO.File]::WriteAllText($profileFile, $original, [Text.Encoding]::Unicode)
& $file
$once = [IO.File]::ReadAllText($profileFile)
& $file
Require ($once -ne $original -and $once -ceq [IO.File]::ReadAllText($profileFile)) 'Repeated installation'
. $profileFile
Require ((codex --version) -eq 'codex-cli test') 'CLI passthrough'
Require ((codex profiles status 6>&1 | Out-String) -match 'ShellRoster') 'Status command'
Require ((codex profiles help 6>&1 | Out-String) -match 'profiles status') 'Help command'
. $file -Mode Check
$folders = @(Get-CodexFolders)
$accounts = @(Get-CodexAccounts $folders)
Require ($accounts.Count -eq 2 -and $accounts[1].Label -eq 'second@example.com') 'Account detection'
$limits = $accounts[0].Limits
Require ($limits.Count -eq 1 -and $limits[0].Period -eq 'Weekly' -and
         $limits[0].Left -eq '75%' -and $limits[0].Reset -match '00:00') 'Weekly quota'
foreach ($key in 'G','O') {
    $state = New-CodexSelection $accounts $accounts[1].Id
    Update-CodexSelection $state $accounts $key
    Update-CodexSelection $state $accounts Enter
    Require ($state.History -eq $key -and $state.Focus -eq 1) 'History target'
}
$cancel = Join-Path $HOME 'cancel-login'
[IO.File]::WriteAllText($cancel, '')
Add-CodexAccount $false
Require (@(Get-CodexFolders).Count -eq 2) 'Canceled login registered a profile'
[IO.File]::Delete($cancel)
Add-CodexAccount $false
$all = @(Get-CodexFolders)
$accounts = @(Get-CodexAccounts $all)
Require ($accounts.Count -eq 3) 'New profile missing'
$state = New-CodexSelection $accounts ''
foreach ($key in 'S','Enter','End','Enter','UpArrow','Escape') {
    Update-CodexSelection $state $accounts $key
}
Require (-not $state.Move -and $null -eq $state.Preview) 'Canceled preview still active'
Require ($accounts[1].Label -eq 'second@example.com') 'Canceled move changed the list'
$state = New-CodexSelection $accounts ''
foreach ($key in 'S','Enter','End','Enter','UpArrow','Enter') {
    Update-CodexSelection $state $accounts $key
}
Require (Save-CodexOrder $all $accounts $state.Preview) 'Order not saved'
$ordered = @(Get-CodexFolders)
Require ($ordered[1].Id -eq $all[2].Id -and $ordered[2].Id -eq $all[1].Id) 'Order not preserved'
Require (-not (Save-CodexOrder $all $accounts $state.Preview)) 'Stale order accepted'
[IO.File]::WriteAllText((Join-Path $all[0].Folder 'fixture'), 'out')
[IO.File]::WriteAllText((Join-Path $all[1].Folder 'fixture'), 'offline')
$visible = @(Get-CodexAccounts $ordered)
Require ($visible.Count -eq 2 -and $visible[1].Label -eq 'offline@example.com') 'Signed-out and offline states'
Invoke-CodexChosen -Folder $ordered[1].Folder -LaunchArgs @('resume','--all')
Require (-not $env:CODEX_HOME) 'Profile environment was not restored'
& $file -Mode Remove
Require ([IO.File]::ReadAllText($profileFile) -ceq $original) 'Original profile not restored'
Require ([IO.File]::Exists((Join-Path $ordered[1].Folder 'fixture'))) 'Profile removed on uninstall'
"""


def powershell(shell, home, env):
    env["SR_FILE"] = str(ROOT / "windows" / "ShellRoster.ps1")
    runner = home / "check.ps1"
    runner.write_text(POWERSHELL, encoding="utf-8-sig")
    subprocess.run([shell, "-NoLogo", "-NoProfile", "-NonInteractive", "-File", str(runner)],
                   cwd=home, env=env, check=True, timeout=60, stdout=subprocess.DEVNULL)
    account, args = json.loads((home / "launches").read_text(encoding="utf-8"))
    check(account == "added" and args[-2:] == ["resume", "--all"], "Incorrect resume target")


@contextmanager
def terminal(argv, home, env):
    """Provide a disposable controlling terminal for interactive commands."""
    import fcntl
    import pty
    import select
    import signal
    import struct
    import termios

    child, fd = pty.fork()
    if child == 0:
        try:
            os.chdir(home)
            os.execve(argv[0], argv, env)
        finally:
            os._exit(1)

    def frame(key=b"", marker=b"\x1b[J"):
        if key:
            os.write(fd, key)
        data = bytearray()
        deadline = time.monotonic() + 15
        markers = marker if isinstance(marker, tuple) else (marker,)
        while not any(part in data for part in markers):
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
                break
            try:
                chunk = os.read(fd, 8192)
            except OSError:
                break
            if not chunk:
                break
            data.extend(chunk)
            # PowerShell can query the cursor position when reading a line.
            while b"\x1b[6n" in data:
                data = data.replace(b"\x1b[6n", b"", 1)
                os.write(fd, b"\x1b[20;1R")
        check(any(part in data for part in markers),
              f"Missing terminal frame after {key!r}: {bytes(data[-500:])!r}")
        return data.decode("utf-8", errors="replace")

    try:
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 110, 0, 0))
        yield frame
    finally:
        os.close(fd)
        if not os.waitpid(child, os.WNOHANG)[0]:
            try:
                os.kill(child, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(child, 0)


ZSH_SETUP = r"""
    PATH="$SR_BIN"
    [[ "$HOME" == "$SR_TEST_HOME" && "$(whence -p codex)" == "$SR_BIN/codex" ]] || exit 1
"""


def zsh(shell, home, env):
    """Drive the actual zsh picker in a terminal."""
    env["SR_FILE"] = str(ROOT / "macos" / "ShellRoster.zsh")
    env["SR_BIN"] = env["PATH"]
    rc = home / ".zshrc"
    rc.write_text("# Existing profile\n", encoding="utf-8")
    script = ZSH_SETUP + r"""
        source "$SR_FILE" && source "$SR_FILE" || exit 1
        codex profiles help || exit 1
        codex || exit 1
        codex || exit 1
        [[ -z "$CODEX_HOME" ]] || exit 1
        print -r -- 'test finished'
    """
    with terminal([shell, "-dfi", "-c", script], home, env) as frame:
        enter, escape, up, down = b"\r", b"\x1b", b"\x1b[A", b"\x1b[B"
        first = frame()
        check("first@example.com" in first and "second@example.com" in first, "Initial accounts")
        check("75%" in first and "Weekly" in first and "00:00" in first, "Weekly quota and local time")
        check(rc.read_text(encoding="utf-8").startswith("# Existing profile\n"), "Lost profile")
        check(rc.read_text(encoding="utf-8").count("source ") == 1, "Duplicate loader")
        cancellation = home / "cancel-login"
        cancellation.touch()
        frame(b"e")
        check("added@example.com" not in frame(enter), "Canceled login registered")
        cancellation.unlink()
        frame(b"e")
        check("added@example.com" in frame(enter), "New account missing")
        for key in (b"s", enter, down, down, enter, up):
            frame(key)
        canceled = frame(escape)
        check(canceled.index("second@example.com") < canceled.index("added@example.com"),
              "Canceled move changed the list")
        for key in (b"s", enter, down, down, enter, up):
            frame(key)
        moved = frame(enter)
        order = [moved.index(name + "@example.com") for name in ("first", "added", "second")]
        check(order == sorted(order), "Unexpected new order")
        (home / ".codex" / "fixture").write_text("out", encoding="ascii")
        (home / ".codex-2" / "fixture").write_text("offline", encoding="ascii")
        frame(b"r")
        updated = frame(enter)
        check("first@example.com" not in updated and "offline@example.com" in updated,
              "Unexpected signed-out or offline state")
        reloaded = frame(escape)
        check(reloaded.index("added@example.com") < reloaded.index("offline@example.com"),
              "Order was not saved")
        frame(b"g")
        frame(enter, b"test finished")
        account, args = json.loads((home / "launches").read_text(encoding="utf-8"))
        check(account == "added" and "resume" in args and "--all" in args, "Incorrect resume target")


def lifecycle(shell, home, env, ps):
    """Check pause, restart, recovery and removal in disposable shell sessions."""
    env["SR_FILE"] = str(ROOT / ("windows/ShellRoster.ps1" if ps else "macos/ShellRoster.zsh"))
    env["SR_BIN"] = env["PATH"]
    profile = home / ("test-profile.ps1" if ps else ".zshrc")
    other = home / "other-profile.ps1"
    primary, secondary = home / ".codex", home / ".codex-2"
    profile.write_text("# Before installation\n", encoding="ascii")
    for d in (primary, secondary):
        (d / "skills").mkdir()
        (d / "skills" / "original").write_text(d.name, encoding="ascii")
        (d / "history.jsonl").write_text("{}\n", encoding="ascii")
    interactive = os.name == "posix"

    def run(commands, *, install=False, reply=None, redirected=False, menu=False):
        # Start a new shell for each step to catch in-memory-only state changes.
        if ps:
            runner = home / "lifecycle.ps1"
            bootstrap = "& $file" if install else ". $profileFile"
            body = PS_SETUP + bootstrap + "\n" + commands + "\nWrite-Host 'test finished'"
            runner.write_text(body, encoding="utf-8-sig")
            argv = [shell, "-NoLogo", "-NoProfile", "-File", str(runner)]
        else:
            bootstrap = 'source "$SR_FILE"' if install else 'source "$HOME/.zshrc"'
            body = ZSH_SETUP + bootstrap + " || exit 1\n" + commands + "\nprint 'test finished'"
            argv = [shell, "-dfi", "-c", body]
        if not interactive or redirected:
            result = subprocess.run(argv, cwd=home, env=env, capture_output=True,
                                    input=b"Y\n" if redirected else b"", timeout=30)
            if not redirected:
                result.check_returncode()
            return result.stdout.decode("utf-8", errors="replace")
        with terminal(argv, home, env) as frame:
            if menu:
                output = frame(marker=b"Esc")
                check("first@example.com" in output, "Re-enabled picker missing")
                return output + frame(b"\x1b", b"test finished")
            if reply is None:
                return frame(marker=b"test finished")
            marker = b"[Enter] Cancel" if ps else b"Enter to cancel"
            output = frame(marker=(marker, b"test finished"))
            if "test finished" in output:
                check("restore blocked" in output, "Confirmation was skipped")
                return output
            output += frame(reply + b"\r", b"test finished")
            check(output.count(marker.decode()) == 1, "Expected one confirmation")
            return output

    run("codex profiles disable", install=True)
    with profile.open("a", encoding="ascii") as f:
        f.write("# After installation\n")
    installed = profile.read_bytes()
    if ps:
        other.write_bytes(installed)
    result = run("codex profiles status\ncodex\ncodex resume --all")
    check(re.search(r"(?:menu|picker)\s+disabled", result, re.I), "Missing paused status")
    launches = home / "launches"
    calls = [json.loads(line) for line in launches.read_text(encoding="utf-8").splitlines()]
    check(calls == [["first", []], ["first", ["resume", "--all"]]], "Native arguments changed")
    check(not (home / "queried").exists(), "Disabled picker queried the account")
    run("codex profiles enable")
    check(re.search(r"(?:menu|picker)\s+enabled", run("codex profiles status"), re.I),
          "Re-enabled state did not persist")
    run("codex profiles uninstall", redirected=True)
    check(profile.read_bytes() == installed, "Redirected confirmation removed the loader")
    if not interactive:
        print("SKIP interactive confirmations (no POSIX pseudo-terminal)")
        return
    run("codex profiles uninstall", reply=b"")
    check(profile.read_bytes() == installed, "Blank confirmation removed the loader")
    run("codex", menu=True)

    # Keep the test self-contained. The optional Windows helper needs Python 3.11+.
    shared = not ps or sys.version_info >= (3, 11)
    if shared:
        run("codex profiles share", reply=b"Y")
        check((primary / "skills").samefile(secondary / "skills"), "Sharing not established")
        run("codex profiles disable")
        check(re.search(r"(?:menu|picker)\s+disabled", run("codex profiles status"), re.I),
              "Missing paused status while sharing")
        run("codex profiles uninstall", reply=b"")
        check(profile.read_bytes() == installed, "Canceled shared uninstall removed the loader")
        check((primary / "skills").samefile(secondary / "skills"), "Cancel changed sharing")
        # An active writer must prevent both detaching and removal of the loader.
        import fcntl
        with (primary / "thread-writer-locks" / "abc.lock").open("wb") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            attempt = ("try { codex profiles uninstall } catch { Write-Host 'restore blocked' }"
                       if ps else "codex profiles uninstall || print 'restore blocked'")
            blocked = run(attempt, reply=b"Y")
            check("restore blocked" in blocked, "Open conversation did not prevent removal")
        check(profile.read_bytes() == installed, "Failed restore removed the loader")
        check((primary / "skills").samefile(secondary / "skills"), "Failed restore changed sharing")

    unloaded = (r"Require (-not (Test-Path Function:\codex)) 'Active wrapper was not removed'"
                if ps else "(( ! ${+functions[codex]} && ! ${+functions[codex2]} )) || exit 1")
    run("codex profiles uninstall\n" + unloaded, reply=b"Y")
    remaining = [s for s in profile.read_text(encoding="ascii").splitlines() if s.strip()]
    check(remaining == ["# Before installation", "# After installation"], "Startup lines changed")
    if ps:
        check(other.read_bytes() == installed, "Another shell profile changed")
        result = run("$PROFILE.CurrentUserCurrentHost = Join-Path $HOME 'other-profile.ps1'\n"
                     ". $PROFILE.CurrentUserCurrentHost\ncodex profiles status")
        check("ShellRoster" in result, "Other PowerShell host lost its menu")
    for d, name in ((primary, "first"), (secondary, "second")):
        check((d / "fixture").read_text(encoding="ascii") == name, "Account changed")
        check((d / "history.jsonl").read_text(encoding="ascii") == "{}\n", "History changed")
        check((d / "skills" / "original").read_text(encoding="ascii") == d.name,
              "Original skills not restored")


def main():
    ps = shutil.which("pwsh")
    if not ps and os.name == "nt":
        ps = shutil.which("powershell.exe")
    cases = [
        ("PowerShell", ps, powershell),
        ("zsh", shutil.which("zsh") if os.name == "posix" else None, zsh),
    ]
    passed = 0
    for label, exe, test in cases:
        if not exe:
            print(f"SKIP {label} (shell unavailable)")
            continue
        with tempfile.TemporaryDirectory(prefix="shellroster smoke ") as folder:
            home = Path(folder).resolve()
            test(str(Path(exe).resolve()), home, sandbox(home))
        with tempfile.TemporaryDirectory(prefix="shellroster lifecycle ") as folder:
            home = Path(folder).resolve()
            lifecycle(str(Path(exe).resolve()), home, sandbox(home), test is powershell)
        passed += 1
        print(f"PASS {label}")
    if not passed:
        raise SystemExit("Install PowerShell or zsh to run the smoke tests.")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--fixture"]:
        raise SystemExit(fake_cli(sys.argv[2:]))
    main()
