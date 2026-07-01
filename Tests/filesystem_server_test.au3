Opt("MustDeclareVars", 1)
#include "..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: filesystem_server_test
; Description ...: Integration test for the reference Filesystem MCP Server.
; Author ........: Harald Frank
; ===============================================================================================================================

Main()
Exit 0

Func Main()
_MCP_Log_Init("", "TestFS_")
_MCP_Log_Runtime("Filesystem Server Integration Test starting...")

Local $sServerBin = @ScriptDir & "\..\bin\filesystem_server_x64.exe"
If Not FileExists($sServerBin) Then
    ConsoleWrite("FAIL: Filesystem Server binary not found at: " & $sServerBin & @CRLF)
    Exit 1
EndIf

; 1. Start Server Child Process
Local $mSession = _MCP_Client_StartStdio($sServerBin, "")
If @error Then
    ConsoleWrite("FAIL: Failed to start Filesystem Server child process." & @CRLF)
    Exit 1
EndIf

; 2. Handshake
_MCP_Client_Initialize($mSession)
If @error Then
    ConsoleWrite("FAIL: Handshake failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 2b. TEST: tools/list contains expected tools
Local $aToolsList = _MCP_Client_ListTools($mSession)
If @error Then
    ConsoleWrite("FAIL: _MCP_Client_ListTools failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $bReadFound = False, $bWriteFound = False, $bListFound = False, $bInfoFound = False
For $i = 0 To UBound($aToolsList) - 1
    Local $mTool = $aToolsList[$i]
    Local $sTName = IsMap($mTool) ? $mTool["name"] : $mTool.Item("name")
    If $sTName == "read_file" Then $bReadFound = True
    If $sTName == "write_file" Then $bWriteFound = True
    If $sTName == "list_directory" Then $bListFound = True
    If $sTName == "get_file_info" Then $bInfoFound = True
Next

If Not ($bReadFound And $bWriteFound And $bListFound And $bInfoFound) Then
    ConsoleWrite("FAIL: tools/list does not contain all expected filesystem tools." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Tools List Discovery Test" & @CRLF)


; Define temporary test file path
Local $sTestFile = @ScriptDir & "\temp_fs_test_run.txt"
If FileExists($sTestFile) Then FileDelete($sTestFile)

; 3. TEST: write_file
Local $mWriteArgs[]
$mWriteArgs["path"] = $sTestFile
$mWriteArgs["content"] = "This is a reference test file written by the Filesystem Integration test suite."

Local $vRes = _MCP_Client_CallTool($mSession, "write_file", $mWriteArgs)
If @error Then
    ConsoleWrite("FAIL: write_file call failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

If Not FileExists($sTestFile) Then
    ConsoleWrite("FAIL: write_file returned success but file was not created on disk." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 4. TEST: read_file
Local $mReadArgs[]
$mReadArgs["path"] = $sTestFile

$vRes = _MCP_Client_CallTool($mSession, "read_file", $mReadArgs)
If @error Then
    ConsoleWrite("FAIL: read_file call failed with error: " & @error & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $sText = ""
If IsMap($vRes) Then
    Local $aContent = $vRes["content"]
    If IsArray($aContent) And UBound($aContent) > 0 Then
        Local $mContent = $aContent[0]
        $sText = $mContent["text"]
    EndIf
ElseIf IsObj($vRes) Then
    Local $oContent = $vRes.Item("content")
    $sText = $oContent.Item(0).Item("text")
EndIf

If Not StringInStr($sText, "reference test file") Then
    ConsoleWrite("FAIL: read_file content mismatch. Got: " & $sText & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 5. TEST: get_file_info
Local $mInfoArgs[]
$mInfoArgs["path"] = $sTestFile

$vRes = _MCP_Client_CallTool($mSession, "get_file_info", $mInfoArgs)
If @error Then
    ConsoleWrite("FAIL: get_file_info call failed with error: " & @error & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $iSize = 0
If IsMap($vRes) And MapExists($vRes, "structuredContent") Then
    Local $mInfo = $vRes["structuredContent"]
    $iSize = $mInfo["size_bytes"]
ElseIf IsObj($vRes) And $vRes.Exists("structuredContent") Then
    Local $oInfo = $vRes.Item("structuredContent")
    $iSize = $oInfo.Item("size_bytes")
EndIf

If $iSize = 0 Then
    ConsoleWrite("FAIL: get_file_info returned zero size for test file." & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 6. TEST: list_directory
Local $mListArgs[]
$mListArgs["path"] = @ScriptDir

$vRes = _MCP_Client_CallTool($mSession, "list_directory", $mListArgs)
If @error Then
    ConsoleWrite("FAIL: list_directory call failed with error: " & @error & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

Local $bFound = False
; Our CallTool returns $oJson["result"] directly if result. If the result contains a root map with "content",
; wait! In client UDF, _MCP_Client_CallTool returns the raw result payload.
; Our Server callback returns the array of items. And the server wraps it inside result map:
; $mResponseResult["content"] = $aContent
; Let's parse result.
If IsMap($vRes) And MapExists($vRes, "structuredContent") Then
    Local $aFiles = $vRes["structuredContent"]
    Local $iFilesCount = UBound($aFiles)
    For $i = 0 To $iFilesCount - 1
        Local $mFile = $aFiles[$i]
        Local $sName = IsMap($mFile) ? $mFile["name"] : $mFile.Item("name")
        If $sName == "temp_fs_test_run.txt" Then
            $bFound = True
            ExitLoop
        EndIf
    Next
EndIf

If Not $bFound Then
    ConsoleWrite("FAIL: list_directory did not return the created test file." & @CRLF)
    FileDelete($sTestFile)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; Clean up
FileDelete($sTestFile)
_MCP_Client_Close($mSession)

ConsoleWrite("PASS: Test_Filesystem_Server_E2E" & @CRLF)
EndFunc
