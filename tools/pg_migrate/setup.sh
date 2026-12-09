#!/bin/bash
set -eux

rm -rf project
pg_migrate init --source="$1" --target="$2" project
