"
I represent a v2 tool_call_content_chunk session update: one piece of content streamed for a tool call.

Responsibility:
- I identify the tool call and hand out the streamed content as a typed object

Collaborators:
- ACP2SessionUpdate: creates me via #toolCallContentChunk
- ACP2ToolCallContent: the content I carry (content, diff, terminal, or session)
- ACP2ToolCallUpdate: the upsert that sets the tool call's stored content list

Public API:
- toolCallId - the tool call the chunk belongs to (always present)
- content - the streamed ACP2ToolCallContent

Implementation Points:
- A chunk appends to the content shown for its tool call; a later tool_call_update with content replaces the whole list
"
Class {
	#name : 'ACP2ToolCallContentChunk',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2ToolCallContentChunk >> content [

	^ self valueAt: 'content' typed: ACP2ToolCallContent in: self rawValues
]

{ #category : 'accessing' }
ACP2ToolCallContentChunk >> toolCallId [

	^ self rawValues at: 'toolCallId' ifAbsent: [ nil ]
]
