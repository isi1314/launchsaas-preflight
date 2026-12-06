#!/usr/bin/env bash

# Universal Security Scanner
# Usage: ./security-scan.sh [--quick|--full|--ci]
#
# This script provides a unified interface for running security scans
# across all project types. It auto-detects project type and runs
# appropriate security tools.

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Scan mode
MODE="${1:---quick}"

# Results tracking
TOTAL_ISSUES=0
CRITICAL_ISSUES=0

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Universal Security Scanner${NC}"
echo -e "${BLUE}  Mode: ${MODE}${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Function to print section headers
print_section() {
    echo ""
    echo -e "${BLUE}>>> $1${NC}"
    echo ""
}

# Function to print success
print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

# Function to print warning
print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

# Function to print error
print_error() {
    echo -e "${RED}✗ $1${NC}"
}

# Detect project type
detect_project_type() {
    local types=()

    if [ -f "package.json" ]; then
        types+=("node")
    fi

    if [ -f "requirements.txt" ] || [ -f "setup.py" ] || [ -f "pyproject.toml" ]; then
        types+=("python")
    fi

    if [ -f "Gemfile" ]; then
        types+=("ruby")
    fi

    if [ -f "go.mod" ]; then
        types+=("go")
    fi

    if [ -f "Cargo.toml" ]; then
        types+=("rust")
    fi

    echo "${types[@]}"
}

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Install tools if needed (with user permission)
check_and_install_tools() {
    local missing_tools=()

    if ! command_exists semgrep; then
        missing_tools+=("semgrep (pip install semgrep)")
    fi

    if ! command_exists trufflehog; then
        missing_tools+=("trufflehog (brew install trufflehog)")
    fi

    if [ ${#missing_tools[@]} -gt 0 ]; then
        print_warning "Missing security tools:"
        for tool in "${missing_tools[@]}"; do
            echo "  - $tool"
        done
        echo ""
        echo "Install tools? Some scans will be skipped otherwise."
        echo "You can install manually or this script can guide you."
        echo ""
    fi
}

# Run secret scanning with TruffleHog
scan_secrets() {
    print_section "Secret Detection"

    if ! command_exists trufflehog; then
        print_warning "TruffleHog not installed. Skipping secret scan."
        print_warning "Install: brew install trufflehog (macOS) or see https://github.com/trufflesecurity/trufflehog"
        return 0
    fi

    echo "Scanning for hardcoded secrets..."

    # Scan git history and filesystem
    local exclude_flag=""
    if [ -f ".trufflehog-exclude" ]; then
        exclude_flag="--exclude-paths=.trufflehog-exclude"
    fi
    if trufflehog filesystem . --no-update --only-verified --json $exclude_flag 2>&1 | grep -q '"Raw"'; then
        print_error "Secrets detected!"
        CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
        return 1
    else
        print_success "No secrets detected"
        return 0
    fi
}

# Run static analysis with Semgrep
scan_static_analysis() {
    print_section "Static Analysis (Semgrep)"

    if ! command_exists semgrep; then
        print_warning "Semgrep not installed. Skipping static analysis."
        print_warning "Install: pip install semgrep"
        return 0
    fi

    echo "Running Semgrep security rules..."

    # Use appropriate rule sets based on mode
    if [ "$MODE" == "--quick" ]; then
        # Quick scan: just security basics
        RULES="p/security-audit"
    elif [ "$MODE" == "--ci" ] || [ "$MODE" == "--full" ]; then
        # Full scan: comprehensive rules
        RULES="p/security-audit p/owasp-top-ten p/ci"
    fi

    # Run semgrep and capture output
    if semgrep --config="$RULES" --error --quiet --json -o /tmp/semgrep-results.json .; then
        print_success "Static analysis passed"
        return 0
    else
        # Semgrep exited non-zero under --error, so whatever it found is
        # BLOCKING by its own definition. Count every finding, not just
        # severity ERROR: semgrep's audit rules (p/security-audit, the bulk of
        # what runs here) are severity WARNING, so the old
        # `grep '"severity":"ERROR"'` counted a real blocking finding as 0, the
        # gate printed "Found 0 security issues", added 0 to CRITICAL_ISSUES,
        # and the commit passed - while a CI job taking semgrep's exit code
        # directly failed on the very same finding.
        if [ -f /tmp/semgrep-results.json ]; then
            local issue_count=$(grep -o '"check_id":' /tmp/semgrep-results.json | wc -l | tr -d ' ')
            # Floor at 1: semgrep said non-zero, so this must never report 0.
            [ "$issue_count" -lt 1 ] && issue_count=1
            print_error "Found $issue_count blocking Semgrep finding(s)"
            TOTAL_ISSUES=$((TOTAL_ISSUES + issue_count))
            CRITICAL_ISSUES=$((CRITICAL_ISSUES + issue_count))

            # Show summary
            semgrep --config="$RULES" --error --quiet .
        fi
        return 1
    fi
}

# Run dependency audit for Node.js
scan_node_dependencies() {
    print_section "Node.js Dependency Audit"

    if [ ! -f "package.json" ]; then
        return 0
    fi

    echo "Checking npm dependencies for vulnerabilities..."

    # Check if node_modules exists
    if [ ! -d "node_modules" ]; then
        print_warning "node_modules not found. Run 'npm install' first."
        return 0
    fi

    # Dev-only advisories are reported but do NOT block: build/lint tooling is
    # never deployed, and some chains have no fix that does not break the tool.
    local dev_high
    dev_high=$(npm audit --json 2>/dev/null | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const m=JSON.parse(s).metadata.vulnerabilities;process.stdout.write(String((m.high||0)+(m.critical||0)))}catch(e){process.stdout.write("")}})' 2>/dev/null)

    # BLOCKING gate: production dependencies only. Exit code is authoritative.
    # stderr is dropped, not merged (2>&1), so npm warnings cannot corrupt the JSON.
    if npm audit --audit-level=moderate --omit=dev --json > /tmp/npm-audit.json 2>/dev/null; then
        print_success "No production dependency vulnerabilities found"
        if [ -n "$dev_high" ] && [ "$dev_high" -gt 0 ] 2>/dev/null; then
            print_warning "$dev_high high/critical advisorie(s) in DEV-only dependencies - not deployed, not blocking"
        fi
        return 0
    fi

    # Non-zero exit => findings exist. Everything below is reporting only and
    # must never turn this into a pass.
    #
    # BUG FIXED 2026-07-25 (this gate had never blocked anything in any project
    # scaffolded from this template): `npm audit --json` pretty-prints as
    # `"total": 18`, so the old `"total":[0-9]*` regex matched the key and ZERO
    # digits, leaving $vulns empty - and the old else-branch then printed
    # "No dependency vulnerabilities found" and returned 0. Parse with node
    # (exact, and picks metadata.vulnerabilities.total rather than the much
    # larger metadata.dependencies.total later in the same file), fall back to a
    # whitespace-tolerant sed, and fail CLOSED if neither can read it.
    local vulns=""
    if command_exists node; then
        vulns=$(node -e 'try{const m=require("/tmp/npm-audit.json").metadata.vulnerabilities;process.stdout.write(String(m.total??""))}catch(e){}' 2>/dev/null)
    fi
    if [ -z "$vulns" ]; then
        vulns=$(sed -n 's/.*"total"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' /tmp/npm-audit.json | head -1)
    fi

    if [ -n "$vulns" ] && [ "$vulns" -gt 0 ] 2>/dev/null; then
        print_error "Found $vulns PRODUCTION dependency vulnerabilities"
        TOTAL_ISSUES=$((TOTAL_ISSUES + vulns))
    else
        print_error "npm audit reported findings but the count could not be parsed - failing closed"
        TOTAL_ISSUES=$((TOTAL_ISSUES + 1))
    fi
    # The summary gate exits non-zero on CRITICAL_ISSUES only, and this function
    # used to bump TOTAL_ISSUES alone - so a detected CVE still exited 0. The
    # pip-audit and bundle-audit siblings both escalate; Node did not.
    CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
    npm audit --audit-level=moderate --omit=dev
    return 1
}

