#include-once
#include <File.au3>
#include <Date.au3>
#include "MCP-Constants.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Logging
; Description ...: Unified logging, access log formatting, and file rotation UDF for the Model Context Protocol (MCP).
; Author ........: Harald Frank
; ===============================================================================================================================

Global $g_sMCP_LogDir = @ScriptDir & "\Logs"
Global $g_sMCP_Log_Stdin = ""
Global $g_sMCP_Log_Stdout = ""
Global $g_sMCP_Log_Stderr = ""
Global $g_sMCP_Log_Access = ""
Global $g_sMCP_Log_Runtime = ""
Global $g_sMCP_Log_RawStdin = ""
Global $g_sMCP_Log_RawStdout = ""
Global $g_bMCP_LoggingEnabled = True
Global $g_sMCP_ClientName = "unknown"
Global $g_bMCP_LogNotifySuppressed = False
Global $g_bMCP_ClientInitialized = False
Global $g_bMCP_NotifyEnabled = False
Global $g_bMCP_AuthActive = False


; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Init
; Description ...: Initializes the logging directories and files with a timestamped prefix.
; Syntax.........: _MCP_Log_Init([$sCustomLogDir = ""[, $sPrefix = ""]])
; Parameters ....: $sCustomLogDir - Optional override for the log storage directory.
;                  $sPrefix        - Optional prefix prepended to all log filenames.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Init($sCustomLogDir = "", $sPrefix = "")
    If Not $g_bMCP_LoggingEnabled Then Return True
    
    If $sCustomLogDir <> "" Then
        $g_sMCP_LogDir = $sCustomLogDir
    EndIf

    If Not FileExists($g_sMCP_LogDir) Then
        If Not DirCreate($g_sMCP_LogDir) Then Return SetError(1, 0, False)
    EndIf

    Local $sDate = @YEAR & @MON & @MDAY
    $g_sMCP_Log_Stdin    = $g_sMCP_LogDir & "\" & $sPrefix & "stdin_" & $sDate & ".log"
    $g_sMCP_Log_Stdout   = $g_sMCP_LogDir & "\" & $sPrefix & "stdout_" & $sDate & ".log"
    $g_sMCP_Log_Stderr   = $g_sMCP_LogDir & "\" & $sPrefix & "stderr_" & $sDate & ".log"
    $g_sMCP_Log_Runtime  = $g_sMCP_LogDir & "\" & $sPrefix & "runtime_status_" & $sDate & ".log"
    $g_sMCP_Log_RawStdin  = $g_sMCP_LogDir & "\" & $sPrefix & "raw_stdin_" & $sDate & ".log"
    $g_sMCP_Log_RawStdout = $g_sMCP_LogDir & "\" & $sPrefix & "raw_stdout_" & $sDate & ".log"
    $g_sMCP_Log_Access   = $g_sMCP_LogDir & "\" & $sPrefix & "access.log"

    _MCP_Log_WriteFile($g_sMCP_Log_Stdin, "=== LOG START ===")
    _MCP_Log_WriteFile($g_sMCP_Log_Stdout, "=== LOG START ===")
    _MCP_Log_WriteFile($g_sMCP_Log_Stderr, "=== LOG START ===")
    _MCP_Log_WriteFile($g_sMCP_Log_Runtime, "=== LOG START ===")
    _MCP_Log_WriteFile($g_sMCP_Log_RawStdin, "=== LOG START ===")
    _MCP_Log_WriteFile($g_sMCP_Log_RawStdout, "=== LOG START ===")
    
    If Not FileExists($g_sMCP_Log_Access) Then
        Local $hFile = FileOpen($g_sMCP_Log_Access, 2 + 256) ; Write, UTF-8
        If $hFile <> -1 Then
            FileWriteLine($hFile, "# Version: 1.0")
            FileWriteLine($hFile, "# Fields: date time c-ip cs-username s-computername s-ip s-port cs-method cs-uri-query sc-status sc-bytes cs-version cs(User-Agent) cs(Referer)")
            FileClose($hFile)
        EndIf
    EndIf
    
    _MCP_Log_Cleanup_Old_Files(7)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_SetClientName
