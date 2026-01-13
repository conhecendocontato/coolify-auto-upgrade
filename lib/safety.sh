#!/usr/bin/env bash
# Pre-flight safety checks for Coolify auto-upgrade
# Provides: disk space checks, Docker daemon checks, network checks, etc.

set -euo pipefail

# Source common functions for logging
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Source validation functions
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/validation.sh"

# =============================================================================
# DISK SPACE CHECKS
# =============================================================================

# Check available disk space in GB
# Args: path, required_space_gb (optional, default: 5)
# Returns: 0 if enough space, 1 if not
check_disk_space() {
    local path="$1"
    local required_space_gb="${2:-5}"

    log_debug "Checking disk space for: $path (required: ${required_space_gb}GB)"

    # Check if path exists
    if [[ ! -e "$path" ]]; then
        # Check parent directory
        path="$(dirname "$path")"
    fi

    if [[ ! -d "$path" ]]; then
        log_error "Cannot check disk space - path not found: $path"
        return 1
    fi

    # Get available disk space in GB (handles both Linux and GNU coreutils)
    local available_space
    available_space=$(df -BG --output=avail "$path" 2>/dev/null | tail -1 | tr -cd '[:digit:]')

    # Handle cases where df might return different formats
    if ! [[ "$available_space" =~ ^[0-9]+$ ]]; then
        # Try alternate method (works on more systems)
        local available_bytes
        available_bytes=$(df --output=avail "$path" 2>/dev/null | tail -1 | tr -cd '[:digit:]')
        available_space=$((available_bytes / 1024 / 1024 / 1024))
    fi

    if [[ -z "$available_space" ]] || [[ "$available_space" == "0" ]]; then
        log_error "Failed to determine available disk space"
        return 1
    fi

    log_debug "Available disk space: ${available_space}GB"

    if [[ $available_space -lt $required_space_gb ]]; then
        log_error "Insufficient disk space: ${available_space}GB available, ${required_space_gb}GB required"
        return 1
    fi

    log_debug "Disk space check passed"
    return 0
}

# Check disk inode availability
# Args: path, required_inodes (optional, default: 10000)
# Returns: 0 if enough inodes, 1 if not
check_disk_inodes() {
    local path="$1"
    local required_inodes="${2:-10000}"

    log_debug "Checking available inodes for: $path"

    # Check if path exists
    if [[ ! -e "$path" ]]; then
        path="$(dirname "$path")"
    fi

    if [[ ! -d "$path" ]]; then
        log_error "Cannot check inodes - path not found: $path"
        return 1
    fi

    # Get available inodes
    local available_inodes
    available_inodes=$(df -i --output=iavail "$path" 2>/dev/null | tail -1 | tr -cd '[:digit:]')

    if [[ -z "$available_inodes" ]]; then
        log_error "Failed to determine available inodes"
        return 1
    fi

    log_debug "Available inodes: $available_inodes"

    if [[ $available_inodes -lt $required_inodes ]]; then
        log_error "Insufficient inodes: $available_inodes available, $required_inodes required"
        return 1
    fi

    log_debug "Inode check passed"
    return 0
}

# =============================================================================
# DOCKER CHECKS
# =============================================================================

# Check if Docker daemon is accessible
# Returns: 0 if accessible, 1 if not
check_docker_daemon() {
    log_debug "Checking Docker daemon accessibility"

    if ! docker info >/dev/null 2>&1; then
        log_error "Docker daemon is not accessible"
        log_error "Please ensure Docker is running and you have sufficient permissions"
        return 1
    fi

    log_debug "Docker daemon is accessible"
    return 0
}

# Check if Docker has enough memory
# Args: required_memory_mb (optional, default: 1024)
# Returns: 0 if enough memory, 1 if not
check_docker_memory() {
    local required_memory_mb="${1:-1024}"

    log_debug "Checking Docker memory (required: ${required_memory_mb}MB)"

    # Get total system memory in MB
    local total_memory_kb
    total_memory_kb=$(grep MemTotal /proc/meminfo 2>/dev/null | awk '{print $2}')

    if [[ -z "$total_memory_kb" ]]; then
        log_warn "Could not determine system memory, skipping memory check"
        return 0
    fi

    local total_memory_mb=$((total_memory_kb / 1024))

    log_debug "System memory: ${total_memory_mb}MB"

    if [[ $total_memory_mb -lt $required_memory_mb ]]; then
        log_error "Insufficient memory: ${total_memory_mb}MB available, ${required_memory_mb}MB required"
        return 1
    fi

    log_debug "Memory check passed"
    return 0
}

# Check if Coolify container exists
# Returns: 0 if exists, 1 if not
check_coolify_container() {
    local container_name
    container_name="$(get_coolify_container_name)"

    log_debug "Checking Coolify container: $container_name"

    if ! docker inspect "$container_name" >/dev/null 2>&1; then
        log_error "Coolify container not found: $container_name"
        log_error "Please ensure Coolify is running before attempting upgrade"
        return 1
    fi

    log_debug "Coolify container found"
    return 0
}

# =============================================================================
# NETWORK CHECKS
# =============================================================================

