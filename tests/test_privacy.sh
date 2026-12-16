# shellcheck shell=dash
# Realistic values are built from pieces so this file passes the leak check.
P=$W/priv; mkdir -p "$P" "$W/leak"
c=':' d='.' sg=signature rp=report
mac="a4${c}b1${c}c1${c}00${c}12${c}3F"
mac2="a4${c}b1${c}c1${c}00${c}12${c}40"
ip="192${d}168${d}7${d}20"
printf 'MyHome=ExampleNet\nCafé=Net2\n' >"$P/words"
cat >"$W/raw" <<X
{ "$mac": { "$sg": "wifi4|probe:0,1", "signal": -60 } }
$(echo "$mac2" | tr ':a-f' '-A-F') ip $ip ssid myhome
nr [ "$mac", "MYHOME", "a4b1c100123fef0900" ]
ies 00064d79486f6d6501
{ "$rp": "gCQAAAAAAA==", "bssid": "$mac" }
name Café 436166c3a9
v6 fe80${c}${c}a6b1:c1ff:fe00:123f time 12:34:56 version 25.12.6
X
anon() { ROAM_PRIVATE_DIR=$P $SH tools/anonymize.sh "$1"; }
out=$(anon "$W/raw")
eq "anonymize" '{ "02:00:00:00:00:01": { "signature": "", "signal": -60 } }
02:00:00:00:00:02 ip 192.0.2.2 ssid ExampleNet
nr [ "02:00:00:00:00:01", "ExampleNet", "020000000001ef0900" ]
ies 00064578616d706c654e657401
{ "report": "", "bssid": "02:00:00:00:00:01" }
name Net2 4e657432
v6 2001:db8::1 time 12:34:56 version 25.12.6' "$out"
echo "$mac2 new b0${c}00${c}00${c}00${c}00${c}01" >"$W/raw2"
eq "map is stable across files" "02:00:00:00:00:02 new 02:00:00:00:00:03" "$(anon "$W/raw2")"
echo "$out" >"$W/clean"
eq "second run changes nothing" "$out" "$(anon "$W/clean")"
rm "$P/words"
anon "$W/raw" >"$W/o" 2>/dev/null
eq "no output without words file" "" "$(cat "$W/o")"

printf 'MyHome=ExampleNet\n' >"$P/words"
leak() { ROAM_PRIVATE_DIR=$P $SH tools/check-leaks.sh "$W/leak" 2>/dev/null; }
cp "$W/clean" "$W/leak/f"
eq "clean file passes" "clean" "$(leak)"
for v in "$mac" "$ip" "MYHOME" "\"$sg\": \"x\"" "someone@""mail.test" "BEGIN OPENSSH ""PRIVATE KEY"; do
	echo "$v" >"$W/leak/f"
	r=$(leak) && r="passed"
	has "leak is caught" "f:1:" "$r"
	hasnt "value is not printed" "$v" "$r"
done
