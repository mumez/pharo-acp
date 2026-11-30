"
I represent a v2 plan_removed session update: the agent discards one of the session's plans.

Responsibility:
- I identify the plan to remove

Collaborators:
- ACP2SessionUpdate: creates me via #planRemoved
- ACP2PlanUpdate: the plan update that created the plan under the same planId

Public API:
- planId - the plan to remove (always present)

Implementation Points:
- A client MUST ignore a plan_removed for a planId it does not know; keeping plans per planId is left to the client
"
Class {
	#name : 'ACP2PlanRemoved',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2PlanRemoved >> planId [

	^ self rawValues at: 'planId' ifAbsent: [ nil ]
]
