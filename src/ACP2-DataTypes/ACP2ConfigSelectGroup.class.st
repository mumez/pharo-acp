"
I represent a named group of choices of a select config option (SessionConfigSelectGroup).

Responsibility:
- I decode the v2 keys groupId, name and options (ACP2ConfigSelectOption)

Collaborators:
- ACP2ConfigOption: creates me for an element of its options that has a groupId
- ACP2ConfigSelectOption: my options
- ACP2Values: my superclass

Public API:
- groupId / name / options - the group's fields
- isGroup - always true

Implementation Points:
- The v1 key group is not read
"
Class {
	#name : 'ACP2ConfigSelectGroup',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2ConfigSelectGroup >> groupId [

	^ self rawValues at: 'groupId' ifAbsent: []
]

{ #category : 'accessing' }
ACP2ConfigSelectGroup >> name [

	^ self rawValues at: 'name' ifAbsent: []
]

{ #category : 'accessing' }
ACP2ConfigSelectGroup >> options [

	^ ((self rawValues at: 'options' ifAbsent: [ nil ]) ifNil: [ #() ]) collect: [ :each |
		each isDictionary
			ifTrue: [ ACP2ConfigSelectOption fromDictionary: each ]
			ifFalse: [ each ] ]
]

{ #category : 'testing' }
ACP2ConfigSelectGroup >> isGroup [
    ^ true
]
