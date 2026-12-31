extends RefCounted
## Reflow the live room and directional map when the handset turns.
## An open pack or choice keeps its current page and button handlers.
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/salt_crypt_art.gd")
const Rules=preload("res://scripts/salt_crypt.gd")
const NAVY:=Color("10213a")
const TEAL:=Color("175861")
const JADE:=Color("89efd0")
const GOLD:=Color("ffcc75")
const PAPER:=Color("fff6de")
const ROSE:=Color("ff967f")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const ACCENTS:=[Color("80edd8"),Color("ffbf70"),Color("9fc3ff")]
const PASSIVES:=["Balanced ranged bolts","Hits splash nearby foes","Bolts slow their target"]
const SPECIALS:=["Blast enemies back.\nWall impacts stun\nand deal extra damage.",
	"Shield for 1.2 seconds.\nSlam enemies back\ninto solid cover.",
	"Freeze nearby foes\nfor over a second.\nEscape or press in."]
var arcade
var run
var area:Label
var counter:Label
var tonic:Button
var chart:Control
var chart_frame:Panel
var dashboard:Control
var pack:Control
var previous_phase:=""
var routes:Dictionary={}
var map_state:=[]
var page:=0
var stash_rows:Control
const RARITY:=[Color("afc2d0"),JADE,Color("a4c9ff"),GOLD]
const STATS:=["damage","max HP","range","haste","pace","focus","splash","chill","siphon"]

func setup(game,background:Control) -> void:
	dashboard=background
	arcade=game
	run=game.run
	area=UI.text(game,Rect2(677,65,212,30),"",18,game.INK,840,CENTER)
	game.stats.position=Vector2(677,94)
	game.stats.size=Vector2(212,64)
	game.stats.add_theme_font_size_override("font_size",16)
	chart_frame=_panel(game,Rect2(681,160,204,133),NAVY)
	chart=Control.new()
	chart.name="RouteMap"
	UI.place(game,chart,Rect2(684,164,198,125))
	chart.draw.connect(_minimap)
	chart.gui_input.connect(_map_input)
	counter=UI.text(game,Rect2(676,293,214,32),"",16,game.INK,790,CENTER)
	var row:=0
	for step:int in Rules.DOORS:
		var route:=_button(game,Rect2(681,326+row*33,204,30),"",_route.bind(step),TEAL,PAPER,16)
		route.name="Exit"+Rules.DIRECTIONS[step]
		routes[step]=route
		row+=1
	game._button(game.controls,Rect2(0,0,268,72),"Inventory   ·   I",inventory,false,22)
	tonic=game._button(game.controls,Rect2(280,0,254,72),"",game._command.bind(run.POTION),false,21)
	game.special=game._button(game.controls,Rect2(546,0,344,72),"Burst",game._command.bind(1),true,22)

	tonic.add_theme_color_override("font_disabled_color",Color("48555a"))

# Keep the room's input coordinates in its original 660 × 396 space.
# Scaling its Control lets Godot invert the same transform for pointer hits.
func fit(tall:bool) -> void:
	var stacked:bool=tall and arcade.phase in ["ready","playing"]
	var height:=1116. if stacked else 565.
	if arcade.size.y==height:return
	arcade.size.y=height
	arcade.field.scale=Vector2.ONE*(890./660. if stacked else 1.)
	arcade.controls.position.y=1030. if stacked else 479.
	_place(dashboard,Rect2(0,610,890,404) if stacked else Rect2(676,63,214,396))
	_place(area,Rect2(10,615,442,52) if stacked else Rect2(677,65,212,30),27 if stacked else 18)
	_place(arcade.stats,Rect2(464,611,412,96) if stacked else Rect2(677,94,212,64),24 if stacked else 16)
	_place(chart_frame,Rect2(15,670,432,280) if stacked else Rect2(681,160,204,133))
	chart.position=Vector2(23,679) if stacked else Vector2(684,164)
	chart.scale=Vector2.ONE*(2.1 if stacked else 1.)
	_place(counter,Rect2(10,952,442,58) if stacked else Rect2(676,293,214,32),25 if stacked else 16)
	var i:=0
	for step:int in Rules.DOORS:
		_place(routes[step],Rect2(468,710+i*75,404,67) if stacked else Rect2(681,326+i*33,204,30),26 if stacked else 16)
		i+=1

