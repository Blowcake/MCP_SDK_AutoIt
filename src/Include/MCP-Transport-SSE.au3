#include-once
#include "WinHttp.au3"
#include "MCP-Core.au3"
#include "MCP-Logging.au3"
#include "MCP-Auth-OAuth.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Transport-SSE
; Description ...: Server-Sent Events (SSE) HTTP transport UDF for MCP Clients using WinHttp.
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_SSE_Connect
; Description ...: Establishes a GET connection to the server's SSE event stream endpoint.
; Syntax.........: _MCP_Transport_SSE_Connect($sUrl)
; Parameters ....: $sUrl - The absolute URL of the SSE endpoint (e.g. "http://localhost:3000/sse").
; Return values .: Map containing connection handles and buffers on success. Sets @error on failure:
;                  |@error = 1 - Invalid URL format
;                  |@error = 2 - WinHttp connection failed
;                  |@error = 3 - Request initialization failed
;                  |@error = 4 - Send request failed
;                  |@error = 5 - Receive response failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_SSE_Connect($sUrl, $mAuth = 0)
    Local $mSession[]
    $mSession["url"] = $sUrl
    $mSession["hSession"] = 0
    $mSession["hConnect"] = 0
    $mSession["hRequest"] = 0
    $mSession["buffer"] = ""
    $mSession["post_url"] = ""
    $mSession["connected"] = False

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
        _MCP_Transport_SSE_Close($mSession)
        Return SetError(2, @error, 0)
    EndIf
    $mSession["hConnect"] = $hConnect

    ; Open GET request to SSE stream
    Local $iFlags = 0
    If $bSecure Then $iFlags = $WINHTTP_FLAG_SECURE
    Local $hRequest = _WinHttpOpenRequest($hConnect, "GET", $sPath, Default, Default, Default, $iFlags)
    If @error Then
        _MCP_Transport_SSE_Close($mSession)
        Return SetError(3, @error, 0)
    EndIf
    $mSession["hRequest"] = $hRequest

    ; Add accept headers for event-stream
    _WinHttpAddRequestHeaders($hRequest, "Accept: text/event-stream" & @CRLF)

    ; Prepare and inject optional authorization headers
    Local $mAuthLocal = $mSession["auth"]
    Local $sSanitizedError = ""
    Local $sAuthHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error Then
        $mSession["auth_last_error"] = $sSanitizedError
        _MCP_Transport_SSE_Close($mSession)
        Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, @error, 0)
    EndIf
    If $sAuthHeader <> "" Then
        _WinHttpAddRequestHeaders($hRequest, $sAuthHeader)
    EndIf

    ; Send Request
    _WinHttpSendRequest($hRequest)
    If @error Then
        _MCP_Transport_SSE_Close($mSession)
        Return SetError(4, @error, 0)
    EndIf

    ; Receive Response
    _WinHttpReceiveResponse($hRequest)
    If @error Then
        _MCP_Transport_SSE_Close($mSession)
        Return SetError(5, @error, 0)
    EndIf

    ; Check HTTP status code
    Local $sStatus = _WinHttpQueryHeaders($hRequest, $WINHTTP_QUERY_STATUS_CODE)
    Local $iStatus = Int($sStatus)
    
    If $iStatus == 401 Or $iStatus == 403 Then
        Local $sRawHeaders = _WinHttpQueryHeaders($hRequest, $WINHTTP_QUERY_RAW_HEADERS_CRLF)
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
        _MCP_Transport_SSE_Close($mSession)
        Local $iErr = ($iStatus == 401) ? $MCP_CLIENT_ERR_AUTH_REQUIRED : $MCP_CLIENT_ERR_AUTH_FORBIDDEN
        Return SetError($iErr, $iStatus, 0)
    EndIf

    If $iStatus <> 200 Then
        _MCP_Transport_SSE_Close($mSession)
        Return SetError(5, $iStatus, 0)
    EndIf

    $mSession["connected"] = True
    _MCP_Log_Runtime("SSE connection established to " & $sUrl)
    Return $mSession
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_SSE_Read
; Description ...: Polls and reads incoming data from the SSE request stream, extracting the next complete message.
; Syntax.........: _MCP_Transport_SSE_Read(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] SSE session Map created by _MCP_Transport_SSE_Connect.
; Return values .: Next complete JSON-RPC message string on success, empty string if incomplete. Sets @error on failure:
;                  |@error = 1 - Invalid or inactive session
;                  |@error = 2 - Stream reading failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_SSE_Read(ByRef $mSession)
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, "")

    Local $hRequest = $mSession["hRequest"]

    ; Check if data is available (non-blocking)
    Local $bAvailOk = _WinHttpQueryDataAvailable($hRequest)
    If @error Then Return SetError(2, @error, "")
    Local $iAvailBytes = @extended

    If Not $bAvailOk Or $iAvailBytes <= 0 Then Return "" ; No data available at this time

    ; Read available bytes in binary mode
    Local $iReadNow = $iAvailBytes
    If $iReadNow > 16384 Then $iReadNow = 16384 ; Cap chunk read size
    
    Local $bChunk = _WinHttpReadData($hRequest, 2, $iReadNow) ; 2 = binary mode
    If @error Then Return SetError(2, @error, "")

    If BinaryLen($bChunk) = 0 Then Return ""

    $mSession["buffer"] &= _MCP_SanitizeUTF8(BinaryToString($bChunk, 4)) ; Convert UTF-8 binary

    ; Parse SSE lines from buffer
    Local $sStreamBuffer = $mSession["buffer"]
    Local $sMessagePayload = ""
    Local $sCurrentEvent = "message" ; Default event type in SSE

    While StringInStr($sStreamBuffer, @LF)
        Local $iBreak = StringInStr($sStreamBuffer, @LF)
        Local $sLine = StringLeft($sStreamBuffer, $iBreak - 1)
        $sStreamBuffer = StringTrimLeft($sStreamBuffer, $iBreak)

        $sLine = StringStripWS($sLine, 3)
        If $sLine == "" Or StringLeft($sLine, 1) == ":" Then ContinueLoop ; Skip empty/comment lines

        ; Handle event tag
        If StringInStr($sLine, "event:") == 1 Then
            $sCurrentEvent = StringStripWS(StringTrimLeft($sLine, 6), 3)
            ContinueLoop
        EndIf

        ; Handle data tag
        If StringInStr($sLine, "data:") == 1 Then
            Local $sData = StringStripWS(StringTrimLeft($sLine, 5), 3)
            
            ; Standard MCP SSE connection endpoint registration
            If $sCurrentEvent == "endpoint" Or $sCurrentEvent == "connect" Then
                 Local $sResolved = _MCP_Transport_SSE_ResolvePostUrl($mSession["url"], $sData)
                 If @error Then
                     $mSession["error"] = "Same-Origin policy violation"
                     $mSession["post_url"] = ""
                     Return SetError(4, 0, "")
                 EndIf
                 $mSession["post_url"] = $sResolved
                 _MCP_Log_Runtime("SSE endpoint registered post URL: " & $mSession["post_url"])
                 $sCurrentEvent = "message" ; Reset event
                 ContinueLoop
            EndIf

            If $sCurrentEvent == "message" Then
                $sMessagePayload = $sData
                $sCurrentEvent = "message" ; Reset event
                ExitLoop ; Complete message found
            EndIf
        EndIf
    WEnd

    $mSession["buffer"] = $sStreamBuffer
    
    If $sMessagePayload <> "" Then
        _MCP_Log_Stdin($sMessagePayload & @CRLF)
    EndIf

    Return $sMessagePayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_SSE_Write
