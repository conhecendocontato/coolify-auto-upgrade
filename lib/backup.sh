#!/usr/bin/env bash
# Backup and restore functions for Coolify auto-upgrade
# Provides: backup creation, rollback, backup cleanup

set -euo pipefail

# Source common functions for logging
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# =============================================================================
# BACKUP CREATION
# =============================================================================

# Create a backup of Coolify configuration and state before upgrade
# Args: current_version
# Returns: backup directory path
create_backup() {
    local current_version="$1"

    log_info "Creating backup before upgrade (current: $current_version)"

    # Get config values
    local backup_base_dir
    backup_base_dir="$(get_backup_base_dir)"
    local coolify_dir
    coolify_dir="$(get_coolify_dir)"
    local coolify_compose
    coolify_compose="$(get_coolify_compose)"

    # Check DRY_RUN mode using the function
    if is_dry_run; then
        log_info "DRY RUN: Would create backup"
        return 0
    fi

    # Create backup directory with timestamp
    local backup_date
    backup_date="$(date '+%Y%m%d_%H%M%S')"
    local backup_dir="$backup_base_dir/$backup_date"

    if ! mkdir -p "$backup_dir"; then
        log_error "Failed to create backup directory: $backup_dir"
        return 1
    fi

    log_debug "Backup directory: $backup_dir"

    # Backup docker-compose.yml
    if [[ -f "$coolify_compose" ]]; then
        if cp "$coolify_compose" "$backup_dir/docker-compose.yml"; then
            log_info "Backed up docker-compose.yml"
        else
            log_error "Failed to backup docker-compose.yml"
            return 1
        fi
    else
        log_warn "docker-compose.yml not found at $coolify_compose"
    fi

    # Backup .env file if exists
    local env_file="$coolify_dir/.env"
    if [[ -f "$env_file" ]]; then
        if cp "$env_file" "$backup_dir/.env"; then
            log_info "Backed up .env file"
        else
            log_error "Failed to backup .env file"
            return 1
        fi
    fi

    # Record current version for rollback
    if echo "$current_version" > "$backup_dir/previous_version"; then
        log_info "Recorded previous version: $current_version"
    else
        log_error "Failed to record previous version"
        return 1
    fi

    # Backup SSH keys (critical for deployment functionality)
    # Use find for safe file handling without dangerous wildcards
    local ssh_keys_dir="/data/coolify/ssh/keys"
    if [[ -d "$ssh_keys_dir" ]]; then
        if mkdir -p "$backup_dir/ssh_keys"; then
            local backup_failed=0
            # Backup regular files safely
            find "$ssh_keys_dir" -maxdepth 1 -type f -print0 2>/dev/null | \
                while IFS= read -r -d '' keyfile; do
                    if ! cp "$keyfile" "$backup_dir/ssh_keys/"; then
                        log_warn "Failed to backup SSH key: $keyfile"
                        backup_failed=1
                    fi
                done
            # Handle dotfiles explicitly
            find "$ssh_keys_dir" -maxdepth 1 -name '.*' -type f -print0 2>/dev/null | \
                while IFS= read -r -d '' dotfile; do
                    if ! cp "$dotfile" "$backup_dir/ssh_keys/"; then
                        log_warn "Failed to backup SSH dotfile: $dotfile"
                        backup_failed=1
                    fi
                done

            if [[ $backup_failed -eq 0 ]]; then
                log_info "Backed up SSH keys"
            else
                log_warn "Some SSH keys failed to backup (non-critical)"
            fi
        else
            log_warn "Failed to create SSH keys backup directory"
        fi
    fi

    # Get running containers state for reference
    docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}" > "$backup_dir/containers_state.txt" 2>/dev/null || true

    # Create backup metadata file
    local backup_metadata="$backup_dir/backup_info.json"
    cat > "$backup_metadata" <<EOF
{
  "timestamp": "$(date -Iseconds)",
  "previous_version": "$current_version",
  "backup_dir": "$backup_dir",
  "coolify_dir": "$coolify_dir",
  "hostname": "$(hostname)"
}
EOF

    log_info "Backup created successfully: $backup_dir"

    # Verify backup integrity
    if ! verify_backup "$backup_dir"; then
        log_error "Backup verification failed"
        return 1
    fi

    echo "$backup_dir"
}

