Opt("MustDeclareVars", 1)
#include <File.au3>
#include "..\..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: filesystem_server
; Description ...: Reference Filesystem MCP Server implementation using the AutoIt MCP SDK.
; Author ........: Harald Frank
; ===============================================================================================================================

; Parse Command Line Parameters
Global $g_sRootPath = @ScriptDir ; Default root
Global $g_bReadOnly = False

Global $iCmdCount = $CmdLine[0]
Global $sArg = ""
For $i = 1 To $iCmdCount
    $sArg = $CmdLine[$i]
    If $sArg == "--readonly" Then
        $g_bReadOnly = True
    ElseIf $sArg == "--root" And $i < $iCmdCount Then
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
_MCP_Server_Init($g_mMCPServer_DefaultContext, "filesystem-server", "1.0.0")
_MCP_Log_Init("", "FSServer_")
_MCP_Log_Runtime("Filesystem Server initialized.")
_MCP_Log_Runtime("Allowed Root Path: " & $g_sRootPath)
_MCP_Log_Runtime("Read-Only Mode: " & ($g_bReadOnly ? "Enabled" : "Disabled"))

; 2. Define Schema templates
Global $mPathProperty[]
$mPathProperty["type"] = "string"
$mPathProperty["description"] = "Absolute path to the file or directory"

Global $mContentProperty[]
$mContentProperty["type"] = "string"
$mContentProperty["description"] = "Text content to write to the file"

; --- read_file Tool Registration ---
Global $mReadSchema[]
$mReadSchema["type"] = "object"
Global $aReadReq[1] = ["path"]
$mReadSchema["required"] = $aReadReq
Global $mReadProps[]
Global $mProps_read = $mReadProps ; avoid warnings
Global $mReadPropsMap[]
$mReadPropsMap["path"] = $mPathProperty
$mReadSchema["properties"] = $mReadPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "read_file", "Reads the entire content of a text file", $mReadSchema, "ReadFileCallback")

; --- write_file Tool Registration ---
Global $mWriteSchema[]
$mWriteSchema["type"] = "object"
Global $aWriteReq[2] = ["path", "content"]
$mWriteSchema["required"] = $aWriteReq
Global $mWritePropsMap[]
$mWritePropsMap["path"] = $mPathProperty
$mWritePropsMap["content"] = $mContentProperty
$mWriteSchema["properties"] = $mWritePropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "write_file", "Creates or overwrites a file with content", $mWriteSchema, "WriteFileCallback")

; --- list_directory Tool Registration ---
Global $mListSchema[]
$mListSchema["type"] = "object"
Global $aListReq[1] = ["path"]
$mListSchema["required"] = $aListReq
Global $mListPropsMap[]
$mListPropsMap["path"] = $mPathProperty
$mListSchema["properties"] = $mListPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "list_directory", "Lists the files and directories inside a folder", $mListSchema, "ListDirectoryCallback")

; --- get_file_info Tool Registration ---
Global $mInfoSchema[]
$mInfoSchema["type"] = "object"
Global $aInfoReq[1] = ["path"]
$mInfoSchema["required"] = $aInfoReq
Global $mInfoPropsMap[]
$mInfoPropsMap["path"] = $mPathProperty
$mInfoSchema["properties"] = $mInfoPropsMap

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "get_file_info", "Retrieves size and timestamp details of a file or directory", $mInfoSchema, "GetFileInfoCallback")

; 3. Start the Server (Console Stdio Read Loop)
_MCP_Server_Start($g_mMCPServer_DefaultContext)

; ===============================================================================================================================
; Callback Functions
; ===============================================================================================================================

