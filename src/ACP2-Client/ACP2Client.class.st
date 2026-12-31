"
I am the user-facing facade for connecting to and communicating with an ACP-compatible coding agent.

Responsibility:
- I assemble and wire together all layers (ACP2ProcessLauncher, ACP2NdJsonTransport, ACP2Connection, ACP2ClientConnection) on #connect
- I delegate all ACP protocol calls (prompt, cancel, newSession, initialize) to my ACP2ClientConnection
- I manage the agent subprocess lifecycle: launch on connect, graceful shutdown on disconnect

Collaborators:
- ACP2ProcessLauncher: I configure and launch the agent subprocess
- ACP2NdJsonTransport: transport layer wrapping the subprocess pipes
- ACP2Connection: bidirectional JSON-RPC engine
- ACP2ClientConnection: ACP protocol methods layer
- ACP2ClientHandler: receives agent-initiated callbacks; defaults to ACP2TranscriptHandler

Public API and Key Messages:
- #connect - launch subprocess and start the read loop
- #disconnect - close connection and terminate subprocess
- #prompt: / #promptBy: - send a prompt to the agent (blocks caller; fork if used from UI)
- #newSession: / #newSessionBy: - start a new session
- #cancel: / #cancelBy: - cancel the current prompt
- #setConfigOption: / #setConfigOptionBy: - change a session config option
- #setSessionTitle: / #setSessionTitleBy: - rename a session (it need not be the active one); answers ACP2SetSessionTitleResponse holding the agent's normalized title. Requires #connect first. Rejected with ACP2RequestError (invalidParams) before sending unless the agent advertises session.title and sessionId and title are strings
- #querySessionOptions: / #querySessionOptionsBy: - answer the config options a new or resumed session would have (session/options) as ACP2SessionOptionsResponse, without setting up a session. Requires #connect first. Rejected with ACP2RequestError (invalidParams) before sending unless the agent advertises session.options
- #login: / #loginBy: - authenticate with an advertised auth method
- #authStatus / #authStatus: - answer the agent's ACP2AuthStatus (auth/status); rejected with ACP2RequestError (invalidParams) before sending unless the agent advertises auth.status
- #cancelToolCall: / #cancelToolCallBy: / #cancelTerminal: / #cancelTerminalBy: - cancel one tool call or terminal; rejected with ACP2RequestError (invalidParams) before sending unless it currently advertises capabilities.cancel
- #canCancelToolCall:inSession: / #canCancelTerminal:inSession: / #canCancelSubagent:inSession: - whether an item currently advertises capabilities.cancel (e.g. to enable a Cancel button); false before #connect
- #subagentCapabilitiesAt:inSession: - the latest capabilities of a subagent, or nil (also before #connect)
- #agentCommand:arguments: - configure the agent executable and its arguments
- #workingDirectory: - set the agent working directory
- #environmentAt:put: - add environment variables for the subprocess

Implementation Points:
- #connect is synchronous; call it from a forked process when used from a Pharo UI tool
- #handler defaults to ACP2TranscriptHandler if not set before connecting
- #initialize: and #initializeBy: perform the ACP handshake after connecting
"
Class {
	#name : 'ACP2Client',
	#superclass : 'Object',
	#instVars : [
		'clientConnection',
		'processLauncher',
		'connection',
		'transport',
		'handler'
	],
	#category : 'ACP2-Client',
	#package : 'ACP2-Client'
}

