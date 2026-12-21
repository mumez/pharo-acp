# Feature: [v2] auth/status と auth/status_update の対応

## Goal

Kanban issue `1797232459010-v2-auth-status-と-auth-status_update-の対応` (project pharo-acp).

ACP2 clients can query `auth/status` when the agent advertises `capabilities.auth.status`, and receive `auth/status_update` in their handler, both as a typed `ACP2AuthStatus`. Personal account data stays out of `printString` and the Transcript. Done means the completion conditions (完了条件) of the agreed spec embedded in the script hold: the listed tests exist, ACP2-Tests passes, and no v1 (`ACP-*`) code changed.

## Orchestration Shape

sequential: implement (TDD) → review → fix → lint & finish, all via claude (one `seq:` per phase). No design phase: the agreed spec already names the classes and methods.

## Working Directory

`/home/mumez/git/pharo-acp.ab-1797232459010` (worktree of pharo-acp, based on `v2_dev`)

## Script

````Smalltalk
| script environment issueContext |
environment := 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp.ab-1797232459010 (a git worktree; Tonel sources in src/, ACP v2 code in the ACP2-* packages). Read CLAUDE.md and CLAUDE.local.md first. Work only inside this directory.

Pharo image: before any other smalltalk-interop MCP call, call its reset_connection tool with port 2302, then eval "Smalltalk imagePath" and check that the path is under /home/mumez/git/pharo-acp.ab-1797232459010/pharo-dev-spaces/slots/slot1. The default port is wrong. If the check fails, stop and report it. This image also runs the orchestration that started you: never quit, restart, save or reset it, and never import the v1 ACP-* packages into it. pds.json, pds-context.json and pharo-dev-spaces/ are local tooling: ignore them.

Leave all changes uncommitted. Do not commit, push, switch branches or stash.
'.
issueContext := '=== ISSUE CONTEXT ===
Kanban issue id: 1797232459010-v2-auth-status-と-auth-status_update-の対応
You can read the whole issue with the kanban-lo skill (fetch-issue) if you need more detail. Do not change the issue in any way; another session owns its state. The agreed spec below wins over anything else you read there.

