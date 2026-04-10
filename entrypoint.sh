#!/usr/bin/env bash
set -euo pipefail

TARGET_LOAD="${TARGET_LOAD:-20}"
LOWER_LOAD_BOUND="${LOWER_LOAD_BOUND:-15}"
UPPER_LOAD_BOUND="${UPPER_LOAD_BOUND:-30}"
CHECK_INTERVAL="${CHECK_INTERVAL:-15}"
MIN_CPU_WORKERS="${MIN_CPU_WORKERS:-24}"
MAX_CPU_WORKERS="${MAX_CPU_WORKERS:-256}"
WORKER_STEP_MULTIPLIER="${WORKER_STEP_MULTIPLIER:-4}"
VM_WORKERS="${VM_WORKERS:-0}"
HDD_WORKERS="${HDD_WORKERS:-0}"
MATRIX_WORKERS="${MATRIX_WORKERS:-0}"

STRESS_PID=""

cleanup() {
  if [[ -n "${STRESS_PID}" ]] && kill -0 "${STRESS_PID}" 2>/dev/null; then
    kill -TERM "${STRESS_PID}" 2>/dev/null || true
    wait "${STRESS_PID}" 2>/dev/null || true
  fi
}

trap cleanup EXIT INT TERM

get_cpu_count() {
  nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1
}

get_arch() {
  uname -m 2>/dev/null || echo unknown
}

get_load1() {
  awk '{print $1}' /proc/loadavg
}

compute_workers() {
  local cpu_count load1 target lower_bound upper_bound min_workers max_workers step_multiplier workers
  cpu_count="$1"
  load1="$2"
  target="$3"
  lower_bound="$4"
  upper_bound="$5"
  min_workers="$6"
  max_workers="$7"
  step_multiplier="$8"

  workers="$(awk -v c="${cpu_count}" -v l="${load1}" -v t="${target}" -v low="${lower_bound}" -v high="${upper_bound}" -v minw="${min_workers}" -v maxw="${max_workers}" -v m="${step_multiplier}" '
    BEGIN {
      if (l < low) {
        delta = low - l;
        w = int((c * 2) + ((t - l) * m) + (delta * m) + 0.999);
      } else if (l > high) {
        delta = l - t;
        w = int((c * 2) - (delta * m) + 0.999);
      } else {
        w = int((c * 2) + ((t - l) * (m / 2.0)) + 0.999);
      }
      if (w < minw) {
        w = minw;
      }
      if (w > maxw) {
        w = maxw;
      }
      print w;
    }')"

  echo "${workers}"
}

start_stress() {
  local cpu_workers="$1"

  echo "Starting stress-ng: arch=$(get_arch) cpu_workers=${cpu_workers} vm=${VM_WORKERS} hdd=${HDD_WORKERS} matrix=${MATRIX_WORKERS}"

  stress-ng \
    --cpu "${cpu_workers}" \
    --vm "${VM_WORKERS}" \
    --hdd "${HDD_WORKERS}" \
    --matrix "${MATRIX_WORKERS}" \
    --metrics-brief \
    --times \
    --timeout 3650d &

  STRESS_PID=$!
}

restart_stress_if_needed() {
  local desired_workers="$1"
  local current_workers="$2"

  if [[ -z "${STRESS_PID}" ]] || ! kill -0 "${STRESS_PID}" 2>/dev/null; then
    start_stress "${desired_workers}"
    return
  fi

  if [[ "${desired_workers}" != "${current_workers}" ]]; then
    echo "Adjusting cpu workers: ${current_workers} -> ${desired_workers}"
    kill -TERM "${STRESS_PID}" 2>/dev/null || true
    wait "${STRESS_PID}" 2>/dev/null || true
    STRESS_PID=""
    start_stress "${desired_workers}"
  fi
}

main() {
  local cpu_count arch current_workers load1 desired_workers
  cpu_count="$(get_cpu_count)"
  arch="$(get_arch)"

  echo "Adaptive load controller started: arch=${arch} cpu_count=${cpu_count} target_load=${TARGET_LOAD} lower_bound=${LOWER_LOAD_BOUND} upper_bound=${UPPER_LOAD_BOUND}"

  current_workers=0

  while true; do
    load1="$(get_load1)"
    desired_workers="$(compute_workers "${cpu_count}" "${load1}" "${TARGET_LOAD}" "${LOWER_LOAD_BOUND}" "${UPPER_LOAD_BOUND}" "${MIN_CPU_WORKERS}" "${MAX_CPU_WORKERS}" "${WORKER_STEP_MULTIPLIER}")"

    echo "Observed load1=${load1}; desired cpu workers=${desired_workers}"
    restart_stress_if_needed "${desired_workers}" "${current_workers}"
    current_workers="${desired_workers}"
    sleep "${CHECK_INTERVAL}"
  done
}

main
