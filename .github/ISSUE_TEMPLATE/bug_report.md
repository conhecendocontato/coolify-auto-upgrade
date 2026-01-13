---
name: Bug report
description: File a bug report to help us improve Coolify Auto-Upgrade
title: '[BUG] '
labels: ['bug', 'triage']
assignees: []
body:
  - type: markdown
    attributes:
      value: |
        Thanks for filing a bug report! Please fill out the information below to help us investigate and fix the issue.

  - type: input
    id: version
    attributes:
      label: Coolify Auto-Upgrade Version
      description: What version are you using? (Run `./coolify-upgrade.sh --version` if available, or check git tag)
      placeholder: e.g., 1.1.0
    validations:
      required: true

  - type: input
    id: coolify-version
    attributes:
      label: Coolify Version
      description: What version of Coolify are you running?
      placeholder: e.g., 4.0.0-beta.460
    validations:
      required: true

  - type: textarea
    id: description
    attributes:
      label: Bug Description
      description: What happened? Please provide a clear and concise description of the bug.
      placeholder: A clear and concise description of what the bug is.
    validations:
      required: true

  - type: textarea
    id: expected
    attributes:
      label: Expected Behavior
      description: What did you expect to happen?
      placeholder: Describe what you expected to happen instead.
    validations:
      required: true

  - type: textarea
    id: reproduction
    attributes:
      label: Steps to Reproduce
      description: Steps to reproduce the behavior
      placeholder: |
        1. Run command '...'
        2. Click on '....'
        3. Scroll down to '....'
        4. See error
    validations:
      required: true

  - type: textarea
    id: logs
    attributes:
      label: Relevant Logs
      description: Paste relevant log output from `/var/log/coolify-auto-upgrade.log` or your terminal
      render: shell
    validations:
      required: false

  - type: input
    id: os
    attributes:
      label: Operating System
      description: What OS are you running?
      placeholder: e.g., Ubuntu 22.04 LTS, Debian 12, AlmaLinux 9
    validations:
      required: true

  - type: input
    id: docker-version
    attributes:
      label: Docker Version
      description: What version of Docker are you running? (Run `docker --version`)
      placeholder: e.g., Docker 24.0.7, build afdd53b
    validations:
      required: true

  - type: input
    id: bash-version
    attributes:
      label: Bash Version
      description: What version of bash are you running? (Run `bash --version`)
      placeholder: e.g., GNU bash 5.1.16
    validations:
      required: true

  - type: textarea
    id: config
    attributes:
      label: Configuration
      description: Paste relevant configuration (with sensitive information removed)
      render: bash
      placeholder: |
        # From /opt/coolify-auto-upgrade/configs/upgrade.conf
        HEALTH_CHECK_TIMEOUT=300
        ...
    validations:
      required: false

  - type: textarea
    id: screenshots
    attributes:
      label: Screenshots
      description: If applicable, add screenshots to help explain your problem.
    validations:
      required: false

  - type: textarea
    id: additional-context
    attributes:
      label: Additional Context
      description: Add any other context about the problem here.
    validations:
      required: false

  - type: checkboxes
    id: terms
    attributes:
      label: Verification
      description: Please confirm the following
      options:
        - label: I have searched for existing issues that report the same problem
          required: true
        - label: I have checked the troubleshooting guide in the documentation
          required: false
