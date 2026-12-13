extends Control

# The same tree builds a new hire and trains a veteran. The server validates
# ordered prerequisites and the complete spend in one transaction.
const BLUE=Color("114565")
const MID=Color("466d81")
const GREEN=Color("007e75")
const LIME=Color("beef69")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const TEAL=Color("bdeede")
const ORANGE=Color("ffe4a3")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const Atlas=preload("res://scripts/atlas_ui.gd")
const GOLD=Color("ffcf80")
const MINT=Color("8ef1d4")
const NAVY=Color("0e243d")
const CARD_SIZE=Vector2(424,232)
const DIRECTIONS={
	"host-busser":"Seat guests, clear tables and keep the line moving.",
	"server":"Take orders, deliver drinks and win back unhappy guests.",
	"cook":"Prep ingredients and time each dish for pickup.",
	"dishwasher":"Sort racks, run wash cycles and keep clean plates in reach.",
	"chef":"Call tickets and catch mistakes before plates go out.",
	"manager":"Assign the crew, handle complaints and resolve incidents.",
	"owner":"Set menu prices, review costs and plan upgrades."
}
var ui
var profile: Dictionary
var roles: Array

var roles_by_id: Dictionary={}
var skills: Dictionary={}
var learned: Array=[]
var choices: Array=[]
var strengths: Array=[]
var role_id: String=""
var base: Control
var tip: Label
var next: Button
var preset_buttons: Array[Button]=[]
var page:="roles"
var direction:=""
var preset_index:=-1
var mixing:=false
var preset_skills:=[]
var save: Button
var role_buttons: Dictionary={}
var nodes: Dictionary={}
var attributes: Dictionary={}
var stat_buttons: Dictionary={}
var hover_card: Panel
var hover_source: Button
var focus_targets: Dictionary={}
var mastery:=0
var invested:=0
var traits: Dictionary
var saving:=false

func setup(parent) -> void:
	ui=parent
	profile=ui.data.character

	roles=ui.data.content.roles
	for a in ui.data.content.attributes:attributes[a.id]=a
	for r in roles:
		roles_by_id[r.id]=r
		for skill in r.skills:skills[skill.id]=skill
	for pair in profile.unlockedSkills:learned.append(pair.skillId)
	redraw()

func choose_direction() -> void:
	base=ui.panel(self,Rect2(124,112,1352,676),WHITE,47,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(48,28,710,37),"2   /   STARTING ROLE" if not mixing else "SKILLS   /   SWITCH ROLE",17,GREEN,870)
	ui.label(base,Rect2(46,67,1010,63),"Where do you want to start?" if not mixing else "Which skills do you want to edit?",42,BLUE,880)
	ui.label(base,Rect2(49,132,1238,42),"Choose a role to see three starting builds. You can work any duty later." if not mixing else "You keep your choices. All seven roles share your five starting skill points.",20,MID,620)
	ui.button(base,Rect2(1085,47,221,50),"Edit appearance" if not mixing else "Back",ui.game.show_creator if not mixing else change_page.bind("skills"),PALE,BLUE,17)
	var i:=0
	for key in DIRECTIONS:
		var x:=45+i*320 if i<4 else 205+(i-4)*320
		var y:=203 if i<4 else 418
		var b: Button=ui.button(base,Rect2(x,y,302,195),"",select_role.bind(key),PALE,BLUE,17,"",28)
		ui.mark(b,21,21,55,key,TEAL,BLUE)
		ui.label(b,Rect2(89,22,175,53),title_for(key),22,BLUE,840)
		ui.label(b,Rect2(260,22,24,53),"›",31,GREEN,700,CENTER)
		var intro: Label=ui.label(b,Rect2(23,92,256,88),DIRECTIONS[key],18,MID,610)
		intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		intro.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		role_buttons[key]=b
		remember_focus(b,key)
		i+=1


# Presets are ordered purchases. Each entry must satisfy the previous
# skill in its own branch. The server checks the complete draft on submit.
const STARTERS:=[
	[0,1,4,5,12],
	[0,12,13,14],
	[0,4,12,20,21]
]
const PAIRS:={
	"manager":["organization composure","empathy memory","composure stamina"],
	"owner":["empathy organization","memory composure","organization mechanical"],
	"server":["memory empathy","memory coordination","empathy composure"],
	"dishwasher":["stamina organization","coordination mechanical","composure stamina"],
	"chef":["palate organization","composure memory","empathy organization"],
	"cook":["coordination composure","organization palate","stamina coordination"],
	"host-busser":["empathy memory","organization stamina","empathy composure"]
}

