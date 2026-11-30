"
I represent a v2 terminal_output_chunk session update: a piece of output streamed from an agent-owned terminal.

Responsibility:
- I identify the terminal and expose the streamed output text

Collaborators:
- ACP2SessionUpdate: creates me via #terminalOutputChunk
- ACP2TerminalUpdate: the upsert that carries the terminal's stored state

Public API:
- terminalId - the terminal the output comes from (always present)
- data - the output text of this chunk

Implementation Points:
- Each chunk appends to the terminal's output; keeping the accumulated output is left to the client
"
Class {
	#name : 'ACP2TerminalOutputChunk',
	#superclass : 'ACP2Values',
	#category : 'ACP2-DataTypes',
	#package : 'ACP2-DataTypes'
}

{ #category : 'accessing' }
ACP2TerminalOutputChunk >> data [

	^ self rawValues at: 'data' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ACP2TerminalOutputChunk >> terminalId [

	^ self rawValues at: 'terminalId' ifAbsent: [ nil ]
]
