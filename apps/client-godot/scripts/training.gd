extends Control

# Creation is local until checkout. Veteran XP and per-tree purchases
# are handled separately by the career skill tree.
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
var primary_stats: Array=[]
var choices: Array=[]
var strengths: Array=[]
var role_id: String=""
var base: Control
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
var focus_targets: Dictionary={}
var refunds: Dictionary={}
var sample_title: Label
var sample_score: Label
var stat_name: Label
var stat_change: Label
var stat_limit: Label
var stat_roles: Label
var last_stat:=""
var saving:=false

func setup(parent) -> void:
	ui=parent
	profile=ui.data.character

	roles=ui.data.content.roles
	for a in ui.data.content.attributes:attributes[a.id]=a
	for r in roles:
		roles_by_id[r.id]=r
		for skill in r.skills:skills[skill.id]=skill
	redraw()

func choose_direction() -> void:
	base=ui.panel(self,Rect2(124,112,1352,676),WHITE,47,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(48,28,710,37),"2   /   STARTING ROLE" if not mixing else "SKILLS   /   SWITCH ROLE",17,GREEN,870)
	ui.label(base,Rect2(46,67,1010,63),"Where do you want to start?" if not mixing else "Which skills do you want to edit?",42,BLUE,880)
	ui.label(base,Rect2(49,132,1238,42),"Choose a role to see three starting builds. You can work any duty later." if not mixing else "Look at another role’s skills. Your point moves only when you choose a skill.",20,MID,620)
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


const STAT_BUDGET:=5
const STARTERS:=[4,12,20]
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

func suggested(i: int) -> Array:
	var pair: PackedStringArray=PAIRS[direction][i].split(" ")
	return [pair[0],pair[0],pair[0],pair[1],pair[1]]

func choose_preset(i: int) -> void:
	if i!=preset_index:
		preset_index=i
		last_stat=""
		primary_stats=Array(PAIRS[direction][i].split(" "))
		strengths=suggested(i)
		choices=[roles_by_id[direction].skills[STARTERS[i]].id]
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

func paragraph(parent: Control,rect: Rect2,copy: String,size_px: int,color: Color,weight:=620) -> Label:
	var line: Label=ui.label(parent,rect,copy,size_px,color,weight)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return line

# Every duty teaches with one of its own tasks. The score of 80 is an
# illustration. The actual bonus is computed from the two highlighted picks.
const EXAMPLE={
	"host-busser":"Seat a party", "server":"Pour a drink", "cook":"Turn a pan",
	"dishwasher":"Scrub a plate", "chef":"Inspect a plate",
	"manager":"Assign a station", "owner":"Check an invoice"
}
func presets() -> void:
	var role: Dictionary=roles_by_id[direction]
	header("3   /   STARTING BUILD","Choose a starting build","Every stat starts at 5. Each path suggests where to put your 5 stat points and 1 skill point. You can edit both.")
	var guide: Panel=ui.panel(base,Rect2(49,192,1278,130),NAVY,28)
	ui.mark(guide,24,30,70,role_id,TEAL,NAVY)
	ui.label(guide,Rect2(116,14,740,32),"HOW STATS WORK",16,MINT,820)
	ui.label(guide,Rect2(115,45,765,38),"Stats can raise your score on each step of a task.",23,WHITE,760)
	ui.label(guide,Rect2(116,84,775,30),"Hover over a build to compare scores. The perk on each card comes from a skill.",17,Color("d3e8f5"))
	Atlas.block(guide,Rect2(903,20,1,90),Color("42637b"))
	sample_title=ui.label(guide,Rect2(914,14,350,37),"",16,GOLD,770,CENTER)
	sample_score=ui.label(guide,Rect2(914,50,350,61),"",37,WHITE,850,CENTER)
	preset_buttons.clear()
	for i in 3:
		var branch: Dictionary=role.branches[i]
		var names:=PackedStringArray()
		for key in PAIRS[direction][i].split(" "):names.append(attributes[key].label)
		var b: Button=ui.button(base,Rect2(49+432*i,345,414,292),"",choose_preset.bind(i),TEAL if i==preset_index else PALE,BLUE,17,"",29)
		preset_buttons.append(b)
		b.mouse_entered.connect(show_sample.bind(i))
		b.focus_entered.connect(show_sample.bind(i))
		remember_focus(b,"preset"+str(i))
		ui.mark(b,22,20,49,role_id,[TEAL,ORANGE,LIME][i],BLUE)
		ui.label(b,Rect2(84,21,317,48),branch_name(branch),24,BLUE,830)
		# Preview the real specialty effect, not a future branch fantasy.
		var effect: String=role.skills[STARTERS[i]].description
		var desc:=paragraph(b,Rect2(25,81,364,78),effect,18,MID)
		desc.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		ui.label(b,Rect2(25,155,363,25),"PRIMARY STATS",14,GREEN,820)
		ui.label(b,Rect2(25,179,364,35),"%s +3    ·    %s +2"%[names[0],names[1]],17,BLUE,800)
		var band: Panel=ui.panel(b,Rect2(21,224,372,49),LIME if i==preset_index else WHITE,25)
		ui.label(band,Rect2(0,0,372,49),"Keep my changes   ›" if i==preset_index else "Use build   ›",19,BLUE,780,CENTER)
	show_sample(maxi(0,preset_index))
	ui.button(base,Rect2(49,665,237,60),"Back to roles",change_page.bind("roles"),PALE)
	if preset_index>=0:ui.label(base,Rect2(318,665,987,60),"Choosing a different build replaces your draft.",18,MID)

