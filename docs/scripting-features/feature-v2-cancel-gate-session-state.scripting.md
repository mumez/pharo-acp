# Feature: [v2] Client-side gate for tool_call/cancel and terminal/cancel (session state tracking)

## Goal

Kanban issue `1795499046322-v2-tool_call-cancel・terminal-cancel-のクライアント側ゲート-セッション状態の追跡` (project pharo-acp).

PR #56 added `tool_call/cancel` and `terminal/cancel` to `ACP2ClientConnection` / `ACP2Client`, but they are sent best-effort with no client-side check. Done means:

- A new per-session state class (working name `ACP2SessionState`) tracks, per sessionId, which tool calls and terminals currently advertise `capabilities.cancel`. It is updated from `tool_call_update` / `terminal_update` (and keeps `subagent_update` capabilities) with patch semantics, as in the TS SDK `applyCancelCapability`: if `capabilities` is absent nothing changes, `null` clears it, and an object replaces it. An item can be cancelled only while the latest object has a non-null `cancel`. The existing `ACP2Values>>advertisesCapability:` and the `isCancellable` methods are reused.
- `ACP2ClientConnection` keeps one state per sessionId of the `session/update` params (so tool calls in a child session are gated by the child's own state). It updates that state before passing the update to the handler.
- `cancelToolCall:` / `cancelTerminal:` (and the `By:` variants, plus the `ACP2Client` facade) signal `ACP2RequestError invalidParams:` **without sending** when the item does not currently advertise cancel. There is no way to bypass the gate.
- `ACP2RequestError>>isInvalidParams` is added, so callers can tell -32601 (no handler), -32602 (unknown, finished or not cancellable item) and -32002 (unknown or inactive session) apart.
- A session's state is dropped when `closeSession:` / `deleteSession:` succeeds.
- The class comments of `ACP2ClientConnection`, `ACP2Client`, `ACP2CancelToolCallParams` and `ACP2CancelTerminalParams` no longer say there is no client-side check.
- Out of scope: the background list / `isForBackgroundWork:`, compaction_update status, plan tracking, and any v1 (`ACP-*`) change.
- Verified by: new SUnit tests in ACP2-Tests (state patch semantics, gate rejects and does not send, gate allows after an advertising update, per-session isolation, cleanup on close/delete, isInvalidParams), and the full ACP2-Tests suite passing.

## Orchestration Shape

sequential: design → implement (TDD) → review → fix → lint & finish, all via claude (one `seq:` per phase)

## Working Directory

`/home/mumez/git/pharo-acp` (branch `v2_dev`)

Design document: `/home/mumez/git/pharo-acp/docs/scripting-features/feature-v2-cancel-gate-session-state.design.md` (inside the working directory; created by the design phase)

## Script

```Smalltalk
| script |
script := AgenticBrowser scriptBy: [ :builder |
	builder sharedDirectoryPath: '/home/mumez/git/pharo-acp'.

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Design: v2 cancel gate and session state'.
			t prompt: 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp (Tonel sources in src/, ACP v2 code in the ACP2-* packages, branch v2_dev). Read CLAUDE.md and CLAUDE.local.md first.

Feature to DESIGN (do not implement yet): a client-side gate for tool_call/cancel and terminal/cancel, based on per-session state tracking (Kanban issue 1795499046322).

Background: PR #56 added ACP2ClientConnection>>cancelToolCall: / cancelTerminal: (plus the By: variants and the ACP2Client facade). They send best-effort, with no client-side check. The TS SDK reference is ../typescript-sdk/src/v2/bindings.ts: class ActiveSession (canCancelToolCall, canCancelTerminal, cancelToolCall, cancelTerminal, routeActiveSessionUpdate) and the function applyCancelCapability.

Agreed spec:
1. Add a per-session state class (working name ACP2SessionState, choose the package) that tracks which tool calls and terminals currently advertise capabilities.cancel, and keeps subagent_update capabilities. Use patch semantics like applyCancelCapability: if capabilities is absent nothing changes, null clears it, and an object replaces it. Reuse ACP2Values>>advertisesCapability: and ACP2ToolCallUpdate / ACP2TerminalUpdate / ACP2SubagentUpdate>>isCancellable.
2. ACP2ClientConnection keeps one state per sessionId taken from the session/update params. Note that registerSessionHandlers currently unwraps params to the update payload and drops sessionId; decide how sessionId reaches the state. Update the state before delegating to the handler.
3. cancelToolCall: / cancelTerminal: and their By: variants (they accept a params object or a Dictionary) signal ACP2RequestError invalidParams: without sending anything when the item does not currently advertise cancel. No bypass.
4. Add ACP2RequestError>>isInvalidParams, next to isMethodNotFound / isSessionNotFound.
5. Drop the state of a session when closeSession: / deleteSession: succeeds.
6. Update the class comments of ACP2ClientConnection, ACP2Client, ACP2CancelToolCallParams and ACP2CancelTerminalParams that say no client-side check is made.
Out of scope: background list / isForBackgroundWork, compaction status, plan tracking, and v1 ACP-* packages.

Inspect the code (read src/ files and use the smalltalk-interop MCP read-only lookups if useful) but do NOT edit, import or create source code. Concurrency matters: the readLoop updates state while user processes call cancel, so decide whether a Mutex or similar is needed. If part of this already exists, start the design with a short gap analysis and cover only what is missing.

Write the design to /home/mumez/git/pharo-acp/docs/scripting-features/feature-v2-cancel-gate-session-state.design.md (create the parent directory if needed). Cover: classes and packages, each new or changed method with its responsibility, how sessionId flows from session/update into the state, thread-safety, error messages, class comment changes, and a concrete SUnit test plan (test class names and test selectors in ACP2-Tests, following the existing ACP2ClientConnectionTest / ACP2TestTransport patterns and the async test stability rule in CLAUDE.md). End your reply with the absolute path of the design document.' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Implement (TDD): v2 cancel gate and session state'.
			t prompt: 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp (branch v2_dev). Read CLAUDE.md and CLAUDE.local.md, then read the design document /home/mumez/git/pharo-acp/docs/scripting-features/feature-v2-cancel-gate-session-state.design.md. It describes a client-side gate for ACP v2 tool_call/cancel and terminal/cancel, based on per-session tracking of capabilities.cancel.

Implement it with TDD, following the design and its test plan:
1. Write the failing SUnit tests in src/ACP2-Tests first, import them and confirm they fail.
2. Implement the production code in the ACP2-* Tonel files under src/ (never touch the v1 ACP-* packages). Use the smalltalk-developer skill for Tonel style.
3. Import the changed packages into the running image with absolute paths. Respect the load order in src/BaselineOfACP. If you add constants to ACP2Constants, run ACP2Constants initialize after importing.
4. Run the new tests and the existing ACP2ClientConnectionTest, ACP2ClientTest and ACP2RequestTest until they are green.
5. Update the class comments listed in the design (ACP2ClientConnection, ACP2Client, ACP2CancelToolCallParams, ACP2CancelTerminalParams, and any new class) so they describe the gate.

Keep the Tonel files in src/ as the source of truth: if you change code in the image, export it back. Leave all changes uncommitted. Do not commit or push. Finish by listing the changed and new files and the test results.'.
			t goal: 'all SUnit tests added for the v2 cancel gate and session state, plus ACP2ClientConnectionTest, ACP2ClientTest and ACP2RequestTest, pass in the image' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Review: v2 cancel gate and session state'.
			t prompt: 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp (branch v2_dev). The previous phase implemented a client-side gate for ACP v2 tool_call/cancel and terminal/cancel, based on per-session tracking of capabilities.cancel. The design is in /home/mumez/git/pharo-acp/docs/scripting-features/feature-v2-cancel-gate-session-state.design.md.

Use a code review skill to comprehensively review ALL uncommitted changes. Run git diff for modified files. Also run git status --short and read every untracked file in full, because git diff omits new classes. Check in particular:
- correctness of the patch semantics (if capabilities is absent nothing changes, null clears it, an object replaces it; cancel needs a non-null cancel) against ../typescript-sdk/src/v2/bindings.ts applyCancelCapability
- that the gate signals ACP2RequestError invalidParams without sending, for both params objects and Dictionary arguments, and for the By: variants and the ACP2Client facade
- that state is per sessionId of session/update, is updated before the handler is called, and is dropped after a successful closeSession: / deleteSession:
- thread-safety between the readLoop and callers
- isInvalidParams on ACP2RequestError
- deviations from the design document, missing tests, async test hangs, Tonel and Smalltalk style, and class comments that still say no client-side check is made
- accidental changes to the v1 ACP-* packages

Report concrete findings (file, method, problem, suggested fix, severity) as a numbered list. Do NOT fix anything and do not commit.' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Fix review findings: v2 cancel gate'.
			t prompt: 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp (branch v2_dev). The review of the uncommitted ACP v2 cancel gate and session state changes is given below as the previous topic result (design: /home/mumez/git/pharo-acp/docs/scripting-features/feature-v2-cancel-gate-session-state.design.md).

Address each finding in the ACP2-* Tonel sources under src/. If a finding is wrong or not worth changing, skip it and give a one-line reason. After the fixes, re-import the changed packages into the image with absolute paths (run ACP2Constants initialize if constants changed) and re-run the affected tests (at least the new gate and session state tests, ACP2ClientConnectionTest, ACP2ClientTest and ACP2RequestTest). Leave all changes uncommitted. Do not commit or push. Reply with a table of findings: fixed or skipped, with the reason, then the test results.' ]
	} agentBy: [ :a | a claude ].

	builder seq: {
		builder topicBy: [ :t |
			t title: 'Lint and finish: v2 cancel gate'.
			t prompt: 'You are working in the Pharo Smalltalk repository /home/mumez/git/pharo-acp (branch v2_dev), finishing the ACP v2 cancel gate and session state feature. All changes are uncommitted. Find the changed and new Tonel files with git status --short.

1. Run the st-lint skill (or the smalltalk-validator MCP lint and validate tools) on every changed or new .st file, and check them against the style guide section of the smalltalk-developer skill. Fix what they report. If a class comment is missing or weak, use the smalltalk-commenter skill.
2. Re-import the changed packages into the image with absolute paths, respecting src/BaselineOfACP load order, and run ACP2Constants initialize if constants changed.
3. Run the full ACP2-Tests package and report the pass, fail and error counts. Also run ACP-Tests to confirm v1 is unaffected. Fix any failure caused by this feature.
Leave all changes uncommitted. Do not commit or push. Report the lint results, the fixes made, and the final test counts per package.' ]
	} agentBy: [ :a | a claude ] ].
script forkRunThen: [ :orc | Transcript crShow: 'Done: ' , orc result ]
	onTimeout: [ :timeoutStep :ex | Transcript crShow: 'Timed out: ' , timeoutStep printString ].
script register
```

## How to run

Paste the script above into a Pharo Playground, or ask the assistant to run it via st-eval. `forkRunThen:onTimeout:` runs the orchestration in the background and returns immediately — watch for the completion block's own report (e.g. via Transcript), the `onTimeout:` block's report if a step stalls, or check progress with `AbOrchestrationManager default orchestrationAt:` and the id returned by `register` (the value of the script's last expression: in a Playground, select the whole script and use "Print it" to see it; via st-eval it is the returned result).
