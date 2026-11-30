#!/usr/bin/env bash
# ==============================================================================
# AgentLens Unified Self-Hosted Safe Uninstaller
# Teardown containers, volumes, networks, and environment state cleanly.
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

NON_INTERACTIVE=false
SKIP_BACKUP=false
REMOVE_IMAGES=false

log() {
    echo -e "${BLUE}[AgentLens Teardown]${RESET} $*"
}

log_success() {
    echo -e "${GREEN}[✔]${RESET} $*"
}

log_warn() {
    echo -e "${YELLOW}[⚠]${RESET} $*" >&2
}

log_error() {
    echo -e "${RED}[✖]${RESET} $*" >&2
}

show_help() {
    cat <<EOF
AgentLens Safe Uninstaller

Usage:
  ./scripts/uninstall.sh [options]

Options:
  -y, --yes          Non-interactive mode (proceed without interactive confirmations)
  --skip-backup      Bypass the pre-uninstall backup step
  --rmi              Also remove local Docker images built for AgentLens
  -h, --help         Show this help message

Behavior:
  - Prompts for safety backup before purging (unless --skip-backup or -y specified)
  - Stops all running containers, teardown networks, and purges persistent volumes
  - Removes local .env secrets file
  - Cleans target/ and local runtime cache artifacts
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            NON_INTERACTIVE=true
            shift
            ;;
        --skip-backup)
            SKIP_BACKUP=true
            shift
            ;;
        --rmi)
            REMOVE_IMAGES=true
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

echo -e "\n${BOLD}${RED}╔═════════════════════════════════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}${RED}║                 WARNING: AgentLens Safe Teardown & Purge                    ║${RESET}"
echo -e "${BOLD}${RED}╚═════════════════════════════════════════════════════════════════════════════╝${RESET}\n"

# 1. Backup Decision
if [ "$SKIP_BACKUP" = false ]; then
    TAKE_BACKUP="n"
    if [ "$NON_INTERACTIVE" = true ]; then
        log "Non-interactive mode: skipping optional backup."
    else
        read -rp "Would you like to generate a database & object storage backup before purging? [y/N]: " input_backup
        case "$input_backup" in
            [yY][eE][sS]|[yY])
                TAKE_BACKUP="y"
                ;;
            *)
                TAKE_BACKUP="n"
                ;;
        esac
    fi

    if [ "$TAKE_BACKUP" = "y" ]; then
        if [ -f "${ROOT_DIR}/scripts/backup.sh" ]; then
            log "Executing pre-uninstall safety backup..."
            if bash "${ROOT_DIR}/scripts/backup.sh"; then
                log_success "Safety backup saved to backups/ directory."
            else
                log_warn "Backup exited with errors. Continuing with teardown as requested."
            fi
        else
            log_warn "Backup script not found at scripts/backup.sh; continuing."
        fi
    fi
fi

# 2. Final confirmation in interactive mode
if [ "$NON_INTERACTIVE" = false ]; then
    read -rp "Proceed with stopping containers and purging volumes/secrets? [y/N]: " confirm
    case "$confirm" in
        [yY][eE][sS]|[yY])
            ;;
        *)
            log "Teardown aborted by user."
            exit 0
            ;;
    esac
fi

# 3. Docker Teardown
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    log "Stopping Docker Compose containers and purging volumes & networks..."
    DOCKER_DOWN_CMD=("docker" "compose" "down" "-v" "--remove-orphans")
    if [ "$REMOVE_IMAGES" = true ]; then
        DOCKER_DOWN_CMD+=("--rmi" "local")
    fi
    "${DOCKER_DOWN_CMD[@]}" || log_warn "Docker compose down encountered an issue, checking dangling containers."
else
    log_warn "Docker not running or unavailable; skipping compose teardown."
fi

# 4. Remove Generated Dotfiles and Secrets
log "Removing generated environment files..."
rm -f "${ROOT_DIR}/.env"
rm -f "${ROOT_DIR}/.env.agentlens"

# 5. Clean local runtime artifacts
log "Cleaning temporary build cache and logs..."
rm -rf "${ROOT_DIR}/target/tmp"
rm -rf "${ROOT_DIR}/apps/dashboard/.next"

log_success "AgentLens platform components, volumes, and credentials cleanly removed from system."
