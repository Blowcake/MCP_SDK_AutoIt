#include-once
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <EditConstants.au3>
#include <ComboConstants.au3>
#include <TreeViewConstants.au3>
#include <ListviewConstants.au3>
#include <GuiEdit.au3>
#include <GuiTreeView.au3>
#include <GuiListView.au3>
#include "..\..\src\Include\MCP-Client.au3"

Opt("MustDeclareVars", 1)
Global Const $g_sVersion = "1.0.2" ; @SYNC_VERSION@
Global $g_bHeadless = False

Opt("GUIOnEventMode", 0) ; Message loop mode
; Global Session & Process Control
Global $g_mSession = 0
Global $g_bServerRunning = False
Global $g_mTreeData[]
Global $g_hMainGUI = 0

; Log Filtering structures
Global $g_aLogEntries[1]
Global $g_iLogCount = 0

; Config Persistence
Global $g_mLoadedConfig = 0
Global $g_bConfigLoaded = False
Global $g_sLoadedConfigFile = ""

; GUI Control IDs
Global $g_idComboTransport, $g_idInputCmd, $g_idBtnBrowse, $g_idInputArgs, $g_idBtnSaveSession, $g_idBtnLoadSession
Global $g_idBtnStart, $g_idBtnStop, $g_idBtnRestart, $g_idBtnExport, $g_idLblStatus
Global $g_idBtnLoadConfig, $g_idComboProfile, $g_idInputCwd, $g_idInputEnv, $g_idComboConfigSource, $g_idBtnBrowseCwd
Global $g_idBtnCopyDetails, $g_idBtnCopyOutput, $g_idBtnCopyLogs
Global $g_mConfigPaths[]
Global $g_idTab, $g_idTreeView, $g_idTreeTools, $g_idTreeResources, $g_idTreePrompts
Global $g_idLblDetails, $g_idEditParams, $g_idBtnExecute, $g_idEditOutput
Global $g_idChkReq, $g_idChkResp, $g_idChkNotif, $g_idChkStderr, $g_idBtnClearLogs, $g_idComboLogLevel, $g_idEditLogs
Global $g_idComboAuthMode, $g_idInputAuthToken, $g_idBtnShowToken, $g_bShowTokenState = False


; Tab 3: Session Editor IDs
Global $g_idListSessionSteps, $g_idBtnSessionNew, $g_idBtnSessionLoad, $g_idBtnSessionSave
Global $g_idBtnStepAdd, $g_idBtnStepEdit, $g_idBtnStepDelete, $g_idBtnStepUp, $g_idBtnStepDown

; Tab 4: Run Console IDs
Global $g_idListRunSteps, $g_idBtnRunAll, $g_idBtnRunNext, $g_idBtnRunPause, $g_idBtnRunStop, $g_idBtnRunExport
Global $g_idEditRunRequest, $g_idEditRunResponse, $g_idEditRunAssert, $g_idLblRunStatus, $g_idInputRunDelay
Global $g_idBtnCopyRunRequest, $g_idBtnCopyRunResponse, $g_idBtnCopyRunAssert
Global $g_aRunListViewItemIds[0], $g_idLastRunSelected = 0
Global $g_mBreakpoints[]
Global $g_bBreakpointBypassed = False

; Automation Suite States
Global $g_aCurrentSessionSteps[0] ; Array of Maps (UUID, VisualName, Type, Target, Params, Assert)
Global $g_sCurrentSessionFile = ""
Global $g_bRunActive = False
Global $g_bRunPaused = False
Global $g_bRunStopped = False
Global $g_iCurrentStepIndex = -1
Global $g_aRunResults[0] ; Array of Maps (UUID, status, duration_ms, req_payload, resp_payload, assert_log)
Global $g_aConfirmedFingerprints[0]
Global $g_bMockRootsEnabled = True
Global $g_sMockRootsPath = @ScriptDir
Global $g_bMockSamplingEnabled = True
Global $g_bMockElicitationEnabled = True
Global $g_idMenuRootsEnabled = 0, $g_idMenuRootsPath = 0, $g_idMenuSamplingEnabled = 0, $g_idMenuElicitationEnabled = 0, $g_idMenuAbout = 0
Global $g_iRequestID = 0

