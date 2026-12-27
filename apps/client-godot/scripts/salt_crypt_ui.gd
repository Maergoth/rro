extends RefCounted
## Uses the arcade's logical 890 × 565 canvas. Rotating a handheld scales
## this one live canvas, including any pending route, item or skill choice.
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
var pack:Control
var previous_phase:=""

func setup(game) -> void:
	arcade=game
	run=game.run
	area=UI.text(game,Rect2(681,64,204,80),"",20,game.INK,840,CENTER)
	game.stats.position=Vector2(679,144)
	game.stats.size=Vector2(208,110)
	game.stats.add_theme_font_size_override("font_size",18)
	chart=Control.new()
	UI.place(game,chart,Rect2(695,257,176,118))
	chart.draw.connect(_minimap)
	counter=UI.text(game,Rect2(679,375,208,84),"",18,game.INK,740,CENTER)
	game._button(game.controls,Rect2(0,0,268,72),"Inventory   ·   I",inventory,false,22)
	tonic=game._button(game.controls,Rect2(280,0,254,72),"",game._command.bind(run.POTION),false,21)
	game.special=game._button(game.controls,Rect2(546,0,344,72),"Burst",game._command.bind(1),true,22)

func refresh() -> void:
	area.text="Floor %d\n%s"%[run.depth,run.AREAS[run.area()]]
	arcade.stats.text="%s\n%d / %d HP   ·   %d foes\n%d / %d XP"%[run.CLASSES[run.archetype],run.hp,run.maximum(),run.enemies.size(),run.xp,run.required()]
	counter.text="%s   ·   %d gold\n%s   ·   ×%.2f"%[run.ROOMS[run.rooms[run.cell]],run.gold,run.HALLS[run.layout],run.multiplier()*.01]
	tonic.disabled=not run.allows(run.POTION)
	tonic.text="Tonic ×%d   ·   +12 HP"%run.tonics
	arcade.special.disabled=run.cooldown>0
	arcade.special.text=run.power_name()+("   %.1f s"%(run.cooldown*.05) if run.cooldown>0 else "   ·   Space")

func field_guide() -> String:
	return "Step off charge lines. Pillars stop bolts and stun ramming beasts. Trigger red kegs with %s to blast a crowd."%run.power_name()

