# shellcheck shell=dash
# Applies a decision. Dry run only for now, so no client is touched. Real
# steering goes here once the measurements have been checked on hardware.

# act <mac> -> action name for the log
act() {
	[ "$DRY_RUN" = 1 ] || return 1
	echo "would-steer"
}
