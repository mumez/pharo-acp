"
I am a minimal concrete ACP2ClientHandler that writes what the agent reports to the Transcript.

Responsibility:
- I write one header line per session/update (Session update [kind]: ) followed by details for the kinds I know:
  agent messages, notice, compaction_update / compaction_summary_chunk, replay_complete, subagent_update,
  session_message / session_message_chunk, terminal_update / terminal_output_chunk, state_update,
  plan_update (items and markdown) and plan_removed
- Detail lines are indented, except free-form bodies: an agent message's text and a markdown plan's content are
  written flush-left as they are (a markdown plan's content follows its indented 'plan <id> (markdown...):' line)
- I keep the session's plans by planId, so that a plan_removed for a planId I never saw is ignored (nothing is written)
- I approve every permission request with the 'allow' option and log it
- I write each auth/status_update: its state, then one indented line per account with its label, description and
  whether it is active. I never write an account's name, email or organization (personal data)

Collaborators:
- ACP2SessionUpdate and its typed views (ACP2Notice, ACP2CompactionUpdate, ACP2SubagentUpdate, ACP2SessionMessage,
  ACP2TerminalUpdate, ACP2TerminalOutputChunk, ACP2StateUpdate, ACP2PlanUpdate, ACP2PlanRemoved): what I describe
- ACP2AuthStatus / ACP2AuthAccount: the auth status I describe
- ACP2Client: uses me as its default handler

Public API:
- sessionUpdate: / requestPermission: / authStatusUpdate: - the agent callbacks
- transcript / transcript: - the stream I write to; set it to write to another stream (e.g. a WriteStream in tests) instead of Transcript
- plans - a copy of the plans I know, as a Dictionary from planId to ACP2PlanUpdate

Implementation Points:
- Everything is written as plain text. Fields that the v2 spec defines as plain text (title, message, label, ...) and
  fields that may contain Markdown (ContentBlock text, a markdown plan's content, permission titles, command names, ...)
  are both written as-is; Markdown is not rendered.
- Fields left out of a patch are not written; a compaction_update without status is shown as 'status unchanged'.
- terminal_output_chunk data is base64-decoded chunk by chunk as UTF-8; a chunk that does not decode is shown by its size.
- Unknown kinds get only the header line.
"
Class {
	#name : 'ACP2TranscriptHandler',
	#superclass : 'ACP2ClientHandler',
	#instVars : [
		'transcript',
		'plans'
	],
	#category : 'ACP2-Client',
	#package : 'ACP2-Client'
}

{ #category : 'agent-callbacks - auth' }
ACP2TranscriptHandler >> authStatusUpdate: anACP2AuthStatus [
	"Write only the state and each account's label, description and active:
	 name, email and organization SHOULD NOT be logged."

	self show: 'Auth status update: ' , (self stringOf: anACP2AuthStatus printableState).
	anACP2AuthStatus accounts do: [ :each | self showAuthAccount: each ].
	self transcript flush
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showAuthAccount: anACP2AuthAccount [
	"A label that is not a String is never written by its contents: it may carry personal data."

	self showIndented: ('account: {1}{2}{3}' format: {
				 (self stringOf: anACP2AuthAccount printableLabel).
				 (self authAccountDescriptionSuffixOf: anACP2AuthAccount).
				 (anACP2AuthAccount isActive
					  ifTrue: [ ' (active)' ]
					  ifFalse: [ '' ]) })
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> authAccountDescriptionSuffixOf: anACP2AuthAccount [
	"' - <description>', or '' when there is none. A description that is not a String is never written
	 by its contents: it may carry personal data."

	^ anACP2AuthAccount description
		  ifNil: [ '' ]
		  ifNotNil: [ :description |
			  ' - ' , (description isString
				   ifTrue: [ description ]
				   ifFalse: [ '<non-string>' ]) ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> decodedTerminalData: aBase64String [

	^ [ aBase64String base64Decoded utf8Decoded ]
		  on: Error
		  do: [ '<' , aBase64String size printString , ' base64 characters>' ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> detailSelectors [

	^ Dictionary newFrom: {
			  ('agent_message' -> #showContentOf:).
			  ('agent_message_chunk' -> #showContentOf:).
			  ('notice' -> #showNotice:).
			  ('compaction_update' -> #showCompactionUpdate:).
			  ('compaction_summary_chunk' -> #showCompactionSummaryChunk:).
			  ('replay_complete' -> #showReplayComplete:).
			  ('subagent_update' -> #showSubagentUpdate:).
			  ('session_message' -> #showSessionMessage:).
			  ('session_message_chunk' -> #showSessionMessageChunk:).
			  ('terminal_update' -> #showTerminalUpdate:).
			  ('terminal_output_chunk' -> #showTerminalOutputChunk:).
			  ('state_update' -> #showStateUpdate:).
			  ('plan_update' -> #showPlanUpdate:).
			  ('plan_removed' -> #showPlanRemoved:) }
]

{ #category : 'initialization' }
ACP2TranscriptHandler >> initialize [

	super initialize.
	transcript := Transcript.
	plans := Dictionary new
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> isIgnored: aSessionUpdate [
	"A client MUST ignore a plan_removed for a planId it does not know."

	^ aSessionUpdate isPlanRemoved and: [
		  (plans includesKey: aSessionUpdate planRemoved planId) not ]
]

{ #category : 'accessing' }
ACP2TranscriptHandler >> plans [
	"A copy, so that callers cannot change which plans I know."

	^ plans copy
]

{ #category : 'agent-callbacks' }
ACP2TranscriptHandler >> requestPermission: anACPRequestPermission [

	self show: 'Permission requested: ' , anACPRequestPermission printString.
	transcript flush.
	^ anACPRequestPermission makeResponse
		  selectOptionId: 'allow';
		  yourself
]

{ #category : 'agent-callbacks' }
ACP2TranscriptHandler >> sessionUpdate: aSessionUpdate [

	(self isIgnored: aSessionUpdate) ifTrue: [ ^ self ].
	self show: 'Session update [' , aSessionUpdate sessionUpdate asString , ']: '.
	(self detailSelectors at: aSessionUpdate sessionUpdate ifAbsent: [ nil ])
		ifNotNil: [ :selector | self perform: selector with: aSessionUpdate ].
	transcript flush
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> show: aString [

	transcript
		nextPutAll: aString;
		cr
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showCompactionSummaryChunk: aSessionUpdate [

	self showIndented: 'compaction ' , (self stringOf: aSessionUpdate compactionId) , ': '
		, (self textOf: aSessionUpdate content)
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showCompactionUpdate: aSessionUpdate [

	| compaction |
	compaction := aSessionUpdate compactionUpdate.
	self showIndented: 'compaction ' , (self stringOf: compaction compactionId) , ': '
		, (compaction status ifNil: [ 'status unchanged' ]) asString.
	compaction error ifNotNil: [ :error | self showIndented: 'error: ' , error asString ].
	compaction summary do: [ :block | self showIndented: 'summary: ' , (self textOf: block) ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showContentOf: aSessionUpdate [

	self show: (self textOf: aSessionUpdate content)
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showIndented: aString [

	self show: '  ' , aString
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showMarkdownPlan: anACPPlanUpdate [

	self showIndented: 'plan ' , (self stringOf: anACPPlanUpdate planId) , ' (markdown'
		, (anACPPlanUpdate path ifNil: [ '' ] ifNotNil: [ :path | ', ' , path ]) , '):'.
	anACPPlanUpdate content ifNotNil: [ :markdown | self show: markdown ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showNotice: aSessionUpdate [

	| notice line |
	notice := aSessionUpdate notice.
	line := '[' , (self stringOf: notice severity) , '] ' , (self stringOf: notice title).
	notice description ifNotNil: [ :description | line := line , ' - ' , description ].
	self showIndented: line
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showPlanRemoved: aSessionUpdate [

	| planId |
	planId := aSessionUpdate planRemoved planId.
	plans removeKey: planId.
	self showIndented: 'plan ' , (self stringOf: planId) , ' removed'
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showPlanUpdate: aSessionUpdate [

	"A plan_update without a plan (or without its required planId) gets only the header line."

	| plan |
	plan := aSessionUpdate planUpdate.
	(plan isNil or: [ plan planId isNil ]) ifTrue: [ ^ self ].
	plans at: plan planId put: plan.
	plan isMarkdown ifTrue: [ ^ self showMarkdownPlan: plan ].
	self showIndented: 'plan ' , (self stringOf: plan planId) , ' (' , (self stringOf: plan type) , '):'.
	plan entries do: [ :entry |
		self showIndented: '- [' , (self stringOf: entry status) , '] ' , (self stringOf: entry content) ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showReplayComplete: aSessionUpdate [

	self showIndented: 'replay complete'
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showSessionMessage: aSessionUpdate [

	| message |
	message := aSessionUpdate sessionMessage.
	self showIndented: 'message ' , (self stringOf: message messageId) , ' ('
		, (self stringOf: message senderSessionId) , ' -> ' , (self stringOf: message recipientSessionId)
		, '): ' , (self textOfAll: message content)
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showSessionMessageChunk: aSessionUpdate [

	self showIndented: 'message ' , (self stringOf: aSessionUpdate messageId) , ': '
		, (self textOf: aSessionUpdate content)
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showState: anACPStateUpdate [

	| line |
	line := 'state: ' , (self stringOf: anACPStateUpdate state).
	anACPStateUpdate stopReason ifNotNil: [ :reason | line := line , ' (stopReason: ' , reason , ')' ].
	self showIndented: line.
	anACPStateUpdate error ifNotNil: [
		self showIndented: 'error: ' , (self stringOf: anACPStateUpdate errorCode) , ' '
			, (self stringOf: anACPStateUpdate errorMessage) ].
	anACPStateUpdate background do: [ :work |
		self showIndented: 'background: ' , (self stringOf: work type) , ' '
			, (self stringOf: (work terminalId ifNil: [ work toolCallId ifNil: [ work sessionId ] ])) ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showStateUpdate: aSessionUpdate [

	self showState: aSessionUpdate stateUpdate
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showSubagentUpdate: aSessionUpdate [

	| subagent line |
	subagent := aSessionUpdate subagentUpdate.
	line := 'subagent ' , (self stringOf: subagent sessionId).
	subagent title ifNotNil: [ :title | line := line , ': ' , title ].
	subagent description ifNotNil: [ :description | line := line , ' - ' , description ].
	self showIndented: line.
	subagent state ifNotNil: [ :state | self showState: state ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showTerminalOutputChunk: aSessionUpdate [

	| chunk |
	chunk := aSessionUpdate terminalOutputChunk.
	self showIndented: 'terminal ' , (self stringOf: chunk terminalId) , ': '
		, (self decodedTerminalData: chunk data)
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> showTerminalUpdate: aSessionUpdate [

	| terminal line |
	terminal := aSessionUpdate terminalUpdate.
	line := 'terminal ' , (self stringOf: terminal terminalId).
	terminal command ifNotNil: [ :command | line := line , ': ' , command asString ].
	self showIndented: line.
	terminal hasExited ifTrue: [
		self showIndented: 'exited: ' , (terminal exitCode
				  ifNil: [ 'signal ' , (self stringOf: terminal signal) ]
				  ifNotNil: [ :code | 'code ' , code printString ]) ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> stringOf: anObject [

	^ anObject ifNil: [ '-' ] ifNotNil: [ anObject asString ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> textOf: anACPContentBlock [

	anACPContentBlock ifNil: [ ^ '' ].
	^ anACPContentBlock text ifNil: [ '<' , anACPContentBlock type asString , '>' ]
]

{ #category : 'private - showing' }
ACP2TranscriptHandler >> textOfAll: aCollectionOfContentBlocks [

	^ ' ' join: (aCollectionOfContentBlocks collect: [ :block | self textOf: block ])
]

{ #category : 'accessing' }
ACP2TranscriptHandler >> transcript [

	^ transcript
]

{ #category : 'accessing' }
ACP2TranscriptHandler >> transcript: aStream [

	transcript := aStream
]
