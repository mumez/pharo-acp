"
I test ACP2TranscriptHandler: what it writes for each kind of v2 session/update.

The handler writes to an injected WriteStream instead of the global Transcript, so that each test can check the text.
"
Class {
	#name : 'ACP2TranscriptHandlerTest',
	#superclass : 'TestCase',
	#instVars : [
		'handler',
		'stream'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'helpers' }
ACP2TranscriptHandlerTest >> output [

	^ stream contents
]

{ #category : 'running' }
ACP2TranscriptHandlerTest >> setUp [

	super setUp.
	stream := WriteStream on: String new.
	handler := ACP2TranscriptHandler new transcript: stream
]

{ #category : 'helpers' }
ACP2TranscriptHandlerTest >> textBlock: aString [

	^ {
		  ('type' -> 'text').
		  ('text' -> aString) } asDictionary
]

{ #category : 'helpers' }
ACP2TranscriptHandlerTest >> update: anArrayOfAssociations [

	handler sessionUpdate:
		(ACP2SessionUpdate fromDictionary: anArrayOfAssociations asDictionary)
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testAgentMessageChunkShowsText [

	self update: {
			('sessionUpdate' -> 'agent_message_chunk').
			('content' -> (self textBlock: 'Hello from agent')) }.
	self assert: (self output includesSubstring: 'Session update [agent_message_chunk]: ').
	self assert: (self output includesSubstring: 'Hello from agent')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testCompactionSummaryChunk [

	self update: {
			('sessionUpdate' -> 'compaction_summary_chunk').
			('compactionId' -> 'c1').
			('content' -> (self textBlock: 'Summarized so far')) }.
	self assert: (self output includesSubstring: 'compaction c1: Summarized so far')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testCompactionUpdateWithStatusErrorAndSummary [

	self update: {
			('sessionUpdate' -> 'compaction_update').
			('compactionId' -> 'c1').
			('status' -> 'failed').
			('error' -> 'Out of budget').
			('summary' -> { (self textBlock: 'Partial summary') }) }.
	self assert: (self output includesSubstring: 'compaction c1: failed').
	self assert: (self output includesSubstring: 'error: Out of budget').
	self assert: (self output includesSubstring: 'summary: Partial summary')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testCompactionUpdateWithoutStatus [

	self update: {
			('sessionUpdate' -> 'compaction_update').
			('compactionId' -> 'c1') }.
	self assert: (self output includesSubstring: 'compaction c1: status unchanged')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testCompactionUpdateWithNullStatusShowsInProgress [

	self update: {
			('sessionUpdate' -> 'compaction_update').
			('compactionId' -> 'c1').
			('status' -> nil) }.
	self assert: (self output includesSubstring: 'compaction c1: in_progress')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testNotice [

	self update: {
			('sessionUpdate' -> 'notice').
			('severity' -> 'warning').
			('title' -> 'Rate limited').
			('description' -> 'Retrying in 10s') }.
	self assert: (self output includesSubstring: 'Session update [notice]: ').
	self assert: (self output includesSubstring: '[warning] Rate limited - Retrying in 10s')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testNoticeWithoutDescription [

	self update: {
			('sessionUpdate' -> 'notice').
			('severity' -> 'info').
			('title' -> 'Indexed') }.
	self assert: (self output includesSubstring: '[info] Indexed').
	self deny: (self output includesSubstring: 'Indexed -')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlanRemovedForKnownPlan [

	self update: {
			('sessionUpdate' -> 'plan_update').
			('plan' -> {
				 ('planId' -> 'p1').
				 ('type' -> 'items').
				 ('entries' -> #(  )) } asDictionary) }.
	self update: {
			('sessionUpdate' -> 'plan_removed').
			('planId' -> 'p1') }.
	self assert: (self output includesSubstring: 'plan p1 removed').
	self deny: (handler plans includesKey: 'p1')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlanRemovedForUnknownPlanIsIgnored [

	self update: {
			('sessionUpdate' -> 'plan_removed').
			('planId' -> 'unknown') }.
	self assert: self output isEmpty
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlanUpdateItems [

	self update: {
			('sessionUpdate' -> 'plan_update').
			('plan' -> {
				 ('planId' -> 'p1').
				 ('type' -> 'items').
				 ('entries' -> { {
					  ('content' -> 'Write tests').
					  ('priority' -> 'high').
					  ('status' -> 'pending') } asDictionary }) } asDictionary) }.
	self assert: (self output includesSubstring: 'Session update [plan_update]: ').
	self assert: (self output includesSubstring: 'plan p1 (items):').
	self assert: (self output includesSubstring: '- [pending] Write tests').
	self assert: (handler plans at: 'p1') planId equals: 'p1'
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlanUpdateWithoutPlanShowsOnlyHeader [

	self update: { ('sessionUpdate' -> 'plan_update') }.
	self assert: self output equals: 'Session update [plan_update]: ' , String cr.
	self assert: handler plans isEmpty
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlansCannotBeChangedFromOutside [

	self update: {
			('sessionUpdate' -> 'plan_update').
			('plan' -> {
				 ('planId' -> 'p1').
				 ('type' -> 'items').
				 ('entries' -> #(  )) } asDictionary) }.
	handler plans removeKey: 'p1'.
	self update: {
			('sessionUpdate' -> 'plan_removed').
			('planId' -> 'p1') }.
	self assert: (self output includesSubstring: 'plan p1 removed')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testPlanUpdateMarkdown [

	self update: {
			('sessionUpdate' -> 'plan_update').
			('plan' -> {
				 ('planId' -> 'p2').
				 ('type' -> 'markdown').
				 ('content' -> '# Plan
1. Do it').
				 ('path' -> '/work/PLAN.md') } asDictionary) }.
	self assert: (self output includesSubstring: 'plan p2 (markdown, /work/PLAN.md):').
	self assert: (self output includesSubstring: '# Plan
1. Do it').
	self assert: (handler plans at: 'p2') isMarkdown
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testReplayComplete [

	self update: { ('sessionUpdate' -> 'replay_complete') }.
	self assert: (self output includesSubstring: 'replay complete')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testSessionMessage [

	self update: {
			('sessionUpdate' -> 'session_message').
			('messageId' -> 'm1').
			('senderSessionId' -> 'parent').
			('recipientSessionId' -> 'child').
			('content' -> { (self textBlock: 'Please look this up') }) }.
	self assert: (self output includesSubstring: 'message m1 (parent -> child): Please look this up')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testSessionMessageChunk [

	self update: {
			('sessionUpdate' -> 'session_message_chunk').
			('messageId' -> 'm1').
			('content' -> (self textBlock: 'Please')) }.
	self assert: (self output includesSubstring: 'message m1: Please')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testStateUpdateIdleWithErrorAndBackground [

	self update: {
			('sessionUpdate' -> 'state_update').
			('state' -> 'idle').
			('stopReason' -> 'error').
			('error' -> {
				 ('code' -> -32000).
				 ('message' -> 'Boom') } asDictionary).
			('background' -> { {
				 ('type' -> 'terminal').
				 ('terminalId' -> 't1') } asDictionary }) }.
	self assert: (self output includesSubstring: 'state: idle (stopReason: error)').
	self assert: (self output includesSubstring: 'error: -32000 Boom').
	self assert: (self output includesSubstring: 'background: terminal t1')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testStateUpdateRunning [

	self update: {
			('sessionUpdate' -> 'state_update').
			('state' -> 'running') }.
	self assert: (self output includesSubstring: 'state: running').
	self deny: (self output includesSubstring: 'stopReason')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testSubagentUpdate [

	self update: {
			('sessionUpdate' -> 'subagent_update').
			('sessionId' -> 'child-1').
			('title' -> 'Researcher').
			('description' -> 'Looks things up').
			('state' -> { ('state' -> 'running') } asDictionary) }.
	self assert: (self output includesSubstring: 'subagent child-1: Researcher - Looks things up').
	self assert: (self output includesSubstring: 'state: running')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testSubagentUpdateWithOnlySessionId [

	self update: {
			('sessionUpdate' -> 'subagent_update').
			('sessionId' -> 'child-1') }.
	self assert: (self output includesSubstring: 'subagent child-1').
	self deny: (self output includesSubstring: 'state:')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testTerminalOutputChunkDecodesBase64 [

	self update: {
			('sessionUpdate' -> 'terminal_output_chunk').
			('terminalId' -> 't1').
			('data' -> 'hello' utf8Encoded base64Encoded) }.
	self assert: (self output includesSubstring: 'terminal t1: hello')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testTerminalUpdateExited [

	self update: {
			('sessionUpdate' -> 'terminal_update').
			('terminalId' -> 't1').
			('command' -> 'npm test').
			('exitStatus' -> { ('exitCode' -> 0) } asDictionary) }.
	self assert: (self output includesSubstring: 'terminal t1: npm test').
	self assert: (self output includesSubstring: 'exited: code 0')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testTerminalUpdateSignaled [

	self update: {
			('sessionUpdate' -> 'terminal_update').
			('terminalId' -> 't1').
			('exitStatus' -> { ('signal' -> 'SIGTERM') } asDictionary) }.
	self assert: (self output includesSubstring: 'terminal t1').
	self assert: (self output includesSubstring: 'exited: signal SIGTERM')
]

{ #category : 'tests' }
ACP2TranscriptHandlerTest >> testUnknownKindShowsOnlyHeader [

	self update: { ('sessionUpdate' -> 'future_kind') }.
	self assert: self output equals: 'Session update [future_kind]: ' , String cr
]
