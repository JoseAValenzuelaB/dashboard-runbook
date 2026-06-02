#!/usr/bin/env bash
# @name: Data Sync Pipeline
# @description: Syncs records in batches with retry logic and summary report
# @arg: batch-size|50|Number of records per batch
# @arg: max-batches|5|Maximum batches to process
# @env: SOURCE_DB|analytics|Source database name
# @env: DRY_RUN|false|Set to true to simulate without writing data

set -euo pipefail

BATCH_SIZE="${1:-50}"
MAX_BATCHES="${2:-5}"
SOURCE="${SOURCE_DB:-analytics}"
DRY_RUN="${DRY_RUN:-false}"

TOTAL_RECORDS=$((BATCH_SIZE * MAX_BATCHES))
SYNCED=0
FAILED=0

echo "[INFO] Starting data sync from $SOURCE"
echo "[INFO] Batch size: $BATCH_SIZE | Max batches: $MAX_BATCHES | Total: $TOTAL_RECORDS records"
echo "[INFO] Dry run: $DRY_RUN"
echo ""

for ((batch = 1; batch <= MAX_BATCHES; batch++)); do
  echo "[STEP] Processing batch $batch/$MAX_BATCHES"

  echo "[INFO] Fetching $BATCH_SIZE records from $SOURCE..."
  sleep 0.8

  if [[ "$batch" -eq 3 ]]; then
    echo "[WARN] Transient network error on batch $batch, retrying..." >&2
    sleep 0.5
    echo "[INFO] Retry succeeded for batch $batch"
  fi

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[INFO] [DRY RUN] Would write $BATCH_SIZE records"
  else
    echo "[INFO] Writing $BATCH_SIZE records to destination"
    sleep 0.5
  fi

  SYNCED=$((SYNCED + BATCH_SIZE))
  PCT=$((batch * 100 / MAX_BATCHES))
  echo "[INFO] Progress: $SYNCED/$TOTAL_RECORDS records (${PCT}%)"
  echo ""
done

echo "[INFO] Sync complete"
echo "[INFO] Summary: synced=$SYNCED failed=$FAILED source=$SOURCE"
