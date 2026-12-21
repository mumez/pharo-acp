"
I represent the response to a session/set_title request.

Responsibility:
- I expose the title the agent stored ('title'), after its own normalization (trimming, truncation);
  clients should display it instead of the title they sent, without waiting for session_info_update

Collaborators:
- ACP2ClientConnection: creates me from the raw result of #setSessionTitle:
- ACP2Values: my superclass

Public API:
- title - the stored title
"
Class {
	#name : 'ACP2SetSessionTitleResponse',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2SetSessionTitleResponse >> title [

	^ self rawValues at: 'title' ifAbsent: []
]
