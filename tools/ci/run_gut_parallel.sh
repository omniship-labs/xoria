#!/usr/bin/env bash
# Runs several GUT shards side by side on one runner, after one import.
#
#   run_gut_parallel.sh JOB JOBS PER_JOB
#
# The suite is split into JOBS * PER_JOB shards (tools/ci/shard_tests.py);
# this runner takes shards JOB*PER_JOB to JOB*PER_JOB+PER_JOB-1 and runs each
# in its own Godot process, at the same time. Each process gets its own
# user:// folder (XDG_DATA_HOME), and network tests share one shard, so the
# processes never touch each other's files or ports. Every shard's output is
# printed in full; the exit code is non-zero if any shard failed.
set -uo pipefail

job=$1 jobs=$2 per_job=$3
total=$((jobs * per_job))
tmp=$(mktemp -d)
pids=()
for i in $(seq 0 $((per_job - 1))); do
  shard=$((job * per_job + i))
  scripts=$(python3 tools/ci/shard_tests.py "$shard" "$total")
  mkdir -p "$tmp/data$i"
  XDG_DATA_HOME="$tmp/data$i" godot --headless --path . -s addons/gut/gut_cmdln.gd \
    -gconfig= -gtest="$scripts" -gexit > "$tmp/shard$i.log" 2>&1 &
  pids+=($!)
done

status=0
for i in "${!pids[@]}"; do
  if wait "${pids[$i]}"; then result=passed; else result=FAILED; status=1; fi
  echo "::group::Shard $((job * per_job + i)) of $total: $result"
  cat "$tmp/shard$i.log"
  echo "::endgroup::"
  [ "$result" = FAILED ] && echo "::error::GUT shard $((job * per_job + i)) of $total failed (log above)"
done
exit $status
