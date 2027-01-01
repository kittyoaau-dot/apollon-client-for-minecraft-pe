#!/usr/bin/env bash
set -euo pipefail

VERSION="1.26.71.1"
ASSET="1.26.71.1_arm64.so.asm.7z"
URL="https://github.com/1503Dev/minecraft-ida-database/releases/download/${VERSION}/${ASSET}"
EXPECTED_SHA256="bc64b5bc21ca15e4aa6b9a490621d7dc2352eb2a8b70614ae76212a548faf8fa"
WORK_DIR="${RUNNER_TEMP:-/tmp}/apollon-windcharge-db"
ARCHIVE="${WORK_DIR}/${ASSET}"
EXTRACT_DIR="${WORK_DIR}/extracted"
REPORT="${GITHUB_WORKSPACE:-.}/windcharge-db-report.txt"

mkdir -p "${WORK_DIR}" "${EXTRACT_DIR}"
echo "Downloading official IDA assembly export for Minecraft ${VERSION} (ARM64)..."
curl --fail --location --retry 3 --retry-delay 2 "${URL}" --output "${ARCHIVE}"
echo "${EXPECTED_SHA256}  ${ARCHIVE}" | sha256sum --check
echo "Archive contents:"
7z l "${ARCHIVE}"
7z x -y "${ARCHIVE}" "-o${EXTRACT_DIR}" >/dev/null

{
  echo "Apollon WindCharge reverse-engineering report"
  echo "Target: Minecraft Bedrock ${VERSION}, Android ARM64"
  echo "Database: https://github.com/1503Dev/minecraft-ida-database/releases/tag/${VERSION}"
  echo "Archive SHA-256: ${EXPECTED_SHA256}"
  echo
  echo "Extracted files:"
  find "${EXTRACT_DIR}" -type f -printf '%p (%s bytes)\n' | head -200
  echo
  echo "Wind-charge and projectile symbol/string matches:"
  rg -n -i --no-heading --max-count 100 'wind.?charge|wind_charge|windcharge|breeze_wind|wind_burst' "${EXTRACT_DIR}" || true
  echo
  echo "Projectile collision and explosion candidates:"
  rg -n -i --no-heading --max-count 100 'Projectile.*(hit|collid|impact)|((hit|collid|impact).*(Projectile|projectile))|explode|knockback' "${EXTRACT_DIR}" || true
  echo
  echo "Player jump and input candidates:"
  rg -n -i --no-heading --max-count 100 'MobJump|jumpFromGround|startJump|isJumping|Jump.*(Input|input)|Input.*Jump|PlayerAuthInput' "${EXTRACT_DIR}" || true
} | tee "${REPORT}"

echo "Report written to ${REPORT}"
