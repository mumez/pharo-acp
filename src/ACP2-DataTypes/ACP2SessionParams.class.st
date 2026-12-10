"
I represent the params of session/new in ACP v2.

Collaborators:
- ACP2McpServer: the elements of my mcpServers
- ACP2SystemPrompt: my systemPrompt
- ACP2ClientConnection: checks my mcpServers and systemPrompt against the agent's capabilities before sending me

Public API:
- cwd / additionalDirectories - workspace of the session
- mcpServers / addMcpServer: / addMcpServerBy: - MCP servers the agent connects to; omitted when unset
- systemPrompt - client-provided instructions, or nil
"
Class {
	#name : 'ACP2SessionParams',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionParams >> cwd [

	^ self rawValues at: 'cwd' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionParams >> cwd: aString [

	self rawValues at: 'cwd' put: aString
]

{ #category : 'accessing' }
ACP2SessionParams >> additionalDirectories [

	^ self rawValues at: 'additionalDirectories' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
ACP2SessionParams >> additionalDirectories: anArray [

	self rawValues at: 'additionalDirectories' put: anArray
]

{ #category : 'accessing' }
ACP2SessionParams >> addMcpServer: anACP2McpServer [

	self mcpServers: (self mcpServers , { anACP2McpServer })
]

{ #category : 'accessing' }
ACP2SessionParams >> addMcpServerBy: aBuilderBlock [

	self addMcpServer: (ACP2McpServer buildBy: aBuilderBlock)
]

{ #category : 'accessing' }
ACP2SessionParams >> mcpServers [
	"Array of ACP2McpServer. Reading does not set the field, so it stays omitted when unset."

	^ self
		  dataTypeValuesFromRawArrayLikeValue:
		  (self rawValues at: 'mcpServers' ifAbsent: [ #() ])
		  for: ACP2McpServer
]

{ #category : 'accessing' }
ACP2SessionParams >> mcpServers: anArray [
	"Names must be unique. Send a stdio or http server only when the agent advertises that transport in session.mcp."

	self
		rawValues
		at: 'mcpServers'
		put: (self dataTypeValuesFromRawArrayLikeValue: anArray for: ACP2McpServer)
]

{ #category : 'accessing' }
ACP2SessionParams >> systemPrompt [
	"ACP2SystemPrompt, or nil. Send only when the agent advertises session.systemPrompt."

	^ self rawValues at: 'systemPrompt' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionParams >> systemPrompt: anACP2SystemPrompt [

	self rawValues at: 'systemPrompt' put: anACP2SystemPrompt
]

{ #category : 'instance creation' }
ACP2SessionParams class >> fromDictionary: aDictionary [

	| instance |
	instance := super fromDictionary: aDictionary.
	instance rawValues at: 'systemPrompt' ifPresent: [ :dict |
		dict ifNotNil: [
			instance systemPrompt: (ACP2SystemPrompt fromDictionary: dict) ] ].
	^ instance
]

{ #category : 'converting' }
ACP2SessionParams >> asDictionary [

	| dict |
	dict := super asDictionary.
	self trimNested: self systemPrompt named: 'systemPrompt' in: dict.
	(dict includesKey: 'mcpServers') ifTrue: [
		dict
			at: 'mcpServers'
			put: (self mcpServers collect: [ :each | each asDictionary ]) ].
	^ dict
]
