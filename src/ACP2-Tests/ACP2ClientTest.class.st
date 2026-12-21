Class {
	#name : 'ACP2ClientTest',
	#superclass : 'TestCase',
	#instVars : [
		'client'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'running' }
ACP2ClientTest >> setUp [

	super setUp.
	client := ACP2Client new.
	client agentCommand: '/bin/cat' arguments: #(  )
]

{ #category : 'running' }
ACP2ClientTest >> tearDown [

	client disconnect.
	super tearDown
]

{ #category : 'tests' }
ACP2ClientTest >> testConnectStartsProcess [

	client connect.
	self assert: client processLauncher isRunning.
	self assert: client connection notNil.
	self assert: client clientConnection notNil
]

{ #category : 'tests' }
ACP2ClientTest >> testDisconnectStopsProcess [

	client connect.
	client disconnect.
	self deny: client processLauncher isRunning
]

{ #category : 'tests' }
ACP2ClientTest >> testInitializeWithCapabilitiesRemoved [

	self deny: (client respondsTo: #initializeWithCapabilities:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToBuilderMethods [

	self assert: (client respondsTo: #initializeBy:).
	self assert: (client respondsTo: #listSessionsBy:).
	self assert: (client respondsTo: #newSessionBy:).
	self assert: (client respondsTo: #resumeSessionBy:).
	self assert: (client respondsTo: #closeSessionBy:).
	self assert: (client respondsTo: #promptBy:).
	self assert: (client respondsTo: #cancelBy:).
	self assert: (client respondsTo: #logout:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToListSessionsApi [

	self assert: (client respondsTo: #listSessions:).
	self assert: (client respondsTo: #listSessionsBy:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToCloseSessionApi [

	self assert: (client respondsTo: #closeSession:).
	self assert: (client respondsTo: #closeSessionBy:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToResumeSessionApi [

	self assert: (client respondsTo: #resumeSession:).
	self assert: (client respondsTo: #resumeSessionBy:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToInitializeBy [

	self assert: (client respondsTo: #initializeBy:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToCloseDeleteLogoutApi [

	self assert: (client respondsTo: #closeSession:).
	self assert: (client respondsTo: #closeSessionBy:).
	self assert: (client respondsTo: #deleteSession:).
	self assert: (client respondsTo: #deleteSessionBy:).
	self assert: (client respondsTo: #logout:)
]

{ #category : 'tests' }
ACP2ClientTest >> testRespondsToLoginConfigOptionAndItemCancelApi [

	#( #login: #loginBy: #setConfigOption: #setConfigOptionBy: #cancelToolCall:
	   #cancelToolCallBy: #cancelTerminal: #cancelTerminalBy: #canCancelToolCall:inSession:
	   #canCancelTerminal:inSession: #canCancelSubagent:inSession:
	   #subagentCapabilitiesAt:inSession: ) do: [ :selector |
		self assert: (client respondsTo: selector) description: selector ]
]

{ #category : 'tests' }
ACP2ClientTest >> testCancelQueriesAnswerFalseBeforeConnect [

	self deny: (client canCancelToolCall: 'call_001' inSession: 'sess-001').
	self deny: (client canCancelTerminal: 'dev' inSession: 'sess-001').
	self deny: (client canCancelSubagent: 'child-1' inSession: 'sess-001').
	self assert: (client subagentCapabilitiesAt: 'child-1' inSession: 'sess-001') isNil
]

{ #category : 'tests' }
ACP2ClientTest >> testAuthStatusThroughFacadeIsGated [

	| pair loopback |
	self assert: (client respondsTo: #authStatus).
	self assert: (client respondsTo: #authStatus:).
	pair := ACP2TestTransport loopbackPair.
	loopback := ACP2Connection on: pair first.
	[
	client clientConnection: (ACP2ClientConnection on: loopback handler: ACP2MockHandler new).
	self assertAuthStatusRejectedThroughFacade.
	"Nothing was sent: a notification sent now is the first message the agent reads."
	client cancelBy: [ :p | p sessionId: 'sess-001' ].
	self assertNextMessageFrom: pair second hasMethod: 'session/cancel' ] ensure: [ loopback close ]
]

{ #category : 'helpers' }
ACP2ClientTest >> assertAuthStatusRejectedThroughFacade [
	"Both facade variants signal invalidParams before sending, since the agent advertised no auth.status."

	self
		should: [ client authStatus ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Auth status not advertised by the agent' ].
	self
		should: [ client authStatus: { ('_meta' -> Dictionary new) } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e | self assert: e isInvalidParams ]
]

{ #category : 'helpers' }
ACP2ClientTest >> assertNextMessageFrom: anAgentTransport hasMethod: aMethodName [
	"Read one message on a separate process, failing (and stopping the reader) after 2 seconds."

	| received message reader |
	received := Semaphore new.
	reader := [
	          message := anAgentTransport readMessage.
	          received signal ] fork.
	(received waitTimeoutSeconds: 2) ifTrue: [
		reader terminate.
		self fail: 'No message from the client within 2 seconds' ].
	self assert: (message at: 'method') equals: aMethodName
]

{ #category : 'tests' }
ACP2ClientTest >> testCancelThroughFacadeIsGated [

	| pair loopback |
	pair := ACP2TestTransport loopbackPair.
	loopback := ACP2Connection on: pair first.
	[
	client clientConnection: (ACP2ClientConnection on: loopback handler: ACP2MockHandler new).
	self
		should: [
			client cancelToolCallBy: [ :p |
				p sessionId: 'sess-001'.
				p toolCallId: 'call_001' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e | self assert: e isInvalidParams ].
	self
		should: [
			client cancelTerminal: {
					('sessionId' -> 'sess-001').
					('terminalId' -> 'dev') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e | self assert: e isInvalidParams ] ] ensure: [ loopback close ]
]
