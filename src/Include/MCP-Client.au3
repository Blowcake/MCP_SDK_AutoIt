#include-once
#include "MCP-Core.au3"
#include "MCP-Logging.au3"
#include "MCP-Auth-OAuth.au3"
#include "MCP-Transport-Stdio.au3"
#include "MCP-Transport-SSE.au3"
#include "MCP-Transport-StreamableHTTP.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Client
; Description ...: Model Context Protocol (MCP) Client UDF for starting servers, handshaking, and invoking tools.
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_StartStdio
; Description ...: Launches a child process MCP server using Stdio transport.
; Syntax.........: _MCP_Client_StartStdio($sCommand[, $sArgs = ""[, $sMode = "raw"]])
; Parameters ....: $sCommand - Command line program path (e.g. "node.exe").
;                  $sArgs    - Arguments for the server command.
;                  $sMode    - Framing mode: "raw" (default) or "custom_lsp".
; Return values .: Map representing the client session on success. Sets @error on failure:
;                  |@error = 1 - Failed to run child process
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_StartStdio($sCommand, $vArgs = "", $sMode = "raw")
    Local $aArgs = 0
    If IsArray($vArgs) Then
        $aArgs = $vArgs
    Else
        $aArgs = _ParseCommandLineArgs(String($vArgs))
    EndIf
    
    Local $sCmdLine = _MCP_Client_BuildStdioCommandLine($sCommand, $aArgs)

    _MCP_Log_Runtime("Starting stdio server: " & $sCmdLine)

    ; Run child process with stdin/stdout redirected (0x1 + 0x2 + merged stderr 0x8 = 11)
    Local $iPID = Run($sCmdLine, "", @SW_HIDE, 11)
    If @error Or $iPID == 0 Then
        Return SetError(1, @error, 0)
    EndIf

    Local $mSession[]
    $mSession["type"] = "stdio"
    $mSession["pid"] = $iPID
    $mSession["mode"] = $sMode
    $mSession["buffer"] = Binary("")
    Local $mPending[]
    $mSession["pending_requests"] = $mPending
    Local $mHandlers[]
    $mSession["notification_handlers"] = $mHandlers
    $mSession["connected"] = True
    $mSession["next_request_id"] = 1

    _MCP_Log_Runtime("Server process spawned. PID: " & $iPID)
    Return $mSession
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_StartSSE
; Description ...: Connects to a remote MCP server via HTTP Server-Sent Events (SSE).
; Syntax.........: _MCP_Client_StartSSE($sUrl)
; Parameters ....: $sUrl - The absolute URL of the SSE stream endpoint.
; Return values .: Map representing the client session on success. Sets @error on failure:
;                  |@error = 1 - Connection handshake failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_StartSSE($sUrl, $mAuth = 0)
    _MCP_Log_Runtime("Connecting to SSE server: " & $sUrl)

    Local $bHasAuth = __MCP_Auth_IsActive($mAuth)
    $g_bMCP_AuthActive = $bHasAuth

    Local $mSse = _MCP_Transport_SSE_Connect($sUrl, $mAuth)
    If @error Then
        Local $iSseConnectErr = @error
        $g_bMCP_AuthActive = False
        Return SetError(1, $iSseConnectErr, 0)
    EndIf

    Local $mSession[]
    $mSession["type"] = "sse"
    $mSession["sse_session"] = $mSse
    $mSession["auth_active"] = $bHasAuth
    Local $mPending[]
    $mSession["pending_requests"] = $mPending
    Local $mHandlers[]
    $mSession["notification_handlers"] = $mHandlers
    $mSession["connected"] = True
    $mSession["next_request_id"] = 1

    ; Wait up to 2 seconds for the server to send the endpoint event
    Local $hTimer = TimerInit()
    While TimerDiff($hTimer) < 2000
        Local $mSseRef = $mSession["sse_session"]
        _MCP_Transport_SSE_Read($mSseRef)
        $mSession["sse_session"] = $mSseRef
        
        If $mSseRef["post_url"] <> "" Then ExitLoop
        Sleep(50)
    WEnd

    If $mSession["sse_session"]["post_url"] == "" Then
        _MCP_Client_Close($mSession)
        $g_bMCP_AuthActive = False
        Return SetError(1, 2, 0) ; No registered POST endpoint within timeout
    EndIf

    Return $mSession
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_StartStreamableHTTP
; Description ...: Connects to a remote MCP server via Streamable HTTP (2025-06-18 spec).
; Syntax.........: _MCP_Client_StartStreamableHTTP($sUrl[, $mAuth = 0])
; Parameters ....: $sUrl  - The absolute URL of the Streamable HTTP endpoint.
;                  $mAuth - Optional authentication map.
; Return values .: Map representing the client session on success. Sets @error on failure:
;                  |@error = 1 - Connection handshake failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_StartStreamableHTTP($sUrl, $mAuth = 0)
    _MCP_Log_Runtime("Connecting to Streamable HTTP server: " & $sUrl)

    Local $bHasAuth = __MCP_Auth_IsActive($mAuth)
    $g_bMCP_AuthActive = $bHasAuth

    Local $mHttp = _MCP_Transport_StreamableHTTP_Connect($sUrl, $mAuth)
    If @error Then
        Local $iHttpConnectErr = @error
        $g_bMCP_AuthActive = False
        Return SetError(1, $iHttpConnectErr, 0)
    EndIf

    Local $mSession[]
    $mSession["type"] = "streamable_http"
    $mSession["http_session"] = $mHttp
    $mSession["auth_active"] = $bHasAuth
    Local $mPending[]
    $mSession["pending_requests"] = $mPending
    Local $mHandlers[]
    $mSession["notification_handlers"] = $mHandlers
    $mSession["connected"] = True
    $mSession["next_request_id"] = 1

    Return $mSession
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_Initialize
; Description ...: Executes the protocol initialization handshake with the MCP server.
; Syntax.........: _MCP_Client_Initialize(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Client session Map.
; Return values .: Response payload (Map/Object) on success. Sets @error on failure:
;                  |@error = 1 - Handshake failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_Initialize(ByRef $mSession)
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, False)

    _MCP_Log_Runtime("Initiating MCP Handshake...")

    Local $mParams[]
    $mParams["protocolVersion"] = $MCP_PROTOCOL_VERSION_LATEST

    Local $mClientInfo[]
    $mClientInfo["name"] = "AutoIt_MCP_Client"
    $mClientInfo["version"] = $MCP_SDK_VERSION
    $mParams["clientInfo"] = $mClientInfo

    Local $mCapabilities[]
    If MapExists($mSession, "roots_provider") And $mSession["roots_provider"] <> "" Then
        Local $mRoots[]
        $mCapabilities["roots"] = $mRoots
    EndIf
    If MapExists($mSession, "sampling_handler") And $mSession["sampling_handler"] <> "" Then
        Local $mSampling[]
        $mCapabilities["sampling"] = $mSampling
    EndIf
    If MapExists($mSession, "elicitation_handler") And $mSession["elicitation_handler"] <> "" Then
        Local $mElicitation[]
        $mCapabilities["elicitation"] = $mElicitation
    EndIf
    $mParams["capabilities"] = $mCapabilities

    Local $vResp = _MCP_Client_SendRequest($mSession, "initialize", $mParams)
    If @error Then Return SetError(1, @error, $vResp)

    Local $sServerVersion = ""
    If IsMap($vResp) Then
        If MapExists($vResp, "protocolVersion") Then $sServerVersion = $vResp["protocolVersion"]
    ElseIf IsObj($vResp) Then
        If $vResp.Exists("protocolVersion") Then $sServerVersion = $vResp.Item("protocolVersion")
    EndIf

    Local $bSupported = False
    For $i = 0 To UBound($g_aMCP_SupportedVersions) - 1
        If $g_aMCP_SupportedVersions[$i] == $sServerVersion Then
            $bSupported = True
            ExitLoop
        EndIf
    Next

    If Not $bSupported Then
        _MCP_Log_Runtime("Error: Server offered unsupported protocol version: " & $sServerVersion)
        Return SetError(2, 0, False)
    EndIf

    $mSession["negotiated_protocol_version"] = $sServerVersion
    If $mSession["type"] == "streamable_http" Then
        Local $mHttp = $mSession["http_session"]
        $mHttp["negotiated_protocol_version"] = $sServerVersion
        $mSession["http_session"] = $mHttp
    EndIf

    _MCP_Client_SendNotification($mSession, "notifications/initialized")
    _MCP_Log_Runtime("MCP Handshake completed successfully. Version: " & $sServerVersion)
    
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SendRequest
; Description ...: Sends a JSON-RPC request to the server and blocks until the matching response is received.
; Syntax.........: _MCP_Client_SendRequest(ByRef $mSession, $sMethod[, $vParams = ""[, $iTimeout = 30000]])
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sMethod   - Method to invoke.
;                  $vParams   - Parameters Map/Object/Value.
;                  $iTimeout  - Response timeout in milliseconds. Defaults to 30000 (30s).
; Return values .: Response result Map/Object on success. Sets @error on failure:
;                  |@error = 1 - Session disconnected
;                  |@error = 2 - Send payload failed
;                  |@error = 3 - Receive response timed out
;                  |@error = 4 - Server returned JSON-RPC error
; Author ........: Harald Frank
; ===============================================================================================================================
; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_NextRequestId
; Description ...: Generates the next sequential request ID for this session.
; Syntax.........: _MCP_Client_NextRequestId(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Client session Map.
; Return values .: A string representing the next incremented request ID.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_NextRequestId(ByRef $mSession)
    If Not MapExists($mSession, "next_request_id") Then $mSession["next_request_id"] = 1
    Local $iId = $mSession["next_request_id"]
    $mSession["next_request_id"] = $iId + 1
    Return String($iId)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SendRequest
; Description ...: Sends a JSON-RPC request to the server and blocks until the matching response is received.
; Syntax.........: _MCP_Client_SendRequest(ByRef $mSession, $sMethod[, $vParams = ""[, $iTimeout = 30000]])
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sMethod   - Method to invoke.
;                  $vParams   - Parameters Map/Object/Value.
;                  $iTimeout  - Response timeout in milliseconds. Defaults to 30000 (30s).
; Return values .: Response result Map/Object on success. Sets @error on failure:
;                  |@error = 1 - Session disconnected
;                  |@error = 2 - Send payload failed
;                  |@error = 3 - Receive response timed out
;                  |@error = 4 - Server returned JSON-RPC error
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_SendRequest(ByRef $mSession, $sMethod, $vParams = "", $iTimeout = 30000)
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, "Session disconnected")

    Local $sId = _MCP_Client_NextRequestId($mSession)
    Local $sPayload = _MCP_Core_CreateRequest($sMethod, $vParams, $sId)
    If @error Then Return SetError(2, @error, "JSON Create Request Error")

    ; Register pending request ID
    Local $mPending = $mSession["pending_requests"]
    $mPending[$sId] = ""
    $mSession["pending_requests"] = $mPending

    ; Write Request
    Local $bWriteOk = __MCP_Client_WriteRaw($mSession, $sPayload)
    If Not $bWriteOk Then
        $mPending = $mSession["pending_requests"]
        MapRemove($mPending, $sId)
        $mSession["pending_requests"] = $mPending
        Return SetError(2, 0, "Write Payload Failed")
    EndIf

    Local $hTimer = TimerInit()
    Local $oJson = 0
    Local $sErrMsg = ""
    Local $iErrCode = 0
    Local $mErr = 0
    Local $oErr = 0

    ; Response polling loop
    While TimerDiff($hTimer) < $iTimeout
        ; Call Message Pump to process any incoming messages
        __MCP_Client_PumpMessage($mSession)
        Local $iPumpErr = @error
        Local $iPumpExt = @extended
        If $iPumpErr Then
            $mPending = $mSession["pending_requests"]
            MapRemove($mPending, $sId)
            $mSession["pending_requests"] = $mPending
            If $iPumpExt == 4 Then
                Return SetError(4, 0, "Same-Origin policy violation")
            EndIf
            Return SetError(1, 0, "Connection error during pump")
        EndIf

        ; Check if response has arrived
        $mPending = $mSession["pending_requests"]
        If $mPending[$sId] <> "" Then
            $oJson = $mPending[$sId]
            
            ; Clean up pending entry
            MapRemove($mPending, $sId)
            $mSession["pending_requests"] = $mPending

            ; Parse Result success or error
            If IsMap($oJson) Then
                If MapExists($oJson, "result") Then
                    Return $oJson["result"]
                ElseIf MapExists($oJson, "error") Then
                    $mErr = $oJson["error"]
                    $sErrMsg = (IsMap($mErr) And MapExists($mErr, "message")) ? $mErr["message"] : "RPC Error"
                    $iErrCode = (IsMap($mErr) And MapExists($mErr, "code")) ? $mErr["code"] : 0
                    Return SetError(4, $iErrCode, $sErrMsg)
                EndIf
            ElseIf IsObj($oJson) Then
                If $oJson.Exists("result") Then
                    Return $oJson.Item("result")
                ElseIf $oJson.Exists("error") Then
                    $oErr = $oJson.Item("error")
                    $sErrMsg = (IsObj($oErr) And $oErr.Exists("message")) ? $oErr.Item("message") : "RPC Error"
                    $iErrCode = (IsObj($oErr) And $oErr.Exists("code")) ? $oErr.Item("code") : 0
                    Return SetError(4, $iErrCode, $sErrMsg)
                EndIf
            EndIf
        EndIf

        Sleep(20) ; Avoid CPU pegging
    WEnd

    ; Clean up pending entry on timeout
    $mPending = $mSession["pending_requests"]
    MapRemove($mPending, $sId)
    $mSession["pending_requests"] = $mPending

    Return SetError(3, 0, "Timeout waiting for response ID: " & $sId)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SendNotification
