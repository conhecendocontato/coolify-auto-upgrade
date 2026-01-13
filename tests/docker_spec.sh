#!/usr/bin/env bash
# ShellSpec tests for docker.sh library

Describe "docker.sh - Docker Operations"
    Include /opt/coolify-auto-upgrade/lib/docker.sh

    Setup() {
        export TEST_MODE=1
        export DRY_RUN=1
        export LOG_FILE="/tmp/test-docker.log"
        export COOLIFY_COMPOSE="/data/coolify/source/docker-compose.yml"
        export COOLIFY_DIR="/data/coolify/source"

        rm -f "$LOG_FILE"
    }

    Describe "pull_latest_image()"
        It "succeeds in dry run mode"
            When call pull_latest_image "4.0.0-beta.460"
            The status should equal 0
        End
    End

    Describe "update_compose_image()"
        It "succeeds in dry run mode"
            When call update_compose_image "4.0.0-beta.461"
            The status should equal 0
        End
    End

    Describe "restart_coolify()"
        It "succeeds in dry run mode"
            When call restart_coolify
            The status should equal 0
        End
    End

    Describe "stop_coolify()"
        It "succeeds in dry run mode"
            When call stop_coolify
            The status should equal 0
        End
    End

    Describe "cleanup_old_images()"
        It "succeeds in dry run mode"
            When call cleanup_old_images 3
            The status should equal 0
        End

        It "uses default keep count"
            When call cleanup_old_images
            The status should equal 0
        End
    End

    Describe "prune_docker_resources()"
        It "succeeds in dry run mode"
            When call prune_docker_resources
            The status should equal 0
        End
    End

    Describe "get_coolify_containers()"
        It "returns container list"
            When call get_coolify_containers
            The status should equal 0
        End
    End

    Describe "get_coolify_volumes()"
        It "returns volume list"
            When call get_coolify_volumes
            The status should equal 0
        End
    End
End
