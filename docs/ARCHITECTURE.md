# Coolify Auto-Upgrade Architecture

This document describes the architecture, components, and design decisions of the Coolify Auto-Upgrade system.

## Project Information

- **Repository**: https://github.com/conhecendocontato/coolify-auto-upgrade
- **License**: MIT License
- **Status**: Production-ready, actively maintained
- **Default Branch**: `main`
- **CI/CD**: GitHub Actions (ShellCheck + ShellSpec)

## Overview

The Coolify Auto-Upgrade system is a modular bash-based automation tool that safely upgrades Coolify installations with automatic rollback capabilities. It follows these core principles:

1. **Safety First**: All operations are validated before execution
2. **Idempotency**: Operations can be safely retried
3. **Fail-Safe**: Automatic rollback on any failure
4. **Observability**: Comprehensive logging and health checks
5. **Configurability**: Works with different deployment configurations

## System Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                     coolify-upgrade.sh                          │
│                        (Main Entry)                             │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Pre-flight Checks                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │ Disk Space   │  │ Docker       │  │ Container    │          │
│  │ Check        │  │ Daemon       │  │ Validation   │          │
│  └──────────────┘  └──────────────┘  └──────────────┘          │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                       Version Check                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │ Current      │  │ Latest       │  │ Compare      │          │
│  │ Version      │  │ Version      │  │ Versions     │          │
│  └──────────────┘  └──────────────┘  └──────────────┘          │
└─────────────────────────────────────────────────────────────────┘
                              │
                    Update available?
                              │
               ┌──────────────┴──────────────┐
               │ YES                         │ NO
               ▼                             ▼
┌─────────────────────────────┐   ┌───────────────────────┐
│        Backup               │   │       Exit            │
│  ┌──────────────────────┐   │   │   (Already up to     │
│  │ Compose File         │   │   │    date)             │
│  │ .env File            │   │   └───────────────────────┘
│  │ SSH Keys             │
│  │ Container State      │
│  └──────────────────────┘
└─────────────────────────────┘
               │
               ▼
┌─────────────────────────────────────────────────────────────────┐
│                        Upgrade                                   │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │ Pull Image   │  │ Update       │  │ Restart      │          │
│  │              │  │ Compose      │  │ Containers   │          │
│  └──────────────┘  └──────────────┘  └──────────────┘          │
└─────────────────────────────────────────────────────────────────┘
               │
               ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Health Check                                │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │ Container    │  │ Web          │  │ Log          │          │
│  │ Health       │  │ Interface    │  │ Analysis     │          │
│  └──────────────┘  └──────────────┘  └──────────────┘          │
└─────────────────────────────────────────────────────────────────┘
                    │
            Healthy?
                    │
         ┌──────────┴──────────┐
         │ YES                 │ NO
         ▼                     ▼
