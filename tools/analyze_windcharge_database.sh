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
  echo
  echo "Disassembly windows around WindCharge registration, burst, and jump/input references:"
  rg -n -C 45 --max-count 20 'aWindChargeProj|aWindchargeproj|aWindBurstOnHit|aWindBurst[[:space:]]|aPlayerauthinpu|aStartjump|aMobjumpsystem|aJumpfromground|aWindChargeBurs' "${EXTRACT_DIR}" || true
  echo
  ASM_FILE="$(find "${EXTRACT_DIR}" -type f -name '*.asm' | head -n 1)"
  echo "Focused function bodies (first 700 assembly lines each):"
  for symbol in sub_F308840 sub_C9FFD00 sub_FD4119C sub_B702DFC sub_B70302C sub_B703B4C sub_C8E2014 sub_F1872CC; do
    start="$(rg -n "^${symbol}[[:space:]]" "${ASM_FILE}" | head -n 1 | cut -d: -f1 || true)"
    if [[ -n "${start}" ]]; then
      end="$(rg -n "^; End of function ${symbol}" "${ASM_FILE}" | head -n 1 | cut -d: -f1 || true)"
      limit=$((start + 699))
      if [[ -n "${end}" && "${end}" -lt "${limit}" ]]; then limit="${end}"; fi
      echo
      echo "===== ${symbol} (ASM lines ${start}-${limit}) ====="
      sed -n "${start},${limit}p" "${ASM_FILE}"
    fi
  done
  echo
  echo "Direct WindCharge/jump code references with surrounding instructions:"
  rg -n -C 65 --max-count 30 'ADRL[[:space:]]+X[0-9]+, (aWindChargeProj|aWindchargeproj|aWindBurst|aMobjumpsystem|aJumpfromground|aPlayerauthinpu)' "${ASM_FILE}" || true
  echo
  echo "Wind burst component vtable/type references:"
  rg -n -C 40 --max-count 20 '13C88818|WindChargeProjectile|wind_burst_on_hit' "${ASM_FILE}" || true
} | tee "${REPORT}"

echo "Report written to ${REPORT}"
