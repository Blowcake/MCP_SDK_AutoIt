#include-once
#include "JSON.au3"
#include "MCP-Constants.au3"

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Core
; Description ...: Core JSON-RPC message framing, serialization, and parsing for the Model Context Protocol (MCP).
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_GenerateId
; Description ...: Generates a random numeric ID for JSON-RPC requests.
; Syntax.........: _MCP_Core_GenerateId()
; Return values .: A string representing a random numeric ID between 100000 and 999999.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_GenerateId()
    Return String(Random(100000, 999999, 1))
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_CreateRequest
; Description ...: Formats a JSON-RPC 2.0 request payload.
; Syntax.........: _MCP_Core_CreateRequest($sMethod, $vParams = "", $sId = "")
; Parameters ....: $sMethod - The RPC method name to invoke.
;                  $vParams - Optional parameters (Map, Object, Array, or String).
;                  $sId     - Optional request ID. If empty, a new ID is generated.
; Return values .: Compact JSON string representing the request payload. Sets @error on JSON generation failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_CreateRequest($sMethod, $vParams = "", $sId = "")
    If $sId == "" Then $sId = _MCP_Core_GenerateId()

    Local $mJson[]
    $mJson["jsonrpc"] = "2.0"
    $mJson["id"] = $sId
    $mJson["method"] = $sMethod
    
    If IsMap($vParams) Or IsArray($vParams) Or IsObj($vParams) Then
        $mJson["params"] = $vParams
    ElseIf $vParams <> "" Then
        Local $mParams[]
        $mParams["value"] = $vParams
        $mJson["params"] = $mParams
    EndIf

    Local $sPayload = _JSON_GenerateCompact($mJson)
    If @error Then Return SetError(1, 0, "")
    Return $sPayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_CreateResponse
; Description ...: Formats a JSON-RPC 2.0 success response payload.
; Syntax.........: _MCP_Core_CreateResponse($sId, $vResult)
; Parameters ....: $sId     - The matching request ID.
;                  $vResult - The result payload (Map, Object, Array, or Value).
; Return values .: Compact JSON string representing the success response. Sets @error on JSON generation failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_CreateResponse($sId, $vResult)
    Local $mJson[]
    $mJson["jsonrpc"] = "2.0"
    $mJson["id"] = $sId
    $mJson["result"] = $vResult

    Local $sPayload = _JSON_GenerateCompact($mJson)
    If @error Then Return SetError(1, 0, "")
    Return $sPayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_CreateError
; Description ...: Formats a JSON-RPC 2.0 error response payload.
; Syntax.........: _MCP_Core_CreateError($sId, $iCode, $sMessage[, $vData = ""])
; Parameters ....: $sId      - The matching request ID (can be Null if request parse failed).
;                  $iCode    - Numeric JSON-RPC error code (e.g. $MCP_RPC_ERR_PARSE_ERROR).
;                  $sMessage - Human-readable explanation of the error.
;                  $vData    - Optional detailed error data (Map or Object).
; Return values .: Compact JSON string representing the error response. Sets @error on JSON generation failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_CreateError($sId, $iCode, $sMessage, $vData = "")
    Local $mError[]
    $mError["code"] = Int($iCode)
    $mError["message"] = $sMessage
    If IsMap($vData) Or IsArray($vData) Or IsObj($vData) Then
        $mError["data"] = $vData
    EndIf

    Local $mJson[]
    $mJson["jsonrpc"] = "2.0"
    $mJson["id"] = $sId
    $mJson["error"] = $mError

    Local $sPayload = _JSON_GenerateCompact($mJson)
    If @error Then Return SetError(1, 0, "")
    Return $sPayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_CreateNotification
; Description ...: Formats a JSON-RPC 2.0 notification payload (no ID).
; Syntax.........: _MCP_Core_CreateNotification($sMethod, $vParams = "")
; Parameters ....: $sMethod - The notification method name.
;                  $vParams - Optional parameters (Map, Object, Array, or Value).
; Return values .: Compact JSON string representing the notification. Sets @error on JSON generation failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_CreateNotification($sMethod, $vParams = "")
    Local $mJson[]
    $mJson["jsonrpc"] = "2.0"
    $mJson["method"] = $sMethod
    
    If IsMap($vParams) Or IsArray($vParams) Or IsObj($vParams) Then
        $mJson["params"] = $vParams
    ElseIf $vParams <> "" Then
        Local $mParams[]
        $mParams["value"] = $vParams
        $mJson["params"] = $mParams
    EndIf

    Local $sPayload = _JSON_GenerateCompact($mJson)
    If @error Then Return SetError(1, 0, "")
    Return $sPayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_FrameLSP
