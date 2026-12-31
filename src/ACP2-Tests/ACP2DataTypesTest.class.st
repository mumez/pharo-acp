Class {
	#name : 'ACP2DataTypesTest',
	#superclass : 'TestCase',
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testAuthLoginParamsAsDictionary [

	| opts dict |
	opts := ACP2AuthLoginParams new.
	opts methodId: 'oauth'.
	dict := opts asDictionary.
	self assert: (dict at: 'methodId') equals: 'oauth'
]

{ #category : 'tests - base' }
ACP2DataTypesTest >> testBuildBy [

	| opts dict |
	opts := ACP2SessionParams buildBy: [ :p | p cwd: '/tmp' ].
	dict := opts asDictionary.
	self assert: (dict at: 'cwd') equals: '/tmp'
]

{ #category : 'tests - base' }
ACP2DataTypesTest >> testBuildByEmptyBlock [

	| opts dict |
	opts := ACP2SessionParams buildBy: [ :p | ].
	dict := opts asDictionary.
	self assert: dict isEmpty
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSessionIdOnlyParamsShareSuperclass [

	{ ACP2CancelParams. ACP2CloseSessionParams. ACP2DeleteSessionParams } do: [ :each |
		| params |
		self assert: each superclass equals: ACP2SessionIdParams.
		params := each buildBy: [ :p | p sessionId: 'abc-123' ].
		self assert: params asDictionary equals: { ('sessionId' -> 'abc-123') } asDictionary ]
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testCancelParamsAsDictionary [

	| opts dict |
	opts := ACP2CancelParams new.
	opts sessionId: 'abc-123'.
	dict := opts asDictionary.
	self assert: (dict at: 'sessionId') equals: 'abc-123'
]

{ #category : 'tests - base' }
ACP2DataTypesTest >> testExtraPropertiesOn [

	| opts dict props |
	opts := ACP2SessionParams new.
	opts cwd: '/tmp'.
	props := { ('foo' -> 'bar') } asDictionary.
	opts extraProperties: props.
	dict := opts asDictionary.
	self assert: (dict at: 'cwd') equals: '/tmp'.
	self assert: ((dict at: '_meta') at: 'foo') equals: 'bar'
]

{ #category : 'tests - implementation' }
ACP2DataTypesTest >> testImplementationAsDictionary [

	| impl dict |
	impl := ACP2Implementation new.
	impl name: 'pharo-acp'.
	impl version: '0.1.0'.
	dict := impl asDictionary.
	self assert: (dict at: 'name') equals: 'pharo-acp'.
	self assert: (dict at: 'version') equals: '0.1.0'.
	self deny: (dict includesKey: 'title')
]

{ #category : 'tests - implementation' }
ACP2DataTypesTest >> testImplementationFromDictionary [

	| impl |
	impl := ACP2Implementation fromDictionary: {
		        ('name' -> 'gemini').
		        ('version' -> '1.0').
		        ('title' -> 'Gemini CLI') } asDictionary.
	self assert: impl name equals: 'gemini'.
	self assert: impl version equals: '1.0'.
	self assert: impl title equals: 'Gemini CLI'
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsBuildByNested [

	| params dict |
	params := ACP2InitializeParams buildBy: [ :p |
		          p capabilities auth enableTerminal.
		          p info name: 'pharo-acp'; version: '0.1.0' ].
	dict := params asDictionary.
	self assert: (((dict at: 'capabilities') at: 'auth') at: 'terminal') equals: Dictionary new.
	self assert: ((dict at: 'info') at: 'name') equals: 'pharo-acp'
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsDefaultProtocolVersion [

	| params dict |
	params := ACP2InitializeParams new.
	dict := params asDictionary.
	self assert: (dict at: 'protocolVersion') equals: 2
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsEmptyChildOmitted [

	| params dict |
	params := ACP2InitializeParams new.
	params capabilities. "trigger lazy init but don't set anything"
	dict := params asDictionary.
	self deny: (dict includesKey: 'clientCapabilities').
	self deny: (dict includesKey: 'capabilities').
	self assert: (dict at: 'protocolVersion') equals: 2
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsExplicitProtocolVersion [

	| params dict |
	params := ACP2InitializeParams new.
	params protocolVersion: 2.
	dict := params asDictionary.
	self assert: (dict at: 'protocolVersion') equals: 2
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsLazyInit [

	| params |
	params := ACP2InitializeParams new.
	self assert: params capabilities class equals: ACP2ClientCapabilities.
	self assert: params info class equals: ACP2Implementation
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsNonEmptyChildIncluded [

	| params dict |
	params := ACP2InitializeParams new.
	params capabilities auth enableTerminal.
	dict := params asDictionary.
	self assert: (dict includesKey: 'capabilities').
	self assert: (((dict at: 'capabilities') at: 'auth') at: 'terminal') equals: Dictionary new.
	self assert: (dict at: 'protocolVersion') equals: 2
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testInitializeResponseFromDictionary [

	| resp |
	resp := ACP2InitializeResponse fromDictionary: {
		        ('protocolVersion' -> 1).
		        ('info' -> { ('name' -> 'gemini') } asDictionary) }
		        asDictionary.
	self assert: resp protocolVersion equals: 1.
	self assert: (resp info at: 'name') equals: 'gemini'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testListSessionsResponseFromDictionary [

	| resp sessions |
	resp := ACP2ListSessionsResponse fromDictionary: {
		        ('sessions' -> {
			         { ('sessionId' -> 'abc'). ('cwd' -> '/home/user') } asDictionary.
			         { ('sessionId' -> 'def'). ('cwd' -> '/tmp'). ('title' -> 'My Session') } asDictionary }
			         asOrderedCollection).
		        ('nextCursor' -> 'tok123') } asDictionary.
	sessions := resp sessions.
	self assert: sessions size equals: 2.
	self assert: sessions first class equals: ACP2SessionInfo.
	self assert: sessions first sessionId equals: 'abc'.
	self assert: sessions last title equals: 'My Session'.
	self assert: resp nextCursor equals: 'tok123'.
	self assert: resp hasNextPage
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testListSessionsResponseNoNextCursor [

	| resp |
	resp := ACP2ListSessionsResponse fromDictionary: {
		        ('sessions' -> OrderedCollection new) } asDictionary.
	self assert: resp sessions isEmpty.
	self assert: resp nextCursor isNil.
	self deny: resp hasNextPage
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testSessionInfoFields [

	| info |
	info := ACP2SessionInfo fromDictionary: {
		        ('sessionId' -> 'abc-123').
		        ('cwd' -> '/home/user/project').
		        ('title' -> 'My Session').
		        ('updatedAt' -> '2026-04-22T10:00:00Z') } asDictionary.
	self assert: info sessionId equals: 'abc-123'.
	self assert: info cwd equals: '/home/user/project'.
	self assert: info title equals: 'My Session'.
	self assert: info updatedAt equals: '2026-04-22T10:00:00Z'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testListSessionsParamsAsDictionary [

	| params dict |
	params := ACP2ListSessionsParams new.
	params cwd: '/home/user'.
	params cursor: 'tok456'.
	dict := params asDictionary.
	self assert: (dict at: 'cwd') equals: '/home/user'.
	self assert: (dict at: 'cursor') equals: 'tok456'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testLoadSessionResponseFromDictionary [

	| resp |
	resp := ACP2SessionSetupResponse fromDictionary: {
		        ('configOptions' -> {
			         {
				         ('configId' -> 'mode').
				         ('name' -> 'Mode').
				         ('type' -> 'select').
				         ('currentValue' -> 'ask').
				         ('options' -> #()) } asDictionary } asOrderedCollection).
		        ('modes' -> {
			         { ('id' -> 'ask'). ('name' -> 'Ask') } asDictionary } asOrderedCollection).
		        ('models' -> {
			         { ('modelId' -> 'model-1'). ('name' -> 'Model 1') } asDictionary } asOrderedCollection) } asDictionary.
	self assert: resp configOptions size equals: 1.
	self assert: resp configOptions first class equals: ACP2ConfigOption.
	self assert: resp configOptions first configId equals: 'mode'.
	self assert: resp modes size equals: 1.
	self assert: resp modes first class equals: ACP2SessionMode.
	self assert: resp modes first id equals: 'ask'.
	self assert: resp availableModes size equals: 1.
	self assert: resp availableModes first id equals: 'ask'.
	self assert: resp models size equals: 1.
	self assert: resp models first class equals: ACP2SessionModel.
	self assert: resp models first modelId equals: 'model-1'.
	self assert: resp availableModels size equals: 1.
	self assert: resp availableModels first modelId equals: 'model-1'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testLoadSessionResponseParsesModesFromModeState [

	| resp |
	resp := ACP2SessionSetupResponse fromDictionary: {
		        ('modes' -> {
			         ('currentModeId' -> 'code').
			         ('availableModes' -> {
				          { ('id' -> 'ask'). ('name' -> 'Ask') } asDictionary.
				          { ('id' -> 'code'). ('name' -> 'Code') } asDictionary }
					         asOrderedCollection) } asDictionary) } asDictionary.
	self assert: resp modes size equals: 2.
	self assert: resp availableModes size equals: 2.
	self assert: resp modes second class equals: ACP2SessionMode.
	self assert: resp modes second id equals: 'code'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testLoadSessionResponseParsesModelsFromModelState [

	| resp |
	resp := ACP2SessionSetupResponse fromDictionary: {
		        ('models' -> {
			         ('currentModelId' -> 'model-2').
			         ('availableModels' -> {
				          { ('modelId' -> 'model-1'). ('name' -> 'Model 1') } asDictionary.
				          { ('modelId' -> 'model-2'). ('name' -> 'Model 2') } asDictionary }
					         asOrderedCollection) } asDictionary) } asDictionary.
	self assert: resp models size equals: 2.
	self assert: resp availableModels size equals: 2.
	self assert: resp models second class equals: ACP2SessionModel.
	self assert: resp models second modelId equals: 'model-2'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testNewSessionParamsAsDictionary [

	| opts dict |
	opts := ACP2SessionParams new.
	opts cwd: '/home/user/project'.
	dict := opts asDictionary.
	self assert: dict equals: { ('cwd' -> '/home/user/project') } asDictionary
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testNewSessionParamsOmitsNilFields [

	| opts dict |
	opts := ACP2SessionParams new.
	dict := opts asDictionary.
	self deny: (dict includesKey: 'cwd')
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSessionResumeParamsAsDictionary [

	| opts dict |
	opts := ACP2SessionResumeParams new.
	opts sessionId: 'abc'.
	opts cwd: '/tmp'.
	opts replayFrom: { ('type' -> 'start') } asDictionary.
	dict := opts asDictionary.
	self assert: (dict at: 'sessionId') equals: 'abc'.
	self assert: (dict at: 'cwd') equals: '/tmp'.
	self assert: ((dict at: 'replayFrom') at: 'type') equals: 'start'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSessionCloseParamsAsDictionary [

	| opts dict |
	opts := ACP2CloseSessionParams new.
	opts sessionId: 'abc'.
	dict := opts asDictionary.
	self assert: dict equals: { ('sessionId' -> 'abc') } asDictionary
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testAuthLogoutParamsAsDictionary [

	| opts dict |
	opts := ACP2AuthLogoutParams new.
	dict := opts asDictionary.
	self assert: dict isEmpty
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testNewSessionResponseFromDictionary [

	| resp |
	resp := ACP2SessionSetupResponse fromDictionary:
		        { ('sessionId' -> 'sess-001') } asDictionary.
	self assert: resp sessionId equals: 'sess-001'.
	self assert: resp configOptions isEmpty.
	self assert: resp modes isEmpty.
	self assert: resp models isEmpty
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testBaseSessionResponsePluralFieldsFallbackToEmptyCollection [

	| resp |
	resp := ACP2SessionSetupResponse fromDictionary: {
		        ('sessionId' -> 'sess-001').
		        ('configOptions' -> nil).
		        ('modes' -> nil).
		        ('models' -> nil) } asDictionary.
	self assert: resp configOptions isEmpty.
	self assert: resp modes isEmpty.
	self assert: resp models isEmpty
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testSessionSetupResponseAvailableCommands [

	| resp commands |
	resp := ACP2SessionSetupResponse fromDictionary: {
		        ('sessionId' -> 'sess-001').
		        ('availableCommands' -> { {
			         ('name' -> 'web').
			         ('description' -> 'Search the web') } asDictionary }) }
		        asDictionary.
	commands := resp availableCommands.
	self assert: commands size equals: 1.
	self assert: commands first class equals: ACP2AvailableCommand.
	self assert: commands first name equals: 'web'.
	self assert: commands first description equals: 'Search the web'
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testSessionSetupResponseAvailableCommandsDefaultToEmpty [

	self assert: (ACP2SessionSetupResponse fromDictionary:
			 { ('sessionId' -> 'sess-001') } asDictionary) availableCommands isEmpty.
	self assert: (ACP2SessionSetupResponse fromDictionary: {
				 ('sessionId' -> 'sess-001').
				 ('availableCommands' -> nil) } asDictionary) availableCommands
			isEmpty
]

{ #category : 'tests - mcp server' }
ACP2DataTypesTest >> testMcpServerHttpGetsUrlAndHeaders [

	| dict |
	dict := (ACP2McpServer buildBy: [ :server |
		         server
			         name: 'docs';
			         type: 'http' ]) asDictionary.
	self assert: (dict at: 'url') equals: ''.
	self assert: (dict at: 'headers') equals: #(  )
]

{ #category : 'tests - mcp server' }
ACP2DataTypesTest >> testMcpServerSseIsNotAV2Transport [
	"ACP v2 has only http and stdio MCP transports; sse gets no http defaults."

	| dict |
	dict := (ACP2McpServer buildBy: [ :server |
		         server
			         name: 'docs';
			         type: 'sse' ]) asDictionary.
	self deny: (dict includesKey: 'url').
	self deny: (dict includesKey: 'headers')
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testPromptParamsIdempotencyKey [

	| opts |
	opts := ACP2PromptParams new.
	self assert: opts idempotencyKey isNil.
	self deny: (opts asDictionary includesKey: 'idempotencyKey').
	opts idempotencyKey: 'submit-001'.
	self assert: opts idempotencyKey equals: 'submit-001'.
	self assert: (opts asDictionary at: 'idempotencyKey') equals: 'submit-001'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testPromptParamsAsDictionary [

	| opts dict prompt |
	prompt := { { 'type' -> 'text'. 'text' -> 'Hello' } asDictionary }.
	opts := ACP2PromptParams new.
	opts sessionId: 'abc-123'.
	opts prompt: prompt.
	dict := opts asDictionary.
	self assert: (dict at: 'sessionId') equals: 'abc-123'.
	self assert: (dict at: 'prompt') equals: prompt
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsTextPromptBuilder [

	| opts block |
	opts := ACP2PromptParams new.
	opts textPrompt: 'Hello'.
	block := (opts prompt) first.
	self assert: (block at: 'type') equals: 'text'.
	self assert: (block at: 'text') equals: 'Hello'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsImagePromptBuilder [

	| opts block |
	opts := ACP2PromptParams new.
	opts imagePrompt: 'base64data' mimeType: 'image/png'.
	block := (opts prompt) first.
	self assert: (block at: 'type') equals: 'image'.
	self assert: (block at: 'data') equals: 'base64data'.
	self assert: (block at: 'mimeType') equals: 'image/png'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsAudioPromptBuilder [

	| opts block |
	opts := ACP2PromptParams new.
	opts audioPrompt: 'base64audio' mimeType: 'audio/mp3'.
	block := (opts prompt) first.
	self assert: (block at: 'type') equals: 'audio'.
	self assert: (block at: 'data') equals: 'base64audio'.
	self assert: (block at: 'mimeType') equals: 'audio/mp3'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsResourceTextPromptBuilder [

	| opts block resourceDict |
	opts := ACP2PromptParams new.
	opts resourcePrompt: 'file:///tmp/foo.txt' text: 'hello' mimeType: 'text/plain'.
	block := opts prompt first.
	self assert: (block at: 'type') equals: 'resource'.
	resourceDict := block at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (resourceDict at: 'text') equals: 'hello'.
	self assert: (resourceDict at: 'mimeType') equals: 'text/plain'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsResourceTextPromptBuilderNoMimeType [

	| opts block resourceDict |
	opts := ACP2PromptParams new.
	opts resourcePrompt: 'file:///tmp/foo.txt' text: 'hello'.
	block := opts prompt first.
	self assert: (block at: 'type') equals: 'resource'.
	resourceDict := block at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (resourceDict at: 'text') equals: 'hello'.
	self deny: (resourceDict includesKey: 'mimeType')
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsResourceBlobPromptBuilder [

	| opts block resourceDict |
	opts := ACP2PromptParams new.
	opts resourcePrompt: 'file:///tmp/img.png' blob: 'base64data' mimeType: 'image/png'.
	block := opts prompt first.
	self assert: (block at: 'type') equals: 'resource'.
	resourceDict := block at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/img.png'.
	self assert: (resourceDict at: 'blob') equals: 'base64data'.
	self assert: (resourceDict at: 'mimeType') equals: 'image/png'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsResourceBlobPromptBuilderNoMimeType [

	| opts block resourceDict |
	opts := ACP2PromptParams new.
	opts resourcePrompt: 'file:///tmp/img.png' blob: 'base64data'.
	block := opts prompt first.
	self assert: (block at: 'type') equals: 'resource'.
	resourceDict := block at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/img.png'.
	self assert: (resourceDict at: 'blob') equals: 'base64data'.
	self deny: (resourceDict includesKey: 'mimeType')
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsResourceLinkPromptBuilder [

	| opts block |
	opts := ACP2PromptParams new.
	opts resourceLinkPrompt: 'file:///tmp/foo.txt' name: 'foo'.
	block := (opts prompt) first.
	self assert: (block at: 'type') equals: 'resource_link'.
	self assert: (block at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (block at: 'name') equals: 'foo'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsMultipleBlocksBuilder [

	| opts |
	opts := ACP2PromptParams new.
	opts textPrompt: 'Look at this image:'.
	opts imagePrompt: 'base64data' mimeType: 'image/png'.
	self assert: opts prompt size equals: 2.
	self assert: ((opts prompt first) at: 'type') equals: 'text'.
	self assert: ((opts prompt last) at: 'type') equals: 'image'
]

{ #category : 'tests - prompt builder' }
ACP2DataTypesTest >> testPromptParamsSettingBlock [

	| opts block |
	opts := ACP2PromptParams new.
	opts resourceLinkPrompt: 'file:///tmp/foo.txt' name: 'foo' setting: [ :cb |
		cb title: 'Foo File'.
		cb size: 512 ].
	block := (opts prompt) first.
	self assert: (block at: 'title') equals: 'Foo File'.
	self assert: (block at: 'size') equals: 512
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testResultPreservesUnknownKeys [

	| resp |
	resp := ACP2InitializeResponse fromDictionary: {
		        ('protocolVersion' -> 1).
		        ('futureField' -> 42) } asDictionary.
	self assert: (resp rawValues at: 'futureField') equals: 42
]

{ #category : 'tests - result' }
ACP2DataTypesTest >> testInitializeResponseOmitsAgentCapabilitiesWhenAbsent [

	| resp dict |
	resp := ACP2InitializeResponse new.
	dict := resp asDictionary.
	self deny: (dict includesKey: 'capabilities')
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSetSessionModeParamsAsDictionary [

	| opts dict |
	opts := ACP2SetSessionModeParams new.
	opts sessionId: 'abc'.
	opts modeId: 'plan'.
	dict := opts asDictionary.
	self assert: (dict at: 'sessionId') equals: 'abc'.
	self assert: (dict at: 'modeId') equals: 'plan'
]

{ #category : 'tests - base' }
ACP2DataTypesTest >> testValuesFromDictionary [

	| vals |
	vals := ACP2Values fromDictionary: { ('key' -> 'value') } asDictionary.
	self assert: (vals rawValues at: 'key') equals: 'value'
]

{ #category : 'tests - base' }
ACP2DataTypesTest >> testValuesSuperclassHierarchy [

	self assert: ACP2BaseSessionParams superclass equals: ACP2Values.
	self assert: ACP2SessionParams superclass equals: ACP2BaseSessionParams.
	self assert: ACP2SessionResumeParams superclass equals: ACP2BaseSessionParams.
	self assert: ACP2PromptResponse superclass equals: ACP2Values
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSessionParamsAdditionalDirectories [

	| params dict |
	params := ACP2SessionParams buildBy: [ :p |
		          p cwd: '/home/user/project'.
		          p additionalDirectories: #( '/home/user/lib' '/home/user/docs' ) ].
	self
		assert: params additionalDirectories
		equals: #( '/home/user/lib' '/home/user/docs' ).
	dict := params asDictionary.
	self assert: (dict at: 'cwd') equals: '/home/user/project'.
	self
		assert: (dict at: 'additionalDirectories')
		equals: #( '/home/user/lib' '/home/user/docs' )
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSessionParamsAdditionalDirectoriesOmittedByDefault [

	| params |
	params := ACP2SessionParams buildBy: [ :p | p cwd: '/home/user/project' ].
	self assert: params additionalDirectories equals: #(  ).
	self deny: (params asDictionary includesKey: 'additionalDirectories')
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockText [

	| dict block |
	dict := { ('type' -> 'text'). ('text' -> 'Hello') } asDictionary.
	block := ACP2ContentBlock fromDictionary: dict.
	self assert: block type equals: 'text'.
	self assert: block text equals: 'Hello'.
	self assert: block asDictionary equals: dict
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockImage [

	| block |
	block := ACP2ContentBlock fromDictionary:
		         { ('type' -> 'image'). ('data' -> 'base64abc'). ('mimeType' -> 'image/png') }
			         asDictionary.
	self assert: block type equals: 'image'.
	self assert: block data equals: 'base64abc'.
	self assert: block mimeType equals: 'image/png'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockAbsentFieldReturnsNil [

	| block |
	block := ACP2ContentBlock fromDictionary:
		         { ('type' -> 'text'). ('text' -> 'Hi') } asDictionary.
	self assert: block mimeType isNil.
	self assert: block data isNil.
	self assert: block uri isNil
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockAudio [

	| block dict |
	block := ACP2ContentBlock audio: 'base64audio' mimeType: 'audio/mp3'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'audio'.
	self assert: (dict at: 'data') equals: 'base64audio'.
	self assert: (dict at: 'mimeType') equals: 'audio/mp3'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockImage [

	| block dict |
	block := ACP2ContentBlock image: 'base64abc' mimeType: 'image/png'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'image'.
	self assert: (dict at: 'data') equals: 'base64abc'.
	self assert: (dict at: 'mimeType') equals: 'image/png'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceTextWithMimeType [

	| block dict resourceDict |
	block := ACP2ContentBlock resource: 'file:///tmp/foo.txt' text: 'hello' mimeType: 'text/plain'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'resource'.
	resourceDict := dict at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (resourceDict at: 'text') equals: 'hello'.
	self assert: (resourceDict at: 'mimeType') equals: 'text/plain'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceTextNoMimeType [

	| block dict resourceDict |
	block := ACP2ContentBlock resource: 'file:///tmp/foo.txt' text: 'hello'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'resource'.
	resourceDict := dict at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (resourceDict at: 'text') equals: 'hello'.
	self deny: (resourceDict includesKey: 'mimeType')
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceBlobWithMimeType [

	| block dict resourceDict |
	block := ACP2ContentBlock resource: 'file:///tmp/img.png' blob: 'base64data' mimeType: 'image/png'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'resource'.
	resourceDict := dict at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/img.png'.
	self assert: (resourceDict at: 'blob') equals: 'base64data'.
	self assert: (resourceDict at: 'mimeType') equals: 'image/png'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceBlobNoMimeType [

	| block dict resourceDict |
	block := ACP2ContentBlock resource: 'file:///tmp/img.png' blob: 'base64data'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'resource'.
	resourceDict := dict at: 'resource'.
	self assert: (resourceDict at: 'uri') equals: 'file:///tmp/img.png'.
	self assert: (resourceDict at: 'blob') equals: 'base64data'.
	self deny: (resourceDict includesKey: 'mimeType')
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceLink [

	| block dict |
	block := ACP2ContentBlock resourceLink: 'file:///tmp/foo.txt' name: 'foo'.
	dict := block asDictionary.
	self assert: (dict at: 'type') equals: 'resource_link'.
	self assert: (dict at: 'uri') equals: 'file:///tmp/foo.txt'.
	self assert: (dict at: 'name') equals: 'foo'.
	self deny: (dict includesKey: 'title').
	self deny: (dict includesKey: 'size')
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceLinkWithOptions [

	| block dict |
	block := ACP2ContentBlock resourceLink: 'file:///tmp/foo.txt' name: 'foo'.
	block title: 'Foo File'.
	block size: 1024.
	dict := block asDictionary.
	self assert: (dict at: 'title') equals: 'Foo File'.
	self assert: (dict at: 'size') equals: 1024
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockText [

	| chunk content |
	chunk := ACP2ContentChunk fromDictionary:
		         { ('content' -> { ('type' -> 'text'). ('text' -> 'hello') } asDictionary) }
			         asDictionary.
	content := chunk content.
	self assert: content class equals: ACP2ContentBlock.
	self assert: content type equals: 'text'.
	self assert: content text equals: 'hello'
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentBlockResourceFromDictionary [

	| chunk content embedded |
	chunk := ACP2ContentChunk fromDictionary:
		         { ('content' -> {
				           ('type' -> 'resource').
				           ('resource' -> {
					            ('uri' -> 'file:///tmp/foo.txt').
					            ('mimeType' -> 'text/plain').
					            ('text' -> 'hello') } asDictionary) } asDictionary) }
			         asDictionary.
	content := chunk content.
	self assert: content class equals: ACP2ContentBlock.
	self assert: content type equals: 'resource'.
	embedded := content resource.
	self assert: embedded class equals: ACP2EmbeddedResource.
	self assert: embedded uri equals: 'file:///tmp/foo.txt'.
	self assert: embedded mimeType equals: 'text/plain'.
	self assert: embedded text equals: 'hello'
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionBooleanFromDictionary [

	| opt |
	opt := ACP2ConfigOption fromDictionary: {
		       ('configId' -> 'autoApprove').
		       ('name' -> 'Auto Approve').
		       ('type' -> 'boolean').
		       ('currentValue' -> true) } asDictionary.
	self assert: opt configId equals: 'autoApprove'.
	self assert: opt name equals: 'Auto Approve'.
	self assert: opt type equals: 'boolean'.
	self assert: opt currentValue equals: true.
	self assert: opt isBoolean.
	self deny: opt isSelect
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionSelectFromDictionary [

	| opt options |
	opt := ACP2ConfigOption fromDictionary: {
		       ('configId' -> 'model').
		       ('name' -> 'Model').
		       ('type' -> 'select').
		       ('currentValue' -> 'claude-3').
		       ('options' -> {
			        { ('value' -> 'claude-3'). ('name' -> 'Claude 3') } asDictionary.
			        { ('value' -> 'claude-4'). ('name' -> 'Claude 4') } asDictionary }
			        asOrderedCollection) } asDictionary.
	self assert: opt configId equals: 'model'.
	self assert: opt type equals: 'select'.
	self assert: opt currentValue equals: 'claude-3'.
	self assert: opt isSelect.
	options := opt options.
	self assert: options size equals: 2.
	self assert: options first class equals: ACP2ConfigSelectOption.
	self assert: options first value equals: 'claude-3'.
	self assert: options first name equals: 'Claude 3'
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionSelectWithGroupsFromDictionary [

	| opt groups |
	opt := ACP2ConfigOption fromDictionary: {
		       ('configId' -> 'theme').
		       ('name' -> 'Theme').
		       ('type' -> 'select').
		       ('currentValue' -> 'dark').
		       ('options' -> {
			        {
				        ('groupId' -> 'basic').
				        ('name' -> 'Basic Themes').
				        ('options' -> {
					         { ('value' -> 'dark'). ('name' -> 'Dark') } asDictionary.
					         { ('value' -> 'light'). ('name' -> 'Light') } asDictionary }
					         asOrderedCollection) } asDictionary }
			        asOrderedCollection) } asDictionary.
	groups := opt options.
	self assert: groups size equals: 1.
	self assert: groups first class equals: ACP2ConfigSelectGroup.
	self assert: groups first groupId equals: 'basic'.
	self assert: groups first name equals: 'Basic Themes'.
	self assert: groups first options size equals: 2.
	self assert: groups first options first value equals: 'dark'
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionOptionalFieldsAbsent [

	| opt |
	opt := ACP2ConfigOption fromDictionary: {
		       ('configId' -> 'flag').
		       ('name' -> 'Flag').
		       ('type' -> 'boolean').
		       ('currentValue' -> false) } asDictionary.
	self assert: opt description isNil.
	self assert: opt category isNil.
	self assert: opt options isEmpty
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionWithCategoryAndDescription [

	| opt |
	opt := ACP2ConfigOption fromDictionary: {
		       ('configId' -> 'model').
		       ('name' -> 'Model').
		       ('type' -> 'select').
		       ('currentValue' -> 'opus').
		       ('category' -> 'model').
		       ('description' -> 'Choose AI model').
		       ('options' -> OrderedCollection new) } asDictionary.
	self assert: opt category equals: 'model'.
	self assert: opt description equals: 'Choose AI model'
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionCategoryPredicates [

	| model mode thoughtLevel |
	model := ACP2ConfigOption fromDictionary: { ('category' -> 'model') }
		         asDictionary.
	mode := ACP2ConfigOption fromDictionary: { ('category' -> 'mode') }
		        asDictionary.
	thoughtLevel := ACP2ConfigOption fromDictionary:
		                { ('category' -> 'thought_level') } asDictionary.

	self assert: model isModelCategory.
	self deny: model isModeCategory.
	self deny: model isThoughtLevelCategory.

	self assert: mode isModeCategory.
	self deny: mode isModelCategory.
	self deny: mode isThoughtLevelCategory.

	self assert: thoughtLevel isThoughtLevelCategory.
	self deny: thoughtLevel isModelCategory.
	self deny: thoughtLevel isModeCategory
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionCategoryMutators [

	| opt |
	opt := ACP2ConfigOption new.

	opt beModelCategory.
	self assert: opt category equals: 'model'.

	opt beModeCategory.
	self assert: opt category equals: 'mode'.

	opt beThoughtLevelCategory.
	self assert: opt category equals: 'thought_level'.

	opt beModelConfigCategory.
	self assert: opt category equals: 'model_config'.

	opt beSpeedCategory.
	self assert: opt category equals: 'speed'
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionSpeedCategory [

	| speed model |
	speed := ACP2ConfigOption fromDictionary: { ('category' -> 'speed') }
		         asDictionary.
	model := ACP2ConfigOption fromDictionary: { ('category' -> 'model') }
		         asDictionary.

	self assert: speed isSpeedCategory.
	self deny: speed isModelCategory.
	self deny: speed isThoughtLevelCategory.
	self deny: model isSpeedCategory
]

{ #category : 'tests - config option' }
ACP2DataTypesTest >> testConfigOptionModelConfigCategory [

	| modelConfig model |
	modelConfig := ACP2ConfigOption fromDictionary:
		               { ('category' -> 'model_config') } asDictionary.
	model := ACP2ConfigOption fromDictionary: { ('category' -> 'model') }
		         asDictionary.

	self assert: modelConfig isModelConfigCategory.
	self deny: modelConfig isModelCategory.
	self deny: modelConfig isModeCategory.
	self deny: modelConfig isThoughtLevelCategory.

	self deny: model isModelConfigCategory
]

{ #category : 'tests - content block' }
ACP2DataTypesTest >> testContentChunkMessageId [

	| chunk |
	chunk := ACP2ContentChunk fromDictionary: {
		         ('messageId' -> 'msg-001').
		         ('content' -> {
			          ('type' -> 'text').
			          ('text' -> 'hello') } asDictionary) } asDictionary.
	self assert: chunk messageId equals: 'msg-001'.
	self assert: (ACP2ContentChunk fromDictionary: Dictionary new) messageId isNil
]

{ #category : 'tests - composite options' }
ACP2DataTypesTest >> testInitializeParamsFromDictionaryReadsCapabilities [

	| params |
	params := ACP2InitializeParams fromDictionary: {
			          ('protocolVersion' -> 2).
			          ('capabilities' -> { ('auth' -> { ('terminal' -> Dictionary new) } asDictionary) } asDictionary).
			          ('info' -> { ('name' -> 'pharo-acp') } asDictionary) }
			          asDictionary.
	self assert: params capabilities class equals: ACP2ClientCapabilities.
	self assert: params capabilities auth isTerminalSupported.
	self assert: params info class equals: ACP2Implementation
]


{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSetSessionConfigOptionParamsIdValue [

	| dict |
	dict := (ACP2SetSessionConfigOptionParams buildBy: [ :p |
		         p sessionId: 's1'.
		         p configId: 'model'.
		         p idValue: 'fast' ]) asDictionary.
	self assert: (dict at: 'type') equals: 'id'.
	self assert: (dict at: 'value') equals: 'fast'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSetSessionConfigOptionParamsBooleanValue [

	| params |
	params := ACP2SetSessionConfigOptionParams buildBy: [ :p |
		          p configId: 'autoApprove'.
		          p booleanValue: false ].
	self assert: params type equals: 'boolean'.
	self assert: params value equals: false.
	self assert: (params asDictionary at: 'value') equals: false
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testSetSessionConfigOptionResponseFromDictionary [

	| resp |
	resp := ACP2SetSessionConfigOptionResponse fromDictionary: { ('configOptions' -> {
			         {
				         ('configId' -> 'model').
				         ('name' -> 'Model').
				         ('type' -> 'select').
				         ('currentValue' -> 'fast') } asDictionary }) } asDictionary.
	self assert: resp configOptions size equals: 1.
	self assert: resp configOptions first configId equals: 'model'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testCancelToolCallParamsAsDictionary [

	| dict |
	dict := (ACP2CancelToolCallParams buildBy: [ :p |
		         p sessionId: 's1'.
		         p toolCallId: 'call_001' ]) asDictionary.
	self assert: (dict at: 'sessionId') equals: 's1'.
	self assert: (dict at: 'toolCallId') equals: 'call_001'
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testCancelTerminalParamsAsDictionary [

	| dict |
	dict := (ACP2CancelTerminalParams buildBy: [ :p |
		         p sessionId: 's1'.
		         p terminalId: 'dev' ]) asDictionary.
	self assert: (dict at: 'sessionId') equals: 's1'.
	self assert: (dict at: 'terminalId') equals: 'dev'
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodAgent [

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> 'agent').
			          ('methodId' -> 'oauth').
			          ('name' -> 'OAuth').
			          ('description' -> 'Sign in with **OAuth**') } asDictionary.
	self assert: method methodId equals: 'oauth'.
	self assert: method name equals: 'OAuth'.
	self assert: method description equals: 'Sign in with **OAuth**'.
	self assert: method type equals: 'agent'.
	self assert: method isAgent.
	self deny: method isTerminal.
	self deny: method isCustom
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodAsDictionaryRoundTrips [

	| raw dict |
	raw := {
		       ('type' -> 'terminal').
		       ('methodId' -> 'login').
		       ('name' -> 'Login').
		       ('args' -> #( '--login' )).
		       ('env' -> { {
			         ('name' -> 'MODE').
			         ('value' -> 'tty') } asDictionary }).
		       ('futureField' -> 42) } asDictionary.
	dict := (ACP2AuthMethod fromDictionary: raw copy) asDictionary.
	self assert: dict equals: raw
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodCustomType [

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> '_vendor').
			          ('methodId' -> 'sso').
			          ('name' -> 'SSO') } asDictionary.
	self assert: method isCustom.
	self deny: method isAgent.
	self deny: method isTerminal
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodEnvDictionaryUsesLastValue [

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> 'terminal').
			          ('methodId' -> 'login').
			          ('name' -> 'Login').
			          ('env' -> {
				           {
					           ('name' -> 'MODE').
					           ('value' -> 'first') } asDictionary.
				           {
					           ('name' -> 'TOKEN').
					           ('value' -> 'abc') } asDictionary.
				           {
					           ('name' -> 'MODE').
					           ('value' -> 'last') } asDictionary }) } asDictionary.
	self assert: method env size equals: 3.
	self assert: method envDictionary size equals: 2.
	self assert: (method envDictionary at: 'MODE') equals: 'last'.
	self assert: (method envDictionary at: 'TOKEN') equals: 'abc'
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodTerminal [

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> 'terminal').
			          ('methodId' -> 'login').
			          ('name' -> 'Login').
			          ('args' -> #( '--login' '--verbose' )).
			          ('env' -> {
				           {
					           ('name' -> 'MODE').
					           ('value' -> 'tty') } asDictionary.
				           {
					           ('name' -> 'MODE').
					           ('value' -> 'pty') } asDictionary }) } asDictionary.
	self assert: method isTerminal.
	self deny: method isAgent.
	self deny: method isCustom.
	self assert: method args equals: #( '--login' '--verbose' ).
	self assert: method env size equals: 2.
	self assert: (method env allSatisfy: [ :each | each class = ACP2EnvVariable ]).
	self assert: (method env collect: [ :each | each value ]) asArray equals: #( 'tty' 'pty' )
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodTerminalDefaultsWithoutArgsAndEnv [

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> 'terminal').
			          ('methodId' -> 'login').
			          ('name' -> 'Login') } asDictionary.
	self assert: method args equals: #(  ).
	self assert: method env equals: #(  ).
	self assert: method envDictionary isEmpty.
	self assert: method description isNil
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodUnknownType [

	| raw method |
	raw := {
		       ('type' -> 'device_code').
		       ('methodId' -> 'device').
		       ('name' -> 'Device') } asDictionary.
	method := ACP2AuthMethod fromDictionary: raw copy.
	self deny: method isAgent.
	self deny: method isTerminal.
	self deny: method isCustom.
	self assert: method methodId equals: 'device'.
	self assert: method name equals: 'Device'.
	self assert: method rawValues equals: raw
]

{ #category : 'tests - auth method' }
ACP2DataTypesTest >> testAuthMethodWithoutTypeIsAgent [
	"A v1-style auth method without a type is an agent method; type is not added."

	| method |
	method := ACP2AuthMethod fromDictionary: {
			          ('methodId' -> 'oauth').
			          ('name' -> 'OAuth') } asDictionary.
	self assert: method isAgent.
	self deny: method isTerminal.
	self deny: method isCustom.
	self deny: (method rawValues includesKey: 'type').
	self deny: (method asDictionary includesKey: 'type')
]

{ #category : 'tests - leaf options' }
ACP2DataTypesTest >> testAuthLoginParamsMethodSetsMethodId [

	| method dict |
	method := ACP2AuthMethod fromDictionary: {
			          ('type' -> 'agent').
			          ('methodId' -> 'oauth').
			          ('name' -> 'OAuth') } asDictionary.
	dict := (ACP2AuthLoginParams buildBy: [ :p | p method: method ]) asDictionary.
	self assert: dict equals: { ('methodId' -> 'oauth') } asDictionary
]
