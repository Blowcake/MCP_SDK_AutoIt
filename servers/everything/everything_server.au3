Opt("MustDeclareVars", 1)
#include <File.au3>
#include "..\..\src\Include\MCP.au3"

; ===============================================================================================================================
; Title .........: everything_server
; Description ...: A comprehensive MCP Server showcasing all capability areas of the AutoIt MCP SDK:
;                  - Tools (echo, add, progress_demo, log_demo)
;                  - Resources (text, binary/blob base64, templates)
;                  - Prompts (prompt templates, completion/complete)
;                  - Notifications (logging, progress)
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

; Trim leading/trailing quotes from root and canonicalize
$g_sRootPath = StringRegExpReplace($g_sRootPath, '^"|"$', '')
$g_sRootPath = StringUpper(_PathFull($g_sRootPath))
If StringRight($g_sRootPath, 1) <> "\" Then $g_sRootPath &= "\"

; 1. Initialize Server Context
_MCP_Server_Init($g_mMCPServer_DefaultContext, "everything-server", "1.0.0")
_MCP_Log_Init("", "EverythingServer_")
_MCP_Log_Runtime("Everything Server initialized.")
_MCP_Log_Runtime("Allowed Root Path: " & $g_sRootPath)

; ===============================================================================================================================
; Schema definitions for Tools
; ===============================================================================================================================

; Echo tool schema
Global $mEchoSchema[]
$mEchoSchema["type"] = "object"
Global $aEchoReq[1] = ["message"]
$mEchoSchema["required"] = $aEchoReq
Global $mEchoProps[]
Global $mEchoMessageProp[]
$mEchoMessageProp["type"] = "string"
$mEchoMessageProp["description"] = "The message to echo back"
$mEchoProps["message"] = $mEchoMessageProp
$mEchoSchema["properties"] = $mEchoProps

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "echo", "Echoes back the input message", $mEchoSchema, "ToolEchoCallback")

; Add tool schema
Global $mAddSchema[]
$mAddSchema["type"] = "object"
Global $aAddReq[2] = ["a", "b"]
$mAddSchema["required"] = $aAddReq
Global $mAddProps[]
Global $mAddAProp[]
$mAddAProp["type"] = "number"
$mAddAProp["description"] = "First number"
Global $mAddBProp[]
$mAddBProp["type"] = "number"
$mAddBProp["description"] = "Second number"
$mAddProps["a"] = $mAddAProp
$mAddProps["b"] = $mAddBProp
$mAddSchema["properties"] = $mAddProps

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "add", "Adds two numbers", $mAddSchema, "ToolAddCallback")

; Progress demo tool schema
Global $mProgressSchema[]
$mProgressSchema["type"] = "object"
Global $aProgressReq[1] = ["steps"]
$mProgressSchema["required"] = $aProgressReq
Global $mProgressProps[]
Global $mProgressStepsProp[]
$mProgressStepsProp["type"] = "integer"
$mProgressStepsProp["description"] = "Number of steps to run"
$mProgressProps["steps"] = $mProgressStepsProp
$mProgressSchema["properties"] = $mProgressProps

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "progress_demo", "Demonstrates sending progress notifications to the client", $mProgressSchema, "ToolProgressCallback")

; Log demo tool schema
Global $mLogSchema[]
$mLogSchema["type"] = "object"
Global $aLogReq[2] = ["level", "message"]
$mLogSchema["required"] = $aLogReq
Global $mLogProps[]
Global $mLogLevelProp[]
$mLogLevelProp["type"] = "string"
$mLogLevelProp["description"] = "Log level (debug, info, warning, error)"
Global $mLogMsgProp[]
$mLogMsgProp["type"] = "string"
$mLogMsgProp["description"] = "The log message text"
$mLogProps["level"] = $mLogLevelProp
$mLogProps["message"] = $mLogMsgProp
$mLogSchema["properties"] = $mLogProps

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "log_demo", "Demonstrates sending server-initiated log messages to the client", $mLogSchema, "ToolLogCallback")

; ===============================================================================================================================
; Static Resource Registrations
; ===============================================================================================================================

_MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "file:///demo.txt", "demo.txt", "Text Demo Resource", "A static text resource example", "text/plain", "ResourceDemoTextCallback")
_MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "file:///demo.bin", "demo.bin", "Binary Demo Resource", "A static binary resource example (base64 encoded)", "application/octet-stream", "ResourceDemoBinCallback")

