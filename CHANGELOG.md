# Changelog

All notable changes to this project will be documented in this file.

The project follows semantic versioning where practical.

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

