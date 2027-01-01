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
7z x -y "${ARCHIVE}" "-o${EXTRACT_DIR}" >/dev/null
ASM_FILE="$(find "${EXTRACT_DIR}" -type f -name '*.asm' | head -n 1)"
test -n "${ASM_FILE}"
{
  echo "Apollon WindCharge native jump-system report"
  echo "Target: Minecraft Bedrock ${VERSION}, Android ARM64"
  echo "Database: https://github.com/1503Dev/minecraft-ida-database/releases/tag/${VERSION}"
  echo "Archive SHA-256: ${EXPECTED_SHA256}"
  echo
  echo "Legacy offset references:"
  rg -n -i --no-heading '6BEDA24|A772168|CDD8840|C937698|D6B0D68|6478734|CFA5130|9D8D7F0' "${ASM_FILE}" || true
  echo
  echo "Candidate native jump-system function starts:"
  rg -n --no-filename '^sub_(11715BF4|1171BE44|7BF98F0|7D8F674|B703664|B703678|B703780|B72CF38|B728188|B728334|B728524|B71D8F4|B71DC8C|B71E22C|B71E45C|B70352C|B71DDE0|B7272A4|B7270DC|B718EC4|8188184|B729780|B727F68|C434B04|C449E74|C435484|B8D5E94)([[:space:]]|:|$)' "${ASM_FILE}" > "${WORK_DIR}/function-starts.txt" || true
  cat "${WORK_DIR}/function-starts.txt"
  echo
  echo "Function bodies:"
  awk -v starts_file="${WORK_DIR}/function-starts.txt" '
    BEGIN {
      while ((getline line < starts_file) > 0) {
        split(line, a, ":")
        start_line = a[1]
        symbol = substr(line, index(line, ":") + 1)
        header[start_line] = symbol
        for (j = start_line; j < start_line + 500; j++) wanted[j] = 1
        if (start_line + 850 > maxline) maxline = start_line + 500
      }
      close(starts_file)
    }
    {
      if (NR > maxline) exit
      if (wanted[NR]) {
        if (header[NR] != "") print "\\n===== " header[NR] " @ line " NR " ====="
        print
      }
    }
  ' "${ASM_FILE}"
} | tee "${REPORT}"
echo "Report written to ${REPORT}"
