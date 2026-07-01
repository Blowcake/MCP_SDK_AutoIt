#include-once
#include "MCP-Core.au3"
#include "MCP-Logging.au3"
#include "MCP-Singleton.au3"
#include "MCP-Validation.au3"
#include "MCP-Transport-Stdio.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Server
; Description ...: Model Context Protocol (MCP) Server host framework UDF for tool registration, routing, and execution.
; Author ........: Harald Frank
; ===============================================================================================================================

Global $g_mMCPServer_DefaultContext[]
$g_mMCPServer_DefaultContext["name"] = "AutoIt_MCP_Server"
$g_mMCPServer_DefaultContext["version"] = "1.0.0"
Global $g_mMCPServer_DefaultTools[]
$g_mMCPServer_DefaultContext["tools"] = $g_mMCPServer_DefaultTools
Global $g_mMCPServer_DefaultResources[]
$g_mMCPServer_DefaultContext["resources"] = $g_mMCPServer_DefaultResources
Global $g_mMCPServer_DefaultResourceTemplates[]
$g_mMCPServer_DefaultContext["resource_templates"] = $g_mMCPServer_DefaultResourceTemplates
Global $g_mMCPServer_DefaultPrompts[]
$g_mMCPServer_DefaultContext["prompts"] = $g_mMCPServer_DefaultPrompts
$g_mMCPServer_DefaultContext["state"] = $MCP_STATE_CREATED
$g_mMCPServer_DefaultContext["parent_pid"] = 0
$g_mMCPServer_DefaultContext["mode"] = "raw"
$g_mMCPServer_DefaultContext["log_notify_suppressed"] = False

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_Init
; Description ...: Initializes the server state and configures process watchdogs.
; Syntax.........: _MCP_Server_Init(ByRef $mContext, $sName[, $sVersion = "1.0.0"])
; Parameters ....: $mContext  - [ByRef] Server context Map.
;                  $sName     - The name of this MCP server.
;                  $sVersion  - Semantic version of this server.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_Init(ByRef $mContext, $sName, $sVersion = "1.0.0")
    $mContext["name"] = $sName
    $mContext["version"] = $sVersion
    $mContext["parent_pid"] = _MCP_Watchdog_GetParentPID()
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_RegisterTool
; Description ...: Registers a tool in the server registry.
; Syntax.........: _MCP_Server_RegisterTool(ByRef $mContext, $sName, $sDescription, $mInputSchema, $sCallback)
; Parameters ....: $mContext     - [ByRef] Server context Map.
;                  $sName        - Unique name of the tool.
;                  $sDescription - Explanatory description of what the tool does.
;                  $mInputSchema - JSON Schema Map representing the allowed input parameters.
;                  $sCallback    - String name of the AutoIt function to call when executed.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_RegisterTool(ByRef $mContext, $sName, $sDescription, $mInputSchema, $sCallback)
    Local $mTool[]
    $mTool["name"] = $sName
    $mTool["description"] = $sDescription
    $mTool["inputSchema"] = $mInputSchema
    $mTool["callback"] = $sCallback

    Local $mTools = $mContext["tools"]
    $mTools[$sName] = $mTool
    $mContext["tools"] = $mTools
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_RegisterResource
; Description ...: Registers a static resource in the server registry.
; Syntax.........: _MCP_Server_RegisterResource(ByRef $mContext, $sUri, $sName, $sTitle, $sDescription, $sMimeType, $sCallback)
; Parameters ....: $mContext     - [ByRef] Server context Map.
;                  $sUri         - Unique URI identifier for the resource.
;                  $sName        - Short name of the resource.
;                  $sTitle       - Optional display title.
;                  $sDescription - Optional description.
;                  $sMimeType    - Content MIME type.
;                  $sCallback    - String name of the AutoIt function to call when read.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_RegisterResource(ByRef $mContext, $sUri, $sName, $sTitle, $sDescription, $sMimeType, $sCallback)
    Local $mResource[]
    $mResource["uri"] = $sUri
    $mResource["name"] = $sName
    $mResource["title"] = $sTitle
    $mResource["description"] = $sDescription
    $mResource["mimeType"] = $sMimeType
    $mResource["callback"] = $sCallback

    Local $mResources = $mContext["resources"]
    $mResources[$sUri] = $mResource
    $mContext["resources"] = $mResources
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_RegisterResourceTemplate
; Description ...: Registers a resource template in the server registry.
; Syntax.........: _MCP_Server_RegisterResourceTemplate(ByRef $mContext, $sUriTemplate, $sName, $sTitle, $sDescription, $sMimeType, $sCallback[, $sCompleteCallback = ""])
; Parameters ....: $mContext          - [ByRef] Server context Map.
;                  $sUriTemplate      - URI template (e.g. "file:///{path}").
;                  $sName             - Short name of the template.
;                  $sTitle            - Display title.
;                  $sDescription      - Description.
;                  $sMimeType         - Content MIME type.
;                  $sCallback         - Function name to read template instances.
;                  $sCompleteCallback - Optional function name to autocomplete template arguments.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_RegisterResourceTemplate(ByRef $mContext, $sUriTemplate, $sName, $sTitle, $sDescription, $sMimeType, $sCallback, $sCompleteCallback = "")
    Local $mTemplate[]
    $mTemplate["uriTemplate"] = $sUriTemplate
    $mTemplate["name"] = $sName
    $mTemplate["title"] = $sTitle
    $mTemplate["description"] = $sDescription
    $mTemplate["mimeType"] = $sMimeType
    $mTemplate["callback"] = $sCallback
    $mTemplate["complete_callback"] = $sCompleteCallback

    Local $mTemplates = $mContext["resource_templates"]
    $mTemplates[$sUriTemplate] = $mTemplate
    $mContext["resource_templates"] = $mTemplates
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_RegisterPrompt
; Description ...: Registers a prompt in the server registry.
; Syntax.........: _MCP_Server_RegisterPrompt(ByRef $mContext, $sName, $sTitle, $sDescription, $aArguments, $sCallback)
; Parameters ....: $mContext     - [ByRef] Server context Map.
;                  $sName        - Unique prompt name.
;                  $sTitle       - Display title.
;                  $sDescription - Description.
;                  $aArguments   - Array of prompt argument Maps.
;                  $sCallback    - Function name to execute to build the prompt.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_RegisterPrompt(ByRef $mContext, $sName, $sTitle, $sDescription, $aArguments, $sCallback)
    Local $mPrompt[]
    $mPrompt["name"] = $sName
    $mPrompt["title"] = $sTitle
    $mPrompt["description"] = $sDescription
    $mPrompt["arguments"] = $aArguments
    $mPrompt["callback"] = $sCallback

    Local $mPrompts = $mContext["prompts"]
    $mPrompts[$sName] = $mPrompt
    $mContext["prompts"] = $mPrompts
    Return True
