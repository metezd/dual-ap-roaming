# shellcheck shell=dash
# Decision logic. No side effects: reads no files, runs no commands.

is_int() {
	case "${1#-}" in '' | *[!0-9]*) return 1 ;; esac
}

is_dbm() {
	is_int "$1" && [ "$1" -lt 0 ] && [ "$1" -ge -110 ]
}

# decide <current> <age_s> <target> <age_s> <exempt 0|1> \
#        <kicks_last_hour> <s_since_last_kick|-> <trigger> <target_min>
#
# Both signals must be measured on the same side (the client). Comparing one
# measured by the AP with one measured by the client is meaningless.
# Reads from the environment: MARGIN MAX_AGE MAX_KICKS COOLDOWN
# Prints "<steer|stay|skip> <reason>"
decide() {
	local cur="$1" cur_age="$2" tgt="$3" tgt_age="$4" exempt="$5"
	local kicks="$6" since="$7" trigger="$8" tgt_min="$9"

	[ "$exempt" = 0 ] || { echo "skip exempt"; return; }
	is_dbm "$cur" || { echo "skip no-current-data"; return; }
	[ "$cur_age" -le "$MAX_AGE" ] || { echo "skip stale-current"; return; }
	[ "$cur" -le "$trigger" ] || { echo "stay signal-ok"; return; }
	is_dbm "$tgt" || { echo "skip no-target-data"; return; }
	[ "$tgt_age" -le "$MAX_AGE" ] || { echo "skip stale-target"; return; }
	[ "$tgt" -ge "$tgt_min" ] || { echo "stay target-weak"; return; }
	[ $((tgt - cur)) -ge "$MARGIN" ] || { echo "stay margin"; return; }
	[ "$kicks" -lt "$MAX_KICKS" ] || { echo "skip rate-limit"; return; }
	if [ "$since" != - ] && [ "$since" -lt "$COOLDOWN" ]; then
		echo "skip cooldown"
		return
	fi
	echo "steer better-target"
}
