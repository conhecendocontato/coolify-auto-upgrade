# Coolify Auto-Upgrade Troubleshooting Guide

This guide helps diagnose and resolve common issues with the Coolify Auto-Upgrade system.

**Project**: https://github.com/conhecendocontato/coolify-auto-upgrade
**Documentation**: https://github.com/conhecendocontato/coolify-auto-upgrade/tree/main/docs
**Issues**: https://github.com/conhecendocontato/coolify-auto-upgrade/issues
**Discussions**: https://github.com/conhecendocontato/coolify-auto-upgrade/discussions

## Quick Diagnostics

```bash
# Run comprehensive diagnostics
source /opt/coolify-auto-upgrade/lib/safety.sh
preflight_check

# Check system status
echo "=== Container Status ==="
docker ps -a | grep coolify

echo "=== Disk Space ==="
df -h /data
df -h /var

echo "=== Recent Logs ==="
tail -50 /var/log/coolify-auto-upgrade.log

echo "=== Health Status ==="
docker inspect coolify --format='{{.State.Health.Status}}'
```

## Common Issues

### Script Won't Start

#### Permission Denied

**Error**: `bash: ./coolify-upgrade.sh: Permission denied`

**Cause**: Script not executable

**Solution**:
```bash
chmod +x /opt/coolify-auto-upgrade/coolify-upgrade.sh
chmod +x /opt/coolify-auto-upgrade/lib/*.sh
```

#### Command Not Found

**Error**: `command not found: docker`

**Cause**: Required dependency not installed

**Solution**:
```bash
# Install required packages
apt-get update
apt-get install -y docker.io curl jq

# Or on RHEL/CentOS:
yum install -y docker curl jq

# Verify installations
docker --version
curl --version
jq --version
```

#### Not Running as Root

**Error**: `This script must be run as root`

**Solution**:
```bash
# Use sudo
sudo ./coolify-upgrade.sh

# Or switch to root
sudo -i
cd /opt/coolify-auto-upgrade
./coolify-upgrade.sh
```

### Lock File Issues

#### Script Hangs

**Symptom**: Script appears to do nothing

**Diagnosis**:
```bash
# Check for lock file
ls -la /var/run/coolify-auto-upgrade.lock

# Check lock age
stat /var/run/coolify-auto-upgrade.lock
```

**Solution**:
```bash
# Remove stale lock (> 24 hours old)
rm -f /var/run/coolify-auto-upgrade.lock

# Or check if another instance is running
ps aux | grep coolify-upgrade
```

#### "Another instance is already running"

**Error**: Lock file exists but no process running

**Diagnosis**:
```bash
# Check for running process
ps aux | grep coolify-upgrade

# Check lock file age
find /var/run/coolify-auto-upgrade.lock -mtime +1
```

**Solution**:
```bash
# If lock is stale (> 24 hours), remove it
rm -f /var/run/coolify-auto-upgrade.lock

# If process is running, wait for it or kill it
ps aux | grep coolify-upgrade
kill <PID>
```

### Docker Issues

#### Docker Daemon Not Running

**Error**: `Docker daemon is not accessible`

**Diagnosis**:
```bash
# Check Docker status
systemctl status docker

# Try Docker command
docker ps
```

**Solution**:
```bash
# Start Docker
systemctl start docker
systemctl enable docker

# Check Docker logs
journalctl -u docker -n 50
```

#### Container Not Found

**Error**: `Coolify container 'coolify' not found`

**Cause**: Container name mismatch or not running

**Solution**:
```bash
# List all containers
docker ps -a

# Find actual container name
docker ps -a | grep coolify

# Update configuration if needed
COOLIFY_CONTAINER_NAME=actual_container_name
```

#### Permission Denied (Docker)

**Error**: `permission denied while trying to connect to the Docker daemon`

**Solution**:
```bash
# Run as root
sudo ./coolify-upgrade.sh

# Or add user to docker group (not recommended for scripts)
usermod -aG docker $username
# Log out and back in
```

### Network Issues

#### Cannot Reach Registry

**Warning**: `Cannot reach Docker registry`

**Diagnosis**:
```bash
# Test connectivity
curl -I https://ghcr.io

# Check DNS
nslookup ghcr.io

# Check firewall
iptables -L | grep -i docker
```

