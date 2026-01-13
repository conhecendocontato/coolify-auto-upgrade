# Contributing to Coolify Auto-Upgrade

First off, thank you for considering contributing to Coolify Auto-Upgrade! It's people like you that make Coolify Auto-Upgrade such a great tool.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [How Can I Contribute?](#how-can-i-contribute)
  - [Reporting Bugs](#reporting-bugs)
  - [Suggesting Enhancements](#suggesting-enhancements)
  - [Pull Requests](#pull-requests)
- [Development Setup](#development-setup)
- [Coding Standards](#coding-standards)
- [Commit Messages](#commit-messages)
- [Testing](#testing)

## Code of Conduct

This project and everyone participating in it is governed by the [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). By participating, you are expected to uphold this code. Please report unacceptable behavior to [the maintainers](mailto:security@example.com).

## How Can I Contribute?

### Reporting Bugs

Before creating bug reports, please check the existing issues to avoid duplicates. When you create a bug report, include as many details as possible:

**Use the Bug Report template** and include:

- **Clear title**: Summarize the issue
- **Version**: What version are you using? (run `./coolify-upgrade.sh --version`)
- **Steps to reproduce**: Include code, commands, or configuration
- **Expected behavior**: What did you expect to happen?
- **Actual behavior**: What actually happened?
- **Logs**: Paste relevant logs from `/var/log/coolify-auto-upgrade.log`
- **Environment**: OS, Docker version, bash version

### Suggesting Enhancements

Enhancement suggestions are tracked as GitHub issues. When creating an enhancement suggestion:

- **Use a clear title**: Summarize the enhancement
- **Provide a detailed description**: Explain the use case and why it would be useful
- **List examples**: Show how the feature would be used
- **Consider scope**: Keep suggestions focused and achievable

### Pull Requests

1. **Fork the repository** and create your branch from `main`
2. **Make your changes** following our coding standards
3. **Write tests** for new functionality
4. **Ensure all tests pass**: `shellspec`
5. **Run ShellCheck**: `shellcheck **/*.sh`
6. **Update documentation** if needed
7. **Commit your changes** with clear messages (see [Commit Messages](#commit-messages))
8. **Push to your fork** and submit a pull request

Your PR will be reviewed and we may provide feedback. Address all review comments before the PR can be merged.

## Development Setup

### Prerequisites

- **bash 4.0+**: Required for associative arrays and parameter expansion
- **Docker**: For testing container operations
- **ShellSpec**: For running tests
- **ShellCheck**: For static analysis

### Installation

```bash
# Clone your fork
git clone https://github.com/YOUR_USERNAME/coolify-auto-upgrade.git
cd coolify-auto-upgrade

# Install ShellSpec
curl -fsSL https://git.io/shellspec | sh -s 0.28.1

# Add ShellSpec to PATH
export PATH="$HOME/.local/lib/shellspec/bin:$PATH"

# Verify installation
shellspec --version
shellcheck --version
```

### Running Tests

```bash
# Run all tests
shellspec

# Run specific test file
shellspec tests/common_spec.sh

# Run with coverage
shellspec --coverage

# Run with documentation output
shellspec --format documentation
```

### Development Workflow

```bash
# Create a feature branch
git checkout -b feature/your-feature-name

# Make your changes
vim lib/your-file.sh

# Run tests
shellspec

# Run ShellCheck
shellcheck **/*.sh

# Commit your changes
git add .
git commit -m "feat: add your feature description"

# Push to your fork
git push origin feature/your-feature-name
```

## Coding Standards

### Shell Script Style

We follow these conventions for bash scripts:

1. **Shebang**: Always use `#!/usr/bin/env bash`
2. **Strict mode**: Always start with `set -euo pipefail`
3. **Functions**: Define functions before using them
4. **Comments**: Document functions with Args/Returns/Outputs
5. **Quotes**: Quote all variables: `"$var"` not `$var`
6. **No silent failures**: Avoid `2>/dev/null || true` - use proper if-then-else
7. **Error handling**: Check return codes and handle failures explicitly

### Example Function

```bash
# Create a backup of the specified directory
# Args: directory_path, backup_name
# Returns: 0 on success, 1 on failure
# Outputs: backup_directory_path
create_backup() {
    local dir="$1"
    local name="$2"

    # Validate inputs
    if [[ ! -d "$dir" ]]; then
        log_error "Directory not found: $dir"
        return 1
    fi

    # Create backup
    local backup_dir="/data/backups/$name"
    if ! mkdir -p "$backup_dir"; then
        log_error "Failed to create backup directory"
        return 1
    fi

    # Copy files safely
    if ! cp -r "$dir" "$backup_dir/"; then
        log_error "Failed to copy files"
        return 1
    fi

    echo "$backup_dir"
    return 0
}
```

### Variable Naming

- **Global constants**: UPPER_SNAKE_CASE
- **Environment variables**: UPPER_SNAKE_CASE
- **Local variables**: lower_snake_case
- **Private functions**: _function_name (leading underscore)

### Error Handling

```bash
# Good: Explicit error handling
if ! command_that_might_fail; then
    log_error "Command failed"
    return 1
fi

# Bad: Silent failure
command_that_might_fail 2>/dev/null || true

# Bad: Dangerous pattern
command_that_might_fail && echo "success" || echo "failed"
```

### Input Validation

Always validate inputs before processing:

```bash
# Use validation library functions
if ! validate_path "$user_path" "User path"; then
    return 1
fi

if ! validate_number "$timeout" "Timeout" 1 3600; then
    return 1
fi
```

### ShellCheck Compliance

All code must pass ShellCheck with zero warnings:

```bash
# Check all scripts
shellcheck **/*.sh

# Check specific file
shellcheck lib/common.sh

# Auto-fix some issues
shellcheck -f diff lib/common.sh | git apply
```

## Commit Messages

We follow [Conventional Commits](https://www.conventionalcommits.org/) specification:

### Format

```
<type>(<scope>): <description>

[optional body]

[optional footer]
```

### Types

- **feat**: A new feature
- **fix**: A bug fix
- **docs**: Documentation changes
- **style**: Code style changes (formatting, no logic change)
- **refactor**: Code refactoring
- **test**: Adding or updating tests
- **chore**: Build process, tooling, or dependency changes
- **perf**: Performance improvements
- **ci**: CI/CD changes

### Examples

```bash
feat(version): add support for Docker Hub registry
fix(backup): prevent symlink attacks in cleanup
docs(readme): add installation instructions for Alpine Linux
test(backup): add tests for verify_backup function
refactor(common): extract logging to separate functions
```

## Testing

### Writing Tests

Tests are written using ShellSpec BDD syntax:

```bash
Describe "create_backup()"
    Include lib/backup.sh

    Setup() {
        mkdir -p /tmp/test-source
        mkdir -p /tmp/test-backups
    }

    Cleanup() {
        rm -rf /tmp/test-source /tmp/test-backups
    }

    It "creates backup successfully"
        When call create_backup "/tmp/test-source" "test-backup"
        The status should equal 0
        The output should include "/tmp/test-backups"
    End

    It "fails for non-existent directory"
        When call create_backup "/nonexistent" "test"
        The status should not equal 0
    End
End
```

### Test Organization

- **Unit tests**: `tests/*_spec.sh` - Test individual functions
- **Integration tests**: `tests/integration/*_spec.sh` - Test workflows
- **Coverage goal**: > 80% for critical paths

### Running Specific Tests

```bash
# Run only backup tests
shellspec tests/backup_spec.sh

# Run tests matching pattern
shellspec --pattern "*backup*"

# Run with debug output
shellspec --debug
```

## Getting Help

If you need help:

1. Check the [documentation](docs/)
2. Search [existing issues](https://github.com/conhecendocontato/coolify-auto-upgrade/issues)
3. Ask in [GitHub Discussions](https://github.com/conhecendocontato/coolify-auto-upgrade/discussions)
4. Join our community chat (if available)

## Recognition

Contributors are recognized in:
- [CONTRIBUTORS.md](CONTRIBUTORS.md) - List of all contributors
- Release notes - For significant contributions
- Security Hall of Fame - For responsible disclosure

Thank you for contributing to Coolify Auto-Upgrade!