func branch_name(branch: Dictionary) -> String:
	return "Drinks" if role_id=="server" and branch.id=="timing" else branch.label

func select_role(id: String) -> void:
	if mixing:
		role_id=id
		change_page("skills")
		return
	if id!=direction:
		direction=id
		preset_index=-1
	role_id=id
	change_page("presets")

func choose_preset(i: int) -> void:
	if i!=preset_index:
		preset_index=i
		strengths=Array(PAIRS[direction][i].split(" "))
		choices.clear()
		for index in STARTERS[i]:
			choices.append(roles_by_id[direction].skills[index].id)
		preset_skills=choices.duplicate()
	change_page("stats")

func change_page(to: String) -> void:
	if saving:return
	page=to
	mixing=to=="mix"
	if page in ["stats","presets"]:role_id=direction
	redraw()

func header(step: String,heading: String,help: String) -> void:
	base=ui.panel(self,Rect2(112,66,1376,768),WHITE,47,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(49,30,790,32),step+"    /    "+title_for(role_id).to_upper(),17,GREEN,840)
	ui.label(base,Rect2(46,64,920,68),heading,43,BLUE,890)
	ui.label(base,Rect2(49,137,1260,43),help,20,MID,600)

func presets() -> void:
	var role: Dictionary=roles_by_id[direction]
	header("3   /   PRESET","Choose a starting build","Each build selects two strengths and spends five skill points. You can change both in the next steps.")
	preset_buttons.clear()
	for i in 3:
		var branch: Dictionary=role.branches[i]
		var names: PackedStringArray=[]
		for key in PAIRS[direction][i].split(" "):names.append(attributes[key].label)
		var b: Button=ui.button(base,Rect2(49+432*i,211,414,409),"",choose_preset.bind(i),TEAL if i==preset_index else PALE,BLUE,17,"",32)
		preset_buttons.append(b)
		ui.mark(b,29,28,62,role_id,[TEAL,ORANGE,LIME][i],BLUE)
		ui.label(b,Rect2(28,106,362,47),branch_name(branch),27,BLUE,870)
		var desc: String="Take drink orders and time each pour." if branch_name(branch)=="Drinks" else branch.description
		var line: Label=ui.label(b,Rect2(30,157,354,85),desc,20,MID,590)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		ui.label(b,Rect2(30,247,350,29),"STRENGTHS",15,GREEN,820)
		ui.label(b,Rect2(30,276,361,40),"  +  ".join(names),19,BLUE,770)
		var band: Panel=ui.panel(b,Rect2(24,331,366,54),LIME if i==preset_index else WHITE,27)
		ui.label(band,Rect2(0,0,366,54),"Keep my changes   ›" if i==preset_index else "Use build   ›",19,BLUE,780,CENTER)
	ui.button(base,Rect2(49,665,237,60),"Back to roles",change_page.bind("roles"),PALE)
	if preset_index>=0:ui.label(base,Rect2(318,665,987,60),"Choosing a different build replaces your draft.",18,MID)

func remaining() -> int:
	var points:=int(profile.skillPoints)
	for key in choices:points-=int(skills[key].cost)
	return points

func title_for(id: String) -> String:
	return "Business" if id=="owner" else roles_by_id[id].label

func stat_value(key: String) -> int:
	return 75 if key in strengths else 50

# Match LiveService.attributeBonus. Only round the final score, including
# negative half steps where JavaScript's Math.round rounds towards zero.
func weighted_fit() -> float:
	var weights: Dictionary=roles_by_id[role_id].attributeWeights
	var keys:=weights.keys()
	keys.sort()
	var total:=0.0
	var value:=0.0
	for key in keys:
		total+=float(weights[key])
		value+=stat_value(key)*float(weights[key])
	return value/total if total>0 else 50.0

func stat_score() -> int:
	return floori((weighted_fit()-55.0)/5.0+0.5)

func signed_points(n: int) -> String:
	return ("+" if n>0 else "")+str(n)

func mastery_for(level: int,spent: int) -> int:
	return mini(16,mini(6,level-1)+mini(6,spent)+floori(spent/6.0))

func remember_focus(b: Button,key: String) -> void:
	b.set_meta("training_key",key)
	focus_targets[key]=b

func watch(b: Button,key: String,focus_key:="") -> void:
	b.mouse_entered.connect(show_detail.bind(b,key))
	b.focus_entered.connect(show_detail.bind(b,key))
	b.mouse_exited.connect(hide_detail.bind(b))
	b.focus_exited.connect(hide_detail.bind(b))
	remember_focus(b,focus_key if focus_key else key)


