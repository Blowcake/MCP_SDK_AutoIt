# Project Governance

This document describes the project governance, roles, versioning release policy, dependency update policy, and issue triage workflow for the AutoIt Model Context Protocol (MCP) SDK.

---

## 1. Project Roles

To ensure code quality and maintain the Tier 1 SDK status, we define two primary roles:

### 1.1 Maintainers
- **Responsibilities**: Code review, merging pull requests, releasing new versions, triaging issues, managing security reports, and ensuring strict adherence to coding rules (MustDeclareVars, Au3Check with 0 warnings).
- **Access**: Full write permissions to the repository and authority to sign off on releases.
- **Current Maintainers**:
  - Harald Frank (@haraldfrank)

### 1.2 Contributors
- **Responsibilities**: Finding bugs, proposing enhancements, submitting pull requests, and participating in design discussions.
- **Requirements**: All contributions must pass the build/validation pipeline (`.\build.ps1`) with 0 warnings and pass all E2E integration tests.

---

## 2. Versioning & Release Policy

We follow **Semantic Versioning 2.0.0 (SemVer)** for all SDK releases:
- **Major Version (`X.0.0`)**: Incremented when breaking changes are introduced to the public UDF API (e.g. renaming core functions, changing required parameters).
- **Minor Version (`0.Y.0`)**: Incremented when new backward-compatible features are added (e.g. supporting a new protocol spec version, adding new client/server callbacks).
- **Patch Version (`0.0.Z`)**: Incremented for backward-compatible bug fixes and documentation updates.

### Version Upgrades
Version increments must be made via the `.\bump.ps1` script (e.g. `.\bump.ps1 patch`). This ensures the `project.json` version is incremented and automatically synchronized with the source code headers prior to compilation.

---

## 3. Dependency Update Policy

The SDK is designed to be highly stable with minimal external dependencies. Our policy for managing dependencies is:

1. **AutoIt Runtime**: The SDK targets the latest stable 64-bit AutoIt v3.x runtime. We test compatibility against new AutoIt releases within 30 days of their official release.
2. **WinHTTP & JSON UDFs**: The project includes copied official versions of `WinHttp.au3`, `WinHttpConstants.au3`, and `JSON.au3` in `src/Include/` to remain fully self-contained. These files are reviewed quarterly for upstream patches and security fixes. Copied upstream UDF files must retain their original headers, license notices, author names, helper/contributor references, and GitHub source links. Dependency audit notes in `docs/JSON_UDF_AUDIT.md`, `docs/WINHTTP_UDF_AUDIT.md`, and `docs/THIRD_PARTY_LICENSES.md` must be updated when these files are refreshed.
3. **Python (Test Environment)**: The mock HTTP server uses the standard Python library (`http.server`, `urllib`). Dependencies are kept to zero to prevent build chain complexity.

---

## 4. Issue Triage and Priority SLA

Issues submitted to the repository must be triaged within **2 business days** and labeled accordingly.

### 4.1 Issue Labels

We use the following label taxonomy:
- **Types**: `bug`, `enhancement`, `question`, `documentation`.
- **Status**: `needs confirmation`, `needs repro`, `ready for work`, `good first issue`, `help wanted`.
- **Priorities**:
  - `P0 (Critical)`: Severe crash, security traversal vulnerability, or complete protocol blockage. (Fix SLA: 7 days)
  - `P1 (High)`: Broken core method (e.g. tool calling fails under specific payloads). (Fix SLA: 14 days)
  - `P2 (Medium)`: Minor protocol deviation or non-critical error logging issue. (Fix SLA: 30 days)
  - `P3 (Low)`: Documentation typos or cosmetic improvements. (Fix SLA: Next release)
