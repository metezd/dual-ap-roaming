# shellcheck shell=dash
# End to end: one cycle with fake ubus and ssh
mkdir -p "$W/bin" "$W/state"
for m in ubus ssh; do
	{ echo "#!$(command -v "${SH%% *}")${SH#"${SH%% *}"}"; tail -n +2 "tests/mocks/$m"; } >"$W/bin/$m"
	chmod +x "$W/bin/$m"
done
: >"$W/reports"
sed -e 's/^AP_HOST=.*/AP_HOST=ap.test/' -e '/^2g /d' -e 's/^REPORT_WAIT=.*/REPORT_WAIT=2/' config.example >"$W/config"
echo "STATE_DIR=$W/state" >>"$W/config"
run() { FIX=$PWD/tests/fixtures MOCK_DIR=$W PATH=$W/bin:$PATH $SH ./roam.sh -1 -c "$1" 2>&1; }

out=$(run "$W/config")
has "weak client would be steered" "mac=02:00:00:00:00:01 ap_rx=-74 rrm=115 cur=-75 target=-58 decision=would-steer" "$out"
has "strong client stays" "mac=02:00:00:00:00:02 ap_rx=-52 rrm=115 cur=-52 target=-88 decision=stay reason=signal-ok" "$out"
has "client without 802.11k" "mac=02:00:00:00:00:03 ap_rx=-70 rrm=0 cur=- target=- decision=skip reason=no-current-data" "$out"
has "exempt client" "mac=02:00:00:00:00:aa ap_rx=-80 rrm=115 cur=- target=- decision=skip reason=exempt" "$out"
has "second AP side" "side=ap mac=02:00:00:00:00:0b ap_rx=-61 decision=observe" "$out"
calls=$(cat "$W/ubus.log")
hasnt "exempt client is never measured" '"addr":"02:00:00:00:00:aa"' "$calls"
hasnt "dry run kicks nobody" "del_client" "$calls"
hasnt "dry run sends no 802.11v" "bss_transition_request" "$calls"

: >"$W/reports"
has "cooldown on second cycle" "mac=02:00:00:00:00:01 ap_rx=-74 rrm=115 cur=-75 target=-58 decision=skip reason=cooldown" "$(run "$W/config")"

has "example config is refused" "AP_HOST is still the example value" "$(run config.example)"
sed 's/^DRY_RUN=1/DRY_RUN=0/' "$W/config" >"$W/config0"
has "DRY_RUN=0 is refused" "only runs with DRY_RUN=1" "$(run "$W/config0")"
