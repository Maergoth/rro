#!/bin/sh
# Launch from a checkout or a read-only Linux release.
set -eu
cd "$(dirname "$0")"
umask 077
case "${1:-}" in
  --gl|--vulkan|'') ;;
  *) echo "Usage: ./Play.sh [--vulkan | --gl]" >&2; exit 2 ;;
esac
if [ -f bin/RushRevenue.pck ]; then
  export GODOT="$PWD/bin/RushRevenue"
  export RRO_STANDARD_GODOT="$GODOT"
  export RRO_CLIENT_PACK="$PWD/bin/RushRevenue.pck"
  set -- "$PWD/bin/node" --no-warnings tools/three/desktop.mjs --packaged "$@"
else
  unset RRO_CLIENT_PACK
  set -- node --no-warnings tools/three/desktop.mjs --source "$@"
fi
"$@" && exit 0
status=$?
echo "Launch failed. See ${XDG_STATE_HOME:-$HOME/.local/state}/rush-revenue-online/logs/desktop.log" >&2
exit "$status"