=== BACKGROUND (copied from the issue; the agreed spec wins where they conflict) ===
2026-12-07 に Authentication status が安定化した (https://agentclientprotocol.com/announcements/auth-status-stabilized)。v2 の stable schema では v2.0.0-beta.6〜beta.7 で入った。v1 と v2 で method・notification・capability は同じ。クライアントは session/new が失敗する前に、サインインを促すかどうかを決められる。

参照: ../typescript-sdk/src/v2/schema/types.gen.ts (AgentAuthCapabilities、AuthStatusCapabilities、AuthStatusRequest、AuthStatusResponse、AuthState、AuthAccount、AuthStatusUpdateNotification)、https://agentclientprotocol.com/protocol/v2/authentication#authentication-status

## Capability
- AgentAuthCapabilities に `status?: AuthStatusCapabilities | null` が追加された。`{}` なら、Agent が auth/status に応答し、auth/status_update を送れることを示す
- ACP2AgentAuthCapabilities に supportsStatus (相当) を追加する

## auth/status (client → agent のリクエスト)
- params: `_meta` だけ (固有のパラメータはない)
- クライアントは、Agent が auth.status を広告していないときに呼んではならない (MUST NOT)。ACP2ClientConnection / ACP2Client で capability を確認してから送る (未広告ならエラーにする。既存の capability ゲートと同じ形)
- Agent は状態を変えてはならず、-32000 (Authentication required) で拒否してはならない
- response (AuthStatusResponse): `state` (必須) と `accounts?` (AuthAccount の配列。省略と空は同じ意味)
  - AuthState: `authenticated` | `unauthenticated` | `not_required` | `unknown` | 任意の文字列。知らない値は `unknown` として扱わなければならない (MUST)。isAuthenticated / isUnauthenticated / isNotRequired / isUnknown を用意する
  - AuthAccount: `label` (必須)、`description?`、`active?`、`name?`、`email?`、`organization?`。どれも表示専用。安定した識別子として使ってはならない (MUST NOT)。name / email / organization をログに出したり外部に送ったりすべきでない (SHOULD NOT)。ACP2TranscriptHandler などで表示するときもこの点に注意する
- 再送してよいリクエストに含まれる

## auth/status_update (agent → client の notification)
- params は AuthStatusResponse と同じフィールド (state、accounts?)。毎回が完全なスナップショットで、クライアントが持っている状態を置き換える。セッション単位ではなく接続全体に適用される
- initialize の後ならいつでも届き得る。ACP2ClientHandler に受信用のハンドラメソッドを追加し、ACP2ClientConnection で登録する

範囲外: v1 側の対応 (schema v1.36〜v1.38。同じ形なので ACP2 の実装を移植できる)

訂正: auth status が v2 の stable schema に入ったのは v2.0.0-beta.5 (SDK 2.13.0、コミット a9fa13c)。上の「beta.6〜beta.7」は誤り。

=== AGREED SPEC (copied from the issue, unabridged) ===
## 明確化された仕様 (2026-12-21)

### 振る舞い
- Capability: `capabilities.auth.status` が `{}` なら対応、省略または `null` なら未対応と判定する。
- `auth/status`: 対応を広告している Agent にだけ送り、応答を `ACP2AuthStatus` で返す。
  - 未広告のとき (initialize の前を含む) は、何も送らずに `ACP2RequestError invalidParams:` を signal する。メッセージは `Auth status not advertised by the agent`。既存の systemPrompt などのゲートと同じ形。
  - Agent がエラーを返したときは、他のリクエストと同じくそのまま伝わる。
- `auth/status_update`: params を `ACP2AuthStatus` にしてハンドラの `authStatusUpdate:` に渡す。capability の広告の有無は確認しない。ハンドラの既定動作は無視。
- 最新の auth status は `ACP2ClientConnection` / `ACP2Client` で保持しない。必要な側がハンドラなどで保持する。
- `ACP2AuthStatus`
  - `state` は受け取った値をそのまま返す。
  - `isUnknown` は、`unknown`、知らない値 (`_` で始まる値を含む)、値がない場合のすべてで true。`isAuthenticated` / `isUnauthenticated` / `isNotRequired` は完全一致のときだけ true。
  - `accounts` は `ACP2AuthAccount` の配列。省略、`null`、配列以外なら空。Dictionary でない要素は除く。
- `ACP2AuthAccount`: 省略と `null` はどちらも nil を返す。`isActive` は `active` が true のときだけ true。
- 個人情報: 両クラスで `printOn:` を上書きする。アカウントは `label` と `active` だけ、ステータスは `state` と各アカウントの `label` だけを出力する。name / email / organization、`_meta`、未知のキーは出力しない。アクセサと `asDictionary` は元の値をそのまま返す。
- `ACP2TranscriptHandler`: `authStatusUpdate:` で `state` と、各アカウントの `label`・`description`・`active` を書く。name / email / organization は書かない。

### 変更対象
- ACP2-DataTypes
  - `ACP2Constants`: `ACP2MethodAuthStatus` (`auth/status`)、`ACP2MethodAuthStatusUpdate` (`auth/status_update`)。import 後に `ACP2Constants initialize` を実行する。
  - `ACP2AgentAuthCapabilities`: `status` / `isStatusSupported` / `enableStatus` (`ACP2SessionCapabilities` の delete と同じ形)。「フィールドは未定義」というクラスコメントも直す。
  - 新規 `ACP2AuthStatus` (応答と notification で共用): `state` / `accounts` / `isAuthenticated` / `isUnauthenticated` / `isNotRequired` / `isUnknown`
  - 新規 `ACP2AuthAccount`: `label` / `description` / `active` / `isActive` / `name` / `email` / `organization`。表示専用で、識別子に使ってはならないことをクラスコメントに書く。
- ACP2-Protocol: `ACP2Request class >> authStatus: aParamsOrDictionary`
- ACP2-Client
  - `ACP2ClientConnection` と `ACP2Client`: `authStatus` (引数なし。通常はこちら) と `authStatus: aParamsOrDictionary` (`_meta` を付ける場合)。固有のパラメータがないので、Params クラスと `authStatusBy:` は作らない。
  - `ACP2ClientConnection >> registerHandlers`: `auth/status_update` の登録を追加
  - `ACP2ClientHandler >> authStatusUpdate: anACP2AuthStatus` (既定は無視)、`ACP2TranscriptHandler` で上書き
- 関係するクラスコメントを更新する。

### 完了条件
- 次のテストがあり、ACP2-Tests がすべて通る。
  - capability: `{}` / 省略 / `null` の判定
  - ゲート: 広告ありなら `auth/status` を送って型付きの応答を返す。広告なしと initialize 前は invalidParams になり、何も送信されない
  - 4 つの state、知らない値、`_` で始まる値、state なしの判定
  - accounts: 省略 / `null` / 空 / 複数、任意フィールドの省略と `null`
  - `auth/status_update` が `ACP2AuthStatus` としてハンドラに届く。既定のハンドラではエラーにならない
  - `printString` と Transcript の出力に name / email / organization が含まれない
- v1 (ACP-*) のコードに変更がない。

### スコープ外
- v1 側の対応
- 最新の auth status の保持
- `state` に応じた自動ログインや、`session/new` の自動的な抑止・再試行
- リクエストの自動再送 (本文の「再送してよいリクエスト」は仕様上の性質で、今回は実装しない)
- Agent 側の実装

### Q&A
- Q: workingDir は？ → A: `/home/mumez/git/pharo-acp`
- Q: 最新の auth status を保持するか？ → A: 保持しない
- Q: `printString` での個人情報の扱いは？ → A: `printOn:` を上書きして伏せる
- Q: Transcript に何を書くか？ → A: state と、アカウントの label・description・active

=== CODEBASE NOTES (not part of the spec; verify them yourself) ===
- The working branch of this worktree is up to date with v2_dev. The issue names `/home/mumez/git/pharo-acp` as workingDir in its Q&A; that is the main checkout. Work only in /home/mumez/git/pharo-acp.ab-1797232459010.
- `ACP2AgentCapabilities >> auth` is nil when the agent sends no auth object, and `ACP2ClientConnection >> agentCapabilities` answers an empty ACP2AgentCapabilities before initialize. The gate must handle auth being nil in both cases.
- An explicit JSON null is stored in rawValues as a key whose value is nil, so `at:ifAbsent:` already answers nil for it. Verify this for `status`, `accounts` and the optional account fields.
- `ACP2Values` has `dataTypeValuesFromRawArrayLikeValue:for:`, which already drops entries that are not Dictionaries and answers empty for a value that is not an array (`ACP2AuthMethod >> env` uses it). Check that an accounts value of nil also gives an empty collection.
- `_meta` received from the agent stays in rawValues, not in extraProperties, and `ACP2Values >> printOn:` prints all rawValues. This is why both classes need their own printOn:. `label` and `state` can be missing, so printing must not fail on nil.
- `ACP2ClientConnection >> login:` and `logout:` have no gate; the gate form to copy is the capability check in `validateSystemPromptIn:`.
- `ACP2MockHandler` (ACP2-Tests) records callbacks but has nothing for auth status, so it needs an addition for the notification tests.
- The class comment of `ACP2AgentCapabilities` also describes auth. Check whether it needs an update.
- The TypeScript types are in /home/mumez/git/typescript-sdk/src/v2/schema/types.gen.ts (the relative path ../typescript-sdk also works from the worktree).
=== END OF ISSUE CONTEXT ==='.
script := AgenticBrowser scriptBy: [ :builder |
	builder sharedDirectoryPath: '/home/mumez/git/pharo-acp.ab-1797232459010'.

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Implement (TDD): v2 auth status'.
			t prompt: environment , '
Implement the feature described in the issue context below with TDD, following the agreed spec exactly:
1. Write the failing SUnit tests in src/ACP2-Tests first, covering every item of the completion conditions (完了条件). Import them and confirm that they fail. Follow the existing ACP2ClientConnectionTest / ACP2TestTransport patterns and the async test stability rule in CLAUDE.md.
2. Implement the production code in the ACP2-* Tonel files under src/. Use the smalltalk-developer skill for Tonel style. Never touch the v1 ACP-* packages.
3. Import the changed ACP2-* packages with absolute paths, in the load order of src/BaselineOfACP, and run ACP2Constants initialize after the import.
4. Run the new tests and then the whole ACP2-Tests package until they are green.
5. Update the class comments of the classes you changed.

The Tonel files in src/ are the source of truth: if you change code in the image, export it back. Finish by listing the changed and new files and the test results.

' , issueContext.
			t goal: 'all SUnit tests added for auth/status and auth/status_update, and the whole ACP2-Tests package, pass in the image' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Review: v2 auth status'.
			t prompt: environment , '
The previous phase implemented the feature described in the issue context below. Use a code review skill to comprehensively review ALL uncommitted changes. Run git diff for the modified files. Also run git status --short and read every untracked source file in full, because git diff omits new classes.

Judge the changes against the agreed spec. Every deviation from the spec counts as a finding. Check in particular: the gate sends nothing when status is not advertised or before initialize; unknown, _-prefixed, missing and non-string states; malformed accounts; name, email, organization, _meta and unknown keys never reach printString or the Transcript; the notification reaches the handler without a capability check; missing tests; tests that can hang; stale class comments; Tonel and Smalltalk style; and accidental changes to v1 ACP-* packages.

Report concrete findings (file, method, problem, suggested fix, severity) as a numbered list. If there are none, say so. Do NOT fix anything.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Fix review findings: v2 auth status'.
			t prompt: environment , '
The review findings for the uncommitted changes are given as the previous topic result. Address each finding in the ACP2-* Tonel sources under src/. If a finding is wrong, skip it and give a one-line reason. Use the issue context below only to judge whether a finding is right: fix the findings, not other gaps you notice (report those instead).

After the fixes, re-import the changed packages with absolute paths, run ACP2Constants initialize, and re-run the affected tests. Reply with a list of the findings (fixed, or skipped with the reason), any other gaps you noticed, and the test results.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Lint and finish: v2 auth status'.
			t prompt: environment , '
You are finishing the ACP v2 auth/status and auth/status_update feature. Find the changed and new Tonel files with git status --short.
1. Run the st-lint skill (or the smalltalk-validator MCP lint and validate tools) on every changed or new .st file, and check them against the style guide section of the smalltalk-developer skill. Fix what they find in the code this feature added or changed. Do not refactor code that was there before.
2. Re-import the changed ACP2-* packages with absolute paths, in the load order of src/BaselineOfACP, and run ACP2Constants initialize.
3. Run the full ACP2-Tests package and report the pass, fail and error counts. Fix any failure this feature caused.
4. Run git status --short and confirm that no file under src/ACP-* (v1) changed.
Report the lint results, the fixes made, the final test counts, and the list of changed and new files.
' ]
	} agentBy: [ :a | a claude ] ].
script settings orchestrationStepWaitTimeoutSeconds: 1800.
script forkRunThen: [ :orc | Transcript crShow: 'Done: ' , orc result ]
	onTimeout: [ :timeoutStep :ex | Transcript crShow: 'Timed out: ' , timeoutStep printString ].
script register
````

## How to run

Paste the script above into a Pharo Playground, or ask the assistant to run it via st-eval. `forkRunThen:onTimeout:` runs the orchestration in the background and returns immediately — watch for the completion block's own report (e.g. via Transcript), the `onTimeout:` block's report if a step stalls, or check progress with `AbOrchestrationManager default orchestrationAt:` and the id returned by `register` (the value of the script's last expression: in a Playground, select the whole script and use "Print it" to see it; via st-eval it is the returned result).
