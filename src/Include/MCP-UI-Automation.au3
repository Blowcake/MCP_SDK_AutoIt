#include-once
#include <WinAPI.au3>
#include <GuiTreeView.au3>
#include <GuiListBox.au3>
#include <ScreenCapture.au3>
#include "JSON.au3"

; #FUNCTION# ====================================================================================================================
; Name...........: _RunManageUI
; Description ...: Internal helper tool for UI automation actions (find_windows, click_control, send_keys, etc.).
; Syntax.........: _RunManageUI($mArgs)
; Parameters ....: $mArgs - Map of UI command arguments (action, window, selector, keys, text, timeout, path, etc.)
; Return values .: String - Success message or JSON-formatted output, or error message
; Author ........: Harald Frank
; ===============================================================================================================================
Func _RunManageUI($mArgs)
	Local $sAction = MapExists($mArgs, "action") ? $mArgs["action"] : ""
	Local $sWin = MapExists($mArgs, "window") ? $mArgs["window"] : ""
	Local $hWin = ($sWin == "") ? 0 : WinGetHandle($sWin) ; Resolve Title/Handle immediately
	Local $sSel = "", $sEx = ""
	
	; Action Dispatch
	Switch $sAction
		Case "find_windows"
			Local $sPattern = MapExists($mArgs, "title_pattern") ? $mArgs["title_pattern"] : ""
			Local $iPid = MapExists($mArgs, "process_id") ? Int($mArgs["process_id"]) : 0
			Return _UI_FindWindows($sPattern, $iPid)

		Case "scan_hierarchy"
			If Not $hWin Then Return "Error: Window not found or invalid handle."
			Return _UI_ScanHierarchy($hWin)

		Case "inspect_control"
			If Not $hWin Then Return "Error: Window not found."
			$sSel = MapExists($mArgs, "selector") ? $mArgs["selector"] : ""
			Return _UI_InspectControl($hWin, $sSel)

		Case "capture_screenshot"
			Local $sPath = MapExists($mArgs, "path") ? $mArgs["path"] : ""
			If $sPath == "" Then Return "Error: Output path required."
			If Not $hWin Then Return "Error: Window not found."
			_ScreenCapture_CaptureWnd($sPath, $hWin)
			If @error Then Return "Error: Screenshot failed."
			Return "Screenshot saved to: " & $sPath

		Case "click_control"
			If Not $hWin Then Return "Error: Window not found."
			$sSel = MapExists($mArgs, "selector") ? $mArgs["selector"] : ""
			Local $sBtn = MapExists($mArgs, "button") ? $mArgs["button"] : "left"
			Return _UI_ClickControl($hWin, $sSel, $sBtn)

		Case "send_keys"
			If Not $hWin Then Return "Error: Window not found."
			$sSel = MapExists($mArgs, "selector") ? $mArgs["selector"] : ""
			Local $sKeys = MapExists($mArgs, "keys") ? $mArgs["keys"] : ""
			WinActivate($hWin)
			WinWaitActive($hWin, "", 2)
			If $sSel == "" Then
				Send($sKeys)
			Else
				$sEx = _UI_ParseSelector($sSel)
				ControlSend($hWin, "", $sEx, $sKeys)
			EndIf
			Return "Keys sent."

		Case "set_control_value"
			If Not $hWin Then Return "Error: Window not found."
			$sSel = MapExists($mArgs, "selector") ? $mArgs["selector"] : ""
			Local $sTxt = MapExists($mArgs, "text") ? $mArgs["text"] : ""
			$sEx = _UI_ParseSelector($sSel)
			If ControlSetText($hWin, "", $sEx, $sTxt) Then
				Return "Text set."
			Else
				Return "Error: Failed to set text (Control not found or readonly)."
			EndIf

		Case "wait_for_control"
			If Not $hWin Then Return "Error: Window not found."
			$sSel = MapExists($mArgs, "selector") ? $mArgs["selector"] : ""
			Local $iOut = MapExists($mArgs, "timeout") ? Int($mArgs["timeout"]) : 10
			$sEx = _UI_ParseSelector($sSel)
			If WinWait($hWin, "", $iOut) Then
				Local $hTimer = TimerInit()
				While TimerDiff($hTimer) < ($iOut * 1000)
					If ControlCommand($hWin, "", $sEx, "IsVisible", "") Then Return "Control found."
					Sleep(250)
				WEnd
			EndIf
			Return "Error: Timeout waiting for control."

		Case Else
			Return "Error: Unknown action '" & $sAction & "'"
	EndSwitch
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _UI_FindWindows
; Description ...: Helper to find windows matching a title pattern and/or a process ID.
; Syntax.........: _UI_FindWindows($sPattern, $iPid)
; Parameters ....: $sPattern - Title pattern to filter (can be regex or exact)
;                  $iPid     - Process ID to filter (0 to disable)
; Return values .: String - JSON array of matching windows
; Author ........: Harald Frank
; ===============================================================================================================================
Func _UI_FindWindows($sPattern, $iPid)
	Local $aList = WinList($sPattern)
	Local $aOut[1]
	Local $iCount = 0
	
	For $i = 1 To $aList[0][0]
		Local $sTitle = $aList[$i][0]
		Local $hWin = $aList[$i][1]
		Local $iProc = WinGetProcess($hWin)
		
		Local $bMatch = True
		If $iPid > 0 And $iProc <> $iPid Then $bMatch = False
		If Not BitAND(WinGetState($hWin), 2) Then $bMatch = False
		
		If $bMatch Then
			Local $mWin[]
			$mWin["title"] = $sTitle
			$mWin["handle"] = String($hWin)
			$mWin["process_id"] = $iProc
			ReDim $aOut[$iCount + 1]
			$aOut[$iCount] = $mWin
			$iCount += 1
		EndIf
	Next
	
	Local $mRes[]
	$mRes["windows"] = $aOut
	Return _JSON_GenerateCompact($mRes)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _UI_ParseSelector
