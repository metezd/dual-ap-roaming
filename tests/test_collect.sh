# shellcheck shell=dash
eq "rcpi 82"        -69 "$(rcpi_to_dbm 82)"
eq "rcpi 255 is invalid" "" "$(rcpi_to_dbm 255)"
eq "passive mode"      0   "$(beacon_mode 115)"
eq "active mode"      1   "$(beacon_mode 32)"
eq "table mode"      2   "$(beacon_mode 64)"
eq "no 802.11k"    ""  "$(beacon_mode 2)"
eq "get_clients" "02:00:00:00:00:01 -74 115
02:00:00:00:00:02 -52 115
02:00:00:00:00:03 -70 0
02:00:00:00:00:aa -80 115" "$(parse_router_clients tests/fixtures/get_clients.json)"
eq "other events are skipped" "02:00:00:00:00:01 02:00:00:00:00:f1 -58" "$(parse_reports <<'X'
{ "probe": {"address":"02:00:00:00:00:01","signal":-70} }
{ "beacon-report": {"address":"02:00:00:00:00:01","rcpi":104,"bssid":"02:00:00:00:00:F1"} }
{ "beacon-report": {"address":"02:00:00:00:00:01","rcpi":255,"bssid":"02:00:00:00:00:f1"} }
{ "beacon-report": broken
X
)"
eq "second AP clients" "02:00:00:00:00:0b -61" "$(printf '02:00:00:00:00:0B -61\n02:00:00:00:00:0C wl: Not Found\n\n' | parse_ap_clients)"
