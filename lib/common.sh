#!/usr/bin/env bash
# Common utility functions for Coolify auto-upgrade
# Provides: logging, configuration management, lock handling, notifications

set -euo pipefail

# =============================================================================
# CONFIGURATION - Use functions for testability
# =============================================================================

# Default values (set only if not already set to allow re-sourcing)
: "${_DEFAULT_SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
: "${_DEFAULT_CONFIG_FILE:=/opt/coolify-auto-upgrade/configs/upgrade.conf}"
: "${_DEFAULT_LOG_FILE:=/var/log/coolify-auto-upgrade.log}"
: "${_DEFAULT_LOCK_FILE:=/var/run/coolify-auto-upgrade.lock}"
: "${_DEFAULT_COOLIFY_DIR:=/data/coolify/source}"

# Getter functions - these check environment variables first, then use defaults
# Use printf for safer output with set -u
get_script_dir() { printf '%s\n' "${SCRIPT_DIR:-${_DEFAULT_SCRIPT_DIR}}"; }
get_config_file() { printf '%s\n' "${CONFIG_FILE:-${_DEFAULT_CONFIG_FILE}}"; }
get_log_file() { printf '%s\n' "${LOG_FILE:-${_DEFAULT_LOG_FILE}}"; }
get_lock_file() { printf '%s\n' "${LOCK_FILE:-${_DEFAULT_LOCK_FILE}}"; }
get_coolify_dir() { printf '%s\n' "${COOLIFY_DIR:-${_DEFAULT_COOLIFY_DIR}}"; }
get_coolify_compose() {
    local dir
    dir="$(get_coolify_dir)"
    printf '%s\n' "${COOLIFY_COMPOSE:-${dir}/docker-compose.yml}";
}

# Runtime config values (set by load_config)
get_health_check_timeout() { printf '%s\n' "${HEALTH_CHECK_TIMEOUT:-300}"; }
get_health_check_interval() { printf '%s\n' "${HEALTH_CHECK_INTERVAL:-5}"; }
get_backup_retention_days() { printf '%s\n' "${BACKUP_RETENTION_DAYS:-30}"; }
get_backup_base_dir() { printf '%s\n' "${BACKUP_BASE_DIR:-/data/coolify-backups}"; }
is_dry_run() { [[ "${DRY_RUN:-0}" == "1" ]]; }
is_debug() { [[ "${DEBUG:-0}" == "1" ]]; }

# =============================================================================
# LOGGING FUNCTIONS
# =============================================================================

# Log informational message
log_info() {
    _log "INFO" "$1"
}

# Log warning message
log_warn() {
    _log "WARN" "$1"
}

# Log error message (to stderr and log file)
log_error() {
    _log "ERROR" "$1" >&2
}

# Log debug message (only when DEBUG=1)
log_debug() {
    if is_debug; then
        _log "DEBUG" "$1"
    fi
}

# Internal logging function
# Args: level, message
_log() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"

    # Get log file - use a subshell with set +u to safely access variables
    local log_file
    log_file="$(set +u; echo "${LOG_FILE:-${_DEFAULT_LOG_FILE:-/var/log/coolify-auto-upgrade.log}}")"

    # Ensure log directory exists
    local log_dir
    log_dir="$(dirname "$log_file")"
    [[ ! -d "$log_dir" ]] && mkdir -p "$log_dir" 2>/dev/null || true

    # Write to both stdout and log file
    echo "[$timestamp] [$level] $message" | tee -a "$log_file" 2>/dev/null || echo "[$timestamp] [$level] $message"
}

# =============================================================================
# CONFIGURATION MANAGEMENT
# =============================================================================

# Load configuration from file and set as environment variables
# Preserves any values already set via command line arguments
load_config() {
    local config_file
    config_file="$(set +u; echo "${CONFIG_FILE:-${_DEFAULT_CONFIG_FILE:-/opt/coolify-auto-upgrade/configs/upgrade.conf}}")"

    # Mark which variables were already set (command line args take precedence)
    # Use set +u to safely check if variables are set
    [[ -n "$(set +u; echo "${DRY_RUN+x}")" ]] && _SAVED_DRY_RUN="$DRY_RUN" || true
    [[ -n "$(set +u; echo "${DEBUG+x}")" ]] && _SAVED_DEBUG="$DEBUG" || true
    [[ -n "$(set +u; echo "${FORCE_UPGRADE+x}")" ]] && _SAVED_FORCE_UPGRADE="$FORCE_UPGRADE" || true

    # Load user config if exists
    if [[ -f "$config_file" ]]; then
        # shellcheck source=/dev/null
        source "$config_file"
    fi

    # Set defaults for any unset values
    : "${HEALTH_CHECK_TIMEOUT:=300}"
    : "${HEALTH_CHECK_INTERVAL:=5}"
    : "${BACKUP_RETENTION_DAYS:=30}"
    : "${BACKUP_BASE_DIR:=/data/coolify-backups}"

    # Restore command-line arguments (they take precedence over config file)
    [[ -n "${_SAVED_DRY_RUN+x}" ]] && export DRY_RUN="$_SAVED_DRY_RUN" || true
    [[ -n "${_SAVED_DEBUG+x}" ]] && export DEBUG="$_SAVED_DEBUG" || true
    [[ -n "${_SAVED_FORCE_UPGRADE+x}" ]] && export FORCE_UPGRADE="$_SAVED_FORCE_UPGRADE" || true

    # Export all config values
    export HEALTH_CHECK_TIMEOUT
    export HEALTH_CHECK_INTERVAL
    export BACKUP_RETENTION_DAYS
    export BACKUP_BASE_DIR

    log_debug "Configuration loaded"
    log_debug "HEALTH_CHECK_TIMEOUT=$HEALTH_CHECK_TIMEOUT"
    log_debug "HEALTH_CHECK_INTERVAL=$HEALTH_CHECK_INTERVAL"
    log_debug "BACKUP_RETENTION_DAYS=$BACKUP_RETENTION_DAYS"
    log_debug "DRY_RUN=${DRY_RUN:-0}"
    log_debug "FORCE_UPGRADE=${FORCE_UPGRADE:-0}"
}

