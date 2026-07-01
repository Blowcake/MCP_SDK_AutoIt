#include-once
#include "WinHttp.au3"
#include "MCP-Core.au3"
#include "MCP-Logging.au3"
#include "MCP-Constants.au3"
#include "MCP-Auth-OAuth.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Transport-StreamableHTTP
; Description ...: Streamable HTTP transport UDF for MCP Clients/Servers using WinHttp, conforming to spec 2025-06-18.
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_StreamableHTTP_Connect
; Description ...: Establishes a GET connection to the server's Streamable HTTP endpoint.
; Syntax.........: _MCP_Transport_StreamableHTTP_Connect($sUrl)
; Parameters ....: $sUrl - The absolute URL of the Streamable HTTP/SSE endpoint.
; Return values .: Map containing connection handles, session ID, and buffers on success. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_StreamableHTTP_Connect($sUrl, $mAuth = 0)
    Local $mSession[]
    $mSession["url"] = $sUrl
    $mSession["hSession"] = 0
    $mSession["hConnect"] = 0
    $mSession["hRequest"] = 0
    $mSession["buffer"] = ""
    $mSession["post_url"] = $sUrl ; Default POST URL is the same single endpoint
    $mSession["session_id"] = ""
    $mSession["protocol_version"] = $MCP_PROTOCOL_VERSION_LATEST ; default latest
    $mSession["connected"] = False
    Local $aIncoming[0]
    $mSession["incoming_queue"] = $aIncoming

    ; Copy auth map by-value to prevent ByRef side effects in nested structures
    Local $mAuthCopy[]
    If IsMap($mAuth) Then
        $mAuthCopy["mode"] = MapExists($mAuth, "mode") ? $mAuth["mode"] : ""
        $mAuthCopy["token"] = MapExists($mAuth, "token") ? $mAuth["token"] : ""
    EndIf
    $mSession["auth"] = $mAuthCopy
    $mSession["auth_last_error"] = ""

    ; Crack URL to resolve host, port, path
    Local $aUrl = _WinHttpCrackUrl($sUrl)
    If @error Then Return SetError(1, 0, 0)

    Local $sHost = $aUrl[2]
    Local $iPort = $aUrl[3]
    Local $sPath = $aUrl[6] & $aUrl[7]
    Local $sScheme = $aUrl[0]
    
    Local $bSecure = False
    If StringLower($sScheme) == "https" Then $bSecure = True

    ; Open WinHttp Session
    Local $hSession = _WinHttpOpen("AutoIt_MCP_Client/1.0")
    If @error Then Return SetError(2, @error, 0)
    $mSession["hSession"] = $hSession

    ; Connect to Host
    Local $hConnect = _WinHttpConnect($hSession, $sHost, $iPort)
    If @error Then
        _MCP_Transport_StreamableHTTP_Close($mSession)
        Return SetError(2, @error, 0)
    EndIf
    $mSession["hConnect"] = $hConnect
    $mSession["connected"] = True
    $mSession["is_secure"] = $bSecure
    $mSession["path"] = $sPath

    _MCP_Log_Runtime("Streamable HTTP session initialized for " & $sUrl)
    Return $mSession
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_StreamableHTTP_Read
; Description ...: Polls and reads incoming data from the SSE stream, extracting the next complete message.
; Syntax.........: _MCP_Transport_StreamableHTTP_Read(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] SSE session Map created by _MCP_Transport_StreamableHTTP_Connect.
; Return values .: Next complete JSON-RPC message string on success, empty string if incomplete. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_StreamableHTTP_Read(ByRef $mSession)
    If Not IsMap($mSession) Then Return SetError(1, 0, "")

    Local $sMsg = ""
    Local $aQueue = $mSession["incoming_queue"]
    If UBound($aQueue) > 0 Then
        $sMsg = $aQueue[0]
        Local $aNewQueue[UBound($aQueue) - 1]
        For $i = 1 To UBound($aQueue) - 1
            $aNewQueue[$i - 1] = $aQueue[$i]
        Next
        $mSession["incoming_queue"] = $aNewQueue
        _MCP_Log_Stdin($sMsg & @CRLF)
        Return $sMsg
    EndIf

    ; 2. If we don't have a background GET request handle, return empty
    If Not MapExists($mSession, "hRequest") Or $mSession["hRequest"] == 0 Then Return ""

    ; 3. Otherwise, poll the GET request handle
    Local $hRequest = $mSession["hRequest"]
    Local $bAvailOk = _WinHttpQueryDataAvailable($hRequest)
    If @error Then Return SetError(2, @error, "")
    Local $iAvailBytes = @extended

    If Not $bAvailOk Or $iAvailBytes <= 0 Then Return ""

    Local $iReadNow = $iAvailBytes
    If $iReadNow > 16384 Then $iReadNow = 16384
    
    Local $bChunk = _WinHttpReadData($hRequest, 2, $iReadNow)
    If @error Then Return SetError(2, @error, "")
    If BinaryLen($bChunk) = 0 Then Return ""

    $mSession["buffer"] &= _MCP_SanitizeUTF8(BinaryToString($bChunk, 4))

    ; Parse SSE lines
    Local $sStreamBuffer = $mSession["buffer"]
    Local $sCurrentEvent = "message"

    While StringInStr($sStreamBuffer, @LF)
        Local $iBreak = StringInStr($sStreamBuffer, @LF)
        Local $sLine = StringLeft($sStreamBuffer, $iBreak - 1)
        $sStreamBuffer = StringTrimLeft($sStreamBuffer, $iBreak)

        $sLine = StringStripWS($sLine, 3)
        If $sLine == "" Or StringLeft($sLine, 1) == ":" Then ContinueLoop

        If StringInStr($sLine, "event:") == 1 Then
            $sCurrentEvent = StringStripWS(StringTrimLeft($sLine, 6), 3)
            ContinueLoop
        EndIf

        If StringInStr($sLine, "data:") == 1 Then
            Local $sData = StringStripWS(StringTrimLeft($sLine, 5), 3)
            If $sCurrentEvent == "endpoint" Or $sCurrentEvent == "connect" Then
                Local $sResolved = _MCP_Transport_StreamableHTTP_ResolvePostUrl($mSession["url"], $sData)
                If @error Then
                    $mSession["error"] = "Same-Origin policy violation"
                    $mSession["post_url"] = ""
                    Return SetError(4, 0, "")
                EndIf
                $mSession["post_url"] = $sResolved
                _MCP_Log_Runtime("Streamable HTTP endpoint registered post URL: " & $mSession["post_url"])
                $sCurrentEvent = "message"
                ContinueLoop
            EndIf

            If $sCurrentEvent == "message" Then
                ; Queue the message
                Local $aQ = $mSession["incoming_queue"]
                Local $iSize = UBound($aQ)
                ReDim $aQ[$iSize + 1]
                $aQ[$iSize] = $sData
                $mSession["incoming_queue"] = $aQ
                $sCurrentEvent = "message"
            EndIf
        EndIf
    WEnd

    $mSession["buffer"] = $sStreamBuffer

    ; If we now have items in the queue, dequeue the first one
    $aQueue = $mSession["incoming_queue"]
    If UBound($aQueue) > 0 Then
        $sMsg = $aQueue[0]
        Local $aNewQueue[UBound($aQueue) - 1]
        For $i = 1 To UBound($aQueue) - 1
            $aNewQueue[$i - 1] = $aQueue[$i]
        Next
        $mSession["incoming_queue"] = $aNewQueue
        _MCP_Log_Stdin($sMsg & @CRLF)
        Return $sMsg
    EndIf

    Return ""
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_StreamableHTTP_Write
; Description ...: Sends a JSON-RPC message payload to the server's POST endpoint, including Mcp-Session-Id.
; Syntax.........: _MCP_Transport_StreamableHTTP_Write($mSession, $sPayload)
; Parameters ....: $mSession - Streamable HTTP session Map.
;                  $sPayload  - JSON message payload string.
; Return values .: True on success, False on failure. Sets @error on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_StreamableHTTP_Write(ByRef $mSession, $sPayload)
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, False)
    
    If MapExists($mSession, "error") And $mSession["error"] == "Same-Origin policy violation" Then
        Return SetError(4, 0, False)
    EndIf
    
    Local $sPostUrl = $mSession["post_url"]
    If $sPostUrl == "" Then Return SetError(2, 0, False)

    Local $mAuthLocal = 0
    Local $sSanitizedError = ""
    Local $sAuthHeader = ""
    Local $iErr = 0

    Local $aUrl = _WinHttpCrackUrl($sPostUrl)
    If @error Then Return SetError(3, @error, False)

    Local $sPath = $aUrl[6] & $aUrl[7]
    Local $sScheme = $aUrl[0]
    Local $bSecure = (StringLower($sScheme) == "https")

    Local $hConnect = $mSession["hConnect"]
    Local $iFlags = 0
    If $bSecure Then $iFlags = $WINHTTP_FLAG_SECURE

    ; Open request using persistent hConnect
    Local $hPostRequest = _WinHttpOpenRequest($hConnect, "POST", $sPath, Default, Default, Default, $iFlags)
    If @error Then Return SetError(3, @error, False)

    ; Add standard headers
    _WinHttpAddRequestHeaders($hPostRequest, "Content-Type: application/json" & @CRLF)
    _WinHttpAddRequestHeaders($hPostRequest, "Accept: application/json, text/event-stream" & @CRLF)

    ; Add Mcp-Session-Id if present
    If MapExists($mSession, "session_id") And $mSession["session_id"] <> "" Then
        _WinHttpAddRequestHeaders($hPostRequest, "Mcp-Session-Id: " & $mSession["session_id"] & @CRLF)
    EndIf

    ; Add MCP-Protocol-Version header (use negotiated protocol version if present, else fallback)
    Local $sProtoVersion = $MCP_PROTOCOL_VERSION_LATEST
    If MapExists($mSession, "negotiated_protocol_version") And $mSession["negotiated_protocol_version"] <> "" Then
        $sProtoVersion = $mSession["negotiated_protocol_version"]
    ElseIf MapExists($mSession, "protocol_version") And $mSession["protocol_version"] <> "" Then
        $sProtoVersion = $mSession["protocol_version"]
    EndIf
    _WinHttpAddRequestHeaders($hPostRequest, "MCP-Protocol-Version: " & $sProtoVersion & @CRLF)

    ; Prepare and inject optional authorization headers for main POST
    $mAuthLocal = $mSession["auth"]
    $sSanitizedError = ""
    $sAuthHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error Then
        $mSession["auth_last_error"] = $sSanitizedError
        _WinHttpCloseHandle($hPostRequest)
        Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, @error, False)
    EndIf
    If $sAuthHeader <> "" Then
        _WinHttpAddRequestHeaders($hPostRequest, $sAuthHeader)
    EndIf

    Local $bPayload = StringToBinary($sPayload, 4) ; UTF-8

    ; Send POST Payload
    _WinHttpSendRequest($hPostRequest, Default, $bPayload)
    If @error Then
        _WinHttpCloseHandle($hPostRequest)
        Return SetError(3, @error, False)
    EndIf

    _WinHttpReceiveResponse($hPostRequest)
    Local $sStatus = Int(_WinHttpQueryHeaders($hPostRequest, $WINHTTP_QUERY_STATUS_CODE))
    
    If $sStatus == 401 Or $sStatus == 403 Then
        $iErr = __MCP_Transport_StreamableHTTP_HandleAuthError($mSession, $hPostRequest, $sStatus)
        _WinHttpCloseHandle($hPostRequest)
        Return SetError($iErr, $sStatus, False)
    EndIf

    Local $sContentType = ""
    Local $sBody = ""

    ; Check for fallback if status is 404 or 405 AND we don't have session_id yet
    If ($sStatus == 404 Or $sStatus == 405) And ($mSession["session_id"] == "") Then
        _MCP_Log_Runtime("POST returned " & $sStatus & ". Retrying legacy GET SSE fallback...")
        _WinHttpCloseHandle($hPostRequest)

        ; Try legacy GET
        Local $hGetRequest = _WinHttpOpenRequest($hConnect, "GET", $mSession["path"], Default, Default, Default, $iFlags)
        If Not @error Then
            _WinHttpAddRequestHeaders($hGetRequest, "Accept: text/event-stream" & @CRLF)
            _WinHttpAddRequestHeaders($hGetRequest, "MCP-Protocol-Version: " & $sProtoVersion & @CRLF)

            ; Prepare and inject optional authorization headers for legacy GET
            $mAuthLocal = $mSession["auth"]
            $sSanitizedError = ""
            $sAuthHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
            If @error Then
                $mSession["auth_last_error"] = $sSanitizedError
                _WinHttpCloseHandle($hGetRequest)
                Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, @error, False)
            EndIf
            If $sAuthHeader <> "" Then
                _WinHttpAddRequestHeaders($hGetRequest, $sAuthHeader)
            Endif

            _WinHttpSendRequest($hGetRequest)
            If Not @error Then
                _WinHttpReceiveResponse($hGetRequest)
                Local $sGetStatus = Int(_WinHttpQueryHeaders($hGetRequest, $WINHTTP_QUERY_STATUS_CODE))
                
                If $sGetStatus == 401 Or $sGetStatus == 403 Then
                    $iErr = __MCP_Transport_StreamableHTTP_HandleAuthError($mSession, $hGetRequest, $sGetStatus)
                    _WinHttpCloseHandle($hGetRequest)
                    Return SetError($iErr, $sGetStatus, False)
                EndIf

                If $sGetStatus == 200 Then
                    ; Establish GET SSE stream
                    $mSession["hRequest"] = $hGetRequest
                    __MCP_Transport_StreamableHTTP_UpdateHeaders($mSession, $hGetRequest)
                    
                    ; Wait up to 2 seconds for endpoint event to populate post_url
                    Local $hTimer = TimerInit()
                    While TimerDiff($hTimer) < 2000 And $mSession["post_url"] == $mSession["url"]
                        _MCP_Transport_StreamableHTTP_Read($mSession)
                        Sleep(50)
                    WEnd
                    
                    _MCP_Log_Runtime("Legacy fallback established. Resolved post_url: " & $mSession["post_url"])
                    
                    ; Retry the POST request using the resolved URL
                    Local $sNewPostUrl = $mSession["post_url"]
                    Local $aNewUrl = _WinHttpCrackUrl($sNewPostUrl)
                    If Not @error Then
                        Local $sNewPath = $aNewUrl[6] & $aNewUrl[7]
                        Local $hNewPostReq = _WinHttpOpenRequest($hConnect, "POST", $sNewPath, Default, Default, Default, $iFlags)
                        If Not @error Then
                            _WinHttpAddRequestHeaders($hNewPostReq, "Content-Type: application/json" & @CRLF)
                            _WinHttpAddRequestHeaders($hNewPostReq, "Accept: application/json, text/event-stream" & @CRLF)
                            If $mSession["session_id"] <> "" Then
                                _WinHttpAddRequestHeaders($hNewPostReq, "Mcp-Session-Id: " & $mSession["session_id"] & @CRLF)
                            EndIf
                            _WinHttpAddRequestHeaders($hNewPostReq, "MCP-Protocol-Version: " & $sProtoVersion & @CRLF)

                            ; Prepare and inject optional authorization headers for retry POST
                            $mAuthLocal = $mSession["auth"]
                            $sSanitizedError = ""
                            $sAuthHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
                            If @error Then
                                $mSession["auth_last_error"] = $sSanitizedError
                                _WinHttpCloseHandle($hNewPostReq)
                                Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, @error, False)
                            EndIf
                            If $sAuthHeader <> "" Then
                                _WinHttpAddRequestHeaders($hNewPostReq, $sAuthHeader)
                            Endif

                            _WinHttpSendRequest($hNewPostReq, Default, $bPayload)
                            If Not @error Then
                                _WinHttpReceiveResponse($hNewPostReq)
                                Local $sNewStatus = Int(_WinHttpQueryHeaders($hNewPostReq, $WINHTTP_QUERY_STATUS_CODE))
                                
                                If $sNewStatus == 401 Or $sNewStatus == 403 Then
                                    $iErr = __MCP_Transport_StreamableHTTP_HandleAuthError($mSession, $hNewPostReq, $sNewStatus)
                                    _WinHttpCloseHandle($hNewPostReq)
                                    Return SetError($iErr, $sNewStatus, False)
                                EndIf

                                __MCP_Transport_StreamableHTTP_UpdateHeaders($mSession, $hNewPostReq)
                                $sContentType = _WinHttpQueryHeaders($hNewPostReq, $WINHTTP_QUERY_CONTENT_TYPE)
                                
                                ; Read and queue body if needed
                                If $sNewStatus == 200 Then
                                    $sBody = __MCP_Transport_StreamableHTTP_ReadBody($hNewPostReq)
                                    __MCP_Transport_StreamableHTTP_Enqueue($mSession, $sBody, $sContentType)
                                EndIf
                                _WinHttpCloseHandle($hNewPostReq)
                                _MCP_Log_Stdout($sPayload & @CRLF)
                                Return True
                            EndIf
                            _WinHttpCloseHandle($hNewPostReq)
                        EndIf
                    EndIf
                EndIf
            EndIf
            _WinHttpCloseHandle($hGetRequest)
        EndIf
        
        Return SetError(3, $sStatus, False)
    EndIf

    If $sStatus >= 200 And $sStatus < 300 Then
        __MCP_Transport_StreamableHTTP_UpdateHeaders($mSession, $hPostRequest)
        $sContentType = _WinHttpQueryHeaders($hPostRequest, $WINHTTP_QUERY_CONTENT_TYPE)
        
        If $sStatus == 200 Then
            $sBody = __MCP_Transport_StreamableHTTP_ReadBody($hPostRequest)
            __MCP_Transport_StreamableHTTP_Enqueue($mSession, $sBody, $sContentType)
        EndIf
        
        _WinHttpCloseHandle($hPostRequest)
        _MCP_Log_Stdout($sPayload & @CRLF)
        Return True
    EndIf

    _WinHttpCloseHandle($hPostRequest)
    Return SetError(3, $sStatus, False)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_StreamableHTTP_ResolvePostUrl