# Verify backup integrity
# Args: backup_directory
verify_backup() {
    local backup_dir="$1"

    log_debug "Verifying backup: $backup_dir"

    local required_files=("previous_version" "backup_info.json")
    local missing=()

    for file in "${required_files[@]}"; do
        if [[ ! -f "$backup_dir/$file" ]]; then
            missing+=("$file")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Backup verification failed - missing files: ${missing[*]}"
        return 1
    fi

    log_debug "Backup verified successfully"
    return 0
}

# =============================================================================
# ROLLBACK
# =============================================================================

# Rollback to previous version after failed upgrade
# Args: backup_directory, reason (optional)
rollback() {
    local backup_dir="$1"
    local reason="${2:-unknown}"

    log_error "Initiating rollback due to: $reason"

    # Get config values
    local coolify_dir
    coolify_dir="$(get_coolify_dir)"
    local coolify_compose
    coolify_compose="$(get_coolify_compose)"

    # Validate backup directory
    if [[ ! -d "$backup_dir" ]]; then
        log_error "Backup directory not found: $backup_dir"
        return 1
    fi

    # Verify backup before rollback
    if ! verify_backup "$backup_dir"; then
        log_error "Cannot proceed - backup verification failed"
        return 1
    fi

    # Get previous version from backup
    local previous_version
    previous_version=$(cat "$backup_dir/previous_version" 2>/dev/null)

    if [[ -z "$previous_version" ]] || [[ "$previous_version" == "unknown" ]]; then
        log_error "Cannot determine previous version from backup"
        return 1
    fi

    log_info "Rolling back to version: $previous_version"
    send_notification "warning" "Rolling back to $previous_version. Reason: $reason"

    # Check DRY_RUN mode
    if is_dry_run; then
        log_info "DRY RUN: Would rollback to $previous_version"
        return 0
    fi

    # Stop current Coolify containers
    log_info "Stopping Coolify containers..."
    cd "$coolify_dir" || {
        log_error "Cannot access Coolify directory: $coolify_dir"
        return 1
    }

    # Get configurable container names for stop command
    local container_name redis_container realtime_container sentinel_container
    container_name="$(get_coolify_container_name)"
    redis_container="${COOLIFY_REDIS_CONTAINER:-coolify-redis}"
    realtime_container="${COOLIFY_REALTIME_CONTAINER:-coolify-realtime}"
    sentinel_container="${COOLIFY_SENTINEL_CONTAINER:-coolify-sentinel}"

    docker-compose down --timeout 60 2>/dev/null || \
        docker stop "$container_name" "$redis_container" "$realtime_container" "$sentinel_container" 2>/dev/null || true

    # Restore docker-compose.yml from backup
    if [[ -f "$backup_dir/docker-compose.yml" ]]; then
        if cp "$backup_dir/docker-compose.yml" "$coolify_compose"; then
            log_info "Restored docker-compose.yml from backup"
        else
            log_error "Failed to restore docker-compose.yml"
            return 1
        fi
    fi

    # Ensure the image tag points to previous version
    if ! sed -i "s|image: ghcr.io/coollabsio/coolify:.*|image: ghcr.io/coollabsio/coolify:$previous_version|" "$coolify_compose"; then
        log_error "Failed to update image tag in compose file"
        return 1
    fi

    # Restore .env file from backup if it exists
    if [[ -f "$backup_dir/.env" ]]; then
        if cp "$backup_dir/.env" "$coolify_dir/.env"; then
            log_info "Restored .env file from backup"
        else
            log_warn "Failed to restore .env file (continuing anyway)"
        fi
    fi

    # Start containers with previous version
    log_info "Starting Coolify with previous version..."
    if ! docker-compose up -d; then
        log_error "Failed to start containers after rollback"
        return 1
    fi

    # Wait for containers to start
    log_info "Waiting for Coolify to initialize..."
    sleep 30

    # Health check after rollback
    local max_wait=120
    local waited=0

    while [[ $waited -lt $max_wait ]]; do
        local health
        health=$(docker inspect "$container_name" --format='{{.State.Health.Status}}' 2>/dev/null || echo "unknown")

        if [[ "$health" == "healthy" ]]; then
            log_info "Rollback completed successfully - Coolify is healthy"
            send_notification "success" "Rollback to $previous_version completed"
            return 0
        fi

        log_debug "Waiting for healthy status (current: $health)"
        sleep 10
        waited=$((waited + 10))
    done

    log_error "Rollback verification timed out - manual intervention may be required"
    send_notification "error" "Rollback verification failed - check system manually"
    return 1
}

