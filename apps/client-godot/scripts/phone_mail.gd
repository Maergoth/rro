extends RefCounted
## Body text is fetched only when a letter is opened. Addressing and replying
## both use the same friends list and the same server-side permission check.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const MINT:=Color("c3efde")
var app
var mode:="box"
var sent:=false
var pages:Array[int]=[0]
var letters:Array=[]
var more:=false
var letter:Dictionary={}
var recipients:Array=[]
var peer:Dictionary={}
var subject:=""
var body:=""
var nonce:=""
var previous:=""
var deleting:=false

func setup(device,p:Dictionary) -> void:
	app=device
	if p:_write(p)

func back() -> bool:
	if deleting:
		deleting=false
		app.draw()
		return true
	if mode=="box":return false
	if mode=="write" and letter:
		mode="read"
		app.draw()
	else:_box(sent,false)
	return true

func draw() -> void:
	match mode:
		"box":_inbox()
		"read":_read()
		"address":_choose()
		"write":_compose()

func _box(outgoing:bool,reset:=true) -> void:
	if app.host.busy:return
	if reset:pages=[0]
	sent=outgoing
	letter={}
	deleting=false
	mode="box"
	app.query=""
	app.draw()
	fetch()

func fetch(passive:=false,before:=-1) -> void:
	var payload:={"action":"mail","sent":sent}
	var cursor:=pages.back() as int
	if before:
		if before>0:cursor=before
	elif pages.size()>1:cursor=pages[-2]
	if cursor:payload.before=cursor
	app.next_poll=Time.get_ticks_msec()+(60000 if app.comms.online else 12000)
	app.request(payload,func(data:Dictionary):
		if mode!="box":return
		if before>0:pages.append(before)
		elif before==0 and pages.size()>1:pages.pop_back()
		if passive and hash(letters)==hash(data.letters) and more==data.more:return
		var position:=int(app.scroll.scroll_vertical) if passive and is_instance_valid(app.scroll) else 0
		letters=data.letters
		more=data.more
		app.draw()
		if position:app.scroll.set_deferred("scroll_vertical",position),passive)

func _inbox() -> void:
	var w:float=app.w
	var h:float=app.h
	var width:=(w-20)/3.
	app.button(Rect2(0,0,width,54),"Inbox",_box.bind(false),not sent)
	app.button(Rect2(width+10,0,width,54),"Sent",_box.bind(true),sent)
	app.button(Rect2(2*width+20,0,width,54),"Write mail",_new,true)
	var paged:=more or pages.size()>1
	var list:Control=app.scroller(70,h-70-(68 if paged else 0))
	var y:=0.
	for row in letters:
		var mark:bool=row.unread and not sent
		UI.block(list,Rect2(0,y,w-18,94),MINT if mark else TAN)
		var label:=("To " if sent else "From ")+str(row.name)
		UI.text(list,Rect2(14,y+6,w-172,40),row.subject,22,INK,780)
		if w>630:
			UI.text(list,Rect2(14,y+46,w-368,34),label,17,SEA,640)
			UI.text(list,Rect2(w-353,y+46,203,34),app.date(row.sent),16,SEA,650,HORIZONTAL_ALIGNMENT_RIGHT)
		else:UI.text(list,Rect2(14,y+46,w-172,34),label,17,SEA,650)
		app.host.action(list,Rect2(w-143,y+19,112,54),"Unread" if mark else "Open",_open.bind(row),mark,18)
		y+=103
	if not letters:
		app.para(list,Rect2(0,36,w-20,92),"Your sent folder is empty." if sent else "No letters in your inbox.",22,INK,true)
	list.custom_minimum_size=Vector2(w-18,maxf(155,y))
	if paged:
		app.button(Rect2(0,h-56,w*.5-6,56),"‹ Newer",fetch.bind(false,0)).disabled=pages.size()<=1
		app.button(Rect2(w*.5+6,h-56,w*.5-6,56),"Older ›",_older).disabled=not more
	app.notice("Private mail between friends   ·   Latest 80 letters per pair")

func _older() -> void:
	if letters:fetch(false,int(letters.back().id))

func _open(row:Dictionary) -> void:
	app.request({"action":"mail-open","id":row.id},func(data):
		letter=data.letter
		mode="read"
		app.draw())

