#!/bin/sh
# Test an extracted release against an empty, private local world.
# Run from the repository. Supply --graphics to test the Vulkan title screen.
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
export RRO_ENGINE="$PWD/bin/RushRevenue"
export RRO_CHECK="$check"
mkdir -p "$work/client/bin" "$work/client/tools/three"
cp Play.sh package.json "$work/client/"
cp tools/three/desktop.mjs tools/three/career.mjs "$work/client/tools/three/"
# The content validator requires canonical paths under this installation.
cp -R packages "$work/client/"
for input in bin/node bin/RushRevenue.pck dist node_modules; do
  ln -s "$PWD/$input" "$work/client/$input"
done
cd "$work/client"
cat > bin/RushRevenue <<'EOF'
#!/bin/sh
exec "$RRO_ENGINE" "$@" --headless --script "$RRO_CHECK"
EOF
chmod +x bin/RushRevenue
timeout 120 ./Play.sh
world="$XDG_DATA_HOME/rush-revenue-online/career.sqlite"
test -s "$world"
bin/node --no-warnings -e '
  const db=new (require("node:sqlite").DatabaseSync)(process.argv[1],{readOnly:true});
  const n=db.prepare("SELECT count(*) AS n FROM characters").get().n;
  if(n!==3)throw Error("Expected three test characters, got "+n);
  console.log("Verified saved characters",n);
  db.close();
' "$world"
# A pre-upgrade profile must still launch Vulkan exactly once, propagate
# the startup error and cleanly stop the private host.
prefs="$XDG_DATA_HOME/godot/app_userdata/Rush & Revenue Online"
mkdir -p "$prefs"
printf '[display]\nrenderer="OpenGL"\n' > "$prefs/display.cfg"
cat > bin/RushRevenue <<'EOF'
#!/bin/sh
echo attempt >> "$HOME/launches"
case " $* " in
  *" --rendering-driver vulkan "*) echo "VK_ERROR_INCOMPATIBLE_DRIVER" >&2; exit 9 ;;
  *) exit 11 ;;
esac
EOF
status=0
timeout 30 ./Play.sh || status=$?
test "$status" -eq 9
test "$(wc -l < "$HOME/launches")" -eq 1
grep -q 'requires Vulkan' "$XDG_STATE_HOME/rush-revenue-online/logs/desktop.log"
test ! -e "$XDG_STATE_HOME/rush-revenue-online/career-host.json"
test ! -e data/career.sqlite
echo "Verified single Vulkan launch, driver guidance and clean server exit"
if [ "${2:-}" = --graphics ]; then
  export XDG_DATA_HOME="$work/graphics" RRO_CHECK="$title"
  cat > bin/RushRevenue <<'EOF'
#!/bin/sh
exec "$RRO_ENGINE" "$@" --audio-driver Dummy --position 20000,20000 \
  --script "$RRO_CHECK" >"$HOME/vulkan.log" 2>&1
EOF
  timeout 150 ./Play.sh
  log="$work/vulkan.log"
  grep -q 'Title menu ready' "$log"
  grep 'Verified Vulkan Forward+ title and display settings' "$log"
  if grep -qE 'ERROR:|Failed loading resource|Missing sound|instances leaked' "$log"; then exit 1; fi
fi
