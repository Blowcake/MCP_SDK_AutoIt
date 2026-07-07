#include-once
#include <AutoItConstants.au3>
#include <String.au3>
#include <Array.au3>
#include "JSON.au3"

; --- Tool Configuration ---
Global Const $CONST_AU3CHECK_EXE = "C:\Program Files (x86)\AutoIt3\Au3Check.exe"
Global Const $CONST_AU3CHECK_PARAMS = "-d -w 1 -w 2 -w 3 -w 4 -w 5 -w 6 -w 7"
Global $g_bIsMythos = -1

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_IsMythos
; Description ...: Detects whether the local Au3Check version supports au3Mythos JSON diagnostics.
; Return values .: True if Mythos wrapper is supported, False otherwise.
; ===============================================================================================================================
Func _ST_Au3Check_IsMythos()
    If $g_bIsMythos == -1 Then
        $g_bIsMythos = False
        Local $s_CMD = '"' & $CONST_AU3CHECK_EXE & '" -mythos'
        Local $i_PID = Run($s_CMD, "", @SW_HIDE, $STDOUT_CHILD + $STDERR_CHILD)
        ProcessWaitClose($i_PID)
        Local $i_ExitCode = @extended
        Local $s_Out = StdoutRead($i_PID) & StderrRead($i_PID)
        If $i_ExitCode == 0 And StringInStr($s_Out, "au3Mythos") Then
            $g_bIsMythos = True
        EndIf
    EndIf
    Return $g_bIsMythos
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_Execute
; Description ...: Runs Au3Check.exe and parses raw or JSON output.
; Parameters ....: $s_Script_Path - Script path to compile/verify.
; Return values .: String - JSON-formatted diagnostic output.
; ===============================================================================================================================
Func _ST_Au3Check_Execute($s_Script_Path)
    If Not FileExists($s_Script_Path) Then
        Return "Error: File not found: " & $s_Script_Path
    EndIf

    Local $s_CMD
    If _ST_Au3Check_IsMythos() Then
        $s_CMD = '"' & $CONST_AU3CHECK_EXE & '" ' & $CONST_AU3CHECK_PARAMS & ' -json_out "' & $s_Script_Path & '"'
    Else
        $s_CMD = '"' & $CONST_AU3CHECK_EXE & '" ' & $CONST_AU3CHECK_PARAMS & ' "' & $s_Script_Path & '"'
    EndIf

    Local $i_PID = Run($s_CMD, "", @SW_HIDE, $STDOUT_CHILD + $STDERR_CHILD)
    ProcessWaitClose($i_PID)
    Local $i_ExitCode = @extended

    Local $s_Stdout = StdoutRead($i_PID)
    Local $s_Stderr = StderrRead($i_PID)

    If _ST_Au3Check_IsMythos() Then
        Return _ST_Au3Check_Parse_Mythos_Output($s_Script_Path, $i_ExitCode, $s_Stdout & $s_Stderr)
    Else
        Return _ST_Au3Check_Parse_Output($s_Script_Path, $i_ExitCode, $s_Stdout & $s_Stderr)
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_Parse_Output
; Description ...: Parses vanilla Au3Check plain text error logs using regex extraction.
; ===============================================================================================================================
Func _ST_Au3Check_Parse_Output($s_Script, $i_ExitCode, $s_Output)
    Local $m_Result[]
    $m_Result["script"] = $s_Script
    $m_Result["exit_code"] = $i_ExitCode
    
    Local $m_Files[] ; Map of file paths -> arrays of issues
    Local $i_Errors = 0
    Local $i_Warnings = 0

    Local $a_Lines = StringSplit(StringReplace($s_Output, @CR, ""), @LF)
    Local $m_Issue = 0
    Local $s_Current_File = ""

    For $i = 1 To $a_Lines[0]
        Local $s_Line = StringStripWS($a_Lines[$i], 2)
        If $s_Line == "" Then ContinueLoop

        ; Pattern 1: Issue Header -> "File"(Line,Col) : type: Message
        Local $a_Match = StringRegExp($s_Line, '^"(.+)"\((\d+),(\d+)\)\s+:\s+(\w+):\s+(.+)$', 3)
        If IsArray($a_Match) Then
            ; Save previous issue if exists
            If IsMap($m_Issue) Then
                _ST_Au3Check_Add_Issue($m_Files, $s_Current_File, $m_Issue)
            EndIf

            $s_Current_File = $a_Match[0]
            Local $m_New_Issue[]
            $m_New_Issue["line"] = Number($a_Match[1])
            $m_New_Issue["col"] = Number($a_Match[2])
            $m_New_Issue["type"] = StringLower($a_Match[3])
            $m_New_Issue["message"] = $a_Match[4]
            $m_New_Issue["context"] = ""
            
            $m_Issue = $m_New_Issue
            ContinueLoop
        EndIf

        ; Pattern 2: Summary -> Path - X error(s), Y warning(s)
        Local $a_Summary = StringRegExp($s_Line, '^.+\s+-\s+(\d+)\s+error\(s\),\s+(\d+)\s+warning\(s\)$', 3)
        If IsArray($a_Summary) Then
            $i_Errors = Number($a_Summary[0])
            $i_Warnings = Number($a_Summary[1])
            ContinueLoop
        EndIf

        ; Handle Context Lines (Source Code Snippet + Pointer)
        If IsMap($m_Issue) Then
            $m_Issue["context"] &= $s_Line & @CRLF
        EndIf
    Next

    ; Add final issue if exists
    If IsMap($m_Issue) Then
        _ST_Au3Check_Add_Issue($m_Files, $s_Current_File, $m_Issue)
    EndIf

    Local $m_Summary[]
    $m_Summary["errors"] = $i_Errors
    $m_Summary["warnings"] = $i_Warnings

    $m_Result["summary"] = $m_Summary
    $m_Result["files"] = $m_Files

    Return _JSON_GenerateCompact($m_Result)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_Parse_Mythos_Output