EndFunc


; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_Start
; Description ...: Starts the server polling loop on Stdio. Blocks until Stdin is closed or parent process is lost.
; Syntax.........: _MCP_Server_Start(ByRef $mContext[, $sMode = "raw"])
; Parameters ....: $mContext - [ByRef] Server context Map.
;                  $sMode    - Framing mode: "raw" (default) or "custom_lsp".
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_Start(ByRef $mContext, $sMode = "raw")
    $mContext["mode"] = $sMode
    
    _MCP_Log_Runtime("MCP Server starting in " & $sMode & " mode...")

    Local $bBuffer = Binary("")
    Local $hPollTimer = TimerInit()

    While 1
        ; 1. Poll Stdio for incoming messages
        Local $sMsg = _MCP_Transport_Stdio_ServerRead($bBuffer, $sMode)
        If @error Then
            _MCP_Log_Runtime("Stdin closed or read error. Exiting server.")
            Exit 0
        EndIf

        If $sMsg <> "" Then
            __MCP_Server_HandleMessage($sMsg, $mContext)
        EndIf

        ; 2. Parent Watchdog check (every 1 second)
        If TimerDiff($hPollTimer) > 1000 Then
            _MCP_Watchdog_Check($mContext["parent_pid"])
            $hPollTimer = TimerInit()
        EndIf

        Sleep(10) ; Avoid CPU pegging
    WEnd

    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Server_HandleMessage