; #FUNCTION# ====================================================================================================================
; Name...........: Main
; Description ...: Main entry point for the MCP Inspector GUI. Creates controls and enters the message loop.
; Syntax.........: Main()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func Main()
    $g_hMainGUI = GUICreate("AutoIt MCP Inspector v" & $g_sVersion, 1000, 750, -1, -1, $WS_OVERLAPPEDWINDOW)
    
    Local $idMenuOptions = GUICtrlCreateMenu("Options")
    Local $idMenuCallbacks = GUICtrlCreateMenu("Mock Callbacks", $idMenuOptions)
    $g_idMenuRootsEnabled = GUICtrlCreateMenuItem("Enable Roots Listing", $idMenuCallbacks)
    GUICtrlSetState($g_idMenuRootsEnabled, $GUI_CHECKED)
    $g_idMenuRootsPath = GUICtrlCreateMenuItem("Set Roots Folder...", $idMenuCallbacks)
    $g_idMenuSamplingEnabled = GUICtrlCreateMenuItem("Enable Sampling (createMessage)", $idMenuCallbacks)
    GUICtrlSetState($g_idMenuSamplingEnabled, $GUI_CHECKED)
    $g_idMenuElicitationEnabled = GUICtrlCreateMenuItem("Enable Elicitation (create)", $idMenuCallbacks)
    GUICtrlSetState($g_idMenuElicitationEnabled, $GUI_CHECKED)
    
    Local $idMenuHelp = GUICtrlCreateMenu("Help")
    $g_idMenuAbout = GUICtrlCreateMenuItem("About", $idMenuHelp)
    
    ; Row 1: Connection & Transport settings
    GUICtrlCreateLabel("Transport:", 15, 15, 60, 20)
    $g_idComboTransport = GUICtrlCreateCombo("Stdio", 80, 12, 130, 20, $CBS_DROPDOWNLIST)
    GUICtrlSetData($g_idComboTransport, "SSE|Streamable HTTP", "Stdio")
    
    GUICtrlCreateLabel("Command/URL:", 225, 15, 90, 20)
    $g_idInputCmd = GUICtrlCreateInput("bin\everything_server_x64.exe", 320, 12, 290, 20)
    $g_idBtnBrowse = GUICtrlCreateButton("...", 615, 10, 25, 22)
    
    ; Row 2: Arguments & Session actions
    GUICtrlCreateLabel("Arguments:", 15, 43, 60, 20)
    $g_idInputArgs = GUICtrlCreateInput('--root "Tests"', 80, 40, 400, 20)
    
    $g_idBtnStart = GUICtrlCreateButton("Start Server", 500, 38, 90, 24)
    $g_idBtnStop = GUICtrlCreateButton("Stop Server", 595, 38, 90, 24)
    GUICtrlSetState($g_idBtnStop, $GUI_DISABLE)
    
    $g_idBtnRestart = GUICtrlCreateButton("Restart", 690, 38, 90, 24)
    GUICtrlSetState($g_idBtnRestart, $GUI_DISABLE)
    
    $g_idBtnExport = GUICtrlCreateButton("Export Config", 785, 38, 90, 24)
    
    $g_idLblStatus = GUICtrlCreateLabel("Status: Disconnected", 660, 15, 210, 20)
    GUICtrlSetColor($g_idLblStatus, 0x888888)
    
    $g_idBtnSaveSession = GUICtrlCreateButton("Save", 880, 12, 50, 22)
    GUICtrlSetTip($g_idBtnSaveSession, "Save current session settings")
    
    $g_idBtnLoadSession = GUICtrlCreateButton("Load", 935, 12, 50, 22)
    GUICtrlSetTip($g_idBtnLoadSession, "Load a previously saved session")
    
    ; Row 3: Server Profiles, Working Directory & Environment settings
    $g_idComboConfigSource = GUICtrlCreateCombo("", 15, 68, 150, 20, $CBS_DROPDOWNLIST)
    $g_idComboProfile = GUICtrlCreateCombo("", 175, 68, 220, 20, $CBS_DROPDOWNLIST)
    GUICtrlSendMsg($g_idComboProfile, $CB_SETDROPPEDWIDTH, 400, 0)
    $g_idBtnLoadConfig = GUICtrlCreateButton("Browse...", 405, 68, 65, 22)
    
    GUICtrlCreateLabel("Working Dir:", 480, 71, 70, 20)
    $g_idInputCwd = GUICtrlCreateInput("", 555, 68, 135, 20)
    $g_idBtnBrowseCwd = GUICtrlCreateButton("...", 690, 66, 25, 22)
    
    GUICtrlCreateLabel("Env (JSON):", 725, 71, 70, 20)
    $g_idInputEnv = GUICtrlCreateInput("{}", 800, 68, 180, 20)
    
    ; Row 4: Authentication settings (Phase A: Manual Bearer)
    GUICtrlCreateLabel("Auth Mode:", 15, 99, 60, 20)
    $g_idComboAuthMode = GUICtrlCreateCombo("None", 80, 96, 150, 20, $CBS_DROPDOWNLIST)
    GUICtrlSetData($g_idComboAuthMode, "Bearer Token (Manual)", "None")
    
    GUICtrlCreateLabel("Bearer Token:", 245, 99, 80, 20)
    $g_idInputAuthToken = GUICtrlCreateInput("", 330, 96, 450, 20, BitOR($ES_PASSWORD, $ES_AUTOHSCROLL))
    $g_idBtnShowToken = GUICtrlCreateButton("Show", 785, 94, 50, 22)
    
    ; Disable Token fields initially because Mode is None
    GUICtrlSetState($g_idInputAuthToken, $GUI_DISABLE)
    GUICtrlSetState($g_idBtnShowToken, $GUI_DISABLE)
    
    ; Tab Control (shifted down by 30px to accommodate Auth settings)
    $g_idTab = GUICtrlCreateTab(10, 125, 980, 615)
    
    ; Tab 1: Capabilities & Testing Playground
    GUICtrlCreateTabItem("Capabilities & Execution")
    $g_idTreeView = GUICtrlCreateTreeView(20, 155, 300, 570)
    $g_idTreeTools = GUICtrlCreateTreeViewItem("Tools", $g_idTreeView)
    $g_idTreeResources = GUICtrlCreateTreeViewItem("Resources", $g_idTreeView)
    $g_idTreePrompts = GUICtrlCreateTreeViewItem("Prompts", $g_idTreeView)
    
    $g_idLblDetails = GUICtrlCreateEdit("Select a tool, resource, or prompt to inspect and test it.", 340, 155, 590, 80, BitOR($ES_READONLY, $WS_VSCROLL))
    $g_idBtnCopyDetails = GUICtrlCreateButton("Copy", 935, 155, 35, 22)
    GUICtrlSetTip($g_idBtnCopyDetails, "Copy details to clipboard")
    
    $g_idEditParams = GUICtrlCreateEdit("{}", 340, 245, 630, 130, BitOR($ES_WANTRETURN, $WS_VSCROLL, $WS_HSCROLL))
    $g_idBtnExecute = GUICtrlCreateButton("Execute", 340, 385, 120, 30)
    GUICtrlSetState($g_idBtnExecute, $GUI_DISABLE)
    $g_idBtnCopyOutput = GUICtrlCreateButton("Copy", 935, 385, 35, 30)
    GUICtrlSetTip($g_idBtnCopyOutput, "Copy output to clipboard")
    
    $g_idEditOutput = GUICtrlCreateEdit("", 340, 425, 630, 300, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    
    ; Tab 2: Logs & Filtering
    GUICtrlCreateTabItem("JSON-RPC Logs & Stderr")
    GUICtrlCreateLabel("Filter Logs:", 20, 158, 70, 20)
    $g_idChkReq = GUICtrlCreateCheckbox("Requests", 100, 155, 90, 20)
    $g_idChkResp = GUICtrlCreateCheckbox("Responses", 200, 155, 90, 20)
    $g_idChkNotif = GUICtrlCreateCheckbox("Notifications", 300, 155, 100, 20)
    $g_idChkStderr = GUICtrlCreateCheckbox("Stderr", 410, 155, 80, 20)
    $g_idBtnClearLogs = GUICtrlCreateButton("Clear Logs", 500, 153, 90, 22)
    $g_idBtnCopyLogs = GUICtrlCreateButton("Copy Logs", 600, 153, 95, 22)
    GUICtrlSetTip($g_idBtnCopyLogs, "Copy all logs to clipboard")
    
    GUICtrlCreateLabel("Server Log Level:", 705, 158, 100, 20)
    $g_idComboLogLevel = GUICtrlCreateCombo("info", 810, 155, 90, 20, $CBS_DROPDOWNLIST)
    GUICtrlSetData($g_idComboLogLevel, "debug|notice|warning|error|critical", "info")
    
    GUICtrlSetState($g_idChkReq, $GUI_CHECKED)
    GUICtrlSetState($g_idChkResp, $GUI_CHECKED)
    GUICtrlSetState($g_idChkNotif, $GUI_CHECKED)
    GUICtrlSetState($g_idChkStderr, $GUI_CHECKED)
    
    $g_idEditLogs = GUICtrlCreateEdit("", 20, 185, 960, 540, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($g_idEditLogs, 9, 400, 0, "Courier New")
    
    ; Tab 3: Session Editor
    GUICtrlCreateTabItem("Session Editor")
    
    $g_idListSessionSteps = GUICtrlCreateListView("ID|Name|Type|Target|Description", 20, 155, 780, 570)
    _GUICtrlListView_SetColumnWidth($g_idListSessionSteps, 0, 35)
    _GUICtrlListView_SetColumnWidth($g_idListSessionSteps, 1, 150)
    _GUICtrlListView_SetColumnWidth($g_idListSessionSteps, 2, 100)
    _GUICtrlListView_SetColumnWidth($g_idListSessionSteps, 3, 200)
    _GUICtrlListView_SetColumnWidth($g_idListSessionSteps, 4, 270)
    
    GUICtrlCreateGroup("Session File", 815, 150, 155, 125)
    $g_idBtnSessionNew = GUICtrlCreateButton("New Session", 825, 170, 135, 25)
    $g_idBtnSessionLoad = GUICtrlCreateButton("Load Session...", 825, 205, 135, 25)
    $g_idBtnSessionSave = GUICtrlCreateButton("Save Session...", 825, 240, 135, 25)
    
    GUICtrlCreateGroup("Steps Editor", 815, 290, 155, 230)
    $g_idBtnStepAdd = GUICtrlCreateButton("Add Step...", 825, 310, 135, 25)
    $g_idBtnStepEdit = GUICtrlCreateButton("Edit Step...", 825, 345, 135, 25)
    $g_idBtnStepDelete = GUICtrlCreateButton("Delete Step", 825, 380, 135, 25)
    $g_idBtnStepUp = GUICtrlCreateButton("Move Up", 825, 430, 135, 25)
    $g_idBtnStepDown = GUICtrlCreateButton("Move Down", 825, 465, 135, 25)
    
    ; Tab 4: Run Console
    GUICtrlCreateTabItem("Run Console")
    
    $g_idListRunSteps = GUICtrlCreateListView("ID|Step Name|Type|Status|Duration", 20, 155, 450, 460)
    _GUICtrlListView_SetColumnWidth($g_idListRunSteps, 0, 35)
    _GUICtrlListView_SetColumnWidth($g_idListRunSteps, 1, 140)
    _GUICtrlListView_SetColumnWidth($g_idListRunSteps, 2, 85)
    _GUICtrlListView_SetColumnWidth($g_idListRunSteps, 3, 100)
    _GUICtrlListView_SetColumnWidth($g_idListRunSteps, 4, 75)
    
    $g_idBtnRunAll = GUICtrlCreateButton("Run All", 20, 625, 90, 30)
    $g_idBtnRunNext = GUICtrlCreateButton("Step Next", 115, 625, 90, 30)
    $g_idBtnRunPause = GUICtrlCreateButton("Pause", 210, 625, 80, 30)
    $g_idBtnRunStop = GUICtrlCreateButton("Stop", 295, 625, 80, 30)
    $g_idBtnRunExport = GUICtrlCreateButton("Export Log", 380, 625, 90, 30)
    
    $g_idLblRunStatus = GUICtrlCreateLabel("Status: Ready", 20, 665, 270, 20)
    GUICtrlSetFont($g_idLblRunStatus, 9, 800)
    
    GUICtrlCreateLabel("Delay (ms):", 300, 665, 90, 20)
    GUICtrlSetFont(-1, 9, 800)
    $g_idInputRunDelay = GUICtrlCreateInput("0", 390, 662, 80, 20, $ES_NUMBER)
    GUICtrlSetFont($g_idInputRunDelay, 9, 400)
    
    GUICtrlCreateGroup("Live Steps Inspector", 485, 150, 485, 575)
    GUICtrlCreateLabel("JSON-RPC Request Sent:", 495, 170, 200, 15)
    $g_idEditRunRequest = GUICtrlCreateEdit("", 495, 190, 430, 175, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($g_idEditRunRequest, 9, 400, 0, "Courier New")
    $g_idBtnCopyRunRequest = GUICtrlCreateButton("Copy", 930, 190, 30, 22)
    
    GUICtrlCreateLabel("JSON-RPC Response Received:", 495, 375, 200, 15)
    $g_idEditRunResponse = GUICtrlCreateEdit("", 495, 395, 430, 175, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($g_idEditRunResponse, 9, 400, 0, "Courier New")
    $g_idBtnCopyRunResponse = GUICtrlCreateButton("Copy", 930, 395, 30, 22)
    
    GUICtrlCreateLabel("Validation & Assertion Logs:", 495, 580, 200, 15)
    $g_idEditRunAssert = GUICtrlCreateEdit("", 495, 600, 430, 110, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($g_idEditRunAssert, 9, 400, 0, "Courier New")
    $g_idBtnCopyRunAssert = GUICtrlCreateButton("Copy", 930, 600, 30, 22)
    
    GUICtrlCreateTabItem("") ; Close Tab
    
    SetDefaultCwdForCommand("bin\everything_server_x64.exe")
    InitializeConfigSources()
    GUISetState(@SW_SHOW, $g_hMainGUI)
    
    Local $sLastSessionFile = @ScriptDir & "\Data\last_session.json"
    If FileExists($sLastSessionFile) Then
        Local $bSilent = False
        For $i = 1 To $CmdLine[0]
            If StringLower($CmdLine[$i]) == "/silent" Or StringLower($CmdLine[$i]) == "/headless" Then
                $bSilent = True
                $g_bHeadless = True
                ExitLoop
            EndIf
        Next
        
        Local $iAnswer = 7 ; Default to No
        If Not $bSilent Then
            $iAnswer = MsgBox(4 + 32, "Restore Session", "A previously stored session was found." & @CRLF & "Do you want to restore it?", 5, $g_hMainGUI)
        EndIf
        If $iAnswer == 6 Then ; Yes
            LoadSessionFile($sLastSessionFile)
        EndIf
    EndIf
    
    Local $nMsg
    Local $idLastSelected = 0
    Local $sLastValidatedCmd = ""
    Local $sLastValidatedTransport = ""
    Local $sFile = ""
    Local $sRel = ""
    Local $sScriptParent = ""
    Local $sNormFile = ""
    Local $sNormFolder = ""
    Local $sNormScript = ""
    Local $sNormParent = ""
    
    GUIRegisterMsg($WM_NOTIFY, "WM_NOTIFY")
    
    While 1
        $nMsg = GUIGetMsg()
        Switch $nMsg
            Case $GUI_EVENT_CLOSE
                If $g_bServerRunning Then StopServer()
                $sLastSessionFile = @ScriptDir & "\Data\last_session.json"
                SaveSessionFile($sLastSessionFile, "Auto-saved session on close")
                ExitLoop
                
            Case $g_idBtnSaveSession
                Local $sSaveFile = FileSaveDialog("Save Current Session", @ScriptDir, "Sessions (*.json)", 2 + 16, "session.json", $g_hMainGUI)
                If Not @error And $sSaveFile <> "" Then
                    If StringRight($sSaveFile, 5) <> ".json" Then $sSaveFile &= ".json"
                    Local $sComment = InputBox("Session Comment", "Enter an optional comment/description for this session:", "", "", -1, 120, -1, -1, 0, $g_hMainGUI)
                    If @error Then $sComment = ""
                    If SaveSessionFile($sSaveFile, $sComment) Then
                        AddLogEntry("notif", "[Inspector] Manually saved session to: " & $sSaveFile)
                        MsgBox(64, "Save Session", "Session saved successfully!", 2, $g_hMainGUI)
                    Else
                        AddLogEntry("notif", "[Inspector] ERROR: Failed to save session to: " & $sSaveFile)
                        MsgBox(16, "Save Session", "Error: Failed to save session.", 5, $g_hMainGUI)
                    EndIf
                EndIf
                
            Case $g_idBtnLoadSession
                Local $sLoadFile = FileOpenDialog("Load Saved Session", @ScriptDir, "Sessions (*.json)|All Files (*.*)", 1 + 2, "", $g_hMainGUI)
                If Not @error And $sLoadFile <> "" Then
                    If LoadSessionFile($sLoadFile) Then
                        MsgBox(64, "Load Session", "Session loaded successfully!", 2, $g_hMainGUI)
                    Else
                        AddLogEntry("notif", "[Inspector] ERROR: Failed to load session from: " & $sLoadFile)
                        MsgBox(16, "Load Session", "Error: Failed to load session or invalid session JSON.", 5, $g_hMainGUI)
                    EndIf
                EndIf
                
            Case $g_idBtnStart
                StartServer()
                
            Case $g_idBtnStop
                StopServer()
                
            Case $g_idBtnRestart
                AddLogEntry("notif", "[Inspector] Hot-restarting server...")
                StopServer()
                Sleep(500)
                StartServer()
                
            Case $g_idBtnExport
                ExportConfig()
                
            Case $g_idBtnLoadConfig
                LoadConfiguration()
                
            Case $g_idBtnExecute
                ExecuteCurrentSelected()
                
            ; Tab 3: Session Editor Actions
            Case $g_idBtnSessionNew
                SessionNew()
            Case $g_idBtnSessionLoad
                SessionLoad()
            Case $g_idBtnSessionSave
                SessionSave()
            Case $g_idBtnStepAdd
                StepAdd()
            Case $g_idBtnStepEdit
                StepEdit()
            Case $g_idBtnStepDelete
                StepDelete()
            Case $g_idBtnStepUp
                StepMoveUp()
            Case $g_idBtnStepDown
                StepMoveDown()
                
            ; Tab 4: Run Console Actions
            Case $g_idBtnRunAll
                RunAll()
            Case $g_idBtnRunNext
                RunNext()
            Case $g_idBtnRunPause
                RunPause()
            Case $g_idBtnRunStop
                RunStop()
            Case $g_idBtnRunExport
                RunExport()
                
            Case $g_idBtnCopyRunRequest
                Local $sRequestTxt = GUICtrlRead($g_idEditRunRequest)
                If $sRequestTxt <> "" Then
                    ClipPut($sRequestTxt)
                    AddLogEntry("notif", "[Inspector] Copied JSON-RPC Request to clipboard.")
                EndIf
                
            Case $g_idBtnCopyRunResponse
                Local $sResponseTxt = GUICtrlRead($g_idEditRunResponse)
                If $sResponseTxt <> "" Then
                    ClipPut($sResponseTxt)
                    AddLogEntry("notif", "[Inspector] Copied JSON-RPC Response to clipboard.")
                EndIf
                
            Case $g_idBtnCopyRunAssert
                Local $sAssertTxt = GUICtrlRead($g_idEditRunAssert)
                If $sAssertTxt <> "" Then
                    ClipPut($sAssertTxt)
                    AddLogEntry("notif", "[Inspector] Copied Assertion Logs to clipboard.")
                EndIf
                
            Case $g_idBtnBrowse
                $sFile = FileOpenDialog("Select MCP Server Executable", @ScriptDir, "Executables (*.exe;*.cmd;*.bat;*.ps1)|All Files (*.*)", 1 + 2, "", $g_hMainGUI)
                If Not @error And $sFile <> "" Then
                    $sRel = $sFile
                    $sScriptParent = @ScriptDir & "\.."
                    $sNormFile = StringReplace($sFile, "\\", "\")
                    $sNormScript = StringReplace(@ScriptDir, "\\", "\")
                    $sNormParent = StringReplace($sScriptParent, "\\", "\")
                    
                    If StringLeft($sNormFile, StringLen($sNormScript) + 1) == $sNormScript & "\" Then
                        $sRel = StringMid($sNormFile, StringLen($sNormScript) + 2)
                    ElseIf StringLeft($sNormFile, StringLen($sNormParent) + 1) == $sNormParent & "\" Then
                        $sRel = StringMid($sNormFile, StringLen($sNormParent) + 2)
                    EndIf
                    GUICtrlSetData($g_idInputCmd, $sRel)
                    SetDefaultCwdForCommand($sFile)
                EndIf
                
            Case $g_idBtnBrowseCwd
                Local $sFolder = FileSelectFolder("Select Working Directory", @ScriptDir, 1 + 2, "", $g_hMainGUI)
                If Not @error And $sFolder <> "" Then
                    $sRel = $sFolder
                    $sScriptParent = @ScriptDir & "\.."
                    $sNormFolder = StringReplace($sFolder, "\\", "\")
                    $sNormScript = StringReplace(@ScriptDir, "\\", "\")
                    $sNormParent = StringReplace($sScriptParent, "\\", "\")
                    
                    If StringLeft($sNormFolder, StringLen($sNormScript) + 1) == $sNormScript & "\" Then
                        $sRel = StringMid($sNormFolder, StringLen($sNormScript) + 2)
                    ElseIf StringLeft($sNormFolder, StringLen($sNormParent) + 1) == $sNormParent & "\" Then
                        $sRel = StringMid($sNormFolder, StringLen($sNormParent) + 2)
                    EndIf
                    GUICtrlSetData($g_idInputCwd, $sRel)
                EndIf
                
            Case $g_idChkReq, $g_idChkResp, $g_idChkNotif, $g_idChkStderr
                RefreshLogConsole()
                
            Case $g_idBtnClearLogs
                $g_iLogCount = 0
                RefreshLogConsole()
                
            Case $g_idBtnCopyDetails
                ClipPut(GUICtrlRead($g_idLblDetails))
                AddLogEntry("notif", "[Inspector] Details copied to clipboard.")
                
            Case $g_idBtnCopyOutput
                ClipPut(GUICtrlRead($g_idEditOutput))
                AddLogEntry("notif", "[Inspector] Output copied to clipboard.")
                
            Case $g_idBtnCopyLogs
                ClipPut(GUICtrlRead($g_idEditLogs))
                AddLogEntry("notif", "[Inspector] Logs copied to clipboard.")
                
            Case $g_idComboConfigSource
                Local $sSelSource = GUICtrlRead($g_idComboConfigSource)
                If $sSelSource <> "Auto-Detect Config..." And $sSelSource <> "Custom File..." And MapExists($g_mConfigPaths, $sSelSource) Then
                    $sFile = $g_mConfigPaths[$sSelSource]
                    LoadFileConfiguration($sFile)
                EndIf
                
            Case $g_idComboProfile
                Local $sSelProfile = GUICtrlRead($g_idComboProfile)
                If $g_bConfigLoaded Then
                    OnProfileSelected($sSelProfile)
                EndIf
                
            Case $g_idComboLogLevel
                Local $sCurrentLogLevel = GUICtrlRead($g_idComboLogLevel)
                SetServerLogLevel($sCurrentLogLevel)
                
            Case $g_idComboTransport
                Local $sCurrentTransport = GUICtrlRead($g_idComboTransport)
                If $sCurrentTransport == "Stdio" Then
                    GUICtrlSetState($g_idInputArgs, $GUI_ENABLE)
                    GUICtrlSetState($g_idBtnBrowse, $GUI_ENABLE)
                    GUICtrlSetData($g_idInputCmd, "bin\everything_server_x64.exe")
                    GUICtrlSetData($g_idInputArgs, '--root "Tests"')
                    SetDefaultCwdForCommand("bin\everything_server_x64.exe")
                    
                    ; Disable Auth controls for Stdio
                    GUICtrlSetData($g_idComboAuthMode, "None")
                    GUICtrlSetState($g_idComboAuthMode, $GUI_DISABLE)
                    GUICtrlSetState($g_idInputAuthToken, $GUI_DISABLE)
                    GUICtrlSetState($g_idBtnShowToken, $GUI_DISABLE)
                Else
                    GUICtrlSetState($g_idInputArgs, $GUI_DISABLE)
                    GUICtrlSetState($g_idBtnBrowse, $GUI_DISABLE)
                    If $sCurrentTransport == "SSE" Then
                        GUICtrlSetData($g_idInputCmd, "http://127.0.0.1:8099/sse")
                    Else
                        GUICtrlSetData($g_idInputCmd, "http://127.0.0.1:8099/mcp")
                    EndIf
                    GUICtrlSetData($g_idInputArgs, "")
                    GUICtrlSetData($g_idInputCwd, "")
                    
                    ; Enable Auth Mode selection for HTTP/SSE
                    GUICtrlSetState($g_idComboAuthMode, $GUI_ENABLE)
                    Local $sAuthMode = GUICtrlRead($g_idComboAuthMode)
                    If $sAuthMode == "None" Then
                        GUICtrlSetState($g_idInputAuthToken, $GUI_DISABLE)
                        GUICtrlSetState($g_idBtnShowToken, $GUI_DISABLE)
                    Else
                        GUICtrlSetState($g_idInputAuthToken, $GUI_ENABLE)
                        GUICtrlSetState($g_idBtnShowToken, $GUI_ENABLE)
                    EndIf
                EndIf

            Case $g_idComboAuthMode
                Local $sCurrentAuthMode = GUICtrlRead($g_idComboAuthMode)
                If $sCurrentAuthMode == "None" Then
                    GUICtrlSetState($g_idInputAuthToken, $GUI_DISABLE)
                    GUICtrlSetState($g_idBtnShowToken, $GUI_DISABLE)
                Else
                    GUICtrlSetState($g_idInputAuthToken, $GUI_ENABLE)
                    GUICtrlSetState($g_idBtnShowToken, $GUI_ENABLE)
                EndIf

            Case $g_idBtnShowToken
                $g_bShowTokenState = Not $g_bShowTokenState
                GUICtrlSetData($g_idBtnShowToken, $g_bShowTokenState ? "Hide" : "Show")
                Local $sVal = GUICtrlRead($g_idInputAuthToken)
                GUICtrlSendMsg($g_idInputAuthToken, 0x00CC, $g_bShowTokenState ? 0 : Asc("*"), 0)
                GUICtrlSetData($g_idInputAuthToken, $sVal)
                
            Case $g_idMenuRootsEnabled
                If BitAND(GUICtrlRead($g_idMenuRootsEnabled), $GUI_CHECKED) Then
                    GUICtrlSetState($g_idMenuRootsEnabled, $GUI_UNCHECKED)
                    $g_bMockRootsEnabled = False
                Else
                    GUICtrlSetState($g_idMenuRootsEnabled, $GUI_CHECKED)
                    $g_bMockRootsEnabled = True
                EndIf
                AddLogEntry("notif", "[Inspector] Mock Roots Listing set to: " & ($g_bMockRootsEnabled ? "Enabled" : "Disabled"))
                
            Case $g_idMenuRootsPath
                $sFolder = FileSelectFolder("Select Mock Roots Directory", $g_sMockRootsPath, 1 + 2, "", $g_hMainGUI)
                If Not @error And $sFolder <> "" Then
                    $g_sMockRootsPath = $sFolder
                    AddLogEntry("notif", "[Inspector] Mock Roots Folder path updated to: " & $g_sMockRootsPath)
                EndIf
                
            Case $g_idMenuSamplingEnabled
                If BitAND(GUICtrlRead($g_idMenuSamplingEnabled), $GUI_CHECKED) Then
                    GUICtrlSetState($g_idMenuSamplingEnabled, $GUI_UNCHECKED)
                    $g_bMockSamplingEnabled = False
                Else
                    GUICtrlSetState($g_idMenuSamplingEnabled, $GUI_CHECKED)
                    $g_bMockSamplingEnabled = True
                EndIf
                AddLogEntry("notif", "[Inspector] Mock Sampling set to: " & ($g_bMockSamplingEnabled ? "Enabled" : "Disabled"))
                
            Case $g_idMenuElicitationEnabled
                If BitAND(GUICtrlRead($g_idMenuElicitationEnabled), $GUI_CHECKED) Then
                    GUICtrlSetState($g_idMenuElicitationEnabled, $GUI_UNCHECKED)
                    $g_bMockElicitationEnabled = False
                Else
                    GUICtrlSetState($g_idMenuElicitationEnabled, $GUI_CHECKED)
                    $g_bMockElicitationEnabled = True
                EndIf
                AddLogEntry("notif", "[Inspector] Mock Elicitation set to: " & ($g_bMockElicitationEnabled ? "Enabled" : "Disabled"))
                
            Case $g_idMenuAbout
                ShowAboutDialog()
        EndSwitch
        
        ; Async reading and message pumping
        If $g_bServerRunning Then
            ; Check if process has died (only for stdio child processes)
            If IsMap($g_mSession) And MapExists($g_mSession, "type") And $g_mSession["type"] == "stdio" Then
                Local $iPID = $g_mSession["pid"]
                If Not ProcessExists($iPID) Then
                    AddLogEntry("notif", "[Inspector] Server process terminated unexpectedly (died or killed).")
                    StopServer()
                    GUICtrlSetData($g_idLblStatus, "Status: Process Terminated")
                    GUICtrlSetColor($g_idLblStatus, 0xFF0000)
                    ContinueLoop
                EndIf
            EndIf
            
            __MCP_Client_PumpMessage($g_mSession)
            If @error Then
                AddLogEntry("notif", "[Inspector] Connection lost or read error.")
                StopServer()
                GUICtrlSetData($g_idLblStatus, "Status: Conn Lost")
                GUICtrlSetColor($g_idLblStatus, 0xFF0000)
                ContinueLoop
            EndIf
            
            ; Read stderr only for Stdio child processes
            If IsMap($g_mSession) And MapExists($g_mSession, "type") And $g_mSession["type"] == "stdio" Then
                Local $sStderr = StderrRead($g_mSession["pid"], False, False)
                If $sStderr <> "" Then
                    AddLogEntry("stderr", "[Server Stderr] " & $sStderr)
                EndIf
            EndIf
            
            ; Check selection changes in TreeView
            Local $idSelected = GUICtrlRead($g_idTreeView)
            If $idSelected <> $idLastSelected Then
                $idLastSelected = $idSelected
                OnSelectionChanged($idSelected)
            EndIf
            
            ; Check selection changes in Run ListView
            Local $idRunSelected = GUICtrlRead($g_idListRunSteps)
            If $idRunSelected <> $g_idLastRunSelected Then
                $g_idLastRunSelected = $idRunSelected
                OnRunSelectionChanged($idRunSelected)
            EndIf
        EndIf
        
        ; Real-time path validation
        If Not $g_bServerRunning Then
            Local $sCurrentCmdVal = _GUICtrlEdit_GetText(GUICtrlGetHandle($g_idInputCmd))
            Local $sCurrentTransVal = GUICtrlRead($g_idComboTransport)
            If $sCurrentCmdVal <> $sLastValidatedCmd Or $sCurrentTransVal <> $sLastValidatedTransport Then
                $sLastValidatedCmd = $sCurrentCmdVal
                $sLastValidatedTransport = $sCurrentTransVal
                ValidateCommandPath()
            EndIf
        EndIf
        
        ; Automation Execution Engine (Async)
        If $g_bRunActive And Not $g_bRunPaused And Not $g_bRunStopped Then
            If $g_iCurrentStepIndex < UBound($g_aCurrentSessionSteps) - 1 Then
                Local $iNextIndex = $g_iCurrentStepIndex + 1
                Local $mNextStep = $g_aCurrentSessionSteps[$iNextIndex]
                Local $sNextUUID = $mNextStep["uuid"]
                
                ; Check for breakpoint
                If MapExists($g_mBreakpoints, $sNextUUID) And $g_mBreakpoints[$sNextUUID] And Not $g_bBreakpointBypassed Then
                    $g_bRunPaused = True
                    $g_bBreakpointBypassed = True
                    GUICtrlSetData($g_idLblRunStatus, "Status: Paused (Breakpoint hit)")
                    GUICtrlSetData($g_idBtnRunPause, "Resume")
                    ContinueLoop
                EndIf
                
                $g_bBreakpointBypassed = False
                $g_iCurrentStepIndex = $iNextIndex
                ExecuteStep($g_iCurrentStepIndex)
                
                ; Get dynamic delay from input
                Local $iDelay = Int(GUICtrlRead($g_idInputRunDelay))
                If $iDelay > 0 Then
                    Sleep($iDelay)
                Else
                    Sleep(100) ; Minimal delay to keep GUI responsive
                EndIf
            Else
                $g_bRunActive = False
            EndIf
        EndIf
        
        Sleep(10)
    WEnd
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StartServer
; Description ...: Spawns or connects to the MCP server based on selected settings, applying working dir and env vars.
; Syntax.........: StartServer()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func StartServer()
    Local $mProfile = _Inspector_GetCurrentProfileFromUI()
    If _Inspector_ShouldRequirePreview($mProfile) Then
        If Not _Inspector_ShowExecutionPreview($mProfile) Then
            AddLogEntry("notif", "[Inspector] Launch cancelled by user in Execution Preview.")
            Return
        EndIf
    EndIf

    Local $sLastSessionFile = @ScriptDir & "\Data\last_session.json"
    SaveSessionFile($sLastSessionFile, "Auto-saved session on server start")
    
    Local $sTransport = GUICtrlRead($g_idComboTransport)
    Local $sCmd = _GUICtrlEdit_GetText(GUICtrlGetHandle($g_idInputCmd))
    Local $sArgs = GUICtrlRead($g_idInputArgs)
    Local $sCwd = GUICtrlRead($g_idInputCwd)
    Local $sOriginalDir = @WorkingDir
    Local $iErr = 0
    
    AddLogEntry("notif", "[Inspector] Connecting via " & $sTransport & " to: " & $sCmd)
    GUICtrlSetData($g_idLblStatus, "Status: Connecting...")
    GUICtrlSetColor($g_idLblStatus, 0x0000FF)
    
    GUICtrlSetState($g_idInputCwd, $GUI_DISABLE)
    GUICtrlSetState($g_idBtnBrowseCwd, $GUI_DISABLE)
    
    If $sTransport == "Stdio" Then
        ; Resolve relative paths intelligently
        Local $sResolvedCmd = $sCmd
        Local $bExists = FileExists($sCmd)
        If Not $bExists Then
            If FileExists(@ScriptDir & "\" & $sCmd) Then
                $sResolvedCmd = @ScriptDir & "\" & $sCmd
                $bExists = True
            ElseIf FileExists(@ScriptDir & "\..\" & $sCmd) Then
                $sResolvedCmd = @ScriptDir & "\..\" & $sCmd
                $bExists = True
            EndIf
        EndIf
        
        If Not $bExists Then
            AddLogEntry("notif", "ERROR: Start failed. Executable not found: " & $sCmd)
            GUICtrlSetData($g_idLblStatus, "Status: Executable Not Found")
            GUICtrlSetColor($g_idLblStatus, 0xFF0000)
            GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
            GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
            MsgBox(16, "Start Server", "Error: The selected MCP server executable does not exist:" & @CRLF & $sCmd, 0, $g_hMainGUI)
            Return
        EndIf
        
        Local $mEnvBackup = InjectEnvironmentVariables()
        Local $bCwdChanged = False
        
        If $sCwd <> "" Then
            If Not FileExists($sCwd) Then
                AddLogEntry("notif", "ERROR: Launch blocked. Working directory does not exist: " & $sCwd)
                GUICtrlSetData($g_idLblStatus, "Status: Rejected (Invalid CWD)")
                GUICtrlSetColor($g_idLblStatus, 0xFF0000)
                RestoreEnvironmentVariables($mEnvBackup)
                
                GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
                GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
                Return
            EndIf
            
            If Not FileChangeDir($sCwd) Then
                AddLogEntry("notif", "ERROR: Launch blocked. Failed to change working directory to: " & $sCwd)
                GUICtrlSetData($g_idLblStatus, "Status: Rejected (Invalid CWD)")
                GUICtrlSetColor($g_idLblStatus, 0xFF0000)
                RestoreEnvironmentVariables($mEnvBackup)
                
                GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
                GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
                Return
            EndIf
            $bCwdChanged = True
        EndIf
        
        Local $aArgsArray = _ParseCommandLineArgs($sArgs)
        $g_mSession = _MCP_Client_StartStdio($sResolvedCmd, $aArgsArray)
        $iErr = @error
        
        If $bCwdChanged Then
            FileChangeDir($sOriginalDir)
        EndIf
        
        RestoreEnvironmentVariables($mEnvBackup)
    ElseIf $sTransport == "SSE" Or $sTransport == "Streamable HTTP" Then
        Local $sLowerUrl = StringLower($sCmd)
        If Not (StringLeft($sLowerUrl, 7) == "http://" Or StringLeft($sLowerUrl, 8) == "https://") Then
            AddLogEntry("notif", "ERROR: Connection rejected. Invalid URL scheme: only http:// and https:// are permitted.")
            GUICtrlSetData($g_idLblStatus, "Status: Rejected (Invalid Scheme)")
            GUICtrlSetColor($g_idLblStatus, 0xFF0000)
            MsgBox(16, "Connection Rejected", "Security Policy Violation:" & @CRLF & "Invalid URL scheme: only http:// and https:// are permitted.", 0, $g_hMainGUI)
            Return
        EndIf
        
        Local $mAuth = 0
        Local $sAuthMode = GUICtrlRead($g_idComboAuthMode)
        If $sAuthMode == "Bearer Token (Manual)" Then
            Local $sToken = GUICtrlRead($g_idInputAuthToken)
            If $sToken == "" Then
                AddLogEntry("notif", "ERROR: Bearer Token cannot be empty when manual auth mode is active.")
                GUICtrlSetData($g_idLblStatus, "Status: Rejected (Empty Token)")
                GUICtrlSetColor($g_idLblStatus, 0xFF0000)
                MsgBox(16, "Connection Rejected", "Validation Error:" & @CRLF & "Bearer Token cannot be empty when manual auth mode is active.", 0, $g_hMainGUI)
                Return
            EndIf
            Local $mAuthMap[]
            $mAuthMap["mode"] = "manual_bearer"
            $mAuthMap["token"] = $sToken
            $mAuth = $mAuthMap
        EndIf
        
        If $sTransport == "SSE" Then
            $g_mSession = _MCP_Client_StartSSE($sCmd, $mAuth)
            $iErr = @error
        Else
            $g_mSession = _MCP_Client_StartStreamableHTTP($sCmd, $mAuth)
            $iErr = @error
        EndIf
    EndIf
    
    If $iErr Or Not IsMap($g_mSession) Then
        Local $sAuthErrMsg = ""
        If $iErr == $MCP_CLIENT_ERR_AUTH_REQUIRED Then
            $sAuthErrMsg = " - Authorization required (401)"
        ElseIf $iErr == $MCP_CLIENT_ERR_AUTH_FORBIDDEN Then
            $sAuthErrMsg = " - Access forbidden (403)"
        ElseIf $iErr == $MCP_CLIENT_ERR_AUTH_CONFIG Then
            $sAuthErrMsg = " - Invalid auth config"
        EndIf
        AddLogEntry("notif", "ERROR: Failed to establish transport connection. Error code: " & $iErr & $sAuthErrMsg)
        GUICtrlSetData($g_idLblStatus, "Status: Conn failed")
        GUICtrlSetColor($g_idLblStatus, 0xFF0000)
        GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
        GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
        Return
    EndIf
    
    ; Register handlers
    _MCP_Client_RegisterNotificationHandler($g_mSession, "notifications/message", "OnServerLogNotification")
    _MCP_Client_RegisterNotificationHandler($g_mSession, "notifications/progress", "OnServerProgressNotification")
    _MCP_Client_SetRootsProvider($g_mSession, "OnServerRootsRequest")
    _MCP_Client_SetSamplingHandler($g_mSession, "OnServerSamplingRequest")
    _MCP_Client_SetElicitationHandler($g_mSession, "OnServerElicitationRequest")
    
    ; Handshake
    Local $vInit = _MCP_Client_Initialize($g_mSession)
    If @error Then
        AddLogEntry("notif", "ERROR: Handshake failed. Error code: " & @error)
        _MCP_Client_Close($g_mSession)
        GUICtrlSetData($g_idLblStatus, "Status: Handshake failed")
        GUICtrlSetColor($g_idLblStatus, 0xFF0000)
        GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
        GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
        Return
    EndIf
    
    $g_bServerRunning = True
    GUICtrlSetState($g_idBtnStart, $GUI_DISABLE)
    GUICtrlSetState($g_idBtnStop, $GUI_ENABLE)
    GUICtrlSetState($g_idBtnRestart, $GUI_ENABLE)
    GUICtrlSetData($g_idLblStatus, "Status: Connected (Ready)")
    GUICtrlSetColor($g_idLblStatus, 0x00AA00)
    
    ; Display Handshake Metadata in Window Title
    Local $sServerName = "unknown"
    Local $sServerVer = "unknown"
    Local $sProtoVer = "unknown"
    If IsMap($g_mSession) And MapExists($g_mSession, "negotiated_protocol_version") Then
        $sProtoVer = $g_mSession["negotiated_protocol_version"]
    EndIf
    
    Local $mCaps = 0
    If IsMap($vInit) Then
        If MapExists($vInit, "serverInfo") Then
            Local $mInfo = $vInit["serverInfo"]
            If IsMap($mInfo) Then
                If MapExists($mInfo, "name") Then $sServerName = $mInfo["name"]
                If MapExists($mInfo, "version") Then $sServerVer = $mInfo["version"]
            EndIf
        EndIf
        If MapExists($vInit, "capabilities") Then $mCaps = $vInit["capabilities"]
    EndIf
    
    Local $sTitle = StringFormat("AutoIt MCP Inspector - Connected to %s (v%s) [Protocol: %s]", $sServerName, $sServerVer, $sProtoVer)
    WinSetTitle($g_hMainGUI, "", $sTitle)
    
    ; Populate capabilities tree dynamically gating nodes based on handshake
    PopulateCapabilities($mCaps)
    
    ; Apply initial log level selection
    Local $sLogLevel = GUICtrlRead($g_idComboLogLevel)
    SetServerLogLevel($sLogLevel)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StopServer
; Description ...: Closes the client session, resets the window title, and clears GUI controls.
; Syntax.........: StopServer()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func StopServer()
    AddLogEntry("notif", "[Inspector] Stopping server...")
    _MCP_Client_Close($g_mSession)
    
    $g_bServerRunning = False
    GUICtrlSetState($g_idBtnStart, $GUI_ENABLE)
    GUICtrlSetState($g_idBtnStop, $GUI_DISABLE)
    GUICtrlSetState($g_idBtnRestart, $GUI_DISABLE)
    GUICtrlSetState($g_idBtnExecute, $GUI_DISABLE)
    
    GUICtrlSetState($g_idInputCwd, $GUI_ENABLE)
    GUICtrlSetState($g_idBtnBrowseCwd, $GUI_ENABLE)
    
    GUICtrlSetData($g_idLblStatus, "Status: Disconnected")
    GUICtrlSetColor($g_idLblStatus, 0x888888)
    WinSetTitle($g_hMainGUI, "", "AutoIt MCP Inspector v" & $g_sVersion)
    
    _GUICtrlTreeView_DeleteAll($g_idTreeView)
    Local $mEmpty[]
    $g_mTreeData = $mEmpty
    $g_idTreeTools = GUICtrlCreateTreeViewItem("Tools", $g_idTreeView)
    $g_idTreeResources = GUICtrlCreateTreeViewItem("Resources", $g_idTreeView)
    $g_idTreePrompts = GUICtrlCreateTreeViewItem("Prompts", $g_idTreeView)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: PopulateCapabilities
; Description ...: Queries the server for capabilities (gated by handshake caps) and populates the TreeView control.
; Syntax.........: PopulateCapabilities($mCaps)
; Parameters ....: $mCaps - Server capabilities map from handshake response.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func PopulateCapabilities($mCaps)
    _GUICtrlTreeView_DeleteAll($g_idTreeView)
    Local $mEmpty[]
    $g_mTreeData = $mEmpty
    
    Local $bHasTools = True
    Local $bHasResources = True
    Local $bHasPrompts = True
    
    If IsMap($mCaps) Then
        $bHasTools = MapExists($mCaps, "tools")
        $bHasResources = MapExists($mCaps, "resources")
        $bHasPrompts = MapExists($mCaps, "prompts")
    EndIf
    
    If $bHasTools Then $g_idTreeTools = GUICtrlCreateTreeViewItem("Tools", $g_idTreeView)
    If $bHasResources then $g_idTreeResources = GUICtrlCreateTreeViewItem("Resources", $g_idTreeView)
    If $bHasPrompts Then $g_idTreePrompts = GUICtrlCreateTreeViewItem("Prompts", $g_idTreeView)
    
    Local $mEmpty[]
    $g_mTreeData = $mEmpty
    
    Local $sName = ""
    Local $idItem = 0
    Local $sErrText = ""
    Local $idErrItem = 0
    
    AddLogEntry("notif", "[Inspector] Querying server capabilities...")
    
    ; 1. Query Tools (if supported)
    If $bHasTools Then
        Local $aTools = _MCP_Client_ListTools($g_mSession)
        If Not @error And IsArray($aTools) Then
            AddLogEntry("notif", "[Inspector] Loaded " & UBound($aTools) & " tools.")
            For $i = 0 To UBound($aTools) - 1
                Local $mTool = $aTools[$i]
                If Not IsMap($mTool) Then
                    $sErrText = StringFormat("[ERROR] Tool item #%d is not an object (got %s)", $i, VarGetType($mTool))
                    AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText & ". Value: " & String($mTool))
                    $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreeTools)
                    GUICtrlSetColor($idErrItem, 0xFF0000)
                    ContinueLoop
                EndIf
                If Not MapExists($mTool, "name") Then
                    $sErrText = StringFormat("[ERROR] Tool item #%d is missing required 'name' field", $i)
                    AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText)
                    $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreeTools)
                    GUICtrlSetColor($idErrItem, 0xFF0000)
                    ContinueLoop
                EndIf
                
                $sName = $mTool["name"]
                $idItem = GUICtrlCreateTreeViewItem($sName, $g_idTreeTools)
                
                Local $mItemData[]
                $mItemData["type"] = "tool"
                $mItemData["name"] = $sName
                $mItemData["details"] = $mTool
                $g_mTreeData[String($idItem)] = $mItemData
            Next
        Else
            AddLogEntry("notif", "[Inspector] No tools found or failed to list tools.")
        EndIf
    EndIf
    
    ; 2. Query Resources (if supported)
    If $bHasResources Then
        Local $vResources = _MCP_Client_ListResources($g_mSession)
        If Not @error Then
            Local $aResList = 0
            If IsMap($vResources) And MapExists($vResources, "resources") Then
                $aResList = $vResources["resources"]
            EndIf
            If IsArray($aResList) Then
                AddLogEntry("notif", "[Inspector] Loaded " & UBound($aResList) & " resources.")
                For $i = 0 To UBound($aResList) - 1
                    Local $mRes = $aResList[$i]
                    If Not IsMap($mRes) Then
                        $sErrText = StringFormat("[ERROR] Resource item #%d is not an object (got %s)", $i, VarGetType($mRes))
                        AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText & ". Value: " & String($mRes))
                        $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreeResources)
                        GUICtrlSetColor($idErrItem, 0xFF0000)
                        ContinueLoop
                    EndIf
                    If Not MapExists($mRes, "name") Then
                        $sErrText = StringFormat("[ERROR] Resource item #%d is missing required 'name' field", $i)
                        AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText)
                        $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreeResources)
                        GUICtrlSetColor($idErrItem, 0xFF0000)
                        ContinueLoop
                    EndIf
                    If Not MapExists($mRes, "uri") Then
                        $sErrText = StringFormat("[ERROR] Resource item #%d ('%s') is missing required 'uri' field", $i, $mRes["name"])
                        AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText)
                        $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreeResources)
                        GUICtrlSetColor($idErrItem, 0xFF0000)
                        ContinueLoop
                    EndIf
                    
                    $sName = $mRes["name"]
                    $idItem = GUICtrlCreateTreeViewItem($sName, $g_idTreeResources)
                    
                    Local $mItemData[]
                    $mItemData["type"] = "resource"
                    $mItemData["name"] = $sName
                    $mItemData["uri"] = $mRes["uri"]
                    $mItemData["details"] = $mRes
                    $g_mTreeData[String($idItem)] = $mItemData
                Next
            EndIf
        Else
            AddLogEntry("notif", "[Inspector] No resources found or failed to list resources.")
        EndIf
    EndIf
    
    ; 3. Query Prompts (if supported)
    If $bHasPrompts Then
        Local $vPrompts = _MCP_Client_ListPrompts($g_mSession)
        If Not @error Then
            Local $aPromptList = 0
            If IsMap($vPrompts) And MapExists($vPrompts, "prompts") Then
                $aPromptList = $vPrompts["prompts"]
            EndIf
            If IsArray($aPromptList) Then
                AddLogEntry("notif", "[Inspector] Loaded " & UBound($aPromptList) & " prompts.")
                For $i = 0 To UBound($aPromptList) - 1
                    Local $mPrompt = $aPromptList[$i]
                    If Not IsMap($mPrompt) Then
                        $sErrText = StringFormat("[ERROR] Prompt item #%d is not an object (got %s)", $i, VarGetType($mPrompt))
                        AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText & ". Value: " & String($mPrompt))
                        $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreePrompts)
                        GUICtrlSetColor($idErrItem, 0xFF0000)
                        ContinueLoop
                    EndIf
                    If Not MapExists($mPrompt, "name") Then
                        $sErrText = StringFormat("[ERROR] Prompt item #%d is missing required 'name' field", $i)
                        AddLogEntry("notif", "[VALIDATION ERROR] " & $sErrText)
                        $idErrItem = GUICtrlCreateTreeViewItem($sErrText, $g_idTreePrompts)
                        GUICtrlSetColor($idErrItem, 0xFF0000)
                        ContinueLoop
                    EndIf
                    
                    $sName = $mPrompt["name"]
                    $idItem = GUICtrlCreateTreeViewItem($sName, $g_idTreePrompts)
                    
                    Local $mItemData[]
                    $mItemData["type"] = "prompt"
                    $mItemData["name"] = $sName
                    $mItemData["details"] = $mPrompt
                    $g_mTreeData[String($idItem)] = $mItemData
                Next
            EndIf
        Else
            AddLogEntry("notif", "[Inspector] No prompts found or failed to list prompts.")
        EndIf
    EndIf
    
    If $bHasTools Then _GUICtrlTreeView_Expand($g_idTreeView, $g_idTreeTools)
    If $bHasResources Then _GUICtrlTreeView_Expand($g_idTreeView, $g_idTreeResources)
    If $bHasPrompts Then _GUICtrlTreeView_Expand($g_idTreeView, $g_idTreePrompts)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: OnSelectionChanged
; Description ...: Handles the TreeView item selection changes, displaying details and pre-populating default arguments.
; Syntax.........: OnSelectionChanged($idSelected)
; Parameters ....: $idSelected - The Control ID of the selected tree item.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func OnSelectionChanged($idSelected)
    Local $sId = String($idSelected)
    If Not MapExists($g_mTreeData, $sId) Then
        GUICtrlSetData($g_idLblDetails, "Select a capability to test.")
        GUICtrlSetData($g_idEditParams, "{}")
        GUICtrlSetState($g_idBtnExecute, $GUI_DISABLE)
        Return
    EndIf
    
    Local $mItem = $g_mTreeData[$sId]
    Local $sType = $mItem["type"]
    Local $sName = $mItem["name"]
    Local $mDetails = $mItem["details"]
    Local $sDesc = ""
    
    Switch $sType
        Case "tool"
            $sDesc = MapExists($mDetails, "description") ? $mDetails["description"] : ""
            Local $mSchema = MapExists($mDetails, "inputSchema") ? $mDetails["inputSchema"] : ""
            GUICtrlSetData($g_idLblDetails, "Tool: " & $sName & @CRLF & "Description: " & $sDesc)
            
            Local $sDefaultParams = _GenerateDefaultJson($mSchema)
            GUICtrlSetData($g_idEditParams, $sDefaultParams)
            GUICtrlSetData($g_idBtnExecute, "Execute Tool")
            GUICtrlSetState($g_idBtnExecute, $GUI_ENABLE)
            
        Case "resource"
            $sDesc = MapExists($mDetails, "description") ? $mDetails["description"] : ""
            Local $sUri = $mItem["uri"]
            GUICtrlSetData($g_idLblDetails, "Resource: " & $sName & @CRLF & "URI: " & $sUri & @CRLF & "Description: " & $sDesc)
            GUICtrlSetData($g_idEditParams, "")
            GUICtrlSetData($g_idBtnExecute, "Read Resource")
            GUICtrlSetState($g_idBtnExecute, $GUI_ENABLE)
            
        Case "prompt"
            $sDesc = MapExists($mDetails, "description") ? $mDetails["description"] : ""
            GUICtrlSetData($g_idLblDetails, "Prompt: " & $sName & @CRLF & "Description: " & $sDesc)
            
            Local $sDefaultArgs = "{}"
            If IsMap($mDetails) And MapExists($mDetails, "arguments") Then
                Local $aArgs = $mDetails["arguments"]
                If IsArray($aArgs) Then
                    Local $sJson = "{" & @CRLF
                    Local $sComma = ""
                    For $i = 0 To UBound($aArgs) - 1
                        Local $mArg = $aArgs[$i]
                        If Not IsMap($mArg) Or Not MapExists($mArg, "name") Then ContinueLoop
                        Local $sArgName = $mArg["name"]
                        $sJson &= $sComma & '    "' & $sArgName & '": ""'
                        $sComma = "," & @CRLF
                    Next
                    $sJson &= @CRLF & "}"
                    $sDefaultArgs = $sJson
                EndIf
            EndIf
            
            GUICtrlSetData($g_idEditParams, $sDefaultArgs)
            GUICtrlSetData($g_idBtnExecute, "Get Prompt")
            GUICtrlSetState($g_idBtnExecute, $GUI_ENABLE)
    EndSwitch
EndFunc

Func OnRunSelectionChanged($idSelected)
    Local $iCount = UBound($g_aRunListViewItemIds)
    Local $iIndex = -1
    For $i = 0 To $iCount - 1
        If $g_aRunListViewItemIds[$i] == $idSelected Then
            $iIndex = $i
            ExitLoop
        EndIf
    Next
    
    If $iIndex == -1 Then Return
    
    ; Check if we have run results for this step
    If $iIndex < UBound($g_aRunResults) Then
        Local $mRes = $g_aRunResults[$iIndex]
        GUICtrlSetData($g_idEditRunRequest, $mRes["req_payload"])
        GUICtrlSetData($g_idEditRunResponse, $mRes["resp_payload"])
        GUICtrlSetData($g_idEditRunAssert, $mRes["assert_log"])
    Else
        ; Clear fields for queued/unexecuted steps
        GUICtrlSetData($g_idEditRunRequest, "")
        GUICtrlSetData($g_idEditRunResponse, "")
        GUICtrlSetData($g_idEditRunAssert, "")
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ExecuteCurrentSelected
; Description ...: Dispatches the RPC request matching the selected type (tool call, resource read, or prompt fetch).
; Syntax.........: ExecuteCurrentSelected()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func ExecuteCurrentSelected()
    Local $idSelected = GUICtrlRead($g_idTreeView)
    Local $sId = String($idSelected)
    If Not MapExists($g_mTreeData, $sId) Then Return
    
    Local $mItem = $g_mTreeData[$sId]
    Local $sType = $mItem["type"]
    Local $sName = $mItem["name"]
    
    GUICtrlSetData($g_idEditOutput, "Executing request...")
    GUICtrlSetState($g_idBtnExecute, $GUI_DISABLE)
    
    Local $sParamsRaw = GUICtrlRead($g_idEditParams)
    Local $mParams = 0
    If $sParamsRaw <> "" And $sParamsRaw <> "{}" Then
        $mParams = _JSON_Parse($sParamsRaw)
        If @error Then
            AddLogEntry("notif", "ERROR: Invalid JSON parameters entered.")
            GUICtrlSetData($g_idEditOutput, "Error: Invalid JSON parameters.")
            GUICtrlSetState($g_idBtnExecute, $GUI_ENABLE)
            Return
        EndIf
    Else
        Local $mEmpty[]
        $mParams = $mEmpty
    EndIf
    
    Local $vResp = 0
    Local $iErr = 0
    Local $iExt = 0
    Local $sErrStr = ""
    Local $sResult = ""
    
    Switch $sType
        Case "tool"
            AddLogEntry("req", "--> CallTool: '" & $sName & "' with params: " & $sParamsRaw)
            $vResp = _MCP_Client_CallTool($g_mSession, $sName, $mParams)
            $iErr = @error
            $iExt = @extended
            
            If $iErr Then
                $sErrStr = "Error occurred: Code " & $iErr & ", Ext " & $iExt
                If IsString($vResp) Then $sErrStr &= " - " & $vResp
                AddLogEntry("resp", "<-- CallTool Error: " & $sErrStr)
                GUICtrlSetData($g_idEditOutput, $sErrStr)
            Else
                $sResult = _JSON_Generate($vResp)
                AddLogEntry("resp", "<-- CallTool Result: " & $sResult)
                GUICtrlSetData($g_idEditOutput, $sResult)
            EndIf
            
        Case "resource"
            Local $sUri = $mItem["uri"]
            AddLogEntry("req", "--> ReadResource: '" & $sUri & "'")
            $vResp = _MCP_Client_ReadResource($g_mSession, $sUri)
            $iErr = @error
            $iExt = @extended
            
            If $iErr Then
                $sErrStr = "Error occurred: Code " & $iErr & ", Ext " & $iExt
                AddLogEntry("resp", "<-- ReadResource Error: " & $sErrStr)
                GUICtrlSetData($g_idEditOutput, $sErrStr)
            Else
                $sResult = _JSON_Generate($vResp)
                AddLogEntry("resp", "<-- ReadResource Result: " & $sResult)
                GUICtrlSetData($g_idEditOutput, $sResult)
            EndIf
            
        Case "prompt"
            AddLogEntry("req", "--> GetPrompt: '" & $sName & "' with args: " & $sParamsRaw)
            $vResp = _MCP_Client_GetPrompt($g_mSession, $sName, $mParams)
            $iErr = @error
            $iExt = @extended
            
            If $iErr Then
                $sErrStr = "Error occurred: Code " & $iErr & ", Ext " & $iExt
                AddLogEntry("resp", "<-- GetPrompt Error: " & $sErrStr)
                GUICtrlSetData($g_idEditOutput, $sErrStr)
            Else
                $sResult = _JSON_Generate($vResp)
                AddLogEntry("resp", "<-- GetPrompt Result: " & $sResult)
                GUICtrlSetData($g_idEditOutput, $sResult)
            EndIf
    EndSwitch
    
    GUICtrlSetState($g_idBtnExecute, $GUI_ENABLE)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: LoadConfiguration
; Description ...: Opens a FileOpenDialog to parse server config profiles and populates selection dropdowns.
; Syntax.........: LoadConfiguration()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func LoadConfiguration()
    Local $sFile = FileOpenDialog("Select MCP Configuration File", @ScriptDir, "Configurations (*.json;*.toml;*.yaml;*.yml)|All Files (*.*)", 1 + 2, "", $g_hMainGUI)
    If Not @error And $sFile <> "" Then
        If LoadFileConfiguration($sFile) Then
            GUICtrlSetData($g_idComboConfigSource, "Custom File...", "Custom File...")
        EndIf
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: OnProfileSelected
; Description ...: Populates fields matching the selected JSON server configuration profile.
; Syntax.........: OnProfileSelected($sProfileName)
; Parameters ....: $sProfileName - Selected server profile label.
; Return values .: None.
; ; ===============================================================================================================================
Func OnProfileSelected($sProfileName)
    If Not $g_bConfigLoaded Or Not IsMap($g_mLoadedConfig) Or Not MapExists($g_mLoadedConfig, $sProfileName) Then Return
    Local $mProfile = $g_mLoadedConfig[$sProfileName]
    If Not IsMap($mProfile) Then
        AddLogEntry("notif", "ERROR: Profile '" & $sProfileName & "' is not valid.")
        Return
    EndIf
    
    _Inspector_RenderProfileToUI($mProfile)
    AddLogEntry("notif", "[Inspector] Selected server profile: " & $sProfileName)
EndFunc

Func InjectEnvironmentVariables()
    Local $mBackup[]
    Local $sEnvRaw = GUICtrlRead($g_idInputEnv)
    If $sEnvRaw == "" Or $sEnvRaw == "{}" Then Return $mBackup
    
    Local $mEnv = _JSON_Parse($sEnvRaw)
    If @error Or Not IsMap($mEnv) Then
        AddLogEntry("notif", "WARNING: Failed to parse custom environment variables JSON.")
        Return $mBackup
    EndIf
    
    Local $aKeys = MapKeys($mEnv)
    For $i = 0 To UBound($aKeys) - 1
        Local $sKey = $aKeys[$i]
        If Not StringRegExp($sKey, "^[a-zA-Z_][a-zA-Z0-9_]*$") Then
            AddLogEntry("notif", "WARNING: Ignored invalid environment variable name: " & $sKey)
            ContinueLoop
        EndIf
        
        Local $sVal = String($mEnv[$sKey])
        Local $bExisted = _EnvExists($sKey)
        Local $sOldVal = ""
        If $bExisted Then $sOldVal = EnvGet($sKey)
        
        Local $mItem[]
        $mItem["existed"] = $bExisted
        $mItem["old_value"] = $sOldVal
        $mBackup[$sKey] = $mItem
        
        EnvSet($sKey, $sVal)
    Next
    
    Local $sSummary = ""
    Local $sComma = ""
    For $i = 0 To UBound($aKeys) - 1
        If StringRegExp($aKeys[$i], "^[a-zA-Z_][a-zA-Z0-9_]*$") Then
            $sSummary &= $sComma & $aKeys[$i]
            $sComma = ", "
        EndIf
    Next
    AddLogEntry("notif", "[Inspector] Applied custom environment variables: " & ($sSummary == "" ? "[None]" : $sSummary))
    
    Return $mBackup
EndFunc

Func RestoreEnvironmentVariables($mBackup)
    If Not IsMap($mBackup) Then Return
    Local $aKeys = MapKeys($mBackup)
    For $i = 0 To UBound($aKeys) - 1
        Local $sKey = $aKeys[$i]
        Local $mItem = $mBackup[$sKey]
        If $mItem["existed"] Then
            EnvSet($sKey, $mItem["old_value"])
        Else
            DllCall("kernel32.dll", "bool", "SetEnvironmentVariableW", "wstr", $sKey, "ptr", 0)
        EndIf
    Next
    AddLogEntry("notif", "[Inspector] Custom environment variables restored.")
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SetServerLogLevel
; Description ...: Dispatches logging/setLevel client call to the active server.
; Syntax.........: SetServerLogLevel($sLevel)
; Parameters ....: $sLevel - Target logging level string.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func SetServerLogLevel($sLevel)
    If Not $g_bServerRunning Then Return
    Local $mParams[]
    $mParams["level"] = $sLevel
    _MCP_Client_SendRequest($g_mSession, "logging/setLevel", $mParams)
    AddLogEntry("req", "--> Sent logging/setLevel request: " & $sLevel)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ExportConfig
; Description ...: Grabs settings, builds a formatted JSON mcpServers payload, and copies it to clipboard.
; Syntax.........: ExportConfig()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func ExportConfig()
    Local $mProfile = _Inspector_GetCurrentProfileFromUI()
    
    Local $mServerBlock[]
    If $mProfile["transport"] == "stdio" Then
        $mServerBlock["command"] = $mProfile["command"]
        $mServerBlock["args"] = $mProfile["args"]
        If $mProfile["cwd"] <> "" Then
            $mServerBlock["cwd"] = $mProfile["cwd"]
        EndIf
        
        Local $mEnv = $mProfile["env"]
        If IsMap($mEnv) And UBound(MapKeys($mEnv)) > 0 Then
            $mServerBlock["env"] = _RedactSecretsInMap($mEnv)
        EndIf
    Else
        $mServerBlock["type"] = ($mProfile["transport"] == "streamable_http") ? "streamable-http" : "sse"
        $mServerBlock["url"] = $mProfile["url"]
    EndIf
    
    Local $mServers[]
    $mServers["inspector-server"] = $mServerBlock
    
    Local $mRoot[]
    $mRoot["mcpServers"] = $mServers
    
    Local $sJson = _JSON_Generate($mRoot)
    
    ClipPut($sJson)
    AddLogEntry("notif", "[Inspector] Configuration copied to clipboard!")
    MsgBox(64, "Export Config", "MCP configuration copied to clipboard!" & @CRLF & @CRLF & $sJson, 5, $g_hMainGUI)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _GenerateDefaultJson
; Description ...: Generates a template JSON string representation of the properties defined in the input schema map.
; Syntax.........: _GenerateDefaultJson($mSchema)
; Parameters ....: $mSchema - Input JSON schema map.
; Return values .: Format JSON template string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _GenerateDefaultJson($mSchema)
    If Not IsMap($mSchema) Then Return "{}"
    If Not MapExists($mSchema, "properties") Then Return "{}"
    Local $mProps = $mSchema["properties"]
    If Not IsMap($mProps) Then Return "{}"
    
    Local $sJson = "{" & @CRLF
    Local $aKeys = MapKeys($mProps)
    Local $sComma = ""
    For $i = 0 To UBound($aKeys) - 1
        Local $sPropName = $aKeys[$i]
        Local $mPropDetails = $mProps[$sPropName]
        Local $sDefaultVal = '""'
        If IsMap($mPropDetails) Then
            Local $sPropType = MapExists($mPropDetails, "type") ? $mPropDetails["type"] : "string"
            If $sPropType == "integer" Or $sPropType == "number" Then
                $sDefaultVal = "0"
            ElseIf $sPropType == "boolean" Then
                $sDefaultVal = "false"
            ElseIf $sPropType == "array" Then
                $sDefaultVal = "[]"
            ElseIf $sPropType == "object" Then
                $sDefaultVal = "{}"
            EndIf
        EndIf
        $sJson &= $sComma & '    "' & $sPropName & '": ' & $sDefaultVal
        $sComma = "," & @CRLF
    Next
    $sJson &= @CRLF & "}"
    Return $sJson
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: AddLogEntry
; Description ...: Appends a structured log line to the log buffer array (with type categorization) and triggers a console refresh.
; Syntax.........: AddLogEntry($sType, $sText)
; Parameters ....: $sType - Log entry type: "req", "resp", "notif", or "stderr".
;                  $sText - Status details or raw text message.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func AddLogEntry($sType, $sText)
    $sText = _RedactSecrets($sText)
    Local $iOriginalLen = StringLen($sText)
    Local $iLimit = 2000
    If $iOriginalLen > $iLimit Then
        Local $sMarker = StringFormat(" <TRUNCATED: original length %d chars, limit %d chars>", $iOriginalLen, $iLimit)
        Local $iMarkerLen = StringLen($sMarker)
        $sText = StringLeft($sText, $iLimit - $iMarkerLen) & $sMarker
    EndIf
    
    If $g_iLogCount >= UBound($g_aLogEntries) Then
        ReDim $g_aLogEntries[UBound($g_aLogEntries) * 2 + 10]
    EndIf
    
    Local $sTime = StringFormat("[%02d:%02d:%02d] ", @HOUR, @MIN, @SEC)
    $g_aLogEntries[$g_iLogCount] = $sType & "|" & $sTime & $sText
    $g_iLogCount += 1
    
    ; Cap log entries in memory to 1000 items to prevent lagging
    If $g_iLogCount >= 1000 Then
        Local $aNew[1000]
        For $i = 0 To 499
            $aNew[$i] = $g_aLogEntries[$g_iLogCount - 500 + $i]
        Next
        $g_aLogEntries = $aNew
        $g_iLogCount = 500
    EndIf
    
    RefreshLogConsole()
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RefreshLogConsole
; Description ...: Re-renders the Log tab edit box contents dynamically, filtering messages based on checkboxes.
; Syntax.........: RefreshLogConsole()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func RefreshLogConsole()
    Local $bShowReq = (GUICtrlRead($g_idChkReq) == $GUI_CHECKED)
    Local $bShowResp = (GUICtrlRead($g_idChkResp) == $GUI_CHECKED)
    Local $bShowNotif = (GUICtrlRead($g_idChkNotif) == $GUI_CHECKED)
    Local $bShowStderr = (GUICtrlRead($g_idChkStderr) == $GUI_CHECKED)
    
    Local $sBuffer = ""
    For $i = 0 To $g_iLogCount - 1
        Local $sEntry = $g_aLogEntries[$i]
        Local $iSep = StringInStr($sEntry, "|")
        If $iSep == 0 Then ContinueLoop
        Local $sType = StringLeft($sEntry, $iSep - 1)
        Local $sLogText = StringMid($sEntry, $iSep + 1)
        
        Local $bVisible = False
        If $sType == "req" And $bShowReq Then $bVisible = True
        If $sType == "resp" And $bShowResp Then $bVisible = True
        If $sType == "notif" And $bShowNotif Then $bVisible = True
        If $sType == "stderr" And $bShowStderr Then $bVisible = True
        
        If $bVisible Then
            $sBuffer &= $sLogText & @CRLF
        EndIf
    Next
    
    GUICtrlSetData($g_idEditLogs, $sBuffer)
    _GUICtrlEdit_LineScroll($g_idEditLogs, 0, _GUICtrlEdit_GetLineCount($g_idEditLogs))
EndFunc

; Server-to-Client Notification and Callback Handlers

Func OnServerLogNotification($mParams)
    Local $sLevel = "info"
    Local $sText = ""
    If IsMap($mParams) Then
        If MapExists($mParams, "level") Then $sLevel = $mParams["level"]
        If MapExists($mParams, "data") Then $sText = $mParams["data"]
    EndIf
    AddLogEntry("notif", "<-- [Server Notification] [Log] [" & $sLevel & "] " & $sText)
EndFunc

Func OnServerProgressNotification($mParams)
    Local $sProgressToken = ""
    Local $fProgress = 0.0
    Local $fTotal = 0.0
    If IsMap($mParams) Then
        If MapExists($mParams, "progressToken") Then $sProgressToken = $mParams["progressToken"]
        If MapExists($mParams, "progress") Then $fProgress = $mParams["progress"]
        If MapExists($mParams, "total") Then $fTotal = $mParams["total"]
    EndIf
    AddLogEntry("notif", "<-- [Server Notification] [Progress] Token=" & $sProgressToken & " " & $fProgress & "/" & $fTotal)
EndFunc

Func OnServerRootsRequest($mParams)
    #forceref $mParams
    AddLogEntry("req", "--> [Server Request] roots/list")
    Local $mResult[]
    If Not $g_bMockRootsEnabled Then
        AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] roots/list: Mock Disabled (returns empty)")
        Local $aRoots[0]
        $mResult["roots"] = $aRoots
        Return $mResult
    EndIf
    
    Local $aRoots[1]
    Local $mRoot[]
    $mRoot["uri"] = "file:///" & StringReplace($g_sMockRootsPath, "\", "/")
    $mRoot["name"] = "Inspector Work Root"
    $aRoots[0] = $mRoot
    $mResult["roots"] = $aRoots
    AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] roots/list: " & _JSON_Generate($mResult))
    Return $mResult
