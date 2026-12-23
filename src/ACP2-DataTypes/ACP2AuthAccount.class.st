"
I represent one account or credential an ACP v2 agent reports in an authentication status (AuthAccount),
such as a signed-in user account or an API key.

Responsibility:
- I give typed access to the account fields: label (required), and the optional description, active,
  name, email and organization. An omitted field and an explicit null both answer nil.
- I tell whether the account is in use (#isActive)
- I keep personal data out of my printString: it shows only label and active

Collaborators:
- ACP2AuthStatus: answers me from #accounts
- ACP2TranscriptHandler: writes my label, description and active
- ACP2Values: my superclass

Public API:
- label / description / active / name / email / organization - the raw values as received
- isActive - true only when active is true
- printableLabel - the label for display, or <non-string> when it is not a String
- asDictionary - the raw values as received (including name / email / organization and _meta)

Implementation Points:
- All fields are for display only. Clients MUST NOT use them as stable account identifiers.
- Clients SHOULD NOT log name, email or organization, or send them elsewhere (e.g. telemetry).
  #printOn: is therefore overridden; the accessors and #asDictionary still answer them unchanged.
  A label or active that is not a String / Boolean is printed as a placeholder, never by its contents.
"
Class {
	#name : 'ACP2AuthAccount',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2AuthAccount >> active [

	^ self rawValues at: 'active' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthAccount >> description [

	^ self rawValues at: 'description' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthAccount >> email [

	^ self rawValues at: 'email' ifAbsent: [  ]
]

{ #category : 'testing' }
ACP2AuthAccount >> isActive [

	^ self active = true
]

{ #category : 'accessing' }
ACP2AuthAccount >> label [

	^ self rawValues at: 'label' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthAccount >> name [

	^ self rawValues at: 'name' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthAccount >> organization [

	^ self rawValues at: 'organization' ifAbsent: [  ]
]

{ #category : 'printing' }
ACP2AuthAccount >> printOn: aStream [
	"Show only label and active: name, email, organization, _meta and unknown keys may be personal data."

	aStream
		nextPutAll: self class name;
		nextPutAll: '(label: ';
		print: self printableLabel;
		nextPutAll: ' active: ';
		print: ((#( nil true false ) identityIncludes: self active)
				 ifTrue: [ self active ]
				 ifFalse: [ '<non-boolean>' ]);
		nextPut: $)
]

{ #category : 'printing' }
ACP2AuthAccount >> printableLabel [
	"The label when it is a String (or nil); a placeholder otherwise, since another object may carry personal data."

	^ (self label isNil or: [ self label isString ])
		  ifTrue: [ self label ]
		  ifFalse: [ '<non-string>' ]
]
