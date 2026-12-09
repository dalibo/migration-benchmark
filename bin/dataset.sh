#!/bin/bash
set -eu

DATASET="${1-bigcopy}"
mkdir -p "results"
docker compose exec -T oracle "/migbench/dataset/$DATASET/oracle-setup.sh" > "results/dataset.json"
jq . results/dataset.json >/dev/null # Validate file
docker compose exec -T oracle /migbench/bin/oracle-fingerprint.sh > "results/source-fingerprint.txt"
