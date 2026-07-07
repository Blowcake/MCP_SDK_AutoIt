Opt("MustDeclareVars", 1)
#include <File.au3>
#include "..\..\src\Include\MCP.au3"
#include "..\..\src\Include\ST-Au3Check.au3"
#include "..\..\src\Include\MCP-UI-Automation.au3"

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
_MCP_Server_Init($g_mMCPServer_DefaultContext, "autoit-server", "1.2.0")
_MCP_Log_Init("", "AutoItServer_")
_MCP_Log_Runtime("AutoIt Server initialized.")
_MCP_Log_Runtime("Allowed Root Path: " & $g_sRootPath)

; 2. Define schema properties
Global $mScriptPathProperty[]
$mScriptPathProperty["type"] = "string"
$mScriptPathProperty["description"] = "Absolute path to the AutoIt script file (.au3)"

Global $mPathProperty[]
$mPathProperty["type"] = "string"
$mPathProperty["description"] = "Absolute path to the AutoIt script file (.au3)"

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
$mCheckPropsMap["path"] = $mPathProperty
$mCheckSchema["properties"] = $mCheckPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "au3check", "Performs static syntax analysis on an AutoIt3 (.au3) script using the official Au3Check executable. Returns structured JSON results including errors, warnings, and source context. CRITICAL: MUST ONLY be run on the ROOT/Entry-point source file. Running on includes in isolation will cause false positive errors about missing dependencies.", $mCheckSchema, "Au3CheckCallback")

; --- au3check_lookup_line Tool Registration ---
Global $mLookupSchema[]
$mLookupSchema["type"] = "object"
Global $aLookupReq[2] = ["path", "line"]
$mLookupSchema["required"] = $aLookupReq
Global $mLookupPropsMap[]
$mLookupPropsMap["path"] = $mPathProperty
$mLookupPropsMap["script_path"] = $mScriptPathProperty

Global $mLookupLineProperty[]
$mLookupLineProperty["type"] = "integer"
$mLookupLineProperty["description"] = "The runtime error line number to translate."
$mLookupPropsMap["line"] = $mLookupLineProperty

Global $mLookupCompiledProperty[]
$mLookupCompiledProperty["type"] = "boolean"
$mLookupCompiledProperty["description"] = "Set to true if mapping a compiled binary crash (default: true)"
$mLookupPropsMap["compiled"] = $mLookupCompiledProperty

$mLookupSchema["properties"] = $mLookupPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "au3check_lookup_line", "Use this tool IMMEDIATELY when an AutoIt runtime error popup or log specifies a line number. It is the fastest and only reliable way to map preprocessed or compiled statement line numbers back to the exact developer's source file path, original line, and code snippet. Do NOT guess or do manual directory searches.", $mLookupSchema, "Au3CheckLookupLineCallback")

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

; --- inspect_window Tool Registration ---
Global $mInspectSchema[]
$mInspectSchema["type"] = "object"
Global $aInspectReq[1] = ["action"]
$mInspectSchema["required"] = $aInspectReq
Global $mInspectPropsMap[]

Global $mInspectActionProperty[]
$mInspectActionProperty["type"] = "string"
$mInspectActionProperty["description"] = "Action: 'list_windows', 'get_info'."
$mInspectPropsMap["action"] = $mInspectActionProperty

Global $mInspectTitleProperty[]
$mInspectTitleProperty["type"] = "string"
$mInspectTitleProperty["description"] = "Window Title for 'get_info'."
$mInspectPropsMap["title"] = $mInspectTitleProperty

$mInspectSchema["properties"] = $mInspectPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "inspect_window", "Inspect open windows. List windows, get detailed info used for UI automation.", $mInspectSchema, "InspectWindowCallback")

; --- manage_ui Tool Registration ---
Global $mUISchema[]
$mUISchema["type"] = "object"
Global $aUIReq[1] = ["action"]
$mUISchema["required"] = $aUIReq
Global $mUIPropsMap[]

