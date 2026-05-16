# korea-trip

Claude Code Secure Sandbox で生成された隔離プロジェクトです。

## 起動
1. Cursor でこのフォルダを開き「Reopen in Container」
   または `/Users/r/Desktop/claude-sandbox/.devcontainer/standalone-run.sh` をこのディレクトリで実行
2. ターミナルで `claude`（初回はブラウザ認証 / 2回目以降は不要）
3. 要件を投げる:

   ```
   @planner （ここに作りたいものを1〜4行で）
   @generator Sprint 1を実装して
   @designer Sprint 1のデザインを仕上げて
   @security-auditor Sprint 1のセキュリティを監査して
   @evaluator Sprint 1を評価して
   ```

詳細は CLAUDE.md と SECURITY-BASELINE.md を参照。
