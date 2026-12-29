"
I am the bidirectional JSON-RPC engine that drives all communication with an ACP agent.

Responsibility:
- I maintain a background read loop that continuously reads incoming messages from the transport
- I dispatch responses to pending requests (via Semaphore signaling) and route incoming requests/notifications to a JRPCMessageProcessor
- I handle each incoming request in its own forked process, so a blocking handler does not stop the read loop
- I cancel an incoming request's ACP2CancellationToken when the agent sends $/cancel_request for it
- I assign monotonically increasing IDs to outgoing requests and track them in a pending requests dictionary
- I handle connection closure gracefully, rejecting all outstanding pending requests

Collaborators:
- ACP2NdJsonTransport: my transport layer — I read and write JSON messages through it
- ACP2PendingRequest: one instance per in-flight request; I resolve or reject it when the response arrives
- JRPCMessageProcessor: I delegate incoming requests and notifications to it for handler dispatch
- ACP2IncomingRequest: one per running incoming request, holding its id, process, and ACP2CancellationToken
- ACP2CancellationToken: bound as ACP2CurrentCancellationToken while an incoming request's handler runs
- ACP2RequestCancelled: when it escapes from a handler, I respond with error code -32800

Public API and Key Messages:
- #startReadLoop - fork a background process at lowIOPriority to read messages continuously
- #sendRequest:params: - send a JSON-RPC request; blocks caller until the response arrives
- #sendNotification:params: - send a fire-and-forget notification (no response expected)
- #close - terminate the read loop, the transport, and any running incoming request processes
- #cancelIncomingRequest: - cancel a running incoming request (as if $/cancel_request was received)
- #incomingRequestProcesses - copy of the running incoming request processes, keyed by request id
- #terminateIncomingRequests - emergency cleanup: terminate all running incoming request processes
- #waitForClose - block until the connection is closed (useful for scripting)

Internal Representation:
- transport - the ACP2NdJsonTransport used for I/O
- pendingRequests - Dictionary mapping request id → ACP2PendingRequest
- messageProcessor - JRPCMessageProcessor for dispatching incoming requests/notifications
- id - monotonically increasing request ID counter
- readProcess - the background Process running the read loop
- isClosed - true once close has been called
- closeSemaphore - signaled when the connection closes
- incomingRequests - Dictionary mapping incoming request id → ACP2IncomingRequest
- incomingRequestsMutex - Mutex guarding incomingRequests

Implementation Points:
- The read loop runs at lowIOPriority to keep the Pharo IDE responsive
- Error in message processing sends a JSON-RPC error response back to the agent (for requests only)
- An ACP2RequestError signaled by a handler is answered with its code, message, and data
- Incoming request processes run at userSchedulingPriority; notifications stay in the read loop to keep their order
- A process is registered before it starts and unregisters itself before writing its response,
  so every running handler process can be found for cancellation or cleanup
- Cancellation is cooperative: I only cancel the token; I never interrupt the handler process
- An incoming request whose id is already running is rejected with -32600
- An incoming request whose id is not a string or an integer (e.g. null or 1.5) is rejected with -32600 and id null; an integer-valued Float such as 2.0 counts as an integer, unless it is beyond 2^53 - 1, where Floats are no longer exact
- On connection closed, all pending requests are rejected with code -32000
"
Class {
	#name : 'ACP2Connection',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'messageProcessor',
		'pendingRequests',
		'id',
		'readProcess',
		'isClosed',
		'closeSemaphore',
		'incomingRequests',
		'incomingRequestsMutex'
	],
	#pools : [
		'JRPCConstantsSharedPool'
	],
	#category : 'ACP2-Connection',
	#package : 'ACP2-Connection'
}

