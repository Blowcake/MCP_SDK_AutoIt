#include-once

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Validation
; Description ...: JSON Schema parameter validator UDF for Model Context Protocol (MCP) tool call parameters.
; Author ........: Harald Frank
; ===============================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_Validation_Validate
; Description ...: Validates a data variable against a JSON Schema structure.
; Syntax.........: _MCP_Validation_Validate($vData, $mSchema)
; Parameters ....: $vData   - The value or structure (Map/Array/Value) to validate.
;                  $mSchema  - The JSON Schema structure (as a Map or Scripting.Dictionary).
; Return values .: True if the data matches the schema. False on failure and sets:
;                  |@error = 1 - Validation failed. The return value is the error message string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _MCP_Validation_Validate($vData, $mSchema)
    If Not IsMap($mSchema) And Not IsObj($mSchema) Then Return True ; No schema defined, validation passes

    ; Resolve schema fields (Handling both Maps and Scripting.Dictionary objects)
    Local $sType = "any"
    Local $bRequiredExists = False
    Local $aRequired = 0
    Local $bPropertiesExists = False
    Local $mProperties = 0
    Local $bEnumExists = False
    Local $aEnum = 0
    Local $bItemsExists = False
    Local $mItems = 0

    If IsMap($mSchema) Then
        If MapExists($mSchema, "type") Then $sType = $mSchema["type"]
        If MapExists($mSchema, "required") Then
            $bRequiredExists = True
            $aRequired = $mSchema["required"]
        EndIf
        If MapExists($mSchema, "properties") Then
            $bPropertiesExists = True
            $mProperties = $mSchema["properties"]
        EndIf
        If MapExists($mSchema, "enum") Then
            $bEnumExists = True
            $aEnum = $mSchema["enum"]
        EndIf
        If MapExists($mSchema, "items") Then
            $bItemsExists = True
            $mItems = $mSchema["items"]
        EndIf
    ElseIf IsObj($mSchema) Then
        If $mSchema.Exists("type") Then $sType = $mSchema.Item("type")
        If $mSchema.Exists("required") Then
            $bRequiredExists = True
            $aRequired = $mSchema.Item("required")
        EndIf
        If $mSchema.Exists("properties") Then
            $bPropertiesExists = True
            $mProperties = $mSchema.Item("properties")
        EndIf
        If $mSchema.Exists("enum") Then
            $bEnumExists = True
            $aEnum = $mSchema.Item("enum")
        EndIf
        If $mSchema.Exists("items") Then
            $bItemsExists = True
            $mItems = $mSchema.Item("items")
        EndIf
    EndIf

    ; 1. Type Validation
    Local $sDataType = VarGetType($vData)
    
    If $sType == "string" Then
        If Not IsString($vData) Then Return SetError(1, 0, "Expected string, got " & $sDataType)
    ElseIf $sType == "integer" Then
        If Not IsInt($vData) And Not (IsNumber($vData) And Int($vData) == $vData) Then
            Return SetError(1, 0, "Expected integer, got " & $sDataType)
        EndIf
    ElseIf $sType == "number" Then
        If Not IsNumber($vData) Then Return SetError(1, 0, "Expected number, got " & $sDataType)
    ElseIf $sType == "boolean" Then
        If Not IsBool($vData) Then Return SetError(1, 0, "Expected boolean, got " & $sDataType)
    ElseIf $sType == "array" Then
        If Not IsArray($vData) Then Return SetError(1, 0, "Expected array, got " & $sDataType)
        
        ; Validate individual array items if specified
        If $bItemsExists Then
            For $i = 0 To UBound($vData) - 1
                Local $vItemRes = _MCP_Validation_Validate($vData[$i], $mItems)
                If @error Then Return SetError(1, 0, "Item [" & $i & "]: " & $vItemRes)
            Next
        EndIf
    ElseIf $sType == "object" Then
        If Not IsMap($vData) And Not IsObj($vData) Then Return SetError(1, 0, "Expected object, got " & $sDataType)

        ; Validate required properties
        If $bRequiredExists And IsArray($aRequired) Then
            For $i = 0 To UBound($aRequired) - 1
                Local $sReqProp = $aRequired[$i]
                Local $bPropPresent = False
                
                If IsMap($vData) Then
                    $bPropPresent = MapExists($vData, $sReqProp)
                ElseIf IsObj($vData) Then
                    $bPropPresent = $vData.Exists($sReqProp)
                EndIf
                
                If Not $bPropPresent Then
                    Return SetError(1, 0, "Missing required property: " & $sReqProp)
                EndIf
            Next
        EndIf

        ; Validate defined properties recursively
        If $bPropertiesExists Then
            Local $aKeys = 0
            If IsMap($mProperties) Then
                $aKeys = MapKeys($mProperties)
            ElseIf IsObj($mProperties) Then
                $aKeys = $mProperties.Keys()
            EndIf
            
            If IsArray($aKeys) Then
                For $i = 0 To UBound($aKeys) - 1
                    Local $sKey = $aKeys[$i]
                    Local $bValPresent = False
                    Local $vVal = 0
                    Local $vPropSchema = 0
                    
                    If IsMap($vData) Then
                        If MapExists($vData, $sKey) Then
                            $bValPresent = True
                            $vVal = $vData[$sKey]
                        EndIf
                    ElseIf IsObj($vData) Then
                        If $vData.Exists($sKey) Then
                            $bValPresent = True
                            $vVal = $vData.Item($sKey)
                        EndIf
                    EndIf
                    
                    If $bValPresent Then
                        If IsMap($mProperties) Then
                            $vPropSchema = $mProperties[$sKey]
                        ElseIf IsObj($mProperties) Then
                            $vPropSchema = $mProperties.Item($sKey)
                        EndIf
                        
                        Local $vPropRes = _MCP_Validation_Validate($vVal, $vPropSchema)
                        If @error Then Return SetError(1, 0, "Property '" & $sKey & "': " & $vPropRes)
                    EndIf
                Next
            EndIf
        EndIf
    EndIf

    ; 2. Enum Validation
    If $bEnumExists And IsArray($aEnum) Then
        Local $bEnumMatch = False
        For $i = 0 To UBound($aEnum) - 1
            If $vData == $aEnum[$i] Then
                $bEnumMatch = True
                ExitLoop
            EndIf
        Next
        If Not $bEnumMatch Then
            Return SetError(1, 0, "Value '" & String($vData) & "' is not in the allowed enum list")
        EndIf
    EndIf

    Return True
EndFunc
