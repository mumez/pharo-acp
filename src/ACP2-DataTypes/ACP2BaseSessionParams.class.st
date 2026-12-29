"
I am the abstract superclass of the request parameters that set up a session: session/new and session/resume.

Responsibility:
- I hold the fields both requests share: cwd, additionalDirectories, mcpServers, and systemPrompt

Collaborators:
- ACP2SessionParams, ACP2SessionResumeParams: my subclasses, one per request
- ACP2McpServer: the elements of my mcpServers
- ACP2SystemPrompt: my systemPrompt
- ACP2ClientConnection: checks my additionalDirectories, mcpServers, and systemPrompt against the agent's capabilities before sending me
- ACP2Values: my superclass

Public API:
- cwd / cwd: - working directory of the session
- additionalDirectories / additionalDirectories: - additional workspace roots; omitted when unset
- mcpServers / mcpServers: / addMcpServer: / addMcpServerBy: - MCP servers the agent connects to; omitted when unset
- systemPrompt / systemPrompt: - client-provided instructions, or nil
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
	(dict includesKey: 'mcpServers') ifTrue: [
		dict
			at: 'mcpServers'
			put: (self mcpServers collect: [ :each | each asDictionary ]) ].
	^ dict
]