Func ReadFileCallback($mArgs)
    Local $sPath = $mArgs["path"]
    _MCP_Log_Runtime("Executing read_file for: " & $sPath)

    If Not _IsPathAllowed($sPath) Then
        Return SetError(3, 0, "Error: Access denied. Path is outside allowed root directory: " & $sPath)
    EndIf

    If Not FileExists($sPath) Then
        Return SetError(1, 0, "Error: File does not exist at path: " & $sPath)
    EndIf

    Local $hFile = FileOpen($sPath, 0 + 256) ; Read UTF-8
    If $hFile = -1 Then
        Return SetError(2, 0, "Error: Failed to open file for reading: " & $sPath)
    EndIf

    Local $sContent = FileRead($hFile)
    FileClose($hFile)
    Return $sContent
EndFunc

Func WriteFileCallback($mArgs)
    Local $sPath = $mArgs["path"]
    Local $sContent = $mArgs["content"]
    _MCP_Log_Runtime("Executing write_file for: " & $sPath)

    If $g_bReadOnly Then
        Return SetError(3, 0, "Error: Server is in Read-Only mode. Write operations are disabled.")
    EndIf

    If Not _IsPathAllowed($sPath) Then
        Return SetError(4, 0, "Error: Access denied. Path is outside allowed root directory: " & $sPath)
    EndIf

    Local $hFile = FileOpen($sPath, 2 + 8 + 256) ; Write + Create directory path + UTF-8
    If $hFile = -1 Then
        Return SetError(1, 0, "Error: Failed to open file for writing: " & $sPath)
    EndIf

    FileWrite($hFile, $sContent)
    FileClose($hFile)
    Return "Successfully written file: " & $sPath
EndFunc

Func ListDirectoryCallback($mArgs)
    Local $sPath = $mArgs["path"]
    _MCP_Log_Runtime("Executing list_directory for: " & $sPath)

    If Not _IsPathAllowed($sPath) Then
        Return SetError(3, 0, "Error: Access denied. Path is outside allowed root directory: " & $sPath)
    EndIf

    If Not FileExists($sPath) Then
        Return SetError(1, 0, "Error: Directory does not exist at path: " & $sPath)
    EndIf

    Local $hSearch = FileFindFirstFile($sPath & "\*")
    If $hSearch = -1 Then
        Local $aEmpty[0]
        Return _MCP_Server_StructuredResult($aEmpty, "Directory listing for: " & $sPath & " (empty)")
    EndIf

    Local $aFiles[100]
    Local $iCount = 0
    Local $sFile = ""

    While 1
        $sFile = FileFindNextFile($hSearch)
        If @error Then ExitLoop

        Local $mItem[]
        $mItem["name"] = $sFile
        $mItem["is_directory"] = StringInStr(FileGetAttrib($sPath & "\" & $sFile), "D") ? True : False
        $mItem["size"] = FileGetSize($sPath & "\" & $sFile)

        If $iCount >= UBound($aFiles) Then
            ReDim $aFiles[$iCount + 50]
        EndIf

        $aFiles[$iCount] = $mItem
        $iCount += 1
    WEnd

    FileClose($hSearch)
    ReDim $aFiles[$iCount]

    Return _MCP_Server_StructuredResult($aFiles, "Directory listing for: " & $sPath)
EndFunc

Func GetFileInfoCallback($mArgs)
    Local $sPath = $mArgs["path"]
    _MCP_Log_Runtime("Executing get_file_info for: " & $sPath)

    If Not _IsPathAllowed($sPath) Then
        Return SetError(3, 0, "Error: Access denied. Path is outside allowed root directory: " & $sPath)
    EndIf

    If Not FileExists($sPath) Then
        Return SetError(1, 0, "Error: Path does not exist: " & $sPath)
    EndIf

    Local $mInfo[]
    $mInfo["path"] = $sPath
    $mInfo["exists"] = True
    $mInfo["is_directory"] = StringInStr(FileGetAttrib($sPath), "D") ? True : False
    $mInfo["size_bytes"] = FileGetSize($sPath)
    $mInfo["modified_time"] = FileGetTime($sPath, 0, 1) ; YYYYMMDDHHMMSS
    $mInfo["created_time"] = FileGetTime($sPath, 1, 1)

    Return _MCP_Server_StructuredResult($mInfo, "File info for: " & $sPath)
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
