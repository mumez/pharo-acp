# Design: client-side cancel gate for tool_call/cancel and terminal/cancel (ACP v2)

Kanban issue: 1795499046322 — branch `feature/v2-cancel-gate-session-state` (from `v2_dev`)
TS reference: `../typescript-sdk/src/v2/bindings.ts` — `ActiveSession` (`canCancelToolCall`, `canCancelTerminal`,
`cancelToolCall`, `cancelTerminal`, `[routeActiveSessionUpdate]`) and `applyCancelCapability`.

## 0. Gap analysis

What already exists (from PR #56 and the session-update work):

| Piece | Status |
|---|---|
| `ACP2ClientConnection>>cancelToolCall:` / `cancelToolCallBy:` / `cancelTerminal:` / `cancelTerminalBy:` | Exist; they send the request with **no** client-side check |
| `ACP2Client` facade delegation for the four selectors | Exists, plain delegation, needs no code change |
| `ACP2Values>>advertisesCapability:` | Exists: absent, null, malformed or `cancel: null` advertise nothing |
| `ACP2ToolCallUpdate` / `ACP2TerminalUpdate` / `ACP2SubagentUpdate` `>>hasCapabilities` and `>>isCancellable` | Exist |
| `ACP2SessionUpdate>>toolCallUpdate` / `terminalUpdate` / `subagentUpdate` and the `is*` tests | Exist |
| `ACP2RequestError class>>invalidParams:` | Exists |
| `ACP2RequestError>>isInvalidParams` | **Missing** |
| Per-session state (cancellable tool calls/terminals, subagent capabilities) | **Missing**: no class, and nothing in the image references `SessionState` / `canCancel*` |
| sessionId reaching any state | **Missing**: `registerSessionHandlers` passes only `params at: 'update'` and drops `sessionId` |
| Dropping state on `closeSession:` / `deleteSession:` | **Missing** (no state to drop) |
| Class comments | Say "no client-side check" in `ACP2ClientConnection`, `ACP2Client`, `ACP2CancelToolCallParams`, `ACP2CancelTerminalParams`, and the method comments of `cancelToolCall:` / `cancelTerminal:` |

So this design covers all the "Missing" rows. The existing data types are reused as they are; no change to ACP2-DataTypes code.

Out of scope: background list / `isForBackgroundWork`, compaction status, plan tracking, config-option caching, and the v1 `ACP-*` packages.

## 1. Classes and packages

| Class | Package | Kind |
|---|---|---|
| `ACP2SessionState` | `ACP2-Client` | **new** |
| `ACP2ClientConnection` | `ACP2-Client` | changed |
| `ACP2Client` | `ACP2-Client` | comment only (plus optional query delegation, §3.4) |
| `ACP2RequestError` | `ACP2-Protocol` | +1 method, comment |
| `ACP2CancelToolCallParams`, `ACP2CancelTerminalParams` | `ACP2-DataTypes` | comment only |
| `ACP2MockHandler` | `ACP2-Tests` | test support: update semaphore |
| `ACP2SessionStateTest` | `ACP2-Tests` | **new** |
| `ACP2ClientConnectionTest`, `ACP2RequestErrorTest` | `ACP2-Tests` | new and changed tests |

Why `ACP2-Client`: the state is client-side bookkeeping owned by `ACP2ClientConnection`. It only depends on
ACP2-DataTypes (the update views), which ACP2-Client already depends on. It is not a wire data type, so it does not
belong in ACP2-DataTypes, and ACP2-Connection is protocol-agnostic. No BaselineOfACP change is needed.

## 2. `ACP2SessionState` (new)

Superclass `Object`, `#category : 'ACP2-Client'`.

### Instance variables

- `sessionId` — the session whose updates I track (for messages and debugging)
- `cancellableToolCalls` — `Set` of toolCallIds whose latest capabilities advertise `cancel`
- `cancellableTerminals` — `Set` of terminalIds whose latest capabilities advertise `cancel`
- `subagentCapabilities` — `Dictionary` from child sessionId to its latest raw capabilities `Dictionary`

### Methods

| Category | Selector | Responsibility |
|---|---|---|
| instance creation | `ACP2SessionState class >> sessionId: aString` | `^ self new sessionId: aString; yourself` |
| initialization | `initialize` | `super initialize`; create the empty `Set`s and `Dictionary` |
| accessing | `sessionId` / `sessionId:` | plain accessors |
| updating | `applyUpdate: anACP2SessionUpdate` | Dispatch on the kind: `isToolCallUpdate` → `applyToolCallUpdate: anUpdate toolCallUpdate`; `isTerminalUpdate` → `applyTerminalUpdate: anUpdate terminalUpdate`; `isSubagentUpdate` → `applySubagentUpdate: anUpdate subagentUpdate`; any other kind does nothing. Mirrors `[routeActiveSessionUpdate]`, minus config options and background (out of scope) |
| updating | `applyToolCallUpdate: anACP2ToolCallUpdate` | `self applyCancelCapabilityOf: aPatch id: aPatch toolCallId to: cancellableToolCalls` |
| updating | `applyTerminalUpdate: anACP2TerminalUpdate` | same, with `terminalId` and `cancellableTerminals` |
| updating | `applySubagentUpdate: anACP2SubagentUpdate` | `hasCapabilities` false → do nothing (patch: absent). Otherwise read `aPatch rawValues at: 'capabilities'`: a Dictionary → `subagentCapabilities at: childId put: it copy` (an object replaces); nil or malformed → `subagentCapabilities removeKey: childId ifAbsent: []` (null clears). Ignore a patch whose `sessionId` is nil |
| private | `applyCancelCapabilityOf: aPatch id: anId to: aSet` | Port of `applyCancelCapability`: `aPatch hasCapabilities ifFalse: [ ^ self ]`; `anId ifNil: [ ^ self ]`; `aPatch isCancellable ifTrue: [ aSet add: anId ] ifFalse: [ aSet remove: anId ifAbsent: [] ]` |
| testing | `canCancelToolCall: aToolCallId` | `^ cancellableToolCalls includes: aToolCallId` |
| testing | `canCancelTerminal: aTerminalId` | `^ cancellableTerminals includes: aTerminalId` |
| testing | `canCancelSubagent: aChildSessionId` | `capabilities := subagentCapabilities at: aChildSessionId ifAbsent: [ ^ false ]. ^ (capabilities at: 'cancel' ifAbsent: [ nil ]) notNil` — same rule as `advertisesCapability:` (only Dictionaries are stored) |
| accessing | `subagentCapabilitiesAt: aChildSessionId` | The latest raw capabilities Dictionary, or nil when never set or cleared |
| testing | `isEmpty` | True when nothing is tracked in the three collections. Used by the connection to prune entries |

Patch semantics, matching TS `applyCancelCapability` exactly:

| `capabilities` in the patch | Effect |
|---|---|
| key absent | nothing changes |
| `null` | withdrawn (removed from the set / dictionary) |
| object with non-null `cancel` (e.g. `{ "cancel": {} }`) | added |
| object without `cancel`, or `cancel: null` | withdrawn |
| malformed (not an object) | withdrawn (TS: `"x"?.cancel` is undefined → delete) |

`isCancellable` (via `advertisesCapability:`) already answers false in the last three rows. So the
`hasCapabilities` / `isCancellable` pair encodes the whole table, and the port needs no extra checks.

Deliberately following TS: a `tool_call_update` with a final `status`, or a `terminal_update` with `exitStatus`,
that **omits** `capabilities` does not remove the id. The agent answers `-32602` for a cancel after the final
status. The client does not infer more than the capabilities patch says.

`ACP2SessionState` is **not** thread-safe by itself. Only `ACP2ClientConnection` calls it, and only inside its
mutex (§4).

### Class comment (CRC)

```
I track, for one ACP v2 session, which items currently advertise capabilities that matter to the client:
the tool calls and terminals that advertise capabilities.cancel, and the latest capabilities of each subagent (child session).

Responsibility:
- I apply tool_call_update / terminal_update / subagent_update patches with patch semantics: absent capabilities leave my state unchanged, null clears it, and an object replaces it
- I answer whether a tool call, terminal, or subagent currently advertises cancel

Collaborators:
- ACP2ClientConnection: owns one of me per sessionId, feeds me session/update payloads, and asks me before sending tool_call/cancel or terminal/cancel
- ACP2SessionUpdate, ACP2ToolCallUpdate, ACP2TerminalUpdate, ACP2SubagentUpdate: the typed patches I read (hasCapabilities / isCancellable)

Public API and Key Messages:
- #applyUpdate: - apply one session/update payload; kinds I do not track are ignored
- #canCancelToolCall: / #canCancelTerminal: / #canCancelSubagent: - whether the item currently advertises cancel
- #subagentCapabilitiesAt: - the latest raw capabilities of a child session, or nil
- #isEmpty - whether I track nothing

Internal Representation:
- sessionId - the session I belong to
- cancellableToolCalls / cancellableTerminals - Sets of ids whose latest capabilities advertise cancel
- subagentCapabilities - Dictionary from child sessionId to its latest capabilities Dictionary

Implementation Points:
- I am not thread-safe; ACP2ClientConnection serializes every access with its sessionStatesMutex
- A final status or exitStatus without a capabilities patch does not withdraw cancel (same as the TypeScript SDK); the agent then answers -32602
```

## 3. `ACP2ClientConnection` (changed)

### 3.1 New instance variables

- `sessionStates` — `Dictionary` from sessionId to `ACP2SessionState`
- `sessionStatesMutex` — `Mutex` guarding `sessionStates` and every `ACP2SessionState` in it

### 3.2 How sessionId gets from session/update into the state

At the moment the `session/update` block in `registerSessionHandlers` is
`[ :params | self handler sessionUpdate: (ACP2SessionUpdate fromDictionary: (params at: 'update')) ]`,
so `sessionId` is lost.

Decision: the block keeps the whole params and calls a new private method:

```smalltalk
processor addHandler: (JRPCBlockHandler
		 methodName: ACP2MethodSessionUpdate
		 block: [ :params | self handleSessionUpdate: params ]).
```

```smalltalk
handleSessionUpdate: aParamsDictionary
	"Record the update in its session's state, then delegate it, so that a handler reacting
	to the update already sees the new cancel capabilities."

	| update |
	update := ACP2SessionUpdate fromDictionary: (aParamsDictionary at: 'update').
	self recordUpdate: update inSession: (aParamsDictionary at: 'sessionId' ifAbsent: [ nil ]).
	^ self handler sessionUpdate: update
```

The `ACP2ClientHandler>>sessionUpdate:` signature stays the same. Passing the sessionId to the handler is a separate
API change and is not part of this feature. Child sessions report their own tool calls and terminals in
`session/update` notifications that carry the **child's** sessionId. Because the state is keyed by the notification's
sessionId, `cancelToolCall:` with the child sessionId is gated correctly with no special handling. (The TS
`ActiveSession` only covers its own session and leaves this case to raw `ClientContext.request`.)

Ordering: `ACP2Connection` handles notifications synchronously in the readLoop process, in arrival order. Only
incoming *requests* are forked. So patches for one session are applied in wire order, and the state is updated
before the handler sees the update.

### 3.3 New and changed methods

| Category | Selector | New / changed | Responsibility |
|---|---|---|---|
| initialization | `initialize` | new | `super initialize. sessionStates := Dictionary new. sessionStatesMutex := Mutex new`. The unary `initialize` does not collide with the ACP handshake `initialize:` |
| initialization | `registerSessionHandlers` | changed | Route session/update to `handleSessionUpdate:` (§3.2) |
| private | `handleSessionUpdate: aParamsDictionary` | new | §3.2 |
| private | `recordUpdate: anACP2SessionUpdate inSession: aSessionId` | new | `aSessionId ifNil: [ ^ self ]`. Inside `sessionStatesMutex critical:`: `state := sessionStates at: aSessionId ifAbsent: [ ACP2SessionState sessionId: aSessionId ]`, `state applyUpdate: anUpdate`, then `state isEmpty ifTrue: [ sessionStates removeKey: aSessionId ifAbsent: [] ] ifFalse: [ sessionStates at: aSessionId put: state ]`. Pruning empty states means updates that track nothing (message chunks, state_update, …) never allocate an entry. It also means a late update that arrives after `closeSession:` does not bring back a state unless it advertises something |
| testing | `canCancelToolCall: aToolCallId inSession: aSessionId` | new, public | `^ self withSessionState: aSessionId do: [ :state \| state canCancelToolCall: aToolCallId ] ifAbsent: [ false ]` |
| testing | `canCancelTerminal: aTerminalId inSession: aSessionId` | new, public | same for terminals |
| testing | `canCancelSubagent: aChildSessionId inSession: aSessionId` | new, public | same for subagents (query only, nothing is gated on it) |
| accessing | `subagentCapabilitiesAt: aChildSessionId inSession: aSessionId` | new, public | Answers a **copy** of the stored Dictionary, or nil, so the caller never holds a reference that the readLoop mutates |
| testing | `hasSessionState: aSessionId` | new, public (mainly for tests) | `sessionStatesMutex critical: [ sessionStates includesKey: aSessionId ]` |
| private | `withSessionState: aSessionId do: aBlock ifAbsent: absentBlock` | new | `^ sessionStatesMutex critical: [ (sessionStates at: aSessionId ifAbsent: [ nil ]) ifNil: absentBlock ifNotNil: aBlock ]`. The only reader path, so every read happens under the mutex |
| private | `removeSessionState: aSessionId` | new | `sessionStatesMutex critical: [ sessionStates removeKey: aSessionId ifAbsent: [] ]` |
| api | `cancelToolCall: aParamsOrDictionary` | changed | See below |
| api | `cancelTerminal: aParamsOrDictionary` | changed | See below |
| api - builder | `cancelToolCallBy:` / `cancelTerminalBy:` | unchanged | Already go through `cancelToolCall:` / `cancelTerminal:`, so they are gated too |
| api | `closeSession: aParamsOrDictionary` | changed | Send the request; if it **returns normally**, `self removeSessionState: (request params at: 'sessionId' ifAbsent: [ nil ])`, then answer the result. If it signals (e.g. `ACP2RequestError`), the error propagates and the state is kept |
| api | `deleteSession: aParamsOrDictionary` | changed | Same as `closeSession:` |
| private | `ensureToolCallCancellable: aParamsDictionary` | new | Signals the error in §5 unless `canCancelToolCall:inSession:` is true for the params' `toolCallId` / `sessionId` (a missing key reads as nil and is never cancellable) |
| private | `ensureTerminalCancellable: aParamsDictionary` | new | Same for `terminalId` |

`cancelToolCall:` after the change:

```smalltalk
cancelToolCall: aParamsOrDictionary
	"Cancel one tool call (tool_call/cancel). Signal ACP2RequestError invalidParams: without sending
	anything unless the tool call currently advertises capabilities.cancel in its session's
	tool_call_update patches (see #canCancelToolCall:inSession:). The response only means the agent
	accepted the cancellation; a tool_call_update to a final status confirms it."

	| request |
	request := ACP2Request cancelToolCall: aParamsOrDictionary.
	self ensureToolCallCancellable: request params.
	^ self connection sendRequest: request method params: request params
```

The check reads `request params`, the Dictionary that `ACP2Request` builds with `asDictionary`. This is the same
for a typed `ACP2CancelToolCallParams` and a raw Dictionary, so both input forms (and the `By:` variants) go through
exactly one code path. This is the same pattern `newSession:` uses with `validateSystemPromptIn: request params`.
There is no bypass flag and no unchecked variant.

`cancelTerminal:` is the same, with `ACP2Request cancelTerminal:` and `ensureTerminalCancellable:`.

`closeSession:` after the change:

```smalltalk
closeSession: aParamsOrDictionary

	| request result |
	request := ACP2Request closeSession: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	self removeSessionState: (request params at: 'sessionId' ifAbsent: [ nil ]).
	^ result
```

(`removeSessionState:` with nil is a harmless no-op: `removeKey: nil ifAbsent: []`.)

### 3.4 `ACP2Client` facade

No code change is needed for the gate: the facade already delegates the four cancel selectors and `closeSession:` /
`deleteSession:` to the client connection.
Optional and recommended, so UIs can enable a Cancel button: add `canCancelToolCall:inSession:` and
`canCancelTerminal:inSession:` delegations under `'api'` / `'testing'`. If they are added, extend
`ACP2ClientTest>>testRespondsToLoginConfigOptionAndItemCancelApi`.

## 4. Thread safety

Writers and readers:
- **Writer:** the readLoop process (`lowIOPriority`) runs `handleSessionUpdate:` → `recordUpdate:inSession:` for
  every notification.
- **Readers / writers:** user processes (`userSchedulingPriority`, or forked at `userBackgroundPriority`) call
  `cancelToolCall:` / `cancelTerminal:` (read), the `canCancel*` queries (read), and `closeSession:` /
  `deleteSession:` (remove).

Pharo processes are preempted by priority. The readLoop runs above user priority and can interrupt a user process
while it is inside `Set>>includes:` or `Dictionary>>removeKey:`, or the other way round during a `Set` grow. Without
a lock this can give wrong answers or corrupt the hashed collections. **A Mutex is needed.**

Decision: one connection-level `sessionStatesMutex` (a `Mutex`, the same choice `ACP2Connection` makes with
`incomingRequestsMutex` and the transport makes with its write mutex):
- It guards both the `sessionStates` Dictionary and the state objects inside it. Per-state locks would still need
  a lock for the Dictionary, and contention here is negligible.
- Every access goes through `recordUpdate:inSession:`, `withSessionState:do:ifAbsent:`, `removeSessionState:` or
  `hasSessionState:`. No method hands an `ACP2SessionState` or its collections out of the critical section
  (`subagentCapabilitiesAt:inSession:` answers a copy).
- Rule: **never hold the mutex across `sendRequest:`**. `sendRequest:` blocks until the readLoop delivers the
  response. If the readLoop then needs the mutex for an interleaved session/update, it deadlocks. That is why the
  check (`ensure…Cancellable:`) and the send are separate statements, and why `closeSession:` removes the state only
  after the response.
- The handler (`self handler sessionUpdate:`) is called **outside** the mutex. User code that calls `canCancel*`
  from inside the handler would take the mutex anyway (a Pharo `Mutex` is re-entrant for the owning process), but
  a slow handler must not block user processes that are checking state.

Accepted race (same as TS): check-then-send is not atomic. A `tool_call_update` that withdraws cancel can arrive
between the check and the send. The agent then answers `-32602`, which arrives as a signalled `ACP2RequestError`
with `isInvalidParams` true. That is the best-effort behaviour the protocol defines. Holding the lock across the
send would deadlock (see above), so the race is documented, not prevented.

Close race: an update for the session that arrives after the `session/close` response would apply to a fresh state.
Thanks to pruning, the entry survives only if the update advertises something, which a conforming agent does not do
after close.

## 5. Error messages

All are `ACP2RequestError invalidParams:` (code `-32602`, `JRPCConstantsSharedPool InvalidParams`), signalled
before anything is written to the transport. The wording follows the existing `'… not advertised …: ' , x printString`
style and the TS messages (`Tool call "x" does not advertise cancel`):

| Case | Message |
|---|---|
| tool call not cancellable (unknown id, withdrawn, never advertised, unknown session, missing toolCallId/sessionId) | `'Tool call does not advertise cancel: ' , toolCallId printString , ' in session ' , sessionId printString` |
| terminal not cancellable | `'Terminal does not advertise cancel: ' , terminalId printString , ' in session ' , sessionId printString` |

Example: `Tool call does not advertise cancel: 'call_001' in session 'sess-001'`.

Callers tell the gate's error (or the agent's `-32602`) apart with the new `ACP2RequestError>>isInvalidParams`:

```smalltalk
{ #category : 'testing' }
ACP2RequestError >> isInvalidParams [

	^ self code = InvalidParams
]
```

It goes next to `isMethodNotFound` / `isSessionNotFound` in the `'testing'` category. Update the class comment line
`- #isMethodNotFound / #isSessionNotFound / #isUnsupportedProtocolVersion - test the kind of error` to
`- #isMethodNotFound / #isInvalidParams / #isSessionNotFound / #isUnsupportedProtocolVersion - test the kind of error`.

## 6. Class and method comment changes

**`ACP2ClientConnection`** (class comment):
- Responsibility, add: `- I track, per sessionId, which tool calls and terminals currently advertise capabilities.cancel (and each subagent's capabilities) from session/update notifications, and reject tool_call/cancel or terminal/cancel for an item that does not, before sending it`
- Collaborators, add: `- ACP2SessionState: one per session; I update it from session/update before delegating to the handler, and drop it when closeSession: / deleteSession: succeeds`
- Public API: replace the two cancel lines with
  - `- #cancelToolCall: / #cancelToolCallBy: - cancel one tool call; signals ACP2RequestError (invalidParams) without sending unless the tool call currently advertises capabilities.cancel`
  - `- #cancelTerminal: / #cancelTerminalBy: - stop the process of one terminal; signals ACP2RequestError (invalidParams) without sending unless the terminal currently advertises capabilities.cancel`
  - add `- #canCancelToolCall:inSession: / #canCancelTerminal:inSession: / #canCancelSubagent:inSession: / #subagentCapabilitiesAt:inSession: - query the tracked session state`
  - extend `#closeSession:` / `#deleteSession:` lines with `; on success the session's tracked state is dropped`
