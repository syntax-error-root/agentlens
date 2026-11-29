#!/usr/bin/env bash
# ==============================================================================
# AgentLens Unified Self-Hosted Installer & Agent Auto-Configurator
# Supports: Zero-touch human setup, interactive customization, and headless AI agent orchestration.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# ANSI formatting
BOLD="\033[1m"
GREEN="\033[32m"
BLUE="\033[34m"
YELLOW="\033[33m"
RED="\033[31m"
CYAN="\033[36m"
RESET="\033[0m"

# Default configuration
MODE="docker"
INTERACTIVE=false
HEADLESS=false
AGENT_MODE=false
JSON_OUTPUT=false
SKIP_BOOTSTRAP=false
TARGET_DIR=""

API_PORT="8080"
OTLP_PORT="4318"
DASHBOARD_PORT="3000"

ADMIN_EMAIL="admin@agentlens.local"
ADMIN_PASSWORD=""
ORG_NAME="Default Organization"
PROJECT_NAME="Default Project"

log() {
    if [ "$JSON_OUTPUT" = false ]; then
        echo -e "${BLUE}[AgentLens]${RESET} $*"
    fi
}

log_success() {
    if [ "$JSON_OUTPUT" = false ]; then
        echo -e "${GREEN}[✔]${RESET} $*"
    fi
}

log_warn() {
    if [ "$JSON_OUTPUT" = false ]; then
        echo -e "${YELLOW}[⚠]${RESET} $*" >&2
    fi
}

log_error() {
    if [ "$JSON_OUTPUT" = false ]; then
        echo -e "${RED}[✖]${RESET} $*" >&2
    fi
}

show_help() {
    cat <<EOF
AgentLens Unified Installer & Agent Auto-Configurator

Usage:
  ./scripts/install.sh [options]

Modes:
  --mode <docker|native>     Installation target (default: docker)
  -i, --interactive          Interactive prompt wizard
  --headless                 Non-interactive automated installation (default if agent)
  --agent                    Autonomous AI Agent mode (silent logs, outputs .env.agentlens)
  --json                     Output final provisioning details as structured JSON to stdout
  --target-dir <path>        Inject .env.agentlens into an external project directory

Options:
  --api-port <port>          API listener port (default: 8080)
  --otlp-port <port>         OTLP HTTP trace ingestion port (default: 4318)
  --dashboard-port <port>    Web dashboard port (default: 3000)
  --admin-email <email>      First-owner admin email (default: admin@agentlens.local)
  --admin-password <pass>    First-owner password (default: auto-generated cryptographically)
  --org-name <name>          Initial organization name (default: "Default Organization")
  --project-name <name>      Initial project name (default: "Default Project")
  --skip-bootstrap           Only start database and daemons; skip API first-owner provisioning
  -h, --help                 Show this help message

Examples:
  # Standard one-line human install:
  ./scripts/install.sh

  # AI Agent headless installation & auto-injection:
  ./scripts/install.sh --agent --target-dir ../my-ai-agent --json
EOF
    exit 0
}

# Parse command line flags
while [[ $# -gt 0 ]]; do
    case "$1" in
        --mode)
            MODE="$2"
            shift 2
            ;;
        -i|--interactive)
            INTERACTIVE=true
            shift
            ;;
        --headless)
            HEADLESS=true
            shift
            ;;
        --agent)
            AGENT_MODE=true
            HEADLESS=true
            shift
            ;;
        --json)
            JSON_OUTPUT=true
            HEADLESS=true
            shift
            ;;
        --target-dir)
            TARGET_DIR="$2"
            shift 2
            ;;
        --api-port)
            API_PORT="$2"
            shift 2
            ;;
        --otlp-port)
            OTLP_PORT="$2"
            shift 2
            ;;
        --dashboard-port)
            DASHBOARD_PORT="$2"
            shift 2
            ;;
        --admin-email)
            ADMIN_EMAIL="$2"
            shift 2
            ;;
        --admin-password)
            ADMIN_PASSWORD="$2"
            shift 2
            ;;
        --org-name)
            ORG_NAME="$2"
            shift 2
            ;;
        --project-name)
            PROJECT_NAME="$2"
            shift 2
            ;;
        --skip-bootstrap)
            SKIP_BOOTSTRAP=true
            shift
            ;;
        -h|--help)
            show_help
            ;;
        *)
            log_error "Unknown argument: $1"
            show_help
            ;;
    esac