# Check network connectivity to a host
# Args: host, port (optional), timeout_seconds (optional, default: 5)
# Returns: 0 if reachable, 1 if not
check_network_connectivity() {
    local host="$1"
    local port="${2:-443}"
    local timeout="${3:-5}"

    log_debug "Checking network connectivity to $host:$port (timeout: ${timeout}s)"

    if command -v nc >/dev/null 2>&1; then
        # Use netcat if available
        if timeout "$timeout" nc -z "$host" "$port" 2>/dev/null; then
            log_debug "Network connectivity OK (nc)"
            return 0
        fi
    fi

    if command -v curl >/dev/null 2>&1; then
        # Use curl as fallback
        local url="http://${host}:${port}"
        if [[ $port -eq 443 ]]; then
            url="https://${host}"
        fi

        if curl -s --connect-timeout "$timeout" "$url" >/dev/null 2>&1; then
            log_debug "Network connectivity OK (curl)"
            return 0
        fi
    fi

    log_warn "Cannot reach $host:$port"
    return 1
}

# Check connectivity to Docker registry
# Returns: 0 if reachable, 1 if not (warning only)
check_docker_registry() {
    local registry
    registry="$(get_coolify_image_registry)"
    local registry_host

    # Extract host from registry
    if [[ "$registry" == */* ]]; then
        registry_host="${registry%%/*}"
    else
        registry_host="$registry"
    fi

    log_debug "Checking Docker registry connectivity: $registry_host"

    # Try both HTTPS (443) and HTTP (80)
    if check_network_connectivity "$registry_host" 443 5; then
        log_debug "Registry reachable via HTTPS"
        return 0
    fi

    if check_network_connectivity "$registry_host" 80 5; then
        log_debug "Registry reachable via HTTP"
        return 0
    fi

    # This is a warning, not a hard failure
    log_warn "Cannot reach Docker registry: $registry_host"
    log_warn "This may be due to firewall rules or temporary network issues"
    return 0
}

# Check DNS resolution
# Args: hostname
# Returns: 0 if resolves, 1 if not
check_dns() {
    local hostname="$1"

    log_debug "Checking DNS resolution for: $hostname"

    if command -v host >/dev/null 2>&1; then
        if host "$hostname" >/dev/null 2>&1; then
            log_debug "DNS resolution OK (host)"
            return 0
        fi
    elif command -v nslookup >/dev/null 2>&1; then
        if nslookup "$hostname" >/dev/null 2>&1; then
            log_debug "DNS resolution OK (nslookup)"
            return 0
        fi
    elif command -v getent >/dev/null 2>&1; then
        if getent hosts "$hostname" >/dev/null 2>&1; then
            log_debug "DNS resolution OK (getent)"
            return 0
        fi
    fi

    log_error "DNS resolution failed for: $hostname"
    return 1
}

# =============================================================================
# SYSTEM CHECKS
# =============================================================================

# Check if running as root
# Returns: 0 if root, 1 if not
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root"
        return 1
    fi
    return 0
}

# Check required commands are available
# Returns: 0 if all present, 1 if any missing
check_dependencies() {
    log_debug "Checking required dependencies"

    local missing=()
    local required_commands=("docker" "curl" "jq")

    for cmd in "${required_commands[@]}"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing required commands: ${missing[*]}"
        log_error "Please install missing dependencies"
        return 1
    fi

    log_debug "All dependencies satisfied"
    return 0
}

# =============================================================================
# COMPREHENSIVE PREFLIGHT CHECK
# =============================================================================

# Run all pre-flight checks
# This is the main entry point for safety checks
# Returns: 0 if all critical checks pass, 1 if any fail
preflight_check() {
    log_info "Running pre-flight checks..."

    local all_passed=true
    local critical_failure=false

    # Critical checks (must pass)
    log_debug "--- Critical Checks ---"

    if ! check_root; then
        all_passed=false
        critical_failure=true
    fi

    if ! check_dependencies; then
        all_passed=false
        critical_failure=true
    fi

    if ! check_docker_daemon; then
        all_passed=false
        critical_failure=true
    fi

    # Exit early on critical failure
    if [[ "$critical_failure" == "true" ]]; then
        log_error "Critical pre-flight checks failed"
        return 1
    fi

    # Warning checks (should pass but not fatal)
    log_debug "--- Warning Checks ---"

    if ! check_coolify_container; then
        all_passed=false
    fi

    if ! validate_config; then
        all_passed=false
    fi

    # Optional checks (log warnings only)
    log_debug "--- Optional Checks ---"

    local backup_dir
    backup_dir="$(get_backup_base_dir)"
    if ! check_disk_space "$backup_dir" 5; then
        all_passed=false
    fi

    if ! check_disk_inodes "$backup_dir" 10000; then
        log_warn "Low inode availability - may cause issues"
    fi

    if ! check_docker_registry; then
        log_warn "Docker registry not reachable - may affect image pull"
    fi

    # DNS check for registry
    local registry
    registry="$(get_coolify_image_registry)"
    local registry_host="${registry%%/*}"
    if ! check_dns "$registry_host"; then
        log_warn "DNS resolution failed for registry: $registry_host"
    fi

    if [[ "$all_passed" == "true" ]]; then
        log_info "Pre-flight checks passed"
        return 0
    else
        log_error "Some pre-flight checks failed (see warnings above)"
        return 1
    fi
}
