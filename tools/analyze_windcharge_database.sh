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
  rg -n -i --no-heading --max-count 100 'MobJump|jumpFromGround|startJump|isJumping|Jump.*(Input|input)|Input.*Jump|PlayerAuthInput|MobIsJumpingFlag|setIsJumping' "${EXTRACT_DIR}" || true
  echo
  echo "Latest-build player tick and actor-access symbols:"
  rg -n -i --no-heading --max-count 100 'LocalPlayer|normalTick|ClientInstance|getEntityTypeId|getRuntimeActorList|ActorEntityAccess::addOrRemoveComponent|MobIsJumpingFlagComponent' "${EXTRACT_DIR}" || true
  echo
  echo "MobIsJumpingFlagComponent and NormalTick system call-site windows:"
  awk '
    BEGIN {
      split("47419029-47419119,47419459-47419549,47452090-47452180,47453761-47453851,47467717-47467807,47483656-47483746,47565414-47565504,47573714-47573804,47648513-47648603,47663691-47663781,47677961-47678051,47910300-47910390,48254528-48254618,48271491-48271581,53953058-53953148,54002328-54002418,54008091-54008181,54085158-54085248,47246280-47246420,48184990-48185130", r, ",")
      n = length(r)
      for (i = 1; i <= n; i++) {
        split(r[i], b, "-"); lo[i] = b[1]; hi[i] = b[2]
      }
    }
    {
      for (i = 1; i <= n; i++) if (NR >= lo[i] && NR <= hi[i]) {
        if (NR == lo[i]) print "\\n===== ASM lines " lo[i] "-" hi[i] " ====="
        print
      }
    }
  ' "${ASM_FILE}"
  echo
  echo "Disassembly windows around WindCharge registration, burst, and jump/input references:"
  rg -n -C 45 --max-count 20 'aWindChargeProj|aWindchargeproj|aWindBurstOnHit|aWindBurst[[:space:]]|aPlayerauthinpu|aStartjump|aMobjumpsystem|aJumpfromground|aWindChargeBurs' "${EXTRACT_DIR}" || true
  echo
  ASM_FILE="$(find "${EXTRACT_DIR}" -type f -name '*.asm' | head -n 1)"
  echo "Focused function bodies (first 700 assembly lines each):"
  for symbol in sub_F308840 sub_C9FFD00 sub_FD4119C sub_B702DFC sub_B70302C sub_B703D04 sub_B746818 sub_B72DD24 sub_B772AC0 sub_B725408 sub_B726170 sub_A772168 sub_6BEDA24 sub_CDD8840 sub_C937698 sub_D6B0D68 sub_6478734 sub_CFA5130 sub_D252018 sub_D25BEBC sub_C8E2014 sub_F1872CC sub_8178980 sub_B8D5E94; do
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
  echo
  echo "Exact PlayerAuthInput, projectile, and jump code windows:"
  for range in \
    56127925,56128060 \
    75287600,75287740 \
    79095840,79095980 \
    79097050,79097200 \
    80192280,80192480 \
    95851590,95851790 \
    47380060,47380395 \
    47381590,47381880 \
    47495260,47495480 \
    59864040,59864220 \
    59874920,59875120 \
    59882690,59882900 \
    59889580,59889840; do
      echo
      echo "===== ASM lines ${range} ====="
      sed -n "${range}p" "${ASM_FILE}"
  done
  echo
  echo "Additional jump-system callbacks:"
  for symbol in sub_B703D04 sub_B746818 sub_B725408 sub_B726170 sub_B747000; do
    start="$(rg -n "^${symbol}[[:space:]]" "${ASM_FILE}" | head -n 1 | cut -d: -f1 || true)"
    if [[ -n "${start}" ]]; then
      limit=$((start + 399))
      echo
      echo "===== ${symbol} (ASM lines ${start}-${limit}) ====="
      sed -n "${start},${limit}p" "${ASM_FILE}"
    fi
  done
} | tee "${REPORT}"

echo "Report written to ${REPORT}"
