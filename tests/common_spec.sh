#!/usr/bin/env bash
# ShellSpec tests for common.sh library

# Load shellspec helpers
# shellcheck disable=SC2034
SHELLSPEC_PATH=/root/.local/lib/shellspec

# Set up environment BEFORE including the library (needed for set -u)
export TEST_MODE=1
export LOG_FILE="/tmp/test-coolify-upgrade.log"
export CONFIG_FILE="/tmp/test-upgrade.conf"
export LOCK_FILE="/tmp/test-coolify-upgrade.lock"

# Set default paths for testing
export SCRIPT_DIR="/opt/coolify-auto-upgrade"
export COOLIFY_DIR="/data/coolify/source"
export BACKUP_BASE_DIR="/tmp/test-backups"

Describe "common.sh - Common Utilities"
    Include /opt/coolify-auto-upgrade/lib/common.sh

    Setup() {
        # Create test config file
        cat > "$CONFIG_FILE" <<EOF
HEALTH_CHECK_TIMEOUT=120
HEALTH_CHECK_INTERVAL=10
BACKUP_RETENTION_DAYS=7
DEBUG=1
EOF

        # Create test directories
        mkdir -p "$BACKUP_BASE_DIR"
        mkdir -p "$(dirname "$LOG_FILE")"

        # Clean log file
        rm -f "$LOG_FILE"
        rm -f "$LOCK_FILE"
    }

    Cleanup() {
        rm -f "$LOG_FILE" "$CONFIG_FILE" "$LOCK_FILE"
        rm -rf "$BACKUP_BASE_DIR"
    }

    Describe "log_info()"
        It "logs info messages to file"
            rm -f "$LOG_FILE"
            When call log_info "test info message"
            The contents of file "$LOG_FILE" should include "INFO"
            The contents of file "$LOG_FILE" should include "test info message"
        End

        It "includes timestamp in log"
            When call log_info "timestamp test"
            The output should include "timestamp test"
        End
    End

    Describe "log_error()"
        It "logs error messages"
            rm -f "$LOG_FILE"
            When call log_error "test error"
            The contents of file "$LOG_FILE" should include "ERROR"
            The contents of file "$LOG_FILE" should include "test error"
        End
    End

    Describe "log_warn()"
        It "logs warning messages"
            rm -f "$LOG_FILE"
            When call log_warn "test warning"
            The contents of file "$LOG_FILE" should include "WARN"
            The contents of file "$LOG_FILE" should include "test warning"
        End
    End

    Describe "log_debug()"
        It "logs debug messages when DEBUG=1"
            rm -f "$LOG_FILE"
            When call log_debug "test debug"
            The contents of file "$LOG_FILE" should include "DEBUG"
            The contents of file "$LOG_FILE" should include "test debug"
        End
    End

    Describe "get_timestamp()"
        It "returns ISO 8601 timestamp"
            When call get_timestamp
            The output should match pattern "*T*:*"
        End
    End

    Describe "get_hostname()"
        It "returns hostname"
            When call get_hostname
            The output should not be blank
        End
    End

    Describe "load_config()"
        It "loads configuration from file"
            When call load_config
            The variable HEALTH_CHECK_TIMEOUT should equal "120"
            The variable HEALTH_CHECK_INTERVAL should equal "10"
            The variable BACKUP_RETENTION_DAYS should equal "7"
        End

        It "sets defaults for unset values"
            export CONFIG_FILE="/nonexistent.conf"
            When call load_config
            The variable HEALTH_CHECK_TIMEOUT should equal "300"
            The variable BACKUP_RETENTION_DAYS should equal "30"
        End
    End

    Describe "validate_directory_writable()"
        It "returns success for writable directory"
            When call validate_directory_writable /tmp
            The status should equal 0
        End

        It "returns error for nonexistent directory"
            When call validate_directory_writable /nonexistent/path/xyz
            The status should not equal 0
        End
    End

    Describe "get_coolify_container_name()"
        It "returns default container name when not set"
            When call get_coolify_container_name
            The output should equal "coolify"
        End

        It "returns custom container name when set"
            export COOLIFY_CONTAINER_NAME="mycoolify"
            When call get_coolify_container_name
            The output should equal "mycoolify"
            unset COOLIFY_CONTAINER_NAME
        End
    End

    Describe "get_coolify_port()"
        It "returns default port when not set"
            When call get_coolify_port
            The output should equal "8080"
        End

        It "returns custom port when set"
            export COOLIFY_PORT="9000"
            When call get_coolify_port
            The output should equal "9000"
            unset COOLIFY_PORT
        End
    End

    Describe "is_dry_run()"
        It "returns false when DRY_RUN not set"
            When call is_dry_run
            The status should not equal 0
        End

        It "returns true when DRY_RUN=1"
            export DRY_RUN=1
            When call is_dry_run
            The status should equal 0
            unset DRY_RUN
        End
    End

    Describe "is_debug()"
        It "returns false when DEBUG not set"
            When call is_debug
            The status should not equal 0
        End

        It "returns true when DEBUG=1"
            export DEBUG=1
            When call is_debug
            The status should equal 0
            unset DEBUG
        End
    End
End
