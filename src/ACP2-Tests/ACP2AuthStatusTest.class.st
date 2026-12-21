"
I test ACP v2 authentication status: auth/status (client to agent) and auth/status_update (agent to client).

Responsibility:
- I verify ACP2AgentAuthCapabilities reads capabilities.auth.status ({} supported; omitted, null, a malformed value or a malformed auth object not supported)
- I verify ACP2ClientConnection sends auth/status only when the agent advertises it, answers an ACP2AuthStatus, and otherwise signals invalidParams without sending anything
- I verify ACP2AuthStatus and ACP2AuthAccount decode states and accounts (a non-string state is unknown), and that printString and ACP2TranscriptHandler reveal neither name / email / organization nor the contents of a non-string state, label, description or active
- I verify auth/status_update reaches the handler as an ACP2AuthStatus, and that the default handler ignores it

Collaborators:
- ACP2ClientConnection, ACP2Connection, ACP2TestTransport, ACP2MockHandler, ACP2TranscriptHandler
"
Class {
	#name : 'ACP2AuthStatusTest',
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

{ #category : 'accessing' }
ACP2AuthStatusTest >> agentTransport [

	^ agentTransport
]

{ #category : 'accessing' }
ACP2AuthStatusTest >> clientConnection [

	^ clientConnection
]

{ #category : 'accessing' }
ACP2AuthStatusTest >> connection [

	^ connection
]

{ #category : 'accessing' }
ACP2AuthStatusTest >> handler [

	^ handler
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> agentAnswerNextRequestWithErrorCode: anInteger message: aString [
	"Read the next request the client sends and answer it with a JSON-RPC error."

	self agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (self agentReadMessage at: 'id')).
			('error' -> {
				 ('code' -> anInteger).
				 ('message' -> aString) } asDictionary) } asDictionary
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> nonStringStatus [
	"A status whose state, label, description and active are objects that carry personal data."

	^ ACP2AuthStatus fromDictionary: {
			  ('state' -> { ('email' -> 'state-secret@example.com') } asDictionary).
			  ('accounts' -> { {
					   ('label' -> { ('name' -> 'Label Secret') } asDictionary).
					   ('description' -> { ('organization' -> 'Description Secret') } asDictionary).
					   ('active' -> { ('email' -> 'active-secret@example.com') } asDictionary) }
					   asDictionary }) } asDictionary
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> transcriptOf: anACP2AuthStatus [
	"What ACP2TranscriptHandler writes for an auth/status_update with anACP2AuthStatus."

	| stream |
	stream := WriteStream on: String new.
	(ACP2TranscriptHandler new transcript: stream) authStatusUpdate: anACP2AuthStatus.
	^ stream contents
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> agentAdvertisesAuth: anAuthDictionaryOrNil [
	"Simulate an initialize response whose capabilities.auth is anAuthDictionaryOrNil (nil: no auth at all)."

	| capabilities |
	capabilities := Dictionary new.
	anAuthDictionaryOrNil ifNotNil: [ capabilities at: 'auth' put: anAuthDictionaryOrNil ].
	self clientConnection agentInfo: (ACP2InitializeResponse fromDictionary: {
				 ('protocolVersion' -> 2).
				 ('capabilities' -> capabilities) } asDictionary)
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> agentAdvertisesAuthStatus [

	self agentAdvertisesAuth: { ('status' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> agentNotifyAuthStatus: aParamsDictionary [
	"Send auth/status_update, then a request; once the request is answered the notification has been
	handled, because the read loop handles incoming messages in order."

	self agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'auth/status_update').
			('params' -> aParamsDictionary) } asDictionary.
	self agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> 99).
			('method' -> 'session/request_permission').
			('params' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	self agentReadMessage
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> agentReadMessage [
	"Read the next message written by the client, failing instead of hanging if none arrives."

	| message received reader |
	received := Semaphore new.
	reader := [
	          message := self agentTransport readMessage.
	          received signal ] fork.
	(received waitTimeoutSeconds: 2) ifTrue: [
		reader terminate.
		self fail: 'No message from the client within 2 seconds' ].
	^ message
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> assertNotAdvertised: aBlock [
	"aBlock must signal ACP2RequestError invalidParams: with the auth status message and send nothing."

	self
		should: aBlock
		raise: ACP2RequestError
		withExceptionDo: [ :e |
			self assert: e isInvalidParams.
			self assert: e messageText equals: 'Auth status not advertised by the agent' ].
	self assertNothingSent
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> assertNothingSent [
	"A notification sent now is the next message only if the rejected call wrote nothing."

	self clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ].
	self assert: (self agentReadMessage at: 'method') equals: 'session/cancel'
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> fullAccount [

	^ {
		  ('label' -> 'Claude Max').
		  ('description' -> 'Subscription').
		  ('active' -> true).
		  ('name' -> 'Secret Person').
		  ('email' -> 'secret@example.com').
		  ('organization' -> 'Secret Org').
		  ('_meta' -> { ('trace' -> 'meta-secret') } asDictionary) } asDictionary
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> request: aBlock answering: aResultDictionary [
	"Evaluate aBlock in a background process, answer the request the agent receives with aResultDictionary,
	and return { request. value of aBlock }."

	| request done result |
	done := Semaphore new.
	self connection startReadLoop.
	[
	result := aBlock value.
	done signal ] forkAt: Processor userBackgroundPriority.
	request := self agentReadMessage.
	self agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (request at: 'id')).
			('result' -> aResultDictionary) } asDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	^ {
		  request.
		  result }
]

{ #category : 'helpers' }
ACP2AuthStatusTest >> statusWithState: aState [

	^ ACP2AuthStatus fromDictionary: { ('state' -> aState) } asDictionary
]

{ #category : 'running' }
ACP2AuthStatusTest >> setUp [

	| pair |
	super setUp.
	pair := ACP2TestTransport loopbackPair.
	connection := ACP2Connection on: pair first.
	handler := ACP2MockHandler new.
	clientConnection := ACP2ClientConnection on: connection handler: handler.
	agentTransport := pair second
]

{ #category : 'running' }
ACP2AuthStatusTest >> tearDown [

	self connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountActiveOnlyWhenTrue [

	self assert: (ACP2AuthAccount fromDictionary: { ('active' -> true) } asDictionary) isActive.
	self deny: (ACP2AuthAccount fromDictionary: { ('active' -> false) } asDictionary) isActive.
	self deny: (ACP2AuthAccount fromDictionary: { ('active' -> nil) } asDictionary) isActive.
	self deny: (ACP2AuthAccount fromDictionary: { ('active' -> 'true') } asDictionary) isActive.
	self deny: ACP2AuthAccount new isActive
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountFields [

	| account |
	account := ACP2AuthAccount fromDictionary: self fullAccount.
	self assert: account label equals: 'Claude Max'.
	self assert: account description equals: 'Subscription'.
	self assert: account active equals: true.
	self assert: account isActive.
	self assert: account name equals: 'Secret Person'.
	self assert: account email equals: 'secret@example.com'.
	self assert: account organization equals: 'Secret Org'
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountOptionalFieldsNull [

	| account |
	account := ACP2AuthAccount fromDictionary: {
			           ('label' -> 'API key').
			           ('description' -> nil).
			           ('active' -> nil).
			           ('name' -> nil).
			           ('email' -> nil).
			           ('organization' -> nil) } asDictionary.
	self assert: account label equals: 'API key'.
	self assert: account description isNil.
	self assert: account active isNil.
	self deny: account isActive.
	self assert: account name isNil.
	self assert: account email isNil.
	self assert: account organization isNil
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountOptionalFieldsOmitted [

	| account |
	account := ACP2AuthAccount fromDictionary: { ('label' -> 'API key') } asDictionary.
	self assert: account label equals: 'API key'.
	self assert: account description isNil.
	self assert: account active isNil.
	self deny: account isActive.
	self assert: account name isNil.
	self assert: account email isNil.
	self assert: account organization isNil
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsEmpty [

	| status |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> #(  )) } asDictionary.
	self assert: status accounts isEmpty
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsMultiple [

	| status accounts |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> {
				           self fullAccount.
				           { ('label' -> 'OpenAI API key') } asDictionary }) } asDictionary.
	accounts := status accounts.
	self assert: accounts size equals: 2.
	self assert: (accounts allSatisfy: [ :each | each class = ACP2AuthAccount ]).
	self assert: (accounts collect: [ :each | each label ]) asArray equals: #( 'Claude Max' 'OpenAI API key' ).
	self assert: accounts first isActive.
	self deny: accounts second isActive
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsNotArrayAreEmpty [

	| status |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> self fullAccount) } asDictionary.
	self assert: status accounts isEmpty.
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> 'Claude Max') } asDictionary.
	self assert: status accounts isEmpty
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsNull [

	| status |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> nil) } asDictionary.
	self assert: status accounts isEmpty
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsOmitted [

	self assert: (self statusWithState: 'authenticated') accounts isEmpty
]

{ #category : 'tests - accounts' }
ACP2AuthStatusTest >> testAccountsSkipNonDictionaryEntries [

	| status |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> {
				           'Claude Max'.
				           nil.
				           42.
				           { ('label' -> 'API key') } asDictionary }) } asDictionary.
	self assert: status accounts size equals: 1.
	self assert: status accounts first label equals: 'API key'
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAgentCapabilitiesAuthStatusSupported [

	| caps |
	caps := ACP2AgentCapabilities fromDictionary:
		        { ('auth' -> { ('status' -> Dictionary new) } asDictionary) } asDictionary.
	self assert: caps auth isStatusSupported.
	self assert: caps isAuthStatusSupported
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAgentCapabilitiesWithoutAuthDoNotSupportStatus [

	self deny: (ACP2AgentCapabilities fromDictionary: Dictionary new) isAuthStatusSupported.
	self deny: (ACP2AgentCapabilities fromDictionary: { ('auth' -> nil) } asDictionary)
			isAuthStatusSupported.
	self deny: ACP2AgentCapabilities new isAuthStatusSupported
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAuthCapabilitiesEnableStatus [

	| caps dict |
	caps := ACP2AgentAuthCapabilities new.
	self deny: caps isStatusSupported.
	caps enableStatus.
	self assert: caps isStatusSupported.
	dict := caps asDictionary.
	self assert: (dict at: 'status') equals: Dictionary new.
	self assert: (ACP2AgentAuthCapabilities fromDictionary: dict) isStatusSupported
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAuthCapabilitiesStatusEmptyObjectIsSupported [

	| caps |
	caps := ACP2AgentAuthCapabilities fromDictionary:
		        { ('status' -> Dictionary new) } asDictionary.
	self assert: caps status equals: Dictionary new.
	self assert: caps isStatusSupported
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAuthCapabilitiesStatusMalformedIsNotSupported [

	#( false true 'yes' 1 ) , { #( ) } do: [ :each |
		self
			deny: (ACP2AgentAuthCapabilities fromDictionary: { ('status' -> each) } asDictionary)
					isStatusSupported
			description: each printString ]
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAgentCapabilitiesMalformedAuthDoesNotSupportStatus [

	{ 'status'. #( 'status' ). true } do: [ :each |
		self
			deny: (ACP2AgentCapabilities fromDictionary: { ('auth' -> each) } asDictionary)
					isAuthStatusSupported
			description: each printString ]
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusWithMalformedCapabilityIsRejectedWithoutSending [

	self agentAdvertisesAuth: { ('status' -> false) } asDictionary.
	self assertNotAdvertised: [ self clientConnection authStatus ].
	self agentAdvertisesAuth: 'status'.
	self assertNotAdvertised: [ self clientConnection authStatus ]
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAuthCapabilitiesStatusNullIsNotSupported [

	| caps |
	caps := ACP2AgentAuthCapabilities fromDictionary: { ('status' -> nil) } asDictionary.
	self assert: caps status isNil.
	self deny: caps isStatusSupported
]

{ #category : 'tests - capabilities' }
ACP2AuthStatusTest >> testAuthCapabilitiesStatusOmittedIsNotSupported [

	| caps |
	caps := ACP2AgentAuthCapabilities fromDictionary: Dictionary new.
	self assert: caps status isNil.
	self deny: caps isStatusSupported.
	self deny: ACP2AgentAuthCapabilities new isStatusSupported
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusAgentErrorIsPropagated [

	| done error |
	self agentAdvertisesAuthStatus.
	self connection startReadLoop.
	done := Semaphore new.
	[
	[ self clientConnection authStatus ]
		on: ACP2RequestError
		do: [ :e | error := e ].
	done signal ] forkAt: Processor userBackgroundPriority.
	self agentAnswerNextRequestWithErrorCode: -32603 message: 'Internal error'.
	self deny: (done waitTimeoutSeconds: 2).
	self assert: error notNil.
	self assert: error code equals: -32603
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusBeforeInitializeIsRejectedWithoutSending [

	self assert: self clientConnection agentInfo isNil.
	self assertNotAdvertised: [ self clientConnection authStatus ]
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusSendsRequestAndAnswersTypedResponse [

	| exchange request status |
	self agentAdvertisesAuthStatus.
	exchange := self
		            request: [ self clientConnection authStatus ]
		            answering: {
				            ('state' -> 'authenticated').
				            ('accounts' -> { self fullAccount }) } asDictionary.
	request := exchange first.
	status := exchange second.
	self assert: (request at: 'method') equals: 'auth/status'.
	self assert: (request at: 'params') equals: Dictionary new.
	self assert: status class equals: ACP2AuthStatus.
	self assert: status state equals: 'authenticated'.
	self assert: status isAuthenticated.
	self assert: status accounts first label equals: 'Claude Max'
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusWithMetaSendsParams [

	| exchange params |
	self agentAdvertisesAuthStatus.
	exchange := self
		            request: [
			            self clientConnection authStatus:
				            { ('_meta' -> { ('trace' -> 't-1') } asDictionary) } asDictionary ]
		            answering: { ('state' -> 'unauthenticated') } asDictionary.
	params := exchange first at: 'params'.
	self assert: ((params at: '_meta') at: 'trace') equals: 't-1'.
	self assert: exchange second isUnauthenticated
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusWithoutAuthCapabilityIsRejectedWithoutSending [

	self agentAdvertisesAuth: nil.
	self assertNotAdvertised: [ self clientConnection authStatus ]
]

{ #category : 'tests - gate' }
ACP2AuthStatusTest >> testAuthStatusWithoutStatusCapabilityIsRejectedWithoutSending [

	self agentAdvertisesAuth: Dictionary new.
	self assertNotAdvertised: [ self clientConnection authStatus ].
	self agentAdvertisesAuth: { ('status' -> nil) } asDictionary.
	self assertNotAdvertised: [
		self clientConnection authStatus: { ('_meta' -> Dictionary new) } asDictionary ]
]

{ #category : 'tests - notification' }
ACP2AuthStatusTest >> testAuthStatusUpdateIgnoredByDefaultHandler [

	| status |
	status := ACP2AuthStatus fromDictionary: { ('state' -> 'authenticated') } asDictionary.
	self shouldnt: [ ACP2ClientHandler new authStatusUpdate: status ] raise: Error
]

{ #category : 'tests - notification' }
ACP2AuthStatusTest >> testAuthStatusUpdateIgnoredByDefaultHandlerOnConnection [
	"Evaluate the registered auth/status_update handler directly: the read loop drops errors raised
	while handling a notification, so going through it could not show an error."

	| defaultConnection registered |
	defaultConnection := ACP2Connection on: ACP2TestTransport loopbackPair first.
	[
	ACP2ClientConnection on: defaultConnection handler: ACP2ClientHandler new.
	registered := defaultConnection messageProcessor handlers
		              detect: [ :each | each methodName = 'auth/status_update' ]
		              ifNone: [ nil ].
	self assert: registered notNil.
	self
		shouldnt: [
			registered block value: {
					('state' -> 'unauthenticated').
					('accounts' -> { self fullAccount }) } asDictionary ]
		raise: Error ] ensure: [ defaultConnection close ]
]

{ #category : 'tests - notification' }
ACP2AuthStatusTest >> testAuthStatusUpdateIsDelegatedToHandler [

	| status |
	self connection startReadLoop.
	self agentNotifyAuthStatus: {
			('state' -> 'authenticated').
			('accounts' -> { self fullAccount }) } asDictionary.
	self assert: self handler authStatusUpdates size equals: 1.
	status := self handler authStatusUpdates first.
	self assert: status class equals: ACP2AuthStatus.
	self assert: status isAuthenticated.
	self assert: status accounts first label equals: 'Claude Max'
]

{ #category : 'tests - notification' }
ACP2AuthStatusTest >> testAuthStatusUpdateNeedsNoCapability [

	self assert: self clientConnection agentInfo isNil.
	self connection startReadLoop.
	self agentNotifyAuthStatus: { ('state' -> 'unauthenticated') } asDictionary.
	self agentNotifyAuthStatus: { ('state' -> 'authenticated') } asDictionary.
	self
		assert: (self handler authStatusUpdates collect: [ :each | each state ]) asArray
		equals: #( 'unauthenticated' 'authenticated' )
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testAccountAsDictionaryKeepsRawValues [

	| account |
	account := ACP2AuthAccount fromDictionary: self fullAccount.
	self assert: account asDictionary equals: self fullAccount
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testAccountPrintStringHidesPersonalData [

	| printed |
	printed := (ACP2AuthAccount fromDictionary: self fullAccount) printString.
	self assert: (printed includesSubstring: 'ACP2AuthAccount').
	self assert: (printed includesSubstring: 'Claude Max').
	self assert: (printed includesSubstring: 'true').
	#( 'Secret Person' 'secret@example.com' 'Secret Org' 'meta-secret' 'Subscription' ) do: [ :each |
		self deny: (printed includesSubstring: each) description: each ]
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testPrintStringWithMissingFieldsDoesNotFail [

	self shouldnt: [ ACP2AuthAccount new printString ] raise: Error.
	self shouldnt: [ ACP2AuthStatus new printString ] raise: Error.
	self
		shouldnt: [
			(ACP2AuthStatus fromDictionary:
				 { ('accounts' -> { Dictionary new }) } asDictionary) printString ]
		raise: Error
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testStatusPrintStringHidesPersonalData [

	| status printed |
	status := ACP2AuthStatus fromDictionary: {
			          ('state' -> 'authenticated').
			          ('accounts' -> { self fullAccount }).
			          ('unknownKey' -> 'unknown-secret').
			          ('_meta' -> { ('trace' -> 'status-meta-secret') } asDictionary) } asDictionary.
	printed := status printString.
	self assert: (printed includesSubstring: 'ACP2AuthStatus').
	self assert: (printed includesSubstring: 'authenticated').
	self assert: (printed includesSubstring: 'Claude Max').
	#( 'Secret Person' 'secret@example.com' 'Secret Org' 'meta-secret' 'unknown-secret' ) do: [ :each |
		self deny: (printed includesSubstring: each) description: each ]
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testNonStringValuesAreNotPrinted [

	| status outputs |
	status := self nonStringStatus.
	outputs := {
		           status printString.
		           status accounts first printString.
		           (self transcriptOf: status) }.
	outputs do: [ :printed |
		self assert: (printed includesSubstring: '<non-string>') description: printed.
		#( 'state-secret' 'Label Secret' 'Description Secret' 'active-secret' ) do: [ :each |
			self deny: (printed includesSubstring: each) description: each ] ].
	self assert: (status accounts first printString includesSubstring: '<non-boolean>')
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testStatusAsDictionaryKeepsRawValues [

	| raw |
	raw := {
		       ('state' -> 'authenticated').
		       ('accounts' -> { self fullAccount }) } asDictionary.
	self assert: (ACP2AuthStatus fromDictionary: raw) asDictionary equals: raw
]

{ #category : 'tests - privacy' }
ACP2AuthStatusTest >> testTranscriptHandlerHidesPersonalData [

	| output |
	output := self transcriptOf: (ACP2AuthStatus fromDictionary: {
				           ('state' -> 'authenticated').
				           ('accounts' -> {
					            self fullAccount.
					            { ('label' -> 'OpenAI API key') } asDictionary }) } asDictionary).
	self assert: (output includesSubstring: 'authenticated').
	self assert: (output includesSubstring: 'Claude Max').
	self assert: (output includesSubstring: 'Subscription').
	self assert: (output includesSubstring: 'active').
	self assert: (output includesSubstring: 'OpenAI API key').
	#( 'Secret Person' 'secret@example.com' 'Secret Org' 'meta-secret' ) do: [ :each |
		self deny: (output includesSubstring: each) description: each ]
]

{ #category : 'tests - protocol' }
ACP2AuthStatusTest >> testRequestAuthStatus [

	| request |
	request := ACP2Request authStatus: Dictionary new.
	self assert: request method equals: 'auth/status'.
	self assert: request params equals: Dictionary new
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateAuthenticated [

	| status |
	status := self statusWithState: 'authenticated'.
	self assert: status state equals: 'authenticated'.
	self assert: status isAuthenticated.
	self deny: status isUnauthenticated.
	self deny: status isNotRequired.
	self deny: status isUnknown
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateCustomIsUnknown [

	| status |
	status := self statusWithState: '_vendor_pending'.
	self assert: status state equals: '_vendor_pending'.
	self assert: status isUnknown.
	self deny: status isAuthenticated
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateMissingIsUnknown [

	| status |
	status := ACP2AuthStatus fromDictionary: Dictionary new.
	self assert: status state isNil.
	self assert: status isUnknown.
	self deny: status isAuthenticated.
	self deny: status isUnauthenticated.
	self deny: status isNotRequired.
	self assert: (self statusWithState: nil) isUnknown
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateNonStringIsUnknown [

	{ 42. true. #( 'authenticated' ). { ('email' -> 'secret@example.com') } asDictionary } do: [ :each |
		| status |
		status := self statusWithState: each.
		self assert: status state equals: each.
		self assert: status isUnknown description: each printString.
		self deny: status isAuthenticated.
		self deny: status isUnauthenticated.
		self deny: status isNotRequired ]
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateNotRequired [

	| status |
	status := self statusWithState: 'not_required'.
	self assert: status isNotRequired.
	self deny: status isAuthenticated.
	self deny: status isUnauthenticated.
	self deny: status isUnknown
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateUnauthenticated [

	| status |
	status := self statusWithState: 'unauthenticated'.
	self assert: status isUnauthenticated.
	self deny: status isAuthenticated.
	self deny: status isNotRequired.
	self deny: status isUnknown
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateUnknown [

	| status |
	status := self statusWithState: 'unknown'.
	self assert: status isUnknown.
	self deny: status isAuthenticated.
	self deny: status isUnauthenticated.
	self deny: status isNotRequired
]

{ #category : 'tests - states' }
ACP2AuthStatusTest >> testStateUnrecognizedIsUnknown [

	| status |
	status := self statusWithState: 'expired'.
	self assert: status state equals: 'expired'.
	self assert: status isUnknown.
	self deny: status isAuthenticated.
	self deny: status isUnauthenticated.
	self deny: status isNotRequired.
	self deny: (self statusWithState: 'Authenticated') isAuthenticated
]