func build_stats(role: Dictionary) -> void:
	header("4   /   STATS","Choose two strengths","A strength starts at 75 instead of 50. Choose another to swap out your oldest selection.")
	var keys: Array=role.attributeWeights.keys()
	keys.sort_custom(func(first,second):return role.attributeWeights[first]>role.attributeWeights[second])
	keys.append("mastery")
	for i in keys.size():
		var key: String=keys[i]
		var is_rank:=key=="mastery"
		var strong: bool=key in strengths
		var b: Button=ui.button(base,Rect2(49+432*(i%3),210+163*floori(i/3.),414,145),"",show_mastery if is_rank else toggle_stat.bind(key),BLUE if is_rank else TEAL if strong else PALE,BLUE,18,"",29)
		ui.label(b,Rect2(24,14,278,50),"Mastery" if is_rank else attributes[key].label,24,WHITE if is_rank else BLUE,810)
		ui.label(b,Rect2(295,14,92,50),str(mastery) if is_rank else str(stat_value(key)),31,LIME if is_rank else GREEN,860,HORIZONTAL_ALIGNMENT_RIGHT)
		if is_rank:
			ui.label(b,Rect2(25,77,363,43),"Grows as you learn skills",18,WHITE,620)
		else:
			var mark: Panel=ui.panel(b,Rect2(23,76,164,43),GREEN if strong else WHITE,22)
			ui.label(mark,Rect2(0,0,164,43),"✓  Strength" if strong else "Choose",17,WHITE if strong else MID,730,CENTER)
			ui.label(b,Rect2(192,76,192,43),"%d%% of role fit"%roundi(100*role.attributeWeights[key]),16,MID,660,HORIZONTAL_ALIGNMENT_RIGHT)
		watch(b,key)
		stat_buttons[key]=b
	var selected:=PackedStringArray()
	for key in strengths:selected.append(attributes[key].label)
	ui.label(base,Rect2(50,553,1250,59),"Chosen   %d / 2     ·     "%strengths.size()+"   +   ".join(selected),23,BLUE,770)
	ui.button(base,Rect2(49,665,237,60),"Back to builds",change_page.bind("presets"),PALE)
	ui.label(base,Rect2(314,665,643,60),"Hover or focus a stat to see what it does.",18,MID)
	next=ui.button(base,Rect2(964,665,362,60),"Next   ›   Skills" if strengths.size()==2 else "Choose two strengths",change_page.bind("skills"),LIME if strengths.size()==2 else PALE,BLUE,21)
	next.disabled=strengths.size()!=2

func show_mastery() -> void:
	show_detail(stat_buttons.mastery,"mastery")

func hide_detail(b: Button) -> void:
	if b!=hover_source:return
	if is_instance_valid(hover_card):
		hover_card.hide()
		hover_card.queue_free()
	hover_card=null
	hover_source=null

func show_detail(b: Button,key: String) -> void:
	if hover_source==b:return
	hide_detail(hover_source)
	hover_source=b
	# Keep the whole card inside the sheet and leave the source unobstructed.
	# The panel and all children ignore pointer input, even above other nodes.
	var source:=b.get_global_rect()
	source.position-=base.global_position
	var x:=source.end.x+16
	if x+CARD_SIZE.x>base.size.x-16:x=source.position.x-CARD_SIZE.x-16
	var y:=clampf(source.get_center().y-CARD_SIZE.y/2,16,base.size.y-CARD_SIZE.y-16)
	hover_card=ui.panel(base,Rect2(Vector2(x,y).round(),CARD_SIZE),NAVY,20)
	var style:=Atlas.box(NAVY,Color("c9a162"),20,2)
	style.shadow_color=Color("08223555")
	style.shadow_size=16
	style.shadow_offset=Vector2(0,6)
	hover_card.add_theme_stylebox_override("panel",style)
	Atlas.mark(hover_card,role_id,22,24,38,GOLD)
	Atlas.block(hover_card,Rect2(22,79,380,1),Color("725f45"))
	if key=="mastery":
		detail_lines("Role progression","Mastery",
			"Each rank adds 1 to all actions and cuts the penalty for covering this role by 1.",
			"Current effect   %s per action"%signed_points(mastery-8),
			"Earn ranks through role levels and skill points.")
	elif key in attributes:
		var weight:=float(roles_by_id[role_id].attributeWeights.get(key,0))
		var points:=stat_value(key)
		var contribution:="%d × %d%% = %.2f toward role fit"%[points,roundi(weight*100),points*weight]
		var scoring:="Current fit %.2f gives %s per action."%[weighted_fit(),signed_points(stat_score())]
		detail_lines("Strength" if key in strengths else "Attribute",attributes[key].label,attributes[key].description,contribution,scoring)
	else:
		skill_detail(key)

