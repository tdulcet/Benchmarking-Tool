#!/bin/bash
set -e
export LC_ALL=C
unset FORCE_COLOR
cd "$(dirname "$0")/.."

# Bash reads TIMEFORMAT after running the command. Supply fixed measurements
# so the test doesn't depend on the host's speed or timer precision.
zero="TIMEFORMAT='0.000 0.000 0.000'"
one="TIMEFORMAT='1.000 0.250 0.250'"
two="TIMEFORMAT='2.000 0.500 0.500'"

benchmark() {
	if ! output=$("$BASH" time.sh -NS "$@" 2>&1) || [[ $output == *'division by zero'* ]]; then
		printf '%s\n' "$output" >&2
		exit 1
	fi
}

check() {
	if [[ $output != *"$1"* ]]; then
		printf 'Expected %s in:\n%s\n' "$1" "$output" >&2
		exit 1
	fi
}

benchmark "$zero" "$zero"
check 'N/A, 10 runs'
check 'Results might be inaccurate'
check 'Cannot compare'
[[ $output != *'faster than'* ]]

benchmark -u -r 2 "$one" "$zero"
check 'N/A, 2 runs'
check 'Cannot compare'
[[ $output != *'faster than'* ]]

benchmark -m 2 "$one" "$two"
check '50.0%, 3 runs'
check '2.000 ± 0.000 times (100.0%) faster than #2'
