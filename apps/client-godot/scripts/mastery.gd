extends Control

# Every branch has its own XP and skill points. Its two paths run top to bottom.
const Atlas=preload("res://scripts/atlas_ui.gd")
const BLUE=Color("114565")
const MID=Color("466d81")
const SEA=Color("007680")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const MINT=Color("b8efda")
const LIME=Color("beef69")
const NAVY=Color("103552")
const GOLD=Color("ffcf80")
var ui
var web: Array
var role_id:="server"
var root_id:="server/timing"
var selected:=-1
var base: Panel
var info: Label
var spend: Button
var busy:=false
var options: Dictionary={}
var columns: Dictionary={}
var role_buttons: Dictionary={}

class Lock:
	extends Control
	func _draw() -> void:
		var ink:=Color("6b8a9f")
		draw_arc(Vector2(10,9),5,PI,TAU,20,ink,2.3,true)
		draw_rect(Rect2(3,9,14,10),ink)
		draw_circle(Vector2(10,14),1.6,Color("e4eff5"))

func setup(parent) -> void:
	ui=parent
	web=ui.data.character.web.filter(func(branch):return branch.role!="owner")
	var preferred: String=ui.data.character.get("activeRoleId","server")
	var top:=0
	for node in web:
		if node.points>top:
			top=int(node.points)
			role_id=node.role
			root_id=node.key
		elif top==0 and node.role==preferred and node.perks[0].active:
			role_id=node.role
			root_id=node.key
	render()

func go_back() -> void:
	if not busy:ui.game.load_bootstrap()

func choose_role(id: String) -> void:
	if busy:return
	role_id=id
	var best:=-1
	for node in web:
		if node.role==id and (node.points>best or (node.points==0 and best==0 and node.perks[0].active)):
			root_id=node.key
			best=int(node.points)
	selected=-1
	render()

func choose_primary(key: String) -> void:
	if busy:return
	root_id=key
	selected=-1
	render()

func choose(index: int) -> void:
	if busy:return
	selected=index
	render()

func connector(parent: Control,a: Vector2,b: Vector2,live: bool) -> void:
	var wire:=Line2D.new()
	wire.points=PackedVector2Array([a,b])
	wire.width=4
	wire.default_color=Color("109185") if live else Color("b2d4e2")
	wire.antialiased=true
	parent.add_child(wire)

