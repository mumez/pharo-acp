# Feature: [v2] session/options と session/new・resume の初期 configOptions の対応

## Goal

Kanban issue `1798547841500-v2-session-options-と-session-new・resume-の初期-configoptions-の対` (project pharo-acp).

`ACP2ClientConnection` / `ACP2Client` can query a session's options through `session/options`, and `session/new` / `session/resume` can carry initial `configOptions`, both gated on the agent's `session.options` capability and checked before sending. Config option and group IDs are read from the v2 keys `configId` / `groupId`. Done when the tests listed under 完了条件 in the spec exist, the full ACP2-Tests package passes, and ACP2SmokeTest passes against the SDK 2.16.1 example, with no change to the v1 ACP-* packages. The full spec is embedded in the script.

## Orchestration Shape

sequential: implement (TDD) → review → fix → lint & finish, all via claude (one `seq:` per phase). No design phase: the spec names every class and method, and they follow existing patterns.

## Working Directory

`/home/mumez/git/pharo-acp.ab-1798547841500` (branch `ab-1798547841500`, fast-forwarded to `v2_dev`)

## Script

````Smalltalk
| script environment issueContext |
environment := 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp.ab-1798547841500 (a git worktree; Tonel sources in src/, ACP v2 code in the ACP2-* packages). Read CLAUDE.md and CLAUDE.local.md first. Work only inside this directory.
Pharo image: before using any smalltalk-interop MCP tool, call its reset_connection tool with port 2302 and confirm with a trivial eval. Other ports are images of other sessions; never connect, import or test there. This image also runs the orchestration that started you, so do not quit, save or restart it, and do not import the v1 ACP-* packages.
The image is headless: an unhandled error in a forked process makes it quit and kills this whole orchestration. So never run code that can raise an unhandled error in a fork: every forked block in the tests must catch Error (not only ACP2RequestError), hand it to the test process, and let the test fail there. Evaluate risky expressions inside on: Error do: as well. If a PharoDebug.log appears in the repository root, delete it at the end of your phase.
Do not commit or push; leave all changes uncommitted. Ignore docs/scripting-features/feature-v2-session-options.scripting.md: it is the script of this run.

'.
issueContext := '=== ISSUE ===
Feature: [v2] session/options と session/new・resume の初期 configOptions の対応
Kanban-lo issue id: 1798547841500-v2-session-options-と-session-new・resume-の初期-configoptions-の対
You can read the whole issue with the kanban-lo skill (fetch-issue) if you need more detail. Do NOT change the issue: its state is managed elsewhere. The spec below wins over anything else you read there.