; ===============================================================================================================================
; Resource Template Registrations
; ===============================================================================================================================

_MCP_Server_RegisterResourceTemplate($g_mMCPServer_DefaultContext, "file:///logs/{id}", "logs_template", "Logs Template", "Accesses logs by dynamic ID", "text/plain", "ResourceLogsTemplateCallback", "ResourceLogsTemplateCompleteCallback")

; ===============================================================================================================================
; Prompt Registrations
; ===============================================================================================================================

Global $aPromptArgs[1]
Global $mStyleArg[]
$mStyleArg["name"] = "style"
$mStyleArg["description"] = "Style of the response (poetic, concise, academic)"
$mStyleArg["required"] = True
$mStyleArg["complete_callback"] = "PromptStyleCompleteCallback"
$aPromptArgs[0] = $mStyleArg

_MCP_Server_RegisterPrompt($g_mMCPServer_DefaultContext, "style_prompt", "Styled Prompt", "Generates a prompt with autocompleted style argument", $aPromptArgs, "PromptStyleCallback")

; ===============================================================================================================================
; Conformance Test Assets Registrations
; ===============================================================================================================================

; 1. Tools
Global $mNullSchema = _JSON_Parse('{"type":"object"}')

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_simple_text", "Tool returning simple text content", $mNullSchema, "ToolTestSimpleTextCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_image_content", "Tool returning image content", $mNullSchema, "ToolTestImageContentCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_audio_content", "Tool returning audio content", $mNullSchema, "ToolTestAudioContentCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_embedded_resource", "Tool returning embedded resource content", $mNullSchema, "ToolTestEmbeddedResourceCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_multiple_content_types", "Tool returning multiple content types", $mNullSchema, "ToolTestMultipleContentTypesCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_tool_with_logging", "Tool sending log notifications", $mNullSchema, "ToolTestToolWithLoggingCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_error_handling", "Tool that always returns error", $mNullSchema, "ToolTestErrorHandlingCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_tool_with_progress", "Tool sending progress notifications", $mNullSchema, "ToolTestToolWithProgressCallback")

Global $mSamplingSchema = _JSON_Parse('{"type":"object","properties":{"prompt":{"type":"string"}},"required":["prompt"]}')
_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_sampling", "Tool requesting LLM sampling from client", $mSamplingSchema, "ToolTestSamplingCallback")

Global $mElicitationSchema = _JSON_Parse('{"type":"object","properties":{"message":{"type":"string"}},"required":["message"]}')
_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_elicitation", "Tool requesting user elicitation input", $mElicitationSchema, "ToolTestElicitationCallback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_elicitation_sep1034_defaults", "Tool requesting elicitation with default values", $mNullSchema, "ToolTestElicitationSEP1034Callback")

_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "test_elicitation_sep1330_enums", "Tool requesting elicitation with complex enum schemas", $mNullSchema, "ToolTestElicitationSEP1330Callback")

Global $mSchemaPreserve = _JSON_Parse('{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","$defs":{"address":{"type":"object","properties":{"street":{"type":"string"},"city":{"type":"string"}}}},"properties":{"name":{"type":"string"},"address":{"$ref":"#/$defs/address"}},"additionalProperties":false}')
_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "json_schema_2020_12_tool", "Tool with JSON Schema 2020-12 features", $mSchemaPreserve, "ToolJsonSchema202012Callback")

; 2. Resources
_MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "test://static-text", "static-text", "Static Text Resource", "A static text resource for testing", "text/plain", "ResourceTestStaticTextCallback")

_MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "test://static-binary", "static-binary", "Static Binary Resource", "A static binary resource for testing", "image/png", "ResourceTestStaticBinaryCallback")

_MCP_Server_RegisterResource($g_mMCPServer_DefaultContext, "test://watched-resource", "watched-resource", "Watched Resource", "A subscribable watched resource for testing", "text/plain", "ResourceTestWatchedCallback")

; 3. Resource Templates
_MCP_Server_RegisterResourceTemplate($g_mMCPServer_DefaultContext, "test://template/{id}/data", "template_resource", "Template Resource", "Access data by ID", "application/json", "ResourceTemplateDataCallback")

; 4. Prompts
Global $aEmptyArgs[0]
_MCP_Server_RegisterPrompt($g_mMCPServer_DefaultContext, "test_simple_prompt", "Simple Prompt", "A simple prompt with no arguments", $aEmptyArgs, "PromptTestSimplePromptCallback")

