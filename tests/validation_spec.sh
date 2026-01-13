#!/usr/bin/env bash
# ShellSpec tests for validation.sh library

# Load shellspec helpers
# shellcheck disable=SC2034
SHELLSPEC_PATH=/root/.local/lib/shellspec

# Set up environment BEFORE including the library (needed for set -u)
export TEST_MODE=1
export LOG_FILE="/tmp/test-validation.log"
export CONFIG_FILE="/tmp/test-validation.conf"

# Set default paths for testing
export SCRIPT_DIR="/opt/coolify-auto-upgrade"
export COOLIFY_DIR="/data/coolify/source"
export BACKUP_BASE_DIR="/tmp/test-backups"

Describe "validation.sh - Input Validation"
    Include /opt/coolify-auto-upgrade/lib/validation.sh

    Setup() {
        # Create test directories
        mkdir -p "$BACKUP_BASE_DIR"
        mkdir -p "$(dirname "$LOG_FILE")"
        mkdir -p "/tmp/test-valid-dir"

        # Create test file
        touch "/tmp/test-valid-file.txt"
    }

    Cleanup() {
        rm -f "$LOG_FILE"
        rm -rf "$BACKUP_BASE_DIR"
        rm -rf "/tmp/test-valid-dir"
        rm -f "/tmp/test-valid-file.txt"
        rm -f "/tmp/test-symlink"
    }

    Describe "validate_path()"
        It "accepts valid absolute path"
            When call validate_path "/tmp" "Test path"
            The status should equal 0
        End

        It "rejects empty path"
            When call validate_path "" "Test path"
            The status should not equal 0
        End

        It "rejects relative path"
            When call validate_path "relative/path" "Test path"
            The status should not equal 0
        End

        It "rejects path with .. (path traversal)"
            When call validate_path "/tmp/../etc" "Test path"
            The status should not equal 0
        End

        It "rejects symlink path"
            ln -s "/tmp" "/tmp/test-symlink"
            When call validate_path "/tmp/test-symlink" "Test path"
            The status should not equal 0
        End

        It "accepts writable directory"
            When call validate_path "/tmp/test-valid-dir" "Test directory"
            The status should equal 0
        End
    End

    Describe "validate_number()"
        It "accepts valid positive integer"
            When call validate_number "42" "Test number"
            The status should equal 0
        End

        It "rejects empty value"
            When call validate_number "" "Test number"
            The status should not equal 0
        End

        It "rejects non-numeric value"
            When call validate_number "abc" "Test number"
            The status should not equal 0
        End

        It "rejects negative number"
            When call validate_number "-1" "Test number"
            The status should not equal 0
        End

        It "rejects number below minimum"
            When call validate_number "5" "Test number" 10 100
            The status should not equal 0
        End

        It "rejects number above maximum"
            When call validate_number "200" "Test number" 10 100
            The status should not equal 0
        End

        It "accepts number within range"
            When call validate_number "50" "Test number" 10 100
            The status should equal 0
        End
    End

    Describe "validate_port()"
        It "accepts valid port number"
            When call validate_port "8080"
            The status should equal 0
        End

        It "rejects port below 1024"
            When call validate_port "1023"
            The status should not equal 0
        End

        It "rejects port above 65535"
            When call validate_port "65536"
            The status should not equal 0
        End
    End

    Describe "validate_version_format()"
        It "accepts semantic version format"
            When call validate_version_format "4.0.0"
            The status should equal 0
        End

        It "accepts beta version format"
            When call validate_version_format "4.0.0-beta.460"
            The status should equal 0
        End

        It "accepts version with v prefix"
            When call validate_version_format "v4.0.0"
            The status should equal 0
        End

        It "rejects empty version"
            When call validate_version_format ""
            The status should not equal 0
        End

        It "rejects invalid format"
            When call validate_version_format "invalid"
            The status should not equal 0
        End
    End

    Describe "validate_image_tag()"
        It "accepts valid tag"
            When call validate_image_tag "latest"
            The status should equal 0
        End

        It "accepts version tag"
            When call validate_image_tag "4.0.0-beta.460"
            The status should equal 0
        End

        It "rejects tag starting with dot"
            When call validate_image_tag ".invalid"
            The status should not equal 0
        End

        It "rejects tag starting with dash"
            When call validate_image_tag "-invalid"
            The status should not equal 0
        End

        It "rejects tag with invalid characters"
            When call validate_image_tag "tag with spaces"
            The status should not equal 0
        End
    End

    Describe "validate_container_name()"
        It "accepts valid container name"
            When call validate_container_name "coolify"
            The status should equal 0
        End

        It "accepts container name with hyphens"
            When call validate_container_name "my-coolify-instance"
            The status should equal 0
        End

        It "rejects empty name"
            When call validate_container_name ""
            The status should not equal 0
        End

        It "rejects name starting with number"
            When call validate_container_name "123coolify"
            The status should not equal 0
        End

        It "rejects name with invalid characters"
            When call validate_container_name "coolify@host"
            The status should not equal 0
        End
    End

    Describe "validate_non_empty()"
        It "accepts non-empty string"
            When call validate_non_empty "value" "Test value"
            The status should equal 0
        End

        It "rejects empty string"
            When call validate_non_empty "" "Test value"
            The status should not equal 0
        End
    End

    Describe "validate_boolean()"
        It "accepts 0"
            When call validate_boolean "0" "Test boolean"
            The status should equal 0
        End

        It "accepts 1"
            When call validate_boolean "1" "Test boolean"
            The status should equal 0
        End

        It "accepts true"
            When call validate_boolean "true" "Test boolean"
            The status should equal 0
        End

        It "accepts false"
            When call validate_boolean "false" "Test boolean"
            The status should equal 0
        End

        It "accepts yes"
            When call validate_boolean "yes" "Test boolean"
            The status should equal 0
        End

        It "accepts no"
            When call validate_boolean "no" "Test boolean"
            The status should equal 0
        End

        It "rejects invalid boolean"
            When call validate_boolean "invalid" "Test boolean"
            The status should not equal 0
        End
    End

    Describe "to_boolean()"
        It "converts true-like values to 1"
            When call to_boolean "true"
            The output should equal "1"
        End

        It "converts 1 to 1"
            When call to_boolean "1"
            The output should equal "1"
        End

        It "converts false-like values to 0"
            When call to_boolean "false"
            The output should equal "0"
        End

        It "converts 0 to 0"
            When call to_boolean "0"
            The output should equal "0"
        End

        It "converts empty string to 0"
            When call to_boolean ""
            The output should equal "0"
        End
    End
End
