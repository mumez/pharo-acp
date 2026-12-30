"
I am the superclass of responses that report a session's configuration options.

Responsibility:
- I expose the sessionId and the session's configOptions (ACP2ConfigOption), which are the values in effect,
  including the initial configOptions the agent applied

Collaborators:
- ACP2SessionSetupResponse: my subclass, the response of session/new and session/resume
- ACP2ConfigOption: the typed element of configOptions
- ACP2Values: my superclass

Public API:
- sessionId - the session
- configOptions - the options as ACP2ConfigOption instances; empty when omitted or null
- configOptionAt: - the option with a given configId, or nil; compare its currentValue with an initial value
  to see whether the agent applied it (unknown ids and unaccepted values are ignored without an error)
"
Class {
	#name : 'ACP2BaseSessionResponse',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2BaseSessionResponse >> configOptions [

	^ self valuesAt: 'configOptions' typed: ACP2ConfigOption in: self rawValues
]

{ #category : 'accessing' }
ACP2BaseSessionResponse >> sessionId [

	^ self rawValues at: 'sessionId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2BaseSessionResponse >> configOptionAt: aConfigId [
	"Answer the ACP2ConfigOption whose configId is aConfigId, or nil.
	The agent ignores initial values it cannot apply without an error: to see whether one was applied,
	compare the currentValue of the answered option with the value that was sent."

	^ self configOptions
		  detect: [ :each | each configId = aConfigId ]
		  ifNone: [ nil ]
]
