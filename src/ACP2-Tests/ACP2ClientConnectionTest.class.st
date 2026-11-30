Class {
	#name : 'ACP2ClientConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'clientConnection',
		'agentTransport',
		'handler',
		'connection'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'running' }
ACP2ClientConnectionTest >> setUp [

	| pair |
	super setUp.
	pair := ACP2TestTransport loopbackPair.
	connection := ACP2Connection on: pair first.
	handler := ACP2MockHandler new.
	clientConnection := ACP2ClientConnection on: connection handler: handler.
	agentTransport := pair second
]

{ #category : 'running' }
ACP2ClientConnectionTest >> tearDown [

	connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testInitializeBySendsCorrectRequest [

	| request |
	[
	clientConnection initializeBy: [ :p |
		p capabilities auth enableTerminal ] ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'initialize'.
	self
		assert: ((((request at: 'params') at: 'capabilities') at: 'auth') at: 'terminal')
		equals: Dictionary new
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testInitializeSendsCorrectRequest [

	| request sem response |
	sem := Semaphore new.
	connection startReadLoop.
	[
	response := clientConnection initialize: (ACP2InitializeParams buildBy: [ :p |
			 p capabilities auth enableTerminal ]).
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'initialize'.
	self
		assert: ((request at: 'params') at: 'protocolVersion')
		equals: 2.
	self
		assert: ((((request at: 'params') at: 'capabilities') at: 'auth') at: 'terminal')
		equals: Dictionary new.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> {
				 ('protocolVersion' -> 2).
				 ('info' -> { ('name' -> 'dual-version-example') } asDictionary) }
				 asDictionary) } asDictionary.
	sem wait.
	self assert: response protocolVersion equals: 2
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testInitializeWithRawDictionary [

	| request |
	[
	clientConnection initialize:
		{ ('protocolVersion' -> 2). ('capabilities' -> { ('auth' -> { ('terminal' -> Dictionary new) } asDictionary) } asDictionary) } asDictionary ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'initialize'.
	self assert: ((request at: 'params') at: 'protocolVersion') equals: 2
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testRequestPermissionIsDelegatedToHandler [

	| response sem |
	sem := Semaphore new.
	connection startReadLoop.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> 1).
			('method' -> 'session/request_permission').
			('params' -> { ('tool' -> 'ls') } asDictionary) } asDictionary.

	[ response := agentTransport readMessage. sem signal ] fork.
	sem wait.

	self assert: handler permissionRequest notNil.
	self assert: handler permissionRequest class equals: ACP2RequestPermission.
	self assert: ((response at: 'result') at: 'outcome') notNil
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testSessionUpdateIsDelegatedToHandler [

	| sem |
	sem := Semaphore new.
	connection startReadLoop.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				('sessionId' -> 'sess-001').
				('update' -> { ('sessionUpdate' -> 'agent_message_chunk') } asDictionary) }
				asDictionary) } asDictionary.

	"Wait a bit for the read loop to process"
	[
	(Delay forMilliseconds: 200) wait.
	sem signal ] fork.
	sem wait.

	self assert: handler lastUpdate notNil.
	self assert: handler lastUpdate class equals: ACP2SessionUpdate.
	self assert: handler lastUpdate sessionUpdate equals: 'agent_message_chunk'
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testResumeSessionBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection resumeSessionBy: [ :p |
		p sessionId: 'sess-001'.
		p cwd: '/tmp' ].
	sem signal ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/resume'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testCloseSessionSendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/close'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testLogoutSendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection logout: ACP2AuthLogoutParams new.
	sem signal ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'auth/logout'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testListSessionsSendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection listSessionsBy: [ :p | p cwd: '/tmp' ].
	sem signal ]
		forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/list'.
	self assert: ((request at: 'params') at: 'cwd') equals: '/tmp'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('sessions' -> #()) } asDictionary) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testBasicExchangeMimicsDualVersionAgent [
	"Mimics the TypeScript SDK's dual-version-agent.ts v2 handler: initialize -> session/new ->
	session/prompt, with session/update notifications (user_message, agent_message, state_update)
	delivered to the handler before prompt: returns."

	| sem sessionId request initResult sessionResult promptResult |
	sem := Semaphore new.
	connection startReadLoop.

	[
	initResult := clientConnection initializeBy: [ :p | ].
	sessionResult := clientConnection newSessionBy: [ :p | p cwd: '/tmp' ].
	promptResult := clientConnection promptBy: [ :p |
		p sessionId: sessionResult sessionId.
		p textPrompt: 'Hello, agent!' ].
	sem signal ] forkAt: Processor userBackgroundPriority.

	"initialize"
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'initialize'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> {
				 ('protocolVersion' -> 2).
				 ('info' -> { ('name' -> 'dual-version-example') } asDictionary).
				 ('capabilities' -> { ('session' -> Dictionary new) } asDictionary) }
				 asDictionary) } asDictionary.

	"session/new"
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/new'.
	sessionId := 'sess-001'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('sessionId' -> sessionId) } asDictionary) } asDictionary.

	"session/prompt"
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/prompt'.
	self assert: ((request at: 'params') at: 'sessionId') equals: sessionId.

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				 ('sessionId' -> sessionId).
				 ('update' -> { ('sessionUpdate' -> 'user_message') } asDictionary) }
				 asDictionary) } asDictionary.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				 ('sessionId' -> sessionId).
				 ('update' -> { ('sessionUpdate' -> 'agent_message') } asDictionary) }
				 asDictionary) } asDictionary.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				 ('sessionId' -> sessionId).
				 ('update' -> {
					  ('sessionUpdate' -> 'state_update').
					  ('state' -> 'idle').
					  ('stopReason' -> 'end_turn') } asDictionary) }
				 asDictionary) } asDictionary.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('messageId' -> 'msg-001') } asDictionary) } asDictionary.

	sem wait.

	self assert: initResult protocolVersion equals: 2.
	self assert: initResult capabilities isSessionSupported.
	self assert: sessionResult sessionId equals: sessionId.
	self assert: promptResult messageId equals: 'msg-001'.

	self assert: handler updates size equals: 3.
	self assert: handler updates first sessionUpdate equals: 'user_message'.
	self assert: handler updates second sessionUpdate equals: 'agent_message'.
	self assert: handler updates third sessionUpdate equals: 'state_update'.
	self assert: handler updates last stopReason equals: 'end_turn'
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testStateUpdateRightAfterNewSessionResponseReachesHandler [
	"v2.0.0-beta.4: an Agent whose new session is not idle MUST send the session's state_update
	after the session/new response. The client must not drop it as an update for an unknown session.
	The prompt response that follows is dispatched after the state_update, so the update has
	reached the handler once prompt: returns."

	| sem request sessionResult promptResult |
	sem := Semaphore new.
	connection startReadLoop.
	[
	sessionResult := clientConnection newSessionBy: [ :p | p cwd: '/tmp' ].
	promptResult := clientConnection promptBy: [ :p |
		p sessionId: sessionResult sessionId.
		p textPrompt: 'Hello' ].
	sem signal ] forkAt: Processor userBackgroundPriority.

	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/new'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				 ('sessionId' -> 'sess-001').
				 ('update' -> {
					  ('sessionUpdate' -> 'state_update').
					  ('state' -> 'running') } asDictionary) } asDictionary) } asDictionary.

	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/prompt'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('messageId' -> 'msg-001') } asDictionary) } asDictionary.

	self assert: (sem waitTimeoutSeconds: 2) not.
	self assert: promptResult messageId equals: 'msg-001'.
	self assert: handler updates size equals: 1.
	self assert: handler updates first isStateUpdate.
	self assert: handler updates first stateUpdate isRunning
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testPendingPromptReturnsAfterCloseSession [
	"v2.0.0-beta.4: after session/close the Agent still answers session/prompt requests that were
	pending. The caller blocked in prompt: must return with that response."

	| promptDone closeDone promptRequest closeRequest promptResult |
	promptDone := Semaphore new.
	closeDone := Semaphore new.
	connection startReadLoop.
	[
	promptResult := clientConnection promptBy: [ :p |
		p sessionId: 'sess-001'.
		p textPrompt: 'Hello' ].
	promptDone signal ] forkAt: Processor userBackgroundPriority.
	promptRequest := agentTransport readMessage.
	self assert: (promptRequest at: 'method') equals: 'session/prompt'.

	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	closeDone signal ] forkAt: Processor userBackgroundPriority.
	closeRequest := agentTransport readMessage.
	self assert: (closeRequest at: 'method') equals: 'session/close'.

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (closeRequest at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	self assert: (closeDone waitTimeoutSeconds: 2) not.

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (promptRequest at: 'id')).
			('result' -> { ('messageId' -> 'msg-001') } asDictionary) } asDictionary.
	self assert: (promptDone waitTimeoutSeconds: 2) not.
	self assert: promptResult messageId equals: 'msg-001'
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testCancelSendsNotificationWithoutWaitingForResponse [

	| notification |
	clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ].
	notification := agentTransport readMessage.
	self assert: (notification at: 'method') equals: 'session/cancel'.
	self deny: (notification includesKey: 'id')
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testCloseSessionBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/close'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testDeleteSessionBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection deleteSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/delete'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> Dictionary new) } asDictionary.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testUnimplementedTerminalRequestReturnsMethodNotFound [

	| response sem |
	sem := Semaphore new.
	connection startReadLoop.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> 1).
			('method' -> 'terminal/create').
			('params' -> { ('command' -> 'ls') } asDictionary) } asDictionary.
	[
	response := agentTransport readMessage.
	sem signal ] fork.
	self deny: (sem waitTimeoutSeconds: 2).
	self assert: ((response at: 'error') at: 'code') equals: -32601
]