- Internal Representation, add `- sessionStates - Dictionary from sessionId to ACP2SessionState` and `- sessionStatesMutex - Mutex guarding sessionStates (the readLoop writes while user processes read)`
- Implementation Points: replace the "unwrapped to their 'update' payload" bullet with `- Incoming session/update notifications are recorded in the state of their params' sessionId, then their 'update' payload is wrapped as ACP2SessionUpdate and passed to the handler`, and add `- The state mutex is never held across a request send; a cancel check and its send are therefore not atomic, and the agent may still answer -32602`
- Method comments of `cancelToolCall:` / `cancelTerminal:`: replace "No client-side check is made …" with the gate description (§3.3).

**`ACP2Client`**: the Public API line becomes
`- #cancelToolCall: / #cancelToolCallBy: / #cancelTerminal: / #cancelTerminalBy: - cancel one tool call or terminal; rejected with ACP2RequestError (invalidParams) before sending unless it currently advertises capabilities.cancel`
(plus the `canCancel…:inSession:` line if §3.4 is adopted).

**`ACP2CancelToolCallParams`**: the Public API line becomes
`- toolCallId / toolCallId: - the tool call to cancel; it must currently advertise capabilities.cancel, which ACP2ClientConnection checks before sending (see ACP2ToolCallUpdate>>isCancellable)`

