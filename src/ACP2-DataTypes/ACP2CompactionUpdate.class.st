"
I represent a v2 compaction_update session update: an upsert for one context compaction.

Responsibility:
- I identify the compaction and report its status, summary, and error

Collaborators:
- ACP2SessionUpdate: creates me via #compactionUpdate
- ACP2ContentBlock: the typed element of summary

Public API:
- compactionId - the compaction this update belongs to
- hasStatus - whether this update carries status (an omitted status leaves the stored one unchanged)
- status - the status this update sets: the raw string, 'in_progress' for an explicit null (a reset), nil when omitted
- isInProgress / isCompleted / isFailed / isCancelled - status tests
- summary - the summary content blocks (empty when absent, null, or [])
- error - the failure description, or nil

Implementation Points:
- Only compactionId is required. status, summary, and error follow patch semantics on the wire:
  absent leaves the stored value unchanged, null clears it (for status, resets it to in_progress),
  and a value replaces it. A new compaction starts as in_progress
- use hasStatus, or rawValues includesKey: for summary and error, to tell an absent field from a cleared one
- status deliberately answers 'in_progress' for both a null reset and an explicit 'in_progress', since both
  leave the stored status at in_progress; check (rawValues at: 'status') isNil if the wire-level difference matters
"
Class {
	#name : 'ACP2CompactionUpdate',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2CompactionUpdate >> compactionId [

	^ self rawValues at: 'compactionId' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2CompactionUpdate >> error [

	^ self rawValues at: 'error' ifAbsent: [ nil ]
]

{ #category : 'testing' }
ACP2CompactionUpdate >> hasStatus [

	^ self rawValues includesKey: 'status'
]

{ #category : 'testing' }
ACP2CompactionUpdate >> isCancelled [

	^ self status = 'cancelled'
]

{ #category : 'testing' }
ACP2CompactionUpdate >> isCompleted [

	^ self status = 'completed'
]

{ #category : 'testing' }
ACP2CompactionUpdate >> isFailed [

	^ self status = 'failed'
]

{ #category : 'testing' }
ACP2CompactionUpdate >> isInProgress [

	^ self status = 'in_progress'
]

{ #category : 'accessing' }
ACP2CompactionUpdate >> status [
	"Answer the status this update sets, or nil when it leaves the status unchanged.
	An explicit null resets the status to in_progress."

	^ self rawValues
		  at: 'status'
		  ifPresent: [ :status | status ifNil: [ 'in_progress' ] ]
		  ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2CompactionUpdate >> summary [

	^ self valuesAt: 'summary' typed: ACP2ContentBlock in: self rawValues
]