**Solution**:
```bash
# Check proxy settings
echo $HTTP_PROXY
echo $HTTPS_PROXY

# Configure Docker proxy if needed
mkdir -p /etc/systemd/system/docker.service.d
nano /etc/systemd/system/docker.service.d/http-proxy.conf
```

#### Image Pull Timeout

**Error**: `Failed to pull image` or timeout

**Solution**:
```bash
# Increase timeout in configs/upgrade.conf
DOCKER_PULL_TIMEOUT=600

# Or pull manually first
docker pull ghcr.io/coollabsio/coolify:latest

# Check network speed
curl -o /dev/null https://speed.cloudflare.com/__down?bytes=10000000
```

### Health Check Failures

#### Health Check Timeout

**Error**: `Health check timeout after 300s`

**Diagnosis**:
```bash
# Check container status
docker ps -a | grep coolify

# Check container health
docker inspect coolify --format='{{.State.Health.Status}}'

# Check container logs
docker logs coolify --tail 100

# Check system resources
free -h
df -h
```

**Solution**:
```bash
# Increase timeout in configs/upgrade.conf
HEALTH_CHECK_TIMEOUT=600

# Check if system is under load
top
htop

# Restart container manually if stuck
docker restart coolify
```

#### Web Interface Not Responding

**Error**: `Coolify not responding after N attempts`

**Diagnosis**:
```bash
# Check from within container
docker exec coolify curl -s http://localhost:8080/api/v1/health

# Check port binding
docker port coolify

# Check from host
curl -s http://localhost:8080/api/v1/health
```

**Solution**:
```bash
# Verify correct port
echo $COOLIFY_PORT

# Check if port is in use
netstat -tulpn | grep 8080

# Restart container
docker restart coolify

# Wait and check again
sleep 30
docker logs coolify --tail 50
```

### Backup Issues

#### Backup Creation Failed

**Error**: `Failed to create backup directory`

**Diagnosis**:
```bash
# Check backup directory
ls -la /data/coolify-backups

# Check permissions
namei -l /data/coolify-backups

# Check disk space
df -h /data
```

**Solution**:
```bash
# Create directory with correct permissions
mkdir -p /data/coolify-backups
chmod 700 /data/coolify-backups
chown root:root /data/coolify-backups

# Ensure sufficient disk space
df -h /data
```

#### Backup Verification Failed

**Error**: `Backup verification failed - missing files`

**Diagnosis**:
```bash
# Check backup contents
ls -la /data/coolify-backups/TIMESTAMP/

# Verify required files
ls /data/coolify-backups/TIMESTAMP/previous_version
ls /data/coolify-backups/TIMESTAMP/backup_info.json
```

**Solution**:
```bash
# Delete incomplete backup
rm -rf /data/coolify-backups/TIMESTAMP/

# Retry backup creation
./coolify-upgrade.sh
```

#### Insufficient Disk Space for Backup

**Error**: `Insufficient disk space (< 5GB)`

**Diagnosis**:
```bash
# Check available space
df -h /data

# Find space usage
du -sh /data/coolify-backups/*
du -sh /var/lib/docker
```

**Solution**:
```bash
# Clean old backups
find /data/coolify-backups -maxdepth 1 -type d -mtime +30 -exec rm -rf {} +

# Clean Docker
docker system prune -a --volumes

# Clean logs
journalctl --vacuum-time=7d
```

### Rollback Issues

#### Rollback Failed

**Error**: `Rollback verification failed`

**Diagnosis**:
```bash
# Check backup integrity
ls -la /data/coolify-backups/TIMESTAMP/
cat /data/coolify-backups/TIMESTAMP/backup_info.json

# Check container status
docker ps -a | grep coolify

# Check rollback logs
grep -A 20 "Rolling back" /var/log/coolify-auto-upgrade.log
```

**Solution**:
```bash
# Verify backup exists and is valid
[ -f /data/coolify-backups/TIMESTAMP/docker-compose.yml ] || echo "Compose file missing"

# Manual restore
cd /data/coolify/source
cp /data/coolify-backups/TIMESTAMP/docker-compose.yml docker-compose.yml
docker-compose down
docker-compose up -d

# Verify health
docker ps
docker logs coolify --tail 50
```

#### Backup Not Found

**Error**: `Backup directory not found`

**Solution**:
```bash
# List available backups
ls -lah /data/coolify-backups/

# Use latest backup
LATEST=$(ls -t /data/coolify-backups/ | head -1)
./coolify-upgrade.sh --rollback "/data/coolify-backups/$LATEST"
```