{ #category : 'helpers - elicitation' }
ACP2ClientConnectionTest >> advertiseElicitationForm [

	clientConnection clientCapabilities elicitation enableForm
]

{ #category : 'helpers - elicitation' }
ACP2ClientConnectionTest >> agentReadMessage [
	"Read the next message written by the client, failing instead of hanging if none arrives."

	| message received reader |
	received := Semaphore new.
	reader := [
	          message := agentTransport readMessage.
	          received signal ] fork.
	(received waitTimeoutSeconds: 2) ifTrue: [
		reader terminate.
		self fail: 'No message from the client within 2 seconds' ].
	^ message
]

{ #category : 'helpers - elicitation' }
ACP2ClientConnectionTest >> agentSendElicitationMode: aMode id: aRequestId [

	agentTransport writeMessage: (self elicitationMessageMode: aMode id: aRequestId)
]

{ #category : 'helpers - elicitation' }
ACP2ClientConnectionTest >> elicitationMessageMode: aMode id: aRequestId [

	^ {
			('jsonrpc' -> '2.0').
			('id' -> aRequestId).
			('method' -> 'elicitation/create').
			('params' -> {
				 ('sessionId' -> 'sess-001').
				 ('mode' -> aMode).
				 ('message' -> 'Project name?').
				 ('requestedSchema' -> {
					  ('type' -> 'object').
					  ('properties'
					   -> { ('name' -> { ('type' -> 'string') } asDictionary) } asDictionary) }
					  asDictionary).
				 ('elicitationId' -> 'elic-001').
				 ('url' -> 'https://example.com/form') } asDictionary) } asDictionary
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testClientCapabilitiesAreEmptyBeforeInitialize [

	self deny: clientConnection clientCapabilities elicitation isFormSupported.
	self deny: clientConnection clientCapabilities elicitation isUrlSupported
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCompleteElicitationIsDelegatedToHandler [

	connection startReadLoop.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'elicitation/complete').
			('params' -> { ('elicitationId' -> 'elic-001') } asDictionary) } asDictionary.
	"Notifications are handled in order in the read loop, so once the next request is answered
	 the notification has been handled."
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> 2).
			('method' -> 'session/request_permission').
			('params' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	self agentReadMessage.
	self assert: handler completedElicitationIds asArray equals: #( 'elic-001' )
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCreateElicitationIsDelegatedToHandler [

	| response |
	self advertiseElicitationForm.
	connection startReadLoop.
	self agentSendElicitationMode: 'form' id: 7.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 7.
	self assert: ((response at: 'result') at: 'action') equals: 'accept'.
	self assert: (((response at: 'result') at: 'content') at: 'name') equals: 'mock'.
	self assert: handler elicitationRequest class equals: ACP2CreateElicitation.
	self assert: handler elicitationRequest message equals: 'Project name?'.
	self assert: handler elicitationRequest requestedSchema class equals: ACP2ElicitationSchema
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCreateElicitationWithDefaultHandlerIsRejected [

	| response |
	clientConnection handler: ACP2TranscriptHandler new.
	self advertiseElicitationForm.
	connection startReadLoop.
	self agentSendElicitationMode: 'form' id: 8.
	response := self agentReadMessage.
	self assert: ((response at: 'error') at: 'code') equals: -32602
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCreateElicitationWithUnadvertisedModeIsRejected [

	| response |
	connection startReadLoop.
	self agentSendElicitationMode: 'form' id: 9.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 9.
	self assert: ((response at: 'error') at: 'code') equals: -32602.
	self assert: handler elicitationRequest isNil
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCreateElicitationWithInvalidSchemaIsRejected [
	"A form request whose requestedSchema lacks type 'object' or properties is rejected with -32602."

	| response |
	self advertiseElicitationForm.
	connection startReadLoop.
	#( #( 'type' ) #( 'properties' ) ) withIndexDo: [ :keysToRemove :index |
		| message |
		message := self elicitationMessageMode: 'form' id: 20 + index.
		keysToRemove do: [ :key |
			((message at: 'params') at: 'requestedSchema') removeKey: key ].
		agentTransport writeMessage: message.
		response := self agentReadMessage.
		self assert: (response at: 'id') equals: 20 + index.
		self assert: ((response at: 'error') at: 'code') equals: -32602 ].
	self assert: handler elicitationRequest isNil
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testCreateElicitationWithUrlModeNeedsUrlCapability [

	| response |
	self advertiseElicitationForm.
	connection startReadLoop.
	self agentSendElicitationMode: 'url' id: 10.
	response := self agentReadMessage.
	self assert: ((response at: 'error') at: 'code') equals: -32602.
	self assert: handler elicitationRequest isNil
]

{ #category : 'tests - elicitation' }
ACP2ClientConnectionTest >> testInitializeRemembersClientCapabilities [

	| request |
	connection startReadLoop.
	[
	clientConnection initializeBy: [ :p |
		p capabilities elicitation enableForm ] ] forkAt:
		Processor userBackgroundPriority.
	request := self agentReadMessage.
	self
		assert: (((request at: 'params') at: 'capabilities') at: 'elicitation')
		equals: { ('form' -> Dictionary new) } asDictionary.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> { ('protocolVersion' -> 2) } asDictionary) } asDictionary.
	self assert: clientConnection clientCapabilities elicitation isFormSupported.
	self deny: clientConnection clientCapabilities elicitation isUrlSupported
]

{ #category : 'private' }
ACP2ClientConnectionTest >> autoApproveConfigOptionsResult [

	^ { ('configOptions' -> { {
		     ('id' -> 'autoApprove').
		     ('name' -> 'Auto Approve').
		     ('type' -> 'boolean').
		     ('currentValue' -> true) } asDictionary }) } asDictionary
]

{ #category : 'private' }
ACP2ClientConnectionTest >> respondEmptyResultTo: aRequest [

	self respondTo: aRequest withResult: Dictionary new
]

{ #category : 'private' }
ACP2ClientConnectionTest >> respondTo: aRequest withResult: aDictionary [

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (aRequest at: 'id')).
			('result' -> aDictionary) } asDictionary
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testLoginBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection loginBy: [ :p | p methodId: 'oauth' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'auth/login'.
	self assert: ((request at: 'params') at: 'methodId') equals: 'oauth'.
	self respondEmptyResultTo: request.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testSetConfigOptionByReturnsTypedResponse [

	| request sem response |
	sem := Semaphore new.
	connection startReadLoop.
	[
	response := clientConnection setConfigOptionBy: [ :p |
		            p sessionId: 'sess-001'; configId: 'autoApprove'; booleanValue: true ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'session/set_config_option'.
	self assert: ((request at: 'params') at: 'type') equals: 'boolean'.
	self respondTo: request withResult: self autoApproveConfigOptionsResult.
	sem wait.
	self assert: response class equals: ACP2SetSessionConfigOptionResponse.
	self assert: response configOptions first currentValue equals: true
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testCancelToolCallBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection cancelToolCallBy: [ :p |
		p sessionId: 'sess-001'.
		p toolCallId: 'call_001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'tool_call/cancel'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	self assert: ((request at: 'params') at: 'toolCallId') equals: 'call_001'.
	self assert: (request includesKey: 'id').
	self respondEmptyResultTo: request.
	sem wait
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testCancelTerminalBySendsCorrectRequest [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection cancelTerminalBy: [ :p |
		p sessionId: 'sess-001'.
		p terminalId: 'dev' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'terminal/cancel'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'sess-001'.
	self assert: ((request at: 'params') at: 'terminalId') equals: 'dev'.
	self assert: (request includesKey: 'id').
	self respondEmptyResultTo: request.
	sem wait
]
