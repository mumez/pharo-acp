"
I represent the response to a session/options request.

Responsibility:
- I expose a snapshot of the config options (and, for information, the commands) the session would have
- The values and commands in the response of session/new or session/resume are the ones that count

Collaborators:
- ACP2ClientConnection: creates me from the raw result of #querySessionOptions:
- ACP2ConfigOption: the typed element of configOptions
- ACP2AvailableCommand: the typed element of availableCommands
- ACP2Values: my superclass

Public API:
- configOptions - the options as ACP2ConfigOption instances; empty when omitted or null
- availableCommands - the commands as ACP2AvailableCommand instances; may be partial; empty when omitted or null
- configOptionAt: - the option with a given configId, or nil
"
Class {
	#name : 'ACP2SessionOptionsResponse',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionOptionsResponse >> availableCommands [

	^ self valuesAt: 'availableCommands' typed: ACP2AvailableCommand in: self rawValues
]

{ #category : 'accessing' }
ACP2SessionOptionsResponse >> configOptionAt: aConfigId [
	"Answer the ACP2ConfigOption whose configId is aConfigId, or nil.
	This is a snapshot: the values in the session/new or session/resume response are the ones that count."

	^ self configOptions
		  detect: [ :each | each configId = aConfigId ]
		  ifNone: [ nil ]
]

{ #category : 'accessing' }
ACP2SessionOptionsResponse >> configOptions [

	^ self valuesAt: 'configOptions' typed: ACP2ConfigOption in: self rawValues
]