# =============================================================================
# BACKUP CLEANUP
# =============================================================================

# Clean old backups beyond retention period
# Args: retention_days (optional, uses config if not specified)
clean_old_backups() {
    local retention_days="${1:-}"
    if [[ -z "$retention_days" ]]; then
        retention_days="$(get_backup_retention_days)"
    fi

    log_info "Cleaning backups older than $retention_days days"

    # Check DRY_RUN mode
    if is_dry_run; then
        log_info "DRY RUN: Would clean backups older than $retention_days days"
        return 0
    fi

    local backup_base_dir
    backup_base_dir="$(get_backup_base_dir)"

    if [[ ! -d "$backup_base_dir" ]]; then
        log_debug "Backup base directory does not exist: $backup_base_dir"
        return 0
    fi

    # Safety: Validate backup_base_dir is absolute and not a symlink
    if [[ "$backup_base_dir" != /* ]]; then
        log_error "Backup base directory must be absolute path: $backup_base_dir"
        return 1
    fi

    if [[ -L "$backup_base_dir" ]]; then
        log_error "Backup base directory cannot be a symlink (security): $backup_base_dir"
        return 1
    fi

    # Safe deletion: Use find with -print0 and explicit validation
    # Do NOT use -exec rm -rf {} + due to symlink attack vulnerability
    local deleted_count=0
    find "$backup_base_dir" -maxdepth 1 -type d -mtime +"$retention_days" \
        ! -name "$(basename "$backup_base_dir")" \
        -print0 2>/dev/null | \
    while IFS= read -r -d '' dir; do
        # Validate each path before deletion (TOCTOU protection)
        if [[ -L "$dir" ]]; then
            log_warn "Skipping symlink during cleanup: $dir"
            continue
        fi

        # Verify path is still within backup_base_dir (chroot protection)
        local real_dir real_backup
        real_dir="$(cd "$dir" 2>/dev/null && pwd)" || continue
        real_backup="$(cd "$backup_base_dir" 2>/dev/null && pwd)" || continue

        if [[ "$real_dir" != "$real_backup"/* ]]; then
            log_error "Path traversal attempt detected: $dir -> $real_dir"
            continue
        fi

        if rm -rf "$dir"; then
            deleted_count=$((deleted_count + 1))
            log_debug "Removed old backup: $dir"
        else
            log_warn "Failed to remove backup: $dir"
        fi
    done

    if [[ $deleted_count -gt 0 ]]; then
        log_info "Cleaned up $deleted_count old backup(s)"
    else
        log_debug "No old backups to clean"
    fi

    return 0
}

# Get list of available backups
# Returns newline-separated list of backup directories
list_backups() {
    local backup_base_dir
    backup_base_dir="$(get_backup_base_dir)"

    if [[ ! -d "$backup_base_dir" ]]; then
        return 1
    fi

    find "$backup_base_dir" -maxdepth 1 -type d ! -name "$(basename "$backup_base_dir")" | sort -r
}

# Get backup info
# Args: backup_directory
get_backup_info() {
    local backup_dir="$1"
    local info_file="$backup_dir/backup_info.json"

    if [[ -f "$info_file" ]]; then
        cat "$info_file"
    else
        echo "{\"error\": \"Backup info not found\"}"
    fi
}

# =============================================================================
# BACKUP MANAGEMENT
# =============================================================================

# Ensure backup directory exists and is writable
init_backup_directory() {
    # Skip in DRY_RUN mode
    if is_dry_run; then
        return 0
    fi

    local backup_base_dir
    backup_base_dir="$(get_backup_base_dir)"

    if [[ ! -d "$backup_base_dir" ]]; then
        log_info "Creating backup directory: $backup_base_dir"
        mkdir -p "$backup_base_dir"
    fi

    if [[ ! -w "$backup_base_dir" ]]; then
        log_error "Backup directory is not writable: $backup_base_dir"
        return 1
    fi

    return 0
}

# Get backup disk usage
# Returns human-readable size
get_backup_disk_usage() {
    local backup_base_dir
    backup_base_dir="$(get_backup_base_dir)"

    if [[ ! -d "$backup_base_dir" ]]; then
        echo "0B"
        return 0
    fi

    du -sh "$backup_base_dir" 2>/dev/null | cut -f1 || echo "unknown"
}
