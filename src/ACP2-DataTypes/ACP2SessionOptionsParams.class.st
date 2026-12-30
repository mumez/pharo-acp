"
I represent the parameters of a session/options request.

Responsibility:
- I describe the session whose config options the client wants to see, without creating or resuming it
- Without sessionId (or with nil) I ask for the options of a new session; with a sessionId, for the options
  session/resume would have with the same cwd and additionalDirectories. The session need not be open on the connection

Collaborators:
- ACP2ClientConnection: builds me via #querySessionOptionsBy: and checks my additionalDirectories before sending me
- ACP2Request: converts me to the request params dictionary
- ACP2Values: my superclass

Public API:
- cwd / cwd: - working directory (an absolute path; required, but left to the agent to check)
- additionalDirectories / additionalDirectories: - additional workspace roots; omitted when unset
- sessionId / sessionId: - the session to resume, or nil for a new session; omitted when unset

Implementation Points:
- Unlike session/new and session/resume, I carry no mcpServers
"
Class {
	#name : 'ACP2SessionOptionsParams',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SessionOptionsParams >> additionalDirectories [

	^ self rawValues at: 'additionalDirectories' ifAbsent: [ #(  ) ]
]

{ #category : 'accessing' }
ACP2SessionOptionsParams >> additionalDirectories: anArray [
	"Absolute paths. Send only when the agent advertises session.additionalDirectories."

	self rawValues at: 'additionalDirectories' put: anArray
]

{ #category : 'accessing' }
ACP2SessionOptionsParams >> cwd [

	^ self rawValues at: 'cwd' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionOptionsParams >> cwd: aString [

	self rawValues at: 'cwd' put: aString
]

{ #category : 'accessing' }
ACP2SessionOptionsParams >> sessionId [

	^ self rawValues at: 'sessionId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SessionOptionsParams >> sessionId: aStringOrNil [

	self rawValues at: 'sessionId' put: aStringOrNil
]