; Description ...: Translates simplified selectors (e.g. ID:123, TEXT:OK) to AutoIt Advanced Control Mode strings.
; Syntax.........: _UI_ParseSelector($sRaw)
; Parameters ....: $sRaw - The raw input selector string
; Return values .: String - The formatted Advanced Control Mode string
; Author ........: Harald Frank
; ===============================================================================================================================
Func _UI_ParseSelector($sRaw)
	If StringLeft($sRaw, 3) = "ID:" Then Return "[ID:" & StringTrimLeft($sRaw, 3) & "]"
	If StringLeft($sRaw, 6) = "CLASS:" Then Return "[CLASS:" & StringTrimLeft($sRaw, 6) & "]"
	If StringLeft($sRaw, 5) = "TEXT:" Then Return "[TEXT:" & StringTrimLeft($sRaw, 5) & "]"
	If StringLeft($sRaw, 9) = "INSTANCE:" Then Return "[INSTANCE:" & StringTrimLeft($sRaw, 9) & "]"
	Return $sRaw
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _UI_ScanHierarchy
; Description ...: Enumerates all child controls of a window, compiling their positions, classes, and IDs.
; Syntax.........: _UI_ScanHierarchy($hWin)
; Parameters ....: $hWin - Handle of the parent window to scan
; Return values .: String - JSON array of child controls
; Author ........: Harald Frank
; ===============================================================================================================================
Func _UI_ScanHierarchy($hWin)
	Local $aChildren = _WinAPI_EnumChildWindows($hWin)
	If @error Then Return "Error: Failed to enumerate child windows."
	
	Local $aOut[1]
	Local $iCount = 0
	
	For $i = 1 To $aChildren[0][0]
		Local $hChild = $aChildren[$i][0]
		Local $sClass = _WinAPI_GetClassName($hChild)
		Local $iID = _WinAPI_GetDlgCtrlID($hChild)
		Local $sText = ControlGetText($hWin, "", $hChild)
		Local $aPos = ControlGetPos($hWin, "", $hChild)
		Local $bVis = ControlCommand($hWin, "", $hChild, "IsVisible", "")
		
		Local $mCtrl[]
		$mCtrl["handle"] = String($hChild)
		$mCtrl["class"] = $sClass
		$mCtrl["id"] = $iID
		$mCtrl["text"] = StringLeft($sText, 100)
		$mCtrl["visible"] = $bVis
		If IsArray($aPos) Then
			$mCtrl["x"] = $aPos[0]
			$mCtrl["y"] = $aPos[1]
			$mCtrl["w"] = $aPos[2]
			$mCtrl["h"] = $aPos[3]
		EndIf
		
		If StringInStr($sClass, "Button") Then $mCtrl["type"] = "button"
		If StringInStr($sClass, "Edit") Then $mCtrl["type"] = "input"
		If StringInStr($sClass, "Static") Then $mCtrl["type"] = "label"
		If StringInStr($sClass, "TreeView") Then $mCtrl["type"] = "tree"
		If StringInStr($sClass, "ListBox") Then $mCtrl["type"] = "list"
		
		ReDim $aOut[$iCount + 1]
		$aOut[$iCount] = $mCtrl
		$iCount += 1
	Next
	
	Local $mRes[]
	$mRes["count"] = $iCount
	$mRes["controls"] = $aOut
	Return _JSON_GenerateCompact($mRes)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _UI_InspectControl
