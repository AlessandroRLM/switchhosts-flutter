#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
FLUTTER_APP_DIR="${REPO_ROOT}/flutter_app"
FLUTTER_BIN="${FLUTTER_BIN:-/home/alopez/development/flutter/bin/flutter}"
BUNDLE_DIR="${FLUTTER_APP_DIR}/build/linux/x64/release/bundle"
APP_BIN="${BUNDLE_DIR}/switchhosts_flutter"
EVIDENCE_ROOT="${REPO_ROOT}/port/evidence"

usage() {
  cat <<'EOF'
Usage:
  control-switchhosts.sh launch  --run-id <id>
  control-switchhosts.sh doctor  --run-id <id>
  control-switchhosts.sh metrics --run-id <id>
  control-switchhosts.sh drive   --run-id <id> --feature <app-shell>
  control-switchhosts.sh cleanup --run-id <id>
EOF
}

if [[ $# -lt 1 ]]; then
  usage >&2
  exit 2
fi

CMD="$1"
shift

RUN_ID=""
FEATURE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-id)
      RUN_ID="$2"
      shift 2
      ;;
    --feature)
      FEATURE="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "${RUN_ID}" ]]; then
  echo "Missing required --run-id <id>" >&2
  exit 2
fi

RUN_DIR="/tmp/swh-verify-${RUN_ID}"
STATE_FILE="${RUN_DIR}/instance.env"
EVIDENCE_DIR="${EVIDENCE_ROOT}/${RUN_ID}"

read_smaps_kb() {
  local pid="$1"
  local field="$2"
  awk -v f="${field}:" '$1 == f { print $2 }' "/proc/${pid}/smaps_rollup" 2>/dev/null || echo "0"
}

cmd_launch() {
  if [[ -f "${STATE_FILE}" ]]; then
    # shellcheck source=/dev/null
    source "${STATE_FILE}"
    if [[ -n "${APP_PID:-}" ]] && kill -0 "${APP_PID}" 2>/dev/null; then
      echo "Run ${RUN_ID} already running with PID ${APP_PID}; refusing double launch." >&2
      exit 1
    fi
  fi

  if [[ ! -x "${APP_BIN}" ]]; then
    echo "Release binary missing at ${APP_BIN}. Building Linux release bundle..."
    (cd "${FLUTTER_APP_DIR}" && "${FLUTTER_BIN}" build linux --release)
  fi

  mkdir -p "${RUN_DIR}/data" "${EVIDENCE_DIR}"
  local temp_hosts="${RUN_DIR}/system_hosts"
  printf '127.0.0.1 localhost\n' > "${temp_hosts}"
  local app_log="${RUN_DIR}/app.log"

  SWITCHHOSTS_DATA_DIR="${RUN_DIR}/data" \
  SWITCHHOSTS_SYSTEM_HOSTS_PATH="${temp_hosts}" \
  nohup "${APP_BIN}" >"${app_log}" 2>&1 </dev/null &
  local pid=$!

  cat > "${STATE_FILE}" <<EOF
RUN_ID="${RUN_ID}"
APP_PID="${pid}"
APP_BIN="${APP_BIN}"
DATA_DIR="${RUN_DIR}/data"
SYSTEM_HOSTS_PATH="${temp_hosts}"
APP_LOG="${app_log}"
EVIDENCE_DIR="${EVIDENCE_DIR}"
EOF

  local attempts=0
  while (( attempts < 30 )); do
    if ! kill -0 "${pid}" 2>/dev/null; then
      echo "App process ${pid} exited prematurely. Log:" >&2
      cat "${app_log}" >&2 || true
      exit 1
    fi
    if [[ -r "/proc/${pid}/smaps_rollup" ]]; then
      if command -v hyprctl >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        if hyprctl clients -j 2>/dev/null | grep -q "\"pid\": ${pid}"; then
          echo "READY run_id=${RUN_ID} pid=${pid} window=mapped data_dir=${RUN_DIR}/data"
          return 0
        fi
      else
        sleep 1
        echo "READY run_id=${RUN_ID} pid=${pid} window=unverified-compositor data_dir=${RUN_DIR}/data"
        return 0
      fi
    fi
    sleep 0.2
    attempts=$((attempts + 1))
  done

  if kill -0 "${pid}" 2>/dev/null; then
    echo "READY run_id=${RUN_ID} pid=${pid} window=process-alive data_dir=${RUN_DIR}/data"
    return 0
  fi

  echo "Launch timed out for run ${RUN_ID}" >&2
  exit 1
}

cmd_doctor() {
  if [[ ! -f "${STATE_FILE}" ]]; then
    echo "DOCTOR FAIL: no state file at ${STATE_FILE}" >&2
    exit 1
  fi
  # shellcheck source=/dev/null
  source "${STATE_FILE}"

  if ! kill -0 "${APP_PID}" 2>/dev/null; then
    echo "DOCTOR FAIL: PID ${APP_PID} is not running" >&2
    exit 1
  fi

  local actual_exe
  actual_exe="$(readlink -f "/proc/${APP_PID}/exe")"
  local expected_exe
  expected_exe="$(readlink -f "${APP_BIN}")"
  if [[ "${actual_exe}" != "${expected_exe}" ]]; then
    echo "DOCTOR FAIL: PID ${APP_PID} exe mismatch (${actual_exe} != ${expected_exe})" >&2
    exit 1
  fi

  if [[ ! -d "${DATA_DIR}" || ! -f "${SYSTEM_HOSTS_PATH}" ]]; then
    echo "DOCTOR FAIL: isolated data dir or temp hosts missing" >&2
    exit 1
  fi

  local pss_kb rss_kb window_status="unknown"
  pss_kb="$(read_smaps_kb "${APP_PID}" "Pss")"
  rss_kb="$(read_smaps_kb "${APP_PID}" "Rss")"
  if command -v hyprctl >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    if hyprctl clients -j 2>/dev/null | grep -q "\"pid\": ${APP_PID}"; then
      window_status="mapped"
    else
      window_status="not-mapped"
    fi
  fi

  echo "DOCTOR OK run_id=${RUN_ID} pid=${APP_PID} exe=${actual_exe} window=${window_status} pss_kb=${pss_kb} rss_kb=${rss_kb} data_dir=${DATA_DIR}"
}

