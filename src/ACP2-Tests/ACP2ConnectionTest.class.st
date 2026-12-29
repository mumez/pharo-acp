Class {
	#name : 'ACP2ConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'clientConnection',
		'agentTransport'
	],
	#category : 'ACP2-Tests',
	#package : 'ACP2-Tests'
}

{ #category : 'helpers' }
ACP2ConnectionTest >> agentRespondTo: aRequest with: aResult [
	"Send a success response back through the agent transport."

	agentTransport writeMessage: {
		'jsonrpc' -> '2.0'.
		'id' -> (aRequest at: 'id').
		'result' -> aResult
	} asDictionary
]

{ #category : 'helpers' }
ACP2ConnectionTest >> agentRespondTo: aRequest withError: anErrorDict [
	"Send an error response back through the agent transport."

	agentTransport writeMessage: {
		'jsonrpc' -> '2.0'.
		'id' -> (aRequest at: 'id').
		'error' -> anErrorDict
	} asDictionary
]

{ #category : 'helpers' }
ACP2ConnectionTest >> requestErrorAnsweredWith: anErrorDict [
	"Send a request, let the agent answer it with anErrorDict, and return the ACP2RequestError the caller caught."

	| sem caught |
	sem := Semaphore new.
	clientConnection startReadLoop.
	[
		[ clientConnection sendRequest: 'fail' params: Dictionary new ]
			on: ACP2RequestError
			do: [ :e | caught := e ].
		sem signal ] forkAt: Processor userBackgroundPriority.
	self agentRespondTo: agentTransport readMessage withError: anErrorDict.
	sem wait.
	self assert: caught isNotNil.
	^ caught
]

{ #category : 'helpers' }
ACP2ConnectionTest >> addBlockingHandlerNamed: aMethodName started: startedSemaphore release: releaseSemaphore [
	"Register a request handler that signals startedSemaphore and then blocks until releaseSemaphore is signaled."

	clientConnection messageProcessor
		addHandlerNamed: aMethodName
		block: [ :params |
			startedSemaphore signal.
			releaseSemaphore wait.
			{ ('done' -> true) } asDictionary ]
]

{ #category : 'helpers' }
ACP2ConnectionTest >> agentReadMessage [
	"Read the next message written by the client, failing instead of hanging if none arrives."

	^ agentTransport readMessageOrFail
]

{ #category : 'helpers' }
ACP2ConnectionTest >> agentSendCancelRequestFor: aRequestId [

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> '$/cancel_request').
			('params' -> { ('requestId' -> aRequestId) } asDictionary) }
			asDictionary
]

{ #category : 'helpers' }
ACP2ConnectionTest >> agentSendRequest: aMethodName id: aRequestId [

	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('id' -> aRequestId).
			('method' -> aMethodName).
			('params' -> Dictionary new) } asDictionary
]

{ #category : 'helpers' }
ACP2ConnectionTest >> assertSemaphore: aSemaphore signaledWithin: seconds [

	self deny: (aSemaphore waitTimeoutSeconds: seconds)
]

{ #category : 'running' }
ACP2ConnectionTest >> setUp [

	| pair |
	super setUp.
	pair := ACP2TestTransport loopbackPair.
	clientConnection := ACP2Connection on: pair first.
	agentTransport := pair second
]

{ #category : 'running' }
ACP2ConnectionTest >> tearDown [

	clientConnection close.
	super tearDown
]

{ #category : 'tests - connection close' }
ACP2ConnectionTest >> testCloseMarksConnectionAsClosed [

	clientConnection close.
	self assert: clientConnection isClosed
]

{ #category : 'tests - request response' }
ACP2ConnectionTest >> testConcurrentRequests [

	| result1 result2 sem req1 req2 firstReq secondReq |
	sem := Semaphore new.
	result1 := nil.
	result2 := nil.
	clientConnection startReadLoop.
	[
		result1 := clientConnection sendRequest: 'first' params: Dictionary new.
		sem signal
	] forkAt: Processor userBackgroundPriority.
	[
		result2 := clientConnection sendRequest: 'second' params: Dictionary new.
		sem signal
	] forkAt: Processor userBackgroundPriority.
	req1 := agentTransport readMessage.
	req2 := agentTransport readMessage.
	"Identify requests by method name regardless of arrival order"
	firstReq := { req1. req2 } detect: [ :r | (r at: 'method') = 'first' ].
	secondReq := { req1. req2 } detect: [ :r | (r at: 'method') = 'second' ].
	"Respond in reverse order to test ID-based matching"
	self agentRespondTo: secondReq with: { 'n' -> 2 } asDictionary.
	self agentRespondTo: firstReq with: { 'n' -> 1 } asDictionary.
	sem wait.
	sem wait.
	self assert: (result1 at: 'n') equals: 1.
	self assert: (result2 at: 'n') equals: 2
]

{ #category : 'tests - connection close' }
ACP2ConnectionTest >> testConnectionCloseRejectsPendingRequests [

	| sem caught |
	caught := nil.
	sem := Semaphore new.
	clientConnection startReadLoop.
	[
		[ clientConnection sendRequest: 'slow' params: Dictionary new ]
			on: ACP2RequestError
			do: [ :e | caught := e ].
		sem signal
	] forkAt: Processor userBackgroundPriority.
	"Wait for request to be sent"
	agentTransport readMessage.
	"Close the agent side"
	agentTransport close.
	sem wait.
	self assert: caught isNotNil.
	self assert: caught rpcMessage equals: 'Connection closed'
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingNotificationDispatch [

	| received sem |
	received := nil.
	sem := Semaphore new.
	clientConnection messageProcessor
		addHandlerNamed: 'test/event'
		block: [ :params |
			received := params.
			sem signal ].
	clientConnection startReadLoop.
	agentTransport writeMessage: {
		'jsonrpc' -> '2.0'.
		'method' -> 'test/event'.
		'params' -> { 'type' -> 'update' } asDictionary
	} asDictionary.
	sem wait.
	self assert: (received at: 'type') equals: 'update'
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestDispatch [

	| received sem response |
	received := nil.
	sem := Semaphore new.
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params |
			received := params.
			sem signal.
			{ 'pong' -> true } asDictionary ].
	clientConnection startReadLoop.
	agentTransport writeMessage: {
		'jsonrpc' -> '2.0'.
		'id' -> 99.
		'method' -> 'test/ping'.
		'params' -> { 'data' -> 42 } asDictionary
	} asDictionary.
	sem wait.
	self assert: (received at: 'data') equals: 42.
	response := agentTransport readMessage.
	self assert: (response at: 'id') equals: 99.
	self assert: ((response at: 'result') at: 'pong') equals: true
]

{ #category : 'tests - id' }
ACP2ConnectionTest >> testNextIdIsMonotonicallyIncreasing [

	| id1 id2 id3 |
	id1 := clientConnection nextId.
	id2 := clientConnection nextId.
	id3 := clientConnection nextId.
	self assert: id2 > id1.
	self assert: id3 > id2
]

{ #category : 'tests - request response' }
ACP2ConnectionTest >> testRequestErrorResponse [

	| caught |
	caught := self requestErrorAnsweredWith: {
			          ('code' -> -32601).
			          ('message' -> 'Method not found') } asDictionary.
	self assert: caught code equals: -32601
]

{ #category : 'tests - request response' }
ACP2ConnectionTest >> testRequestErrorResponseKeepsUnknownDataKeys [
	"error.data is kept as received: keys no known error data type defines are not dropped."

	| data |
	data := (self requestErrorAnsweredWith: {
			         ('code' -> -32000).
			         ('message' -> 'Quota exceeded').
			         ('data' -> {
				          ('quotaId' -> 'tokens-daily').
				          ('retryAfterSeconds' -> 3600).
				          ('vendorDetail' -> { ('plan' -> 'free') } asDictionary) }
				          asDictionary) } asDictionary) data.
	self assert: data keys asSet equals: #( 'quotaId' 'retryAfterSeconds' 'vendorDetail' ) asSet.
	self assert: (data at: 'retryAfterSeconds') equals: 3600.
	self assert: ((data at: 'vendorDetail') at: 'plan') equals: 'free'
]

{ #category : 'tests - request response' }
ACP2ConnectionTest >> testRequestResponseRoundTrip [

	| result sem request |
	result := nil.
	sem := Semaphore new.
	clientConnection startReadLoop.
	[
		result := clientConnection
			sendRequest: 'echo'
			params: { 'msg' -> 'hello' } asDictionary.
		sem signal
	] forkAt: Processor userBackgroundPriority.
	request := agentTransport readMessage.
	self agentRespondTo: request with: { 'reply' -> 'world' } asDictionary.
	sem wait.
	self assert: (result at: 'reply') equals: 'world'
]

{ #category : 'tests - sending' }
ACP2ConnectionTest >> testSendNotificationOmitsId [

	| sent |
	clientConnection sendNotification: 'notify' params: Dictionary new.
	sent := agentTransport readMessage.
	self deny: (sent includesKey: 'id')
]

{ #category : 'tests - sending' }
ACP2ConnectionTest >> testSendNotificationWritesJsonRpc [

	| sent |
	clientConnection sendNotification: 'test/notify' params: { 'a' -> 1 } asDictionary.
	sent := agentTransport readMessage.
	self assert: (sent at: 'jsonrpc') equals: '2.0'.
	self assert: (sent at: 'method') equals: 'test/notify'.
	self deny: (sent includesKey: 'id')
]

{ #category : 'tests - sending' }
ACP2ConnectionTest >> testSendRequestWritesJsonRpc [

	| sent |
	clientConnection startReadLoop.
	[ clientConnection sendRequest: 'test/method' params: { 'key' -> 'value' } asDictionary ]
		forkAt: Processor userBackgroundPriority.
	sent := agentTransport readMessage.
	self assert: (sent at: 'jsonrpc') equals: '2.0'.
	self assert: (sent at: 'method') equals: 'test/method'.
	self assert: ((sent at: 'params') at: 'key') equals: 'value'.
	self assert: (sent includesKey: 'id')
]

{ #category : 'helpers' }
ACP2ConnectionTest >> addCooperativeHandlerNamed: aMethodName started: startedSemaphore onWake: aBlock [
	"Register a request handler that waits until its request is cancelled, then answers aBlock value: token."

	clientConnection messageProcessor
		addHandlerNamed: aMethodName
		block: [ :params |
			| token wake |
			token := ACP2CancellationToken current.
			wake := Semaphore new.
			token whenCancelledDo: [ wake signal ].
			startedSemaphore signal.
			wake wait.
			aBlock value: token ]
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testIncomingRequestDoesNotBlockReadLoop [

	| started release notified |
	started := Semaphore new.
	release := Semaphore new.
	notified := Semaphore new.
	self addBlockingHandlerNamed: 'test/block' started: started release: release.
	clientConnection messageProcessor
		addHandlerNamed: 'test/event'
		block: [ :params | notified signal ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/block' id: 1.
	self assertSemaphore: started signaledWithin: 2.
	agentTransport writeMessage: {
			('jsonrpc' -> '2.0').
			('method' -> 'test/event').
			('params' -> Dictionary new) } asDictionary.
	self assertSemaphore: notified signaledWithin: 2.
	release signal.
	self assert: (self agentReadMessage at: 'id') equals: 1
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCompletedIncomingRequestIsUnregistered [

	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: 1.
	self assert: (self agentReadMessage at: 'id') equals: 1.
	self assert: clientConnection incomingRequestProcesses isEmpty
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCancelRequestRespondsWithRequestCancelled [

	| started response |
	started := Semaphore new.
	self
		addCooperativeHandlerNamed: 'test/wait'
		started: started
		onWake: [ :token |
			token signalIfCancelled.
			{ ('done' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/wait' id: 5.
	self assertSemaphore: started signaledWithin: 2.
	self agentSendCancelRequestFor: 5.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 5.
	self assert: ((response at: 'error') at: 'code') equals: -32800.
	self assert: clientConnection incomingRequestProcesses isEmpty
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCancelledHandlerCanReturnPartialResult [

	| started response |
	started := Semaphore new.
	self
		addCooperativeHandlerNamed: 'test/wait'
		started: started
		onWake: [ :token | { ('partial' -> token isCancelled) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/wait' id: 6.
	self assertSemaphore: started signaledWithin: 2.
	self agentSendCancelRequestFor: 6.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 6.
	self assert: ((response at: 'result') at: 'partial') equals: true
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCancelRequestIsNotSwallowedByErrorHandler [

	| started response |
	started := Semaphore new.
	self
		addCooperativeHandlerNamed: 'test/wait'
		started: started
		onWake: [ :token |
			[
			token signalIfCancelled.
			{ ('done' -> true) } asDictionary ]
				on: Error
				do: [ :e | e return: { ('swallowed' -> true) } asDictionary ] ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/wait' id: 8.
	self assertSemaphore: started signaledWithin: 2.
	self agentSendCancelRequestFor: 8.
	response := self agentReadMessage.
	self assert: ((response at: 'error') at: 'code') equals: -32800
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testHandlerIgnoringCancellationCompletesNormally [

	| started release response |
	started := Semaphore new.
	release := Semaphore new.
	self addBlockingHandlerNamed: 'test/block' started: started release: release.
	clientConnection startReadLoop.
	self agentSendRequest: 'test/block' id: 9.
	self assertSemaphore: started signaledWithin: 2.
	self agentSendCancelRequestFor: 9.
	release signal.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 9.
	self assert: ((response at: 'result') at: 'done') equals: true
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCancelRequestForUnknownIdIsIgnored [

	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendCancelRequestFor: 999.
	self agentSendRequest: 'test/ping' id: 1.
	self
		assert: ((self agentReadMessage at: 'result') at: 'pong')
		equals: true
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testDuplicateIncomingRequestIdIsRejected [

	| started release response |
	started := Semaphore new.
	release := Semaphore new.
	self addBlockingHandlerNamed: 'test/block' started: started release: release.
	clientConnection startReadLoop.
	self agentSendRequest: 'test/block' id: 7.
	self assertSemaphore: started signaledWithin: 2.
	self agentSendRequest: 'test/block' id: 7.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 7.
	self assert: ((response at: 'error') at: 'code') equals: -32600.
	self assert: clientConnection incomingRequestProcesses size equals: 1.
	release signal.
	self assert: (self agentReadMessage at: 'result') notNil
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testCloseTerminatesIncomingRequests [

	| started release process |
	started := Semaphore new.
	release := Semaphore new.
	self addBlockingHandlerNamed: 'test/block' started: started release: release.
	clientConnection startReadLoop.
	self agentSendRequest: 'test/block' id: 1.
	self assertSemaphore: started signaledWithin: 2.
	process := clientConnection incomingRequestProcesses at: 1.
	clientConnection close.
	self assert: process isTerminated.
	self assert: clientConnection incomingRequestProcesses isEmpty
]

{ #category : 'tests - cancellation' }
ACP2ConnectionTest >> testTerminateIncomingRequests [

	| started release process |
	started := Semaphore new.
	release := Semaphore new.
	self addBlockingHandlerNamed: 'test/block' started: started release: release.
	clientConnection startReadLoop.
	self agentSendRequest: 'test/block' id: 1.
	self assertSemaphore: started signaledWithin: 2.
	process := clientConnection incomingRequestProcesses at: 1.
	clientConnection terminateIncomingRequests.
	self assert: process isTerminated.
	self assert: clientConnection incomingRequestProcesses isEmpty.
	self deny: clientConnection isClosed
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestForUnknownMethodReturnsErrorResponse [

	| response |
	clientConnection startReadLoop.
	self agentSendRequest: 'test/unknown' id: 3.
	response := self agentReadMessage.
	self assert: (response at: 'jsonrpc') equals: '2.0'.
	self assert: (response at: 'id') equals: 3.
	self assert: ((response at: 'error') at: 'code') equals: -32601.
	self deny: (response includesKey: 'result')
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestHandlerErrorReturnsErrorResponse [

	| response |
	clientConnection messageProcessor
		addHandlerNamed: 'test/fail'
		block: [ :params | Error signal: 'boom' ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/fail' id: 4.
	response := self agentReadMessage.
	self assert: (response at: 'jsonrpc') equals: '2.0'.
	self assert: (response at: 'id') equals: 4.
	self assert: ((response at: 'error') at: 'code') isInteger.
	self assert: clientConnection incomingRequestProcesses isEmpty
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestErrorKeepsRequestErrorCode [
	"An ACP2RequestError signaled by a handler is answered with its own code, message, and data."

	| response |
	clientConnection messageProcessor
		addHandlerNamed: 'test/invalid'
		block: [ :params |
			(ACP2RequestError code: -32602 message: 'Bad mode' data: 'form') signal ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/invalid' id: 5.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 5.
	self assert: ((response at: 'error') at: 'code') equals: -32602.
	self assert: ((response at: 'error') at: 'message') equals: 'Bad mode'.
	self assert: ((response at: 'error') at: 'data') equals: 'form'
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithNullIdIsRejected [
	"ACP v2 request IDs are strings or integers; a request without a usable id is answered with id null."

	| called response |
	called := false.
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params |
			called := true.
			Dictionary new ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: nil.
	response := self agentReadMessage.
	self assert: (response includesKey: 'id').
	self assert: (response at: 'id') isNil.
	self assert: ((response at: 'error') at: 'code') equals: -32600.
	self deny: called.
	self assert: clientConnection incomingRequestProcesses isEmpty
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithFractionalIdIsRejected [

	| response |
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: 1.5.
	response := self agentReadMessage.
	self assert: (response at: 'id') isNil.
	self assert: ((response at: 'error') at: 'code') equals: -32600
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithIntegerValuedFloatIdIsAccepted [
	"JSON 2.0 is an integer id (STONJSON decodes it as a Float); it is accepted and echoed back."

	| response |
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: 2.0.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 2.0.
	self assert: ((response at: 'result') at: 'pong')
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithLargeIntegerIdIsAccepted [
	"Integers are exact at any size, so one beyond 2^53 is echoed back unchanged."

	| largeId response |
	largeId := (2 raisedTo: 53) + 1.
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: largeId.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: largeId.
	self assert: ((response at: 'result') at: 'pong')
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithLargestExactFloatIdIsAccepted [

	| largestId response |
	largestId := ((2 raisedTo: 53) - 1) asFloat.
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	{ largestId. largestId negated } do: [ :each |
		self agentSendRequest: 'test/ping' id: each.
		response := self agentReadMessage.
		self assert: (response at: 'id') equals: each.
		self assert: ((response at: 'result') at: 'pong') ]
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithInexactFloatIdIsRejected [
	"From 2^53 on, two different ids can be read as the same Float."

	| called response |
	called := false.
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params |
			called := true.
			Dictionary new ].
	clientConnection startReadLoop.
	{ (2 raisedTo: 53) asFloat. (2 raisedTo: 53) asFloat negated. 1.0e300 } do: [ :each |
		self agentSendRequest: 'test/ping' id: each.
		response := self agentReadMessage.
		self assert: (response at: 'id') isNil.
		self assert: ((response at: 'error') at: 'code') equals: -32600 ].
	self deny: called
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithNonFiniteIdIsRejected [

	| response |
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: Float infinity.
	response := self agentReadMessage.
	self assert: (response at: 'id') isNil.
	self assert: ((response at: 'error') at: 'code') equals: -32600
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestWithStringIdIsAccepted [

	| response |
	clientConnection messageProcessor
		addHandlerNamed: 'test/ping'
		block: [ :params | { ('pong' -> true) } asDictionary ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/ping' id: 'req-1'.
	response := self agentReadMessage.
	self assert: (response at: 'id') equals: 'req-1'.
	self assert: ((response at: 'result') at: 'pong')
]

{ #category : 'tests - connection close' }
ACP2ConnectionTest >> testNotificationsBeforeEndOfStreamAreDispatched [
	"Notifications the agent wrote just before ending its stream reach their handler before the connection closes."

	| received |
	received := OrderedCollection new.
	clientConnection messageProcessor
		addHandlerNamed: 'test/event'
		block: [ :params | received add: (params at: 'n') ].
	1 to: 3 do: [ :n |
		agentTransport writeMessage: {
				('jsonrpc' -> '2.0').
				('method' -> 'test/event').
				('params' -> { ('n' -> n) } asDictionary) } asDictionary ].
	agentTransport close.
	clientConnection startReadLoop.
	self deny: (clientConnection closeSemaphore waitTimeoutSeconds: 2).
	self assert: received asArray equals: #( 1 2 3 ).
	self assert: clientConnection isClosed
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestErrorKeepsStructuredData [

	| response |
	clientConnection messageProcessor
		addHandlerNamed: 'test/session'
		block: [ :params | (ACP2RequestError sessionNotFound: 'sess-404') signal ].
	clientConnection startReadLoop.
	self agentSendRequest: 'test/session' id: 6.
	response := self agentReadMessage.
	self assert: ((response at: 'error') at: 'code') equals: -32002.
	self
		assert: ((response at: 'error') at: 'data')
		equals: { ('sessionId' -> 'sess-404') } asDictionary
]

{ #category : 'tests - incoming' }
ACP2ConnectionTest >> testIncomingRequestErrorWithoutDataOmitsData [

	| response |
	clientConnection startReadLoop.
	self agentSendRequest: 'test/unknown' id: 7.
	response := self agentReadMessage.
	self deny: ((response at: 'error') includesKey: 'data')
]
