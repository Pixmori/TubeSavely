#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "${SCRIPT_DIR}/.env" ]; then
  flutter build ipa --obfuscate --split-debug-info=./symbols/ "--dart-define-from-file=${SCRIPT_DIR}/.env"
else
  flutter build ipa --obfuscate --split-debug-info=./symbols/
fi