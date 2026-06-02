#!/usr/bin/env bash
# @name: Deploy Application
# @description: Simulates a multi-stage deployment with validation and rollback checks
# @arg: target|staging|Deployment target (staging or production)
# @env: DEPLOY_VERSION|1.0.0|Version tag to deploy
# @env: DEPLOY_REGION|us-east-1|AWS region for deployment

set -euo pipefail

TARGET="${1:-staging}"
VERSION="${DEPLOY_VERSION:-1.0.0}"
REGION="${DEPLOY_REGION:-us-east-1}"

log() { echo "[INFO] $*"; }
warn() { echo "[WARN] $*" >&2; }
step() { echo "[STEP] $*"; }

if [[ "$TARGET" != "staging" && "$TARGET" != "production" ]]; then
  echo "[ERROR] Invalid target: $TARGET (use staging or production)" >&2
  exit 1
fi

log "Deploying version $VERSION to $TARGET in $REGION"
step "1/5 Validating configuration"
sleep 1

if [[ "$TARGET" == "production" && "$VERSION" == "0.0.0" ]]; then
  warn "Production deploy with version 0.0.0 is not recommended"
fi

step "2/5 Building artifacts"
for pct in 20 40 60 80 100; do
  log "Build progress: ${pct}%"
  sleep 0.5
done

step "3/5 Running pre-deploy checks"
sleep 1
log "Health checks passed"

step "4/5 Deploying to $TARGET"
sleep 1
log "Rolling update in progress..."
sleep 1

step "5/5 Verifying deployment"
sleep 1
log "Deployment successful: $TARGET @ $VERSION"