done

cd "$ROOT_DIR"

# Helper for secure random string generation
rand_hex() {
    local len="${1:-32}"
    if command -v openssl >/dev/null 2>&1; then
        openssl rand -hex "$len"
    else
        head -c "$len" /dev/urandom | od -An -tx1 | tr -d ' \n'
    fi
}

rand_alnum() {
    local len="${1:-24}"
    if command -v openssl >/dev/null 2>&1; then
        openssl rand -base64 "$((len * 2))" | tr -dc 'a-zA-Z0-9' | head -c "$len"
    else
        head -c "$((len * 4))" /dev/urandom | tr -dc 'a-zA-Z0-9' | head -c "$len"
    fi
}

# Check port availability using portable python socket bind test
check_port() {
    local port="$1"
    python3 -c "import socket, sys
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
try:
    s.bind(('0.0.0.0', int('$port')))
    s.close()
    sys.exit(0)
except Exception:
    sys.exit(1)
" >/dev/null 2>&1
}

# 1. Pre-flight system validation
log "Executing system pre-flight checks..."

if ! command -v curl >/dev/null 2>&1; then
    log_error "curl is required but not installed."
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    log_error "python3 is required for installer orchestration and JSON handling."
    exit 1
fi

if [ "$MODE" = "docker" ]; then
    if ! command -v docker >/dev/null 2>&1; then
        log_error "Docker is required for mode 'docker'. Please install Docker Engine."
        exit 1
    fi
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker daemon is not responsive. Ensure docker service is running."
        exit 1
    fi
    if ! docker compose version >/dev/null 2>&1; then
        log_error "Docker Compose v2 is required ('docker compose')."
        exit 1
    fi
elif [ "$MODE" = "native" ]; then
    if ! command -v cargo >/dev/null 2>&1; then
        log_error "Rust toolchain ('cargo') is required for native mode."
        exit 1
    fi
    if ! command -v node >/dev/null 2>&1; then
        log_error "Node.js 18+ is required for dashboard in native mode."
        exit 1
    fi
else
    log_error "Unsupported mode: $MODE (must be 'docker' or 'native')"
    exit 1
fi

# Check ports
for p in "$API_PORT" "$OTLP_PORT" "$DASHBOARD_PORT"; do
    if ! check_port "$p"; then
        log_warn "Port $p is currently in use or unavailable on host."
    fi
done

# 2. Interactive prompt if requested
if [ "$INTERACTIVE" = true ] && [ "$HEADLESS" = false ]; then
    echo -e "\n${BOLD}--- AgentLens Interactive Configuration ---${RESET}"
    read -rp "Installation mode [docker/native] (default: ${MODE}): " input_mode
    [ -n "$input_mode" ] && MODE="$input_mode"

    read -rp "Admin Email (default: ${ADMIN_EMAIL}): " input_email
    [ -n "$input_email" ] && ADMIN_EMAIL="$input_email"

    read -rp "Admin Password (leave blank to auto-generate): " input_pass
    [ -n "$input_pass" ] && ADMIN_PASSWORD="$input_pass"

    read -rp "Organization Name (default: ${ORG_NAME}): " input_org
    [ -n "$input_org" ] && ORG_NAME="$input_org"

    read -rp "Default Project Name (default: ${PROJECT_NAME}): " input_proj
    [ -n "$input_proj" ] && PROJECT_NAME="$input_proj"
fi

if [ -z "$ADMIN_PASSWORD" ]; then
    ADMIN_PASSWORD="$(rand_alnum 20)"
fi

ORG_SLUG="$(echo "$ORG_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')"
[ -z "$ORG_SLUG" ] && ORG_SLUG="default-org"

# 3. Environment Secrets Provisioning
log "Generating cryptographically secure secrets and configuring .env..."

ENV_FILE="${ROOT_DIR}/.env"
if [ ! -f "$ENV_FILE" ]; then
    SESSION_SECRET="$(rand_hex 32)"
    APP_ENCRYPTION_KEY="$(rand_hex 32)"
    POSTGRES_PASS="$(rand_alnum 24)"
    MINIO_PASS="$(rand_alnum 24)"

    cat <<EOF > "$ENV_FILE"