; Description ...: Sends a JSON-RPC notification to the server (no response expected).
; Syntax.........: _MCP_Client_SendNotification(ByRef $mSession, $sMethod[, $vParams = ""])
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sMethod   - Notification method name.
;                  $vParams   - Notification parameters.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_SendNotification(ByRef $mSession, $sMethod, $vParams = "")
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, False)

    Local $sPayload = _MCP_Core_CreateNotification($sMethod, $vParams)
    If @error Then Return SetError(2, @error, False)

    Local $bWriteOk = False
    Local $sType = $mSession["type"]

    If $sType == "stdio" Then
        $bWriteOk = _MCP_Transport_Stdio_ClientWrite($mSession["pid"], $sPayload, $mSession["mode"])
    ElseIf $sType == "sse" Then
        Local $mSse = $mSession["sse_session"]
        $bWriteOk = _MCP_Transport_SSE_Write($mSse, $sPayload)
        $mSession["sse_session"] = $mSse
    ElseIf $sType == "streamable_http" Then
        Local $mHttp = $mSession["http_session"]
        $bWriteOk = _MCP_Transport_StreamableHTTP_Write($mHttp, $sPayload)
        $mSession["http_session"] = $mHttp
    EndIf

    Return $bWriteOk
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_ListTools
; Description ...: Requests the list of available tools from the server.
; Syntax.........: _MCP_Client_ListTools(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Client session Map.
; Return values .: Array of tools on success. Sets @error on failure:
;                  |@error = 1 - RPC Request failed
;                  |@error = 2 - Malformed response structure (missing tools key)
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_ListTools(ByRef $mSession)
    Local $mEmptyParams[]
    Local $vResp = _MCP_Client_SendRequest($mSession, "tools/list", $mEmptyParams)
    If @error Then Return SetError(1, @error, 0)

    If IsMap($vResp) And MapExists($vResp, "tools") Then
        Return $vResp["tools"]
    ElseIf IsObj($vResp) And $vResp.Exists("tools") Then
        Return $vResp.Item("tools")
    EndIf

    Return SetError(2, 0, 0)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_CallTool
; Description ...: Invokes a tool execution on the server.
; Syntax.........: _MCP_Client_CallTool(ByRef $mSession, $sToolName, $mArgs)
; Parameters ....: $mSession  - [ByRef] Client session Map.
;                  $sToolName - Name of the tool to execute.
;                  $mArgs     - Map/Object containing arguments matching the tool schema.
; Return values .: Tool execution result payload on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_CallTool(ByRef $mSession, $sToolName, $mArgs)
    Local $mParams[]
    $mParams["name"] = $sToolName
    $mParams["arguments"] = $mArgs

    Local $vResp = _MCP_Client_SendRequest($mSession, "tools/call", $mParams)
    If @error Then Return SetError(@error, 0, $vResp)

    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_Close
; Description ...: Closes connection channels and terminates/releases the session.
; Syntax.........: _MCP_Client_Close(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Client session Map.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_Close(ByRef $mSession)
    If Not IsMap($mSession) Then Return True

    Local $sType = $mSession["type"]
    If $sType == "stdio" Then
        Local $iPID = $mSession["pid"]
        If ProcessExists($iPID) Then
            StdinWrite($iPID) ; Close stdin pipe
            ProcessClose($iPID)
        EndIf
    ElseIf $sType == "sse" Then
        Local $mSse = $mSession["sse_session"]
        _MCP_Transport_SSE_Close($mSse)
    ElseIf $sType == "streamable_http" Then
        Local $mHttp = $mSession["http_session"]
        _MCP_Transport_StreamableHTTP_Close($mHttp)
    EndIf

    If MapExists($mSession, "auth_active") And $mSession["auth_active"] Then
        $g_bMCP_AuthActive = False
    EndIf

    $mSession["connected"] = False
    _MCP_Log_Runtime("Client session closed.")
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_RegisterNotificationHandler
; Description ...: Registers a callback function to handle incoming server notifications.
; Syntax.........: _MCP_Client_RegisterNotificationHandler(ByRef $mSession, $sMethod, $sCallback)
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sMethod   - Notification method name (e.g. "notifications/message").
;                  $sCallback - Function name to execute when notification is received.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_RegisterNotificationHandler(ByRef $mSession, $sMethod, $sCallback)
    Local $mHandlers = $mSession["notification_handlers"]
    $mHandlers[$sMethod] = $sCallback
    $mSession["notification_handlers"] = $mHandlers
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Client_PumpMessage
; Description ...: Internal function to read next message and dispatch to registered notification handlers or pending request map.
; Syntax.........: __MCP_Client_PumpMessage(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Client session Map.
; Return values .: Raw message string on success, empty string if none. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Client_PumpMessage(ByRef $mSession)
    Local $sType = $mSession["type"]
    Local $sMsg = ""
    Local $sCallback = ""
    Local $vResult = ""
    
    ; 1. Read message from transport
    If $sType == "stdio" Then
        $sMsg = _MCP_Transport_Stdio_ClientRead($mSession["pid"], $mSession["buffer"], $mSession["mode"])
        If @error Then Return SetError(1, 0, "")
    ElseIf $sType == "sse" Then
        Local $mSse = $mSession["sse_session"]
        $sMsg = _MCP_Transport_SSE_Read($mSse)
        Local $iSseErr = @error
        If $iSseErr Then
            $mSession["sse_session"] = $mSse
            Return SetError(1, $iSseErr, "")
        EndIf
        $mSession["sse_session"] = $mSse
    ElseIf $sType == "streamable_http" Then
        Local $mHttp = $mSession["http_session"]
        $sMsg = _MCP_Transport_StreamableHTTP_Read($mHttp)
        Local $iHttpErr = @error
        If $iHttpErr Then
            $mSession["http_session"] = $mHttp
            Return SetError(1, $iHttpErr, "")
        EndIf
        $mSession["http_session"] = $mHttp
    EndIf
    
    If $sMsg == "" Then Return ""
    
    If StringLen($sMsg) > $MCP_CLIENT_MAX_MESSAGE_CHARS Then
        _MCP_Log_Runtime("ERROR: Message payload size exceeds " & $MCP_CLIENT_MAX_MESSAGE_CHARS & " characters limit. Message rejected.")
        Return SetError(2, 0, "")
    EndIf
    
    ; 2. Parse JSON
    Local $oJson = _JSON_Parse($sMsg)
    If @error Then
        _MCP_Log_Runtime("Client parsing error on message: " & $sMsg)
        Return ""
    EndIf
    
    ; 3. Validate JSON-RPC 2.0 version
    Local $sJsonRpc = ""
    If IsMap($oJson) And MapExists($oJson, "jsonrpc") Then
        $sJsonRpc = String($oJson["jsonrpc"])
    ElseIf IsObj($oJson) And $oJson.Exists("jsonrpc") Then
        $sJsonRpc = String($oJson.Item("jsonrpc"))
    EndIf
    If $sJsonRpc <> "2.0" Then Return ""
    
    ; 4. Determine if it is a request, response, or notification
    Local $sMethod = ""
    Local $sId = ""
    Local $bHasId = False
    Local $vParams = ""
    
    If IsMap($oJson) Then
        If MapExists($oJson, "method") Then $sMethod = $oJson["method"]
        If MapExists($oJson, "id") Then
            $sId = String($oJson["id"])
            $bHasId = True
        EndIf
        If MapExists($oJson, "params") Then $vParams = $oJson["params"]
    ElseIf IsObj($oJson) Then
        If $oJson.Exists("method") Then $sMethod = $oJson.Item("method")
        If $oJson.Exists("id") Then
            $sId = String($oJson.Item("id"))
            $bHasId = True
        EndIf
        If $oJson.Exists("params") Then $vParams = $oJson.Item("params")
    EndIf
    
    If $bHasId Then
        ; Check if it is a response or a request
        Local $bIsResponse = False
        If IsMap($oJson) Then
            If MapExists($oJson, "result") Or MapExists($oJson, "error") Then $bIsResponse = True
        ElseIf IsObj($oJson) Then
            If $oJson.Exists("result") Or $oJson.Exists("error") Then $bIsResponse = True
        EndIf
        
        If $bIsResponse Then
            ; It's a response. Check if we are waiting for this pending request ID
            Local $mPending = $mSession["pending_requests"]
            If MapExists($mPending, $sId) Then
                $mPending[$sId] = $oJson
                $mSession["pending_requests"] = $mPending
            Else
                _MCP_Log_Runtime("Client received response for unknown/expired request ID: " & $sId)
            EndIf
        Else
            Local $sClientResp = ""
            Local $bHandled = False
            
            If $sMethod == "roots/list" Then
                If MapExists($mSession, "roots_provider") And $mSession["roots_provider"] <> "" Then
                    $sCallback = $mSession["roots_provider"]
                    $vResult = Call($sCallback, $vParams)
                    If @error == 0 Then
                        $sClientResp = _MCP_Core_CreateResponse($sId, $vResult)
                        $bHandled = True
                    EndIf
                EndIf
            ElseIf $sMethod == "sampling/createMessage" Then
                If MapExists($mSession, "sampling_handler") And $mSession["sampling_handler"] <> "" Then
                    $sCallback = $mSession["sampling_handler"]
                    $vResult = Call($sCallback, $vParams)
                    If @error == 0 Then
                        $sClientResp = _MCP_Core_CreateResponse($sId, $vResult)
                        $bHandled = True
                    EndIf
                EndIf
            ElseIf $sMethod == "elicitation/create" Then
                If MapExists($mSession, "elicitation_handler") And $mSession["elicitation_handler"] <> "" Then
                    $sCallback = $mSession["elicitation_handler"]
                    $vResult = Call($sCallback, $vParams)
                    If @error == 0 Then
                        $sClientResp = _MCP_Core_CreateResponse($sId, $vResult)
                        $bHandled = True
                    EndIf
                EndIf
            EndIf

            If $bHandled Then
                __MCP_Client_WriteRaw($mSession, $sClientResp)
            Else
                Local $sErr = _MCP_Core_CreateError($sId, $MCP_RPC_ERR_METHOD_NOT_FOUND, "Method not supported or failed on client: " & $sMethod)
                __MCP_Client_WriteRaw($mSession, $sErr)
            EndIf
        EndIf
    Else
        ; It's a notification
        _MCP_Log_Runtime("Client received notification: " & $sMethod)
        
        ; Route to registered notification handlers
        Local $mHandlers = $mSession["notification_handlers"]
        If MapExists($mHandlers, $sMethod) Then
            $sCallback = $mHandlers[$sMethod]
            If $sCallback <> "" Then
                Call($sCallback, $vParams)
            EndIf
        Else
            ; Default handling of logging notifications
            If $sMethod == "notifications/message" Then
                Local $sLevel = "info"
                Local $sText = ""
                If IsMap($vParams) Then
                    If MapExists($vParams, "level") Then $sLevel = $vParams["level"]
                    If MapExists($vParams, "data") Then $sText = $vParams["data"]
                ElseIf IsObj($vParams) Then
                    If $vParams.Exists("level") Then $sLevel = $vParams.Item("level")
                    If $vParams.Exists("data") Then $sText = $vParams.Item("data")
                EndIf
                _MCP_Log_Runtime("[ServerLog] [" & $sLevel & "] " & $sText)
            EndIf
        EndIf
    EndIf
    
    Return $sMsg
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Client_WriteRaw
; Description ...: Internal helper to write a raw string payload to the session transport.
; Syntax.........: __MCP_Client_WriteRaw($mSession, $sPayload)
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sPayload  - String payload to write.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Client_WriteRaw(ByRef $mSession, $sPayload)
    Local $sType = $mSession["type"]
    Local $bWriteOk = False
    If $sType == "stdio" Then
        $bWriteOk = _MCP_Transport_Stdio_ClientWrite($mSession["pid"], $sPayload, $mSession["mode"])
    ElseIf $sType == "sse" Then
        Local $mSse = $mSession["sse_session"]
        $bWriteOk = _MCP_Transport_SSE_Write($mSse, $sPayload)
        $mSession["sse_session"] = $mSse
    ElseIf $sType == "streamable_http" Then
        Local $mHttp = $mSession["http_session"]
        $bWriteOk = _MCP_Transport_StreamableHTTP_Write($mHttp, $sPayload)
        $mSession["http_session"] = $mHttp
    EndIf
    Return $bWriteOk
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_ListResources
; Description ...: Requests the list of resources from the server.
; Syntax.........: _MCP_Client_ListResources(ByRef $mSession[, $sCursor = ""])
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sCursor  - Optional pagination cursor.
; Return values .: Map containing "resources" array on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_ListResources(ByRef $mSession, $sCursor = "")
    Local $mParams[]
    If $sCursor <> "" Then $mParams["cursor"] = $sCursor

    Local $vResp = _MCP_Client_SendRequest($mSession, "resources/list", $mParams)
    If @error Then Return SetError(1, @error, 0)
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_ReadResource
; Description ...: Reads a specific resource by URI.
; Syntax.........: _MCP_Client_ReadResource(ByRef $mSession, $sUri)
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sUri      - The URI of the resource to read.
; Return values .: Map containing "contents" array on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_ReadResource(ByRef $mSession, $sUri)
    Local $mParams[]
    $mParams["uri"] = $sUri

    Local $vResp = _MCP_Client_SendRequest($mSession, "resources/read", $mParams)
    If @error Then Return SetError(1, @error, 0)
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_ListPrompts
; Description ...: Requests the list of prompts from the server.
; Syntax.........: _MCP_Client_ListPrompts(ByRef $mSession[, $sCursor = ""])
; Parameters ....: $mSession - [ByRef] Client session Map.
;                  $sCursor  - Optional pagination cursor.
; Return values .: Map containing "prompts" array on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_ListPrompts(ByRef $mSession, $sCursor = "")
    Local $mParams[]
    If $sCursor <> "" Then $mParams["cursor"] = $sCursor

    Local $vResp = _MCP_Client_SendRequest($mSession, "prompts/list", $mParams)
    If @error Then Return SetError(1, @error, 0)
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_GetPrompt
; Description ...: Fetches a prompt by name with arguments.
; Syntax.........: _MCP_Client_GetPrompt(ByRef $mSession, $sPromptName[, $mArgs = ""])
; Parameters ....: $mSession   - [ByRef] Client session Map.
;                  $sPromptName - Name of the prompt to fetch.
;                  $mArgs       - Optional Map of prompt arguments.
; Return values .: Map containing prompt "description" and "messages" on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_GetPrompt(ByRef $mSession, $sPromptName, $mArgs = "")
    Local $mParams[]
    $mParams["name"] = $sPromptName
    If IsMap($mArgs) Or IsObj($mArgs) Then $mParams["arguments"] = $mArgs

    Local $vResp = _MCP_Client_SendRequest($mSession, "prompts/get", $mParams)
    If @error Then Return SetError(1, @error, 0)
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_Complete
; Description ...: Requests autocompletion for resource templates or prompt arguments.
; Syntax.........: _MCP_Client_Complete(ByRef $mSession, $mRef, $mArgument[, $mContext = ""])
; Parameters ....: $mSession  - [ByRef] Client session Map.
;                  $mRef      - Map representing prompt or resource reference.
;                  $mArgument - Map representing the argument to autocomplete.
;                  $mContext  - Optional context parameter.
; Return values .: Map containing completion "values", "total", and "hasMore" on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_Complete(ByRef $mSession, $mRef, $mArgument, $mContext = "")
    Local $mParams[]
    $mParams["ref"] = $mRef
    $mParams["argument"] = $mArgument
    If IsMap($mContext) Or IsObj($mContext) Then $mParams["context"] = $mContext

    Local $vResp = _MCP_Client_SendRequest($mSession, "completion/complete", $mParams)
    If @error Then Return SetError(1, @error, 0)
    Return $vResp
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_CancelRequest
; Description ...: Sends a notifications/cancelled notification for an active request.
; Syntax.........: _MCP_Client_CancelRequest(ByRef $mSession, $sRequestId[, $sReason = ""])
; Parameters ....: $mSession   - [ByRef] Client session Map.
;                  $sRequestId - The request ID to cancel.
;                  $sReason    - Optional cancellation explanation.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_CancelRequest(ByRef $mSession, $sRequestId, $sReason = "")
    Local $mParams[]
    $mParams["requestId"] = $sRequestId
    If $sReason <> "" Then $mParams["reason"] = $sReason

    _MCP_Client_SendNotification($mSession, "notifications/cancelled", $mParams)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SetRootsProvider
; Description ...: Registers a roots provider callback on the client.
; Syntax.........: _MCP_Client_SetRootsProvider(ByRef $mSession, $sCallback)
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_SetRootsProvider(ByRef $mSession, $sCallback)
    $mSession["roots_provider"] = $sCallback
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SetSamplingHandler
; Description ...: Registers a sampling handler callback on the client.
; Syntax.........: _MCP_Client_SetSamplingHandler(ByRef $mSession, $sCallback)
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_SetSamplingHandler(ByRef $mSession, $sCallback)
    $mSession["sampling_handler"] = $sCallback
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Client_SetElicitationHandler
; Description ...: Registers an elicitation handler callback on the client.
; Syntax.........: _MCP_Client_SetElicitationHandler(ByRef $mSession, $sCallback)
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Client_SetElicitationHandler(ByRef $mSession, $sCallback)
    $mSession["elicitation_handler"] = $sCallback
    Return True
EndFunc

Func _IsSecretKey($sKey)
    Local $sLowerKey = StringLower($sKey)
    Local $aSecretPatterns[17] = ["key", "api_key", "apikey", "token", "secret", "password", "pass", "auth", "authorization", "bearer", "cookie", "credential", "private", "client_secret", "refresh_token", "access_token", "private_key"]
    For $i = 0 To UBound($aSecretPatterns) - 1
        If StringInStr($sLowerKey, $aSecretPatterns[$i]) Then Return True
    Next
    Return False
EndFunc

Func _RedactSecrets($sText)
    If $sText == "" Then Return ""
    Local $sRes = $sText
    ; 1. Redact Authorization Bearer values
    $sRes = StringRegExpReplace($sRes, "(?i)(bearer\s+)([a-zA-Z0-9_\-\.\~]+)", "$1<redacted>")
    ; 2. Redact key-value pairs (key=value)
    $sRes = StringRegExpReplace($sRes, "(?i)(api_key|apikey|token|secret|password|pass|auth|authorization|cookie|credential|private|client_secret|refresh_token|access_token)=([^&\s]+)", "$1=<redacted>")
    ; 3. Redact header-like format (key: value)
    $sRes = StringRegExpReplace($sRes, "(?i)(api_key|apikey|token|secret|password|pass|auth|authorization|cookie|credential|private|client_secret|refresh_token|access_token):\s*(?!Bearer\b)([^&\s\r\n]+)", "$1: <redacted>")
    ; 4. Redact JSON strings ("key": "value")
    $sRes = StringRegExpReplace($sRes, '(?i)"(api_key|apikey|token|secret|password|pass|auth|authorization|cookie|credential|private|client_secret|refresh_token|access_token)"\s*:\s*"[^"]*"', '"$1":"<redacted>"')
    ; 5. Redact JSON numbers/booleans/nulls/naked values ("key": value)
    $sRes = StringRegExpReplace($sRes, '(?i)"(api_key|apikey|token|secret|password|pass|auth|authorization|cookie|credential|private|client_secret|refresh_token|access_token)"\s*:\s*([^,\}\]]+)', '"$1":"<redacted>"')
    Return $sRes
EndFunc

Func _EnvExists($sKey)
    Local $aRet = DllCall("kernel32.dll", "dword", "GetEnvironmentVariableW", "wstr", $sKey, "wstr", "", "dword", 0)
    If @error Then Return False
    Local $dwErr = DllCall("kernel32.dll", "dword", "GetLastError")[0]
    If $aRet[0] == 0 And $dwErr == 203 Then Return False
    Return True
EndFunc

Func _RedactSecretsInMap($mMap)
    If Not IsMap($mMap) Then Return $mMap
    Local $mNew[]
    Local $aKeys = MapKeys($mMap)
    For $i = 0 To UBound($aKeys) - 1
        Local $sKey = $aKeys[$i]
        Local $vVal = $mMap[$sKey]
        If _IsSecretKey($sKey) Then
            $mNew[$sKey] = "<redacted>"
        ElseIf IsMap($vVal) Then
            $mNew[$sKey] = _RedactSecretsInMap($vVal)
        ElseIf IsArray($vVal) Then
            $mNew[$sKey] = _RedactSecretsInArray($vVal)
        Else
            $mNew[$sKey] = $vVal
        EndIf
    Next
    Return $mNew
EndFunc

Func _RedactSecretsInArray($aArr)
    If Not IsArray($aArr) Then Return $aArr
    Local $iCount = UBound($aArr)
    Local $aNew[$iCount]
    For $i = 0 To $iCount - 1
        Local $vVal = $aArr[$i]
        If IsMap($vVal) Then
            $aNew[$i] = _RedactSecretsInMap($vVal)
        ElseIf IsArray($vVal) Then
            $aNew[$i] = _RedactSecretsInArray($vVal)
        Else
            $aNew[$i] = $vVal
        EndIf
    Next
    Return $aNew
EndFunc

Func _StringRepeatHelper($sStr, $iCount)
    Local $sRes = ""
    For $i = 1 To $iCount
        $sRes &= $sStr
    Next
    Return $sRes
EndFunc

Func _EscapeArg($sArg)
    If $sArg == "" Then Return '""'
    If Not StringRegExp($sArg, '[ \t"\\&|<>^%!]') Then Return $sArg
    
    Local $sEscaped = ""
    Local $iLen = StringLen($sArg)
    Local $iBackslashes = 0
    
    For $i = 1 To $iLen
        Local $sChar = StringMid($sArg, $i, 1)
        If $sChar == "\" Then
            $iBackslashes += 1
        ElseIf $sChar == '"' Then
            $sEscaped &= _StringRepeatHelper("\", $iBackslashes * 2 + 1) & '"'
            $iBackslashes = 0
        Else
            If $iBackslashes > 0 Then
                $sEscaped &= _StringRepeatHelper("\", $iBackslashes)
                $iBackslashes = 0
            EndIf
            $sEscaped &= $sChar
        EndIf
    Next
    
    If $iBackslashes > 0 Then
        $sEscaped &= _StringRepeatHelper("\", $iBackslashes * 2)
    EndIf
    
    Return '"' & $sEscaped & '"'
EndFunc

Func _ParseCommandLineArgs($sArgsLine)
    Local $aArgs[0]
    $sArgsLine = StringStripWS($sArgsLine, 3)
    If $sArgsLine == "" Then Return $aArgs
    
    Local $iLen = StringLen($sArgsLine)
    Local $bInQuotes = False
    Local $sCurrentArg = ""
    Local $iBackslashes = 0
    Local $i = 1
    
    While $i <= $iLen
        Local $sChar = StringMid($sArgsLine, $i, 1)
        
        If $sChar == "\" Then
            $iBackslashes += 1
            $i += 1
        ElseIf $sChar == '"' Then
            If Mod($iBackslashes, 2) == 0 Then
                $sCurrentArg &= _StringRepeatHelper("\", $iBackslashes / 2)
                $bInQuotes = Not $bInQuotes
            Else
                $sCurrentArg &= _StringRepeatHelper("\", ($iBackslashes - 1) / 2) & '"'
            EndIf
            $iBackslashes = 0
            $i += 1
        ElseIf ($sChar == " " Or $sChar == @TAB) And Not $bInQuotes Then
            If $iBackslashes > 0 Then
                $sCurrentArg &= _StringRepeatHelper("\", $iBackslashes)
                $iBackslashes = 0
            EndIf
            
            ReDim $aArgs[UBound($aArgs) + 1]
            $aArgs[UBound($aArgs) - 1] = $sCurrentArg
            $sCurrentArg = ""
            
            While $i <= $iLen And (StringMid($sArgsLine, $i, 1) == " " Or StringMid($sArgsLine, $i, 1) == @TAB)
                $i += 1
            WEnd
        Else
            If $iBackslashes > 0 Then
                $sCurrentArg &= _StringRepeatHelper("\", $iBackslashes)
                $iBackslashes = 0
            EndIf
            $sCurrentArg &= $sChar
            $i += 1
        EndIf
    WEnd
    
    If $iBackslashes > 0 Then
        $sCurrentArg &= _StringRepeatHelper("\", $iBackslashes)
    EndIf
    ReDim $aArgs[UBound($aArgs) + 1]
    $aArgs[UBound($aArgs) - 1] = $sCurrentArg
    
    Return $aArgs
EndFunc

Func _MCP_Client_BuildStdioCommandLine($sCommand, $aArgs)
    Local $sEscapedArgs = ""
    Local $sSep = ""
    For $i = 0 To UBound($aArgs) - 1
        $sEscapedArgs &= $sSep & _EscapeArg($aArgs[$i])
        $sSep = " "
    Next
    
    Local $sCmdLine = ""
    Local $sEscapedCmd = _EscapeArg($sCommand)
    
    Local $sLowCmd = StringLower($sCommand)
    Local $bNeedsCmd = ($sLowCmd == "npx" Or $sLowCmd == "npm" Or $sLowCmd == "uvx" Or StringRight($sLowCmd, 4) == ".cmd" Or StringRight($sLowCmd, 4) == ".bat")
    
    If $bNeedsCmd Then
        $sCmdLine = 'cmd /c ""' & $sCommand & '"'
        If $sEscapedArgs <> "" Then
            $sCmdLine &= ' ' & $sEscapedArgs
        EndIf
        $sCmdLine &= '"'
    Else
        $sCmdLine = $sEscapedCmd
        If $sEscapedArgs <> "" Then
            $sCmdLine &= ' ' & $sEscapedArgs
        EndIf
    EndIf
    
    Return $sCmdLine
EndFunc