{ #category : 'accessing' }
ACP2Client >> agentCommand: command arguments: args [

	self processLauncher command: command.
	self processLauncher arguments: args
]

{ #category : 'api' }
ACP2Client >> cancel: aParamsOrDictionary [

	^ self clientConnection cancel: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> cancelBy: aBlock [

	^ self clientConnection cancelBy: aBlock
]

{ #category : 'api' }
ACP2Client >> cancelTerminal: aParamsOrDictionary [

	^ self clientConnection cancelTerminal: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> cancelTerminalBy: aBlock [

	^ self clientConnection cancelTerminalBy: aBlock
]

{ #category : 'api' }
ACP2Client >> cancelToolCall: aParamsOrDictionary [

	^ self clientConnection cancelToolCall: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> cancelToolCallBy: aBlock [

	^ self clientConnection cancelToolCallBy: aBlock
]

{ #category : 'api' }
ACP2Client >> closeSession: aParamsOrDictionary [

	^ self clientConnection closeSession: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> closeSessionBy: aBlock [

	^ self clientConnection closeSessionBy: aBlock
]

{ #category : 'accessing' }
ACP2Client >> clientConnection [

	^ clientConnection
]

{ #category : 'accessing' }
ACP2Client >> clientConnection: anObject [

	clientConnection := anObject
]

{ #category : 'lifecycle' }
ACP2Client >> connect [

	self processLauncher launch.
	self transport: (ACP2NdJsonTransport on: self processLauncher).
	self connection: (ACP2Connection on: self transport).
	self clientConnection: (ACP2ClientConnection on: self connection handler: self handler).
	self connection startReadLoop
]

{ #category : 'accessing' }
ACP2Client >> connection [

	^ connection
]

{ #category : 'accessing' }
ACP2Client >> connection: anObject [

	connection := anObject
]

{ #category : 'api' }
ACP2Client >> deleteSession: aParamsOrDictionary [

	^ self clientConnection deleteSession: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> deleteSessionBy: aBlock [

	^ self clientConnection deleteSessionBy: aBlock
]

{ #category : 'defaults' }
ACP2Client >> defaultHandler [

	^ ACP2TranscriptHandler new
]

{ #category : 'lifecycle' }
ACP2Client >> disconnect [

	self connection ifNotNil: [ :c | c close ].
	self processLauncher ifNotNil: [ :p | p terminate ]
]

{ #category : 'accessing' }
ACP2Client >> environmentAt: key put: value [

	self processLauncher envVariables at: key put: value
]

{ #category : 'accessing' }
ACP2Client >> handler [

	^ handler ifNil: [ handler := self defaultHandler ]
]

{ #category : 'accessing' }
ACP2Client >> handler: anObject [

	handler := anObject
]

{ #category : 'initialization' }
ACP2Client >> initialize [

	super initialize.
	processLauncher := ACP2ProcessLauncher new
]

{ #category : 'api' }
ACP2Client >> initialize: aParamsOrDictionary [

	^ self clientConnection initialize: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> initializeBy: aBlock [

	^ self clientConnection initializeBy: aBlock
]

{ #category : 'api' }
ACP2Client >> listSessions: aParamsOrDictionary [

	^ self clientConnection listSessions: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> listSessionsBy: aBlock [

	^ self clientConnection listSessionsBy: aBlock
]

{ #category : 'api' }
ACP2Client >> newSession: aParamsOrDictionary [

	^ self clientConnection newSession: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> newSessionBy: aBlock [

	^ self clientConnection newSessionBy: aBlock
]

{ #category : 'api' }
ACP2Client >> authStatus [

	^ self clientConnection authStatus
]

{ #category : 'api' }
ACP2Client >> authStatus: aParamsOrDictionary [

	^ self clientConnection authStatus: aParamsOrDictionary
]

{ #category : 'api' }
ACP2Client >> login: aParamsOrDictionary [

	^ self clientConnection login: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> loginBy: aBlock [

	^ self clientConnection loginBy: aBlock
]

{ #category : 'api' }
ACP2Client >> logout: aParamsOrDictionary [

	^ self clientConnection logout: aParamsOrDictionary
]

{ #category : 'api' }
ACP2Client >> resumeSession: aParamsOrDictionary [

	^ self clientConnection resumeSession: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> resumeSessionBy: aBlock [

	^ self clientConnection resumeSessionBy: aBlock
]

{ #category : 'accessing' }
ACP2Client >> processLauncher [

	^ processLauncher
]

{ #category : 'accessing' }
ACP2Client >> processLauncher: anObject [

	processLauncher := anObject
]

{ #category : 'api' }
ACP2Client >> prompt: aParamsOrDictionary [

	^ self clientConnection prompt: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> promptBy: aBlock [

	^ self clientConnection promptBy: aBlock
]

{ #category : 'api' }
ACP2Client >> querySessionOptions: aParamsOrDictionary [

	^ self clientConnection querySessionOptions: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> querySessionOptionsBy: aBlock [

	^ self clientConnection querySessionOptionsBy: aBlock
]

{ #category : 'api' }
ACP2Client >> setConfigOption: aParamsOrDictionary [

	^ self clientConnection setConfigOption: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> setConfigOptionBy: aBlock [

	^ self clientConnection setConfigOptionBy: aBlock
]

{ #category : 'accessing' }
ACP2Client >> transport [

	^ transport
]

{ #category : 'accessing' }
ACP2Client >> transport: anObject [

	transport := anObject
]

{ #category : 'accessing' }
ACP2Client >> workingDirectory: aString [

	self processLauncher workingDirectory: aString
]

{ #category : 'testing' }
ACP2Client >> canCancelSubagent: aChildSessionId inSession: aSessionId [

	^ self clientConnection
		  ifNil: [ false ]
		  ifNotNil: [ :c | c canCancelSubagent: aChildSessionId inSession: aSessionId ]
]

{ #category : 'testing' }
ACP2Client >> canCancelTerminal: aTerminalId inSession: aSessionId [

	^ self clientConnection
		  ifNil: [ false ]
		  ifNotNil: [ :c | c canCancelTerminal: aTerminalId inSession: aSessionId ]
]

{ #category : 'testing' }
ACP2Client >> canCancelToolCall: aToolCallId inSession: aSessionId [

	^ self clientConnection
		  ifNil: [ false ]
		  ifNotNil: [ :c | c canCancelToolCall: aToolCallId inSession: aSessionId ]
]

{ #category : 'accessing' }
ACP2Client >> subagentCapabilitiesAt: aChildSessionId inSession: aSessionId [

	^ self clientConnection ifNotNil: [ :c |
		  c subagentCapabilitiesAt: aChildSessionId inSession: aSessionId ]
]

{ #category : 'api' }
ACP2Client >> setSessionTitle: aParamsOrDictionary [

	^ self clientConnection setSessionTitle: aParamsOrDictionary
]

{ #category : 'api - builder' }
ACP2Client >> setSessionTitleBy: aBlock [

	^ self clientConnection setSessionTitleBy: aBlock
]
