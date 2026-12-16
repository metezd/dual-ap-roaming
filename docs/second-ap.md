# What the second AP's wl tool supports

Findings from [#2](https://github.com/metezd/dual-ap-roaming/issues/2). All
commands were read-only: nothing was enabled, and no request was sent to a client.

| Firmware | Driver | Beacon request (11k) | BSS transition request (11v) | Per-client monitoring |
|---|---|---|---|---|
| FreshTomato 2026.5 K26ARM714 AIO, RT-AC5300 | wl 10.10.122, build r666429 | supported, **off** (`cap` has `rm`, `rrm` = `0x0`) | supported, **on** (`cap` has `wnm bsstrans`, `wnm` = `0x1`) | `wl rssi` and `sta_info` work; `sta_monitor` prints nothing |

The router does not need RRM on the second AP: in `roam.sh` the router asks the
client to measure the second AP's beacons, and that only needs RRM on the client and
the router. RRM on the second AP matters only when the second AP asks its own
clients ([#9](https://github.com/metezd/dual-ap-roaming/issues/9)).

## Details

RT-AC5300, kernel 2.6.36 (brcmarm). Three radios: `eth1` (wl0, 2.4 GHz), `eth2`
(wl1, 5 GHz), `eth3` (wl2, 5 GHz). During the test `eth2` was down (`wl: Not up`).
The capabilities below were the same on all three.

**802.11k.** `wl cap` lists `rm`, and `wl cmds` lists `rrm`, `rrm_bcn_req`,
`rrm_nbr_req`, `rrm_nbr_list` and `rrm_config`. But `wl -i <iface> rrm` prints
`0x0`, and `rrm_nbr_list` answers `wl: Unsupported`, so RRM is not advertised to
clients. `nvram show` has no `wlX_rrm` keys, so the web UI does not set it either.

**802.11v.** `wl cap` lists `wnm bsstrans`, `wl -i <iface> wnm` prints
`0x1:  BSS-Transition`, and `wl cmds` lists `wnm_bsstrans_req` and
`wnm_bsstrans_query`. The one connected 2.4 GHz client showed `WNM: 0x1` in
`sta_info`. Not tried yet: that belongs to phase 2.

**Per-client monitoring.** `lib/collect.sh` already uses `wl assoclist` and
`wl rssi <mac>`. `sta_info` also gives the per-antenna RSSI of received frames.
`wl -i <iface> sta_monitor` with no arguments prints nothing and returns 0.

**Radios and channels.** `wl -i <iface> chanspec` prints nothing on this build;
`wl -i <iface> status` and `nvram get wlN_chanspec` give the channel instead.

| Radio | nvram | Enabled | Channel | For `NETWORKS` (20 MHz op_class, channel) |
|---|---|---|---|---|
| `eth1`, 2.4 GHz | wl0 | yes | 1, 20 MHz | `81 1` |
| `eth2`, 5 GHz | wl1 | no (`wl1_radio=0`) | - | - |
| `eth3`, 5 GHz | wl2 | yes | 100/80 | `121 100` |

So on this AP the 5 GHz line of the config uses `eth3`, not `eth2` as in
`config.example`.

**Other things running on the AP.**
- `roamast` is running. That is Broadcom's roaming assistant: it disconnects a
  client whose RSSI drops below `wlN_user_rssi`. Here that is -85 dBm on `eth1`
  and `eth3` (-75 on the disabled `eth2`), with `rast_idlrt=2`. That is well below
  the script's triggers, so it acts only as a last resort on the second AP. It
  still has to be kept in mind for ping-pong detection
  ([#5](https://github.com/metezd/dual-ap-roaming/issues/5)) and for steering
  clients on the second AP (#9).
- `wl2_bss_opmode_cap_reqd=3`: `eth3` accepts only VHT (802.11ac) clients. On the
  other two radios it is 0 (no requirement).

## Left for phase 2

- Whether RRM can be turned on at runtime with `wl rrm`, and whether it survives a
  reboot. Needed only for #9, and it changes the AP, so it was not tried here.