func render() -> void:
	var previous:=get_viewport().gui_get_focus_owner()
	var restore: String=previous.get_meta("skill_key","") if previous else ""
	if base:
		remove_child(base)
		base.queue_free()
	options.clear()
	columns.clear()
	role_buttons.clear()
	spend=null
	base=ui.panel(self,Rect2(56,43,1488,812),WHITE,46,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	Atlas.back_button(base,Rect2(37,24,120,53),go_back)
	ui.label(base,Rect2(180,21,197,58),"Skill tree",37,BLUE,900)
	var flexible:=preload("res://scripts/shift_growth.gd").flexible(ui.data.character.get("skillPoints",0))
	ui.label(base,Rect2(388,23,1050,58),"Level %d / %d   ·   Each rank adds one level   ·   %s   ·   %d / 1,000 personal XP toward the next point"%[ui.data.character.level,ui.data.character.get("levelCap",0),flexible,int(ui.data.character.get("xp",0))%1000],17,MID,660)
	var roles: Array=ui.data.character.training.roles.filter(func(r):return r.id!="owner")
	for i in roles.size():
		var role: Dictionary=roles[i]
		var tab: Button=ui.button(base,Rect2(37+203*i,94,191,49),role.label,choose_role.bind(role.id),LIME if role_id==role.id else PALE,BLUE,17)
		if web.any(func(node):return node.role==role.id and node.points>0):
			ui.panel(tab,Rect2(170,19,11,11),SEA,6)
		tab.set_meta("skill_key",role.id)
		role_buttons[role.id]=tab
	var group:=web.filter(func(a):return a.role==role_id)
	var current: Dictionary=group.filter(func(a):return a.key==root_id)[0]
	for i in group.size():
		add_column(group[i],i)
	var tree: Panel=ui.panel(base,Rect2(37,295,848,476),PALE,32)
	var stat: String=current.statId.capitalize()
	var tip: String="Learn a skill here for +1 per step for each point of %s above 5."%stat
	if current.perks.any(func(perk):return perk.level>0):
		for attribute in ui.data.character.get("attributes",[]):
			if attribute.attributeId==current.statId:
				var extra:=maxi(0,roundi(float(attribute.value)-float(attribute.get("homeBonus",0)))-5)
				tip="%s adds %d to each step’s score in this tree."%[stat,extra] if extra else "Each point of %s above 5 adds 1 to each step’s score."%stat
				break
	if current.role=="bartender":tip=tip.replace("step’s score","completed task’s score").replace("per step","per completed task")
	ui.label(tree,Rect2(29,12,794,49),tip,18,BLUE,730)
	add_paths(tree,current)
	var details: Panel=ui.panel(base,Rect2(905,295,546,476),NAVY,32)
	if selected<0:earning_guide(details,current)
	else:skill_details(details,current,current.perks[selected])
	for targets in [role_buttons,columns,options]:
		if targets.has(restore):targets[restore].grab_focus()

func add_column(node: Dictionary,index: int) -> void:
	var active: bool=node.key==root_id
	var x:=37+357*index
	var tab: Button=ui.button(base,Rect2(x,167,343,105),"",choose_primary.bind(node.key),BLUE if active else PALE,WHITE,17,"",25)
	if active:tab.add_theme_stylebox_override("hover",Atlas.box(Color("185576"),Color.TRANSPARENT,25))
	var xp:=int(node.xp)%100
	ui.label(tab,Rect2(21,9,304,32),node.label,21,WHITE if active else BLUE,820)
	ui.label(tab,Rect2(21,43,139,30),"%d / 100 XP"%xp,16,MINT if active else MID,690)
	if node.points:
		var amount: String="1 skill point" if node.points==1 else "%d skill points"%node.points
		ui.label(tab,Rect2(157,43,164,30),amount,16,LIME if active else SEA,800,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.panel(tab,Rect2(22,79,299,7),Color("47758d") if active else Color("c7dfe8"),4)
	if xp:ui.panel(tab,Rect2(22,79,299*xp/100.0,7),LIME if active else SEA,4)
	tab.set_meta("skill_key",node.key)
	columns[node.key]=tab

func add_paths(tree: Panel,node: Dictionary) -> void:
	# The server pairs skill i with its prerequisite i-2 in the same column.
	var rows:=ceili(node.perks.size()/2.0)
	var gap:=minf(110,322.0/maxi(1,rows-1))
	var start:=74+(322-gap*(rows-1))/2
	for i in node.perks.size():
		var perk: Dictionary=node.perks[i]
		var x: int=26+(i%2)*407
		var y:=start+floori(i/2.0)*gap
		if i>=2:
			connector(tree,Vector2(x+194,y-gap+56),Vector2(x+194,y),perk.available)
		var tint: Color=LIME if i==selected else MINT if perk.level else WHITE if perk.available else Color("dce9f1")
		var b: Button=ui.button(tree,Rect2(x,y,389,56),"",choose.bind(i),tint,BLUE,18,"",20)
		b.set_meta("skill_key",perk.id)
		options[perk.id]=b
		ui.label(b,Rect2(19,0,295,56),perk.label,18,BLUE if perk.available or i==selected else MID,780 if i==selected else 670)
		if perk.level:
			for j in 3:ui.panel(b,Rect2(314+j*18,23,13,10),SEA if j<perk.level else Color("94cabe"),5)
		elif not perk.available:
			var lock:=Lock.new()
			lock.mouse_filter=Control.MOUSE_FILTER_IGNORE
			Atlas.place(b,lock,Rect2(346,17,20,22))
		else:Atlas.mark(b,"right",342,16,24,SEA)

func paragraph(parent: Panel,y: int,h: int,copy: String,tint:=WHITE) -> Label:
	var text: Label=ui.label(parent,Rect2(32,y,482,h),copy,18,tint,600)
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	return text

func earning_guide(panel: Panel,node: Dictionary) -> void:
	ui.label(panel,Rect2(32,22,482,39),str(node.label).to_upper(),16,GOLD,810)
	ui.label(panel,Rect2(31,61,482,52),"How to earn XP",31,WHITE,850)
	info=paragraph(panel,122,60,"Finish one of these tasks to earn 10 XP, or 20 XP if the task is for a guest.")
	for i in node.actions.size():
		ui.panel(panel,Rect2(35,207+i*32,8,8),MINT,4)
		ui.label(panel,Rect2(58,193+i*32,451,34),node.actions[i],17,MINT,670)
	Atlas.block(panel,Rect2(32,370,482,1),Color("386078"))
	paragraph(panel,389,66,"Earn %d more XP here for 1 skill point. Spend it in this tree to learn or improve a skill."%[100-int(node.xp)%100],GOLD)

func skill_details(panel: Panel,node: Dictionary,perk: Dictionary) -> void:
	var kind: String="Active" if perk.active else "Passive"
	ui.label(panel,Rect2(32,20,455,38),"%s   ·   Rank %d of 3"%[kind,perk.level],17,GOLD,770)
	ui.label(panel,Rect2(31,60,484,56),perk.label,29,WHITE,850)
	info=paragraph(panel,126,115,perk.effect)
	var hint: String="Each rank adds one use per shift." if perk.active else "This skill works automatically."
	if perk.level>=3:hint="This skill has reached its highest rank."
	elif not perk.available:hint="Learn "+str(perk.requires)+" first to unlock this skill."
	elif node.points<1 and ui.data.character.get("skillPoints",0)>0:hint="You can spend a flexible point in any skill tree."
	elif node.points<1:hint="Earn %d more XP in %s to get a skill point."%[100-int(node.xp)%100,node.label]
	paragraph(panel,251,72,hint,MINT)
	var can: bool=perk.level<3 and perk.available and (node.points>0 or ui.data.character.get("skillPoints",0)>0)
	spend=ui.button(panel,Rect2(32,330,482,61),"Spend 1 flexible point" if can and node.points<1 else "Spend 1 skill point",invest.bind(node,perk),LIME if can else PALE,BLUE,20)
	spend.disabled=not can
	spend.add_theme_stylebox_override("disabled",Atlas.box(Color("28506c"),Color.TRANSPARENT,32))
	spend.add_theme_color_override("font_disabled_color",Color("c2d9eb"))
	ui.button(panel,Rect2(135,405,276,47),"How to earn XP",choose.bind(-1),Color("27526e"),WHITE,17)

func invest(node: Dictionary,perk: Dictionary) -> void:
	if busy or not perk.available or perk.level>=3 or (node.points<1 and ui.data.character.get("skillPoints",0)<1):return
	busy=true
	ui.game.api.post_json("/v1/character/specialize",{"node":node.key,"perk":perk.id,"level":perk.level,"useGeneral":node.points<1},func(ok: bool,data: Dictionary,_code: int):
		busy=false
		if not ok:
			info.text=data.error.message
			return
		web=data.web
		ui.data.character.web=web
		ui.data.character.skillPoints=data.get("skillPoints",0)
		ui.data.character.level=data.get("level",ui.data.character.level)
		ui.data.character.training=data.training
		render())