; Description ...: Parses the structured JSON payload output of au3Mythos diagnostics.
; ===============================================================================================================================
Func _ST_Au3Check_Parse_Mythos_Output($s_Script, $i_ExitCode, $s_Output)
    Local $oMythos = _JSON_Parse($s_Output)
    If @error Or Not IsMap($oMythos) Then
        ; Fallback to legacy parsing if the JSON parse fails
        Return _ST_Au3Check_Parse_Output($s_Script, $i_ExitCode, $s_Output)
    EndIf

    Local $m_Result[]
    $m_Result["script"] = $s_Script
    $m_Result["exit_code"] = $i_ExitCode
    $m_Result["engine"] = "mythos"

    Local $m_Summary[]
    Local $i_Errors = 0
    Local $i_Warnings = 0
    If MapExists($oMythos, "summary") Then
        Local $mSum = $oMythos["summary"]
        If MapExists($mSum, "errors") Then $i_Errors = Int($mSum["errors"])
        If MapExists($mSum, "warnings") Then $i_Warnings = Int($mSum["warnings"])
    EndIf
    $m_Summary["errors"] = $i_Errors
    $m_Summary["warnings"] = $i_Warnings
    $m_Result["summary"] = $m_Summary

    Local $m_Files[] ; Map of file paths -> arrays of issues
    If MapExists($oMythos, "diagnostics") Then
        Local $aDiags = $oMythos["diagnostics"]
        If IsArray($aDiags) Then
            For $i = 0 To UBound($aDiags) - 1
                Local $oDiag = $aDiags[$i]
                Local $sFile = MapExists($oDiag, "file") ? $oDiag["file"] : $s_Script
                
                ; Normalize file path slashes to backslashes for consistency
                $sFile = StringReplace($sFile, "/", "\")
                
                Local $m_Issue[]
                $m_Issue["line"] = MapExists($oDiag, "line") ? Number($oDiag["line"]) : 0
                $m_Issue["col"] = MapExists($oDiag, "column") ? Number($oDiag["column"]) : 0
                $m_Issue["type"] = MapExists($oDiag, "severity") ? StringLower($oDiag["severity"]) : "warning"
                $m_Issue["message"] = MapExists($oDiag, "desc") ? $oDiag["desc"] : ""
                $m_Issue["context"] = "" ; Mythos doesn't need context line as desc is very rich
                
                ; Enrich with Mythos rich metadata
                $m_Issue["diagnostic_type"] = MapExists($oDiag, "type") ? $oDiag["type"] : ""
                $m_Issue["func"] = MapExists($oDiag, "func") ? $oDiag["func"] : ""
                $m_Issue["var"] = MapExists($oDiag, "var") ? $oDiag["var"] : ""
                
                If MapExists($oDiag, "details") Then
                    $m_Issue["details"] = $oDiag["details"]
                Else
                    $m_Issue["details"] = Null
                EndIf

                _ST_Au3Check_Add_Issue($m_Files, $sFile, $m_Issue)
            Next
        EndIf
    EndIf

    $m_Result["files"] = $m_Files
    
    ; Also attach raw diagnostics for clients that want the exact Mythos payload
    If MapExists($oMythos, "diagnostics") Then
        $m_Result["diagnostics"] = $oMythos["diagnostics"]
    EndIf

    Return _JSON_GenerateCompact($m_Result)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_LookupLine
; Description ...: Looks up statement line numbers inside compiled/preprocessed source code.
; ===============================================================================================================================
Func _ST_Au3Check_LookupLine($s_Script_Path, $iLineNum, $bCompiled = True)
    If Not _ST_Au3Check_IsMythos() Then
        Return "Error: Line lookup requires the au3Mythos wrapper to be active."
    EndIf

    If Not FileExists($s_Script_Path) Then
        Return "Error: Entry-point script not found: " & $s_Script_Path
    EndIf

    Local $s_CMD = '"' & $CONST_AU3CHECK_EXE & '" -lookup_runtime_line ' & Number($iLineNum)
    If $bCompiled Then $s_CMD &= ' -compiled'
    $s_CMD &= ' -json_out "' & $s_Script_Path & '"'

    Local $i_PID = Run($s_CMD, "", @SW_HIDE, $STDOUT_CHILD + $STDERR_CHILD)
    ProcessWaitClose($i_PID)

    Local $s_Stdout = StdoutRead($i_PID)
    Local $s_Stderr = StderrRead($i_PID)
    Local $s_Output = StringStripWS($s_Stdout & $s_Stderr, 3)

    ; Validate JSON
    Local $oJson = _JSON_Parse($s_Output)
    If @error Or Not IsMap($oJson) Then
        Return "Error: Failed to parse line lookup output. Output: " & $s_Output
    EndIf

    Return $s_Output
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: _ST_Au3Check_Add_Issue
; Description ...: Internal helper to push issues into mapping lists.
; ===============================================================================================================================
Func _ST_Au3Check_Add_Issue(ByRef $m_Map, $s_File_Path, $m_Issue)
    Local $a_List
    If Not MapExists($m_Map, $s_File_Path) Then
        Local $a_New[0]
        $a_List = $a_New
    Else
        $a_List = $m_Map[$s_File_Path]
    EndIf
    _ArrayAdd($a_List, $m_Issue)
    $m_Map[$s_File_Path] = $a_List
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_HasIssues
; Description ...: Checks if any issues (errors/warnings) are documented in the result JSON.
; ===============================================================================================================================
Func _ST_Au3Check_HasIssues($s_Json)
    Local $m_Data = _JSON_Parse($s_Json)
    If Not IsMap($m_Data) Then Return True ; Treat parse error as issue
    Local $m_Summary = $m_Data["summary"]
    If $m_Summary["errors"] > 0 Or $m_Summary["warnings"] > 0 Then Return True
    Return False
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ST_Au3Check_GetSummary
; Description ...: Retrives human-readable diagnostics count summary.
; ===============================================================================================================================
Func _ST_Au3Check_GetSummary($s_Json)
    Local $m_Data = _JSON_Parse($s_Json)
    If Not IsMap($m_Data) Then Return "Error: Failed to parse Au3Check result."
    Local $m_Summary = $m_Data["summary"]
    Return $m_Summary["errors"] & " Error(s), " & $m_Summary["warnings"] & " Warning(s)."
EndFunc
