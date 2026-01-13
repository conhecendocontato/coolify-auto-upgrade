#!/usr/bin/env bash
# ShellSpec tests for version.sh library

Describe "version.sh - Version Management"
    Include /opt/coolify-auto-upgrade/lib/version.sh

    Setup() {
        export LOG_FILE="/tmp/test-version.log"
        rm -f "$LOG_FILE"
    }

    Describe "compare_versions()"
        It "returns 0 for equal versions"
            When call compare_versions "4.0.0-beta.460" "4.0.0-beta.460"
            The status should equal 0
        End

        It "returns 1 when first version is newer (beta versions)"
            When call compare_versions "4.0.0-beta.461" "4.0.0-beta.460"
            The status should equal 1
        End

        It "returns 2 when second version is newer"
            When call compare_versions "4.0.0-beta.460" "4.0.0-beta.461"
            The status should equal 2
        End

        It "handles semantic version comparison"
            When call compare_versions "4.1.0" "4.0.9"
            The status should equal 1
        End

        It "handles patch version comparison"
            When call compare_versions "4.0.1" "4.0.0"
            The status should equal 1
        End

        It "returns 1 when first version is unknown"
            When call compare_versions "unknown" "4.0.0-beta.460"
            The status should equal 2
        End

        It "returns 2 when second version is unknown"
            When call compare_versions "4.0.0-beta.460" "unknown"
            The status should equal 1
        End
    End

    Describe "validate_version_format()"
        It "accepts valid beta version format"
            When call validate_version_format "4.0.0-beta.460"
            The status should equal 0
        End

        It "accepts valid semantic version format"
            When call validate_version_format "4.0.0"
            The status should equal 0
        End

        It "rejects invalid version format"
            When call validate_version_format "invalid"
            The status should not equal 0
        End

        It "rejects empty version"
            When call validate_version_format ""
            The status should not equal 0
        End
    End

    Describe "get_major_version()"
        It "extracts major version number"
            When call get_major_version "4.0.0-beta.460"
            The output should equal "4"
        End

        It "extracts major from semantic version"
            When call get_major_version "5.2.1"
            The output should equal "5"
        End
    End

    Describe "is_prerelease()"
        It "returns success for beta versions"
            When call is_prerelease "4.0.0-beta.460"
            The status should equal 0
        End

        It "returns success for alpha versions"
            When call is_prerelease "4.0.0-alpha.1"
            The status should equal 0
        End

        It "returns success for rc versions"
            When call is_prerelease "4.0.0-rc.1"
            The status should equal 0
        End

        It "returns failure for stable versions"
            When call is_prerelease "4.0.0"
            The status should not equal 0
        End
    End
End
