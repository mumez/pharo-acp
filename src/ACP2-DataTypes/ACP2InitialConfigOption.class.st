"
I represent one initial config option value sent in the configOptions of session/new or session/resume (InitialSessionConfigOption).

Responsibility:
- I carry the value chosen for one option before the session is set up: session/set_config_option without sessionId
- I always carry a type, which v2 requires: 'id' for select options, 'boolean' for boolean options, or an extension type

Collaborators:
- ACP2BaseSessionParams: holds me in its configOptions, in the order I was added
- ACP2ClientConnection: checks my shape (configId and type strings, a value key) before sending me
- ACP2SessionOptionsResponse, ACP2SessionSetupResponse: the agent's options whose configId and values I pick
- ACP2Values: my superclass

Public API:
- configId / configId: - the id of the option (ACP2ConfigOption >> configId)
- type / type: - 'id', 'boolean' or an extension type
- value / value: - the value; any object, nil included
- idValue: - set a select option's value id (type 'id')
- booleanValue: - set a boolean option's value (type 'boolean')

Implementation Points:
- The agent ignores an unknown configId, a type that does not match the option, or a value it does not accept,
  without an error. Compare the configOptions of the setup response (configOptionAt:) to see whether I was applied.
"
Class {
	#name : 'ACP2InitialConfigOption',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2InitialConfigOption >> booleanValue: aBoolean [

	self type: 'boolean'.
	self value: aBoolean
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> configId [

	^ self rawValues at: 'configId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> configId: aString [

	self rawValues at: 'configId' put: aString
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> idValue: aString [

	self type: 'id'.
	self value: aString
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> type [

	^ self rawValues at: 'type' ifAbsent: []
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> type: aString [

	self rawValues at: 'type' put: aString
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> value [

	^ self rawValues at: 'value' ifAbsent: []
]

{ #category : 'accessing' }
ACP2InitialConfigOption >> value: anObject [

	self rawValues at: 'value' put: anObject
]
