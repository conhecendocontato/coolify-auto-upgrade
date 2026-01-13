#!/usr/bin/env bash
# Version management functions for Coolify auto-upgrade
# Provides: version checking, comparison, update detection

set -euo pipefail

# Source common functions for logging and configuration
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# =============================================================================
# VERSION RETRIEVAL
# =============================================================================

# Get the current running Coolify version from the Docker image
# Returns version string or "unknown" if unable to determine
get_current_version() {
    log_debug "Getting current Coolify version"

    local container_name
    container_name="$(get_coolify_container_name)"
    local image_name
    image_name=$(docker inspect "$container_name" --format='{{.Config.Image}}' 2>/dev/null)

    if [[ -z "$image_name" ]]; then
        log_error "Could not determine current image - is Coolify running?"
        echo "unknown"
        return 1
    fi

    # Extract version from image name (format: ghcr.io/coollabsio/coolify:VERSION)
    local version
    version=$(echo "$image_name" | grep -oP 'coolify:\K.*' || echo "unknown")

    log_debug "Current version: $version"
    echo "$version"
}

# Get the latest available Coolify version from Docker registry
# Tries GitHub Container Registry first, falls back to Docker Hub
# Returns latest version tag
get_latest_version() {
    log_debug "Fetching latest Coolify version from registry"

    local response
    local version

    # Try GitHub Container Registry first (faster, more reliable)
    response=$(curl -s --connect-timeout 10 --max-time 30 \
        "https://ghcr.io/v2/coollabsio/coolify/tags/list" 2>/dev/null)

    if [[ -n "$response" ]] && echo "$response" | jq -e '.tags' >/dev/null 2>&1; then
        # Parse tags and find latest beta version (4.0.x series)
        version=$(echo "$response" | jq -r '.tags[]' 2>/dev/null | \
            grep -E '^4\.0\.0-beta\.[0-9]+$' | \
            sort -V | \
            tail -1)

        if [[ -n "$version" ]]; then
            log_debug "Latest version from GHCR: $version"
            echo "$version"
            return 0
        fi
    fi

    # Fallback to Docker Hub API
    log_debug "GHCR failed, trying Docker Hub..."
    response=$(curl -s --connect-timeout 10 --max-time 30 \
        "https://hub.docker.com/v2/repositories/coollabsio/coolify/tags/?page_size=100" 2>/dev/null)

    if [[ -n "$response" ]] && echo "$response" | jq -e '.results' >/dev/null 2>&1; then
        version=$(echo "$response" | jq -r '.results[].name' 2>/dev/null | \
            grep -E '^4\.0\.0-beta\.[0-9]+$' | \
            sort -V | \
            tail -1)

        if [[ -n "$version" ]]; then
            log_debug "Latest version from Docker Hub: $version"
            echo "$version"
            return 0
        fi
    fi

    log_error "Failed to fetch latest version from registry"
    return 1
}

# =============================================================================
# VERSION COMPARISON
# =============================================================================

# Compare two version strings
# Uses sort -V for version-aware sorting
# Args: version1, version2
# Returns: 0 if equal, 1 if version1 is newer, 2 if version2 is newer
compare_versions() {
    local v1="$1"
    local v2="$2"

    # Handle equal versions
    if [[ "$v1" == "$v2" ]]; then
        return 0
    fi

    # Handle unknown versions
    if [[ "$v1" == "unknown" ]]; then
        return 2  # v2 is newer (or at least known)
    fi

    if [[ "$v2" == "unknown" ]]; then
        return 1  # v1 is newer (or at least known)
    fi

    # Use sort -V for version-aware comparison
    local sorted second
    sorted=$(printf '%s\n%s\n' "$v1" "$v2" | sort -V)
    second=$(echo "$sorted" | tail -1)

    if [[ "$v1" == "$second" ]]; then
        log_debug "Version comparison: $v1 > $v2"
        return 1  # v1 is newer
    else
        log_debug "Version comparison: $v2 > $v1"
        return 2  # v2 is newer
    fi
}

# =============================================================================
# UPDATE CHECKING
# =============================================================================

# Check if a Coolify update is available
# Logs current and latest versions
# Returns 0 and echoes latest version if update available
# Returns 1 if already up to date
check_update_available() {
    log_info "Checking for Coolify updates..."

    local current latest

    # Get current version
    current=$(get_current_version)

    # Get latest version
    if ! latest=$(get_latest_version); then
        log_error "Failed to retrieve latest version"
        return 1
    fi

    log_info "Current version: $current"
    log_info "Latest version:  $latest"

    # Compare versions
    if compare_versions "$latest" "$current"; then
        local result=$?
        if [[ $result -eq 1 ]]; then
            log_info "Update available: $current → $latest"
            echo "$latest"
            return 0
        elif [[ $result -eq 0 ]]; then
            log_info "Already running latest version: $current"
            return 1
        else
            log_info "Running version ($current) is newer than available ($latest)"
            log_info "This may happen if running pre-release builds"
            return 1
        fi
    fi

    return 1
}

# =============================================================================
# VERSION VALIDATION
# =============================================================================

# Validate version string format
# Expected format: X.Y.Z-beta.N or X.Y.Z
# Args: version string
validate_version_format() {
    local version="$1"

    # Check for Coolify beta version format (4.0.0-beta.N)
    if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+$ ]]; then
        return 0
    fi

    # Check for semantic version format (X.Y.Z)
    if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        return 0
    fi

    log_error "Invalid version format: $version"
    return 1
}

# Extract major version from version string
# Args: version string
get_major_version() {
    local version="$1"
    echo "$version" | grep -oP '^[0-9]+' || echo "unknown"
}

# Check if version is a pre-release (contains beta, alpha, rc, etc.)
# Args: version string
is_prerelease() {
    local version="$1"
    [[ "$version" =~ -(beta|alpha|rc|pre) ]]
}

# =============================================================================
# VERSION HISTORY
# =============================================================================

# Record version upgrade in history file
# Args: old_version, new_version, status (success|failed|rollback)
record_version_history() {
    local old_version="$1"
    local new_version="$2"
    local status="${3:-success}"

    local history_file="/var/log/coolify-upgrade-history.log"
    local timestamp
    timestamp=$(date -Iseconds)

    echo "[$timestamp] $old_version → $new_version [$status]" >> "$history_file"
    log_debug "Version history recorded: $history_file"
}

# Get last successful upgrade from history
# Returns version string or empty if no history
get_last_successful_version() {
    local history_file="/var/log/coolify-upgrade-history.log"

    if [[ ! -f "$history_file" ]]; then
        return 1
    fi

    # Get last successful upgrade
    local last_entry
    last_entry=$(grep "\[success\]" "$history_file" | tail -1)

    if [[ -n "$last_entry" ]]; then
        # Extract new version from entry
        echo "$last_entry" | grep -oP '→ \K[^ ]+'
        return 0
    fi

    return 1
}