func show_sample(i: int) -> void:
	var picks:=strengths if i==preset_index else suggested(i)
	sample_title.text=EXAMPLE[role_id]+"   /   "+branch_name(roles_by_id[role_id].branches[i])
	sample_score.text="80    →    %d"%(80+stat_score(picks))

func remaining() -> int:
	return int(profile.skillPoints)-choices.size()

func title_for(id: String) -> String:
	return "Business" if id=="owner" else roles_by_id[id].label

func stat_value(key: String) -> int:
	return 5+strengths.count(key)

# No equipment in this preview. Keep whole percent weights until the final
# round, as in apps/server/src/attributes.ts.
func stat_score(picks: Array) -> int:
	var weights: Dictionary=roles_by_id[role_id].attributeWeights
	var total:=0
	var gain:=0
	for key in weights:
		var weight:=roundi(100*weights[key])
		total+=weight
		gain+=weight*5*picks.count(key)
	return roundi(float(gain)/total) if total else 0

func remember_focus(b: Button,key: String) -> void:
	b.set_meta("training_key",key)
	focus_targets[key]=b

func build_stats(role: Dictionary) -> void:
	var path:=branch_name(role.branches[preset_index])
	header("4   /   STATS","Spend five stat points","Each stat starts at 5. Use − and + to move points, or keep the suggested split for "+path+".")
	var left:=STAT_BUDGET-strengths.size()
	var keys:=primary_stats.duplicate()
	for key in role.attributeWeights:
		if key not in keys:keys.append(key)
	var counter: Panel=ui.panel(base,Rect2(1041,53,284,58),TEAL if left==0 else ORANGE,29)
	ui.label(counter,Rect2(0,0,284,58),"5 / 5 points spent" if not left else "%d stat point%s left"%[left,"" if left==1 else "s"],20,BLUE,800,CENTER)
	for i in keys.size():
		var key: String=keys[i]
		var level:=stat_value(key)
		var primary:=key in primary_stats
		var y:=198+i*89
		var row: Panel=ui.panel(base,Rect2(49,y,625,77),TEAL if primary else PALE,23)
		ui.label(row,Rect2(21,0,222,77),attributes[key].label,21,BLUE,800)
		if primary:
			var tag: Panel=ui.panel(row,Rect2(248,20,104,37),GREEN,19)
			ui.label(tag,Rect2(0,0,104,37),"PRIMARY",15,WHITE,840,CENTER)
		elif level>5:
			ui.label(row,Rect2(248,20,104,37),"+%d"%(level-5),18,GREEN,760,CENTER)
		var minus: Button=ui.button(row,Rect2(389,13,51,51),"−",move_stat.bind(key,-1),WHITE,GREEN,27)
		var plus: Button=ui.button(row,Rect2(556,13,51,51),"+",move_stat.bind(key,1),WHITE,GREEN,27)
		minus.disabled=level==5
		plus.disabled=left==0
		ui.label(row,Rect2(443,4,109,48),str(level),27,GREEN if level>5 else BLUE,850,CENTER)
		for j in STAT_BUDGET:ui.panel(row,Rect2(456+17*j,54,14,7),GREEN if j<level-5 else Color("a6cbd4"),4)
		for control in [minus,plus]:
			control.focus_entered.connect(show_stat.bind(key))
			control.mouse_entered.connect(show_stat.bind(key))
			control.add_theme_stylebox_override("disabled",Atlas.box(Color("d3e6eb"),Color.TRANSPARENT,27))
			control.add_theme_color_override("font_disabled_color",Color("7796a4"))
		remember_focus(minus,key+"-")
		remember_focus(plus,key+"+")
		refunds[key]=minus
		stat_buttons[key]=plus
		# Keep the explanation available over the entire row even if both
		# buttons are disabled. It never covers another stat.
		row.mouse_filter=Control.MOUSE_FILTER_PASS
		row.mouse_entered.connect(show_stat.bind(key))
	var panel: Panel=ui.panel(base,Rect2(696,198,631,433),NAVY,29)
	ui.mark(panel,31,27,57,role_id,TEAL,NAVY)
	ui.label(panel,Rect2(105,21,495,33),path.to_upper()+"   /   "+str(EXAMPLE[role_id]).to_upper(),16,GOLD,810)
	ui.label(panel,Rect2(104,53,490,36),"Example score before gear and skills",19,WHITE,650)
	sample_score=ui.label(panel,Rect2(30,97,282,67),"80   →   %d"%(80+stat_score(strengths)),42,WHITE,870)
	var chip: Panel=ui.panel(panel,Rect2(312,108,284,48),Color("16495b"),24)
	ui.label(chip,Rect2(0,0,284,48),"+%d per step from stats"%stat_score(strengths),18,MINT,760,CENTER)
	Atlas.block(panel,Rect2(32,180,565,1),Color("42637b"))
	stat_name=ui.label(panel,Rect2(32,196,565,43),"",23,MINT,820)
	stat_change=paragraph(panel,Rect2(32,240,567,62),"",20,WHITE,710)
	stat_limit=paragraph(panel,Rect2(32,305,565,55),"",18,Color("dfedf6"))
	stat_roles=paragraph(panel,Rect2(32,361,568,56),"",16,GOLD,660)
	show_stat(last_stat if last_stat in keys else keys[0])
	ui.button(base,Rect2(49,665,224,60),"Back to builds",change_page.bind("presets"),PALE)
	ui.button(base,Rect2(294,665,224,60),"Restore split",set_stats.bind(true),PALE)
	ui.button(base,Rect2(538,665,224,60),"Clear points",set_stats.bind(false),PALE)
	next=ui.button(base,Rect2(964,665,362,60),"Next   ›   Skills" if not left else "Spend all five points",change_page.bind("skills"),LIME if not left else PALE,BLUE,21)
	next.disabled=left!=0