Global $mUIActionProperty[]
$mUIActionProperty["type"] = "string"
$mUIActionProperty["description"] = "The UI action to perform."
$mUIPropsMap["action"] = $mUIActionProperty

Global $mUIWindowProperty[]
$mUIWindowProperty["type"] = "string"
$mUIWindowProperty["description"] = "Target Window Handle (preferred) or Title. Required for most actions."
$mUIPropsMap["window"] = $mUIWindowProperty

Global $mUITitlePatternProperty[]
$mUITitlePatternProperty["type"] = "string"
$mUITitlePatternProperty["description"] = "Required for 'find_windows' (unless using process_id). Wildcards supported."
$mUIPropsMap["title_pattern"] = $mUITitlePatternProperty

Global $mUIProcessIdProperty[]
$mUIProcessIdProperty["type"] = "integer"
$mUIProcessIdProperty["description"] = "Optional for 'find_windows': specific Process ID to target."
$mUIPropsMap["process_id"] = $mUIProcessIdProperty

Global $mUISelectorProperty[]
$mUISelectorProperty["type"] = "string"
$mUISelectorProperty["description"] = "Control Selector. Format: 'ID:123', 'CLASS:Edit', 'TEXT:Submit', or 'POS:X,Y'."
$mUIPropsMap["selector"] = $mUISelectorProperty

Global $mUIButtonProperty[]
$mUIButtonProperty["type"] = "string"
$mUIButtonProperty["description"] = "Optional for 'click_control': 'left', 'right', 'double'. Default: 'left'."
$mUIPropsMap["button"] = $mUIButtonProperty

Global $mUIKeysProperty[]
$mUIKeysProperty["type"] = "string"
$mUIKeysProperty["description"] = "Required for 'send_keys': Text or Special Keys (e.g. '{ENTER}')."
$mUIPropsMap["keys"] = $mUIKeysProperty

Global $mUITextProperty[]
$mUITextProperty["type"] = "string"
$mUITextProperty["description"] = "Required for 'set_control_value': The text to set directly."
$mUIPropsMap["text"] = $mUITextProperty

Global $mUIPathProperty[]
$mUIPathProperty["type"] = "string"
$mUIPathProperty["description"] = "Required for 'capture_screenshot': Absolute path for the output image."
$mUIPropsMap["path"] = $mUIPathProperty

Global $mUITimeoutProperty[]
$mUITimeoutProperty["type"] = "integer"
$mUITimeoutProperty["description"] = "Optional for 'wait_for_control': Timeout in seconds (default 10)."
$mUIPropsMap["timeout"] = $mUITimeoutProperty

$mUISchema["properties"] = $mUIPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "manage_ui", "Comprehensive UI Automation Toolset. Allows finding windows, inspecting control hierarchies (DOM-like), interacting with controls (Click/Type), and visual verification.", $mUISchema, "ManageUICallback")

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
    Local $sScriptPath = MapExists($mArgs, "script_path") ? $mArgs["script_path"] : (MapExists($mArgs, "path") ? $mArgs["path"] : "")
    If $sScriptPath == "" Then Return SetError(1, 0, "Error: script_path or path parameter required.")

    _MCP_Log_Runtime("Executing au3check for: " & $sScriptPath)

    If Not _IsPathAllowed($sScriptPath) Then
        Return SetError(4, 0, "Error: Access denied. Script path is outside allowed root directory: " & $sScriptPath)
    EndIf

    If Not FileExists($sScriptPath) Then
        Return SetError(1, 0, "Error: Script file does not exist: " & $sScriptPath)
    EndIf

    Local $sOutput = _ST_Au3Check_Execute($sScriptPath)
    If StringLeft($sOutput, 6) == "Error:" Then
        Return SetError(3, 0, $sOutput)
    EndIf

    Return $sOutput
EndFunc