# AgentLens Environment Configuration
# Generated automatically on $(date -u +"%Y-%m-%dT%H:%M:%SZ")
APP_ENV=production
API_BIND_ADDR=0.0.0.0:${API_PORT}
OTLP_HTTP_BIND_ADDR=0.0.0.0:${OTLP_PORT}

POSTGRES_USER=postgres
POSTGRES_PASSWORD=${POSTGRES_PASS}
POSTGRES_DB=agentlens
DATABASE_URL=postgres://postgres:${POSTGRES_PASS}@postgres:5432/agentlens

REDIS_URL=redis://redis:6379

MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=${MINIO_PASS}
S3_ENDPOINT=http://minio:9000
S3_BUCKET=agentlens-payloads

SESSION_SECRET=${SESSION_SECRET}
APP_ENCRYPTION_KEY=${APP_ENCRYPTION_KEY}
AUTO_MIGRATE=true
EOF
    log_success "Created fresh production .env file with generated credentials."
else
    log "Existing .env detected; preserving established database secrets."
fi

# 4. Service Launch
if [ "$MODE" = "docker" ]; then
    log "Starting AgentLens containers via Docker Compose..."
    docker compose up -d
elif [ "$MODE" = "native" ]; then
    log "Running native build and migration check..."
    cargo run --bin agentlens-api -- --migrate-only || true
fi

# 5. Health Check & Ready Polling
API_URL="http://localhost:${API_PORT}"
DASHBOARD_URL="http://localhost:${DASHBOARD_PORT}"
OTLP_URL="http://localhost:${OTLP_PORT}/v1/traces"

log "Waiting for AgentLens API daemon to become healthy at ${API_URL}..."
MAX_ATTEMPTS=45
ATTEMPT=0
API_READY=false

while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
    if curl -sf "${API_URL}/api/v1/auth/bootstrap/status" >/dev/null 2>&1; then
        API_READY=true
        break
    fi
    ATTEMPT=$((ATTEMPT + 1))
    sleep 1
done

if [ "$API_READY" = false ]; then
    log_error "API failed to report ready after ${MAX_ATTEMPTS} seconds. Inspect logs with 'docker compose logs'."
    exit 1
fi
log_success "AgentLens API is live and accepting connections."

# 6. Automated First-Owner Bootstrap & Scoped Key Creation
ORG_ID=""
PROJECT_ID=""
API_KEY=""

