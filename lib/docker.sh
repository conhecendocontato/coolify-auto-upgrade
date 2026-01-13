#!/usr/bin/env bash
# Docker operations wrapper for Coolify auto-upgrade
# Provides: image pulling, container operations, compose management

set -euo pipefail

# Source common functions for logging
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# =============================================================================
# CONSTANTS
# =============================================================================

: "${_DEFAULT_COOLIFY_IMAGE_REGISTRY:=ghcr.io/coollabsio/coolify}"
: "${_DEFAULT_DOCKER_CONNECT_TIMEOUT:=30}"
: "${_DEFAULT_DOCKER_PULL_TIMEOUT:=300}"

get_coolify_image_registry() { printf '%s\n' "${COOLIFY_IMAGE_REGISTRY:-${_DEFAULT_COOLIFY_IMAGE_REGISTRY}}"; }
get_docker_connect_timeout() { printf '%s\n' "${DOCKER_CONNECT_TIMEOUT:-${_DEFAULT_DOCKER_CONNECT_TIMEOUT}}"; }
get_docker_pull_timeout() { printf '%s\n' "${DOCKER_PULL_TIMEOUT:-${_DEFAULT_DOCKER_PULL_TIMEOUT}}"; }

# =============================================================================
# IMAGE OPERATIONS
# =============================================================================

# Pull the latest Coolify image from registry
# Args: version (e.g., "4.0.0-beta.460")
# Returns: 0 on success, 1 on failure
pull_latest_image() {
    local version="$1"
    local registry
    registry="$(get_coolify_image_registry)"
    local full_image="${registry}:${version}"

    log_info "Pulling Coolify image: $full_image"

    if is_dry_run; then
        log_info "DRY RUN: Would pull image $full_image"
        return 0
    fi

    local timeout_val
    timeout_val="$(get_docker_pull_timeout)"

    # Pull with timeout
    if timeout "$timeout_val" docker pull "$full_image"; then
        log_info "Image pulled successfully: $full_image"

        # Verify image was pulled
        if docker image inspect "$full_image" >/dev/null 2>&1; then
            local image_size
            image_size=$(docker image inspect "$full_image" --format='{{.Size}}' | awk '{byte =$1 /1024/1024; printf "%.2fMB", byte}')
            log_debug "Image size: $image_size"
            return 0
        else
            log_error "Image pull reported success but image not found"
            return 1
        fi
    else
        local exit_code=$?
        log_error "Failed to pull image $full_image (exit code: $exit_code)"
        return 1
    fi
}

# Get current image digest for comparison
# Args: image tag
get_image_digest() {
    local image_tag="$1"

    docker image inspect "$image_tag" --format='{{.RepoDigests}}' 2>/dev/null | head -1
}

# Remove old unused Coolify images to free disk space
# Args: keep_count (number of recent images to keep, default: 3)
cleanup_old_images() {
    local keep_count="${1:-3}"

    log_info "Cleaning up old Coolify images (keeping $keep_count most recent)"

    if is_dry_run; then
        log_info "DRY RUN: Would clean up old images"
        return 0
    fi

    # Get registry with proper quoting to avoid word splitting
    local registry
    registry="$(get_coolify_image_registry)"

    # List all Coolify images sorted by date, keep only the most recent ones
    # Use xargs for safe handling of arbitrary file counts
    docker images "$registry" --format '{{.ID}} {{.Tag}}' | \
        sort -k2 -V | \
        head -n -"$keep_count" | \
        awk '{print $1}' | \
        xargs -r docker rmi 2>/dev/null || {
        log_warn "Some images could not be removed (may be in use)"
    }

    log_info "Old image cleanup completed"
    return 0
}

# =============================================================================
# COMPOSE FILE OPERATIONS
# =============================================================================

