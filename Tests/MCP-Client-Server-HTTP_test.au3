Opt("MustDeclareVars", 1)

#include "..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: MCP-Client-Server-HTTP_test
; Description ...: Integration tests for Streamable HTTP, SSE, legacy fallback, and parity features.
; Author ........: Harald Frank
; ===============================================================================================================================

RunAllTests()

Func RunAllTests()
    _MCP_Log_Init("", "HTTPTest_")
    
    Test_HTTP_JSON_Mode()
    Test_HTTP_SSE_POST_Mode()
    Test_HTTP_Legacy_SSE_Fallback()
    Test_Server_Initiated_Features()
    
    ConsoleWrite("PASS: Test_Client_Server_HTTP_All" & @CRLF)
    Exit 0
EndFunc

Func Test_HTTP_JSON_Mode()
    Local $iPort = 8091
    Local $iPID = Run("python.exe Tests\mcp_http_test_server.py --port " & $iPort & " --mode json", "", @SW_HIDE)
    If @error Or $iPID == 0 Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Failed to start python mock server" & @CRLF)
        Exit 1
    EndIf
    Sleep(1000) ; Wait for server binding

    Local $mSession = _MCP_Client_StartStreamableHTTP("http://127.0.0.1:" & $iPort & "/mcp")
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - StartStreamableHTTP failed: " & @error & @CRLF)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Check initial session ID and counter
    Local $mHttp = $mSession["http_session"]
    If $mHttp["session_id"] <> "" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Session ID should be empty before initialize" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    If $mSession["next_request_id"] <> 1 Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Request ID should start at 1" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Handshake
    _MCP_Client_Initialize($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Initialize failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    $mHttp = $mSession["http_session"]
    Local $sSessId = $mHttp["session_id"]
    If $sSessId == "" Or StringInStr($sSessId, "session-mock-") <> 1 Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Invalid or missing Mcp-Session-Id: " & $sSessId & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    If $mSession["next_request_id"] <> 2 Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Request ID counter mismatch after initialize: " & $mSession["next_request_id"] & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; List tools
    Local $vTools = _MCP_Client_ListTools($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ListTools failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Validate tool exists
    Local $bHasTool = False
    Local $iCount = UBound($vTools)
    For $i = 0 To $iCount - 1
        Local $mTool = $vTools[$i]
        If $mTool["name"] == "hello_tool" Then
            $bHasTool = True
            ExitLoop
        EndIf
    Next

    If Not $bHasTool Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Tool 'hello_tool' not found" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Call tool
    Local $mArgs[]
    $mArgs["name"] = "Test User"
    Local $vCall = _MCP_Client_CallTool($mSession, "hello_tool", $mArgs)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - CallTool failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    Local $aContent = $vCall["content"]
    Local $mContent = $aContent[0]
    Local $sText = $mContent["text"]
    If $sText <> "Hello, Test User!" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Tool result mismatch: " & $sText & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; List Resources
    Local $vResourcesMap = _MCP_Client_ListResources($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ListResources failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf
    Local $aResList = $vResourcesMap["resources"]
    Local $mResItem = $aResList[0]
    If UBound($aResList) == 0 Or $mResItem["uri"] <> "file:///test.txt" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ListResources resource item mismatch" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Read Resource
    Local $vReadResMap = _MCP_Client_ReadResource($mSession, "file:///test.txt")
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ReadResource failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf
    Local $aContents = $vReadResMap["contents"]
    Local $mContentItem = $aContents[0]
    If UBound($aContents) == 0 Or $mContentItem["text"] <> "This is mock resource content." Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ReadResource content mismatch" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; List Prompts
    Local $vPromptsMap = _MCP_Client_ListPrompts($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ListPrompts failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf
    Local $aPromptsList = $vPromptsMap["prompts"]
    Local $mPromptItem = $aPromptsList[0]
    If UBound($aPromptsList) == 0 Or $mPromptItem["name"] <> "mock_prompt" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - ListPrompts prompt item mismatch" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Get Prompt
    Local $mPromptArgs[]
    $mPromptArgs["arg1"] = "custom_test"
    Local $vPromptMap = _MCP_Client_GetPrompt($mSession, "mock_prompt", $mPromptArgs)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - GetPrompt failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf
    Local $aMessages = $vPromptMap["messages"]
    Local $mMsgItem = $aMessages[0]
    Local $mMsgContent = $mMsgItem["content"]
    If UBound($aMessages) == 0 Or $mMsgContent["text"] <> "Mock prompt result text with arg1: custom_test" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - GetPrompt content mismatch" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Complete
    Local $mRef[]
    $mRef["type"] = "ref/prompt"
    $mRef["name"] = "mock_prompt"
    Local $mArgument[]
    $mArgument["name"] = "arg1"
    $mArgument["value"] = "partial"
    Local $vCompMap = _MCP_Client_Complete($mSession, $mRef, $mArgument)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Complete failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf
    Local $aCompValues = $vCompMap["completion"]["values"]
    If UBound($aCompValues) == 0 Or $aCompValues[0] <> "partial_completed_val" Then
        ConsoleWrite("FAIL: Test_HTTP_JSON_Mode - Complete values mismatch" & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Close client and terminate mock server
    _MCP_Client_Close($mSession)
    ProcessClose($iPID)
    ConsoleWrite("PASS: Test_HTTP_JSON_Mode" & @CRLF)
EndFunc

Func Test_HTTP_SSE_POST_Mode()
    Local $iPort = 8092
    Local $iPID = Run("python.exe Tests\mcp_http_test_server.py --port " & $iPort & " --mode sse-post", "", @SW_HIDE)
    If @error Or $iPID == 0 Then
        ConsoleWrite("FAIL: Test_HTTP_SSE_POST_Mode - Failed to start mock server" & @CRLF)
        Exit 1
    EndIf
    Sleep(1000)

    Local $mSession = _MCP_Client_StartStreamableHTTP("http://127.0.0.1:" & $iPort & "/mcp")
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_SSE_POST_Mode - StartStreamableHTTP failed: " & @error & @CRLF)
        ProcessClose($iPID)
        Exit 1
    EndIf

    _MCP_Client_Initialize($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_SSE_POST_Mode - Initialize failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    _MCP_Client_ListTools($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_SSE_POST_Mode - ListTools failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    _MCP_Client_Close($mSession)
    ProcessClose($iPID)
    ConsoleWrite("PASS: Test_HTTP_SSE_POST_Mode" & @CRLF)
EndFunc

Func Test_HTTP_Legacy_SSE_Fallback()
    Local $iPort = 8093
    Local $iPID = Run("python.exe Tests\mcp_http_test_server.py --port " & $iPort & " --mode legacy-sse", "", @SW_HIDE)
    If @error Or $iPID == 0 Then
        ConsoleWrite("FAIL: Test_HTTP_Legacy_SSE_Fallback - Failed to start mock server" & @CRLF)
        Exit 1
    EndIf
    Sleep(1000)

    Local $mSession = _MCP_Client_StartStreamableHTTP("http://127.0.0.1:" & $iPort & "/mcp")
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_Legacy_SSE_Fallback - StartStreamableHTTP failed: " & @error & @CRLF)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Initialize. It will POST first, receive 405 Method Not Allowed, fallback to GET SSE to resolve post_url, and then retry.
    _MCP_Client_Initialize($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_Legacy_SSE_Fallback - Initialize failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; List tools to prove we can talk to the resolved post URL
    _MCP_Client_ListTools($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_HTTP_Legacy_SSE_Fallback - ListTools failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    _MCP_Client_Close($mSession)
    ProcessClose($iPID)
    ConsoleWrite("PASS: Test_HTTP_Legacy_SSE_Fallback" & @CRLF)
EndFunc

; Global roots provider helper callback
; Global roots provider helper callback
Func MockRootsProviderCallback($vParams)
    #forceref $vParams
    Local $mResult[]
    Local $aRoots[1]
    Local $mRoot[]
    $mRoot["uri"] = "file:///workspace"
    $mRoot["name"] = "Workspace"
    $aRoots[0] = $mRoot
    $mResult["roots"] = $aRoots
    Return $mResult
EndFunc

Func MockSamplingHandlerCallback($vParams)
    #forceref $vParams
    Local $mResult[]
    $mResult["role"] = "assistant"
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = "Hello from AutoIt Client LLM"
    $mResult["content"] = $mContent
    $mResult["model"] = "mock-model"
    Return $mResult
EndFunc

Func MockElicitationHandlerCallback($vParams)
    #forceref $vParams
    Local $mResult[]
    $mResult["response"] = "25"
    Return $mResult
EndFunc

Func __GetURLBody($sUrl)
    Local $bData = InetRead($sUrl, 1) ; 1 = force reload
    If @error Then Return ""
    Return BinaryToString($bData, 4) ; 4 = UTF-8
EndFunc

Func Test_Server_Initiated_Features()
    Local $iPort = 8094
    Local $iPID = Run("python.exe Tests\mcp_http_test_server.py --port " & $iPort & " --mode server-initiated", "", @SW_HIDE)
    If @error Or $iPID == 0 Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - Failed to start mock server" & @CRLF)
        Exit 1
    EndIf
    Sleep(1000)

    Local $mSession = _MCP_Client_StartStreamableHTTP("http://127.0.0.1:" & $iPort & "/mcp")
    If @error Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - StartStreamableHTTP failed: " & @error & @CRLF)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Register callbacks
    _MCP_Client_SetRootsProvider($mSession, "MockRootsProviderCallback")
    _MCP_Client_SetSamplingHandler($mSession, "MockSamplingHandlerCallback")
    _MCP_Client_SetElicitationHandler($mSession, "MockElicitationHandlerCallback")

    ; Handshake. Server responds with initialize result AND appends three server requests to the SSE stream.
    _MCP_Client_Initialize($mSession)
    If @error Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - Initialize failed: " & @error & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    ; Pump messages to process the server-initiated requests
    For $i = 1 To 5
        __MCP_Client_PumpMessage($mSession)
        Sleep(100)
    Next

    ; Fetch server observations
    Local $sObs = __GetURLBody("http://127.0.0.1:" & $iPort & "/observations")

    If Not StringInStr($sObs, 'server-req-roots') Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - Server did not receive roots response. Obs: " & $sObs & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    If Not StringInStr($sObs, 'server-req-sampling') Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - Server did not receive sampling response. Obs: " & $sObs & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    If Not StringInStr($sObs, 'server-req-elicitation') Then
        ConsoleWrite("FAIL: Test_Server_Initiated_Features - Server did not receive elicitation response. Obs: " & $sObs & @CRLF)
        _MCP_Client_Close($mSession)
        ProcessClose($iPID)
        Exit 1
    EndIf

    _MCP_Client_Close($mSession)
    ProcessClose($iPID)
    ConsoleWrite("PASS: Test_Server_Initiated_Features" & @CRLF)
EndFunc
