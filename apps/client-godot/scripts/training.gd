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
var suggested_skill:=""
var save: Button
var role_buttons: Dictionary={}
var nodes: Dictionary={}
var attributes: Dictionary={}
var stat_buttons: Dictionary={}
var focus_targets: Dictionary={}
var refunds: Dictionary={}
var stat_name: Label
var stat_change: Label
var stat_tip: Label
var stat_roles: Label
var last_stat:=""
var saving:=false

# This outline is independent from selection, button focus and hover. Sample
# each side and quarter-circle at the same spacing, omitting shared endpoints.
class Recommendation:
	extends Control
	const INK:=Color("119251")
	const GAP:=9.0
	func _init() -> void:
		name="Recommendation"
		mouse_filter=Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var radius:=19.0
		var margin:=radius+4.0
		var centers:=[Vector2(margin,margin),Vector2(size.x-margin,margin),
			size-Vector2.ONE*margin,Vector2(margin,size.y-margin)]
		for side in 4:
			var angle:=(side-1)*PI/2
			var offset:=Vector2.from_angle(angle)*radius
			var a: Vector2=centers[side]+offset
			var center: Vector2=centers[(side+1)%4]
			var count:=maxi(1,roundi(a.distance_to(center+offset)/GAP))
			for i in count:
				draw_circle(a.lerp(center+offset,float(i)/count),1.85,INK,true,-1,true)
			for i in 3:
				draw_circle(center+Vector2.from_angle(angle+i*PI/6)*radius,1.85,INK,true,-1,true)

func recommend(row: Control) -> void:
	var outline:=Recommendation.new()
	row.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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
	ui.label(base,Rect2(49,132,1238,42),"Choose a role to see three paths. You can work any duty later." if not mixing else "Look at another role’s skills. Your point moves only when you choose a skill.",20,MID,620)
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

func path_skill(i: int) -> Dictionary:
	var role: Dictionary=roles_by_id[direction]
	var branch: String=role.branches[i].id
	for skill in role.skills:
		if skill.branch==branch and not skill.requires:return skill
	return {}

func choose_preset(i: int) -> void:
	if i!=preset_index:
		preset_index=i
		last_stat=""
		var branch: Dictionary=roles_by_id[direction].branches[i]
		primary_stats=[branch.statId,branch.secondaryStatId]
		suggested_skill=path_skill(i).id
		# Recommendations are separate from the player's purchases.
		strengths.clear()
		choices.clear()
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
	if help:ui.label(base,Rect2(49,137,1260,43),help,20,MID,600)

func paragraph(parent: Control,rect: Rect2,copy: String,size_px: int,color: Color,weight:=620) -> Label:
	var line: Label=ui.label(parent,rect,copy,size_px,color,weight)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return line

# Explain transfer between jobs with an example that applies on a live shift.
const CROSS_ROLE={
	"host-busser":"Charisma helps you welcome a new party as a Host and calm an upset guest as a Server.",
	"server":"Dexterity helps you pour drinks as a Server and time a pan as a Cook.",
	"cook":"Dexterity helps you time a pan as a Cook and pour drinks as a Server.",
	"dishwasher":"Stamina helps you keep up with dirty dishes here and a rush of orders as a Cook.",
	"chef":"Intellect helps you coordinate orders as a Chef and plan staffing as a Manager.",
	"manager":"Charisma helps you lead a crew as a Manager and welcome guests as a Host.",
	"owner":"Intellect helps you manage costs as an Owner and plan staffing as a Manager."
}

