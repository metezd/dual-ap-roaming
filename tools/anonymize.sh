#!/bin/sh
# shellcheck shell=dash
# Replaces personal data in device output with consistent fake values.
# Usage: sh tools/anonymize.sh raw.txt > clean.txt
#
# The word list and the real-to-fake map are kept outside the repo, in
# $ROAM_PRIVATE_DIR (default ~/.roam-private):
#   words  one "real=fake" per line: SSIDs, device names, people
#   map    created automatically, so a MAC gets the same fake in every file

set -eu
export LC_ALL=C # work on bytes, so non-ASCII SSIDs are handled
PRIV=${ROAM_PRIVATE_DIR:-$HOME/.roam-private}
[ $# -eq 1 ] && [ -r "$1" ] || { echo "usage: $0 raw.txt > clean.txt" >&2; exit 2; }
if [ ! -s "$PRIV/words" ]; then
	echo "create $PRIV/words first (one real=fake per line)" >&2
	echo "without it, network and device names cannot be recognised" >&2
	exit 2
fi
umask 077
touch "$PRIV/map"
NEWMAP=$(mktemp "$PRIV/map.XXXXXX")
trap 'rm -f "$NEWMAP"' EXIT

awk -v newmap="$NEWMAP" -v wordsfile="$PRIV/words" -v mapfile="$PRIV/map" '
function hexof(s,   i, o) {
	o = ""
	for (i = 1; i <= length(s); i++) o = o ORD[substr(s, i, 1)]
	return o
}
function replace_ci(s, from, to,   o, p, l) {
	if (from == "") return s
	o = ""; l = tolower(s); from = tolower(from)
	while ((p = index(l, from)) > 0) {
		o = o substr(s, 1, p - 1) to
		s = substr(s, p + length(from)); l = substr(l, p + length(from))
	}
	return o s
}
function fake_mac(m,   k) {
	k = tolower(m); gsub(/-/, ":", k)
	if (k == "ff:ff:ff:ff:ff:ff" || k == "00:00:00:00:00:00" || k ~ /^02:00:00:00:/) return k
	if (!(k in MAP)) { nm++; MAP[k] = sprintf("02:00:00:00:%02x:%02x", int(nm / 256), nm % 256); ORDER[++no] = k }
	return MAP[k]
}
function fake_ip(ip,   a, i) {
	split(ip, a, ".")
	for (i = 1; i <= 4; i++) if (a[i] + 0 > 255) return ip
	if (ip ~ /^(127|0|255|22[4-9]|23[0-9])\./ || ip ~ /^(192\.0\.2|198\.51\.100|203\.0\.113)\./) return ip
	if (!(ip in MAP)) { ni++; MAP[ip] = "192.0.2." (ni % 254 + 1); ORDER[++no] = ip }
	return MAP[ip]
}
function do_macs(s,   o) {
	o = ""
	while (match(s, H H SEP H H SEP H H SEP H H SEP H H SEP H H)) {
		o = o substr(s, 1, RSTART - 1) fake_mac(substr(s, RSTART, RLENGTH))
		s = substr(s, RSTART + RLENGTH)
	}
	return o s
}
function do_ips(s,   o) {
	o = ""
	while (match(s, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
		o = o substr(s, 1, RSTART - 1) fake_ip(substr(s, RSTART, RLENGTH))
		s = substr(s, RSTART + RLENGTH)
	}
	return o s
}
# IPv6: a hex run with "::" or at least 6 colons
function do_ip6(s,   o, t, n, c) {
	o = ""
	while (match(s, /[0-9A-Fa-f:]*:[0-9A-Fa-f:]*:[0-9A-Fa-f:]*/)) {
		t = substr(s, RSTART, RLENGTH); c = t; n = gsub(/:/, "", c)
		if (c != "" && (t ~ /::/ || n >= 6)) t = "2001:db8::1"
		o = o substr(s, 1, RSTART - 1) t
		s = substr(s, RSTART + RLENGTH)
	}
	return o s
}
BEGIN {
	H = "[0-9A-Fa-f]"; SEP = "[:-]"
	for (i = 1; i < 256; i++) ORD[sprintf("%c", i)] = sprintf("%02x", i)
	while ((getline l < wordsfile) > 0) {
		sub(/\r$/, "", l); p = index(l, "=")
		if (l ~ /^#/ || p < 2) continue
		nw++; WF[nw] = substr(l, 1, p - 1); WT[nw] = substr(l, p + 1)
	}
	if (!nw) { print "no valid real=fake line in the words file" > "/dev/stderr"; bad = 1; exit 2 }
	while ((getline l < mapfile) > 0) {
		split(l, f, " "); MAP[f[1]] = f[2]; ORDER[++no] = f[1]
		if (f[1] ~ /:/) nm++; else ni++
	}
}
{
	sub(/\r$/, "")
	# hostapd: client fingerprint, and a raw base64 report containing the BSSID
	gsub(/"signature": *"[^"]*"/, "\"signature\": \"\"")
	gsub(/"report": *"[^"]*"/, "\"report\": \"\"")
	LINE[NR] = do_ip6(do_ips(do_macs($0)))
}
END {
	if (bad) exit 2
	for (n = 1; n <= NR; n++) {
		s = LINE[n]
		# MACs without separators (e.g. neighbor report hex): known ones only
		for (i = 1; i <= no; i++) if (ORDER[i] ~ /:/) {
			a = ORDER[i]; b = MAP[a]; gsub(/:/, "", a); gsub(/:/, "", b)
			s = replace_ci(s, a, b)
		}
		for (i = 1; i <= nw; i++) {
			s = replace_ci(s, WF[i], WT[i])
			if (length(WF[i]) > 2) s = replace_ci(s, hexof(WF[i]), hexof(WT[i]))
		}
		print s
	}
	for (i = 1; i <= no; i++) print ORDER[i], MAP[ORDER[i]] > newmap
}' "$1"
cat "$NEWMAP" >"$PRIV/map"
