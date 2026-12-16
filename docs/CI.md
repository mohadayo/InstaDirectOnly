# CI ワークフローリファレンス（`docs/CI.md`）

このドキュメントは、リポジトリの [`.github/workflows/`](../.github/workflows) 配下に配置されている GitHub Actions ワークフローの **目的・トリガー・権限・失敗時の対処** を一次リファレンスとしてまとめたものです。各ワークフローの YAML 冒頭コメントよりも粒度を粗く、「何のためにあるか / どんな時に走るか / 落ちたら何を見るか」を横断的に把握したい時の入口として利用してください。

- 前提: ワークフローの実装本体は [`.github/workflows/`](../.github/workflows) に集約されています。個別の詳細（引数・除外設定など）は各 YAML のコメントを参照してください。
- 関連: [`docs/DEV_COMMANDS.md`](./DEV_COMMANDS.md)（ローカル開発コマンド）、[`CONTRIBUTING.md`](../CONTRIBUTING.md)（PR ガイドライン）
- 変更履歴は本文最下部の「変更履歴」節に追記します。

## 目次

- [1. ワークフロー一覧](#1-ワークフロー一覧)
- [2. actionlint](#2-actionlint)
- [3. link-check](#3-link-check)
- [4. markdownlint](#4-markdownlint)
- [5. typos](#5-typos)
- [6. validate-cff](#6-validate-cff)
- [7. stale](#7-stale)
- [8. ワークフローを追加・変更する時のガイド](#8-ワークフローを追加変更する時のガイド)
- [9. トラブルシューティング](#9-トラブルシューティング)

## 1. ワークフロー一覧

| ワークフロー | ファイル | 主なトリガー | 権限 | 失敗時の影響 |
| :-- | :-- | :-- | :-- | :-- |
| [actionlint](#2-actionlint) | [`.github/workflows/actionlint.yml`](../.github/workflows/actionlint.yml) | `push` / `pull_request`（ワークフロー YAML の変更時）+ 手動 | `contents: read` | PR がマージ不可（ワークフロー YAML の構文・shellcheck エラー検知） |
| [link-check](#3-link-check) | [`.github/workflows/link-check.yml`](../.github/workflows/link-check.yml) | 週次（月曜 00:00 UTC）+ `main` への Markdown 変更 push + 手動 | `contents: read` | 通知のみ（`pull_request` トリガー無し）。リンク切れの早期検知 |
| [markdownlint](#4-markdownlint) | [`.github/workflows/markdownlint.yml`](../.github/workflows/markdownlint.yml) | `push` / `pull_request`（`**/*.md` または設定変更時）+ 手動 | `contents: read` | PR がマージ不可（Markdown の構造上の問題を検知） |
| [typos](#5-typos) | [`.github/workflows/typos.yml`](../.github/workflows/typos.yml) | `push`（`main`）/ `pull_request` + 手動 | `contents: read` | PR がマージ不可（Markdown / Swift ソース内コメント・識別子の typo を検知） |
| [validate-cff](#6-validate-cff) | [`.github/workflows/validate-cff.yml`](../.github/workflows/validate-cff.yml) | `push` / `pull_request`（`CITATION.cff` 変更時）+ 手動 | `contents: read` | PR がマージ不可（`CITATION.cff` のスキーマエラーを検知） |
| [stale](#7-stale) | [`.github/workflows/stale.yml`](../.github/workflows/stale.yml) | 日次（01:30 UTC）+ 手動 | `issues: write` / `pull-requests: write` | 通知のみ。長期未更新の Issue / PR にラベル付け・自動クローズ |

> 注: 本リポジトリはコード自体（Swift / iOS）のビルド・テストを実行する CI は現時点で導入されていません。ローカルでのビルド・テスト手順は [`docs/DEV_COMMANDS.md`](./DEV_COMMANDS.md) と [`docs/TESTING.md`](./TESTING.md) を参照してください。Swift ビルドを含む CI 導入は将来的な改善候補です。

## 2. actionlint

- **目的**: `.github/workflows/` 配下のワークフロー YAML を [rhysd/actionlint](https://github.com/rhysd/actionlint) で静的解析し、構文エラー・非推奨のセマンティクス・`run:` 内シェルスクリプトの誤り（shellcheck 経由）を PR / push 時点で検知する。
- **トリガー**:
  - `push`（`main` ブランチかつ `.github/workflows/**` または `.github/actionlint.y*ml` の変更を含む場合）
  - `pull_request`（同上のパスフィルタ）
  - `workflow_dispatch`（手動実行）
- **権限**: `contents: read`（読み取り専用）
- **並行制御**: `concurrency: actionlint-${{ github.ref }}` / `cancel-in-progress: true`（同一 ref で古い実行をキャンセル）
- **タイムアウト**: 5 分
- **依存**: `rhysd/actionlint` の公式 `download-actionlint.bash` からバイナリを取得（サードパーティ Action への依存を避けている）
- **失敗時の対処**:
  1. `./actionlint -color` のログを PR のログから確認する（エラーは行番号付きで表示される）
  2. ローカルで再現するには `brew install actionlint && actionlint -color` を実行する
  3. shellcheck 由来のエラーは、該当の `run:` ブロックを見直す（クオート漏れ・未使用変数など）

## 3. link-check

- **目的**: リポジトリ配下の Markdown ファイル（`**/*.md`）に含まれる URL が生存しているかを [lycheeverse/lychee-action](https://github.com/lycheeverse/lychee-action) で検証し、リンク切れを早期に検知する。
- **トリガー**:
  - `schedule`: 毎週月曜 00:00 UTC（JST 09:00）
  - `workflow_dispatch`（手動実行）
  - `push`（`main` ブランチかつ `**/*.md` または本ワークフロー YAML の変更を含む場合）
- **権限**: `contents: read`
- **並行制御**: `concurrency: link-check-${{ github.ref }}` / `cancel-in-progress: true`
- **タイムアウト**: 10 分（`--timeout 20 --max-retries 2 --retry-wait-time 5`）
- **`pull_request` を持たない理由**: レビュー中の PR に対して外部ドメインの一時的な 5xx / 429 でチェックが落ちると、レビュアー体験を損ねるため。生存性の担保はマージ後の `main` 更新と週次スケジュールに委ねる。
- **許容ステータスコード**: `200, 203, 204, 206, 301, 302, 304, 307, 308, 403, 429`
  - Instagram / Apple / GitHub 等は bot に対して `403` / `429` を返しがちなため、これらは "生存" と見なす。
- **失敗時の対処**:
  1. ジョブログの `lychee` セクションで **どの URL がどのステータスで落ちたか** を確認する
  2. 恒久的なリンク切れ（`404` / `410` など）はリンク先を更新するか、Markdown 側で置き換える
  3. 一時的な失敗は再実行（`workflow_dispatch`）で解消することが多い
  4. bot がブロックされる新規ドメインは、必要に応じて `--exclude` の追加を検討する

## 4. markdownlint

- **目的**: リポジトリ配下の Markdown ファイル（`**/*.md`）の構造上の問題（見出し階層の飛び・リスト記法の不統一・コードブロック周辺の空行欠落・箇条書き末尾の空白など）を [`DavidAnson/markdownlint-cli2`](https://github.com/DavidAnson/markdownlint-cli2) で検出し、PR / push 時点で早期検知する。URL 生存性は [link-check](#3-link-check)、スペルは [typos](#5-typos) と役割を分けている。
- **トリガー**:
  - `push`（`main` ブランチかつ `**/*.md` / `.markdownlint-cli2.jsonc` / 本ワークフロー YAML の変更を含む場合）
  - `pull_request`（同上のパスフィルタ）
  - `workflow_dispatch`（手動実行）
- **権限**: `contents: read`（読み取り専用）
- **並行制御**: `concurrency: markdownlint-${{ github.ref }}` / `cancel-in-progress: true`
- **タイムアウト**: 5 分
- **依存**: Node.js 20 を `actions/setup-node@v4` で導入し、`npx --yes markdownlint-cli2@0.14.0` を実行する。バージョンは明示的にピン留め（再現性・供給連鎖観点）。
- **検査ルール**: [`.markdownlint-cli2.jsonc`](../.markdownlint-cli2.jsonc) に集約。日本語ドキュメントが中心のため、行長 (MD013) ・コードブロック言語指定 (MD040) ・見出し末尾句読点 (MD026) 等は緩める。構造観点のルールは原則有効のまま維持。
- **失敗時の対処**:
  1. ジョブログで `MD0xx` のルール ID と行番号を確認する
  2. ローカルで再現するには `npx --yes markdownlint-cli2@0.14.0` を実行する
  3. ルール単位の除外は `.markdownlint-cli2.jsonc` で設定する。個別ファイル固有の事情がある場合は該当 Markdown 内に `<!-- markdownlint-disable MDxxx -->` を記載し、理由をコメントで残す。

## 5. typos

- **目的**: リポジトリ配下のソースコード（Swift）・ドキュメント（Markdown）・設定ファイル内のコメント / 識別子を [`crate-ci/typos`](https://github.com/crate-ci/typos) で走査し、よくある綴り誤りを PR / push 時点で検知する。ネットワーク到達性には依存せず、プリビルドバイナリの実行のみで完結する。
- **トリガー**:
  - `push`（`main` ブランチ）
  - `pull_request`（全 PR で走る。パスフィルタは設けていない。typo は Swift コメントや README の両方に紛れ込むため、変更範囲を絞らずに全体を検査する方針）
  - `workflow_dispatch`（手動実行）
- **権限**: `contents: read`（読み取り専用。`security-events` などは付与しない）
- **並行制御**: `concurrency: typos-${{ github.ref }}` / `cancel-in-progress: true`（同一 ref で古い実行をキャンセル）
- **タイムアウト**: 5 分
- **依存**: `crate-ci/typos@v1.29.4` の公式 Action を利用。バージョンはメジャータグでなく **パッチまでピン留め** し、辞書更新による突然の失敗を防ぐ。
- **設定ファイル**: [`.typos.toml`](../.typos.toml) に集約。詳細は [`docs/CONFIG_FILES.md`](./CONFIG_FILES.md) の `.typos.toml` 節を参照。要点は以下。
  - `default.extend-identifiers` / `default.extend-words` でプロジェクト固有の造語（`Unparseable` = URL パース不能を示すテストヘルパー識別子など）を allowlist。
  - `files.extend-exclude` で Xcode 生成物（`*.pbxproj` / `*.storyboard` / `*.xib` / `*.plist` 等）とバイナリ・辞書 pack を除外。`CHANGELOG.md` も Keep a Changelog 由来の過去記述を温存するため除外対象。
- **ローカル実行**: `make typos`（CI と同じ `.typos.toml` を参照）。自動修正は `make typos-fix`（`--write-changes`）。詳細は [`docs/DEV_COMMANDS.md`](./DEV_COMMANDS.md) を参照。
- **失敗時の対処**:
  1. ジョブログの typos セクションで、どのファイル / 行 / 単語が検知されたかを確認する
  2. ローカルで再現するには `make typos`（または `typos --config ./.typos.toml`）を実行する
  3. 本物の typo であれば本文を修正する。意図した綴り（商標・造語・別綴り）であれば [`.typos.toml`](../.typos.toml) の `extend-identifiers` / `extend-words` に追加する（追加理由を 1 行コメントで残すこと。ルールは `.typos.toml` 冒頭に明記）。
  4. 検査対象外にしたい生成物やバイナリが新たに追加された場合は `files.extend-exclude` を更新する。パターンは設定ファイル直下のコメントに揃える。

## 6. validate-cff

- **目的**: リポジトリ直下の [`CITATION.cff`](../CITATION.cff)（Citation File Format 1.2.0）がスキーマ的に正しいかを [`citation-file-format/cffconvert`](https://github.com/citation-file-format/cffconvert) の `--validate` モードで検証し、引用メタデータの破損を PR / push 時点で検知する。外部ネットワーク到達性には依存しない。
- **トリガー**:
  - `push`（`main` ブランチかつ `CITATION.cff` または本ワークフロー YAML の変更を含む場合）
  - `pull_request`（同上のパスフィルタ）
  - `workflow_dispatch`（手動実行）
- **権限**: `contents: read`（読み取り専用）
- **並行制御**: `concurrency: validate-cff-${{ github.ref }}` / `cancel-in-progress: true`
- **タイムアウト**: 5 分
- **依存**: Python 3.12 を `actions/setup-python@v5` で導入し、`cffconvert==2.0.0` を `pip install` で固定導入する。バージョンはピン留めしローカル (`make validate-cff`) と CI でズレないようにする。
- **失敗時の対処**:
  1. ジョブログで `cffconvert` の出力を確認し、どのキー・値がスキーマから外れているかを特定する
  2. ローカルで再現するには `make validate-cff`（もしくは `python -m pip install --user cffconvert==2.0.0 && cffconvert --infile CITATION.cff --validate`）を実行する
  3. YAML としての構文エラーは `.editorconfig` / エディタ側の YAML lint で、スキーマ違反は [Citation File Format 仕様](https://github.com/citation-file-format/citation-file-format) を参照して修正する

## 7. stale

- **目的**: 長期間更新のない Issue / Pull Request に対して自動的にラベル付け・通知を行い、一定期間経過後に自動でクローズする。個人メンテナの棚卸し負担を減らし、生きた課題に集中する。
- **トリガー**:
  - `schedule`: 毎日 01:30 UTC（JST 10:30）
  - `workflow_dispatch`（手動実行）
- **権限**: `issues: write` / `pull-requests: write`（ラベル付与・コメント・クローズに必要）
- **並行制御**: `concurrency: stale` / `cancel-in-progress: false`（クローズ処理の途中キャンセルを避ける）
- **タイムアウト**: 10 分
- **主要パラメータ**（詳細は [`stale.yml`](../.github/workflows/stale.yml) を参照）:

  | 項目 | Issue | PR |
  | :-- | :-- | :-- |
  | `stale` 判定までの日数 | 60 日 | 30 日 |
  | 自動クローズまでの猶予 | 14 日 | 14 日 |
  | 付与ラベル | `stale` | `stale` |

- **除外**（`exempt-*-labels` および `exempt-all-milestones: true`）:
  - Issue: `pinned` / `security` / `in-progress` / `help-wanted` / `good-first-issue`
  - PR: `pinned` / `security` / `in-progress` / `work-in-progress`
  - マイルストーン紐付きの Issue / PR は常に除外（計画的作業を尊重）
- **レートリミット対策**: `operations-per-run: 60`（1 回の実行で処理する上限）、`ascending: true`（古い順に処理し取りこぼしを減らす）
- **意図せずクローズされてしまった場合**:
  1. 該当 Issue / PR を再オープンする
  2. 継続対応する予定であれば `pinned` / `in-progress` などの除外ラベルを付与する
  3. マイルストーンを付与するのも有効（自動除外対象になる）

## 8. ワークフローを追加・変更する時のガイド

- **静的解析を通す**: 変更後は `actionlint` ワークフローが自動で走ります。ローカルで先に検証したい場合は `brew install actionlint && actionlint -color .github/workflows/*.yml` を実行してください。
- **権限は最小に**: 各ジョブの `permissions:` は必要な範囲だけを列挙します（デフォルトの `contents: read` を維持し、書き込みが必要なジョブでのみ拡張する）。
- **`concurrency` を設定する**: 同一 ref での多重実行や、日次バッチの同時実行を抑止するため、必ず `concurrency:` を設定してください。キャンセル可否（`cancel-in-progress`）は、途中中断が安全かどうかで判断します（例: `stale` は書き込みを伴うので `false`）。
- **`timeout-minutes` を設定する**: ハング時のランナー資源消費を抑えるため、想定実行時間の 1.5〜2 倍を目安に設定します。
- **サードパーティ Action は SHA ピン留めを検討**: セキュリティ上重要なジョブでは、`@v4` のようなタグ参照ではなく SHA によるピン留めを検討してください（現状はメジャータグ参照で運用）。
- **ドキュメント同期**: 新規ワークフローを追加した場合は、本ファイルの「[1. ワークフロー一覧](#1-ワークフロー一覧)」テーブルと個別節を追加し、[`docs/README.md`](./README.md) 側のインデックスも合わせて更新してください。

## 9. トラブルシューティング

- **ジョブが起動しない**
  - `paths:` フィルタで対象パスが除外されている可能性があります。`.github/workflows/*.yml` の `on:` セクションを確認してください。
  - `workflow_dispatch` で手動実行することでトリガーの問題を切り分けられます。
- **`actionlint` が特定のルールで誤検知する**
  - `.github/actionlint.yml`（または `.yaml`）で除外設定を追加できます。設定を追加した場合は、根拠と再検討時期をコメントで残してください。
- **`link-check` が特定ドメインで落ち続ける**
  - `--exclude` や `--exclude-file` を追加して除外する方針を検討します。プロジェクトとして生存性を確認したいドメインは、除外前に許容ステータスコードの追加で救えないかを検討してください。
- **`markdownlint` が広範囲で落ちる**
  - まず `.markdownlint-cli2.jsonc` 側で緩めるべきルールか個別の書式修正かを切り分けます。日本語ドキュメント特有の事情でルール自体を緩めるべきと判断した場合は、設定ファイル側にコメントで根拠を残します。ピン留めバージョン (`markdownlint-cli2@0.14.0`) 更新でルール挙動が変わった場合は、変更履歴をワークフローの冒頭コメントに追記します。
- **`typos` が意図した綴りで落ちる**
  - 商標名・プロジェクト固有の造語・別綴りが標準的な語など、本物の typo ではないケースは [`.typos.toml`](../.typos.toml) の `default.extend-identifiers`（識別子）/ `default.extend-words`（文中の単語）に追加します。追加時は「なぜ辞書に無いのか」を 1 行コメントで残す運用です（既存の `Unparseable` のコメントを参照）。Xcode 生成物など検査から外したいパスは `files.extend-exclude` を更新します。`crate-ci/typos@v1.29.4` のバージョンを上げる場合は、辞書更新で新たに検知されうる語彙がないかを PR 単位で確認してください。
- **`validate-cff` がスキーマエラーで落ちる**
  - `cffconvert --infile CITATION.cff --validate` のメッセージから違反キーを特定し、[Citation File Format 仕様](https://github.com/citation-file-format/citation-file-format) に沿って修正します。`cff-version` を上げる場合は `cffconvert` のピン留めバージョン (`2.0.0`) で対応しているかを事前確認してください。
- **`stale` が意図せず大量に走ってしまった**
  - `operations-per-run` を一時的に小さくして影響範囲を絞り、`exempt-*-labels` の付与漏れを見直します。既にクローズされた Issue / PR は再オープンしてから対応します。

## 変更履歴

- 2026-09: 初版作成。既存の `actionlint` / `link-check` / `stale` ワークフローを一次リファレンスとしてまとめた。
- 2026-11: `markdownlint` / `validate-cff` ワークフローを一覧テーブルと個別節に追記し、節番号を再採番 (`stale` を §4→§6 / ガイド §5→§7 / トラブルシューティング §6→§8)。`typos` ワークフローは #165 で別途追記予定のため本改訂では触れない旨を一覧直後に明記。
- 2026-12: `typos` ワークフローを一覧テーブルと個別節に追記し、節番号を再採番 (`typos` を §5 として挿入 / `validate-cff` §5→§6 / `stale` §6→§7 / ガイド §7→§8 / トラブルシューティング §8→§9)。テーブル直後にあった「#165 で別途追記予定」の注記を削除し、`markdownlint` 節のクロスリファレンス `スペルは typos` を [typos](#5-typos) への内部リンクに差し替え。トラブルシューティングにも `typos` 固有の項目を追加 (#165)。