func presets() -> void:
	var role: Dictionary=roles_by_id[direction]
	header("3   /   PATH","Choose a starting path","Pick the kind of work you enjoy. Each path suggests two stats and a skill. You spend the points yourself.")
	var guide: Panel=ui.panel(base,Rect2(49,192,1278,106),NAVY,28)
	ui.mark(guide,22,20,66,role_id,TEAL,NAVY)
	ui.label(guide,Rect2(110,13,1134,36),"Your stats help in every role",23,MINT,820)
	paragraph(guide,Rect2(111,47,1138,44),CROSS_ROLE[direction],19,WHITE)
	preset_buttons.clear()
	for i in 3:
		var branch: Dictionary=role.branches[i]
		var b: Button=ui.button(base,Rect2(49+432*i,320,414,318),"",choose_preset.bind(i),TEAL if i==preset_index else PALE,BLUE,17,"",29)
		preset_buttons.append(b)
		remember_focus(b,"preset"+str(i))
		ui.mark(b,22,19,49,role_id,[TEAL,ORANGE,LIME][i],BLUE)
		ui.label(b,Rect2(84,19,317,48),branch.label,24,BLUE,830)
		var desc:=paragraph(b,Rect2(25,82,364,79),branch.description,18,MID)
		desc.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		ui.label(b,Rect2(25,162,359,23),"SUGGESTED STATS",14,GREEN,820)
		ui.label(b,Rect2(25,185,364,32),attributes[branch.statId].label+"   ·   "+attributes[branch.secondaryStatId].label,20,BLUE,800)
		ui.label(b,Rect2(25,218,365,28),"Skill   ·   "+str(path_skill(i).label),17,MID,690)
		var band: Panel=ui.panel(b,Rect2(21,254,372,46),LIME if i==preset_index else WHITE,23)
		ui.label(band,Rect2(0,0,372,46),"Return to path   ›" if i==preset_index else "Choose path   ›",19,BLUE,780,CENTER)
	ui.button(base,Rect2(49,665,237,60),"Back to roles",change_page.bind("roles"),PALE)
	if preset_index>=0:ui.label(base,Rect2(318,665,987,60),"Choosing a different path clears your stat and skill choices.",18,MID)

func remaining() -> int:
	return int(profile.skillPoints)-choices.size()

func title_for(id: String) -> String:
	return roles_by_id[id].label

func stat_value(key: String) -> int:
	return 5+strengths.count(key)

func remember_focus(b: Button,key: String) -> void:
	b.set_meta("training_key",key)
	focus_targets[key]=b

func build_stats(role: Dictionary) -> void:
	var path: String=role.branches[preset_index].label
	header("4   /   STATS","Spend five stat points","Every stat starts at 5. Use + and − to spend points. Dotted green outlines show our picks for "+path+".")
	var left:=STAT_BUDGET-strengths.size()
	var keys:=attributes.keys()
	var counter: Panel=ui.panel(base,Rect2(1041,53,284,58),TEAL if left==0 else ORANGE,29)
	ui.label(counter,Rect2(0,0,284,58),"5 / 5 points spent" if not left else "%d stat point%s left"%[left,"" if left==1 else "s"],20,BLUE,800,CENTER)
	for i in keys.size():
		var key: String=keys[i]
		var level:=stat_value(key)
		var primary:=key in primary_stats
		var y:=198+i*89
		var row: Panel=ui.panel(base,Rect2(49,y,625,77),TEAL if level>5 else PALE,23)
		ui.label(row,Rect2(21,0,222,77),attributes[key].label,21,BLUE,800)
		if primary:
			recommend(row)
			var tag: Panel=ui.panel(row,Rect2(248,20,104,37),GREEN,19)
			ui.label(tag,Rect2(0,0,104,37),"Suggested",14,WHITE,840,CENTER)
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
	ui.mark(panel,30,27,60,role_id,TEAL,NAVY)
	ui.label(panel,Rect2(107,20,488,29),"HOW THIS STAT HELPS",15,MINT,820)
	stat_name=ui.label(panel,Rect2(106,47,486,48),"",30,WHITE,830)
	stat_change=paragraph(panel,Rect2(32,101,567,76),"",21,WHITE,675)
	Atlas.block(panel,Rect2(32,193,565,1),Color("42637b"))
	ui.label(panel,Rect2(32,210,566,34),"EXAMPLES OF LINKED SKILL TREES",15,GOLD,810)
	stat_roles=paragraph(panel,Rect2(32,254,567,71),"",19,WHITE,720)
	stat_tip=paragraph(panel,Rect2(32,330,567,83),"",17,Color("d3e8f5"))
	show_stat(last_stat if last_stat in keys else primary_stats[0])
	ui.button(base,Rect2(49,665,224,60),"Back to paths",change_page.bind("presets"),PALE)
	ui.button(base,Rect2(294,665,224,60),"Reset",clear_stats,PALE).disabled=strengths.is_empty()
	next=ui.button(base,Rect2(964,665,362,60),"Next   ›   Skills" if not left else "Spend all five points",open_skills,LIME if not left else PALE,BLUE,21)
	next.disabled=left!=0

