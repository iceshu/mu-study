#!/usr/bin/env bash
# O3: unified Godot test entry.
# Usage:
#   tools/run_godot_tests.sh                  # all *.gd except exclude list
#   tools/run_godot_tests.sh bag_equip_verify playable_smoke.gd
#   tools/run_godot_tests.sh --include-excluded
#   tools/run_godot_tests.sh --list
#   tools/run_godot_tests.sh --results-file tools/godot_tests_results.tsv
#   tools/run_godot_tests.sh --resume         # skip tests already PASS in results file
#
# SceneTree scripts (.gd, extends SceneTree): godot --script res://tests/<name>.gd
# Region/Node verifies with sibling .tscn:     godot res://tests/<name>.tscn
# Never pass a .tscn path to --script.
#
# Results TSV (append-after-each-test for crash safety):
#   name\tstatus\texit_code\telapsed_sec
# status is PASS | FAIL | TIMEOUT

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_PATH="${ROOT}/client/godot"
TESTS_DIR="${GODOT_PATH}/tests"
EXCLUDE_FILE="${ROOT}/tools/godot_tests_exclude.txt"
RESULTS_FILE="${ROOT}/tools/godot_tests_results.tsv"
TIMEOUT_SEC="${GODOT_TEST_TIMEOUT:-120}"
INCLUDE_EXCLUDED=0
LIST_ONLY=0
RESUME=0
ARGS=()
EXCLUDES=()
EXCLUDE_REASONS=()
TESTS=()
PASS_LIST=()
FAIL_LIST=()
TIMEOUT_LIST=()
SKIPPED_PASS_LIST=()
PASSED_FROM_RESULTS=()
# Display mode: auto uses xvfb-run + gl_compatibility when available (needed for
# Viewport capture / get_image). Set GODOT_TEST_DISPLAY=headless to force --headless.
DISPLAY_MODE="${GODOT_TEST_DISPLAY:-auto}"

resolve_godot() {
	if [[ -n "${GODOT_BIN:-}" ]]; then
		if [[ ! -x "${GODOT_BIN}" ]]; then
			echo "ERROR: GODOT_BIN=${GODOT_BIN} is not executable" >&2
			exit 127
		fi
		echo "${GODOT_BIN}"
		return
	fi
	local candidate="${HOME}/workspace/tools/godot/godot"
	if [[ -x "${candidate}" ]]; then
		echo "${candidate}"
		return
	fi
	echo "ERROR: Godot binary not found. Set GODOT_BIN or install at ${candidate}" >&2
	exit 127
}

