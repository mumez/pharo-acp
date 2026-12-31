"
I implement the ACP (Agent Client Protocol) v2 method layer on top of a bidirectional JSON-RPC connection.

Responsibility:
- I provide typed methods for every ACP v2 client-to-agent request: initialize, newSession, listSessions, resumeSession, closeSession, deleteSession, prompt, cancel, setConfigOption, setSessionTitle, querySessionOptions, login, logout, authStatus, cancelToolCall, cancelTerminal
- I register server-side callback handlers for agent-initiated requests: session updates, permission requests, elicitation, and auth/status_update notifications
- I send auth/status only when the agent advertises capabilities.auth.status; otherwise (including before initialize) I signal ACP2RequestError invalidParams: without sending anything
- I remember the client capabilities sent in #initialize:, and reject elicitation requests for modes they do not advertise
- I reject a systemPrompt on session/new or session/resume that the agent did not advertise (session.systemPrompt and its mode), or whose content is empty or not text-only, before sending it
- I reject session/set_title when the agent does not advertise session.title, or sessionId or title is missing or not a string, before sending it
- I reject mcpServers on session/new or session/resume that repeat a server name, or use a stdio or http transport the agent did not advertise (session.mcp), before sending them; custom transports and command paths are left to the agent
- I reject additionalDirectories on session/new, session/resume or session/options that are not an array, or are not empty although the agent did not advertise session.additionalDirectories, before sending them; the paths are left to the agent
- I reject initial configOptions on session/new or session/resume, even an empty array, when the agent did not advertise session.options, and configOptions that are not an array, whose elements are not objects with string configId and type and a value key, or that repeat a configId, before sending them; unknown ids, unsupported types and values are left to the agent
- I send session/options only when the agent advertises session.options; cwd and sessionId are left to the agent
- I translate raw Dictionary results into typed ACP2DataTypes response objects
- I track, per sessionId, which tool calls and terminals currently advertise capabilities.cancel (and each subagent's capabilities) from session/update notifications, and reject tool_call/cancel or terminal/cancel for an item that does not, before sending it

Collaborators:
- ACP2Connection: my underlying JSON-RPC engine; I call #sendRequest:params: and #sendNotification:params: on it
- ACP2ClientHandler: I delegate incoming agent callbacks (sessionUpdate:, requestPermission:, authStatusUpdate:, ...) to it
- ACP2AuthStatus: what I answer from auth/status and pass to the handler for auth/status_update
- ACP2Request: I use it to construct method + params pairs for each ACP operation
- ACP2Constants (SharedPool): I reference ACP method name constants
- ACP2SessionState: one per session; I update it from session/update before delegating to the handler, and drop it (with its subagents' states) when closeSession: / deleteSession: succeeds

Public API and Key Messages:
- #initialize: - handshake with agent; stores ACP2InitializeResponse in agentInfo and the sent client capabilities in clientCapabilities
- #newSession: / #newSessionBy: - start a new agent session
- #prompt: / #promptBy: - send a prompt; returns once the agent's request handler completes (the turn's outcome arrives asynchronously via a session/update state_update notification)
- #cancel: / #cancelBy: - cancel the current prompt (notification, no response)
- #resumeSession: / #listSessions: / #logout: - remaining v2 session/auth lifecycle operations
- #login: / #loginBy: - authenticate with one of the agent's advertised authMethods
- #authStatus / #authStatus: - ask the agent whether the user is signed in (auth/status) and answer an ACP2AuthStatus; #authStatus: takes params with only _meta
- #setSessionTitle: / #setSessionTitleBy: - rename a session, open on this connection or not (e.g. found with session/list); answers ACP2SetSessionTitleResponse holding the agent's normalized title. Signals ACP2RequestError (invalidParams) without sending unless the agent advertises session.title and sessionId and title are strings; blank titles are sent as is. Never touches the tracked session state
- #setConfigOption: / #setConfigOptionBy: - change a session config option; returns the agent's complete updated option list
- #querySessionOptions: / #querySessionOptionsBy: - answer the config options a new session (no sessionId) or a resumed one would have, as ACP2SessionOptionsResponse, without setting up a session. The session need not be open on this connection, and the tracked session state is never touched. Signals ACP2RequestError (invalidParams) without sending unless the agent advertises session.options. Not retried automatically
- #cancelToolCall: / #cancelToolCallBy: - cancel one tool call; signals ACP2RequestError (invalidParams) without sending unless the tool call currently advertises capabilities.cancel
- #cancelTerminal: / #cancelTerminalBy: - stop the process of one terminal; signals ACP2RequestError (invalidParams) without sending unless the terminal currently advertises capabilities.cancel
- #canCancelToolCall:inSession: / #canCancelTerminal:inSession: / #canCancelSubagent:inSession: / #subagentCapabilitiesAt:inSession: - query the tracked session state
- #closeSession: / #closeSessionBy: - cancel in-flight work and free a session's resources; on success the tracked state of the session and of its subagents is dropped
- #deleteSession: / #deleteSessionBy: - remove a session from the agent's history; on success the tracked state of the session and of its subagents is dropped

Internal Representation:
- connection - the ACP2Connection used for transport
- handler - the ACP2ClientHandler that receives agent-initiated callbacks
- agentInfo - ACP2InitializeResponse cached from the initialize handshake
- clientCapabilities - ACP2ClientCapabilities sent in the initialize handshake (nothing advertised before it)
- sessionStates - Dictionary from sessionId to ACP2SessionState
- sessionStatesMutex - Mutex guarding sessionStates (the readLoop writes while user processes read)

Implementation Points:
- Each ""By:"" variant accepts a builder block for constructing typed params objects
- Handler registration happens at creation time via #registerHandlers
- I do not keep the latest auth status: each auth/status answer and auth/status_update goes to the caller or the handler, which keeps it if it needs to. auth/status_update is delivered whether or not the agent advertised auth.status
- Incoming session/update notifications are recorded in the state of their params' sessionId, then their 'update' payload is wrapped as ACP2SessionUpdate and passed to the handler
- The state mutex is never held across a request send; a cancel check and its send are therefore not atomic, and the agent may still answer -32602
- The gate fails closed: nothing is cancellable until a tool_call_update / terminal_update advertising cancel arrives, because session/new and session/resume responses carry no tool call or terminal state. Right after a resume, cancelling an item that is still running is rejected until the agent reports it again
- A cancel without sessionId or without the item id is rejected with its own message ('Tool call cancel requires sessionId', ...), apart from an item that does not advertise cancel
- A cancel rejected by my gate and an agent's own -32602 answer both signal ACP2RequestError with isInvalidParams (like the systemPrompt and mcpServers checks); the error alone does not tell whether the request was sent
"
Class {
	#name : 'ACP2ClientConnection',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'handler',
		'agentInfo',
		'clientCapabilities',
		'sessionStates',
		'sessionStatesMutex'
	],
	#pools : [
		'ACP2Constants'
	],
	#category : 'ACP2-Client',
	#package : 'ACP2-Client'
}

