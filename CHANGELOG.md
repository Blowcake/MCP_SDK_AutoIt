# Changelog

All notable changes to this project will be documented in this file.

The project follows semantic versioning where practical.

## [1.2.0] - 2026-07-07

### Added

- **Full Windows Computer Use Support**: The server is now fully equipped to drive Windows desktop applications. The additions of `manage_ui` and `inspect_window` allow SOTA LLMs to inspect UI control hierarchies (in a DOM-like format) and interact with windows (clicking, typing, screenshots, and visual verification) under Windows.
- **Advanced au3Mythos Diagnostics**: Integration of au3Mythos syntax-checking diagnostics in `src/Include/ST-Au3Check.au3` enables zero-effort compilation error parsing and debugging with an automatic regex-based plain text parser fallback for standard AutoIt installations.
- **Statement Line Translation**: Added the `au3check_lookup_line` tool to immediately map preprocessed statement lines from runtime crash logs back to the developer's original source code snippet and line numbers.
- Registered new developer toolchain and automation tools in reference AutoIt server (`autoit_server.au3`):
  - `au3check_lookup_line`: Translates preprocessed statement lines to original source lines.
  - `inspect_window`: Retrieves open window details and locations.
  - `manage_ui`: Performs UI actions (clicking, text setting, hierarchy scanning, screenshot capture).
- Integrated directory traversal checks (`_IsPathAllowed`) on screenshot output paths in `manage_ui` to ensure write security.
- Expanded the integration test suite (`Tests/autoit_server_test.au3`) with comprehensive test blocks covering `au3check_lookup_line`, `inspect_window`, and `manage_ui` (including path traversal blocking verification).

## [1.1.0] - 2026-07-01

### Added

- Initial public release candidate for the AutoIt MCP SDK.
- MCP client and server framework for AutoIt.
- Stdio, SSE, and Streamable HTTP transports.
- Manual Bearer token support for HTTP/SSE client sessions.
- Reference MCP servers:
  - Everything server.
  - Filesystem server.
  - AutoIt toolchain server.
- Native Win32 MCP Inspector component.
- Inspector documentation under `docs/inspector`.
- Conformance and framework validation documentation.
- Third-party license and attribution documentation.

### Notes

- Windows binaries are planned as GitHub Release assets.
- Code signing is planned for a later release. Until then, binary releases should be treated as unsigned and distributed with SHA-256 checksums.
