#!/usr/bin/env bash
# Health check functions for Coolify auto-upgrade
# Provides: container health monitoring, endpoint verification, readiness checks

set -euo pipefail

# Source common functions for logging
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Source docker functions for container operations
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/docker.sh"

# =============================================================================
# HEALTH CHECK
# =============================================================================

# Wait for Coolify container to become healthy
# Args: timeout_seconds (optional), interval_seconds (optional)
# Returns: 0 if healthy, 1 if timeout
wait_for_health() {
    local timeout="${1:-$(get_health_check_timeout)}"
    local interval="${2:-$(get_health_check_interval)}"
    local elapsed=0
    local last_health="unknown"

    log_info "Waiting for Coolify to be healthy (timeout: ${timeout}s, interval: ${interval}s)"

    while [[ $elapsed -lt $timeout ]]; do
        local health
        health=$(get_container_health)

        # Log status change
        if [[ "$health" != "$last_health" ]]; then
            log_debug "Health status: $health"
            last_health="$health"
        fi

        case "$health" in
            healthy)
                log_info "Coolify is healthy"
                return 0
                ;;
            unhealthy)
                log_warn "Container health check: unhealthy"
                # Continue waiting in case it recovers
                ;;
            starting)
                log_debug "Container still starting..."
                ;;
            unknown|"")
                log_debug "Health status unknown, waiting..."
                ;;
        esac

        sleep "$interval"
        elapsed=$((elapsed + interval))
    done

    # Timeout occurred
    log_error "Health check timeout after ${timeout}s"
    log_error "Final health status: $last_health"

    # Provide diagnostic information
    log_error "Container state:"
    local container_name
    container_name="$(get_coolify_container_name)"
    docker inspect "$container_name" --format='{{.State.Status}}' 2>/dev/null || log_error "  Could not inspect container"

    return 1
}

# =============================================================================
# ENDPOINT VERIFICATION
# =============================================================================

# Verify Coolify web interface is responding
# Args: max_attempts (optional, default: 10)
# Returns: 0 if responding, 1 if not
verify_coolify_responding() {
    local max_attempts="${1:-10}"
    local attempt=1
    local container_name
    container_name="$(get_coolify_container_name)"
    local coolify_port
    coolify_port="$(get_coolify_port)"

    log_info "Verifying Coolify web interface is responding"

    while [[ $attempt -le $max_attempts ]]; do
        # Try to reach the web interface through the container
        if docker exec "$container_name" curl -s -o /dev/null -w "%{http_code}" \
            --max-time 10 \
            "http://localhost:${coolify_port}/api/v1/health" 2>/dev/null | grep -q "200\|302"; then

            log_info "Coolify web interface is responding"
            return 0
        fi

        # Alternative: Try the main endpoint
        if docker exec "$container_name" curl -s -o /dev/null -w "%{http_code}" \
            --max-time 10 \
            "http://localhost:${coolify_port}/" 2>/dev/null | grep -q "200\|302"; then

            log_info "Coolify main page is responding"
            return 0
        fi

        log_debug "Attempt $attempt/$max_attempts: Not responding yet, retrying..."
        sleep 5
        attempt=$((attempt + 1))
    done

    log_error "Coolify not responding after $max_attempts attempts"
    return 1
}

# Verify Coolify API is accessible
# Returns: 0 if accessible, 1 if not
verify_api_accessible() {
    log_debug "Checking Coolify API accessibility"

    local container_name
    container_name="$(get_coolify_container_name)"
    local coolify_port
    coolify_port="$(get_coolify_port)"

    # Check if API endpoint responds
    local response_code
    response_code=$(docker exec "$container_name" curl -s -o /dev/null -w "%{http_code}" \
        --max-time 10 \
        "http://localhost:${coolify_port}/api/v1/health" 2>/dev/null)

    if [[ "$response_code" == "200" ]]; then
        log_debug "API is accessible (HTTP $response_code)"
        return 0
    fi

    log_debug "API not accessible (HTTP $response_code)"
    return 1
}

# =============================================================================
# READINESS CHECK
# =============================================================================

# Check if container is ready to accept connections
# Returns: 0 if ready, 1 if not
is_container_ready() {
    # Check if container is running
    if ! is_container_running; then
        log_debug "Container is not running"
        return 1
    fi

    # Check if health status is not unhealthy
    local health
    health=$(get_container_health)

    case "$health" in
        healthy|starting)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Wait for container to be ready (accepting connections)
# Args: timeout_seconds (optional)
# Returns: 0 if ready, 1 if timeout
wait_for_ready() {
    local timeout="${1:-60}"
    local elapsed=0

    log_debug "Waiting for container to be ready..."

    while [[ $elapsed -lt $timeout ]]; do
        if is_container_ready; then
            log_debug "Container is ready"
            return 0
        fi

        sleep 2
        elapsed=$((elapsed + 2))
    done

    log_error "Container not ready after ${timeout}s"
    return 1
}

# =============================================================================
# SERVICE CHECKS
# =============================================================================

