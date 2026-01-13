# Coolify Auto-Upgrade Operations Guide

This guide provides operational procedures for running and maintaining the Coolify Auto-Upgrade system in production.

**Project**: https://github.com/conhecendocontato/coolify-auto-upgrade
**License**: MIT
**Version**: 1.1.0+

## Table of Contents

- [Installation](#installation)
- [Initial Setup](#initial-setup)
- [Daily Operations](#daily-operations)
- [Monitoring and Alerting](#monitoring-and-alerting)
- [Maintenance Procedures](#maintenance-procedures)
- [Incident Response](#incident-response)
- [Performance Tuning](#performance-tuning)
- [Capacity Planning](#capacity-planning)

## Installation

### Prerequisites Verification

Before installation, verify:

```bash
# Check Docker
docker --version
docker info

# Check required commands
command -v curl jq bash

# Check available memory
free -h

# Check disk space
df -h /data
df -h /var
```

### Installation Steps

```bash
# 1. Clone repository
git clone https://github.com/conhecendocontato/coolify-auto-upgrade.git /opt/coolify-auto-upgrade

# 2. Set permissions
chmod +x /opt/coolify-auto-upgrade/coolify-upgrade.sh
chmod +x /opt/coolify-auto-upgrade/lib/*.sh

# 3. Create configuration
cp /opt/coolify-auto-upgrade/configs/upgrade.conf.example \
   /opt/coolify-auto-upgrade/configs/upgrade.conf

# 4. Edit configuration
nano /opt/coolify-auto-upgrade/configs/upgrade.conf

# 5. Test dry-run
/opt/coolify-auto-upgrade/coolify-upgrade.sh --dry-run

# 6. Verify logs
tail -f /var/log/coolify-auto-upgrade.log
```

### Cron Job Setup

```bash
# Add weekly cron job (Saturdays at 4 AM)
(crontab -l 2>/dev/null; echo "0 4 * * 6 /opt/coolify-auto-upgrade/coolify-upgrade.sh >> /var/log/coolify-auto-upgrade.log 2>&1") | crontab -

# Verify crontab
crontab -l
```

Alternative: Create dedicated cron file:

```bash
# /etc/cron.d/coolify-auto-upgrade
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
0 4 * * 6 root /opt/coolify-auto-upgrade/coolify-upgrade.sh >> /var/log/coolify-auto-upgrade.log 2>&1
```

## Initial Setup

### Configuration

Edit `/opt/coolify-auto-upgrade/configs/upgrade.conf`:

```bash
# Health check settings
HEALTH_CHECK_TIMEOUT=300      # Adjust based on your system
HEALTH_CHECK_INTERVAL=5        # Seconds between checks

# Backup settings
BACKUP_RETENTION_DAYS=30       # Balance retention vs disk space
BACKUP_BASE_DIR=/data/coolify-backups

# Docker settings
COOLIFY_CONTAINER_NAME=coolify
COOLIFY_PORT=8080
COOLIFY_DIR=/data/coolify/source

# Related containers (if custom names)
COOLIFY_REDIS_CONTAINER=coolify-redis
COOLIFY_DB_CONTAINER=coolify-db
COOLIFY_REALTIME_CONTAINER=coolify-realtime

# Feature flags
DEBUG=0                       # Enable for troubleshooting
DRY_RUN=0                     # Set to 1 for testing
AUTO_CLEANUP=1                # Disable to keep all backups
```

### Log Rotation

Create `/etc/logrotate.d/coolify-auto-upgrade`:

```
/var/log/coolify-auto-upgrade.log
/var/log/coolify-health-history.log
/var/log/coolify-upgrade-history.log {
    daily
    rotate 30
    compress
    delaycompress
    missingok
    notifempty
    create 0640 root root
    sharedscripts
    postrotate
        # Optional: send notification about log rotation
    endscript
}
```

Test log rotation:

```bash
logrotate -d /etc/logrotate.d/coolify-auto-upgrade
```

### Permissions

Ensure proper permissions:

```bash
# Script executable
chmod +x /opt/coolify-auto-upgrade/coolify-upgrade.sh
chmod +x /opt/coolify-auto-upgrade/lib/*.sh

# Configuration read-only to root
chmod 600 /opt/coolify-auto-upgrade/configs/upgrade.conf
chown root:root /opt/coolify-auto-upgrade/configs/upgrade.conf

# Log directory writable
mkdir -p /var/log
touch /var/log/coolify-auto-upgrade.log
chmod 640 /var/log/coolify-auto-upgrade.log
chown root:root /var/log/coolify-auto-upgrade.log

# Backup directory
mkdir -p /data/coolify-backups
chmod 700 /data/coolify-backups
chown root:root /data/coolify-backups
```

## Daily Operations

### Manual Upgrade

```bash
# Check for updates only
/opt/coolify-auto-upgrade/coolify-upgrade.sh --check-only

# Full upgrade
/opt/coolify-auto-upgrade/coolify-upgrade.sh

# Verbose mode
/opt/coolify-auto-upgrade/coolify-upgrade.sh --verbose
```

### Monitoring Logs

```bash
# Follow main log
tail -f /var/log/coolify-auto-upgrade.log

# Check recent errors
grep ERROR /var/log/coolify-auto-upgrade.log | tail -20

# Check upgrade history
cat /var/log/coolify-upgrade-history.log

# Check health history
tail -50 /var/log/coolify-health-history.log
```

### Backup Management

```bash
# List backups
ls -lah /data/coolify-backups/

# Get backup info
cat /data/coolify-backups/TIMESTAMP/backup_info.json

# Check backup disk usage
du -sh /data/coolify-backups/

# Manual cleanup (keep last 5)
ls -t /data/coolify-backups/ | tail -n +6 | xargs -I {} rm -rf /data/coolify-backups/{}
```

### Manual Rollback

```bash
# List available backups
ls -lah /data/coolify-backups/

# Rollback to specific backup
/opt/coolify-auto-upgrade/coolify-upgrade.sh \
    --rollback /data/coolify-backups/20240113_040000

# Monitor rollback progress
tail -f /var/log/coolify-auto-upgrade.log
```

## Monitoring and Alerting

### Health Status Monitoring

```bash
# Quick health check
docker inspect coolify --format='{{.State.Health.Status}}'

# Detailed health report
source /opt/coolify-auto-upgrade/lib/common.sh
source /opt/coolify-auto-upgrade/lib/health.sh
get_health_report | jq .
```

### Key Metrics to Monitor

1. **Upgrade Success Rate**
   ```bash
   grep "success" /var/log/coolify-upgrade-history.log | wc -l
   grep "failed" /var/log/coolify-upgrade-history.log | wc -l
   ```

2. **Health Check Success Rate**
   ```bash
   source /opt/coolify-auto-upgrade/lib/common.sh
   source /opt/coolify-auto-upgrade/lib/health.sh
   get_health_success_rate
   ```

3. **Backup Disk Usage**
   ```bash
   du -sh /data/coolify-backups/
   df -h /data/coolify-backups/
   ```

4. **Container Health**
   ```bash
   docker ps -a | grep coolify
   docker inspect coolify --format='{{.State.Health.Status}}'
   ```

### Prometheus Metrics (Optional)

Create metrics endpoint:

```bash
#!/bin/bash
# /opt/coolify-auto-upgrade/metrics.sh

echo "# HELP coolify_upgrade_last_success Unix timestamp of last successful upgrade"
echo "# TYPE coolify_upgrade_last_success gauge"
last_success=$(grep "\[success\]" /var/log/coolify-upgrade-history.log | tail -1 | grep -oP '\[\K[^\]]+')
echo "coolify_upgrade_last_success ${last_success:-0}"

echo "# HELP coolify_upgrade_last_attempt Unix timestamp of last upgrade attempt"
echo "# TYPE coolify_upgrade_last_attempt gauge"
last_attempt=$(tail -1 /var/log/coolify-upgrade-history.log | grep -oP '\[\K[^\]]+')
echo "coolify_upgrade_last_attempt ${last_attempt:-0}"

echo "# HELP coolify_health_status Current health status (1=healthy, 0=unhealthy)"
echo "# TYPE coolify_health_status gauge"
health=$(docker inspect coolify --format='{{.State.Health.Status}}')
[[ "$health" == "healthy" ]] && echo "coolify_health_status 1" || echo "coolify_health_status 0"

echo "# HELP coolify_backup_count Number of available backups"
echo "# TYPE coolify_backup_count gauge"
backup_count=$(find /data/coolify-backups -maxdepth 1 -type d ! -name "$(basename /data/coolify-backups)" | wc -l)
echo "coolify_backup_count $backup_count"

echo "# HELP coolify_backup_size_bytes Total backup disk usage"
echo "# TYPE coolify_backup_size_bytes gauge"
backup_size=$(du -sb /data/coolify-backups | cut -f1)
echo "coolify_backup_size_bytes ${backup_size:-0}"
```

### Alerting Recommendations

Configure alerts for:

1. **Upgrade Failure**
   - Trigger: `grep "failed" /var/log/coolify-upgrade-history.log | tail -1`
   - Severity: High

2. **Health Check Failure**
   - Trigger: `docker inspect coolify --format='{{.State.Health.Status}}' != "healthy"`
   - Severity: Critical

3. **Disk Space Low**
   - Trigger: `df /data/coolify-backups | tail -1 | awk '{print $5}' | sed 's/%//' > 80`
   - Severity: Warning

4. **Stale Lock**
   - Trigger: `find /var/run/coolify-auto-upgrade.lock -mtime +1`
   - Severity: Warning

## Maintenance Procedures

### Weekly Maintenance

```bash
# 1. Review logs
grep -E "ERROR|WARN" /var/log/coolify-auto-upgrade.log | tail -50

# 2. Check backups
ls -lah /data/coolify-backups/
du -sh /data/coolify-backups/*

# 3. Verify health
docker inspect coolify --format='{{.State.Health.Status}}'

# 4. Check disk space
df -h /data
df -h /var

# 5. Test manual upgrade in dry-run
/opt/coolify-auto-upgrade/coolify-upgrade.sh --dry-run
```

### Monthly Maintenance

```bash
# 1. Full backup verification
for backup in /data/coolify-backups/*/; do
    echo "Verifying: $backup"
    [ -f "$backup/backup_info.json" ] || echo "Missing metadata: $backup"
    [ -f "$backup/docker-compose.yml" ] || echo "Missing compose: $backup"
    [ -f "$backup/previous_version" ] || echo "Missing version: $backup"
done

# 2. Test rollback procedure
# (Optional - test with staging environment first)

# 3. Clean old backups
/opt/coolify-auto-upgrade/coolify-upgrade.sh --cleanup-backups

# 4. Review and update configuration
nano /opt/coolify-auto-upgrade/configs/upgrade.conf

# 5. Update script
cd /opt/coolify-auto-upgrade
git pull origin main

# 6. Check for CI/CD status
# Visit: https://github.com/conhecendocontato/coolify-auto-upgrade/actions
```

## Incident Response

### Upgrade Failed

**Symptoms**: Upgrade process failed during execution

**Immediate Actions**:
```bash
# 1. Check logs
tail -100 /var/log/coolify-auto-upgrade.log

# 2. Check container status
docker ps -a | grep coolify

# 3. Check container logs
docker logs coolify --tail 100

# 4. Verify health status
docker inspect coolify --format='{{.State.Health.Status}}'
```

**Recovery Options**:

Option 1: Automatic rollback already triggered
- Verify rollback completed successfully
- Check health status

Option 2: Manual rollback
```bash
# List available backups
ls -lah /data/coolify-backups/

# Rollback to last known good state
/opt/coolify-auto-upgrade/coolify-upgrade.sh \
    --rollback /data/coolify-backups/LAST_GOOD_TIMESTAMP
```

### Health Check Timeout

**Symptoms**: Health check exceeded timeout period

**Diagnosis**:
```bash
# Check container status
docker ps -a | grep coolify

# Check container health
docker inspect coolify --format='{{.State.Health.Status}}'

# Check recent logs
docker logs coolify --tail 100

# Check system resources
free -h
df -h
```

**Solutions**:

1. Increase timeout in configuration:
```bash
HEALTH_CHECK_TIMEOUT=600  # Increase to 10 minutes
```

2. Check for resource constraints:
```bash
# Check available memory
free -h

# Check disk space
df -h

# Check Docker resources
docker system df
```

3. Manual verification:
```bash
# Test web interface manually
docker exec coolify curl -s http://localhost:8080/api/v1/health
```

### Container Won't Start

**Symptoms**: Container fails to start after upgrade

**Diagnosis**:
```bash
# Check container status
docker ps -a | grep coolify

# Check container logs
docker logs coolify

# Check compose file
cd /data/coolify/source
docker-compose config

# Validate compose syntax
docker-compose config >/dev/null
```

**Recovery**:
```bash
# Immediate rollback
/opt/coolify-auto-upgrade/coolify-upgrade.sh \
    --rollback /data/coolify-backups/LAST_GOOD_TIMESTAMP

# If rollback fails, manual restore:
cd /data/coolify/source
cp docker-compose.yml.bak docker-compose.yml
docker-compose down
docker-compose up -d
```

### Insufficient Disk Space

**Symptoms**: Backup or upgrade fails due to disk space

**Immediate Actions**:
```bash
# Check disk usage
df -h

# Find large files
du -h /data/coolify-backups | sort -h | tail -20

# Clean old backups manually
ls -t /data/coolify-backups/ | tail -n +6 | xargs -I {} rm -rf /data/coolify-backups/{}

# Clean Docker resources
docker system prune -a --volumes
```

**Prevention**:
```bash
# Adjust backup retention
BACKUP_RETENTION_DAYS=7  # Keep fewer backups

# Add disk space monitoring to cron
0 * * * * df /data | awk 'NR==2 && $5+0 > 80 { echo "Disk space warning: "$5 }'
```

## Performance Tuning

### Health Check Optimization

For slower systems:

```bash
# Increase timeout
HEALTH_CHECK_TIMEOUT=600

# Increase interval between checks
HEALTH_CHECK_INTERVAL=10

# Reduce max attempts for web interface
# (in health.sh verify_coolify_responding)
```

For faster systems:

```bash
# Decrease timeout
HEALTH_CHECK_TIMEOUT=120

# Decrease interval
HEALTH_CHECK_INTERVAL=3
```

### Backup Optimization

```bash
# Reduce retention for frequent upgrades
BACKUP_RETENTION_DAYS=7

# Increase for critical systems
BACKUP_RETENTION_DAYS=90

# Skip SSH key backup if not needed
# (comment out in backup.sh create_backup)
```

### Network Optimization

```bash
# Use specific Docker registry mirror
# (in docker.sh pull_latest_image)
COOLIFY_IMAGE_REGISTRY=mirror.example.com/coollabsio/coolify

# Increase pull timeout
DOCKER_PULL_TIMEOUT=600
```

## Capacity Planning

### Disk Space Requirements

Per backup:
- Compose file: ~1 KB
- .env file: ~1 KB
- SSH keys: ~10 KB (varies)
- Container state: ~1 KB
- **Total per backup**: ~15 KB

Recommendations:
- Minimum 5 GB free for operation
- 30-day retention: ~450 KB for backups
- Docker images: 500 MB - 2 GB per version
- **Total recommended**: 10 GB minimum

### Memory Requirements

- Minimum: 1 GB system RAM
- Recommended: 2 GB system RAM
- During upgrade: Additional 500 MB for Docker operations

### Network Requirements

- For image pull: ~500 MB - 2 GB transfer
- Minimum bandwidth: 10 Mbps
- Recommended: 100 Mbps

### Backup Retention Planning

Calculate based on:
- Upgrade frequency (weekly: 4/month, 52/year)
- Disk space available
- Recovery time objective (RTO)

Example:
```bash
# Weekly upgrades, 3-month retention
52 upgrades/year * 0.5 months = ~26 backups
26 * 15 KB = ~400 KB for backups
Plus Docker images: 26 * 1 GB = 26 GB

# With image cleanup (keep 3 recent):
3 GB for images + 400 KB for backups = ~3.5 GB
```

## Escalation Procedures

### Level 1: Automated Response

- Automatic rollback on failure
- Notification sent
- Logs collected

### Level 2: Manual Intervention

Required when:
- Automatic rollback fails
- Container won't start
- Persistent health issues

Actions:
- Review logs
- Manual rollback
- Container restart
- Configuration verification

### Level 3: Escalation

Required when:
- Multiple consecutive failures
- Data corruption suspected
- System unavailable > 1 hour

Actions:
- Engage senior admin
- Review full system state
- Consider full restore from backup
- Notify stakeholders