cmd_metrics() {
  if [[ ! -f "${STATE_FILE}" ]]; then
    echo "METRICS FAIL: no state file at ${STATE_FILE}" >&2
    exit 1
  fi
  # shellcheck source=/dev/null
  source "${STATE_FILE}"

  if ! kill -0 "${APP_PID}" 2>/dev/null; then
    echo "METRICS FAIL: PID ${APP_PID} is not running" >&2
    exit 1
  fi

  mkdir -p "${EVIDENCE_DIR}"
  local pss_kb rss_kb private_dirty_kb bundle_kb
  pss_kb="$(read_smaps_kb "${APP_PID}" "Pss")"
  rss_kb="$(read_smaps_kb "${APP_PID}" "Rss")"
  private_dirty_kb="$(read_smaps_kb "${APP_PID}" "Private_Dirty")"
  bundle_kb="$(du -sk "${BUNDLE_DIR}" | awk '{ print $1 }')"

  local out_json="${EVIDENCE_DIR}/metrics.json"
  cat > "${out_json}" <<EOF
{
  "run_id": "${RUN_ID}",
  "pid": ${APP_PID},
  "binary": "${APP_BIN}",
  "pss_kb": ${pss_kb},
  "rss_kb": ${rss_kb},
  "private_dirty_kb": ${private_dirty_kb},
  "bundle_kb": ${bundle_kb}
}
EOF
  echo "METRICS OK -> ${out_json}"
}

cmd_drive() {
  if [[ -z "${FEATURE}" ]]; then
    echo "Missing required --feature <name>" >&2
    exit 2
  fi

  mkdir -p "${EVIDENCE_DIR}/${FEATURE}"
  local test_file=""
  case "${FEATURE}" in
    app-shell)
      test_file="integration_test/verify_shell_test.dart"
      ;;
    local-hosts)
      test_file="integration_test/verify_local_hosts_test.dart"
      ;;
    groups-and-folders)
      test_file="integration_test/verify_groups_and_find_test.dart"
      ;;
    http-api-and-tray)
      test_file="integration_test/verify_http_api_and_prefs_test.dart"
      ;;
    *)
      echo "Unknown or unimplemented feature journey: ${FEATURE}" >&2
      exit 1
      ;;
  esac

  local drive_dir="${RUN_DIR}/drive-${FEATURE}"
  mkdir -p "${drive_dir}/data"
  local drive_hosts="${drive_dir}/system_hosts"
  printf '127.0.0.1 localhost\n' > "${drive_hosts}"

  local shot_path="${EVIDENCE_DIR}/${FEATURE}/screen.png"
  local log_path="${EVIDENCE_DIR}/${FEATURE}/drive.log"

  (
    cd "${FLUTTER_APP_DIR}" && \
    SWITCHHOSTS_DATA_DIR="${drive_dir}/data" \
    SWITCHHOSTS_SYSTEM_HOSTS_PATH="${drive_hosts}" \
    "${FLUTTER_BIN}" test -d linux "${test_file}" \
      --dart-define="VERIFY_SCREENSHOT_PATH=${shot_path}"
  ) 2>&1 | tee "${log_path}"

  if [[ ! -s "${shot_path}" ]]; then
    echo "DRIVE FAIL: expected screenshot missing at ${shot_path}" >&2
    exit 1
  fi

  echo "DRIVE OK feature=${FEATURE} screenshot=${shot_path} log=${log_path}"
}

cmd_cleanup() {
  if [[ -f "${STATE_FILE}" ]]; then
    # shellcheck source=/dev/null
    source "${STATE_FILE}"
    if [[ -n "${APP_PID:-}" ]] && kill -0 "${APP_PID}" 2>/dev/null; then
      kill "${APP_PID}" 2>/dev/null || true
      local tries=0
      while kill -0 "${APP_PID}" 2>/dev/null && (( tries < 20 )); do
        sleep 0.1
        tries=$((tries + 1))
      done
      if kill -0 "${APP_PID}" 2>/dev/null; then
        kill -9 "${APP_PID}" 2>/dev/null || true
      fi
    fi
  fi

  rm -rf "${RUN_DIR}"
  echo "CLEANUP OK run_id=${RUN_ID} evidence_preserved=${EVIDENCE_DIR}"
}

case "${CMD}" in
  launch) cmd_launch ;;
  doctor) cmd_doctor ;;
  metrics) cmd_metrics ;;
  drive) cmd_drive ;;
  cleanup) cmd_cleanup ;;
  *)
    echo "Unknown command: ${CMD}" >&2
    usage >&2
    exit 2
    ;;
esac