### Configuration Issues

#### Invalid Configuration

**Error**: `Configuration validation failed`

**Diagnosis**:
```bash
# Check configuration file
cat /opt/coolify-auto-upgrade/configs/upgrade.conf

# Test configuration parsing
bash -n /opt/coolify-auto-upgrade/configs/upgrade.conf
```

**Solution**:
```bash
# Compare with example
diff /opt/coolify-auto-upgrade/configs/upgrade.conf \
     /opt/coolify-auto-upgrade/configs/upgrade.conf.example

# Restore example and reconfigure
cp /opt/coolify-auto-upgrade/configs/upgrade.conf.example \
   /opt/coolify-auto-upgrade/configs/upgrade.conf
$EDITOR /opt/coolify-auto-upgrade/configs/upgrade.conf
```

#### Environment Variables Not Set

**Symptom**: Configuration not taking effect

**Diagnosis**:
```bash
# Check if variables are set
env | grep COOLIFY

# Check configuration loading
grep -i "load_config\|config" /var/log/coolify-auto-upgrade.log
```

**Solution**:
```bash
# Ensure variables are exported in config file
export COOLIFY_CONTAINER_NAME=coolify

# Or set in shell before running
export COOLIFY_PORT=8080
./coolify-upgrade.sh
```

### Log Issues

#### Cannot Write to Log File

**Error**: `Failed to create log directory` or `Cannot write to log`

**Diagnosis**:
```bash
# Check log file
ls -la /var/log/coolify-auto-upgrade.log

# Check log directory
ls -la /var/log/

# Check disk space
df -h /var
```

**Solution**:
```bash
# Create log file with proper permissions
touch /var/log/coolify-auto-upgrade.log
chmod 640 /var/log/coolify-auto-upgrade.log
chown root:root /var/log/coolify-auto-upgrade.log

# Ensure directory writable
chmod 755 /var/log
```

#### Log File Not Rotating

**Symptom**: Log file growing too large

**Solution**:
```bash
# Test log rotation
logrotate -d /etc/logrotate.d/coolify-auto-upgrade

# Force rotation
logrotate -f /etc/logrotate.d/coolify-auto-upgrade

# Verify logrotate configuration
cat /etc/logrotate.d/coolify-auto-upgrade
```

## Error Messages Reference

| Error Message | Cause | Solution |
|---------------|-------|----------|
| `Another instance is already running` | Lock file exists | Check for running process or remove stale lock |
| `Backup directory does not exist` | Missing backup directory | Create with `mkdir -p /data/coolify-backups` |
| `Cannot reach Docker registry` | Network issue | Check internet connection and firewall |
| `Container not found` | Wrong container name | Update `COOLIFY_CONTAINER_NAME` |
| `Docker daemon not accessible` | Docker not running | Start Docker with `systemctl start docker` |
| `Health check timeout` | Container not healthy | Check logs and increase timeout |
| `Insufficient disk space` | Disk full | Clean old backups and Docker images |
| `Invalid version format` | Version parsing error | Check Coolify image tag format |
| `Lock file acquisition failed` | Lock held by other process | Wait for completion or kill process |
| `Missing required commands` | Dependencies missing | Install docker, curl, jq |
| `Path must be absolute` | Relative path in config | Use absolute paths in config |
| `Permission denied` | Not running as root | Use `sudo` or run as root |
| `Rollback verification failed` | Rollback incomplete | Check logs and manual restore |
| `This script must be run as root` | Non-root user | Run with sudo or as root |

## Getting Help

### Collect Diagnostic Information

```bash
# Create diagnostic bundle
DIAG_DIR="/tmp/coolify-diag-$(date +%Y%m%d_%H%M%S)"
mkdir -p "$DIAG_DIR"

# Copy logs
cp /var/log/coolify-auto-upgrade.log "$DIAG_DIR/"
cp /var/log/coolify-health-history.log "$DIAG_DIR/" 2>/dev/null || true
cp /var/log/coolify-upgrade-history.log "$DIAG_DIR/" 2>/dev/null || true

# Copy configuration
cp /opt/coolify-auto-upgrade/configs/upgrade.conf "$DIAG_DIR/"

# Get system info
docker info > "$DIAG_DIR/docker-info.txt"
docker ps -a > "$DIAG_DIR/docker-ps.txt"
df -h > "$DIAG_DIR/df.txt"
free -h > "$DIAG_DIR/free.txt"

# Get container info
docker inspect coolify > "$DIAG_DIR/coolify-inspect.json" 2>/dev/null || true
docker logs coolify --tail 200 > "$DIAG_DIR/coolify-logs.txt" 2>/dev/null || true

# Create archive
tar -czf "${DIAG_DIR}.tar.gz" -C /tmp "$(basename "$DIAG_DIR")"
echo "Diagnostic bundle: ${DIAG_DIR}.tar.gz"
```

