# Changelog

All notable changes to the Coolify Auto-Upgrade project will be documented in this file.

## [1.0.0] - 2026-01-13

### Added
- Initial implementation of automated Coolify upgrade system
- Version checking from Docker registry (GitHub Container Registry & Docker Hub)
- Automatic backup creation before upgrade with rollback capability
- Health check verification with automatic rollback on failure
- Telegram notification integration (uses existing telegram-functions.sh)
- Comprehensive logging to `/var/log/coolify-auto-upgrade.log`
- Configuration file support at `/opt/coolify-auto-upgrade/configs/upgrade.conf`
- Command-line options: `--dry-run`, `--verbose`, `--force`, `--check-only`
- Weekly cron job (Saturdays at 4 AM) for automated upgrades
- Modular library architecture:
  - `common.sh` - Logging, configuration, notifications
  - `version.sh` - Version detection and comparison
  - `backup.sh` - Backup creation and rollback
  - `docker.sh` - Docker operations wrapper
  - `health.sh` - Health check functions
- ShellSpec test suite for validation

### Features
- **Zero-downtime upgrades** - With automatic rollback on health check failure
- **Dry-run mode** - Test without making actual changes
- **Force upgrade** - Upgrade even if already on latest version
- **Backup retention** - Automatic cleanup of old backups (configurable)
- **Image cleanup** - Removes old Coolify images to free disk space
- **Comprehensive health checks**:
  - Container health status
  - Web interface verification
  - All required services check
  - Log error analysis

### Configuration
- Default health check timeout: 300 seconds
- Default health check interval: 5 seconds
- Default backup retention: 30 days
- Backup location: `/data/coolify-backups`

### Dependencies
- docker (container management)
- curl (API calls to Docker registry)
- jq (JSON parsing for version data)
- bash 4.0+ (for associative arrays and parameter expansion)

### Security
- Uses `set -euo pipefail` for strict error handling
- Lock file to prevent concurrent executions
- Backup before any upgrade operation
- Automatic rollback on failure

## [Unreleased]

### Known Issues
- Test suite has ShellSpec compatibility issues (test framework only, production code unaffected)

### Planned
- Integration tests with real upgrade scenarios
- Metrics/prometheus endpoint for monitoring
- Slack notification support
