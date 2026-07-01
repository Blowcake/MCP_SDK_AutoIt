Opt("MustDeclareVars", 1)

#include "..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: MCP-Protocol_test
; Description ...: Unit tests for Model Context Protocol (MCP) JSON-RPC, framing, validation, and translation.
; Author ........: Harald Frank
; ===============================================================================================================================

Func Test_RPC_Serialization()
    Local $sReq = _MCP_Core_CreateRequest("ping", "hello", "123")
    If @error Then Return SetError(1, 0, "Failed to create request")
    If Not StringInStr($sReq, '"method":"ping"') Or Not StringInStr($sReq, '"id":"123"') Or Not StringInStr($sReq, '"value":"hello"') Then
        Return SetError(2, 0, "Malformed request JSON: " & $sReq)
    EndIf

    Local $sResp = _MCP_Core_CreateResponse("123", "pong")
    If @error Then Return SetError(1, 0, "Failed to create response")
    If Not StringInStr($sResp, '"result":"pong"') Or Not StringInStr($sResp, '"id":"123"') Then
        Return SetError(2, 0, "Malformed response JSON: " & $sResp)
    EndIf

    Local $sErr = _MCP_Core_CreateError("123", $MCP_RPC_ERR_METHOD_NOT_FOUND, "Method not found")
    If @error Then Return SetError(1, 0, "Failed to create error response")
    If Not StringInStr($sErr, '"code":-32601') Or Not StringInStr($sErr, '"message":"Method not found"') Or Not StringInStr($sErr, '"id":"123"') Then
        Return SetError(2, 0, "Malformed error JSON: " & $sErr)
    EndIf

    Local $sNotif = _MCP_Core_CreateNotification("initialized")
    If @error Then Return SetError(1, 0, "Failed to create notification")
    If Not StringInStr($sNotif, '"method":"initialized"') Or StringInStr($sNotif, '"id"') Then
        Return SetError(2, 0, "Notification must not have ID: " & $sNotif)
    EndIf

    ConsoleWrite("PASS: Test_RPC_Serialization" & @CRLF)
    Return True
EndFunc

Func Test_LSP_Framing()
    Local $sPayload = '{"jsonrpc":"2.0","method":"ping"}'
    Local $bFramed = _MCP_Core_FrameLSP($sPayload)
    
    Local $sAscii = BinaryToString($bFramed, 1)
    Local $iExpectedLen = StringLen($sPayload) + 1 ; +1 for @LF
    Local $sExpectedHeader = "Content-Length: " & $iExpectedLen & @CRLF & @CRLF
    
    If StringLeft($sAscii, StringLen($sExpectedHeader)) <> $sExpectedHeader Then
        Return SetError(1, 0, "Incorrect LSP Header: " & $sAscii)
    EndIf

    ; Deframe extraction test
    Local $bBuffer = $bFramed
    Local $sExtracted = _MCP_Core_ExtractLSPMessage($bBuffer)
    If @error Then Return SetError(2, @error, "Extraction failed")
    
    ; Expected payload matches (trimming the appended LF if deframed doesn't strip it, wait, deframed returns full content length including LF)
    Local $sExpectedPayloadWithNL = $sPayload & @LF
    If $sExtracted <> $sExpectedPayloadWithNL Then
        Return SetError(3, 0, "Extracted mismatch. Expected: " & $sExpectedPayloadWithNL & " Got: " & $sExtracted)
    EndIf

    If BinaryLen($bBuffer) <> 0 Then
        Return SetError(4, 0, "Buffer should be empty after extraction")
    EndIf

    ConsoleWrite("PASS: Test_LSP_Framing" & @CRLF)
    Return True
EndFunc

Func Test_Schema_Validation()
    ; Create a validation schema Map
    Local $mSchema[]
    $mSchema["type"] = "object"
    
    Local $aReq[2] = ["name", "age"]
    $mSchema["required"] = $aReq
    
    Local $mNameSchema[]
    $mNameSchema["type"] = "string"
    
    Local $mAgeSchema[]
    $mAgeSchema["type"] = "integer"
    
    Local $mProps[]
    $mProps["name"] = $mNameSchema
    $mProps["age"] = $mAgeSchema
    
    $mSchema["properties"] = $mProps

    ; Valid Data
    Local $mValidData[]
    $mValidData["name"] = "Alice"
    $mValidData["age"] = 30

    _MCP_Validation_Validate($mValidData, $mSchema)
    If @error Then
        Return SetError(1, @error, "Validation failed on valid data: " & @error)
    EndIf

    ; Invalid Data (missing required field age)
    Local $mInvalidData1[]
    $mInvalidData1["name"] = "Bob"
    _MCP_Validation_Validate($mInvalidData1, $mSchema)
    If Not @error Then
        Return SetError(2, 0, "Validation should have failed for missing required field")
    EndIf

    ; Invalid Data (wrong type for age)
    Local $mInvalidData2[]
    $mInvalidData2["name"] = "Charlie"
    $mInvalidData2["age"] = "not_an_int"
    _MCP_Validation_Validate($mInvalidData2, $mSchema)
    If Not @error Then
        Return SetError(3, 0, "Validation should have failed for invalid type")
    EndIf

    ConsoleWrite("PASS: Test_Schema_Validation" & @CRLF)
    Return True
EndFunc

Func Test_LLM_Translation()
    Local $mInputSchema[]
    $mInputSchema["type"] = "object"

    Local $mTool[]
    $mTool["name"] = "test_tool"
    $mTool["description"] = "A test tool"
    $mTool["inputSchema"] = $mInputSchema

    Local $mOpenAI = _MCP_LLM_TranslateToolToOpenAI($mTool)
    If @error Then Return SetError(1, 0, "Failed translation")

    If $mOpenAI["type"] <> "function" Then
        Return SetError(2, 0, "Incorrect openAI type")
    EndIf

    Local $mFunc = $mOpenAI["function"]
    If $mFunc["name"] <> "test_tool" Or $mFunc["description"] <> "A test tool" Then
        Return SetError(3, 0, "Incorrect function details")
    EndIf

    ConsoleWrite("PASS: Test_LLM_Translation" & @CRLF)
    Return True
EndFunc

; Main runner
Global $bSuccess = True

Global $vRes = Test_RPC_Serialization()
If @error Then
    ConsoleWrite("FAIL: Test_RPC_Serialization - " & $vRes & @CRLF)
    $bSuccess = False
EndIf

$vRes = Test_LSP_Framing()
If @error Then
    ConsoleWrite("FAIL: Test_LSP_Framing - " & $vRes & @CRLF)
    $bSuccess = False
EndIf

$vRes = Test_Schema_Validation()
If @error Then
    ConsoleWrite("FAIL: Test_Schema_Validation - " & $vRes & @CRLF)
    $bSuccess = False
EndIf

$vRes = Test_LLM_Translation()
If @error Then
    ConsoleWrite("FAIL: Test_LLM_Translation - " & $vRes & @CRLF)
    $bSuccess = False
EndIf

If $bSuccess Then
    _MCP_Log_Init()
    _MCP_Log_Runtime("All Unit Tests Passed.")
    Exit 0
Else
    Exit 1
EndIf
