#!/bin/sh
# shellcheck shell=dash
# Roaming coordinator for a home network with two access points (dry run).
# Usage: roam.sh [-1] [-c /etc/roam/config]     (-1: run one cycle and exit)

DIR=$(cd "$(dirname "$0")" && pwd)
CONFIG=/etc/roam/config
ONCE=0
while getopts 1c: o; do
	case "$o" in
	1) ONCE=1 ;;
	c) CONFIG=$OPTARG ;;
	*) echo "usage: $0 [-1] [-c config]" >&2; exit 2 ;;
	esac
done

die() { echo "roam: $*" >&2; exit 2; }

# Defaults, overridden by the config.
DRY_RUN=1 INTERVAL=30 REPORT_WAIT=3 MEASURE_BELOW=0
MARGIN=10 MAX_AGE=60 MAX_KICKS=3 COOLDOWN=300
AP_HOST='' AP_PORT=22 AP_USER=root AP_KEY='' EXEMPT='' NETWORKS=''
STATE_DIR=/tmp/roam

case "$CONFIG" in */*) ;; *) CONFIG=./$CONFIG ;; esac # otherwise "." searches PATH
[ -r "$CONFIG" ] || die "cannot read config: $CONFIG (copy config.example)"
# shellcheck source=config.example
. "$CONFIG"
# shellcheck source=lib/decide.sh
. "$DIR/lib/decide.sh"
# shellcheck source=lib/collect.sh
. "$DIR/lib/collect.sh"
# shellcheck source=lib/act.sh
. "$DIR/lib/act.sh"

[ "$DRY_RUN" = 1 ] || die "this version only runs with DRY_RUN=1"
case "$AP_HOST" in '' | 192.0.2.*) die "AP_HOST is still the example value, edit the config" ;; esac
[ -n "$NETWORKS" ] || die "NETWORKS is empty"
command -v jsonfilter >/dev/null || die "jsonfilter not found"
EXEMPT=" $(lower "$EXEMPT" | tr '\n\t' '  ') "

umask 077
mkdir -p "$STATE_DIR" || die "cannot create STATE_DIR"
TMP=$(mktemp -d /tmp/roam.XXXXXX) || die "cannot create temp dir"
SUB=''
# shellcheck disable=SC2317,SC2329  # called by trap
cleanup() {
	[ -z "$SUB" ] || kill "$SUB" 2>/dev/null
	rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
REPORTS=$STATE_DIR/reports   # "time mac bssid dbm"
KICKS=$STATE_DIR/kicks       # "time mac"
touch "$REPORTS" "$KICKS"

log() { echo "$(date '+%Y-%m-%dT%H:%M:%S') $*"; }

is_exempt() {
	case "$EXEMPT" in *" $1 "*) echo 1 ;; *) echo 0 ;; esac
}

# last_report <mac> <bssid> <now> -> "dbm age" ("- 0" if none)
last_report() {
	awk -v m="$1" -v b="$2" -v n="$3" \
		'$2==m && $3==b {d=$4; t=$1} END {if (t) print d, n-t; else print "-", 0}' "$REPORTS"
}

# kick_stats <mac> <now> -> "count_last_hour s_since_last|-"
kick_stats() {
	awk -v m="$1" -v n="$2" \
		'$2==m && n-$1<3600 {c++} $2==m {t=$1} END {print c+0, (t ? n-t : "-")}' "$KICKS"
}

prune() {
	awk -v n="$1" 'n-$1<3600' "$REPORTS" >"$TMP/p" && cat "$TMP/p" >"$REPORTS"
	awk -v n="$1" 'n-$1<3600' "$KICKS" >"$TMP/p" && cat "$TMP/p" >"$KICKS"
}

run_router_side() {
	local net="$1" rif="$2" ap_bssid="$3" ap_op="$4" ap_ch="$5" trigger="$6" tmin="$7"
	local C='' O='' B='' mac sig rrm mode now cur cage tgt tage kicks since ex verdict why

	if ! ubus call "hostapd.$rif" get_status >"$TMP/status" 2>/dev/null ||
		! ubus call "hostapd.$rif" get_clients >"$TMP/clients.json" 2>/dev/null; then
		log "net=$net side=router error=ubus-failed"
		return
	fi
	eval "$(jsonfilter -i "$TMP/status" -e 'C=@.channel' -e 'O=@.op_class' -e 'B=@.bssid')"
	B=$(lower "$B")
	parse_router_clients "$TMP/clients.json" >"$TMP/clients"

	: >"$TMP/sub"
	ubus subscribe "hostapd.$rif" >"$TMP/sub" 2>/dev/null &
	SUB=$!
	sleep 1
	while read -r mac sig rrm; do
		[ "$(is_exempt "$mac")" = 0 ] || continue
		is_dbm "$sig" && [ "$sig" -lt "$MEASURE_BELOW" ] || continue
		mode=$(beacon_mode "$rrm")
		[ -n "$mode" ] || continue
		# The client measures both APs, so the two values are comparable.
		request_beacon "$rif" "$mac" "$mode" "$B" "$O" "$C"
		sleep 1
		request_beacon "$rif" "$mac" "$mode" "$ap_bssid" "$ap_op" "$ap_ch"
		sleep 1
	done <"$TMP/clients"
	sleep "$REPORT_WAIT"
	kill "$SUB" 2>/dev/null
	wait "$SUB" 2>/dev/null
	SUB=''

	now=$(date +%s)
	parse_reports <"$TMP/sub" | sed "s/^/$now /" >>"$REPORTS"

	while read -r mac sig rrm; do
		ex=$(is_exempt "$mac")
		read -r cur cage <<-X
			$(last_report "$mac" "$B" "$now")
		X
		read -r tgt tage <<-X
			$(last_report "$mac" "$ap_bssid" "$now")
		X
		read -r kicks since <<-X
			$(kick_stats "$mac" "$now")
		X
		read -r verdict why <<-X
			$(decide "$cur" "$cage" "$tgt" "$tage" "$ex" "$kicks" "$since" "$trigger" "$tmin")
		X
		if [ "$verdict" = steer ]; then
			verdict=$(act "$mac")
			# Counted in dry run too, so the limits behave as they would live.
			echo "$now $mac" >>"$KICKS"
		fi
		log "net=$net side=router mac=$mac ap_rx=$sig rrm=$rrm cur=$cur target=$tgt decision=$verdict reason=$why"
	done <"$TMP/clients"
}

run_ap_side() {
	local net="$1" aif="$2" mac sig
	ap_clients "$aif" >"$TMP/ap"
	while read -r mac sig; do
		log "net=$net side=ap mac=$mac ap_rx=$sig decision=observe"
	done <"$TMP/ap"
}

cycle() {
	local net rif aif bssid op ch trigger tmin extra
	prune "$(date +%s)"
	echo "$NETWORKS" | sed 's/#.*//' >"$TMP/nets"
	while read -r net rif aif bssid op ch trigger tmin extra <&3; do
		[ -n "$net" ] || continue
		bssid=$(lower "$bssid")
		case "$rif$aif" in *[!A-Za-z0-9._-]*) die "invalid interface name: $net" ;; esac
		if [ -n "$extra" ] || ! is_mac "$bssid" || ! is_int "$op" || ! is_int "$ch" ||
			! is_dbm "$trigger" || ! is_dbm "$tmin"; then
			die "bad NETWORKS line: $net"
		fi
		run_router_side "$net" "$rif" "$bssid" "$op" "$ch" "$trigger" "$tmin"
		run_ap_side "$net" "$aif"
	done 3<"$TMP/nets"
}

while :; do
	cycle
	[ "$ONCE" = 0 ] || break
	sleep "$INTERVAL"
done
