#!/usr/bin/env bash
# ShellSpec tests for backup.sh library

Describe "backup.sh - Backup and Restore"
    Include /opt/coolify-auto-upgrade/lib/backup.sh

    Setup() {
        export TEST_MODE=1
        export DRY_RUN=1
        export LOG_FILE="/tmp/test-backup.log"
        export BACKUP_BASE_DIR="/tmp/test-coolify-backups"
        export BACKUP_RETENTION_DAYS=30

        rm -f "$LOG_FILE"
        rm -rf "$BACKUP_BASE_DIR"
    }

    Cleanup() {
        rm -f "$LOG_FILE"
        rm -rf "$BACKUP_BASE_DIR"
    }

    Describe "init_backup_directory()"
        It "creates backup directory in dry run mode"
            When call init_backup_directory
            The status should equal 0
        End
    End

    Describe "create_backup()"
        It "returns backup path in dry run mode"
            When call create_backup "4.0.0-beta.460"
            The output should include "dry-run-backup"
            The status should equal 0
        End
    End

    Describe "clean_old_backups()"
        It "succeeds in dry run mode"
            When call clean_old_backups 30
            The status should equal 0
        End

        It "uses default retention when not specified"
            When call clean_old_backups
            The status should equal 0
        End
    End

    Describe "get_backup_disk_usage()"
        It "returns size indicator for nonexistent directory"
            When call get_backup_disk_usage
            The output should match pattern "*B*"
        End
    End
End
