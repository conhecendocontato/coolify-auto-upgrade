# Changelog

All notable changes to the Coolify Auto-Upgrade project will be documented in this file.

## [1.2.0] - 2026-01-13

### Public Release
- **GitHub Public Repository**: Project now open-source and publicly available
- **MIT License**: Added LICENSE file for open-source distribution
- **Documentation Hub**: Comprehensive docs/ directory with ARCHITECTURE, OPERATIONS, and TROUBLESHOOTING guides

### GitHub Ecosystem
- **Issue Templates**: Bug report and feature request templates
- **PR Template**: Structured pull request template with checklist
- **Security Policy**: [.github/SECURITY.md](.github/SECURITY.md) for vulnerability reporting
- **Contributing Guide**: [CONTRIBUTING.md](CONTRIBUTING.md) with development guidelines
- **Code of Conduct**: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) for community standards
- **CI/CD Workflows**: GitHub Actions for ShellCheck and ShellSpec tests
- **Funding.yml**: GitHub Sponsors integration

### New Files
- **.env.example**: Comprehensive environment configuration template
- **.gitignore**: Proper ignore patterns for test artifacts and OS files
- **README.md**: Updated with CI badges and governance links

### Repository Configuration
- **Default Branch**: Renamed from `master` to `main` (2025 best practice)
- **Repository Topics**: automation, bash, coolify, devops, docker, etc.
- **Branch Protection**: Requires 1 approving review on main branch
- **Visibility**: Changed from private to public

### Documentation Updates
- All docs updated with repository links and references
- Quick diagnostics and troubleshooting sections enhanced
- Added references to GitHub Issues, Discussions, and Security Advisories

## [1.1.0] - 2026-01-13

### Critical Safety Fixes (Production Readiness)
- **SYMLINK PROTECTION**: Fixed unsafe `rm -rf` with symlink validation in backup cleanup (backup.sh:293)
- **SAFE FILE COPY**: Replaced dangerous wildcard copy with find-based safe file handling (backup.sh:84)
- **SIGNAL HANDLERS**: Added comprehensive cleanup handlers for SIGINT/SIGTERM/EXIT/ERR (common.sh)
- **STALE LOCK DETECTION**: Automatic removal of lock files older than 24 hours (common.sh)
- **TOCTOU PROTECTION**: Path validation with real path resolution for security
- **ELIMINATED SILENT FAILURES**: Removed all dangerous `&& ||` patterns with proper if-then-else

### Enhanced Configurability
- **Container Names**: Made container names configurable via environment variables
  - `COOLIFY_CONTAINER_NAME` (default: coolify)
  - `COOLIFY_REDIS_CONTAINER` (default: coolify-redis)
  - `COOLIFY_DB_CONTAINER` (default: coolify-db)
  - `COOLIFY_REALTIME_CONTAINER` (default: coolify-realtime)
  - `COOLIFY_SENTINEL_CONTAINER` (default: coolify-sentinel)
- **Port Configuration**: `COOLIFY_PORT` for custom port configurations
- **Getter Functions**: All configuration accessed through testable getter functions

### Input Validation & Safety Checks
- **NEW**: `lib/validation.sh` - Comprehensive input validation
  - Path validation (absolute, no traversal, no symlinks)
  - Number validation with range checking
  - Version format validation
  - Container name validation
  - Boolean value conversion
- **NEW**: `lib/safety.sh` - Pre-flight safety checks
  - Disk space verification (minimum 5GB required)
  - Disk inode availability check
  - Docker daemon accessibility
  - Container existence validation
  - Network connectivity to Docker registry
  - DNS resolution verification

### Documentation
- **NEW**: `README.md` - Comprehensive project documentation
  - Quick start guide
  - Feature overview
  - Configuration reference
  - Architecture diagram
  - Troubleshooting section
- **NEW**: `docs/ARCHITECTURE.md` - Detailed system architecture
  - Component descriptions
  - Data flow diagrams
  - Error handling strategy
  - Security considerations
  - Performance considerations
- **NEW**: `docs/OPERATIONS.md` - Operations runbook
  - Installation procedures
  - Daily operations guide
  - Monitoring and alerting
  - Maintenance procedures
  - Incident response
  - Capacity planning
- **NEW**: `docs/TROUBLESHOOTING.md` - Debugging guide
  - Common error messages
  - Recovery procedures
  - Diagnostic commands
  - Log interpretation

### Testing
- **NEW**: `.shellspec` configuration file for test framework
- **NEW**: `tests/validation_spec.sh` - Tests for validation library
- Updated `tests/common_spec.sh` with new getter function tests

### Code Quality
- **ZERO ShellCheck warnings** - All code passes ShellCheck validation
- Proper error handling throughout
- All functions documented with Args/Returns
- Consistent code style enforced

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
- Test suite requires ShellSpec installation for full validation

### Planned
- Integration tests with real upgrade scenarios
- Metrics/prometheus endpoint for monitoring
- Slack notification support