func _place(control:Control,rect:Rect2,pt:=0) -> void:
	if pt:control.add_theme_font_size_override("font_size",pt)
	control.position=rect.position
	control.size=rect.size

func _reflow() -> void:
	if arcade.host.apps.has_method("reflow"):arcade.host.apps.reflow()

func refresh() -> void:
	area.text="F%d  ·  %s"%[run.depth,run.AREAS[run.area()]]
	arcade.stats.text="%d / %d HP   ·   %d / %d XP\n%d gold   ·   ×%.2f score"%[run.hp,run.maximum(),run.xp,run.required(),run.gold,run.multiplier()*.01]
	var exploring:bool=run.draft==run.MAP
	var kind:int=run.rooms[run.cell]
	var action:bool=exploring and (run.event or kind==run.BOSS)
	counter.text=run.ROOMS[kind]+("   ·   %d foes"%run.enemies.size() if run.enemies else "   ·   Clear" if not action else "")
	tonic.disabled=not run.allows(run.POTION)
	tonic.text="Tonic ×%d   ·   +12 HP"%run.tonics
	arcade.special.disabled=not run.allows(1)
	if exploring:
		var verbs:={Rules.CHEST:"Open chest",Rules.TRADER:"Visit trader",Rules.SPRING:"Visit spring",Rules.FORGE:"Use forge",Rules.BOSS:"Descend  +8 HP"}
		arcade.special.text=verbs[kind]+"  ·  Space" if action else "Choose an exit"
	else:arcade.special.text=run.power_name()+("   %.1f s"%(run.cooldown*.05) if run.cooldown>0 else "   ·   Space")
	var state:=[run.room_change,run.draft,run.event,arcade.phase]
	if map_state==state:return
	if map_state.is_empty() or map_state.back()!=arcade.phase:_reflow()
	map_state=state
	chart.queue_redraw()
	for step:int in routes:
		var route:Button=routes[step]
		route.disabled=not run.can_exit(step)
		var label:="Wall"
		if run.connected(step):
			var cell:int=run.cell+step
			label="Clear" if run.seen.has(cell) and run.rooms[cell]!=run.BOSS else run.ROOMS[run.rooms[cell]]
			if run.rooms[cell]==run.BOSS and run.sealed:label="Sealed"
		route.text=Rules.DIRECTIONS[step]+"   ·   "+label
	if arcade.phase in ["playing","ready"]:
		if run.event:arcade.host.notice.text="Walk to the centre or press Space to interact. Each room gives its reward once."
		elif exploring:arcade.host.notice.text="Tap a route or use arrow keys. "+("Find the Warden to break the seal." if run.sealed else "The Guardian’s seal is broken.")
		else:arcade.host.notice.text="Click or use WASD to move. Space casts "+run.power_name()+". Clear the patrol."

func field_guide() -> String:
	return "Dodge marked strikes. Pillars block bolts. Blast red kegs with %s. Visit the Warden, then defeat the Guardian and take the stairs."%run.power_name()

func _position(i:int) -> Vector2:
	return Vector2(19+i%5*40,15+floori(i/5.)*31)

