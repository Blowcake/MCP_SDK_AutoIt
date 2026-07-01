Opt("MustDeclareVars", 1)
#include <File.au3>
#include "..\..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: autoit_server
; Description ...: Reference AutoIt example toolchain MCP Server implementation using the AutoIt MCP SDK.
; Author ........: Harald Frank
; ===============================================================================================================================

; Parse Command Line Parameters
Global $g_sRootPath = @ScriptDir ; Default root

Global $iCmdCount = $CmdLine[0]
Global $sArg = ""
For $i = 1 To $iCmdCount
    $sArg = $CmdLine[$i]
    If $sArg == "--root" And $i < $iCmdCount Then
        $g_sRootPath = $CmdLine[$i + 1]
        $i += 1 ; skip next arg
    EndIf
Next

; Trim leading/trailing quotes from root
$g_sRootPath = StringRegExpReplace($g_sRootPath, '^"|"$', '')
; Canonicalize root path
$g_sRootPath = StringUpper(_PathFull($g_sRootPath))
If StringRight($g_sRootPath, 1) <> "\" Then $g_sRootPath &= "\"

; 1. Initialize Server
_MCP_Server_Init($g_mMCPServer_DefaultContext, "autoit-server", "1.0.0")
_MCP_Log_Init("", "AutoItServer_")
_MCP_Log_Runtime("AutoIt Server initialized.")
_MCP_Log_Runtime("Allowed Root Path: " & $g_sRootPath)

; 2. Define schema properties
Global $mScriptPathProperty[]
$mScriptPathProperty["type"] = "string"
$mScriptPathProperty["description"] = "Absolute path to the AutoIt script file (.au3)"

Global $mExePathProperty[]
$mExePathProperty["type"] = "string"
$mExePathProperty["description"] = "Absolute output path for the compiled executable (.exe)"

; --- au3check Tool Registration ---
Global $mCheckSchema[]
$mCheckSchema["type"] = "object"
Global $aCheckReq[1] = ["script_path"]
$mCheckSchema["required"] = $aCheckReq
Global $mCheckPropsMap[]
$mCheckPropsMap["script_path"] = $mScriptPathProperty
$mCheckSchema["properties"] = $mCheckPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "au3check", "Checks the syntax of an AutoIt script using Au3Check.exe", $mCheckSchema, "Au3CheckCallback")

; --- aut2exe Tool Registration ---
Global $mCompileSchema[]
$mCompileSchema["type"] = "object"
Global $aCompileReq[2] = ["script_path", "exe_path"]
$mCompileSchema["required"] = $aCompileReq
Global $mCompilePropsMap[]
$mCompilePropsMap["script_path"] = $mScriptPathProperty
$mCompilePropsMap["exe_path"] = $mExePathProperty
$mCompileSchema["properties"] = $mCompilePropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "aut2exe", "Compiles an AutoIt script into a 64-bit executable using Aut2Exe_x64.exe", $mCompileSchema, "Aut2ExeCallback")

; --- autoit3 Tool Registration ---
Global $mRunSchema[]
$mRunSchema["type"] = "object"
Global $aRunReq[1] = ["script_path"]
$mRunSchema["required"] = $aRunReq
Global $mRunPropsMap[]
$mRunPropsMap["script_path"] = $mScriptPathProperty
$mRunSchema["properties"] = $mRunPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "autoit3", "Runs an AutoIt script using AutoIt3_x64.exe and captures its console output", $mRunSchema, "AutoIt3Callback")

; --- watchdog_status Tool Registration ---
Global $mStatusSchema[]
$mStatusSchema["type"] = "object"
Global $aStatusReq[0] ; empty
$mStatusSchema["required"] = $aStatusReq
Global $mStatusPropsMap[]
$mStatusSchema["properties"] = $mStatusPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "watchdog_status", "Checks if the background Watchdog resolver service is active", $mStatusSchema, "WatchdogStatusCallback")

; 3. Start the Server
_MCP_Server_Start($g_mMCPServer_DefaultContext)

; ===============================================================================================================================
; Callback Functions
; ===============================================================================================================================

Func Au3CheckCallback($mArgs)
    Local $sScriptPath = $mArgs["script_path"]
    _MCP_Log_Runtime("Executing au3check for: " & $sScriptPath)

    If Not _IsPathAllowed($sScriptPath) Then
        Return SetError(4, 0, "Error: Access denied. Script path is outside allowed root directory: " & $sScriptPath)
    EndIf

    If Not FileExists($sScriptPath) Then
        Return SetError(1, 0, "Error: Script file does not exist: " & $sScriptPath)
    EndIf

    Local $sAu3CheckPath = "C:\Program Files (x86)\AutoIt3\Au3Check.exe"
    If Not FileExists($sAu3CheckPath) Then
        Return SetError(2, 0, "Error: Au3Check.exe not found at: " & $sAu3CheckPath)
    EndIf

    ; Command: "C:\Program Files (x86)\AutoIt3\Au3Check.exe" -d -w 1 -w 2 -w 7 "script.au3"
    Local $sCmd = '"' & $sAu3CheckPath & '" -d -w 1 -w 2 -w 7 "' & $sScriptPath & '"'
    Local $sOutput = __RunCLIAndCapture($sCmd)
    If @error Then Return SetError(3, @error, $sOutput)

    Return $sOutput