func detail_lines(kind: String,heading: String,body: String,effect: String,hint: String) -> void:
	ui.label(hover_card,Rect2(75,12,329,26),title_for(role_id).to_upper()+"    /    "+kind.to_upper(),15,GOLD,790)
	ui.label(hover_card,Rect2(74,36,330,35),heading,22,WHITE,820)
	var text: Label=ui.label(hover_card,Rect2(22,83,380,55),body,17,Color("d9e9f5"),560)
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var band: Panel=ui.panel(hover_card,Rect2(16,142,392,39),Color("154254"),11)
	ui.label(band,Rect2(4,0,384,39),effect,17,MINT,750,CENTER)
	var footer: Label=ui.label(hover_card,Rect2(17,183,390,42),hint,16,GOLD,660,CENTER)
	footer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func skill_detail(key: String) -> void:
	var skill: Dictionary=skills[key]
	var branch: String="Fundamentals"
	for track in roles_by_id[role_id].branches:
		if track.id==skill.branch:branch="Drinks" if role_id=="server" and track.id=="timing" else track.label
	var kind: String=skill.effect.type
	var body: String
	match kind:
		"perception","stress":body="If you act late, this restores lost score up to the lateness penalty."
		"safety","recovery":body="Lose fewer points when a controlled action misses its timing window."
		"handoff","cross-training":body="Lose fewer points when you take a task for this role from another duty."
		"speed":body="Score more on the controlled choice, even when your timing is off."
		"capacity":body="Score more when you take a risky option instead of the controlled choice."
		"capstone":body="Boost every action in this role across all branches, including risky choices."
		_:body=skill.description
	match key:
		"server-recovery-1":body="Notice tables asking for more up to 20 seconds earlier per rank."
		"cook-stations-1","cook-stations-4":body="Read the crust near doneness and sense when Cook tickets are due."
		"chef-expo-1":body="Sense Chef deadlines sooner. Higher ranks give earlier warning."
	var hint:=skill_cost(skill.cost)+"   ·   Select to learn"
	if key in learned:hint="Already learned"
	elif key in choices:hint="Selected   ·   Refund also removes later skills"
	elif skill.requires and not skill.requires in learned+choices:hint="Requires "+str(skills[skill.requires].label)
	elif skill.cost>remaining():hint="Free up "+skill_cost(skill.cost)+" first."
	detail_lines(branch,skill.label,body,profile.training.effectText.get(kind,""),hint)

func preview() -> String:
	var count: Dictionary={}
	var branches: Dictionary={}
	for key in learned+choices:
		var skill: Dictionary=skills[key]
		var id: String=skill.effect.roleId
		count[id]=count.get(id,0)+skill.cost
		if skill.branch!="fundamentals":
			var k:=id+"."+str(skill.branch)
			branches[k]=branches.get(k,0)+skill.cost
	if count.is_empty():return "Rookie"
	var leaders:=count.keys()
	leaders.sort_custom(func(a,b):return count[a]>count[b])
	var first: String=leaders[0]
	if leaders.size()>1 and count[first]==count[leaders[1]]:return "All-rounder"
	var best:=0
	var branch: String=""
	for b in roles_by_id[first].branches:
		var n:=int(branches.get(first+"."+b.id,0))
		if n>best:branch= "Drinks" if first=="server" and b.id=="timing" else b.label
		elif n==best:branch=""
		best=maxi(best,n)
	return title_for(first)+("  ·  "+branch if branch else "")


func skill_cost(amount: int) -> String:
	return str(amount)+(" skill point" if amount==1 else " skill points")

