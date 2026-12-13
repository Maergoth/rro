"""Build a private local Windows playtest kit with the installed runtimes. No saves."""
import os, shutil, zipfile, hashlib, subprocess, re
from pathlib import Path

root=Path(__file__).resolve().parents[2]
os.chdir(root)
node=Path(shutil.which("node.exe") or "node.exe").resolve()
godot=Path(os.getenv("GODOT","run/godot/Godot_v4.4.1-stable_win64.exe")).resolve()
if str(godot).endswith("_console.exe"):
    godot=godot.with_name(godot.name.replace("_console.exe",".exe"))
assert node.is_file() and godot.is_file()
version=subprocess.check_output([str(node),"--version"],text=True).strip()
dest=root/"release/RRO-Career-Windows-x64.zip"
dest.parent.mkdir(exist_ok=True)
base="Rush and Revenue/"
prefix="""@echo off
setlocal
cd /d "%~dp0"
if not exist "run\\profile" mkdir "run\\profile"
set "APPDATA=%CD%\\run\\profile"
set "GODOT=%CD%\\bin\\godot.exe"
"""
suffix="""
if not errorlevel 1 exit /b
:fail
echo Could not start the game. Please extract the entire folder to a writable location.
pause
exit /b 1
"""
startup="""if not exist "apps\\client-godot\\.godot\\global_script_class_cache.cfg" (
  echo Preparing the local game for first use...
  "bin\\godot.exe" --headless --path apps/client-godot --import
  if errorlevel 1 goto fail
)
"""
def script(z,name,cmd,init=True):
    value=prefix+(startup if init else "")+r'"bin\node.exe" --no-warnings tools/three/'+cmd+suffix
    z.writestr(base+name+".cmd",value.replace("\n","\r\n").encode("ascii"))

def package_imports(z):
    # Ship only portable resource imports. Never include editor state, local
    # paths or GPU shader caches from the development machine.
    client = Path("apps/client-godot")
    assets = [Path(key[len(base):]) for key in z.namelist()
              if key.startswith(base+"apps/client-godot/assets/") and Path(key).suffix in {".png",".svg",".ttf"}]
    for source in assets:
        remap = Path(str(source)+".import")
        match = re.search(r'^path="res://\.godot/imported/([^/"]+\.(?:ctex|fontdata))"$',
                          remap.read_text(encoding="utf8"), re.MULTILINE)
        assert match, f"Reimport {source} in Godot before packaging."
        resource = client/".godot/imported"/match[1]
        stamp = resource.with_suffix(".md5")
        for name, path in (("source",source), ("dest",resource)):
            checksum = hashlib.md5(path.read_bytes()).hexdigest()
            assert f'{name}_md5="{checksum}"' in stamp.read_text(), f"Stale {path}. Run Godot --import."
        for path in (remap, resource, stamp):
            z.write(path,base+path.as_posix())
    classes = client/".godot/global_script_class_cache.cfg"
    z.write(classes,base+classes.as_posix())
    print(f"Verified and packed {len(assets)} prepared textures and fonts.")