┌──────────────────┐  ┌───────────────────────┐
│   Cleanup        │  │      Rollback         │
│  Old Backups     │  │  Restore from Backup  │
│  Old Images      │  │  Verify Health        │
└──────────────────┘  └───────────────────────┘
```

## Components

### Core Libraries

#### `lib/common.sh`
Core utility functions providing infrastructure for all other components.

**Key Functions:**
- `get_*()` - Getter functions for configuration (testability)
- `log_*()` - Logging functions (info, warn, error, debug)
- `acquire_lock()` - File-based locking with stale detection
- `_cleanup()` - Signal handler for clean exit
- `load_config()` - Configuration loading from file

**Safety Features:**
- Global lock file descriptor for proper cleanup
- Signal handlers (EXIT, ERR, INT, TERM)
- Stale lock detection (24-hour threshold)
- Proper error handling without `&& ||` anti-patterns

#### `lib/version.sh`
Version management and comparison logic.

**Key Functions:**
- `get_current_version()` - Extract version from running container
- `get_latest_version()` - Query Docker registries
- `compare_versions()` - Version-aware comparison
- `validate_version_format()` - Format validation

**Registry Fallback:**
1. GitHub Container Registry (primary)
2. Docker Hub (fallback)

#### `lib/backup.sh`
Backup and rollback functionality with symlink protection.

**Key Functions:**
- `create_backup()` - Full system backup
- `rollback()` - Restore from backup
- `clean_old_backups()` - Safe backup cleanup
- `verify_backup()` - Integrity verification

**Safety Features:**
- Symlink validation before all operations
- TOCTOU protection with real path resolution
- Safe file handling with `find -print0`
- Explicit path validation before deletion

#### `lib/docker.sh`
Docker operations wrapper.

**Key Functions:**
- `pull_latest_image()` - Pull with timeout
- `update_compose_image()` - Update compose file
- `restart_coolify()` - Container restart
- `cleanup_old_images()` - Safe image cleanup

**Safety Features:**
- Proper quoting of command substitutions
- xargs for safe handling of arbitrary file counts
- Compose file validation before restart

#### `lib/health.sh`
Health checking and monitoring.

**Key Functions:**
- `wait_for_health()` - Wait for healthy status
- `verify_coolify_responding()` - Web interface check
- `check_all_services_running()` - Multi-service check
- `comprehensive_health_check()` - Full health assessment

**Health Checks:**
1. Container health status
2. Web interface HTTP response
3. All required containers running
4. Log error analysis

#### `lib/validation.sh`
Input validation functions.

**Key Functions:**
- `validate_path()` - Directory path validation
- `validate_number()` - Numeric value validation
- `validate_version_format()` - Version format validation
- `validate_config()` - Full configuration validation

**Validation Rules:**
- Absolute paths required
- No path traversal (`..`)
- No symlinks (security)
- Range checking for numbers

#### `lib/safety.sh`
Pre-flight safety checks.

**Key Functions:**
- `check_disk_space()` - Available space verification
- `check_docker_daemon()` - Docker accessibility
- `check_coolify_container()` - Container existence
- `preflight_check()` - Comprehensive pre-flight

## Data Flow

### Upgrade Flow

```
1. Pre-flight Check
   ├─ validate_config()
   ├─ check_docker_daemon()
   ├─ check_coolify_container()
   ├─ check_disk_space()
   └─ check_disk_inodes()

2. Version Check
   ├─ get_current_version()
   ├─ get_latest_version()
   └─ compare_versions()

3. Backup (if upgrade needed)
   ├─ create_backup()
   │  ├─ Backup compose file
   │  ├─ Backup .env
   │  ├─ Backup SSH keys (symlink-safe)
   │  └─ Record container state
   └─ verify_backup()

4. Upgrade
   ├─ pull_latest_image()
   ├─ update_compose_image()
   └─ restart_coolify()

5. Health Check
   ├─ wait_for_health()
   ├─ verify_coolify_responding()
   └─ comprehensive_health_check()

6. Success Path
   └─ cleanup_old_backups()

7. Failure Path
   └─ rollback()
```

### Rollback Flow

```
Rollback Triggered
    │
    ▼
├─ Verify backup integrity
├─ Stop current containers
├─ Restore compose file
├─ Restore .env file
├─ Update image tag to previous version
├─ Start containers
├─ Wait for health (up to 120s)
└─ Verify rollback success
```

## Error Handling Strategy

### Signal Handling

```bash
# Signals handled:
- EXIT  : Normal exit, always runs cleanup
- ERR   : Error occurs, runs cleanup
- INT   : Ctrl+C, runs cleanup
- TERM  : Termination signal, runs cleanup

# Cleanup actions:
1. Release flock on lock file
2. Close lock file descriptor
3. Exit with original exit code
```

### Error Propagation

```bash
# set -euo pipefail ensures:
-e : Exit on any command failure
-u : Exit on undefined variable
-o pipefail : Exit on pipe failure