# Check if all required Coolify services are running
# Returns: 0 if all running, 1 if any missing
check_all_services_running() {
    log_debug "Checking all Coolify services"

    # Use configurable container name for main service
    # Related services remain with standard naming but are configurable via environment
    local container_name
    container_name="$(get_coolify_container_name)"
    local required_containers=(
        "$container_name"
        "${COOLIFY_REDIS_CONTAINER:-coolify-redis}"
        "${COOLIFY_DB_CONTAINER:-coolify-db}"
        "${COOLIFY_REALTIME_CONTAINER:-coolify-realtime}"
    )
    local missing=()

    for container in "${required_containers[@]}"; do
        if docker inspect "$container" --format='{{.State.Running}}' 2>/dev/null | grep -q "true"; then
            log_debug "✓ $container is running"
        else
            log_warn "✗ $container is not running"
            missing+=("$container")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing services: ${missing[*]}"
        return 1
    fi

    log_debug "All required services are running"
    return 0
}

# Get comprehensive health report
# Returns: JSON-formatted health status
get_health_report() {
    local container_name
    container_name="$(get_coolify_container_name)"
    local report="{"
    report+='"timestamp": "'$(date -Iseconds)'",'
    report+='"hostname": "'$(hostname)'",'

    # Coolify container status
    local coolify_status
    coolify_status=$(docker inspect "$container_name" --format='{{.State.Status}}' 2>/dev/null || echo "unknown")
    report+='"coolify_status": "'$coolify_status'",'

    # Health check status
    local health_status
    health_status=$(get_container_health)
    report+='"health_status": "'$health_status'",'

    # Container uptime
    local uptime
    uptime=$(get_container_uptime)
    report+='"uptime_seconds": '$uptime','

    # Services running
    local services_count
    services_count=$(docker ps --filter "name=coolify" --format "{{.Names}}" 2>/dev/null | wc -l)
    report+='"services_count": '$services_count

    report+="}"

    echo "$report"
}

# =============================================================================
# LOG ANALYSIS
# =============================================================================

# Check Coolify logs for errors
# Args: lines (optional, default: 100)
# Returns: 0 if no critical errors, 1 if errors found
check_logs_for_errors() {
    local lines="${1:-100}"
    local error_count=0
    local container_name
    container_name="$(get_coolify_container_name)"

    log_debug "Checking last $lines log lines for errors"

    # Get recent logs and check for critical errors
    local errors
    errors=$(docker logs --tail "$lines" "$container_name" 2>&1 | grep -i "error\|fatal\|critical" || true)

    if [[ -n "$errors" ]]; then
        error_count=$(echo "$errors" | wc -l)
        log_warn "Found $error_count error(s) in recent logs"
        log_debug "Errors: $errors"
        return 1
    fi

    log_debug "No critical errors found in logs"
    return 0
}

# Get recent Coolify logs
# Args: lines (optional, default: 50)
get_recent_logs() {
    local lines="${1:-50}"
    local container_name
    container_name="$(get_coolify_container_name)"
    docker logs --tail "$lines" "$container_name" 2>&1
}

# =============================================================================
# ADVANCED HEALTH CHECKS
# =============================================================================

# Perform comprehensive health check
# This runs multiple checks and returns overall status
# Returns: 0 if all checks pass, 1 if any fail
comprehensive_health_check() {
    log_info "Running comprehensive health check..."

    local all_passed=true

    # 1. Container running check
    if is_container_running; then
        log_debug "✓ Container is running"
    else
        log_error "✗ Container is not running"
        all_passed=false
    fi

    # 2. Health status check
    local health
    health=$(get_container_health)
    if [[ "$health" == "healthy" ]]; then
        log_debug "✓ Container health: $health"
    else
        log_warn "✗ Container health: $health"
        all_passed=false
    fi

    # 3. All services check
    if check_all_services_running; then
        log_debug "✓ All services running"
    else
        log_error "✗ Some services not running"
        all_passed=false
    fi

    # 4. Web interface check
    if verify_coolify_responding 3; then
        log_debug "✓ Web interface responding"
    else
        log_error "✗ Web interface not responding"
        all_passed=false
    fi

    # 5. Log error check
    if check_logs_for_errors 50; then
        log_debug "✓ No critical log errors"
    else
        log_warn "✗ Errors found in logs (may be acceptable)"
    fi

    if [[ "$all_passed" == "true" ]]; then
        log_info "Comprehensive health check: PASSED"
        return 0
    else
        log_error "Comprehensive health check: FAILED"
        return 1
    fi
}

# =============================================================================
# HEALTH CHECK HISTORY
# =============================================================================

# Record health check result to history file
# Args: status (pass|fail)
record_health_check() {
    local status="$1"
    local history_file="/var/log/coolify-health-history.log"
    local timestamp
    timestamp=$(date -Iseconds)
    local health
    health=$(get_container_health)

    echo "[$timestamp] status=$status health=$health" >> "$history_file"
}

# Get health check success rate from history
# Returns: percentage of successful checks
get_health_success_rate() {
    local history_file="/var/log/coolify-health-history.log"

    if [[ ! -f "$history_file" ]]; then
        echo "N/A"
        return 0
    fi

    local total
    local passed

    total=$(grep -c "status=" "$history_file" || echo "0")
    passed=$(grep -c "status=pass" "$history_file" || echo "0")

    if [[ $total -eq 0 ]]; then
        echo "N/A"
        return 0
    fi

    local rate
    rate=$((passed * 100 / total))
    echo "${rate}%"
}
