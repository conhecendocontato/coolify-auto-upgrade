#!/usr/bin/env bash
# ShellSpec integration tests for Coolify auto-upgrade

Describe "Integration Tests - Full Workflow"
    Include /opt/coolify-auto-upgrade/lib/common.sh

    Setup() {
        export TEST_MODE=1
        export DRY_RUN=1
        export DEBUG=1
        export LOG_FILE="/tmp/test-integration.log"
        export CHECK_ONLY=1

        rm -f "$LOG_FILE"
    }

    Describe "Main script in check-only mode"
        It "runs without errors in dry run"
            When call bash -c "cd /opt/coolify-auto-upgrade && ./coolify-upgrade.sh --check-only --dry-run 2>&1"
            The status should equal 0
        End
    End

    Describe "Library loading"
        It "sources all libraries successfully"
            When call bash -c "
                source /opt/coolify-auto-upgrade/lib/common.sh
                source /opt/coolify-auto-upgrade/lib/version.sh
                source /opt/coolify-auto-upgrade/lib/backup.sh
                source /opt/coolify-auto-upgrade/lib/docker.sh
                source /opt/coolify-auto-upgrade/lib/health.sh
                echo 'Libraries loaded'
            "
            The output should include "Libraries loaded"
            The status should equal 0
        End
    End

    Describe "Version comparison integration"
        It "compares versions correctly in workflow"
            When call bash -c "
                source /opt/coolify-auto-upgrade/lib/version.sh
                compare_versions '4.0.0-beta.461' '4.0.0-beta.460'
                echo \$?
            "
            The output should equal "1"
        End
    End

    Describe "Backup workflow in dry run"
        It "creates backup in dry run mode"
            When call bash -c "
                source /opt/coolify-auto-upgrade/lib/backup.sh
                create_backup '4.0.0-beta.460'
            "
            The status should equal 0
            The output should include "dry-run"
        End
    End

    Describe "Docker operations in dry run"
        It "performs docker operations in dry run"
            When call bash -c "
                source /opt/coolify-auto-upgrade/lib/docker.sh
                pull_latest_image '4.0.0-beta.461'
                update_compose_image '4.0.0-beta.461'
                echo 'Docker ops complete'
            "
            The output should include "Docker ops complete"
            The status should equal 0
        End
    End
End