# =============================================================================
# LOCK MANAGEMENT
# =============================================================================

# Acquire file lock to prevent concurrent runs
# Uses flock on file descriptor 200
# Exits with error if lock cannot be acquired
acquire_lock() {
    local lock_file
    lock_file="$(get_lock_file)"
    exec 200>"$lock_file"
    if ! flock -n 200; then
        log_error "Another instance is already running (lock file: $lock_file)"
        exit 1
    fi
    log_debug "Lock acquired: $lock_file"
}

# =============================================================================
# DEPENDENCY CHECKING
# =============================================================================

# Check if required commands are available
# Returns 0 if all dependencies present, 1 otherwise
check_dependencies() {
    local missing=()

    # Check for required commands
    for cmd in docker curl jq; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing required commands: ${missing[*]}"
        log_error "Please install missing dependencies and try again"
        return 1
    fi

    log_debug "All dependencies satisfied"
    return 0
}

# =============================================================================
# TELEGRAM NOTIFICATIONS
# =============================================================================

# Send notification via Telegram
# Args: status (success|error|warning|info), message
# Uses existing telegram-functions.sh if available
send_notification() {
    local status="$1"
    local message="$2"
    local emoji

    # Map status to emoji
    case "$status" in
        success) emoji="✅" ;;
        error)   emoji="❌" ;;
        warning) emoji="⚠️" ;;
        info)    emoji="ℹ️" ;;
        *)       emoji="🔄" ;;
    esac

    local hostname
    hostname="$(hostname)"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"

    # Format message with Markdown
    local full_message="${emoji} *Coolify Auto-Upgrade* [${hostname}]: ${message}\n\n\`${timestamp}\`"

    # Try to use existing Telegram functions
    local telegram_functions="/opt/claude-code-telegram/scripts/telegram-functions.sh"

    if [[ -f "$telegram_functions" ]]; then
        # shellcheck source=/dev/null
        source "$telegram_functions"

        # Check if credentials are loaded
        if [[ -n "${TELEGRAM_BOT_TOKEN:-}" ]] && [[ -n "${TELEGRAM_ADMIN_CHAT_ID:-}" ]]; then
            if send_telegram_alert "$full_message" 2>/dev/null; then
                log_debug "Telegram notification sent"
                return 0
            fi
        fi
    fi

    # Fallback: just log that notification failed
    log_warn "Telegram notification not sent (functions unavailable or not configured)"
    return 1
}

# =============================================================================
# UTILITY FUNCTIONS
# =============================================================================

# Get current timestamp in ISO 8601 format
get_timestamp() {
    date -Iseconds
}

# Get current hostname
get_hostname() {
    hostname
}

# Check if running as root
require_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root"
        return 1
    fi
    return 0
}

# Validate directory exists and is writable
# Args: directory path
validate_directory_writable() {
    local dir="$1"

    if [[ ! -d "$dir" ]]; then
        log_error "Directory does not exist: $dir"
        return 1
    fi

    if [[ ! -w "$dir" ]]; then
        log_error "Directory is not writable: $dir"
        return 1
    fi

    return 0
}

# =============================================================================
# INITIALIZATION
# =============================================================================

# Initialize logging (ensure log file exists)
init_logging() {
    # Get log file - use a subshell with set +u to safely access variables
    local log_file
    log_file="$(set +u; echo "${LOG_FILE:-${_DEFAULT_LOG_FILE:-/var/log/coolify-auto-upgrade.log}}")"
    local log_dir
    log_dir="$(dirname "$log_file")"

    if [[ ! -d "$log_dir" ]]; then
        mkdir -p "$log_dir" 2>/dev/null || true
    fi

    # Create log file if it doesn't exist
    if [[ ! -f "$log_file" ]]; then
        touch "$log_file" 2>/dev/null || true
    fi

    log_debug "Logging initialized: $log_file"
}