func show_stat(key: String) -> void:
	last_stat=key
	var label: String=attributes[key].label
	var level:=stat_value(key)
	stat_name.text=label+"   ·   "+str(level)
	if key in primary_stats:stat_name.text+="   /   "+branch_name(roles_by_id[role_id].branches[preset_index])
	var picks:=strengths.duplicate()
	var refund:=level>5 and strengths.size()==STAT_BUDGET
	if refund:picks.erase(key)
	else:picks.append(key)
	var changed:=stat_score(picks)
	var verb:="Removing" if refund else "Adding"
	if changed==stat_score(strengths):
		stat_change.text=verb+" 1 point here keeps the example at %d. Scores round to whole numbers."%(80+changed)
	else:
		stat_change.text=verb+" 1 point here would change the score from %d to %d."%[80+stat_score(strengths),80+changed]
	if not refund and strengths.size()==STAT_BUDGET:
		stat_change.text="At 6, this stat alone would add %d to each step. Use − on another stat to free a point."%stat_score([key])
	stat_limit.text=attributes[key].description
	var other:=PackedStringArray()
	for id in DIRECTIONS:
		if id!=role_id and key in roles_by_id[id].attributeWeights:other.append(title_for(id))
	stat_roles.text="Also helps   ·   "+", ".join(other) if other.size() else "Only this role uses this stat."

func preview() -> String:
	if choices.is_empty():return "Rookie"
	var skill: Dictionary=skills[choices[0]]
	var id: String=skill.effect.roleId
	var title:=title_for(id)
	for b in roles_by_id[id].branches:
		if skill.branch==b.id:return title+" · "+("Drinks" if id=="server" and b.id=="timing" else str(b.label))
	return title