func _minimap() -> void:
	for i in 20:
		if not run.rooms[i]:continue
		var pos:=Vector2(i%5*35,floori(i/5.)*29)
		var color:Color=arcade.SEA if run.seen.has(i) else Color("c4b39e")
		if i==run.cell:color=arcade.INK
		chart.draw_rect(Rect2(pos,Vector2(32,26)),color)
		if i==run.cell:chart.draw_circle(pos+Vector2(16,13),7,GOLD)
		elif run.rooms[i] in [run.BOSS,run.WARDEN]:
			Art.symbol(chart,pos+Vector2(16,13),run.rooms[i],PAPER if run.seen.has(i) else NAVY,.65)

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
	if arcade.phase!="draft":return false
	if run.draft==run.MAP:
		var directions:={KEY_A:-1,KEY_LEFT:-1,KEY_D:1,KEY_RIGHT:1,KEY_UP:-5,KEY_W:-5,KEY_DOWN:5,KEY_S:5}
		if k==KEY_ENTER:_choose(run.STAIRS)
		elif k in directions:_choose(run.cell+1+directions[k])
	elif k in [KEY_1,KEY_2,KEY_3]:_choose(k-KEY_1+1)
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
		if previous_phase=="draft":arcade.overlay.show()
		else:arcade.controls.show()
		arcade.set_process(previous_phase=="playing")
		arcade.host.phone.refresh()
		return
	if arcade.phase not in ["ready","playing","draft"]:return
	previous_phase=arcade.phase
	arcade.phase="pack"
	arcade.set_process(false)
	arcade.keys.clear()
	arcade.waiting.clear()
	if previous_phase=="draft":arcade.overlay.hide()
	arcade.controls.hide()
	pack=_panel(arcade,Rect2(0,0,890,565),NAVY)
	UI.text(pack,Rect2(28,14,325,52),"Inventory",34,GOLD,830,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(pack,Rect2(276,19,395,45),"%d gold   ·   %d tonics   ·   %d kills"%[run.gold,run.tonics,run.kills],19,JADE,720,CENTER)
	_button(pack,Rect2(683,16,182,50),"Back   ·   I",inventory)
	for i in 3:
		_item(pack,Rect2(26+i*282,85,272,145),i,run.gear[i],run.SLOTS[i],run.draft==run.LOOT and run.slot==i)
	var detail:="%d / %d HP    ·    %d damage    ·    %d range    ·    %.2f s per shot    ·    %d bolt%s"%[
		run.hp,run.maximum(),run.damage(),run.reach(),run.period()*.05,1+run.skills[0],"" if not run.skills[0] else "s"]
	UI.text(pack,Rect2(26,238,838,53),detail,19,GOLD,760,CENTER)
	UI.text(pack,Rect2(26,295,285,35),"%s   ·   Lv %d"%[run.CLASSES[run.archetype],run.level],22,JADE,780)
	if run.draft==run.LOOT:
		UI.text(pack,Rect2(314,295,550,35),"Comparing with "+_gear_name(run.slot,run.rank),20,GOLD,730,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		UI.text(pack,Rect2(314,295,550,35),"%s   ·   %s damage %d"%[PASSIVES[run.archetype],run.power_name(),run.damage()+3],18,GOLD,730,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in run.skills.size():
		var rank:int=run.skills[i]
		var card:=_panel(pack,Rect2(26+i%2*424,342+floori(i/2.)*51,413,45),TEAL if rank else Color("182f46"))
		card.tooltip_text=run.EFFECTS[i]
		UI.text(card,Rect2(16,0,317,45),run.SKILLS[i],19,PAPER if rank else Color("9caebc"),710)
		UI.text(card,Rect2(330,0,64,45),"+%d"%rank if rank else "—",18,GOLD if rank else Color("9caebc"),800,CENTER)
	arcade.host.phone.refresh()

func _gear_name(slot:int,rank:int) -> String:
	return run.PREFIX[rank]+" "+run.SLOTS[slot]

func _item(panel:Control,rect:Rect2,slot:int,rank:int,title:String,accent:bool) -> void:
	var card:=_panel(panel,rect,TEAL if accent else Color("203e53"))
	var compact:=rect.size.x<300.
	var left:=76. if compact else 91.
	var width:=rect.size.x-left-6.
	Art.item_icon(card,slot,rank,Vector2(3. if compact else 12.,17.))
	UI.text(card,Rect2(left,10,width,34),"%s   ·   Rank %d"%[title,rank],17 if compact else 20,JADE,720)
	UI.text(card,Rect2(left,42,width,44),_gear_name(slot,rank),20 if compact else 26,PAPER,820)
	var bonus:="Starter gear" if rank==0 else "+%d %s"%[rank*Rules.BONUS[slot],["bolt & power damage","maximum HP","bolt range"][slot]]
	UI.text(card,Rect2(6,89,rect.size.x-12,40),bonus,18 if compact else 20,GOLD,720,CENTER)

func _loot(panel:Control) -> void:
	var slot:int=run.slot
	var rank:int=run.rank
	var prior:int=run.gear[slot]
	var found:=_gear_name(slot,rank)
	var current:=_gear_name(slot,prior)
	var source:="Chest" if run.rooms[run.cell]==run.CHEST else "Drop"
	UI.text(panel,Rect2(27,13,641,54),source+"   ·   "+run.SLOTS[slot]+" slot",32,GOLD,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	_item(panel,Rect2(27,79,408,137),slot,prior,"Equipped",false)
	_item(panel,Rect2(455,79,408,137),slot,rank,"Found",true)
	# Preview the totals with skills applied, including the current health
	# floor when a lower-rank mantle replaces a stronger one.
	var delta:int=run.gear_delta()
	var verdict:="Same stats"
	if delta:
		verdict=("%s   ·   %+d %s"%["Upgrade" if delta>0 else "Downgrade",delta,["damage","maximum HP","bolt range"][slot]])
	var tint:=JADE if delta>0 else ROSE if delta<0 else GOLD
	UI.text(panel,Rect2(27,221,836,44),verdict,26,tint,810,CENTER)
	var detail:=""
	match slot:
		0:
			var bolt:int=run.damage()
			detail="Bolt damage  %d → %d      ·      %s damage  %d → %d"%[bolt,bolt+delta,run.power_name(),bolt+3,bolt+3+delta]
		1:detail="Health  %d / %d → %d / %d"%[run.hp,run.maximum(),run.equipped_hp(),run.maximum()+delta]
		2:detail="Bolt range  %d → %d"%[run.reach(),run.reach()+delta]
	UI.text(panel,Rect2(27,265,836,42),detail,22,PAPER,730,CENTER)
	var equip:=_button(panel,Rect2(27,321,836,96),"",_choose.bind(1),GOLD,NAVY)
	equip.name="Choice1"
	UI.text(equip,Rect2(8,4,820,46),"1   Equip "+found,26,NAVY,830,CENTER)
	UI.text(equip,Rect2(8,48,820,40),"Replaces "+current,20,NAVY,690,CENTER)
	for i in 2:
		var keep:=_button(panel,Rect2(27+i*428,432,408,108),"",_choose.bind(2+i))
		keep.name="Choice%d"%(2+i)
		UI.text(keep,Rect2(6,9,396,46),"%d   Keep %s"%[2+i,current],22,PAPER,820,CENTER)
		var reward:="Salvage the drop for %d gold"%(rank*3) if i==0 else "Distill the drop into a tonic"
		UI.text(keep,Rect2(6,56,396,40),reward,19,JADE,680,CENTER)
	arcade.host.notice.text="Equip the new item with 1, or keep your gear and use the drop for gold (2) or healing (3)."

func prompt() -> void:
	arcade._cover("draft","","")
	arcade.host.game.sound.play_effect("complete" if run.draft==run.SKILL else "tap")
	var panel:=_panel(arcade.overlay,Rect2(0,0,890,565),NAVY)
	if run.draft==run.CLASS:
		_classes(panel)
		arcade.host.phone.refresh()
		return
	_button(panel,Rect2(682,16,183,48),"Inventory   ·   I",inventory)
	if run.draft==run.MAP:_map(panel)
	elif run.draft==run.LOOT:_loot(panel)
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

func _map(panel:Control) -> void:
	var desc:bool=run.allows(run.STAIRS)
	var title:="Floor %d   ·   %s"%[run.depth,run.AREAS[run.area()]]
	UI.text(panel,Rect2(26,12,630,57),title,32,GOLD,830,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(panel,Rect2(26,70,850,43),"Choose a neighboring room. Each new room adds danger and +0.12× score.",20,PAPER,660)
	var locations:=[]
	for i in 20:locations.append(Vector2(83+i%5*126,178+floori(i/5.)*100))
	for i in 20:
		if not run.rooms[i]:continue
		for j in [i+1,i+5]:
			if j>=20 or not run.rooms[j] or not run.adjacent(i,j):continue
			var offset:Vector2=locations[j]-locations[i]
			UI.block(panel,Rect2(locations[i]-Vector2(3,3),offset+Vector2(6,6)),Color("496477"))
	for i in 20:
		var kind:int=run.rooms[i]
		if not kind:continue
		var known:bool=run.seen.has(i)
		var valid:bool=run.allows(i+1)
		var visible_kind:bool=known or valid or kind in [run.WARDEN,run.BOSS]
		var color:=GOLD if i==run.cell else JADE if valid else Color("28465b") if known else Color("1c354d")
		var tint:=NAVY if valid or i==run.cell else PAPER if known else ROSE if kind in [run.WARDEN,run.BOSS] else Color("8da8bc")
		var b:=_button(panel,Rect2(locations[i]-Vector2(56,42),Vector2(112,84)),"",_choose.bind(i+1),color,tint)
		b.name="Room%d"%i
		b.disabled=not valid
		b.add_theme_stylebox_override("disabled",b.get_theme_stylebox("normal"))
		var text:String="Here" if i==run.cell else "Clear" if known else run.ROOMS[kind] if visible_kind else "Unknown"
		UI.text(b,Rect2(2,44,108,33),text,17,tint,760,CENTER)
		var icon:int=kind if visible_kind else 0
		b.draw.connect(Art.symbol.bind(b,Vector2(56,25),icon,tint,1.))
	var side:=_panel(panel,Rect2(662,137,203,381),Color("203e53"))
	UI.text(side,Rect2(4,10,195,54),"×%.2f"%(run.multiplier()*.01),30,GOLD,840,CENTER)
	UI.text(side,Rect2(5,61,193,107),"%d rooms\n%d / %d HP\n%d gold"%[run.visited,run.hp,run.maximum(),run.gold],20,PAPER,700,CENTER)
	if desc:
		_button(side,Rect2(12,182,179,97),"Descend\n+8 HP",_choose.bind(run.STAIRS),GOLD,NAVY,21)
	else:
		var goal:="Find the Warden\nto open the seal." if run.sealed else "Seal broken.\nDefeat the\nGuardian."
		if run.seen.has(run.rooms.find(run.BOSS)):goal="Return to the\nGuardian room\nto descend."
		UI.text(side,Rect2(4,171,195,117),goal,19,JADE,740,CENTER)
	_button(side,Rect2(10,305,183,59),"Finish and save",arcade._finish,TEAL,PAPER,18)
	arcade.host.notice.text="Choose a lit room or use WASD. Retracing a cleared room gives no extra points."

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
			details=["12 gold   ·   Choose an extra skill.","5 gold   ·   Heal 12 HP during combat.","Keep your gold and return to the map."]
		Rules.SPRING:
			title="The salt spring"
			subtitle="%d / %d HP   ·   The water grants one blessing per floor."%[run.hp,run.maximum()]
			names=["Drink","Bottle the water","Blood oath"]
			details=["Restore up to 16 HP." if run.hp<run.maximum() else "Already at full health.",
				"Carry a tonic to restore up to 12 HP in combat.",
				"Sacrifice 6 HP to learn a skill." if run.hp>6 else "You need at least 7 HP for the oath."]
		Rules.FORGE:
			title="The tide forge"
			subtitle="Temper one item for free. The embers fade after a single use."
			for i in 3:
				var tier:int=run.gear[i]
				var item:=_gear_name(i,tier)
				if tier>=10:
					names.append("Keep "+item)
					details.append("Already at maximum rank. Salvage the ingot for 6 gold.")
				else:
					names.append(item+"   →   "+_gear_name(i,tier+1))
					details.append(["+1 bolt and power damage","+5 current and maximum HP","+12 bolt range"][i])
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
