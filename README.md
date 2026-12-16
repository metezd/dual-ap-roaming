# dual-ap-roaming

Shell script for a home network with two access points: an OpenWrt router and a
second AP running Broadcom's `wl` driver, such as FreshTomato. It runs on the
router.

For each client on the router, the script uses 802.11k to ask how well the client
hears both APs, then logs whether it should move to the other one. Right now it
only logs. It does not disconnect or steer anything, and it has only been tested
against fake devices, not real hardware.

Clients without 802.11k support are skipped. Clients on the second AP are listed
in the log, but no decision is made for them yet.

## Setup

802.11k has to be enabled on the router (`option ieee80211k '1'`, or usteer, which
turns it on by itself). Copy the repo to the router, then:

    mkdir -p /etc/roam
    cp config.example /etc/roam/config
    vi /etc/roam/config
    dropbearkey -t ed25519 -f /etc/roam/id_dropbear

Add the public key to the second AP and connect once by hand to accept its host
key. After that:

    sh roam.sh -1                 # one cycle
    sh roam.sh > /tmp/roam.log    # keep running

A log line looks like this:

    net=5g side=router mac=02:00:00:00:00:01 ap_rx=-74 rrm=115 cur=-75 target=-58 decision=would-steer reason=better-target

`ap_rx` is how the router hears the client. `cur` and `target` are how the client
hears the router and the second AP. All in dBm.

## Sharing logs

Logs contain MAC addresses. To clean one before posting it, list your network and
device names once, then run it through the script:

    mkdir -p ~/.roam-private
    echo 'MyNetwork=ExampleNet' >> ~/.roam-private/words
    sh tools/anonymize.sh roam.log > clean.log

It only knows the names in that list, so read the result before you share it.

If you are sending a patch, `sh tools/check-leaks.sh` looks for addresses and names
left in the repo. `git config core.hooksPath .githooks` runs it before each commit.

## Tests

    docker run --rm -v "$PWD:/repo" -w /repo openwrt/rootfs:x86-64-25.12.6 /bin/ash tests/run.sh

MIT license.
