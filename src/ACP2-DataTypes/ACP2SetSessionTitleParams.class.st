"
I represent the parameters of a session/set_title request.

Responsibility:
- I identify the session to rename (the 'sessionId' field is inherited) and carry the new plain-text 'title'
- The session does not have to be open on the connection (e.g. one found with session/list)

Collaborators:
- ACP2ClientConnection: builds me via #setSessionTitleBy:
- ACP2Request: converts me to the request params dictionary
- ACP2SessionIdParams: my superclass

Public API:
- title / title: - the title to set; the agent may normalize it (e.g. trim or truncate)
"
Class {
	#name : 'ACP2SetSessionTitleParams',
	#superclass : 'ACP2SessionIdParams',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SetSessionTitleParams >> title [

	^ self rawValues at: 'title' ifAbsent: []
]

{ #category : 'accessing' }
ACP2SetSessionTitleParams >> title: aString [

	self rawValues at: 'title' put: aString
]
