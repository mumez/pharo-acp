"
I represent the params of session/new in ACP v2.

Public API (besides what I inherit from ACP2SessionSetupParams):
- additionalDirectories / additionalDirectories: - additional workspace roots
"
Class {
	#name : 'ACP2SessionParams',
	#superclass : 'ACP2SessionSetupParams',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionParams >> additionalDirectories [

	^ self rawValues at: 'additionalDirectories' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
ACP2SessionParams >> additionalDirectories: anArray [

	self rawValues at: 'additionalDirectories' put: anArray
]
