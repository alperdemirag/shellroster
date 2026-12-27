# ShellRoster for Codex CLI

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [简体中文](README.zh-CN.md) · **日本語** · [Türkçe](README.tr.md)

**ターミナルごとに、ログイン済みの Codex アカウントを選べます。** `codex` を実行し、矢印キーでプロファイルを選んで Enter キーを押します。別のプロジェクトで作業するときは、新しいタブで別のプロファイルを選べます。元のタブではそのまま作業を続けられます。

![架空のアカウント 3 件と、週間利用枠の残量、現地時間でのリセット日時を示す ShellRoster のメニュー](assets/terminal.svg)

*画面はサンプルデータを使ったイメージです。メニューは英語で表示されます。ShellRoster は [OpenAI Codex CLI](https://developers.openai.com/codex/cli/) 向けに開発された独立プロジェクトです。*

## セットアップ

使用するシェルに Codex CLI をインストールし、`codex --version` と `codex login status` でバージョンとログイン状態を確認します。未ログインの場合は、ShellRoster をインストールする前に `codex login` を一度実行してください。リポジトリを ZIP 形式でダウンロードして展開し、この README があるフォルダーでターミナルを開きます。

macOS でメニューを使う場合や Windows で共有を有効にする場合は、事前に `codex --help` に `--no-daemon` が表示されることを確認してください。

### macOS · zsh

[ShellRoster.zsh](macos/ShellRoster.zsh) の内容を確認してから、対話型の zsh で次のコマンドを実行します。

```zsh
source ./macos/ShellRoster.zsh
codex
```

インストーラーは macOS 標準の Perl を使用します。メニューを `~/.codex-menu.zsh` に保存し、zsh の起動ファイルに 1 行追加します。実験的機能の `/resume` で共有履歴を表示するには、Python 3.9 以上が必要です。

### Windows · PowerShell

Windows 版の Codex CLI をインストールし、Windows PowerShell 5.1 または PowerShell 7 を使用してください。[ShellRoster.ps1](windows/ShellRoster.ps1) の内容を確認します。安全性を確認したファイルが Windows によってブロックされている場合は、`Unblock-File -LiteralPath .\windows\ShellRoster.ps1` でこのファイルだけのブロックを解除します。

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

インストーラーは、現在の PowerShell ホストで使用しているユーザープロファイルにメニューを登録します。Windows でバックアップ、診断、共有を行うには Python 3.11 以上が必要です。WSL は別の環境として扱われます。

## メニューの操作

| キー | 操作 |
| --- | --- |
| ↑ / ↓ · Enter | プロファイルまたは操作を選んで確定 |
| E · Enter | Codex のブラウザーログインでアカウントを追加 |
| S · Enter | 2 件以上のアカウントが表示されているときに並べ替え |
| R · Enter | 利用枠の残量と現地時間でのリセット日時を更新 |
| G · Enter | 複数のプロジェクトフォルダーの履歴をまとめて表示 |
| O · Enter | 共有履歴を開く。Windows では事前に共有を有効にする必要があります |
| Esc | メニューを閉じる、または移動を取り消す |

**4 番目のプロファイルを 2 番目に移すには**、**Reorder** を選び、4 番目のプロファイルにカーソルを合わせて Enter キーを押します。↑ キーを 2 回押してから、もう一度 Enter キーを押すと、表示順が 1、4、2、3 になります。メインプロファイルの保存先は引き続き `~/.codex` です。

利用枠は Codex が返した期間のみ表示されます。**Refresh** は最新の値を取得するだけです。`/exit` で Codex を終了するとログイン状態が維持されます。`/logout` は同じプロファイルを使っている別のタブにも影響する場合があります。

## 履歴の共有（任意・実験的機能）

初期設定ではプロファイルごとに履歴が分かれています。個人用と仕事用のデータをどちらも共有する許可がある場合に限り、共有を有効にしてください。共有の対象には、このコンピューター上のローカルプロファイルと、今後追加するプロファイルが含まれます。Mac と Windows PC の間では同期されません。

> [!WARNING]
> 別のアカウントで会話を再開すると、過去の内容がそのアカウントに送信される場合があります。会話、アーカイブ、ローカルデータベース、スキル、プラグインキャッシュが共有されます。共有ファイルの編集や削除は、リンクされたすべてのプロファイルに影響する可能性があります。ログイン情報と MCP の接続設定はプロファイルごとに保持されます。

2 つ目のアカウントを追加したら、実行中の Codex セッションをすべて `/exit` で終了し、シェルに戻ります。最初のコマンドで表示される共有範囲を確認し、同意する場合は `Y` を入力して Enter キーを押します。ShellRoster はプロファイルをリンクする前に、ローカルの会話ファイルと対象データベースをバックアップします。

```shell
codex profiles share
codex profiles status
```

`codex` で起動し、Codex 内で `/resume` を実行します。会話が見つからない場合は、フォルダーとアーカイブの絞り込み条件を確認してください。同じ会話を別のタブで再開する前に、元のセッションを終了します。Codex 標準の履歴画面が使えない場合は `codex profiles history` を試してください。プラグインやターミナルで問題が発生した場合は、`codex profiles plain` でローカルブリッジを使わずに起動できます。

## メンテナンス

| コマンド | 用途 |
| --- | --- |
| `codex profiles help` | 使用中の環境で使えるコマンドを表示 |
| `codex profiles status` | プロファイルと共有の状態を確認 |
| `codex profiles backup` | ローカル履歴のバックアップを作成して検証 |
| `codex profiles diagnose` · `codex profiles compare` | ローカルプロファイル間の違いを確認（対応環境のみ） |
| `codex profiles unshare` | 元のプロファイルフォルダーを復元。共有期間中の履歴はメインプロファイルに残ります |
| `codex profiles disable` | アカウント選択メニューを無効にして、インストール済みの Codex CLI を直接起動 |
| `codex profiles enable` | 再インストールせずにメニューを有効化 |
| `codex profiles uninstall` | プロファイルのフォルダーを元に戻し、現在のシェルの起動ファイルからメニューを削除 |

**5.4 からの更新。** お使いのシェルに対応する 5.5 のスクリプトで上記のインストール手順をもう一度実行してください。新しいターミナルを開き、`codex profiles help` で 3 つの新しいコマンドが表示されることを確認します。

**メニューを一時的に無効にする場合**は、ターミナルで `codex profiles disable` を実行します。以降は新しいタブでも、`codex` と `codex resume` はシェルの既定の Codex 設定を使用します。実行中のセッションや共有フォルダーに変更はありません。`codex profiles enable` でメニューを再び有効にできます。

**メニューを削除する場合**は、すべての Codex セッションを `/exit` で終了します。最新の履歴をバックアップするには、先に `codex profiles backup` を実行します。`codex profiles uninstall` を実行し、`Y` を入力して Enter キーを押すと確定します。Enter キーだけを押すとキャンセルできます。保存済みのアカウント、会話、バックアップは保持されます。共有期間中の会話はメインプロファイルに残ります。ターミナルを開き直してください。再び ShellRoster を使うには、もう一度インストールしてください。

Windows では、メニューをインストールした PowerShell ホストごとに削除を実行してください。再インストール後もメニューが無効な場合は、`codex profiles enable` を実行してください。

設定を変更する前に[環境ごとの注意事項](docs/behavior.md)をご確認ください。問題を報告する際は[プライバシーのチェックリスト](SECURITY.md)に従ってください。[テストとコントリビューション](CONTRIBUTING.md) · ライセンスはまだ追加されていません。