Global $aArgProps[2]
Global $mArg1[]
$mArg1["name"] = "arg1"
$mArg1["description"] = "First test argument"
$mArg1["required"] = True
Global $mArg2[]
$mArg2["name"] = "arg2"
$mArg2["description"] = "Second test argument"
$mArg2["required"] = True
$aArgProps[0] = $mArg1
$aArgProps[1] = $mArg2
_MCP_Server_RegisterPrompt($g_mMCPServer_DefaultContext, "test_prompt_with_arguments", "Prompt with Arguments", "A prompt taking arguments", $aArgProps, "PromptTestWithArgumentsCallback")

Global $aEmbedArgs[1]
Global $mEmbedArg[]
$mEmbedArg["name"] = "resourceUri"
$mEmbedArg["description"] = "URI of the resource to embed"
$mEmbedArg["required"] = True
$aEmbedArgs[0] = $mEmbedArg
_MCP_Server_RegisterPrompt($g_mMCPServer_DefaultContext, "test_prompt_with_embedded_resource", "Prompt with Embedded Resource", "A prompt embedding a resource", $aEmbedArgs, "PromptTestWithEmbeddedResourceCallback")

_MCP_Server_RegisterPrompt($g_mMCPServer_DefaultContext, "test_prompt_with_image", "Prompt with Image", "A prompt containing an image", $aEmptyArgs, "PromptTestWithImageCallback")

; ===============================================================================================================================
; Start Server
; ===============================================================================================================================
_MCP_Server_Start($g_mMCPServer_DefaultContext)

; ===============================================================================================================================
; Callback Implementations
; ===============================================================================================================================

; --- Tool Callback: echo ---
Func ToolEchoCallback($mArgs)
    Local $sMsg = $mArgs["message"]
    Return _MCP_Server_TextResult($sMsg)
EndFunc

; --- Tool Callback: add ---
Func ToolAddCallback($mArgs)
    Local $nValA = Number($mArgs["a"])
    Local $nValB = Number($mArgs["b"])
    Local $nSum = $nValA + $nValB
    Return _MCP_Server_TextResult(String($nSum))
EndFunc

; --- Tool Callback: progress_demo ---
Func ToolProgressCallback($mArgs)
    Local $iSteps = Int($mArgs["steps"])
    If $iSteps <= 0 Then $iSteps = 5
    
    ; Extract standard progress token if provided in current context/params
    Local $sProgressToken = "everything-progress-token"
    
    For $i = 1 To $iSteps
        _MCP_Server_SendProgress($g_mMCPServer_DefaultContext, $sProgressToken, $i, $iSteps, "Running step " & $i & " of " & $iSteps)
        Sleep(100)
    Next
    
    Return _MCP_Server_TextResult("Successfully completed " & $iSteps & " steps with progress notifications.")
EndFunc

; --- Tool Callback: log_demo ---
Func ToolLogCallback($mArgs)
    Local $sLevel = $mArgs["level"]
    Local $sMessage = $mArgs["message"]
    
    _MCP_Server_SendLogMessage($g_mMCPServer_DefaultContext, $sLevel, $sMessage, "EverythingServerLogger")
    
    Return _MCP_Server_TextResult("Log message sent to client. Level: " & $sLevel)
EndFunc

; --- Resource Callback: demo.txt ---
Func ResourceDemoTextCallback($sUri)
    #forceref $sUri
    Return "This is static text resource content from the Everything Server."
EndFunc

; --- Resource Callback: demo.bin ---
Func ResourceDemoBinCallback($sUri)
    #forceref $sUri
    ; Return raw binary bytes. The SDK will automatically convert it using _MCP_Base64Encode.
    Return Binary("0xDEADBEEFC0DE")
EndFunc

; --- Resource Template Callback: logs/{id} ---
Func ResourceLogsTemplateCallback($sUri, $mArgs)
    #forceref $sUri
    Local $sId = $mArgs["id"]
    Return "Log entry details for ID [" & $sId & "]: System execution completed successfully."
EndFunc