**`ACP2CancelTerminalParams`**: the Public API line becomes
`- terminalId / terminalId: - the terminal to stop; it must currently advertise capabilities.cancel in its terminal_update, which ACP2ClientConnection checks before sending (see ACP2TerminalUpdate>>isCancellable)`

**`ACP2ToolCallUpdate` / `ACP2TerminalUpdate`**: Collaborators line `ACP2ClientConnection: #cancelToolCall: sends tool_call/cancel for a cancellable tool call` stays accurate. Optionally add `- ACP2SessionState: applies my capabilities patch`.

## 7. SUnit test plan (ACP2-Tests)

### 7.1 Test support change: `ACP2MockHandler`

Add an `updateReceived` instance variable (a `Semaphore new` created in `initialize`), signalled at the end of
`sessionUpdate:`, with an accessor. Because the connection updates the state *before* calling the handler, in the
same readLoop process, a received signal proves the state already includes that update. This replaces the fixed
200 ms `Delay` with deterministic synchronization. Existing tests that ignore the semaphore are unaffected, because
each test creates its own handler.

### 7.2 New helpers in `ACP2ClientConnectionTest` (category `'helpers - cancel gate'`)

- `agentNotifySessionAndWait: aSessionId update: anUpdateDictionary` — `self agentNotifySession: aSessionId update: anUpdateDictionary`, then `(handler updateReceived waitTimeoutSeconds: 2) ifTrue: [ self fail: 'Session update not delivered within 2 seconds' ]`.
- `toolCallUpdate: aToolCallId capabilities: aCapabilitiesOrNil` — answers `{ 'sessionUpdate' -> 'tool_call_update'. 'toolCallId' -> aToolCallId. 'capabilities' -> aCapabilitiesOrNil }` asDictionary (the key is present even when the value is nil, which encodes JSON null).
- `toolCallUpdateWithoutCapabilities: aToolCallId` — the same, with no `capabilities` key (e.g. `'status' -> 'completed'`).
- `terminalUpdate: aTerminalId capabilities: aCapabilitiesOrNil` / `terminalUpdateWithoutCapabilities: aTerminalId` — the same for `terminal_update`.
- `cancelCapability` — `{ 'cancel' -> Dictionary new } asDictionary`.
- `advertiseCancelForToolCall: aToolCallId inSession: aSessionId` / `advertiseCancelForTerminal: aTerminalId inSession: aSessionId` — `agentNotifySessionAndWait:update:` with `cancelCapability`.
- `assertNothingSentByGate` — proves a rejected call wrote nothing: send `clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ]` (a notification, so it does not block) and assert `(self agentReadMessage at: 'method') equals: 'session/cancel'`. If the gate had leaked a `tool_call/cancel`, it would be read first. This needs no access to the transport's private inbox.