; Description ...: Helper to resolve a relative POST path against the base Streamable HTTP URL.
; Syntax.........: _MCP_Transport_StreamableHTTP_ResolvePostUrl($sBaseUrl, $sPostPath)
; Parameters ....: $sBaseUrl  - The active base URL.
;                  $sPostPath - The target post URL/path.
; Return values .: Resolved absolute POST URL string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_StreamableHTTP_ResolvePostUrl($sBaseUrl, $sPostPath)
    If StringInStr($sPostPath, "http://") == 1 Or StringInStr($sPostPath, "https://") == 1 Then
        If Not _MCP_IsSameOrigin($sBaseUrl, $sPostPath) Then
            _MCP_Log_Runtime("ERROR: Same-Origin policy violation. Blocked redirect from " & $sBaseUrl & " to " & $sPostPath)
            Return SetError(1, 0, "")
        EndIf
        Return $sPostPath
    EndIf

    Local $aUrl = _WinHttpCrackUrl($sBaseUrl)
    If @error Then Return $sPostPath

    Local $sScheme = $aUrl[0]
    Local $sHost = $aUrl[2]
    Local $iPort = $aUrl[3]

    Local $sResolved = $sScheme & "://" & $sHost
    If ($sScheme == "http" And $iPort <> 80) Or ($sScheme == "https" And $iPort <> 443) Then
        $sResolved &= ":" & $iPort
    EndIf

    If StringLeft($sPostPath, 1) <> "/" Then
        $sResolved &= "/"
    EndIf

    Return $sResolved & $sPostPath
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_StreamableHTTP_Close
; Description ...: Closes connection handles and releases the active Streamable HTTP session.
; Syntax.........: _MCP_Transport_StreamableHTTP_Close(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] Session Map.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_StreamableHTTP_Close(ByRef $mSession)
    If Not IsMap($mSession) Then Return True

    If MapExists($mSession, "hRequest") And $mSession["hRequest"] Then
        _WinHttpCloseHandle($mSession["hRequest"])
        $mSession["hRequest"] = 0
    EndIf
    If MapExists($mSession, "hConnect") And $mSession["hConnect"] Then
        _WinHttpCloseHandle($mSession["hConnect"])
        $mSession["hConnect"] = 0
    EndIf
    If MapExists($mSession, "hSession") And $mSession["hSession"] Then
        _WinHttpCloseHandle($mSession["hSession"])
        $mSession["hSession"] = 0
    EndIf

    $mSession["connected"] = False
    _MCP_Log_Runtime("Streamable HTTP connection closed.")
    Return True
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Transport_StreamableHTTP_UpdateHeaders
; Description ...: Updates Mcp-Session-Id and MCP-Protocol-Version headers from response.
; Syntax.........: __MCP_Transport_StreamableHTTP_UpdateHeaders(ByRef $mSession, $hReq)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Transport_StreamableHTTP_UpdateHeaders(ByRef $mSession, $hReq)
    Local $sSessionId = ""
    Local $sNegotiatedVersion = ""
    Local $sAllHeaders = _WinHttpQueryHeaders($hReq, $WINHTTP_QUERY_RAW_HEADERS_CRLF)
    If Not @error Then
        Local $aHeadersLines = StringSplit($sAllHeaders, @CRLF, 1)
        For $i = 1 To $aHeadersLines[0]
            Local $sHeaderLine = $aHeadersLines[$i]
            If StringInStr($sHeaderLine, "Mcp-Session-Id:") == 1 Then
                $sSessionId = StringStripWS(StringTrimLeft($sHeaderLine, 15), 3)
            ElseIf StringInStr($sHeaderLine, "MCP-Protocol-Version:") == 1 Then
                $sNegotiatedVersion = StringStripWS(StringTrimLeft($sHeaderLine, 21), 3)
            Endif
        Next
    EndIf

    If $sSessionId <> "" Then $mSession["session_id"] = $sSessionId
    If $sNegotiatedVersion <> "" Then $mSession["protocol_version"] = $sNegotiatedVersion
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Transport_StreamableHTTP_ReadBody
; Description ...: Reads the entire response body from request handle.
; Syntax.........: __MCP_Transport_StreamableHTTP_ReadBody($hReq)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Transport_StreamableHTTP_ReadBody($hReq)
    Local $sBody = ""
    Local $iAvailBytes = 0
    Local $bChunk = Binary("")
    While True
        _WinHttpQueryDataAvailable($hReq)
        If @error Then ExitLoop
        $iAvailBytes = @extended
        If $iAvailBytes <= 0 Then ExitLoop

        $bChunk = _WinHttpReadData($hReq, 2, $iAvailBytes)
        If @error Then ExitLoop
        If BinaryLen($bChunk) = 0 Then ExitLoop

        $sBody &= _MCP_SanitizeUTF8(BinaryToString($bChunk, 4))
    WEnd
    Return $sBody
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Transport_StreamableHTTP_Enqueue
; Description ...: Parses body according to content type and enqueues to message pump queue.
; Syntax.........: __MCP_Transport_StreamableHTTP_Enqueue(ByRef $mSession, $sBody, $sContentType)
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Transport_StreamableHTTP_Enqueue(ByRef $mSession, $sBody, $sContentType)
    If $sBody == "" Then Return

    Local $aQ
    Local $iSize

    If StringInStr($sContentType, "application/json") Then
        $aQ = $mSession["incoming_queue"]
        $iSize = UBound($aQ)
        ReDim $aQ[$iSize + 1]
        $aQ[$iSize] = $sBody
        $mSession["incoming_queue"] = $aQ
    ElseIf StringInStr($sContentType, "text/event-stream") Then
        Local $sCurrentEvent = "message"
        Local $sStreamBuffer = $sBody
        While StringInStr($sStreamBuffer, @LF)
            Local $iBreak = StringInStr($sStreamBuffer, @LF)
            Local $sLine = StringLeft($sStreamBuffer, $iBreak - 1)
            $sStreamBuffer = StringTrimLeft($sStreamBuffer, $iBreak)

            $sLine = StringStripWS($sLine, 3)
            If $sLine == "" Or StringLeft($sLine, 1) == ":" Then ContinueLoop

            If StringInStr($sLine, "event:") == 1 Then
                $sCurrentEvent = StringStripWS(StringTrimLeft($sLine, 6), 3)
                ContinueLoop
            EndIf

            If StringInStr($sLine, "data:") == 1 Then
                Local $sData = StringStripWS(StringTrimLeft($sLine, 5), 3)
                If $sCurrentEvent == "endpoint" Or $sCurrentEvent == "connect" Then
                    Local $sResolved = _MCP_Transport_StreamableHTTP_ResolvePostUrl($mSession["url"], $sData)
                    If @error Then
                        $mSession["error"] = "Same-Origin policy violation"
                        $mSession["post_url"] = ""
                        Return SetError(4, 0, "")
                    EndIf
                    $mSession["post_url"] = $sResolved
                    $sCurrentEvent = "message"
                    ContinueLoop
                EndIf

                If $sCurrentEvent == "message" Then
                    $aQ = $mSession["incoming_queue"]
                    $iSize = UBound($aQ)
                    ReDim $aQ[$iSize + 1]
                    $aQ[$iSize] = $sData
                    $mSession["incoming_queue"] = $aQ
                    $sCurrentEvent = "message"
                EndIf
            EndIf
        WEnd
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: __MCP_Transport_StreamableHTTP_HandleAuthError
; Description ...: Private helper to parse WWW-Authenticate, sanitize it, and determine the error code.
; Parameters ....: $mSession - SSE/Streamable HTTP session Map.
;                  $hReq     - Request handle to read headers from.
;                  $iStatus  - HTTP response status (401 or 403).
; Return values .: Named error constant.
; Author ........: Harald Frank
; ===============================================================================================================================
Func __MCP_Transport_StreamableHTTP_HandleAuthError(ByRef $mSession, $hReq, $iStatus)
    Local $sRawHeaders = _WinHttpQueryHeaders($hReq, $WINHTTP_QUERY_RAW_HEADERS_CRLF)
    Local $sWwwAuth = ""
    Local $aLines = StringSplit($sRawHeaders, @CRLF, 1)
    For $i = 1 To $aLines[0]
        Local $iColon = StringInStr($aLines[$i], ":")
        If $iColon > 0 Then
            Local $sKey = StringStripWS(StringLeft($aLines[$i], $iColon - 1), 3)
            If StringCompare($sKey, "www-authenticate", 0) == 0 Then
                $sWwwAuth = StringStripWS(StringMid($aLines[$i], $iColon + 1), 3)
                ExitLoop
            EndIf
        EndIf
    Next
    If $sWwwAuth == "" Then
        $sWwwAuth = "HTTP " & $iStatus & " Unauthorized"
    EndIf
    $mSession["auth_last_error"] = _MCP_RedactSecrets($sWwwAuth)
    Local $iErr = ($iStatus == 401) ? $MCP_CLIENT_ERR_AUTH_REQUIRED : $MCP_CLIENT_ERR_AUTH_FORBIDDEN
    Return $iErr
EndFunc

