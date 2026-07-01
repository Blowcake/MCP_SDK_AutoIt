#include-once

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-LLM-Bridge
; Description ...: Schema translation adapter converting MCP tool schemas to LLM compatible function call definitions (e.g. OpenAI).
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_LLM_TranslateToolToOpenAI
; Description ...: Translates a single MCP tool definition to OpenAI function call schema format.
; Syntax.........: _MCP_LLM_TranslateToolToOpenAI($mTool)
; Parameters ....: $mTool - The MCP tool definition Map or Object.
; Return values .: Map containing the OpenAI tool structure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_LLM_TranslateToolToOpenAI($mTool)
    Local $sToolName = ""
    Local $sToolDesc = ""
    Local $vInputSchema = 0
    Local $bHasSchema = False

    ; Extract from Map or Object
    If IsMap($mTool) Then
        If MapExists($mTool, "name") Then $sToolName = $mTool["name"]
        If MapExists($mTool, "description") Then $sToolDesc = $mTool["description"]
        If MapExists($mTool, "inputSchema") Then
            $vInputSchema = $mTool["inputSchema"]
            $bHasSchema = True
        EndIf
    ElseIf IsObj($mTool) Then
        If $mTool.Exists("name") Then $sToolName = $mTool.Item("name")
        If $mTool.Exists("description") Then $sToolDesc = $mTool.Item("description")
        If $mTool.Exists("inputSchema") Then
            $vInputSchema = $mTool.Item("inputSchema")
            $bHasSchema = True
        EndIf
    EndIf

    ; Build OpenAI Function Schema
    Local $mFunc[]
    $mFunc["name"] = $sToolName
    $mFunc["description"] = $sToolDesc

    If $bHasSchema And (IsMap($vInputSchema) Or IsObj($vInputSchema)) Then
        $mFunc["parameters"] = $vInputSchema
    Else
        ; Empty parameters schema if none provided
        Local $mEmptySchema[]
        $mEmptySchema["type"] = "object"
        
        Local $oEmptyProps = ObjCreate("Scripting.Dictionary")
        $mEmptySchema["properties"] = $oEmptyProps
        
        Local $aRequired[0]
        $mEmptySchema["required"] = $aRequired
        
        $mFunc["parameters"] = $mEmptySchema
    EndIf

    Local $mOpenAITool[]
    $mOpenAITool["type"] = "function"
    $mOpenAITool["function"] = $mFunc

    Return $mOpenAITool
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_LLM_TranslateListToOpenAI
; Description ...: Translates an array of MCP tool definitions to an array of OpenAI function schemas.
; Syntax.........: _MCP_LLM_TranslateListToOpenAI($aTools)
; Parameters ....: $aTools - Native array containing MCP tool definitions.
; Return values .: Native array containing OpenAI tool definition Maps.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_LLM_TranslateListToOpenAI($aTools)
    If Not IsArray($aTools) Then
        Local $aEmpty[0]
        Return $aEmpty
    EndIf

    Local $iCount = UBound($aTools)
    Local $aOpenAITools[$iCount]

    For $i = 0 To $iCount - 1
        $aOpenAITools[$i] = _MCP_LLM_TranslateToolToOpenAI($aTools[$i])
    Next

    Return $aOpenAITools
EndFunc