trim() {
	local s="$1"
	s="${s#"${s%%[![:space:]]*}"}"
	s="${s%"${s##*[![:space:]]}"}"
	printf '%s' "${s}"
}

load_excludes() {
	EXCLUDES=()
	EXCLUDE_REASONS=()
	[[ -f "${EXCLUDE_FILE}" ]] || return 0
	while IFS= read -r raw || [[ -n "${raw}" ]]; do
		local stripped base reason
		stripped="$(trim "${raw}")"
		[[ -z "${stripped}" || "${stripped}" == \#* ]] && continue
		if [[ "${stripped}" == *#* ]]; then
			base="$(trim "${stripped%%#*}")"
			reason="$(trim "${stripped#*#}")"
		else
			base="${stripped}"
			reason="excluded"
		fi
		[[ -z "${base}" ]] && continue
		base="$(basename "${base}")"
		[[ "${base}" != *.gd ]] && base="${base}.gd"
		EXCLUDES+=("${base}")
		EXCLUDE_REASONS+=("${base}|${reason}")
	done < "${EXCLUDE_FILE}"
}

is_excluded() {
	local name="$1" e
	for e in "${EXCLUDES[@]:-}"; do
		[[ "${e}" == "${name}" ]] && return 0
	done
	return 1
}

exclude_reason() {
	local name="$1" entry
	for entry in "${EXCLUDE_REASONS[@]:-}"; do
		if [[ "${entry%%|*}" == "${name}" ]]; then
			printf '%s\n' "${entry#*|}"
			return 0
		fi
	done
	printf 'excluded\n'
}

normalize_arg() {
	# Accept: bag_equip_verify | bag_equip_verify.gd | tests/... | res://tests/...
	local a="$1"
	a="${a#res://}"
	a="${a#tests/}"
	a="$(basename "${a}")"
	if [[ "${a}" == *.tscn || "${a}" == *.gd ]]; then
		printf '%s\n' "${a}"
	else
		printf '%s.gd\n' "${a}"
	fi
}

# Decide run mode for a .gd basename: scene if sibling .tscn exists, else script.
run_spec_for_gd() {
	local gd="$1"
	local stem="${gd%.gd}"
	if [[ -f "${TESTS_DIR}/${stem}.tscn" ]]; then
		printf 'scene|%s.tscn\n' "${stem}"
	else
		printf 'script|%s\n' "${gd}"
	fi
}

collect_default_tests() {
	local f base
	TESTS=()
	for f in "${TESTS_DIR}"/*.gd; do
		[[ -f "${f}" ]] || continue
		base="$(basename "${f}")"
		if [[ "${INCLUDE_EXCLUDED}" -eq 0 ]] && is_excluded "${base}"; then
			continue
		fi
		TESTS+=("${base}")
	done
	if [[ "${#TESTS[@]}" -eq 0 ]]; then
		echo "ERROR: no tests found under ${TESTS_DIR}" >&2
		exit 1
	fi
}

collect_named_tests() {
	local a n stem
	TESTS=()
	for a in "${ARGS[@]}"; do
		n="$(normalize_arg "${a}")"
		if [[ "${n}" == *.tscn ]]; then
			stem="${n%.tscn}"
			if [[ ! -f "${TESTS_DIR}/${n}" ]]; then
				echo "ERROR: missing ${TESTS_DIR}/${n}" >&2
				exit 1
			fi
			if [[ -f "${TESTS_DIR}/${stem}.gd" ]]; then
				TESTS+=("${stem}.gd")
			else
				TESTS+=("${n}")
			fi
		else
			if [[ ! -f "${TESTS_DIR}/${n}" ]]; then
				echo "ERROR: missing ${TESTS_DIR}/${n}" >&2
				exit 1
			fi
			TESTS+=("${n}")
		fi
	done
}

count_fail_lines() {
	local logf="$1" n
	# Assertion-style FAIL token (PASS/FAIL). Avoid matching engine "Failed to...".
	n="$(grep -Ece '(^|[^A-Za-z])FAIL([^A-Za-z]|$)' "${logf}" 2>/dev/null || true)"
	printf '%s\n' "${n:-0}"
}

# Timeout-only PASS gate: require an end-of-test summary line, not per-assertion
# "PASS: ..." / "PASS ..." tokens. Formats across client/godot/tests/*_verify.gd:
#   1) "<stem>: PASS" / "<stem>: PASS (...failures...)"  e.g. ui_redesign_verify: PASS
#   2) "<STEM_UP> PASS" / "<STEM_UP_SHORT> PASS"         e.g. TRADE_VERIFY PASS, WALK_SPEED PASS
# Tests that only emit assertion PASS lines never count as timeout-PASS (→ TIMEOUT).
has_pass_marker() {
	local logf="$1"
	local stem="${2:-}"
	local stem_up stem_up_short
	if [[ -z "${stem}" ]]; then
		return 1
	fi
	# Stems are [A-Za-z0-9_]+; no ERE metacharacters in practice.
	stem_up="$(printf '%s' "${stem}" | tr '[:lower:]' '[:upper:]')"
	stem_up_short="${stem_up%_VERIFY}"
	if grep -Eq "(^|[^A-Za-z0-9_])${stem}:[[:space:]]*PASS([^A-Za-z]|$)" "${logf}" 2>/dev/null; then
		return 0
	fi
	if grep -Eq "(^|[^A-Za-z0-9_])${stem_up}[[:space:]]+PASS([^A-Za-z]|$)" "${logf}" 2>/dev/null; then
		return 0
	fi
	if [[ "${stem_up_short}" != "${stem_up}" ]] \
		&& grep -Eq "(^|[^A-Za-z0-9_])${stem_up_short}[[:space:]]+PASS([^A-Za-z]|$)" "${logf}" 2>/dev/null; then
		return 0
	fi
	return 1
}

# Load stems that already have a PASS row in RESULTS_FILE (last matching row wins).
load_passed_from_results() {
	PASSED_FROM_RESULTS=()
	[[ -f "${RESULTS_FILE}" ]] || return 0
	local name
	while IFS= read -r name || [[ -n "${name}" ]]; do
		[[ -z "${name}" ]] && continue
		PASSED_FROM_RESULTS+=("${name}")
	done < <(awk -F '\t' '
		!/^#/ && NF >= 2 { last[$1] = $2 }
		END { for (n in last) if (last[n] == "PASS") print n }
	' "${RESULTS_FILE}")
}

already_passed() {
	local stem="$1" p
	for p in "${PASSED_FROM_RESULTS[@]:-}"; do
		[[ "${p}" == "${stem}" ]] && return 0
	done
	return 1
}

append_result() {
	local stem="$1" status="$2" exit_code="$3" elapsed="$4"
	mkdir -p "$(dirname "${RESULTS_FILE}")"
	if [[ ! -f "${RESULTS_FILE}" ]]; then
		printf '# name\tstatus\texit_code\telapsed_sec\n' >"${RESULTS_FILE}"
	fi
	printf '%s\t%s\t%s\t%s\n' "${stem}" "${status}" "${exit_code}" "${elapsed}" >>"${RESULTS_FILE}"
}

init_results_file() {
	mkdir -p "$(dirname "${RESULTS_FILE}")"
	if [[ "${RESUME}" -eq 1 ]]; then
		if [[ ! -f "${RESULTS_FILE}" ]]; then
			printf '# name\tstatus\texit_code\telapsed_sec\n' >"${RESULTS_FILE}"
		fi
		return 0
	fi
	# Fresh run: truncate so a crash mid-suite still leaves a clean partial log.
	printf '# name\tstatus\texit_code\telapsed_sec\n' >"${RESULTS_FILE}"
}

run_one() {
	local item="$1"
	local mode target stem cmd_display logf exit_code timed_out=0 fail_n=0 status reason
	local started_at ended_at elapsed
	local -a cmd

	if [[ "${item}" == *.tscn ]]; then
		mode="scene"
		target="${item}"
		stem="${item%.tscn}"
	else
		IFS='|' read -r mode target <<< "$(run_spec_for_gd "${item}")"
		stem="${item%.gd}"
	fi

	logf="${LOG_DIR}/${stem}.log"
	mkdir -p "${LOG_DIR}"

	local use_xvfb=0
	if [[ "${DISPLAY_MODE}" == "xvfb" ]]; then
		use_xvfb=1
	elif [[ "${DISPLAY_MODE}" == "auto" ]] && command -v xvfb-run >/dev/null 2>&1; then
		use_xvfb=1
	fi
	if [[ "${use_xvfb}" -eq 1 ]]; then
		# Match proven local recipe (item10): xvfb + gl_compatibility.
		# Pure --headless hangs on Viewport.get_image()/capture in several verifies.
		cmd=(xvfb-run -a "${GODOT}" --audio-driver Dummy --rendering-method gl_compatibility --path "${GODOT_PATH}")
	else
		cmd=("${GODOT}" --headless --audio-driver Dummy --path "${GODOT_PATH}")
	fi
	if [[ "${mode}" == "scene" ]]; then
		cmd+=("res://tests/${target}")
		cmd_display="res://tests/${target} (scene)"
	else
		cmd+=(--script "res://tests/${target}")
		cmd_display="--script res://tests/${target}"
	fi

	echo "=== RUN ${stem} [${mode}] ${cmd_display} display=$([[ ${use_xvfb} -eq 1 ]] && echo xvfb || echo headless) (timeout ${TIMEOUT_SEC}s) ==="

	started_at="$(date +%s)"
	if command -v timeout >/dev/null 2>&1; then
		timeout --signal=KILL "${TIMEOUT_SEC}" "${cmd[@]}" >"${logf}" 2>&1
		exit_code=$?
		if [[ "${exit_code}" -eq 124 || "${exit_code}" -eq 137 ]]; then
			timed_out=1
		fi
	else
		"${cmd[@]}" >"${logf}" 2>&1 &
		local pid=$! waited=0
		while kill -0 "${pid}" 2>/dev/null; do
			if [[ "${waited}" -ge "${TIMEOUT_SEC}" ]]; then
				kill -KILL "${pid}" 2>/dev/null || true
				wait "${pid}" 2>/dev/null || true
				timed_out=1
				exit_code=124
				break
			fi
			sleep 1
			waited=$((waited + 1))
		done
		if [[ "${timed_out}" -eq 0 ]]; then
			wait "${pid}"
			exit_code=$?
		fi
	fi
	ended_at="$(date +%s)"
	elapsed=$((ended_at - started_at))

	fail_n="$(count_fail_lines "${logf}")"

	# Timeout != automatic fail: inspect PASS/FAIL in the log first.
	if [[ "${timed_out}" -eq 1 ]]; then
		if [[ "${fail_n}" -gt 0 ]]; then
			status="FAIL"
			reason="timeout+FAIL_lines=${fail_n}"
		elif has_pass_marker "${logf}" "${stem}"; then
			status="PASS"
			reason="timeout_after_summary_PASS exit=${exit_code}"
		else
			status="TIMEOUT"
			reason="timeout_${TIMEOUT_SEC}s no_clear_PASS/FAIL exit=${exit_code}"
		fi
	else
		if [[ "${fail_n}" -gt 0 || "${exit_code}" -ne 0 ]]; then
			status="FAIL"
			reason="exit=${exit_code} FAIL_lines=${fail_n}"
		else
			status="PASS"
			reason="exit=0 FAIL_lines=0"
		fi
	fi

	# Crash-safe: flush one row immediately after each test.
	append_result "${stem}" "${status}" "${exit_code}" "${elapsed}"
	printf '%s\t%s\t%s\t%s\n' "${stem}" "${status}" "${reason}" "${mode}" >>"${SUMMARY_TSV}"
	echo "=== DONE ${stem}: ${status} (${reason}) elapsed=${elapsed}s ==="
	# Surface assertion FAIL lines in CI job logs (per-test files live under /tmp).
	if [[ "${fail_n}" -gt 0 ]]; then
		echo "=== FAIL lines (${stem}, ${fail_n}) ==="
		grep -E '(^|[^A-Za-z])FAIL([^A-Za-z]|$)' "${logf}" || true
	fi

	case "${status}" in
		PASS) PASS_LIST+=("${stem}") ;;
		FAIL) FAIL_LIST+=("${stem}") ;;
		TIMEOUT) TIMEOUT_LIST+=("${stem}") ;;
	esac
}

print_usage() {
	cat <<'EOF'
Usage: run_godot_tests.sh [options] [test...]

Options:
  --include-excluded       Also run tests listed in tools/godot_tests_exclude.txt
  --list                   Print the resolved test list and exit
  --list-excluded          Print the exclude list with reasons and exit
  --results-file <path>    Append-per-test results TSV (default: tools/godot_tests_results.tsv)
  --resume                 Skip tests that already have PASS in the results file;
                           re-run FAIL/TIMEOUT/missing. Appends new rows.
  -h, --help               Show this help

Environment:
  GODOT_BIN            Path to Godot binary (required if default path missing)
  GODOT_TEST_TIMEOUT   Per-test timeout seconds (default 120)
  GODOT_TEST_LOG_DIR   Directory for per-test logs (default /tmp/godot_tests_<pid>)
  GODOT_TEST_DISPLAY   auto|xvfb|headless (default auto: xvfb-run + gl_compatibility
                       when xvfb-run exists; else --headless)

Default Godot lookup: $GODOT_BIN, then $HOME/workspace/tools/godot/godot.

Results TSV columns: name, status (PASS|FAIL|TIMEOUT), exit_code, elapsed_sec
Each test appends one row as soon as it finishes (safe across restarts).
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--include-excluded) INCLUDE_EXCLUDED=1; shift ;;
		--list) LIST_ONLY=1; shift ;;
		--resume) RESUME=1; shift ;;
		--results-file)
			if [[ $# -lt 2 ]]; then
				echo "ERROR: --results-file requires a path" >&2
				exit 2
			fi
			RESULTS_FILE="$2"
			# Allow relative paths from CWD.
			if [[ "${RESULTS_FILE}" != /* ]]; then
				RESULTS_FILE="$(pwd)/${RESULTS_FILE}"
			fi
			shift 2
			;;
		--list-excluded)
			load_excludes
			echo "Exclude list (${EXCLUDE_FILE}):"
			for t in "${EXCLUDES[@]:-}"; do
				printf '  %s — %s\n' "${t}" "$(exclude_reason "${t}")"
			done
			exit 0
			;;
		-h|--help) print_usage; exit 0 ;;
		--) shift; ARGS+=("$@"); break ;;
		-*)
			echo "Unknown option: $1" >&2
			print_usage >&2
			exit 2
			;;
		*) ARGS+=("$1"); shift ;;
	esac
done

load_excludes
GODOT="$(resolve_godot)"

if [[ "${#ARGS[@]}" -gt 0 ]]; then
	collect_named_tests
else
	collect_default_tests
fi

if [[ "${LIST_ONLY}" -eq 1 ]]; then
	echo "Godot: ${GODOT}"
	echo "Tests (${#TESTS[@]}):"
	for t in "${TESTS[@]}"; do
		if [[ "${t}" == *.tscn ]]; then
			echo "  ${t} [scene]"
		else
			IFS='|' read -r mode target <<< "$(run_spec_for_gd "${t}")"
			echo "  ${t} [${mode} -> ${target}]"
		fi
	done
	if [[ "${INCLUDE_EXCLUDED}" -eq 0 && ${#EXCLUDES[@]} -gt 0 ]]; then
		echo "Excluded (${#EXCLUDES[@]}):"
		for t in "${EXCLUDES[@]}"; do
			printf '  %s — %s\n' "${t}" "$(exclude_reason "${t}")"
		done
	fi
	exit 0
fi

LOG_DIR="${GODOT_TEST_LOG_DIR:-/tmp/godot_tests_$$}"
SUMMARY_TSV="${LOG_DIR}/summary.tsv"
mkdir -p "${LOG_DIR}"
: >"${SUMMARY_TSV}"

if [[ "${RESUME}" -eq 1 ]]; then
	load_passed_from_results
fi
init_results_file

echo "Godot: ${GODOT}"
echo "Path:  ${GODOT_PATH}"
echo "Logs:  ${LOG_DIR}"
echo "Results: ${RESULTS_FILE}"
echo "Resume: ${RESUME}"
echo "Count: ${#TESTS[@]}  timeout=${TIMEOUT_SEC}s"
if [[ "${RESUME}" -eq 1 ]]; then
	echo "Prior PASS in results: ${#PASSED_FROM_RESULTS[@]}"
fi
echo

# A cold --import can take longer than the test timeout. Interrupted imports
# leave a valid class cache but only a subset of the GLBs loadable. Check both
# halves of the scene remap before running the rig/companion tests.
monster_imports_ready() {
	local model
	for model in "${GODOT_PATH}"/assets/models/monsters/*.glb; do
		[[ -s "$model.import" ]] || return 1
		compgen -G "${GODOT_PATH}/.godot/imported/${model##*/}-*.scn" >/dev/null || return 1
	done
}
for t in "${TESTS[@]}"; do
	case "${t%.gd}" in
		monster_models_verify|mount_verify|sprite_verify|cc0_props_verify)
			if ! monster_imports_ready; then
				echo 'Completing Godot imports before rig tests...'
				if ! "${GODOT}" --headless --rendering-method gl_compatibility --path "${GODOT_PATH}" --import >"${LOG_DIR}/import.log" 2>&1 || ! monster_imports_ready; then
					echo "Incomplete monster import; see ${LOG_DIR}/import.log" >&2
					exit 1
				fi
			fi
			break ;;
	esac
done

STARTED_AT="$(date +%s)"
for t in "${TESTS[@]}"; do
	stem="${t%.gd}"
	stem="${stem%.tscn}"
	if [[ "${RESUME}" -eq 1 ]] && already_passed "${stem}"; then
		echo "=== SKIP ${stem} (already PASS in results) ==="
		SKIPPED_PASS_LIST+=("${stem}")
		PASS_LIST+=("${stem}")
		continue
	fi
	run_one "${t}"
done
ENDED_AT="$(date +%s)"
ELAPSED=$((ENDED_AT - STARTED_AT))

echo
echo "======== SUMMARY ========"
echo "elapsed_sec=${ELAPSED}"
echo "pass=${#PASS_LIST[@]} fail=${#FAIL_LIST[@]} timeout=${#TIMEOUT_LIST[@]} total=${#TESTS[@]} skipped_pass=${#SKIPPED_PASS_LIST[@]}"
echo
echo "PASS (${#PASS_LIST[@]}):"
if [[ "${#PASS_LIST[@]}" -eq 0 ]]; then
	echo "  (none)"
else
	printf '  %s\n' "${PASS_LIST[@]}"
fi
echo
echo "FAIL (${#FAIL_LIST[@]}):"
if [[ "${#FAIL_LIST[@]}" -eq 0 ]]; then
	echo "  (none)"
else
	printf '  %s\n' "${FAIL_LIST[@]}"
fi
echo
echo "TIMEOUT (${#TIMEOUT_LIST[@]}):"
if [[ "${#TIMEOUT_LIST[@]}" -eq 0 ]]; then
	echo "  (none)"
else
	printf '  %s\n' "${TIMEOUT_LIST[@]}"
fi
if [[ "${#SKIPPED_PASS_LIST[@]}" -gt 0 ]]; then
	echo
	echo "SKIPPED (prior PASS) (${#SKIPPED_PASS_LIST[@]}):"
	printf '  %s\n' "${SKIPPED_PASS_LIST[@]}"
fi
echo
echo "Per-test TSV: ${SUMMARY_TSV}"
echo "Results file: ${RESULTS_FILE}"
echo "Exclude list: ${EXCLUDE_FILE}"

if [[ "${#FAIL_LIST[@]}" -gt 0 || "${#TIMEOUT_LIST[@]}" -gt 0 ]]; then
	exit 1
fi
exit 0
