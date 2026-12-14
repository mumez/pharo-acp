"
I represent one authentication method an agent advertises in the authMethods of its initialize response.

Responsibility:
- I give typed access to an auth method: methodId, name (plain text for the user), description (optional, may contain Markdown) and type
- I tell which kind of method I am from 'type':
  - 'agent', or no type at all (v1 style): #isAgent
  - 'terminal': #isTerminal; the client runs the agent again with my args and env
  - starts with '_': #isCustom
  - any other type: none of the three; my raw values are kept as they are
- For terminal methods I decode args and env; env names SHOULD be unique, and #envDictionary resolves duplicates by using the last value

Collaborators:
- ACP2InitializeResponse: answers me from #authMethods
- ACP2AuthLoginParams: takes me in #method: to send my methodId with auth/login
- ACP2EnvVariable: the entries of my env
- ACP2Values: my superclass

Public API:
- methodId / name / description / type
- isAgent / isTerminal / isCustom
- args - terminal arguments, #() when absent
- env - ACP2EnvVariable entries as received (duplicates kept), #() when absent
- envDictionary - env as a name -> value Dictionary, the last value winning
"
Class {
	#name : 'ACP2AuthMethod',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2AuthMethod >> args [

	^ self rawValues at: 'args' ifAbsent: [ #(  ) ]
]

{ #category : 'accessing' }
ACP2AuthMethod >> description [

	^ self rawValues at: 'description' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthMethod >> env [

	^ self
		  dataTypeValuesFromRawArrayLikeValue:
		  (self rawValues at: 'env' ifAbsent: [ #(  ) ])
		  for: ACP2EnvVariable
]

{ #category : 'accessing' }
ACP2AuthMethod >> envDictionary [
	"Env names SHOULD be unique; when one repeats, its last value wins."

	| dict |
	dict := Dictionary new.
	self env do: [ :each | dict at: each name put: each value ].
	^ dict
]

{ #category : 'testing' }
ACP2AuthMethod >> isAgent [
	"An auth method without a type is a v1-style agent method."

	^ self type isNil or: [ self type = 'agent' ]
]

{ #category : 'testing' }
ACP2AuthMethod >> isCustom [

	^ self type isString and: [ self type beginsWith: '_' ]
]

{ #category : 'testing' }
ACP2AuthMethod >> isTerminal [

	^ self type = 'terminal'
]

{ #category : 'accessing' }
ACP2AuthMethod >> methodId [

	^ self rawValues at: 'methodId' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthMethod >> name [

	^ self rawValues at: 'name' ifAbsent: [  ]
]

{ #category : 'accessing' }
ACP2AuthMethod >> type [

	^ self rawValues at: 'type' ifAbsent: [  ]
]
