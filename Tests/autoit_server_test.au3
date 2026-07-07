Opt("MustDeclareVars", 1)
#include "..\src\Include\MCP.au3"

Main()
Exit 0

Func Main()
_MCP_Log_Init("", "TestAutoIt_")
_MCP_Log_Runtime("AutoIt Server Integration Test starting...")

Local $sServerBin = @ScriptDir & "\..\bin\autoit_server_x64.exe"
If Not FileExists($sServerBin) Then
    ConsoleWrite("FAIL: AutoIt Server binary not found at: " & $sServerBin & @CRLF)
    Exit 1
EndIf

; 1. Start Server Child Process
Local $mSession = _MCP_Client_StartStdio($sServerBin, "")
If @error Then
    ConsoleWrite("FAIL: Failed to start AutoIt Server child process." & @CRLF)
    Exit 1
EndIf

; 2. Handshake
_MCP_Client_Initialize($mSession)
If @error Then
    ConsoleWrite("FAIL: Handshake failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 3. TEST: tools/list verification
Local $aTools = _MCP_Client_ListTools($mSession)
If @error Then
    ConsoleWrite("FAIL: list_tools failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $bAu3Check = False, $bAut2Exe = False, $bAutoIt3 = False, $bWatchdog = False, $bLookupLine = False, $bInspectWin = False, $bManageUI = False
For $i = 0 To UBound($aTools) - 1
    Local $mTool = $aTools[$i]
    Local $sName = IsMap($mTool) ? $mTool["name"] : $mTool.Item("name")
    If $sName == "au3check" Then $bAu3Check = True
    If $sName == "aut2exe" Then $bAut2Exe = True
    If $sName == "autoit3" Then $bAutoIt3 = True
    If $sName == "watchdog_status" Then $bWatchdog = True
    If $sName == "au3check_lookup_line" Then $bLookupLine = True
    If $sName == "inspect_window" Then $bInspectWin = True
    If $sName == "manage_ui" Then $bManageUI = True
Next

If Not ($bAu3Check And $bAut2Exe And $bAutoIt3 And $bWatchdog And $bLookupLine And $bInspectWin And $bManageUI) Then
    ConsoleWrite("FAIL: tools/list does not contain all expected toolchain tools." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Tools List Discovery Test" & @CRLF)

; 4. TEST: watchdog_status
Local $mEmptyArgs[]
Local $vRes = _MCP_Client_CallTool($mSession, "watchdog_status", $mEmptyArgs)
If @error Then
    ConsoleWrite("FAIL: watchdog_status call failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Watchdog Status Test" & @CRLF)

Local $sCleanScript = @ScriptDir & "\temp_clean_syntax.au3"
Local $sErrorScript = @ScriptDir & "\temp_error_syntax.au3"
Local $sTargetExe = @ScriptDir & "\temp_compiled_test.exe"

If FileExists($sCleanScript) Then FileDelete($sCleanScript)
If FileExists($sErrorScript) Then FileDelete($sErrorScript)
If FileExists($sTargetExe) Then FileDelete($sTargetExe)

; Write clean script
Local $hFileClean = FileOpen($sCleanScript, 2 + 256) ; UTF-8
FileWriteLine($hFileClean, 'Opt("MustDeclareVars", 1)')
FileWriteLine($hFileClean, 'ConsoleWrite("HELLO_MCP_TEST" & @CRLF)')
FileClose($hFileClean)

; Write error script (missing EndIf)
Local $hFileErr = FileOpen($sErrorScript, 2 + 256) ; UTF-8
FileWriteLine($hFileErr, 'Opt("MustDeclareVars", 1)')
FileWriteLine($hFileErr, 'If True Then')
FileClose($hFileErr)

; 5. TEST: au3check (Clean Script)
Local $mCheckCleanArgs[]
$mCheckCleanArgs["script_path"] = $sCleanScript
$vRes = _MCP_Client_CallTool($mSession, "au3check", $mCheckCleanArgs)
If @error Then
    ConsoleWrite("FAIL: au3check call failed with error: " & @error & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $sOutputText = __GetTextFromResult($vRes)
Local $bIsErrResult = __IsResultError($vRes)

If $bIsErrResult And StringInStr($sOutputText, "not found") Then
    ConsoleWrite("SKIP: au3check (Au3Check.exe not found on auditor machine)" & @CRLF)
ElseIf $bIsErrResult Then
    ConsoleWrite("FAIL: au3check reported callback error: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
ElseIf Not StringInStr($sOutputText, '"errors":0') Then
    ConsoleWrite("FAIL: au3check reported syntax errors on clean script: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: au3check Clean Script Test" & @CRLF)
EndIf

; 6. TEST: au3check (Error Script)
Local $mCheckErrorArgs[]
$mCheckErrorArgs["script_path"] = $sErrorScript
$vRes = _MCP_Client_CallTool($mSession, "au3check", $mCheckErrorArgs)
$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If $bIsErrResult And StringInStr($sOutputText, "not found") Then
    ConsoleWrite("SKIP: au3check Error Script (Au3Check.exe not found)" & @CRLF)
ElseIf Not StringInStr($sOutputText, '"type":"error"') Then
    ConsoleWrite("FAIL: au3check failed to report syntax errors on invalid script. Output: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: au3check Error Script Test" & @CRLF)
EndIf

; 7. TEST: autoit3 execution
Local $mRunArgs[]
$mRunArgs["script_path"] = $sCleanScript
$vRes = _MCP_Client_CallTool($mSession, "autoit3", $mRunArgs)
$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If $bIsErrResult And StringInStr($sOutputText, "not found") Then
    ConsoleWrite("SKIP: autoit3 (AutoIt3_x64.exe not found)" & @CRLF)
ElseIf $bIsErrResult Then
    ConsoleWrite("FAIL: autoit3 reported callback error: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
ElseIf Not StringInStr($sOutputText, "HELLO_MCP_TEST") Then
    ConsoleWrite("FAIL: autoit3 output mismatch. Got: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: autoit3 Execution Test" & @CRLF)
EndIf

; 8. TEST: aut2exe compilation
Local $mCompileArgs[]
$mCompileArgs["script_path"] = $sCleanScript
$mCompileArgs["exe_path"] = $sTargetExe
$vRes = _MCP_Client_CallTool($mSession, "aut2exe", $mCompileArgs)
$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If $bIsErrResult And StringInStr($sOutputText, "not found") Then
    ConsoleWrite("SKIP: aut2exe (Aut2Exe_x64.exe not found)" & @CRLF)
ElseIf $bIsErrResult Then
    ConsoleWrite("FAIL: aut2exe reported compilation callback error: " & $sOutputText & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
ElseIf Not FileExists($sTargetExe) Then
    ConsoleWrite("FAIL: aut2exe returned success but target executable was not found." & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: aut2exe Compilation Test" & @CRLF)
EndIf

; 8a. TEST: au3check_lookup_line
Local $mLookupArgs[]
$mLookupArgs["path"] = $sCleanScript
$mLookupArgs["line"] = 1
$mLookupArgs["compiled"] = True
$vRes = _MCP_Client_CallTool($mSession, "au3check_lookup_line", $mLookupArgs)
Local $sLookupOut = __GetTextFromResult($vRes)
If Not (StringInStr($sLookupOut, '"line":') Or StringInStr($sLookupOut, "requires the au3Mythos wrapper")) Then
    ConsoleWrite("FAIL: au3check_lookup_line failed. Got: " & $sLookupOut & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: au3check_lookup_line Test" & @CRLF)
EndIf

; 8b. TEST: inspect_window
Local $mInspectArgs[]
$mInspectArgs["action"] = "list_windows"
$vRes = _MCP_Client_CallTool($mSession, "inspect_window", $mInspectArgs)
Local $sInspectOut = __GetTextFromResult($vRes)
If Not StringInStr($sInspectOut, '"windows":') Then
    ConsoleWrite("FAIL: inspect_window list_windows failed. Got: " & $sInspectOut & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: inspect_window list_windows Test" & @CRLF)
EndIf

; 8c. TEST: manage_ui (find_windows)
Local $mUIArgs[]
$mUIArgs["action"] = "find_windows"
$mUIArgs["title_pattern"] = "*"
$vRes = _MCP_Client_CallTool($mSession, "manage_ui", $mUIArgs)
Local $sUIOut = __GetTextFromResult($vRes)
If Not StringInStr($sUIOut, '"windows":') Then
    ConsoleWrite("FAIL: manage_ui find_windows failed. Got: " & $sUIOut & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: manage_ui find_windows Test" & @CRLF)
EndIf

; 8d. TEST: manage_ui (capture_screenshot path traversal block)
Local $mUIScreenArgs[]
$mUIScreenArgs["action"] = "capture_screenshot"
$mUIScreenArgs["window"] = "dummy"
$mUIScreenArgs["path"] = @ScriptDir & "\..\malicious_screenshot.png"
$vRes = _MCP_Client_CallTool($mSession, "manage_ui", $mUIScreenArgs)
Local $sUIScreenOut = __GetTextFromResult($vRes)
Local $bUIScreenErr = __IsResultError($vRes)
If Not $bUIScreenErr Then
    ConsoleWrite("FAIL: manage_ui allowed capture_screenshot outside allowed root directory. Output: " & $sUIScreenOut & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
Else
    ConsoleWrite("PASS: manage_ui capture_screenshot Path Traversal Block Test" & @CRLF)
EndIf

; 9. TEST: Path Traversal script_path outside root
Local $mBadScriptArgs[]
$mBadScriptArgs["script_path"] = @ScriptDir & "\..\src\Include\MCP.au3"
$vRes = _MCP_Client_CallTool($mSession, "au3check", $mBadScriptArgs)
$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If Not $bIsErrResult Then
    ConsoleWrite("FAIL: au3check allowed script_path outside root directory." & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Path Traversal script_path Block Test" & @CRLF)

; 10. TEST: Path Traversal exe_path outside root
Local $mBadExeArgs[]
$mBadExeArgs["script_path"] = $sCleanScript
Local $sBadExePath = @ScriptDir & "\..\malicious_output.exe"
$mBadExeArgs["exe_path"] = $sBadExePath
$vRes = _MCP_Client_CallTool($mSession, "aut2exe", $mBadExeArgs)

$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If Not $bIsErrResult Then
    ConsoleWrite("FAIL: aut2exe allowed exe_path outside root directory." & @CRLF)
    If FileExists($sBadExePath) Then FileDelete($sBadExePath)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
If FileExists($sBadExePath) Then FileDelete($sBadExePath)
ConsoleWrite("PASS: Path Traversal exe_path Block Test" & @CRLF)

; 11. TEST: Missing script file
Local $mMissingFileArgs[]
$mMissingFileArgs["script_path"] = @ScriptDir & "\does_not_exist_xyz.au3"
$vRes = _MCP_Client_CallTool($mSession, "au3check", $mMissingFileArgs)
$sOutputText = __GetTextFromResult($vRes)
$bIsErrResult = __IsResultError($vRes)

If Not $bIsErrResult Then
    ConsoleWrite("FAIL: au3check did not fail on non-existent file." & @CRLF)
    __CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Missing File Error Test" & @CRLF)

__CleanTemp($sCleanScript, $sErrorScript, $sTargetExe)
_MCP_Client_Close($mSession)
ConsoleWrite("PASS: Test_AutoIt_Server_E2E" & @CRLF)
EndFunc

Func __CleanTemp($sFile1, $sFile2, $sFile3)
    FileDelete($sFile1)
    FileDelete($sFile2)
    FileDelete($sFile3)
EndFunc

Func __GetTextFromResult($vRes)
    Local $sText = ""
    If IsMap($vRes) And MapExists($vRes, "content") Then
        Local $aContent = $vRes["content"]
        If IsArray($aContent) And UBound($aContent) > 0 Then
            Local $mContent = $aContent[0]
            $sText = $mContent["text"]
        EndIf
    ElseIf IsObj($vRes) And $vRes.Exists("content") Then
        $sText = $vRes.Item("content").Item(0).Item("text")
    EndIf
    Return $sText
EndFunc

Func __IsResultError($vRes)
    Local $bIsError = False
    If IsMap($vRes) And MapExists($vRes, "isError") Then
        $bIsError = $vRes["isError"]
    ElseIf IsObj($vRes) And $vRes.Exists("isError") Then
        $bIsError = $vRes.Item("isError")
    EndIf
    Return $bIsError
EndFunc