Async test stability rule: every test that relies on session updates calls `connection startReadLoop` first. Every
test that forks a request process (`cancelToolCall…`, `closeSession…`) answers that request with
`respondEmptyResultTo:` or an error response, then waits on a `Semaphore` with `waitTimeoutSeconds: 2`. Gate
rejections are called in the test process directly, because they signal before any send and never block.

### 7.3 `ACP2SessionStateTest` (new, pure unit; no transport)

Build updates with `ACP2SessionUpdate fromDictionary:`. Category `'tests'`.

- `testNewStateIsEmptyAndCancelsNothing`
- `testToolCallUpdateWithCancelMakesToolCallCancellable`
- `testToolCallUpdateWithoutCapabilitiesKeepsPreviousState` (advertise first, then a status-only patch: still cancellable)
- `testToolCallUpdateWithoutCapabilitiesDoesNotAddToolCall`
- `testToolCallUpdateWithNullCapabilitiesWithdrawsCancel`
- `testToolCallUpdateWithObjectWithoutCancelWithdrawsCancel`
- `testToolCallUpdateWithNullCancelWithdrawsCancel` (`{ 'cancel' -> nil }`)
- `testToolCallUpdateWithMalformedCapabilitiesWithdrawsCancel` (`'capabilities' -> 'yes'`)
- `testFinalStatusWithoutCapabilitiesDoesNotWithdrawCancel` (follows TS)
- `testTerminalUpdateWithCancelMakesTerminalCancellable`
- `testTerminalUpdateWithoutCapabilitiesKeepsPreviousState`
- `testTerminalUpdateWithNullCapabilitiesWithdrawsCancel`
- `testToolCallAndTerminalIdsAreTrackedSeparately` (same id string in both kinds)
- `testSubagentUpdateStoresCapabilities`
- `testSubagentUpdateWithObjectReplacesCapabilities`
- `testSubagentUpdateWithoutCapabilitiesKeepsPreviousCapabilities`
- `testSubagentUpdateWithNullCapabilitiesClearsCapabilities`
- `testCanCancelSubagent`
- `testUntrackedUpdateKindsAreIgnored` (agent_message_chunk, state_update, plan_update: state stays `isEmpty`)
- `testUpdateWithoutIdIsIgnored` (tool_call_update without toolCallId)
- `testIsEmptyAfterLastCapabilityIsWithdrawn`

