"
I represent the authentication-related capabilities of an ACP v2 agent (capabilities.auth).

Responsibility:
- I tell whether the agent advertises authentication status (status): {} means the agent answers
  auth/status and may send auth/status_update notifications; omitted or null means it does not
- I keep unknown keys (and _meta) as they are
- I do NOT advertise auth/login or auth/logout: those are advertised by a non-empty authMethods
  list in the initialize response (see ACP2InitializeResponse >> isLoginSupported).

Collaborators:
- ACP2AgentCapabilities: holds me under 'auth'
- ACP2ClientConnection: asks (through ACP2AgentCapabilities >> isAuthStatusSupported) before sending auth/status
- ACP2Values: my superclass

Public API:
- status - the raw status capability value, or nil when omitted, null, or auth itself is not an object
- isStatusSupported - whether auth/status and auth/status_update are advertised
- enableStatus - advertise status (status: {})

Implementation Points:
- status is presence-based like ACP2SessionCapabilities >> delete: an explicit null is stored as nil
  and therefore means not supported. Unlike delete, only a dictionary counts as advertised, so a malformed
  value (false, true, a string) or a malformed auth object (not a JSON object) means not supported.
"
Class {
	#name : 'ACP2AgentAuthCapabilities',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'actions' }
ACP2AgentAuthCapabilities >> enableStatus [

	self rawValues at: 'status' put: Dictionary new
]

{ #category : 'testing' }
ACP2AgentAuthCapabilities >> isStatusSupported [
	"Only an object ({}) advertises status; null, omitted and malformed values (false, a string, ...) do not."

	^ self status isDictionary
]

{ #category : 'accessing' }
ACP2AgentAuthCapabilities >> status [
	"nil also when the auth object itself is malformed (not a JSON object)."

	self rawValues isDictionary ifFalse: [ ^ nil ].
	^ self rawValues at: 'status' ifAbsent: [  ]
]
