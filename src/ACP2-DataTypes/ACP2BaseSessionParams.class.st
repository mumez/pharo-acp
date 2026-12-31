"
I am the abstract superclass of the request parameters that set up a session: session/new and session/resume.

Responsibility:
- I hold the fields both requests share: cwd, additionalDirectories, mcpServers, systemPrompt, and the initial configOptions

Collaborators:
- ACP2SessionParams, ACP2SessionResumeParams: my subclasses, one per request
- ACP2McpServer: the elements of my mcpServers
- ACP2SystemPrompt: my systemPrompt
- ACP2InitialConfigOption: the elements of my configOptions
- ACP2ClientConnection: checks my additionalDirectories, mcpServers, systemPrompt, and configOptions against the agent's capabilities before sending me
- ACP2Values: my superclass

Public API:
- cwd / cwd: - working directory of the session
- additionalDirectories / additionalDirectories: - additional workspace roots; omitted when unset
- mcpServers / mcpServers: / addMcpServer: / addMcpServerBy: - MCP servers the agent connects to; omitted when unset
- systemPrompt / systemPrompt: - client-provided instructions, or nil
- configOptions / configOptions: / addConfigOption: / addConfigOptionBy: - initial config option values, sent in the order added; omitted when unset

Implementation Points:
- configOptions keeps what was set, as set: a value that is not an Array, or elements that are not objects,
  are neither dropped nor converted, so that ACP2ClientConnection rejects them instead of sending something else.
  Unlike mcpServers, which drops malformed elements.
"
Class {
	#name : 'ACP2BaseSessionParams',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2BaseSessionParams >> cwd [

	^ self rawValues at: 'cwd' ifAbsent: []
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> cwd: aString [

	self rawValues at: 'cwd' put: aString
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> additionalDirectories [

	^ self rawValues at: 'additionalDirectories' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> additionalDirectories: anArray [
	"Absolute paths. Send only when the agent advertises session.additionalDirectories."

	self rawValues at: 'additionalDirectories' put: anArray
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> addMcpServer: anACP2McpServer [

	self mcpServers: (self mcpServers , { anACP2McpServer })
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> addMcpServerBy: aBuilderBlock [

	self addMcpServer: (ACP2McpServer buildBy: aBuilderBlock)
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> mcpServers [
	"Array of ACP2McpServer. Reading does not set the field, so it stays omitted when unset."

	^ self
		  dataTypeValuesFromRawArrayLikeValue:
		  (self rawValues at: 'mcpServers' ifAbsent: [ #() ])
		  for: ACP2McpServer
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> mcpServers: anArray [
	"Names must be unique. Send a stdio or http server only when the agent advertises that transport in session.mcp."

	self
		rawValues
		at: 'mcpServers'
		put: (self dataTypeValuesFromRawArrayLikeValue: anArray for: ACP2McpServer)
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> systemPrompt [
	"ACP2SystemPrompt, or nil. Send only when the agent advertises session.systemPrompt."

	^ self rawValues at: 'systemPrompt' ifAbsent: []
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> systemPrompt: anACP2SystemPrompt [

	self rawValues at: 'systemPrompt' put: anACP2SystemPrompt
]

{ #category : 'instance creation' }
ACP2BaseSessionParams class >> fromDictionary: aDictionary [

	| instance |
	instance := super fromDictionary: aDictionary.
	instance rawValues at: 'systemPrompt' ifPresent: [ :dict |
		dict ifNotNil: [
			instance systemPrompt: (ACP2SystemPrompt fromDictionary: dict) ] ].
	^ instance
]

{ #category : 'converting' }
ACP2BaseSessionParams >> asDictionary [

	| dict |
	dict := super asDictionary.
	self trimNested: self systemPrompt named: 'systemPrompt' in: dict.
	(dict includesKey: 'configOptions') ifTrue: [
		dict at: 'configOptions' put: self configOptionsAsSent ].
	(dict includesKey: 'mcpServers') ifTrue: [
		dict
			at: 'mcpServers'
			put: (self mcpServers collect: [ :each | each asDictionary ]) ].
	^ dict
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> addConfigOption: anACP2InitialConfigOption [
	"Append an initial value. Add them in the order the agent lists its options:
	choosing a model, for example, may change the choices of later options.
	If configOptions was set to anything but an Array (nil included), signal invalidParams, like the check before sending."

	| current |
	current := self rawValues at: 'configOptions' ifAbsent: [ #(  ) ].
	current isArray ifFalse: [
		^ (ACP2RequestError invalidParams: 'Session config options must be an array') signal ].
	self configOptions: current , { anACP2InitialConfigOption }
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> addConfigOptionBy: aBuilderBlock [

	self addConfigOption: (ACP2InitialConfigOption buildBy: aBuilderBlock)
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> configOptions [
	"A value that is not an Array (nil included) is answered as it was set, so that it can be rejected before sending.
	Otherwise an Array of ACP2InitialConfigOption in the order added (elements that are not objects are kept as they are);
	empty when unset. Reading does not set the field, so it stays omitted when unset."

	| raw |
	raw := self rawValues at: 'configOptions' ifAbsent: [ ^ #(  ) ].
	raw isArray ifFalse: [ ^ raw ].
	^ raw collect: [ :each |
		  each isDictionary
			  ifTrue: [ ACP2InitialConfigOption fromDictionary: each ]
			  ifFalse: [ each ] ]
]

{ #category : 'accessing' }
ACP2BaseSessionParams >> configOptions: anArray [
	"Array of ACP2InitialConfigOption (or Dictionary). Send only when the agent advertises session.options,
	even when empty. An empty array keeps the agent's defaults (session/new) or the restored values (session/resume)."

	self rawValues at: 'configOptions' put: anArray
]

{ #category : 'private' }
ACP2BaseSessionParams >> configOptionsAsSent [
	"The configOptions with each ACP2Values element converted; anything else is left as set."

	| raw |
	raw := self rawValues at: 'configOptions'.
	raw isArray ifFalse: [ ^ raw ].
	^ raw collect: [ :each |
		  (each isKindOf: ACP2Values)
			  ifTrue: [ each asDictionary ]
			  ifFalse: [ each ] ]
]
