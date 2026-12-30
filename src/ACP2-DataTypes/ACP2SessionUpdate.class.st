"
I represent the update object of a v2 session/update notification: one event reported by the agent while a session exists.

Responsibility:
- I tell which kind of update this is (the sessionUpdate discriminator) through is* tests
- I expose the fields shared by several kinds (content, messageId, compactionId, ...)
- I hand out a typed object for kinds with their own structure

Collaborators:
- ACP2ClientConnection: creates me from the params of each session/update notification
- ACP2ClientHandler: receives me in #sessionUpdate:
- ACP2StateUpdate, ACP2ToolCallUpdate, ACP2ToolCallContentChunk, ACP2TerminalUpdate, ACP2TerminalOutputChunk,
  ACP2PlanUpdate, ACP2PlanRemoved, ACP2Notice, ACP2CompactionUpdate, ACP2SubagentUpdate, ACP2SessionMessage:
  the typed views I return

Public API:
- sessionUpdate - the raw kind string
- is* - kind tests (isAgentMessageChunk, isAgentThought, isStateUpdate, isToolCallUpdate, isToolCallContentChunk,
  isTerminalUpdate, isTerminalOutputChunk, isPlanUpdate, isPlanRemoved, isNotice, isCompactionUpdate,
  isCompactionSummaryChunk, isReplayComplete, isSubagentUpdate, isSessionMessage, isSessionMessageChunk, ...)
- stateUpdate / toolCallUpdate / toolCallContentChunk / terminalUpdate / terminalOutputChunk / planUpdate /
  planRemoved / notice / compactionUpdate / subagentUpdate / sessionMessage - typed view for the matching kind,
  nil for any other kind
- content / messageId / compactionId - shared fields of chunk kinds (e.g. session_message_chunk, compaction_summary_chunk)
- state / stopReason - shortcuts into a state_update
- used / size / cost - fields of a usage_update; hasUsed / hasSize / hasCost tell an omitted field (unchanged) from a null one (cleared)

