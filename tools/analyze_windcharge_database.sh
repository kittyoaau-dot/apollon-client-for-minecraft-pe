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
  echo "Apollon focused WindCharge/jump report"
  echo "Target: Minecraft Bedrock ${VERSION}, Android ARM64"
  echo "Database: https://github.com/1503Dev/minecraft-ida-database/releases/tag/${VERSION}"
  echo "Archive SHA-256: ${EXPECTED_SHA256}"
  echo "ASM: ${ASM_FILE}"
  echo
  echo "Old 26.70 offset address occurrences in the 1.26.71.1 database:"
  rg -n -i --no-heading '6BEDA24|A772168|CDD8840|C937698|D6B0D68|6478734|CFA5130|9D8D7F0' "${ASM_FILE}" || true
  echo
  echo "Native jump component and local-player tick system excerpts:"
  sed -n \
    -e '21620730,21621080p' \
    -e '47419029,47419119p' \
    -e '47419459,47419549p' \
    -e '47421772,47423140p' \
    -e '47427196,47427286p' \
    -e '47438995,47439295p' \
    -e '47441566,47442267p' \
    -e '47452090,47452180p' \
    -e '47453761,47453851p' \
    -e '47467717,47467807p' \
    -e '47483656,47483746p' \
    -e '47565414,47565504p' \
    -e '47573714,47573804p' \
    -e '47648513,47648603p' \
    -e '47663691,47663781p' \
    -e '47677961,47678051p' \
    -e '47910300,47910390p' \
    -e '48184997,48185350p' \
    -e '48254528,48254618p' \
    -e '48271491,48271581p' \
    "${ASM_FILE}"
} | tee "${REPORT}"

echo "Report written to ${REPORT}"
