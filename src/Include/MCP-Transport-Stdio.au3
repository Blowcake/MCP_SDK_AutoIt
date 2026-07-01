#include-once
#include "MCP-Core.au3"
#include "MCP-Logging.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Transport-Stdio
; Description ...: Standard I/O (Stdio) stream transport UDF for both MCP Clients and Servers.
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_Stdio_ServerRead
; Description ...: Reads incoming data from Console Stdin and extracts the next complete message.
; Syntax.........: _MCP_Transport_Stdio_ServerRead(ByRef $bBuffer[, $sMode = "raw"])
; Parameters ....: $bBuffer - [ByRef] Binary buffer accumulating read data.
;                  $sMode   - Framing mode: "raw" (default, line-delimited) or "custom_lsp".
; Return values .: Next complete message string on success, empty string if incomplete. Sets @error on stream errors:
;                  |@error = 1 - ConsoleRead error occurred (stdin closed)
;                  |@error = 2 - Malformed framing detected
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_Stdio_ServerRead(ByRef $bBuffer, $sMode = "raw")
    Local $vChunk = ConsoleRead(False, True) ; Read binary data non-blocking
    Local $iReadErr = @error
    
    If BinaryLen($vChunk) > 0 Then
        $bBuffer &= $vChunk
        _MCP_Log_RawStdin(BinaryToString($vChunk, 4))
    EndIf

    If $iReadErr <> 0 Then
        Return SetError(1, $iReadErr, "")
    EndIf

    Local $sMsg = ""
    If $sMode == "custom_lsp" Then
        $sMsg = _MCP_Core_ExtractLSPMessage($bBuffer)
        If @error Then Return SetError(2, 0, "")
    Else
        $sMsg = _MCP_Core_ExtractRawMessage($bBuffer)
    EndIf

    If $sMsg <> "" Then
        _MCP_Log_Stdin($sMsg & @CRLF)
    EndIf

    Return $sMsg
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_Stdio_ServerWrite
; Description ...: Writes a message payload to Console Stdout using the selected framing mode.
; Syntax.........: _MCP_Transport_Stdio_ServerWrite($sPayload[, $sMode = "raw"])
; Parameters ....: $sPayload - JSON message payload string.
;                  $sMode    - Framing mode: "raw" (default) or "custom_lsp".
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_Stdio_ServerWrite($sPayload, $sMode = "raw")
    If $sPayload == "" Then Return False

    Local $bData = ""
    If $sMode == "custom_lsp" Then
        $bData = _MCP_Core_FrameLSP($sPayload)
    Else
        $bData = StringToBinary($sPayload & @CRLF, 4)
    EndIf

    Local $iBytesWritten = ConsoleWrite($bData)
    If $iBytesWritten == 0 Then Return SetError(1, 0, False)

    _MCP_Log_Stdout($sPayload & @CRLF)
    _MCP_Log_RawStdout(BinaryToString($bData, 4))
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_Stdio_ClientRead
; Description ...: Reads incoming stdout data from a child process and extracts the next complete message.
; Syntax.........: _MCP_Transport_Stdio_ClientRead($iPID, ByRef $bBuffer[, $sMode = "raw"])
; Parameters ....: $iPID    - Process ID of the child server.
;                  $bBuffer - [ByRef] Binary buffer accumulating read data.
;                  $sMode   - Framing mode: "raw" (default) or "custom_lsp".
; Return values .: Next complete message string on success, empty string if incomplete. Sets @error on stream errors:
;                  |@error = 1 - Child process pipe is closed or invalid
;                  |@error = 2 - Malformed framing detected
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_Stdio_ClientRead($iPID, ByRef $bBuffer, $sMode = "raw")
    Local $vChunk = StdoutRead($iPID, False, True)
    Local $iReadErr = @error

    If BinaryLen($vChunk) > 0 Then
        $bBuffer &= $vChunk
        _MCP_Log_RawStdin(BinaryToString($vChunk, 4))
    EndIf

    If $iReadErr <> 0 Then
        Return SetError(1, $iReadErr, "")
    EndIf

    Local $sMsg = ""
    If $sMode == "custom_lsp" Then
        $sMsg = _MCP_Core_ExtractLSPMessage($bBuffer)
        If @error Then Return SetError(2, 0, "")
    Else
        $sMsg = _MCP_Core_ExtractRawMessage($bBuffer)
    EndIf

    If $sMsg <> "" Then
        _MCP_Log_Stdin($sMsg & @CRLF)
    EndIf

    Return $sMsg
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_Stdio_ClientWrite
; Description ...: Writes a message payload to a child process's Stdin using the selected framing mode.
; Syntax.........: _MCP_Transport_Stdio_ClientWrite($iPID, $sPayload[, $sMode = "raw"])
; Parameters ....: $iPID     - Process ID of the child server.
;                  $sPayload - JSON message payload string.
;                  $sMode    - Framing mode: "raw" (default) or "custom_lsp".
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_Stdio_ClientWrite($iPID, $sPayload, $sMode = "raw")
    If $sPayload == "" Then Return False

    Local $bData = ""
    If $sMode == "custom_lsp" Then
        $bData = _MCP_Core_FrameLSP($sPayload)
    Else
        $bData = StringToBinary($sPayload & @CRLF, 4)
    EndIf

    Local $iBytesWritten = StdinWrite($iPID, $bData)
    If $iBytesWritten == 0 Then Return SetError(1, 0, False)

    _MCP_Log_Stdout($sPayload & @CRLF)
    _MCP_Log_RawStdout(BinaryToString($bData, 4))
    Return True
EndFunc