=== BACKGROUND (copied unchanged from the issue; where it conflicts with the spec, the spec wins) ===
2026-12-15 に Session options が安定化した (https://agentclientprotocol.com/announcements/session-options-stabilized)。v2 の stable schema では v2.0.0-beta.8 (SDK 2.16.0、コミット 534bc5c) で入った。クライアントは、セッションを作成・再開せずに設定オプションを取得でき、選んだ値を session/new・session/resume の `configOptions` で最初から渡せる。

参照: ../typescript-sdk/src/v2/schema/types.gen.ts (SessionOptionsCapabilities、SessionOptionsRequest、SessionOptionsResponse、InitialSessionConfigOption)、src/v2/acp.ts と src/v2/bindings.ts (SessionBuilder) のコメント、https://agentclientprotocol.com/protocol/v2/session-config-options

## Capability
- SessionCapabilities に `options?: SessionOptionsCapabilities | null` が追加された。`{}` なら、session/options と、session setup の初期 `configOptions` の両方に対応している
- 広告されていないとき、クライアントは session/options を呼んではならず、setup リクエストに `configOptions` を入れてもならない (MUST NOT)
- ACP2SessionCapabilities / ACP2AgentCapabilities に `isTitleSupported` と同じ形で追加する (例: isOptionsSupported / enableOptions)

## session/options (client → agent のリクエスト)
- params: `cwd` (必須、絶対パス)、`additionalDirectories?` (絶対パスの配列)、`sessionId?` (省略と null は新規セッションの意味)、`_meta?`。mcpServers はない
- `sessionId` を指定すると、同じ cwd / additionalDirectories で session/resume したときのオプションが返る。セッションがこの接続で開いている必要はないので、アクティブなセッションの確認は適用しない。存在しないセッションは -32002
- response: `configOptions?` (ACP2ConfigOption の配列)、`availableCommands?` (ACP2AvailableCommand の配列。参考情報で、一部だけのことがある)、`_meta?`。省略は空と同じ
- 結果はスナップショット。実際の値とコマンドは setup の response が正となる
- 再送してよいリクエストに含まれる。Agent がプロセスを起動することがあるので、定期的に呼ばない (SHOULD NOT)

## session/new・session/resume の初期 configOptions
- `configOptions?: InitialSessionConfigOption[]`。要素は `configId`、`type` (''id'' / ''boolean'' / 拡張)、`value`、`_meta?` で、session/set_config_option から sessionId を除いた形。v2 では `type` が必須
- 送る場合は必ず配列にする (null は不可)。省略か `[]` なら、new は Agent の既定値、resume は復元された値のまま
- Agent が並べた順に送る (SHOULD)。モデルの選択で、後のオプションの選択肢が変わることがある
- 不正な要素、`configId` の重複、未対応の `type` は、リクエスト全体が -32602 になる
- 未知の `configId`、型の不一致、受け付けられない値は、エラーにならず無視される。適用されたかどうかは、response の `configOptions` を `configId` で照合し、`currentValue` を送った値と比べて確認する

範囲外: v1 側の対応 (capability は sessionCapabilities.options、response に modes があるなど、形が違う)

関連: session/resume の additionalDirectories (ACP2SessionResumeParams に未実装) は「細かい変更」の issue で扱う

=== SPEC (copied unchanged from the issue) ===
## 明確化された仕様 (2026-12-29)

前提: issue 1798547842041 (beta.7〜beta.9 の細かい変更) を先に終わらせる。そこで追加する `ACP2BaseSessionParams >> additionalDirectories` と `validateAdditionalDirectoriesIn:` をこの issue でも使う。

### 振る舞い
- **capability**: `session.options` が `{}` なら `isOptionsSupported` は true。キーなし、null、`session` 自体がない、initialize 前は false
- **querySessionOptions:**: `session/options` を送り、`ACP2SessionOptionsResponse` を返す。引数は params オブジェクトまたは Dictionary
  - capability がなければ、何も送信せず `ACP2RequestError` (`isInvalidParams`) を signal する
  - `additionalDirectories` には、session/new・session/resume と同じ送信前検査を行う
  - `cwd` と `sessionId` は検査せず、Agent に任せる。開いていないセッションの ID でもそのまま送る。`sessionStates` は参照も変更もしない
  - Agent の -32002 は `isSessionNotFound`、-32602 は `isInvalidParams` の `ACP2RequestError` になる。自動再送はしない
- **response**: `configOptions` (ACP2ConfigOption の配列) と `availableCommands` (ACP2AvailableCommand の配列)。省略と null は空配列
- **初期 configOptions**: `newSessionBy:` / `resumeSessionBy:` の params に設定でき、追加した順のまま送る。未設定ならキーを送らない
- **configOptions の送信前検査** (`newSession:` と `resumeSession:` の両方。Dictionary を渡しても同じ)。キーがなければ何もしない。キーがあり、次のどれかに該当したら、何も送信せず `invalidParams` を signal する
  1. Agent が `session.options` を広告していない (空配列でも拒否する。仕様上、フィールド自体を送れないため)
  2. 値が配列でない (null と文字列を含む)
  3. 要素がオブジェクトでない、`configId` か `type` が文字列でない、`value` のキーがない
  4. `configId` が重複している (error の data に `configId` を入れる)
  - 未知の `configId`、未対応の `type`、`type` と `value` の不一致は検査せず、Agent に任せる
- **configOptionAt: aConfigId**: `configId` が一致する ACP2ConfigOption を返す。なければ nil。初期値が適用されたかどうかは、呼び出し側が `currentValue` を比べて確認する (メソッドのコメントに書く)
- **既存の不具合の修正**: v2 では設定オプションの ID は `configId`、グループの ID は `groupId` だが、ACP2 は v1 の `id` / `group` を読んでいた
  - `ACP2ConfigOption >> id` を `configId` に、`ACP2ConfigSelectGroup >> group` を `groupId` に置き換える。旧メソッドは残さず、v1 のキーも読まない
  - `ACP2ConfigOption >> options` のグループ判定も `groupId` キーで行う

### 変更対象
- `ACP2Constants`: `ACP2MethodSessionOptions := ''session/options''` (import 後に `ACP2Constants initialize` を実行)
- `ACP2SessionCapabilities`: `options` / `isOptionsSupported` / `enableOptions` (`title` と同じ形)
- `ACP2AgentCapabilities`: `isOptionsSupported`
- 新規 `ACP2SessionOptionsParams` (`ACP2Values` のサブクラス): `cwd` / `additionalDirectories` / `sessionId` の getter と setter
- 新規 `ACP2SessionOptionsResponse` (`ACP2Values` のサブクラス): `configOptions` / `availableCommands` / `configOptionAt:`
- 新規 `ACP2InitialConfigOption` (`ACP2Values` のサブクラス): `configId` / `type` / `value` の getter と setter、`idValue:` / `booleanValue:`
- `ACP2BaseSessionParams`: `configOptions` / `configOptions:` / `addConfigOption:` / `addConfigOptionBy:` (`mcpServers` と同じ形。`asDictionary` で入れ子も変換する)
- `ACP2BaseSessionResponse` と `ACP2SetSessionConfigOptionResponse`: `configOptionAt:`
- `ACP2ConfigOption` / `ACP2ConfigSelectGroup`: 上記の置き換え
- `ACP2Request class >> querySessionOptions:`
- `ACP2ClientConnection`: `querySessionOptions:` / `querySessionOptionsBy:`、`validateConfigOptionsIn:` (private)
- `ACP2Client`: `querySessionOptions:` / `querySessionOptionsBy:` (委譲のみ)
- 新規クラスと変更したクラスのコメント

### 完了条件
- 次のテストがあり、ACP2-Tests がすべて通る (ACP-* は変更しない)
  - capability: `{}` / キーなし / null、`enableOptions` のシリアライズ
  - `querySessionOptionsBy:`: メソッド名と params、response のデコード (省略と null を含む)、開いていないセッション ID でも送ること、未広告と initialize 前は送信しないこと、-32002 / -32602 の変換
  - 初期 configOptions: new と resume の両方で、id と boolean の値が追加順に送られること、未設定ならキーがないこと、送信前検査の 1〜4 で送信しないこと、未知の `type` は送信されること
  - `configOptionAt:`: 見つかる場合と nil の場合
  - v2 形式の `configId` / `groupId` のデコード。ACP2-Tests の既存の設定オプションのデータも v2 形式に直す
- `ACP2SmokeTest` に session options のテストを追加し、SDK 2.16.1 の `dual-version-agent.ts` に対して通る (AgentPath が未設定なら既存のテストと同じく skip)
  1. `querySessionOptionsBy:` の結果で、`brief` の `currentValue` が false
  2. `brief` に true を指定して `newSessionBy:` を呼ぶと、response の `brief` の `currentValue` が true

### スコープ外
- issue 本文の範囲外と同じ (v1 側の対応)。ACP-* の `id` / `group` は v1 では正しいので変更しない
- 無視された初期値の一覧を返す機能、取得したオプションの保持や自動更新
- `session/set_config_option` への送信前検査の追加
- ACP2TranscriptHandler の表示の変更

### Q&A
- Q: `configId` / `groupId` を読んでいない不具合は? → A: この issue で置き換える。旧名は残さない
- Q: 公開メソッドの名前は? → A: `querySessionOptions:` / `querySessionOptionsBy:`
- Q: 適用の確認を助けるメソッドは? → A: `configOptionAt:` だけ追加する
- Q: workingDir は? → A: /home/mumez/git/pharo-acp

=== CODEBASE NOTES (not part of the spec; verify them yourself) ===
- The code lives in the worktree /home/mumez/git/pharo-acp.ab-1798547841500, not in the /home/mumez/git/pharo-acp checkout named in the Q&A. Edit files only in the worktree. The TypeScript SDK (2.16.1) is at /home/mumez/git/typescript-sdk (read-only reference).
- The prerequisite issue 1798547842041 is merged: ACP2BaseSessionParams>>additionalDirectories and ACP2ClientConnection>>validateAdditionalDirectoriesIn: exist. validateForSessionRequest: is the shared pre-send check of newSession: and resumeSession:.
- Gap to handle: the mcpServers getter and setter go through dataTypeValuesFromRawArrayLikeValue:for:, which silently turns nil or a String into an empty array and drops elements that are not objects. If configOptions copied that exactly, a malformed value set on a params object would be altered and sent instead of rejected, although the spec wants pre-send checks 2 and 3 to signal for params objects and Dictionaries alike. Make the checks hold for both kinds of argument, and test both.
- ACP2Values>>valuesAt:typed:in: stores an empty array when the key is absent. Reading configOptions on the params must not set the key (an unset field must stay unsent), so do not use it there. It is fine for the responses, where nil and absent both answer an empty array.
- The capability check applies even to an empty configOptions array, unlike additionalDirectories, where an empty array passes.
- The value key must be present, but its value may be anything, nil included.
- Existing validators use isArray, so an OrderedCollection is rejected; there are tests for that in ACP2McpServerTest and ACP2AdditionalDirectoriesTest. Follow the same convention.
- ACP2RequestError>>isSessionNotFound needs code -32002 and data that is a dictionary with a sessionId key. Do not change this; use such data in the test (ACP2ClientConnectionTest has a sessionNotFoundError helper).
- ACP2Constants declares each constant in classVars as well as in an initialize method; both need the new name.
- ACP2ClientConnection>>agentCapabilities answers empty capabilities before initialize, so that case needs no separate check.
- ACP2ClientTest has a list of delegated selectors (near #setConfigOption: #setConfigOptionBy:); the new facade selectors belong there.
- Existing test data in the v1 shape (id / group for config options and groups): ACP2DataTypesTest (testLoadSessionResponseFromDictionary, the testConfigOption* tests, testSetSessionConfigOptionResponseFromDictionary), ACP2ClientConnectionTest>>autoApproveConfigOptionsResult, ACP2SessionUpdateTest>>testConfigOptionUpdate. Search for others. The id of session modes in the same data is not a config option id; leave it.
- ACP2ConfigOption, ACP2ConfigSelectGroup and ACP2BaseSessionResponse have no class comment yet; the spec asks for comments on changed classes.
- Smoke test: ACP2SmokeTest agentPath is nil in the image, so the smoke tests skip by default. To run them, evaluate ACP2SmokeTest agentPath: ''/home/mumez/git/typescript-sdk/src/examples/dual-version-agent.ts'', run the class, then set agentPath: nil again. Do not hard-code the path in the source. A skipped smoke test does not count as passed.
- No verification step needs pds slots to be reset or images to be rebuilt; do not do either.
=== END OF ISSUE CONTEXT ==='.
script := AgenticBrowser scriptBy: [ :builder |
	builder sharedDirectoryPath: '/home/mumez/git/pharo-acp.ab-1798547841500'.

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Implement (TDD): v2 session/options'.
			t prompt: environment , 'Implement session/options and the initial configOptions of session/new and session/resume for ACP v2 with TDD, following the SPEC below.
1. Write the failing SUnit tests in src/ACP2-Tests first, covering every item under the completion conditions. Follow the existing ACP2McpServerTest / ACP2AdditionalDirectoriesTest / ACP2SessionTitleTest / ACP2TestTransport patterns and the async test stability rule in CLAUDE.md; use timeouts on semaphores so a failure cannot hang. Before the first run, import stubs for every new class and method the tests call (stub methods answer nil and send nothing), so that nothing is undefined. Then confirm the tests fail for the right reason.
2. Implement the production code in the ACP2-* Tonel files. Never touch the v1 ACP-* packages. Use the smalltalk-developer skill for Tonel style.
3. Import the changed packages with absolute paths, in the load order of src/BaselineOfACP, and evaluate ACP2Constants initialize after importing.
4. Run the new tests and then the full ACP2-Tests package until green. Then run ACP2SmokeTest against the SDK example as described in the codebase notes, and report its real result.
5. Write the class comments the spec asks for.
Keep the Tonel files in src/ as the source of truth. Finish by listing the changed and new files and the test results.

' , issueContext.
			t goal: 'all SUnit tests added for session/options and the initial configOptions, the full ACP2-Tests package, and ACP2SmokeTest against the SDK example pass in the image on port 2302' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Review: v2 session/options'.
			t prompt: environment , 'The previous phase implemented session/options and the initial configOptions of session/new and session/resume for ACP v2. Use a code review skill to comprehensively review ALL uncommitted changes. Run git diff for modified files, and also run git status --short and read every untracked source file in full, because git diff omits new classes.
Judge the changes against the SPEC below: every deviation from the spec counts as a finding, even where some other document or comment agrees with it. Check in particular that nothing is sent when a pre-send check fails, that all four configOptions checks hold for both new and resume and for both params objects and Dictionaries, that an unset configOptions is never sent, that order is preserved, that sessionStates is neither read nor changed by querySessionOptions:, that no v1 id / group reading is left for config options, that every completion condition has a test, that tests cannot hang, that class comments are accurate, and that the v1 ACP-* packages are unchanged.
Report concrete findings (file, method, problem, suggested fix, severity) as a numbered list. Do NOT fix anything.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Fix review findings: v2 session/options'.
			t prompt: environment , 'The review of the uncommitted ACP v2 session/options changes is given as the previous topic result. Address each finding in the ACP2-* Tonel sources under src/. If a finding is wrong or not worth changing, skip it with a one-line reason. The SPEC below is only for judging whether a finding is right: fix the findings, not other gaps you notice (report those instead).
Then re-import the changed packages with absolute paths, evaluate ACP2Constants initialize, and re-run the affected tests. Reply with a table of findings (fixed or skipped, with the reason) and the test results.

' , issueContext ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Lint and finish: v2 session/options'.
			t prompt: environment , 'You are finishing the ACP v2 session/options feature. Find the changed and new Tonel files with git status --short.
1. Run the st-lint skill (or the smalltalk-validator MCP lint and validate tools) on every changed or new .st file, and check them against the style guide section of the smalltalk-developer skill. Fix what they report about code this feature added or changed; leave unrelated existing code alone.
2. Re-import the changed packages with absolute paths, in the load order of src/BaselineOfACP, and evaluate ACP2Constants initialize.
3. Run the full ACP2-Tests package and report the pass, fail, error and skip counts. Also run ACP-Tests as already loaded, to confirm v1 is unaffected. Fix any failure caused by this feature.
4. Evaluate ACP2SmokeTest agentPath: ''/home/mumez/git/typescript-sdk/src/examples/dual-version-agent.ts'', run ACP2SmokeTest, report its result per test, and set agentPath: nil again.
Report the lint results, the fixes made, and the final test counts per package.' ]
	} agentBy: [ :a | a claude ] ].
script settings orchestrationStepWaitTimeoutSeconds: 1800.
script forkRunThen: [ :orc | Transcript crShow: 'Done: ' , orc result ]
	onTimeout: [ :timeoutStep :ex | Transcript crShow: 'Timed out: ' , timeoutStep printString ].
script register
````

## How to run

Paste the script above into a Pharo Playground, or ask the assistant to run it via st-eval. `forkRunThen:onTimeout:` runs the orchestration in the background and returns immediately. Check progress with `AbOrchestrationManager default orchestrationAt:` and the id returned by `register`.
