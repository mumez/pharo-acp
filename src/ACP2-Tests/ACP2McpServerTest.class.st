"
I test MCP server configuration support (ACP v2 `mcpServers` on session/new and session/resume).

Responsibility:
- I verify ACP2McpServer always sends its transport type and fills the defaults of that transport
- I verify ACP2SessionParams and ACP2SessionResumeParams encode and decode mcpServers
- I verify ACP2ClientConnection rejects duplicate server names and unadvertised stdio / http transports before sending, and leaves everything else to the agent

Collaborators:
- ACP2ClientConnection, ACP2Connection, ACP2TestTransport, ACP2MockHandler
"
Class {
	#name : 'ACP2McpServerTest',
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
ACP2McpServerTest >> agentAdvertisesMcpTransports: aCollection [

	| mcp |
	mcp := Dictionary new.
	aCollection do: [ :each | mcp at: each put: Dictionary new ].
	clientConnection agentInfo: (ACP2InitializeResponse fromDictionary: {
				 ('protocolVersion' -> 2).
				 ('capabilities'
				  -> { ('session' -> { ('mcp' -> mcp) } asDictionary) } asDictionary) }
				 asDictionary)
]

{ #category : 'helpers' }
ACP2McpServerTest >> assertRejected: aBlock message: aString data: expectedData [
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
	self assert: error code equals: -32602.
	self assert: error messageText equals: aString.
	self assert: error data equals: expectedData.
	"Closing puts nil after any sent message, so reading nil first means nothing was sent."
	connection close.
	self assert: agentTransport readMessage isNil
]

{ #category : 'helpers' }
ACP2McpServerTest >> httpServerNamed: aString [

	^ ACP2McpServer buildBy: [ :server |
		  server
			  name: aString;
			  type: 'http';
			  url: 'https://example.com/mcp' ]
]

{ #category : 'helpers' }
ACP2McpServerTest >> newSessionParamsWith: serverDictionaries [
	"Raw params, as a caller may pass them without the typed classes."

	^ {
		  ('cwd' -> '/tmp').
		  ('mcpServers' -> serverDictionaries) } asDictionary
]

{ #category : 'helpers' }
ACP2McpServerTest >> paramsClasses [

	^ {
		  ACP2SessionParams.
		  ACP2SessionResumeParams }
]

{ #category : 'helpers' }
ACP2McpServerTest >> requestSentBy: aBlock [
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

{ #category : 'helpers' }
ACP2McpServerTest >> stdioServerNamed: aString [

	^ ACP2McpServer buildBy: [ :server |
		  server
			  name: aString;
			  command: '/usr/bin/mcp-server' ]
]

{ #category : 'running' }
ACP2McpServerTest >> setUp [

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
ACP2McpServerTest >> tearDown [

	connection ifNotNil: [ :c | c close ].
	super tearDown
]

{ #category : 'tests - data types' }
ACP2McpServerTest >> testCustomTypeGetsNoTransportDefaults [

	self
		assert: (ACP2McpServer buildBy: [ :server |
				 server
					 name: 'custom';
					 type: '_custom' ]) asDictionary
		equals: {
				('name' -> 'custom').
				('type' -> '_custom') } asDictionary
]

{ #category : 'tests - data types' }
ACP2McpServerTest >> testExplicitStdioGetsStdioDefaults [

	self
		assert: (ACP2McpServer buildBy: [ :server |
				 server
					 name: 'files';
					 type: 'stdio' ]) asDictionary
		equals: {
				('name' -> 'files').
				('type' -> 'stdio').
				('command' -> '').
				('args' -> #(  )).
				('env' -> #(  )) } asDictionary
]

{ #category : 'tests - data types' }
ACP2McpServerTest >> testMissingOrNilTypeIsSentAsStdio [

	| expected |
	expected := {
		            ('name' -> 'files').
		            ('type' -> 'stdio').
		            ('command' -> '/usr/bin/mcp-server').
		            ('args' -> #(  )).
		            ('env' -> #(  )) } asDictionary.
	self assert: (self stdioServerNamed: 'files') asDictionary equals: expected.
	self
		assert: ((self stdioServerNamed: 'files')
				 type: nil;
				 yourself) asDictionary
		equals: expected
]

{ #category : 'tests - session params' }
ACP2McpServerTest >> testSessionParamsAddMcpServers [

	self paramsClasses do: [ :each |
		| params |
		params := each buildBy: [ :p |
			          p addMcpServer: (self httpServerNamed: 'docs').
			          p addMcpServerBy: [ :server |
				          server
					          name: 'files';
					          command: '/usr/bin/mcp-server' ] ].
		self
			assert: (params mcpServers collect: [ :server | server name ])
			equals: #( 'docs' 'files' ) ]
]

{ #category : 'tests - session params' }
ACP2McpServerTest >> testSessionParamsConvertDictionariesToMcpServers [

	self paramsClasses do: [ :each |
		| raw assigned decoded |
		raw := { (self httpServerNamed: 'docs') asDictionary }.
		assigned := each buildBy: [ :p | p mcpServers: raw ].
		decoded := each fromDictionary: { ('mcpServers' -> raw) } asDictionary.
		{ assigned. decoded } do: [ :params |
			self assert: params mcpServers first class equals: ACP2McpServer.
			self assert: params mcpServers first url equals: 'https://example.com/mcp'.
			self assert: (params asDictionary at: 'mcpServers') equals: raw ] ]
]

{ #category : 'tests - session params' }
ACP2McpServerTest >> testSessionParamsOmitUnsetMcpServers [
	"mcpServers is optional in v2; reading it must not add it either."

	self paramsClasses do: [ :each |
		| params |
		params := each new.
		self assert: params mcpServers isEmpty.
		self deny: (params asDictionary includesKey: 'mcpServers') ]
]

{ #category : 'tests - session params' }
ACP2McpServerTest >> testSessionParamsSerializeNestedMcpServers [

	self paramsClasses do: [ :each |
		| servers |
		servers := (each buildBy: [ :p |
			            p addMcpServer: ((self stdioServerNamed: 'files')
					             addEnvNamed: 'TOKEN' value: 'abc';
					             yourself).
			            p addMcpServer: ((self httpServerNamed: 'docs')
					             addHeaderNamed: 'X-Key' value: 'def';
					             yourself) ]) asDictionary at: 'mcpServers'.
		self assert: (servers first at: 'type') equals: 'stdio'.
		self assert: (servers first at: 'env') equals: { {
				 ('name' -> 'TOKEN').
				 ('value' -> 'abc') } asDictionary }.
		self assert: (servers second at: 'headers') equals: { {
				 ('name' -> 'X-Key').
				 ('value' -> 'def') } asDictionary } ]
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsDuplicateNames [

	self agentAdvertisesMcpTransports: #( 'stdio' 'http' ).
	self
		assertRejected: [
			clientConnection newSessionBy: [ :p |
				p cwd: '/tmp'.
				p addMcpServer: (self stdioServerNamed: 'docs').
				p addMcpServer: (self httpServerNamed: 'docs') ] ]
		message: 'Duplicate MCP server name docs'
		data: { ('name' -> 'docs') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsDuplicateNamesOfCustomTypes [

	| custom |
	custom := {
		          ('name' -> 'custom').
		          ('type' -> '_custom') } asDictionary.
	self
		assertRejected: [
			clientConnection newSession: (self newSessionParamsWith: {
						 custom.
						 custom copy }) ]
		message: 'Duplicate MCP server name custom'
		data: { ('name' -> 'custom') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsNonArrayMcpServers [

	self
		assertRejected: [
			clientConnection newSession: (self newSessionParamsWith: 'files') ]
		message: 'MCP servers must be an array'
		data: nil
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsOrderedCollectionMcpServers [

	self
		assertRejected: [
			clientConnection newSession:
				(self newSessionParamsWith: OrderedCollection new) ]
		message: 'MCP servers must be an array'
		data: nil
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsNonObjectMcpServer [

	self
		assertRejected: [
			clientConnection newSession: (self newSessionParamsWith: #( 'files' )) ]
		message: 'MCP server must be an object'
		data: nil
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsStdioBeforeInitialize [

	self
		assertRejected: [
			clientConnection newSessionBy: [ :p |
				p cwd: '/tmp'.
				p addMcpServer: (self stdioServerNamed: 'files') ] ]
		message: 'Unsupported MCP server transport stdio'
		data: { ('type' -> 'stdio') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsUnadvertisedHttp [

	self agentAdvertisesMcpTransports: #( 'stdio' ).
	self
		assertRejected: [
			clientConnection newSessionBy: [ :p |
				p cwd: '/tmp'.
				p addMcpServer: (self stdioServerNamed: 'files').
				p addMcpServer: (self httpServerNamed: 'docs') ] ]
		message: 'Unsupported MCP server transport http'
		data: { ('type' -> 'http') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionRejectsUnadvertisedStdioInRawParams [

	self agentAdvertisesMcpTransports: #( 'http' ).
	self
		assertRejected: [
			clientConnection newSession: (self newSessionParamsWith:
					 { (self stdioServerNamed: 'files') asDictionary }) ]
		message: 'Unsupported MCP server transport stdio'
		data: { ('type' -> 'stdio') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionSendsAdvertisedTransports [

	| request servers |
	self agentAdvertisesMcpTransports: #( 'stdio' 'http' ).
	request := self requestSentBy: [
		           clientConnection newSessionBy: [ :p |
			           p cwd: '/tmp'.
			           p addMcpServer: (self stdioServerNamed: 'files').
			           p addMcpServer: (self httpServerNamed: 'docs') ] ].
	servers := (request at: 'params') at: 'mcpServers'.
	self assert: (request at: 'method') equals: 'session/new'.
	self
		assert: (servers collect: [ :each | each at: 'type' ]) asArray
		equals: #( 'stdio' 'http' )
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionSendsCustomTypeWithoutCapability [

	| request |
	request := self requestSentBy: [
		           clientConnection newSessionBy: [ :p |
			           p cwd: '/tmp'.
			           p addMcpServerBy: [ :server |
				           server
					           name: 'custom';
					           type: '_custom' ] ] ].
	self
		assert: (((request at: 'params') at: 'mcpServers') first at: 'type')
		equals: '_custom'
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionSendsEmptyOrNullMcpServers [

	{ #(  ). nil } do: [ :each |
		| request |
		request := self requestSentBy: [
			           clientConnection newSession: (self newSessionParamsWith: each) ].
		self assert: ((request at: 'params') at: 'mcpServers') equals: each ]
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionSendsRawServerWithoutTypeUnchanged [
	"Only the typed classes fill in the type; raw params are left to the agent."

	| request server |
	server := {
		          ('name' -> 'files').
		          ('command' -> '/usr/bin/mcp-server') } asDictionary.
	request := self requestSentBy: [
		           clientConnection newSession:
			           (self newSessionParamsWith: { server copy }) ].
	self
		assert: ((request at: 'params') at: 'mcpServers') first
		equals: server
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testNewSessionSendsRelativeCommand [
	"The agent, not the client, decides whether a command path is acceptable."

	| request |
	self agentAdvertisesMcpTransports: #( 'stdio' ).
	request := self requestSentBy: [
		           clientConnection newSessionBy: [ :p |
			           p cwd: '/tmp'.
			           p addMcpServerBy: [ :server |
				           server
					           name: 'files';
					           command: 'npx' ] ] ].
	self
		assert: (((request at: 'params') at: 'mcpServers') first at: 'command')
		equals: 'npx'
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testResumeSessionRejectsDuplicateNames [

	self agentAdvertisesMcpTransports: #( 'stdio' ).
	self
		assertRejected: [
			clientConnection resumeSessionBy: [ :p |
				p sessionId: 'sess-001'.
				p cwd: '/tmp'.
				p addMcpServer: (self stdioServerNamed: 'files').
				p addMcpServer: (self stdioServerNamed: 'files') ] ]
		message: 'Duplicate MCP server name files'
		data: { ('name' -> 'files') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testResumeSessionRejectsUnadvertisedTransports [

	self agentAdvertisesMcpTransports: #(  ).
	self
		assertRejected: [
			clientConnection resumeSessionBy: [ :p |
				p sessionId: 'sess-001'.
				p cwd: '/tmp'.
				p addMcpServer: (self httpServerNamed: 'docs') ] ]
		message: 'Unsupported MCP server transport http'
		data: { ('type' -> 'http') } asDictionary
]

{ #category : 'tests - connection' }
ACP2McpServerTest >> testResumeSessionSendsAdvertisedTransport [

	| request |
	self agentAdvertisesMcpTransports: #( 'stdio' ).
	request := self requestSentBy: [
		           clientConnection resumeSessionBy: [ :p |
			           p sessionId: 'sess-001'.
			           p cwd: '/tmp'.
			           p addMcpServer: (self stdioServerNamed: 'files') ] ].
	self assert: (request at: 'method') equals: 'session/resume'.
	self
		assert: (((request at: 'params') at: 'mcpServers') first at: 'type')
		equals: 'stdio'
]
