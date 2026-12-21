"
I represent an ACP v2 authentication status: the result of auth/status (AuthStatusResponse) and the
params of an auth/status_update notification (AuthStatusUpdateNotification), which share their fields.

Responsibility:
- I answer the state as received, and classify it: authenticated, unauthenticated, not_required, or unknown.
  A value I do not recognize (including a '_'-prefixed custom value) and a missing state are unknown, as the
  spec requires clients to treat unrecognized values as unknown.
- I decode accounts into ACP2AuthAccount objects
- I keep personal data out of my printString: it shows only the state and each account's label

Collaborators:
- ACP2ClientConnection: answers me from #authStatus / #authStatus:, and passes me to the handler's #authStatusUpdate:
- ACP2ClientHandler: receives me in #authStatusUpdate:
- ACP2AuthAccount: the entries of my accounts
- ACP2Values: my superclass

Public API:
- state - the raw state value, or nil
- printableState - the state for display, or <non-string> when it is not a String
- isAuthenticated / isUnauthenticated / isNotRequired - true only for an exact match
- isUnknown - true for 'unknown', any other value, and a missing state
- accounts - ACP2AuthAccount objects; empty when omitted, null or not an array (non-Dictionary entries are dropped)
- asDictionary - the raw values as received

Implementation Points:
- Each status is a complete snapshot for the whole connection (not per session); I do not merge with earlier ones.
- Account fields are for display only and MUST NOT be used as stable identifiers; see ACP2AuthAccount.
- #printOn: is overridden so that name / email / organization, _meta and unknown keys are never printed.
  A state or label that is not a String is printed as <non-string>, since it could be an object holding them.
"
Class {
	#name : 'ACP2AuthStatus',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2AuthStatus >> accounts [

	^ self
		  dataTypeValuesFromRawArrayLikeValue: (self rawValues at: 'accounts' ifAbsent: [  ])
		  for: ACP2AuthAccount
]

{ #category : 'testing' }
ACP2AuthStatus >> isAuthenticated [

	^ self state = 'authenticated'
]

{ #category : 'testing' }
ACP2AuthStatus >> isNotRequired [

	^ self state = 'not_required'
]

{ #category : 'testing' }
ACP2AuthStatus >> isUnauthenticated [

	^ self state = 'unauthenticated'
]

{ #category : 'testing' }
ACP2AuthStatus >> isUnknown [
	"Clients MUST treat a state they do not recognize as unknown."

	^ (self isAuthenticated or: [ self isUnauthenticated or: [ self isNotRequired ] ]) not
]

{ #category : 'printing' }
ACP2AuthStatus >> printOn: aStream [
	"Show only the state and the account labels: other account fields, _meta and unknown keys may be personal data."

	aStream
		nextPutAll: self class name;
		nextPutAll: '(state: ';
		print: self printableState;
		nextPutAll: ' accounts: ';
		print: (self accounts collect: [ :each | each printableLabel ]) asArray;
		nextPut: $)
]

{ #category : 'printing' }
ACP2AuthStatus >> printableState [
	"The state when it is a String (or nil); a placeholder otherwise, since another object may carry personal data."

	^ (self state isNil or: [ self state isString ])
		  ifTrue: [ self state ]
		  ifFalse: [ '<non-string>' ]
]

{ #category : 'accessing' }
ACP2AuthStatus >> state [

	^ self rawValues at: 'state' ifAbsent: [  ]
]