{ #category : 'instance creation' }
ACP2ClientConnection class >> on: aConnection handler: aHandler [

	^ self new
		  connection: aConnection;
		  handler: aHandler;
		  registerHandlers;
		  yourself
]

{ #category : 'accessing' }
ACP2ClientConnection >> agentInfo [

	^ agentInfo
]

{ #category : 'accessing' }
ACP2ClientConnection >> agentInfo: anObject [

	agentInfo := anObject
]

{ #category : 'api' }
ACP2ClientConnection >> authStatus [

	^ self authStatus: Dictionary new
]

{ #category : 'api' }
ACP2ClientConnection >> authStatus: aParamsOrDictionary [
	"Ask the agent for its authentication status (auth/status). aParamsOrDictionary carries only _meta.
	Signal ACP2RequestError invalidParams: without sending anything unless the agent advertised auth.status."

	| request result |
	self ensureAuthStatusSupported.
	request := ACP2Request authStatus: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	^ ACP2AuthStatus fromDictionary: result
]

{ #category : 'api' }
ACP2ClientConnection >> cancel: aParamsOrDictionary [

	| request |
	request := ACP2Request cancel: aParamsOrDictionary.
	^ self connection sendNotification: request method params: request params
]

{ #category : 'api - builder' }
ACP2ClientConnection >> cancelBy: aBlock [

	^ self cancel: (ACP2CancelParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> cancelTerminal: aParamsOrDictionary [
	"Stop a terminal's process (terminal/cancel). Signal ACP2RequestError invalidParams: without sending
	anything unless the terminal currently advertises capabilities.cancel in its session's
	terminal_update patches (see #canCancelTerminal:inSession:). The response only means the agent
	accepted the cancellation; the terminal_update that sets exitStatus confirms it."

	| request |
	request := ACP2Request cancelTerminal: aParamsOrDictionary.
	self
		ensureCancellable: request params
		idKey: 'terminalId'
		label: 'Terminal'
		check: [ :id :sessionId | self canCancelTerminal: id inSession: sessionId ].
	^ self connection sendRequest: request method params: request params
]

{ #category : 'api - builder' }
ACP2ClientConnection >> cancelTerminalBy: aBlock [

	^ self cancelTerminal: (ACP2CancelTerminalParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> cancelToolCall: aParamsOrDictionary [
	"Cancel one tool call (tool_call/cancel). Signal ACP2RequestError invalidParams: without sending
	anything unless the tool call currently advertises capabilities.cancel in its session's
	tool_call_update patches (see #canCancelToolCall:inSession:). The response only means the agent
	accepted the cancellation; a tool_call_update to a final status confirms it."

	| request |
	request := ACP2Request cancelToolCall: aParamsOrDictionary.
	self
		ensureCancellable: request params
		idKey: 'toolCallId'
		label: 'Tool call'
		check: [ :id :sessionId | self canCancelToolCall: id inSession: sessionId ].
	^ self connection sendRequest: request method params: request params
]

{ #category : 'api - builder' }
ACP2ClientConnection >> cancelToolCallBy: aBlock [

	^ self cancelToolCall: (ACP2CancelToolCallParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> closeSession: aParamsOrDictionary [
	"Drop the session's tracked state only when the agent answers successfully."

	| request result |
	request := ACP2Request closeSession: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	self removeSessionState: (request params at: 'sessionId' ifAbsent: [ nil ]).
	^ result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> closeSessionBy: aBlock [

	^ self closeSession: (ACP2CloseSessionParams buildBy: aBlock)
]

{ #category : 'accessing' }
ACP2ClientConnection >> clientCapabilities [

	^ clientCapabilities ifNil: [ clientCapabilities := ACP2ClientCapabilities new ]
]

{ #category : 'accessing' }
ACP2ClientConnection >> clientCapabilities: anACPClientCapabilities [

	clientCapabilities := anACPClientCapabilities
]

{ #category : 'accessing' }
ACP2ClientConnection >> connection [

	^ connection
]

{ #category : 'accessing' }
ACP2ClientConnection >> connection: anObject [

	connection := anObject
]

{ #category : 'api' }
ACP2ClientConnection >> deleteSession: aParamsOrDictionary [
	"Drop the session's tracked state only when the agent answers successfully."

	| request result |
	request := ACP2Request deleteSession: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	self removeSessionState: (request params at: 'sessionId' ifAbsent: [ nil ]).
	^ result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> deleteSessionBy: aBlock [

	^ self deleteSession: (ACP2DeleteSessionParams buildBy: aBlock)
]

{ #category : 'accessing' }
ACP2ClientConnection >> handler [

	^ handler
]

{ #category : 'accessing' }
ACP2ClientConnection >> handler: anObject [

	handler := anObject
]

{ #category : 'api' }
ACP2ClientConnection >> initialize: aParamsOrDictionary [

	| request result |
	request := ACP2Request initialize: aParamsOrDictionary.
	self clientCapabilities: (ACP2ClientCapabilities fromDictionary:
			 ((request params at: 'capabilities' ifAbsent: [ nil ]) ifNil: [ Dictionary new ]) copy).
	result := self connection sendRequest: request method params: request params.
	self agentInfo: (ACP2InitializeResponse fromDictionary: result).
	^ self agentInfo
]

{ #category : 'api - builder' }
ACP2ClientConnection >> initializeBy: aBlock [

	^ self initialize: (ACP2InitializeParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> listSessions: aParamsOrDictionary [

	| request result |
	request := ACP2Request listSessions: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	^ ACP2ListSessionsResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> listSessionsBy: aBlock [

	^ self listSessions: (ACP2ListSessionsParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> login: aParamsOrDictionary [

	| request |
	request := ACP2Request login: aParamsOrDictionary.
	^ self connection sendRequest: request method params: request params
]

{ #category : 'api - builder' }
ACP2ClientConnection >> loginBy: aBlock [

	^ self login: (ACP2AuthLoginParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> logout: aParamsOrDictionary [

	| request |
	request := ACP2Request logout: aParamsOrDictionary.
	^ self connection sendRequest: request method params: request params
]

{ #category : 'api' }
ACP2ClientConnection >> newSession: aParamsOrDictionary [

	| request result |
	request := ACP2Request newSession: aParamsOrDictionary.
	self validateForSessionRequest: request params.
	result := self connection sendRequest: request method params: request params.
	^ ACP2SessionSetupResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> newSessionBy: aBlock [

	^ self newSession: (ACP2SessionParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> prompt: aParamsOrDictionary [

	| request result |
	request := ACP2Request prompt: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	^ ACP2PromptResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> promptBy: aBlock [

	^ self prompt: (ACP2PromptParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> querySessionOptions: aParamsOrDictionary [
	"Ask the agent which config options a session would have (session/options) and answer an
	ACP2SessionOptionsResponse: a snapshot, which the setup response overrides. Without sessionId, for a
	new session; with one, for session/resume with the same cwd and additionalDirectories. The session need
	not be open on this connection. Signal ACP2RequestError invalidParams: without sending anything unless the
	agent advertises session.options and additionalDirectories pass #validateAdditionalDirectoriesIn:.
	The agent may start processes to answer, so do not call this periodically."

	| request result |
	self ensureOptionsSupported.
	request := ACP2Request querySessionOptions: aParamsOrDictionary.
	self validateAdditionalDirectoriesIn: request params.
	result := self connection sendRequest: request method params: request params.
	^ ACP2SessionOptionsResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> querySessionOptionsBy: aBlock [

	^ self querySessionOptions: (ACP2SessionOptionsParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> resumeSession: aParamsOrDictionary [

	| request result |
	request := ACP2Request resumeSession: aParamsOrDictionary.
	self validateForSessionRequest: request params.
	result := self connection sendRequest: request method params: request params.
	^ ACP2SessionSetupResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> resumeSessionBy: aBlock [

	^ self resumeSession: (ACP2SessionResumeParams buildBy: aBlock)
]

{ #category : 'api' }
ACP2ClientConnection >> setConfigOption: aParamsOrDictionary [

	| request result |
	request := ACP2Request setConfigOption: aParamsOrDictionary.
	result := self connection sendRequest: request method params: request params.
	^ ACP2SetSessionConfigOptionResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> setConfigOptionBy: aBlock [

	^ self setConfigOption: (ACP2SetSessionConfigOptionParams buildBy: aBlock)
]

{ #category : 'private' }
ACP2ClientConnection >> handleCreateElicitation: aDictionary [
	"Reject form/url requests for modes the client did not advertise, and form requests
	 without a valid requestedSchema (-32602); pass other requests to the handler."

	| request |
	request := ACP2CreateElicitation fromDictionary: aDictionary.
	(self isElicitationModeAllowed: request) ifFalse: [
		^ (ACP2RequestError invalidParams:
			   'Elicitation mode not advertised by the client: ' , request mode printString) signal ].
	(request isForm and: [
		 request requestedSchema isNil or: [ request requestedSchema isValid not ] ])
		ifTrue: [
			^ (ACP2RequestError invalidParams:
				   'Elicitation requestedSchema must have type ''object'' and properties')
				  signal ].
	^ (self handler createElicitation: request) asDictionary
]

{ #category : 'private' }
ACP2ClientConnection >> isElicitationModeAllowed: anACPCreateElicitation [
	"Form and URL modes must have been advertised; other (custom) modes are left to the handler."

	anACPCreateElicitation isForm ifTrue: [
		^ self clientCapabilities elicitation isFormSupported ].
	anACPCreateElicitation isUrl ifTrue: [
		^ self clientCapabilities elicitation isUrlSupported ].
	^ true
]

{ #category : 'accessing' }
ACP2ClientConnection >> agentCapabilities [
	"Capabilities the agent advertised in the initialize response (empty before initialize)."

	^ self agentInfo
		  ifNil: [ ACP2AgentCapabilities new ]
		  ifNotNil: [ :info | info capabilities ]
]

{ #category : 'private' }
ACP2ClientConnection >> isMcpTransportAllowed: aType [
	"stdio and http must have been advertised; other (custom) transports are left to the agent."

	aType = 'stdio' ifTrue: [ ^ self agentCapabilities isStdioMcpServersSupported ].
	aType = 'http' ifTrue: [ ^ self agentCapabilities isHttpMcpServersSupported ].
	^ true
]

{ #category : 'private' }
ACP2ClientConnection >> ensureAuthStatusSupported [
	"Clients MUST NOT send auth/status unless the agent advertised auth.status (nothing is advertised before initialize)."

	self agentCapabilities isAuthStatusSupported ifTrue: [ ^ self ].
	(ACP2RequestError invalidParams: 'Auth status not advertised by the agent') signal
]

{ #category : 'private' }
ACP2ClientConnection >> validateAdditionalDirectoriesIn: aParamsDictionary [
	"Reject (-32602) additionalDirectories the agent cannot accept, before sending session/new,
	session/resume or session/options: they must be an array, and the agent must advertise session.additionalDirectories
	unless it is empty. Whether each path is acceptable is left to the agent."

	| directories |
	directories := aParamsDictionary at: 'additionalDirectories' ifAbsent: [ nil ].
	directories ifNil: [ ^ self ].
	directories isArray ifFalse: [
		^ (ACP2RequestError invalidParams: 'Additional directories must be an array') signal ].
	(directories isEmpty or: [ self agentCapabilities isAdditionalDirectoriesSupported ]) ifFalse: [
		^ (ACP2RequestError invalidParams:
			   'Additional directories not advertised by the agent') signal ]
]

{ #category : 'private' }
ACP2ClientConnection >> ensureOptionsSupported [
	"Clients MUST NOT send session/options unless the agent advertised session.options (nothing is advertised before initialize)."

	self agentCapabilities isOptionsSupported ifTrue: [ ^ self ].
	(ACP2RequestError invalidParams: 'Session options not advertised by the agent') signal
]

{ #category : 'private' }
ACP2ClientConnection >> validateConfigOption: anOptionDictionary seenIds: aSet [
	"Signal for an element that is not an object with string configId and type and a value key,
	or whose configId is already in aSet; otherwise remember the configId."

	| configId |
	anOptionDictionary isDictionary ifFalse: [
		^ self signalInvalidConfigOption: 'must be an object' ].
	configId := anOptionDictionary at: 'configId' ifAbsent: [ nil ].
	configId isString ifFalse: [
		^ self signalInvalidConfigOption: 'configId must be a string' ].
	(anOptionDictionary at: 'type' ifAbsent: [ nil ]) isString ifFalse: [
		^ self signalInvalidConfigOption: 'type must be a string' ].
	(anOptionDictionary includesKey: 'value') ifFalse: [
		^ self signalInvalidConfigOption: 'value is required' ].
	(aSet includes: configId) ifTrue: [
		^ (ACP2RequestError
			   invalidParams: 'Duplicate session config option ' , configId
			   data: { ('configId' -> configId) } asDictionary) signal ].
	aSet add: configId
]

{ #category : 'private' }
ACP2ClientConnection >> signalInvalidConfigOption: aProblemString [
	"Signal invalidParams for a malformed session config option, e.g. 'value is required'."

	^ (ACP2RequestError invalidParams: 'Session config option ' , aProblemString) signal
]

{ #category : 'private' }
ACP2ClientConnection >> validateConfigOptionsIn: aParamsDictionary [
	"Reject (-32602) initial configOptions the agent cannot accept, before sending session/new or session/resume:
	the agent must advertise session.options (even for an empty array, as the field itself must not be sent),
	the value must be an array, each element an object with string configId and type and a value key, and
	configIds must be unique. Unknown ids, unsupported types and mismatched values are left to the agent.
	A Dictionary argument is sent as it is, so its elements must be Dictionaries (as for mcpServers);
	an ACP2InitialConfigOption element is converted only when it comes in a params object."

	| options seenIds |
	(aParamsDictionary includesKey: 'configOptions') ifFalse: [ ^ self ].
	self agentCapabilities isOptionsSupported ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session config options not advertised by the agent')
			  signal ].
	options := aParamsDictionary at: 'configOptions'.
	options isArray ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session config options must be an array') signal ].
	seenIds := Set new.
	options do: [ :each | self validateConfigOption: each seenIds: seenIds ]
]

{ #category : 'private' }
ACP2ClientConnection >> validateForSessionRequest: aParamsDictionary [
	"Reject (-32602) params the agent cannot accept, before sending session/new or session/resume."

	self validateSystemPromptIn: aParamsDictionary.
	self validateMcpServersIn: aParamsDictionary.
	self validateAdditionalDirectoriesIn: aParamsDictionary.
	self validateConfigOptionsIn: aParamsDictionary
]

{ #category : 'private' }
ACP2ClientConnection >> validateMcpServer: aServerDictionary seenNames: aSet [
	"Signal for a name already in aSet or an unadvertised transport; otherwise remember the name."

	| name type |
	aServerDictionary isDictionary ifFalse: [
		^ (ACP2RequestError invalidParams: 'MCP server must be an object') signal ].
	name := aServerDictionary at: 'name' ifAbsent: [ nil ].
	name isString ifTrue: [
		(aSet includes: name) ifTrue: [
			^ (ACP2RequestError
				   invalidParams: 'Duplicate MCP server name ' , name
				   data: { ('name' -> name) } asDictionary) signal ].
		aSet add: name ].
	type := aServerDictionary at: 'type' ifAbsent: [ nil ].
	(self isMcpTransportAllowed: type) ifFalse: [
		^ (ACP2RequestError
			   invalidParams: 'Unsupported MCP server transport ' , type
			   data: { ('type' -> type) } asDictionary) signal ]
]

{ #category : 'private' }
ACP2ClientConnection >> validateMcpServersIn: aParamsDictionary [
	"Reject (-32602) mcpServers the agent cannot accept, before sending session/new or session/resume:
	names must be unique, and the agent must advertise each stdio or http transport in session.mcp."

	| servers seenNames |
	servers := aParamsDictionary at: 'mcpServers' ifAbsent: [ nil ].
	servers ifNil: [ ^ self ].
	servers isArray ifFalse: [
		^ (ACP2RequestError invalidParams: 'MCP servers must be an array') signal ].
	seenNames := Set new.
	servers do: [ :each | self validateMcpServer: each seenNames: seenNames ]
]

{ #category : 'private' }
ACP2ClientConnection >> validateSystemPromptIn: aParamsDictionary [
	"Reject (-32602) a systemPrompt the agent cannot accept, before sending session/new or session/resume:
	the agent must advertise session.systemPrompt and the mode, and content must be non-empty text blocks."

	| raw systemPrompt capabilities |
	raw := aParamsDictionary at: 'systemPrompt' ifAbsent: [ ^ self ].
	raw ifNil: [ ^ self ].
	raw isDictionary ifFalse: [
		^ (ACP2RequestError invalidParams: 'System prompt must be an object')
			  signal ].
	systemPrompt := ACP2SystemPrompt fromDictionary: raw.
	capabilities := self agentCapabilities systemPromptCapabilities.
	capabilities ifNil: [
		^ (ACP2RequestError invalidParams:
			   'System prompt not advertised by the agent') signal ].
	systemPrompt mode isString ifFalse: [
		^ (ACP2RequestError invalidParams: 'System prompt mode is required')
			  signal ].
	(capabilities isModeSupported: systemPrompt mode) ifFalse: [
		^ (ACP2RequestError invalidParams:
			   'System prompt mode not advertised by the agent: '
			   , systemPrompt mode printString) signal ].
	systemPrompt content ifEmpty: [
		^ (ACP2RequestError invalidParams: 'System prompt content must not be empty')
			  signal ].
	systemPrompt hasOnlyTextContent ifFalse: [
		^ (ACP2RequestError invalidParams:
			   'System prompt content must contain only text blocks') signal ]
]

{ #category : 'initialization' }
ACP2ClientConnection >> registerElicitationHandlers [

	| processor |
	processor := self connection messageProcessor.

	processor addHandler: (JRPCBlockHandler
			 methodName: ACP2MethodElicitationCreate
			 block: [ :params | self handleCreateElicitation: params ]).

	processor addHandler: (JRPCBlockHandler
			 methodName: ACP2MethodElicitationComplete
			 block: [ :params | self handler completeElicitation: (ACP2CompleteElicitation fromDictionary: params) ])
]

{ #category : 'initialization' }
ACP2ClientConnection >> registerHandlers [

	self registerSessionHandlers.
	self registerElicitationHandlers.
	self registerAuthHandlers
]

{ #category : 'initialization' }
ACP2ClientConnection >> registerAuthHandlers [

	self connection messageProcessor addHandler: (JRPCBlockHandler
			 methodName: ACP2MethodAuthStatusUpdate
			 block: [ :params | self handler authStatusUpdate: (ACP2AuthStatus fromDictionary: params) ])
]

{ #category : 'initialization' }
ACP2ClientConnection >> registerSessionHandlers [

	| processor |
	processor := self connection messageProcessor.

	processor addHandler: (JRPCBlockHandler
			 methodName: ACP2MethodSessionUpdate
			 block: [ :params | self handleSessionUpdate: params ]).

	processor addHandler: (JRPCBlockHandler
			 methodName: ACP2MethodRequestPermission
			 block: [ :params | (self handler requestPermission: (ACP2RequestPermission fromDictionary: params)) asDictionary ])
]

{ #category : 'testing' }
ACP2ClientConnection >> canCancelSubagent: aChildSessionId inSession: aSessionId [

	^ self
		  withSessionState: aSessionId
		  do: [ :state | state canCancelSubagent: aChildSessionId ]
		  ifAbsent: [ false ]
]

{ #category : 'testing' }
ACP2ClientConnection >> canCancelTerminal: aTerminalId inSession: aSessionId [

	^ self
		  withSessionState: aSessionId
		  do: [ :state | state canCancelTerminal: aTerminalId ]
		  ifAbsent: [ false ]
]

{ #category : 'testing' }
ACP2ClientConnection >> canCancelToolCall: aToolCallId inSession: aSessionId [

	^ self
		  withSessionState: aSessionId
		  do: [ :state | state canCancelToolCall: aToolCallId ]
		  ifAbsent: [ false ]
]

{ #category : 'private' }
ACP2ClientConnection >> ensureCancellable: aParamsDictionary idKey: aKey label: aString check: aBlock [
	"Signal ACP2RequestError invalidParams: unless aBlock, given the item id and sessionId, answers true."

	| id sessionId |
	id := aParamsDictionary at: aKey ifAbsent: [ nil ].
	sessionId := aParamsDictionary at: 'sessionId' ifAbsent: [ nil ].
	sessionId ifNil: [ ^ self signalCancelOf: aString requires: 'sessionId' ].
	id ifNil: [ ^ self signalCancelOf: aString requires: aKey ].
	(aBlock value: id value: sessionId) ifTrue: [ ^ self ].
	(ACP2RequestError invalidParams:
		 ('{1} does not advertise cancel: {2} in session {3}' format: {
				  aString.
				  id printString.
				  sessionId printString })) signal
]

{ #category : 'private' }
ACP2ClientConnection >> signalCancelOf: aLabel requires: aKey [
	"A missing params field is reported apart from an item that does not advertise cancel."

	^ (ACP2RequestError invalidParams:
		   ('{1} cancel requires {2}' format: {
				    aLabel.
				    aKey })) signal
]

{ #category : 'private' }
ACP2ClientConnection >> handleSessionUpdate: aParamsDictionary [
	"Record the update in its session's state, then delegate it, so that a handler reacting
	to the update already sees the new cancel capabilities."

	| update |
	update := ACP2SessionUpdate fromDictionary: (aParamsDictionary at: 'update').
	self recordUpdate: update inSession: (aParamsDictionary at: 'sessionId' ifAbsent: [ nil ]).
	^ self handler sessionUpdate: update
]

{ #category : 'testing' }
ACP2ClientConnection >> hasSessionState: aSessionId [

	^ self sessionStatesMutex critical: [ self sessionStates includesKey: aSessionId ]
]

{ #category : 'initialization' }
ACP2ClientConnection >> initialize [

	super initialize.
	sessionStates := Dictionary new.
	sessionStatesMutex := Mutex new
]

{ #category : 'private' }
ACP2ClientConnection >> recordUpdate: anACP2SessionUpdate inSession: aSessionId [
	"Update kinds that cannot change a state skip the mutex; empty states are pruned."

	aSessionId ifNil: [ ^ self ].
	(ACP2SessionState tracks: anACP2SessionUpdate) ifFalse: [ ^ self ].
	self sessionStatesMutex critical: [
		| state |
		state := self sessionStates
			         at: aSessionId
			         ifAbsent: [ ACP2SessionState sessionId: aSessionId ].
		state applyUpdate: anACP2SessionUpdate.
		state isEmpty
			ifTrue: [ self sessionStates removeKey: aSessionId ifAbsent: [  ] ]
			ifFalse: [ self sessionStates at: aSessionId put: state ] ]
]

{ #category : 'private' }
ACP2ClientConnection >> removeSessionState: aSessionId [
	"Also drop the states of its subagents (child sessions), recursively."

	self sessionStatesMutex critical: [ self removeSessionStateTree: aSessionId ]
]

{ #category : 'private' }
ACP2ClientConnection >> removeSessionStateTree: aSessionId [
	"The caller holds sessionStatesMutex. Removing before recursing also stops on a cycle."

	| state |
	state := self sessionStates removeKey: aSessionId ifAbsent: [ ^ self ].
	state subagentSessionIds do: [ :childId | self removeSessionStateTree: childId ]
]

{ #category : 'accessing' }
ACP2ClientConnection >> subagentCapabilitiesAt: aChildSessionId inSession: aSessionId [
	"Answer a copy, so the caller never holds a Dictionary that the readLoop replaces."

	^ self
		  withSessionState: aSessionId
		  do: [ :state | (state subagentCapabilitiesAt: aChildSessionId) copy ]
		  ifAbsent: [ nil ]
]

{ #category : 'private' }
ACP2ClientConnection >> withSessionState: aSessionId do: aBlock ifAbsent: absentBlock [
	"The only reader path: every read of a state happens inside sessionStatesMutex."

	^ self sessionStatesMutex critical: [
		  (self sessionStates at: aSessionId ifAbsent: [ nil ])
			  ifNil: absentBlock
			  ifNotNil: aBlock ]
]

{ #category : 'accessing' }
ACP2ClientConnection >> sessionStates [

	^ sessionStates
]

{ #category : 'accessing' }
ACP2ClientConnection >> sessionStatesMutex [

	^ sessionStatesMutex
]

{ #category : 'api' }
ACP2ClientConnection >> setSessionTitle: aParamsOrDictionary [
	"Rename a session (session/set_title) and answer the agent's stored title as
	ACP2SetSessionTitleResponse. The session need not be open on this connection.
	Signal ACP2RequestError invalidParams: without sending anything unless the agent advertises
	session.title and sessionId and title are strings (see #validateSetSessionTitle:)."

	| request result |
	request := ACP2Request setSessionTitle: aParamsOrDictionary.
	self validateSetSessionTitle: request params.
	result := self connection sendRequest: request method params: request params.
	^ ACP2SetSessionTitleResponse fromDictionary: result
]

{ #category : 'api - builder' }
ACP2ClientConnection >> setSessionTitleBy: aBlock [

	^ self setSessionTitle: (ACP2SetSessionTitleParams buildBy: aBlock)
]

{ #category : 'private' }
ACP2ClientConnection >> validateSetSessionTitle: aParamsDictionary [
	"Reject (-32602) a session/set_title the agent cannot accept, before sending it: the agent must
	advertise session.title, and sessionId and title must be strings. Empty or blank titles are left
	to the agent, which normalizes and may reject them."

	self agentCapabilities isTitleSupported ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session title not advertised by the agent') signal ].
	(aParamsDictionary at: 'sessionId' ifAbsent: [ nil ]) isString ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session title sessionId must be a string') signal ].
	(aParamsDictionary at: 'title' ifAbsent: [ nil ]) isString ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session title title must be a string') signal ]
]
