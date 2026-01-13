#!/usr/bin/env bash
# Input validation functions for Coolify auto-upgrade
# Provides: path validation, number validation, version validation, etc.

set -euo pipefail

# Source common functions for logging
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# =============================================================================
# PATH VALIDATION
# =============================================================================

# Validate a directory path
# Args: path, path_name (for error messages)
# Returns: 0 if valid, 1 if invalid
validate_path() {
    local path="$1"
    local path_name="${2:-Path}"

    # Must be non-empty
    if [[ -z "$path" ]]; then
        log_error "$path_name cannot be empty"
        return 1
    fi

    # Must be absolute path
    if [[ "$path" != /* ]]; then
        log_error "$path_name must be absolute path: $path"
        return 1
    fi

    # Must not contain .. (path traversal)
    if [[ "$path" == *..* ]]; then
        log_error "$path_name cannot contain .. (path traversal): $path"
        return 1
    fi

    # If path exists, validate it
    if [[ -e "$path" ]]; then
        # Must not be a symlink (security risk)
        if [[ -L "$path" ]]; then
            log_error "$path_name cannot be a symlink (security): $path"
            return 1
        fi

        # Must be a directory
        if [[ ! -d "$path" ]]; then
            log_error "$path_name exists but is not a directory: $path"
            return 1
        fi

        # Must be writable
        if [[ ! -w "$path" ]]; then
            log_error "$path_name is not writable: $path"
            return 1
        fi
    else
        # Path doesn't exist - check if parent is writable for creation
        local parent_dir
        parent_dir="$(dirname "$path")"
        if [[ -d "$parent_dir" ]] && [[ ! -w "$parent_dir" ]]; then
            log_error "Parent directory is not writable, cannot create $path_name: $parent_dir"
            return 1
        fi
    fi

    return 0
}

# Validate a file path
# Args: path, path_name (for error messages)
# Returns: 0 if valid, 1 if invalid
validate_file_path() {
    local path="$1"
    local path_name="${2:-File}"

    # Must be non-empty
    if [[ -z "$path" ]]; then
        log_error "$path_name cannot be empty"
        return 1
    fi

    # Must be absolute path
    if [[ "$path" != /* ]]; then
        log_error "$path_name must be absolute path: $path"
        return 1
    fi

    # Must not contain .. (path traversal)
    if [[ "$path" == *..* ]]; then
        log_error "$path_name cannot contain .. (path traversal): $path"
        return 1
    fi

    # If file exists, validate it
    if [[ -e "$path" ]]; then
        # Must not be a symlink (security risk)
        if [[ -L "$path" ]]; then
            log_error "$path_name cannot be a symlink (security): $path"
            return 1
        fi

        # Must be a regular file
        if [[ ! -f "$path" ]]; then
            log_error "$path_name exists but is not a regular file: $path"
            return 1
        fi

        # Check readability if exists
        if [[ ! -r "$path" ]]; then
            log_error "$path_name is not readable: $path"
            return 1
        fi
    fi

    return 0
}

# =============================================================================
# NUMBER VALIDATION
# =============================================================================

# Validate a positive integer
# Args: value, name, min (optional), max (optional)
# Returns: 0 if valid, 1 if invalid
validate_number() {
    local value="$1"
    local name="${2:-Value}"
    local min="${3:-0}"
    local max="${4:-999999999}"

    # Must be non-empty
    if [[ -z "$value" ]]; then
        log_error "$name cannot be empty"
        return 1
    fi

    # Must be a positive integer
    if ! [[ "$value" =~ ^[0-9]+$ ]]; then
        log_error "$name must be a positive integer: $value"
        return 1
    fi

    # Remove leading zeros for comparison (but keep single zero)
    value=$((10#$value))

    # Check minimum
    if [[ $value -lt $min ]]; then
        log_error "$name must be >= $min: $value"
        return 1
    fi

    # Check maximum
    if [[ $value -gt $max ]]; then
        log_error "$name must be <= $max: $value"
        return 1
    fi

    return 0
}

# Validate a port number (1-65535)
# Args: port_number
# Returns: 0 if valid, 1 if invalid
validate_port() {
    local port="$1"
    validate_number "$port" "Port" 1024 65535
}

# =============================================================================
# VERSION VALIDATION
# =============================================================================

# Validate Coolify version format
# Args: version_string
# Returns: 0 if valid, 1 if invalid
validate_version_format() {
    local version="$1"

    # Must be non-empty
    if [[ -z "$version" ]]; then
        log_error "Version cannot be empty"
        return 1
    fi

    # Check for Coolify beta version format (4.0.0-beta.N)
    if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+$ ]]; then
        return 0
    fi

    # Check for semantic version format (X.Y.Z)
    if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        return 0
    fi

    # Check for version with 'v' prefix (vX.Y.Z)
    if [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        return 0
    fi

    log_error "Invalid version format: $version"
    log_error "Expected formats: X.Y.Z, X.Y.Z-beta.N, or vX.Y.Z"
    return 1
}

# Validate image tag format
# Args: image_tag
# Returns: 0 if valid, 1 if invalid
validate_image_tag() {
    local tag="$1"

    # Must be non-empty
    if [[ -z "$tag" ]]; then
        log_error "Image tag cannot be empty"
        return 1
    fi

    # Docker tag rules:
    # - Max 128 chars
    # - Can contain [a-zA-Z0-9_.-]
    # - Cannot start with . or -
    if [[ ${#tag} -gt 128 ]]; then
        log_error "Image tag too long (max 128 chars)"
        return 1
    fi

    if [[ "$tag" =~ ^[.-] ]]; then
        log_error "Image tag cannot start with . or -"
        return 1
    fi

    if ! [[ "$tag" =~ ^[a-zA-Z0-9_.:-]+$ ]]; then
        log_error "Image tag contains invalid characters: $tag"
        return 1
    fi

    return 0
}

# =============================================================================
# STRING VALIDATION
# =============================================================================

# Validate a non-empty string
# Args: string, name
# Returns: 0 if valid, 1 if invalid
validate_non_empty() {
    local value="$1"
    local name="${2:-Value}"

    if [[ -z "$value" ]]; then
        log_error "$name cannot be empty"
        return 1
    fi

    return 0
}

# Validate container name format
# Args: container_name
# Returns: 0 if valid, 1 if invalid
validate_container_name() {
    local name="$1"

    validate_non_empty "$name" "Container name" || return 1

    # Docker container name rules:
    # - Must match [a-zA-Z0-9][a-zA-Z0-9_.-]*
    # - Max 128 chars
    if [[ ${#name} -gt 128 ]]; then
        log_error "Container name too long (max 128 chars)"
        return 1
    fi

    if ! [[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]; then
        log_error "Invalid container name format: $name"
        log_error "Container names must start with alphanumeric and contain only [a-zA-Z0-9_.-]"
        return 1
    fi

    return 0
}

# =============================================================================
# BOOLEAN VALIDATION
# =============================================================================

# Validate boolean value (0/1, true/false, yes/no)
# Args: value, name
# Returns: 0 if valid, 1 if invalid
validate_boolean() {
    local value="$1"
    local name="${2:-Value}"

    # Convert to lowercase for comparison
    value="${value,,}"

    case "$value" in
        0|1|true|false|yes|no|on|off)
            return 0
            ;;
        *)
            log_error "$name must be a boolean value (0/1, true/false, yes/no): $value"
            return 1
            ;;
    esac
}

# Convert string to boolean (0 or 1)
# Args: value
# Returns: 0 for false, 1 for true
to_boolean() {
    local value="$1"
    value="${value,,}"

    case "$value" in
        1|true|yes|on)
            echo "1"
            return 0
            ;;
        0|false|no|off|"")
            echo "0"
            return 0
            ;;
        *)
            echo "0"
            log_warn "Ambiguous boolean value '$value', treating as false"
            return 0
            ;;
    esac
}

# =============================================================================
# CONFIG VALIDATION
# =============================================================================

# Validate all configuration values
# Returns: 0 if all valid, 1 if any invalid
validate_config() {
    log_debug "Validating configuration..."
    local all_valid=true

    # Validate paths
    validate_path "$(get_backup_base_dir)" "Backup base directory" || all_valid=false
    validate_file_path "$(get_coolify_compose)" "Docker compose file" || all_valid=false

    # Validate numbers
    validate_number "$(get_health_check_timeout)" "Health check timeout" 1 3600 || all_valid=false
    validate_number "$(get_health_check_interval)" "Health check interval" 1 60 || all_valid=false
    validate_number "$(get_backup_retention_days)" "Backup retention days" 1 365 || all_valid=false

    # Validate container name
    validate_container_name "$(get_coolify_container_name)" || all_valid=false

    # Validate port if set
    local port
    port="$(get_coolify_port)"
    if [[ -n "$port" ]] && [[ "$port" != "8080" ]]; then
        validate_port "$port" || all_valid=false
    fi

    if [[ "$all_valid" == "false" ]]; then
        log_error "Configuration validation failed"
        return 1
    fi

    log_debug "Configuration validation passed"
    return 0
}
