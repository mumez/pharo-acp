"
I represent the params of session/resume in ACP v2.

Collaborators:
- ACP2McpServer: the elements of my mcpServers
- ACP2SystemPrompt: my systemPrompt
- ACP2ClientConnection: checks my mcpServers and systemPrompt against the agent's capabilities before sending me

Public API:
- sessionId / replayFrom - the session to resume, and where conversation replay begins
- cwd - workspace of the session
- mcpServers / addMcpServer: / addMcpServerBy: - MCP servers the agent connects to; omitted when unset
- systemPrompt - client-provided instructions, or nil
"
Class {
	#name : 'ACP2SessionResumeParams',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionResumeParams >> sessionId [

	^ self rawValues at: 'sessionId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> sessionId: aString [

	self rawValues at: 'sessionId' put: aString
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> cwd [

	^ self rawValues at: 'cwd' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> cwd: aString [

	self rawValues at: 'cwd' put: aString
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> replayFrom [

	^ self rawValues at: 'replayFrom' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> replayFrom: aDictionary [

	self rawValues at: 'replayFrom' put: aDictionary
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> addMcpServer: anACP2McpServer [

	self mcpServers: (self mcpServers , { anACP2McpServer })
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> addMcpServerBy: aBuilderBlock [

	self addMcpServer: (ACP2McpServer buildBy: aBuilderBlock)
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> mcpServers [
	"Array of ACP2McpServer. Reading does not set the field, so it stays omitted when unset."

	^ self
		  dataTypeValuesFromRawArrayLikeValue:
		  (self rawValues at: 'mcpServers' ifAbsent: [ #() ])
		  for: ACP2McpServer
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> mcpServers: anArray [
	"Names must be unique. Send a stdio or http server only when the agent advertises that transport in session.mcp."

	self
		rawValues
		at: 'mcpServers'
		put: (self dataTypeValuesFromRawArrayLikeValue: anArray for: ACP2McpServer)
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> systemPrompt [
	"ACP2SystemPrompt, or nil. Send only when the agent advertises session.systemPrompt."

	^ self rawValues at: 'systemPrompt' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> systemPrompt: anACP2SystemPrompt [

	self rawValues at: 'systemPrompt' put: anACP2SystemPrompt
]

{ #category : 'instance creation' }
ACP2SessionResumeParams class >> fromDictionary: aDictionary [

	| instance |
	instance := super fromDictionary: aDictionary.
	instance rawValues at: 'systemPrompt' ifPresent: [ :dict |
		dict ifNotNil: [
			instance systemPrompt: (ACP2SystemPrompt fromDictionary: dict) ] ].
	^ instance
]

{ #category : 'converting' }
ACP2SessionResumeParams >> asDictionary [

	| dict |
	dict := super asDictionary.
	self trimNested: self systemPrompt named: 'systemPrompt' in: dict.
	(dict includesKey: 'mcpServers') ifTrue: [
		dict
			at: 'mcpServers'
			put: (self mcpServers collect: [ :each | each asDictionary ]) ].
	^ dict
]
