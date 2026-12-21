"
I am a test double for ACP2ClientHandler that records the agent callbacks I receive and answers them with fixed, accepting responses.

Responsibility:
- I record every session/update (updates, lastUpdate), the last permission and elicitation requests, completed elicitation ids, and every auth/status_update
- I answer requestPermission: with allowOnce and createElicitation: with an accept response
- I let a test wait for, or react to, each session update as it is delivered by the readLoop

Collaborators:
- ACP2ClientConnection: delivers agent-initiated callbacks to me in ACP2ClientConnectionTest, ACP2ClientTest and ACP2SystemPromptTest
- ACP2SessionUpdate, ACP2RequestPermission, ACP2CreateElicitation, ACP2CompleteElicitation, ACP2AuthStatus: the typed callback objects I store

Public API and Key Messages:
- #updates / #lastUpdate - the session updates received so far
- #updateReceived - a Semaphore signalled once per session update, so a test can wait for an update delivered by another process
- #sessionUpdateBlock: - a block evaluated with each update before #updateReceived is signalled (e.g. to query the connection's session state from inside the handler)
- #permissionRequest / #elicitationRequest / #completedElicitationIds - what the agent asked for
- #authStatusUpdates - the ACP2AuthStatus snapshots received from auth/status_update, in order

Implementation Points:
- Session updates arrive on the readLoop process, not on the test process; wait on #updateReceived (with a timeout) before asserting
"
Class {
	#name : 'ACP2MockHandler',
	#superclass : 'ACP2ClientHandler',
	#instVars : [
		'lastUpdate',
		'updates',
		'permissionRequest',
		'elicitationRequest',
		'completedElicitationIds',
		'authStatusUpdates',
		'updateReceived',
		'sessionUpdateBlock'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'initialization' }
ACP2MockHandler >> initialize [

	super initialize.
	updates := OrderedCollection new.
	completedElicitationIds := OrderedCollection new.
	authStatusUpdates := OrderedCollection new.
	updateReceived := Semaphore new
]

{ #category : 'agent-callbacks - auth' }
ACP2MockHandler >> authStatusUpdate: anACP2AuthStatus [

	self authStatusUpdates add: anACP2AuthStatus
]

{ #category : 'accessing' }
ACP2MockHandler >> authStatusUpdates [

	^ authStatusUpdates
]

{ #category : 'accessing' }
ACP2MockHandler >> completedElicitationIds [

	^ completedElicitationIds
]

{ #category : 'agent-callbacks' }
ACP2MockHandler >> completeElicitation: anACPCompleteElicitation [

	self completedElicitationIds add: anACPCompleteElicitation elicitationId
]

{ #category : 'agent-callbacks' }
ACP2MockHandler >> createElicitation: anACPCreateElicitation [

	elicitationRequest := anACPCreateElicitation.
	^ anACPCreateElicitation makeResponse accept: { ('name' -> 'mock') } asDictionary;
		  yourself
]

{ #category : 'accessing' }
ACP2MockHandler >> elicitationRequest [

	^ elicitationRequest
]

{ #category : 'accessing' }
ACP2MockHandler >> lastUpdate [

	^ lastUpdate
]

{ #category : 'accessing' }
ACP2MockHandler >> permissionRequest [

	^ permissionRequest
]

{ #category : 'agent-callbacks' }
ACP2MockHandler >> requestPermission: anACPRequestPermission [

	permissionRequest := anACPRequestPermission.
	^ anACPRequestPermission makeResponse allowOnce
]

{ #category : 'agent-callbacks' }
ACP2MockHandler >> sessionUpdate: aSessionUpdate [

	lastUpdate := aSessionUpdate.
	self updates add: aSessionUpdate.
	self sessionUpdateBlock ifNotNil: [ :block | block value: aSessionUpdate ].
	self updateReceived signal
]

{ #category : 'accessing' }
ACP2MockHandler >> sessionUpdateBlock [

	^ sessionUpdateBlock
]

{ #category : 'accessing' }
ACP2MockHandler >> sessionUpdateBlock: aBlock [
	"Evaluated with each session update, before updateReceived is signalled."

	sessionUpdateBlock := aBlock
]

{ #category : 'accessing' }
ACP2MockHandler >> updateReceived [
	"Signalled once per session update delivered to me."

	^ updateReceived
]

{ #category : 'accessing' }
ACP2MockHandler >> updates [

	^ updates
]
