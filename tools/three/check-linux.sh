#!/bin/sh
# Test an extracted release against an empty, private local world.
# Run from the repository. Supply --graphics to test both display drivers.
set -eu
umask 077
check="$PWD/tools/three/check-characters.gd"
title="$PWD/tools/three/check-linux-title.gd"
package=$(cd "$1" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/rro-linux.XXXXXXXX")
echo "Linux smoke logs and disposable save in $work"
export HOME="$work" XDG_STATE_HOME="$work/state" XDG_DATA_HOME="$work/data"
export XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
cd "$package"
test -x Play.sh && test -x bin/node && test -x bin/RushRevenue
test ! -e world.cfg
test ! -e data/career.sqlite
# Keep the release immutable. Run an external test script through the same
# launcher and pack. It uses the real loopback server and Godot UI.
export RRO_CLIENT_PACK="$PWD/bin/RushRevenue.pck"
export RRO_CHECK="$check"
export GODOT="$work/game"
cat > "$GODOT" <<'EOF'
#!/bin/sh
exec "$PWD/bin/RushRevenue" "$@" --headless --script "$RRO_CHECK"
EOF
chmod +x "$GODOT"
timeout 120 bin/node --no-warnings tools/three/desktop.mjs --packaged --vulkan
world="$XDG_DATA_HOME/rush-revenue-online/career.sqlite"
test -s "$world"
bin/node --no-warnings -e '
  const db=new (require("node:sqlite").DatabaseSync)(process.argv[1],{readOnly:true});
  const n=db.prepare("SELECT count(*) AS n FROM characters").get().n;
  if(n!==3)throw Error("Expected three test characters, got "+n);
  console.log("Verified saved characters",n);
  db.close();
' "$world"
# Simulate a Vulkan startup failure. Only the fallback may run to completion.
cat > "$GODOT" <<'EOF'
#!/bin/sh
case " $* " in
  *" --rendering-driver vulkan "*) exit 9 ;;
  *" --rendering-driver opengl3 "*) touch "$HOME/gl-retry" ;;
  *) exit 11 ;;
esac
EOF
timeout 30 bin/node --no-warnings tools/three/desktop.mjs --packaged --vulkan
test -f "$HOME/gl-retry"
test ! -e "$XDG_STATE_HOME/rush-revenue-online/career-host.json"
test ! -e data/career.sqlite
echo "Verified Vulkan startup fallback and clean server exit"
if [ "${2:-}" = --graphics ]; then
  # Switch using the actual Options panel. A successful restart keeps the
  # host alive and passes the saved choice to a second game process.
  export XDG_DATA_HOME="$work/graphics" RRO_CHECK="$title" RRO_TEST_SWITCH=1
  cat > "$GODOT" <<'EOF'
#!/bin/sh
case " $* " in
  *" --rendering-driver vulkan "*) backend=vulkan ;;
  *" --rendering-driver opengl3 "*) backend=opengl3 ;;
  *) exit 11 ;;
esac
exec "$PWD/bin/RushRevenue" "$@" --audio-driver Dummy --position 20000,20000 \
  --script "$RRO_CHECK" >"$HOME/$backend.log" 2>&1
EOF
  timeout 150 bin/node --no-warnings tools/three/desktop.mjs --packaged --vulkan
  grep -q 'Restarting Vulkan as OpenGL' "$XDG_STATE_HOME/rush-revenue-online/logs/desktop.log"
  for backend in vulkan opengl3; do
    log="$work/$backend.log"
    grep -E 'Using Device|Title menu ready' "$log"
    grep -q 'Title menu ready' "$log"
    if grep -qE 'ERROR:|Failed loading resource|Missing sound|instances leaked' "$log"; then exit 1; fi
  done
  echo "Verified in-game renderer restart"
fi
