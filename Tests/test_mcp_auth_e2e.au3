#include-once
Opt("MustDeclareVars", 1)

#include "..\src\Include\MCP-Client.au3"
#include <Array.au3>

; Load environment variables (fail-fast if missing)
Global $sSentinelToken = EnvGet("MCP_TEST_SENTINEL_TOKEN")
Global $sWrongToken = EnvGet("MCP_TEST_WRONG_TOKEN")
Global $sRunId = EnvGet("MCP_TEST_RUN_ID")
Global $sPort = EnvGet("MCP_TEST_AUTH_PORT")

If $sSentinelToken == "" Or $sWrongToken == "" Or $sRunId == "" Or $sPort == "" Then
    ConsoleWrite("FATAL ERROR: test_mcp_auth_e2e.au3 - Missing required environment variables MCP_TEST_SENTINEL_TOKEN, MCP_TEST_WRONG_TOKEN, MCP_TEST_RUN_ID, or MCP_TEST_AUTH_PORT." & @LF)
    Exit 1
EndIf

; Helper to read and immediately delete the observations file
Func ReadAndCleanupObservations($sRunId)
    Local $sTempDir = EnvGet("TEMP")
    If $sTempDir == "" Then $sTempDir = EnvGet("TMP")
    Local $sObsFile = $sTempDir & "\mcp_auth_observations_" & $sRunId & ".json"
    
    ; Add a retry loop for async write flush (up to 3 seconds)
    Local $sData = ""
    For $iRetry = 1 To 15
        If FileExists($sObsFile) Then
            Local $iSize = FileGetSize($sObsFile)
            If $iSize > 0 Then
                Local $hFile = FileOpen($sObsFile, 0)
                If $hFile <> -1 Then
                    $sData = FileRead($hFile)
                    FileClose($hFile)
                    If $sData <> "" Then ExitLoop
                EndIf
            EndIf
        EndIf
        Sleep(200)
    Next
    
    If $sData == "" Then
        ConsoleWrite("FAIL: Observations file not found or empty after retries: " & $sObsFile & @LF)
        Return ""
    EndIf
    
    ; Delete the file immediately to ensure no leftovers
    FileDelete($sObsFile)
    Return $sData
EndFunc

Func RunHeaderInjectionTests()
    ConsoleWrite("Running Header Injection Unit Tests..." & @LF)
    Local $sSanitizedError = ""
    Local $sHeader = ""
    Local $mAuthLocal[]
    
    ; 1. Valid b64token characters (should pass)
    $mAuthLocal["mode"] = "manual_bearer"
    $mAuthLocal["token"] = "abc.DEF-123_~+/="
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error Or $sHeader <> "Authorization: Bearer abc.DEF-123_~+/=" & @CRLF Then
        ConsoleWrite("FAIL: Valid token failed validation. error=" & @error & ", header=" & $sHeader & @LF)
        Exit 1
    EndIf
    
    ; 2. Invalid Token with CRLF Injection (should fail)
    $mAuthLocal["token"] = "abc" & @CRLF & "X-Evil: 1"
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Or StringInStr($sSanitizedError, "CRLF") Or StringInStr($sSanitizedError, "X-Evil") Then
        ConsoleWrite("FAIL: CRLF injection not blocked or leaked token in error: " & $sSanitizedError & @LF)
        Exit 1
    EndIf
    
    ; 3. Invalid Token with Null Byte (should fail)
    $mAuthLocal["token"] = "abc" & Chr(0) & "def"
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Then
        ConsoleWrite("FAIL: Null byte token not blocked." & @LF)
        Exit 1
    EndIf
    
    ; 4. Invalid Token with Space (should fail)
    $mAuthLocal["token"] = "abc def"
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Then
        ConsoleWrite("FAIL: Whitespace token not blocked." & @LF)
        Exit 1
    EndIf
    
    ; 5. Invalid Token with Colon (should fail)
    $mAuthLocal["token"] = "abc:def"
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Then
        ConsoleWrite("FAIL: Colon token not blocked." & @LF)
        Exit 1
    EndIf
    
    ; 6. Empty token after trim (should fail)
    $mAuthLocal["token"] = "   "
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Then
        ConsoleWrite("FAIL: Empty-after-trim token not blocked." & @LF)
        Exit 1
    EndIf
    
    ; 7. Too long token (should fail)
    Local $sLongToken = ""
    For $i = 1 To 2049
        $sLongToken &= "A"
    Next
    $mAuthLocal["token"] = $sLongToken
    $sHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error <> $MCP_CLIENT_ERR_AUTH_CONFIG Then
        ConsoleWrite("FAIL: Too long token (>2048 chars) not blocked." & @LF)
        Exit 1
    EndIf
    
    ConsoleWrite("PASS: Header Injection Unit Tests passed." & @LF)
