Opt("MustDeclareVars", 1)
#include "..\src\Include\MCP.au3"

; Security test for reference Filesystem MCP Server (Traversal and Read-only)
Main()
Exit 0

Func Main()
Local $sServerBin = @ScriptDir & "\..\bin\filesystem_server_x64.exe"
If Not FileExists($sServerBin) Then
    ConsoleWrite("FAIL: filesystem_server_x64.exe not found. Compile it first." & @CRLF)
    Exit 1
EndIf

; Start server with root restricted to Tests/ folder and readonly enabled
Local $sRoot = StringUpper(@ScriptDir)
Local $sArgs = '--root "' & $sRoot & '" --readonly'
Local $mSession = _MCP_Client_StartStdio($sServerBin, $sArgs)
If @error Then
    ConsoleWrite("FAIL: Failed to start Filesystem Server child process." & @CRLF)
    Exit 1
EndIf

; Handshake
_MCP_Client_Initialize($mSession)
If @error Then
    ConsoleWrite("FAIL: Handshake failed with error: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 1. TEST: Read-Only Mode Block
Local $mWriteArgs[]
$mWriteArgs["path"] = @ScriptDir & "\temp_readonly_test.txt"
$mWriteArgs["content"] = "Should fail write"

Local $vRes = _MCP_Client_CallTool($mSession, "write_file", $mWriteArgs)
; The tool call itself should succeed, but the CallToolResult should report isError = True!
Local $bIsError = False
If IsMap($vRes) And MapExists($vRes, "isError") Then
    $bIsError = $vRes["isError"]
ElseIf IsObj($vRes) And $vRes.Exists("isError") Then
    $bIsError = $vRes.Item("isError")
EndIf

If Not $bIsError Then
    ConsoleWrite("FAIL: write_file call succeeded when server was started with --readonly." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Read-Only Mode Block Test" & @CRLF)

; 2. TEST: Directory Traversal Read Block (Absolute Path Outside Root)
Local $mReadArgs[]
; Absolute path outside allowed Tests/ root (points to MCP-Constants.au3 in src/Include/)
Local $sOutsidePath = @ScriptDir & "\..\src\Include\MCP-Constants.au3"
$mReadArgs["path"] = $sOutsidePath

$vRes = _MCP_Client_CallTool($mSession, "read_file", $mReadArgs)
$bIsError = False
If IsMap($vRes) And MapExists($vRes, "isError") Then
    $bIsError = $vRes["isError"]
ElseIf IsObj($vRes) And $vRes.Exists("isError") Then
    $bIsError = $vRes.Item("isError")
EndIf

If Not $bIsError Then
    ConsoleWrite("FAIL: read_file allowed access to absolute path outside root: " & $sOutsidePath & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Path Traversal Read Block Test" & @CRLF)

; 3. TEST: Directory Traversal list_directory Block (Relative Path Outside Root)
Local $mListArgs[]
$mListArgs["path"] = @ScriptDir & "\..\src" ; Resolves to src/ which is outside Tests/

$vRes = _MCP_Client_CallTool($mSession, "list_directory", $mListArgs)
$bIsError = False
If IsMap($vRes) And MapExists($vRes, "isError") Then
    $bIsError = $vRes["isError"]
ElseIf IsObj($vRes) And $vRes.Exists("isError") Then
    $bIsError = $vRes.Item("isError")
EndIf

If Not $bIsError Then
    ConsoleWrite("FAIL: list_directory allowed access to relative path outside root: " & $mListArgs["path"] & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Path Traversal List Block Test" & @CRLF)

; 4. TEST: Valid Read (Inside Root)
Local $sValidReadFixture = @ScriptDir & "\filesystem_security_valid_read_fixture.txt"
Local $hValidReadFixture = FileOpen($sValidReadFixture, 2 + 8 + 256)
If $hValidReadFixture = -1 Then
    ConsoleWrite("FAIL: Could not create valid read fixture inside root: " & $sValidReadFixture & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
FileWrite($hValidReadFixture, "Valid filesystem security read fixture.")
FileClose($hValidReadFixture)

Local $mValidReadArgs[]
$mValidReadArgs["path"] = $sValidReadFixture

$vRes = _MCP_Client_CallTool($mSession, "read_file", $mValidReadArgs)
$bIsError = False
If IsMap($vRes) And MapExists($vRes, "isError") Then
    $bIsError = $vRes["isError"]
ElseIf IsObj($vRes) And $vRes.Exists("isError") Then
    $bIsError = $vRes.Item("isError")
EndIf

If $bIsError Then
    ConsoleWrite("FAIL: read_file failed on valid file inside root: " & $sValidReadFixture & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Valid Read Inside Root Test" & @CRLF)

; 5. TEST: Missing Required Arguments
Local $mMissingArgs[]
$vRes = _MCP_Client_CallTool($mSession, "read_file", $mMissingArgs)
; Should set @error or return an error because "path" is required
If Not @error Then
    ConsoleWrite("FAIL: read_file succeeded or did not set @error with missing required arguments." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Missing Required Arguments Test" & @CRLF)

; 6. TEST: Invalid Parameter Type
Local $mInvalidTypeArgs[]
$mInvalidTypeArgs["path"] = 12345 ; Int instead of String
$vRes = _MCP_Client_CallTool($mSession, "read_file", $mInvalidTypeArgs)
If Not @error Then
    ConsoleWrite("FAIL: read_file succeeded or did not set @error with invalid parameter type." & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf
ConsoleWrite("PASS: Invalid Parameter Type Test" & @CRLF)

If FileExists($sValidReadFixture) Then FileDelete($sValidReadFixture)
_MCP_Client_Close($mSession)
ConsoleWrite("PASS: Test_Filesystem_Server_Security" & @CRLF)
EndFunc