; --- Resource Template Complete Callback: logs/{id} ---
Func ResourceLogsTemplateCompleteCallback($sArgName, $sArgValue)
    #forceref $sArgName
    Local $aSuggestions[3]
    $aSuggestions[0] = "log-2026-06-23"
    $aSuggestions[1] = "log-2026-06-24"
    $aSuggestions[2] = "log-critical"
    
    Local $aFiltered[0]
    For $i = 0 To UBound($aSuggestions) - 1
        If $sArgValue == "" Or StringInStr($aSuggestions[$i], $sArgValue) > 0 Then
            _ArrayAdd($aFiltered, $aSuggestions[$i])
        EndIf
    Next
    Return $aFiltered
EndFunc

; --- Prompt Callback: style_prompt ---
Func PromptStyleCallback($sPromptName, $mPassedArgs)
    #forceref $sPromptName
    Local $sStyle = $mPassedArgs["style"]
    
    Local $mWrap[]
    Local $aMessages[1]
    Local $mMsg[]
    $mMsg["role"] = "user"
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = "Explain the Model Context Protocol in a " & $sStyle & " style."
    $mMsg["content"] = $mContent
    $aMessages[0] = $mMsg
    $mWrap["messages"] = $aMessages
    
    Return $mWrap
EndFunc

; --- Prompt Argument Complete Callback: style ---
Func PromptStyleCompleteCallback($sArgName, $sArgValue)
    #forceref $sArgName
    Local $aSuggestions[4]
    $aSuggestions[0] = "poetic"
    $aSuggestions[1] = "concise"
    $aSuggestions[2] = "academic"
    $aSuggestions[3] = "humorous"
    
    Local $aFiltered[0]
    For $i = 0 To UBound($aSuggestions) - 1
        If $sArgValue == "" Or StringInStr($aSuggestions[$i], $sArgValue) > 0 Then
            _ArrayAdd($aFiltered, $aSuggestions[$i])
        EndIf
    Next
    Return $aFiltered
EndFunc

Func ToolTestSimpleTextCallback($mArgs)
    #forceref $mArgs
    Return _MCP_Server_TextResult("This is a simple text response for testing.")
EndFunc

Func ToolTestImageContentCallback($mArgs)
    #forceref $mArgs
    Local $mResponse[]
    Local $aContent[1]
    Local $mImage[]
    $mImage["type"] = "image"
    $mImage["data"] = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    $mImage["mimeType"] = "image/png"
    $aContent[0] = $mImage
    $mResponse["content"] = $aContent
    $mResponse["isError"] = False
    Return $mResponse
EndFunc

Func ToolTestAudioContentCallback($mArgs)
    #forceref $mArgs
    Local $mResponse[]
    Local $aContent[1]
    Local $mAudio[]
    $mAudio["type"] = "audio"
    $mAudio["data"] = "UklGRigAAABXQVZFZm10IBIAAAABAAEARKwAAIhYAQACABAAAABkYXRhAgAAAAAA"
    $mAudio["mimeType"] = "audio/wav"
    $aContent[0] = $mAudio
    $mResponse["content"] = $aContent
    $mResponse["isError"] = False
    Return $mResponse
EndFunc

Func ToolTestEmbeddedResourceCallback($mArgs)
    #forceref $mArgs
    Local $mResponse[]
    Local $aContent[1]
    Local $mResourceOuter[]
    $mResourceOuter["type"] = "resource"
    Local $mResource[]
    $mResource["uri"] = "test://embedded-resource"
    $mResource["mimeType"] = "text/plain"
    $mResource["text"] = "This is an embedded resource content."
    $mResourceOuter["resource"] = $mResource
    $aContent[0] = $mResourceOuter
    $mResponse["content"] = $aContent
    $mResponse["isError"] = False
    Return $mResponse
EndFunc

Func ToolTestMultipleContentTypesCallback($mArgs)
    #forceref $mArgs
    Local $mResponse[]
    Local $aContent[3]
    
    Local $mItem1[]
    $mItem1["type"] = "text"
    $mItem1["text"] = "Multiple content types test:"
    $aContent[0] = $mItem1
    
    Local $mItem2[]
    $mItem2["type"] = "image"
    $mItem2["data"] = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    $mItem2["mimeType"] = "image/png"
    $aContent[1] = $mItem2
    
    Local $mItem3[]
    $mItem3["type"] = "resource"
    Local $mResource[]
    $mResource["uri"] = "test://mixed-content-resource"
    $mResource["mimeType"] = "application/json"
    $mResource["text"] = '{"test":"data","value":123}'
    $mItem3["resource"] = $mResource
    $aContent[2] = $mItem3
    
    $mResponse["content"] = $aContent
    $mResponse["isError"] = False
    Return $mResponse