### 7.4 `ACP2ClientConnectionTest` — new tests (category `'tests - cancel gate'`)

State tracking through session/update:
- `testSessionUpdateRecordsCancellableToolCallPerSession` — advertise `call_001` in `sess-001`; assert `canCancelToolCall: 'call_001' inSession: 'sess-001'`, deny it for `inSession: 'sess-002'`.
- `testSessionUpdateRecordsCancellableTerminalPerSession`
- `testSessionUpdateWithdrawsCancelWithNullCapabilities`
- `testSessionUpdateWithoutCapabilitiesKeepsCancel`
- `testSessionStateIsUpdatedBeforeHandlerIsCalled` — install a handler (a small block-based `ACP2MockHandler` subclass, or a `sessionUpdateBlock:` hook added to `ACP2MockHandler`) that records `clientConnection canCancelToolCall: … inSession: …` from inside `sessionUpdate:`; assert it recorded true.
- `testSessionUpdateIsStillDelegatedToHandler` — the handler still receives `ACP2SessionUpdate` with the unwrapped payload (a regression guard for the `registerSessionHandlers` change; complements the existing `testSessionUpdateIsDelegatedToHandler`).
- `testUpdateKindsWithoutCapabilitiesCreateNoSessionState` — after an `agent_message_chunk`, `deny: (clientConnection hasSessionState: 'sess-001')`.
- `testSubagentCapabilitiesAreTrackedOnParentSession` — a `subagent_update` with `sessionId 'child-1'` and `capabilities { cancel: {} }` sent on `sess-001`; assert `canCancelSubagent: 'child-1' inSession: 'sess-001'` and `subagentCapabilitiesAt:inSession:` includes `'cancel'`.
- `testChildSessionToolCallIsGatedByChildSessionId` — advertise `call_009` on `child-1`; `cancelToolCallBy:` with `sessionId 'child-1'` is sent, while the same id with `'sess-001'` is rejected.

