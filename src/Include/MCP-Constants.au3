#include-once

; Opt("MustDeclareVars", 1)

; ===============================================================================================================================
; Title .........: MCP-Constants
; Description ...: Constants, error codes, and log levels for the Model Context Protocol (MCP).
; Author ........: Harald Frank
; ===============================================================================================================================

Global Const $MCP_PROTOCOL_VERSION_LATEST = "2025-11-25"
Global Const $MCP_PROTOCOL_VERSION_FALLBACK = "2024-11-05"
Global $g_aMCP_SupportedVersions[3] = ["2025-11-25", "2025-06-18", "2024-11-05"]
Global Const $MCP_SDK_VERSION = "1.2.0" ; @SYNC_VERSION@

; Lifecycle States
Global Const $MCP_STATE_CREATED      = 0
Global Const $MCP_STATE_INITIALIZING = 1
Global Const $MCP_STATE_INITIALIZED  = 2
Global Const $MCP_STATE_CLOSING      = 3

; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
; SECTION: JSON-RPC 2.0 Error Codes
; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
Global Const $MCP_RPC_ERR_PARSE_ERROR       = -32700 ; Invalid JSON was received by the server. An error occurred on the server while parsing the JSON text.
Global Const $MCP_RPC_ERR_INVALID_REQUEST   = -32600 ; The JSON sent is not a valid Request object.
Global Const $MCP_RPC_ERR_METHOD_NOT_FOUND  = -32601 ; The method does not exist / is not available.
Global Const $MCP_RPC_ERR_INVALID_PARAMS    = -32602 ; Invalid method parameter(s).
Global Const $MCP_RPC_ERR_INTERNAL_ERROR    = -32603 ; Internal JSON-RPC error.
Global Const $MCP_RPC_ERR_NOT_INITIALIZED   = -32002 ; Server has not been initialized yet.

; Standard application/protocol error codes
Global Const $MCP_RPC_ERR_LOWER_CUSTOM      = -32000 ; Reserved for implementation-defined server-errors.
Global Const $MCP_RPC_ERR_UPPER_CUSTOM      = -32099 ; Reserved for implementation-defined server-errors.

; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
; SECTION: MCP Log Levels
; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
Global Const $MCP_LOG_DEBUG     = "debug"
Global Const $MCP_LOG_INFO      = "info"
Global Const $MCP_LOG_NOTICE    = "notice"
Global Const $MCP_LOG_WARNING   = "warning"
Global Const $MCP_LOG_ERROR     = "error"
Global Const $MCP_LOG_CRITICAL  = "critical"
Global Const $MCP_LOG_ALERT     = "alert"
Global Const $MCP_LOG_EMERGENCY = "emergency"

; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
; SECTION: Transport & System Constants
; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
Global Const $MCP_TIMEOUT_DEFAULT = 10000 ; Default timeout in milliseconds for operations (e.g. mutex lock, read waits)
Global Const $MCP_BUFFER_SIZE_DEFAULT = 65536 ; Default read buffer size in bytes

; Safety limits for payloads, logging, and configuration reads
Global Const $MCP_CLIENT_MAX_MESSAGE_BYTES = 10485760 ; 10MB limit in raw bytes
Global Const $MCP_CLIENT_MAX_MESSAGE_CHARS = 5000000   ; 5M characters limit (approx 10MB in UTF-16)
Global Const $MCP_INSPECTOR_MAX_CONFIG_READ_BYTES = 10485760 ; 10MB limit for config/session/recipe files
Global Const $MCP_INSPECTOR_MAX_LOG_CHARS = 2000       ; 2000 chars limit per single log entry

; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
; SECTION: MCP Client/Transport @error Codes
; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
Global Const $MCP_CLIENT_ERR_AUTH_BASE = 100
Global Const $MCP_CLIENT_ERR_AUTH_REQUIRED = $MCP_CLIENT_ERR_AUTH_BASE + 1 ; 101 (HTTP 401)
Global Const $MCP_CLIENT_ERR_AUTH_FORBIDDEN = $MCP_CLIENT_ERR_AUTH_BASE + 2 ; 102 (HTTP 403)
Global Const $MCP_CLIENT_ERR_AUTH_REFRESH_FAILED = $MCP_CLIENT_ERR_AUTH_BASE + 3 ; 103
Global Const $MCP_CLIENT_ERR_AUTH_CONFIG = $MCP_CLIENT_ERR_AUTH_BASE + 4 ; 104