func _minimap() -> void:
	for i in 20:
		if not run.rooms[i]:continue
		for j in [i+1,i+5]:
			if j>=20 or not run.rooms[j] or not run.adjacent(i,j):continue
			var lit:bool=(i==run.cell and run.can_exit(j-i)) or (j==run.cell and run.can_exit(i-j))
			chart.draw_line(_position(i),_position(j),JADE if lit else Color("56778f"),5)
	for i in 20:
		if not run.rooms[i]:continue
		var p:=_position(i)
		var color:=GOLD if i==run.cell else JADE if run.can_exit(i-run.cell) else Color("38566e") if run.seen.has(i) else Color("244157")
		var tint:=NAVY if i==run.cell or run.can_exit(i-run.cell) else ROSE if run.rooms[i] in [Rules.WARDEN,Rules.BOSS] else PAPER
		chart.draw_rect(Rect2(p-Vector2(16,13),Vector2(32,26)),color)
		if i==run.cell:chart.draw_circle(p,7,NAVY)
		elif run.seen.has(i) and run.rooms[i]!=Rules.BOSS:chart.draw_circle(p,3,tint)
		else:Art.symbol(chart,p,run.rooms[i],tint,.67)

func _map_input(input:InputEvent) -> void:
	if not input is InputEventMouseButton or not input.pressed or input.button_index!=MOUSE_BUTTON_LEFT:return
	for step:int in routes:
		if run.connected(step) and _position(run.cell+step).distance_to(input.position)<19:_route(step)

func _route(step:int) -> void:
	if run.can_exit(step):arcade._command(arcade._destination(Rules.DOORS[step]))

func key(k:int) -> bool:
	if run.draft==run.CLASS and arcade.phase=="draft":
		if k in [KEY_1,KEY_2,KEY_3]:_choose(k-KEY_1+1)
		return true
	if k==KEY_I and arcade.phase in ["ready","playing","draft","pack"]:
		inventory()
		return true
	if arcade.phase=="pack" and k==KEY_ENTER:
		inventory()
		return true
	if arcade.phase=="playing" and run.draft==Rules.MAP:
		var directions:={KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-5,KEY_DOWN:5}
		if k in directions:
			_route(directions[k])
			return true
	if arcade.phase!="draft":return false
	if k in [KEY_1,KEY_2,KEY_3,KEY_4]:_choose(k-KEY_1+1)
	return true

func _button(parent:Control,r:Rect2,title:String,fn:Callable,fill:=TEAL,ink:=PAPER,pt:=20) -> Button:
	var b:Button=arcade._button(parent,r,title,fn,false,pt)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lightened(.14),13)
	b.add_theme_color_override("font_disabled_color",Color("a7b6c0"))
	for key_name in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key_name,ink)
	return b

func _panel(parent:Control,area_rect:Rect2,color:Color) -> Panel:
	var p:=Panel.new()
	UI.place(parent,p,area_rect)
	p.add_theme_stylebox_override("panel",UI.box(color,Color.TRANSPARENT,15))
	return p

