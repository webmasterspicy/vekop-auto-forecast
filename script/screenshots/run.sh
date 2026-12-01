#!/bin/sh
# Re-seeds the development database and captures the documentation screenshots
# with Playwright (headless Chromium) in a container on the compose network.
# Requires `docker compose up` to be running.
set -e
cd "$(dirname "$0")/../.."
# Git Bash on Windows: keep container paths as they are and mount the Windows path.
export MSYS_NO_PATHCONV=1
HOST_DIR=$(pwd -W 2>/dev/null || pwd)

docker compose exec -T web bin/rails db:seed:replant
mkdir -p docs/screenshots

docker run --rm --network vekop-forecast_default \
  -v "$HOST_DIR:/work" -w /tmp \
  -e BASE_URL=http://web:3000 -e OUT=/work/docs/screenshots -e SAMPLES=/work/data/samples \
  mcr.microsoft.com/playwright:v1.49.1-noble \
  bash -c "npm init -y >/dev/null && npm install --silent playwright@1.49.1 && cp /work/script/screenshots/capture.js . && node capture.js"
