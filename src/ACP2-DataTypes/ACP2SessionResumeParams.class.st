"
I represent the params of session/resume in ACP v2.

Public API (besides what I inherit from ACP2SessionSetupParams):
- sessionId / sessionId: - the session to resume
- replayFrom / replayFrom: - where conversation replay begins
"
Class {
	#name : 'ACP2SessionResumeParams',
	#superclass : 'ACP2SessionSetupParams',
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
ACP2SessionResumeParams >> replayFrom [

	^ self rawValues at: 'replayFrom' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionResumeParams >> replayFrom: aDictionary [

	self rawValues at: 'replayFrom' put: aDictionary
]
