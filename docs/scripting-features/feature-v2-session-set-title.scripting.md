# Feature: [v2] session/set_title (client-set session titles)

## Goal

Kanban issue `1797232459511-v2-session-set_title-クライアントによるセッションタイトル設定-の対応` (project pharo-acp).

`ACP2ClientConnection` / `ACP2Client` can rename a session through `session/set_title`, gated on the agent's `session.title` capability and on the required params, and answer the title the agent stored. Done when the tests listed under 完了条件 in the spec exist and the full ACP2-Tests package passes, with no change to the v1 ACP-* packages. The full spec is embedded in the script.

## Orchestration Shape

sequential: implement (TDD) → review → fix → lint & finish, all via claude (one `seq:` per phase). No design phase: the spec names every class and method, and they follow existing patterns.

## Working Directory

`/home/mumez/git/pharo-acp.ab-1797232459511` (branch `ab-1797232459511`, based on `v2_dev`)

## Script

```Smalltalk
| script environment issueContext |
environment := 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp.ab-1797232459511 (a git worktree; Tonel sources in src/, ACP v2 code in the ACP2-* packages). Read CLAUDE.md and CLAUDE.local.md first. Work only inside this directory.
Pharo image: before using any smalltalk-interop MCP tool, call its reset_connection tool with port 2303 and confirm with a trivial eval. The default port and port 2302 are images of other sessions; never connect, import or test there. This image also runs the orchestration that started you, so do not quit, save or restart it, and do not import the v1 ACP-* packages.
The image is headless: an unhandled error in a forked process makes it quit and kills this whole orchestration (a previous run died this way, from a doesNotUnderstand: inside a forked block of a test). So never run code that can raise an unhandled error in a fork: every forked block in the tests must catch Error (not only ACP2RequestError), hand it to the test process, and let the test fail there. Evaluate risky expressions inside on: Error do: as well. If a PharoDebug.log appears in the repository root, delete it at the end of your phase.
Do not commit or push; leave all changes uncommitted. Ignore docs/scripting-features/feature-v2-session-set-title.scripting.md: it is the script of this run.

'.
issueContext := '=== ISSUE ===
Kanban-lo issue id: 1797232459511-v2-session-set_title-クライアントによるセッションタイトル設定-の対応
You can read the whole issue with the kanban-lo skill (fetch-issue) if you need more detail. Do NOT change the issue: its state is managed elsewhere. The spec below wins over anything else you read there.

=== BACKGROUND (copied unchanged from the issue; where it conflicts with the spec, the spec wins) ===
2026-12-09 に Client-set session titles が安定化した (https://agentclientprotocol.com/announcements/session-titles-stabilized)。v2 の stable schema では v2.0.0-beta.7 で入った。クライアントは、セッションを開かずに session/set_title で名前を変えられる。Agent は保存したタイトルを返し、その後は生成したタイトルで置き換えない。

参照: ../typescript-sdk/src/v2/schema/types.gen.ts (SessionCapabilities.title、SessionTitleCapabilities、SetSessionTitleRequest、SetSessionTitleResponse)、src/v2/acp.ts のコメント、https://agentclientprotocol.com/protocol/v2/session-titles

## Capability
- SessionCapabilities に `title?: SessionTitleCapabilities | null` が追加された。`{}` なら、クライアントがタイトルを設定できる
- Agent は、この capability を広告しているかどうかに関係なく、session/list と session_info_update でタイトルを報告する
- ACP2SessionCapabilities に supportsTitle (相当) を追加する

## session/set_title (client → agent のリクエスト)
- params: `sessionId` (必須)、`title` (必須、null 不可、プレーンテキスト)、`_meta?`
- クライアントは、Agent が session.title を広告しているときだけ呼ぶ。ACP2ClientConnection / ACP2Client で capability を確認する (既存の capability ゲートと同じ形)
- セッションはこの接続で開いている必要がない。session/list で見つけたセッションの名前も変えられる。ACP2Client のアクティブなセッションの確認 (tool_call/cancel などのゲート) を、このメソッドには適用しないこと
- 存在しないセッションは -32002、Agent が受け付けないタイトル (正規化した後に空になるものを含む) は -32602
- response (SetSessionTitleResponse): `title` (必須)。Agent が正規化 (前後の空白の除去や切り詰め) したタイトルが返る。クライアントは送ったタイトルではなく、このタイトルを表示すべき (SHOULD)。session_info_update を待つ必要はない
- 再送してよいリクエストに含まれる

訂正: session/set_title が v2 の stable schema に入ったのは v2.0.0-beta.6 (SDK 2.14.0、コミット c9ff717)。上の「beta.7」は誤り。

=== SPEC (copied unchanged from the issue) ===
## 明確化された仕様 (2026-12-21)

### 振る舞い
- `ACP2ClientConnection >> setSessionTitle:` は `session/set_title` を送り、結果を `ACP2SetSessionTitleResponse` で返す。引数は params オブジェクトまたは Dictionary (既存メソッドと同じ)。`_meta` は Dictionary で渡せばそのまま送られる
- 返り値の `title` は Agent が保存したタイトル。送ったタイトルと異なっていても、応答の値をそのまま返す
- 送信前に次の順で検査し、該当したら何も送信せず `ACP2RequestError` (`isInvalidParams`、-32602) を signal する
  1. Agent が `session.title` を広告していない (`title` キーなし、`null`、`session` 自体がない、initialize 前を含む)
  2. `sessionId` がない、または文字列でない
  3. `title` がない、nil、または文字列でない
- 空文字や空白だけの `title` はそのまま送る。trim や切り詰めもしない (正規化と拒否は Agent の責任)
- セッションがこの接続で開いているかは確認しない。`sessionStates` は参照も変更もしない
- Agent のエラー応答は `ACP2RequestError` になる: -32002 は `isSessionNotFound`、-32602 は `isInvalidParams`。自動再送はしない

### 変更対象
- `ACP2Constants`: `ACP2MethodSessionSetTitle := ''session/set_title''` (import 後に `ACP2Constants initialize` を実行)
- `ACP2SessionCapabilities`: `title` (生の Dictionary または nil)、`isTitleSupported`、`enableTitle` (`delete` / `isDeleteSupported` / `enableDelete` と同じ形。専用の capability クラスは作らない)
- `ACP2AgentCapabilities`: `isTitleSupported`
- 新規 `ACP2SetSessionTitleParams` (`ACP2SessionIdParams` のサブクラス): `title` / `title:`
- 新規 `ACP2SetSessionTitleResponse` (`ACP2Values` のサブクラス): `title`
- `ACP2Request class >> setSessionTitle:`
- `ACP2ClientConnection` と `ACP2Client`: `setSessionTitle:` / `setSessionTitleBy:` (`ACP2Client` は委譲のみ)
- 新規クラスのコメントと、変更したクラスのコメント (公開API、送信前検査の説明)

### 完了条件
- 次のテストがあり、ACP2-Tests がすべて通る (ACP-* には変更なし)
  - capability: `{}` で true、キーなしと `null` で false、`enableTitle` のシリアライズ
  - `ACP2Request` のメソッド名と params
  - `setSessionTitleBy:` が正しいリクエストを送り、送ったものと異なる正規化後の `title` が返る
  - 一度も開いていないセッション ID でも送信される
  - 未広告、initialize 前、`sessionId` / `title` の欠落や非文字列で、送信せずに `isInvalidParams`
  - 空文字の `title` は送信される
  - Agent の -32002 / -32602 が、それぞれ `isSessionNotFound` / `isInvalidParams` の `ACP2RequestError` になる

### スコープ外
- v1 (ACP-*) の対応
- `setTitle:forSession:` のような簡易メソッド
- タイトルのローカル保持、`session_info_update` の処理や表示の変更 (`title` は既に読める)
- `session/delete` など、既存メソッドへの capability ゲートの追加 (現状 `deleteSession:` にはゲートがない)

### Q&A
- Q: 公開APIの形は? → A: 既存と同じ `setSessionTitle:` / `setSessionTitleBy:`。型付きの response を返す (本文の例 `setTitle:forSession:` は採用しない)
- Q: 送信前に値も検査するか? → A: 必須チェックのみ。空タイトルの判断は Agent に任せる
- Q: workingDir は? → A: /home/mumez/git/pharo-acp

=== CODEBASE NOTES (not part of the spec; verify them yourself) ===
- The code lives in the worktree /home/mumez/git/pharo-acp.ab-1797232459511, not in the /home/mumez/git/pharo-acp checkout named in the Q&A. Edit files only in the worktree. The TypeScript SDK is at /home/mumez/git/typescript-sdk (read-only reference).
- ACP2RequestError>>isSessionNotFound is true only for code -32002 whose data is a dictionary with a sessionId key. A -32002 without such data does not count. Do not change this; use an error with that data in the test (ACP2ClientConnectionTest already has a sessionNotFoundError helper).
- ACP2Constants declares each constant in classVars as well as in initializeClientToAgentMethods; both need the new name.
- ACP2ClientConnection>>agentCapabilities answers empty capabilities before initialize, so the not-initialized case needs no separate check.
- ACP2ClientTest has a list of delegated selectors (near #setConfigOption: #setConfigOptionBy:); the new facade selectors belong there.
- Class comments that list methods or subclasses and are affected: ACP2ClientConnection, ACP2Client, ACP2SessionCapabilities, ACP2AgentCapabilities, ACP2SessionIdParams, and ACP2Request if its list warrants it.
=== END OF ISSUE CONTEXT ==='.
script := AgenticBrowser scriptBy: [ :builder |
	builder sharedDirectoryPath: '/home/mumez/git/pharo-acp.ab-1797232459511'.

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Implement (TDD): v2 session/set_title'.
			t prompt: environment , 'Implement session/set_title for ACP v2 with TDD, following the SPEC below.
A previous run was interrupted after writing tests only. They are still uncommitted: src/ACP2-Tests/ACP2SessionTitleTest.class.st (new) plus additions to ACP2RequestTest and ACP2ClientTest. They have never passed. Check them against the SPEC and continue from them instead of starting over.
1. Complete the failing SUnit tests in src/ACP2-Tests, covering every item under the completion conditions. Before the first run: (a) make every forked block in ACP2SessionTitleTest catch Error as described above, and (b) add and import stubs for every new class and method the tests call (stub methods answer nil and send nothing), so that nothing is undefined. Then import the tests and confirm they fail for the right reason. Follow the existing ACP2ClientConnectionTest / ACP2TestTransport patterns and the async test stability rule in CLAUDE.md; use timeouts on semaphores so a failure cannot hang.
2. Implement the production code in the ACP2-* Tonel files. Never touch the v1 ACP-* packages. Use the smalltalk-developer skill for Tonel style.
3. Import the changed packages with absolute paths, in the load order of src/BaselineOfACP, and evaluate ACP2Constants initialize after importing.
4. Run the new tests and then the full ACP2-Tests package until green.
5. Update the class comments named in the spec.
Keep the Tonel files in src/ as the source of truth. Finish by listing the changed and new files and the test results.

' , issueContext.
			t goal: 'all SUnit tests added for session/set_title and the full ACP2-Tests package pass in the image on port 2303' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Review: v2 session/set_title'.
			t prompt: environment , 'The previous phase implemented session/set_title for ACP v2. Use a code review skill to comprehensively review ALL uncommitted changes. Run git diff for modified files, and also run git status --short and read every untracked source file in full, because git diff omits new classes.
Judge the changes against the SPEC below: every deviation from the spec counts as a finding, even where some other document or comment agrees with it. Check in particular the order of the pre-send checks, that nothing is sent when a check fails, that empty and blank titles are sent untouched, that sessionStates is neither read nor changed, that every completion condition has a test, that tests cannot hang, that class comments are accurate, and that v1 ACP-* packages are unchanged.
Report concrete findings (file, method, problem, suggested fix, severity) as a numbered list. Do NOT fix anything.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Fix review findings: v2 session/set_title'.
			t prompt: environment , 'The review of the uncommitted ACP v2 session/set_title changes is given as the previous topic result. Address each finding in the ACP2-* Tonel sources under src/. If a finding is wrong or not worth changing, skip it with a one-line reason. The SPEC below is only for judging whether a finding is right: fix the findings, not other gaps you notice (report those instead).
Then re-import the changed packages with absolute paths, evaluate ACP2Constants initialize, and re-run the affected tests. Reply with a table of findings (fixed or skipped, with the reason) and the test results.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Lint and finish: v2 session/set_title'.
			t prompt: environment , 'You are finishing the ACP v2 session/set_title feature. Find the changed and new Tonel files with git status --short.
1. Run the st-lint skill (or the smalltalk-validator MCP lint and validate tools) on every changed or new .st file, and check them against the style guide section of the smalltalk-developer skill. Fix what they report about code this feature added or changed; leave unrelated existing code alone.
2. Re-import the changed packages with absolute paths, in the load order of src/BaselineOfACP, and evaluate ACP2Constants initialize.
3. Run the full ACP2-Tests package and report the pass, fail and error counts. Also run ACP-Tests as already loaded, to confirm v1 is unaffected. Fix any failure caused by this feature.
Report the lint results, the fixes made, and the final test counts per package.' ]
	} agentBy: [ :a | a claude ] ].
script settings orchestrationStepWaitTimeoutSeconds: 1800.
script forkRunThen: [ :orc | Transcript crShow: 'Done: ' , orc result ]
	onTimeout: [ :timeoutStep :ex | Transcript crShow: 'Timed out: ' , timeoutStep printString ].
script register
```

## How to run

Paste the script above into a Pharo Playground, or ask the assistant to run it via st-eval. `forkRunThen:onTimeout:` runs the orchestration in the background and returns immediately. Check progress with `AbOrchestrationManager default orchestrationAt:` and the id returned by `register`.
