"
I represent the plan carried by a v2 plan_update session update (the PlanUpdateContent union in the schema).

Responsibility:
- I identify the plan (planId) and tell which form its content takes (the type discriminator)
- I expose the checklist entries of an items plan and the Markdown text and file path of a markdown plan

Collaborators:
- ACP2SessionUpdate: creates me via #planUpdate from its plan field
- ACP2PlanEntry: one checklist entry of an items plan

Public API:
- planId - the plan this update applies to (always present)
- type - the raw discriminator ('items', 'markdown', or a custom/future value)
- isItems / isMarkdown - type tests
- entries - the checklist entries of an items plan, empty for any other type
- content - the complete Markdown text of a markdown plan, nil for any other type
- path - the optional absolute path of the Markdown plan file, or nil

Implementation Points:
- Each update replaces the whole plan stored under its planId, even when the type changes
  (an items plan may be replaced by a markdown plan and vice versa); content is the full text, not a diff.
  Keeping plans per planId is left to the client
- Unknown types are kept as-is so that clients can ignore them
"
Class {
	#name : 'ACP2PlanUpdate',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2PlanUpdate >> content [

	self isMarkdown ifFalse: [ ^ nil ].
	^ self rawValues at: 'content' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2PlanUpdate >> entries [

	self isItems ifFalse: [ ^ #() ].
	^ self valuesAt: 'entries' typed: ACP2PlanEntry in: self rawValues
]

{ #category : 'testing' }
ACP2PlanUpdate >> isItems [

	^ self type = 'items'
]

{ #category : 'testing' }
ACP2PlanUpdate >> isMarkdown [

	^ self type = 'markdown'
]

{ #category : 'accessing' }
ACP2PlanUpdate >> path [

	^ self rawValues at: 'path' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2PlanUpdate >> planId [

	^ self rawValues at: 'planId' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2PlanUpdate >> type [

	^ self rawValues at: 'type' ifAbsent: [ nil ]
]