func inventory() -> void:
	if arcade.phase=="pack":
		pack.hide()
		pack.queue_free()
		arcade.phase=previous_phase
		_reflow()
		if previous_phase=="draft":arcade.overlay.show()
		else:arcade.controls.show()
		arcade.set_process(previous_phase=="playing")
		arcade.host.phone.refresh()
		return
	if arcade.phase not in ["ready","playing","draft"]:return
	previous_phase=arcade.phase
	arcade.phase="pack"
	_reflow()
	arcade.set_process(false)
	arcade.keys.clear()
	arcade.waiting.clear()
	if previous_phase=="draft":arcade.overlay.hide()
	arcade.controls.hide()
	pack=_panel(arcade,Rect2(0,0,890,565),NAVY)
	UI.text(pack,Rect2(28,14,325,52),"Inventory",34,GOLD,830,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(pack,Rect2(276,19,395,45),"%d gold   ·   %d tonics   ·   %d kills"%[run.gold,run.tonics,run.kills],19,JADE,720,CENTER)
	_button(pack,Rect2(683,16,182,50),"Back   ·   I",inventory)
	for i in 3:_item(pack,Rect2(19+i*285,80,280,155),run.gear[i],Rules.SLOTS[i],false)
	var detail:="%d / %d HP    ·    %d damage    ·    %d range    ·    %.2f s per shot    ·    %d bolt%s"%[
		run.hp,run.maximum(),run.damage(),run.reach(),run.period()*.05,1+run.skills[0],"" if not run.skills[0] else "s"]
	UI.text(pack,Rect2(16,235,858,44),detail,19,GOLD,760,CENTER)
	UI.text(pack,Rect2(22,280,318,42),"%s  ·  Lv %d"%[run.CLASSES[run.archetype],run.level],21,JADE,780)
	for i in run.skills.size():
		var rank:int=run.skills[i]
		var card:=_panel(pack,Rect2(19+i%2*159,330+floori(i/2.)*53,153,48),TEAL if rank else Color("182f46"))
		card.tooltip_text=run.EFFECTS[i]
		UI.text(card,Rect2(1,0,151,48),run.SKILLS[i]+(" +%d"%rank if rank else ""),16,PAPER if rank else Color("a1b9c9"),710,CENTER)
	page=0
	_stash(0)
	arcade.host.phone.refresh()

func _stash(by:int) -> void:
	if is_instance_valid(stash_rows):
		stash_rows.hide()
		stash_rows.queue_free()
	stash_rows=Control.new()
	UI.place(pack,stash_rows,Rect2(352,280,518,285))
	page+=by
	var pages:=maxi(1,ceili(run.stash.size()/3.))
	UI.text(stash_rows,Rect2(0,0,290,42),"Pack  ·  %d items"%run.stash.size(),21,JADE,780)
	if pages>1:
		_button(stash_rows,Rect2(297,0,64,40),"‹",_stash.bind(-1)).disabled=page==0
		UI.text(stash_rows,Rect2(361,0,91,40),"%d / %d"%[page+1,pages],17,PAPER,700,CENTER)
		_button(stash_rows,Rect2(452,0,64,40),"›",_stash.bind(1)).disabled=page+1==pages
	if run.stash.is_empty():
		UI.text(stash_rows,Rect2(0,53,516,160),"Stow a find or replace an item.\nYour spare gear stays here for this run.",19,PAPER,650,CENTER)
	for i in range(page*3,mini(page*3+3,run.stash.size())):
		var item:Dictionary=run.stash[i]
		var row:=_button(stash_rows,Rect2(0,50+i%3*70,516,59),"",_inspect.bind(i))
		row.name="Stored%d"%i
		row.disabled=run.draft!=Rules.MAP
		Art.item_icon(row,item.slot,item.quality+1,Vector2(0,-4))
		UI.text(row,Rect2(75,0,335,59),item.name,18,RARITY[item.quality],760)
		UI.text(row,Rect2(410,0,100,59),Rules.SLOTS[item.slot],16,PAPER,680,CENTER)
	UI.text(stash_rows,Rect2(0,251,516,32),"Select an item to compare or swap." if run.draft==Rules.MAP else "Swap gear in a quiet room.",16,JADE,720,CENTER)

func _inspect(i:int) -> void:
	if arcade.phase!="pack" or not run.allows(Rules.PACK+i):return
	inventory()
	arcade._command(Rules.PACK+i)

func _item(panel:Control,rect:Rect2,item:Dictionary,title:String,accent:bool) -> void:
	var card:=_panel(panel,rect,TEAL if accent else Color("203e53"))
	var compact:=rect.size.x<300.
	var rarity:Color=RARITY[item.quality]
	Art.item_icon(card,item.slot,item.quality+1 if item.quality else 0,Vector2(3,3))
	UI.text(card,Rect2(72,5,rect.size.x-78,29),title+"   ·   "+Rules.QUALITIES[item.quality],16 if compact else 19,rarity,720)
	UI.text(card,Rect2(72,32,rect.size.x-74,40),item.name,16 if compact else 22,PAPER,820)
	var lines:=PackedStringArray()
	for i in STATS.size():
		if item.stats[i]:lines.append("%+d %s"%[item.stats[i],STATS[i]])
	if lines.is_empty():lines.append("No bonuses")
	for i in lines.size():
		var w:float=rect.size.x*.5
		var txt:=lines[i]
		UI.text(card,Rect2(w*(i%2),71+floori(i/2.)*26,w,26),txt,16 if compact else 18,ROSE if txt.begins_with("-") else GOLD,740,CENTER)

func _loot(panel:Control) -> void:
	var item:Dictionary=run.pending
	var current:Dictionary=run.gear[item.slot]
	var source:="Pack" if run.from_pack>=0 else "New find"
	UI.text(panel,Rect2(27,13,641,54),source+"   ·   "+Rules.SLOTS[item.slot],32,GOLD,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	_item(panel,Rect2(27,76,408,160),current,"Equipped",false)
	_item(panel,Rect2(455,76,408,160),item,source,true)
	var t:Array=run.totals.duplicate()
	for i in t.size():t[i]+=item.stats[i]-current.stats[i]
	var life:int=run.maximum()+t[Rules.LIFE]-run.totals[Rules.LIFE]
	var pace:int=maxi(3,Rules.PERIOD[run.archetype]-run.skills[2]-t[Rules.HASTE])
	var delay:int=maxi(24,90-12*run.skills[3]-t[Rules.FOCUS])
	var detail:="Damage %d → %d    ·    Shot %.2f → %.2f s    ·    Range %d → %d"%[run.damage(),run.damage()+t[0]-run.totals[0],run.period()*.05,pace*.05,run.reach(),run.reach()+t[2]-run.totals[2]]
	UI.text(panel,Rect2(19,243,852,38),detail,20,JADE,740,CENTER)
	detail="HP %d/%d → %d/%d    ·    Pace %d → %d    ·    Power %.2f → %.2f s"%[run.hp,run.maximum(),mini(run.hp,life),life,run.speed(),run.speed()+t[4]-run.totals[4],maxi(24,90-12*run.skills[3]-run.totals[5])*.05,delay*.05]
	UI.text(panel,Rect2(19,281,852,38),detail,20,PAPER,740,CENTER)
	UI.text(panel,Rect2(19,320,852,42),"Splash hits nearby foes. Chill slows targets. Siphon heals every fifth kill.",17,JADE,680,CENTER)
	for i in 4:
		var choices:=["1   Equip","2   Sell   ·   %d gold"%item.value,"3   Distill a tonic","4   Keep in pack"]
		var b:=_button(panel,Rect2(27+i%2*428,372+floori(i/2.)*88,408,76),choices[i],_choose.bind(i+1),GOLD if not i else TEAL,NAVY if not i else PAPER,21)
		b.name="Choice%d"%(i+1)
	arcade.host.notice.text="Equipping saves replaced loot in your pack. Sell or distill only the item on the right."

func prompt() -> void:
	arcade._cover("draft","","")
	arcade.host.game.sound.play_effect("complete" if run.draft==run.SKILL else "tap")
	var panel:=_panel(arcade.overlay,Rect2(0,0,890,565),NAVY)
	if run.draft==run.CLASS:
		_classes(panel)
		arcade.host.phone.refresh()
		return
	_button(panel,Rect2(682,16,183,48),"Inventory   ·   I",inventory)
	if run.draft==run.LOOT:_loot(panel)
	else:_cards(panel)
	arcade.host.phone.refresh()

func _classes(panel:Control) -> void:
	UI.text(panel,Rect2(28,13,640,63),"Choose your class",34,GOLD,840,HORIZONTAL_ALIGNMENT_LEFT,true)
	_button(panel,Rect2(684,18,182,50),"‹ Games",arcade._menu)
	for i in 3:
		var tint:Color=ACCENTS[i]
		var b:=_button(panel,Rect2(22+i*287,94,272,448),"",_choose.bind(i+1),NAVY.lerp(tint,.13))
		b.name="Class%d"%(i+1)
		UI.text(b,Rect2(14,4,244,42),"0%d    /    %s"%[i+1,["MID RANGE","FRONT LINE","LONG RANGE"][i]],16,tint,770,CENTER)
		Art.item_icon(b,i,4,Vector2(101,48))
		UI.text(b,Rect2(6,112,260,54),Rules.CLASSES[i],29,PAPER,840,CENTER,true)
		UI.text(b,Rect2(4,167,264,39),"%d HP   ·   %d hit   ·   %d reach"%[Rules.HEALTH[i],Rules.POWER[i],Rules.RANGE[i]],18,tint,760,CENTER)
		UI.text(b,Rect2(4,203,264,38),PASSIVES[i],18,PAPER,600,CENTER)
		UI.block(b,Rect2(24,251,224,2),Color(tint,.35))
		UI.text(b,Rect2(4,265,264,45),Rules.POWERS[i],23,tint,820,CENTER)
		UI.text(b,Rect2(4,312,264,100),SPECIALS[i],19,PAPER,630,CENTER)
	arcade.host.notice.text="Select a class or press 1, 2 or 3. Combat waits for your first move."

func _cards(panel:Control) -> void:
	var title:=""
	var subtitle:=""
	var names:Array=[]
	var details:Array=[]
	match run.draft:
		Rules.SKILL:
			title="Choose a skill"
			subtitle="Level %d   ·   Skills stack for the rest of this run."%run.level
			for i in run.options:
				names.append(run.SKILLS[i])
				details.append(run.EFFECTS[i])
		Rules.MARKET:
			title="The tide trader"
			subtitle="%d gold   ·   The trader leaves after this visit."%run.gold
			names=["Learn","Tonic","Pass"]
			details=["12 gold   ·   Choose an extra skill.","5 gold   ·   Heal 12 HP during combat.","Keep your gold and leave the stall."]
		Rules.SPRING:
			title="The salt spring"
			subtitle="%d / %d HP   ·   The water grants one blessing per floor."%[run.hp,run.maximum()]
			names=["Drink","Bottle the water","Blood oath"]
			details=["Restore up to 16 HP." if run.hp<run.maximum() else "Already at full health.",
				"Carry a tonic to restore up to 12 HP in combat.",
				"Sacrifice 6 HP to learn a skill." if run.hp>6 else "You need at least 7 HP for the oath."]
		Rules.FORGE:
			title="The tide forge"
			subtitle="Choose a slot. The smith makes one new piece for you to inspect."
			names=Rules.SLOTS.duplicate()
			details=["Heavy hits, rapid fire or splash damage.","Protection, movement or healing.","Long range, frost or blast radius."]
	UI.text(panel,Rect2(27,17,641,52),title,32,GOLD,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(panel,Rect2(28,74,834,52),subtitle,20,PAPER,680)
	for i in 3:
		var allowed:bool=run.allows(i+1)
		var b:=_button(panel,Rect2(27,143+i*133,836,115),"",_choose.bind(i+1))
		b.name="Choice%d"%(i+1)
		b.disabled=not allowed
		var tint:=GOLD if allowed else Color("9bb2bb")
		UI.text(b,Rect2(12,12,69,91),str(i+1),32,tint,840,CENTER)
		UI.text(b,Rect2(92,9,719,50),names[i],25,tint,800)
		UI.text(b,Rect2(92,58,719,43),details[i],20,PAPER if allowed else tint,680)
	arcade.host.notice.text="Pick 1, 2 or 3. The clock waits while you decide."

func _choose(action:int) -> void:
	if arcade.phase!="draft" or not run.allows(action):return
	run.tick(action)
	chart.queue_redraw()
	arcade.field.crypt.queue_redraw()
	if run.ended:
		arcade._finish()
		return
	arcade._resume()
	if run.draft>=0:prompt()
