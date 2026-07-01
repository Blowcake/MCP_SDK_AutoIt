#NoTrayIcon
Opt("MustDeclareVars", 1)
Opt("WinTitleMatchMode", 1)

#include <ScreenCapture.au3>
#include <GuiTab.au3>
#include <GuiTreeView.au3>

Global $g_hWnd = 0

Main()

Func Main()
    Local $sProjectRoot = @ScriptDir & "\..\.."
    Local $sBinDir = $sProjectRoot & "\bin"
    Local $sOutputDir = $sProjectRoot & "\docs\inspector\screenshots"
    Local $sInspectorExe = $sBinDir & "\mcp_inspector_x64.exe"
    Local $sSessionFile = $sBinDir & "\Sessions\conformance_checks.json"
    Local $sLastSessionFile = $sBinDir & "\Data\last_session.json"

    If Not FileExists($sOutputDir) Then DirCreate($sOutputDir)

    ConsoleWrite("=== STARTING SCREENSHOT AUTOMATION ===" & @CRLF)

    ; Kill any existing instances
    ProcessClose("mcp_inspector_x64.exe")
    Sleep(500)

    ; Delete last session file so we don't get the restore prompt, but keep preview active
    If FileExists($sLastSessionFile) Then FileDelete($sLastSessionFile)
    Sleep(200)

    ; Launch fresh instance WITHOUT /silent flag to keep execution preview warning enabled
    Run($sInspectorExe, $sBinDir)
    $g_hWnd = WinWait("AutoIt MCP Inspector", "", 10)
    If Not $g_hWnd Then
        ConsoleWrite("FAIL: Main window not found!" & @CRLF)
        Exit 1
    EndIf

    WinActivate($g_hWnd)
    WinWaitActive($g_hWnd, "", 5)
    Sleep(1000)

    ; --- Scene 1: Connection Screen ---
    ConsoleWrite("Capturing Scene 1: Main Connection Screen..." & @CRLF)
    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_main.png", $g_hWnd)
    Sleep(500)

    ; --- Scene 2: Security Warning (Execution Preview) ---
    ConsoleWrite("Capturing Scene 2: Security Warning..." & @CRLF)
    Local $bClicked = ControlClick($g_hWnd, "", "[CLASS:Button; TEXT:Start Server]")
    ConsoleWrite("Debug: Clicked Start Server, result = " & $bClicked & @CRLF)
    
    Local $hWarningWnd = WinWait("Security Warning: Execution Preview", "", 5)
    ConsoleWrite("Debug: Warning window handle = " & $hWarningWnd & @CRLF)
    If $hWarningWnd Then
        WinActivate($hWarningWnd)
        WinWaitActive($hWarningWnd, "", 5)
        Sleep(500)
        _ScreenCapture_CaptureWnd($sOutputDir & "\win32_security_warning.png", $hWarningWnd)
        
        ; --- Scene 3: Connected State ---
        ConsoleWrite("Capturing Scene 3: Connected..." & @CRLF)
        Local $bAuthClicked = ControlClick($hWarningWnd, "", "[CLASS:Button; TEXT:Authorize & Launch]")
        ConsoleWrite("Debug: Clicked Authorize & Launch, result = " & $bAuthClicked & @CRLF)
        Local $bClosed = WinWaitClose($hWarningWnd, "", 5)
        ConsoleWrite("Debug: Warning window closed, result = " & $bClosed & @CRLF)
    Else
        ConsoleWrite("FAIL: Security warning dialog not found!" & @CRLF)
        Exit 1
    EndIf
    Sleep(1000)

    ; Activate main window and wait for connection/handshake to complete
    WinActivate($g_hWnd)
    WinWaitActive($g_hWnd, "", 5)
    
    Local $hTree = ControlGetHandle($g_hWnd, "", "[CLASS:SysTreeView32; INSTANCE:1]")
    ConsoleWrite("Debug: TreeView handle = " & $hTree & @CRLF)
    If Not $hTree Then
        ConsoleWrite("FAIL: TreeView handle not found!" & @CRLF)
        Exit 1
    EndIf

    ; Wait for TreeView to be populated with children
    Local $bHasChildren = False
    Local $hFirstRoot = 0
    For $i = 1 To 20
        $hFirstRoot = _GUICtrlTreeView_GetFirstItem($hTree)
        If $hFirstRoot Then
            Local $hFirstChild = _GUICtrlTreeView_GetFirstChild($hTree, $hFirstRoot)
            If $hFirstChild Then
                $bHasChildren = True
                ExitLoop
            EndIf
        EndIf
        Sleep(500)
    Next
    
    If Not $bHasChildren Then
        ConsoleWrite("FAIL: TreeView was not populated with children within timeout!" & @CRLF)
        Exit 1
    EndIf

    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_connected.png", $g_hWnd)
    Sleep(500)

    ; --- Scene 4: TreeView Expanded ---
    ConsoleWrite("Capturing Scene 4: TreeView Expanded..." & @CRLF)
    ExpandAll($hTree, _GUICtrlTreeView_GetFirstItem($hTree))
    Sleep(500)
    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_expanded.png", $g_hWnd)
    Sleep(500)

    ; --- Scene 5: Tool Selected ---
    ConsoleWrite("Capturing Scene 5: Tool Selected..." & @CRLF)
    ; Select first child under "Tools"
    Local $bSelected = TreeSelectFirstChild($hTree, "Tools")
    ConsoleWrite("Debug: TreeSelectFirstChild returned " & $bSelected & @CRLF)
    Sleep(1500) ; Wait for parameter schema to load
    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_tool_selected.png", $g_hWnd)
    Sleep(500)

    ; --- Scene 6: Tool Executed ---
    ConsoleWrite("Capturing Scene 6: Tool Executed..." & @CRLF)
    Local $hExecuteBtn = ControlGetHandle($g_hWnd, "", "[CLASS:Button; TEXT:Execute Tool]")
    ConsoleWrite("Debug: Execute button handle = " & $hExecuteBtn & @CRLF)
    If Not $hExecuteBtn Then $hExecuteBtn = ControlGetHandle($g_hWnd, "", "[CLASS:Button; TEXT:Read Resource]")
    If Not $hExecuteBtn Then $hExecuteBtn = ControlGetHandle($g_hWnd, "", "[CLASS:Button; TEXT:Get Prompt]")
    If $hExecuteBtn Then
        ControlClick($g_hWnd, "", $hExecuteBtn)
        Sleep(2000) ; Wait for execution
        _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_tool_executed.png", $g_hWnd)
    Else
        ; Direct click fallback using text
        ConsoleWrite("Debug: Falling back to direct text-based ControlClick..." & @CRLF)
        If ControlClick($g_hWnd, "", "Execute Tool") Or ControlClick($g_hWnd, "", "Read Resource") Or ControlClick($g_hWnd, "", "Get Prompt") Then
            Sleep(2000)
            _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_tool_executed.png", $g_hWnd)
        Else
            ConsoleWrite("FAIL: Execute button not found!" & @CRLF)
        EndIf
    EndIf
    Sleep(500)

    ; Get Tab Control
    Local $hTab = ControlGetHandle($g_hWnd, "", "[CLASS:SysTabControl32; INSTANCE:1]")
    If Not $hTab Then
        ConsoleWrite("FAIL: Tab control not found!" & @CRLF)
        Exit 1
    EndIf

    ; --- Scene 7: Logs Tab ---
    ConsoleWrite("Capturing Scene 7: Logs Tab..." & @CRLF)
    _GUICtrlTab_ClickTab($hTab, 1)
    Sleep(1000)
    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_logs_tab.png", $g_hWnd)
    Sleep(500)

    ; --- Scene 8: Session Editor ---
    ConsoleWrite("Capturing Scene 8: Session Editor..." & @CRLF)
    _GUICtrlTab_ClickTab($hTab, 2)
    Sleep(500)

    ; Open Load Dialog
    ControlClick($g_hWnd, "", "[CLASS:Button; TEXT:Load Session...]")
    Local $hDlg = WinWait("Load Session Recipe", "", 5)
    If $hDlg Then
        WinActivate($hDlg)
        WinWaitActive($hDlg, "", 5)
        ControlSetText($hDlg, "", "Edit1", $sSessionFile)
        Sleep(500)
        ControlClick($hDlg, "", "Button1") ; Click Open
        WinWaitClose($hDlg, "", 5)
        
        ; Re-activate main window after dialog closes
        WinActivate($g_hWnd)
        WinWaitActive($g_hWnd, "", 5)
        Sleep(1000)
        _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_session_editor.png", $g_hWnd)
    Else
        ConsoleWrite("FAIL: Load Session dialog not found!" & @CRLF)
    EndIf
    Sleep(500)

    ; --- Scene 9: Run Console ---
    ConsoleWrite("Capturing Scene 9: Run Console..." & @CRLF)
    _GUICtrlTab_ClickTab($hTab, 3)
    Sleep(1000)
    _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_run_console.png", $g_hWnd)
    Sleep(500)

    ; Go back to main tab for About dialog trigger
    _GUICtrlTab_ClickTab($hTab, 0)
    Sleep(500)

    ; --- Scene 10: About Dialog ---
    ConsoleWrite("Capturing Scene 10: About Dialog..." & @CRLF)
    WinActivate($g_hWnd)
    WinWaitActive($g_hWnd, "", 5)
    WinMenuSelectItem($g_hWnd, "", "Help", "About")
    Local $hAboutWnd = WinWait("About AutoIt MCP Inspector", "", 5)
    If $hAboutWnd Then
        WinActivate($hAboutWnd)
        WinWaitActive($hAboutWnd, "", 5)
        Sleep(500)
        _ScreenCapture_CaptureWnd($sOutputDir & "\win32_inspector_about.png", $hAboutWnd)
        
        ; Close it
        Send("{ENTER}")
        WinWaitClose($hAboutWnd, "", 5)
        
        ; Re-activate main window
        WinActivate($g_hWnd)
        WinWaitActive($g_hWnd, "", 5)
    Else
        ConsoleWrite("FAIL: About dialog not found!" & @CRLF)
    EndIf

    ; Exit Main Window
    WinClose($g_hWnd)
    Sleep(1000)

    ; Ensure closed
    ProcessClose("mcp_inspector_x64.exe")

    ConsoleWrite("PASS: Screenshot automation completed successfully!" & @CRLF)
    Exit 0