; Description ...: Sends a JSON-RPC message payload to the server's POST endpoint.
; Syntax.........: _MCP_Transport_SSE_Write($mSession, $sPayload)
; Parameters ....: $mSession - SSE session Map.
;                  $sPayload  - JSON message payload string.
; Return values .: True on success, False on failure. Sets @error on failure:
;                  |@error = 1 - Invalid or inactive session
;                  |@error = 2 - No registered POST endpoint
;                  |@error = 3 - Post request failed
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_SSE_Write(ByRef $mSession, $sPayload)
    If Not IsMap($mSession) Or Not $mSession["connected"] Then Return SetError(1, 0, False)
    
    If MapExists($mSession, "error") And $mSession["error"] == "Same-Origin policy violation" Then
        Return SetError(4, 0, False)
    EndIf
    
    Local $sPostUrl = $mSession["post_url"]
    If $sPostUrl == "" Then Return SetError(2, 0, False)

    Local $aUrl = _WinHttpCrackUrl($sPostUrl)
    If @error Then Return SetError(3, @error, False)

    Local $sHost = $aUrl[2]
    Local $iPort = $aUrl[3]
    Local $sPath = $aUrl[6] & $aUrl[7]
    Local $sScheme = $aUrl[0]
    Local $bSecure = (StringLower($sScheme) == "https")

    ; Spawn a transient POST request session
    Local $hPostSession = _WinHttpOpen("AutoIt_MCP_Client/1.0")
    If @error Then Return SetError(3, @error, False)

    Local $hPostConnect = _WinHttpConnect($hPostSession, $sHost, $iPort)
    If @error Then
        _WinHttpCloseHandle($hPostSession)
        Return SetError(3, @error, False)
    EndIf

    Local $iFlags = 0
    If $bSecure Then $iFlags = $WINHTTP_FLAG_SECURE
    Local $hPostRequest = _WinHttpOpenRequest($hPostConnect, "POST", $sPath, Default, Default, Default, $iFlags)
    If @error Then
        _WinHttpCloseHandle($hPostConnect)
        _WinHttpCloseHandle($hPostSession)
        Return SetError(3, @error, False)
    EndIf

    ; Add content type header
    _WinHttpAddRequestHeaders($hPostRequest, "Content-Type: application/json" & @CRLF)

    ; Prepare and inject optional authorization headers
    Local $mAuthLocal = $mSession["auth"]
    Local $sSanitizedError = ""
    Local $sAuthHeader = _MCP_Auth_PrepareRequestHeaders($mAuthLocal, $sSanitizedError)
    If @error Then
        $mSession["auth_last_error"] = $sSanitizedError
        _WinHttpCloseHandle($hPostRequest)
        _WinHttpCloseHandle($hPostConnect)
        _WinHttpCloseHandle($hPostSession)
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
        _WinHttpCloseHandle($hPostConnect)
        _WinHttpCloseHandle($hPostSession)
        Return SetError(3, @error, False)
    EndIf

    _WinHttpReceiveResponse($hPostRequest)
    Local $sStatus = _WinHttpQueryHeaders($hPostRequest, $WINHTTP_QUERY_STATUS_CODE)
    Local $iStatus = Int($sStatus)

    If $iStatus == 401 Or $iStatus == 403 Then
        Local $sRawHeaders = _WinHttpQueryHeaders($hPostRequest, $WINHTTP_QUERY_RAW_HEADERS_CRLF)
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
        _WinHttpCloseHandle($hPostRequest)
        _WinHttpCloseHandle($hPostConnect)
        _WinHttpCloseHandle($hPostSession)
        Local $iErr = ($iStatus == 401) ? $MCP_CLIENT_ERR_AUTH_REQUIRED : $MCP_CLIENT_ERR_AUTH_FORBIDDEN
        Return SetError($iErr, $iStatus, False)
    EndIf

    _WinHttpCloseHandle($hPostRequest)
    _WinHttpCloseHandle($hPostConnect)
    _WinHttpCloseHandle($hPostSession)

    If $iStatus < 200 Or $iStatus >= 300 Then
        Return SetError(3, $iStatus, False)
    EndIf

    _MCP_Log_Stdout($sPayload & @CRLF)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Transport_SSE_ResolvePostUrl
; Description ...: Helper to resolve a relative POST path against the base SSE stream URL.
; Syntax.........: _MCP_Transport_SSE_ResolvePostUrl($sBaseUrl, $sPostPath)
; Parameters ....: $sBaseUrl  - The active base SSE URL.
;                  $sPostPath - The target post URL/path received from the server.
; Return values .: Resolved absolute POST URL string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_SSE_ResolvePostUrl($sBaseUrl, $sPostPath)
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
; Name...........: _MCP_Transport_SSE_Close
; Description ...: Closes connection handles and releases the active SSE session.
; Syntax.........: _MCP_Transport_SSE_Close(ByRef $mSession)
; Parameters ....: $mSession - [ByRef] SSE session Map.
; Return values .: True.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Transport_SSE_Close(ByRef $mSession)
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
    _MCP_Log_Runtime("SSE connection closed.")
    Return True
EndFunc