; Description ...: Sets the client name associated with the current session and renames the log files to match.
; Syntax.........: _MCP_Log_SetClientName($sClientName)
; Parameters ....: $sClientName - The name of the client to identify the logs.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_SetClientName($sClientName)
    $g_sMCP_ClientName = $sClientName
    If Not $g_bMCP_LoggingEnabled Then Return
    If $sClientName == "" Then Return

    ; Sanitize name
    Local $sSanitizedName = StringRegExpReplace($sClientName, "[^a-zA-Z0-9_\-\.]", "_")
    
    Local $sOldStdin = $g_sMCP_Log_Stdin
    Local $sOldStdout = $g_sMCP_Log_Stdout
    Local $sOldStderr = $g_sMCP_Log_Stderr
    Local $sOldRuntime = $g_sMCP_Log_Runtime
    Local $sOldRawStdin = $g_sMCP_Log_RawStdin
    Local $sOldRawStdout = $g_sMCP_Log_RawStdout

    ; Prepend client name to the filename (after the last backslash)
    $g_sMCP_Log_Stdin    = StringRegExpReplace($sOldStdin, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")
    $g_sMCP_Log_Stdout   = StringRegExpReplace($sOldStdout, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")
    $g_sMCP_Log_Stderr   = StringRegExpReplace($sOldStderr, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")
    $g_sMCP_Log_Runtime  = StringRegExpReplace($sOldRuntime, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")
    $g_sMCP_Log_RawStdin  = StringRegExpReplace($sOldRawStdin, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")
    $g_sMCP_Log_RawStdout = StringRegExpReplace($sOldRawStdout, "(.*\\)(.*)", "$1" & $sSanitizedName & "_$2")

    __MCP_Log_SafeMergeMove($sOldStdin, $g_sMCP_Log_Stdin)
    __MCP_Log_SafeMergeMove($sOldStdout, $g_sMCP_Log_Stdout)
    __MCP_Log_SafeMergeMove($sOldStderr, $g_sMCP_Log_Stderr)
    __MCP_Log_SafeMergeMove($sOldRuntime, $g_sMCP_Log_Runtime)
    __MCP_Log_SafeMergeMove($sOldRawStdin, $g_sMCP_Log_RawStdin)
    __MCP_Log_SafeMergeMove($sOldRawStdout, $g_sMCP_Log_RawStdout)

    _MCP_Log_Runtime(">>> CLIENT IDENTIFIED: " & $sClientName & " <<<")
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_WriteFile
; Description ...: Appends a raw message to a specific file, performing rotation if size exceeds 5MB.
; Syntax.........: _MCP_Log_WriteFile($sLogPath, $sMessage)
; Parameters ....: $sLogPath - Absolute path of the target log file.
;                  $sMessage - Raw message string to write.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_WriteFile($sLogPath, $sMessage)
    If Not $g_bMCP_LoggingEnabled Then Return
    If $sLogPath == "" Then Return

    ; Perform log rotation check
    If FileExists($sLogPath) And FileGetSize($sLogPath) > 5242880 Then ; 5 MB
        _MCP_Log_Rotate($sLogPath)
    EndIf

    ; Redact secrets in the logged message centrally
    Local $sRedactedMessage = _MCP_RedactSecrets($sMessage)

    Local $hFile = FileOpen($sLogPath, 1 + 256) ; Append, UTF-8
    If $hFile <> -1 Then
        FileWriteLine($hFile, $sRedactedMessage)
        FileClose($hFile)
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_RedactSecrets
; Description ...: Central helper to mask sensitive tokens, passwords, and authorization headers in a string.
; Syntax.........: _MCP_RedactSecrets($sText)
; Parameters ....: $sText - Raw text to sanitize.
; Return values .: Sanitized string with sensitive patterns masked with [REDACTED].
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_RedactSecrets($sText)
    Local $sRedacted = $sText
    
    ; 1. Redact HTTP Authorization: Bearer <value> (case-insensitive)
    $sRedacted = StringRegExpReplace($sRedacted, "(?i)(Authorization:\s*Bearer\s+)[a-zA-Z0-9\._\-~+/=]+", "$1[REDACTED]")
    
    ; 2. Redact JSON key-value pairs (e.g., "access_token":"value", "token":"value")
    $sRedacted = StringRegExpReplace($sRedacted, '(?i)"(access_token|refresh_token|id_token|client_secret|api_key|password|token)"\s*:\s*"[^"]*"', '"$1":"[REDACTED]"')
    
    ; 3. Redact query parameters or command line arguments (e.g., token=value, api_key=value)
    $sRedacted = StringRegExpReplace($sRedacted, '(?i)\b(access_token|refresh_token|id_token|client_secret|api_key|password|token)=[a-zA-Z0-9\._\-~+/=]+', '$1=[REDACTED]')

    Return $sRedacted
EndFunc


; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Write
; Description ...: Writes a formatted entry to the runtime status log.
; Syntax.........: _MCP_Log_Write($sModule, $sLevel, $sMessage)
; Parameters ....: $sModule  - The module or component issuing the log.
;                  $sLevel   - Log level string (e.g. $MCP_LOG_INFO).
;                  $sMessage - Message description.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Write($sModule, $sLevel, $sMessage)
    If Not $g_bMCP_LoggingEnabled Then Return
    Local $sFormatted = "[" & _MCP_Log_Timestamp() & "] | [" & $sModule & "] | [" & $sLevel & "] | " & $sMessage
    _MCP_Log_WriteFile($g_sMCP_Log_Runtime, $sFormatted)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Stdin
; Description ...: Logs raw data read from Stdin.
; Syntax.........: _MCP_Log_Stdin($sData)
; Parameters ....: $sData - Stdin string content.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Stdin($sData)
    If Not $g_bMCP_LoggingEnabled Or $sData == "" Then Return
    _MCP_Log_WriteFile($g_sMCP_Log_Stdin, $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Stdout
; Description ...: Logs raw data written to Stdout, triggering notification callbacks if set.
; Syntax.........: _MCP_Log_Stdout($sData)
; Parameters ....: $sData - Stdout string content.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Stdout($sData)
    If Not $g_bMCP_LoggingEnabled Or $sData == "" Then Return
    _MCP_Log_WriteFile($g_sMCP_Log_Stdout, $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Stderr
; Description ...: Logs raw data written to Stderr.
; Syntax.........: _MCP_Log_Stderr($sData)
; Parameters ....: $sData - Stderr string content.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Stderr($sData)
    If Not $g_bMCP_LoggingEnabled Or $sData == "" Then Return
    _MCP_Log_WriteFile($g_sMCP_Log_Stderr, $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_RawStdin
; Description ...: Writes a timestamped entry to the raw Stdin stream log.
; Syntax.........: _MCP_Log_RawStdin($sData)
; Parameters ....: $sData - Raw line read.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_RawStdin($sData)
    If Not $g_bMCP_LoggingEnabled Or $sData == "" Then Return
    If $g_bMCP_AuthActive Then Return
    _MCP_Log_WriteFile($g_sMCP_Log_RawStdin, _MCP_Log_Timestamp() & " | " & $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_RawStdout
; Description ...: Writes a timestamped entry to the raw Stdout stream log.
; Syntax.........: _MCP_Log_RawStdout($sData)
; Parameters ....: $sData - Raw line written.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_RawStdout($sData)
    If Not $g_bMCP_LoggingEnabled Or $sData == "" Then Return
    If $g_bMCP_AuthActive Then Return
    _MCP_Log_WriteFile($g_sMCP_Log_RawStdout, _MCP_Log_Timestamp() & " | " & $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Runtime
; Description ...: Logs a runtime status message.
; Syntax.........: _MCP_Log_Runtime($sData)
; Parameters ....: $sData - Status description string.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Runtime($sData)
    _MCP_Log_Write("Runtime", $MCP_LOG_INFO, $sData)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Access
; Description ...: Writes a Common Log Format (CLF) entry to access.log.
; Syntax.........: _MCP_Log_Access($sMethod, $sReqId, $iStatus, $iBytes)
; Parameters ....: $sMethod - JSON-RPC method name.
;                  $sReqId  - JSON-RPC message ID.
;                  $iStatus - Status code (0 for success, non-zero error code).
;                  $iBytes  - Length of the response in bytes.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Access($sMethod, $sReqId, $iStatus, $iBytes)
    If Not $g_bMCP_LoggingEnabled Then Return
    
    Local $sEntry = StringFormat("127.0.0.1 - %s [%s] ""CALL %s (%s)"" %d %d", _
        $g_sMCP_ClientName, _
        _MCP_Log_GetTimestampCLF(), _
        $sMethod, _
        $sReqId, _
        $iStatus, _
        $iBytes)
    
    _MCP_Log_WriteFile($g_sMCP_Log_Access, $sEntry)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Rotate
; Description ...: Shifts existing log archives (file_1.log to file_5.log) and rotates the active log.
; Syntax.........: _MCP_Log_Rotate($sLogPath)
; Parameters ....: $sLogPath - Active log file path to rotate.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Rotate($sLogPath)
    Local $sBase = StringTrimRight($sLogPath, 4)
    Local $sExt = ".log"

    If FileExists($sBase & "_5" & $sExt) Then FileDelete($sBase & "_5" & $sExt)

    For $i = 4 To 1 Step -1
        If FileExists($sBase & "_" & $i & $sExt) Then
            FileMove($sBase & "_" & $i & $sExt, $sBase & "_" & ($i + 1) & $sExt, $FC_OVERWRITE)
        EndIf
    Next
    FileMove($sLogPath, $sBase & "_1" & $sExt, $FC_OVERWRITE)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Timestamp
; Description ...: Generates a high-precision timestamp string.
; Syntax.........: _MCP_Log_Timestamp()
; Return values .: Timestamp string in format YYYY-MM-DD HH:MM:SS.mmm.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Timestamp()
    Return StringFormat("%04d-%02d-%02d %02d:%02d:%02d.%03d", @YEAR, @MON, @MDAY, @HOUR, @MIN, @SEC, @MSEC)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_GetTimestampCLF
; Description ...: Generates a timestamp compatible with Common Log Format (CLF).
; Syntax.........: _MCP_Log_GetTimestampCLF()
; Return values .: CLF timestamp string in format DD/Mon/YYYY:HH:MM:SS +0100.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_GetTimestampCLF()
    Local $aMonths = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    Local $sMon = $aMonths[Number(@MON)]
    Return StringFormat("%02d/%s/%04d:%02d:%02d:%02d +0100", @MDAY, $sMon, @YEAR, @HOUR, @MIN, @SEC)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_Cleanup_Old_Files
; Description ...: Deletes log files in the logging directory older than a specified threshold of days.
; Syntax.........: _MCP_Log_Cleanup_Old_Files([$iAgeDays = 7])
; Parameters ....: $iAgeDays - Threshold in days. Default is 7.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_Cleanup_Old_Files($iLogAgeDays = 7, $iZipAgeDays = 30)
    Local $sFile = ""
    Local $sFullPath = ""
    Local $sFileTime = ""
    Local $sFormattedFileTime = ""
    Local $iDays = 0
    Local $sZipPath = ""
    
    ; 1. Process .log files -> Zip and delete if older than $iLogAgeDays
    Local $hSearch = FileFindFirstFile($g_sMCP_LogDir & "\*.log")
    If $hSearch <> -1 Then
        While 1
            $sFile = FileFindNextFile($hSearch)
            If @error Then ExitLoop
            $sFullPath = $g_sMCP_LogDir & "\" & $sFile
            
            $sFileTime = FileGetTime($sFullPath, 0, 1) ; YYYYMMDDHHMMSS
            If StringLen($sFileTime) >= 8 Then
                $sFormattedFileTime = StringMid($sFileTime, 1, 4) & "/" & StringMid($sFileTime, 5, 2) & "/" & StringMid($sFileTime, 7, 2) & " 00:00:00"
                $iDays = _DateDiff('d', $sFormattedFileTime, _NowCalc())
                If $iDays >= $iLogAgeDays Then
                    $sZipPath = StringTrimRight($sFullPath, 4) & ".zip"
                    If _MCP_Log_ZipFile($sZipPath, $sFullPath) Then
                        FileDelete($sFullPath)
                    EndIf
                EndIf
            EndIf
        WEnd
        FileClose($hSearch)
    EndIf

    ; 2. Process .zip files -> Delete if older than $iZipAgeDays
    Local $hZipSearch = FileFindFirstFile($g_sMCP_LogDir & "\*.zip")
    If $hZipSearch <> -1 Then
        While 1
            $sFile = FileFindNextFile($hZipSearch)
            If @error Then ExitLoop
            $sFullPath = $g_sMCP_LogDir & "\" & $sFile
            
            $sFileTime = FileGetTime($sFullPath, 0, 1)
            If StringLen($sFileTime) >= 8 Then
                $sFormattedFileTime = StringMid($sFileTime, 1, 4) & "/" & StringMid($sFileTime, 5, 2) & "/" & StringMid($sFileTime, 7, 2) & " 00:00:00"
                $iDays = _DateDiff('d', $sFormattedFileTime, _NowCalc())
                If $iDays >= $iZipAgeDays Then
                    FileDelete($sFullPath)
                EndIf
            EndIf
        WEnd
        FileClose($hZipSearch)
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Log_ZipFile
; Description ...: Compresses a file into a standard ZIP archive using Windows Shell COM interface.
; Syntax.........: _MCP_Log_ZipFile($sZipFile, $sFileToZip)
; Parameters ....: $sZipFile   - Output ZIP file path.
;                  $sFileToZip - Input log file path to compress.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Log_ZipFile($sZipFile, $sFileToZip)
    If FileExists($sZipFile) Then FileDelete($sZipFile)

    ; Create empty ZIP file with valid header (22 bytes)
    Local $hFile = FileOpen($sZipFile, 2 + 8 + 16)
    If $hFile = -1 Then Return False
    Local $dHeader = Binary("0x504B0506000000000000000000000000000000000000")
    FileWrite($hFile, $dHeader)
    FileClose($hFile)

    Local $oShell = ObjCreate("Shell.Application")
    If Not IsObj($oShell) Then Return False

    Local $oZip = $oShell.NameSpace($sZipFile)
    If Not IsObj($oZip) Then Return False

    $oZip.CopyHere($sFileToZip)

    ; Wait up to 5 seconds for async copy to complete
    Local $iTimeout = 0
    While $oZip.Items().Count = 0 And $iTimeout < 50
        Sleep(100)
        $iTimeout += 1
    WEnd

    Sleep(200) ; Brief cooldown to release locks
    Return ($oZip.Items().Count > 0)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Log_SafeMergeMove
; Description ...: Moves a log file by appending contents if target daily log already exists, avoiding overwrites.
; Syntax.........: __MCP_Log_SafeMergeMove($sSrcPath, $sDstPath)
; Parameters ....: $sSrcPath - Source log file.
;                  $sDstPath - Target daily log file.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Log_SafeMergeMove($sSrcPath, $sDstPath)
    If Not FileExists($sSrcPath) Then Return
    If $sSrcPath == $sDstPath Then Return

    If Not FileExists($sDstPath) Then
        FileMove($sSrcPath, $sDstPath, $FC_OVERWRITE)
    Else
        Local $sContent = FileRead($sSrcPath)
        Local $hDst = FileOpen($sDstPath, 1 + 256)
        If $hDst <> -1 Then
            FileWrite($hDst, $sContent)
            FileClose($hDst)
        EndIf
        FileDelete($sSrcPath)
    EndIf
EndFunc
