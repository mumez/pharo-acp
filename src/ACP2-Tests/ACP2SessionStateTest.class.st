"
I test ACP2SessionState: the per-session tracking of cancellable tool calls and terminals and of subagent capabilities.

Responsibility:
- I verify the patch semantics of capabilities (absent keeps, null clears, an object replaces, malformed withdraws)
- I verify that tool calls, terminals, and subagents are tracked separately and that untracked update kinds are ignored

Collaborators:
- ACP2SessionState: the class under test
- ACP2SessionUpdate: builds the typed updates I apply
"
Class {
	#name : 'ACP2SessionStateTest',
	#superclass : 'TestCase',
	#instVars : [
		'state'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'helpers' }
ACP2SessionStateTest >> apply: anUpdateDictionary [

	state applyUpdate: (ACP2SessionUpdate fromDictionary: anUpdateDictionary)
]

{ #category : 'helpers' }
ACP2SessionStateTest >> cancelCapability [

	^ { ('cancel' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> subagentUpdate: aChildSessionId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'subagent_update').
		  ('sessionId' -> aChildSessionId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> subagentUpdateWithoutCapabilities: aChildSessionId [

	^ {
		  ('sessionUpdate' -> 'subagent_update').
		  ('sessionId' -> aChildSessionId).
		  ('title' -> 'Child') } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> terminalUpdate: aTerminalId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'terminal_update').
		  ('terminalId' -> aTerminalId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> terminalUpdateWithoutCapabilities: aTerminalId [

	^ {
		  ('sessionUpdate' -> 'terminal_update').
		  ('terminalId' -> aTerminalId).
		  ('exitStatus' -> { ('exitCode' -> 0) } asDictionary) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> toolCallUpdate: aToolCallId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'tool_call_update').
		  ('toolCallId' -> aToolCallId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionStateTest >> toolCallUpdateWithoutCapabilities: aToolCallId [

	^ {
		  ('sessionUpdate' -> 'tool_call_update').
		  ('toolCallId' -> aToolCallId).
		  ('status' -> 'completed') } asDictionary
]

{ #category : 'running' }
ACP2SessionStateTest >> setUp [

	super setUp.
	state := ACP2SessionState sessionId: 'sess-001'
]

{ #category : 'tests' }
ACP2SessionStateTest >> testCanCancelSubagent [

	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self apply: (self subagentUpdate: 'child-2' capabilities: Dictionary new).
	self assert: (state canCancelSubagent: 'child-1').
	self deny: (state canCancelSubagent: 'child-2').
	self deny: (state canCancelSubagent: 'child-3')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testFinalStatusWithoutCapabilitiesDoesNotWithdrawCancel [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: {
			('sessionUpdate' -> 'tool_call_update').
			('toolCallId' -> 'call_001').
			('status' -> 'failed') } asDictionary.
	self assert: (state canCancelToolCall: 'call_001')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testIsEmptyAfterLastCapabilityIsWithdrawn [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self deny: state isEmpty.
	self apply: (self toolCallUpdate: 'call_001' capabilities: nil).
	self deny: state isEmpty.
	self apply: (self subagentUpdate: 'child-1' capabilities: nil).
	self deny: state isEmpty.
	self deny: (state canCancelSubagent: 'child-1')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testNewStateIsEmptyAndCancelsNothing [

	self assert: state isEmpty.
	self assert: state sessionId equals: 'sess-001'.
	self deny: (state canCancelToolCall: 'call_001').
	self deny: (state canCancelTerminal: 'dev').
	self deny: (state canCancelSubagent: 'child-1').
	self assert: (state subagentCapabilitiesAt: 'child-1') isNil
]

{ #category : 'tests' }
ACP2SessionStateTest >> testSubagentUpdateStoresCapabilities [

	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self
		assert: (state subagentCapabilitiesAt: 'child-1')
		equals: self cancelCapability
]

{ #category : 'tests' }
ACP2SessionStateTest >> testSubagentUpdateWithNullCapabilitiesClearsCapabilities [

	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self apply: (self subagentUpdate: 'child-1' capabilities: nil).
	self assert: (state subagentCapabilitiesAt: 'child-1') isNil.
	self deny: (state canCancelSubagent: 'child-1')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testSubagentUpdateWithObjectReplacesCapabilities [

	| other |
	other := { ('other' -> Dictionary new) } asDictionary.
	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self apply: (self subagentUpdate: 'child-1' capabilities: other).
	self assert: (state subagentCapabilitiesAt: 'child-1') equals: other.
	self deny: (state canCancelSubagent: 'child-1')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testSubagentUpdateWithoutCapabilitiesKeepsPreviousCapabilities [

	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self apply: (self subagentUpdateWithoutCapabilities: 'child-1').
	self assert: (state canCancelSubagent: 'child-1')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testTerminalUpdateWithCancelMakesTerminalCancellable [

	self apply: (self terminalUpdate: 'dev' capabilities: self cancelCapability).
	self assert: (state canCancelTerminal: 'dev').
	self deny: (state canCancelToolCall: 'dev')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testTerminalUpdateWithNullCapabilitiesWithdrawsCancel [

	self apply: (self terminalUpdate: 'dev' capabilities: self cancelCapability).
	self apply: (self terminalUpdate: 'dev' capabilities: nil).
	self deny: (state canCancelTerminal: 'dev')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testTerminalUpdateWithoutCapabilitiesKeepsPreviousState [

	self apply: (self terminalUpdate: 'dev' capabilities: self cancelCapability).
	self apply: (self terminalUpdateWithoutCapabilities: 'dev').
	self assert: (state canCancelTerminal: 'dev')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallAndTerminalIdsAreTrackedSeparately [

	self apply: (self toolCallUpdate: 'same' capabilities: self cancelCapability).
	self apply: (self terminalUpdate: 'same' capabilities: self cancelCapability).
	self apply: (self terminalUpdate: 'same' capabilities: nil).
	self assert: (state canCancelToolCall: 'same').
	self deny: (state canCancelTerminal: 'same')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithCancelMakesToolCallCancellable [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self assert: (state canCancelToolCall: 'call_001').
	self deny: (state canCancelToolCall: 'call_002').
	self deny: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithMalformedCapabilitiesWithdrawsCancel [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self toolCallUpdate: 'call_001' capabilities: 'yes').
	self deny: (state canCancelToolCall: 'call_001')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithNullCancelWithdrawsCancel [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self toolCallUpdate: 'call_001' capabilities: { ('cancel' -> nil) } asDictionary).
	self deny: (state canCancelToolCall: 'call_001')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithNullCapabilitiesWithdrawsCancel [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self toolCallUpdate: 'call_001' capabilities: nil).
	self deny: (state canCancelToolCall: 'call_001').
	self assert: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithObjectWithoutCancelWithdrawsCancel [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self toolCallUpdate: 'call_001' capabilities: Dictionary new).
	self deny: (state canCancelToolCall: 'call_001')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithoutCapabilitiesDoesNotAddToolCall [

	self apply: (self toolCallUpdateWithoutCapabilities: 'call_001').
	self deny: (state canCancelToolCall: 'call_001').
	self assert: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testToolCallUpdateWithoutCapabilitiesKeepsPreviousState [

	self apply: (self toolCallUpdate: 'call_001' capabilities: self cancelCapability).
	self apply: (self toolCallUpdateWithoutCapabilities: 'call_001').
	self assert: (state canCancelToolCall: 'call_001')
]

{ #category : 'tests' }
ACP2SessionStateTest >> testUntrackedUpdateKindsAreIgnored [

	self apply: {
			('sessionUpdate' -> 'agent_message_chunk').
			('capabilities' -> self cancelCapability) } asDictionary.
	self apply: {
			('sessionUpdate' -> 'state_update').
			('state' -> 'running') } asDictionary.
	self apply: {
			('sessionUpdate' -> 'plan_update').
			('plan' -> { ('entries' -> #(  )) } asDictionary) } asDictionary.
	self assert: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testUpdateWithoutIdIsIgnored [

	self apply: {
			('sessionUpdate' -> 'tool_call_update').
			('capabilities' -> self cancelCapability) } asDictionary.
	self apply: {
			('sessionUpdate' -> 'subagent_update').
			('capabilities' -> self cancelCapability) } asDictionary.
	self assert: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testSubagentSessionIdsAreKeptAfterCapabilitiesAreCleared [

	self apply: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self apply: (self subagentUpdate: 'child-1' capabilities: nil).
	self apply: (self subagentUpdateWithoutCapabilities: 'child-2').
	self assert: state subagentSessionIds asSet equals: #( 'child-1' 'child-2' ) asSet.
	self deny: (state canCancelSubagent: 'child-2').
	self deny: state isEmpty
]

{ #category : 'tests' }
ACP2SessionStateTest >> testTracksOnlyCapabilityBearingKinds [

	#( 'tool_call_update' 'terminal_update' 'subagent_update' ) do: [ :kind |
		self assert: (ACP2SessionState tracks:
				 (ACP2SessionUpdate fromDictionary: { ('sessionUpdate' -> kind) } asDictionary)) ].
	#( 'agent_message_chunk' 'state_update' 'plan_update' ) do: [ :kind |
		self deny: (ACP2SessionState tracks:
				 (ACP2SessionUpdate fromDictionary: { ('sessionUpdate' -> kind) } asDictionary)) ]
]
