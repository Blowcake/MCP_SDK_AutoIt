Opt("MustDeclareVars", 1)

#include "..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: MCP-Client-Server_test
; Description ...: Self-contained E2E stdio integration test running both client and server instances.
; Author ........: Harald Frank
; ===============================================================================================================================

; Check if we should run in server mode
Global $bRunServer = False
If $CmdLine[0] >= 1 Then
    For $i = 1 To $CmdLine[0]
        If $CmdLine[$i] == "--server" Then
            $bRunServer = True
            ExitLoop
        EndIf
    Next
EndIf

If $bRunServer Then
    RunServer()
Else
    RunClient()
EndIf

; ===============================================================================================================================
; Server Mode Implementation
; ===============================================================================================================================
Func RunServer()
    _MCP_Log_Init("", "TestServer_")
    _MCP_Log_Runtime("Test Server starting...")

    _MCP_Server_Init($g_mMCPServer_DefaultContext, "TestServer", "1.0.0")

    ; Define the schema for add_numbers tool
    Local $mInputSchema[]
    $mInputSchema["type"] = "object"
    
    Local $aReq[2] = ["a", "b"]
    $mInputSchema["required"] = $aReq

    Local $mASchema[]
    $mASchema["type"] = "integer"
    Local $mBSchema[]
    $mBSchema["type"] = "integer"

    Local $mProps[]
    $mProps["a"] = $mASchema
    $mProps["b"] = $mBSchema
    $mInputSchema["properties"] = $mProps

    _MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "add_numbers", "Adds two integers together", $mInputSchema, "AddNumbersCallback")

    ; Register static binary resource
    _MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "file:///binary.dat", "binary.dat", "Binary Data", "A binary resource", "application/octet-stream", "BinaryResourceCallback")

    _MCP_Server_Start($g_mMCPServer_DefaultContext)
EndFunc

Func AddNumbersCallback($mArgs)
    Local $iValA = 0
    Local $iValB = 0

    If IsMap($mArgs) Then
        $iValA = Int($mArgs["a"])
        $iValB = Int($mArgs["b"])
    ElseIf IsObj($mArgs) Then
        $iValA = Int($mArgs.Item("a"))
        $iValB = Int($mArgs.Item("b"))
    EndIf

    Local $iSum = $iValA + $iValB
    Return $iSum
EndFunc

Func BinaryResourceCallback($sUri, $mArgs = "")
    #forceref $sUri, $mArgs
    Return Binary("Hello Binary World")
EndFunc

; ===============================================================================================================================
; Client Mode Implementation
; ===============================================================================================================================
Func RunClient()
    _MCP_Log_Init("", "TestClient_")
    _MCP_Log_Runtime("Test Client starting...")

    ; Resolve child server launch parameters (Support both uncompiled .au3 and compiled .exe runs)
    Local $sCommand = @AutoItExe
    Local $sArgs = ""
    If Not @Compiled Then
        $sArgs = '"' & @ScriptFullPath & '" --server'
    Else
        $sArgs = '--server'
    EndIf

    ; Spawn child server
    Local $mSession = _MCP_Client_StartStdio($sCommand, $sArgs)
    If @error Then
        ConsoleWrite("FAIL: E2E Stdio client start server failed with error: " & @error & @CRLF)
        Exit 1
    EndIf

    ; Initialize handshake
    _MCP_Client_Initialize($mSession)
    If @error Then
        ConsoleWrite("FAIL: E2E Handshake failed with error: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; List tools
    Local $vTools = _MCP_Client_ListTools($mSession)
    If @error Then
        ConsoleWrite("FAIL: E2E ListTools failed with error: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; Validate tool list contains add_numbers
    Local $bHasTool = False
    Local $iToolsCount = UBound($vTools)
    For $i = 0 To $iToolsCount - 1
        Local $mTool = $vTools[$i]
        Local $sName = ""
        If IsMap($mTool) Then
            $sName = $mTool["name"]
        ElseIf IsObj($mTool) Then
            $sName = $mTool.Item("name")
        EndIf

        If $sName == "add_numbers" Then
            $bHasTool = True
            ExitLoop
        EndIf
    Next

    If Not $bHasTool Then
        ConsoleWrite("FAIL: E2E registered tool 'add_numbers' not returned in tools list" & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; Call add_numbers tool
    Local $mArgs[]
    $mArgs["a"] = 25
    $mArgs["b"] = 75

    Local $vCallRes = _MCP_Client_CallTool($mSession, "add_numbers", $mArgs)
    If @error Then
        ConsoleWrite("FAIL: E2E CallTool failed with error: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; Parse result contents
    Local $sResultText = ""
    If IsMap($vCallRes) And MapExists($vCallRes, "content") Then
        Local $aContent = $vCallRes["content"]
        If IsArray($aContent) And UBound($aContent) > 0 Then
            Local $mContent = $aContent[0]
            If IsMap($mContent) Then
                $sResultText = $mContent["text"]
            ElseIf IsObj($mContent) Then
                $sResultText = $mContent.Item("text")
            EndIf
        EndIf
    EndIf

    ; Verify the sum matches 25 + 75 = 100
    If $sResultText <> "100" Then
        ConsoleWrite("FAIL: E2E result mismatch. Expected '100', got '" & $sResultText & "'" & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; Read binary resource
    Local $vReadRes = _MCP_Client_ReadResource($mSession, "file:///binary.dat")
    If @error Then
        ConsoleWrite("FAIL: E2E ReadResource failed with error: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    Local $sBlob = ""
    If IsMap($vReadRes) Then
        Local $aReadContents = $vReadRes["contents"]
        If IsArray($aReadContents) And UBound($aReadContents) > 0 Then
            Local $mReadContentItem = $aReadContents[0]
            $sBlob = $mReadContentItem["blob"]
        EndIf
    EndIf

    If $sBlob <> "SGVsbG8gQmluYXJ5IFdvcmxk" Then
        ConsoleWrite("FAIL: E2E binary resource blob mismatch. Expected 'SGVsbG8gQmluYXJ5IFdvcmxk', got '" & $sBlob & "'" & @CRLF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf

    ; Close connection cleanly
    _MCP_Client_Close($mSession)

    ConsoleWrite("PASS: Test_Client_Server_E2E" & @CRLF)
    Exit 0
EndFunc
