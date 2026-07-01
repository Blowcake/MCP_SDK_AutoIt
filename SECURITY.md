# Security Policy

We take the security of the AutoIt Model Context Protocol (MCP) SDK seriously. This document outlines our vulnerability reporting process and service level agreements (SLAs) for security fixes.

---

## 1. Supported Versions

Security updates are actively applied to the following versions:

| Version | Supported | Notes |
| :--- | :--- | :--- |
| `1.1.x` | Yes | Active stable branch |
| `< 1.1.0` | No | Legacy prereleases; please upgrade to `1.1.0` or later |

---

## 2. Reporting a Vulnerability

If you discover a security vulnerability in this SDK, please do NOT file a public issue on GitHub. Instead, report it privately:
- Use GitHub private vulnerability reporting when available, or contact the repository maintainers privately before public disclosure.
- Include a detailed description of the vulnerability, steps to reproduce, and a proof-of-concept (PoC) if possible.

We will acknowledge receipt of your report within **2 business days** and provide a status update on triage and planned fixes.

---

## 3. Vulnerability Classification & SLAs

We categorize security issues and commit to resolving them according to the following SLAs:

| Severity | Definition | Fix Target SLA |
| :--- | :--- | :--- |
| **P0 (Critical)** | CVSS score >= 7.0, or core protocol validation bypass (e.g. traversal jailbreaks, remote code execution). | **Within 7 days** of confirmation |
| **P1 (High)** | CVSS score 4.0 - 6.9, or denial of service (DoS) crashes in transport loops. | **Within 14 days** of confirmation |
| **P2 (Medium)** | CVSS score 1.0 - 3.9, or mild logic leaks without immediate exploitability. | **Within 30 days** of confirmation |

---

## 4. Secure Development Practices

To minimize security risks in example servers (such as the `filesystem` server), the SDK implements:
1. **Path Canonicalization**: All paths are resolved and checked using `_MCP_Server_IsPathAllowed()` before read/write operations to prevent path traversal attacks.
2. **Access Control**: Strict separation between Read-Only and Read-Write sessions.
3. **Validation Gates**: Automatic schema checks on incoming requests to prevent malformed or malicious payload injections.