func build_skills(role: Dictionary) -> void:
	header("5   /   SKILLS","Customize your skills","Start at the top of a column. Select a green skill to refund it and everything below it.")
	ui.button(base,Rect2(1091,55,236,59),"Other roles",change_page.bind("mix"),PALE,BLUE,18)
	var branch_list: Array=[{"id":"fundamentals","label":"Fundamentals"}]+role.branches
	for i in branch_list.size():
		var branch: Dictionary=branch_list[i]
		var x:=48+324*i
		var track: Panel=ui.panel(base,Rect2(x,195,307,342),PALE,27)
		ui.label(track,Rect2(4,7,299,49),branch_name(branch),20,BLUE,830,CENTER)
		var j:=0
		# The fourth skill on each path costs six cumulative skill points.
		for skill in role.skills:
			if skill.branch!=branch.id or j>=3:continue
			var key: String=skill.id
			var draft: bool=key in choices
			var unlocked: bool=not skill.requires or skill.requires in choices
			var available: bool=unlocked and remaining()>=skill.cost
			var y:=63+91*j
			if j:ui.panel(track,Rect2(151,y-21,5,25),GREEN if unlocked else Color("c1d7e4"),2)
			var b: Button=ui.button(track,Rect2(13,y,281,72),"",toggle_skill.bind(key),LIME if draft else WHITE if available else Color("dae8ef"),BLUE,16,"",21)
			var fg:=BLUE if draft or available else MID
			ui.label(b,Rect2(4,6,273,34),("✓  " if draft else "")+str(skill.label),17,fg,780,CENTER)
			ui.label(b,Rect2(6,36,269,28),skill_cost(skill.cost) if unlocked else "Locked",15,fg,620,CENTER)
			watch(b,key)
			nodes[key]=b
			j+=1
	ui.label(base,Rect2(49,544,593,52),skill_cost(remaining())+" left",24,GREEN,850)
	ui.label(base,Rect2(600,544,724,52),"Class    "+preview(),21,BLUE,780,HORIZONTAL_ALIGNMENT_RIGHT)
	tip=ui.label(base,Rect2(49,593,1278,49),"During shifts, 100 XP on a path earns 1 skill point to spend on that path.",19,MID,610)
	ui.button(base,Rect2(49,665,224,60),"Back to stats",change_page.bind("stats"),PALE)
	ui.button(base,Rect2(294,665,224,60),"Restore preset",reset,PALE)
	ui.button(base,Rect2(538,665,224,60),"Clear skills",clear_skills,PALE)
	save=ui.button(base,Rect2(918,665,407,60),"Next   ›   First car" if remaining()==0 else "Spend "+skill_cost(remaining()),submit,LIME if remaining()==0 else PALE,BLUE,21)
	save.disabled=remaining()!=0

func redraw() -> void:
	var previous:=get_viewport().gui_get_focus_owner()
	var restore: String=previous.get_meta("training_key","") if previous else ""
	focus_targets.clear()
	stat_buttons.clear()
	nodes.clear()
	role_buttons.clear()
	if base:
		hide_detail(hover_source)
		remove_child(base)
		base.queue_free()
	if page in ["roles","mix"]:
		choose_direction()
		return
	var role: Dictionary=roles_by_id[role_id]
	traits=profile.training.roles.filter(func(t):return t.id==role_id)[0]
	invested=int(traits.spent)
	for key in choices:
		if skills[key].effect.roleId==role_id:invested+=int(skills[key].cost)
	mastery=mastery_for(int(traits.level),invested)
	match page:
		"presets":presets()
		"stats":build_stats(role)
		"skills":build_skills(role)
	if focus_targets.has(restore):focus_targets[restore].grab_focus()

func reset() -> void:
	if saving:return
	choices=preset_skills.duplicate()
	role_id=direction
	redraw()

func clear_skills() -> void:
	if saving:return
	choices.clear()
	redraw()

func toggle_stat(key: String) -> void:
	if key in strengths:strengths.erase(key)
	else:
		if strengths.size()>=2:strengths.pop_front()
		strengths.append(key)
	redraw()

func toggle_skill(key: String) -> void:
	if saving:return
	if key in choices:
		choices.erase(key)
		for later in choices.duplicate():
			var required=skills[later].requires
			if required and not required in choices:choices.erase(later)
	else:
		var skill: Dictionary=skills[key]
		if skill.requires and not skill.requires in choices:
			tip.text="Learn "+skills[skill.requires].label+" first."
			return
		if skill.cost>remaining():
			tip.text="Refund a green skill to free up "+skill_cost(skill.cost-remaining())+"."
			return
		choices.append(key)
	redraw()

func submit() -> void:
	if saving or strengths.size()!=2 or remaining()!=0:return
	saving=true
	ui.game.api.post_json("/v1/character/train",{"starter":true,"points":profile.skillPoints,"skills":choices,"strengths":strengths},func(ok: bool,result: Dictionary,_status: int):
		saving=false
		if ok:ui.game.load_bootstrap()
		else:tip.text=result.error.message)