; Description ...: Frames a payload with LSP content-length headers.
; Syntax.........: _MCP_Core_FrameLSP($sPayload)
; Parameters ....: $sPayload - The JSON payload string to frame.
; Return values .: Binary string of the complete framed payload (UTF-8).
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_FrameLSP($sPayload)
    ; Append newline to ensure compatibility and end of message delimiter
    Local $sPayloadWithNL = $sPayload & @LF
    Local $bPayload = StringToBinary($sPayloadWithNL, 4) ; 4 = UTF-8
    Local $iLen = BinaryLen($bPayload)
    
    Local $sHeader = "Content-Length: " & $iLen & @CRLF & @CRLF
    Local $bHeader = StringToBinary($sHeader, 4)
    
    Return $bHeader & $bPayload
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_ExtractLSPMessage
; Description ...: Parses a binary buffer for a complete LSP-framed message.
; Syntax.........: _MCP_Core_ExtractLSPMessage(ByRef $bBuffer)
; Parameters ....: $bBuffer - [ByRef] Binary buffer containing stream data. Advanced upon extraction.
; Return values .: String containing the JSON payload, or empty string if incomplete. Sets @error on failure:
;                  |@error = 0 - Message not yet complete or noise discarded
;                  |@error = 1 - Malformed header structure
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_ExtractLSPMessage(ByRef $bBuffer)
    Local $iLen = BinaryLen($bBuffer)
    If $iLen = 0 Then Return ""

    ; Convert to ASCII 1-to-1 mapping for search parsing
    Local $sAscii = BinaryToString($bBuffer, 1)

    ; 1. Locate Content-Length header
    Local $iHeaderStart = StringInStr($sAscii, "Content-Length:")
    If $iHeaderStart = 0 Then
        ; Purge buffer if it grows large without a valid header (noise/garbage)
        If $iLen > 8192 Then
            $bBuffer = Binary("")
        EndIf
        Return ""
    EndIf

    ; Discard any garbage before the header start
    If $iHeaderStart > 1 Then
        $bBuffer = BinaryMid($bBuffer, $iHeaderStart)
        $sAscii = StringMid($sAscii, $iHeaderStart)
    EndIf

    ; 2. Check for double CRLF ending the header block
    Local $iHeaderEnd = StringInStr($sAscii, @CRLF & @CRLF)
    If $iHeaderEnd = 0 Then Return "" ; Incomplete header

    Local $sHeaderPart = StringLeft($sAscii, $iHeaderEnd - 1)
    Local $aMatch = StringRegExp($sHeaderPart, "Content-Length:\s*(\d+)", 1)
    If Not IsArray($aMatch) Then
        ; Discard malformed header to attempt recovery
        $bBuffer = BinaryMid($bBuffer, $iHeaderEnd + 4)
        Return SetError(1, 0, "")
    EndIf

    Local $iContentLen = Int($aMatch[0])
    Local $iTotalExpectedLen = $iHeaderEnd + 3 + $iContentLen ; HeaderEnd is 1-based, +3 matches end of second CRLF

    ; 3. Check if full content is available
    If BinaryLen($bBuffer) < $iTotalExpectedLen Then Return "" ; Incomplete content

    ; Extract payload and advance buffer
    Local $bPayload = BinaryMid($bBuffer, $iHeaderEnd + 4, $iContentLen)
    $bBuffer = BinaryMid($bBuffer, $iTotalExpectedLen + 1)

    Return BinaryToString($bPayload, 4) ; Convert UTF-8 binary to AutoIt String
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_ExtractRawMessage
; Description ...: Parses a binary buffer for a complete line-delimited message.
; Syntax.........: _MCP_Core_ExtractRawMessage(ByRef $bBuffer)
; Parameters ....: $bBuffer - [ByRef] Binary buffer containing stream data. Advanced upon extraction.
; Return values .: String containing the JSON payload, or empty string if incomplete.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_ExtractRawMessage(ByRef $bBuffer)
    Local $iLen = BinaryLen($bBuffer)
    If $iLen = 0 Then Return ""

    Local $sAscii = BinaryToString($bBuffer, 1)
    Local $iPos = StringInStr($sAscii, @LF)
    If $iPos = 0 Then Return "" ; Need more data

    ; Extract line and advance buffer
    Local $bLine = BinaryMid($bBuffer, 1, $iPos - 1)
    $bBuffer = BinaryMid($bBuffer, $iPos + 1)

    Local $sLine = _MCP_SanitizeUTF8(BinaryToString($bLine, 4)) ; UTF-8
    If StringRight($sLine, 1) = @CR Then $sLine = StringTrimRight($sLine, 1)
    
    Return $sLine