### Log Locations

- **Main log**: `/var/log/coolify-auto-upgrade.log`
- **Health history**: `/var/log/coolify-health-history.log`
- **Upgrade history**: `/var/log/coolify-upgrade-history.log`
- **Docker logs**: `docker logs coolify`
- **System logs**: `journalctl -u docker`

### Useful Commands

```bash
# Real-time log monitoring
tail -f /var/log/coolify-auto-upgrade.log

# Search for errors
grep ERROR /var/log/coolify-auto-upgrade.log

# Search for specific time range
grep "2024-01-13 04:" /var/log/coolify-auto-upgrade.log

# Count upgrade success/failure
grep -c "success" /var/log/coolify-upgrade-history.log
grep -c "failed" /var/log/coolify-upgrade-history.log

# Show recent container logs
docker logs coolify --since 1h

# Follow container logs
docker logs -f coolify

# Check system resources
htop
iotop
```

### Reporting Issues

**GitHub Issues**: https://github.com/conhecendocontato/coolify-auto-upgrade/issues

When reporting issues, please use the bug report template and include:

1. Error message (full text)
2. Diagnostic bundle (see above)
3. Steps to reproduce
4. Expected vs actual behavior
5. System information:
   ```bash
   uname -a
   docker --version
   bash --version
   cat /etc/os-release
   ```

**Security Issues**: Please report security vulnerabilities privately via https://github.com/conhecendocontato/coolify-auto-upgrade/security/advisories

**Questions**: Use GitHub Discussions for questions: https://github.com/conhecendocontato/coolify-auto-upgrade/discussions

## Advanced Troubleshooting

### Enable Debug Mode

```bash
# In configs/upgrade.conf
DEBUG=1

# Or on command line
export DEBUG=1
./coolify-upgrade.sh --verbose
```

### Test Individual Functions

```bash
# Source the libraries
source /opt/coolify-auto-upgrade/lib/common.sh
source /opt/coolify-auto-upgrade/lib/health.sh
source /opt/coolify-auto-upgrade/lib/backup.sh

# Test functions directly
get_current_version
get_latest_version
get_container_health
check_all_services_running
```

### Manual Upgrade Steps

If automated upgrade fails, try manually:

```bash
# 1. Create backup
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/data/coolify-backups/$TIMESTAMP"
mkdir -p "$BACKUP_DIR"
cp /data/coolify/source/docker-compose.yml "$BACKUP_DIR/"
cp /data/coolify/source/.env "$BACKUP_DIR/" 2>/dev/null || true

# 2. Get latest version
LATEST_VERSION=$(curl -s https://ghcr.io/v2/coollabsio/coolify/tags/list | \
    jq -r '.tags[]' | grep -E '^4\.0\.0-beta\.[0-9]+$' | sort -V | tail -1)

# 3. Update compose file
cd /data/coolify/source
sed -i "s|image: ghcr.io/coollabsio/coolify:.*|image: ghcr.io/coollabsio/coolify:$LATEST_VERSION|" docker-compose.yml

# 4. Pull and restart
docker-compose pull
docker-compose up -d

# 5. Monitor health
watch -n 5 'docker inspect coolify --format="'{{.State.Health.Status}}'"'
```

### Rollback Manually

```bash
# 1. Find backup
BACKUP_DIR=$(ls -t /data/coolify-backups/ | head -1)

# 2. Restore compose file
cp "/data/coolify-backups/$BACKUP_DIR/docker-compose.yml" /data/coolify/source/docker-compose.yml

# 3. Get previous version
PREV_VERSION=$(cat "/data/coolify-backups/$BACKUP_DIR/previous_version")

# 4. Update compose to previous version
cd /data/coolify/source
sed -i "s|image: ghcr.io/coollabsio/coolify:.*|image: ghcr.io/coollabsio/coolify:$PREV_VERSION|" docker-compose.yml

# 5. Restart
docker-compose down
docker-compose up -d

# 6. Monitor health
docker logs -f coolify
```
