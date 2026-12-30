"
I test session options (ACP v2 session/options) and the initial configOptions of session/new and session/resume.

Responsibility:
- I verify ACP2SessionCapabilities and ACP2AgentCapabilities read `session.options`
- I verify ACP2ClientConnection sends session/options only when the agent advertises it, checks its additionalDirectories,
  leaves cwd and sessionId to the agent, and answers ACP2SessionOptionsResponse
- I verify initial configOptions are sent in the order they were added, omitted when unset, and rejected before sending
  when the agent does not advertise session.options or they are malformed (for params objects and Dictionaries alike)
- I verify configOptionAt: on the responses, and the v2 configId / groupId keys of config options

Collaborators:
- ACP2ClientConnection, ACP2Connection, ACP2TestTransport, ACP2MockHandler
- ACP2SessionOptionsParams, ACP2SessionOptionsResponse, ACP2InitialConfigOption, ACP2SessionParams, ACP2SessionResumeParams
"
Class {
	#name : 'ACP2SessionOptionsTest',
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
ACP2SessionOptionsTest >> agentAdvertisesOptions [

	self agentAdvertisesSession: { ('options' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> agentAdvertisesSession: aSessionDictionaryOrNil [

	clientConnection agentInfo: (ACP2InitializeResponse fromDictionary: {
				 ('protocolVersion' -> 2).
				 ('capabilities' -> (aSessionDictionaryOrNil
					   ifNil: [ Dictionary new ]
					   ifNotNil: [ { ('session' -> aSessionDictionaryOrNil) } asDictionary ])) }
				 asDictionary)
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> agentAnswer: aRequest with: aResultOrErrorAssociation [
	"Write the agent's reply to aRequest; aResultOrErrorAssociation is 'result' -> ... or 'error' -> ..."

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> (aRequest at: 'id')).
			aResultOrErrorAssociation } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> assertInvalidParamsWithoutSending: aBlock [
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
	self assertNothingElseSent.
	^ error
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> assertInvalidParamsWithoutSending: aBlock message: aString [

	| error |
	error := self assertInvalidParamsWithoutSending: aBlock.
	self assert: error messageText equals: aString.
	^ error
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> assertConfigOptions: anObject rejectedWith: aString [
	"Sending anObject as configOptions with session/new and session/resume, as raw Dictionaries
	and as params objects, must be rejected with aString before sending. Answer the four errors."

	| requests |
	requests := (self rawSessionRequestsWithConfigOptions: anObject)
	            , (self builtSessionRequestsWithConfigOptions: anObject).
	^ requests collect: [ :block |
		  self assertInvalidParamsWithoutSending: block message: aString ]
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> assertNoForkedError [

	forkedError ifNotNil: [ :e |
		forkedError := nil.
		self fail: 'Background process raised ' , e class name , ': ' , e messageText asString ]
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> assertNothingElseSent [
	"A notification sent now has to be the next message the agent reads."

	clientConnection cancelBy: [ :p | p sessionId: 'sess-001' ].
	self assert: (self agentReadMessage at: 'method') equals: 'session/cancel'
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> agentReadMessage [
	"Read the next message written by the client, failing instead of hanging if none arrives."

	^ agentTransport readMessageOrFail
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> briefOptionDictionary: aBoolean [

	^ {
		  ('configId' -> 'brief').
		  ('type' -> 'boolean').
		  ('name' -> 'Brief greeting').
		  ('currentValue' -> aBoolean) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> briefOption: anAssociation [
	"The initial brief option, with anAssociation added or replacing its key."

	^ (self initialOption: 'brief' type: 'boolean' value: true)
		  add: anAssociation;
		  yourself
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> briefOptionWithout: aKey [
	"The initial brief option without aKey."

	^ (self initialOption: 'brief' type: 'boolean' value: true)
		  removeKey: aKey;
		  yourself
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> initialOption: aConfigId type: aType value: anObject [
	"An initial config option as session/new and session/resume send it."

	^ {
		  ('configId' -> aConfigId).
		  ('type' -> aType).
		  ('value' -> anObject) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> errorFromAgent: anErrorDictionary [
	"Send session/options, answer it with anErrorDictionary and return the signalled error.
	The request must not be sent again."

	| request done error |
	self agentAdvertisesOptions.
	done := self runInBackground: [
		        [ clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
			        on: ACP2RequestError
			        do: [ :e | error := e ] ].
	request := self agentReadMessage.
	self assert: (request at: 'method') equals: 'session/options'.
	self agentAnswer: request with: 'error' -> anErrorDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	self assertNoForkedError.
	self assert: error notNil description: 'Expected ACP2RequestError'.
	self assertNothingElseSent.
	^ error
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> builtSessionRequestsWithConfigOptions: anObject [
	"Blocks sending session/new and session/resume as params objects with anObject as configOptions."

	^ {
		  [
		  clientConnection newSessionBy: [ :p |
			  p cwd: '/work'.
			  p configOptions: anObject ] ].
		  [
		  clientConnection resumeSessionBy: [ :p |
			  p sessionId: 'sess-001'.
			  p cwd: '/work'.
			  p configOptions: anObject ] ] }
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> paramsWithConfigOptions: anObject [
	"Raw session/new params carrying anObject as configOptions."

	^ {
		  ('cwd' -> '/work').
		  ('configOptions' -> anObject) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> rawSessionRequestsWithConfigOptions: anObject [
	"Blocks sending session/new and session/resume as raw Dictionaries with anObject as configOptions."

	^ {
		  [ clientConnection newSession: (self paramsWithConfigOptions: anObject) ].
		  [ clientConnection resumeSession: (self resumeParamsWithConfigOptions: anObject) ] }
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> resumeParamsWithConfigOptions: anObject [
	"Raw session/resume params carrying anObject as configOptions."

	^ {
		  ('sessionId' -> 'sess-001').
		  ('cwd' -> '/work').
		  ('configOptions' -> anObject) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> runInBackground: aBlock [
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
ACP2SessionOptionsTest >> send: aBlock answering: aResultDictionary [
	"Run aBlock in a background process, answer its request with aResultDictionary,
	and return the request the agent received -> the response the client got."

	| request done response |
	done := self runInBackground: [ response := aBlock value ].
	request := self agentReadMessage.
	self assert: request notNil description: 'Expected a request'.
	self agentAnswer: request with: 'result' -> aResultDictionary.
	self deny: (done waitTimeoutSeconds: 2).
	self assertNoForkedError.
	^ request -> response
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> sentParamsOf: aBlock [
	"Run aBlock, which sends session/new or session/resume, and answer the params the agent received."

	^ ((self
		    send: aBlock
		    answering: {
				    ('sessionId' -> 'sess-001').
				    ('configOptions' -> { (self briefOptionDictionary: true) }) } asDictionary)
		   key) at: 'params'
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> sessionOptionsResult [
	"A session/options result with the brief option, a select option and one command."

	^ {
		  ('configOptions' -> {
			   (self briefOptionDictionary: false).
			   {
				   ('configId' -> 'model').
				   ('type' -> 'select').
				   ('currentValue' -> 'fast').
				   ('options' -> { { ('value' -> 'fast'). ('name' -> 'Fast') } asDictionary }) }
				   asDictionary }).
		  ('availableCommands' -> { {
			   ('name' -> 'web').
			   ('description' -> 'Search the web') } asDictionary }) } asDictionary
]

{ #category : 'helpers' }
ACP2SessionOptionsTest >> unadvertisedOptionsSessions [
	"Session capabilities that do not advertise session.options; nil means no session capabilities."

	^ {
		  nil.
		  Dictionary new.
		  { ('options' -> nil) } asDictionary }
]

{ #category : 'running' }
ACP2SessionOptionsTest >> setUp [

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
ACP2SessionOptionsTest >> tearDown [

	backgroundProcesses do: [ :each | each terminate ].
	connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests - capabilities' }
ACP2SessionOptionsTest >> testAgentCapabilitiesReadOptions [

	| caps |
	caps := ACP2AgentCapabilities fromDictionary: { ('session'
		         -> { ('options' -> Dictionary new) } asDictionary) } asDictionary.
	self assert: caps isOptionsSupported.
	self assert: caps session options equals: Dictionary new
]

{ #category : 'tests - capabilities' }
ACP2SessionOptionsTest >> testAgentCapabilitiesWithoutOptions [

	self deny: (ACP2AgentCapabilities fromDictionary:
			 { ('session' -> Dictionary new) } asDictionary) isOptionsSupported.
	self deny: (ACP2AgentCapabilities fromDictionary: { ('session'
			   -> { ('options' -> nil) } asDictionary) } asDictionary) isOptionsSupported.
	self deny: (ACP2AgentCapabilities fromDictionary: Dictionary new) isOptionsSupported.
	self deny: ACP2AgentCapabilities new isOptionsSupported.
	self deny: clientConnection agentCapabilities isOptionsSupported
]

{ #category : 'tests - capabilities' }
ACP2SessionOptionsTest >> testEnableOptionsSerializes [

	| session caps |
	session := ACP2SessionCapabilities new.
	self deny: session isOptionsSupported.
	session enableOptions.
	self assert: session isOptionsSupported.
	self assert: session asDictionary equals: { ('options' -> Dictionary new) } asDictionary.
	caps := ACP2AgentCapabilities buildBy: [ :c | c session: session ].
	self assert: caps isOptionsSupported.
	self
		assert: caps asDictionary
		equals: { ('session' -> { ('options' -> Dictionary new) } asDictionary) } asDictionary
]

{ #category : 'tests - capabilities' }
ACP2SessionOptionsTest >> testSessionCapabilitiesOptions [

	| present absent null |
	present := ACP2SessionCapabilities fromDictionary:
		           { ('options' -> Dictionary new) } asDictionary.
	absent := ACP2SessionCapabilities fromDictionary: Dictionary new.
	null := ACP2SessionCapabilities fromDictionary: { ('options' -> nil) } asDictionary.
	self assert: present isOptionsSupported.
	self assert: present options equals: Dictionary new.
	self deny: absent isOptionsSupported.
	self assert: absent options isNil.
	self deny: null isOptionsSupported.
	self assert: null options isNil
]

{ #category : 'tests - config option keys' }
ACP2SessionOptionsTest >> testConfigOptionReadsConfigIdAndGroupId [

	| option groups |
	option := ACP2ConfigOption fromDictionary: {
			          ('configId' -> 'model').
			          ('type' -> 'select').
			          ('currentValue' -> 'fast').
			          ('options' -> {
					           {
						           ('groupId' -> 'family').
						           ('name' -> 'Family').
						           ('options' -> { { ('value' -> 'fast'). ('name' -> 'Fast') } asDictionary }) }
						           asDictionary }) } asDictionary.
	self assert: option configId equals: 'model'.
	groups := option options.
	self assert: groups first class equals: ACP2ConfigSelectGroup.
	self assert: groups first groupId equals: 'family'.
	self assert: groups first options first value equals: 'fast'
]

{ #category : 'tests - config option keys' }
ACP2SessionOptionsTest >> testConfigOptionNullOptionsAreEmpty [

	| option group |
	option := ACP2ConfigOption fromDictionary: {
			          ('configId' -> 'model').
			          ('type' -> 'select').
			          ('options' -> nil) } asDictionary.
	self assert: option options isEmpty.
	group := ACP2ConfigSelectGroup fromDictionary: {
			         ('groupId' -> 'g').
			         ('options' -> nil) } asDictionary.
	self assert: group options isEmpty
]

{ #category : 'tests - config option keys' }
ACP2SessionOptionsTest >> testConfigOptionIgnoresV1Keys [

	| option |
	option := ACP2ConfigOption fromDictionary: {
			          ('id' -> 'model').
			          ('type' -> 'select').
			          ('options' -> {
					           {
						           ('group' -> 'family').
						           ('name' -> 'Family').
						           ('value' -> 'fast') } asDictionary }) } asDictionary.
	self assert: option configId isNil.
	self assert: option options first class equals: ACP2ConfigSelectOption.
	self deny: (ACP2ConfigOption includesSelector: #id).
	self deny: (ACP2ConfigSelectGroup includesSelector: #group)
]

{ #category : 'tests - configOptionAt' }
ACP2SessionOptionsTest >> testConfigOptionAtOnResponses [

	| raw |
	raw := { ('configOptions' -> {
		        (self briefOptionDictionary: true).
		        {
			        ('configId' -> 'model').
			        ('type' -> 'select').
			        ('currentValue' -> 'fast') } asDictionary }) } asDictionary.
	{
		ACP2SessionOptionsResponse.
		ACP2SessionSetupResponse.
		ACP2SetSessionConfigOptionResponse } do: [ :responseClass |
		| response option |
		response := responseClass fromDictionary: raw copy.
		option := response configOptionAt: 'model'.
		self assert: option class equals: ACP2ConfigOption.
		self assert: option currentValue equals: 'fast'.
		self assert: (response configOptionAt: 'brief') currentValue equals: true.
		self assert: (response configOptionAt: 'unknown') isNil ]
]

{ #category : 'tests - configOptionAt' }
ACP2SessionOptionsTest >> testConfigOptionAtWithoutConfigOptions [

	self assert: ((ACP2SessionOptionsResponse fromDictionary: Dictionary new)
			 configOptionAt: 'brief') isNil.
	self assert: ((ACP2SessionSetupResponse fromDictionary: Dictionary new)
			 configOptionAt: 'brief') isNil.
	self assert: ((ACP2SetSessionConfigOptionResponse fromDictionary:
			  { ('configOptions' -> nil) } asDictionary) configOptionAt: 'brief') isNil
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testInitialConfigOptionAccessors [

	| option |
	option := ACP2InitialConfigOption new.
	option
		configId: 'model';
		idValue: 'fast'.
	self assert: option configId equals: 'model'.
	self assert: option type equals: 'id'.
	self assert: option value equals: 'fast'.
	option booleanValue: true.
	self assert: option type equals: 'boolean'.
	self assert: option value equals: true.
	option
		type: '_custom';
		value: 3.
	self assert: option asDictionary equals: {
			('configId' -> 'model').
			('type' -> '_custom').
			('value' -> 3) } asDictionary
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testParamsOmitUnsetConfigOptions [

	{
		ACP2SessionParams new.
		ACP2SessionResumeParams new } do: [ :params |
		self assert: params configOptions isEmpty.
		self deny: (params rawValues includesKey: 'configOptions').
		self deny: (params asDictionary includesKey: 'configOptions') ]
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testAddConfigOptionAfterNilIsRejected [
	"An explicit nil is as invalid here as it is before sending."

	| params error |
	params := ACP2SessionParams new.
	params configOptions: nil.
	error := [
	         params addConfigOptionBy: [ :o |
		         o configId: 'brief'.
		         o booleanValue: true ].
	         nil ]
		         on: ACP2RequestError
		         do: [ :e | e ].
	self assert: error notNil.
	self assert: error isInvalidParams.
	self assert: params configOptions isNil
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testAddConfigOptionToNonArrayIsRejected [

	| params error |
	params := ACP2SessionParams new.
	params configOptions: OrderedCollection new.
	error := [
	         params addConfigOptionBy: [ :o |
		         o configId: 'brief'.
		         o booleanValue: true ].
	         nil ]
		         on: ACP2RequestError
		         do: [ :e | e ].
	self assert: error notNil.
	self assert: error isInvalidParams.
	self assert: params configOptions class equals: OrderedCollection.
	self assert: params configOptions isEmpty
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testParamsSerializeConfigOptionsInOrder [

	| params |
	params := ACP2SessionParams buildBy: [ :p |
		          p cwd: '/work'.
		          p addConfigOptionBy: [ :o |
			          o configId: 'model'.
			          o idValue: 'fast' ].
		          p addConfigOption: (ACP2InitialConfigOption buildBy: [ :o |
					           o configId: 'brief'.
					           o booleanValue: true ]) ].
	self assert: (params configOptions collect: [ :each | each configId ]) asArray
		equals: #( 'model' 'brief' ).
	self assert: (params configOptions allSatisfy: [ :each | each class = ACP2InitialConfigOption ]).
	self assert: (params asDictionary at: 'configOptions') equals: {
			(self initialOption: 'model' type: 'id' value: 'fast').
			(self initialOption: 'brief' type: 'boolean' value: true) }
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testNewSessionSendsConfigOptionsInOrder [

	| params |
	self agentAdvertisesOptions.
	params := self sentParamsOf: [
		          clientConnection newSessionBy: [ :p |
			          p cwd: '/work'.
			          p addConfigOptionBy: [ :o |
				          o configId: 'model'.
				          o idValue: 'fast' ].
			          p addConfigOptionBy: [ :o |
				          o configId: 'brief'.
				          o booleanValue: true ] ] ].
	self assert: (params at: 'configOptions') equals: {
			(self initialOption: 'model' type: 'id' value: 'fast').
			(self initialOption: 'brief' type: 'boolean' value: true) }
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testResumeSessionSendsConfigOptionsInOrder [

	| params |
	self agentAdvertisesOptions.
	params := self sentParamsOf: [
		          clientConnection resumeSessionBy: [ :p |
			          p sessionId: 'sess-001'.
			          p cwd: '/work'.
			          p addConfigOptionBy: [ :o |
				          o configId: 'brief'.
				          o booleanValue: false ].
			          p addConfigOptionBy: [ :o |
				          o configId: 'model'.
				          o idValue: 'slow' ] ] ].
	self assert: (params at: 'sessionId') equals: 'sess-001'.
	self assert: (params at: 'configOptions') equals: {
			(self initialOption: 'brief' type: 'boolean' value: false).
			(self initialOption: 'model' type: 'id' value: 'slow') }
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testSessionRequestsWithoutConfigOptionsOmitKey [

	self agentAdvertisesOptions.
	self deny: ((self sentParamsOf: [ clientConnection newSessionBy: [ :p | p cwd: '/work' ] ])
			 includesKey: 'configOptions').
	self deny: ((self sentParamsOf: [
			  clientConnection resumeSessionBy: [ :p |
				  p sessionId: 'sess-001'.
				  p cwd: '/work' ] ]) includesKey: 'configOptions')
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testSessionRequestsWithoutConfigOptionsNeedNoCapability [

	self agentAdvertisesSession: Dictionary new.
	self deny: ((self sentParamsOf: [ clientConnection newSessionBy: [ :p | p cwd: '/work' ] ])
			 includesKey: 'configOptions')
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testEmptyConfigOptionsAreSentWhenAdvertised [

	self agentAdvertisesOptions.
	self
		assert: ((self sentParamsOf: [
				  clientConnection newSession: (self paramsWithConfigOptions: #(  )) ])
				 at: 'configOptions')
		equals: #(  )
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testUnknownTypeAndNilValueAreSent [

	| options |
	self agentAdvertisesOptions.
	options := {
		           (self initialOption: 'custom' type: '_vendor' value: { ('x' -> 1) } asDictionary).
		           (self initialOption: 'unknown' type: 'select' value: nil).
		           (self initialOption: 'brief' type: 'boolean' value: 'not a boolean') }.
	self
		assert: ((self sentParamsOf: [
				  clientConnection newSession: (self paramsWithConfigOptions: options) ])
				 at: 'configOptions')
		equals: options
]

{ #category : 'tests - initial config options' }
ACP2SessionOptionsTest >> testUnknownTypeAndNilValueAddedByBuilderAreSent [

	self agentAdvertisesOptions.
	self
		assert: ((self sentParamsOf: [
				  clientConnection resumeSessionBy: [ :p |
					  p sessionId: 'sess-001'.
					  p cwd: '/work'.
					  p addConfigOptionBy: [ :o |
						  o configId: 'custom'.
						  o type: '_vendor'.
						  o value: nil ] ] ]) at: 'configOptions')
		equals: { (self initialOption: 'custom' type: '_vendor' value: nil) }
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testUnadvertisedConfigOptionsAreRejected [

	self unadvertisedOptionsSessions do: [ :session |
		self agentAdvertisesSession: session.
		{
			{ (self initialOption: 'brief' type: 'boolean' value: true) }.
			#(  ) } do: [ :configOptions |
			self
				assertConfigOptions: configOptions
				rejectedWith: 'Session config options not advertised by the agent' ] ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testUnadvertisedConfigOptionAddedByBuilderIsRejected [

	self unadvertisedOptionsSessions do: [ :session |
		self agentAdvertisesSession: session.
		self
			assertInvalidParamsWithoutSending: [
				clientConnection newSessionBy: [ :p |
					p cwd: '/work'.
					p addConfigOptionBy: [ :o |
						o configId: 'brief'.
						o booleanValue: true ] ] ]
			message: 'Session config options not advertised by the agent' ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testConfigOptionsBeforeInitializeAreRejected [

	self
		assertInvalidParamsWithoutSending: [
			clientConnection newSessionBy: [ :p |
				p cwd: '/work'.
				p addConfigOptionBy: [ :o |
					o configId: 'brief'.
					o booleanValue: true ] ] ]
		message: 'Session config options not advertised by the agent'
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testNonArrayConfigOptionsAreRejected [

	self agentAdvertisesOptions.
	{
		nil.
		'brief'.
		42.
		{ ('configId' -> 'brief') } asDictionary.
		OrderedCollection new } do: [ :value |
		self
			assertConfigOptions: value
			rejectedWith: 'Session config options must be an array' ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testNonObjectConfigOptionElementsAreRejected [

	self agentAdvertisesOptions.
	{
		'brief'.
		nil.
		42 } do: [ :element |
		self
			assertConfigOptions: { element }
			rejectedWith: 'Session config option must be an object' ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testConfigOptionElementsWithBadFieldsAreRejected [

	| badConfigId badType |
	self agentAdvertisesOptions.
	badConfigId := 'Session config option configId must be a string'.
	badType := 'Session config option type must be a string'.
	{
		((self briefOptionWithout: 'configId') -> badConfigId).
		((self briefOption: 'configId' -> 42) -> badConfigId).
		((self briefOptionWithout: 'type') -> badType).
		((self briefOption: 'type' -> nil) -> badType).
		((self briefOptionWithout: 'value') -> 'Session config option value is required') }
		do: [ :each | self assertConfigOptions: { each key } rejectedWith: each value ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testInitialConfigOptionObjectInRawDictionaryIsRejected [
	"A Dictionary argument is sent as it is, so its elements must be Dictionaries, as for mcpServers."

	| option |
	self agentAdvertisesOptions.
	option := ACP2InitialConfigOption new
		          configId: 'brief';
		          booleanValue: true;
		          yourself.
	self
		assertInvalidParamsWithoutSending: [
		clientConnection newSession: (self paramsWithConfigOptions: { option }) ]
		message: 'Session config option must be an object'.
	self
		assertInvalidParamsWithoutSending: [
		clientConnection resumeSession: (self resumeParamsWithConfigOptions: { option }) ]
		message: 'Session config option must be an object'
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testConfigOptionWithoutValueIsRejected [

	| error |
	self agentAdvertisesOptions.
	error := self assertInvalidParamsWithoutSending: [
		         clientConnection newSessionBy: [ :p |
			         p cwd: '/work'.
			         p addConfigOptionBy: [ :o |
				         o configId: 'brief'.
				         o type: 'boolean' ] ] ].
	self assert: error messageText equals: 'Session config option value is required'.
	self assertInvalidParamsWithoutSending: [
		clientConnection resumeSessionBy: [ :p |
			p sessionId: 'sess-001'.
			p cwd: '/work'.
			p addConfigOptionBy: [ :o | o configId: 'brief' ] ] ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testDuplicateConfigIdIsRejected [

	| options |
	self agentAdvertisesOptions.
	options := {
		           (self initialOption: 'brief' type: 'boolean' value: true).
		           (self initialOption: 'model' type: 'id' value: 'fast').
		           (self initialOption: 'brief' type: 'boolean' value: false) }.
	(self
		 assertConfigOptions: options
		 rejectedWith: 'Duplicate session config option brief') do: [ :error |
		self assert: error data equals: { ('configId' -> 'brief') } asDictionary ]
]

{ #category : 'tests - pre-send checks' }
ACP2SessionOptionsTest >> testDuplicateConfigIdAddedByBuilderIsRejected [

	| error |
	self agentAdvertisesOptions.
	{ [ :block | clientConnection newSessionBy: block ]. [ :block |
	clientConnection resumeSessionBy: [ :p |
		p sessionId: 'sess-001'.
		block value: p ] ] } do: [ :send |
		error := self
			         assertInvalidParamsWithoutSending: [
				         send value: [ :p |
					         p cwd: '/work'.
					         p addConfigOptionBy: [ :o |
						         o configId: 'model'.
						         o idValue: 'fast' ].
					         p addConfigOptionBy: [ :o |
						         o configId: 'model'.
						         o idValue: 'slow' ] ] ]
			         message: 'Duplicate session config option model'.
		self assert: error data equals: { ('configId' -> 'model') } asDictionary ]
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testRequestQuerySessionOptions [

	| request |
	request := ACP2Request querySessionOptions:
		           (ACP2SessionOptionsParams buildBy: [ :p | p cwd: '/work' ]).
	self assert: request method equals: 'session/options'.
	self assert: request params equals: { ('cwd' -> '/work') } asDictionary
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testSessionOptionsParamsAccessors [

	| params |
	params := ACP2SessionOptionsParams new.
	self assert: params cwd isNil.
	self assert: params sessionId isNil.
	self assert: params additionalDirectories isEmpty.
	self assert: params asDictionary isEmpty.
	params
		cwd: '/work';
		additionalDirectories: #( '/lib' );
		sessionId: 'sess-001'.
	self assert: params cwd equals: '/work'.
	self assert: params additionalDirectories equals: #( '/lib' ).
	self assert: params sessionId equals: 'sess-001'
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsBySendsMethodAndParams [

	| exchange |
	self agentAdvertisesSession: {
			('options' -> Dictionary new).
			('additionalDirectories' -> Dictionary new) } asDictionary.
	exchange := self
		            send: [
			            clientConnection querySessionOptionsBy: [ :p |
				            p cwd: '/work'.
				            p additionalDirectories: #( '/lib' ).
				            p sessionId: 'sess-001' ] ]
		            answering: Dictionary new.
	self assert: (exchange key at: 'method') equals: 'session/options'.
	self assert: (exchange key at: 'params') equals: {
			('cwd' -> '/work').
			('additionalDirectories' -> #( '/lib' )).
			('sessionId' -> 'sess-001') } asDictionary.
	self assert: exchange value class equals: ACP2SessionOptionsResponse
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsWithoutSessionIdOmitsKey [

	| exchange |
	self agentAdvertisesOptions.
	exchange := self
		            send: [ clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
		            answering: Dictionary new.
	self assert: (exchange key at: 'params') equals: { ('cwd' -> '/work') } asDictionary
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsWithRawDictionary [

	| exchange params |
	self agentAdvertisesOptions.
	params := {
		          ('cwd' -> '/work').
		          ('sessionId' -> nil).
		          ('_meta' -> { ('origin' -> 'pharo') } asDictionary) } asDictionary.
	exchange := self
		            send: [ clientConnection querySessionOptions: params ]
		            answering: { ('configOptions' -> { (self briefOptionDictionary: false) }) }
				            asDictionary.
	self assert: (exchange key at: 'method') equals: 'session/options'.
	self assert: (exchange key at: 'params') equals: params.
	self assert: exchange value class equals: ACP2SessionOptionsResponse.
	self assert: (exchange value configOptionAt: 'brief') currentValue equals: false
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsLeavesCwdToAgent [

	| exchange |
	self agentAdvertisesOptions.
	exchange := self
		            send: [ clientConnection querySessionOptionsBy: [ :p | p cwd: 'relative/dir' ] ]
		            answering: Dictionary new.
	self assert: ((exchange key at: 'params') at: 'cwd') equals: 'relative/dir'.
	exchange := self
		            send: [ clientConnection querySessionOptions: Dictionary new ]
		            answering: Dictionary new.
	self assert: (exchange key at: 'params') equals: Dictionary new
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsDecodesResponse [

	| response |
	self agentAdvertisesOptions.
	response := (self
		             send: [ clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
		             answering: self sessionOptionsResult) value.
	self assert: response configOptions size equals: 2.
	self assert: (response configOptions allSatisfy: [ :each | each class = ACP2ConfigOption ]).
	self assert: response configOptions first configId equals: 'brief'.
	self assert: response configOptions first currentValue equals: false.
	self assert: response configOptions second options first value equals: 'fast'.
	self assert: response availableCommands size equals: 1.
	self assert: response availableCommands first class equals: ACP2AvailableCommand.
	self assert: response availableCommands first name equals: 'web'
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsResponseOmittedOrNullIsEmpty [

	| omitted null |
	self agentAdvertisesOptions.
	omitted := (self
		            send: [ clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
		            answering: Dictionary new) value.
	self assert: omitted configOptions equals: #(  ).
	self assert: omitted availableCommands equals: #(  ).
	null := (self
		         send: [ clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
		         answering: {
				         ('configOptions' -> nil).
				         ('availableCommands' -> nil) } asDictionary) value.
	self assert: null configOptions equals: #(  ).
	self assert: null availableCommands equals: #(  )
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsForUnopenedSessionIsSent [

	| exchange |
	self agentAdvertisesOptions.
	self deny: (clientConnection hasSessionState: 'listed-only').
	exchange := self
		            send: [
			            clientConnection querySessionOptionsBy: [ :p |
				            p cwd: '/work'.
				            p sessionId: 'listed-only' ] ]
		            answering: { ('configOptions' -> { (self briefOptionDictionary: true) }) }
				            asDictionary.
	self assert: ((exchange key at: 'params') at: 'sessionId') equals: 'listed-only'.
	self assert: (exchange value configOptionAt: 'brief') currentValue equals: true.
	self deny: (clientConnection hasSessionState: 'listed-only').
	self assert: clientConnection sessionStates isEmpty
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsUnadvertisedIsRejectedWithoutSending [

	{
		nil.
		Dictionary new.
		{ ('options' -> nil) } asDictionary.
		{ ('title' -> Dictionary new) } asDictionary } do: [ :session |
		self agentAdvertisesSession: session.
		self
			assertInvalidParamsWithoutSending: [
			clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
			message: 'Session options not advertised by the agent'.
		self
			assertInvalidParamsWithoutSending: [
			clientConnection querySessionOptions: { ('cwd' -> '/work') } asDictionary ]
			message: 'Session options not advertised by the agent' ]
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsBeforeInitializeIsRejectedWithoutSending [

	self
		assertInvalidParamsWithoutSending: [
		clientConnection querySessionOptionsBy: [ :p | p cwd: '/work' ] ]
		message: 'Session options not advertised by the agent'
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsUnadvertisedAdditionalDirectoriesAreRejected [

	self agentAdvertisesOptions.
	self
		assertInvalidParamsWithoutSending: [
			clientConnection querySessionOptionsBy: [ :p |
				p cwd: '/work'.
				p additionalDirectories: #( '/lib' ) ] ]
		message: 'Additional directories not advertised by the agent'
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsNonArrayAdditionalDirectoriesAreRejected [

	self agentAdvertisesOptions.
	self
		assertInvalidParamsWithoutSending: [
			clientConnection querySessionOptions: {
					('cwd' -> '/work').
					('additionalDirectories' -> '/lib') } asDictionary ]
		message: 'Additional directories must be an array'.
	self
		assertInvalidParamsWithoutSending: [
			clientConnection querySessionOptionsBy: [ :p |
				p cwd: '/work'.
				p additionalDirectories: #( '/lib' ) asOrderedCollection ] ]
		message: 'Additional directories must be an array'
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testQuerySessionOptionsSendsEmptyAdditionalDirectories [

	| params |
	self agentAdvertisesOptions.
	params := (self
		           send: [
			           clientConnection querySessionOptionsBy: [ :p |
				           p cwd: '/work'.
				           p additionalDirectories: #(  ) ] ]
		           answering: Dictionary new) key at: 'params'.
	self assert: (params at: 'additionalDirectories') equals: #(  )
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testAgentSessionNotFoundIsSignalled [

	| error |
	error := self errorFromAgent: {
			         ('code' -> -32002).
			         ('message' -> 'Session not found').
			         ('data' -> { ('sessionId' -> 'sess-001') } asDictionary) } asDictionary.
	self assert: error isSessionNotFound.
	self deny: error isInvalidParams
]

{ #category : 'tests - session options' }
ACP2SessionOptionsTest >> testAgentInvalidParamsIsSignalled [

	| error |
	error := self errorFromAgent: {
			         ('code' -> -32602).
			         ('message' -> 'cwd must be absolute') } asDictionary.
	self assert: error isInvalidParams.
	self deny: error isSessionNotFound
]