EndFunc

Func Aut2ExeCallback($mArgs)
    Local $sScriptPath = $mArgs["script_path"]
    Local $sExePath = $mArgs["exe_path"]
    _MCP_Log_Runtime("Executing aut2exe compilation for: " & $sScriptPath & " -> " & $sExePath)

    If Not _IsPathAllowed($sScriptPath) Then
        Return SetError(5, 0, "Error: Access denied. Script path is outside allowed root directory: " & $sScriptPath)
    EndIf

    If Not _IsPathAllowed($sExePath) Then
        Return SetError(6, 0, "Error: Access denied. Target executable path is outside allowed root directory: " & $sExePath)
    EndIf

    If Not FileExists($sScriptPath) Then
        Return SetError(1, 0, "Error: Script file does not exist: " & $sScriptPath)
    EndIf

    Local $sAut2ExePath = "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2exe_x64.exe"
    If Not FileExists($sAut2ExePath) Then
        Return SetError(2, 0, "Error: Aut2Exe_x64.exe not found at: " & $sAut2ExePath)
    EndIf

    ; Command: "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2exe_x64.exe" /in "script.au3" /out "out.exe" /nopack /comp 2 /x64 /console
    Local $sCmd = '"' & $sAut2ExePath & '" /in "' & $sScriptPath & '" /out "' & $sExePath & '" /nopack /comp 2 /x64 /console'
    Local $sOutput = __RunCLIAndCapture($sCmd)
    If @error Then Return SetError(3, @error, $sOutput)

    If Not FileExists($sExePath) Then
        Return SetError(4, 0, "Error: Compilation completed but output executable was not created. Output: " & $sOutput)
    EndIf

    Return "Successfully compiled script. Output details: " & $sOutput
EndFunc

Func AutoIt3Callback($mArgs)
    Local $sScriptPath = $mArgs["script_path"]
    _MCP_Log_Runtime("Executing autoit3 for: " & $sScriptPath)

    If Not _IsPathAllowed($sScriptPath) Then
        Return SetError(4, 0, "Error: Access denied. Script path is outside allowed root directory: " & $sScriptPath)
    EndIf

    If Not FileExists($sScriptPath) Then
        Return SetError(1, 0, "Error: Script file does not exist: " & $sScriptPath)
    EndIf

    Local $sAutoIt3Path = "C:\Program Files (x86)\AutoIt3\AutoIt3_x64.exe"
    If Not FileExists($sAutoIt3Path) Then
        Return SetError(2, 0, "Error: AutoIt3_x64.exe not found at: " & $sAutoIt3Path)
    EndIf

    ; Command: "C:\Program Files (x86)\AutoIt3\AutoIt3_x64.exe" "script.au3"
    Local $sCmd = '"' & $sAutoIt3Path & '" "' & $sScriptPath & '"'
    Local $sOutput = __RunCLIAndCapture($sCmd)
    If @error Then Return SetError(3, @error, $sOutput)

    Return $sOutput
EndFunc

Func WatchdogStatusCallback($mArgs)
    #forceref $mArgs
    _MCP_Log_Runtime("Checking watchdog status...")

    Local $bActive = ProcessExists("Watchdog_Resolver_x64.exe") ? True : False
    Local $mResult[]
    $mResult["watchdog_resolver_running"] = $bActive
    $mResult["watchdog_active"] = $bActive
    $mResult["mcp_watchdog_active"] = ProcessExists("Watchdog_x64.exe") ? True : False
    Return _MCP_Server_StructuredResult($mResult, "Watchdog status check")
EndFunc

Func _IsPathAllowed($sPath)
    Local $sClean = StringRegExpReplace($sPath, '^"|"$', '')
    Local $sAbsolute = StringUpper(_PathFull($sClean))
    
    If FileExists($sClean) And StringInStr(FileGetAttrib($sClean), "D") And StringRight($sAbsolute, 1) <> "\" Then
        $sAbsolute &= "\"
    EndIf
    
    If StringLeft($sAbsolute, StringLen($g_sRootPath)) == $g_sRootPath Then
        Return True
    EndIf
    Return False
EndFunc

; ===============================================================================================================================
; Helper Functions
; ===============================================================================================================================

Func __RunCLIAndCapture($sCmdLine)
    ; Run command and redirect stdout/stderr merged (0x2 + 0x4 + 0x8 = 14)
    Local $iPID = Run($sCmdLine, "", @SW_HIDE, 14)
    If @error Or $iPID = 0 Then
        Return SetError(1, @error, "Failed to execute: " & $sCmdLine)
    EndIf

    Local $sOutput = ""
    Local $sChunk = ""
    Local $hTimer = TimerInit()

    While 1
        $sChunk = StdoutRead($iPID)
        If @error Then ExitLoop
        If $sChunk <> "" Then
            $sOutput &= $sChunk
        EndIf
        
        ; Safety timeout (30 seconds)
        If TimerDiff($hTimer) > 30000 Then
            ProcessClose($iPID)
            Return SetError(2, 0, "Timeout exceeded during process execution. Output read so far: " & $sOutput)
        EndIf

        Sleep(10)
    WEnd

    Return $sOutput
EndFunc
