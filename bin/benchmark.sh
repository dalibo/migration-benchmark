#!/bin/bash
# Run the whole benchmark: describe machine, source and target, run each
# tool several times, keep every run and aggregate everything in one JSON.
#
# Usage: bin/benchmark.sh
#
# Assumes bin/dataset.sh ran (results/dataset.json and
# results/source-fingerprint.txt exist) and compose services oracle and
# postgres are up. Starts from scratch: results/runs is removed, there is
# no resume.
#
# Runs are interleaved, to be fair: pass 1 runs every tool once, then pass 2,
# and so on, so that a drift of the machine (heat, disk cache) does not
# penalize a single tool. The tool order rotates at each pass, so that none
# is always first or last.
#
# Saves in results/:
#
#   machine.json, source.json, target.json   context, once
#   runs/<tool>/<n>/                         output of bin/run-tool.sh
#   runs/<tool>/<n>.log                      its log, with exit code in
#   runs/<tool>/<n>.exit                     <n>.exit
#   benchmark.json                           aggregate of all the above
#
# Aggregate:
#
#   { machine, source, target, dataset,
#     tools: { <tool>: { image, runs: [ { n, exit, setup, audit, migrate,
#                                         faithful } ] } } }
#
# Where image is the OCI labels of the tool image, and faithful tells
# whether the target fingerprint equals the source one, null if the run
# failed before. Exits with 1 if a run failed, after writing the aggregate.
#
# Environment:
#
#   MIGBENCH_RUNS   runs per tool, default 6.
#   MIGBENCH_TOOLS  space separated tools, default all of tools/.
set -euo pipefail
shopt -s inherit_errexit

cd "$(dirname "$0")/.."
here=bin
results=results
runs="${MIGBENCH_RUNS:-3}"

log() {
	printf '%s %s\n' "$(date +%T)" "$*" >&2
}

for file in "$results/dataset.json" "$results/source-fingerprint.txt"; do
	if ! [ -s "$file" ]; then
		echo "missing $file: run bin/dataset.sh first" >&2
		exit 2
	fi
done

if [ -n "${MIGBENCH_TOOLS-}" ]; then
	read -r -a tools <<<"$MIGBENCH_TOOLS"
else
	tools=()
	for dockerfile in tools/*/Dockerfile; do
		dir="${dockerfile%/Dockerfile}"
		tools+=("${dir#tools/}")
	done
fi
if [ ${#tools[@]} -eq 0 ]; then
	echo "no tool to run" >&2
	exit 2
fi

log "Describing machine, source and target."
"$here/machine.sh" >"$results/machine.json"
"$here/source.sh" >"$results/source.json"
"$here/target.sh" >"$results/target.json"

rm -rf "$results/runs"
failed=0
for ((n = 1; n <= runs; n++)); do
	# Rotate the tool order: pass 1 starts with the first tool, pass 2 with
	# the second, and so on.
	for ((i = 0; i < ${#tools[@]}; i++)); do
		tool="${tools[(i + n - 1) % ${#tools[@]}]}"
		dir="$results/runs/$tool/$n"
		mkdir -p "$results/runs/$tool"
		log "Run $n/$runs of $tool."
		status=0
		MIGBENCH_OUT="$dir" "$here/run-tool.sh" "$tool" \
			2> >(tee "$dir.log" >&2) || status=$?
		# Wait for tee, so that the log is complete.
		wait
		echo "$status" >"$dir.exit"
		if [ "$status" -ne 0 ]; then
			log "Run $n of $tool failed with exit code $status."
			failed=1
		fi
	done
done

# Print a JSON file, or null if it is missing or empty.
json_or_null() {
	if [ -s "$1" ]; then
		jq --compact-output . "$1"
	else
		echo null
	fi
}

log "Aggregating runs in benchmark.json."
for tool in "${tools[@]}"; do
	for ((n = 1; n <= runs; n++)); do
		dir="$results/runs/$tool/$n"
		if [ -f "$dir/fingerprint.diff" ] && ! [ -s "$dir/fingerprint.diff" ]; then
			faithful=true
		elif [ -f "$dir/fingerprint.diff" ]; then
			faithful=false
		else
			faithful=null
		fi
		jq --null-input --compact-output \
			--arg tool "$tool" --argjson n "$n" \
			--argjson exit "$(<"$dir.exit")" \
			--argjson image "$(json_or_null "$dir/tool.json")" \
			--argjson setup "$(json_or_null "$dir/setup.json")" \
			--argjson audit "$(json_or_null "$dir/audit.json")" \
			--argjson migrate "$(json_or_null "$dir/migrate.json")" \
			--argjson faithful "$faithful" \
			'{tool: $tool, n: $n, exit: $exit, image: $image, setup: $setup,
			  audit: $audit, migrate: $migrate, faithful: $faithful}'
	done
done | jq --slurp \
	--slurpfile machine "$results/machine.json" \
	--slurpfile source "$results/source.json" \
	--slurpfile target "$results/target.json" \
	--slurpfile dataset "$results/dataset.json" \
	'{
		machine: $machine[0],
		source: $source[0],
		target: $target[0],
		dataset: $dataset[0],
		tools: (
			group_by(.tool)
			| map({
				key: .[0].tool,
				value: {
					image: (map(.image) | map(select(. != null)) | first),
					runs: map(del(.tool, .image))
				}
			})
			| from_entries
		)
	}' >"$results/benchmark.json"

exit "$failed"
