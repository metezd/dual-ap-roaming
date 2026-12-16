# shellcheck shell=dash disable=SC2034
MARGIN=10 MAX_AGE=60 MAX_KICKS=3 COOLDOWN=300
#                                         cur age tgt age ex k since trig min
eq "better target"          "steer better-target"  "$(decide -80 0 -60 0 0 0 - -72 -70)"
eq "signal ok"     "stay signal-ok"       "$(decide -60 0 -50 0 0 0 - -72 -70)"
eq "exactly at trigger"    "steer better-target"  "$(decide -72 0 -60 0 0 0 - -72 -70)"
eq "both sides weak" "stay target-weak"     "$(decide -88 0 -75 0 0 0 - -72 -70)"
eq "margin too small"      "stay margin"          "$(decide -74 0 -68 0 0 0 - -72 -70)"
eq "exactly at margin"   "steer better-target"  "$(decide -78 0 -68 0 0 0 - -72 -70)"
eq "exempt wins" "skip exempt"     "$(decide -90 0 -40 0 1 0 - -72 -70)"
eq "no target data"   "skip no-target-data"  "$(decide -80 0 - 0 0 0 - -72 -70)"
eq "no current data"    "skip no-current-data" "$(decide - 0 -60 0 0 0 - -72 -70)"
eq "stale target"        "skip stale-target"    "$(decide -80 0 -60 61 0 0 - -72 -70)"
eq "stale current"       "skip stale-current"   "$(decide -80 61 -60 0 0 0 - -72 -70)"
eq "hourly limit"      "skip rate-limit"      "$(decide -80 0 -60 0 0 3 900 -72 -70)"
eq "in cooldown"     "skip cooldown"        "$(decide -80 0 -60 0 0 1 299 -72 -70)"
eq "cooldown over"      "steer better-target"  "$(decide -80 0 -60 0 0 1 300 -72 -70)"
eq "0 dBm is invalid"     "skip no-current-data" "$(decide 0 0 -60 0 0 0 - -72 -70)"
