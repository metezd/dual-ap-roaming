# shellcheck shell=dash
# Parses device output and requests measurements. Needs is_int from decide.sh.

lower() { printf '%s\n' "$1" | tr 'A-F' 'a-f'; }

is_mac() {
	case "$1" in
	[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]) return 0 ;;
	esac
	return 1
}

# RCPI to dBm (IEEE 802.11: RCPI = 2 * (dBm + 110); above 220 is invalid)
rcpi_to_dbm() {
	is_int "$1" && [ "$1" -gt 0 ] && [ "$1" -lt 220 ] || return 1
	echo $(($1 / 2 - 110))
}

# Measurement mode from the first RRM capability byte: 0 passive, 1 active,
# 2 table. Prints nothing if the client does not support beacon reports.
beacon_mode() {
	is_int "$1" || return 0
	if [ $(($1 & 16)) -ne 0 ]; then echo 0
	elif [ $(($1 & 32)) -ne 0 ]; then echo 1
	elif [ $(($1 & 64)) -ne 0 ]; then echo 2
	fi
}

# hostapd get_clients JSON file -> "mac ap_signal rrm_first_byte"
parse_router_clients() {
	local file="$1" K='' mac sig rrm
	eval "$(jsonfilter -i "$file" -e 'K=$.clients' 2>/dev/null)"
	for mac in $K; do
		is_mac "$mac" || continue
		sig=$(jsonfilter -i "$file" -e "\$.clients[\"$mac\"].signal" 2>/dev/null)
		rrm=$(jsonfilter -i "$file" -e "\$.clients[\"$mac\"].rrm[0]" 2>/dev/null)
		echo "$mac ${sig:--} ${rrm:-0}"
	done
}

# "ubus subscribe" lines (stdin) -> "mac bssid dbm"
parse_reports() {
	local line A B R dbm
	while IFS= read -r line; do
		case "$line" in *'"beacon-report"'*) ;; *) continue ;; esac
		A='' B='' R=''
		eval "$(jsonfilter -s "$line" \
			-e 'A=@["beacon-report"].address' \
			-e 'B=@["beacon-report"].bssid' \
			-e 'R=@["beacon-report"].rcpi' 2>/dev/null)"
		A=$(lower "$A") B=$(lower "$B")
		if is_mac "$A" && is_mac "$B" && dbm=$(rcpi_to_dbm "$R"); then
			echo "$A $B $dbm"
		fi
	done
}

# "MAC RSSI" lines from the second AP (stdin) -> "mac dbm"
parse_ap_clients() {
	local mac sig rest
	while read -r mac sig rest; do
		[ -z "$rest" ] || continue
		mac=$(lower "$mac")
		is_mac "$mac" && is_dbm "$sig" && echo "$mac $sig"
	done
	return 0
}

# Clients associated with the Broadcom AP (read-only)
ap_clients() {
	local ifc="$1"
	# shellcheck disable=SC2029  # $ifc is meant to expand here
	ssh -i "$AP_KEY" -p "$AP_PORT" "$AP_USER@$AP_HOST" \
		"for m in \$(wl -i $ifc assoclist | awk '{print \$2}'); do echo \"\$m \$(wl -i $ifc rssi \$m)\"; done" \
		</dev/null 2>/dev/null | parse_ap_clients
}

# request_beacon <iface> <mac> <mode> <bssid> <op_class> <channel>
request_beacon() {
	ubus call "hostapd.$1" rrm_beacon_req \
		"{\"addr\":\"$2\",\"mode\":$3,\"bssid\":\"$4\",\"op_class\":$5,\"channel\":$6,\"duration\":120}" \
		>/dev/null 2>&1
}
