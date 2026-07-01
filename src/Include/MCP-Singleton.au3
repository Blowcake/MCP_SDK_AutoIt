#include-once
#include <Misc.au3>

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Singleton
; Description ...: Mutex control and parent process watchdog monitoring UDF for the Model Context Protocol (MCP).
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Singleton_Init
; Description ...: Initializes a system mutex to ensure only a single instance of the server runs concurrently.
; Syntax.........: _MCP_Singleton_Init([$sName = ""])
; Parameters ....: $sName - Unique name for the mutex. Defaults to @ScriptName if empty.
; Return values .: True if this is the only instance, or if duplicate bypass rules apply. Exits the program with code 1 if a duplicate is found.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Singleton_Init($sName = "")
    ; Check if --shared is specified on command line to bypass singleton checks
    Local $bShared = False
    For $i = 1 To $CmdLine[0]
        If $CmdLine[$i] == "--shared" Then
            $bShared = True
            ExitLoop
        EndIf
    Next
    If $bShared Then Return True

    If $sName = "" Then $sName = @ScriptName
    
    Local $hSingleton = _Singleton($sName, 1)
    If $hSingleton = 0 Then
        ; Duplicate instance detected.
        Local $aList = ProcessList(@ScriptName)
        Local $iOtherPID = 0
        For $i = 1 To $aList[0][0]
            If $aList[$i][1] <> @AutoItPID Then
                $iOtherPID = $aList[$i][1]
                ExitLoop
            EndIf
        Next

        If $iOtherPID = 0 Then
            ; Mutex is orphaned by a terminated master process
            Return True
        EndIf

        ; Check if the duplicate process shares our parent PID
        Local $iMyParentPID = _MCP_Watchdog_GetParentPID(@AutoItPID)
        Local $iOtherParentPID = _MCP_Watchdog_GetParentPID($iOtherPID)
        If $iMyParentPID > 0 And $iMyParentPID == $iOtherParentPID Then
            Return True
        EndIf

        ; Signal duplicate detection to Stderr and exit
        Local $sErrorMsg = "FATAL: Duplicate instance detected for " & $sName & ". Conflicting PID: " & $iOtherPID & ". Exiting."
        ConsoleWriteError($sErrorMsg & @CRLF)
        Exit 1
    EndIf
    
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Watchdog_GetParentPID
; Description ...: Resolves the parent process ID (PID) of the current process or a specified target process.
; Syntax.........: _MCP_Watchdog_GetParentPID([$iPID = 0])
; Parameters ....: $iPID - Process ID to query. Defaults to the current process (@AutoItPID) if 0.
; Return values .: Parent PID on success, 0 on failure and sets:
;                  |@error = 1 - CreateToolhelp32Snapshot failed
;                  |@error = 2 - Target PID not found in process table
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Watchdog_GetParentPID($iPID = 0)
    If $iPID == 0 Then $iPID = @AutoItPID
    Local $hSnapshot = DllCall("kernel32.dll", "ptr", "CreateToolhelp32Snapshot", "int", 0x2, "int", 0) ; 0x2 = TH32CS_SNAPPROCESS
    If @error Or $hSnapshot[0] == -1 Then Return SetError(1, 0, 0)

    Local $tProcess = DllStructCreate("dword dwSize;dword cntUsage;dword th32ProcessID;ptr th32DefaultHeapID;dword th32ModuleID;dword cntThreads;dword th32ParentProcessID;long pcPriClassBase;dword dwFlags;char szExeFile[260]")
    DllStructSetData($tProcess, "dwSize", DllStructGetSize($tProcess))

    Local $aRet = DllCall("kernel32.dll", "int", "Process32First", "ptr", $hSnapshot[0], "ptr", DllStructGetPtr($tProcess))
    Local $iParentPID = 0
    While $aRet[0]
        If DllStructGetData($tProcess, "th32ProcessID") == $iPID Then
            $iParentPID = DllStructGetData($tProcess, "th32ParentProcessID")
            ExitLoop
        EndIf
        $aRet = DllCall("kernel32.dll", "int", "Process32Next", "ptr", $hSnapshot[0], "ptr", DllStructGetPtr($tProcess))
    WEnd

    DllCall("kernel32.dll", "int", "CloseHandle", "ptr", $hSnapshot[0])
    If $iParentPID == 0 Then Return SetError(2, 0, 0)
    Return $iParentPID
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Watchdog_Check
; Description ...: Checks if the parent process still exists. Exits with code 2 if the parent process has exited.
; Syntax.........: _MCP_Watchdog_Check($iParentPID)
; Parameters ....: $iParentPID - The process ID of the parent process to check.
; Return values .: True if parent process is still running. Exits program if parent process does not exist.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Watchdog_Check($iParentPID)
    If $iParentPID > 0 And Not ProcessExists($iParentPID) Then
        ConsoleWriteError("FATAL: Parent process (PID: " & $iParentPID & ") has terminated. Watchdog aborting server." & @CRLF)
        Exit 2
    EndIf
    Return True
EndFunc
