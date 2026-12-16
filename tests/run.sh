#!/bin/sh
# shellcheck shell=dash
# Plain sh instead of bats: bats needs bash, and these should run in OpenWrt's
# own ash. The only dependency is jsonfilter, which OpenWrt ships.

cd "$(dirname "$0")/.." || exit 2
# shellcheck disable=SC2034  # used by test_*.sh
SH=${TEST_SH:-/bin/sh}
W=$(mktemp -d /tmp/roamtest.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT
pass=0 fail=0
eq() { # eq <name> <expected> <actual>
	if [ "$2" = "$3" ]; then pass=$((pass + 1)); else
		fail=$((fail + 1))
		printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
	fi
}
has() { # has <name> <needle> <text>
	case "$3" in *"$2"*) pass=$((pass + 1)) ;; *) fail=$((fail + 1)); printf 'FAIL %s: missing: %s\n' "$1" "$2" ;; esac
}
hasnt() {
	case "$3" in *"$2"*) fail=$((fail + 1)); printf 'FAIL %s: unexpected: %s\n' "$1" "$2" ;; *) pass=$((pass + 1)) ;; esac
}

. lib/decide.sh
. lib/collect.sh
for t in tests/test_*.sh; do
	# shellcheck source=/dev/null
	. "$t"
done
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