Gate — rejected (no request sent):
- `testCancelToolCallOfUnknownToolCallIsRejectedWithoutSending` — `self should: [ clientConnection cancelToolCallBy: [ :p | p sessionId: 'sess-001'; toolCallId: 'call_001' ] ] raise: ACP2RequestError withExceptionDo: [ :e | self assert: e isInvalidParams. self assert: (e messageText includesSubstring: 'call_001') ]`, then `assertNothingSentByGate`.
- `testCancelToolCallWithRawDictionaryIsRejectedWithoutSending` — the same through `cancelToolCall: { 'sessionId' -> 'sess-001'. 'toolCallId' -> 'call_001' } asDictionary`.
- `testCancelToolCallAfterCancelWithdrawnIsRejected` — advertise, then patch with `capabilities: nil`, then reject.
- `testCancelToolCallInOtherSessionIsRejected` — advertise in `sess-001`, cancel with `sess-002`.
- `testCancelTerminalOfUnknownTerminalIsRejectedWithoutSending`
- `testCancelTerminalWithRawDictionaryIsRejectedWithoutSending`
- `testCancelTerminalAfterCancelWithdrawnIsRejected`

Gate — allowed (request sent):
- `testCancelToolCallBySendsCorrectRequest` — **changed** existing test: `connection startReadLoop`, `advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'`, then the existing fork / readMessage / assert / `respondEmptyResultTo:` / `sem wait` body. Without the advertise step it would now fail, by design.
- `testCancelTerminalBySendsCorrectRequest` — **changed** the same way (`advertiseCancelForTerminal: 'dev' inSession: 'sess-001'`).
- `testCancelToolCallWithRawDictionarySendsRequestWhenAdvertised`
- `testCancelTerminalWithRawDictionarySendsRequestWhenAdvertised`
- `testAgentInvalidParamsAfterAcceptedGateIsSignalled` — advertise, fork `cancelToolCallBy:` and capture the signalled error inside the fork (`on: ACP2RequestError do: [ :e | error := e ]`, then `sem signal`), have the agent answer `{ 'error' -> { 'code' -> -32602. 'message' -> 'already final' } }`; assert `error isInvalidParams`. This covers the documented check-then-send race.