; Description ...: Retrieves detailed state information about a specific control inside a window.
; Syntax.........: _UI_InspectControl($hWin, $sSel)
; Parameters ....: $hWin - Handle of the parent window
;                  $sSel - Control selector string
; Return values .: String - JSON-formatted control state details
; Author ........: Harald Frank
; ===============================================================================================================================
Func _UI_InspectControl($hWin, $sSel)
	Local $sEx = _UI_ParseSelector($sSel)
	Local $hCtrl = ControlGetHandle($hWin, "", $sEx)
	If @error Then Return "Error: Control not found."
	
	Local $mCtrl[]
	$mCtrl["handle"] = String($hCtrl)
	$mCtrl["text"] = ControlGetText($hWin, "", $sEx)
	$mCtrl["class"] = _WinAPI_GetClassName($hCtrl)
	$mCtrl["id"] = _WinAPI_GetDlgCtrlID($hCtrl)
	$mCtrl["enabled"] = ControlCommand($hWin, "", $sEx, "IsEnabled", "")
	$mCtrl["visible"] = ControlCommand($hWin, "", $sEx, "IsVisible", "")
	$mCtrl["checked"] = ControlCommand($hWin, "", $sEx, "IsChecked", "")
	
	Local $aPos = ControlGetPos($hWin, "", $sEx)
	If IsArray($aPos) Then
		$mCtrl["x"] = $aPos[0]
		$mCtrl["y"] = $aPos[1]
		$mCtrl["w"] = $aPos[2]
		$mCtrl["h"] = $aPos[3]
	EndIf
	
	Return _JSON_GenerateCompact($mCtrl)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _UI_ClickControl
; Description ...: Simulates clicking a control inside a window using either a selector or coordinates.
; Syntax.........: _UI_ClickControl($hWin, $sSel, $sButton)
; Parameters ....: $hWin    - Handle of the parent window
;                  $sSel    - Control selector string (e.g. ID:123, TEXT:OK, or POS:X,Y)
;                  $sButton - Mouse button to click (left, right, etc.)
; Return values .: String - Success message or error message
; Author ........: Harald Frank
; ===============================================================================================================================
Func _UI_ClickControl($hWin, $sSel, $sButton)
	Local $sEx = _UI_ParseSelector($sSel)
	If StringLeft($sSel, 4) == "POS:" Then
		Local $sCoords = StringTrimLeft($sSel, 4)
		Local $aXY = StringSplit($sCoords, ",")
		If $aXY[0] >= 2 Then
			ControlClick($hWin, "", "", $sButton, 1, Int($aXY[1]), Int($aXY[2]))
			Return "Clicked at " & $sCoords
		EndIf
	EndIf
	
	If ControlClick($hWin, "", $sEx, $sButton) Then
		Return "Clicked " & $sSel
	Else
		Return "Error: Click failed."
	EndIf
EndFunc