# Update docker-compose.yml with new image version
# Args: new_version
# Returns: 0 on success, 1 on failure
update_compose_image() {
    local new_version="$1"
    # Get registry with explicit default to handle set -u
    local registry
    registry="${COOLIFY_IMAGE_REGISTRY:-${_DEFAULT_COOLIFY_IMAGE_REGISTRY:-ghcr.io/coollabsio/coolify}}"
    local full_image="${registry}:${new_version}"

    log_info "Updating docker-compose.yml with image: $full_image"

    if is_dry_run; then
        log_info "DRY RUN: Would update compose file"
        return 0
    fi

    # Validate compose file exists
    if [[ ! -f "$(get_coolify_compose)" ]]; then
        log_error "Compose file not found: $(get_coolify_compose)"
        return 1
    fi

    # Create backup of current compose file
    local backup_compose="${COOLIFY_COMPOSE}.bak"
    if ! cp "$(get_coolify_compose)" "$backup_compose"; then
        log_error "Failed to backup compose file"
        return 1
    fi
    log_debug "Backed up compose file to: $backup_compose"

    # Check if image line exists in compose file
    if ! grep -q "image:.*coolify" "$(get_coolify_compose)"; then
        log_error "Could not find Coolify image reference in compose file"
        return 1
    fi

    # Update image tag - handle both ghcr.io and dockerhub formats
    if grep -q "image: ghcr.io/coollabsio/coolify:" "$(get_coolify_compose)"; then
        sed -i "s|image: ghcr.io/coollabsio/coolify:[^[:space:]]*|image: $full_image|" "$(get_coolify_compose)"
    elif grep -q "image: coollabsio/coolify:" "$(get_coolify_compose)"; then
        sed -i "s|image: coollabsio/coolify:[^[:space:]]*|image: $full_image|" "$(get_coolify_compose)"
    else
        log_error "Could not match Coolify image pattern in compose file"
        return 1
    fi

    log_info "Compose file updated successfully"
    return 0
}

# Validate docker-compose.yml syntax
# Returns: 0 if valid, 1 if invalid
validate_compose_file() {
    log_debug "Validating compose file syntax"

    if [[ ! -f "$(get_coolify_compose)" ]]; then
        log_error "Compose file not found: $(get_coolify_compose)"
        return 1
    fi

    if ! docker-compose -f "$(get_coolify_compose)" config >/dev/null 2>&1; then
        log_error "Compose file syntax validation failed"
        return 1
    fi

    log_debug "Compose file validation passed"
    return 0
}

# =============================================================================
# CONTAINER OPERATIONS
# =============================================================================

# Restart Coolify containers using docker-compose
# Returns: 0 on success, 1 on failure
restart_coolify() {
    log_info "Restarting Coolify containers"

    if is_dry_run; then
        log_info "DRY RUN: Would restart containers"
        return 0
    fi

    # Change to coolify directory
    if ! cd "$(get_coolify_dir)"; then
        log_error "Cannot access Coolify directory: $(get_coolify_dir)"
        return 1
    fi

    # Validate compose file before restart
    if ! validate_compose_file; then
        log_error "Cannot proceed - compose file validation failed"
        return 1
    fi

    # Pull latest images
    log_debug "Pulling latest images..."
    local log_file
    log_file="${LOG_FILE:-${_DEFAULT_LOG_FILE:-/var/log/coolify-auto-upgrade.log}}"
    if ! docker-compose pull 2>&1 | tee -a "$log_file"; then
        log_error "Failed to pull images"
        return 1
    fi

    # Restart containers
    log_debug "Starting containers..."
    if ! docker-compose up -d 2>&1 | tee -a "$log_file"; then
        log_error "Failed to start containers"
        return 1
    fi

    # Verify containers are running
    sleep 5
    local running_containers
    running_containers=$(docker-compose ps -q 2>/dev/null | wc -l)

    if [[ "$running_containers" -eq 0 ]]; then
        log_error "No containers are running after restart"
        return 1
    fi

    log_info "Containers restarted successfully ($running_containers running)"
    return 0
}

# Stop all Coolify containers gracefully
# Returns: 0 on success, 1 on failure
stop_coolify() {
    log_info "Stopping Coolify containers"

    if is_dry_run; then
        log_info "DRY RUN: Would stop containers"
        return 0
    fi

    if ! cd "$(get_coolify_dir)"; then
        log_error "Cannot access Coolify directory: $(get_coolify_dir)"
        return 1
    fi

    # Graceful shutdown with timeout
    local log_file
    log_file="${LOG_FILE:-${_DEFAULT_LOG_FILE:-/var/log/coolify-auto-upgrade.log}}"
    if ! docker-compose down --timeout 60 2>&1 | tee -a "$log_file"; then
        log_warn "Some containers may not have stopped gracefully"
    fi

    log_info "Coolify containers stopped"
    return 0
}

