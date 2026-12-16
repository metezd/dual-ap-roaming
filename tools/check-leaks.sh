#!/bin/sh
# shellcheck shell=dash
# Looks for personal data left in the repo. Exits 1 if it finds any.
# Prints where it is, never the value itself, since CI logs are public too.
# Usage: sh tools/check-leaks.sh [dir]

cd "${1:-$(dirname "$0")/..}" || exit 2
WORDS=${ROAM_PRIVATE_DIR:-${HOME:-/nonexistent}/.roam-private}/words
if [ ! -r "$WORDS" ]; then
	echo "note: no private word list, skipping SSIDs and names" >&2
	WORDS=''
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
	files=$(git ls-files -co --exclude-standard)
	case "$(git config user.email)" in
	'' | *@users.noreply.github.com) ;;
	*) echo "warning: git user.email may be your real address, and commits make it public" >&2 ;;
	esac
else
	files=$(find . -type f ! -path './.git/*')
fi

found=$(printf '%s\n' "$files" | while IFS= read -r f; do
	[ -f "$f" ] || continue
	awk -v f="$f" -v words="$WORDS" '
	function hit(why) { print f ":" FNR ": " why }
	BEGIN {
		H = "[0-9A-Fa-f]"; S = "[:-]"
		M = H H S H H S H H S H H S H H S H H
		if (words != "") while ((getline l < words) > 0) {
			sub(/\r$/, "", l); p = index(l, "=")
			if (l !~ /^#/ && p > 1) W[++n] = tolower(substr(l, 1, p - 1))
		}
		l = tolower(f)
		for (i = 1; i <= n; i++) if (index(l, W[i])) print f ": private word in file name"
	}
	{
		s = $0
		while (match(s, M)) {
			m = tolower(substr(s, RSTART, RLENGTH)); gsub(/-/, ":", m)
			if (m !~ /^02:00:00:00:/ && m != "ff:ff:ff:ff:ff:ff" && m != "00:00:00:00:00:00")
				hit("MAC/BSSID")
			s = substr(s, RSTART + RLENGTH)
		}
		s = $0
		while (match(s, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
			ip = substr(s, RSTART, RLENGTH)
			if (ip !~ /^(127|0|255)\./ && ip !~ /^(192\.0\.2|198\.51\.100|203\.0\.113)\./)
				hit("IP address")
			s = substr(s, RSTART + RLENGTH)
		}
		if ($0 ~ /"signature": *"[^"]/) hit("client fingerprint (signature)")
		if ($0 ~ /"report": *"[^"]/) hit("raw beacon report (contains a BSSID)")
		if ($0 ~ /BEGIN [A-Z ]*PRIVATE KEY/) hit("private key")
		if ($0 ~ /[A-Za-z0-9._+-]+@[A-Za-z0-9-]+\.[A-Za-z]/ && $0 !~ /noreply|example\./) hit("email address")
		l = tolower($0)
		for (i = 1; i <= n; i++) if (index(l, W[i])) hit("private word")
	}' "$f"
done)

if [ -n "$found" ]; then
	printf '%s\n' "$found"
	echo "personal data found, fix the lines above" >&2
	exit 1
fi
echo "clean"
