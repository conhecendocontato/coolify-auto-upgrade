#!/usr/bin/env bash
# Coolify Auto-Upgrade Script
# Automatically checks for updates, backs up, and upgrades Coolify with rollback capability
#
# Usage: ./coolify-upgrade.sh [options]
# Options:
#   --dry-run    Run without making changes
#   --verbose    Enable verbose logging
#   --force      Force upgrade even if same version
#   --check-only Only check for updates, don't upgrade
#
# Author: Auto-generated
# License: MIT

set -euo pipefail

# =============================================================================
# SCRIPT CONFIGURATION
# =============================================================================

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
readonly SCRIPT_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly VERSION="1.0.0"

# =============================================================================
# SOURCE LIBRARIES
# =============================================================================

# Source all library functions
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/version.sh"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/backup.sh"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/docker.sh"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/health.sh"

# =============================================================================
# COMMAND LINE PARSING
# =============================================================================

usage() {
    cat <<EOF
$SCRIPT_NAME v$VERSION - Automated Coolify upgrade script

USAGE:
    $SCRIPT_NAME [OPTIONS]

OPTIONS:
    --dry-run       Run without making actual changes
    --verbose       Enable verbose/debug logging
    --force         Force upgrade even if on latest version
    --check-only    Only check for updates, don't upgrade
    -h, --help      Show this help message

EXAMPLES:
    # Normal upgrade run
    $SCRIPT_NAME

    # Dry run to see what would happen
    $SCRIPT_NAME --dry-run

    # Check for updates only
    $SCRIPT_NAME --check-only

    # Force upgrade to latest
    $SCRIPT_NAME --force

EOF
}

# Parse command line arguments
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --dry-run)
                export DRY_RUN=1
                log_info "DRY RUN mode enabled - no changes will be made"
                shift
                ;;
            --verbose)
                export DEBUG=1
                shift
                ;;
            --force)
                export FORCE_UPGRADE=1
                shift
                ;;
            --check-only)
                export CHECK_ONLY=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
}

# =============================================================================
# UPGRADE WORKFLOW
# =============================================================================

# Main upgrade workflow
# Returns: 0 on success, 1 on failure
perform_upgrade() {
    local current_version="$1"
    local latest_version="$2"

    log_info "=== Starting upgrade workflow ==="
    log_info "Upgrade: $current_version → $latest_version"
    send_notification "info" "Starting upgrade: $current_version → $latest_version"

    # Step 1: Initialize backup directory
    if ! init_backup_directory; then
        log_error "Failed to initialize backup directory"
        return 1
    fi

    # Step 2: Create backup
    local backup_dir
    if ! backup_dir=$(create_backup "$current_version"); then
        log_error "Failed to create backup - aborting upgrade"
        send_notification "error" "Backup failed - upgrade aborted"
        return 1
    fi

    log_info "Backup created: $backup_dir"

    # Step 3: Pull new image
    if ! pull_latest_image "$latest_version"; then
        log_error "Failed to pull image - aborting upgrade"
        send_notification "error" "Failed to pull image $latest_version"
        return 1
    fi

    # Step 4: Update compose file
    if ! update_compose_image "$latest_version"; then
        log_error "Failed to update compose file - aborting upgrade"
        send_notification "error" "Failed to update compose file"
        return 1
    fi

    # Step 5: Restart containers
    if ! restart_coolify; then
        log_error "Failed to restart containers"
        send_notification "error" "Failed to restart containers"

        # Attempt rollback
        log_warn "Attempting rollback after restart failure"
        rollback "$backup_dir" "Container restart failed"
        return 1
    fi

    # Step 6: Wait for health check
    log_info "Waiting for Coolify to become healthy..."
    if ! wait_for_health; then
        log_error "Health check failed after upgrade"

        # Verify if it's a health check issue or actual failure
        local final_health
        final_health=$(get_container_health)
        log_error "Final health status: $final_health"

        # Rollback on health check failure
        rollback "$backup_dir" "Health check failed (status: $final_health)"
        return 1
    fi

    # Step 7: Verify web interface is responding
    if ! verify_coolify_responding; then
        log_warn "Web interface verification failed - this may be temporary"

        # Give it more time
        log_info "Waiting additional 30 seconds..."
        if sleep 30 && verify_coolify_responding; then
            log_info "Web interface is now responding"
        else
            log_error "Web interface still not accessible - rolling back"
            rollback "$backup_dir" "Web interface not accessible"
            return 1
        fi
    fi

    # Step 8: Run comprehensive health check
    if ! comprehensive_health_check; then
        log_warn "Some health checks failed, but container is running"
        log_warn "Please verify manually"
    fi

    # Step 9: Record successful upgrade
    record_version_history "$current_version" "$latest_version" "success"

    # Step 10: Cleanup
    clean_old_backups
    cleanup_old_images 3

    log_info "=== Upgrade completed successfully ==="
    log_info "Coolify upgraded: $current_version → $latest_version"
    send_notification "success" "Upgrade completed: $current_version → $latest_version"

    return 0
}

# =============================================================================
# CHECK-ONLY MODE
# =============================================================================

# Run check-only mode (no upgrade)
# Returns: 0 if updates available, 1 if up to date
run_check_only() {
    log_info "=== Running in check-only mode ==="

    local current latest

    current=$(get_current_version)
    latest=$(get_latest_version)

    log_info "Current version: $current"
    log_info "Latest version:  $latest"

    if compare_versions "$latest" "$current"; then
        local result=$?
        if [[ $result -eq 1 ]]; then
            log_info "Update available!"
            send_notification "info" "Update available: $current → $latest"
            return 0
        fi
    fi

    log_info "Already up to date"
    return 1
}

# =============================================================================
# MAIN FUNCTION
# =============================================================================

main() {
    # Initialize logging first
    init_logging

    log_info "==================================================================="
    log_info "Coolify Auto-Upgrade Script v$VERSION"
    log_info "Hostname: $(hostname)"
    log_info "Timestamp: $(date -Iseconds)"
    log_info "==================================================================="

    # Parse command line arguments
    parse_arguments "$@"

    # Acquire lock to prevent concurrent runs
    acquire_lock

    # Load configuration
    load_config

    # Check dependencies
    if ! check_dependencies; then
        log_error "Missing required dependencies"
        exit 1
    fi

    # Check-only mode?
    if [[ "${CHECK_ONLY:-0}" == "1" ]]; then
        run_check_only
        exit $?
    fi

    # Check for updates
    local latest_version
    local current_version

    current_version=$(get_current_version)

    if ! latest_version=$(check_update_available); then
        # No update available
        if [[ "${FORCE_UPGRADE:-0}" != "1" ]]; then
            log_info "No update available - exiting"
            send_notification "info" "No update available - already up to date ($current_version)"
            exit 0
        fi

        # Force mode - get latest anyway
        log_info "Force mode enabled - proceeding with latest version"
        latest_version=$(get_latest_version)
    fi

    # Verify we have a valid version
    if [[ "$latest_version" == "unknown" ]] || [[ -z "$latest_version" ]]; then
        log_error "Could not determine latest version"
        exit 1
    fi

    # If forcing and already on latest, just say so
    if [[ "${FORCE_UPGRADE:-0}" == "1" ]]; then
        log_info "Force upgrade: will upgrade to $latest_version regardless"
    fi

    # Perform the upgrade
    if perform_upgrade "$current_version" "$latest_version"; then
        log_info "Upgrade successful!"
        exit 0
    else
        log_error "Upgrade failed!"
        exit 1
    fi
}

# =============================================================================
# SCRIPT ENTRY POINT
# =============================================================================

# Run main function with all arguments
main "$@"
