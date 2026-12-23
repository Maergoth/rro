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
const Devices=preload("res://scripts/personal_devices.gd")
var device_id:=""
var device_button:Button
var picker:Devices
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
	"bartender":"Measure spirits, blend frozen drinks and send out rounds at restaurants with a bar."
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
var advice:Label
var role_buttons: Dictionary={}
var nodes: Dictionary={}
var attributes: Dictionary={}
var stat_buttons: Dictionary={}
var focus_targets: Dictionary={}
var refunds: Dictionary={}
var stat_name: Label
var stat_change: Label
var stat_heading: Label
var stat_rows: Array[Dictionary]=[]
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

	roles=ui.data.content.roles.filter(func(r):return DIRECTIONS.has(r.id))
	for a in ui.data.content.attributes:attributes[a.id]=a
	for r in roles:
		roles_by_id[r.id]=r
		for skill in r.skills:skills[skill.id]=skill
	Atlas.back_button(self,Rect2(112,10,120,46),go_back)
	redraw()

func go_back() -> void:
	if saving:return
	match page:
		"mix":change_page("skills")
		"devices":change_page("skills")
		"skills":change_page("stats")
		"stats":change_page("presets")
		"presets":change_page("roles")
		"roles":ui.game.show_creator()

func choose_direction() -> void:
	base=ui.panel(self,Rect2(124,112,1352,676),WHITE,47,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(48,28,710,37),"2   /   STARTING ROLE" if not mixing else "SKILLS   /   SWITCH ROLE",17,GREEN,870)
	ui.label(base,Rect2(46,67,1010,63),"Where do you want to start?" if not mixing else "Which skills do you want to edit?",42,BLUE,880)
	ui.label(base,Rect2(49,132,1238,42),"Your starting role suggests skills. You can still do any job or run a restaurant." if not mixing else "Your point moves when you choose a different skill.",20,MID,620)
	var i:=0
	for key in DIRECTIONS:
		var x:=45+(i%4)*320+(160 if i>=4 else 0)
		var y:=203+215*floori(i/4.)
		var b: Button=ui.button(base,Rect2(x,y,304,195),"",select_role.bind(key),PALE,BLUE,17,"",28)
		ui.mark(b,19,24,46,key,TEAL,BLUE)
		ui.label(b,Rect2(77,22,190,53),title_for(key),21,BLUE,840)
		ui.label(b,Rect2(265,22,24,53),"›",31,GREEN,700,CENTER)
		var intro: Label=ui.label(b,Rect2(20,81,266,103),DIRECTIONS[key],18,MID,610)
		intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		intro.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		role_buttons[key]=b
		remember_focus(b,key)
		i+=1


const STAT_BUDGET:=5
func select_role(id: String) -> void:
	if not roles_by_id.has(id):return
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

func presets() -> void:
	var role: Dictionary=roles_by_id[direction]
	header("3   /   PATH","Choose a starting path","Each path suggests two stats and a skill. You decide where to spend your points.")
	base.position.y=124
	base.size.y=652
	preset_buttons.clear()
	for i in 3:
		var branch: Dictionary=role.branches[i]
		var b: Button=ui.button(base,Rect2(49+432*i,204,414,318),"",choose_preset.bind(i),TEAL if i==preset_index else PALE,BLUE,17,"",29)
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
	if preset_index>=0:ui.label(base,Rect2(318,549,987,60),"Choosing a different path clears your stat and skill choices.",18,MID)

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
	header("4   /   STATS","Spend five stat points","Every stat starts at 5. Green outlines mark the suggested stats for "+path+".")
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
	stat_heading=ui.label(panel,Rect2(32,210,566,34),"",15,GOLD,810)
	stat_rows.clear()
	for i in 2:
		var y:=249+78*i
		stat_rows.append({
			"caption":paragraph(panel,Rect2(32,y,441,70),"",19,WHITE,700),
			"amount":ui.label(panel,Rect2(478,y,120,70),"",25,MINT,820,HORIZONTAL_ALIGNMENT_RIGHT)
		})
	show_stat(last_stat if last_stat in keys else primary_stats[0])
	ui.button(base,Rect2(294,665,224,60),"Reset",clear_stats,PALE).disabled=strengths.is_empty()
	next=ui.button(base,Rect2(964,665,362,60),"Next   ›   Skills" if not left else "Spend all five points",open_skills,LIME if not left else PALE,BLUE,21)
	next.disabled=left!=0