func build_skills(role: Dictionary) -> void:
	header("5   /   SKILLS","Choose one starting skill","You have 1 skill point. Choose a row to move it. Your stat choices stay the same.")
	ui.button(base,Rect2(1091,55,236,59),"Other roles",change_page.bind("mix"),PALE,BLUE,18)
	var roots: Array=role.skills.filter(func(s):return not s.requires)
	for i in roots.size():
		var skill: Dictionary=roots[i]
		var key: String=skill.id
		var picked:=key in choices
		var track: String="Fundamentals" if i==0 else branch_name(role.branches[i-1])
		var row: Button=ui.button(base,Rect2(49,193+i*94,1278,83),"",choose_skill.bind(key),TEAL if picked else PALE,BLUE,17,"",24)
		if picked:ui.mark(row,21,20,43,"check",GREEN,WHITE)
		else:ui.panel(row,Rect2(21,20,43,43),WHITE,22).add_theme_stylebox_override("panel",Atlas.box(WHITE,Color("a9cbd6"),22,3))
		ui.label(row,Rect2(85,9,267,26),track.to_upper(),14,GREEN,800)
		ui.label(row,Rect2(84,32,268,37),skill.label,21,BLUE,820)
		paragraph(row,Rect2(365,4,650,75),skill.rankDescriptions[0],18,BLUE if picked else MID,640)
		ui.label(row,Rect2(1040,6,216,40),"Rank 1 / 3" if picked else "Choose",17,GREEN if picked else MID,790,CENTER)
		for j in 3:ui.panel(row,Rect2(1085+43*j,52,39,9),GREEN if j==0 and picked else Color("b6d6e0"),6)
		row.tooltip_text="Rank 2   ·   "+str(skill.rankDescriptions[1])+"\nRank 3   ·   "+str(skill.rankDescriptions[2])
		remember_focus(row,key)
		nodes[key]=row
	ui.label(base,Rect2(50,567,538,38),"1 / 1 skill point spent",21,GREEN,820)
	ui.label(base,Rect2(596,567,728,38),"Class    "+preview(),20,BLUE,760,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.label(base,Rect2(50,607,1276,41),"Finish tasks to earn XP in that skill. Every 100 XP gives 1 point for the same tree. Each perk can reach rank 3.",18,MID,660)
	ui.button(base,Rect2(49,665,224,60),"Back to stats",change_page.bind("stats"),PALE)
	ui.button(base,Rect2(294,665,224,60),"Restore preset",reset,PALE)
	save=ui.button(base,Rect2(918,665,407,60),"Next   ›   First car",submit,LIME,BLUE,21)
	save.disabled=remaining()!=0

func redraw() -> void:
	var previous:=get_viewport().gui_get_focus_owner()
	var restore: String=previous.get_meta("training_key","") if previous else ""
	focus_targets.clear()
	stat_buttons.clear()
	nodes.clear()
	refunds.clear()
	role_buttons.clear()
	if base:
		remove_child(base)
		base.queue_free()
	match page:
		"roles","mix":choose_direction()
		"presets":presets()
		"stats":build_stats(roles_by_id[role_id])
		"skills":build_skills(roles_by_id[role_id])
	if focus_targets.has(restore):
		if focus_targets[restore].disabled:
			restore=restore.left(-1)+("-" if restore.ends_with("+") else "+")
		if focus_targets.has(restore):focus_targets[restore].grab_focus()

func reset() -> void:
	if saving:return
	choices=preset_skills.duplicate()
	role_id=direction
	redraw()

func set_stats(restore: bool) -> void:
	strengths=suggested(preset_index) if restore else []
	last_stat=primary_stats[0]
	redraw()

func move_stat(key: String,delta: int) -> void:
	if saving:return
	last_stat=key
	if delta<0:strengths.erase(key)
	elif strengths.size()<STAT_BUDGET:strengths.append(key)
	redraw()

func choose_skill(key: String) -> void:
	if saving or key in choices:return
	choices=[key]
	redraw()

func submit() -> void:
	if saving or strengths.size()!=STAT_BUDGET or remaining()!=0:return
	saving=true
	ui.game.character_draft.select_skills(self)
