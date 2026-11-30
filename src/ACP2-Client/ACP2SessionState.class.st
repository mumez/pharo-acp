"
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
- #subagentSessionIds - every child sessionId seen in a subagent_update, even after its capabilities were cleared
- #isEmpty - whether I track nothing
- self class #tracks: - whether an update kind can change my state (lets callers skip the rest cheaply)

Internal Representation:
- sessionId - the session I belong to
- cancellableToolCalls / cancellableTerminals / cancellableSubagents - Sets of ids whose latest capabilities advertise cancel
- subagentCapabilities - Dictionary from child sessionId to its latest capabilities Dictionary
- childSessionIds - Set of every child sessionId seen, so that the owner can drop the children's states with mine

Implementation Points:
- I am not thread-safe; ACP2ClientConnection serializes every access with its sessionStatesMutex
- A final status or exitStatus without a capabilities patch does not withdraw cancel (same as the TypeScript SDK); the agent then answers -32602
"
Class {
	#name : 'ACP2SessionState',
	#superclass : 'Object',
	#instVars : [
		'sessionId',
		'cancellableToolCalls',
		'cancellableTerminals',
		'cancellableSubagents',
		'subagentCapabilities',
		'childSessionIds'
	],
	#category : 'ACP2-Client',
	#package : 'ACP2-Client'
}

{ #category : 'instance creation' }
ACP2SessionState class >> sessionId: aString [

	^ self new
		  sessionId: aString;
		  yourself
]

{ #category : 'testing' }
ACP2SessionState class >> tracks: anACP2SessionUpdate [
	"Answer whether anACP2SessionUpdate is of a kind that #applyUpdate: reads."

	^ anACP2SessionUpdate isToolCallUpdate or: [
		  anACP2SessionUpdate isTerminalUpdate or: [ anACP2SessionUpdate isSubagentUpdate ] ]
]

{ #category : 'updating' }
ACP2SessionState >> applySubagentUpdate: anACP2SubagentUpdate [
	"Remember the child even without capabilities. An object replaces the stored capabilities;
	null or a malformed value clears them."

	| childId capabilities |
	childId := anACP2SubagentUpdate sessionId ifNil: [ ^ self ].
	self childSessionIds add: childId.
	self applyCancelCapabilityOf: anACP2SubagentUpdate id: childId to: self cancellableSubagents.
	anACP2SubagentUpdate hasCapabilities ifFalse: [ ^ self ].
	capabilities := anACP2SubagentUpdate rawValues at: 'capabilities'.
	capabilities isDictionary
		ifTrue: [ self subagentCapabilities at: childId put: capabilities copy ]
		ifFalse: [ self subagentCapabilities removeKey: childId ifAbsent: [  ] ]
]

{ #category : 'updating' }
ACP2SessionState >> applyTerminalUpdate: anACP2TerminalUpdate [

	self
		applyCancelCapabilityOf: anACP2TerminalUpdate
		id: anACP2TerminalUpdate terminalId
		to: self cancellableTerminals
]

{ #category : 'updating' }
ACP2SessionState >> applyToolCallUpdate: anACP2ToolCallUpdate [

	self
		applyCancelCapabilityOf: anACP2ToolCallUpdate
		id: anACP2ToolCallUpdate toolCallId
		to: self cancellableToolCalls
]

{ #category : 'updating' }
ACP2SessionState >> applyUpdate: anACP2SessionUpdate [

	anACP2SessionUpdate isToolCallUpdate ifTrue: [
		^ self applyToolCallUpdate: anACP2SessionUpdate toolCallUpdate ].
	anACP2SessionUpdate isTerminalUpdate ifTrue: [
		^ self applyTerminalUpdate: anACP2SessionUpdate terminalUpdate ].
	anACP2SessionUpdate isSubagentUpdate ifTrue: [
		^ self applySubagentUpdate: anACP2SessionUpdate subagentUpdate ]
]

{ #category : 'accessing' }
ACP2SessionState >> cancellableSubagents [

	^ cancellableSubagents
]

{ #category : 'accessing' }
ACP2SessionState >> cancellableTerminals [

	^ cancellableTerminals
]

{ #category : 'accessing' }
ACP2SessionState >> cancellableToolCalls [

	^ cancellableToolCalls
]

{ #category : 'accessing' }
ACP2SessionState >> childSessionIds [

	^ childSessionIds
]

{ #category : 'accessing' }
ACP2SessionState >> subagentCapabilities [

	^ subagentCapabilities
]

{ #category : 'private' }
ACP2SessionState >> applyCancelCapabilityOf: aPatch id: anId to: aSet [
	"Port of the TypeScript SDK's applyCancelCapability: an absent capabilities key leaves aSet unchanged."

	aPatch hasCapabilities ifFalse: [ ^ self ].
	anId ifNil: [ ^ self ].
	aPatch isCancellable
		ifTrue: [ aSet add: anId ]
		ifFalse: [ aSet remove: anId ifAbsent: [  ] ]
]

{ #category : 'testing' }
ACP2SessionState >> canCancelSubagent: aChildSessionId [

	^ self cancellableSubagents includes: aChildSessionId
]

{ #category : 'testing' }
ACP2SessionState >> canCancelTerminal: aTerminalId [

	^ self cancellableTerminals includes: aTerminalId
]

{ #category : 'testing' }
ACP2SessionState >> canCancelToolCall: aToolCallId [

	^ self cancellableToolCalls includes: aToolCallId
]

{ #category : 'initialization' }
ACP2SessionState >> initialize [

	super initialize.
	cancellableToolCalls := Set new.
	cancellableTerminals := Set new.
	cancellableSubagents := Set new.
	subagentCapabilities := Dictionary new.
	childSessionIds := Set new
]

{ #category : 'testing' }
ACP2SessionState >> isEmpty [

	^ self cancellableToolCalls isEmpty and: [
		  self cancellableTerminals isEmpty and: [ self childSessionIds isEmpty ] ]
]

{ #category : 'accessing' }
ACP2SessionState >> sessionId [

	^ sessionId
]

{ #category : 'accessing' }
ACP2SessionState >> sessionId: aString [

	sessionId := aString
]

{ #category : 'accessing' }
ACP2SessionState >> subagentCapabilitiesAt: aChildSessionId [

	^ self subagentCapabilities at: aChildSessionId ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2SessionState >> subagentSessionIds [

	^ self childSessionIds copy
]
