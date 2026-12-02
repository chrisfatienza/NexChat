#!/bin/bash
set -euo pipefail
: "${TIZEN_CERT_PROFILE:?Set your owner certificate profile from Tizen Studio}"
cd "$(dirname "$0")/../tv/tizen"
tizen build-web -- .
tizen package -t wgt -s "$TIZEN_CERT_PROFILE" -- .buildResult
