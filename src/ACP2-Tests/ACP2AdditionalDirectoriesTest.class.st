"
I test additional workspace roots (ACP v2 `additionalDirectories` on session/new and session/resume).

Responsibility:
- I verify ACP2SessionParams and ACP2SessionResumeParams encode additionalDirectories and omit it when unset
- I verify ACP2ClientConnection rejects a malformed value, or directories the agent did not advertise support for, before sending, and leaves the paths themselves to the agent

Collaborators:
- ACP2ClientConnection, ACP2Connection, ACP2TestTransport, ACP2MockHandler
"
Class {
	#name : 'ACP2AdditionalDirectoriesTest',
	#superclass : 'TestCase',
	#instVars : [
		'clientConnection',
		'agentTransport',
		'connection'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'helpers' }
ACP2AdditionalDirectoriesTest >> agentAdvertisesSession: aDictionary [

	clientConnection agentInfo: (ACP2InitializeResponse fromDictionary: {
				 ('protocolVersion' -> 2).
				 ('capabilities' -> { ('session' -> aDictionary) } asDictionary) }
				 asDictionary)
]

{ #category : 'helpers' }
ACP2AdditionalDirectoriesTest >> agentAdvertisesAdditionalDirectories [

	self agentAdvertisesSession:
		{ ('additionalDirectories' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2AdditionalDirectoriesTest >> assertRejected: aBlock message: aString [
	"The block must signal ACP2RequestError invalidParams: and send nothing. It runs in its own
	process, so that a request sent by mistake fails the test instead of waiting for a response."

	| error done process timedOut |
	done := Semaphore new.
	process := [
	           aBlock on: ACP2RequestError do: [ :e | error := e ].
	           done signal ] forkAt: Processor userBackgroundPriority.
	timedOut := done waitTimeoutSeconds: 2.
	process terminate.
	self deny: timedOut description: 'The request was sent instead of rejected'.
	self assert: error notNil description: 'Expected ACP2RequestError'.
	self assert: error isInvalidParams.
	self assert: error messageText equals: aString.
	"Closing puts nil after any sent message, so reading nil first means nothing was sent."
	connection close.
	self assert: agentTransport readMessage isNil
]

{ #category : 'helpers' }
ACP2AdditionalDirectoriesTest >> rawParamsWith: anObject [
	"Raw params, as a caller may pass them without the typed classes."

	^ {
		  ('sessionId' -> 'sess-001').
		  ('cwd' -> '/tmp').
		  ('additionalDirectories' -> anObject) } asDictionary
]

{ #category : 'helpers' }
ACP2AdditionalDirectoriesTest >> requestSentBy: aBlock [
	"Run aBlock in the background, answer its request, and return the request the agent received."

	| request done sender |
	done := Semaphore new.
	connection readProcess ifNil: [ connection startReadLoop ].
	sender := [
	          aBlock value.
	          done signal ] forkAt: Processor userBackgroundPriority.
	request := [ agentTransport readMessageOrFail ] ifCurtailed: [ sender terminate ].
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	^ request
]

{ #category : 'running' }
ACP2AdditionalDirectoriesTest >> setUp [

	| pair |
	super setUp.
	pair := ACP2TestTransport loopbackPair.
	connection := ACP2Connection on: pair first.
	clientConnection := ACP2ClientConnection
		                    on: connection
		                    handler: ACP2MockHandler new.
	agentTransport := pair second
]

{ #category : 'running' }
ACP2AdditionalDirectoriesTest >> tearDown [

	connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests - session params' }
ACP2AdditionalDirectoriesTest >> testResumeParamsSerializeAdditionalDirectories [

	| params |
	params := ACP2SessionResumeParams buildBy: [ :p |
		          p additionalDirectories: #( '/work/lib' '/work/docs' ) ].
	self assert: params additionalDirectories equals: #( '/work/lib' '/work/docs' ).
	self
		assert: (params asDictionary at: 'additionalDirectories')
		equals: #( '/work/lib' '/work/docs' )
]

{ #category : 'tests - session params' }
ACP2AdditionalDirectoriesTest >> testResumeParamsOmitUnsetAdditionalDirectories [

	| params |
	params := ACP2SessionResumeParams new.
	self assert: params additionalDirectories isEmpty.
	self deny: (params asDictionary includesKey: 'additionalDirectories')
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testNewSessionSendsAdvertisedDirectories [

	| request |
	self agentAdvertisesAdditionalDirectories.
	request := self requestSentBy: [
		           clientConnection newSessionBy: [ :p |
			           p cwd: '/tmp'.
			           p additionalDirectories: #( '/work/lib' ) ] ].
	self assert: (request at: 'method') equals: 'session/new'.
	self
		assert: ((request at: 'params') at: 'additionalDirectories') asArray
		equals: #( '/work/lib' )
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testResumeSessionSendsAdvertisedDirectories [

	| request |
	self agentAdvertisesAdditionalDirectories.
	request := self requestSentBy: [
		           clientConnection resumeSessionBy: [ :p |
			           p sessionId: 'sess-001'.
			           p cwd: '/tmp'.
			           p additionalDirectories: #( '/work/lib' ) ] ].
	self assert: (request at: 'method') equals: 'session/resume'.
	self
		assert: ((request at: 'params') at: 'additionalDirectories') asArray
		equals: #( '/work/lib' )
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testNewSessionRejectsUnadvertisedDirectories [

	self agentAdvertisesSession: Dictionary new.
	self
		assertRejected: [
			clientConnection newSessionBy: [ :p |
				p cwd: '/tmp'.
				p additionalDirectories: #( '/work/lib' ) ] ]
		message: 'Additional directories not advertised by the agent'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testResumeSessionRejectsUnadvertisedDirectories [

	self agentAdvertisesSession: Dictionary new.
	self
		assertRejected: [
			clientConnection resumeSession: (self rawParamsWith: #( '/work/lib' )) ]
		message: 'Additional directories not advertised by the agent'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testNewSessionRejectsDirectoriesBeforeInitialize [

	self
		assertRejected: [
			clientConnection newSession: (self rawParamsWith: #( '/work/lib' )) ]
		message: 'Additional directories not advertised by the agent'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testNewSessionRejectsNonArrayDirectories [

	self agentAdvertisesAdditionalDirectories.
	self
		assertRejected: [ clientConnection newSession: (self rawParamsWith: '/work/lib') ]
		message: 'Additional directories must be an array'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testNewSessionRejectsOrderedCollectionDirectories [

	self agentAdvertisesAdditionalDirectories.
	self
		assertRejected: [
			clientConnection newSession:
				(self rawParamsWith: (OrderedCollection with: '/work/lib')) ]
		message: 'Additional directories must be an array'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testResumeSessionRejectsNonArrayDirectories [

	self agentAdvertisesAdditionalDirectories.
	self
		assertRejected: [
			clientConnection resumeSession: (self rawParamsWith: Dictionary new) ]
		message: 'Additional directories must be an array'
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testSendsEmptyOrNullDirectoriesWithoutCapability [

	{ #(  ). nil } do: [ :each |
		{
			[ clientConnection newSession: (self rawParamsWith: each) ].
			[ clientConnection resumeSession: (self rawParamsWith: each) ] } do: [ :send |
			self
				assert: (((self requestSentBy: send) at: 'params') at: 'additionalDirectories')
				equals: each ] ]
]

{ #category : 'tests - connection' }
ACP2AdditionalDirectoriesTest >> testSendsRelativeDirectories [
	"The agent, not the client, decides whether a path is acceptable."

	| request |
	self agentAdvertisesAdditionalDirectories.
	request := self requestSentBy: [
		           clientConnection newSession: (self rawParamsWith: #( 'lib' )) ].
	self
		assert: ((request at: 'params') at: 'additionalDirectories') asArray
		equals: #( 'lib' )
]
