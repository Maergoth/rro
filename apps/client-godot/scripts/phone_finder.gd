extends RefCounted
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const MINT:=Color("c3efde")
const ICONS:=["chef","car","home","earth","music","cart"]
var app
var cards:Array=[]
var more:=false
var index:=0
var editing:=false
var profile:Dictionary={}
var draft:Dictionary={}
var ready:=false

func setup(device) -> void:
	app=device

func back() -> bool:
	if not editing:return false
	editing=false
	app.draw()
	return true

func fetch(after:="") -> void:
	app.request({"action":"finder","after":after},_receive)

func _receive(data:Dictionary) -> void:
	ready=true
	index=0
	cards=data.cards
	more=data.more
	profile=data.profile if data.get("profile") else {}
	editing=false
	app.draw()

func draw() -> void:
	if editing:
		_edit()
		return
	var w:float=app.w
	var h:float=app.h
	app.button(Rect2(0,0,w*.5-6,54),"Edit my profile" if profile else "List my profile",_list,true).disabled=not ready
	app.button(Rect2(w*.5+6,0,w*.5-6,54),"Invitations",app.open.bind("friends"))
	if index>=cards.size():
		var line:="You've seen every profile." if index else "Nobody new is listed yet."
		app.para(app.view,Rect2(10,h*.5-95,w-20,84),line if ready else "Finding profiles…",25,INK,true)
		app.button(Rect2(w*.5-152,h*.5+18,304,58),"Check again",fetch,true)
		app.notice("You’re listed on Friend Finder." if profile else "Only players who choose to be listed appear here.")
		return
	var p:Dictionary=cards[index]
	var wide:=w>h
	var body:=Rect2(0,74,w,h-156)
	var side:=minf(260.,w*.32) if wide else minf(255.,body.size.y*.34)
	UI.block(app.view,body,Color("fffdf7"))
	UI.block(app.view,Rect2(body.position,Vector2(side,body.size.y) if wide else Vector2(w,side)),INK)
	var center:=Vector2(side*.5,body.get_center().y) if wide else Vector2(w*.5,body.position.y+side*.5)
	var size:=minf(side*.56,125)
	UI.mark(app.view,p.icon,center.x-size*.5,center.y-size*.5,size,MINT)
	var x:=side+22 if wide else 24.
	var y:=95. if wide else body.position.y+side+24
	var width:=w-x-24
	var height:=body.end.y-y-14
	UI.text(app.view,Rect2(x,y,width,54),p.name,32,INK,810,HORIZONTAL_ALIGNMENT_CENTER,true)
	var intro:Label=app.para(app.view,Rect2(x,y+60,width,height-140),p.bio,23,INK,true)
	if intro.get_line_count()*(intro.get_line_height()+3)>intro.size.y:intro.add_theme_font_size_override("font_size",18)
	if p.interests:app.para(app.view,Rect2(x,body.end.y-90,width,78),p.interests,19,SEA,true)
	app.button(Rect2(0,h-63,w*.5-6,63),"Pass",_next)
	app.button(Rect2(w*.5+6,h-63,w*.5-6,63),"Like & invite",_like,true)
	app.notice("A like sends a friend request. Only accepted friends can contact you privately.")

func _next() -> void:
	if app.host.busy:return
	if index==cards.size()-1 and more:
		fetch(cards.back().id)
		return
	index+=1
	app.draw()

func _like() -> void:
	app.request({"action":"like","peer":cards[index].id},func(_data):
		_next()
		if not app.host.busy:app.notice("Invitation sent. Check Friends to manage your invitations."))

func _list() -> void:
	draft=profile.duplicate() if profile else {"bio":"","interests":"","icon":"chef"}
	editing=true
	app.draw()

func _edit() -> void:
	var w:float=app.w
	var h:float=app.h
	var y:=maxf(0,h*.5-240)
	var gap:=10.
	var size:=minf(81.,(w-gap*5)/6.)
	var start:=(w-(size+gap)*6.+gap)*.5
	for i in ICONS.size():
		var icon:String=ICONS[i]
		var b:Button=app.button(Rect2(start+i*(size+gap),y,size,size),"",_choose.bind(icon),draft.icon==icon)
		UI.mark(b,icon,size*.22,size*.22,size*.56,MINT if draft.icon==icon else INK)
	var intro:TextEdit=app.area_edit(Rect2(0,y+97,w,139),"Introduce your character in up to 170 characters.",draft.bio)
	intro.text_changed.connect(func():draft.bio=intro.text.replace("\n"," "))
	var interests:LineEdit=app.field(Rect2(0,y+250,w,55),"Interests or favorite places",72,draft.interests)
	interests.text_changed.connect(func(value):draft.interests=value)
	app.para(app.view,Rect2(0,y+308,w,94),"Your character name, icon and description will be visible to other players, even while offline.",19,INK,true)
	var space:=(w-20)/3.
	app.button(Rect2(0,y+414,space,59),"Cancel",back)
	if profile:app.button(Rect2(space+10,y+414,space,59),"Unlist",_save.bind(false))
	app.button(Rect2(2*space+20,y+414,space,59),"Save listing" if profile else "List me",_save.bind(true),true)
	app.notice("Use in-game details. Keep personal contact information private.")

func _choose(icon:String) -> void:
	draft.icon=icon
	app.draw()

func _save(listed:bool) -> void:
	if listed and (not draft.bio.strip_edges() or draft.bio.length()>170):
		app.notice("Write an introduction of up to 170 characters.")
		return
	app.request(draft.merged({"action":"profile","listed":listed}),func(data):
		_receive(data)
		app.notice("Your profile is listed." if listed else "Your listing was removed."))