Session lifecycle:
- `testCloseSessionDropsSessionState` — advertise in `sess-001`, fork `closeSessionBy:`, respond with an empty result, `sem wait`; `deny: (clientConnection hasSessionState: 'sess-001')` and `deny: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001')`.
- `testDeleteSessionDropsSessionState`
- `testCloseSessionKeepsOtherSessionsState` — states for `sess-001` and `sess-002`; closing `sess-001` keeps `sess-002`.
- `testFailedCloseSessionKeepsSessionState` — the agent answers an error (e.g. `-32002` with `sessionId` data); the fork catches `ACP2RequestError`; the state is still there.
- `testFailedDeleteSessionKeepsSessionState`

Concurrency (smoke test, not exhaustive):
- `testConcurrentUpdatesAndChecksDoNotCorruptState` — with the readLoop started, the agent side writes about 200 alternating `tool_call_update` patches (advertise / withdraw) for `call_000`…`call_049`. At the same time a `userBackgroundPriority` process loops `canCancelToolCall:inSession:` over the same ids. Wait for the last update (a final `tool_call_update` that advertises `call_last`, synchronized with `updateReceived` counting, or a `waitTimeoutSeconds: 5` on a semaphore). Assert no error was raised in the checking process (captured with `on: Error do:`) and that the final state matches the last patch per id.

### 7.5 `ACP2RequestErrorTest` (changed)

- `testIsInvalidParams` — `assert: (ACP2RequestError invalidParams: 'x') isInvalidParams`; `deny: (ACP2RequestError methodNotFound: 'm') isInvalidParams`; `assert:` for an error from `signalForRpcError:` with code `-32602` (captured with `on:do:`).

### 7.6 `ACP2ClientTest` (only if §3.4 is adopted)

- Extend `testRespondsToLoginConfigOptionAndItemCancelApi` with `#canCancelToolCall:inSession:` and `#canCancelTerminal:inSession:`.

## 8. Implementation order (TDD slices)

1. `ACP2RequestError>>isInvalidParams` + `testIsInvalidParams`.
2. `ACP2SessionState` + `ACP2SessionStateTest` (pure unit).
3. `ACP2MockHandler` `updateReceived` semaphore; `ACP2ClientConnection` `initialize`, `handleSessionUpdate:`, `recordUpdate:inSession:`, queries, mutex + state-tracking tests.
4. The gate in `cancelToolCall:` / `cancelTerminal:` + the gate tests, and update the two existing cancel tests.
5. State removal in `closeSession:` / `deleteSession:` + lifecycle tests.
6. Class and method comments (§6), the optional facade queries (§3.4), and the concurrency smoke test.
7. Re-run the full `ACP2-Tests` package. No new constants are introduced, so `ACP2Constants initialize` is not
   needed after import.