EndFunc

Func ToolTestToolWithLoggingCallback($mArgs)
    #forceref $mArgs
    _MCP_Server_SendLogMessage($g_mMCPServer_DefaultContext, "info", "Tool execution started")
    Sleep(50)
    _MCP_Server_SendLogMessage($g_mMCPServer_DefaultContext, "info", "Tool processing data")
    Sleep(50)
    _MCP_Server_SendLogMessage($g_mMCPServer_DefaultContext, "info", "Tool execution completed")
    Return _MCP_Server_TextResult("Logged successfully.")
EndFunc

Func ToolTestErrorHandlingCallback($mArgs)
    #forceref $mArgs
    Return _MCP_Server_ErrorResult("This tool intentionally returns an error for testing")
EndFunc

Func ToolTestToolWithProgressCallback($mArgs)
    #forceref $mArgs
    Local $sProgressToken = $g_mMCPServer_DefaultContext["last_progress_token"]
    If $sProgressToken <> "" Then
        _MCP_Server_SendProgress($g_mMCPServer_DefaultContext, $sProgressToken, 0, 100, "Progress 0%")
        Sleep(50)
        _MCP_Server_SendProgress($g_mMCPServer_DefaultContext, $sProgressToken, 50, 100, "Progress 50%")
        Sleep(50)
        _MCP_Server_SendProgress($g_mMCPServer_DefaultContext, $sProgressToken, 100, 100, "Progress 100%")
    EndIf
    Return _MCP_Server_TextResult("Completed progress demo.")
EndFunc

Func ToolTestSamplingCallback($mArgs)
    Local $sPrompt = $mArgs["prompt"]
    
    ; Build params for sampling/createMessage
    Local $mParams[]
    Local $aMessages[1]
    Local $mMsg[]
    $mMsg["role"] = "user"
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = $sPrompt
    $mMsg["content"] = $mContent
    $aMessages[0] = $mMsg
    $mParams["messages"] = $aMessages
    $mParams["maxTokens"] = 100
    
    Local $sReqId = "server-req-sampling-" & Random(100000, 999999, 1)
    Local $oResp = ServerSendRequestAndWait("sampling/createMessage", $mParams, $sReqId)
    If @error Then
        Return _MCP_Server_ErrorResult("Sampling request timed out or failed")
    EndIf
    
    ; Extract response text
    Local $sText = ""
    If IsMap($oResp) And MapExists($oResp, "result") Then
        Local $mResult = $oResp["result"]
        If IsMap($mResult) And MapExists($mResult, "content") Then
            Local $mContentObj = $mResult["content"]
            If IsMap($mContentObj) And MapExists($mContentObj, "text") Then
                $sText = $mContentObj["text"]
            EndIf
        EndIf
    EndIf
    
    If $sText == "" Then $sText = "No response from client"
    Return _MCP_Server_TextResult("LLM response: " & $sText)
EndFunc

Func ToolTestElicitationCallback($mArgs)
    Local $sMsgText = $mArgs["message"]
    
    Local $mParams[]
    $mParams["message"] = $sMsgText
    
    ; Construct requested schema
    Local $mSchema = _JSON_Parse('{"type":"object","properties":{"username":{"type":"string","description":"User' & "'" & 's response"},"email":{"type":"string","description":"User' & "'" & 's email address"}},"required":["username","email"]}')
    $mParams["requestedSchema"] = $mSchema
    
    Local $sReqId = "server-req-elicitation-" & Random(100000, 999999, 1)
    Local $oResp = ServerSendRequestAndWait("elicitation/create", $mParams, $sReqId)
    If @error Then
        Return _MCP_Server_ErrorResult("Elicitation request timed out or failed")
    EndIf
    
    Local $sAction = ""
    Local $sContentStr = ""
    If IsMap($oResp) And MapExists($oResp, "result") Then
        Local $mResult = $oResp["result"]
        If MapExists($mResult, "action") Then $sAction = $mResult["action"]
        If MapExists($mResult, "content") Then
            $sContentStr = _JSON_GenerateCompact($mResult["content"])
        EndIf
    EndIf
    
    Return _MCP_Server_TextResult("User response: action: " & $sAction & ", content: " & $sContentStr)
EndFunc