with zipfile.ZipFile(dest,"w",zipfile.ZIP_DEFLATED,compresslevel=2) as z:
    for name,pattern in [("apps/client-godot/assets","*.png"),("apps/client-godot/assets","*.svg"),
                         ("apps/client-godot/assets/sound","*.ogg"),
                         ("apps/client-godot/assets/atlas","*.ttf"),("apps/client-godot/assets/atlas","*.txt"),
                         ("apps/client-godot/assets/atlas","*.gdshader"),
                         ("apps/client-godot/scripts","*.gd"),("apps/client-godot/runtime3d","*.gd"),
                         ("apps/client-godot/runtime3d","*.json"),("apps/client-godot/runtime3d","*.bin"),
                         ("dist/server","*.js"),("packages/game-data","*.json"),("node_modules/ws","*")]:
        for path in sorted(Path(name).rglob(pattern)):
            if not path.is_file():continue
            if name=="dist/server" and not (Path("apps/server/src")/path.relative_to(name).with_suffix(".ts")).exists():continue
            z.write(path,base+path.as_posix())
    package_imports(z)
    for item in ("apps/client-godot/main.tscn","apps/client-godot/project.godot","package.json",
                 "tools/three/career.mjs","tools/three/career-check.gd","tools/three/check-graphics.gd",
                 "tools/three/check-characters.gd",
                 "tools/three/check-render-scale.gd","tools/three/check-lighting.gd","tools/three/expand-region.mjs"):
        z.write(item,base+item)
    z.write("output/pdf/RRO-Game-Design.pdf",base+"Game design.pdf")
    for doc in ["CAREER","ACTIVITIES","ARCHITECTURE","design/RESTAURANT_FLOW","design/SERVICE_RECOVERY","design/SERVICE","design/CAMPAIGN",
                "playtests/ROLE-AUDIT","playtests/ACTIVITY-COVERAGE","playtests/LEADERSHIP-AUDIT",
                "playtests/KITCHEN-AUDIT","playtests/FRONT-OF-HOUSE-AUDIT"]:
        z.write("docs/"+doc+".md",base+"docs/"+doc+".md")
    for shot in ["host-turnover","manager-call","recovery","pass-progress","pass-queue",
                 "recipe-target-menu","recipe-target-training","recipe-target-receipt","recipe-target-duo","recipe-target-main",
                 "npc-prep","npc-service","opening-line","opening-admission","district-details","district-jobs"]:
        path="artwork/review/career-"+shot+".png"
        z.write(path,base+path)
    z.write("THIRD_PARTY_NOTICES.md",base+"THIRD_PARTY_NOTICES.md")
    z.write(node,base+"bin/node.exe")
    z.write(godot,base+"bin/godot.exe")
    script(z,"Play","career.mjs")
    z.writestr(base+"Read me.txt",f"""RUSH & REVENUE ONLINE    /    CAREER

Extract the whole Rush and Revenue folder to a writable location and open Play.cmd.
Artwork is already imported. Keep the console open during play.
Choose Play to start or resume. Open Options for a live preview.
Display controls Windowed, Fullscreen, Windowed fullscreen, size, VSync and frame cap.
Quality has four presets. High uses native pixels and 4x MSAA. Ultra renders at
150% per axis. Contact shadows and ambient occlusion use visible surfaces.
Appearance sets ink, cel shading and rim light. These choices survive preset changes.
Reset applies to the current tab. Esc closes Options.
Open Graphics in the creator or through Career settings at home.
Back to title leaves setup. Confirm to discard unfinished edits or cancel to stay.
Sound has separate levels for music and effects. F8 toggles game audio.
Play opens Your characters on a returning account. Discord is unavailable.
Follow each appearance step. Lock favorites before Randomize, or undo a change.
Choose your look and a role. Compare three playstyles, then pick a path.
Dotted green outlines suggest two stats and one skill. Hover or focus a stat
to see how it helps across roles. Every role uses Stamina, Intellect,
Dexterity, Charisma and Luck. All points start unspent.
On Stats, use + and - to spend five points. Each stat starts at 5 and can
reach 10. Reset on Stats refunds only stat points.
On Skills, pick a benefit to spend your skill point. Another pick moves it.
Reset on Skills gives that point back and keeps the stats you chose.
Learning a perk makes the linked stat more valuable on matching jobs.
Luck can halve the penalty for a mistake in practice or on shift.
A different path clears both allocations. The same path keeps your choices.
Owner training lets you cover the duty. Only the titleholder can borrow or build.
Pick one of six cars or Walk for free. Budget for monthly upkeep.
Older cars have higher fixed monthly rates. Your car changes route
access and travel time. The driver gets 70% of the quote in any eligible car.
Each point of Form or Function adds 1%
personal XP during the first hour of a shift. Gear and clothes are optional.
Choose Create character on Starting gear to save and pay for the entire draft.
All characters spend from one account wallet, initially $10,000. Each has
their own skills, equipment, cars and job. Leaving setup discards its changes.
Create or join a crew, or continue solo. Pick a home on the globe.
Gray countries are unavailable. Drag to rotate,
scroll to zoom, right-click to recenter. District map shows weekly listings.

Click your name for your look. Click a building to see staff and guest demand.
To try ownership quickly, choose a furnished property, confirm the terms and buy.
The owner opens My restaurant to build. Use Build first room on a vacant site.
Drag the mint east or south edge outward. Check the price and release to build.
Keep the automatic door clear. Click a bay for Standard or Accessible parking.
Search Build & furnish, then click or drag a card onto the 3D floor. R turns
the preview. Esc cancels. Click furniture to move, sell or repair it.
Choose Floors to drag a rectangle or Walls to draw along the grid.
Focus restaurant zooms in. Middle-drag pans. Q and E rotate. Home resets.
Find work shows one or two vacancies per NPC house before hires. Earn 200
job XP and 80% average quality on up to ten recent matching tickets here
to unlock other duties. Player-owned restaurants allow flexible duties.
Clocking in at an inactive restaurant starts a full shift with five minutes
of prep. Watch the line outside. The first two can enter at 5:00, the next
three at 5:10. Joining a crew already in service keeps its clock.
NPC coworkers always cover at NPC restaurants. In player restaurants the
owner can switch cover on or off at clock-in or during prep.
Group up holds a ready seat for ten minutes. Only the owner signs for the loan.
Owners can pick a floor job and still manage the business. Managers can select
a waiting ticket and choose Call for help. Teammates have 20 seconds to respond.
You can cover any duty. Five table drink tickets earn 100 Drinks XP.
Steady Pour lets you release a little early or late. Deep Scrub makes each
sponge pass wider. Drag over all the spots on plates or spills in any order.
There is no timeout. A quick wash can clear more dishes in one load.
Clock in and open Closet to borrow one shared tool. It returns on clock-out.
Check the city's local time before you clock in. From 17:00 to 20:00, the
dinner rush draws guests twice as often. NPCs wait 15% less. Serving them
earns +10% personal table pay and +5% base sales. Outside dinner, focused
service adds 2 to correct on-time table steps. Reviews matter 1.5x as much.
Each party keeps its arrival terms. Monthly bills use the New York calendar.
Click a spill or a pile of dishes to preview the job. Check the host stand for
guest complaints. Sort racks and waste by dragging each item to its slot.
Each 100 XP earned in a skill gives one point for that skill alone.
Spend it to raise a starter passive or learn a linked perk, up to rank 3.
Player restaurants get five minutes of prep inside the booked shift.
Stock the kitchen first. Fill cart for opening suggests 120 portions.
Adjust it and choose Place order. The first order arrives immediately.
The doors open after prep. New tables need available mains on the menu.
Owners and managers can limit seating to three parties or pause arrivals
while existing tables finish. Operating costs continue while paused.
During prep on a one-hour booking the owner or an on-duty manager can
confirm Training only. This keeps guests out for the entire hour. Each
restaurant gets one such shift per New York calendar month. Operating
costs continue. Training alone earns no sales, tips or loot.
Training is available during prep and service. Each trainee uses one
dining table from the first drill until Back to shift. No drill fees.
Pass a station drill or every step of a menu exercise to refill rested
XP once per shift. Double your next 1,000 base character XP from live
tickets. Unused rested XP carries over. Skill XP is unchanged.
Choose your job at clock-in for 10% more character XP on that work.
Covering another job earns regular XP. Skill XP follows the action.
Match two different purple pieces from one four-piece set. Orange works
alone. Both effects follow the activity, even when covering a teammate.
Each set has a shirt with a pocket pen, shoes and an emblem. The owner or
manager buys the matching tool in Closet. Borrow it to complete a pair.
Right-click another player or open People to examine their outfit, rotate
an item, send a private message or mute them. Chats end with the shift.
Hours are whole hours of real time. Click or Tab to preview a ticket.
An idle station can show a single offer. Previewing leaves it open.
The Host can suggest a Server. Either Server can take the greeting.
Owners and Managers can open Shift plan to check sales and costs or stop
new arrivals two or five minutes before closing. They can reopen manually.
Bussing sends used tableware to the sink. Try Quick rack for light items.
Scrub handles pans first. Look for marks around the room. Use Sanitation
to preview a wipe. Wiping chairs briefly holds the table out of rotation.
A failed inspection halves appeal for 24 hours. Pass another with guests
present to recover early. Paid cleaning removes 80% of dirt at close.
Friends tip 30% and leave no mess. Critics dine anonymously until review.
Open Room check for reviews and friend chance. Each extraordinarily happy
diner adds 0.1 percentage points to that chance, from 1% up to 10%.
Choose Cover to see other roles' open work. My role only hides it again.
Only Start activity or Start cover takes it. Activate perks before step one.
Act as soon as the next step appears. A short bar shows pending actions.
Inputs travel together once per second. The first valid click wins a contest.
If someone else gets that ticket, your other actions can still succeed.
Esc or Return ticket hands off unfinished work. Show cleanup filters the queue.
Dishes, waste, spills and repairs can slow the kitchen. After closing, the
restaurant pays $2/min plus $1/min for each employee until they clock out.
Help finish cleanup or clock out. Any remaining work adds relief time.
Perform a scored step for a guaranteed shop discount. Each full hour adds a
chance to buy purple or orange gear. Every other hourly roll offers a blue
item at 25% off. Servers get one point per $9 in tips for the first hour.
Then the score uses average tips per hour of actual work. Other
duties use average quality. Each point above 85 adds 1% Epic chance. Each
point above 95 also adds 1% Legendary chance. Scores cap at 100.
Buy or pass on each item. Pending offers remain at home until a new shift
replaces them. Spares add upkeep without stacking benefits. Off the clock,
use Shop for green and blue gear or World shop for today's limited item.
The owner can Edit menu in Group up. Either owner or Chef can change it
during service. Only new tables use changes. A double needs both Cook
tickets before plating. Priced extras require 70+, no misses and on-time
service. The menu forecasts the budget range and average check for a single
guest. Compare Value ($2 off and more draw), Standard or Premium (+$3).
Higher ratings attract bigger spenders. Groups that can't afford a main
and a drink can try another restaurant. Ingredient costs come out automatically.
Soda takes one pour. The Sunset cocktail needs three precise measures.
Flip a burger, baste a steak or stir onions for the two-course steak duo.
Serve the grilled tomato starter within 8 minutes. Its delivery starts the
15-minute clock for the steak. Guests allow through 9:00 and 16:30 respectively.
Serve early when ready. On the pass, watch the oldest plate.
After twelve seconds the food starts losing quality. Each diner can send a plate
back once. A remake needs fresh ingredients and keeps the original deadline.
Order more calls a server. A visitor may order again after each
delivery until the check. Anyone who notices the call can cover it.
Click a table or Kitchen to walk over, or use WASD and press F nearby.
An in-person check can answer a call you missed. It leaves the ticket open.
Owners and chefs can open Kitchen stock from Career or Edit menu. Mix
Ready portions with Whole cuts in one order. The first arrives immediately.
Later orders take 24 hours with free shipping, four hours for $15, or one
hour for $35. Five ready portions of one type cover all five thicknesses.
Whole cuts save 20%. Before opening or during service, any employee can
choose Prep ahead, then Portion meat. Follow the guides from left to right,
swiping all the way across each. The fourth swipe stocks five portions and
earns 10 Mise en Place XP. Hand-cut meat lasts 90 minutes.
Under Ingredients, three swipes make 3 to 5 portions per pack. Five saves
20% over ready trays. Four breaks even. The kitchen uses the oldest first
and skips slicing for stocked ingredients. Unopened packs keep. Prepared
basil lasts 20 minutes, tomato 30, onion 45 and cheese 60, even offline.
Choose a pile in the protein drawer before Start grilling. Each shows the
thickness and count. Starting a pan takes one portion. Read the requested
finish and standard time. Thicker cuts take longer and thinner ones cook faster.
Practice uses standard medium cuts. Live beef orders range from rare to well done.
Compare the juices and crust with the sample. Press F for a fresh check.
A working Premium or Iconic range or griddle includes a shared timer. The owner
or manager can also buy one for $59 in the closet ($1.18 a month). Hold the
clock for just over two seconds and drag up or down. Release to start a timer
from one second to an hour. It only rings. You still have to flip the food.
Drag sideways to 90 degrees for crossed marks.
Flip now scores the sear. Tap another cut to switch. Esc keeps food cooking.
Use My scores to check your plates or tables. Service and food influence tips.
The whole crew shares the installed burners. If a six-burner range is full,
someone must finish a pan before a seventh can start. Visit Kitchen to inspect
and turn individual pans. Burnt or abandoned pans cost the step.
Read the Table helps spot calls. Pan Sense and Doneness Read help a Cook
judge the crust. Ticket Watch warns a Chef when kitchen tickets are nearly due.
Visitors can also buy challenges. If doubles are allowed they can use both
slots for two specials or two tastings. Reviews are automatic.
Managers can choose Guest care and preview an offer before authorizing it.
See docs/playtests/ROLE-AUDIT.md for tested decisions and suggested challenges.
Run Play.cmd again on this PC for the next local profile in the same world.
The default world is local. For a separately hosted Career server, put its
origin in world.cfg beside Play.cmd and use a server account. All friends need
the same world. No public matchmaking service is included.

The date button shows finances. Owners can click their opening status to change
weekly days or individual dates. Closed days still cost upkeep. If no live shift
covers an open day, NPCs run one hour. Missed dates settle at the next launch.
The world closes dates at midnight in New York. Twelve consecutive month ends
at zero or below cost an owner their plot and add one percentage point of APR.
Settings has a separate, irreversible Start over confirmation.

After closing all windows, back up the whole data folder to keep your world.
Game design.pdf describes the game rules and remaining work.

This local kit uses copies of your installed Godot 4.4.1, Node.js {version} and ws.
The ws license is in node_modules/ws/LICENSE. Runtime notices and credits
are available in Godot's About dialog and the Node.js release license at
https://github.com/nodejs/node/blob/{version}/LICENSE
""")
with zipfile.ZipFile(dest) as archive:
    assert archive.testzip() is None
    assert sum(s.endswith(".ogg") for s in archive.namelist())==25
    for feature in ["shift-loot","character-checkout","movement","commute-xp","world-shop","server-tips",
                    "sanitation","support","guest-standards","social","pantry","duty-xp","gear-stats","protein-stock","protein-prep","portions","rested-xp","practice-grill","egg-timer","shift-prep"]:
        assert base+"dist/server/"+feature+".js" in archive.namelist()
    assert sum("/data/icon-" in s and s.endswith(".bin") for s in archive.namelist())==35
    for screen in ["sanitation","service_plan","wash_station","gear_view","social_panel","table_service","pantry_board","portion_board","portion_surface","protein_orders"]:
        assert base+"apps/client-godot/scripts/"+screen+".gd" in archive.namelist()
    assert sum(s.endswith(".bin") for s in archive.namelist())>930
digest=hashlib.sha256(dest.read_bytes()).hexdigest()
dest.with_suffix(".zip.sha256").write_text(digest+"  "+dest.name+"\n",encoding="ascii")
print(dest.name,dest.stat().st_size,digest)
