Opt("MustDeclareVars", 1)
#include "..\src\Include\MCP-Constants.au3"

; Integration test for negative cases and raw protocol interop
Global $g_iPID = 0
Global $g_bBuffer = Binary("")

Main()
Exit 0

Func Main()
Local $sServerBin = @ScriptDir & "\..\bin\filesystem_server_x64.exe"
If Not FileExists($sServerBin) Then
    ConsoleWrite("FAIL: filesystem_server_x64.exe not found. Compile it first." & @CRLF)
    Exit 1
EndIf

; Run server child process
Local $iPID = Run('"' & $sServerBin & '"', "", @SW_HIDE, 11) ; redirected stdin/stdout
If @error Or $iPID = 0 Then
    ConsoleWrite("FAIL: Failed to spawn child server" & @CRLF)
    Exit 1
EndIf
$g_iPID = $iPID

Local $sMsg = ""

; 1. TEST: Invalid JSON (Parse Error)
$sMsg = TransactRaw('{"invalid_json"')
If Not StringInStr($sMsg, '"code":-32700') Then
    ConsoleWrite("FAIL: Raw invalid JSON did not return Parse Error (-32700). Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Parse Error Test" & @CRLF)

; 2. TEST: Request before initialize (Not Initialized)
$sMsg = TransactRaw('{"jsonrpc":"2.0","method":"tools/list","id":"1"}')
If Not StringInStr($sMsg, '"code":-32002') Then
    ConsoleWrite("FAIL: Request before initialize did not return Not Initialized (-32002). Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Before Initialize Error Test" & @CRLF)

; 3. Perform Handshake (Golden Message)
Local $sInitReq = '{"jsonrpc":"2.0","method":"initialize","id":"100","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"test-client","version":"1.0.0"}}}'
$sMsg = TransactRaw($sInitReq)
If Not StringInStr($sMsg, '"protocolVersion":"2025-06-18"') Or Not StringInStr($sMsg, '"id":"100"') Then
    ConsoleWrite("FAIL: Handshake failed. Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Initialize Handshake Test" & @CRLF)

; Send initialized notification (should not return response)
Local $bNotif = StringToBinary('{"jsonrpc":"2.0","method":"notifications/initialized"}' & @CRLF, 4)
StdinWrite($iPID, $bNotif)
Sleep(200) ; Wait for message processing

; 4. TEST: Unknown Method (Method Not Found)
$sMsg = TransactRaw('{"jsonrpc":"2.0","method":"unknown_method_xyz","id":"101"}')
If Not StringInStr($sMsg, '"code":-32601') Then
    ConsoleWrite("FAIL: Unknown method did not return Method Not Found (-32601). Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Method Not Found Test" & @CRLF)

; 5. TEST: tools/call missing name (Invalid Params)
$sMsg = TransactRaw('{"jsonrpc":"2.0","method":"tools/call","id":"102","params":{}}')
If Not StringInStr($sMsg, '"code":-32602') Then
    ConsoleWrite("FAIL: tools/call missing name did not return Invalid Params (-32602). Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Missing Params Test" & @CRLF)

; 6. TEST: tools/call non-existent tool (Invalid Params)
$sMsg = TransactRaw('{"jsonrpc":"2.0","method":"tools/call","id":"103","params":{"name":"non_existent_tool"}}')
If Not StringInStr($sMsg, '"code":-32602') Then
    ConsoleWrite("FAIL: tools/call non-existent tool did not return Invalid Params (-32602). Got: " & $sMsg & @CRLF)
    ProcessClose($iPID)
    Exit 1
EndIf
ConsoleWrite("PASS: Unknown Tool Test" & @CRLF)

ProcessClose($iPID)
ConsoleWrite("PASS: Test_MCP_Protocol_Negative" & @CRLF)
EndFunc

; Helper to write raw line and read response
Func TransactRaw($sPayload, $iTimeout = 5000)
    Local $bData = StringToBinary($sPayload & @CRLF, 4)
    StdinWrite($g_iPID, $bData)

    Local $hTimer = TimerInit()
    While TimerDiff($hTimer) < $iTimeout
        Local $vChunk = StdoutRead($g_iPID, False, True)
        If @error Then ExitLoop
        If BinaryLen($vChunk) > 0 Then
            $g_bBuffer &= $vChunk
        EndIf

        Local $sLine = ""
        Local $sAscii = BinaryToString($g_bBuffer, 1)
        Local $iPos = StringInStr($sAscii, @LF)
        If $iPos > 0 Then
            Local $bLine = BinaryMid($g_bBuffer, 1, $iPos - 1)
            $g_bBuffer = BinaryMid($g_bBuffer, $iPos + 1)
            $sLine = BinaryToString($bLine, 4)
            If StringRight($sLine, 1) = @CR Then $sLine = StringTrimRight($sLine, 1)
            Return $sLine
        EndIf
        Sleep(10)
    WEnd
    Return ""
EndFunc