func show_stat(key: String) -> void:
	last_stat=key
	stat_name.text=attributes[key].label
	stat_change.text=attributes[key].description
	# Lead with the chosen path, then show another role to illustrate carryover.
	var examples:=PackedStringArray()
	var order: Array=[direction]
	for id in DIRECTIONS:
		if id!=direction:order.append(id)
	for id in order:
		var duty: Dictionary=roles_by_id[id]
		var branches: Array=duty.branches.duplicate()
		if id==direction:branches.push_front(branches.pop_at(preset_index))
		var example: String="Fundamentals" if duty.fundamentalStatId==key else ""
		for branch in branches:
			if branch.statId==key:
				example=branch.label
				break
		if example:examples.append(title_for(id)+"   ·   "+example)
		if examples.size()==2:break
	stat_roles.text="\n".join(examples)
	stat_tip.text="Learn a skill in one of these trees and your extra "+str(attributes[key].label)+" will help even more with that work."
	if key=="luck":
		stat_tip.text="Each point adds a 1% chance to halve the penalty. Luck works in every role, even before you learn a skill."

func preview() -> String:
	if choices.is_empty():return "Rookie"
	var skill: Dictionary=skills[choices[0]]
	var id: String=skill.effect.roleId
	var title:=title_for(id)
	for b in roles_by_id[id].branches:
		if skill.branch==b.id:return title+" · "+str(b.label)
	return title

func open_skills() -> void:
	if strengths.size()!=STAT_BUDGET:return
	role_id=direction if choices.is_empty() else skills[choices[0]].effect.roleId
	change_page("skills")

func build_skills(role: Dictionary) -> void:
	header("5   /   SKILLS","Choose one starting skill","")
	ui.button(base,Rect2(1091,55,236,59),"Other roles",change_page.bind("mix"),PALE,BLUE,18)
	var roots: Array=role.skills.filter(func(s):return not s.requires)
	var tracks: Dictionary={"fundamentals":{"label":"Fundamentals","statId":role.fundamentalStatId}}
	for branch in role.branches:tracks[branch.id]=branch
	for i in roots.size():
		var skill: Dictionary=roots[i]
		var key: String=skill.id
		var picked:=key in choices
		var track: Dictionary=tracks[skill.branch]
		var row: Button=ui.button(base,Rect2(49,149+i*104,1278,88),"",choose_skill.bind(key),TEAL if picked else PALE,BLUE,17,"",24)
		if key==suggested_skill:recommend(row)
		if picked:ui.mark(row,21,20,43,"check",GREEN,WHITE)
		else:ui.panel(row,Rect2(21,20,43,43),WHITE,22).add_theme_stylebox_override("panel",Atlas.box(WHITE,Color("a9cbd6"),22,3))
		ui.label(row,Rect2(85,9,333,26),str(track.label).to_upper()+"   ·   "+str(attributes[track.statId].label).to_upper(),14,GREEN,800)
		ui.label(row,Rect2(84,32,312,37),skill.label,21,BLUE,820)
		paragraph(row,Rect2(422,4,591,75),skill.description,18,BLUE if picked else MID,640)
		ui.label(row,Rect2(1040,6,216,40),"Rank 1 / 3" if picked else "Recommended" if key==suggested_skill else "Choose",17,GREEN if picked or key==suggested_skill else MID,790,CENTER)
		for j in 3:ui.panel(row,Rect2(1085+43*j,52,39,9),GREEN if j==0 and picked else Color("b6d6e0"),6)
		row.tooltip_text="Rank 2   ·   "+str(skill.rankDescriptions[1])+"\nRank 3   ·   "+str(skill.rankDescriptions[2])
		remember_focus(row,key)
		nodes[key]=row
	var spent:=remaining()==0
	ui.label(base,Rect2(50,567,538,38),"1 / 1 skill point spent" if spent else "1 skill point left",21,GREEN,820)
	ui.label(base,Rect2(596,567,728,38),"Class    "+preview() if spent else "",20,BLUE,760,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.label(base,Rect2(50,607,1276,41),"Finish tasks to earn XP in that skill. Every 100 XP gives 1 point for the same tree. Each perk can reach rank 3.",18,MID,660)
	ui.button(base,Rect2(49,665,224,60),"Back to stats",change_page.bind("stats"),PALE)
	ui.button(base,Rect2(294,665,224,60),"Reset",clear_skill,PALE).disabled=not spent
	save=ui.button(base,Rect2(918,665,407,60),"Next   ›   First car" if spent else "Choose a skill",submit,LIME if spent else PALE,BLUE,21)
	save.disabled=not spent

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

func clear_skill() -> void:
	if saving:return
	choices.clear()
	redraw()

func clear_stats() -> void:
	if saving:return
	strengths.clear()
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
