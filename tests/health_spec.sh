#!/usr/bin/env bash
# ShellSpec tests for health.sh library

Describe "health.sh - Health Checks"
    Include /opt/coolify-auto-upgrade/lib/health.sh

    Setup() {
        export TEST_MODE=1
        export DRY_RUN=1
        export LOG_FILE="/tmp/test-health.log"
        export HEALTH_CHECK_TIMEOUT=120
        export HEALTH_CHECK_INTERVAL=5

        rm -f "$LOG_FILE"
    }

    Describe "is_container_ready()"
        It "handles missing container gracefully"
            When call is_container_ready
            The status should equal 0
        End
    End

    Describe "get_health_report()"
        It "returns JSON-formatted report"
            When call get_health_report
            The output should include "timestamp"
            The output should include "hostname"
            The output should include "health_status"
        End
    End

    Describe "record_health_check()"
        It "records health check to history"
            When call record_health_check "pass"
            The status should equal 0
        End
    End

    Describe "get_health_success_rate()"
        It "returns N/A for no history"
            When call get_health_success_rate
            The output should equal "N/A"
        End
    End

    Describe "check_logs_for_errors()"
        It "handles missing container gracefully"
            When call check_logs_for_errors 50
            The status should equal 0
        End
    End
End
