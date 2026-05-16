# Agent Quartet Harness (+ Security Gate)

> このプロジェクトは **Claude Code Secure Sandbox**（ホストから隔離・送信先 allowlist 済みの
> Docker コンテナ）の中で動いています。`--dangerously-skip-permissions` 前提の放置運用が安全に
> 行える環境です。スキャフォルドは ShinCode 氏の Agent Quartet Harness をベースに、
> **セキュリティ最優先**の要件を満たすゲートを追加しています。

## 使い方（業務要件を投げるだけ）

1〜4 行で作りたいものを `@planner` に渡すだけで、仕様 → 実装 → デザイン → セキュリティ監査 →
評価のパイプラインが回り、固定基盤の上にアプリが完成します。

```
@planner 沖縄2泊3日の旅行のしおりサイト。日程・持ち物・予算・地図リンクを家族で共有したい。
@generator Sprint 1を実装して
@designer Sprint 1のデザインを仕上げて
@security-auditor Sprint 1のセキュリティを監査して
@evaluator Sprint 1を評価して
```

## エージェント・オーケストレーション

このハーネスは5つのサブエージェントによるパイプラインで開発を進める。

### パイプライン

```
@planner → @generator → @designer → @security-auditor → @evaluator
                ↑                                              │
                └──────── 不合格時のフィードバック ──────────────┘
```

### 各エージェントの役割

| エージェント | 役割 | 入力 | 出力 |
|---|---|---|---|
| `@planner` | 仕様策定 | ユーザーの短いプロンプト | `/docs/spec.md`, `/docs/sprints/sprint-N.md` |
| `@generator` | 機能実装 | スプリント契約 | 動作するコード + 完了報告 |
| `@designer` | UI仕上げ | デザイントークン + 参考画像 + Generator の出力 | スタイル適用済みコード + 完了報告 |
| `@security-auditor` | セキュリティ監査 | 実装コード + `/SECURITY-BASELINE.md` | 脆弱性レポート + 合否（必須ゲート） |
| `@evaluator` | QAテスト | スプリント契約 + Playwright MCP | 合格 or 不合格（修正指示付き） |

### スプリント実行手順

各スプリントは以下の順序で実行する。**順序を飛ばしてはならない。**

#### 1. 計画フェーズ（初回のみ）
- `@planner` にプロダクトの概要を渡す
- `/docs/spec.md` と `/docs/sprints/sprint-N.md` が生成される
- ユーザーが確認・承認してから次へ進む

#### 2. 実装フェーズ
- `@generator` に対象スプリント番号を指示する
- Generator は `/docs/sprints/sprint-N.md` の契約条件を全て満たすコードを書く
- 実装時は `/SECURITY-BASELINE.md` のセキュア・バイ・デフォルト原則に従う
- UIは機能的に必要な最低限でよい（Designer が磨く）

#### 3. デザインフェーズ
- `@designer` に対象スプリント番号を指示する
- Designer は以下を読み込んでUIを仕上げる:
  - `/docs/design-tokens.md` — デザイントークン
  - `/docs/design-references/` — 参考画像
  - Generator の完了報告
- **機能を壊してはならない**

#### 4. セキュリティ監査フェーズ（必須ゲート / スキップ禁止）
- `@security-auditor` に対象スプリント番号を指示する
- `/SECURITY-BASELINE.md` の全項目に対して実装コードを監査する
- **Critical / High の脆弱性が 1 件でも残っていれば不合格** → `@generator` に戻す
- Mock/POC であっても脆弱性は許容しない（ユーザーの絶対要件）

#### 5. 評価フェーズ
- `@evaluator` に対象スプリント番号を指示する
- Evaluator は Playwright MCP で実際にアプリを操作してテストする
- 判定基準:
  - スプリント契約の全条件を満たしているか
  - デザイン4基準（デザインの質、オリジナリティ、クラフト、機能性）が閾値以上か
  - **security-auditor が合格を出しているか**（未合格なら自動不合格）
  - エッジケースで壊れないか

#### 6. フィードバックループ（不合格時）
- 不合格を出したエージェントの修正指示に従って該当エージェントに戻す:
  - **機能の不具合** → `@generator` に戻す
  - **デザインの問題** → `@designer` に戻す
  - **セキュリティ問題** → `@generator` に戻す（修正後は必ず `@security-auditor` で再監査）
- 修正後、再度該当ゲート → `@evaluator` で評価する
- **合格するまでこのループを繰り返す**
- 合格したら次のスプリントへ進む

### ファイル構成

```
/SECURITY-BASELINE.md          # セキュア・バイ・デフォルト恒久ルール（全Sprint共通）
/docs/
├── spec.md                    # 製品仕様書（Planner が生成）
├── design-tokens.md           # デザイントークン（ユーザーが用意 / 既定値あり）
├── design-references/         # 参考画像（ユーザーが用意）
│   └── *.png / *.jpg
└── sprints/
    ├── sprint-1.md            # Sprint 1 計画と契約
    ├── sprint-2.md            # Sprint 2 計画と契約
    └── ...
```

### ルール

- スプリントは必ず番号順に実行する。Sprint 2 を Sprint 1 より先に実行してはならない
- security-auditor と evaluator の両方が合格を出すまで次のスプリントに進んではならない
- 各エージェントは自分の責務範囲外の作業をしてはならない:
  - Planner は実装詳細に踏み込まない
  - Generator は仕様変更をしない
  - Designer は機能追加・ロジック変更をしない
  - Security-auditor は自分でコードを修正しない（指摘と修正指示まで）
  - Evaluator は自分でコードを修正しない
- デザイントークンと参考画像が `/docs/` に存在しない場合、Designer フェーズの前にユーザーに用意を依頼する（`/docs/design-tokens.md` には既定値が入っているのでそのままでも可）

## セキュリティ最優先（このプロジェクト共通の絶対条件）

- 「Mock だから」「POC だから」を脆弱性を残す言い訳にしない。**顧客に見せる前提**で作る
- 実装・監査の判断基準はすべて `/SECURITY-BASELINE.md` に従う
- 秘密情報（API キー・トークン・接続文字列）をコードやリポジトリに**絶対に書かない**。`.env` を使い `.env.example` のみコミット
- 外部送信はサンドボックスのファイアウォールで allowlist 制限されている。許可外ドメインへの通信が必要になったら、勝手に回避せずユーザーに報告する