EndFunc

; #INTERNAL_FUNCTION# ===========================================================================================================
; Name...........: _MCP_Base64Encode
; Description ...: Base64 encodes binary data or string without newlines, keeping standard padding.
; Syntax.........: _MCP_Base64Encode($vInput)
; Parameters ....: $vInput - Binary data or string to encode.
; Return values .: Base64 encoded string on success, empty string on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Base64Encode($vInput)
    Local $bInput = IsBinary($vInput) ? $vInput : Binary($vInput)
    Local $iLen = BinaryLen($bInput)
    If $iLen == 0 Then Return ""

    Local $tBin = DllStructCreate("BYTE[" & $iLen & "]")
    DllStructSetData($tBin, 1, $bInput)

    Local $hDll = DllOpen("Crypt32.dll")
    If @error Then Return ""

    ; Calculate output buffer size (using CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF = 0x40000001)
    Local $aRet = DllCall($hDll, "BOOLEAN", "CryptBinaryToString", _
            "STRUCT*", $tBin, _
            "DWORD", $iLen, _
            "DWORD", 0x40000001, _
            "PTR", Null, _
            "DWORD*", 0)
    If @error Or Not IsArray($aRet) Or $aRet[0] = 0 Then
        DllClose($hDll)
        Return ""
    EndIf

    ; Allocate CHAR buffer
    Local $tOut = DllStructCreate("CHAR Out[" & $aRet[5] & "]")
    Local $aRet2 = DllCall($hDll, "BOOLEAN", "CryptBinaryToString", _
            "STRUCT*", $tBin, _
            "DWORD", $iLen, _
            "DWORD", 0x40000001, _
            "STRUCT*", $tOut, _
            "DWORD*", $aRet[5])
    
    DllClose($hDll)
    
    If @error Or Not IsArray($aRet2) Or $aRet2[0] = 0 Then Return ""
    
    ; Strip any remaining trailing CRLF or whitespace
    Return StringStripWS($tOut.Out, 3)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Core_DictToMap
; Description ...: Recursively converts a COM Scripting.Dictionary object to an AutoIt Map.
; Syntax.........: _MCP_Core_DictToMap($oDict)
; Parameters ....: $oDict - The Dictionary object to convert.
; Return values .: An AutoIt Map.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Core_DictToMap($oDict)
    Local $mMap[]
    If Not IsObj($oDict) Then Return $mMap
    Local $aKeys = $oDict.Keys()
    For $i = 0 To UBound($aKeys) - 1
        Local $sKey = $aKeys[$i]
        Local $vVal = $oDict.Item($sKey)
        If IsObj($vVal) Then
            If ObjName($vVal) == "Dictionary" Then
                $mMap[$sKey] = _MCP_Core_DictToMap($vVal)
            Else
                $mMap[$sKey] = $vVal
            EndIf
        Else
            $mMap[$sKey] = $vVal
        EndIf
    Next
    Return $mMap
EndFunc

Func _MCP_SanitizeUTF8($sString)
    Local $sCleaned = StringRegExpReplace($sString, "[\x{0000}-\x{0008}\x{000B}\x{000C}\x{000E}-\x{001F}\x{D800}-\x{DFFF}]", "")
    Return $sCleaned
EndFunc

Func _MCP_IsSameOrigin($sUrlA, $sUrlB)
    Local $aUrlA = _WinHttpCrackUrl($sUrlA)
    If @error Then Return False
    Local $aUrlB = _WinHttpCrackUrl($sUrlB)
    If @error Then Return False
    
    Local $sSchemeA = StringLower($aUrlA[0])
    Local $sSchemeB = StringLower($aUrlB[0])
    Local $sHostA = StringLower($aUrlA[2])
    Local $sHostB = StringLower($aUrlB[2])
    Local $iPortA = Int($aUrlA[3])
    Local $iPortB = Int($aUrlB[3])
    
    ; Apply default ports if 0
    If $iPortA == 0 Then
        If $sSchemeA == "http" Then $iPortA = 80
        If $sSchemeA == "https" Then $iPortA = 443
    EndIf
    If $iPortB == 0 Then
        If $sSchemeB == "http" Then $iPortB = 80
        if $sSchemeB == "https" Then $iPortB = 443
    EndIf
    
    If $sSchemeA <> $sSchemeB Then Return False
    If $sHostA <> $sHostB Then Return False
    If $iPortA <> $iPortB Then Return False
    
    Return True
EndFunc

