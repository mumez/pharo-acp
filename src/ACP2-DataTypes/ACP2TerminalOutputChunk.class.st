"
I represent a v2 terminal_output_chunk session update: a piece of output streamed from an agent-owned terminal.

Responsibility:
- I identify the terminal and expose the streamed output bytes, still base64-encoded as on the wire

Collaborators:
- ACP2SessionUpdate: creates me via #terminalOutputChunk
- ACP2TerminalUpdate: the upsert that carries the terminal's stored state

Public API:
- terminalId - the terminal the output comes from (always present)
- data - the output bytes of this chunk as a base64 string (not decoded)

Implementation Points:
- Each chunk appends to the terminal's output; keeping the accumulated output is left to the client
- Each chunk's data is base64-encoded on its own, so decode chunk by chunk (e.g. data base64Decoded) before joining or displaying;
  like ACP2TerminalUpdate >> outputData, I return the wire value as-is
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