# =============================================================================
# CONTAINER STATUS
# =============================================================================

# Get the health status of the Coolify container
# Returns: "healthy", "unhealthy", "starting", or "unknown"
get_container_health() {
    local container_name
    container_name="$(get_coolify_container_name)"
    docker inspect "$container_name" --format='{{.State.Health.Status}}' 2>/dev/null || echo "unknown"
}

# Check if Coolify container is running
# Returns: 0 if running, 1 if not running
is_container_running() {
    local container_name
    container_name="$(get_coolify_container_name)"
    docker inspect "$container_name" --format='{{.State.Running}}' 2>/dev/null | grep -q "true"
}

# Get Coolify container uptime in seconds
get_container_uptime() {
    local container_name
    container_name="$(get_coolify_container_name)"
    local started_at
    started_at=$(docker inspect "$container_name" --format='{{.State.StartedAt}}' 2>/dev/null)

    if [[ -z "$started_at" ]]; then
        echo "0"
        return 1
    fi

    # Calculate uptime
    local started_ts now_ts uptime
    started_ts=$(date -d "$started_at" +%s 2>/dev/null || echo "0")
    now_ts=$(date +%s)
    uptime=$((now_ts - started_ts))

    echo "$uptime"
}

# Get list of all Coolify-related containers
get_coolify_containers() {
    docker ps --filter "name=coolify" --format "{{.Names}}|{{.Image}}|{{.Status}}"
}

# =============================================================================
# NETWORK OPERATIONS
# =============================================================================

# Check if Coolify network exists
# Returns: 0 if exists, 1 if not
check_network_exists() {
    docker network inspect coolify >/dev/null 2>&1
}

# Create Coolify network if it doesn't exist
ensure_network_exists() {
    if check_network_exists; then
        log_debug "Coolify network exists"
        return 0
    fi

    log_info "Creating Coolify network"
    if is_dry_run; then
        log_info "DRY RUN: Would create network"
        return 0
    fi

    docker network create coolify 2>/dev/null || true
}

# =============================================================================
# VOLUME OPERATIONS
# =============================================================================

# Get list of Coolify volumes
get_coolify_volumes() {
    docker volume ls --filter "name=coolify" --format "{{.Name}}"
}

# Backup Coolify volumes
# Args: backup_directory
backup_volumes() {
    local backup_dir="$1"
    local volumes_backup_dir="$backup_dir/volumes"

    log_info "Backing up Coolify volumes"

    if is_dry_run; then
        log_info "DRY RUN: Would backup volumes"
        return 0
    fi

    mkdir -p "$volumes_backup_dir"

    local volumes
    volumes=$(get_coolify_volumes)

    if [[ -z "$volumes" ]]; then
        log_debug "No volumes to backup"
        return 0
    fi

    echo "$volumes" | while read -r volume; do
        if [[ -n "$volume" ]]; then
            log_debug "Backing up volume: $volume"

            # Create temporary container for backup
            local backup_file="$volumes_backup_dir/${volume}.tar"

            docker run --rm \
                -v "$volume:/data:ro" \
                -v "$volumes_backup_dir:/backup" \
                alpine tar -czf "/backup/${volume}.tar.gz" -C /data . 2>/dev/null || true

            log_debug "Volume backup created: $backup_file.tar.gz"
        fi
    done

    log_info "Volume backup completed"
}

# =============================================================================
# DOCKER SYSTEM MAINTENANCE
# =============================================================================

# Prune unused Docker resources
# Returns: 0 on success
prune_docker_resources() {
    log_info "Pruning unused Docker resources"

    if is_dry_run; then
        log_info "DRY RUN: Would prune Docker resources"
        return 0
    fi

    # Prune dangling images
    docker image prune -f >/dev/null 2>&1 || true

    # Prune unused containers
    docker container prune -f >/dev/null 2>&1 || true

    # Prune unused networks
    docker network prune -f >/dev/null 2>&1 || true

    # Prune build cache (keep last 5GB)
    docker builder prune --filter "until=240h" -f >/dev/null 2>&1 || true

    log_info "Docker resource pruning completed"
    return 0
}

# Get Docker disk usage
# Returns: human-readable size
get_docker_disk_usage() {
    docker system df --format "{{.Size}}" 2>/dev/null | head -1 || echo "unknown"
}
