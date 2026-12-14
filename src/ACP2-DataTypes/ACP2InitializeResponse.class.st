Class {
	#name : 'ACP2InitializeResponse',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'instance creation' }
ACP2InitializeResponse class >> fromDictionary: aDictionary [

	| instance |
	instance := super fromDictionary: aDictionary.
	instance rawValues at: 'capabilities' ifPresent: [ :dict |
		instance capabilities: (ACP2AgentCapabilities fromDictionary: dict) ].
	^ instance
]

{ #category : 'accessing' }
ACP2InitializeResponse >> capabilities [

	^ self rawValues at: 'capabilities' ifAbsentPut: [ ACP2AgentCapabilities new ]
]

{ #category : 'accessing' }
ACP2InitializeResponse >> capabilities: anObject [

	self rawValues at: 'capabilities' put: anObject
]

{ #category : 'accessing' }
ACP2InitializeResponse >> authMethods [
	"ACP2AuthMethod instances; empty when authMethods is absent, null or not an array.
	Like valuesAt:typed:in:, but an absent field is not written back into rawValues."

	^ self
		  dataTypeValuesFromRawArrayLikeValue:
		  (self rawValues at: 'authMethods' ifAbsent: [ #(  ) ])
		  for: ACP2AuthMethod
]

{ #category : 'testing' }
ACP2InitializeResponse >> isLoginSupported [
	"A non-empty authMethods list means the agent supports both auth/login and auth/logout."

	^ self authMethods notEmpty
]

{ #category : 'testing' }
ACP2InitializeResponse >> isLogoutSupported [

	^ self isLoginSupported
]

{ #category : 'accessing' }
ACP2InitializeResponse >> info [

	^ self rawValues at: 'info' ifAbsent: []
]

{ #category : 'accessing' }
ACP2InitializeResponse >> protocolVersion [

	^ self rawValues at: 'protocolVersion' ifAbsent: []
]

{ #category : 'converting' }
ACP2InitializeResponse >> asDictionary [

	| dict |
	dict := super asDictionary.
	self trimNested: self capabilities named: 'capabilities' in: dict.
	^ dict
]
