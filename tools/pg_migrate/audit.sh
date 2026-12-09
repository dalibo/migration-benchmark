#!/bin/bash

set -eu

/usr/bin/time \
    --format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
    --output /dev/fd/1 \
    pg_migrate -C project inspect --refresh