Func Au3CheckLookupLineCallback($mArgs)
    Local $sScriptPath = MapExists($mArgs, "script_path") ? $mArgs["script_path"] : (MapExists($mArgs, "path") ? $mArgs["path"] : "")
    If $sScriptPath == "" Then Return SetError(1, 0, "Error: script_path or path parameter required.")

    Local $iLine = MapExists($mArgs, "line") ? Number($mArgs["line"]) : 0
    If $iLine <= 0 Then Return SetError(1, 0, "Error: line parameter must be a positive integer.")

    Local $bCompiled = MapExists($mArgs, "compiled") ? ($mArgs["compiled"] == True) : True

    _MCP_Log_Runtime("Executing au3check_lookup_line for: " & $sScriptPath & " (line: " & $iLine & ")")

    If Not _IsPathAllowed($sScriptPath) Then
        Return SetError(4, 0, "Error: Access denied. Script path is outside allowed root directory: " & $sScriptPath)
    EndIf

    If Not FileExists($sScriptPath) Then
        Return SetError(1, 0, "Error: Entry-point script does not exist: " & $sScriptPath)
    EndIf

    Local $sOutput = _ST_Au3Check_LookupLine($sScriptPath, $iLine, $bCompiled)
    If StringLeft($sOutput, 6) == "Error:" Then
        Return SetError(3, 0, $sOutput)
    EndIf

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

Func InspectWindowCallback($mArgs)
    Local $sAction = MapExists($mArgs, "action") ? $mArgs["action"] : "list_windows"
    Local $sTitle = MapExists($mArgs, "title") ? $mArgs["title"] : ""

    _MCP_Log_Runtime("Executing inspect_window (action: " & $sAction & ", title: " & $sTitle & ")")

    Local $sOutput = ""
    If $sAction == "list_windows" Then
        Local $aList = WinList()
        Local $aOut[1]
        Local $iCount = 0
        For $i = 1 To $aList[0][0]
            Local $sT = $aList[$i][0]
            Local $hW = $aList[$i][1]
            If BitAND(WinGetState($hW), 2) Then ; Visible
                Local $mWin[]
                $mWin["title"] = $sT
                $mWin["handle"] = String($hW)
                $mWin["process"] = WinGetProcess($hW)
                ReDim $aOut[$iCount + 1]
                $aOut[$iCount] = $mWin
                $iCount += 1
            EndIf
        Next

        Local $mFinal[]
        $mFinal["windows"] = $aOut
        $sOutput = _JSON_GenerateCompact($mFinal)

    ElseIf $sAction == "get_info" Then
        If $sTitle == "" Then Return SetError(1, 0, "Error: Title required for get_info.")
        Local $hWin = WinGetHandle($sTitle)
        If @error Then Return SetError(2, 0, "Error: Window not found.")

        Local $mWin[]
        $mWin["title"] = WinGetTitle($hWin)
        $mWin["handle"] = String($hWin)
        $mWin["process"] = WinGetProcess($hWin)
        $mWin["text"] = WinGetText($hWin)
        Local $aPos = WinGetPos($hWin)
        If IsArray($aPos) Then
            $mWin["x"] = $aPos[0]
            $mWin["y"] = $aPos[1]
            $mWin["w"] = $aPos[2]
            $mWin["h"] = $aPos[3]
        EndIf

        $sOutput = _JSON_GenerateCompact($mWin)
    Else
        Return SetError(3, 0, "Error: Unknown action.")
    EndIf

    Return $sOutput
EndFunc

Func ManageUICallback($mArgs)
    Local $sAction = MapExists($mArgs, "action") ? $mArgs["action"] : ""
    _MCP_Log_Runtime("Executing manage_ui (action: " & $sAction & ")")

    If $sAction == "capture_screenshot" Then
        Local $sPath = MapExists($mArgs, "path") ? $mArgs["path"] : ""
        If $sPath == "" Then Return SetError(1, 0, "Error: Output path required.")
        If Not _IsPathAllowed($sPath) Then
            Return SetError(4, 0, "Error: Access denied. Screenshot output path is outside allowed root directory: " & $sPath)
        EndIf
    EndIf

    Local $sOutput = _RunManageUI($mArgs)
    If StringLeft($sOutput, 6) == "Error:" Then
        Return SetError(3, 0, $sOutput)
    EndIf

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
