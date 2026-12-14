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

	| done promptResult |
	done := Semaphore new.
	connection startReadLoop.
	[
	clientConnection newSessionBy: [ :p | p cwd: '/tmp' ].
	promptResult := self promptInSession: 'sess-001'.
	done signal ] forkAt: Processor userBackgroundPriority.
	self respondTo: self agentReadMessage withResult: { ('sessionId' -> 'sess-001') } asDictionary.
	self agentNotifySession: 'sess-001' update: { ('sessionUpdate' -> 'state_update'). ('state' -> 'running') } asDictionary.
	self respondTo: self agentReadMessage withResult: { ('messageId' -> 'msg-001') } asDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	self assert: promptResult messageId equals: 'msg-001'.
	self assert: (handler updates collect: [ :each | each stateUpdate state ]) asArray equals: #( 'running' )
]

{ #category : 'tests' }
ACP2ClientConnectionTest >> testPendingPromptReturnsAfterCloseSession [
	"v2.0.0-beta.4: after session/close the Agent still answers session/prompt requests that were
	pending. The caller blocked in prompt: must return with that response."

	| promptDone closeDone promptRequest promptResult |
	promptDone := Semaphore new.
	closeDone := Semaphore new.
	connection startReadLoop.
	[ promptResult := self promptInSession: 'sess-001'. promptDone signal ] forkAt: Processor userBackgroundPriority.
	promptRequest := self agentReadMessage.
	[ clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ]. closeDone signal ] forkAt: Processor userBackgroundPriority.
	self respondEmptyResultTo: self agentReadMessage.
	self deny: (closeDone waitTimeoutSeconds: 2).
	self respondTo: promptRequest withResult: { ('messageId' -> 'msg-001') } asDictionary.
	self deny: (promptDone waitTimeoutSeconds: 2).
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
ACP2ClientConnectionTest >> agentNotifySession: aSessionId update: anUpdateDictionary [

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'session/update').
			('params' -> {
				 ('sessionId' -> aSessionId).
				 ('update' -> anUpdateDictionary) } asDictionary) } asDictionary
]