func show_stat(key: String) -> void:
	last_stat=key
	stat_name.text=attributes[key].label
	stat_change.text=attributes[key].description
	var points:=strengths.count(key)
	stat_heading.text="WITH ONE POINT" if points==0 else "YOUR BONUS   ·   %d POINT%s SPENT"%[points,"" if points==1 else "S"]
	for i in stat_rows.size():
		var effect: Dictionary=attributes[key].effects[i]
		var percent: float=effect.percent*maxi(1,points)
		stat_rows[i].caption.text=effect.label
		stat_rows[i].amount.text=("+" if percent>0 else "−")+String.num(absf(percent),1).trim_suffix(".0")+"%"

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
		ui.label(row,Rect2(1040,23,216,40),"Selected" if picked else "Recommended" if key==suggested_skill else "Choose",17,GREEN if picked or key==suggested_skill else MID,790,CENTER)
		row.tooltip_text="Practice   ·   "+str(skill.rankDescriptions[1])+"\nMastery   ·   "+str(skill.rankDescriptions[2])
		remember_focus(row,key)
		nodes[key]=row
	var spent:=remaining()==0
	ui.label(base,Rect2(50,567,538,38),"1 / 1 skill point spent" if spent else "1 skill point left",21,GREEN,820)
	ui.label(base,Rect2(596,567,728,38),"Class    "+preview() if spent else "",20,BLUE,760,HORIZONTAL_ALIGNMENT_RIGHT)
	var offer:=device_offer()
	var balance:=int(profile.get("cashCents",0))-int(offer.get("price",0))
	var help:="Next stop   ·   Motor Row. Drive freely or add a phone or tablet for GPS. You can buy one later at home."
	if offer:help="After buying %s you’ll have %s for your ride and home."%[offer.name,Atlas.money(balance)] if balance>=0 else "Change your device or continue without one to stay within budget."
	advice=ui.label(base,Rect2(50,607,1276,41),help,18,MID,660)
	ui.button(base,Rect2(294,665,145,60),"Reset",clear_skill,PALE).disabled=not spent
	if profile.get("starterDevices",[]):
		var caption:="%s   ·   %s   ·   Change"%[offer.name,Atlas.money(offer.price)] if offer else "Add phone or tablet   ·   Optional"
		device_button=ui.button(base,Rect2(454,665,448,60),caption,change_page.bind("devices"),TEAL,BLUE,19)
	save=ui.button(base,Rect2(918,665,407,60),"Review device" if balance<0 else "Create & play" if spent else "Choose a skill",submit,LIME if spent and balance>=0 else PALE,BLUE,21)
	save.disabled=not spent or balance<0

func device_offers() -> Array:
	var offers:Array=profile.get("starterDevices",[]).duplicate(true)
	for offer in offers:offer.price=roundi(offer.price*(100-2*strengths.count("charisma"))/100.)
	return offers

func device_offer() -> Dictionary:
	for offer in device_offers():
		if offer.id==device_id:return offer
	return {}

func build_devices() -> void:
	header("OPTIONAL","Phone or tablet","Choose a device for GPS or pick one up later. You have "+Atlas.money(profile.cashCents)+" to spend.")
	picker=Devices.new()
	Atlas.place(base,picker,Rect2(245,196,886,465))
	picker.setup(device_offers(),profile.cashCents,device_id,pick_device,true)

func pick_device(id:String) -> void:
	if saving:return
	device_id=id
	change_page("skills")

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
		"devices":build_devices()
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
	if saving or strengths.size()!=STAT_BUDGET or remaining()!=0 or save.disabled:return
	saving=true
	ui.game.character_draft.select_skills(self)