Implementation Points:
- I keep the raw dictionary; typed views are built on demand from the same rawValues
- Unknown kinds are kept as-is so that clients can ignore them
"
Class {
	#name : 'ACP2SessionUpdate',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionUpdate >> sessionUpdate [

	^ self rawValues at: 'sessionUpdate' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> content [

    ^ self valueAt: 'content' typed: ACP2ContentBlock in: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> state [

	^ self rawValues at: 'state' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> stopReason [

	^ self stateUpdate ifNotNil: [ :stateUpdate | stateUpdate stopReason ]
]

{ #category : 'accessing' }
ACP2SessionUpdate >> stateUpdate [

	self isStateUpdate ifFalse: [ ^ nil ].
	^ ACP2StateUpdate fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> messageId [

	^ self rawValues at: 'messageId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> availableCommands [

	self isAvailableCommandsUpdate ifFalse: [ ^ #() ].
	^ self valuesAt: 'availableCommands' typed: ACP2AvailableCommand in: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> planRemoved [

	self isPlanRemoved ifFalse: [ ^ nil ].
	^ ACP2PlanRemoved fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> planUpdate [

	self isPlanUpdate ifFalse: [ ^ nil ].
	^ self valueAt: 'plan' typed: ACP2PlanUpdate in: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> toolCallUpdate [

	self isToolCallUpdate ifFalse: [ ^ nil ].
	^ ACP2ToolCallUpdate fromDictionary: self rawValues
]

{ #category : 'testing' }
ACP2SessionUpdate >> isUserMessage [

	^ self sessionUpdate = 'user_message'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isAgentMessage [

	^ self sessionUpdate = 'agent_message'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isAgentMessageChunk [

	^ self sessionUpdate = 'agent_message_chunk'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isStateUpdate [

	^ self sessionUpdate = 'state_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isAgentThoughtChunk [

	^ self sessionUpdate = 'agent_thought_chunk'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isAvailableCommandsUpdate [

	^ self sessionUpdate = 'available_commands_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isConfigOptionUpdate [

	^ self sessionUpdate = 'config_option_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isPlanRemoved [

	^ self sessionUpdate = 'plan_removed'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isPlanUpdate [

	^ self sessionUpdate = 'plan_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isSessionInfoUpdate [

	^ self sessionUpdate = 'session_info_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isToolCallUpdate [

	^ self sessionUpdate = 'tool_call_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isUsageUpdate [

	^ self sessionUpdate = 'usage_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isUserMessageChunk [

	^ self sessionUpdate = 'user_message_chunk'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> configOptions [

	self isConfigOptionUpdate ifFalse: [ ^ #() ].
	^ self valuesAt: 'configOptions' typed: ACP2ConfigOption in: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> title [

	^ self rawValues at: 'title' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> updatedAt [

	^ self rawValues at: 'updatedAt' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> cost [
	"Cumulative session cost of a usage_update (nil when omitted or null).
	The field is a patch: omitted keeps the previous value, null clears it, a value replaces it.
	The value does not exist for the session until an update sets it. Use #hasCost to tell omitted from null."

	^ self rawValues at: 'cost' ifAbsent: []
]

{ #category : 'testing' }
ACP2SessionUpdate >> hasCost [
	"True when this update carries the cost field, even with a null value (which clears it)."

	^ self rawValues includesKey: 'cost'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> size [
	"Total context window size in tokens of a usage_update (nil when omitted or null).
	The field is a patch: omitted keeps the previous value, null clears it, a value replaces it.
	The value does not exist for the session until an update sets it. Use #hasSize to tell omitted from null."

	^ self rawValues at: 'size' ifAbsent: []
]

{ #category : 'testing' }
ACP2SessionUpdate >> hasSize [
	"True when this update carries the size field, even with a null value (which clears it)."

	^ self rawValues includesKey: 'size'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> used [
	"Tokens currently in context of a usage_update (nil when omitted or null).
	The field is a patch: omitted keeps the previous value, null clears it, a value replaces it.
	The value does not exist for the session until an update sets it. Use #hasUsed to tell omitted from null."

	^ self rawValues at: 'used' ifAbsent: []
]

{ #category : 'testing' }
ACP2SessionUpdate >> hasUsed [
	"True when this update carries the used field, even with a null value (which clears it)."

	^ self rawValues includesKey: 'used'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> compactionId [

	^ self rawValues at: 'compactionId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionUpdate >> compactionUpdate [

	self isCompactionUpdate ifFalse: [ ^ nil ].
	^ ACP2CompactionUpdate fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> notice [

	self isNotice ifFalse: [ ^ nil ].
	^ ACP2Notice fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> sessionMessage [

	self isSessionMessage ifFalse: [ ^ nil ].
	^ ACP2SessionMessage fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> subagentUpdate [

	self isSubagentUpdate ifFalse: [ ^ nil ].
	^ ACP2SubagentUpdate fromDictionary: self rawValues
]

{ #category : 'testing' }
ACP2SessionUpdate >> isCompactionSummaryChunk [

	^ self sessionUpdate = 'compaction_summary_chunk'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isCompactionUpdate [

	^ self sessionUpdate = 'compaction_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isNotice [

	^ self sessionUpdate = 'notice'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isReplayComplete [
	"The Agent sends replay_complete exactly once per session/resume with a replayFrom cursor,
	after the replayed history and before the response, even for an empty replay; never when
	replayFrom is omitted. A resume that ends without it and without a successful response
	delivered a truncated replay.
	The Agent holds live updates back from receiving the request until this marker. When the session
	was already active on the connection, a live update sent before that can still arrive before it."

	^ self sessionUpdate = 'replay_complete'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isSessionMessage [

	^ self sessionUpdate = 'session_message'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isSessionMessageChunk [

	^ self sessionUpdate = 'session_message_chunk'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isSubagentUpdate [

	^ self sessionUpdate = 'subagent_update'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> terminalUpdate [

	self isTerminalUpdate ifFalse: [ ^ nil ].
	^ ACP2TerminalUpdate fromDictionary: self rawValues
]

{ #category : 'testing' }
ACP2SessionUpdate >> isTerminalUpdate [

	^ self sessionUpdate = 'terminal_update'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isAgentThought [

	^ self sessionUpdate = 'agent_thought'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isTerminalOutputChunk [

	^ self sessionUpdate = 'terminal_output_chunk'
]

{ #category : 'testing' }
ACP2SessionUpdate >> isToolCallContentChunk [

	^ self sessionUpdate = 'tool_call_content_chunk'
]

{ #category : 'accessing' }
ACP2SessionUpdate >> terminalOutputChunk [

	self isTerminalOutputChunk ifFalse: [ ^ nil ].
	^ ACP2TerminalOutputChunk fromDictionary: self rawValues
]

{ #category : 'accessing' }
ACP2SessionUpdate >> toolCallContentChunk [

	self isToolCallContentChunk ifFalse: [ ^ nil ].
	^ ACP2ToolCallContentChunk fromDictionary: self rawValues
]
