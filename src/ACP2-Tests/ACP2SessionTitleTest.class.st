"
I test client-set session titles (ACP v2 session/set_title).

Responsibility:
- I verify ACP2SessionCapabilities and ACP2AgentCapabilities read `session.title`
- I verify ACP2ClientConnection sends session/set_title only when the agent advertises it and the required fields are strings, answering the agent's stored title as ACP2SetSessionTitleResponse
- I verify the request is sent for sessions never opened on the connection, and that agent errors become ACP2RequestError

Collaborators:
- ACP2ClientConnection, ACP2Connection, ACP2TestTransport, ACP2MockHandler
- ACP2SessionCapabilities, ACP2AgentCapabilities, ACP2SetSessionTitleParams, ACP2SetSessionTitleResponse
"
Class {
	#name : 'ACP2SessionTitleTest',
	#superclass : 'TestCase',
	#instVars : [
		'clientConnection',
		'agentTransport',
		'handler',
		'connection',
		'forkedError',
		'backgroundProcesses'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'helpers' }
ACP2SessionTitleTest >> agentAdvertisesSession: aSessionDictionaryOrNil [

	clientConnection agentInfo: (ACP2InitializeResponse fromDictionary: {
				 ('protocolVersion' -> 2).
				 ('capabilities' -> (aSessionDictionaryOrNil
					   ifNil: [ Dictionary new ]
					   ifNotNil: [ { ('session' -> aSessionDictionaryOrNil) } asDictionary ])) }
				 asDictionary)
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> agentAdvertisesTitle [

	self agentAdvertisesSession: { ('title' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> agentAnswer: aRequest with: aResultOrErrorAssociation [
	"Write the agent's reply to aRequest; aResultOrErrorAssociation is 'result' -> ... or 'error' -> ..."

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (aRequest at: 'id')).
			aResultOrErrorAssociation } asDictionary
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> agentReadMessage [
	"Read the next message written by the client, failing instead of hanging if none arrives."

	| message received |
	received := self runInBackground: [ message := agentTransport readMessage ].
	(received waitTimeoutSeconds: 2) ifTrue: [
		self fail: 'No message from the client within 2 seconds' ].
	self assertNoForkedError.
	^ message
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> assertInvalidParamsWithoutSending: aBlock [
	"aBlock must signal ACP2RequestError invalidParams, and must not have written anything:
	a notification sent afterwards has to be the next message the agent reads. Answer the error."

	| error done |
	error := nil.
	done := self runInBackground: [
		        [ aBlock value ]
			        on: ACP2RequestError
			        do: [ :e | error := e ] ].
	(done waitTimeoutSeconds: 2) ifTrue: [
		self fail: 'The request was sent instead of being rejected' ].
	self assertNoForkedError.
	self assert: error notNil description: 'Expected ACP2RequestError'.
	self assert: error isInvalidParams.
	clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ].
	self assert: (self agentReadMessage at: 'method') equals: 'session/cancel'.
	^ error
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> assertNoForkedError [

	forkedError ifNotNil: [ :e |
		forkedError := nil.
		self fail: 'Background process raised ' , e class name , ': ' , e messageText asString ]
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> errorFromAgent: anErrorDictionary [
	"Send session/set_title, answer it with anErrorDictionary and return the signalled error."

	| request done error |
	self agentAdvertisesTitle.
	done := self runInBackground: [
		        [
		        clientConnection setSessionTitleBy: [ :p |
			        p sessionId: 'sess-001'.
			        p title: 'Title' ] ]
			        on: ACP2RequestError
			        do: [ :e | error := e ] ].
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'session/set_title'.
	self agentAnswer: request with: 'error' -> anErrorDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	self assertNoForkedError.
	self assert: error notNil description: 'Expected ACP2RequestError'.
	^ error
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> runInBackground: aBlock [
	"Run aBlock in a background process and answer a Semaphore signalled when it ends.
	Any Error is caught and kept in forkedError, so it never escapes the forked process;
	the test process reports it through #assertNoForkedError."

	| done |
	done := Semaphore new.
	backgroundProcesses add: ([
		 [ aBlock value ]
			 on: Error
			 do: [ :e | forkedError := e ].
		 done signal ] forkAt: Processor userBackgroundPriority).
	^ done
]

{ #category : 'helpers' }
ACP2SessionTitleTest >> sendSetSessionTitle: aParamsOrDictionary answering: aTitle [
	"Send session/set_title in a background process, answer it with aTitle,
	and return the request the agent received and the response the client got."

	| request done response |
	done := self runInBackground: [
		        response := clientConnection setSessionTitle: aParamsOrDictionary ].
	request := self agentReadMessage.
	self agentAnswer: request with: 'result' -> { ('title' -> aTitle) } asDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	self assertNoForkedError.
	^ request -> response
]

{ #category : 'running' }
ACP2SessionTitleTest >> setUp [

	| pair |
	super setUp.
	backgroundProcesses := OrderedCollection new.
	pair := ACP2TestTransport loopbackPair.
	connection := ACP2Connection on: pair first.
	handler := ACP2MockHandler new.
	clientConnection := ACP2ClientConnection on: connection handler: handler.
	agentTransport := pair second.
	connection startReadLoop
]

{ #category : 'running' }
ACP2SessionTitleTest >> tearDown [

	backgroundProcesses do: [ :each | each terminate ].
	connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests - capabilities' }
ACP2SessionTitleTest >> testAgentCapabilitiesReadTitle [

	| caps |
	caps := ACP2AgentCapabilities fromDictionary: { ('session'
		         -> { ('title' -> Dictionary new) } asDictionary) } asDictionary.
	self assert: caps isTitleSupported.
	self assert: caps session title equals: Dictionary new
]

{ #category : 'tests - capabilities' }
ACP2SessionTitleTest >> testAgentCapabilitiesWithoutTitle [

	self deny: (ACP2AgentCapabilities fromDictionary:
			 { ('session' -> Dictionary new) } asDictionary) isTitleSupported.
	self deny: (ACP2AgentCapabilities fromDictionary: { ('session'
			   -> { ('title' -> nil) } asDictionary) } asDictionary) isTitleSupported.
	self deny: (ACP2AgentCapabilities fromDictionary: Dictionary new) isTitleSupported.
	self deny: ACP2AgentCapabilities new isTitleSupported
]

{ #category : 'tests - capabilities' }
ACP2SessionTitleTest >> testEnableTitleSerializes [

	| session caps |
	session := ACP2SessionCapabilities new.
	session enableTitle.
	self assert: session isTitleSupported.
	self assert: session asDictionary equals: { ('title' -> Dictionary new) } asDictionary.
	caps := ACP2AgentCapabilities buildBy: [ :c | c session: session ].
	self
		assert: caps asDictionary
		equals: { ('session' -> { ('title' -> Dictionary new) } asDictionary) } asDictionary
]

{ #category : 'tests - capabilities' }
ACP2SessionTitleTest >> testSessionCapabilitiesTitle [

	| present absent null |
	present := ACP2SessionCapabilities fromDictionary:
		           { ('title' -> Dictionary new) } asDictionary.
	absent := ACP2SessionCapabilities fromDictionary: Dictionary new.
	null := ACP2SessionCapabilities fromDictionary: { ('title' -> nil) } asDictionary.
	self assert: present isTitleSupported.
	self assert: present title equals: Dictionary new.
	self deny: absent isTitleSupported.
	self assert: absent title isNil.
	self deny: null isTitleSupported.
	self assert: null title isNil
]

{ #category : 'tests - errors' }
ACP2SessionTitleTest >> testAgentInvalidParamsIsSignalled [

	| error |
	error := self errorFromAgent: {
			         ('code' -> -32602).
			         ('message' -> 'Title must not be empty') } asDictionary.
	self assert: error isInvalidParams.
	self deny: error isSessionNotFound
]

{ #category : 'tests - errors' }
ACP2SessionTitleTest >> testAgentSessionNotFoundIsSignalled [

	| error |
	error := self errorFromAgent: {
			         ('code' -> -32002).
			         ('message' -> 'Session not found').
			         ('data' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	self assert: error isSessionNotFound.
	self deny: error isInvalidParams
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testCapabilityIsCheckedBeforeSessionId [

	| error |
	error := self assertInvalidParamsWithoutSending: [
		         clientConnection setSessionTitle: Dictionary new ].
	self assert: error messageText equals: 'Session title not advertised by the agent'
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testSessionIdIsCheckedBeforeTitle [

	| error |
	self agentAdvertisesTitle.
	error := self assertInvalidParamsWithoutSending: [
		         clientConnection setSessionTitle: Dictionary new ].
	self assert: error messageText equals: 'Session title sessionId must be a string'
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testMissingSessionIdIsRejectedWithoutSending [

	self agentAdvertisesTitle.
	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitleBy: [ :p | p title: 'Title' ] ]
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testMissingTitleIsRejectedWithoutSending [

	self agentAdvertisesTitle.
	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitleBy: [ :p | p sessionId: 'sess-001' ] ].
	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitle: {
				('sessionId' -> 'sess-001').
				('title' -> nil) } asDictionary ]
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testNonStringSessionIdIsRejectedWithoutSending [

	self agentAdvertisesTitle.
	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitle: {
				('sessionId' -> 42).
				('title' -> 'Title') } asDictionary ]
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testNonStringTitleIsRejectedWithoutSending [

	self agentAdvertisesTitle.
	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitle: {
				('sessionId' -> 'sess-001').
				('title' -> 42) } asDictionary ]
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testNotInitializedIsRejectedWithoutSending [

	self assertInvalidParamsWithoutSending: [
		clientConnection setSessionTitleBy: [ :p |
			p sessionId: 'sess-001'.
			p title: 'Title' ] ]
]

{ #category : 'tests - gate' }
ACP2SessionTitleTest >> testUnadvertisedTitleIsRejectedWithoutSending [

	{
		nil.
		Dictionary new.
		{ ('title' -> nil) } asDictionary } do: [ :session |
		self agentAdvertisesSession: session.
		self assertInvalidParamsWithoutSending: [
			clientConnection setSessionTitleBy: [ :p |
				p sessionId: 'sess-001'.
				p title: 'Title' ] ] ]
]

{ #category : 'tests - request' }
ACP2SessionTitleTest >> testEmptyTitleIsSentAsIs [

	| exchange |
	self agentAdvertisesTitle.
	exchange := self
		            sendSetSessionTitle: (ACP2SetSessionTitleParams buildBy: [ :p |
				             p sessionId: 'sess-001'.
				             p title: '' ])
		            answering: 'Untitled'.
	self assert: ((exchange key at: 'params') at: 'title') equals: ''.
	exchange := self
		            sendSetSessionTitle: (ACP2SetSessionTitleParams buildBy: [ :p |
				             p sessionId: 'sess-001'.
				             p title: '   ' ])
		            answering: 'Untitled'.
	self assert: ((exchange key at: 'params') at: 'title') equals: '   '
]

{ #category : 'tests - request' }
ACP2SessionTitleTest >> testSetSessionTitleByReturnsNormalizedTitle [

	| exchange |
	self agentAdvertisesTitle.
	exchange := self
		            sendSetSessionTitle: (ACP2SetSessionTitleParams buildBy: [ :p |
				             p sessionId: 'sess-001'.
				             p title: '  My Title  ' ])
		            answering: 'My Title'.
	self assert: (exchange key at: 'method') equals: 'session/set_title'.
	self assert: (exchange key at: 'params') equals: {
			('sessionId' -> 'sess-001').
			('title' -> '  My Title  ') } asDictionary.
	self assert: exchange value class equals: ACP2SetSessionTitleResponse.
	self assert: exchange value title equals: 'My Title'
]

{ #category : 'tests - request' }
ACP2SessionTitleTest >> testSetSessionTitleForUnopenedSessionIsSent [

	| exchange |
	self agentAdvertisesTitle.
	self deny: (clientConnection hasSessionState: 'listed-only').
	exchange := self
		            sendSetSessionTitle: (ACP2SetSessionTitleParams buildBy: [ :p |
				             p sessionId: 'listed-only'.
				             p title: 'Renamed' ])
		            answering: 'Renamed'.
	self assert: ((exchange key at: 'params') at: 'sessionId') equals: 'listed-only'.
	self assert: exchange value title equals: 'Renamed'.
	self deny: (clientConnection hasSessionState: 'listed-only')
]

{ #category : 'tests - request' }
ACP2SessionTitleTest >> testSetSessionTitleWithRawDictionarySendsMeta [

	| exchange meta |
	self agentAdvertisesTitle.
	meta := { ('origin' -> 'pharo') } asDictionary.
	exchange := self
		            sendSetSessionTitle: {
				            ('sessionId' -> 'sess-001').
				            ('title' -> 'Title').
				            ('_meta' -> meta) } asDictionary
		            answering: 'Title'.
	self assert: (exchange key at: 'method') equals: 'session/set_title'.
	self assert: ((exchange key at: 'params') at: '_meta') equals: meta.
	self assert: exchange value class equals: ACP2SetSessionTitleResponse
]