Func ToolTestElicitationSEP1034Callback($mArgs)
    #forceref $mArgs
    
    Local $mParams[]
    $mParams["message"] = "Elicitation defaults test"
    
    Local $mSchema = _JSON_Parse('{"type":"object","properties":{"name":{"type":"string","default":"John Doe"},"age":{"type":"integer","default":30},"score":{"type":"number","default":95.5},"status":{"type":"string","enum":["active","inactive","pending"],"default":"active"},"verified":{"type":"boolean","default":true}},"required":["name","age","score","status","verified"]}')
    $mParams["requestedSchema"] = $mSchema
    
    Local $sReqId = "server-req-sep1034-" & Random(100000, 999999, 1)
    Local $oResp = ServerSendRequestAndWait("elicitation/create", $mParams, $sReqId)
    If @error Then
        Return _MCP_Server_ErrorResult("Elicitation defaults timed out or failed")
    EndIf
    
    Local $sAction = ""
    Local $sContentStr = ""
    If IsMap($oResp) And MapExists($oResp, "result") Then
        Local $mResult = $oResp["result"]
        If MapExists($mResult, "action") Then $sAction = $mResult["action"]
        If MapExists($mResult, "content") Then
            $sContentStr = _JSON_GenerateCompact($mResult["content"])
        EndIf
    EndIf
    
    Return _MCP_Server_TextResult("Elicitation completed: action=" & $sAction & ", content=" & $sContentStr)
EndFunc

Func ToolTestElicitationSEP1330Callback($mArgs)
    #forceref $mArgs
    
    Local $mParams[]
    $mParams["message"] = "Elicitation enums test"
    
    Local $mSchema = _JSON_Parse('{"type":"object","properties":{"untitledSingle":{"type":"string","enum":["option1","option2","option3"]},"titledSingle":{"type":"string","oneOf":[{"const":"value1","title":"First Option"},{"const":"value2","title":"Second Option"},{"const":"value3","title":"Third Option"}]},"legacyEnum":{"type":"string","enum":["opt1","opt2","opt3"],"enumNames":["Option One","Option Two","Option Three"]},"untitledMulti":{"type":"array","items":{"type":"string","enum":["option1","option2","option3"]}},"titledMulti":{"type":"array","items":{"anyOf":[{"const":"value1","title":"First Choice"},{"const":"value2","title":"Second Choice"},{"const":"value3","title":"Third Choice"}]}}},"required":["untitledSingle","titledSingle","legacyEnum","untitledMulti","titledMulti"]}')
    $mParams["requestedSchema"] = $mSchema
    
    Local $sReqId = "server-req-sep1330-" & Random(100000, 999999, 1)
    Local $oResp = ServerSendRequestAndWait("elicitation/create", $mParams, $sReqId)
    If @error Then
        Return _MCP_Server_ErrorResult("Elicitation enums timed out or failed")
    EndIf
    
    Local $sAction = ""
    Local $sContentStr = ""
    If IsMap($oResp) And MapExists($oResp, "result") Then
        Local $mResult = $oResp["result"]
        If MapExists($mResult, "action") Then $sAction = $mResult["action"]
        If MapExists($mResult, "content") Then
            $sContentStr = _JSON_GenerateCompact($mResult["content"])
        EndIf
    EndIf
    
    Return _MCP_Server_TextResult("Elicitation completed: action=" & $sAction & ", content=" & $sContentStr)
EndFunc

Func ToolJsonSchema202012Callback($mArgs)
    #forceref $mArgs
    Return _MCP_Server_TextResult("Schema verified")
EndFunc

; Helper function to send server-initiated requests
Func ServerSendRequestAndWait($sMethod, $mParams, $sReqId)
    Local $mRequest[]
    $mRequest["jsonrpc"] = "2.0"
    $mRequest["method"] = $sMethod
    If IsMap($mParams) Or IsArray($mParams) Then
        $mRequest["params"] = $mParams
    EndIf
    $mRequest["id"] = $sReqId
    
    Local $sPayload = _JSON_GenerateCompact($mRequest)
    _MCP_Transport_Stdio_ServerWrite($sPayload, $g_mMCPServer_DefaultContext["mode"])
    
    Local $bLocalBuffer = Binary("")
    Local $hTimeout = TimerInit()
    While TimerDiff($hTimeout) < 15000 ; 15s timeout
        Local $sMsg = _MCP_Transport_Stdio_ServerRead($bLocalBuffer, $g_mMCPServer_DefaultContext["mode"])
        If $sMsg <> "" Then
            Local $oJson = _JSON_Parse($sMsg)
            If IsMap($oJson) Then
                If MapExists($oJson, "id") And String($oJson["id"]) == String($sReqId) Then
                    Return $oJson
                EndIf
            EndIf
        EndIf
        Sleep(20)
    WEnd
    Return SetError(1, 0, 0)
