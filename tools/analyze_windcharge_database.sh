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
ASM_FILE=""

mkdir -p "${WORK_DIR}" "${EXTRACT_DIR}"
echo "Downloading official IDA assembly export for Minecraft ${VERSION} (ARM64)..."
curl --fail --location --retry 3 --retry-delay 2 "${URL}" --output "${ARCHIVE}"
echo "${EXPECTED_SHA256}  ${ARCHIVE}" | sha256sum --check
7z x -y "${ARCHIVE}" "-o${EXTRACT_DIR}" >/dev/null
ASM_FILE="$(find "${EXTRACT_DIR}" -type f -name '*.asm' | head -n 1)"
test -n "${ASM_FILE}"

{
  echo "Apollon WindCharge reverse-engineering report"
  echo "Target: Minecraft Bedrock ${VERSION}, Android ARM64"
  echo "Database: https://github.com/1503Dev/minecraft-ida-database/releases/tag/${VERSION}"
  echo "Archive SHA-256: ${EXPECTED_SHA256}"
  echo "Assembly file: ${ASM_FILE}"
  echo
  echo "Relevant strings and code references:"
  rg -n -i --no-heading --max-count 250 'wind.?charge|wind_charge|windcharge|breeze_wind|wind_burst|MobJump|jumpFromGround|startJump|isJumping|PlayerAuthInput|MobIsJumpingFlag|setIsJumping|LocalPlayer|normalTick|ClientInstance|getEntityTypeId|getRuntimeActorList|ExplodeSystem|ProjectileHit' "${ASM_FILE}" || true
  echo
  echo "Candidate function starts:"
  rg -n --no-filename '^sub_(F308840|C9FFD00|FD4119C|8178980|B8D5E94|CDD8840|C937698|D6B0D68|6478734|6BEDA24|A772168|D252018|D25BEBC)([[:space:]]|:|$)' "${ASM_FILE}" > "${WORK_DIR}/function-starts.txt" || true
  cat "${WORK_DIR}/function-starts.txt"
  echo
  echo "Focused disassembly excerpts:"
  awk -v starts_file="${WORK_DIR}/function-starts.txt" '
    BEGIN {
      n = split("47419029-47419119,47419459-47419549,47452090-47452180,47453761-47453851,47467717-47467807,47483656-47483746,47565414-47565504,47573714-47573804,47648513-47648603,47663691-47663781,47677961-47678051,47910300-47910390,48254528-48254618,48271491-48271581,53953058-53953148,54002328-54002418,54008091-54008181,54085158-54085248,47246280-47246420,48184990-48185130,56127925-56128060,75287600-75287740,79095840-79095980,79097050-79097200,80192280-80192480,95851590-95851790,47380060-47380395,47381590-47381880,47495260-47495480,59864040-59864220,59874920-59875120,59882690-59882900,59889580-59889840,28258290-28258420", ranges, ",")
      for (i = 1; i <= n; i++) {
        split(ranges[i], b, "-")
        lo = b[1]; hi = b[2]
        header[lo] = "ASM lines " lo "-" hi
        for (j = lo; j <= hi; j++) wanted[j] = 1
      }
      while ((getline line < starts_file) > 0) {
        split(line, a, ":")
        start_line = a[1]
        symbol = substr(line, index(line, ":") + 1)
        header[start_line] = "FUNCTION " symbol " @ line " start_line
        for (j = start_line; j < start_line + 350; j++) wanted[j] = 1
      }
      close(starts_file)
    }
    {
      if (wanted[NR]) {
        if (header[NR] != "") print "\\n===== " header[NR] " ====="
        print
      }
    }
  ' "${ASM_FILE}"
} | tee "${REPORT}"

echo "Report written to ${REPORT}"
