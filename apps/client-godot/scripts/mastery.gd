extends Control

# An action is the root. The two outward paths spend only this action's points.
const BLUE=Color("114565")
const MID=Color("466d81")
const SEA=Color("007680")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const MINT=Color("b8efda")
const LIME=Color("beef69")
const AMBER=Color("ffe09a")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
var ui
var web: Array
var role_id:="server"
var root_id:="server/timing"
var selected:=0
var base: Panel
var info: Label
var spend: Button
var busy:=false
var options: Dictionary={}

func setup(parent) -> void:
	ui=parent
	web=ui.data.character.web
	var top:=0
	for node in web:
		if node.points>top:
			top=int(node.points)
			role_id=node.role
			root_id=node.key
	render()

func choose_role(id: String) -> void:
	if busy:return
	role_id=id
	var best:=-1
	for node in web:
		if node.role==id and (node.points>best or (node.points==0 and best==0 and node.perks[0].active)):
			root_id=node.key
			best=int(node.points)
	selected=0
	render()

func choose_primary(key: String) -> void:
	if busy:return
	root_id=key
	selected=0
	render()

func choose(index: int) -> void:
	if busy:return
	selected=index
	render()

func connector(parent: Control,a: Vector2,b: Vector2,live: bool) -> void:
	var wire:=Line2D.new()
	wire.points=PackedVector2Array([a,b])
	wire.width=5
	wire.default_color=Color("109185") if live else Color("b2d4e2")
	wire.antialiased=true
	parent.add_child(wire)

func render() -> void:
	if base:
		remove_child(base)
		base.queue_free()
	options.clear()
	base=ui.panel(self,Rect2(56,43,1488,812),WHITE,46,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(44,21,476,58),"Skill tree",37,BLUE,900)
	ui.label(base,Rect2(462,26,900,53),ui.data.character.training.classLabel+"   ·   100 action XP earns 1 point on that path",19,SEA,765,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.button(base,Rect2(1396,24,53,53),"",ui.game.load_bootstrap,PALE,BLUE,16,"close")
	var roles: Array=ui.data.character.training.roles
	for i in roles.size():
		var role: Dictionary=roles[i]
		var total:=0
		for entry in web:
			if entry.role==role.id:total+=int(entry.points)
		var caption: String=role.label+("   +%d"%total if total>0 else "")
		ui.button(base,Rect2(37+203*i,98,192,51),caption,choose_role.bind(role.id),LIME if role_id==role.id else PALE,BLUE,17)
	var panel=ui.panel(base,Rect2(37,172,1414,418),Color("edf7fc"),34)
	var group:=web.filter(func(a):return a.role==role_id)
	var current: Dictionary=group.filter(func(a):return a.key==root_id)[0]
	var primary:=Vector2(410,214)
	for i in group.size():
		var node: Dictionary=group[i]
		var chosen: bool=node.key==root_id
		var y:=20+97*i
		connector(panel,Vector2(206,y+42),primary,chosen)
		var tab=ui.button(panel,Rect2(19,y,269,83),"",choose_primary.bind(node.key),MINT if chosen else WHITE,BLUE,18)
		ui.label(tab,Rect2(16,6,234,34),node.label,18,BLUE,825)
		ui.label(tab,Rect2(16,39,237,27),"Rank %d    ·    %d / 100    ·    %d pt"%[node.rank,int(node.xp)%100,node.points],15,SEA,670)
		ui.panel(tab,Rect2(18,68,228,5),Color("cae1ea"),3)
		if int(node.xp)%100:ui.panel(tab,Rect2(18,68,228*(int(node.xp)%100)/100.,5),SEA,3)
		tab.tooltip_text="Earn XP from  "+"  ·  ".join(node.actions)
	var count:=ceili(current.perks.size()/2.)
	var space:=minf(195,770./maxi(count-1,1))
	var first:=612.0+(690.0-space*(count-1))*.5
	for i in current.perks.size():
		var perk: Dictionary=current.perks[i]
		var col:=floori(i/2.)
		var x:=first+col*space
		var y:=90 if i%2==0 else 286
		connector(panel,primary if col==0 else Vector2(x-space,y),Vector2(x,y),perk.available)
	for i in current.perks.size():
		var perk: Dictionary=current.perks[i]
		var x:=first+floori(i/2.)*space
		var y:=90 if i%2==0 else 286
		var color: Color=MINT if perk.level else AMBER if perk.active else WHITE if perk.available else Color("d7e7f0")
		if i==selected:ui.panel(panel,Rect2(x-50,y-50,100,100),SEA,50)
		var circle=ui.button(panel,Rect2(x-44,y-44,88,88),"%d / 3"%perk.level,choose.bind(i),color,BLUE if perk.available else MID,18,"",44)
		options[perk.id]=circle
		circle.tooltip_text=perk.label+"   ·   "+perk.effect
		var caption=ui.label(panel,Rect2(x-85,y+49,170,53),perk.label,16,BLUE if perk.available else MID,800 if i==selected else 620,CENTER)
		caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		for p in 3:ui.panel(circle,Rect2(24+p*15,63,10,7),SEA if p<perk.level else Color("afcbd8"),4)
	ui.panel(panel,Rect2(332,136,156,156),BLUE,78)
	ui.label(panel,Rect2(340,163,140,40),"RANK %d"%current.rank,22,WHITE,850,CENTER)
	ui.label(panel,Rect2(337,208,146,43),"%d pt"%current.points,30,LIME,880,CENTER)
	var focus: Dictionary=current.perks[selected]
	var title:=str(focus.label)+"   ·   "+("Active" if focus.active else "Passive")+"   ·   Rank %d / 3"%focus.level
	ui.label(base,Rect2(49,599,1071,55),title,24,BLUE,850)
	info=ui.label(base,Rect2(50,649,1034,64),focus.effect+("   Next rank allows %d per shift."%(focus.level+1) if focus.active and focus.level<3 else ""),18,MID)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var why: String="Full rank" if focus.level==3 else "Learn "+focus.requires if not focus.available else "Earn %d more XP"%(100-int(current.xp)%100) if current.points<1 else "Spend 1 point"
	var can: bool=focus.level<3 and focus.available and current.points>0
	spend=ui.button(base,Rect2(1109,623,336,75),why,invest.bind(current,focus),LIME if can else PALE,BLUE,18)
	spend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var source=ui.label(base,Rect2(49,718,1378,66),"Earn "+current.label+" XP    ·    "+"    /    ".join(current.actions),17,SEA,690)
	source.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func invest(node: Dictionary,perk: Dictionary) -> void:
	if busy or not perk.available or perk.level>=3 or node.points<1:return
	busy=true
	ui.game.api.post_json("/v1/character/specialize",{"node":node.key,"perk":perk.id,"level":perk.level},func(ok: bool,data: Dictionary,_code: int):
		busy=false
		if not ok:
			info.text=data.error.message
			return
		web=data.web
		ui.data.character.web=web
		ui.data.character.training=data.training
		render())