# Run dependency audit for Python
scan_python_dependencies() {
    print_section "Python Dependency Audit"

    if [ ! -f "requirements.txt" ] && [ ! -f "pyproject.toml" ]; then
        return 0
    fi

    echo "Checking Python dependencies for vulnerabilities..."

    if command_exists pip-audit; then
        # Bare `pip-audit` audits whatever Python environment pip-audit itself
        # is installed into (e.g. a pipx venv) rather than this project's
        # venv/requirements, unless told otherwise - pip-audit warns about
        # this itself when it happens. Auditing requirements.txt directly
        # sidesteps environment detection entirely and matches what actually
        # ships with this project.
        local audit_target=()
        if [ -f "requirements.txt" ]; then
            audit_target=(-r requirements.txt)
        fi
        if pip-audit "${audit_target[@]}"; then
            print_success "No Python dependency vulnerabilities found"
            return 0
        else
            print_error "Python dependency vulnerabilities detected"
            CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
            return 1
        fi
    else
        print_warning "pip-audit not installed. Skipping Python dependency scan."
        print_warning "Install: pip install pip-audit"
        return 0
    fi
}

# Run dependency audit for Ruby
scan_ruby_dependencies() {
    print_section "Ruby Dependency Audit"

    if [ ! -f "Gemfile" ]; then
        return 0
    fi

    echo "Checking Ruby gems for vulnerabilities..."

    if command_exists bundle-audit; then
        bundle-audit update
        if bundle-audit check; then
            print_success "No Ruby dependency vulnerabilities found"
            return 0
        else
            print_error "Ruby dependency vulnerabilities detected"
            CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
            return 1
        fi
    else
        print_warning "bundle-audit not installed. Skipping Ruby dependency scan."
        print_warning "Install: gem install bundler-audit"
        return 0
    fi
}