if [ "$SKIP_BOOTSTRAP" = false ]; then
    BOOTSTRAP_STATUS="$(curl -sf "${API_URL}/api/v1/auth/bootstrap/status" || echo '{"can_bootstrap":false}')"
    CAN_BOOTSTRAP="$(python3 -c "import sys, json; data=json.loads('''$BOOTSTRAP_STATUS'''); print(data.get('can_bootstrap', False))" 2>/dev/null || echo "False")"

    if [ "$CAN_BOOTSTRAP" = "True" ]; then
        log "Initializing first-owner bootstrap..."
        COOKIE_JAR="$(mktemp)"

        BOOTSTRAP_PAYLOAD=$(python3 -c "import json
print(json.dumps({
    'email': '$ADMIN_EMAIL',
    'password': '$ADMIN_PASSWORD',
    'organization_name': '$ORG_NAME',
    'organization_slug': '$ORG_SLUG',
    'default_project_name': '$PROJECT_NAME'
}))")

        BOOTSTRAP_RESP="$(curl -s -c "$COOKIE_JAR" -X POST "${API_URL}/api/v1/auth/bootstrap" \
            -H "Content-Type: application/json" \
            -d "$BOOTSTRAP_PAYLOAD")"

        CSRF_TOKEN="$(python3 -c "import sys, json; data=json.loads('''$BOOTSTRAP_RESP'''); print(data.get('csrf_token', ''))" 2>/dev/null || true)"
        ORG_ID="$(python3 -c "import sys, json; data=json.loads('''$BOOTSTRAP_RESP'''); print(data.get('organization', {}).get('id', ''))" 2>/dev/null || true)"
        PROJECT_ID="$(python3 -c "import sys, json; data=json.loads('''$BOOTSTRAP_RESP'''); print(data.get('project', {}).get('id', ''))" 2>/dev/null || true)"
        ENV_ID="$(python3 -c "import sys, json; data=json.loads('''$BOOTSTRAP_RESP'''); envs=data.get('environments', []); print(envs[0].get('id', '') if envs else '')" 2>/dev/null || true)"

        if [ -n "$PROJECT_ID" ] && [ -n "$ENV_ID" ]; then
            log "Provisioning default telemetry API key for agents..."
            KEY_PAYLOAD=$(python3 -c "import json
print(json.dumps({
    'environment_id': '$ENV_ID',
    'name': 'Default Agent Key',
    'scopes': ['telemetry:write']
}))")

            KEY_RESP="$(curl -s -b "$COOKIE_JAR" -X POST "${API_URL}/api/v1/projects/${PROJECT_ID}/api-keys" \
                -H "Content-Type: application/json" \
                -H "X-CSRF-Token: ${CSRF_TOKEN}" \
                -d "$KEY_PAYLOAD")"

            API_KEY="$(python3 -c "import sys, json; data=json.loads('''$KEY_RESP'''); print(data.get('secret', ''))" 2>/dev/null || true)"
            log_success "First-owner bootstrapped successfully. Scoped API key generated."
        fi
        rm -f "$COOKIE_JAR"
    else
        log "Instance is already bootstrapped. Skipping first-owner creation."
    fi
fi

# 7. Agent Auto-Config File Emission
AGENT_DOTENV="${ROOT_DIR}/.env.agentlens"
cat <<EOF > "$AGENT_DOTENV"
# AgentLens Agent Connection Environment
# Generated on $(date -u +"%Y-%m-%dT%H:%M:%SZ")
AGENTLENS_API_KEY="${API_KEY}"
AGENTLENS_BASE_URL="${API_URL}"
AGENTLENS_PROJECT_ID="${PROJECT_ID}"
OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:${OTLP_PORT}"
OTEL_EXPORTER_OTLP_HEADERS="x-agentlens-key=${API_KEY}"
EOF

if [ -n "$TARGET_DIR" ] && [ -d "$TARGET_DIR" ]; then
    cp "$AGENT_DOTENV" "${TARGET_DIR}/.env.agentlens"
    log_success "Injected .env.agentlens into target directory: ${TARGET_DIR}"
fi

# 8. Output Presentation
if [ "$JSON_OUTPUT" = true ]; then
    python3 -c "import json
result = {
    'status': 'ready',
    'dashboard_url': '$DASHBOARD_URL',
    'api_url': '$API_URL/api/v1',
    'otlp_endpoint': '$OTLP_URL',
    'admin_email': '$ADMIN_EMAIL',
    'admin_password': '$ADMIN_PASSWORD',
    'organization_id': '$ORG_ID',
    'project_id': '$PROJECT_ID',
    'api_key': '$API_KEY',
    'agent_env_file': '$AGENT_DOTENV'
}
print(json.dumps(result, indent=2))"
else
    cat <<EOF

${BOLD}╔═════════════════════════════════════════════════════════════════════════════╗${RESET}
${BOLD}║                  AgentLens Platform Successfully Installed                  ║${RESET}
${BOLD}╚═════════════════════════════════════════════════════════════════════════════╝${RESET}

  ${CYAN}Web Dashboard:${RESET}       ${DASHBOARD_URL}
  ${CYAN}Control Plane API:${RESET}   ${API_URL}/api/v1
  ${CYAN}OTLP Ingestion:${RESET}      ${OTLP_URL}

${BOLD}── Administrative Credentials ─────────────────────────────────────────────────${RESET}
  ${CYAN}Admin Email:${RESET}         ${ADMIN_EMAIL}
  ${CYAN}Admin Password:${RESET}      ${ADMIN_PASSWORD}
  ${CYAN}Organization ID:${RESET}     ${ORG_ID:-[Existing / Preserved]}
  ${CYAN}Project ID:${RESET}          ${PROJECT_ID:-[Existing / Preserved]}

${BOLD}── Agent Telemetry Key ────────────────────────────────────────────────────────${RESET}
  ${GREEN}AGENTLENS_API_KEY:${RESET}   ${API_KEY:-[Preserved in existing configuration]}
  ${CYAN}Agent Dotfile:${RESET}       ${AGENT_DOTENV}

${BOLD}── Quick Verification ─────────────────────────────────────────────────────────${RESET}
  Send a test trace from Python:
    ${YELLOW}python3 scripts/verify_telemetry.py${RESET}

  Launch Dashboard in Browser:
    ${YELLOW}xdg-open ${DASHBOARD_URL} || open ${DASHBOARD_URL}${RESET}

EOF
fi