EndFunc

; --- Helper Functions ---

Func ExpandAll($hTree, $hItem)
    If Not $hItem Then Return
    _GUICtrlTreeView_Expand($hTree, $hItem)
    Local $hChild = _GUICtrlTreeView_GetFirstChild($hTree, $hItem)
    While $hChild
        ExpandAll($hTree, $hChild)
        $hChild = _GUICtrlTreeView_GetNextSibling($hTree, $hChild)
    WEnd
EndFunc

Func TreeSelectFirstChild($hTree, $sParentText)
    #forceref $sParentText
    ConsoleWrite("Debug: TreeSelectFirstChild started." & @CRLF)
    Local $hParent = _GUICtrlTreeView_GetFirstItem($hTree)
    ConsoleWrite("Debug: $hParent = " & $hParent & @CRLF)
    If $hParent Then
        _GUICtrlTreeView_Expand($hTree, $hParent)
        Sleep(500)
        Local $hChild = _GUICtrlTreeView_GetFirstChild($hTree, $hParent)
        ConsoleWrite("Debug: $hChild = " & $hChild & @CRLF)
        If $hChild Then
            Local $sChildText = _GUICtrlTreeView_GetText($hTree, $hChild)
            ConsoleWrite("Debug: First child text is '" & $sChildText & "'" & @CRLF)
            
            ; Try physical click first
            ConsoleWrite("Debug: Clicking TreeView item..." & @CRLF)
            _GUICtrlTreeView_ClickItem($hTree, $hChild)
            Sleep(500)
            
            ; Direct ControlTreeView Select fallback
            If $sChildText <> "" Then
                Local $sSelPath = "Tools#" & $sChildText
                ConsoleWrite("Debug: Selecting via ControlTreeView: " & $sSelPath & @CRLF)
                ControlTreeView($g_hWnd, "", $hTree, "Select", $sSelPath)
                Sleep(500)
                Return True
            EndIf
        EndIf
    EndIf
    Return False
EndFunc
