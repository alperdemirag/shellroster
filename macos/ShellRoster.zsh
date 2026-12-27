#!/bin/zsh
# ShellRoster for Codex CLI · macOS · zsh
# Install in the current zsh session with source ./ShellRoster.zsh
# Run codex to choose a profile. Run codex profiles help for all commands.
# codex profiles disable and enable toggle the picker without touching profile data.
# codex profiles uninstall restores separate folders and removes this zsh startup hook.
#
# Existing profile directories and the zsh startup entry are retained on upgrade.
# Codex manages logins. ShellRoster never imports credentials into another profile.
# Sharing is optional. It links local sessions, archives, locks, skills and plugin cache.
# Only share data between accounts you are authorized to use for the same work.
# Continuing a thread may send earlier messages to the selected account.
# Close that thread with /exit in other terminals before resuming it.
# The shared /resume integration uses a private local socket and Python 3.9+.
# Treat local backups as sensitive. Never post them in a public issue.

(
  emulate -L zsh
  setopt ERR_EXIT PIPE_FAIL
  umask 077
  rc="${ZDOTDIR:-$HOME}/.zshrc"
  menu="$HOME/.codex-menu.zsh"
  load='source "$HOME/.codex-menu.zsh"'
  if ! whence -p codex >/dev/null; then
    print -u2 'Codex CLI was not found. Open a terminal where codex is on PATH.'
    exit 1
  fi
  if ! /usr/bin/perl -MJSON::PP -MIPC::Open2 -MIPC::Open3 -MPOSIX -MFile::Temp -MDigest::SHA -MFile::Compare -MEncode -e 1 2>/dev/null; then
    print -u2 'System Perl or a required standard module is missing.'
    exit 1
  fi
  if [[ -L "$menu" || ( -e "$menu" && ! -f "$menu" ) || ( -e "$rc" && ! -f "$rc" ) ]]; then
    print -u2 'Unexpected zsh startup file or menu file type. No changes were made.'
    exit 1
  fi
  tmp=$(command mktemp "$HOME/.codex-menu.XXXXXXXX") || exit 1
  trap '[[ -z "$tmp" ]] || command rm -f -- "$tmp"' EXIT
  command cat > "$tmp" <<'MENU'
# ShellRoster for Codex CLI 5.5. Managed loader target.
# Read account labels and rate limits from Codex, keeping the source directory for each row.

function _codex_hesap_satirlari {
  emulate -L zsh
  /usr/bin/perl - "$@" <<'PERL'
use strict;
use warnings;
use utf8;
use JSON::PP qw(encode_json decode_json);
use IPC::Open2;
use POSIX qw(strftime tzset WNOHANG);
use Scalar::Util qw(looks_like_number);
binmode STDOUT, ':encoding(UTF-8)';
tzset();
chdir "/" or die "cwd";
$| = 1;

sub clean {
    my ($s) = @_;
    $s = '' if !defined($s) || ref($s);
    $s =~ s/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]//g;
    return substr($s,0,200);
}
sub send_msg {
    my ($out,$msg) = @_;
    print {$out} encode_json($msg), "\n" or die "pipe";
}
sub request {
    my ($in,$out,$id,$method,$params) = @_;
    my $q = { id => $id, method => $method };
    $q->{params} = $params if defined $params;
    send_msg($out,$q);
    while (my $line = <$in>) {
        my $msg = eval { decode_json($line) };
        next if ref($msg) ne 'HASH' || !defined($msg->{id}) || exists($msg->{method});
        next unless "$msg->{id}" eq "$id";
        die "Codex" if $msg->{error} || ref($msg->{result}) ne 'HASH';
        return $msg->{result};
    }
    die "EOF";
}
sub window {
    my ($win,$fallback) = @_;
    my $mins = $win->{windowDurationMins};
    my $period = $fallback;
    if (defined($mins) && $mins =~ /^\d+$/ && $mins > 0) {
        $period = $mins == 10080 ? 'Weekly' : $mins == 1440 ? 'Daily' :
                  $mins % 1440 == 0 ? ($mins/1440).' days' :
                  $mins % 60 == 0 ? ($mins/60).' hr' : "$mins min";
    }
    my $used = $win->{usedPercent};
    my $left = '—';
    if (defined($used) && !ref($used) && looks_like_number($used) && $used >= 0) {
        my $n = $used >= 100 ? 0 : 100 - $used;
        $left = sprintf('%.1f',$n);
        $left =~ s/\.0$//;
        $left = $left.'%';
        $left = '<0.1%' if $n > 0 && $n < 0.1;

    }
    my $reset = $win->{resetsAt};
    my $time = defined($reset) && $reset =~ /^\d{1,11}$/ && $reset > 0 ?
        strftime('%d %b %H:%M',localtime($reset)) : '—';
    return [$period,$left,$time];
}
sub rows {
    my ($data) = @_;
    my %items;
    if (ref($data->{rateLimitsByLimitId}) eq 'HASH') {
        %items = %{$data->{rateLimitsByLimitId}};
    }
    my $single = $data->{rateLimits};
    if (ref($single) eq 'HASH') {
        my $key = $single->{limitId} || 'codex';
        $items{$key} ||= $single;
    }
    my @out;
    for my $k (sort { ($b eq 'codex') <=> ($a eq 'codex') || $a cmp $b } keys %items) {
        my $limits = $items{$k};
        next if ref($limits) ne 'HASH';
        my @windows;
        for my $side (qw(primary secondary)) {
            next unless ref($limits->{$side}) eq 'HASH';
            push @windows, window($limits->{$side}, $side eq 'primary' ? 'Primary' : 'Extra');
        }
        next unless @windows;
        if ($k ne 'codex') {
            my $label = clean($limits->{limitName}) || clean($k);
            $_->[0] = "$label · ".$_->[0] for @windows;
        }
        push @out, sort { ($b->[0] eq 'Weekly') <=> ($a->[0] eq 'Weekly') } @windows;
    }
    return \@out;
}
sub fetch {
    my ($folder) = @_;
    my $v = { name => 'Unknown account', note => 'Still selectable' };
    local $ENV{CODEX_HOME} = $folder;
    my $main="$ENV{HOME}/.codex";
    my $linked=-l "$folder/sessions" && (readlink("$folder/sessions")//'') eq "$main/sessions";
    local $ENV{CODEX_SQLITE_HOME}=$main if $linked;
    local $SIG{PIPE} = 'IGNORE';
    local $SIG{ALRM} = sub { die "timeout\n" };
    my ($in,$out,$pid);
    eval {
        alarm 8;
        $pid = open2($in,$out,'codex','app-server');
        request($in,$out,0,'initialize',{clientInfo=>{name=>'shellroster',title=>'ShellRoster',version=>'5.5'}});
        send_msg($out,{method=>'initialized'});
        my $info = request($in,$out,1,'account/read',{refreshToken=>JSON::PP::false});
        die "Incomplete response" unless exists $info->{account};
        my $acct = $info->{account};
        if (!defined $acct) {
            $v = {signed_out=>1};
        } elsif (($acct->{type} || '') eq 'apiKey') {
            $v = {name=>'API key',note=>'No ChatGPT quota'};
        } else {
            $v = {name=>clean($acct->{email}) || 'No email',note=>'Usage unavailable'};
            my $result = request($in,$out,2,'account/rateLimits/read',undef);
            $v->{rows} = rows($result);
            $v->{note} = 'No usage data' unless @{$v->{rows}};
        }
    };
    alarm 0;
    close $out if defined $out;
    close $in if defined $in;
    if ($pid) {
        for (1..10) {
            last if waitpid($pid,WNOHANG) != 0;
            select undef,undef,undef,0.02;
        }
        if (waitpid($pid,WNOHANG) == 0) {
            kill 'TERM',$pid;
            select undef,undef,undef,0.08;
            if (waitpid($pid,WNOHANG) == 0) {
                kill 'KILL',$pid;
                waitpid($pid,0);
            }
        }
    }
    return $v;
}
# Return only the labels and rate limits needed to display the picker.
my @profiles;
while (@ARGV) {
    my @jobs;
    for my $folder (splice @ARGV,0,4) {
        my $pid = open(my $fh, '-|');
        die "fork" unless defined $pid;
        if (!$pid) {
            open STDERR,'>','/dev/null' or exit 1;
            binmode STDOUT, ':raw';
            my $v = fetch($folder);
            print encode_json($v),"\n";
            exit 0;
        }
        push @jobs,$fh;
    }
    for my $fh (@jobs) {
        my $line = <$fh>;
        close $fh;
        my $v = eval {decode_json($line || '')};
        push @profiles,$v || {name=>'Unknown account',note=>'Still selectable'};
    }
}
# Hide signed-out profiles but keep temporarily unavailable accounts selectable.
# Map visible rows back to the original profile directories.
print 'sessions-',join('',map { $_->{signed_out} ? '0' : '1' } @profiles),"\n";
@profiles = grep { !$_->{signed_out} } @profiles;
if (!@profiles) {
    print "No accounts signed in.\n";
    exit 0;
}
my $width = 8;
my $period = 8;
for my $v (@profiles) {
    $width = length($v->{name}) if length($v->{name}) > $width;
    for my $r (@{$v->{rows} || []}) {
        $period = length($r->[0]) if length($r->[0]) > $period;
    }
}
my $n=0;
my $cols = $ENV{MENU_COLUMNS} || 80;
my $narrow = $width + $period + 34 > $cols;
if (!$narrow) {
    printf "    %-*s  %-*s  %6s   %s\n",$width,'Account',$period,'Period','Left','Resets';
}
for my $v (@profiles) {
    my $prefix = sprintf('%2d) ',++$n);
    my $name = $v->{name};
    my @lines = @{$v->{rows} || []};
    if (!@lines) {
        print $prefix,$name, "  ·  ",$v->{note},"\n";
        next;
    }
    if ($narrow) {
        print $prefix,$name,"\n";
        for my $r (@lines) {
            print "    $r->[0]  $r->[1] left  ↻ $r->[2]\n";
        }
    } else {
        for my $r (@lines) {
            printf "%s%-*s  %-*s  %6s   %s\n",$prefix,$width,$name,$period,@$r;
            $prefix='    '; $name='';
        }
    }
}
PERL
}

# History backups exclude configuration and credentials. Temporary copies remain
# inside the backup. SQLite can write only to its private snapshot.
function _codex_veri_kopyala {
  (
    emulate -L zsh
    umask 077
    local src="${1:a}" dest="${2:a}" name="${1:t}" part tmp input result
    local -a flags
    [[ "$name" == (state|thread_history|goals)_<->.sqlite && -d "$dest" && ! -L "$dest" &&
       ! -e "$dest/$name" && ! -L "$dest/$name" ]] || exit 1
    for part in "$src" "$src-wal" "$src-shm" "$src-journal"; do
      if [[ -L "$part" || ( -e "$part" && ( ! -f "$part" || ! -r "$part" ) ) ]]; then
        print -u2 'Cannot safely read the SQLite database or its sidecar files.'
        exit 1
      fi
    done
    if [[ ! -s "$src" ]]; then
      print -u2 'The SQLite database is missing or empty.'
      exit 1
    fi
    tmp=$(command mktemp -d "$dest/.sqlite.XXXXXXXX") || exit 1
    trap 'command rm -f -- "$tmp"/(input|output).sqlite(|-wal|-shm|-journal)(N); command rmdir "$tmp" 2>/dev/null || true' EXIT
    builtin cd -q -- "$tmp" || exit 1

    if [[ -e "$src-shm" || -e "$src-journal" ]]; then
      # Read a consistent SQLite snapshot while a writer is active.
      input="$src"
      flags=(-readonly)
    else
      # A closed WAL database may still need sidecar files even for read-only access.
      # Create any new sidecars only in a private directory.
      input="$tmp/input.sqlite"
      flags=()
      for part in '' -wal; do
        [[ -n "$part" && ! -e "$src$part" ]] && continue
        if ! command cp -P "$src$part" "$input$part" ||
           [[ -L "$input$part" || ! -f "$input$part" ]] ||
           ! command chmod 600 "$input$part"; then
          print -u2 'Could not make a temporary SQLite copy.'
          exit 1
        fi
      done
      for part in -wal ''; do
        [[ -n "$part" && ! -e "$src$part" && ! -e "$input$part" ]] && continue
        if [[ -L "$src$part" || ! -f "$src$part" || ! -f "$input$part" ]] ||
           ! command cmp -s "$src$part" "$input$part"; then
          print -u2 'SQLite files changed or could not be read during the backup. Retry after the current operation finishes.'
          exit 1
        fi
      done
      if [[ -e "$src-shm" || -e "$src-journal" || -L "$src-wal" || -L "$src-shm" || -L "$src-journal" ]]; then
        print -u2 'SQLite files are in use. Retry when the current operation finishes.'
        exit 1
      fi
    fi

    if [[ -x /usr/bin/sqlite3 ]]; then
      if ! /usr/bin/sqlite3 -init /dev/null -batch -bail "${flags[@]}" -cmd '.timeout 5000' \
           "$input" '.backup main output.sqlite' </dev/null || [[ ! -s output.sqlite ]]; then
        print -u2 'Could not create the SQLite backup.'
        exit 1
      fi
      result=$(/usr/bin/sqlite3 -init /dev/null -batch -bail output.sqlite 'PRAGMA quick_check;' </dev/null) || {
        print -u2 'Cannot open the SQLite backup for verification.'
        exit 1
      }
    elif [[ -x /usr/bin/python3 ]]; then
      result=$(/usr/bin/python3 -I - "$input" "${#flags}" <<'PYDB'
import pathlib, signal, sqlite3, sys
from contextlib import closing
def timed_out(sig, frame):
    raise TimeoutError('SQLite timed out')
signal.signal(signal.SIGALRM, timed_out)
signal.alarm(180)
mode = 'ro' if int(sys.argv[2]) else 'rw'
uri = pathlib.Path(sys.argv[1]).as_uri() + '?mode=' + mode
with closing(sqlite3.connect(uri, uri=True, timeout=5)) as src, closing(sqlite3.connect('output.sqlite')) as dst:
    src.execute('BEGIN')
    src.execute('SELECT count(*) FROM sqlite_master').fetchone()
    src.backup(dst, pages=1024, sleep=0.2)
with closing(sqlite3.connect('file:output.sqlite?mode=rw', uri=True)) as copy:
    if copy.execute('PRAGMA quick_check').fetchall() == [('ok',)]:
        print('ok')
PYDB
      ) || { print -u2 'Could not create or open the SQLite backup.'; exit 1; }
    else
      print -u2 'SQLite support is missing. Install sqlite3 or Python 3.'
      exit 1
    fi
    if [[ "$result" != ok || ! -s output.sqlite || -s output.sqlite-wal || -s output.sqlite-journal ]]; then
      print -u2 'The SQLite backup failed its integrity check.'
      exit 1
    fi
    command chmod 600 output.sqlite && command mv output.sqlite "$dest/$name"
  )
}

function _codex_gecmis_yedekle {
  (
    emulate -L zsh
    umask 077
    local parent="$HOME/.codex-hesaplar" destroot="$HOME/.codex-hesaplar/yedekler"
    local dir dst src db base part folder snapshot stamp rel db_count
    local -i errors=0 copied=0 dbs=0 count=0
    local -a files links
    if [[ -L "$parent" || -L "$destroot" ]]; then
      print -u2 'The backup directory is a symbolic link. Backup stopped.'
      exit 1
    fi
    command mkdir -p -m 700 "$destroot" || exit 1
    stamp=$(command date '+%Y%m%d-%H%M%S') || exit 1
    snapshot=$(command mktemp -d "$destroot/$stamp.XXXXXXXX") || exit 1
    print -r -- "Local backup  $snapshot"
    print -r -- 'This folder may contain private conversations. Keep it private.' > "$snapshot/EKSIK.txt" || exit 1
    if [[ -n ${CODEX_HOME:-} && "${CODEX_HOME:A}" != "${HOME:A}/.codex" && "${CODEX_HOME:A}" != "${HOME:A}/.codex-2" && "${CODEX_HOME:A}" != "${HOME:A}"/.codex-hesaplar/<-> ]]; then
      print -u2 'A custom CODEX_HOME is set. Profiles outside the menu are excluded from this backup.'
      (( ++errors ))
    fi
    if [[ -n ${CODEX_SQLITE_HOME:-} ]]; then
      print -u2 'A custom CODEX_SQLITE_HOME is set. External databases were excluded.'
      (( ++errors ))
    fi
    for dir in "$@"; do
      if [[ -L "$dir" || ! -d "$dir" || ! -r "$dir" || ! -x "$dir" ]]; then
        print -u2 -r -- "Skipped profile  $dir"
        (( ++errors ))
        continue
      fi
      base=${dir:t}
      dst="$snapshot/$base"
      command mkdir -m 700 "$dst" || exit 1
      if [[ -f "$dir/config.toml" && ! -L "$dir/config.toml" ]] &&
         LC_ALL=C command grep -Eq '^[[:space:]]*sqlite_home[[:space:]]*=' "$dir/config.toml"; then
        print -u2 -r -- "Custom sqlite_home detected. Check external databases separately.  $base"
        (( ++errors ))
      fi
      files=()
      for part in sessions archived_sessions; do
        folder="$dir/$part"
        if [[ "$dir" != "$HOME/.codex" && -L "$folder" && -f "$HOME/.codex-hesaplar/ortak-v5/aktif" &&
              "$(command readlink "$folder")" == "$HOME/.codex/$part" && -d "$HOME/.codex/$part" && ! -L "$HOME/.codex/$part" ]]; then
          _codex_bes_dizin kontrol "$dir" || { (( ++errors )); }
          continue
        fi
        if [[ -L "$folder" || ( -d "$folder" && ( ! -r "$folder" || ! -x "$folder" ) ) ]]; then
          print -u2 -r -- "Skipped directory  $folder"
          (( ++errors ))
        elif [[ -d "$folder" ]]; then
          files+=("$folder"/**/*(ND.))
          links=("$folder"/**/*(ND@))
          if (( ${#links} )); then
            print -u2 -r -- "Skipped symbolic links in  $folder"
            (( ++errors ))
          fi
        fi
      done
      for part in history.jsonl session_index.jsonl; do
        if [[ -L "$dir/$part" ]]; then
          print -u2 -r -- "Skipped link  $base/$part"
          (( ++errors ))
        elif [[ -f "$dir/$part" ]]; then
          files+=("$dir/$part")
        fi
      done
      count=0
      for src in "${files[@]}"; do
        rel="${src#"$dir"/}"
        if [[ -L "$src" || ! -f "$src" || "${src:t}" == (auth.json|.credentials.json|.env|config.toml) ]]; then
          (( ++errors ))
          continue
        fi
        if [[ "$rel" == */* ]]; then
          command mkdir -p -m 700 "$dst/${rel:h}" || exit 1
        fi
        if command cp -P "$src" "$dst/$rel" && [[ ! -L "$dst/$rel" ]] &&
            command chmod 600 "$dst/$rel" && command cmp -s "$src" "$dst/$rel"; then
          (( ++copied, ++count ))
        else
          print -u2 -r -- "Copy verification failed. Retry when writes finish.  $base/$rel"
          (( ++errors ))
        fi
      done
      db_count=0
      for db in "$dir"/(state|thread_history|goals)_<->.sqlite(N); do
        if [[ -f "$db" && ! -L "$db" && ! -L "$db-wal" && ! -L "$db-shm" ]] &&
           _codex_veri_kopyala "$db" "$dst"; then
          (( ++dbs, ++db_count ))
        else
          print -u2 -r -- "Database verification failed  $base/${db:t}"
          (( ++errors ))
        fi
      done
      print -r -- "  ~/${dir#"$HOME"/}   Files  $count    Databases  $db_count"
    done
    if (( errors || copied+dbs == 0 )); then
      print -u2 -r -- "Incomplete backup. Verified files  $((copied+dbs)). Source records are intact."
      exit 1
    fi
    command mv "$snapshot/EKSIK.txt" "$snapshot/DOGRULANDI.txt" || exit 1
    print -r -- "Backup verified. Files  $copied    Databases  $dbs"
  )
}

function _codex_hesap_ekle {
  emulate -L zsh
  local base="$HOME/.codex-hesaplar" dir num=3
  # First sign-in on a clean machine uses the primary directory.
  if (( ${#active_homes} == 0 && ${#homes} == 1 )) && [[ "${homes[1]}" == "$HOME/.codex" && ! -L "$HOME/.codex" && ! -e "$HOME/.codex/auth.json" && ! -L "$HOME/.codex/auth.json" ]]; then
    dir="$HOME/.codex"
  elif [[ ! -e "$HOME/.codex-2" && ! -L "$HOME/.codex-2" ]] &&
     command mkdir -m 700 "$HOME/.codex-2" 2>/dev/null; then
    dir="$HOME/.codex-2"
  else
    command mkdir -p -m 700 "$base" || return 1
    while ! command mkdir -m 700 "$base/$num" 2>/dev/null; do
      if [[ ! -e "$base/$num" && ! -L "$base/$num" ]]; then
        print -u2 'Could not create the new account directory.'
        return 1
      fi
      (( ++num ))
    done
    dir="$base/$num"
  fi
  print 'Check the email address in your browser before signing in.'
  if ( builtin cd -q / && CODEX_HOME="$dir" command codex login ); then
    if [[ "$dir" != "$HOME/.codex-2" && "$dir" != "$HOME/.codex" ]]; then
      : > "$dir/.hazir" || return 1
    fi
    _codex_preferred="$dir"
    if [[ "$dir" == "$HOME/.codex" ]]; then
      :
    elif [[ -f "$base/ortak-v5/aktif" ]]; then
      _codex_bes_dizin yeni "$dir" || print -u2 'Account saved. Close the other sessions, then run codex profiles share.'
    elif [[ -f "$base/ayar-sablonu" && ! -L "$base/ayar-sablonu" ]]; then
      _codex_ortak_gecmis yeni 1 80 24 "$dir" || print -u2 'Signed in. Run codex profiles compare to check settings.'
    fi
    print 'Signed in. Refreshing accounts…'
  else
    print -u2 'Sign-in did not finish. Existing accounts are unchanged.'
    return 1
  fi
}

# Discover profiles on disk. The order file contains only their directory names.
# Append newly created profiles after the saved order.
function _codex_menu_sira_oku {
  emulate -L zsh
  local pref="$HOME/.codex-hesaplar/sira" item folder
  local -a sorted
  local -i k
  [[ -f "$pref" && -r "$pref" && ! -L "$pref" ]] || return 0
  while IFS= read -r item; do
    for (( k=1; k<=${#homes}; ++k )); do
      if [[ -n "${homes[k]}" && "${homes[k]:t}" == "$item" ]]; then
        sorted+=("${homes[k]}")
        homes[k]=''
        break
      fi
    done
  done < "$pref"
  for folder in "${homes[@]}"; do
    [[ -z "$folder" ]] || sorted+=("$folder")
  done
  homes=("${sorted[@]}")
}

# Reordering never changes the primary profile directory.
function _codex_menu_profilleri_oku {
  emulate -L zsh
  local marker
  homes=("$HOME/.codex")
  [[ -d "$HOME/.codex-2" ]] && homes+=("$HOME/.codex-2")
  for marker in "$HOME"/.codex-hesaplar/<->/.hazir(Nn.); do
    homes+=("${marker:h}")
  done
  _codex_menu_sira_oku
}

# Reorder visible accounts without moving any hidden profiles.
# The order file contains no email addresses or login data.
function _codex_menu_yer_degistir {
  (
    emulate -L zsh
    umask 077
    local base="$HOME/.codex-hesaplar"
    local pref="$base/sira" temp folder lock="$base/.sira.kilit"
    local -a next expected seen
    local -i i n=0 k lockfd
    (( ${#_codex_order} == ${#active_homes} && ${#flags} == ${#homes} )) || exit 1
    expected=("${homes[@]}")
    for (( i=1; i<=${#homes}; ++i )); do
      folder=${homes[i]}
      if [[ ${flags[i]} == 1 ]]; then
        (( ++n ))
        k=${_codex_order[n]}
        (( k >= 1 && k <= ${#active_homes} && !seen[k] )) || exit 1
        seen[k]=1
        folder=${active_homes[k]}
      fi
      [[ -n "$folder" ]] || exit 1
      next+=("${folder:t}")
    done
    (( n == ${#active_homes} )) || exit 1
    command mkdir -p -m 700 "$base" || exit 1
    # Reject a stale menu if another terminal has saved a different order.
    if zmodload zsh/system 2>/dev/null; then
      [[ ! -L "$lock" && ( ! -e "$lock" || -f "$lock" ) ]] || exit 1
      : >> "$lock" || exit 1
      zsystem flock -t 2 -f lockfd "$lock" || exit 1
    fi
    [[ ! -L "$pref" && ( ! -e "$pref" || ( -f "$pref" && -r "$pref" ) ) ]] || exit 1
    _codex_menu_profilleri_oku || exit 1
    [[ "${(F)homes}" == "${(F)expected}" ]] || exit 2
    temp=$(command mktemp "$base/.sira.XXXXXXXX") || exit 1
    if ! print -rl -- "${next[@]}" > "$temp" || ! command mv -f "$temp" "$pref"; then
      command rm -f "$temp"
      exit 1
    fi
    exit 0
  )
}

# Reuse the current picker and the rows it has already loaded.
# Preview the new order until Enter confirms it.
function _codex_menu_tasi {
  emulate -L zsh
  local -a labels preview
  local -i i j cursor=1 picked=0 dest first=1 last capacity=$((height-3))
  local line text frame help title REPLY source_id context
  (( count >= 2 )) || return 1
  (( capacity > 0 )) || capacity=1
  for (( i=1; i<=count; ++i )); do
    text=${rows[starts[i]]}
    text=${text#*\) }
    labels+=("${text%%  *}")
    preview+=("$i")
  done
  while true; do
    if (( picked )); then
      title='Reorder   ·   Choose a position'
      help='↑↓ Move   Enter Save   Esc Cancel'
      (( cols < 39 )) && help='↑↓ Move  Enter Save  Esc Cancel'
    else
      title='Reorder   ·   Choose an account'
      help='↑↓ Select   Enter Move   Esc Cancel'
    fi
    if (( cols < 37 )); then
      if (( picked )); then title='Choose a position'; else title='Choose an account'; fi
      help='↑↓  Enter  Esc Cancel'
    fi
    (( cursor < first )) && first=$cursor
    (( cursor >= first+capacity )) && first=$((cursor-capacity+1))
    last=$((first+capacity-1))
    (( last > count )) && last=$count
    frame="$origin$clear$accent${title[1,limit]}$normal"$'\r\n'
    for (( i=first; i<=last; ++i )); do
      j=${preview[i]}
      printf -v text '%2d) %s' "$i" "${labels[j]}"
      (( ${#text} > limit )) && text="${text[1,limit-1]}…"
      if (( i == cursor )); then
        line="$accent❯ $normal$reverse$text$normal"
      else
        line="  $text"
      fi
      frame+="$clear$line"$'\r\n'
    done
    if (( height >= 4 )); then
      source_id=${preview[cursor]}
      context="~/${active_homes[source_id]#"$HOME"/}"
      if (( picked )); then
        context="$picked → $cursor   ·   $context"
      else
        context="$cursor/$count   ·   $context"
      fi
      frame+="$clear$dim  ${context[1,limit]}$normal"$'\r\n'
    fi
    frame+="$clear$dim${help[1,limit]}$normal$eos"
    printf '%s' "$frame"
    (( styled )) || print
    _codex_menu_tus || return 1
    case "$REPLY" in
      quit) return 1 ;;
      up|down)
        if [[ "$REPLY" == up ]]; then dest=$((cursor-1)); else dest=$((cursor+1)); fi
        if (( picked )); then
          (( dest >= 1 && dest <= count )) || continue
          preview[cursor]=${preview[dest]}
          preview[dest]=$picked
        else
          (( dest < 1 )) && dest=$count
          (( dest > count )) && dest=1
        fi
        cursor=$dest ;;
      enter)
        if (( !picked )); then
          picked=$cursor
        else
          _codex_selected=$picked
          _codex_order=("${preview[@]}")
          return 0
        fi ;;
    esac
  done
}

# zsh restores the terminal after reading each key.
# Handle both CSI and SS3 arrow key sequences.
function _codex_menu_tus {
  emulate -L zsh
  local ch tail init
  REPLY=''
  IFS= read -rsk 1 ch || return 1
  case "$ch" in
    $'\e')
      if ! IFS= read -rsk 1 -t 0.12 init; then
        REPLY=quit
        return 0
      fi
      [[ $init == '[' || $init == 'O' ]] || return 0
      repeat 16; do
        IFS= read -rsk 1 -t 0.12 tail || return 0
        case "$tail" in
          A) REPLY=up; break ;;
          B) REPLY=down; break ;;
          [0-9]|';'|'?') continue ;;
          *) break ;;
        esac
      done ;;
    $'\r'|$'\n') REPLY=enter ;;
    $'\003'|$'\004'|q|Q) REPLY=quit ;;
    g|G) REPLY=history ;;
    o|O) REPLY=shared ;;
    e|E) REPLY=add ;;
    s|S) REPLY=swap ;;
    r|R) REPLY=refresh ;;
    [0-9]) REPLY=$ch ;;
  esac
  return 0
}

# Only fetch usage when the picker opens or refreshes.
function _codex_menu_sec {
  emulate -L zsh
  local -i count=$1 selected=$2 cols=$3 height=$4
  local -a rows owners starts
  local -i can_swap=$((count>=2)) focus invalid=0
  local -i hist=${_codex_history_mode:-0}
  local context profile current_folder
  current_folder="${PWD:t}"
  current_folder=${current_folder//[[:cntrl:]]/}
  local -i total=$((count+2+can_swap))
  local swap
  local header='' row label text frame add refresh help title line key digits=''
  local accent='' dim='' reverse='' clear='' normal='' origin='' eos=''
  local -i i owner=0 first=1 last visible start stop limit num styled=0
  local -a match
  local REPLY
  rows=("${(@f)5}")
  if [[ ${rows[1]} == '    Account '* ]]; then
    header=${rows[1]}
    shift rows
  fi
  for row in "${rows[@]}"; do
    if [[ $row =~ '^[[:space:]]*([0-9]+)[)] ' ]]; then
      owner=${match[1]}
      starts[owner]=$(( ${#owners}+1 ))
    fi
    owners+=("$owner")
  done
  if (( ${#starts} != count || !${#rows} )); then
    print -u2 'Could not build the account list.'
    return 1
  fi
  starts+=("$(( ${#rows}+1 ))")
  (( selected >= 1 && selected <= count )) || selected=1
  focus=$selected
  if [[ -n "$TERM" && "$TERM" != dumb ]]; then
    styled=1
    origin=$'\e[H'
    clear=$'\e[2K'
    eos=$'\e[J'
    normal=$'\e[0m'
    accent=$'\e[1;36m'
    reverse=$'\e[1;7m'
    dim=$'\e[2m'
    [[ -n ${NO_COLOR:-} ]] && accent=$'\e[1m'
  fi
  limit=$(( cols > 6 ? cols-3 : 3 ))
  # Use the system time zone or the TZ environment variable.
  # Convert each reset timestamp separately so daylight saving changes are respected.
  local zone_label='Local time' zone_name="${TZ:-}" zone_link
  if [[ -z "${TZ+x}" && -L /etc/localtime ]]; then
    zone_link=$(command readlink /etc/localtime 2>/dev/null) || zone_link=''
    [[ "$zone_link" == *zoneinfo/* ]] && zone_name="${zone_link##*zoneinfo/}"
  fi
  zone_name=${zone_name#:}
  if [[ "$zone_name" =~ '^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$' ]]; then

    zone_label="Local time ($zone_name)"
  fi
  title="ShellRoster   ·   Choose an account   ·   $zone_label"
  (( ${#title} > cols-3 )) && title="ShellRoster   ·   $zone_label"
  (( ${#title} > cols-3 )) && title='ShellRoster   ·   Local time'
  (( height < 9 )) && header=''
  visible=$(( height - 5 - can_swap - (${#header} > 0) ))
  (( visible < 1 )) && visible=1
  # Keep the selected account visible from its first row.
  {
    if (( styled )); then
      printf '\033[?1049h\033[?25l\033[2J'
    fi
    while true; do
      if (( focus <= count )); then
        selected=$focus
      fi
      if (( count )); then
        start=${starts[selected]}
        stop=$(( starts[selected+1]-1 ))
      else
        start=1
        stop=1
      fi
      (( stop >= first+visible )) && first=$(( stop-visible+1 ))
      (( start < first )) && first=$start
      while (( first < start && first > 1 && owners[first] == owners[first-1] )); do
        (( ++first ))
      done
      last=$(( first+visible-1 ))
      (( last > ${#rows} )) && last=${#rows}
      label="$title"
      if (( visible < ${#rows} )); then
        label="ShellRoster   ·   $selected/$count   ·   $zone_label"
        (( ${#label} > limit )) && label="ShellRoster   ·   $selected/$count   ·   Local time"
      fi
      if (( hist )); then
        label="HISTORY   ·   Choose an account   ·   $zone_label"
        (( ${#label} > limit )) && label="HISTORY   ·   $zone_label"
        (( ${#label} > limit )) && label='HISTORY   ·   Local time'
        (( hist == 2 )) && label='SHARED HISTORY   ·   Choose an account'
      fi
      frame="$origin$clear$accent${label[1,limit]}$normal"$'\r\n'
      if [[ -n $header ]]; then
        frame+="$clear$dim  ${header[1,limit]}$normal"$'\r\n'
      fi
      for (( i=first; i<=last; ++i )); do
        text="${rows[i]}"
        if (( ${#text} > limit )); then
          text="${text[1,limit-1]}…"
        fi
        if (( owners[i] == focus && !invalid )); then
          if (( i == start )); then
            line="$accent❯ $normal$reverse$text$normal"
          else
            line="  $reverse$text$normal"
          fi
        else
          line="  $text"
        fi
        frame+="$clear$line"$'\r\n'
      done
      add='Add account'
      swap='Reorder'
      refresh='Refresh'
      if (( cols >= 40 )); then
        printf -v add '%-32s [E]' "$add"
        printf -v swap '%-32s [S]' "$swap"
        printf -v refresh '%-32s [R]' "$refresh"
      fi
      if (( invalid )); then
        help='↑↓ Select    Esc Exit'
      elif (( focus == count+1 )); then
        help='↑↓ Select    Enter Add    Esc Exit'
      elif (( focus == total )); then
        help='↑↓ Select    Enter Refresh    Esc Exit'
      elif (( can_swap && focus == count+2 )); then
        help='↑↓ Select    Enter Reorder    Esc Exit'
      else
        if (( hist )); then
          help='↑↓ Select   Enter Open history   Esc Exit'
        else
          help='↑↓ Select  Enter Open  G History  O Shared history  Esc Exit'
        fi
      fi
      if (( cols < 65 )); then
        help='↑↓ Select  Enter OK  Esc Exit'
        if (( focus <= count && !hist )); then help='↑↓ Enter  G History  O Shared  Esc Exit'; fi
        (( cols < 43 )) && help='↑↓ Enter  G  O  Esc Exit'
      fi
      if (( focus <= count && !invalid )) && [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" ]] && (( _codex_history_mode == 0 )); then
        help='↑↓ Select  Enter Open  G History  O Shared history  Esc Exit'
        (( hist )) && help='↑↓ Select   Enter Open history   Esc Exit'
        (( cols < 65 )) && help='↑↓ Select   Enter Open   Esc Exit'
        (( cols < 43 )) && help='↑↓ Select  Enter Open  Esc Exit'
      fi
      if (( height >= 7+can_swap )); then
        context=''
        if (( count )); then
          profile="${active_homes[selected]#"$HOME"/}"
          context="~/$profile   ·   $current_folder"
        fi
        frame+="$clear$dim  ${context[1,limit]}$normal"$'\r\n'
      fi
      for (( i=count+1; i<=total; ++i )); do
        if (( i == total )); then
          text=$refresh
        elif (( i == count+1 )); then
          text=$add
        else
          text=$swap
        fi
        text=${text[1,limit]}
        if (( i == focus && !invalid )); then
          line="$accent❯ $normal$reverse$text$normal"
        else
          line="  $text"
        fi
        frame+="$clear$line"$'\r\n'
      done
      frame+="$clear$dim${help[1,limit]}$normal$eos"
      printf '%s' "$frame"
      (( styled )) || print
      _codex_menu_tus || return 1
      key=$REPLY
      [[ "$key" == [0-9] ]] || digits=''
      case "$key" in
        quit) return 1 ;;
        up|down)
          invalid=0
          if [[ "$key" == up ]]; then
            focus=$(( (focus+total-2)%total+1 ))
          else
            focus=$(( focus%total+1 ))
          fi ;;
        shared)
          if (( count > 0 && _codex_history_mode == 0 )); then
            focus=$selected
            hist=$(( hist == 2 ? 0 : 2 ))
            invalid=0
          fi ;;
        history)
          if (( count > 0 && _codex_history_mode == 0 )); then
            focus=$selected
            hist=$(( hist == 1 ? 0 : 1 ))
            invalid=0
          fi ;;
        add) focus=$((count+1)); invalid=0 ;;
        swap)
          if (( can_swap )); then focus=$((count+2)); invalid=0; fi ;;
        refresh) focus=$total; invalid=0 ;;
        [0-9])
          if [[ -z "$digits" && "$key" == 0 ]]; then return 1; fi
          num=$(( ${digits:-0}*10 + key ))
          if (( num >= 1 && num <= count )); then
            digits=$num
            focus=$num
            invalid=0
          else
            digits=''
            invalid=1
          fi ;;
        enter)
          (( invalid )) && continue
          _codex_selected=$selected
          if (( focus == count+1 )); then
            _codex_action=add
          elif (( focus == total )); then
            _codex_action=refresh
          elif (( can_swap && focus == count+2 )); then
            if ! _codex_menu_tasi; then
              focus=$selected
              continue
            fi
            _codex_action=swap
          elif (( hist == 2 )); then
            _codex_action=shared
          elif (( hist && !_codex_history_mode )); then
            _codex_action=history
          else
            _codex_action=open
          fi
          return 0 ;;
      esac
    done
  } always {
    if (( styled )); then
      printf '\033[0m\033[?25h\033[?1049l'
    fi
  }
}

# In separate mode, read each local thread list through the corresponding Codex server.
# Only the selected process may use another profile's SQLite directory after consent.

function _codex_ortak_gecmis {
  emulate -L zsh
  [[ -t 0 && -t 1 ]] || return 1
  if [[ -n ${CODEX_SQLITE_HOME:-} ]]; then
    print -u2 'A custom CODEX_SQLITE_HOME is set. Shared history did not open.'
    return 1
  fi
  # Preserve the original TTY before Perl consumes the script on standard input.
  # Codex needs the original terminal for keyboard events on macOS.
  /usr/bin/perl - "$@" 3<&0 <<'ORTAK'
use strict;
use warnings;
use utf8;
use Cwd qw(abs_path getcwd);
use File::Basename qw(basename);
use IPC::Open3;
use Symbol ();
use Fcntl qw(:DEFAULT :flock);
use JSON::PP qw(encode_json decode_json);
use POSIX qw(strftime tzset WNOHANG TCSANOW ICANON ECHO VMIN VTIME);
use Encode qw(decode encode FB_CROAK);
use IO::Select;
use Time::HiRes qw(sleep);
umask 0077;
tzset();
my ($mode,$chosen,$cols,$lines,@homes)=@ARGV;
my $target=$chosen-1;
my $home=$ENV{HOME};
my $work=getcwd();
my $cli='codex';
# Only synchronize user-level settings between profiles.
# Change the SQLite directory only for this launch.
binmode STDOUT,':encoding(UTF-8)';
binmode STDERR,':encoding(UTF-8)';
# Restore stdin for the CLI and its children.
open STDIN,'<&',3 or die "Cannot read the terminal. Try a new tab.\n";
POSIX::close(3);
die "Use an interactive terminal.\n" unless fileno(STDIN)==0 && -t STDIN;
binmode STDIN,':raw';
$|=1;
exit 1 if !-t STDIN || !-t STDOUT || ($mode eq 'ortak' && !defined $homes[$target]);
my $tty=IO::Select->new(\*STDIN);
my $screen=0;
my $saved=POSIX::Termios->new;
sub restore {
    return unless $screen;
    $saved->setattr(0,TCSANOW);
    print "\e[0m\e[?25h\e[?1049l";
    $screen=0;
}
END { restore() }
$SIG{$_}=sub{ restore(); exit 130 } for qw(INT TERM HUP QUIT);
sub fail { restore(); print STDERR "\n",$_[0],"\n"; exit 1 }
sub tidy {
    my $s=shift;
    return '' if !defined($s) || ref($s);
    $s=substr($s,0,500);
    $s=~s/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\s]+/ /g;
    $s=~s/^\s+|\s+$//g;
    return $s;
}
sub display_path { return tidy(decode('UTF-8',$_[0])) }
sub toml_path { return JSON::PP->new->allow_nonref->utf8->encode(decode('UTF-8',$_[0])) }
sub regular_home {
    my $dir=shift;
    return 0 unless -d $dir && -o $dir && !-l $dir;
    return 0 unless $dir eq "$home/.codex" || $dir eq "$home/.codex-2" ||
        ($dir =~ m{^\Q$home\E/\.codex-hesaplar/[0-9]+$} && !-l "$home/.codex-hesaplar");
    return 0 if -l "$dir/sessions" || -l "$dir/thread-writer-locks" || -l "$dir/config.toml";
    if (-e "$dir/config.toml") {
        return 0 unless -f "$dir/config.toml";
        open my $fh,'<',"$dir/config.toml" or return 0;
        while (<$fh>) { return 0 if /^\s*["']?sqlite_home["']?\s*=/ }
    }
    opendir my $dh,$dir or return 0;
    while (defined(my $f=readdir $dh)) {
        next unless $f=~/\.sqlite(?:-wal|-shm|-journal)?$/;
        return 0 if -l "$dir/$f";
    }
    return 1;
}
my $uuid=qr/[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}/i;
# Codex can return a logical .jsonl path for a .jsonl.zst file.
# Let Codex handle decompression.
sub session_path {
    my ($thread,$dir,$report)=@_;
    my $invalid=sub { $report->{$_[0]}++ if $report; return undef };
    my $id=$thread->{id}//'';
    return $invalid->('invalid ID') unless $id=~/\A$uuid\z/;
    return $invalid->('missing path') unless defined $thread->{path} && !ref $thread->{path} && length $thread->{path};
    my $raw=encode('UTF-8',$thread->{path});
    my $root=abs_path($dir) or return $invalid->('unreadable profile');
    return $invalid->('path outside the profile') unless $raw=~m{\A(?:\Q$dir\E|\Q$root\E)/sessions/};
    return $invalid->('filename or ID format') unless $raw=~m{\A(?:\Q$dir\E|\Q$root\E)/(sessions/[0-9]{4}/[0-9]{1,2}/[0-9]{1,2}/rollout-[0-9T:Z.+-]+-(?:${uuid}_)?(?i:\Q$id\E)\.jsonl)(?:\.zst)?\z};
    my $rel=$1;
    my $base="$root/$rel";
    my ($found,$compressed)=(0,0);
    for my $path ($base,"$base.zst") {
        return $invalid->('symbolic link') if -l $path;
        next unless -e $path;
        return $invalid->('path or permission check') unless -f $path && -o $path && -r $path && (abs_path($path)//'') eq $path;
        $found=1;
        $compressed=1 if $path ne $base;
    }
    return $invalid->('missing file') unless $found;
    if ($report) {
        $report->{'+compressed'}++ if $compressed && !-e $base;
        $report->{'+dual_ids'}++ if $rel=~/_${uuid}\.jsonl\z/;
        $report->{'+legacy_omitted'}++ if !-e $base || $rel!~m{\Asessions/\d{4}/\d{2}/\d{2}/rollout-[0-9T:-]+-\Q$id\E\.jsonl\z};
    }
    return $base;
}
# Query local identity and the available history through the CLI.
sub server {
    my ($profile,$override,$fn)=@_;
    local $ENV{CODEX_HOME}=$profile;
    local $SIG{ALRM}=sub{die "timeout\n"};
    local $SIG{PIPE}='IGNORE';
    my ($in,$out,$pid,$value);
    my @cmd=($cli,'app-server');
    push @cmd,'-c','sqlite_home='.toml_path($override) if defined $override;
    my $ok=eval {
        alarm 20;
        open my $null,'>','/dev/null' or die "null";
        $pid=open3($in,$out,'>&'.fileno($null),@cmd);
        binmode $in,':raw'; binmode $out,':raw';
        my $n=0;
        my $rpc=sub {
            my ($method,$params)=@_;
            my $id=++$n;
            alarm 20;
            print {$in} encode_json({id=>$id,method=>$method,params=>$params}),"\n" or die "send";
            while (defined(my $line=<$out>)) {
                my $msg=decode_json($line);
                next unless ref($msg) eq 'HASH' && defined($msg->{id}) && "$msg->{id}" eq "$id" && !exists $msg->{method};
                die "rpc" unless ref($msg->{result}) eq 'HASH' && !$msg->{error};
                return $msg->{result};
            }
            die "eof";
        };
        $rpc->('initialize',{clientInfo=>{name=>'shellroster',title=>'ShellRoster',version=>'5.5'}});
        print {$in} encode_json({method=>'initialized'}),"\n" or die "init";
        if ($mode eq 'v5') {
            $value=$fn->($rpc);
        } else {
            my $acct=$rpc->('account/read',{refreshToken=>JSON::PP::false})->{account};
            die "login" unless ref($acct) eq 'HASH' && ($acct->{type}//'') eq 'chatgpt' && tidy($acct->{email}) ne '';
            $value=$fn->($rpc,tidy($acct->{email}));
        }
        1;
    };
    alarm 0;
    close $in if defined $in; close $out if defined $out;
    if ($pid) {
        for (1..40) { last if waitpid($pid,WNOHANG)!=0; sleep 0.025 }
        if (waitpid($pid,WNOHANG)==0) {
            kill 'TERM',$pid;
            for (1..20) { last if waitpid($pid,WNOHANG)!=0; sleep 0.025 }
            if (waitpid($pid,WNOHANG)==0) { kill 'KILL',$pid; waitpid($pid,0) }
        }
    }
    return $ok ? $value : undef;
}
sub page {
    my ($rpc,$params)=@_;
    return $rpc->('thread/list',{currentAccountOnly=>JSON::PP::true,archived=>JSON::PP::false,
        sortKey=>'updated_at',sortDirection=>'desc',modelProviders=>[],limit=>100,%$params});
}
my (@rows,@emails,@missed,@counts);
my $skipped=0;
my $selected;
sub collect {
    @rows=(); @emails=(); @missed=(); @counts=(); $skipped=0;
    chdir $home or fail('Could not open your home directory.');
    for my $i (0..$#homes) {
        my $dir=$homes[$i];
        my $entry;
        if (regular_home($dir)) {
            $entry=server($dir,undef,sub {
                my ($rpc,$email)=@_;
                my (@list,%seen,%cursor,%stats);
                my $params={};
                while (1) {
                    my $response=page($rpc,$params);
                    die "data" unless ref($response->{data}) eq 'ARRAY';
                    for my $t (@{$response->{data}}) {
                        next if ref($t) ne 'HASH' || $t->{ephemeral} || $t->{attachedToThreadId};
                        my $id=$t->{id}//'';
                        my $file=session_path($t,$dir,\%stats);
                        if (!$file) { ++$skipped; next }
                        next if $seen{$id}++;
                        my $title=tidy($t->{name}) || tidy($t->{preview}) || 'Untitled conversation';
                        my $cwd=tidy($t->{cwd});
                        my $project=length($cwd) ? basename($cwd) : '—';
                        my $epoch=$t->{updatedAt}//$t->{createdAt}//0;
                        $epoch=0 unless $epoch=~/^\d{1,11}$/;
                        my $when=$epoch ? strftime('%d %b %H:%M',localtime $epoch) : '—';
                        my $search=lc("$title $cwd $email $id");
                        $search=~s/\x{307}//g;
                        push @list,{id=>$id,file=>$file,i=>$i,title=>$title,project=>$project,cwd=>$cwd,
                            updated=>$epoch,when=>$when,search=>$search};
                    }
                    my $next=$response->{nextCursor};
                    last if !defined($next) || $next eq '';
                    die "cursor" if ref $next || $cursor{$next}++ || keys(%cursor)>1000;
                    $params={cursor=>$next};
                }
                return {email=>$email,list=>\@list,stats=>\%stats};
            });
        }
        if (!$entry) { push @missed,($i+1); next }
        $counts[$i]=$entry->{stats};
        $emails[$i]=$entry->{email};
        push @rows,@{$entry->{list}};
    }
    chdir $work or fail('Could not return to the project directory.');
    fail('Could not verify the selected session or its local history. Try codex resume --all to see its history.') unless $mode eq 'tani' || defined $emails[$target];
    @rows=sort {$b->{updated}<=>$a->{updated} || $a->{i}<=>$b->{i} || $a->{id} cmp $b->{id}} @rows;
}
sub key {
    my $s='';
    return 'QUIT' unless sysread(STDIN,$s,1);
    if ($s eq "\e") {
        return 'ESC' unless $tty->can_read(0.14);
        my $part='';
        return 'ESC' unless sysread(STDIN,$part,1) && $part=~/[O\[]/;
        my $tail='';
        while (length($tail)<12 && $tty->can_read(0.12)) {
            last unless sysread(STDIN,$part,1);
            $tail.=$part; last if $part=~/[A-Za-z~]/;
        }
        return 'UP' if $tail=~/A$/;
        return 'DOWN' if $tail=~/B$/;
        return 'NEXT' if $tail=~/C$|^6~$/;
        return 'PREV' if $tail=~/D$|^5~$/;
        return 'HOME' if $tail eq 'H';
        return 'END' if $tail eq 'F';
        return '';
    }
    return 'ENTER' if $s eq "\r" || $s eq "\n";
    return 'BACK' if $s eq "\x7f" || $s eq "\b";
    return 'QUIT' if $s eq "\x03" || $s eq "\x04";
    return 'CLEAR' if $s eq "\x15";
    return '' if ord($s)<32;
    my $extra=ord($s)<128 ? 0 : ord($s)<224 ? 1 : ord($s)<240 ? 2 : 3;
    for (1..$extra) {
        my $c='';
        return '' unless $tty->can_read(0.12) && sysread(STDIN,$c,1);
        $s.=$c;
    }
    my $ch=eval{decode('UTF-8',$s,FB_CROAK)};
    return defined($ch) && $ch!~/[\p{Cc}\p{Cf}]/ ? $ch : '';
}
sub crop {
    my ($v,$max)=@_; return '' if $max<1;
    my ($s,$w)=('',0);
    for my $c (split //,$v) {
        $w+=($c=~/[\x{1100}-\x{11ff}\x{2e80}-\x{a4cf}\x{ac00}-\x{d7ff}\x{f900}-\x{faff}\x{fe10}-\x{fe6f}\x{ff01}-\x{ff60}\x{1f000}-\x{10ffff}]/?2:1);
        if ($w>$max) { chop $s if length $s; return $s.'…' }
        $s.=$c;
    }
    return $s;
}
sub line {
    my ($s,$style)=@_;
    return "\e[2K".($style//"").crop($s,$cols-2)."\e[0m\r\n";
}
sub choose {
    fail('Widen the terminal to at least 36 columns and 12 rows to view shared history.') if $cols<36 || $lines<12;
    $saved->getattr(0);
    my $mode=POSIX::Termios->new; $mode->getattr(0);
    $mode->setlflag($mode->getlflag & ~(ICANON|ECHO));
    $mode->setcc(VMIN,1); $mode->setcc(VTIME,0);
    $screen=1;
    $mode->setattr(0,TCSANOW);
    print "\e[?1049h\e[?25l\e[2J";
    my ($query,$pos,$first)=('',0,0);
    my $cyan=$ENV{NO_COLOR} ? "\e[1m" : "\e[1;36m";
    my $dim="\e[2m";
    my $page_size=$lines-9;
    while (1) {
        my $q=lc $query; $q=~s/\x{307}//g;
        my @view=grep { index($_->{search},$q)>=0 } @rows;
        my $num=scalar @view;
        $pos=0 if $pos >= $num;
        $first=$pos if $pos<$first;
        $first=$pos-$page_size+1 if $pos>=$first+$page_size;
        my $frame="\e[H".line('Shared history   ·   '.($num?$pos+1:0)."/$num",$cyan);
        $frame.=line("Account   $emails[$target]","\e[1m");
        $frame.=line("Search   ".(length $query ? $query : 'Title, project or email'),$dim);
        if (@missed || $skipped) {
            $frame.=line((@missed?'Unavailable profiles  '.join(', ',@missed).'  ':'').($skipped?"Skipped  $skipped":''),"\e[33m");
        }
        my $last=$first+$page_size-1;
        $last=$num-1 if $last>=$num;
        for my $j ($first..$last) {
            my $t=$view[$j];
            my $p=crop($t->{project},$cols>80?20:11);
            my $label=($pos==$j?'❯ ':'  ').($t->{i}+1).'  '.($cols>=53?"$t->{when}  ":'')."$p  ·  $t->{title}";
            $frame.=line($label,$pos==$j?"\e[1;7m":'');
        }
        if ($num) {
            my $t=$view[$pos];
            $frame.=line("Source   $emails[$t->{i}]",$cyan);
            $frame.=line("Folder   $t->{cwd}",$dim);
        } else { $frame.=line(@rows?'No matches.':'No active conversations.') }
        $frame.=line('↑↓ Select   ←→ Page   Enter Open   Esc Exit');
        $frame.=line('Type to search   ⌫ Delete   Ctrl+U Clear',$dim);
        print $frame,"\e[J";
        my $k=key();
        if ($k eq 'ESC' || $k eq 'QUIT') { restore(); exit 0 }
        if ($k eq 'UP') { $pos=($pos+$num-1)%$num if $num; next }
        if ($k eq 'DOWN') { $pos=($pos+1)%$num if $num; next }
        if ($k eq 'NEXT' || $k eq 'END') {
            $pos+=$page_size; $pos=$num-1 if $pos>=$num || $k eq 'END'; $pos=0 if $pos<0; next;
        }
        if ($k eq 'PREV' || $k eq 'HOME') {
            $pos-=$page_size; $pos=0 if $pos<0 || $k eq 'HOME'; next;
        }
        if ($k eq 'ENTER') {
            next unless $num;
            my $t=$view[$pos];
            if ($t->{i}!=$target) {
                my $f="\e[H".line('Continue with another account',$cyan)
                    .line("Source   $emails[$t->{i}]").line("Account$emails[$target]")
                    .line($t->{title},"\e[1m").line($t->{cwd},$dim)
                    .line('This account may receive past messages.')
                    .line('Replies will update the same thread.')
                    .line('This session may also use local tasks')
                    .line('and memories from the source profile.')
                    .line('Close this thread in other terminals.')
                    .line('Y + Enter Continue   Enter Cancel',$cyan);
                print $f,"\e[J";
                my $confirm=key();
                exit 0 if $confirm eq 'QUIT';
                next unless $confirm eq 'y' || $confirm eq 'Y';
                my $finish=key();
                exit 0 if $finish eq 'QUIT';
                next unless $finish eq 'ENTER';
            }
            restore(); return $t;
        }
        if ($k eq 'CLEAR') { $query='' }
        elsif ($k eq 'BACK') { chop $query }
        elsif (length($k)==1 && length($query)<90) { $query.=$k }
        else { next }
        $pos=$first=0;
    }
}
# Use the primary user layer. Leave system, project and organization policies alone.
use Digest::SHA qw(sha256_hex);
use File::Temp qw(tempdir tempfile);
use File::Copy qw(copy);
use File::Compare qw(compare);
my $canon=JSON::PP->new->canonical->allow_nonref->utf8;
sub equal_value { $canon->encode($_[0]) eq $canon->encode($_[1]) }
sub read_layer {
    my ($rpc,$dir)=@_;
    my $res=$rpc->('config/read',{includeLayers=>JSON::PP::true});
    for my $l (@{$res->{layers}||[]}) {
        my $n=$l->{name};
        next unless ($n->{type}//'') eq 'user' && !defined $n->{profile};
        my $path=encode('UTF-8',$n->{file}//'');
        next unless $path eq "$dir/config.toml" || $path eq abs_path($dir).'/config.toml';
        return $l if ref($l->{config}) eq 'HASH' && defined($l->{version});
    }
    die "layer";
}
sub profile_data {
    my $dir=shift;
    return unless regular_home($dir);
    return if -l "$dir/plugins" || -l "$dir/plugins/cache" || -l "$dir/skills" || -l "$dir/rules";
    return server($dir,undef,sub {
        my ($rpc,$email)=@_;
        my $l=read_layer($rpc,$dir);
        my %items;
        my $available=eval {
            my $res=$rpc->('plugin/installed',{});
            die "plugins" unless ref($res->{marketplaces}) eq 'ARRAY';
            for my $m (@{$res->{marketplaces}}) {
                for my $p (@{$m->{plugins}||[]}) {
                    next unless $p->{installed} && ($p->{id}//'')=~/\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\@[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/;
                    $items{$p->{id}}={enabled=>$p->{enabled}?JSON::PP::true:JSON::PP::false,
                        version=>$p->{localVersion}//$p->{version}//''};
                }
            }
            !@{$res->{marketplaceLoadErrors}||[]};
        };
        my @unknown;
        if (ref($l->{config}{plugins}) eq 'HASH') {
            for my $id (sort keys %{$l->{config}{plugins}}) {
                next unless ref($l->{config}{plugins}{$id}) eq 'HASH' && $l->{config}{plugins}{$id}{enabled};
                next if exists $items{$id};
                push @unknown,tidy($id);
            }
        }
        return {unknown=>\@unknown,dir=>$dir,email=>$email,config=>$l->{config},version=>$l->{version},plugins=>\%items,plugin_ok=>$available?1:0};
    });
}
# Only transfer approved fields. Credentials, providers, MCP definitions, headers,
# hooks and connection secrets stay in the original profile.
my @simple=qw(model review_model model_reasoning_effort model_reasoning_summary
    model_verbosity model_auto_compact_token_limit model_context_window
    plan_mode_reasoning_effort personality service_tier web_search
    approval_policy approvals_reviewer sandbox_mode sandbox_workspace_write
    default_permissions permissions);
sub scrub_settings {
    my ($src)=@_;
    my $c=$src->{config};
    my %v;
    for my $k (@simple) { $v{$k}=$c->{$k} if exists $c->{$k} }
    for my $k (keys %{$c->{features}||{}}) {
        next unless $k=~/\A[a-z0-9_]+\z/ && ref($c->{features}{$k}) eq 'JSON::PP::Boolean';
        $v{features}{$k}=$c->{features}{$k};
    }
    for my $k (qw(notifications notification_method animations show_tooltips status_line terminal_title theme)) {
        $v{tui}{$k}=$c->{tui}{$k} if ref($c->{tui}) eq 'HASH' && exists $c->{tui}{$k};
    }
    for my $path (keys %{$c->{projects}||{}}) {
        my $level=$c->{projects}{$path}{trust_level}//'';
        next unless $path=~m{^/} && ($level eq 'trusted' || $level eq 'untrusted');
        $v{projects}{$path}={trust_level=>$level};
    }
    for my $market (keys %{$c->{marketplaces}||{}}) {
        my $m=$c->{marketplaces}{$market};
        next if $market=~/^openai-/;
        next unless $market=~/\A[a-zA-Z0-9_][a-zA-Z0-9._-]*\z/ && ref($m) eq 'HASH';
        my $root=$m->{source}//'';
        next unless ($m->{source_type}//'') eq 'local' && $root=~m{^/} &&
            -d encode('UTF-8',$root) && !-l encode('UTF-8',$root);
        $v{marketplaces}{$market}={source_type=>'local',source=>$root};
    }
    for my $id (keys %{$src->{plugins}}) {
        my $en=$src->{plugins}{$id}{enabled};
        $v{plugins}{$id}={enabled=>$en};
    }
    return \%v;
}
sub subset {
    my ($t,$s)=@_;
    return equal_value($t,$s) unless ref($s) eq 'HASH';
    return 0 unless ref($t) eq 'HASH';
    for my $k (keys %$s) { return 0 unless exists $t->{$k} && subset($t->{$k},$s->{$k}) }
    return 1;
}
sub edits {
    my ($src,$dest,$include_plugins)=@_;
    my $cfg=$dest->{config};
    my %values=%$src;
    my @changes;
    my %simple=map { $_=>1 } @simple;
    # Restore default model and approval preferences for keys absent from the primary profile.
    for my $key (@simple) {
        next unless exists $cfg->{$key} && !exists $src->{$key};
        next if $key eq 'permissions' && !exists $src->{default_permissions};
        $values{$key}=undef;
    }
    for my $k (sort keys %values) {
        my $val=$values{$k};
        if ($k eq 'plugins') {
            next unless $include_plugins;
            my %checked=map { $_=>$val->{$_} } grep { exists $dest->{plugins}{$_} } keys %$val;
            next unless %checked;
            $val=\%checked;
        }
        my $replace=$simple{$k};
        next if $replace ? equal_value($val,$cfg->{$k}) : subset($cfg->{$k},$val);
        push @changes,{keyPath=>$k,value=>$val,mergeStrategy=>$replace?'replace':'upsert'};
    }
    return \@changes;
}
sub write_options {
    my ($dest,$changes)=@_;
    return 1 unless @$changes;
    return server($dest->{dir},undef,sub {
        my ($rpc,$email)=@_;
        return 0 unless $email eq $dest->{email};
        my $current=read_layer($rpc,$dest->{dir});
        return 0 unless $current->{version} eq $dest->{version};
        my $res=$rpc->('config/batchWrite',{expectedVersion=>$current->{version},edits=>$changes,
            reloadUserConfig=>JSON::PP::false});
        return ($res->{status}//'') eq 'ok';
    });
}
sub safe_dir {
    my $path=shift;
    mkdir $path,0700 unless -e $path;
    die "dir" unless -d $path && -o $path && !-l $path;
}
sub local_files {
    my $dir=shift;
    my (%data,@skip);
    my @paths=qw(AGENTS.md AGENTS.override.md);
    if (-d "$dir/rules" && !-l "$dir/rules" && opendir(my $fh,"$dir/rules")) {
        push @paths,map { "rules/$_" } grep { /\A[A-Za-z0-9_.-]+\.rules\z/ && !/^\./ } readdir $fh;
        closedir $fh;
    }
    for my $rel (@paths) {
        my $f="$dir/$rel";
        next unless -e $f || -l $f;
        if (-l $f || !-f $f || !-o $f || -s $f>2_097_152) {
            my $why= -l $f?'symbolic link':(!-f $f || !-o $f)?'file type or ownership':'size limit';
            push @skip,"$rel ($why)"; next;
        }
        open my $handle,'<:raw',$f or do { push @skip,"$rel (unreadable)"; next };
        my $body=do { local $/; <$handle> }//'';
        if ($body=~/(?:-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:token|api[_-]?key|secret|password)\s*[:=]\s*\S|Bearer\s+\S{8,}|\bsk-[\w-]{16,})/i) {
            push @skip,"$rel (possible secret)"; next;
        }
        $data{$rel}=$body;
    }
    return (\%data,\@skip);
}
sub backup_file {
    my ($from,$to)=@_;
    die "unsafe" if -l $from || !-f $from || !-o $from || -e $to || -l $to;
    copy($from,$to) && chmod(0600,$to) && compare($from,$to)==0 or die "backup";
}
sub store_text {
    my ($dir,$name,$value)=@_;
    my ($f,$path)=tempfile('.ortak-XXXXXXXX',DIR=>$dir,UNLINK=>0);
    binmode $f,':raw';
    print {$f} $value or die "write";
    close $f or die "close";
    rename($path,"$dir/$name") or die "rename";
}
sub file_changes {
    my ($dir,$files)=@_;
    my @changes;
    for my $name (sort keys %$files) {
        my $path="$dir/$name";
        die "link" if -l $path || (-e $path && (!-f $path || !-o $path));
        if (-f $path && (-s $path)==length($files->{$name})) {
            open my $f,'<:raw',$path or die "read";
            my $bytes=do{local $/; <$f>}//'';
            next if $bytes eq $files->{$name};
        }
        push @changes,$name;
    }
    return \@changes;
}
# Avoid reinstalling plugins with the same name from different sources.
# The app supplies the bundled catalog. Never copy it from a different profile.
sub group_missing {
    my ($ids,$d)=@_;
    my (@bundle,@alt,@rest);
    for my $id (@$ids) {
        my ($name,$market)=split /\@/,$id,2;
        if ($market eq 'openai-bundled') { push @bundle,$id }
        elsif (grep { /^\Q$name\E\@/ } keys %{$d->{plugins}}) { push @alt,$id }
        else { push @rest,$id }
    }
    return (\@bundle,\@alt,\@rest);
}
sub git_market {
    my ($s,$key)=@_;
    return if $key=~/^openai-/ || $key!~/\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/;
    my $m=$s->{config}{marketplaces}{$key};
    return unless ref $m eq 'HASH' && ($m->{source_type}//'') eq 'git';
    my $source=$m->{source}//'';
    return unless $source=~m{\A(?:(?:https://github\.com/|git\@github\.com:|ssh://git\@github\.com/))?[a-zA-Z0-9][a-zA-Z0-9-]*/[A-Za-z0-9_][A-Za-z0-9_.-]*\z};
    my @args=($source);
    if (defined $m->{ref}) {
        my $ref=$m->{ref};
        return if $ref!~m{\A[A-Za-z0-9_][A-Za-z0-9_/.-]*\z} || $ref=~/\.\./;
        push @args,'--ref',$ref;
    }
    return if defined $m->{sparse_paths} && ref($m->{sparse_paths}) ne 'ARRAY';
    for my $p (@{$m->{sparse_paths}||[]}) {
        return if $p!~m{\A[a-zA-Z0-9_.][a-zA-Z0-9_/.-]*\z} || $p=~/\.\./;
        push @args,'--sparse',$p;
    }
    return \@args;
}
# CLI output may contain sensitive values. Report only a failure category and verified
# marketplace or plugin identifiers.
sub plugin_cmd {
    my ($dir,@args)=@_;
    local $ENV{CODEX_HOME}=$dir;
    local $ENV{GIT_TERMINAL_PROMPT}='0';
    local $SIG{ALRM}=sub{die "timeout\n"};
    my ($out,$err,$in,$pid,$code,$done,$reason);
    my ($raw,$errors)=('','');
    my $ok=eval {
        alarm 75;
        $err=Symbol::gensym();
        $pid=open3($in,$out,$err,$cli,'plugin',@args,'--json');
        close $in;
        my $reader=IO::Select->new($out,$err);
        while ($reader->count) {
            for my $fh ($reader->can_read()) {
                my $n=sysread($fh,my $chunk,8192);
                if (!$n) { $reader->remove($fh); next }
                if (fileno $fh == fileno $out) { $raw.=$chunk if length($raw)<524288 }
                else { $errors.=$chunk if length($errors)<32768 }
            }
        }
        waitpid($pid,0); $code=$?; $done=1;
        1;
    };
    alarm 0;
    if ($pid && !$done) {
        kill 'TERM',$pid;
        for (1..20) { last if waitpid($pid,WNOHANG)!=0; sleep 0.025 }
        if (waitpid($pid,WNOHANG)==0) { kill 'KILL',$pid; waitpid($pid,0) }
    }
    return (undef,'timeout or command failed to start') unless $ok;
    if ($code==0) {
        my $d=eval { decode_json($raw) };
        return ($d,undef) if ref($d) eq 'HASH';
        return (undef,'unverified Codex response');
    }
    my $msg=$errors.' '.$raw;
    $reason= $msg=~/reserved|built.?in|bundled/i ? 'app-managed marketplace' :
             $msg=~/permission denied|not authorized|forbidden|not allowed|policy|403\b/i ? 'access or organization policy' :
             $msg=~/authenticat|sign.?in|login|401\b/i ? 'sign-in or connection required' :
             $msg=~/not found|not configured|unknown marketplace|no such file|could not find|does not exist/i ? 'plugin or source not found' :
             $msg=~/network|resolve host|connect|timeout|timed out|certificate/i ? 'network or source connectivity' :
             $msg=~/unexpected argument|unrecognized subcommand/i ? 'unsupported command in this Codex version' :
             'Codex could not complete the installation';
    return (undef,$reason);
}
sub install_checked {
    my ($src,$dest,$list)=@_;
    my ($bundle,$alt,$other)=group_missing($list,$dest);
    my $dir=$dest->{dir};
    my %added;
    my $back=getcwd();
    my $tmp=tempdir(CLEANUP=>1,TMPDIR=>1);
    chdir $tmp or die "cwd";
    push @$other,@$bundle if -d "$dir/.tmp/bundled-marketplaces/openai-bundled";
    for my $id (@$other) {
        my ($name,$market)=split /\@/,$id,2;
        my $args=git_market($src,$market);
        my $orig=$dest->{config}{marketplaces}{$market};
        if ($args && $orig && !equal_value($args,scalar git_market($dest,$market))) {
            print "Kept existing source   $market\n";
            next;
        }
        if ($args && !$orig && !$added{$market}) {
            if ($mode eq 'yeni') {
                print "Approve this Git source with codex profiles sync-settings   $market\n";
                next;
            }
            print "Adding marketplace   $market\n";
            my ($market_res,$why)=plugin_cmd($dir,'marketplace','add',@$args);
            if (!$market_res || ($market_res->{marketplaceName}//'') ne $market) {
                print "Could not verify marketplace   $market   ",($why//'marketplace name mismatch'),"\n";
                next;
            }
            $added{$market}=1;
        }
        print "Installing with Codex   $id\n";
        my ($res,$error)=plugin_cmd($dir,'add',$id);
        if (!$res || ($res->{pluginId}//'') ne $id) {
            print "Could not verify installation   $id   ",($error//'plugin name mismatch'),"\n";
        }
    }
    chdir $back or die "cwd";
}
sub local_skills {
    my $root=shift;
    my @names;
    return [] if !-d "$root/skills" || -l "$root/skills";
    opendir my $dh,"$root/skills" or return [];
    for my $n (sort readdir $dh) {
        next unless $n=~/\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/;
        my $p="$root/skills/$n";
        push @names,$n if -d $p && -o $p && !-l $p && -f "$p/SKILL.md" && !-l "$p/SKILL.md";
    }
    return \@names;
}
sub missing_skills {
    my ($dir,$names)=@_;
    return [grep {
        my $p="$dir/skills/$_";
        !-l $p || (abs_path($p)//'') ne (abs_path("$home/.codex/skills/$_")//'')
    } @$names];
}
sub missing_plugins {
    my ($src,$dest)=@_;
    return [sort grep { $src->{plugins}{$_}{enabled} && !exists $dest->{plugins}{$_} } keys %{$src->{plugins}}];
}
sub compare_only {
    my ($s,$d,$v,$files,$skills)=@_;
    my $ed=edits($v,$d,1);
    my $plugins=missing_plugins($s,$d);
    my $fc=file_changes($d->{dir},$files);
    my $sc=missing_skills($d->{dir},$skills);
    my @other=sort grep { !exists $s->{plugins}{$_} } keys %{$d->{plugins}};
    print "\n$d->{email}   ·   ",display_path($d->{dir}),"\n";
    print "  Current approval   ",(ref $d->{config}{approval_policy}?'custom':tidy($d->{config}{approval_policy}//'default')),
        "    Permissions   ",tidy($d->{config}{default_permissions}//$d->{config}{sandbox_mode}//'default'),"\n";
    print "  Changed settings    ",(@$ed?join(', ',map { $_->{keyPath} } @$ed):'none'),"\n";
    my ($bundle,$alt,$other_missing)=group_missing($plugins,$d);
    print "  Missing plugins    ",(@$other_missing?join(', ',@$other_missing):'none'),"\n";
    if (@$bundle) {
        print "  Bundled plugin differences (",scalar(@$bundle),")    ",join(', ',map { (split /\@/,$_)[0] } @$bundle),"\n";
        print "  No bundled marketplace found. Skipping separate installation.\n" unless -d "$d->{dir}/.tmp/bundled-marketplaces/openai-bundled";
    }
    print "  Already installed from another source    ",join(', ',@$alt),"\n" if @$alt;
    for my $id (@$other_missing) {
        my $market=(split /\@/,$id)[1];
        my $git=git_market($s,$market);
        print "  Git marketplace requiring approval    $market   $git->[0]\n" if $git && !$d->{config}{marketplaces}{$market};
    }
    print "  Only on target, kept    ",join(', ',@other),"\n" if @other;
    print "  Files    ",join(', ',@$fc),"\n" if @$fc;
    print "  Personal skills    ",join(', ',@$sc),"\n" if @$sc;
    if (!equal_value($s->{config}{mcp_servers},$d->{config}{mcp_servers})) {
        print "  MCP servers differ. Each profile keeps its own connections.\n";
    }
    print "  Unverified plugins on target    ",join(', ',@{$d->{unknown}}),"\n" if @{$d->{unknown}};
    print "  Could not verify the full plugin list.\n" unless $s->{plugin_ok} && $d->{plugin_ok};
    my @diff;
    for my $id (sort keys %{$s->{plugins}}) {
        next unless exists $d->{plugins}{$id};
        my ($a,$b)=($s->{plugins}{$id},$d->{plugins}{$id});
        push @diff,$id if !equal_value($a->{enabled},$b->{enabled}) || ($a->{version} && $b->{version} && $a->{version} ne $b->{version});
    }
    print "  Different version or activation state    ",join(', ',@diff),"\n" if @diff;
    return scalar(@$ed)+scalar(@$plugins)+scalar(@$fc)+scalar(@$sc)+scalar(@diff)+(!$d->{plugin_ok}||!$s->{plugin_ok}?1:0);
}
sub update_profile {
    my ($main,$dest,$vals,$files,$skills,$base)=@_;
    my $dir=$dest->{dir};
    my $current=profile_data($dir);
    die "stale" unless $current && $current->{version} eq $dest->{version} && $current->{email} eq $dest->{email};
    my $changes=edits($vals,$current,0);
    my $needed=missing_plugins($main,$current);
    my $fc=file_changes($dir,$files);
    my $sc=missing_skills($dir,$skills);
    my $any=@{edits($vals,$current,1)} || @$fc || @$sc || @$needed;
    if ($any) {
        my $root="$base/ayar-yedekleri";
        safe_dir($root);
        my $save=tempdir(strftime('%Y%m%d-%H%M%S',localtime).'-'.basename($dir).'-XXXXXXXX',DIR=>$root,CLEANUP=>0);
        print "Settings backup   ",display_path($save),"\n";
        if (-e "$dir/config.toml") { backup_file("$dir/config.toml","$save/config.toml") }
        else { store_text($save,'CONFIG_YOK.txt',"") }
        for my $name (@$fc) {
            next unless -f "$dir/$name";
            safe_dir("$save/rules") if $name=~m{^rules/};
            backup_file("$dir/$name","$save/$name");
        }
        store_text($save,'profil.txt',"$dir\n".join("\n",@$fc,map {"skills/$_"} @$sc)."\n");
        die "config" unless write_options($current,$changes);
        for my $name (@$fc) {
            safe_dir("$dir/rules") if $name=~m{^rules/};
            store_text($dir,$name,$files->{$name});
        }
        if (@$sc) {
            safe_dir("$dir/skills");
            for my $name (@$sc) {
                my $to="$dir/skills/$name";
                if (-l $to || -e $to || !symlink("$home/.codex/skills/$name",$to)) {
                    print "Kept existing skill   $name\n";
                }
            }
        }
        install_checked($main,$current,$needed) if @$needed;
        $current=profile_data($dir);
        die "reread" unless $current && $current->{email} eq $dest->{email};
        my @enable=grep { $_->{keyPath} eq 'plugins' } @{edits($vals,$current,1)};
        die "enable" unless write_options($current,\@enable);
    }
    my $after=profile_data($dir);
    die "verify" unless $after && $after->{email} eq $dest->{email};
    my $left=compare_only($main,$after,$vals,$files,$skills);
    print $left ? "Differences remain. Run codex profiles compare.\n" : "Selected local settings verified.\n";
    return !$left;
}
sub settings {
    my ($mode,@requested)=@_;
    chdir $home or fail('Could not open your home directory.');
    my $base="$home/.codex-hesaplar";
    my $pref="$base/ayar-sablonu";
    my $auto=$mode eq 'yeni';
    my $dry=$mode eq 'fark';
    return 0 if $auto && !-f $pref;
    fail('Cannot safely access the settings folder.') if -l $base || -l $pref;
    my $lck;
    if (!$dry) {
        safe_dir($base);
        fail('The settings lock is unavailable.') if -l "$base/ayar.lock";
        sysopen($lck,"$base/ayar.lock",O_RDWR|O_CREAT,0600) or fail('Cannot open the settings lock.');
        flock($lck,LOCK_EX|LOCK_NB) or fail('Another terminal is syncing settings.');
    }
    print "Comparing local settings and plugins…\n";
    my $s=profile_data("$home/.codex");
    fail('Cannot read the primary profile. Check your Codex version and sign in to ~/.codex.') unless $s;
    my $v=scrub_settings($s);
    my ($files,$skip)=local_files($s->{dir});
    my $skills=local_skills($s->{dir});
    my $sig=sha256_hex($canon->encode([$s->{email},$v,$s->{plugins},$skills,{map {$_=>sha256_hex($files->{$_})} keys %$files}]));
    if ($auto) {
        open my $h,'<',$pref or fail('Cannot read the sync preference.');
        my $seen=<$h>//''; chomp $seen;
        fail('Primary settings changed. Run codex profiles sync-settings to apply them to new accounts.') if $seen ne $sig;
    }
    my @plugins=sort grep { $s->{plugins}{$_}{enabled} } keys %{$s->{plugins}};
    print "Primary profile   $s->{email}   (~/.codex)\n";
    print "Enabled plugins   ",(@plugins?join(', ',@plugins):'none'),"\n";
    print "Enabled but unverified plugins in primary profile   ",join(', ',@{$s->{unknown}}),"\n" if @{$s->{unknown}};
    print "The primary plugin list may be incomplete.\n" unless $s->{plugin_ok};
    print "Approval   ",(ref $v->{approval_policy}?'custom':tidy($v->{approval_policy}//'default')),
        "    Permissions   ",tidy($v->{default_permissions}//$v->{sandbox_mode}//'default'),"\n";
    print "Projects with trust settings   ",scalar(keys %{$v->{projects}||{}}),"\n";
    print "Rules and instructions   ",join(', ',sort keys %$files),"\n" if keys %$files;
    print "Skill folders to share   ",join(', ',@$skills),"\n" if @$skills;
    print "Files excluded for safety   ",join(', ',@$skip),"\n" if @$skip;
    my @dest;
    for my $dir (@requested) {
        next if $dir eq "$home/.codex";
        my $d=profile_data($dir);
        if (!$d) { print "Unavailable or signed out of ChatGPT   ",display_path($dir),"\n"; next }
        push @dest,$d;
        compare_only($s,$d,$v,$files,$skills);
    }
    print "Connections, OAuth sessions, API keys and organization permissions stay separate.\n";
    if ($dry) {
        print "Automatic sync for new accounts    ";
        if (-f $pref && open(my $savedpref,'<',$pref)) {
            my $current=<$savedpref>//''; chomp $current;
            print $current eq $sig ? "on\n" : "primary profile changed, run codex profiles sync-settings\n";
        } else { print "off\n" }
        return 0;
    }
    if (!$auto) {
        print "\nThis applies the primary model, workspace, project trust, permissions and plugin choices.\n";
        print "Unset model and permission choices may reset to their defaults on the target.\n";
        print "ShellRoster backs up the target settings before copying the listed rule files.\n";
        print "Changes to shared skill folders affect every linked profile.\n";
        print "ShellRoster links personal skills. Codex installs missing plugins.\n";
        print "New accounts will also receive these settings.\n";
        print "Apply these settings?   Y + Enter to confirm   Enter to cancel   ";
        my $answer=<STDIN>//'';
        if ($answer!~/^\s*[Yy]\s*$/) { print "Canceled.\n"; return 0 }
    }
    my $issue=0; my $accepted=0;
    for my $d (@dest) {
        print "\nApplying to   $d->{email}\n";
        my $done=eval { update_profile($s,$d,$v,$files,$skills,$base) };
        if ($@) {
            print "Could not finish updating this profile. Keep the backup and run codex profiles compare.\n";
        }
        $accepted++ unless $@;
        $issue++ unless $done;
    }
    if (!$auto && ($accepted || !@requested)) {
        store_text($base,'ayar-sablonu',"$sig\n");
        print "Automatic settings sync is on for new accounts.\n";
        print "Check missing plugins and connection permissions in each account.\n" if $issue;
    } elsif (!@dest) { print "No eligible second profile found.\n"; $issue++ }
    return $issue ? 1 : 0;
}
# Diagnostics show aggregate counts, excluding account identifiers and project data.

sub diagnostics {
    print "ShellRoster 5.5    Local diagnostics\n";
    collect();
    my $main;
    for my $i (0..$#homes) {
        my $n=$i+1;
        print "\nProfile $n\n";
        if (!defined $emails[$i]) { print "  Signed out or unavailable.\n"; next }
        my $count=grep { $_->{i}==$i } @rows;
        my $h=$counts[$i]||{};
        my $unseen=0;
        $unseen+=$h->{$_} for grep { !/^\+/ } keys %$h;
        print "  Listed conversations    $count\n";
        print "  Compressed    ",($h->{'+compressed'}//0),"    Dual ID    ",($h->{'+dual_ids'}//0),"\n";
        print "  Recovered from the legacy filter    ",($h->{'+legacy_omitted'}//0),"\n";
        print "  Skipped records    $unseen\n";
        print "    $_    $h->{$_}\n" for sort grep { !/^\+/ } keys %$h;
        chdir $home or fail('Could not open your home directory.');
        my $d=profile_data($homes[$i]);
        if (!$d) { print "  Cannot read plugin information.\n"; next }
        $main=$d if !$i;
        print "  Enabled plugins    ",scalar(grep { $_->{enabled} } values %{$d->{plugins}}),"\n";
        print "  The plugin list may be incomplete.\n" unless $d->{plugin_ok};
        my ($files,$skip)=local_files($d->{dir});
        my ($rule)=grep { m{^rules/default\.rules} } @$skip;
        my $label=$rule || (exists $files->{'rules/default.rules'} ? 'readable' : 'none');
        print "  Default rules    $label\n";
        if (!$i) {
            my @markets=keys %{$d->{config}{marketplaces}||{}};
            print "  Configured marketplaces    ",scalar(@markets),"\n";

        } elsif ($main) {
            my $miss=missing_plugins($main,$d);
            my ($bundle,$alt,$other)=group_missing($miss,$d);
            print "  Missing on this profile    ",scalar(@$miss),"    Bundled    ",scalar(@$bundle),
                "    Same name, different source    ",scalar(@$alt),"    Other    ",scalar(@$other),"\n";
            print "  Bundled marketplace directory    ",(-d "$d->{dir}/.tmp/bundled-marketplaces/openai-bundled" ? 'present' : 'missing'),"\n";
            my $same=equal_value($main->{config}{mcp_servers},$d->{config}{mcp_servers});
            print "  MCP settings    ",($same?'match':'differ'),"\n";
        }
    }
    print "\nTotal listed    ",scalar(@rows),"    Skipped    $skipped\n";
    return 0;
}
# Read only allowed preferences from the primary user layer.
# Keep credentials, providers, MCP and workspace identities separate.
sub inline_toml {
    my ($v,$depth)=@_;
    die "depth" if $depth>12 || !defined $v;
    if (ref($v) eq 'HASH') {
        return '{'.join(',',map {$canon->encode($_).'='.inline_toml($v->{$_},$depth+1)} sort keys %$v).'}';
    }
    if (ref($v) eq 'ARRAY') {
        return '['.join(',',map { inline_toml($_,$depth+1) } @$v).']';
    }
    die "kind" if ref($v) && ref($v) ne 'JSON::PP::Boolean';
    return $canon->encode($v);
}
# Run the local Python helper only while this terminal has Codex open.
my $native_session=($mode eq 'yerel53');
sub terminal53 {
    my ($config,@args)=@_;
    my @opts=@$config;
    my $py=delete($ENV{CODEX_MENU_PYTHON})//'';
    my $pycode=<<'YERELPY';
# Use a private Unix socket for a single terminal session.
# Forward all other requests and responses unchanged.
import asyncio, base64, contextlib, hashlib, json, os, signal, struct, sys, tempfile

LIMIT = 128 * 1024 * 1024

def history_request(data):
    if b'"thread/list"' not in data and b'"thread/search"' not in data:
        return data
    msg = json.loads(data)
    if not isinstance(msg, dict) or 'id' not in msg:
        return data
    if msg.get('method') not in ('thread/list', 'thread/search'):
        return data
    p = msg.get('params')
    if not isinstance(p, dict):
        return data
    p['currentAccountOnly'] = False
    if msg['method'] == 'thread/list':
        p['useStateDbOnly'] = False
    sources = p.get('sourceKinds')
    if not sources or (isinstance(sources, list) and 'cli' in sources and 'vscode' in sources):
        p['sourceKinds'] = list(dict.fromkeys((sources or ['cli','vscode']) + ['appServer','unknown']))
    return json.dumps(msg, separators=(',',':'), ensure_ascii=False).encode('utf-8')

async def get_header(reader):
    lines = []
    size = 0
    while True:
        raw = await reader.readuntil(b'\r\n')
        size += len(raw)
        if size > 16384:
            raise ValueError()
        if raw == b'\r\n':
            break
        lines.append(raw[:-2])
    if not lines or not lines[0].startswith(b'GET ') or not lines[0].endswith(b' HTTP/1.1'):
        raise ValueError()
    h = {}
    for line in lines[1:]:
        k, v = line.split(b':', 1)
        h[k.lower()] = v.strip()
    key = h.get(b'sec-websocket-key', b'')
    if (b'origin' in h or h.get(b'upgrade',b'').lower()!=b'websocket'
            or b'upgrade' not in h.get(b'connection',b'').lower()
            or h.get(b'sec-websocket-version')!=b'13'
            or len(base64.b64decode(key,validate=True))!=16):
        raise ValueError()
    # RFC 6455 handshake. Codex manages authentication for the selected account.
    magic = b'258EAFA5-E914-47DA-95CA-C5AB0DC85B11'
    return base64.b64encode(hashlib.sha1(key + magic).digest())

async def emit(writer, opcode, data):
    n = len(data)
    size = bytes([n]) if n<126 else (b'\x7e'+struct.pack('!H',n) if n<65536 else b'\x7f'+struct.pack('!Q',n))
    writer.write(bytes([128|opcode]) + size)
    writer.write(data)
    await writer.drain()

async def inbound(reader, writer, pipe):
    pieces = None
    while True:
        a,b = await reader.readexactly(2)
        op = a & 15
        if a & 112 or not b & 128:
            raise ValueError()
        n = b & 127
        if n == 126:
            n = struct.unpack('!H',await reader.readexactly(2))[0]
        elif n == 127:
            n = struct.unpack('!Q',await reader.readexactly(8))[0]
        if n > LIMIT or (op>=8 and (n>125 or not a & 128)):
            raise ValueError()
        key = await reader.readexactly(4)
        buf = bytearray(await reader.readexactly(n))
        for off in range(4):
            k = key[off]
            buf[off::4] = buf[off::4].translate(bytes(v ^ k for v in range(256)))
        if op == 8:
            await emit(writer,8,buf)
            return
        if op == 9:
            await emit(writer,10,buf)
            continue
        if op == 10:
            continue
        if op in (1,2) and pieces is None:
            pieces = buf
        elif op == 0 and pieces is not None and len(pieces)+n<=LIMIT:
            pieces.extend(buf)
        else:
            raise ValueError()
        if not a & 128:
            continue
        data = bytes(pieces).strip()
        pieces = None
        if not data:
            continue
        if b'\n' in data or b'\r' in data:
            data = json.dumps(json.loads(data),separators=(',',':')).encode()
        pipe.write(history_request(data)+b'\n')
        await pipe.drain()

async def outbound(pipe,writer):
    while True:
        data = await pipe.readline()
        if not data:
            return
        data = data.rstrip(b'\r\n')
        if data:
            await emit(writer,1,data)

async def stop_proc(proc):
    if proc is None or proc.returncode is not None:
        return
    if proc.stdin:
        proc.stdin.close()
    for step in [None,signal.SIGTERM,signal.SIGKILL]:
        if step:
            with contextlib.suppress(ProcessLookupError):
                proc.send_signal(step)
        try:
            await asyncio.wait_for(proc.wait(),2)
            return
        except asyncio.TimeoutError:
            pass

async def bridge(reader, writer, cmd):
    proc = None
    tasks = []
    try:
        reply = await asyncio.wait_for(get_header(reader),8)
        proc = await asyncio.create_subprocess_exec(*cmd,stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.PIPE,stderr=asyncio.subprocess.DEVNULL,
                limit=LIMIT, start_new_session=True)
        writer.write(b'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n'
                     b'Connection: Upgrade\r\nSec-WebSocket-Accept: '+reply+b'\r\n\r\n')
        await writer.drain()
        tasks = [asyncio.create_task(inbound(reader,writer,proc.stdin)),
                 asyncio.create_task(outbound(proc.stdout,writer))]
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    except (ValueError, OSError, asyncio.TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError):
        pass
    finally:
        for t in tasks:
            t.cancel()
        await asyncio.gather(*tasks,return_exceptions=True)
        writer.close()
        await stop_proc(proc)

def default(cli, config, args):
    print("Shared /resume is unavailable. Starting standard Codex. Use codex profiles history to see both profiles.",file=sys.stderr,flush=True)
    os.execvp(cli,[cli,'--no-daemon',*config,*args])

async def run(cli, config, args):
    os.umask(0o077)
    cmd = [cli, 'app-server', '--stdio', *config]
    sessions = set()
    connected = False
    ui = None
    server = None
    def connect(reader,writer):
        nonlocal connected
        connected = True
        task = asyncio.create_task(bridge(reader,writer,cmd))
        sessions.add(task)
        task.add_done_callback(sessions.discard)
    loop = asyncio.get_running_loop()
    # Let the foreground Codex process handle Ctrl+C.
    def shutdown():
        if ui is not None and ui.returncode is None:
            with contextlib.suppress(ProcessLookupError):
                ui.terminate()
    loop.add_signal_handler(signal.SIGINT,lambda: None)
    for sig in (signal.SIGHUP,signal.SIGTERM,signal.SIGQUIT):
        loop.add_signal_handler(sig,shutdown)
    try:
        with tempfile.TemporaryDirectory(dir='/tmp',prefix='shellroster-') as private:
            address = os.path.join(private,'menu.sock')
            os.chmod(private,0o700)
            server = await asyncio.start_unix_server(connect, path=address)
            os.chmod(address,0o600)
            try:
                ui = await asyncio.create_subprocess_exec(cli,'--remote','unix://'+address,
                        '--cd',os.getcwd(),*args)
                code = await ui.wait()
            finally:
                server.close()
                await server.wait_closed()
                shutdown()
                live = list(sessions)
                for t in live:
                    t.cancel()
                await asyncio.gather(*live,return_exceptions=True)
        if not connected and code>0:
            return None
        if code>0:
            print('Codex exited with an error. Try codex profiles plain or codex profiles history.', file=sys.stderr)
        return code if code>=0 else 128-code
    except (OSError,NotImplementedError):
        if ui is None:
            return None
        return 1

if __name__ == '__main__':
    cli, n = sys.argv[1], int(sys.argv[2])
    config, args = sys.argv[3:3+n], sys.argv[3+n:]
    try:
        result = asyncio.run(run(cli,config,args))
    except KeyboardInterrupt:
        sys.exit(130)
    if result is None:
        default(cli,config,args)
    sys.exit(result)
YERELPY
    if ($py=~m{^/} && -f $py && -x $py) {
        exec {$py} $py,'-I','-c',encode('UTF-8',$pycode),$cli,scalar(@opts),@opts,@args
            or fail('Could not start the local connection. Try codex profiles plain.');
    }
    print STDERR "Python 3.9 or later is unavailable. Starting standard Codex. Use codex profiles history for shared history.\n";
    exec {$cli} $cli,'--no-daemon',@opts,@args or fail('Could not launch Codex.');
}

sub live_launch {
    my ($profile,@args)=@_;
    my $a="$home/.codex";
    my @extra;
    my $use={};
    if (-s "$a/config.toml") {
        chdir $home or fail('Cannot open your home directory.');
        my $cfg=server($a,undef,sub { my $rpc=shift; return read_layer($rpc,$a)->{config} });
        chdir $work or fail('Cannot return to the project directory.');
        fail('Cannot read primary settings. Run codex profiles status.') unless ref($cfg) eq 'HASH';
        my %plugins;
        for my $id (keys %{$cfg->{plugins}||{}}) {
            next unless $id=~/\A[A-Za-z0-9_.-]+\@[A-Za-z0-9_.-]+\z/;
            my $p=$cfg->{plugins}{$id};
            next unless ref($p) eq 'HASH' && ref($p->{enabled}) eq 'JSON::PP::Boolean';
            $plugins{$id}={enabled=>$p->{enabled}};
        }
        $use=scrub_settings({config=>$cfg,plugins=>\%plugins});
    }
    # When the working directory is the home directory, avoid loading the primary config
    # again as a trusted project layer.
    $use->{projects}{decode('UTF-8',$home)}={trust_level=>'untrusted'};
    if (abs_path($work) eq abs_path($home)) {
        print "Home directory trust is off for this session. Project trust settings are unchanged.\n";
    }
    for my $key (sort keys %$use) {
            my $val=eval { inline_toml($use->{$key},0) };
            fail('Could not safely read shared settings. Check the primary profile.') if !defined($val) ||
                $val=~/(?:\bsk-[\w-]{16,}|Bearer\s+\S+|PRIVATE KEY|(?:password|secret|access_token|api_key|authorization)["']?\s*[:=])/i;
            push @extra,'-c',"$key=$val";
        }
    fail('Shared settings exceed the command line length limit.') if length(join('',@extra))>96000;
    $ENV{CODEX_HOME}=$profile;
    $ENV{CODEX_SQLITE_HOME}=$a;
    terminal53(['-c','sqlite_home='.toml_path($a),@extra],@args) if $native_session;
    exec {$cli} $cli,'--no-daemon','-c','sqlite_home='.toml_path($a),@extra,@args or fail('Could not launch Codex.');
}
# Read shared history through the selected profile. Keep the creator metadata intact.

sub text_key {
    my $v=lc(shift//'');
    $v=~s/\x{307}//g;
    $v=~tr/ı/i/;
    return $v;
}
sub joint_record {
    my ($thread,$profile)=@_;
    return unless ref($thread) eq 'HASH' && !$thread->{ephemeral}
        && !$thread->{attachedToThreadId} && !$thread->{archived};
    my $id=$thread->{id}//'';
    return unless $id=~/\A$uuid\z/ && defined($thread->{path}) && !ref($thread->{path});
    my $file=encode('UTF-8',$thread->{path});
    my $main="$home/.codex";
    my $real=abs_path("$main/sessions");
    return unless defined($real) && !-l "$main/sessions";
    # The history list and thread/read may use different aliases for the same file.
    # Validate their canonical location, including compressed thread files.
    my $rel;
    my @dirs=("$main/sessions","$profile/sessions",$real);
    # Require both a valid sharing receipt and a link to the correct destination.

    my $base_dir="$home/.codex-hesaplar";
    if ($file=~m{\A\Q$home\E/(\.codex-2|\.codex-hesaplar/([0-9]+))/sessions/}) {
        my ($alias,$num)=("$home/$1",$2//'2');
        my $receipt="$base_dir/ortak-v5/profil-$num.json";
        if (-d $alias && -o $alias && !-l $alias && !-l $base_dir && !-l "$base_dir/ortak-v5"
             && -f $receipt && -o $receipt && !-l $receipt && -l "$alias/sessions"
             && (readlink("$alias/sessions")//'') eq "$main/sessions") {
            push @dirs,"$alias/sessions";
        }
    }
    for my $dir (@dirs) {
        next unless index($file,"$dir/")==0;
        return unless (abs_path($dir)//'') eq $real;
        $rel=substr($file,length($dir)+1);
        last;
    }
    return unless defined($rel) && $rel!~m{(?:^|/)\.{1,2}(?:/|$)|[\x00-\x1f\x7f]}
        && $rel=~m{\A(?:[A-Za-z0-9_-]+/){0,5}rollout-[A-Za-z0-9._:+{} -]+\.jsonl(?:\.zst)?\z};
    $rel=~s/\.zst\z//;
    my $base="$real/$rel";
    my $found;
    for my $path ($base,"$base.zst") {
        return if -l $path;
        next unless -e $path;
        return unless -f $path && -o $path && -r $path && (abs_path($path)//'') eq $path;
        $found=1;
    }
    return $found ? $base : undef;
}
sub joint_data {
    my ($profile)=@_;
    my $main="$home/.codex";
    my $account='';
    chdir '/' or fail('Cannot open the working directory to list history.');
    my $result=server($profile,$main,sub {
        my ($ask,$email)=@_;
        $account=$email;
        my (@found,%known,%seen);
        my %bad;
        my $cursor;
        # Combine filesystem and index results by thread ID so older names and new records
        # can both be discovered.
        for my $indexed (0,1) {
          $cursor=undef;
          %seen=();
          my $success=eval {
           while (1) {
            my $args={currentAccountOnly=>JSON::PP::false,
                sourceKinds=>[qw(cli vscode appServer unknown)],
                useStateDbOnly=>$indexed ? JSON::PP::true : JSON::PP::false};
            $args->{cursor}=$cursor if defined $cursor;
            my $res=page($ask,$args);
            die "list" unless ref($res->{data}) eq 'ARRAY';
            for my $t (@{$res->{data}}) {
                next unless ref($t) eq 'HASH';
                next if $t->{attachedToThreadId} || $t->{ephemeral} || $t->{archived};
                my $file=joint_record($t,$profile);
                if (!$file) { $bad{lc($t->{id}//'')}=1; next }
                my $id=$t->{id};
                next if $known{lc $id}++;
                my $title=tidy($t->{name}) || tidy($t->{preview}) || 'Untitled conversation';
                my $dir=$t->{cwd}//'';
                my $folder=tidy($dir);
                my $project=length($folder) ? basename($folder) : '—';
                my $epoch=$t->{updatedAt}//$t->{createdAt}//0;
                $epoch=0 unless $epoch=~/\A\d{1,11}\z/;
                my $date=$epoch ? strftime('%d %b %y %H:%M',localtime($epoch)) : '—';
                my $search=text_key("$title $folder $id ".tidy($t->{preview}));
                push @found,{id=>$id,dir=>$dir,folder=>$folder,file=>$file,title=>$title,
                             project=>$project,epoch=>$epoch,date=>$date,search=>$search};
            }
            $cursor=$res->{nextCursor};
            last if !defined($cursor) || $cursor eq '';
            die "cursor" if ref($cursor) || $seen{$cursor}++ || keys(%seen)>1000;
           }
           1;
          };
          die "list" if !$success && !$indexed;
        }
        @found=sort {$b->{epoch}<=>$a->{epoch} || $a->{id} cmp $b->{id}} @found;
        my $ignored=grep { !$known{$_} } keys %bad;
        return {rows=>\@found,ignored=>$ignored,email=>$email};
    });
    chdir $work or fail('Cannot return to the project directory.');
    fail('Cannot verify this ChatGPT account. Refresh accounts and try again.') unless length $account;
    return $result // {rows=>[],email=>$account,warning=>'Cannot read history. Press Esc to exit and try again.'};
}
sub joint_screen {
    my ($data)=@_;
    fail('Make the terminal at least 34 columns wide and 10 rows tall.') if $lines<10 || $cols<34;
    $saved->getattr(0);
    my $raw=POSIX::Termios->new;
    $raw->getattr(0);
    $raw->setlflag($raw->getlflag & ~(ICANON|ECHO));
    $raw->setcc(VMIN,1); $raw->setcc(VTIME,0);
    $screen=1;
    $raw->setattr(0,TCSANOW);
    print "\e[?1049h\e[?25l\e[2J";
    my ($q,$pos,$first)=('',0,0);
    my $head=exists($ENV{NO_COLOR}) ? "\e[1m" : "\e[1;36m";
    my $dim="\e[2m";
    my $new={new=>1,title=>'New conversation',folder=>display_path($work)};
    my $size=$lines-8;
    my $count=scalar @{$data->{rows}};
    my $warning=$data->{warning}//($data->{ignored}?"Unverified records   $data->{ignored}":'');
    while (1) {
        my @words=split ' ',text_key($q);
        my @view;
        for my $t (@{$data->{rows}}) {
            next if grep { index($t->{search},$_)<0 } @words;
            push @view,$t;
        }
        my $matched=scalar @view;
        unshift @view,$new unless @words;
        my $n=scalar @view;
        $pos=0 if $pos>=$n;
        $first=$pos if $pos<$first;
        $first=$pos-$size+1 if $pos>=$first+$size;
        my $end=$first+$size-1;
        $end=$n-1 if $end>=$n;
        my $now=$view[$pos];
        my $frame="\e[H".line('SHARED HISTORY   ·   '.(@words?"$matched/$count":"$count").' threads',$head)
            .line("Account   $data->{email}","\e[1m")
            .line('Search   '.(length($q)?$q:'Title or project'),length($q)?'':$dim);
        for my $i ($first..$end) {
            my $r=$view[$i];
            my $date=$r->{new}?'':$cols>=66?"$r->{date}  ":$cols>=46?substr($r->{date}//'',0,6).'  ':'';
            my $text=$r->{new} ? 'New conversation' : $date.crop($r->{project},int($cols/4)).'  ·  '.$r->{title};
            $frame.=line(($i==$pos?'❯ ':'  ').$text,$i==$pos?"\e[1;7m":'');
        }
        if ($now) {
            my $detail=$now->{new} ? 'Start in this folder' : $now->{title};
            $frame.=line($detail,$head).line("Folder  $now->{folder}",$dim);
        } else {
            $frame.=line('No matches.').line('Press Ctrl+U to clear the search.',$dim);
        }
        $frame.=line($warning || 'This conversation will use the selected account.',$warning ? "\e[1;33m" : $dim);
        $frame.=line($cols>=66 ? '↑↓ Select   Enter Open   Esc Exit   ←→ Page   Ctrl+U Clear' : '↑↓ Select  Enter Open  Esc Exit');
        print $frame,"\e[J";
        my $k=key();
        if ($k eq 'ESC' || $k eq 'QUIT') { restore(); exit 0 }
        if ($k eq 'UP' || $k eq 'DOWN') {
            $pos=($pos+$n+($k eq 'UP' ? -1 : 1))%$n if $n;
            next;
        }
        if ($k eq 'PREV' || $k eq 'HOME') {
            $pos-=$size; $pos=0 if $pos<0 || $k eq 'HOME'; next;
        }
        if ($k eq 'NEXT' || $k eq 'END') {
            $pos+=$size; $pos=$n-1 if $pos>=$n || $k eq 'END'; $pos=0 unless $n; next;
        }
        if ($k eq 'ENTER') { next unless $now; restore(); return $now }
        if ($k eq 'CLEAR') { $q='' }
        elsif ($k eq 'BACK') { chop $q }
        elsif (length($k)==1 && length($q)<96) { $q.=$k }
        else { next }
        $pos=$first=0;
    }
}
sub joint_busy {
    my $id=shift;
    my $lock="$home/.codex/thread-writer-locks/$id.lock";
    return unless -e $lock || -l $lock;
    fail('Cannot verify the conversation lock.') if -l $lock || !-f $lock || !-o $lock;
    open my $f,'<',$lock or fail('Cannot read the conversation lock.');
    flock($f,LOCK_SH|LOCK_NB) or fail('This conversation is open in another terminal. Close it there with /exit first.');
}
sub joint_start {
    my ($profile)=@_;
    my $main="$home/.codex";
    my $active="$home/.codex-hesaplar/ortak-v5/aktif";
    fail('Sharing is off. Run codex profiles status.') unless -f $active && !-l $active;
    print "Reading shared history…\r";
    my $data=joint_data($profile);
    print "\e[2K\r";
    my $item=joint_screen($data);
    my @args;
    fail('Sharing changed. Reopen the menu.') unless -f $active && !-l $active;
    if (!$item->{new}) { joint_busy($item->{id}) }
    chdir '/' or fail('Cannot verify the account.');
    my $valid=server($profile,$main,sub {
        my ($rpc,$email)=@_;
        return 0 unless $email eq $data->{email};
        return 1 if $item->{new};
        my $t=$rpc->('thread/read',{threadId=>$item->{id},includeTurns=>JSON::PP::false})->{thread};
        return 0 unless ref($t) eq 'HASH' && ($t->{id}//'') eq $item->{id};
        return 0 unless (joint_record($t,$profile)//'') eq $item->{file};
        return 0 if defined($t->{cwd}) && $t->{cwd} ne $item->{dir};
        return 1;
    });
    chdir $work or fail('Cannot return to the working directory.');
    fail('Cannot verify the account or conversation. Records are unchanged. Reopen the menu.') unless $valid;
    if (!$item->{new}) {
        joint_busy($item->{id});
        @args=('resume',$item->{id});
        my $dir=encode('UTF-8',$item->{dir});
        if (length $dir) {
            fail('Project folder not found. Check the saved path.')
                unless $dir=~m{\A/} && $dir!~/[\x00-\x1f\x7f]/ && -d $dir && -x $dir;
            push @args,'-C',$dir if (abs_path($dir)//'') ne (abs_path($work)//'');
        }
    }
    $mode='v5';
    if ($profile eq $main) {
        $ENV{CODEX_HOME}=$main;
        exec {$cli} $cli,'--no-daemon',@args or fail('Could not launch Codex.');
    }
    live_launch($profile,@args);
}
if ($native_session) {
    my $profile=shift @homes;
    $mode='v5';
    if ($profile eq "$home/.codex") {
        $ENV{CODEX_HOME}=$profile;
        terminal53([], @homes);
    }
    live_launch($profile,@homes);
}
if ($mode eq 'sec52') { joint_start(@homes) }

if ($mode eq 'v5') { live_launch(@homes) }
if ($mode eq 'tani') { exit diagnostics() }
if ($mode ne 'ortak') { exit settings($mode,@homes) }

my $lock;
sub check_busy {
    my $id=shift;
    for my $d (@homes) {
        my $path="$d/thread-writer-locks/$id.lock";
        next if !-e $path && !-l $path;
        fail('Cannot check the conversation lock.') if -l $path || !-f $path || -l "$d/thread-writer-locks";
        open my $f,'<',$path or fail('Cannot check the conversation lock.');
        flock($f,LOCK_SH|LOCK_NB) or fail('This conversation is open in another terminal. Close it there with /exit first.');
    }
}
sub reserve {
    my $id=shift;
    my $parent="$home/.codex-hesaplar";
    for my $dir ($parent,"$parent/kilitler") {
        mkdir $dir,0700 unless -e $dir;
        fail('Cannot create the local lock directory.') unless -d $dir && !-l $dir && -o $dir;
    }
    my $path="$parent/kilitler/$id.lock";
    fail('Invalid shared lock.') if -l $path || (-e $path && (!-f $path || !-o $path));
    sysopen($lock,$path,O_RDWR|O_CREAT,0600) or fail('Cannot open shared lock.');
    flock($lock,LOCK_EX|LOCK_NB) or fail('This conversation is open in another terminal. Close it there with /exit first.');
    check_busy($id);
}
sub verify {
    my ($i,$other,$t)=@_;
    my $profile=$homes[$i];
    my $dir=$homes[$t->{i}];
    return server($profile,$other,sub {
        my ($rpc,$email)=@_;
        return 0 unless $email eq $emails[$i];
        my $p=page($rpc,{includedThreadIds=>[$t->{id}],useStateDbOnly=>JSON::PP::true});
        return 0 unless ref($p->{data}) eq 'ARRAY' && @{$p->{data}}==1;
        my $found=$p->{data}[0];
        return 0 unless ($found->{id}//'') eq $t->{id} && (session_path($found,$dir)//'') eq $t->{file};
        my $thread=$rpc->('thread/read',{threadId=>$t->{id},includeTurns=>JSON::PP::false})->{thread};
        return 0 unless ref($thread) eq 'HASH' && ($thread->{id}//'') eq $t->{id};
        return (session_path($thread,$dir)//'') eq $t->{file};
    });
}
print "Reading shared history…\r";
collect();
print "\e[2K\r";
$selected=choose();
my $owner=$selected->{i};
my $id=$selected->{id};
my $origin=$homes[$owner];
my $profile=$homes[$target];
reserve($id);
fail('The profile directory changed. Operation stopped.') unless regular_home($origin) && regular_home($profile);
my @args=('resume');
if ($owner!=$target) {
    for my $r (@rows) {
        fail('Two files have this conversation ID. Open it from the original profile.') if $r->{id} eq $id && $r->{file} ne $selected->{file};
    }
    local $ENV{CODEX_HOME}=$profile;
    open my $check,'-|',$cli,'resume','--help' or fail('Cannot verify the Codex version.');
    my $help=do { local $/; <$check> };
    close $check;
    fail('This CLI lacks --no-daemon. Update Codex CLI.') unless ($help//'')=~/--no-daemon\b/;
    push @args,'--no-daemon','-c','sqlite_home='.toml_path($origin);
}
chdir $home or fail('Could not open your home directory.');
print "Verifying account and conversation…\r";
fail('Cannot verify this conversation. Try codex resume --all in the original profile.') unless verify($owner,undef,$selected);
if ($owner!=$target) {
    fail('Codex could not verify this conversation with the selected account. The original record is intact.')
        unless verify($target,$origin,$selected);
}
chdir $work or fail('Cannot return to the project directory.');
check_busy($id);
print "\e[2K\rAccount  $emails[$target]\n";
if ($owner!=$target) {
    print "Source  $emails[$owner]\nTo switch threads or projects, close this session with /exit and reopen the menu.\n";
}
local $ENV{CODEX_HOME}=$profile;
my $rc=system {$cli} $cli,@args,$id;
exit($rc<0 ? 1 : ($rc&127) ? 128+($rc&127) : $rc>>8);
ORTAK
}

if (( ${+aliases[codex]} )); then unalias codex; fi
# Link shared resources once. Each profile keeps its credentials.
function _codex_bes_dizin {
  emulate -L zsh
  /usr/bin/perl - "$@" <<'BES'
use strict;
use warnings;
use utf8;
use Fcntl qw(:DEFAULT :flock);
use Cwd qw(abs_path);
use File::Find ();
use File::Basename qw(dirname basename);
use File::Copy qw(copy);
use File::Compare qw(compare);
use File::Temp qw(tempfile tempdir);
use JSON::PP qw(encode_json decode_json);
use Encode qw(decode);
use POSIX qw(strftime);
binmode STDOUT,':encoding(UTF-8)';
binmode STDERR,':encoding(UTF-8)';
umask 0077;
$|=1;
my ($job,@ds)=@ARGV;
my $removing=$job eq 'uninstall';
my $startup=$removing ? shift(@ds) : undef;
my $home=$ENV{HOME};
my $a="$home/.codex";
my $base="$home/.codex-hesaplar";
my $area="$base/ortak-v5";
my $flag="$area/aktif";
my $disabled="$base/disabled";
my $disabled_text="ShellRoster menu disabled\n";
my @core=qw(sessions archived_sessions thread-writer-locks);
my @allowed=(@core,qw(plugins/cache skills AGENTS.md AGENTS.override.md rules));
my %allowed=map { $_=>1 } @allowed;
sub stop { die "$_[0]\n" }
sub secure_dir {
    my ($p,$create)=@_;
    mkdir($p,0700) if $create && !-e $p && !-l $p;
    stop('Cannot verify directory access or ownership.') unless -d $p && -o $p && !-l $p && -x $p && -r $p;
}
sub plain { my $f=shift; return -f $f && !-l $f && -o $f && -r $f }
sub mkpath {
    my ($root,$rel)=@_;
    for my $part (split m{/},$rel) {
        next if $part eq '.' || !length($part);
        stop('Unexpected directory name.') if $part eq '..';
        $root.="/$part"; secure_dir($root,1);
    }
}
sub small {
    my $p=shift;
    stop('Cannot verify the local file.') unless plain($p) && -s $p<=4_194_304;
    open my $f,'<:raw',$p or stop('Cannot read the file.');
    return do{local $/; <$f>}//'';
}
sub put {
    my ($p,$data)=@_;
    my ($f,$tmp)=tempfile('.yaz-XXXXXXXX',DIR=>dirname($p),UNLINK=>0);
    binmode $f,':raw';
    print {$f} $data or stop('Write error.');
    close $f or stop('Cannot write the file.');
    rename $tmp,$p or stop('Cannot save migration state.');
}
sub key {
    my $d=shift;
    return '2' if $d eq "$home/.codex-2";
    return $1 if $d=~m{\A\Q$base\E/([0-9]+)\z} && $1>=3;
    stop('Unexpected profile path.');
}
sub mark { return "$area/profil-".key($_[0]).".json" }
sub linked {
    my ($d,$r)=@_;
    return -l "$d/$r" && (readlink("$d/$r")//'') eq "$a/$r";
}
sub checked {
    my ($d,$allow_partial)=@_;
    my $p=mark($d);
    secure_dir($d,0);
    my $m=decode_json(small($p));
    stop('Invalid migration record.') unless ref($m) eq 'HASH' && ($m->{slot}//'')=~/\Aonce-[A-Za-z0-9_]{8}\z/
        && ref $m->{parts} eq 'HASH' && !grep { !$allowed{$_} } keys %{$m->{parts}};
    secure_dir("$area/$m->{slot}",0);
    secure_dir("$d/plugins",0) if exists $m->{parts}{'plugins/cache'};
    if (!$allow_partial) {
        stop('An earlier operation did not finish. Run codex profiles unshare to restore the original folders.') unless $m->{ready};
        for my $r (@core,keys %{$m->{parts}}) {
            stop('A shared link changed. Run codex profiles status before continuing.')
                unless linked($d,$r) && !-l "$a/$r" && (-e "$a/$r" || $r=~/^AGENTS/);
        }
    }
    return $m;
}
sub busy {
    my $d=shift;
    my $locks="$d/thread-writer-locks";
    if (-l $locks) { stop('Unexpected lock link.') unless linked($d,'thread-writer-locks'); return }
    return unless -d $locks;
    opendir(my $dh,$locks) or stop('Cannot check for open conversations.');
    while (my $file=readdir($dh)) {
        next unless $file=~/^[A-Fa-f0-9-]+\.lock$/;
        my $name="$locks/$file";
        stop('Invalid session lock.') unless plain($name);
        open my $fh,'<',$name or stop('Cannot read the lock.');
        flock($fh,LOCK_SH|LOCK_NB) or stop('A Codex conversation is open. Finish your work and close it with /exit, then try again.');
    }
}
sub source_ok {
    my $d=shift;
    secure_dir($d,0);
    if (-e "$d/config.toml" || -l "$d/config.toml") {
        my $cfg=small("$d/config.toml");
        stop('A custom sqlite_home is set. The database directory is unchanged.') if $cfg=~/^\s*["']?sqlite_home["']?\s*=/m;
        stop('A profile uses ephemeral sign-in. Choose persistent credential storage in Codex.') if $cfg=~/^\s*cli_auth_credentials_store\s*=\s*["']ephemeral["']/m;
    }
    opendir(my $dhandle,$d) or stop('Cannot open the database directory.');
    while (defined(my $file=readdir $dhandle)) {
        next unless $file=~/\.sqlite(?:-wal|-shm|-journal)?$/;
        stop('Cannot verify a database link.') if -l "$d/$file";
    }
    stop('The plugins directory points to another location.') if -l "$d/plugins";
}
sub secrets {
    my $f=shift;
    return 1 if !plain($f) || -s $f>2_097_152;
    return small($f)=~/(?:-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:token|api[_-]?key|secret|password|access_token|authorization)\s*[:=]\s*\S|Bearer\s+\S{8,}|\bsk-[\w-]{16,})/i ? 1:0;
}
sub parts {
    my @out=@core;
    for my $r (qw(AGENTS.md AGENTS.override.md)) {
        if (-e "$a/$r" && secrets("$a/$r")) { print "$r   will stay separate after file or privacy checks.\n"; next }
        push @out,$r if plain("$a/$r");
    }
    for my $r (qw(skills plugins/cache)) {
        stop('Primary skill and plugin directories must be regular directories.') if -l "$a/$r";
        push @out,$r;
    }
    # Do not replace target-specific rules or share files with potential secrets.

    return @out if !-d "$a/rules" || -l "$a/rules";
    opendir(my $dh,"$a/rules") or return @out;
    my @rules=grep { !/^\.{1,2}$/ } readdir $dh;
    if (grep { !/\.rules$/ || secrets("$a/rules/$_") } @rules) {
        print "Rules stay separate. The primary profile has a possible secret or unsupported file.\n";
    } elsif (@rules) { push @out,'rules' }
    return @out;
}
sub transcripts {
    my ($d,$fn)=@_;
    for my $part (qw(sessions archived_sessions)) {
        my $root="$d/$part";
        stop('Unexpected link in the history directory.') if -l $root;
        next unless -e $root;
        secure_dir($root,0);
        File::Find::find({no_chdir=>1,wanted=>sub {
            my $src=$File::Find::name;
            stop('Found a symbolic link in the history directory.') if -l $src;
            if (-d $src) { secure_dir($src,0); return }
            stop('Cannot read a history record.') unless plain($src);
            my $rel=substr($src,length($d)+1);
            if (basename($src)!~/\Arollout-[A-Za-z0-9_:.+{}-]+\.jsonl(?:\.zst)?\z/) {
                stop('Unrecognized history file. Original folders are intact.') if $d ne $a && basename($src)!~/^\./;
                return;
            }
            $fn->($rel,$src);
        }},$root);
    }
}
# Preserve custom titles for imported threads through the Codex API.
# This does not write to SQLite directly, resume threads or call a model.
use IPC::Open3;
use POSIX qw(WNOHANG);
use Time::HiRes qw(sleep);
sub title_rpc {
    my ($dir,$fn)=@_;
    local $ENV{CODEX_HOME}=$dir;
    local $SIG{ALRM}=sub{die "timeout\n"};
    local $SIG{PIPE}='IGNORE';
    my ($in,$out,$pid);
    my $ok=eval {
        alarm 20;
        open my $null,'>','/dev/null' or die "null";
        $pid=open3($in,$out,'>&'.fileno($null),'codex','app-server');
        binmode $in,':raw'; binmode $out,':raw';
        my $n=0;
        my $rpc=sub {
            my ($method,$params)=@_;
            my $id=++$n;
            print {$in} encode_json({id=>$id,method=>$method,params=>$params}),"\n" or die "send";
            while (defined(my $line=<$out>)) {
                my $msg=decode_json($line);
                next unless ref($msg) eq 'HASH' && defined($msg->{id}) && "$msg->{id}" eq "$id" && !exists $msg->{method};
                return $msg->{result};
            }
            die "eof";
        };
        $rpc->('initialize',{clientInfo=>{name=>'shellroster',title=>'ShellRoster',version=>'5.5'}}) or die "init";
        print {$in} encode_json({method=>'initialized'}),"\n" or die "init";
        $fn->($rpc);
        1;
    };
    alarm 0;
    close $in if defined $in; close $out if defined $out;
    if ($pid) {
        for (1..40) { last if waitpid($pid,WNOHANG)!=0; sleep 0.025 }
        if (waitpid($pid,WNOHANG)==0) {
            kill 'TERM',$pid;
            for (1..20) { last if waitpid($pid,WNOHANG)!=0; sleep 0.025 }
            if (waitpid($pid,WNOHANG)==0) { kill 'KILL',$pid; waitpid($pid,0) }
        }
    }
    return $ok;
}
sub normid {
    my $s=lc(shift//'');
    $s=~s/-//g;
    return $s;
}
sub titles {
    my ($tasks)=@_;
    my %want;
    for my $it (@$tasks) {
        my ($src,$rel,$id,$dir)=@$it;
        next unless defined $id && length($id) && $rel=~m{^sessions/};
        $want{$dir}{$id}=1;
    }
    my %names;
    my $failed=0;
    for my $dir (keys %want) {
        title_rpc($dir,sub {
            my $ask=shift;
            my $params={limit=>100,modelProviders=>[],archived=>JSON::PP::false,currentAccountOnly=>JSON::PP::true};
            my %cursor;
            while (1) {
                my $res=$ask->('thread/list',$params);
                die "list" unless ref($res) eq 'HASH' && ref($res->{data}) eq 'ARRAY';
                for my $t (@{$res->{data}}) {
                    my $id=$t->{id}//'';
                    next unless $id=~/\A[0-9a-f-]{32,36}\z/i && $want{$dir}{normid($id)};
                    my $name=$t->{name};
                    next unless defined $name && length($name) && length($name)<=1024;
                    $names{$id}=$name;
                }
                my $next=$res->{nextCursor};
                last if !$next || $cursor{$next}++;
                $params->{cursor}=$next;
            }
        }) or $failed=1;
    }
    return (\%names,$failed);
}
sub apply_titles {
    my ($names,$failed)=@_;
    if (keys %$names) {
        title_rpc($a,sub {
            my $ask=shift;
            $ask->('thread/list',{limit=>1,currentAccountOnly=>JSON::PP::true});
            for my $id (keys %$names) {
                my $thread=$ask->('thread/read',{threadId=>$id,includeTurns=>JSON::PP::false});
                if (!$thread || ($thread->{thread}{id}//'') ne $id) { $failed=1; next }
                next if ($thread->{thread}{name}//'') eq $names->{$id};
                if (length($thread->{thread}{name}//'')) { $failed=1; next }
                $ask->('thread/name/set',{threadId=>$id,name=>$names->{$id}}) or $failed=1;
            }
        }) or $failed=1;
    }
    print "Some titles could not be verified. The originals remain in the previous profile and backup.\n" if $failed;
}

sub change_plan {
    my (@targets)=@_;
    my (%all,%ids,@copy);
    for my $d ($a,@targets) {
        transcripts($d,sub {
            my ($rel,$src)=@_;
            (my $normalized=$rel)=~s/\.zst$//;
            my ($id)=$normalized=~/([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}|[a-f0-9]{32})\}?\.jsonl$/i;
            $id=normid($id);
            if (exists $all{$normalized}) {
                my ($orig,$which)=@{$all{$normalized}};
                return if $d eq $a;
                stop('Two records conflict. Both originals are intact.') unless $which eq $rel && compare($orig,$src)==0;
                return;
            }
            if ($id && exists $ids{lc $id} && $ids{lc $id} ne $d) {
                stop('The same conversation ID has different filenames across profiles. Migration stopped.');
            }
            $ids{lc $id}=$d if $id;
            $all{$normalized}=[$src,$rel];
            push @copy,[$src,$rel,$id,$d] unless $d eq $a;
        });
    }
    return @copy;
}
sub move_in {
    my ($d,$parts)=@_;
    my $store=tempdir('once-XXXXXXXX',DIR=>$area,CLEANUP=>0);
    my %had;
    for my $r (@$parts) {
        if ($r eq 'rules' && (-e "$d/rules" || -l "$d/rules")) {
            next if -l "$d/rules" || !-d "$d/rules";
            opendir(my $dh,"$d/rules") or next;
            my @current=grep {!/^\.{1,2}$/} readdir $dh;
            next if grep { !plain("$d/rules/$_") || !plain("$a/rules/$_") || compare("$d/rules/$_","$a/rules/$_")!=0 } @current;
        }
        my $p="$d/$r";
        stop('Unexpected link in target. The profile is unchanged.') if -l $p;
        stop('Cannot verify the target file.') if -e $p && (!-o $p || (!-f $p && !-d $p));
        if ($r eq 'plugins/cache') { secure_dir("$d/plugins",1); secure_dir("$store/plugins",1) }
        $had{$r}=(-e $p ? 1 : 0);
    }
    my $record=mark($d);
    my $m={parts=>\%had,slot=>basename($store),ready=>0};
    put($record,encode_json($m));
    for my $r (sort keys %had) {
        my $p="$d/$r";
        if ($had{$r}) { rename($p,"$store/$r") or stop('Cannot move the original directory to its backup location.') }
        symlink("$a/$r",$p) or stop('Cannot link the shared directory.');
    }
    $m->{ready}=1;
    put($record,encode_json($m));
}
sub restore {
    my ($d,$onlytest)=@_;
    my $record=mark($d);
    return unless -e $record;
    my $m=checked($d,1);
    my $store="$area/$m->{slot}";
    for my $r (sort keys %{$m->{parts}}) {
        my $p="$d/$r"; my $old="$store/$r";
        stop('Original data moved. Files were preserved.') if -l $old;
        my $linked=linked($d,$r);
        if (!$linked && (-e $p || -l $p)) {
            next if $m->{parts}{$r} && !-e $old && !-l $p;
            stop('A link changed. Stopped to protect your data.');
        }
        stop('Original directory not found. Restore stopped.') if $m->{parts}{$r} && !-e $old;
        next if $onlytest;
        if ($linked) { unlink $p or stop('Cannot remove a link.') }
        if ($m->{parts}{$r}) { rename($old,$p) or stop('Cannot restore the original directory.') }
    }
    return if $onlytest;
    rename $record,"$store/geri-alindi.json" or stop('Cannot save the restore record.');
}
# Stage the exact zsh startup edit and a private backup before changing any links.
# A customized, ambiguous or missing loader must be reviewed by its owner.
sub prepare_removal {
    my $rc=shift;
    my $helper="$home/.codex-menu.zsh";
    my $literal='source "$HOME/.codex-menu.zsh"';
    stop('Cannot verify the zsh startup location.') unless defined($rc) && $rc=~m{\A/.*/\.zshrc\z};
    secure_dir(dirname($rc),0);
    my $old=small($rc);
    my $body=small($helper);
    stop('Cannot verify the installed helper. Nothing was removed.')
        unless $body=~/\A# ShellRoster for Codex CLI .*\n/;
    my @rc_stat=stat($rc);
    stop('The startup file has additional hard links. Review it manually.') unless $rc_stat[3]==1;
    my @refs=grep { !/^\s*#/ && index($_,'.codex-menu.zsh')>=0 } split /\n/,$old,-1;
    stop('Expected exactly one unmodified ShellRoster loader in .zshrc. Nothing was removed.')
        unless @refs==1 && $refs[0] eq $literal;
    my $updated=$old;
    $updated=~s/^\Q$literal\E(?:\n|\z)//m or stop('Could not identify the exact startup line.');
    # Restore a missing terminal newline only when the original prefix is unchanged.
    my $receipt="$base/zsh-startup.json";
    if (-e $receipt || -l $receipt) {
        require Digest::SHA;
        my $meta=decode_json(small($receipt));
        stop('The recorded zsh startup location differs. Check ZDOTDIR.')
            unless ref($meta) eq 'HASH' && ($meta->{location}//'') eq Digest::SHA::sha256_hex($rc);
        if ($updated=~/\n\z/ && $old=~/^\Q$literal\E\n?\z/m
                && ($meta->{separator}//'') eq Digest::SHA::sha256_hex(substr($updated,0,-1))) {
            chop $updated;
        }
    }
    my $stamp=strftime('%Y%m%d-%H%M%S',localtime);
    my ($out,$backup)=tempfile('.zshrc.bak.'.$stamp.'.XXXXXXXX',DIR=>dirname($rc),UNLINK=>0);
    binmode $out,':raw';
    print {$out} $old or stop('Cannot write startup backup.');
    close $out or stop('Cannot close startup backup.');
    stop('Startup backup verification failed.') unless small($backup) eq $old;
    print 'zsh startup backup  ',decode('UTF-8',$backup),"\n";
    my ($f,$swap)=tempfile('.shellroster.XXXXXXXX',DIR=>dirname($rc),UNLINK=>1);
    binmode $f,':raw';
    print {$f} $updated or stop('Cannot stage startup changes.');
    close $f or stop('Cannot close the staged startup file.');
    stop('Staged startup file did not pass verification.') unless small($swap) eq $updated;
    chmod($rc_stat[2]&0777,$swap) or stop('Cannot preserve startup permissions.');
    return sub {
        stop('The installed helper or startup file changed. Recheck before retrying.')
            unless small($rc) eq $old && small($helper) eq $body && small($swap) eq $updated;
        my $archive="$helper.bak.$stamp.$$";
        stop('Cannot archive the helper. The startup file is unchanged.')
            unless link($helper,$archive);
        rename($swap,$rc) or stop('Cannot update the zsh startup file. The loader is still in place.');
        unlink($helper) or stop('Startup entry removed. Could not archive the active helper. Close other tabs.');
        print 'Archived helper  ',decode('UTF-8',$archive),"\n";
        unlink($disabled) or warn "Menu preference remains disabled. Use codex profiles enable after reinstall.\n"
            if -e $disabled;
        print "ShellRoster uninstalled. Profiles, sign-ins, history and backups remain on disk.\n";
    };
}
secure_dir($home,0); secure_dir($a,0);
secure_dir($base,1); secure_dir($area,1);
stop('Invalid migration file.') if -l $flag || -l "$area/islem.lock";
sysopen(my $gate,"$area/islem.lock",O_RDWR|O_CREAT,0600) or stop('Cannot acquire the migration lock.');
flock($gate,(($job eq 'kontrol' || $job eq 'bak') ? LOCK_SH : LOCK_EX) | LOCK_NB) or stop('Another terminal is migrating profiles.');
if ($job eq 'enable' || $job eq 'disable' || $removing) {
    stop('Unexpected menu preference. No changes made.') if (-e $disabled || -l $disabled)
        && (!plain($disabled) || small($disabled) ne $disabled_text);
}
if ($job eq 'disable') {
    put($disabled,$disabled_text) unless -e $disabled;
    print "Menu disabled. codex and codex resume now use the native CLI. Sharing is unchanged.\n";
    print "To restore the menu, run codex profiles enable.\n";
    exit 0;
}
if ($job eq 'enable') {
    if (-e $disabled) { unlink($disabled) or stop('Cannot enable the menu.') }
    print "Menu enabled. Run codex to choose an account.\n";
    exit 0;
}
if ($job eq 'bak') {
    print "ShellRoster 5.5    ",(-f $flag?'Sharing on':'Separate profiles'),"\n";
    print ((-e $disabled || -l $disabled) ? "Menu disabled\n" : "Menu enabled\n");
    print "Primary directory   ~/.codex\n";
    for my $d (@ds) {
        my $p=mark($d);
        if (-f $p) {
            my $m=checked($d,0);
            print 'Profile ',key($d),'   Shared   ',join(', ',sort keys %{$m->{parts}}),"\n";
        } else { print 'Profile ',key($d),"   Separate\n" }
    }
    print "Each account keeps its own sign-in and connection permissions.\n";
    exit 0;
}
if ($job eq 'kontrol') {
    source_ok($a);
    for my $d (@ds) {
        source_ok($d);
        stop('This account is not linked. Finish all work and run codex profiles share.') unless -f $flag && -f mark($d);
        checked($d,0);
    }
    exit 0;
}
for my $d ($a,@ds) {
    # Removing the menu alone does not require any particular Codex settings.
    if ($removing) { secure_dir($d,0) }
    else { source_ok($d) }
    busy($d) unless $job eq 'yeni' && $d eq $a;
}
if ($job eq 'ayir' || $removing) {
    my %known=map { mark($_)=>1 } @ds;
    opendir(my $records,$area) or stop('Cannot read migration records.');
    while (defined(my $entry=readdir $records)) {
        next unless $entry=~/^profil-\d+\.json$/;
        stop('A linked profile is missing. Restore it to its original location and try again.') unless $known{"$area/$entry"};
    }
    # Also recover interrupted migrations whose per-profile receipts precede the flag.
    my $shared=-e $flag;
    stop('Invalid sharing flag. Nothing was removed.') if $shared && !plain($flag);
    for my $d (@ds) {
        my $record=mark($d);
        stop('Unexpected link in the profile record.') if -l $record;
        my $m=-e $record ? checked($d,1) : undef;
        $shared=1 if $m;
        for my $r (@allowed) {
            next unless linked($d,$r);
            stop('A shared link has no matching restore record. The startup loader is unchanged.')
                unless $m && exists $m->{parts}{$r};
        }
    }
    for my $d (@ds) { restore($d,1) }
    my $finish=$removing ? prepare_removal($startup) : undef;
    for my $d (@ds) { restore($d,0) }
    if (-e $flag) { unlink $flag or stop('Cannot clear the sharing flag.') }
    print "Original profile folders restored. Conversations from the shared period remain in ~/.codex.\n" if $shared;
    $finish->() if $finish;
    exit 0;
}
my @targets;
for my $d (@ds) {
    if (-e mark($d)) { checked($d,0); next }
    push @targets,$d;
}
my @resources=parts();
for my $r (@core) { stop('Found a link in the primary history directory.') if -l "$a/$r" }
for my $r (@resources) {
    my $isfile=$r=~/^AGENTS/;
    for my $d ($a,@targets) {
        my $p="$d/$r";
        next if $r eq 'rules' && $d ne $a;
        stop('Unexpected link. Migration did not start.') if -l $p;
        next if !-e $p;
        stop('Cannot verify source type or ownership.') unless -o $p && ($isfile ? -f $p : -d $p);
        secure_dir($p,0) unless $isfile;
    }
}
my @todo=change_plan(@targets);
if ($job eq 'incele') {
    print "Primary profile   ~/.codex\n";
    print "Profiles to link   ",scalar(@targets),"    New history files   ",scalar(@todo),"\n";
    print "Shared resources   ",join(', ',@resources),"\n";
    exit 0;
}
stop('Unexpected operation.') unless $job eq 'uygula' || $job eq 'yeni';
if ($job eq 'yeni') {
    stop('Cannot link the new account.') unless -f $flag && !@todo && @targets==1;
}
for my $r (@resources) {
    next if $r=~/^AGENTS/;
    mkpath($a,$r);
}
chdir '/' or stop('Cannot open working directory.');
my ($title_data,$title_error)=titles(\@todo);
my (@changed,@created);
my $worked=eval {
    for my $item (@todo) {
        my ($src,$rel)=@$item;
        my $dest="$a/$rel";
        mkpath($a,dirname($rel));
        my ($fh,$tmp)=tempfile('.aktar-XXXXXXXX',DIR=>$area,UNLINK=>1);
        close $fh;
        copy($src,$tmp) && chmod(0600,$tmp) && compare($src,$tmp)==0 or stop('Cannot verify the copied record.');
        link($tmp,$dest) or stop('Cannot safely import the record. The destination may already exist.');
        my @st=stat($tmp);
        push @created,[$dest,$src,$st[0],$st[1]];
        unlink($tmp) or stop('Cannot remove the temporary copy.');
    }
    for my $d (@targets) {
        push @changed,$d;
        move_in($d,\@resources);
    }
    put($flag,"5.0\n"); 1;
};
if (!$worked) {
    my $error=$@;
    for my $d (reverse @changed) { restore($d,0) }
    for my $f (reverse @created) {
        my ($dest,$src,$dev,$ino)=@$f;
        my @st=lstat($dest);
        if (@st && $st[0]==$dev && $st[1]==$ino && plain($dest) && plain($src) && compare($dest,$src)==0) {
            unlink $dest or print "A verified copy remains in the primary profile.\n";
        }
    }
    stop("Migration failed. Original folders were preserved. $error");
}
apply_titles($title_data,$title_error);
print "Sharing is on. Sign-ins remain separate. Run codex to choose an account.\n";
BES
}

function _codex_bes_islem {
  emulate -L zsh
  local cmd="$1" p yanit
  local -a diger
  [[ -d "$HOME/.codex-2" ]] && diger+=("$HOME/.codex-2")
  for p in "$HOME"/.codex-hesaplar/<->/.hazir(Nn.); do
    diger+=("${p:h}")
  done
  case "$cmd" in
    uninstall)
      [[ -o interactive && -t 0 && -t 1 ]] || { print -u2 'Uninstall requires an interactive terminal.'; return 1; }
      local startup="${ZDOTDIR:-$HOME}/.zshrc"
      print 'Finish all Codex work and close each session with /exit first. Stay signed in.'
      print 'ShellRoster will restore separate profile folders and remove its exact .zshrc loader.'
      print 'Your sign-ins, local settings and backups stay on disk. Shared conversations remain in ~/.codex.'
      printf 'Uninstall ShellRoster?   Y + Enter to confirm   Enter to cancel   '
      IFS= read -r yanit || return 1
      [[ "$yanit" == [yY] ]] || { print 'Canceled. Nothing was removed.'; return 0; }
      _codex_bes_dizin uninstall "${startup:a}" "${diger[@]}" || return 1
      if [[ "${functions[codex2]-}" == *'_codex_bes_ac'* ]]; then unfunction codex2; fi
      if [[ "${functions[codex]-}" == *'_codex_menu_sec'* ]]; then unfunction codex; fi
      return 0 ;;
    durum|tani|tanı|fark|esitle|eşitle)
      _codex_bes_dizin bak "${diger[@]}"
      return $? ;;
  esac
  [[ -o interactive && -t 0 && -t 1 ]] || { print -u2 'Use an interactive terminal for this operation.'; return 1; }
  if [[ "$cmd" == (ayir|ayır) ]]; then
    print 'Close Codex sessions with /exit first. This will unlink shared folders.'
    print 'The original profile folders will return. Shared conversations stay in the primary profile.'
    printf 'Restore separate profiles?   Y + Enter to confirm   Enter to cancel   '
    IFS= read -r yanit || return 1
    [[ "$yanit" == [yY] ]] || return 0
    _codex_bes_dizin ayir "${diger[@]}"
    return $?
  fi
  (( ${#diger} )) || { print -u2 'Add a second account in the menu first.'; return 1; }
  [[ -z ${CODEX_SQLITE_HOME:-} ]] || { print -u2 'A custom CODEX_SQLITE_HOME is set. Migration did not start.'; return 1; }
  [[ "$(command codex --help 2>/dev/null)" == *--no-daemon* ]] || {
    print -u2 'Your Codex CLI lacks --no-daemon. Update Codex CLI before sharing.'
    return 1
  }
  _codex_bes_dizin incele "${diger[@]}" || return 1
  print 'Finish all Codex tasks and close sessions with /exit. Stay signed in.'
  print 'All local profiles in the menu will share history, archives and local Codex databases.'
  print 'Continuing a thread with another account may send earlier content to that account.'
  print 'Codex reads model, permissions, project trust and plugin preferences from the primary profile at launch.'
  print 'Deleting shared skills or plugin files affects all linked profiles.'
  print 'Sign-ins and MCP connections remain separate. New accounts will join automatically.'
  print 'Share only between authorized accounts. ShellRoster will create a local backup first.'
  printf 'Enable sharing?   Y + Enter to confirm   Enter to cancel   '
  IFS= read -r yanit || return 1
  [[ "$yanit" == [yY] ]] || return 0
  _codex_gecmis_yedekle "$HOME/.codex" "${diger[@]}" || return 1
  _codex_bes_dizin uygula "${diger[@]}"
}

function _codex_bes_ac {
  emulate -L zsh
  local prof="$1"
  shift
  if [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" ]]; then
    if [[ "$prof" != "$HOME/.codex" ]]; then
      _codex_bes_dizin kontrol "$prof" || return 1
      _codex_ortak_gecmis v5 1 80 24 "$prof" "$@"
      return $?
    fi
    [[ -z ${CODEX_SQLITE_HOME:-} ]] || { print -u2 'A custom CODEX_SQLITE_HOME is set. The shared profile did not open.'; return 1; }
  elif [[ -L "$prof/sessions" && "$prof" != "$HOME/.codex" ]]; then
    print -u2 'Cannot verify the shared history link. Run codex profiles status.'
    return 1
  fi
  CODEX_HOME="$prof" command codex --no-daemon "$@"
}

function _codex_yerel_ac {
  emulate -L zsh
  local prof="$1" py=''
  shift
  if [[ "$prof" == "$HOME/.codex" ]]; then
    _codex_bes_dizin kontrol || return 1
  else
    _codex_bes_dizin kontrol "$prof" || return 1
  fi
  py=$(whence -p python3 2>/dev/null) || py=''
  if [[ "$py" == /usr/bin/python3 && "$OSTYPE" == darwin* ]] && ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
    py=''
  fi
  if [[ -n "$py" ]] && ! "$py" -I -c 'import sys, asyncio; sys.exit(0 if sys.version_info >= (3,9) else 1)' >/dev/null 2>&1; then
    py=''
  fi
  CODEX_MENU_PYTHON="$py" _codex_ortak_gecmis yerel53 1 80 24 "$prof" "$@"
}

function codex {
  emulate -L zsh
  local -i _codex_history_mode=0
  local _codex_special=''
  # Existing tabs see a removal immediately. Never recreate a deleted startup hook.
  if [[ ! -f "$HOME/.codex-menu.zsh" ]]; then
    if [[ "${1:-}" == profiles ]]; then
      print -u2 'ShellRoster is no longer installed. Open a new terminal.'
      return 1
    fi
    command codex "$@"
    return $?
  fi
  local disabled="$HOME/.codex-hesaplar/disabled"
  if [[ ( -e "$disabled" || -L "$disabled" ) && ( $# == 0 || "${1:-}" == resume ) ]]; then
    command codex "$@"
    return $?
  fi
  # Keep the installed 5.4 command set and expose it through one public namespace.
  if [[ "${1:-}" == profiles ]]; then
    if (( $# > 2 )); then
      print -u2 'Expected one action. Run codex profiles help.'
      return 2
    fi
    case "${2:-help}" in
      disable|enable) _codex_bes_dizin "$2"; return $? ;;
      uninstall)     _codex_bes_islem uninstall; return $? ;;
      status)        set -- durum ;;
      backup)        set -- yedek ;;
      share)         set -- birlestir ;;
      unshare)       set -- ayir ;;
      history)       set -- ortak ;;
      plain)         set -- sade ;;
      diagnose)      set -- tani ;;
      compare)       set -- fark ;;
      sync-settings) set -- esitle ;;
      help|-h|--help)
        command cat <<'SHELLROSTER_HELP'
ShellRoster for Codex CLI 5.5
  codex                 Choose an account and start Codex here.
  codex resume          Choose an account and resume a conversation.
  codex profiles status   Check profile links and sharing status.
  codex profiles ACTION
    disable             Use native codex and codex resume. Keep profiles and links.
    enable              Restore the account menu in this and other tabs.
    uninstall           Restore separate folders and remove the zsh startup loader.
    backup              Verify a local backup of conversations and databases.
    share               Review and link local history, skills and plugin files.
    unshare             Restore the original folders. Shared work stays in ~/.codex.
    history             Choose an account and browse local history.
    plain               Launch Codex without the shared /resume connection.
    diagnose            Inspect local history and plugin counts.
    compare             Compare settings with the primary profile.
    sync-settings       Review and apply selected settings to other profiles.
    help                Show this help.

When sharing is on, diagnose, compare and sync-settings show the current links.
Use only accounts authorized for the same work. Keep private backups secure.
↑↓ Select   Enter Open   Esc Exit   E Add account   S Reorder   R Refresh
G History   O Shared history   Press Enter after choosing an action.
SHELLROSTER_HELP
        return 0 ;;
      *) print -u2 'Unknown action. Run codex profiles help.'; return 2 ;;
    esac
  fi
  if (( $# == 1 )) && [[ "$1" == sade ]]; then
    [[ -o interactive && -t 0 && -t 1 ]] || { print -u2 'Open an interactive terminal to select an account.'; return 1; }
    _codex_special="$1"
    shift
  fi
  local -a homes active_homes
  if (( $# == 1 )) && { [[ "$1" == (birlestir|birleştir|ayir|ayır|durum) ]] ||
      [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" && "$1" == (tani|tanı|esitle|eşitle|fark) ]]; }; then
    _codex_bes_islem "$1"
    return $?
  fi
  if [[ "${1:-}" == yedek && $# == 1 ]]; then
    homes=("$HOME/.codex")
    [[ -d "$HOME/.codex-2" ]] && homes+=("$HOME/.codex-2")
    homes+=("$HOME"/.codex-hesaplar/<->(N/))
    _codex_gecmis_yedekle "${homes[@]}"
    return $?
  fi
  if [[ "${1:-}" == (fark|esitle|eşitle|tani|tanı) && $# == 1 ]]; then
    [[ -o interactive && -t 0 && -t 1 ]] || { print -u2 'Settings require an interactive terminal.'; return 1; }
    homes=()
    [[ -d "$HOME/.codex-2" ]] && homes+=("$HOME/.codex-2")
    local _codex_ready
    for _codex_ready in "$HOME"/.codex-hesaplar/<->/.hazir(Nn.); do
      homes+=("${_codex_ready:h}")
    done
    if [[ "$1" == (tani|tanı) ]]; then
      _codex_ortak_gecmis tani 1 80 24 "$HOME/.codex" "${homes[@]}"
    else
      _codex_ortak_gecmis "$1" 1 80 24 "${homes[@]}"
    fi
    return $?
  fi
  if [[ "${1:-}" == ortak && $# == 1 ]]; then
    [[ -o interactive && -t 0 && -t 1 ]] || { print -u2 'Open an interactive terminal to select shared history.'; return 1; }
    _codex_history_mode=2
  fi
  [[ "${1:-}" == resume ]] && _codex_history_mode=1
  if [[ ! -o interactive || ! -t 0 || ! -t 1 || ( $# -gt 0 && $_codex_history_mode == 0 ) ]]; then
    command codex "$@"
    return $?
  fi
  local flags _codex_preferred=''
  local -i idx
  local directory output dims width height _codex_action
  local -a _codex_order
  local -i save_result
  local -i _codex_selected=1
  while true; do
    _codex_menu_profilleri_oku || return 1
    dims=$(command stty size 2>/dev/null) || dims=''
    width=${dims##* }
    height=${dims%% *}
    [[ "$width" == <1-> ]] || width=${COLUMNS:-80}
    [[ "$height" == <1-> ]] || height=${LINES:-24}
    [[ "$TERM" == dumb ]] || printf '\rChecking accounts…'
    output=$(MENU_COLUMNS="$width" _codex_hesap_satirlari "${homes[@]}") || {
      printf '\r\033[2K'
      print -u2 'Cannot list accounts. Try again.'
      return 1
    }
    [[ "$TERM" == dumb ]] || printf '\r\033[2K'
    flags=${output%%$'\n'*}
    flags=${flags#sessions-}
    if [[ "${#flags}" != "${#homes}" || "$flags" == *[^01]* || "$output" != *$'\n'* ]]; then
      print -u2 'Cannot verify sessions. Try again.'
      return 1
    fi
    output=${output#*$'\n'}
    active_homes=()
    _codex_selected=1
    for (( idx=1; idx<=${#homes}; ++idx )); do
      [[ ${flags[idx]} == 1 ]] || continue
      active_homes+=("${homes[idx]}")
      if [[ "${homes[idx]}" == "$_codex_preferred" ]]; then
        _codex_selected=${#active_homes}
      fi
    done
    _codex_menu_sec "${#active_homes}" "$_codex_selected" "$width" "$height" "$output" || return 0
    if [[ ! -f "$HOME/.codex-menu.zsh" || ( ( -e "$disabled" || -L "$disabled" ) && ( $# == 0 || "${1:-}" == resume ) && -z "$_codex_special" ) ]]; then
      print -u2 'The menu changed in another tab. Run codex again.'
      return 1
    fi
    _codex_preferred=${active_homes[_codex_selected]:-}
    case "$_codex_action" in
      add) _codex_hesap_ekle || true ;;
      refresh) continue ;;
      swap)
        save_result=0
        _codex_menu_yer_degistir || save_result=$?
        if (( save_result == 2 )); then
          print -u2 'Another terminal changed the account order. Run codex to reload the menu.'
          return 1
        elif (( save_result )); then
          print -u2 'Cannot save the order. Accounts are unchanged.'
          return 1
        fi
        continue ;;
      open|history|shared)
        directory="$_codex_preferred"
        [[ -n "$directory" && -d "$directory" ]] || return 1
        if [[ "$_codex_special" == sade ]]; then

          _codex_bes_ac "$directory"
        elif [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" && "$_codex_action" == shared ]]; then
          if [[ "$directory" == "$HOME/.codex" ]]; then
            _codex_bes_dizin kontrol || return 1
          else
            _codex_bes_dizin kontrol "$directory" || return 1
          fi
          _codex_ortak_gecmis sec52 1 "$width" "$height" "$directory"
        elif [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" && "$_codex_action" == history ]]; then
          _codex_yerel_ac "$directory" resume --all
        elif [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" ]] &&
             { (( $# == 0 )) || [[ "$1" == resume && ( $# == 1 || ( $# == 2 && "$2" == --all ) ) ]]; }; then
          _codex_yerel_ac "$directory" "$@"
        elif [[ "$_codex_action" == shared && ! -f "$HOME/.codex-hesaplar/ortak-v5/aktif" ]]; then
          _codex_ortak_gecmis ortak "$_codex_selected" "$width" "$height" "${active_homes[@]}"
        elif [[ "$_codex_action" == (history|shared) ]]; then
          _codex_bes_ac "$directory" resume --all
        else
          _codex_bes_ac "$directory" "$@"
        fi
        return $? ;;
    esac
  done
}
unalias codex2 2>/dev/null || true
function codex2 {
  [[ -f "$HOME/.codex-menu.zsh" ]] || { print -u2 'ShellRoster was removed. Open a new terminal.'; return 1; }
  _codex_bes_ac "$HOME/.codex-2" "$@"
}
MENU
  (( $? == 0 )) || exit 1
  /bin/zsh -fn "$tmp" || exit 1
  command mkdir -p -m 700 "$HOME/.codex" || exit 1
  # Keep upgrades and removal under the same lock. Treat .zshrc as raw bytes.
  /usr/bin/perl - "${rc:a}" "$menu" "$tmp" "$load" <<'INSTALL' || exit 1
use strict;
use warnings;
use Fcntl qw(:DEFAULT :flock);
use File::Basename qw(dirname basename);
use File::Temp qw(tempfile);
use Digest::SHA qw(sha256_hex);
use JSON::PP qw(encode_json decode_json);
use POSIX qw(strftime);
umask 0077;
my ($rc,$menu,$tmp,$line)=@ARGV;
my $root="$ENV{HOME}/.codex-hesaplar";
my $area="$root/ortak-v5";
for my $dir ($root,$area) {
    mkdir($dir,0700) unless -e $dir || -l $dir;
    die "Cannot verify the ShellRoster state directory.\n" unless -d $dir && -o $dir && !-l $dir;
}
my $lock="$area/islem.lock";
die "Cannot verify the migration lock.\n" if -l $lock || (-e $lock && (!-f $lock || !-o $lock));
sysopen(my $gate,$lock,O_RDWR|O_CREAT,0600) or die "Cannot open the migration lock.\n";
flock($gate,LOCK_EX|LOCK_NB) or die "Another terminal is managing profiles. Try again.\n";
my $stamp=strftime('%Y%m%d-%H%M%S',localtime);
sub read_bytes {
    my $file=shift;
    die "Cannot verify a ShellRoster startup file.\n" if -l $file;
    return '' unless -e $file;
    die "Unexpected startup file type, ownership or size.\n" unless -f $file && -o $file && -s $file <= 4194304;
    open my $in,'<:raw',$file or die "Cannot read a startup file.\n";
    return do{local $/; <$in>}//'';
}
sub stage {
    my ($file,$data,$save)=@_;
    my $pattern=$save ? basename($file).".bak.$stamp.XXXXXXXX" : '.shellroster.XXXXXXXX';
    my ($fh,$p)=tempfile($pattern,DIR=>dirname($file),UNLINK=>$save?0:1);
    binmode $fh,':raw';
    print {$fh} $data or die "Cannot write a startup file.\n";
    close $fh or die "Cannot finish a startup file.\n";
    die "Could not verify the startup copy.\n" unless read_bytes($p) eq $data;
    return $p;
}
my $old=read_bytes($rc);
my $existing=read_bytes($menu);
my $payload=read_bytes($tmp);
my $receipt="$root/zsh-startup.json";
my $meta=read_bytes($receipt);
my $location=sha256_hex($rc);
my @refs=grep { !/^\s*#/ && index($_,'.codex-menu.zsh')>=0 } split /\n/,$old,-1;
die "The ShellRoster loader was customized or duplicated. Review .zshrc before installing.\n"
    if @refs>1 || (@refs && $refs[0] ne $line);
die "The loader belongs to another startup file. Check ZDOTDIR.\n"
    if @refs && length($meta) && (decode_json($meta)->{location}//'') ne $location;
my ($startup,$newmeta);
if (!@refs) {
    die "The startup file has additional hard links. Review it manually.\n" if -e $rc && (stat($rc))[3]!=1;
    my $sep=length($old) && $old!~/\n\z/ ? "\n" : '';
    $startup=stage($rc,$old.$sep.$line."\n",0);
    if (-e $rc) {
        my $backup=stage($rc,$old,1);
        print "zsh startup backup  $backup\n";
        chmod((stat($rc))[2]&0777,$startup) or die "Cannot preserve startup permissions.\n";
    }
    $newmeta=stage($receipt,encode_json({location=>$location,separator=>$sep ? sha256_hex($old) : ''}),0);
} elsif (!length($meta)) {
    # 5.4 appended an extra separator. Only remove it later if the original
    # .zshrc backup exactly verifies the bytes preceding that separator.
    my $prefix=$old;
    my $separator='';
    if ($prefix=~s/\n\Q$line\E\n\z// && opendir(my $dir,dirname($rc))) {
        while (defined(my $entry=readdir($dir))) {
            next unless $entry=~/\A\.zshrc\.bak\.\d{8}-\d{6}\.\d+\z/;
            my $prev=dirname($rc)."/$entry";
            next if -l $prev || !-f $prev || !-o $prev || !-r $prev || -s $prev!=length($prefix);
            if (read_bytes($prev) eq $prefix) { $separator=sha256_hex($prefix); last }
        }
    }
    $newmeta=stage($receipt,encode_json({location=>$location,separator=>$separator}),0);
}
if (-f $menu && $existing ne $payload) {
    my $backup=stage($menu,$existing,1);
    print "Previous menu backup  $backup\n";
}
die "The startup files changed during installation. Try again.\n"
    unless read_bytes($rc) eq $old && read_bytes($menu) eq $existing;
rename($tmp,$menu) or die "Cannot install the menu.\n";
if (defined $newmeta) {
    rename($newmeta,$receipt) or die "Cannot save startup information.\n";
}
if (defined $startup) {
    rename($startup,$rc) or die "Cannot update the zsh startup file.\n";
}
INSTALL
  tmp=''
  if [[ -e "$HOME/.codex-hesaplar/disabled" || -L "$HOME/.codex-hesaplar/disabled" ]]; then
    print 'ShellRoster 5.5 is ready. Menu disabled. Run codex profiles enable to restore it.'
  elif [[ -f "$HOME/.codex-hesaplar/ortak-v5/aktif" ]]; then
    print 'ShellRoster 5.5 is ready. Sharing is on. Run codex, then /resume to open history.'
  else
    print 'ShellRoster 5.5 is ready. Run codex to choose an account or codex profiles help for more options.'
  fi
) && source "$HOME/.codex-menu.zsh"
