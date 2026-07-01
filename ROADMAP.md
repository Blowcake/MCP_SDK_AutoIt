# AutoIt MCP SDK Roadmap

This roadmap describes the public development direction for the AutoIt Model Context Protocol SDK. It is not a release commitment; completed work is tracked in `CHANGELOG.md`, and reproducible validation status is tracked in `docs\CONFORMANCE_TESTING.md` and `docs\SDK_FRAMEWORK_VALIDATION_MATRIX.md`.

## Current Release Line

- Current version: `1.1.0`
- Target MCP protocol version: `2025-11-25`
- Primary platform: Windows with AutoIt `3.3.18.0`
- Primary verification gate: `build.ps1`

Current supported areas:

- Stdio client and server transport.
- SSE and Streamable HTTP client transports.
- Manual Bearer token support for HTTP/SSE client sessions.
- Server framework for tools, resources, resource templates, prompts, completions, logging, progress, sampling, and elicitation.
- Client framework for capability discovery, tool/resource/prompt calls, callback handlers, cancellation helpers, and timeout handling.
- Native Win32 MCP Inspector with Stdio/SSE/Streamable HTTP debugging, session recipes, callback mocks, launch preview, and secret redaction.
- Reference Everything, Filesystem, and AutoIt toolchain servers.
- Local integration tests and official conformance-run documentation for the Everything reference server.

## Ongoing Priorities

### Release Packaging

- Keep `prepare_public_repo.ps1` and `release.ps1` strict enough to prevent local workspace files, private paths, generated logs, or unpublished audit notes from entering release archives.
- Keep release archives reproducible from a successful `build.ps1` output.
- Publish SHA-256 checksums for all release ZIP files.

### Documentation

- Keep public documentation aligned with the source and build scripts.
- Keep Inspector documentation user-facing, not implementation-planning oriented.
- Keep conformance claims tied to reproducible commands and observed result artifacts.

### Test Coverage

- Expand negative tests for auth, transport redirects, path handling, malformed JSON-RPC, and payload limits.
- Add focused regression tests whenever public behavior changes.
- Keep official conformance instructions current when the upstream runner or target protocol changes.

## Compatibility Tracking

- Review new stable MCP specification versions as they are published.
- Keep compatibility paths for older negotiated protocol versions where they remain practical and tested.
- Re-run the official conformance process when the target protocol version or upstream runner changes.
- Review bundled third-party UDFs for upstream fixes and update attribution notes when they are refreshed.

## Maintenance Scope

Future work focuses on compatibility, bug fixes, security hardening, documentation accuracy, release packaging, and test coverage. New public APIs or transport modes require a clear protocol need and a reproducible validation path.

## Protocol Compatibility

| Protocol Spec Version | SDK Status | Notes |
| :--- | :--- | :--- |
| `2025-11-25` | Current target | Default protocol version for current validation. |
| `2025-06-18` | Compatibility path | Supported where negotiated by the client layer. |
| `2024-11-05` | Legacy compatibility path | Retained for older client/server interoperability where implemented. |
