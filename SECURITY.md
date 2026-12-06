# Security Policy

## Hybrid Security Architecture

This project implements a **Hybrid Security Architecture** for securing AI-generated code:

### Layer 1: Deterministic Baseline (Automated)

Pre-commit and CI/CD pipelines automatically run:
- **Static Analysis** (Semgrep)
- **Dependency Scanning** (npm audit / pip-audit / bundle-audit)
- **Secret Detection** (TruffleHog)
- **Linting** with security rules

### Layer 2: LLM Reasoning (Manual)

Human-guided AI security reviews for:
- Business logic vulnerabilities
- Context-specific threats
- Architecture security validation

## Security Scanning

Run security scans locally:
```bash
# Quick scan (pre-commit equivalent)
./scripts/security-scan.sh --quick

# Full scan (CI equivalent)
./scripts/security-scan.sh --full
```

## Pre-Commit Checklist

Before every commit:
- [ ] Security scans pass (`./scripts/security-scan.sh --quick`)
- [ ] No secrets in code
- [ ] Dependencies audited
- [ ] Tests passing
- [ ] Code reviewed

## Reporting Vulnerabilities

If you discover a security vulnerability:

1. **DO NOT** open a public issue
2. Email: [your-security-email@example.com]
3. Include:
   - Description of vulnerability
   - Steps to reproduce
   - Potential impact
   - Suggested fix (if any)

We will respond within 48 hours.

## Security Tools

This project uses:
- **Semgrep** - Static analysis
- **TruffleHog** - Secret detection
- **npm audit** / **pip-audit** / **bundle-audit** - Dependency scanning
- **ESLint** / **Pylint** / **RuboCop** - Linting with security rules

## References

- [RFD-001: Hybrid Security Architecture](~/.claude/security-templates/RFD-001-HYBRID-SECURITY-ARCHITECTURE.md)
- [Replit: Securing AI-Generated Code](https://blog.replit.com/securing-ai-generated-code)
