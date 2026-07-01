# SDK Framework Validation Matrix

This document provides a detailed validation matrix for the AutoIt Model Context Protocol (MCP) SDK framework. It distinguishes between features officially tested for protocol conformance and components validated via local test suites.

## Conformance Claim Aboundment

> [!IMPORTANT]
> **Audit Boundary**: The official MCP protocol conformance (against the modelcontextprotocol/conformance suite) is only certified for the **Everything Reference Server** running through the Python Stdio-SSE bridge. 
> This verification does not automatically certify other reference servers or arbitrary downstream SDK implementations, which are validated locally via smoke, interop, and security tests.

## Validation Matrix

| Component / Layer | Covered By | Evidence Artifact | Status Label | Residual Risk / Notes |
| :--- | :--- | :--- | :--- | :--- |
| MCP-Core JSON-RPC parsing and response/error creation | Integration & Unit Tests | bin/MCP-Protocol_test_x64.exe | LOCAL_BUILD_OR_UNIT_TEST | None. Basic parsing tested for all standard methods. |
| MCP protocol version negotiation / initialize lifecycle | Conformance Runner & Integration | bin/conformance-results-root/, bin/MCP-Protocol_test_x64.exe | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Supports stable version 2025-11-25. |
| MCP-Transport-Stdio line/framing behavior | Integration Tests | bin/MCP-Client-Server_test_x64.exe | LOCAL_BUILD_OR_UNIT_TEST | Merged stdout/stderr stream must not be polluted by normal logging. |
| MCP-Server dispatcher and method routing | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Dispatch handles standard server methods cleanly. |
| Tool registry and tools/list | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Validated on everything_server. |
| Tool call dispatch and result normalization | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Normalizes scalar, array, and structured outputs correctly. |
| Tool error result handling | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Returns tool errors with isError=true without crashing JSON-RPC. |
| Resource registry and resources/list | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Validated on everything_server. |
| Resource read text and binary/blob handling | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Binary resources are base64 encoded as blob elements. |
| Resource template listing and template read behavior | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Supports simple URI templates. |
| Resource subscribe/unsubscribe behavior | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Fully supported and verified. |
| Prompt registry and prompts/list | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Validated on everything_server. |
| Prompt get with and without arguments | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Handled via prompt callback functions. |
| Prompt embedded-resource and image content paths | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Validated on everything_server. |
| completion/complete | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Handles auto-completion callbacks cleanly. |
| Logging notifications | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Standard logs are redirected to stderr or client notifications. |
| Progress notifications | Conformance Runner | bin/conformance-results-root/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Progress tokens are tracked and sent via progress notifications. |
| Server-initiated sampling/createMessage | Conformance Runner & Integration | bin/conformance-results-root/, bin/MCP-Client-Server-HTTP_test_x64.exe | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Evaluates client responses to sampling requests. |
| Server-initiated elicitation/create | Conformance Runner & Integration | bin/conformance-results-root/, bin/MCP-Client-Server-HTTP_test_x64.exe | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Evaluates client responses to elicitation requests. |
| Client HTTP/SSE transport and fallback behavior | E2E HTTP Client-Server Tests | bin/MCP-Client-Server-HTTP_test_x64.exe | LOCAL_BUILD_OR_UNIT_TEST | Validated against local Python test server. |
| Client manual Bearer token auth for HTTP/SSE | Auth E2E Tests | bin/test_mcp_auth_e2e_x64.exe, Tests/test_mcp_auth_server.py | LOCAL_SECURITY_VALIDATED | Validates header injection rejection, 401/403 mapping, successful bearer flow, redaction behavior, and auth-active reset. |
| Python Stdio-SSE bridge | Conformance Runner | Tests/mcp_stdio_sse_bridge.py | LOCAL_SMOKE_INTEROP_VALIDATED | SUPPRESSES expected Windows-specific network close tracebacks. |
| Everything reference server | Conformance Runner | bin/conformance-results-root/, bin/conformance-results-sse/ | OFFICIAL_CONFORMANCE_VIA_EVERYTHING | Serves as the primary target for full protocol verification. |
| Filesystem reference server | Integration Tests | bin/filesystem_server_test_x64.exe, bin/filesystem_server_security_test_x64.exe | LOCAL_SECURITY_VALIDATED | Validated for path traversal escapes and readonly restrictions. |
| AutoIt Toolchain reference server | Integration Tests | bin/autoit_server_test_x64.exe | OPTIONAL_SKIP_WHEN_TOOLCHAIN_MISSING | Compilations are skipped if Aut2Exe compiler is not found. |