; Description ...: Internal message parser and dispatcher.
; Syntax.........: __MCP_Server_HandleMessage($sMsg)
; Parameters ....: $sMsg - The raw JSON string payload received.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleMessage($sMsg, ByRef $mContext)
    Local $sErr = ""
    Local $oJson = _JSON_Parse($sMsg)
    If @error Then
        ; Parse Error response
        $sErr = _MCP_Core_CreateError("", $MCP_RPC_ERR_PARSE_ERROR, "Parse Error")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    ; Validate standard JSON-RPC fields
    Local $sMethod = ""
    Local $sId = ""
    Local $bHasId = False
    Local $vParams = ""
    Local $sJsonRpc = ""

    If IsMap($oJson) Then
        If MapExists($oJson, "method") Then $sMethod = $oJson["method"]
        If MapExists($oJson, "id") Then
            $sId = $oJson["id"]
            $bHasId = True
        Endif
        If MapExists($oJson, "params") Then $vParams = $oJson["params"]
        If MapExists($oJson, "jsonrpc") Then $sJsonRpc = $oJson["jsonrpc"]
    ElseIf IsObj($oJson) Then
        If $oJson.Exists("method") Then $sMethod = $oJson.Item("method")
        If $oJson.Exists("id") Then
            $sId = $oJson.Item("id")
            $bHasId = True
        Endif
        If $oJson.Exists("params") Then $vParams = $oJson.Item("params")
        If $oJson.Exists("jsonrpc") Then $sJsonRpc = $oJson.Item("jsonrpc")
    EndIf

    ; Convert Dictionary params to Map recursively
    If IsObj($vParams) And ObjName($vParams) == "Dictionary" Then
        $vParams = _MCP_Core_DictToMap($vParams)
    EndIf

    ; Strict JSON-RPC 2.0 version check
    If $sJsonRpc <> "2.0" Then
        Local $sTargetId = $bHasId ? String($sId) : ""
        $sErr = _MCP_Core_CreateError($sTargetId, $MCP_RPC_ERR_INVALID_REQUEST, "Invalid JSON-RPC version")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    If $sMethod == "" Then
        ; Invalid Request
        If $bHasId Then
            $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_REQUEST, "Invalid Request")
            _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Endif
        Return
    EndIf

    ; 1. Lifecycle State Validation
    If $mContext["state"] <> $MCP_STATE_INITIALIZED Then
        If $sMethod <> "initialize" And $sMethod <> "ping" And $sMethod <> "notifications/initialized" Then
            If $bHasId Then
                $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_NOT_INITIALIZED, "Server has not been initialized yet")
                _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
            Endif
            Return
        EndIf
    EndIf

    ; 2. Double-Initialization check
    If $sMethod == "initialize" And $mContext["state"] <> $MCP_STATE_CREATED Then
        If $bHasId Then
            $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_REQUEST, "Server is already initialized or initializing")
            _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Endif
        Return
    EndIf

    ; Dispatch Method
    Switch $sMethod
        Case "initialize"
            __MCP_Server_HandleInitialize($sId, $vParams, $mContext)
        Case "notifications/initialized"
            If $mContext["state"] == $MCP_STATE_INITIALIZING Then
                $mContext["state"] = $MCP_STATE_INITIALIZED
                _MCP_Log_Runtime("Client handshake completed. Server initialized.")
            EndIf
        Case "ping"
            Local $mPingResult[]
            Local $sPingResp = _MCP_Core_CreateResponse($sId, $mPingResult)
            _MCP_Transport_Stdio_ServerWrite($sPingResp, $mContext["mode"])
        Case "tools/list"
            __MCP_Server_HandleListTools($sId, $mContext)
        Case "tools/call"
            __MCP_Server_HandleCallTool($sId, $vParams, $mContext)
        Case "resources/list"
            __MCP_Server_HandleListResources($sId, $vParams, $mContext)
        Case "resources/templates/list"
            __MCP_Server_HandleListResourceTemplates($sId, $vParams, $mContext)
        Case "resources/read"
            __MCP_Server_HandleReadResource($sId, $vParams, $mContext)
        Case "resources/subscribe"
            __MCP_Server_HandleSubscribeResource($sId, $vParams, $mContext)
        Case "resources/unsubscribe"
            __MCP_Server_HandleUnsubscribeResource($sId, $vParams, $mContext)
        Case "prompts/list"
            __MCP_Server_HandleListPrompts($sId, $vParams, $mContext)
        Case "prompts/get"
            __MCP_Server_HandleGetPrompt($sId, $vParams, $mContext)
        Case "completion/complete"
            __MCP_Server_HandleComplete($sId, $vParams, $mContext)
        Case "logging/setLevel"
            If IsMap($vParams) And MapExists($vParams, "level") Then
                $mContext["log_level"] = $vParams["level"]
            ElseIf IsObj($vParams) And $vParams.Exists("level") Then
                $mContext["log_level"] = $vParams.Item("level")
            EndIf
            Local $mLevelResult[]
            Local $sLevelResp = _MCP_Core_CreateResponse($sId, $mLevelResult)
            _MCP_Transport_Stdio_ServerWrite($sLevelResp, $mContext["mode"])
        Case Else
            ; Method not found
            If $bHasId Then
                $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_METHOD_NOT_FOUND, "Method not found: " & $sMethod)
                _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
            EndIf
    EndSwitch
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Server_HandleInitialize
; Description ...: Handles the initialize request, performing version negotiation and returning server capabilities.
; Syntax.........: __MCP_Server_HandleInitialize($sId, $vParams)
; Parameters ....: $sId     - Request ID.
;                  $vParams - Handshake parameters.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleInitialize($sId, $vParams, ByRef $mContext)
    Local $sClientVersion = ""
    If IsMap($vParams) Then
        If MapExists($vParams, "protocolVersion") Then $sClientVersion = $vParams["protocolVersion"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("protocolVersion") Then $sClientVersion = $vParams.Item("protocolVersion")
    EndIf

    ; Negotiate protocol version
    Local $sNegotiatedVersion = ""
    Local $bSupported = False
    For $i = 0 To UBound($g_aMCP_SupportedVersions) - 1
        If $g_aMCP_SupportedVersions[$i] == $sClientVersion Then
            $sNegotiatedVersion = $sClientVersion
            $bSupported = True
            ExitLoop
        EndIf
    Next

    If Not $bSupported Then
        ; Offer latest supported version
        $sNegotiatedVersion = $MCP_PROTOCOL_VERSION_LATEST
    EndIf

    $mContext["state"] = $MCP_STATE_INITIALIZING

    Local $mResult[]
    $mResult["protocolVersion"] = $sNegotiatedVersion

    Local $mCapabilities[]
    Local $mTools = $mContext["tools"]
    If UBound(MapKeys($mTools)) > 0 Then
        Local $mToolCap[]
        $mCapabilities["tools"] = $mToolCap
    EndIf

    Local $mLoggingCap[]
    $mCapabilities["logging"] = $mLoggingCap

    Local $mResources = $mContext["resources"]
    Local $mTemplates = $mContext["resource_templates"]
    If UBound(MapKeys($mResources)) > 0 Or UBound(MapKeys($mTemplates)) > 0 Then
        Local $mResourceCap[]
        $mResourceCap["subscribe"] = True
        $mCapabilities["resources"] = $mResourceCap
    EndIf

    Local $mPrompts = $mContext["prompts"]
    If UBound(MapKeys($mPrompts)) > 0 Then
        Local $mPromptCap[]
        $mCapabilities["prompts"] = $mPromptCap
    EndIf

    $mResult["capabilities"] = $mCapabilities

    Local $mServerInfo[]
    $mServerInfo["name"] = $mContext["name"]
    $mServerInfo["version"] = $mContext["version"]
    $mResult["serverInfo"] = $mServerInfo

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Server_HandleListTools
; Description ...: Handles the tools/list request, returning all registered tools.
; Syntax.........: __MCP_Server_HandleListTools($sId, ByRef $mContext)
; Parameters ....: $sId      - Request ID.
;                  $mContext - [ByRef] Server context Map.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleListTools($sId, ByRef $mContext)
    Local $mTools = $mContext["tools"]
    Local $aToolsKeys = MapKeys($mTools)
    Local $iCount = UBound($aToolsKeys)
    Local $aToolsList[$iCount]

    For $i = 0 To $iCount - 1
        Local $mRawTool = $mTools[$aToolsKeys[$i]]
        Local $mTool[]
        $mTool["name"] = $mRawTool["name"]
        $mTool["description"] = $mRawTool["description"]
        $mTool["inputSchema"] = $mRawTool["inputSchema"]
        $aToolsList[$i] = $mTool
    Next

    Local $mResult[]
    $mResult["tools"] = $aToolsList

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Server_HandleCallTool
; Description ...: Handles the tools/call request, performing parameter validation and dynamic execution of the callback.
; Syntax.........: __MCP_Server_HandleCallTool($sId, $vParams, ByRef $mContext)
; Parameters ....: $sId      - Request ID.
;                  $vParams  - Request parameters.
;                  $mContext - [ByRef] Server context Map.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleCallTool($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $sToolName = ""
    Local $vArgs = 0
    Local $bHasArgs = False

    If IsMap($vParams) Then
        If MapExists($vParams, "name") Then $sToolName = $vParams["name"]
        If MapExists($vParams, "arguments") Then
            $vArgs = $vParams["arguments"]
            $bHasArgs = True
        EndIf
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("name") Then $sToolName = $vParams.Item("name")
        If $vParams.Exists("arguments") Then
            $vArgs = $vParams.Item("arguments")
            $bHasArgs = True
        EndIf
    EndIf

    If $sToolName == "" Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing tool name in tools/call request")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mTools = $mContext["tools"]
    If Not MapExists($mTools, $sToolName) Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Tool not found: " & $sToolName)
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mTool = $mTools[$sToolName]

    ; 1. Schema Validation
    Local $mSchema = $mTool["inputSchema"]
    If $bHasArgs Then
        _MCP_Validation_Validate($vArgs, $mSchema)
        If @error Then
            $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Schema validation failed: " & @error)
            _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
            Return
        EndIf
    EndIf

    ; Extract _meta.progressToken if present
    Local $sProgressTokenVal = ""
    If IsMap($vParams) Then
        If MapExists($vParams, "_meta") Then
            Local $mMeta = $vParams["_meta"]
            If IsMap($mMeta) And MapExists($mMeta, "progressToken") Then
                $sProgressTokenVal = $mMeta["progressToken"]
            ElseIf IsObj($mMeta) And $mMeta.Exists("progressToken") Then
                $sProgressTokenVal = $mMeta.Item("progressToken")
            EndIf
        EndIf
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("_meta") Then
            Local $oMeta = $vParams.Item("_meta")
            If IsMap($oMeta) And MapExists($oMeta, "progressToken") Then
                $sProgressTokenVal = $oMeta["progressToken"]
            ElseIf IsObj($oMeta) And $oMeta.Exists("progressToken") Then
                $sProgressTokenVal = $oMeta.Item("progressToken")
            EndIf
        EndIf
    EndIf
    $mContext["last_progress_token"] = $sProgressTokenVal

    ; 2. Callback Execution
    Local $sCallback = $mTool["callback"]
    Local $vResult = Call($sCallback, $vArgs)
    Local $iCallErr = @error

    ; If call itself failed (e.g. function not found or wrong parameters)
    If $iCallErr == 0xDEAD Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INTERNAL_ERROR, "Tool execution callback call failed (0xDEAD)")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    ; 3. Format and Normalize result
    Local $mResponseResult = _MCP_Server_NormalizeToolResult($vResult)
    If $iCallErr <> 0 Then
        $mResponseResult["isError"] = True
    EndIf

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResponseResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_NormalizeToolResult
; Description ...: Normalizes any tool callback return value into a standard CallToolResult structure.
; Syntax.........: _MCP_Server_NormalizeToolResult($vResult)
; Parameters ....: $vResult - The raw return value from the tool callback.
; Return values .: A Map representing a valid CallToolResult.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_NormalizeToolResult($vResult)
    Local $mResponse[]
    
    ; 1. If it's already a CallToolResult (contains "content" key)
    If IsMap($vResult) And MapExists($vResult, "content") Then
        $mResponse = $vResult
        If Not MapExists($mResponse, "isError") Then $mResponse["isError"] = False
        Return $mResponse
    ElseIf IsObj($vResult) Then
        If ObjName($vResult) == "Dictionary" Then
            If $vResult.Exists("content") Then Return $vResult
        EndIf
    EndIf

    ; 2. Handle errors returned as strings starting with "Error:" or "FAIL:"
    Local $bIsError = False
    If IsString($vResult) Then
        Local $sLowerResult = StringLower($vResult)
        If StringLeft($sLowerResult, 6) == "error:" Or StringLeft($sLowerResult, 5) == "fail:" Then
            $bIsError = True
        EndIf
    EndIf

    ; 3. Convert scalar, Map, Array, or Object
    Local $aContent[1]
    Local $mText[]
    $mText["type"] = "text"

    If IsMap($vResult) Or IsArray($vResult) Or IsObj($vResult) Then
        $mText["text"] = _JSON_GenerateCompact($vResult)
        $aContent[0] = $mText
        $mResponse["content"] = $aContent
        $mResponse["isError"] = $bIsError
        $mResponse["structuredContent"] = $vResult
    Else
        $mText["text"] = String($vResult)
        $aContent[0] = $mText
        $mResponse["content"] = $aContent
        $mResponse["isError"] = $bIsError
    EndIf

    Return $mResponse
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_TextResult
; Description ...: Creates a standard successful CallToolResult containing text content.
; Syntax.........: _MCP_Server_TextResult($sText)
; Parameters ....: $sText - The string message.
; Return values .: A Map representing a CallToolResult.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_TextResult($sText)
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = $sText
    
    Local $aContent[1]
    $aContent[0] = $mContent
    
    Local $mResult[]
    $mResult["content"] = $aContent
    $mResult["isError"] = False
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_StructuredResult
; Description ...: Creates a CallToolResult containing stringified JSON in text content and a structuredContent field.
; Syntax.........: _MCP_Server_StructuredResult($vData[, $sTextSummary = ""])
; Parameters ....: $vData        - Map, Array, or Object representing structured data.
;                  $sTextSummary - Optional plain text summary to put in the main text content.
; Return values .: A Map representing a CallToolResult.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_StructuredResult($vData, $sTextSummary = "")
    Local $sJson = _JSON_GenerateCompact($vData)
    Local $sText = ($sTextSummary == "") ? $sJson : $sTextSummary
    
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = $sText
    
    Local $aContent[1]
    $aContent[0] = $mContent
    
    Local $mResult[]
    $mResult["content"] = $aContent
    $mResult["isError"] = False
    $mResult["structuredContent"] = $vData
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_ErrorResult
; Description ...: Creates a CallToolResult representing an execution error (isError=true).
; Syntax.........: _MCP_Server_ErrorResult($sErrorMessage)
; Parameters ....: $sErrorMessage - The error message text.
; Return values .: A Map representing a CallToolResult with isError=true.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_ErrorResult($sErrorMessage)
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = $sErrorMessage
    
    Local $aContent[1]
    $aContent[0] = $mContent
    
    Local $mResult[]
    $mResult["content"] = $aContent
    $mResult["isError"] = True
    Return $mResult
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: _MCP_Server_NormalizeResourceResult
; Description ...: Normalizes a resource read result into a compliant JSON-RPC payload.
; Syntax.........: _MCP_Server_NormalizeResourceResult($sUri, $sMimeType, $vResult)
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_NormalizeResourceResult($sUri, $sMimeType, $vResult)
    Local $mResponse[]
    Local $aContents[1]
    Local $mContent[]
    $mContent["uri"] = $sUri
    If $sMimeType <> "" Then $mContent["mimeType"] = $sMimeType

    If IsMap($vResult) And MapExists($vResult, "contents") Then
        Return $vResult
    EndIf

    ; If it returns binary data (blob)
    If IsBinary($vResult) Then
        $mContent["blob"] = _MCP_Base64Encode($vResult)
    Else
        $mContent["text"] = String($vResult)
    EndIf

    $aContents[0] = $mContent
    $mResponse["contents"] = $aContents
    Return $mResponse
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleListResources
; Description ...: Handles resources/list requests.
; Syntax.........: __MCP_Server_HandleListResources($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleListResources($sId, $vParams, ByRef $mContext)
    Local $sCursor = ""
    If IsMap($vParams) And MapExists($vParams, "cursor") Then
        $sCursor = String($vParams["cursor"])
    ElseIf IsObj($vParams) And $vParams.Exists("cursor") Then
        $sCursor = String($vParams.Item("cursor"))
    EndIf

    Local $mResources = $mContext["resources"]
    Local $aKeys = MapKeys($mResources)
    Local $iCount = UBound($aKeys)

    Local $iStart = 0
    If $sCursor <> "" Then $iStart = Int($sCursor)
    Local $iPageSize = 100
    Local $iEnd = $iStart + $iPageSize
    If $iEnd > $iCount Then $iEnd = $iCount

    Local $iPageCount = $iEnd - $iStart
    If $iPageCount < 0 Then $iPageCount = 0

    Local $aList[$iPageCount]
    For $i = 0 To $iPageCount - 1
        Local $mRaw = $mResources[$aKeys[$iStart + $i]]
        Local $mRes[]
        $mRes["uri"] = $mRaw["uri"]
        $mRes["name"] = $mRaw["name"]
        If $mRaw["title"] <> "" Then $mRes["title"] = $mRaw["title"]
        If $mRaw["description"] <> "" Then $mRes["description"] = $mRaw["description"]
        If $mRaw["mimeType"] <> "" Then $mRes["mimeType"] = $mRaw["mimeType"]
        $aList[$i] = $mRes
    Next

    Local $mResult[]
    $mResult["resources"] = $aList
    If $iEnd < $iCount Then $mResult["nextCursor"] = String($iEnd)

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleListResourceTemplates
; Description ...: Handles resources/templates/list requests.
; Syntax.........: __MCP_Server_HandleListResourceTemplates($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleListResourceTemplates($sId, $vParams, ByRef $mContext)
    #forceref $vParams
    Local $mTemplates = $mContext["resource_templates"]
    Local $aKeys = MapKeys($mTemplates)
    Local $iCount = UBound($aKeys)

    Local $aList[$iCount]
    For $i = 0 To $iCount - 1
        Local $mRaw = $mTemplates[$aKeys[$i]]
        Local $mTpl[]
        $mTpl["uriTemplate"] = $mRaw["uriTemplate"]
        $mTpl["name"] = $mRaw["name"]
        If $mRaw["title"] <> "" Then $mTpl["title"] = $mRaw["title"]
        If $mRaw["description"] <> "" Then $mTpl["description"] = $mRaw["description"]
        If $mRaw["mimeType"] <> "" Then $mTpl["mimeType"] = $mRaw["mimeType"]
        $aList[$i] = $mTpl
    Next

    Local $mResult[]
    $mResult["resourceTemplates"] = $aList

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleReadResource
; Description ...: Handles resources/read requests.
; Syntax.........: __MCP_Server_HandleReadResource($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleReadResource($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $sUri = ""
    Local $sCallback = ""
    Local $vResult = ""
    Local $iCallErr = 0
    Local $mNorm = ""
    Local $sResp = ""
    If IsMap($vParams) Then
        If MapExists($vParams, "uri") Then $sUri = $vParams["uri"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("uri") Then $sUri = $vParams.Item("uri")
    EndIf

    If $sUri == "" Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing uri parameter in resources/read")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mResources = $mContext["resources"]
    If MapExists($mResources, $sUri) Then
        Local $mRes = $mResources[$sUri]
        $sCallback = $mRes["callback"]
        $vResult = Call($sCallback, $sUri)
        $iCallErr = @error
        If $iCallErr == 0xDEAD Then
            $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INTERNAL_ERROR, "Resource callback failed")
            _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
            Return
        EndIf

        $mNorm = _MCP_Server_NormalizeResourceResult($sUri, $mRes["mimeType"], $vResult)
        $sResp = _MCP_Core_CreateResponse($sId, $mNorm)
        _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
        Return
    EndIf

    ; Try template matching
    Local $mTemplates = $mContext["resource_templates"]
    Local $aTplKeys = MapKeys($mTemplates)
    Local $bMatched = False
    Local $mMatchedTemplate = 0
    Local $mArgs[]

    For $i = 0 To UBound($aTplKeys) - 1
        Local $sTplKey = $aTplKeys[$i]
        Local $sGeneralRegex = StringRegExpReplace($sTplKey, "\{[^}]+\}", "(.*)")
        Local $aMatches = StringRegExp($sUri, "^" & $sGeneralRegex & "$", 1)
        If Not @error Then
            $bMatched = True
            $mMatchedTemplate = $mTemplates[$sTplKey]
            Local $aArgNames = StringRegExp($sTplKey, "\{([^}]+)\}", 3)
            If Not @error Then
                For $j = 0 To UBound($aArgNames) - 1
                    If $j < UBound($aMatches) Then
                        $mArgs[$aArgNames[$j]] = $aMatches[$j]
                    EndIf
                Next
            EndIf
            ExitLoop
        EndIf
    Next

    If $bMatched Then
        $sCallback = $mMatchedTemplate["callback"]
        $vResult = Call($sCallback, $sUri, $mArgs)
        $iCallErr = @error
        If $iCallErr == 0xDEAD Then
            $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INTERNAL_ERROR, "Resource template callback failed")
            _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
            Return
        EndIf

        $mNorm = _MCP_Server_NormalizeResourceResult($sUri, $mMatchedTemplate["mimeType"], $vResult)
        $sResp = _MCP_Core_CreateResponse($sId, $mNorm)
        _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
        Return
    Endif

    ; If not found, return invalid params for unknown resource URIs.
    $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Resource not found: " & $sUri)
    _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleSubscribeResource
; Description ...: Handles resources/subscribe requests.
; Syntax.........: __MCP_Server_HandleSubscribeResource($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleSubscribeResource($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $sUri = ""
    If IsMap($vParams) Then
        If MapExists($vParams, "uri") Then $sUri = $vParams["uri"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("uri") Then $sUri = $vParams.Item("uri")
    EndIf

    If $sUri == "" Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing uri parameter in resources/subscribe")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    If Not MapExists($mContext, "subscriptions") Then
        Local $mNewSubs[]
        $mContext["subscriptions"] = $mNewSubs
    EndIf

    Local $mSubs = $mContext["subscriptions"]
    $mSubs[$sUri] = True
    $mContext["subscriptions"] = $mSubs

    Local $mResult[]
    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleUnsubscribeResource
; Description ...: Handles resources/unsubscribe requests.
; Syntax.........: __MCP_Server_HandleUnsubscribeResource($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleUnsubscribeResource($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $sUri = ""
    If IsMap($vParams) Then
        If MapExists($vParams, "uri") Then $sUri = $vParams["uri"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("uri") Then $sUri = $vParams.Item("uri")
    EndIf

    If $sUri == "" Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing uri parameter in resources/unsubscribe")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    If MapExists($mContext, "subscriptions") Then
        Local $mSubs = $mContext["subscriptions"]
        If MapExists($mSubs, $sUri) Then
            MapRemove($mSubs, $sUri)
            $mContext["subscriptions"] = $mSubs
        EndIf
    EndIf

    Local $mResult[]
    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleListPrompts
; Description ...: Handles prompts/list requests.
; Syntax.........: __MCP_Server_HandleListPrompts($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleListPrompts($sId, $vParams, ByRef $mContext)
    Local $sCursor = ""
    If IsMap($vParams) And MapExists($vParams, "cursor") Then
        $sCursor = String($vParams["cursor"])
    ElseIf IsObj($vParams) And $vParams.Exists("cursor") Then
        $sCursor = String($vParams.Item("cursor"))
    EndIf

    Local $mPrompts = $mContext["prompts"]
    Local $aKeys = MapKeys($mPrompts)
    Local $iCount = UBound($aKeys)

    Local $iStart = 0
    If $sCursor <> "" Then $iStart = Int($sCursor)
    Local $iPageSize = 100
    Local $iEnd = $iStart + $iPageSize
    If $iEnd > $iCount Then $iEnd = $iCount

    Local $iPageCount = $iEnd - $iStart
    If $iPageCount < 0 Then $iPageCount = 0

    Local $aList[$iPageCount]
    For $i = 0 To $iPageCount - 1
        Local $mRaw = $mPrompts[$aKeys[$iStart + $i]]
        Local $mPr[]
        $mPr["name"] = $mRaw["name"]
        If $mRaw["title"] <> "" Then $mPr["title"] = $mRaw["title"]
        If $mRaw["description"] <> "" Then $mPr["description"] = $mRaw["description"]
        If IsArray($mRaw["arguments"]) Then $mPr["arguments"] = $mRaw["arguments"]
        $aList[$i] = $mPr
    Next

    Local $mResult[]
    $mResult["prompts"] = $aList
    If $iEnd < $iCount Then $mResult["nextCursor"] = String($iEnd)

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleGetPrompt
; Description ...: Handles prompts/get requests.
; Syntax.........: __MCP_Server_HandleGetPrompt($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleGetPrompt($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $sPromptName = ""
    Local $mPassedArgs[]
    
    If IsMap($vParams) Then
        If MapExists($vParams, "name") Then $sPromptName = $vParams["name"]
        If MapExists($vParams, "arguments") Then $mPassedArgs = $vParams["arguments"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("name") Then $sPromptName = $vParams.Item("name")
        ; Convert Dictionary to Map if needed
    EndIf

    If $sPromptName == "" Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing name in prompts/get request")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mPrompts = $mContext["prompts"]
    If Not MapExists($mPrompts, $sPromptName) Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Prompt not found: " & $sPromptName)
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mPrompt = $mPrompts[$sPromptName]
    Local $aArgs = $mPrompt["arguments"]

    ; Validate required arguments
    If IsArray($aArgs) Then
        For $i = 0 To UBound($aArgs) - 1
            Local $mArg = $aArgs[$i]
            Local $bRequired = False
            If MapExists($mArg, "required") Then $bRequired = $mArg["required"]
            
            Local $sArgName = $mArg["name"]
            If $bRequired And (Not MapExists($mPassedArgs, $sArgName) Or String($mPassedArgs[$sArgName]) == "") Then
                $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Missing required argument: " & $sArgName)
                _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
                Return
            EndIf
        Next
    EndIf

    Local $sCallback = $mPrompt["callback"]
    Local $vResult = Call($sCallback, $sPromptName, $mPassedArgs)
    Local $iCallErr = @error
    If $iCallErr == 0xDEAD Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INTERNAL_ERROR, "Prompt callback failed")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $mNorm = $vResult
    If Not IsMap($mNorm) Then
        ; If callback returned simple string, wrap it as a user message
        Local $mWrap[]
        Local $aMessages[1]
        Local $mMsg[]
        $mMsg["role"] = "user"
        Local $mContent[]
        $mContent["type"] = "text"
        $mContent["text"] = String($vResult)
        $mMsg["content"] = $mContent
        $aMessages[0] = $mMsg
        $mWrap["messages"] = $aMessages
        $mNorm = $mWrap
    EndIf

    Local $sResp = _MCP_Core_CreateResponse($sId, $mNorm)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Server_HandleComplete
; Description ...: Handles completion/complete requests.
; Syntax.........: __MCP_Server_HandleComplete($sId, $vParams, ByRef $mContext)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Server_HandleComplete($sId, $vParams, ByRef $mContext)
    Local $sErr = ""
    Local $mRef = 0
    Local $mArg = 0
    
    If IsMap($vParams) Then
        If MapExists($vParams, "ref") Then $mRef = $vParams["ref"]
        If MapExists($vParams, "argument") Then $mArg = $vParams["argument"]
    ElseIf IsObj($vParams) Then
        If $vParams.Exists("ref") Then $mRef = $vParams.Item("ref")
        If $vParams.Exists("argument") Then $mArg = $vParams.Item("argument")
    EndIf

    If Not IsMap($mRef) Or Not IsMap($mArg) Then
        $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_INVALID_PARAMS, "Invalid parameters for completion/complete")
        _MCP_Transport_Stdio_ServerWrite($sErr, $mContext["mode"])
        Return
    EndIf

    Local $sRefType = $mRef["type"]
    Local $sArgName = $mArg["name"]
    Local $sArgValue = $mArg["value"]
    Local $sCallback = ""

    If $sRefType == "ref/resource" Then
        Local $sUriTemplate = $mRef["uri"]
        Local $mTemplates = $mContext["resource_templates"]
        If MapExists($mTemplates, $sUriTemplate) Then
            Local $mTemplate = $mTemplates[$sUriTemplate]
            If MapExists($mTemplate, "complete_callback") Then $sCallback = $mTemplate["complete_callback"]
        EndIf
    ElseIf $sRefType == "ref/prompt" Then
        Local $sPromptName = $mRef["name"]
        Local $mPrompts = $mContext["prompts"]
        If MapExists($mPrompts, $sPromptName) Then
            Local $mPrompt = $mPrompts[$sPromptName]
            Local $aArgs = $mPrompt["arguments"]
            If IsArray($aArgs) Then
                For $i = 0 To UBound($aArgs) - 1
                    Local $mArgDecl = $aArgs[$i]
                    If $mArgDecl["name"] == $sArgName Then
                        If MapExists($mArgDecl, "complete_callback") Then $sCallback = $mArgDecl["complete_callback"]
                        ExitLoop
                    EndIf
                Next
            EndIf
        EndIf
    EndIf

    Local $aValues[0]
    If $sCallback <> "" Then
        Local $vCallbackRes = Call($sCallback, $sArgName, $sArgValue)
        If @error == 0 And IsArray($vCallbackRes) Then
            $aValues = $vCallbackRes
        EndIf
    EndIf

    Local $mComp[]
    $mComp["values"] = $aValues
    $mComp["total"] = UBound($aValues)
    $mComp["hasMore"] = False

    Local $mResult[]
    $mResult["completion"] = $mComp

    Local $sResp = _MCP_Core_CreateResponse($sId, $mResult)
    _MCP_Transport_Stdio_ServerWrite($sResp, $mContext["mode"])
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_SendLogMessage
; Description ...: Sends a log notification message from the server to the client.
; Syntax.........: _MCP_Server_SendLogMessage(ByRef $mContext, $sLevel, $vData[, $sLogger = ""])
; Parameters ....: $mContext - [ByRef] Server context Map.
;                  $sLevel    - Log level ("debug", "info", "notice", "warning", "error", "critical", "alert", "emergency").
;                  $vData     - Log message string or structured data.
;                  $sLogger   - Optional name of the logger.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_SendLogMessage(ByRef $mContext, $sLevel, $vData, $sLogger = "")
    Local $mParams[]
    $mParams["level"] = $sLevel
    $mParams["data"] = $vData
    If $sLogger <> "" Then $mParams["logger"] = $sLogger

    Local $sNotification = _MCP_Core_CreateNotification("notifications/message", $mParams)
    _MCP_Transport_Stdio_ServerWrite($sNotification, $mContext["mode"])
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Server_SendProgress
; Description ...: Sends a progress notification to the client.
; Syntax.........: _MCP_Server_SendProgress(ByRef $mContext, $sProgressToken, $nProgress[, $nTotal = 0[, $sMessage = ""]])
; Parameters ....: $mContext      - [ByRef] Server context Map.
;                  $sProgressToken - Unique progress token.
;                  $nProgress     - Current progress numeric value.
;                  $nTotal        - Optional total progress numeric value.
;                  $sMessage      - Optional text message.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Server_SendProgress(ByRef $mContext, $sProgressToken, $nProgress, $nTotal = 0, $sMessage = "")
    Local $mParams[]
    $mParams["progressToken"] = $sProgressToken
    $mParams["progress"] = Number($nProgress)
    If $nTotal > 0 Then $mParams["total"] = Number($nTotal)
    If $sMessage <> "" Then $mParams["message"] = $sMessage

    Local $sNotification = _MCP_Core_CreateNotification("notifications/progress", $mParams)
    _MCP_Transport_Stdio_ServerWrite($sNotification, $mContext["mode"])
    Return True
EndFunc