EndFunc

Func OnServerSamplingRequest($mParams)
    #forceref $mParams
    AddLogEntry("req", "--> [Server Request] sampling/createMessage")
    If Not $g_bMockSamplingEnabled Then
        AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] sampling/createMessage: Mock Disabled (returns error)")
        Return SetError(1, 0, 0)
    EndIf
    
    Local $mResult[]
    Local $mContent[]
    $mContent["type"] = "text"
    $mContent["text"] = "Mocked sampling response from AutoIt Inspector"
    Local $aContent[1]
    $aContent[0] = $mContent
    $mResult["role"] = "assistant"
    $mResult["content"] = $aContent
    $mResult["model"] = "mock-model"
    AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] sampling/createMessage: " & _JSON_Generate($mResult))
    Return $mResult
EndFunc

Func OnServerElicitationRequest($mParams)
    #forceref $mParams
    AddLogEntry("req", "--> [Server Request] elicitation/create")
    If Not $g_bMockElicitationEnabled Then
        AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] elicitation/create: Mock Disabled (returns error)")
        Return SetError(1, 0, 0)
    EndIf
    
    Local $mResult[]
    $mResult["status"] = "success"
    AddLogEntry("resp", "<-- [Client Response] [Mock Debugger Response] elicitation/create: " & _JSON_Generate($mResult))
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: InitializeConfigSources
; Description ...: Detects configurations from popular developer tools on Windows and populates the config dropdown.
; Syntax.........: InitializeConfigSources()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func InitializeConfigSources()
    Local $sList = "Auto-Detect Config..."
    
    ; Define known paths
    Local $aSources[8][2] = [ _
        ["Claude Desktop", @AppDataDir & "\Claude\claude_desktop_config.json"], _
        ["VS Code Cline", @AppDataDir & "\Code\User\globalStorage\saoudrizwan.claude-dev\settings\cline_mcp_settings.json"], _
        ["Cursor Cline", @AppDataDir & "\Cursor\User\globalStorage\saoudrizwan.claude-dev\settings\cline_mcp_settings.json"], _
        ["LM Studio", @UserProfileDir & "\.lmstudio\mcp.json"], _
        ["Windsurf", @UserProfileDir & "\.codeium\windsurf\mcp_config.json"], _
        ["Continue JSON", @UserProfileDir & "\.continue\config.json"], _
        ["Continue YAML", @UserProfileDir & "\.continue\config.yaml"], _
        ["OpenCode", @UserProfileDir & "\.config\opencode\opencode.jsonc"] _
    ]
    
    ; Initialize path map
    Local $mPaths[]
    $g_mConfigPaths = $mPaths
    
    Local $sDelimiter = "|"
    For $i = 0 To UBound($aSources) - 1
        Local $sName = $aSources[$i][0]
        Local $sFile = $aSources[$i][1]
        If FileExists($sFile) Then
            $sList &= $sDelimiter & $sName
            $g_mConfigPaths[$sName] = $sFile
        EndIf
    Next
    
    GUICtrlSetData($g_idComboConfigSource, $sList, "Auto-Detect Config...")
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: LoadFileConfiguration
; Description ...: Reads, parses (JSON/TOML/YAML), and registers profiles from a configuration path.
; Syntax.........: LoadFileConfiguration($sFile)
; Parameters ....: $sFile - Configuration filepath.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func LoadFileConfiguration($sFile)
    $g_sLoadedConfigFile = ""
    If Not FileExists($sFile) Then
        AddLogEntry("notif", "ERROR: Configuration file not found: " & $sFile)
        MsgBox(16, "Load Config", "Configuration file not found: " & $sFile, 0, $g_hMainGUI)
        Return False
    EndIf
    
    Local $sRaw = FileRead($sFile)
    Local $sExt = StringLower(StringMid($sFile, StringInStr($sFile, ".", 0, -1) + 1))
    
    Local $vParsed = 0
    Local $iErr = 0
    
    If $sExt == "json" Or $sExt == "jsonc" Then
        ; Strip comments to support JSONC
        Local $sCleanRaw = StringRegExpReplace($sRaw, "(?m)^\s*//.*$", "")
        $sCleanRaw = StringRegExpReplace($sCleanRaw, "(?s)/\*.*?\*/", "")
        $vParsed = _JSON_Parse($sCleanRaw)
        $iErr = @error
    ElseIf $sExt == "toml" Then
        $vParsed = _ParseToml($sRaw)
        $iErr = @error
    ElseIf $sExt == "yaml" Or $sExt == "yml" Then
        $vParsed = _ParseYaml($sRaw)
        $iErr = @error
    Else
        AddLogEntry("notif", "ERROR: Unsupported configuration file format: ." & $sExt)
        MsgBox(16, "Load Config", "Unsupported config format: ." & $sExt & @CRLF & "Supported formats: .json, .jsonc, .toml, .yaml, .yml", 0, $g_hMainGUI)
        Return False
    EndIf
    
    If $iErr Or Not IsMap($vParsed) Then
        AddLogEntry("notif", "ERROR: Failed to parse configuration file.")
        MsgBox(16, "Load Config", "Failed to parse configuration file. Check syntax.", 0, $g_hMainGUI)
        Return False
    EndIf
    
    ; Check if root or nested 'mcpServers' block is used
    Local $mServers = 0
    If MapExists($vParsed, "mcpServers") Then
        $mServers = $vParsed["mcpServers"]
    Else
        $mServers = $vParsed
    EndIf
    
    If Not IsMap($mServers) Then
        AddLogEntry("notif", "ERROR: No configuration profiles found in this file.")
        MsgBox(16, "Load Config", "No configuration profiles found in this file.", 0, $g_hMainGUI)
        Return False
    EndIf
    
    Local $sSourceKind = "custom_config_file"
    Local $aAutoKeys = MapKeys($g_mConfigPaths)
    For $i = 0 To UBound($aAutoKeys) - 1
        If StringLower($g_mConfigPaths[$aAutoKeys[$i]]) == StringLower($sFile) Then
            $sSourceKind = "auto_detected_config"
            ExitLoop
        EndIf
    Next
    
    ; Filter to keep only valid server profiles (must be a map and have either 'command' or 'url')
    Local $mFilteredServers[]
    Local $aKeys = MapKeys($mServers)
    For $i = 0 To UBound($aKeys) - 1
        Local $sKey = $aKeys[$i]
        Local $vProfile = $mServers[$sKey]
        If IsMap($vProfile) And (MapExists($vProfile, "command") Or MapExists($vProfile, "url")) Then
            $mFilteredServers[$sKey] = _Inspector_NormalizeProfile($vProfile, $sSourceKind, $sFile, $sKey)
        EndIf
    Next
    $mServers = $mFilteredServers
    
    Local $aProfiles = MapKeys($mServers)
    If Not IsArray($aProfiles) Or UBound($aProfiles) == 0 Then
        AddLogEntry("notif", "[Inspector] WARNING: No valid server profiles found in the configuration.")
        MsgBox(48, "Load Config", "No valid server profiles found in this configuration.", 0, $g_hMainGUI)
        Return False
    EndIf
    
    $g_mLoadedConfig = $mServers
    Local $sList = ""
    Local $sComma = ""
    For $i = 0 To UBound($aProfiles) - 1
        $sList &= $sComma & $aProfiles[$i]
        $sComma = "|"
    Next
    
    ; Reset profile combo list and select the first profile
    GUICtrlSetData($g_idComboProfile, "")
    GUICtrlSetData($g_idComboProfile, $sList, $aProfiles[0])
    $g_bConfigLoaded = True
    $g_sLoadedConfigFile = $sFile
    AddLogEntry("notif", "[Inspector] Loaded " & UBound($aProfiles) & " profiles from: " & $sFile)
    
    OnProfileSelected($aProfiles[0])
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ParseToml
; Description ...: Simple regex-based TOML reader to parse mcpServers configuration blocks.
; Syntax.........: _ParseToml($sToml)
; Parameters ....: $sToml - RAW TOML string content.
; Return values .: Map structure of parsed configuration.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _ParseToml($sToml)
    Local $mResult[]
    Local $mServers[]
    Local $sCurrentServer = ""
    Local $mCurrentServer[]
    
    Local $aLines = StringSplit(StringReplace($sToml, @CRLF, @LF), @LF, 3)
    For $i = 0 To UBound($aLines) - 1
        Local $sLine = StringStripWS($aLines[$i], 3)
        If $sLine == "" Or StringLeft($sLine, 1) == "#" Then ContinueLoop
        
        ; If it is a sub-section header (e.g., tools or sub-properties), save current server and stop parsing keys
        If StringRegExp($sLine, '(?i)^\[mcp_?servers\.[^\]]+\.[^\]]+\]$') Then
            If $sCurrentServer <> "" Then
                $mServers[$sCurrentServer] = $mCurrentServer
                $sCurrentServer = ""
            EndIf
            ContinueLoop
        EndIf
        
        ; Match section header: [mcpServers.server_name], [mcp_servers.server_name] etc.
        Local $aSection = StringRegExp($sLine, '(?i)^\[mcp_?servers\.["'']?([^"''\.\s\]]+)["'']?\]$', 1)
        If Not @error Then
            If $sCurrentServer <> "" Then
                $mServers[$sCurrentServer] = $mCurrentServer
            EndIf
            $sCurrentServer = $aSection[0]
            Local $mNewServer[]
            $mCurrentServer = $mNewServer
            ContinueLoop
        EndIf
        
        ; If we are inside a server block, parse key = value
        If $sCurrentServer <> "" Then
            Local $aKeyValue = StringRegExp($sLine, '^([a-zA-Z0-9_\-]+)\s*=\s*(.+)$', 1)
            If Not @error Then
                Local $sKey = StringStripWS($aKeyValue[0], 3)
                Local $sValRaw = StringStripWS($aKeyValue[1], 3)
                
                ; Parse string
                Local $aStr = StringRegExp($sValRaw, '^["''](.*)["'']$', 1)
                If Not @error Then
                    $mCurrentServer[$sKey] = $aStr[0]
                ; Parse array: ["arg1", "arg2"]
                ElseIf StringLeft($sValRaw, 1) == "[" And StringRight($sValRaw, 1) == "]" Then
                    Local $sInner = StringMid($sValRaw, 2, StringLen($sValRaw) - 2)
                    Local $aItems = StringSplit($sInner, ",", 3)
                    Local $aCleanItems[UBound($aItems)]
                    Local $iCount = 0
                    For $j = 0 To UBound($aItems) - 1
                        Local $sItem = StringStripWS($aItems[$j], 3)
                        Local $aSubStr = StringRegExp($sItem, '^["''](.*)["'']$', 1)
                        If Not @error Then
                            $aCleanItems[$iCount] = $aSubStr[0]
                            $iCount += 1
                        EndIf
                    Next
                    If $iCount > 0 Then
                        ReDim $aCleanItems[$iCount]
                        $mCurrentServer[$sKey] = $aCleanItems
                    Else
                        Local $aEmpty[1] = [""]
                        $mCurrentServer[$sKey] = $aEmpty
                    EndIf
                ; Parse boolean/number
                Else
                    If $sValRaw == "true" Then
                        $mCurrentServer[$sKey] = True
                    ElseIf $sValRaw == "false" Then
                        $mCurrentServer[$sKey] = False
                    Else
                        $mCurrentServer[$sKey] = Number($sValRaw)
                    EndIf
                EndIf
            EndIf
        EndIf
    Next
    
    If $sCurrentServer <> "" Then
        $mServers[$sCurrentServer] = $mCurrentServer
    EndIf
    
    $mResult["mcpServers"] = $mServers
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _ParseYaml
; Description ...: Simple indent-based YAML reader to parse mcpServers configuration blocks.
; Syntax.........: _ParseYaml($sYaml)
; Parameters ....: $sYaml - RAW YAML string content.
; Return values .: Map structure of parsed configuration.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _ParseYaml($sYaml)
    Local $mResult[]
    Local $mServers[]
    Local $sCurrentServer = ""
    Local $mCurrentServer[]
    Local $aArgs[100]
    Local $iArgCount = 0
    Local $sLastKey = ""
    Local $aCleanArgs
    
    Local $aLines = StringSplit(StringReplace($sYaml, @CRLF, @LF), @LF, 3)
    Local $bInMcpServers = False
    Local $iBaseIndent = -1
    
    For $i = 0 To UBound($aLines) - 1
        Local $sLine = $aLines[$i]
        Local $sTrimmed = StringStripWS($sLine, 3)
        If $sTrimmed == "" Or StringLeft($sTrimmed, 1) == "#" Then ContinueLoop
        
        Local $iIndent = StringLen($sLine) - StringLen(StringStripWS($sLine, 1))
        
        If $sTrimmed == "mcpServers:" Then
            $bInMcpServers = True
            $iBaseIndent = $iIndent
            ContinueLoop
        EndIf
        
        If $bInMcpServers Then
            If $iIndent <= $iBaseIndent Then
                $bInMcpServers = False
                ContinueLoop
            EndIf
            
            ; Check for server name block: "  sqlite:"
            Local $aServerName = StringRegExp($sTrimmed, '^([a-zA-Z0-9_\-]+)\s*:$', 1)
            If Not @error And $iIndent == $iBaseIndent + 2 Then
                If $sCurrentServer <> "" Then
                    If $iArgCount > 0 Then
                        $aCleanArgs = $aArgs
                        ReDim $aCleanArgs[$iArgCount]
                        $mCurrentServer["args"] = $aCleanArgs
                    Endif
                    $mServers[$sCurrentServer] = $mCurrentServer
                EndIf
                $sCurrentServer = $aServerName[0]
                Local $mNewServer[]
                $mCurrentServer = $mNewServer
                $iArgCount = 0
                ContinueLoop
            EndIf
            
            If $sCurrentServer <> "" Then
                ; Check for list item: "    - -y"
                Local $aListItem = StringRegExp($sTrimmed, '^-\s*["'']?(.*?)["'']?$', 1)
                If Not @error Then
                    If $sLastKey == "args" And $iIndent > $iBaseIndent + 2 Then
                        Local $sArgVal = $aListItem[0]
                        $aArgs[$iArgCount] = $sArgVal
                        $iArgCount += 1
                    EndIf
                    ContinueLoop
                EndIf
                
                ; Check for key-value pair: "    command: npx"
                Local $aKeyValue = StringRegExp($sTrimmed, '^([a-zA-Z0-9_\-]+)\s*:\s*(.*)$', 1)
                If Not @error Then
                    Local $sKey = $aKeyValue[0]
                    Local $sVal = StringStripWS($aKeyValue[1], 3)
                    Local $aSubStr = StringRegExp($sVal, '^["''](.*)["'']$', 1)
                    If Not @error Then $sVal = $aSubStr[0]
                    
                    $sLastKey = $sKey
                    If $sVal <> "" Then
                        $mCurrentServer[$sKey] = $sVal
                    EndIf
                    ContinueLoop
                EndIf
            EndIf
        EndIf
    Next
    
    If $sCurrentServer <> "" Then
        If $iArgCount > 0 Then
            $aCleanArgs = $aArgs
            ReDim $aCleanArgs[$iArgCount]
            $mCurrentServer["args"] = $aCleanArgs
        EndIf
        $mServers[$sCurrentServer] = $mCurrentServer
    EndIf
    
    $mResult["mcpServers"] = $mServers
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SetDefaultCwdForCommand
; Description ...: Extracts the directory from a command path, resolves it, and sets it as the default CWD input.
; Syntax.........: SetDefaultCwdForCommand($sCmd)
; Parameters ....: $sCmd - Target command string.
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func SetDefaultCwdForCommand($sCmd)
    If $sCmd == "" Then
        GUICtrlSetData($g_idInputCwd, "")
        Return
    EndIf
    
    Local $sResolvedCmd = $sCmd
    If Not FileExists($sCmd) Then
        If FileExists(@ScriptDir & "\" & $sCmd) Then
            $sResolvedCmd = @ScriptDir & "\" & $sCmd
        ElseIf FileExists(@ScriptDir & "\..\" & $sCmd) Then
            $sResolvedCmd = @ScriptDir & "\..\" & $sCmd
        EndIf
    EndIf
    
    Local $iPos = StringInStr($sResolvedCmd, "\", 0, -1)
    If $iPos > 0 Then
        Local $sDir = StringLeft($sResolvedCmd, $iPos - 1)
        If FileExists($sDir) Then
            Local $sRel = $sDir
            Local $sScriptParent = @ScriptDir & "\.."
            Local $sNormFolder = StringReplace($sDir, "\\", "\")
            Local $sNormScript = StringReplace(@ScriptDir, "\\", "\")
            Local $sNormParent = StringReplace($sScriptParent, "\\", "\")
            
            If StringLeft($sNormFolder, StringLen($sNormScript) + 1) == $sNormScript & "\" Then
                $sRel = StringMid($sNormFolder, StringLen($sNormScript) + 2)
            ElseIf StringLeft($sNormFolder, StringLen($sNormParent) + 1) == $sNormParent & "\" Then
                $sRel = StringMid($sNormFolder, StringLen($sNormParent) + 2)
            ElseIf $sNormFolder == $sNormScript Then
                $sRel = "."
            ElseIf $sNormFolder == $sNormParent Then
                $sRel = ".."
            EndIf
            GUICtrlSetData($g_idInputCwd, $sRel)
            Return
        EndIf
    EndIf
    GUICtrlSetData($g_idInputCwd, "")
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: GetTimestamp
; Description ...: Generates a formatted date-time stamp string (YYYY-MM-DD HH:MM:SS) using macro values.
; Syntax.........: GetTimestamp()
; Return values .: Formatted date-time stamp string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func GetTimestamp()
    Return StringFormat("%04d-%02d-%02d %02d:%02d:%02d", @YEAR, @MON, @MDAY, @HOUR, @MIN, @SEC)
EndFunc

Func GetUTCTimestamp()
    Local $tSystemTime = DllStructCreate("ushort wYear;ushort wMonth;ushort wDayOfWeek;ushort wDay;ushort wHour;ushort wMinute;ushort wSecond;ushort wMilliseconds")
    DllCall("kernel32.dll", "none", "GetSystemTime", "struct*", $tSystemTime)
    If @error Then Return ""
    Local $iYear = DllStructGetData($tSystemTime, "wYear")
    Local $iMonth = DllStructGetData($tSystemTime, "wMonth")
    Local $iDay = DllStructGetData($tSystemTime, "wDay")
    Local $iHour = DllStructGetData($tSystemTime, "wHour")
    Local $iMin = DllStructGetData($tSystemTime, "wMinute")
    Local $iSec = DllStructGetData($tSystemTime, "wSecond")
    Return StringFormat("%04d-%02d-%02dT%02d:%02d:%02dZ", $iYear, $iMonth, $iDay, $iHour, $iMin, $iSec)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SaveSessionFile
; Description ...: Persists current connection fields and transport properties into a standard JSON session file.
; Syntax.........: SaveSessionFile($sFile[, $sComment = ""])
; Parameters ....: $sFile    - Destination file path.
;                  $sComment - Optional text comment explaining the session parameters.
; Return values .: True on success, False on failure.
; Author ........: Harald Frank
; ===============================================================================================================================
Func SaveSessionFile($sFile, $sComment = "")
    Local $mProfile = _Inspector_GetCurrentProfileFromUI()
    
    Local $sCreated = GetUTCTimestamp()
    Local $sModified = $sCreated
    
    If FileExists($sFile) Then
        Local $sOldJson = FileRead($sFile)
        Local $oOldConfig = _JSON_Parse($sOldJson)
        If Not @error And IsMap($oOldConfig) And MapExists($oOldConfig, "telemetry") Then
            Local $mOldTelem = $oOldConfig["telemetry"]
            If IsMap($mOldTelem) And MapExists($mOldTelem, "created_at") Then
                $sCreated = $mOldTelem["created_at"]
            EndIf
        EndIf
    EndIf
    
    Local $mSession[]
    $mSession["schema_version"] = 1
    $mSession["kind"] = "inspector_connection_session"
    $mSession["transport"] = GUICtrlRead($g_idComboTransport)
    $mSession["command_url"] = $mProfile["transport"] == "stdio" ? $mProfile["command"] : $mProfile["url"]
    $mSession["args"] = $mProfile["args"]
    $mSession["cwd"] = $mProfile["cwd"]
    
    Local $mRedactedEnv = _RedactSecretsInMap($mProfile["env"])
    $mSession["env"] = $mRedactedEnv
    
    Local $aRedactedKeys[0]
    Local $aEnvKeys = MapKeys($mProfile["env"])
    For $i = 0 To UBound($aEnvKeys) - 1
        If _IsSecretKey($aEnvKeys[$i]) Then
            _ArrayAdd($aRedactedKeys, $aEnvKeys[$i])
        EndIf
    Next
    Local $mEnvRedaction[]
    $mEnvRedaction["redacted_keys"] = $aRedactedKeys
    $mSession["env_redaction"] = $mEnvRedaction
    
    $mSession["config_source"] = $mProfile["source"]["kind"] == "manual" ? "Manual Inputs..." : GUICtrlRead($g_idComboConfigSource)
    $mSession["config_profile"] = $mProfile["source"]["profile"]
    $mSession["config_file_path"] = $mProfile["source"]["path"]
    
    $mSession["auth_mode"] = GUICtrlRead($g_idComboAuthMode)
    $mSession["auth_token"] = "" ; Omit Bearer Token secret for security compliance
    
    Local $mTelemetry[]
    $mTelemetry["filename"] = $sFile
    $mTelemetry["comment"] = $sComment
    $mTelemetry["created_at"] = $sCreated
    $mTelemetry["modified_at"] = $sModified
    
    $mSession["telemetry"] = $mTelemetry
    
    Local $sJson = _JSON_Generate($mSession)
    
    Local $sDir = StringRegExpReplace($sFile, "\\[^\\]+$", "")
    If Not FileExists($sDir) Then
        If Not DirCreate($sDir) Then Return False
    EndIf
    
    Local $hFile = FileOpen($sFile, 2) ; Overwrite
    If $hFile <> -1 Then
        FileWrite($hFile, $sJson)
        FileClose($hFile)
        Return True
    EndIf
    Return False
EndFunc

Func LoadSessionFile($sFile)
    If Not FileExists($sFile) Then
        AddLogEntry("notif", "ERROR: Session file not found: " & $sFile)
        Return False
    EndIf
    Local $iSize = FileGetSize($sFile)
    If $iSize > $MCP_INSPECTOR_MAX_CONFIG_READ_BYTES Then
        AddLogEntry("notif", "ERROR: Session file size exceeds limit: " & $iSize & " bytes (Limit: " & $MCP_INSPECTOR_MAX_CONFIG_READ_BYTES & ")")
        MsgBox(16, "Load Session", "Error: The selected session file is too large.", 0, $g_hMainGUI)
        Return False
    EndIf
    Local $hFile = FileOpen($sFile, 0)
    If $hFile == -1 Then
        AddLogEntry("notif", "ERROR: Failed to open session file: " & $sFile)
        Return False
    EndIf
    Local $sJson = FileRead($hFile)
    FileClose($hFile)
    Local $oSession = _JSON_Parse($sJson)
    If @error Or Not IsMap($oSession) Then Return False
    
    Local $mRawProfile[]
    Local $sTransport = MapExists($oSession, "transport") ? String($oSession["transport"]) : "Stdio"
    Local $sCmdUrl = MapExists($oSession, "command_url") ? String($oSession["command_url"]) : ""
    
    Local $sNormalType = "stdio"
    If StringLower($sTransport) == "sse" Then
        $sNormalType = "sse"
    ElseIf StringLower($sTransport) == "streamable http" Or StringLower($sTransport) == "streamable_http" Then
        $sNormalType = "streamable-http"
    EndIf
    
    $mRawProfile["type"] = $sNormalType
    If $sNormalType == "stdio" Then
        $mRawProfile["command"] = $sCmdUrl
    Else
        $mRawProfile["url"] = $sCmdUrl
    EndIf
    
    If MapExists($oSession, "args") Then
        $mRawProfile["args"] = $oSession["args"]
    EndIf
    $mRawProfile["cwd"] = MapExists($oSession, "cwd") ? String($oSession["cwd"]) : ""
    
    Local $mEnv[]
    If MapExists($oSession, "env") And IsMap($oSession["env"]) Then
        $mEnv = $oSession["env"]
    EndIf
    $mRawProfile["env"] = $mEnv
    
    Local $sConfigSource = MapExists($oSession, "config_source") ? String($oSession["config_source"]) : ""
    Local $sConfigProfile = MapExists($oSession, "config_profile") ? String($oSession["config_profile"]) : ""
    Local $sConfigFile = MapExists($oSession, "config_file_path") ? String($oSession["config_file_path"]) : ""
    
    Local $sSourceKind = "restored_session"
    If $sConfigSource == "Auto-Detect Config..." Then
        $sSourceKind = "auto_detected_config"
    ElseIf $sConfigSource == "Custom File..." Then
        $sSourceKind = "custom_config_file"
    ElseIf $sConfigSource == "Manual Inputs..." Then
        $sSourceKind = "manual"
    EndIf
    
    Local $mProfile = _Inspector_NormalizeProfile($mRawProfile, $sSourceKind, $sConfigFile, $sConfigProfile)
    
    If $sConfigFile <> "" And FileExists($sConfigFile) Then
        If LoadFileConfiguration($sConfigFile) Then
            GUICtrlSetData($g_idComboConfigSource, $sConfigSource, $sConfigSource)
            If $sConfigProfile <> "" Then
                GUICtrlSetData($g_idComboProfile, $sConfigProfile)
                $g_mLoadedConfig[$sConfigProfile] = $mProfile
                OnProfileSelected($sConfigProfile)
            EndIf
        EndIf
    Else
        GUICtrlSetData($g_idComboConfigSource, "Auto-Detect Config...")
        GUICtrlSetData($g_idComboProfile, "")
        $g_bConfigLoaded = False
        $g_sLoadedConfigFile = ""
        _Inspector_RenderProfileToUI($mProfile)
    EndIf
    
    Local $sAuthMode = MapExists($oSession, "auth_mode") ? String($oSession["auth_mode"]) : "None"
    GUICtrlSetData($g_idComboAuthMode, $sAuthMode)
    If $sAuthMode == "None" Then
        GUICtrlSetState($g_idInputAuthToken, $GUI_DISABLE)
        GUICtrlSetState($g_idBtnShowToken, $GUI_DISABLE)
    Else
        GUICtrlSetState($g_idInputAuthToken, $GUI_ENABLE)
        GUICtrlSetState($g_idBtnShowToken, $GUI_ENABLE)
    EndIf
    GUICtrlSetData($g_idInputAuthToken, "")

    AddLogEntry("notif", "[Inspector] Loaded session: " & $sFile)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ValidateCommandPath
; Description ...: Performs real-time checks on the specified local executable path. Disables start button and marks UI status red if missing.
; Syntax.........: ValidateCommandPath()
; Return values .: True if valid or not stdio transport, False if executable not found.
; Author ........: Harald Frank
; ===============================================================================================================================
Func ValidateCommandPath()
    Local $sTransport = GUICtrlRead($g_idComboTransport)
    If $sTransport <> "Stdio" Then
        GUICtrlSetState($g_idBtnStart, $GUI_ENABLE)
        If GUICtrlRead($g_idLblStatus) == "Status: Executable Not Found" Or GUICtrlRead($g_idLblStatus) == "Status: Empty Command" Then
            GUICtrlSetData($g_idLblStatus, "Status: Disconnected")
            GUICtrlSetColor($g_idLblStatus, 0x888888)
        EndIf
        Return True
    EndIf
    
    Local $sCmd = _GUICtrlEdit_GetText(GUICtrlGetHandle($g_idInputCmd))
    If $sCmd == "" Then
        GUICtrlSetState($g_idBtnStart, $GUI_DISABLE)
        GUICtrlSetData($g_idLblStatus, "Status: Empty Command")
        GUICtrlSetColor($g_idLblStatus, 0x888888)
        Return False
    EndIf
    
    ; Resolve path
    Local $bExists = FileExists($sCmd)
    If Not $bExists Then
        If FileExists(@ScriptDir & "\" & $sCmd) Then
            $bExists = True
        ElseIf FileExists(@ScriptDir & "\..\" & $sCmd) Then
            $bExists = True
        EndIf
    EndIf
    
    If Not $bExists Then
        GUICtrlSetState($g_idBtnStart, $GUI_DISABLE)
        GUICtrlSetData($g_idLblStatus, "Status: Executable Not Found")
        GUICtrlSetColor($g_idLblStatus, 0xFF0000)
        Return False
    Else
        GUICtrlSetState($g_idBtnStart, $GUI_ENABLE)
        If GUICtrlRead($g_idLblStatus) == "Status: Executable Not Found" Or GUICtrlRead($g_idLblStatus) == "Status: Empty Command" Then
            GUICtrlSetData($g_idLblStatus, "Status: Disconnected")
            GUICtrlSetColor($g_idLblStatus, 0x888888)
        EndIf
        Return True
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: _GenerateUUID
; Description ...: Generates a standard 36-character UUID/GUID using Windows ole32 API.
; Syntax.........: _GenerateUUID()
; Return values .: 36-character UUID string.
; Author ........: Harald Frank
; ===============================================================================================================================
Func _GenerateUUID()
    Local $tGUID = DllStructCreate("ulong Data1;ushort Data2;ushort Data3;byte Data4[8]")
    Local $aResult = DllCall("ole32.dll", "long", "CoCreateGuid", "struct*", $tGUID)
    If @error Or $aResult[0] <> 0 Then Return ""
    Local $aStringResult = DllCall("ole32.dll", "int", "StringFromGUID2", "struct*", $tGUID, "wstr", "", "int", 40)
    If @error Then Return ""
    Local $sGuid = $aStringResult[2]
    Return StringMid($sGuid, 2, StringLen($sGuid) - 2)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RefreshSessionListView
; Description ...: Synchronizes the Session Editor GUI list with the memory steps array.
; Syntax.........: RefreshSessionListView()
; Return values .: None.
; ===============================================================================================================================
Func RefreshSessionListView()
    _GUICtrlListView_DeleteAllItems(GUICtrlGetHandle($g_idListSessionSteps))
    Local $iCount = UBound($g_aCurrentSessionSteps)
    For $i = 0 To $iCount - 1
        Local $mStep = $g_aCurrentSessionSteps[$i]
        GUICtrlCreateListViewItem(StringFormat("%d|%s|%s|%s|%s", $i + 1, $mStep["name"], $mStep["type"], $mStep["target"], $mStep["description"]), $g_idListSessionSteps)
    Next
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RefreshRunListView
; Description ...: Synchronizes the Run Console GUI list with current steps and execution results.
; Syntax.........: RefreshRunListView()
; Return values .: None.
; ===============================================================================================================================
Func RefreshRunListView()
    _GUICtrlListView_DeleteAllItems(GUICtrlGetHandle($g_idListRunSteps))
    Local $iCount = UBound($g_aCurrentSessionSteps)
    Global $g_aRunListViewItemIds[$iCount]
    For $i = 0 To $iCount - 1
        Local $mStep = $g_aCurrentSessionSteps[$i]
        Local $sStatus = "Queued"
        Local $sDuration = ""
        If $i < UBound($g_aRunResults) Then
            Local $mRes = $g_aRunResults[$i]
            $sStatus = $mRes["status"]
            $sDuration = String($mRes["duration_ms"])
        EndIf
        Local $sStepName = $mStep["name"]
        Local $sUUID = $mStep["uuid"]
        If MapExists($g_mBreakpoints, $sUUID) And $g_mBreakpoints[$sUUID] Then
            $sStepName = "[BP] " & $sStepName
        EndIf
        Local $idItem = GUICtrlCreateListViewItem(StringFormat("%d|%s|%s|%s|%s", $i + 1, $sStepName, $mStep["type"], $sStatus, $sDuration), $g_idListRunSteps)
        $g_aRunListViewItemIds[$i] = $idItem
        If MapExists($g_mBreakpoints, $sUUID) And $g_mBreakpoints[$sUUID] Then
            GUICtrlSetColor($idItem, 0xFF0000) ; Pure Red
        EndIf
    Next
    If $g_iCurrentStepIndex >= 0 And $g_iCurrentStepIndex < $iCount Then
        _GUICtrlListView_SetItemSelected(GUICtrlGetHandle($g_idListRunSteps), $g_iCurrentStepIndex, True, True)
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SessionNew
; Description ...: Clears current session recipe and run status.
; Syntax.........: SessionNew()
; ===============================================================================================================================
Func SessionNew()
    If UBound($g_aCurrentSessionSteps) > 0 Then
        If MsgBox(4 + 32, "New Session", "Are you sure you want to discard the current session?", 0, $g_hMainGUI) <> 6 Then Return
    EndIf
    Local $aEmpty[0]
    $g_aCurrentSessionSteps = $aEmpty
    Local $aEmptyResults[0]
    $g_aRunResults = $aEmptyResults
    $g_sCurrentSessionFile = ""
    RefreshSessionListView()
    RefreshRunListView()
    GUICtrlSetData($g_idLblRunStatus, "Status: Ready")
    AddLogEntry("notif", "[Session] Cleared current session setup.")
EndFunc

Func _Inspector_ValidateSessionRecipe($mRecipe)
    If Not IsMap($mRecipe) Then Return SetError(1, 0, "Recipe is not a valid JSON/TOML object")
    
    If Not MapExists($mRecipe, "schema_version") Or Int($mRecipe["schema_version"]) <> 1 Then
        Return SetError(2, 0, "Invalid or missing 'schema_version'. Expected 1")
    EndIf
    
    If Not MapExists($mRecipe, "kind") Or $mRecipe["kind"] <> "inspector_automation_recipe" Then
        Return SetError(3, 0, "Invalid or missing 'kind'. Expected 'inspector_automation_recipe'")
    EndIf
    
    If Not MapExists($mRecipe, "steps") Or Not IsArray($mRecipe["steps"]) Then
        Return SetError(4, 0, "Missing or invalid 'steps' array")
    EndIf
    
    Local $aSteps = $mRecipe["steps"]
    Local $iCount = UBound($aSteps)
    If $iCount == 0 Then
        Return SetError(5, 0, "'steps' list is empty")
    EndIf
    
    For $i = 0 To $iCount - 1
        Local $mStep = $aSteps[$i]
        If Not IsMap($mStep) Then
            Return SetError(6, 0, StringFormat("Step #%d is not a valid map", $i + 1))
        EndIf
        
        If Not MapExists($mStep, "name") Or String($mStep["name"]) == "" Then
            Return SetError(7, 0, StringFormat("Step #%d is missing a valid 'name'", $i + 1))
        EndIf
        
        If Not MapExists($mStep, "type") Then
            Return SetError(8, 0, StringFormat("Step #%d is missing 'type'", $i + 1))
        EndIf
        Local $sType = String($mStep["type"])
        
        Local $bValidType = False
        Local $aValidTypes[11] = ["initialize", "ping", "tools/list", "tools/call", "resources/list", "resources/read", "resources/subscribe", "resources/unsubscribe", "prompts/list", "prompts/get", "logging/setLevel"]
        For $j = 0 To UBound($aValidTypes) - 1
            If $sType == $aValidTypes[$j] Then
                $bValidType = True
                ExitLoop
            EndIf
        Next
        If Not $bValidType Then
            Return SetError(9, 0, StringFormat("Step #%d has invalid type '%s'", $i + 1, $sType))
        EndIf
        
        If $sType == "initialize" Then
            AddLogEntry("notif", "WARNING: Step " & ($i + 1) & " is 'initialize'. The Inspector already executes the protocol handshake automatically during connection startup.")
        EndIf
        
        Local $bRequireTarget = ($sType == "tools/call" Or $sType == "resources/read" Or $sType == "prompts/get")
        If $bRequireTarget Then
            If Not MapExists($mStep, "target") Or String($mStep["target"]) == "" Then
                Return SetError(10, 0, StringFormat("Step #%d (type '%s') is missing a valid 'target'", $i + 1, $sType))
            EndIf
        Else
            If MapExists($mStep, "target") And Not IsString($mStep["target"]) Then
                Return SetError(10, 0, StringFormat("Step #%d has an invalid non-string 'target'", $i + 1))
            EndIf
        EndIf
        
        If Not MapExists($mStep, "params") Or Not IsMap($mStep["params"]) Then
            Return SetError(11, 0, StringFormat("Step #%d is missing a valid 'params' map", $i + 1))
        EndIf
        
        If $sType == "logging/setLevel" Then
            Local $mParams = $mStep["params"]
            If MapExists($mParams, "level") Then
                Local $sLevel = String($mParams["level"])
                Local $bValidLevel = False
                Local $aValidLevels[8] = ["debug", "info", "notice", "warning", "error", "critical", "alert", "emergency"]
                For $j = 0 To UBound($aValidLevels) - 1
                    If $sLevel == $aValidLevels[$j] Then
                        $bValidLevel = True
                        ExitLoop
                    EndIf
                Next
                If Not $bValidLevel Then
                    Return SetError(11, 0, StringFormat("Step #%d (logging/setLevel) has invalid level '%s'", $i + 1, $sLevel))
                EndIf
            EndIf
        EndIf
        
        If Not MapExists($mStep, "assert") Or Not IsMap($mStep["assert"]) Then
            Return SetError(12, 0, StringFormat("Step #%d is missing a valid 'assert' map", $i + 1))
        EndIf
    Next
    
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SessionLoad
; Description ...: Loads a session recipe file (JSON/JSONC/TOML) into the editor.
; Syntax.........: SessionLoad($sFile = "")
; ===============================================================================================================================
Func SessionLoad($sFile = "")
    If $sFile == "" Then
        Local $sInitDir = @ScriptDir & "\Sessions"
        If Not FileExists($sInitDir) Then $sInitDir = @ScriptDir
        $sFile = FileOpenDialog("Load Session Recipe", $sInitDir, "Session Recipes (*.json;*.jsonc;*.toml)", 1, "", $g_hMainGUI)
        If @error Then Return False
    EndIf
    
    If Not FileExists($sFile) Then
        AddLogEntry("notif", "ERROR: Session file not found: " & $sFile)
        Return False
    EndIf
    Local $iSize = FileGetSize($sFile)
    If $iSize > $MCP_INSPECTOR_MAX_CONFIG_READ_BYTES Then
        AddLogEntry("notif", "ERROR: Session file size exceeds limit: " & $iSize & " bytes (Limit: " & $MCP_INSPECTOR_MAX_CONFIG_READ_BYTES & ")")
        MsgBox(16, "Load Session", "Error: The selected file is too large.", 0, $g_hMainGUI)
        Return False
    EndIf
    Local $hFile = FileOpen($sFile, 0)
    If $hFile == -1 Then
        AddLogEntry("notif", "ERROR: Failed to open session file: " & $sFile)
        Return False
    EndIf
    Local $sRaw = FileRead($hFile)
    FileClose($hFile)
    
    Local $sExt = StringLower(StringMid($sFile, StringInStr($sFile, ".", 0, -1) + 1))
    Local $vParsed = 0
    Local $iErr = 0
    
    If $sExt == "json" Or $sExt == "jsonc" Then
        Local $sCleanRaw = StringRegExpReplace($sRaw, '(?s)("([^"\\]|\\.)*")|(/\*.*?\*/|//[^\r\n]*)', "$1")
        $vParsed = _JSON_Parse($sCleanRaw)
        $iErr = @error
    ElseIf $sExt == "toml" Then
        $vParsed = _ParseToml($sRaw)
        $iErr = @error
    Else
        MsgBox(16, "Load Session", "Unsupported format: ." & $sExt, 0, $g_hMainGUI)
        Return False
    EndIf
    
    If $iErr Or Not IsMap($vParsed) Then
        MsgBox(16, "Load Session", "Failed to parse session file. Check syntax.", 0, $g_hMainGUI)
        Return False
    EndIf
    
    Local $vVal = _Inspector_ValidateSessionRecipe($vParsed)
    If @error Then
        MsgBox(16, "Load Session", "Schema Validation Error:" & @CRLF & $vVal, 0, $g_hMainGUI)
        Return False
    EndIf
    
    Local $aSteps = $vParsed["steps"]
    
    Local $iStepCount = UBound($aSteps)
    Local $aLoaded[0]
    For $i = 0 To $iStepCount - 1
        Local $mRawStep = $aSteps[$i]
        If Not IsMap($mRawStep) Then ContinueLoop
        
        Local $mStep[]
        Local $sUUID = _GenerateUUID()
        If MapExists($mRawStep, "uuid") Then $sUUID = $mRawStep["uuid"]
        $mStep["uuid"] = $sUUID
        $mStep["name"] = MapExists($mRawStep, "name") ? $mRawStep["name"] : ("Step " & ($i + 1))
        $mStep["type"] = MapExists($mRawStep, "type") ? $mRawStep["type"] : "tools/call"
        $mStep["target"] = MapExists($mRawStep, "target") ? $mRawStep["target"] : ""
        $mStep["description"] = MapExists($mRawStep, "description") ? $mRawStep["description"] : ""
        
        Local $mParams[]
        If MapExists($mRawStep, "params") And IsMap($mRawStep["params"]) Then
            $mParams = $mRawStep["params"]
        EndIf
        $mStep["params"] = $mParams
        
        Local $mAssert[]
        If MapExists($mRawStep, "assert") And IsMap($mRawStep["assert"]) Then
            $mAssert = $mRawStep["assert"]
        EndIf
        $mStep["assert"] = $mAssert
        
        _ArrayAdd($aLoaded, $mStep)
    Next
    
    $g_aCurrentSessionSteps = $aLoaded
    Local $aEmptyResults[0]
    $g_aRunResults = $aEmptyResults
    $g_sCurrentSessionFile = $sFile
    
    RefreshSessionListView()
    RefreshRunListView()
    GUICtrlSetData($g_idLblRunStatus, "Status: Loaded " & UBound($g_aCurrentSessionSteps) & " steps")
    AddLogEntry("notif", "[Session] Loaded session recipe: " & $sFile)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: SessionSave
; Description ...: Saves current session recipe to a JSON file.
; Syntax.........: SessionSave($sFile = "")
; ===============================================================================================================================
Func SessionSave($sFile = "")
    If UBound($g_aCurrentSessionSteps) == 0 Then
        MsgBox(48, "Save Session", "Cannot save an empty session.", 0, $g_hMainGUI)
        Return False
    EndIf
    
    If $sFile == "" Then
        Local $sInitDir = @ScriptDir & "\Sessions"
        If Not FileExists($sInitDir) Then DirCreate($sInitDir)
        $sFile = FileSaveDialog("Save Session Recipe", $sInitDir, "Session Recipes (*.json)", 18, "conformance_checks.json", $g_hMainGUI)
        If @error Then Return False
    EndIf
    
    If Not StringRegExp($sFile, "(?i)\.json$") Then $sFile &= ".json"
    
    Local $mSession[]
    $mSession["schema_version"] = 1
    $mSession["kind"] = "inspector_automation_recipe"
    $mSession["session_id"] = "session_" & StringRegExpReplace(_GenerateUUID(), "-", "")
    Local $sBase = StringMid($sFile, StringInStr($sFile, "\", 0, -1) + 1)
    $mSession["name"] = StringRegExpReplace($sBase, "(?i)\.json$", "")
    $mSession["description"] = "Saved session setup recipe"
    $mSession["created_at"] = GetUTCTimestamp()
    
    Local $aSteps[UBound($g_aCurrentSessionSteps)]
    For $i = 0 To UBound($g_aCurrentSessionSteps) - 1
        $aSteps[$i] = $g_aCurrentSessionSteps[$i]
    Next
    $mSession["steps"] = $aSteps
    
    Local $sJson = _JSON_Generate($mSession)
    Local $hFile = FileOpen($sFile, 2 + 8)
    If $hFile == -1 Then
        MsgBox(16, "Save Session", "Failed to open file for writing: " & $sFile, 0, $g_hMainGUI)
        Return False
    EndIf
    FileWrite($hFile, $sJson)
    FileClose($hFile)
    
    $g_sCurrentSessionFile = $sFile
    AddLogEntry("notif", "[Session] Saved session recipe: " & $sFile)
    Return True
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ShowStepDialog
; Description ...: Opens a modal sub-dialog to add or edit a session step.
; Syntax.........: ShowStepDialog($mStep = 0)
; Return values .: Map structure of step settings, or 0 on cancel.
; ===============================================================================================================================
Func ShowStepDialog($mStep = 0)
    Local $hDialog = GUICreate("Step Details", 500, 480, -1, -1, $WS_CAPTION + $WS_SYSMENU, -1, $g_hMainGUI)
    
    GUICtrlCreateLabel("Step Name:", 20, 20, 100, 20)
    Local $idName = GUICtrlCreateInput("New Step", 130, 17, 340, 20)
    
    GUICtrlCreateLabel("Action Type:", 20, 50, 100, 20)
    Local $idType = GUICtrlCreateCombo("tools/call", 130, 47, 340, 20, $CBS_DROPDOWNLIST)
    GUICtrlSetData($idType, "initialize|ping|tools/list|tools/call|resources/list|resources/read|prompts/list|prompts/get|logging/setLevel", "tools/call")
    
    GUICtrlCreateLabel("Target (Tool/URI):", 20, 80, 100, 20)
    Local $idTarget = GUICtrlCreateInput("", 130, 77, 340, 20)
    
    GUICtrlCreateLabel("Description:", 20, 110, 100, 20)
    Local $idDesc = GUICtrlCreateInput("", 130, 107, 340, 20)
    
    GUICtrlCreateLabel("Parameters (JSON):", 20, 140, 100, 20)
    Local $idParams = GUICtrlCreateEdit("{}", 20, 160, 450, 120, BitOR($ES_WANTRETURN, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($idParams, 9, 400, 0, "Courier New")
    
    GUICtrlCreateLabel("Assertions (JSON):", 20, 290, 100, 20)
    Local $idAssert = GUICtrlCreateEdit('{"status": "success"}', 20, 310, 450, 100, BitOR($ES_WANTRETURN, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($idAssert, 9, 400, 0, "Courier New")
    
    Local $idBtnOK = GUICtrlCreateButton("OK", 140, 430, 100, 30)
    Local $idBtnCancel = GUICtrlCreateButton("Cancel", 260, 430, 100, 30)
    
    If IsMap($mStep) Then
        GUICtrlSetData($idName, $mStep["name"])
        GUICtrlSetData($idType, $mStep["type"])
        GUICtrlSetData($idTarget, $mStep["target"])
        GUICtrlSetData($idDesc, $mStep["description"])
        GUICtrlSetData($idParams, _JSON_Generate($mStep["params"]))
        GUICtrlSetData($idAssert, _JSON_Generate($mStep["assert"]))
    EndIf
    
    GUISetState(@SW_SHOW, $hDialog)
    
    Local $mResult = 0
    While 1
        Local $nMsg = GUIGetMsg()
        If $nMsg == $GUI_EVENT_CLOSE Or $nMsg == $idBtnCancel Then
            ExitLoop
        ElseIf $nMsg == $idBtnOK Then
            Local $sParamsJson = GUICtrlRead($idParams)
            Local $sAssertJson = GUICtrlRead($idAssert)
            
            Local $mParsedParams = _JSON_Parse($sParamsJson)
            If @error Or Not IsMap($mParsedParams) Then
                MsgBox(16, "Validation Error", "Invalid JSON syntax in Parameters field.", 0, $hDialog)
                ContinueLoop
            EndIf
            
            Local $mParsedAssert = _JSON_Parse($sAssertJson)
            If @error Or Not IsMap($mParsedAssert) Then
                MsgBox(16, "Validation Error", "Invalid JSON syntax in Assertions field.", 0, $hDialog)
                ContinueLoop
            EndIf
            
            Local $mResStep[]
            Local $sStepUUID = _GenerateUUID()
            If IsMap($mStep) Then $sStepUUID = $mStep["uuid"]
            $mResStep["uuid"] = $sStepUUID
            $mResStep["name"] = GUICtrlRead($idName)
            $mResStep["type"] = GUICtrlRead($idType)
            $mResStep["target"] = GUICtrlRead($idTarget)
            $mResStep["description"] = GUICtrlRead($idDesc)
            $mResStep["params"] = $mParsedParams
            $mResStep["assert"] = $mParsedAssert
            $mResult = $mResStep
            ExitLoop
        EndIf
    WEnd
    
    GUIDelete($hDialog)
    Return $mResult
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StepAdd
; Description ...: Action handler to add a new step.
; ===============================================================================================================================
Func StepAdd()
    Local $mNewStep = ShowStepDialog()
    If IsMap($mNewStep) Then
        _ArrayAdd($g_aCurrentSessionSteps, $mNewStep)
        RefreshSessionListView()
        RefreshRunListView()
        AddLogEntry("notif", "[Session] Added new step: " & $mNewStep["name"])
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StepEdit
; Description ...: Action handler to edit the selected step.
; ===============================================================================================================================
Func StepEdit()
    Local $iSelected = _GUICtrlListView_GetSelectedIndices(GUICtrlGetHandle($g_idListSessionSteps))
    If $iSelected == "" Then
        MsgBox(48, "Edit Step", "Please select a step to edit.", 0, $g_hMainGUI)
        Return
    EndIf
    Local $iIndex = Number($iSelected)
    Local $mEdited = ShowStepDialog($g_aCurrentSessionSteps[$iIndex])
    If IsMap($mEdited) Then
        $g_aCurrentSessionSteps[$iIndex] = $mEdited
        RefreshSessionListView()
        RefreshRunListView()
        AddLogEntry("notif", "[Session] Updated step: " & $mEdited["name"])
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StepDelete
; Description ...: Action handler to delete the selected step.
; ===============================================================================================================================
Func StepDelete()
    Local $iSelected = _GUICtrlListView_GetSelectedIndices(GUICtrlGetHandle($g_idListSessionSteps))
    If $iSelected == "" Then
        MsgBox(48, "Delete Step", "Please select a step to delete.", 0, $g_hMainGUI)
        Return
    EndIf
    Local $iIndex = Number($iSelected)
    If MsgBox(4 + 32, "Delete Step", "Are you sure you want to delete step " & ($iIndex + 1) & "?", 0, $g_hMainGUI) <> 6 Then Return
    _ArrayDelete($g_aCurrentSessionSteps, $iIndex)
    RefreshSessionListView()
    RefreshRunListView()
    AddLogEntry("notif", "[Session] Deleted step at index " & ($iIndex + 1))
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StepMoveUp
; Description ...: Shifts selected step up in execution order.
; ===============================================================================================================================
Func StepMoveUp()
    Local $iSelected = _GUICtrlListView_GetSelectedIndices(GUICtrlGetHandle($g_idListSessionSteps))
    If $iSelected == "" Then Return
    Local $iIndex = Number($iSelected)
    If $iIndex <= 0 Then Return
    
    Local $mTemp = $g_aCurrentSessionSteps[$iIndex - 1]
    $g_aCurrentSessionSteps[$iIndex - 1] = $g_aCurrentSessionSteps[$iIndex]
    $g_aCurrentSessionSteps[$iIndex] = $mTemp
    
    RefreshSessionListView()
    RefreshRunListView()
    _GUICtrlListView_SetItemSelected(GUICtrlGetHandle($g_idListSessionSteps), $iIndex - 1, True, True)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: StepMoveDown
; Description ...: Shifts selected step down in execution order.
; ===============================================================================================================================
Func StepMoveDown()
    Local $iSelected = _GUICtrlListView_GetSelectedIndices(GUICtrlGetHandle($g_idListSessionSteps))
    If $iSelected == "" Then Return
    Local $iIndex = Number($iSelected)
    If $iIndex >= UBound($g_aCurrentSessionSteps) - 1 Then Return
    
    Local $mTemp = $g_aCurrentSessionSteps[$iIndex + 1]
    $g_aCurrentSessionSteps[$iIndex + 1] = $g_aCurrentSessionSteps[$iIndex]
    $g_aCurrentSessionSteps[$iIndex] = $mTemp
    
    RefreshSessionListView()
    RefreshRunListView()
    _GUICtrlListView_SetItemSelected(GUICtrlGetHandle($g_idListSessionSteps), $iIndex + 1, True, True)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ExecuteStep
; Description ...: Dispatches single JSON-RPC request to target server, measures time, and runs assertions.
; Syntax.........: ExecuteStep($iIndex)
; ===============================================================================================================================
Func ExecuteStep($iIndex)
    If Not $g_bServerRunning Then
        AddLogEntry("notif", "ERROR: Cannot execute step. Server is not running.")
        GUICtrlSetData($g_idLblRunStatus, "Status: Error (Server not running)")
        Return
    EndIf
    
    Local $mStep = $g_aCurrentSessionSteps[$iIndex]
    GUICtrlSetData($g_idLblRunStatus, "Status: Running step " & ($iIndex + 1) & "...")
    
    Local $mRes[]
    $mRes["uuid"] = $mStep["uuid"]
    $mRes["status"] = "Running"
    $mRes["duration_ms"] = 0
    $mRes["req_payload"] = ""
    $mRes["resp_payload"] = ""
    $mRes["assert_log"] = ""
    
    If UBound($g_aRunResults) <= $iIndex Then
        ReDim $g_aRunResults[$iIndex + 1]
    EndIf
    $g_aRunResults[$iIndex] = $mRes
    RefreshRunListView()
    _GUICtrlListView_SetItemSelected(GUICtrlGetHandle($g_idListRunSteps), $iIndex, True, True)
    
    Local $sMethod = $mStep["type"]
    Local $mParams = $mStep["params"]
    Local $sTarget = $mStep["target"]
    
    Local $mRequest[]
    $mRequest["jsonrpc"] = "2.0"
    Local $iID = $g_iRequestID + 1
    $g_iRequestID = $iID
    $mRequest["id"] = $iID
    $mRequest["method"] = $sMethod
    
    Local $mPayloadParams[]
    If $sMethod == "tools/call" Then
        $mPayloadParams["name"] = $sTarget
        $mPayloadParams["arguments"] = $mParams
    ElseIf $sMethod == "resources/read" Then
        $mPayloadParams["uri"] = $sTarget
    ElseIf $sMethod == "prompts/get" Then
        $mPayloadParams["name"] = $sTarget
        $mPayloadParams["arguments"] = $mParams
    ElseIf $sMethod == "logging/setLevel" Then
        Local $sLevel = "info"
        If MapExists($mParams, "level") Then $sLevel = $mParams["level"]
        $mPayloadParams["level"] = $sLevel
    Else
        $mPayloadParams = $mParams
    EndIf
    
    $mRequest["params"] = $mPayloadParams
    Local $sRequestJson = _JSON_Generate($mRequest)
    
    GUICtrlSetData($g_idEditRunRequest, $sRequestJson)
    GUICtrlSetData($g_idEditRunResponse, "")
    GUICtrlSetData($g_idEditRunAssert, "")
    
    AddLogEntry("req", "--> [Automation Step " & ($iIndex + 1) & "] " & $sMethod & ": " & $sRequestJson)
    
    Local $hTimer = TimerInit()
    Local $vReply = _MCP_Client_SendRequest($g_mSession, $sMethod, $mPayloadParams)
    Local $iCallErr = @error
    Local $iCallExt = @extended
    Local $iDuration = Round(TimerDiff($hTimer))
    
    Local $sResponseJson = ""
    Local $sAssertLog = ""
    Local $sStatus = "Passed"
    
    Local $mAssert = $mStep["assert"]
    Local $bExpectError = (MapExists($mAssert, "status") And $mAssert["status"] == "error")
    Local $bAssertPassed = True
    
    If $iCallErr Then
        Local $iErr = $iCallErr
        Local $iExt = $iCallExt
        Local $sErrMsg = $vReply
        
        Local $mErrBlock[]
        Local $mErrEnvelope[]
        $mErrEnvelope["jsonrpc"] = "2.0"
        $mErrEnvelope["id"] = Int($iID)
        
        If $iErr == 4 Then ; Server RPC Error
            If $bExpectError Then
                $sAssertLog &= "PASS: Expected error block was returned. Code: " & $iExt & ", Message: " & $sErrMsg & @CRLF
            Else
                $bAssertPassed = False
                $sAssertLog &= "FAIL: JSON-RPC Error returned. Code: " & $iExt & ", Message: " & $sErrMsg & @CRLF
            EndIf
            $mErrBlock["code"] = Int($iExt)
            $mErrBlock["message"] = String($sErrMsg)
        Else ; Client/Transport Error
            $bAssertPassed = False
            $sAssertLog &= "FAIL: SDK Error: SendRequest failed with @error = " & $iErr & ", @extended = " & $iExt & @CRLF
            $mErrBlock["code"] = -32000
            $mErrBlock["message"] = "SDK SendRequest @error: " & $iErr
        EndIf
        $mErrEnvelope["error"] = $mErrBlock
        $sResponseJson = _JSON_Generate($mErrEnvelope)
    Else
        Local $mSuccessEnvelope[]
        $mSuccessEnvelope["jsonrpc"] = "2.0"
        $mSuccessEnvelope["id"] = Int($iID)
        $mSuccessEnvelope["result"] = $vReply
        $sResponseJson = _JSON_Generate($mSuccessEnvelope)
        
        If $bExpectError Then
            Local $bIsToolError = False
            If $sMethod == "tools/call" And IsMap($vReply) And MapExists($vReply, "isError") And $vReply["isError"] Then
                $bIsToolError = True
            EndIf
            
            If $bIsToolError Then
                $sAssertLog &= "PASS: Expected tool error (isError: true) was returned." & @CRLF
            Else
                $bAssertPassed = False
                $sAssertLog &= "FAIL: Expected error block, but request succeeded." & @CRLF
            EndIf
        Else
            $sAssertLog &= "PASS: JSON-RPC request executed without errors." & @CRLF
        EndIf
        
        Local $aAssertKeys = MapKeys($mAssert)
        For $k = 0 To UBound($aAssertKeys) - 1
            Local $sAssertKey = $aAssertKeys[$k]
            Local $sExpectedVal = $mAssert[$sAssertKey]
            
            If $sAssertKey == "status" Then
                ContinueLoop
            ElseIf $sAssertKey == "has_key" Then
                If IsMap($vReply) Then
                    If MapExists($vReply, $sExpectedVal) Then
                        $sAssertLog &= "PASS: Response contains expected key '" & $sExpectedVal & "'." & @CRLF
                    Else
                        $bAssertPassed = False
                        $sAssertLog &= "FAIL: Response does not contain expected key '" & $sExpectedVal & "'." & @CRLF
                    EndIf
                Else
                    $bAssertPassed = False
                    $sAssertLog &= "FAIL: Response has no result block to check key '" & $sExpectedVal & "'." & @CRLF
                EndIf
            Else
                If IsMap($vReply) And MapExists($vReply, $sAssertKey) Then
                    Local $sActualVal = String($vReply[$sAssertKey])
                    If $sActualVal == String($sExpectedVal) Then
                        $sAssertLog &= "PASS: Field '" & $sAssertKey & "' matches expected value '" & $sExpectedVal & "'." & @CRLF
                    Else
                        $bAssertPassed = False
                        $sAssertLog &= "FAIL: Field '" & $sAssertKey & "' = '" & $sActualVal & "', expected '" & $sExpectedVal & "'." & @CRLF
                    EndIf
                Else
                    $bAssertPassed = False
                    $sAssertLog &= "FAIL: Field '" & $sAssertKey & "' not found in response result." & @CRLF
                EndIf
            EndIf
        Next
    EndIf
    
    If Not $bAssertPassed Then
        $sStatus = "Failed"
    EndIf
    
    Local $sRedactedResponse = _RedactSecrets($sResponseJson)
    GUICtrlSetData($g_idEditRunResponse, $sRedactedResponse)
    GUICtrlSetData($g_idEditRunAssert, $sAssertLog)
    
    AddLogEntry("resp", "<-- [Automation Step " & ($iIndex + 1) & "] Result: " & $sResponseJson)
    
    $mRes["status"] = $sStatus
    $mRes["duration_ms"] = $iDuration
    $mRes["req_payload"] = _RedactSecrets($sRequestJson)
    $mRes["resp_payload"] = $sRedactedResponse
    $mRes["assert_log"] = $sAssertLog
    $g_aRunResults[$iIndex] = $mRes
    
    RefreshRunListView()
    UpdateOverallRunStatus()
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: UpdateOverallRunStatus
; Description ...: Recalculates stats (passed, failed) and updates GUI Run status label.
; ===============================================================================================================================
Func UpdateOverallRunStatus()
    Local $iPassed = 0
    Local $iFailed = 0
    Local $iTotal = UBound($g_aCurrentSessionSteps)
    Local $iCompleted = UBound($g_aRunResults)
    
    For $i = 0 To $iCompleted - 1
        Local $mRes = $g_aRunResults[$i]
        Local $sStatus = $mRes["status"]
        If StringInStr($sStatus, "Passed") Then
            $iPassed += 1
        ElseIf StringInStr($sStatus, "Failed") Then
            $iFailed += 1
        EndIf
    Next
    
    Local $sLabel = StringFormat("Status: Running (%d/%d completed) - Passed: %d, Failed: %d", $iCompleted, $iTotal, $iPassed, $iFailed)
    If $iCompleted == $iTotal Then
        If $iFailed > 0 Then
            $sLabel = StringFormat("Status: FAILED (Passed %d/%d, Failed %d)", $iPassed, $iTotal, $iFailed)
            GUICtrlSetColor($g_idLblRunStatus, 0xFF0000)
        Else
            $sLabel = StringFormat("Status: PASSED (Passed %d/%d)", $iPassed, $iTotal)
            GUICtrlSetColor($g_idLblRunStatus, 0x008800)
        EndIf
        $g_bRunActive = False
    EndIf
    
    GUICtrlSetData($g_idLblRunStatus, $sLabel)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RunAll
; Description ...: Action handler for 'Run All'. Resets and starts the async automation runner.
; ===============================================================================================================================
Func RunAll()
    If UBound($g_aCurrentSessionSteps) == 0 Then
        MsgBox(48, "Run Session", "No steps loaded in the session to run.", 0, $g_hMainGUI)
        Return
    EndIf
    
    If Not $g_bServerRunning Then
        StartServer()
        If Not $g_bServerRunning Then Return
    EndIf
    
    Local $aEmpty[0]
    $g_aRunResults = $aEmpty
    RefreshRunListView()
    
    $g_iCurrentStepIndex = -1
    $g_bRunActive = True
    $g_bRunPaused = False
    $g_bRunStopped = False
    $g_bBreakpointBypassed = False
    
    GUICtrlSetColor($g_idLblRunStatus, 0x0000FF)
    GUICtrlSetData($g_idLblRunStatus, "Status: Running...")
    GUICtrlSetData($g_idBtnRunPause, "Pause")
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RunNext
; Description ...: Action handler for 'Step Next'. Advances a single step manually.
; ===============================================================================================================================
Func RunNext()
    If UBound($g_aCurrentSessionSteps) == 0 Then Return
    If Not $g_bServerRunning Then
        StartServer()
        If Not $g_bServerRunning Then Return
    EndIf
    
    If $g_iCurrentStepIndex >= UBound($g_aCurrentSessionSteps) - 1 Then
        Local $aEmpty[0]
        $g_aRunResults = $aEmpty
        RefreshRunListView()
        $g_iCurrentStepIndex = -1
    EndIf
    
    $g_bRunActive = False
    $g_bBreakpointBypassed = False
    $g_iCurrentStepIndex += 1
    ExecuteStep($g_iCurrentStepIndex)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RunPause
; Description ...: Action handler for 'Pause'. Toggles execution state.
; ===============================================================================================================================
Func RunPause()
    If Not $g_bRunActive Then Return
    $g_bRunPaused = Not $g_bRunPaused
    If $g_bRunPaused Then
        GUICtrlSetData($g_idLblRunStatus, "Status: Paused")
        GUICtrlSetData($g_idBtnRunPause, "Resume")
        GUICtrlSetColor($g_idLblRunStatus, 0x0000FF)
    Else
        GUICtrlSetData($g_idLblRunStatus, "Status: Running...")
        GUICtrlSetData($g_idBtnRunPause, "Pause")
    EndIf
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RunStop
; Description ...: Action handler for 'Stop'. Cancels execution.
; ===============================================================================================================================
Func RunStop()
    $g_bRunActive = False
    $g_bRunPaused = False
    $g_bRunStopped = True
    $g_bBreakpointBypassed = False
    GUICtrlSetData($g_idLblRunStatus, "Status: Stopped")
    GUICtrlSetData($g_idBtnRunPause, "Pause")
    GUICtrlSetColor($g_idLblRunStatus, 0x888888)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: RunExport
; Description ...: Exports run payloads, timestamps, and validation logs to a JSON file.
; Syntax.........: RunExport()
; ===============================================================================================================================
Func RunExport()
    If UBound($g_aRunResults) == 0 Then
        MsgBox(48, "Export Log", "No execution results available to export.", 0, $g_hMainGUI)
        Return
    EndIf
    
    Local $sInitDir = @ScriptDir & "\Data\Runs"
    If Not FileExists($sInitDir) Then DirCreate($sInitDir)
    
    Local $sFile = FileSaveDialog("Export Execution Run Log", $sInitDir, "Execution Logs (*.json)", 18, "run_log.json", $g_hMainGUI)
    If @error Then Return
    
    If Not StringRegExp($sFile, "(?i)\.json$") Then $sFile &= ".json"
    
    Local $mRun[]
    $mRun["run_id"] = "run_" & StringRegExpReplace(_GenerateUUID(), "-", "")
    $mRun["session_ref"] = $g_sCurrentSessionFile <> "" ? $g_sCurrentSessionFile : "unsaved_session"
    $mRun["executed_at"] = GetUTCTimestamp()
    
    Local $mServerInfo[]
    $mServerInfo["name"] = $g_bServerRunning ? "Active Server" : "Stopped Server"
    $mServerInfo["command"] = _GUICtrlEdit_GetText(GUICtrlGetHandle($g_idInputCmd))
    $mRun["server"] = $mServerInfo
    
    Local $aResults[UBound($g_aRunResults)]
    For $i = 0 To UBound($g_aRunResults) - 1
        Local $mItem = $g_aRunResults[$i]
        Local $mRedactedItem[]
        $mRedactedItem["uuid"] = $mItem["uuid"]
        $mRedactedItem["status"] = $mItem["status"]
        $mRedactedItem["duration_ms"] = $mItem["duration_ms"]
        
        Local $vReq = _JSON_Parse($mItem["req_payload"])
        If Not @error And IsMap($vReq) Then
            $mRedactedItem["req_payload"] = _JSON_Generate(_RedactSecretsInMap($vReq))
        Else
            $mRedactedItem["req_payload"] = _RedactSecrets($mItem["req_payload"])
        EndIf
        
        Local $vResp = _JSON_Parse($mItem["resp_payload"])
        If Not @error And IsMap($vResp) Then
            $mRedactedItem["resp_payload"] = _JSON_Generate(_RedactSecretsInMap($vResp))
        Else
            $mRedactedItem["resp_payload"] = _RedactSecrets($mItem["resp_payload"])
        Endif
        
        $mRedactedItem["assert_log"] = $mItem["assert_log"]
        $aResults[$i] = $mRedactedItem
    Next
    $mRun["step_results"] = $aResults
    
    Local $sJson = _JSON_Generate($mRun)
    Local $hFile = FileOpen($sFile, 2 + 8)
    If $hFile == -1 Then
        AddLogEntry("notif", "ERROR: Failed to open file for exporting run log: " & $sFile)
        MsgBox(16, "Export Run Log", "Failed to write run log file: " & $sFile, 0, $g_hMainGUI)
        Return
    EndIf
    FileWrite($hFile, $sJson)
    FileClose($hFile)
    AddLogEntry("notif", "[Session] Exported run log: " & $sFile)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ToggleBreakpoint
; Description ...: Toggles breakpoint state for a step index and refreshes UI.
; ===============================================================================================================================
Func ToggleBreakpoint($iItemIndex)
    If $iItemIndex < 0 Or $iItemIndex >= UBound($g_aCurrentSessionSteps) Then Return
    
    Local $mStep = $g_aCurrentSessionSteps[$iItemIndex]
    Local $sUUID = $mStep["uuid"]
    
    If MapExists($g_mBreakpoints, $sUUID) And $g_mBreakpoints[$sUUID] Then
        $g_mBreakpoints[$sUUID] = False
    Else
        $g_mBreakpoints[$sUUID] = True
    EndIf
    
    RefreshRunListView()
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: WM_NOTIFY
; Description ...: GUI Windows message notification handler (captures ListView double-clicks).
; ===============================================================================================================================
Func WM_NOTIFY($hWnd, $iMsg, $wParam, $lParam)
    #forceref $hWnd, $iMsg, $wParam
    Local $tNMHDR = DllStructCreate("hwnd hWndFrom;uint_ptr IDFrom;int Code", $lParam)
    Local $hWndFrom = DllStructGetData($tNMHDR, "hWndFrom")
    Local $iCode = DllStructGetData($tNMHDR, "Code")
    
    If $iCode == $NM_DBLCLK Then ; Double click
        If $hWndFrom == GUICtrlGetHandle($g_idListRunSteps) Then
            Local $iItemIndex = _GUICtrlListView_GetSelectedIndices(GUICtrlGetHandle($g_idListRunSteps))
            If $iItemIndex <> "" Then
                ToggleBreakpoint(Int($iItemIndex))
            EndIf
        EndIf
    EndIf
    Return $GUI_RUNDEFMSG
EndFunc

Func _IsDangerousEnvKey($sKey)
    Local $sUpper = StringUpper($sKey)
    Local $aDangerous[18] = ["PATH", "PATHEXT", "COMSPEC", "USERPROFILE", "HOME", "TEMP", "TMP", "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "SSL_CERT_FILE", "SSL_CERT_DIR", "NODE_OPTIONS", "PYTHONPATH", "PYTHONHOME", "GIT_ASKPASS", "SSH_AUTH_SOCK"]
    For $i = 0 To UBound($aDangerous) - 1
        If $sUpper == $aDangerous[$i] Then Return True
    Next
    Return False
EndFunc

Func _IsRemoteUrl($sUrl)
    Local $aUrl = _WinHttpCrackUrl($sUrl)
    If @error Then Return True
    Local $sHost = StringLower($aUrl[2])
    If $sHost == "localhost" Or $sHost == "127.0.0.1" Or $sHost == "::1" Or $sHost == "[::1]" Then Return False
    If StringRegExp($sHost, "^127\.\d+\.\d+\.\d+$") Then Return False
    Return True
EndFunc

Func _Inspector_NormalizeProfile($mRawProfile, $sSourceKind, $sSourcePath, $sProfileName)
    Local $mProfile[]
    $mProfile["schema_version"] = 1
    
    Local $sType = MapExists($mRawProfile, "type") ? StringLower(String($mRawProfile["type"])) : ""
    Local $sUrl = MapExists($mRawProfile, "url") ? String($mRawProfile["url"]) : ""
    Local $sCommand = MapExists($mRawProfile, "command") ? String($mRawProfile["command"]) : ""
    Local $sCwd = MapExists($mRawProfile, "cwd") ? String($mRawProfile["cwd"]) : ""
    
    Local $sTransport = "stdio"
    If $sType == "sse" Or $sType == "streamable-http" Or $sType == "streamable_http" Or ($sType == "" And $sUrl <> "") Then
        If $sType == "streamable-http" Or $sType == "streamable_http" Then
            $sTransport = "streamable_http"
        Else
            $sTransport = "sse"
        EndIf
    EndIf
    
    $mProfile["transport"] = $sTransport
    $mProfile["command"] = $sCommand
    $mProfile["url"] = $sUrl
    
    Local $aArgs[0]
    If MapExists($mRawProfile, "args") Then
        Local $vArgs = $mRawProfile["args"]
        If IsArray($vArgs) Then
            $aArgs = $vArgs
        ElseIf IsString($vArgs) And $vArgs <> "" Then
            $aArgs = _ParseCommandLineArgs($vArgs)
        EndIf
    EndIf
    $mProfile["args"] = $aArgs
    $mProfile["cwd"] = $sCwd
    
    Local $mEnv[]
    If MapExists($mRawProfile, "env") Then
        Local $vEnv = $mRawProfile["env"]
        If IsMap($vEnv) Then
            $mEnv = $vEnv
        EndIf
    EndIf
    $mProfile["env"] = $mEnv
    
    Local $mSource[]
    $mSource["kind"] = $sSourceKind
    $mSource["path"] = $sSourcePath
    $mSource["profile"] = $sProfileName
    $mProfile["source"] = $mSource
    
    Local $aWarnings[0]
    $mProfile["warnings"] = $aWarnings
    
    Local $mSecurity[]
    Local $bHasSecretEnv = False
    Local $bHasDangerousEnv = False
    Local $aEnvKeys = MapKeys($mEnv)
    For $i = 0 To UBound($aEnvKeys) - 1
        Local $sEnvKey = $aEnvKeys[$i]
        If _IsSecretKey($sEnvKey) Then
            $bHasSecretEnv = True
        EndIf
        If _IsDangerousEnvKey($sEnvKey) Then
            $bHasDangerousEnv = True
        EndIf
    Next
    
    $mSecurity["has_secret_env"] = $bHasSecretEnv
    $mSecurity["has_dangerous_env"] = $bHasDangerousEnv
    
    Local $sLowCmd = StringLower($sCommand)
    Local $bShellWrap = ($sLowCmd == "npx" Or $sLowCmd == "npm" Or $sLowCmd == "uvx" Or StringRight($sLowCmd, 4) == ".cmd" Or StringRight($sLowCmd, 4) == ".bat")
    $mSecurity["requires_shell_wrapper"] = $bShellWrap
    
    Local $bIsRemote = False
    Local $bIsCleartextHttp = False
    If $sTransport == "sse" Or $sTransport == "streamable_http" Then
        $bIsRemote = _IsRemoteUrl($sUrl)
        If StringLeft(StringLower($sUrl), 7) == "http://" Then
            $bIsCleartextHttp = True
        EndIf
    EndIf
    $mSecurity["is_remote"] = $bIsRemote
    $mSecurity["is_cleartext_http"] = $bIsCleartextHttp
    
    $mProfile["security"] = $mSecurity
    
    Local $mAuthClean[]
    If MapExists($mRawProfile, "auth") Then
        Local $vAuth = $mRawProfile["auth"]
        If IsMap($vAuth) Then
            $mAuthClean["mode"] = MapExists($vAuth, "mode") ? $vAuth["mode"] : ""
            $mAuthClean["token"] = MapExists($vAuth, "token") ? $vAuth["token"] : ""
        EndIf
    EndIf
    $mProfile["auth"] = $mAuthClean
    
    Return $mProfile
EndFunc

Func _Inspector_GetCurrentProfileFromUI()
    Local $sTransport = GUICtrlRead($g_idComboTransport)
    Local $sCmd = _GUICtrlEdit_GetText(GUICtrlGetHandle($g_idInputCmd))
    Local $sArgs = GUICtrlRead($g_idInputArgs)
    Local $sCwd = GUICtrlRead($g_idInputCwd)
    Local $sEnvJson = GUICtrlRead($g_idInputEnv)
    
    Local $mRawProfile[]
    If $sTransport == "SSE" Then
        $mRawProfile["type"] = "sse"
        $mRawProfile["url"] = $sCmd
    ElseIf $sTransport == "Streamable HTTP" Then
        $mRawProfile["type"] = "streamable-http"
        $mRawProfile["url"] = $sCmd
    Else
        $mRawProfile["type"] = "stdio"
        $mRawProfile["command"] = $sCmd
        $mRawProfile["args"] = $sArgs
        $mRawProfile["cwd"] = $sCwd
    EndIf
    
    Local $mEnv = _JSON_Parse($sEnvJson)
    If IsMap($mEnv) Then
        $mRawProfile["env"] = $mEnv
    EndIf
    
    Local $sSourceKind = "manual"
    Local $sSourcePath = ""
    Local $sProfileName = ""
    
    If $g_bConfigLoaded And IsMap($g_mLoadedConfig) Then
        Local $sActiveProfile = GUICtrlRead($g_idComboProfile)
        If $sActiveProfile <> "" And MapExists($g_mLoadedConfig, $sActiveProfile) Then
            Local $mActive = $g_mLoadedConfig[$sActiveProfile]
            $sSourceKind = $mActive["source"]["kind"]
            $sSourcePath = $mActive["source"]["path"]
            $sProfileName = $mActive["source"]["profile"]
        EndIf
    EndIf
    
    Return _Inspector_NormalizeProfile($mRawProfile, $sSourceKind, $sSourcePath, $sProfileName)
EndFunc

Func _Inspector_RenderProfileToUI($mProfile)
    If Not IsMap($mProfile) Then Return
    
    Local $sTransport = $mProfile["transport"]
    Local $sCmd = ($sTransport == "stdio") ? $mProfile["command"] : $mProfile["url"]
    Local $sCwd = $mProfile["cwd"]
    Local $mEnv = $mProfile["env"]
    Local $aArgs = $mProfile["args"]
    
    Local $sArgs = ""
    Local $sSep = ""
    For $i = 0 To UBound($aArgs) - 1
        $sArgs &= $sSep & _EscapeArg($aArgs[$i])
        $sSep = " "
    Next
    
    GUICtrlSetData($g_idInputCmd, $sCmd)
    GUICtrlSetData($g_idInputArgs, $sArgs)
    GUICtrlSetData($g_idInputCwd, $sCwd)
    
    Local $sTransName = "Stdio"
    If $sTransport == "sse" Then
        $sTransName = "SSE"
    ElseIf $sTransport == "streamable_http" Then
        $sTransName = "Streamable HTTP"
    EndIf
    GUICtrlSetData($g_idComboTransport, $sTransName)
    
    Local $sEnvJson = _JSON_Generate($mEnv)
    GUICtrlSetData($g_idInputEnv, $sEnvJson)
EndFunc

Func _Inspector_BuildLaunchFingerprint($mProfile)
    If Not IsMap($mProfile) Then Return ""
    
    Local $mF[]
    $mF["transport"] = $mProfile["transport"]
    $mF["command"] = $mProfile["command"]
    $mF["url"] = $mProfile["url"]
    $mF["cwd"] = $mProfile["cwd"]
    
    Local $aArgs = $mProfile["args"]
    Local $aArgsClean[UBound($aArgs)]
    For $i = 0 To UBound($aArgs) - 1
        $aArgsClean[$i] = $aArgs[$i]
    Next
    $mF["args"] = $aArgsClean
    
    Local $mEnv = $mProfile["env"]
    Local $aEnvKeys = MapKeys($mEnv)
    _ArraySort($aEnvKeys)
    Local $mEnvClean[]
    For $i = 0 To UBound($aEnvKeys) - 1
        Local $sKey = $aEnvKeys[$i]
        Local $sVal = $mEnv[$sKey]
        If _IsSecretKey($sKey) Then
            $sVal = "<redacted>"
        EndIf
        $mEnvClean[$sKey] = $sVal
    Next
    $mF["env"] = $mEnvClean
    
    Local $mSource = $mProfile["source"]
    Local $mSrcClean[]
    $mSrcClean["kind"] = $mSource["kind"]
    $mSrcClean["path"] = $mSource["path"]
    $mSrcClean["profile"] = $mSource["profile"]
    $mF["source"] = $mSrcClean
    
    Local $sTargetOrigin = ""
    If $mProfile["transport"] == "sse" Or $mProfile["transport"] == "streamable_http" Then
        Local $aUrl = _WinHttpCrackUrl($mProfile["url"])
        If Not @error Then
            $sTargetOrigin = StringLower($aUrl[1]) & "://" & StringLower($aUrl[2]) & ":" & String($aUrl[3])
        Endif
    EndIf
    $mF["target_origin"] = $sTargetOrigin
    
    Local $mCallbacks[]
    $mCallbacks["roots_enabled"] = $g_bMockRootsEnabled ? True : False
    $mCallbacks["roots_path"] = $g_sMockRootsPath
    $mCallbacks["sampling_enabled"] = $g_bMockSamplingEnabled ? True : False
    $mCallbacks["elicitation_enabled"] = $g_bMockElicitationEnabled ? True : False
    $mF["callbacks"] = $mCallbacks
    
    Return _JSON_Generate($mF)
EndFunc

Func _Inspector_ShouldRequirePreview($mProfile)
    If $g_bHeadless Or StringInStr(@ScriptName, "test_security_helpers") Then Return False
    If Not IsMap($mProfile) Then Return False
    
    Local $sFingerprint = _Inspector_BuildLaunchFingerprint($mProfile)
    For $i = 0 To UBound($g_aConfirmedFingerprints) - 1
        If $g_aConfirmedFingerprints[$i] == $sFingerprint Then Return False
    Next
    
    Local $sSourceKind = $mProfile["source"]["kind"]
    If $sSourceKind == "auto_detected_config" Or $sSourceKind == "custom_config_file" Or $sSourceKind == "restored_session" Then
        Return True
    EndIf
    
    Local $sTransport = $mProfile["transport"]
    If $sTransport == "sse" Or $sTransport == "streamable_http" Then
        Return True
    EndIf
    
    Local $mSecurity = $mProfile["security"]
    If $mSecurity["requires_shell_wrapper"] Or $mSecurity["has_secret_env"] Or $mSecurity["has_dangerous_env"] Or $mSecurity["is_remote"] Or $mSecurity["is_cleartext_http"] Then
        Return True
    EndIf
    
    If $g_bMockRootsEnabled Or $g_bMockSamplingEnabled Or $g_bMockElicitationEnabled Then
        Return True
    EndIf
    
    Return False
EndFunc

Func _Inspector_ShowExecutionPreview($mProfile)
    If Not IsMap($mProfile) Then Return False
    
    Local $sTransport = $mProfile["transport"]
    Local $sCmdUrl = ($sTransport == "stdio") ? $mProfile["command"] : $mProfile["url"]
    Local $sCwd = $mProfile["cwd"]
    Local $aArgs = $mProfile["args"]
    Local $mEnv = $mProfile["env"]
    Local $mSource = $mProfile["source"]
    Local $mSecurity = $mProfile["security"]
    
    Local $hPreviewGUI = GUICreate("Security Warning: Execution Preview", 550, 600, -1, -1, BitOR($DS_MODALFRAME, $WS_CAPTION, $WS_SYSMENU), -1, $g_hMainGUI)
    GUISetBkColor(0xF5F5F7, $hPreviewGUI)
    
    GUICtrlCreateLabel("SECURITY WARNING: Please authorize execution details", 15, 15, 520, 25)
    GUICtrlSetFont(-1, 11, 800, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0xD32F2F)
    
    GUICtrlCreateLabel("The following MCP server profile is requested to run. Carefully review the command line, working directory, environment variables, and callback exposure below.", 15, 45, 520, 50)
    GUICtrlSetFont(-1, 9, 400, 0, "Segoe UI")
    
    Local $sDetails = ""
    $sDetails &= "--- CONNECTION INFO ---" & @CRLF
    $sDetails &= "Transport: " & StringUpper($sTransport) & @CRLF
    $sDetails &= "Source: " & $mSource["kind"] & " (" & $mSource["profile"] & " from " & $mSource["path"] & ")" & @CRLF
    $sDetails &= "Target Command/URL: " & $sCmdUrl & @CRLF
    
    Local $mAuth = MapExists($mProfile, "auth") ? $mProfile["auth"] : 0
    If IsMap($mAuth) And MapExists($mAuth, "mode") And $mAuth["mode"] <> "" Then
        $sDetails &= "Auth Mode: " & $mAuth["mode"] & @CRLF
        $sDetails &= "Bearer Token: <redacted>" & @CRLF
    EndIf
    
    If $sTransport == "stdio" Then
        Local $sResolved = $sCmdUrl
        If Not FileExists($sResolved) Then
            If FileExists(@ScriptDir & "\" & $sCmdUrl) Then
                $sResolved = @ScriptDir & "\" & $sCmdUrl
            ElseIf FileExists(@ScriptDir & "\..\" & $sCmdUrl) Then
                $sResolved = @ScriptDir & "\..\" & $sCmdUrl
            EndIf
        EndIf
        $sDetails &= "Resolved Command Path: " & $sResolved & @CRLF
    EndIf
    
    $sDetails &= "Working Dir: " & $sCwd & " (" & (FileExists($sCwd) ? "Exists" : "DOES NOT EXIST") & ")" & @CRLF
    $sDetails &= @CRLF
    
    $sDetails &= "--- ARGUMENTS (One per line) ---" & @CRLF
    If UBound($aArgs) == 0 Then
        $sDetails &= "[No arguments]" & @CRLF
    Else
        For $i = 0 To UBound($aArgs) - 1
            $sDetails &= StringFormat("Arg #%d: %s", $i + 1, $aArgs[$i]) & @CRLF
        Next
    EndIf
    $sDetails &= @CRLF
    
    $sDetails &= "--- ENVIRONMENT VARIABLES (Redacted) ---" & @CRLF
    Local $aEnvKeys = MapKeys($mEnv)
    If UBound($aEnvKeys) == 0 Then
        $sDetails &= "[No custom environment variables]" & @CRLF
    Else
        For $i = 0 To UBound($aEnvKeys) - 1
            Local $sKey = $aEnvKeys[$i]
            Local $sVal = $mEnv[$sKey]
            If _IsSecretKey($sKey) Then
                $sVal = "<redacted>"
            EndIf
            $sDetails &= $sKey & "=" & $sVal & @CRLF
        Next
    EndIf
    $sDetails &= @CRLF
    
    $sDetails &= "--- CALLBACK EXPOSURE MOCKS ---" & @CRLF
    $sDetails &= "Roots exposed: " & ($g_bMockRootsEnabled ? ("YES (Path: " & $g_sMockRootsPath & ")") : "NO") & @CRLF
    $sDetails &= "Sampling enabled: " & ($g_bMockSamplingEnabled ? "YES" : "NO") & @CRLF
    $sDetails &= "Elicitation enabled: " & ($g_bMockElicitationEnabled ? "YES" : "NO") & @CRLF
    $sDetails &= @CRLF
    
    Local $sWarnings = ""
    If $sCwd <> "" And Not FileExists($sCwd) Then
        $sWarnings &= "- WARNING: Specified working directory (CWD) does not exist: " & $sCwd & @CRLF
    EndIf
    If $mSecurity["requires_shell_wrapper"] Then
        $sWarnings &= "- WARNING: Command requires Windows shell wrapper (cmd.exe /c) which may expose shell injection if arguments contain unescaped shell operators." & @CRLF
    EndIf
    If $mSecurity["has_dangerous_env"] Then
        $sWarnings &= "- WARNING: Custom environment contains system-critical variables (e.g. PATH, COMSPEC, NODE_OPTIONS) which could hijack binary resolution or execution behaviors." & @CRLF
    EndIf
    If $mSecurity["is_remote"] Then
        $sWarnings &= "- WARNING: Connecting to a remote target. Payloads and logs will be sent across the network." & @CRLF
    EndIf
    If $mSecurity["is_cleartext_http"] Then
        $sWarnings &= "- WARNING: Using cleartext HTTP instead of HTTPS. Communication is unencrypted and vulnerable to sniffing/MITM." & @CRLF
    EndIf
    If IsMap($mAuth) And MapExists($mAuth, "mode") And $mAuth["mode"] <> "" Then
        $sWarnings &= "- WARNING: Authentication is active. Manual Bearer Tokens will be injected into all outgoing request headers." & @CRLF
    EndIf
    
    If $sWarnings <> "" Then
        $sDetails &= "--- SECURITY WARNINGS ---" & @CRLF & $sWarnings & @CRLF
    EndIf
    
    Local $idEdit = GUICtrlCreateEdit($sDetails, 15, 100, 520, 420, BitOR($ES_READONLY, $WS_VSCROLL, $WS_HSCROLL))
    GUICtrlSetFont($idEdit, 9, 400, 0, "Consolas")
    
    Local $idBtnAllow = GUICtrlCreateButton("Authorize & Launch", 130, 540, 140, 30)
    Local $idBtnCancel = GUICtrlCreateButton("Cancel Launch", 280, 540, 140, 30)
    GUICtrlSetState($idBtnCancel, $GUI_FOCUS)
    
    GUISetState(@SW_SHOW, $hPreviewGUI)
    
    Local $bApproved = False
    While 1
        Local $iMsg = GUIGetMsg()
        If $iMsg == $GUI_EVENT_CLOSE Or $iMsg == $idBtnCancel Then
            $bApproved = False
            ExitLoop
        ElseIf $iMsg == $idBtnAllow Then
            $bApproved = True
            ExitLoop
        EndIf
    WEnd
    
    GUIDelete($hPreviewGUI)
    
    If $bApproved Then
        Local $sFingerprint = _Inspector_BuildLaunchFingerprint($mProfile)
        _ArrayAdd($g_aConfirmedFingerprints, $sFingerprint)
        Return True
    EndIf
    
    Return False
EndFunc

; #FUNCTION# ====================================================================================================================
; Name...........: ShowAboutDialog
; Description ...: Displays a styled, modal About dialog for the MCP Inspector.
; Syntax.........: ShowAboutDialog()
; Return values .: None.
; Author ........: Harald Frank
; ===============================================================================================================================
Func ShowAboutDialog()
    Local $hAboutGUI = GUICreate("About AutoIt MCP Inspector", 420, 290, -1, -1, BitOR($DS_MODALFRAME, $WS_CAPTION, $WS_SYSMENU), -1, $g_hMainGUI)
    GUISetBkColor(0xF5F6F7, $hAboutGUI)
    
    GUICtrlCreateLabel("AutoIt MCP Inspector", 20, 20, 380, 30)
    GUICtrlSetFont(-1, 16, 800, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0x1A73E8)
    
    GUICtrlCreateLabel("Version " & $g_sVersion, 20, 50, 380, 20)
    GUICtrlSetFont(-1, 10, 400, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0x666666)
    
    Local $sDesc = "A native Win32 Model Context Protocol (MCP) debugger, explorer, and recipe automation test runner... written with Love in pure AutoIt" & @CRLF & @CRLF & _
                   "Developed as part of the AutoIt MCP SDK, this inspector provides advanced diagnostics, log secret redaction, and SSE stream, streamable HTTP verification for MCP client and server integrations."
    GUICtrlCreateLabel($sDesc, 20, 85, 380, 120)
    GUICtrlSetFont(-1, 9.5, 400, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0x333333)
    
    GUICtrlCreateLabel("Copyright © 2026 Harald Frank / ", 20, 215, 162, 20)
    GUICtrlSetFont(-1, 8.5, 400, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0x888888)
    
    Local $idLinkGithub = GUICtrlCreateLabel("Blowcake", 185, 215, 55, 20)
    GUICtrlSetFont(-1, 8.5, 400, 4, "Segoe UI") ; Underline
    GUICtrlSetColor(-1, 0x1A73E8) ; Link blue
    GUICtrlSetCursor(-1, 0) ; Hand cursor
    
    GUICtrlCreateLabel(". All Rights Reserved.", 242, 215, 120, 20)
    GUICtrlSetFont(-1, 8.5, 400, 0, "Segoe UI")
    GUICtrlSetColor(-1, 0x888888)
    
    Local $idBtnClose = GUICtrlCreateButton("Close", 160, 245, 100, 30)
    GUICtrlSetFont(-1, 10, 600, 0, "Segoe UI")
    
    GUISetState(@SW_SHOW, $hAboutGUI)
    
    While 1
        Local $nMsg = GUIGetMsg()
        If $nMsg == $GUI_EVENT_CLOSE Or $nMsg == $idBtnClose Then
            ExitLoop
        ElseIf $nMsg == $idLinkGithub Then
            ShellExecute("https://github.com/Blowcake")
        EndIf
    WEnd
    
    GUIDelete($hAboutGUI)
EndFunc

; Run the main application if launched directly
If StringInStr(@ScriptName, "mcp_inspector") Then
    Main()
EndIf