EndFunc

Func RunE2ETests()
    Local $sServerUrl = "http://127.0.0.1:" & $sPort & "/sse"
    
    ; Case 0: AuthActive-Fehlerpfad bei ungültigem Token
    $g_bMCP_AuthActive = False
    Local $mInvalidAuth[]
    $mInvalidAuth["mode"] = "manual_bearer"
    $mInvalidAuth["token"] = "abc" & @CRLF & "X-Evil: 1"
    
    Local $mSessionInvalid = _MCP_Client_StartSSE($sServerUrl, $mInvalidAuth)
    Local $iInvalidErr = @error
    Local $iInvalidExt = @extended
    If $iInvalidErr == 1 And $iInvalidExt == $MCP_CLIENT_ERR_AUTH_CONFIG Then
        If Not $g_bMCP_AuthActive Then
            ConsoleWrite("PASS: Case 0 - Invalid token fails with CONFIG error and resets g_bMCP_AuthActive to False" & @LF)
        Else
            ConsoleWrite("FAIL: Case 0 - Invalid token failed, but g_bMCP_AuthActive remained True" & @LF)
            If IsMap($mSessionInvalid) Then _MCP_Client_Close($mSessionInvalid)
            Exit 1
        EndIf
    Else
        ConsoleWrite("FAIL: Case 0 - Expected CONFIG error on invalid token, got error=" & $iInvalidErr & ", extended=" & $iInvalidExt & @LF)
        If IsMap($mSessionInvalid) Then _MCP_Client_Close($mSessionInvalid)
        Exit 1
    EndIf
    If IsMap($mSessionInvalid) Then _MCP_Client_Close($mSessionInvalid)
    
    Local $mAuthNone = 0
    
    ; Case 1: No Token (401 Unauthorized)
    Local $mSession = _MCP_Client_StartSSE($sServerUrl, $mAuthNone)
    Local $iErr = @error
    Local $iExt = @extended
    If $iErr == 1 And $iExt == $MCP_CLIENT_ERR_AUTH_REQUIRED Then
        ConsoleWrite("PASS: Case 1 - No token returns 401 Unauthorized" & @LF)
    Else
        ConsoleWrite("FAIL: Case 1 - Expected error 1 and extended " & $MCP_CLIENT_ERR_AUTH_REQUIRED & ", got error=" & $iErr & ", extended=" & $iExt & @LF)
        Exit 1
    EndIf
    
    ; Case 2: Wrong Token (403 Forbidden)
    Local $mAuthWrong[]
    $mAuthWrong["mode"] = "manual_bearer"
    $mAuthWrong["token"] = $sWrongToken
    $mSession = _MCP_Client_StartSSE($sServerUrl, $mAuthWrong)
    $iErr = @error
    $iExt = @extended
    If $iErr == 1 And $iExt == $MCP_CLIENT_ERR_AUTH_FORBIDDEN Then
        ConsoleWrite("PASS: Case 2 - Incorrect token returns 403 Forbidden" & @LF)
    Else
        ConsoleWrite("FAIL: Case 2 - Expected error 1 and extended " & $MCP_CLIENT_ERR_AUTH_FORBIDDEN & ", got error=" & $iErr & ", extended=" & $iExt & @LF)
        Exit 1
    EndIf
    
    ; Case 3: Correct Token (Success)
    Local $mAuthCorrect[]
    $mAuthCorrect["mode"] = "manual_bearer"
    $mAuthCorrect["token"] = $sSentinelToken
    
    ; Ensure g_bMCP_AuthActive is initially False
    $g_bMCP_AuthActive = False
    
    $mSession = _MCP_Client_StartSSE($sServerUrl, $mAuthCorrect)
    $iErr = @error
    If $iErr == 0 And IsMap($mSession) Then
        ConsoleWrite("PASS: Case 3 - Correct token connection established" & @LF)
    Else
        ConsoleWrite("FAIL: Case 3 - Connection failed with error " & $iErr & @LF)
        Exit 1
    EndIf
    
    ; Verify g_bMCP_AuthActive is set to True
    If Not $g_bMCP_AuthActive Then
        ConsoleWrite("FAIL: Case 3 - g_bMCP_AuthActive was not set to True for authenticated session" & @LF)
        Exit 1
    EndIf
    
    ; Perform initialize handshake (will POST with correct token)
    _MCP_Client_Initialize($mSession)
    $iErr = @error
    $iExt = @extended
    If $iErr == 0 Then
        ConsoleWrite("PASS: Case 3 - Initialize handshake completed successfully" & @LF)
    Else
        Local $mSse = $mSession["sse_session"]
        ConsoleWrite("FAIL: Case 3 - Initialize handshake failed with error " & $iErr & ", extended=" & $iExt & ", auth_last_error=" & $mSse["auth_last_error"] & @LF)
        _MCP_Client_Close($mSession)
        Exit 1
    EndIf
    
    _MCP_Client_Close($mSession)
    
    ; Verify g_bMCP_AuthActive is reset to False after close
    If $g_bMCP_AuthActive Then
        ConsoleWrite("FAIL: Case 3 - g_bMCP_AuthActive was not reset to False after closing session" & @LF)
        Exit 1
    EndIf
    
    ; Start a non-auth session and verify g_bMCP_AuthActive remains False
    Local $mAuthNoneMode[]
    $mAuthNoneMode["mode"] = "none"
    Local $mSessionNone = _MCP_Client_StartSSE($sServerUrl, $mAuthNoneMode)
    If $g_bMCP_AuthActive Then
        ConsoleWrite("FAIL: Case 3 - g_bMCP_AuthActive was set to True for a non-auth session (mode=none)" & @LF)
        Exit 1
    EndIf
    If IsMap($mSessionNone) Then _MCP_Client_Close($mSessionNone)
    
    ; Case 4: Verify observations structurally
    Local $sObs = ReadAndCleanupObservations($sRunId)
    If $sObs == "" Then
        ConsoleWrite("FAIL: Case 4 - Empty observations content" & @LF)
        Exit 1
    EndIf
    
    Local $oJson = _JSON_Parse($sObs)
    If @error Then
        ConsoleWrite("FAIL: Case 4 - Failed to parse observations JSON: " & @error & @LF)
        Exit 1
    EndIf
    
    If Not IsArray($oJson) Then
        ConsoleWrite("FAIL: Case 4 - Observations JSON is not an array" & @LF)
        Exit 1
    EndIf
    
    Local $bHas401 = False
    Local $bHas403 = False
    Local $bHasCorrectGet = False
    Local $bHasCorrectPost = False
    
    For $i = 0 To UBound($oJson) - 1
        Local $mObs = $oJson[$i]
        If Not IsMap($mObs) Then ContinueLoop
        
        ; Enforce strict run ID isolation
        If $mObs["run_id"] <> $sRunId Then ContinueLoop
        
        Local $sMethod = $mObs["method"]
        Local $sPath = $mObs["path"]
        Local $iStatus = Int($mObs["status"])
        Local $bAuthPresent = $mObs["auth_present"]
        Local $sAuthClass = $mObs["auth_class"]
        
        If $sMethod == "GET" And $sPath == "/sse" And $iStatus == 401 And Not $bAuthPresent And $sAuthClass == "missing" Then
            $bHas401 = True
        ElseIf $sMethod == "GET" And $sPath == "/sse" And $iStatus == 403 And $bAuthPresent And $sAuthClass == "wrong" Then
            $bHas403 = True
        ElseIf $sMethod == "GET" And $sPath == "/sse" And $iStatus == 200 And $bAuthPresent And $sAuthClass == "valid" Then
            $bHasCorrectGet = True
        ElseIf $sMethod == "POST" And $sPath == "/post" And $iStatus == 200 And $bAuthPresent And $sAuthClass == "valid" Then
            $bHasCorrectPost = True
        EndIf
    Next
    
    If Not $bHas401 Then
        ConsoleWrite("FAIL: Case 4 - Structural assertion failed for 401 Unauthorized GET /sse" & @LF)
        Exit 1
    EndIf
    If Not $bHas403 Then
        ConsoleWrite("FAIL: Case 4 - Structural assertion failed for 403 Forbidden GET /sse" & @LF)
        Exit 1
    EndIf
    If Not $bHasCorrectGet Then
        ConsoleWrite("FAIL: Case 4 - Structural assertion failed for 200 OK GET /sse (correct bearer)" & @LF)
        Exit 1
    EndIf
    If Not $bHasCorrectPost Then
        ConsoleWrite("FAIL: Case 4 - Structural assertion failed for 200 OK POST /post (correct bearer)" & @LF)
        Exit 1
    EndIf
    
    ConsoleWrite("PASS: Case 4 - All structural E2E observations match expected run ID, methods, statuses, and auth classifications." & @LF)
    ConsoleWrite("ALL TESTS PASSED" & @LF)
    Exit 0
EndFunc

RunHeaderInjectionTests()
RunE2ETests()