# All functions return:
0 : Success
1 : Failure (with appropriate error logging)
```

### Rollback Triggers

Rollback is triggered on:
1. Health check timeout
2. Container not healthy after restart
3. Web interface not responding
4. Critical errors in logs
5. Manual rollback via `--rollback`

## Security Architecture

### Path Validation

All file paths go through:
1. Absolute path check (`path == /*`)
2. Path traversal check (`! path =~ \.\.`)
3. Symlink check (`! -L path`)
4. Real path resolution (`cd path && pwd`)
5. Parent directory validation (for new paths)

### Backup Safety

```bash
# Dangerous (old):
find "$dir" -exec rm -rf {} +

# Safe (new):
find "$dir" -print0 | while IFS= read -r -d '' path; do
    [[ -L "$path" ]] && continue  # Skip symlinks
    real_path="$(cd "$path" && pwd)"
    [[ "$real_path" != "$base_dir"/* ]] && continue  # TOCTOU protection
    rm -rf "$path"
done
```

### Lock File Safety

```bash
# Stale lock detection:
lock_age = current_time - lock_mtime
if lock_age > 86400:  # 24 hours
    remove_lock()

# Atomic lock acquisition:
exec 200>$lock_file
flock -n 200 || exit  # Non-blocking
```

## Configuration Management

### Configuration Priority

1. Command-line arguments (highest)
2. Environment variables
3. Configuration file (`/opt/coolify-auto-upgrade/configs/upgrade.conf`)
4. Default values (lowest)

### Getter Pattern

All configuration accessed through getter functions:

```bash
get_coolify_container_name() {
    printf '%s\n' "${COOLIFY_CONTAINER_NAME:-coolify}"
}
```

This provides:
- Testability (can mock values)
- Default values
- Environment override support
- Centralized configuration access

## State Management

### Lock File

- **Location**: `/var/run/coolify-auto-upgrade.lock`
- **Mechanism**: `flock` on file descriptor 200
- **Stale Detection**: Automatic removal after 24 hours
- **Cleanup**: Signal handler ensures release

### Backup State

Each backup contains:
- `docker-compose.yml` - Compose configuration
- `.env` - Environment variables
- `previous_version` - Version before upgrade
- `backup_info.json` - Metadata (timestamp, hostname, etc.)
- `containers_state.txt` - Container state snapshot
- `ssh_keys/` - SSH key backups (if exist)

### Log Files

- **Main log**: `/var/log/coolify-auto-upgrade.log`
- **Health history**: `/var/log/coolify-health-history.log`
- **Upgrade history**: `/var/log/coolify-upgrade-history.log`

## Testing Strategy

### Test Framework

**ShellSpec** (v0.28.1+) is used for BDD-style testing:
- `tests/common_spec.sh` - Core utilities testing
- `tests/backup_spec.sh` - Backup and rollback testing
- `tests/docker_spec.sh` - Docker operations testing
- `tests/health_spec.sh` - Health check testing
- `tests/validation_spec.sh` - Input validation testing

### CI/CD Integration

GitHub Actions workflows run on every push and PR:
- **ShellCheck**: Static analysis for shell script vulnerabilities
- **ShellSpec**: Automated test execution with coverage reporting

### Test Categories

1. **Unit Tests**: Test individual functions
2. **Integration Tests**: Test component interaction
3. **Edge Case Tests**: Test boundary conditions
4. **Error Path Tests**: Test failure handling

### Test Isolation

- Environment variables set before sourcing libraries
- Temporary files used for all file operations
- Mock functions for external dependencies (Docker, curl)

### Running Tests

```bash
# Install ShellSpec
curl -fsSL https://git.io/shellspec | sh -s 0.28.1

# Run all tests
shellspec

# Run with coverage
shellspec --coverage

# Run specific test file
shellspec tests/common_spec.sh
```

## Performance Considerations

### Network Operations

- All network operations have timeouts
- Retry logic for transient failures
- Fallback registries for reliability

### Disk Operations

- Sequential operations to minimize I/O
- Cleanup after successful operations
- No redundant backup copies

### Memory Usage

- Streaming operations for large files
- No large in-memory buffers
- Process substitution for pipes

## Future Enhancements

### Planned Features

1. **Metrics Export**: Prometheus endpoint for monitoring
2. **Slack Notifications**: Additional notification channels
3. **Rollback Testing**: Automated rollback verification
4. **Multi-instance Support**: Managing multiple Coolify instances
5. **Web UI**: Dashboard for upgrade management

### Scalability Considerations

- Design supports multiple Coolify instances
- Configuration can be extended for additional containers
- Modular library design allows easy extension