{ #category : 'private' }
ACP2ClientConnectionTest >> promptInSession: aSessionId [

	^ clientConnection promptBy: [ :p |
		  p sessionId: aSessionId.
		  p textPrompt: 'Hello' ]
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
ACP2ClientConnectionTest >> testLoginByWithAuthMethodSendsMethodId [

	| request sem authMethod |
	authMethod := ACP2AuthMethod fromDictionary: {
			              ('type' -> 'agent').
			              ('methodId' -> 'oauth').
			              ('name' -> 'OAuth') } asDictionary.
	sem := Semaphore new.
	connection startReadLoop.
	[
	clientConnection loginBy: [ :p | p method: authMethod ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self assert: (request at: 'method') equals: 'auth/login'.
	self
		assert: (request at: 'params')
		equals: { ('methodId' -> 'oauth') } asDictionary.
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
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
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
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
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

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> advertiseCancelForTerminal: aTerminalId inSession: aSessionId [

	self
		agentNotifySessionAndWait: aSessionId
		update: (self terminalUpdate: aTerminalId capabilities: self cancelCapability)
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> advertiseCancelForToolCall: aToolCallId inSession: aSessionId [

	self
		agentNotifySessionAndWait: aSessionId
		update: (self toolCallUpdate: aToolCallId capabilities: self cancelCapability)
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> agentNotifySessionAndWait: aSessionId update: anUpdateDictionary [

	self agentNotifySession: aSessionId update: anUpdateDictionary.
	(handler updateReceived waitTimeoutSeconds: 2) ifTrue: [
		self fail: 'Session update not delivered within 2 seconds' ]
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> assertNothingSentByGate [
	"A notification sent now is the next message only if the rejected call wrote nothing."

	clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ].
	self assert: (self agentReadMessage at: 'method') equals: 'session/cancel'
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> cancelCapability [

	^ { ('cancel' -> Dictionary new) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> respondTo: aRequest withError: anErrorDictionary [

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (aRequest at: 'id')).
			('error' -> anErrorDictionary) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> sessionNotFoundError [

	^ {
		  ('code' -> -32002).
		  ('message' -> 'Session not found').
		  ('data' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> terminalUpdate: aTerminalId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'terminal_update').
		  ('terminalId' -> aTerminalId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> terminalUpdateWithoutCapabilities: aTerminalId [

	^ {
		  ('sessionUpdate' -> 'terminal_update').
		  ('terminalId' -> aTerminalId).
		  ('exitStatus' -> { ('exitCode' -> 0) } asDictionary) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> toolCallUpdate: aToolCallId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'tool_call_update').
		  ('toolCallId' -> aToolCallId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> toolCallUpdateWithoutCapabilities: aToolCallId [

	^ {
		  ('sessionUpdate' -> 'tool_call_update').
		  ('toolCallId' -> aToolCallId).
		  ('status' -> 'completed') } asDictionary
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testAgentInvalidParamsAfterAcceptedGateIsSignalled [

	| request sem error |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	[
	[
	clientConnection cancelToolCallBy: [ :p |
		p sessionId: 'sess-001'.
		p toolCallId: 'call_001' ] ]
		on: ACP2RequestError
		do: [ :e | error := e ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'tool_call/cancel'.
	self respondTo: request withError: {
			('code' -> -32602).
			('message' -> 'already final') } asDictionary.
	self deny: (sem waitTimeoutSeconds: 2).
	self assert: error notNil.
	self assert: error isInvalidParams
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelTerminalAfterCancelWithdrawnIsRejected [

	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self agentNotifySessionAndWait: 'sess-001' update: (self terminalUpdate: 'dev' capabilities: nil).
	self
		should: [
			clientConnection cancelTerminalBy: [ :p |
				p sessionId: 'sess-001'.
				p terminalId: 'dev' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e | self assert: e isInvalidParams ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelTerminalOfUnknownTerminalIsRejectedWithoutSending [

	self
		should: [
			clientConnection cancelTerminalBy: [ :p |
				p sessionId: 'sess-001'.
				p terminalId: 'dev' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Terminal does not advertise cancel: ''dev'' in session ''sess-001''' ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelTerminalWithRawDictionaryIsRejectedWithoutSending [

	self
		should: [
			clientConnection cancelTerminal: {
					('sessionId' -> 'sess-001').
					('terminalId' -> 'dev') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: (e messageText includesSubstring: 'dev') ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelTerminalWithRawDictionarySendsRequestWhenAdvertised [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	[
	clientConnection cancelTerminal: {
			('sessionId' -> 'sess-001').
			('terminalId' -> 'dev') } asDictionary.
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'terminal/cancel'.
	self assert: ((request at: 'params') at: 'terminalId') equals: 'dev'.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2)
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelToolCallAfterCancelWithdrawnIsRejected [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self toolCallUpdate: 'call_001' capabilities: nil).
	self
		should: [
			clientConnection cancelToolCallBy: [ :p |
				p sessionId: 'sess-001'.
				p toolCallId: 'call_001' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e | self assert: e isInvalidParams ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelToolCallInOtherSessionIsRejected [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self
		should: [
			clientConnection cancelToolCallBy: [ :p |
				p sessionId: 'sess-002'.
				p toolCallId: 'call_001' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: (e messageText includesSubstring: 'sess-002') ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelToolCallOfUnknownToolCallIsRejectedWithoutSending [

	self
		should: [
			clientConnection cancelToolCallBy: [ :p |
				p sessionId: 'sess-001'.
				p toolCallId: 'call_001' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Tool call does not advertise cancel: ''call_001'' in session ''sess-001''' ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelToolCallWithRawDictionaryIsRejectedWithoutSending [

	self
		should: [
			clientConnection cancelToolCall: {
					('sessionId' -> 'sess-001').
					('toolCallId' -> 'call_001') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: (e messageText includesSubstring: 'call_001') ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelToolCallWithRawDictionarySendsRequestWhenAdvertised [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	[
	clientConnection cancelToolCall: {
			('sessionId' -> 'sess-001').
			('toolCallId' -> 'call_001') } asDictionary.
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'tool_call/cancel'.
	self assert: ((request at: 'params') at: 'toolCallId') equals: 'call_001'.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2)
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testChildSessionToolCallIsGatedByChildSessionId [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_009' inSession: 'child-1'.
	self
		should: [
			clientConnection cancelToolCallBy: [ :p |
				p sessionId: 'sess-001'.
				p toolCallId: 'call_009' ] ]
		raise: ACP2RequestError.
	[
	clientConnection cancelToolCallBy: [ :p |
		p sessionId: 'child-1'.
		p toolCallId: 'call_009' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'tool_call/cancel'.
	self assert: ((request at: 'params') at: 'sessionId') equals: 'child-1'.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2)
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCloseSessionDropsSessionState [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self assert: (clientConnection hasSessionState: 'sess-001').
	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'session/close'.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2).
	self deny: (clientConnection hasSessionState: 'sess-001').
	self deny: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCloseSessionKeepsOtherSessionsState [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self advertiseCancelForToolCall: 'call_002' inSession: 'sess-002'.
	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2).
	self deny: (clientConnection hasSessionState: 'sess-001').
	self assert: (clientConnection hasSessionState: 'sess-002').
	self assert: (clientConnection canCancelToolCall: 'call_002' inSession: 'sess-002')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testConcurrentUpdatesAndChecksDoNotCorruptState [

	| ids done checkerFinished checkerError writer |
	ids := (0 to: 49) collect: [ :i | 'call_' , (i printPaddedWith: $0 to: 3) ].
	done := false.
	checkerFinished := Semaphore new.
	connection startReadLoop.
	[
	[
	[ done ] whileFalse: [
		ids do: [ :id | clientConnection canCancelToolCall: id inSession: 'sess-001' ].
		Processor yield ] ]
		on: Error
		do: [ :e | checkerError := e ].
	checkerFinished signal ] forkAt: Processor userBackgroundPriority.
	writer := [
	          0 to: 199 do: [ :i |
		          | round index |
		          round := i // 50.
		          index := i \\ 50.
		          self agentNotifySession: 'sess-001' update: (self
				           toolCallUpdate: (ids at: index + 1)
				           capabilities: ((round + index) even
						            ifTrue: [ self cancelCapability ]
						            ifFalse: [ nil ])).
		          Processor yield ].
	          self
		          agentNotifySession: 'sess-001'
		          update: (self toolCallUpdate: 'call_last' capabilities: self cancelCapability) ]
		          forkAt: Processor userBackgroundPriority.
	[
	201 timesRepeat: [
		(handler updateReceived waitTimeoutSeconds: 5) ifTrue: [
			self fail: 'Session updates not delivered within 5 seconds' ] ] ] ensure: [
		done := true.
		writer terminate ].
	self deny: (checkerFinished waitTimeoutSeconds: 2).
	self assert: checkerError isNil.
	self assert: (clientConnection canCancelToolCall: 'call_last' inSession: 'sess-001').
	"The last round (3) advertises cancel only for odd indexes."
	ids doWithIndex: [ :id :position |
		self
			assert: (clientConnection canCancelToolCall: id inSession: 'sess-001')
			equals: (position - 1) odd ]
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testDeleteSessionDropsSessionState [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	[
	clientConnection deleteSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'session/delete'.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2).
	self deny: (clientConnection hasSessionState: 'sess-001').
	self deny: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testFailedCloseSessionKeepsSessionState [

	| request sem error |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	[
	[ clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ] ]
		on: ACP2RequestError
		do: [ :e | error := e ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self respondTo: request withError: self sessionNotFoundError.
	self deny: (sem waitTimeoutSeconds: 2).
	self assert: error isSessionNotFound.
	self assert: (clientConnection hasSessionState: 'sess-001').
	self assert: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testFailedDeleteSessionKeepsSessionState [

	| request sem error |
	sem := Semaphore new.
	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	[
	[ clientConnection deleteSessionBy: [ :p | p sessionId: 'sess-001' ] ]
		on: ACP2RequestError
		do: [ :e | error := e ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self respondTo: request withError: self sessionNotFoundError.
	self deny: (sem waitTimeoutSeconds: 2).
	self assert: error isSessionNotFound.
	self assert: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionStateIsUpdatedBeforeHandlerIsCalled [

	| seenByHandler |
	handler sessionUpdateBlock: [ :update |
		seenByHandler := clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001' ].
	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self assert: seenByHandler
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionUpdateIsStillDelegatedToHandler [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self assert: handler lastUpdate class equals: ACP2SessionUpdate.
	self assert: handler lastUpdate isToolCallUpdate.
	self assert: handler lastUpdate toolCallUpdate toolCallId equals: 'call_001'.
	self assert: handler lastUpdate toolCallUpdate isCancellable
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionUpdateRecordsCancellableTerminalPerSession [

	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self assert: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-001').
	self deny: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-002').
	self deny: (clientConnection canCancelToolCall: 'dev' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionUpdateRecordsCancellableToolCallPerSession [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self assert: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001').
	self deny: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-002')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionUpdateWithdrawsCancelWithNullCapabilities [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self toolCallUpdate: 'call_001' capabilities: nil).
	self agentNotifySessionAndWait: 'sess-001' update: (self terminalUpdate: 'dev' capabilities: nil).
	self deny: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001').
	self deny: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-001').
	self deny: (clientConnection hasSessionState: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSessionUpdateWithoutCapabilitiesKeepsCancel [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self agentNotifySessionAndWait: 'sess-001' update: (self toolCallUpdateWithoutCapabilities: 'call_001').
	self agentNotifySessionAndWait: 'sess-001' update: (self terminalUpdateWithoutCapabilities: 'dev').
	self assert: (clientConnection canCancelToolCall: 'call_001' inSession: 'sess-001').
	self assert: (clientConnection canCancelTerminal: 'dev' inSession: 'sess-001')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSubagentCapabilitiesAreTrackedOnParentSession [

	connection startReadLoop.
	self agentNotifySessionAndWait: 'sess-001' update: {
			('sessionUpdate' -> 'subagent_update').
			('sessionId' -> 'child-1').
			('capabilities' -> self cancelCapability) } asDictionary.
	self assert: (clientConnection canCancelSubagent: 'child-1' inSession: 'sess-001').
	self deny: (clientConnection canCancelSubagent: 'child-1' inSession: 'child-1').
	self assert: ((clientConnection subagentCapabilitiesAt: 'child-1' inSession: 'sess-001')
			 includesKey: 'cancel').
	self assert: (clientConnection subagentCapabilitiesAt: 'child-2' inSession: 'sess-001') isNil
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testUpdateKindsWithoutCapabilitiesCreateNoSessionState [

	connection startReadLoop.
	self agentNotifySessionAndWait: 'sess-001' update: { ('sessionUpdate' -> 'agent_message_chunk') } asDictionary.
	self agentNotifySessionAndWait: 'sess-001' update: (self toolCallUpdateWithoutCapabilities: 'call_001').
	self deny: (clientConnection hasSessionState: 'sess-001')
]

{ #category : 'helpers - cancel gate' }
ACP2ClientConnectionTest >> subagentUpdate: aChildSessionId capabilities: aCapabilitiesOrNil [

	^ {
		  ('sessionUpdate' -> 'subagent_update').
		  ('sessionId' -> aChildSessionId).
		  ('capabilities' -> aCapabilitiesOrNil) } asDictionary
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelTerminalInOtherSessionIsRejected [

	connection startReadLoop.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self
		should: [
			clientConnection cancelTerminalBy: [ :p |
				p sessionId: 'sess-002'.
				p terminalId: 'dev' ] ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: (e messageText includesSubstring: 'sess-002') ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCancelWithMissingIdsIsRejectedWithoutSending [

	connection startReadLoop.
	self advertiseCancelForToolCall: 'call_001' inSession: 'sess-001'.
	self advertiseCancelForTerminal: 'dev' inSession: 'sess-001'.
	self
		should: [ clientConnection cancelToolCall: { ('sessionId' -> 'sess-001') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Tool call cancel requires toolCallId' ].
	self
		should: [ clientConnection cancelToolCall: { ('toolCallId' -> 'call_001') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Tool call cancel requires sessionId' ].
	self
		should: [ clientConnection cancelTerminal: { ('sessionId' -> 'sess-001') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Terminal cancel requires terminalId' ].
	self
		should: [ clientConnection cancelTerminal: { ('terminalId' -> 'dev') } asDictionary ]
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Terminal cancel requires sessionId' ].
	self assertNothingSentByGate
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testCloseSessionDropsSubagentSessionStates [

	| request sem |
	sem := Semaphore new.
	connection startReadLoop.
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self subagentUpdate: 'child-1' capabilities: nil).
	self
		agentNotifySessionAndWait: 'child-1'
		update: (self subagentUpdate: 'grandchild-1' capabilities: self cancelCapability).
	self advertiseCancelForToolCall: 'call_009' inSession: 'child-1'.
	self advertiseCancelForTerminal: 'dev' inSession: 'grandchild-1'.
	self advertiseCancelForToolCall: 'call_002' inSession: 'sess-002'.
	[
	clientConnection closeSessionBy: [ :p | p sessionId: 'sess-001' ].
	sem signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self respondEmptyResultTo: request.
	self deny: (sem waitTimeoutSeconds: 2).
	#( 'sess-001' 'child-1' 'grandchild-1' ) do: [ :sessionId |
		self deny: (clientConnection hasSessionState: sessionId) ].
	self deny: (clientConnection canCancelToolCall: 'call_009' inSession: 'child-1').
	self assert: (clientConnection canCancelToolCall: 'call_002' inSession: 'sess-002')
]

{ #category : 'tests - cancel gate' }
ACP2ClientConnectionTest >> testSubagentUpdateWithNullCapabilitiesWithdrawsSubagentCancel [

	connection startReadLoop.
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self subagentUpdate: 'child-1' capabilities: self cancelCapability).
	self
		agentNotifySessionAndWait: 'sess-001'
		update: (self subagentUpdate: 'child-1' capabilities: nil).
	self deny: (clientConnection canCancelSubagent: 'child-1' inSession: 'sess-001').
	self assert: (clientConnection subagentCapabilitiesAt: 'child-1' inSession: 'sess-001') isNil
]