# Run linting with security rules
scan_linting() {
    print_section "Linting (Security Rules)"

    local project_types=($(detect_project_type))
    local lint_passed=true

    for type in "${project_types[@]}"; do
        case "$type" in
            node)
                if [ -f ".eslintrc.js" ] || [ -f ".eslintrc.json" ] || [ -f "eslint.config.js" ]; then
                    echo "Running ESLint..."
                    if npx eslint . --max-warnings=0 2>/dev/null; then
                        print_success "ESLint passed"
                    else
                        print_error "ESLint found issues"
                        lint_passed=false
                    fi
                fi
                ;;
            python)
                if command_exists pylint; then
                    echo "Running Pylint..."
                    if pylint **/*.py 2>/dev/null; then
                        print_success "Pylint passed"
                    else
                        print_warning "Pylint found issues"
                        # Don't fail on pylint warnings
                    fi
                fi
                ;;
            ruby)
                if command_exists rubocop; then
                    echo "Running RuboCop..."
                    if rubocop; then
                        print_success "RuboCop passed"
                    else
                        print_error "RuboCop found issues"
                        lint_passed=false
                    fi
                fi
                ;;
        esac
    done

    if [ "$lint_passed" = true ]; then
        return 0
    else
        TOTAL_ISSUES=$((TOTAL_ISSUES + 1))
        return 1
    fi
}

# Main execution
main() {
    local start_time=$(date +%s)
    local scan_failures=0

    # Check for required tools
    check_and_install_tools

    # Detect project type
    local project_types=($(detect_project_type))

    if [ ${#project_types[@]} -eq 0 ]; then
        print_warning "No recognized project type found (Node.js, Python, Ruby, Go, Rust)"
        print_warning "Will run language-agnostic scans only"
    else
        echo "Detected project types: ${project_types[*]}"
        echo ""
    fi

    # Run scans based on mode
    if [ "$MODE" == "--quick" ]; then
        # Quick mode: essential security checks only
        scan_secrets || scan_failures=$((scan_failures + 1))
        scan_static_analysis || scan_failures=$((scan_failures + 1))

        # Project-specific dependency scans
        for type in "${project_types[@]}"; do
            case "$type" in
                node) scan_node_dependencies || scan_failures=$((scan_failures + 1)) ;;
                python) scan_python_dependencies || scan_failures=$((scan_failures + 1)) ;;
                ruby) scan_ruby_dependencies || scan_failures=$((scan_failures + 1)) ;;
            esac
        done
    else
        # Full/CI mode: comprehensive scans
        scan_secrets || scan_failures=$((scan_failures + 1))
        scan_static_analysis || scan_failures=$((scan_failures + 1))
        scan_linting || scan_failures=$((scan_failures + 1))

        # Project-specific dependency scans
        for type in "${project_types[@]}"; do
            case "$type" in
                node) scan_node_dependencies || scan_failures=$((scan_failures + 1)) ;;
                python) scan_python_dependencies || scan_failures=$((scan_failures + 1)) ;;
                ruby) scan_ruby_dependencies || scan_failures=$((scan_failures + 1)) ;;
            esac
        done
    fi

    # Print summary
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}  Scan Summary${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo "Duration: ${duration}s"
    echo "Total issues: $TOTAL_ISSUES"
    echo "Critical issues: $CRITICAL_ISSUES"
    echo "Failed scans: $scan_failures"
    echo ""

    # A scanner that exited non-zero can NEVER be reported as passing. This is
    # the structural guard: `scan_failures` was computed and printed but never
    # consulted, so any counting bug inside a scan function (the Semgrep
    # severity mismatch above, the npm audit parse bug before it) silently
    # downgraded a hard failure to "PASSED" with a contradictory
    # "Failed scans: 1" line right above it. Now the count itself blocks, so a
    # future miscount fails closed instead of open.
    if [ $scan_failures -gt 0 ] && [ $CRITICAL_ISSUES -eq 0 ]; then
        print_error "SECURITY SCAN FAILED - $scan_failures scan(s) exited non-zero"
        echo ""
        echo "A scan reported failure but produced no counted issues - treat as"
        echo "blocking and investigate the scanner output above."
        exit 1
    fi

    if [ $CRITICAL_ISSUES -gt 0 ]; then
        print_error "SECURITY SCAN FAILED - Critical issues found"
        echo ""
        echo "Fix critical issues before committing."
        exit 1
    elif [ $TOTAL_ISSUES -gt 0 ]; then
        print_warning "Security scan completed with warnings"
        echo ""
        echo "Review warnings before committing."
        exit 0
    else
        print_success "SECURITY SCAN PASSED"
        echo ""
        exit 0
    fi
}

# Run main function
main