EndFunc

Func ResourceTestStaticTextCallback($sUri)
    #forceref $sUri
    Return "This is the content of the static text resource."
EndFunc

Func ResourceTestStaticBinaryCallback($sUri)
    #forceref $sUri
    ; Return the 1x1 red PNG as binary
    Return Binary("0x89504E470D0A1A0A0000000D4948445200000001000000010802000000907753DE0000000C49444154789C63FCFF3F010485018084A98C210000000049454E44AE426082")
EndFunc

Func ResourceTestWatchedCallback($sUri)
    #forceref $sUri
    Return "Watched resource content."
EndFunc

Func ResourceTemplateDataCallback($sUri, $mArgs)
    #forceref $sUri
    Local $sId = $mArgs["id"]
    Return '{"id":"' & $sId & '","templateTest":true,"data":"Data for ID: ' & $sId & '"}'
EndFunc

Func PromptTestSimplePromptCallback($sPromptName, $mPassedArgs)
    #forceref $sPromptName, $mPassedArgs
    
    Local $mWrap[]
    Local $aMessages[1]
    Local $mMsg[]
    $mMsg["role"] = "user"
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = "This is a simple prompt for testing."
    $mMsg["content"] = $mContent
    $aMessages[0] = $mMsg
    $mWrap["messages"] = $aMessages
    Return $mWrap
EndFunc

Func PromptTestWithArgumentsCallback($sPromptName, $mPassedArgs)
    #forceref $sPromptName
    Local $sArg1 = $mPassedArgs["arg1"]
    Local $sArg2 = $mPassedArgs["arg2"]
    
    Local $mWrap[]
    Local $aMessages[1]
    Local $mMsg[]
    $mMsg["role"] = "user"
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = "arg1: " & $sArg1 & ", arg2: " & $sArg2
    $mMsg["content"] = $mContent
    $aMessages[0] = $mMsg
    $mWrap["messages"] = $aMessages
    Return $mWrap
EndFunc

Func PromptTestWithEmbeddedResourceCallback($sPromptName, $mPassedArgs)
    #forceref $sPromptName
    Local $sUri = $mPassedArgs["resourceUri"]
    
    Local $mWrap[]
    Local $aMessages[2]
    
    Local $mMsg1[]
    $mMsg1["role"] = "user"
    Local $mContent1[]
    $mContent1["type"] = "resource"
    Local $mRes[]
    $mRes["uri"] = $sUri
    $mRes["mimeType"] = "text/plain"
    $mRes["text"] = "Embedded resource content for testing."
    $mContent1["resource"] = $mRes
    $mMsg1["content"] = $mContent1
    $aMessages[0] = $mMsg1
    
    Local $mMsg2[]
    $mMsg2["role"] = "user"
    Local $mContent2[]
    $mContent2["type"] = "text"
    $mContent2["text"] = "Please process the embedded resource above."
    $mMsg2["content"] = $mContent2
    $aMessages[1] = $mMsg2
    
    $mWrap["messages"] = $aMessages
    Return $mWrap
EndFunc

Func PromptTestWithImageCallback($sPromptName, $mPassedArgs)
    #forceref $sPromptName, $mPassedArgs
    
    Local $mWrap[]
    Local $aMessages[2]
    
    Local $mMsg1[]
    $mMsg1["role"] = "user"
    Local $mContent1[]
    $mContent1["type"] = "image"
    $mContent1["data"] = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    $mContent1["mimeType"] = "image/png"
    $mMsg1["content"] = $mContent1
    $aMessages[0] = $mMsg1
    
    Local $mMsg2[]
    $mMsg2["role"] = "user"
    Local $mContent2[]
    $mContent2["type"] = "text"
    $mContent2["text"] = "Please analyze the image above."
    $mMsg2["content"] = $mContent2
    $aMessages[1] = $mMsg2
    
    $mWrap["messages"] = $aMessages
    Return $mWrap
EndFunc
