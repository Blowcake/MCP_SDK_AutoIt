#include-once
#include "MCP-Constants.au3"

; ===============================================================================================================================
; Title .........: MCP-Auth-OAuth
; Description ...: Optional Client-Side Authentication Adapter for the Model Context Protocol (MCP).
; Author ........: Harald Frank
; Remarks ........: Clean-room implementation for Phase A (Manual Bearer Token).
;                  No external third-party dependencies or code copied from Auth-AutoIt.
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Auth_PrepareRequestHeaders
; Description ...: Validates the auth map and formats the Authorization header for request transmission.
; Syntax.........: _MCP_Auth_PrepareRequestHeaders(ByRef $mAuth, ByRef $sSanitizedError)
; Parameters ....: $mAuth            - Map containing authentication settings (mode, token).
;                  $sSanitizedError  - Output: Sanitized error string on failure.
; Return values .: Formatted HTTP header string (e.g. "Authorization: Bearer ...\r\n") on success,
;                  sets @error and returns empty string on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Auth_PrepareRequestHeaders($mAuth, ByRef $sSanitizedError)
    $sSanitizedError = ""
    If Not IsMap($mAuth) Then Return ""
    
    If Not MapExists($mAuth, "mode") Then
        Return ""
    EndIf
    
    Local $sMode = $mAuth["mode"]
    If $sMode == "" Or $sMode == "none" Then
        Return ""
    EndIf
    
    If $sMode <> "manual_bearer" Then
        $sSanitizedError = "Unsupported auth mode: " & $sMode
        Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, 0, "")
    EndIf
    
    If Not MapExists($mAuth, "token") Then
        $sSanitizedError = "Missing bearer token"
        Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, 0, "")
    EndIf
    
    Local $sToken = StringStripWS($mAuth["token"], 3)
    If Not __MCP_Auth_ValidateBearerToken($sToken) Then
        If $sToken == "" Then
            $sSanitizedError = "Token is empty or only whitespace"
        ElseIf StringLen($sToken) > 2048 Then
            $sSanitizedError = "Token exceeds maximum length of 2048 characters"
        Else
            $sSanitizedError = "Token contains invalid characters (must be RFC 6750 b64token compliant)"
        EndIf
        Return SetError($MCP_CLIENT_ERR_AUTH_CONFIG, 0, "")
    EndIf
    
    Local $sHeader = "Authorization: Bearer " & $sToken & @CRLF
    Return $sHeader
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Auth_IsActive
; Description ...: Checks whether the provided auth map contains an active manual_bearer configuration.
; Parameters ....: $mAuth - Auth configuration map.
; Return values .: True if auth is active, False otherwise.
; ===============================================================================================================================
Func __MCP_Auth_IsActive($mAuth)
    If Not IsMap($mAuth) Then Return False
    If Not MapExists($mAuth, "mode") Or $mAuth["mode"] <> "manual_bearer" Then Return False
    If Not MapExists($mAuth, "token") Then Return False
    Return __MCP_Auth_ValidateBearerToken($mAuth["token"])
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: __MCP_Auth_ValidateBearerToken
; Description ...: Validates that the bearer token is RFC 6750 b64token compliant and under length limits.
; Parameters ....: $vToken - Token value.
; Return values .: True if valid, False otherwise.
; ===============================================================================================================================
Func __MCP_Auth_ValidateBearerToken($vToken)
    Local $sToken = StringStripWS(String($vToken), 3)
    If $sToken == "" Then Return False
    If StringLen($sToken) > 2048 Then Return False
    If Not StringRegExp($sToken, "^[A-Za-z0-9\-\._~\+/]+=*$") Then Return False
    Return True
EndFunc