{ #category : 'instance creation' }
ACP2Connection class >> on: anACPNdJsonTransport [

	^ self new
		  transport: anACPNdJsonTransport;
		  yourself
]

{ #category : 'accessing' }
ACP2Connection class >> cancelRequestMethod [

	^ '$/cancel_request'
]

{ #category : 'operations' }
ACP2Connection >> cancelIncomingRequest: aRequestId [
	"Cancel the token of a running incoming request. Unknown or finished requests are ignored."

	(incomingRequestsMutex critical: [
		 incomingRequests at: aRequestId ifAbsent: [ nil ] ]) ifNotNil: [ :request |
		request cancel ]
]

{ #category : 'operations' }
ACP2Connection >> close [

	self isClosed: true.
	self transport ifNotNil: [ :t | t close ].
	self terminateIncomingRequests.
	self readProcess ifNotNil: [ :p | p terminate ]
]

{ #category : 'accessing' }
ACP2Connection >> closeSemaphore [

	^ closeSemaphore
]

{ #category : 'private' }
ACP2Connection >> handleConnectionClosed [

	self isClosed: true.
	self pendingRequests valuesDo: [ :pending |
		pending rejectWith: {
			'code' -> -32000.
			'message' -> 'Connection closed'
		} asDictionary ].
	self pendingRequests removeAll.
	self terminateIncomingRequests.
	self closeSemaphore signal
]

{ #category : 'private' }
ACP2Connection >> errorResponseForId: anId code: aCode message: aString [

	^ self errorResponseForId: anId code: aCode message: aString data: nil
]

{ #category : 'private' }
ACP2Connection >> errorResponseForId: anId code: aCode message: aString data: aData [
	"The error's data is included only when present."

	| error |
	error := {
		         ('code' -> aCode).
		         ('message' -> aString) } asDictionary.
	aData ifNotNil: [ error at: 'data' put: aData ].
	^ {
		  ('jsonrpc' -> '2.0').
		  ('id' -> anId).
		  ('error' -> error) } asDictionary
]

{ #category : 'private' }
ACP2Connection >> handleCancelRequest: message [

	| params |
	params := message at: 'params' ifAbsent: [ ^ self ].
	(params isDictionary and: [ params includesKey: 'requestId' ]) ifTrue: [
		self cancelIncomingRequest: (params at: 'requestId') ]
]

{ #category : 'private' }
ACP2Connection >> handleIncomingNotification: message [
	"Dispatch incoming notification via JRPCMessageProcessor using object API.
	 $/cancel_request is handled here and not forwarded."

	| notification |
	(message at: 'method') = self class cancelRequestMethod ifTrue: [
		^ self handleCancelRequest: message ].
	notification := JRPCNotificationObject new
		method: (message at: 'method');
		params: { message at: 'params' ifAbsent: [ Dictionary new ] };
		yourself.
	self messageProcessor handleJRPCNotificationObject: notification
]

{ #category : 'private' }
ACP2Connection >> handleIncomingRequest: message [
	"Handle the request in its own process so that a blocking handler does not stop the read loop.
	 The process is registered before it starts, so it can always be found for cancellation or cleanup."

	| requestId token process |
	requestId := message at: 'id'.
	(self isValidRequestId: requestId) ifFalse: [
		^ self transport writeMessage: (self
				   errorResponseForId: nil
				   code: InvalidRequest
				   message: 'ACP v2 request IDs must be strings or integers') ].
	token := ACP2CancellationToken new.
	process := [ self processIncomingRequest: message token: token ] newProcess.
	process
		priority: Processor userSchedulingPriority;
		name: 'ACP incoming request ' , requestId printString.
	(self registerIncomingRequest:
		 (ACP2IncomingRequest id: requestId process: process token: token)) ifFalse: [
		^ self transport writeMessage: (self
				   errorResponseForId: requestId
				   code: InvalidRequest
				   message: 'Duplicate request id: ' , requestId printString) ].
	process resume
]

{ #category : 'accessing' }
ACP2Connection >> incomingRequestProcesses [
	"Answer a copy of the running incoming request processes, keyed by request id."

	^ incomingRequestsMutex critical: [
		  incomingRequests collect: [ :each | each process ] ]
]

{ #category : 'testing' }
ACP2Connection >> isValidRequestId: anObject [
	"ACP v2 request IDs are strings or integers; null and fractional numbers are not allowed.
	 STONJSON decodes JSON 2.0 as a Float, so finite integer-valued Floats are integers too, but only
	 up to 2^53 - 1: beyond it, two different ids can be read as the same Float. Integers are exact at
	 any size, so they are not limited (the TypeScript SDK limits every number, see Number.isSafeInteger)."

	anObject isString ifTrue: [ ^ true ].
	anObject isInteger ifTrue: [ ^ true ].
	^ anObject isFloat and: [
		  anObject isFinite and: [
			  anObject fractionPart isZero and: [ anObject abs < (2 raisedTo: 53) ] ] ]
]

{ #category : 'private' }
ACP2Connection >> processIncomingRequest: message token: aToken [
	"Run in the forked process, with aToken bound as ACP2CurrentCancellationToken."

	| requestId response |
	requestId := message at: 'id'.
	response := [
	            ACP2CurrentCancellationToken
		            value: aToken
		            during: [ self responseForIncomingRequest: message ] ]
		            on: ACP2RequestCancelled , Error
		            do: [ :e |
			            e return: (self
					             errorResponseForId: requestId
					             code: ((e isKindOf: ACP2RequestCancelled)
							              ifTrue: [ ACP2RequestCancelled code ]
							              ifFalse: [ InternalError ])
					             message: e messageText) ].
	self unregisterIncomingRequest: requestId.
	[ self transport writeMessage: response ]
		on: Error
		do: [ :e | self isClosed ifFalse: [ e pass ] ]
]

{ #category : 'private' }
ACP2Connection >> registerIncomingRequest: anIncomingRequest [
	"Answer false if a request with the same id is already running."

	^ incomingRequestsMutex critical: [
		  (incomingRequests includesKey: anIncomingRequest id)
			  ifTrue: [ false ]
			  ifFalse: [
				  incomingRequests at: anIncomingRequest id put: anIncomingRequest.
				  true ] ]
]

{ #category : 'private' }
ACP2Connection >> responseForIncomingRequest: message [
	"Dispatch incoming request via JRPCMessageProcessor using object API.
	 Params are wrapped in an array for JRPCBlockHandler compatibility."

	| request response |
	request := JRPCRequestObject new
		method: (message at: 'method');
		id: (message at: 'id');
		params: { message at: 'params' ifAbsent: [ Dictionary new ] };
		yourself.
	response := self messageProcessor handleJRPCRequestObject: request.
	response isError ifTrue: [
		^ self
			  errorResponseForId: response id
			  code: response error code
			  message: response error message
			  data: response error data ].
	^ {
		'jsonrpc' -> '2.0'.
		'id' -> response id.
		'result' -> response result
	} asDictionary
]

{ #category : 'private' }
ACP2Connection >> handleResponse: message [

	| responseId pending |
	responseId := message at: 'id' ifAbsent: [ ^ self ].
	pending := self pendingRequests at: responseId ifAbsent: [ ^ self ].
	(message includesKey: 'result')
		ifTrue: [ pending resolveWith: (message at: 'result') ]
		ifFalse: [
			(message includesKey: 'error')
				ifTrue: [ pending rejectWith: (message at: 'error') ] ]
]

{ #category : 'accessing' }
ACP2Connection >> id [

	^ id
]

{ #category : 'accessing' }
ACP2Connection >> id: anInteger [

	id := anInteger
]

{ #category : 'initialization' }
ACP2Connection >> initialize [

	super initialize.
	pendingRequests := Dictionary new.
	id := 0.
	isClosed := false.
	closeSemaphore := Semaphore new.
	messageProcessor := JRPCMessageProcessor new.
	incomingRequests := Dictionary new.
	incomingRequestsMutex := Mutex new
]

{ #category : 'testing' }
ACP2Connection >> isClosed [

	^ isClosed
]

{ #category : 'accessing' }
ACP2Connection >> isClosed: aBoolean [

	isClosed := aBoolean
]

{ #category : 'accessing' }
ACP2Connection >> messageProcessor [

	^ messageProcessor
]

{ #category : 'private' }
ACP2Connection >> nextId [

	self id: self id + 1.
	^ self id
]

{ #category : 'accessing' }
ACP2Connection >> pendingRequests [

	^ pendingRequests
]

{ #category : 'read loop' }
ACP2Connection >> processMessage: message [

	(message includesKey: 'method')
		ifTrue: [
			(message includesKey: 'id')
				ifTrue: [ self handleIncomingRequest: message ]
				ifFalse: [ self handleIncomingNotification: message ] ]
		ifFalse: [
			(message includesKey: 'id')
				ifTrue: [ self handleResponse: message ] ]
]

{ #category : 'read loop' }
ACP2Connection >> readLoop [

	[ self isClosed not ] whileTrue: [
			| message |
			message := self transport readMessage.
			message
				ifNil: [ self handleConnectionClosed ]
				ifNotNil: [
					[ self processMessage: message ]
						on: Error
						do: [ :e |
							(message includesKey: 'id') ifTrue: [
								self sendErrorResponseForId: (message at: 'id') error: e ] ] ] ]
]

{ #category : 'accessing' }
ACP2Connection >> readProcess [

	^ readProcess
]

{ #category : 'accessing' }
ACP2Connection >> readProcess: aProcess [

	readProcess := aProcess
]

{ #category : 'private' }
ACP2Connection >> sendErrorResponseForId: anId error: anError [

	self transport writeMessage:
		(self errorResponseForId: anId code: InternalError message: anError messageText)
]

{ #category : 'sending' }
ACP2Connection >> sendNotification: method params: params [

	self transport writeMessage: {
		'jsonrpc' -> '2.0'.
		'method' -> method.
		'params' -> params
	} asDictionary
]

{ #category : 'sending' }
ACP2Connection >> sendRequest: method params: params [

	| requestId pending |
	requestId := self nextId.
	pending := ACP2PendingRequest new.
	self pendingRequests at: requestId put: pending.
	self transport writeMessage: {
		'jsonrpc' -> '2.0'.
		'id' -> requestId.
		'method' -> method.
		'params' -> params
	} asDictionary.
	^ [ pending wait ]
		  ensure: [ self pendingRequests removeKey: requestId ifAbsent: [  ] ]
]

{ #category : 'read loop' }
ACP2Connection >> startReadLoop [

	self readProcess: ([self readLoop] forkAt: Processor lowIOPriority named: 'ACP readLoop')
]

{ #category : 'operations' }
ACP2Connection >> terminateIncomingRequests [
	"Terminate all running incoming request processes without responding.
	 Used on close and as an emergency cleanup; the calling process itself is never terminated."

	| requests |
	requests := incomingRequestsMutex critical: [
		            | all |
		            all := incomingRequests values.
		            incomingRequests removeAll.
		            all ].
	requests do: [ :each | each terminate ]
]

{ #category : 'accessing' }
ACP2Connection >> transport [

	^ transport
]

{ #category : 'accessing' }
ACP2Connection >> transport: anACPNdJsonTransport [

	transport := anACPNdJsonTransport
]

{ #category : 'private' }
ACP2Connection >> unregisterIncomingRequest: aRequestId [

	incomingRequestsMutex critical: [
		incomingRequests removeKey: aRequestId ifAbsent: [  ] ]
]

{ #category : 'operations' }
ACP2Connection >> waitForClose [

	self closeSemaphore wait
]