func _read() -> void:
	var w:float=app.w
	var h:float=app.h
	app.button(Rect2(0,0,144,52),"‹ Sent" if sent else "‹ Inbox",back)
	UI.text(app.view,Rect2(158,0,w-162,52),app.date(letter.sent),17,SEA,680,HORIZONTAL_ALIGNMENT_RIGHT)
	var list:Control=app.scroller(66,h-144)
	UI.text(list,Rect2(0,0,w-18,44),("To " if sent else "From ")+letter.name,23,SEA,760)
	var title:Label=app.para(list,Rect2(0,50,w-18,45),letter.subject,26)
	title.size.y=title.get_line_count()*(title.get_line_height()+6)
	var y:=title.position.y+title.size.y+18.
	UI.block(list,Rect2(0,y-8,w-18,2),TAN)
	var text:Label=app.para(list,Rect2(0,y,w-25,46),letter.body,22)
	text.size.y=text.get_line_count()*(text.get_line_height()+6)
	text.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	list.custom_minimum_size=Vector2(w-18,y+text.size.y+12)
	app.button(Rect2(0,h-60,w*.5-6,60),"Delete my copy" if not deleting else "Confirm deletion",_delete)
	if deleting:
		app.button(Rect2(w*.5+6,h-60,w*.5-6,60),"Cancel",back,true)
	else:
		app.button(Rect2(w*.5+6,h-60,w*.5-6,60),"Write again" if sent else "Reply",_reply,true)
	app.notice("Deleting removes only your copy." if deleting else "Private mail")

func _delete() -> void:
	if not deleting:
		deleting=true
		app.draw()
		return
	app.request({"action":"mail-delete","id":letter.id},func(_data):_box(sent))

func _reply() -> void:
	var title:=str(letter.subject)
	if not title.begins_with("Re: "):title="Re: "+title
	_write({"id":letter.peer,"name":letter.name},title.left(72))
	app.draw()

func _new() -> void:
	app.request({"action":"people","known":true},func(data):
		letter={}
		recipients=data.people.filter(func(p):return p.relation=="friend")
		mode="address"
		app.draw())

func _choose() -> void:
	var w:float=app.w
	app.button(Rect2(0,0,125,54),"‹ Mail",back)
	var field:LineEdit=app.field(Rect2(138,0,w-138,54),"Find a friend",42,app.query)
	field.text_changed.connect(func(query):
		app.query=query
		app.scroll.scroll_vertical=0
		_contacts())
	app.scroller(69,app.h-69)
	_contacts()
	app.notice("Choose a friend to write to.")

func _contacts() -> void:
	var w:float=app.w
	var y:=0.
	var list:Control=app.list
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for p in recipients:
		if app.query and not str(p.name).to_lower().contains(app.query.strip_edges().to_lower()):continue
		UI.block(list,Rect2(0,y,w-18,78),TAN)
		UI.text(list,Rect2(16,y,w-184,78),p.name,23,INK,760)
		app.host.action(list,Rect2(w-160,y+13,126,52),"Write",_select.bind(p),true)
		y+=88
	if y==0:
		UI.text(list,Rect2(0,24,w-18,70),"No matching contacts" if recipients else "Add a friend to exchange mail.",22,INK,670,HORIZONTAL_ALIGNMENT_CENTER)
		if not recipients:app.host.action(list,Rect2(w*.5-124,110,230,56),"Open Contacts",app.open.bind("contacts"),true)
	list.custom_minimum_size=Vector2(w-18,maxf(182,y))
	app.host.phone.refresh()

func _select(p:Dictionary) -> void:
	_write(p)
	app.draw()

func _write(p:Dictionary,title:="") -> void:
	peer=p
	mode="write"
	subject=title
	body=""
	previous=""

func _compose() -> void:
	var w:float=app.w
	var h:float=app.h
	app.button(Rect2(0,0,130,52),"‹ Mail",back)
	UI.text(app.view,Rect2(148,0,w-154,52),"To "+str(peer.name),23,INK,760)
	var title:LineEdit=app.field(Rect2(0,68,w,56),"Subject",72,subject)
	title.text_changed.connect(func(value):subject=value)
	var content:TextEdit=app.area_edit(Rect2(0,140,w,h-218),"Write your letter",body)
	var length:=UI.text(app.view,Rect2(0,h-60,w-246,60),"%d / 1,000"%body.length(),20,SEA,690)
	content.text_changed.connect(func():
		body=content.text
		length.text="%d / 1,000"%body.length()
		length.add_theme_color_override("font_color",SEA if body.length()<=1000 else Color("903c27"))
		app.host.phone.refresh())
	app.button(Rect2(w-227,h-60,227,60),"Send mail",_send,true)
	app.notice("Your friend can read this letter when they next sign in.")

func _send() -> void:
	if not subject.strip_edges() or not body.strip_edges() or body.length()>1000:
		app.notice("Add a subject and write a letter of up to 1,000 characters.")
		return
	var key:=subject+"\n"+body
	if key!=previous:
		previous=key
		nonce=app._nonce()
	app.request({"action":"mail-send","peer":peer.id,"subject":subject,"text":body,"nonce":nonce},func(_data):
		_box(true))
