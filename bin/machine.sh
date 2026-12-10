#!/bin/bash
# Describe the current machine as JSON on stdout: CPU, memory, disk and
# kernel. Results of a benchmark only make sense with the hardware that
# produced them.
#
# Usage: bin/machine.sh > results/machine.json
#
# Disk is the one holding database data, that is Docker data, or else the
# project: model, whether it is encrypted, filesystem and SSD or not.
# Requires jq, lscpu, lsblk and df from util-linux and coreutils.
set -euo pipefail
shopt -s inherit_errexit

# Parsed output must not depend on the locale.
export LC_ALL=C

cd "$(dirname "$0")/.."

# Databases live in Docker volumes, else in the project.
path="$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || :)"
[ -e "$path" ] || path="$PWD"

read -r fstype source < <(df --output=fstype,source "$path" | tail -n 1)
# Stack of devices under the filesystem: partition, encryption, disk.
stack="$(lsblk --noheadings --inverse --list --output NAME,TYPE "$source")"
disk="$(awk '$2 == "disk" {print $1; exit}' <<<"$stack")"
encrypted=false
if awk '$2 == "crypt" {found = 1} END {exit !found}' <<<"$stack"; then
	encrypted=true
fi
model="$(lsblk --noheadings --nodeps --output MODEL "/dev/$disk" | sed 's/ *$//')"
rotational="$(lsblk --noheadings --nodeps --output ROTA "/dev/$disk" | tr -d ' ')"

lscpu_field() {
	lscpu | awk -F: -v key="$1" '$1 == key { sub(/^[ \t]+/, "", $2); print $2; exit }'
}

mem_total_kib="$(awk '$1 == "MemTotal:" {print $2}' /proc/meminfo)"

jq --null-input \
	--arg disk_model "$model" \
	--argjson encrypted "$encrypted" \
	--arg fstype "$fstype" \
	--arg rotational "$rotational" \
	--arg model "$(lscpu_field 'Model name')" \
	--arg arch "$(lscpu_field 'Architecture')" \
	--argjson threads "$(nproc --all)" \
	--argjson sockets "$(lscpu_field 'Socket(s)')" \
	--argjson cores_per_socket "$(lscpu_field 'Core(s) per socket')" \
	--arg max_mhz "$(lscpu_field 'CPU max MHz')" \
	--argjson mem "$mem_total_kib" \
	--arg kernel "$(uname --kernel-release)" \
	--arg version "$(uname --kernel-version)" \
	--arg os "$(. /etc/os-release && echo "${PRETTY_NAME:-}")" \
	'{
		cpu: {
			model: $model,
			architecture: $arch,
			sockets: $sockets,
			cores: ($sockets * $cores_per_socket),
			threads: $threads,
			max_mhz: (if $max_mhz == "" then null else ($max_mhz | tonumber) end)
		},
		memory_bytes: ($mem * 1024),
		disk: {model: $disk_model, encrypted: $encrypted, filesystem: $fstype, ssd: ($rotational == "0")},
		kernel: {release: $kernel, version: $version, os: $os}
	}'
