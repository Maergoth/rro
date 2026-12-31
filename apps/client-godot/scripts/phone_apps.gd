extends Node
## Phone app state stays on the device across rotations. Page changes detach
## outstanding replies and only the current, visible app can acknowledge mail.
const Bindings=preload("res://scripts/control_bindings.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Arcade=preload("res://scripts/phone_arcade.gd")
const Classics=preload("res://scripts/phone_classics.gd")
const Mailbox=preload("res://scripts/phone_mail.gd")
const Finder=preload("res://scripts/phone_finder.gd")
const Images=preload("res://scripts/phone_images.gd")
const Social=preload("res://scripts/phone_social.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const MINT:=Color("c3efde")
const RUST:=Color("903c27")
const PATH:="/v1/character/phone"
var host
var comms
var slug:=""
var view:Control
var w:float
var h:float
var scroll:ScrollContainer
var list:Control
var loading:=false
var version:=0
var next_poll:=0
var nonce:=""
var query:=""
var max_rows:=28
var roster:Array=[]
var contact:Dictionary={}
var confirm:=""
var messages:Array=[]
var draft:=""
var previous:=""
var input:LineEdit
var reading:=0
var unread_until:=0
var clock:Label
var elapsed:=-1
var mail:Mailbox
var finder:Finder
var social:Social
var shot:Image
var preview:TextureRect
var caption:LineEdit
var pages:Array[int]=[0]
var photo:Dictionary={}
var more:=false
var next_draw:=0
var zoom:=1.
var dragging:=false
var turn:=Vector2.ZERO
var controlling:=false
var focused:=true

func _nonce() -> String:
	return "%d-%d"%[Time.get_ticks_usec(),randi()]

func _exit_tree() -> void:
	stop_camera()

func leave() -> void:
	stop_camera()
	version+=1
	if loading:host.busy=false
	loading=false
	slug=""
	roster=[]
	contact={}
	messages=[]
	photo={}
	more=false
	shot=null
	mail=null
	finder=null
	social=null
	reading=0
	unread_until=0
	query=""
	max_rows=28
	draft=""
	previous=""
	confirm=""
	pages=[0]
	zoom=1.
	clock=null
	if is_instance_valid(view):
		view.hide()
		view.queue_free()
	view=null

func back() -> bool:
	if host.busy:return true
	if confirm:
		confirm=""
		if slug in ["contacts","friends"]:contact={}
		draw()
		return true
	if slug=="messages" and contact:
		open("messages")
		return true
	if mail:return mail.back()
	if finder:return finder.back()
	if social:return social.back()
	if slug=="camera" and shot:
		open("camera")
		return true
	if slug=="games":
		for child in host.page.get_children():
			if child is Classics:
				open("games")
				return true
	return false

func open(tab:String,peer:Dictionary={}) -> void:
	if host.busy:return
	if is_instance_valid(host.get("launcher")) and host.launcher.current!=tab:
		host.launcher.open_app(tab,true,peer)
		return
	leave()
	slug="friends" if tab=="people" else tab
	if not comms:
		comms=host.game.phone_comms
		comms.changed.connect(_changed)
		comms.activity.connect(_activity)
	host.tab=slug
	host.shell()
	host.notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if slug=="games":
		if host.game.bootstrap.character.get("phoneModel","")=="basic":
			notice("Upgrade your device to play arcade games.")
			return
		var arcade:=Arcade.new()
		host.page.add_child(arcade)
		arcade.setup(host)
		reflow()
		return
	contact=peer
	if slug=="mail":
		mail=Mailbox.new()
		mail.setup(self,peer)
	elif slug=="finder":
		finder=Finder.new()
		finder.setup(self)
	elif slug=="feed":
		social=Social.new()
		social.app=self
	draw()
	match slug:
		"contacts","friends","messages","call":
			if slug=="call" and peer:comms.dial(peer)
			if slug!="call" or not comms.call_state:_fetch()
		"mail":
			if not peer:mail.fetch()
		"finder":finder.fetch()
		"album":_album()
		"feed":social.fetch()

func reflow() -> void:
	if not slug:return
	if social and social.mode=="auction":
		w=host.page.size.x-48
		h=host.page.size.y-152
		view.size=Vector2(w,h)
		social.fit_auction()
		return
	if slug=="games":
		for child in host.page.get_children():
			if child is Arcade or child is Classics:_fit_game(child)
		host.phone.refresh()
		return
	var status:String=host.notice.text
	var position:=scroll.scroll_vertical if is_instance_valid(scroll) else 0
	draw()
	host.notice.text=status
	if is_instance_valid(scroll):scroll.set_deferred("scroll_vertical",position)

func _fit_game(game:Control) -> void:
	var top:=64. if game is Classics else 0.
	var tall:bool=host.page.size.y>host.page.size.x
	if game is Arcade and game.crypt:game.crypt.fit(tall)
	var header:=86. if tall else 8.
	var available:Vector2=host.page.size-Vector2(32,header+62.)
	var extent:=game.size+Vector2(0,top)
	var k:=minf(available.x/extent.x,available.y/extent.y)
	game.scale=Vector2.ONE*k
	game.position=Vector2(16,header+top*k)+(available-extent*k)*.5

func draw() -> void:
	stop_camera()
	scroll=null
	list=null
	clock=null
	if is_instance_valid(view):
		view.hide()
		view.queue_free()
	view=Control.new()
	w=host.page.size.x-48
	h=host.page.size.y-152
	UI.place(host.page,view,Rect2(24,88,w,h))
	if confirm=="share":
		_audience()
		host.phone.refresh()
		return
	match slug:
		"contacts","friends":
			if confirm:_confirm_contact()
			else:_people()
		"messages":
			if contact:_conversation()
			else:_people()
		"call":
			if comms.call_state:_in_call()
			else:_people()
		"finder":finder.draw()
		"mail":mail.draw()
		"camera":_camera()
		"album":_show_photo()
		"feed":social.draw()
	host.phone.refresh()

func notice(message:String) -> void:
	host.notice.text=message
	host.phone.refresh()

func request(body:Dictionary,cb:Callable,passive:=false) -> void:
	if host.busy or (passive and loading):return
	body.character=host.game.bootstrap.character.id
	var here:=host.page.get_instance_id() as int
	version+=1
	var token:=version
	loading=true
	if not passive:
		host.busy=true
		notice("Connecting…")
	var path:=PATH+"/photo" if body.has("frame") else PATH
	host.game.api.request_json(path,HTTPClient.METHOD_POST,body,func(ok:bool,data:Dictionary,code:int):
		if token!=version or not is_instance_valid(host) or host.is_queued_for_deletion():return
		loading=false
		host.busy=false
		if not is_instance_valid(host.page) or here!=host.page.get_instance_id() or host.game.bootstrap.get("character",{}).get("id")!=body.character:return
		if ok:
			if not passive:host.notice.text=""
			cb.call(data)
		else:
			if code in [403,404] and (contact or body.action=="mail-open") and body.action!="profile":
				open("friends")
			notice(data.get("error",{}).get("message","Couldn’t connect. Try again."))
		host.phone.refresh(),true)

func _changed() -> void:
	if slug=="call" and not host.is_queued_for_deletion():
		draw()
		if not comms.call_state and not loading:next_poll=0
	elif slug=="contacts" and not confirm:_rows()

func _activity(kind:String) -> void:
	if slug in ["messages","friends","contacts","call","mail"] and kind in ["ready","friends","messages","mail"]:
		next_poll=0
	if social and kind=="friends" and social.mode=="feed" and not host.busy:social.fetch()

func _process(dt:float) -> void:
	if not slug or not is_instance_valid(host) or host.is_queued_for_deletion():return
	if not host.phone.is_visible_in_tree():
		if controlling:stop_camera()
		return
	var now:=Time.get_ticks_msec()
	if social:social.tick(now)
	if slug=="call" and comms.call_state:
		if is_instance_valid(clock):
			var seconds:=floori((now-int(comms.started))*.001)
			if elapsed!=seconds:
				elapsed=seconds
				clock.text="%02d:%02d"%[floori(elapsed/60.),elapsed%60]
				host.phone.refresh()
		return
	if not host.busy and not loading and not confirm and now>=next_poll and focused:
		if slug in ["messages","friends","contacts","call"]:_fetch(true)
		elif mail and mail.mode=="box":mail.fetch(true)
	if unread_until and not reading and focused:_read_visible()
	if framing():
		var movement:=Input.get_vector("move_left","move_right","move_up","move_down")
		if host.camera_controls.is_valid():
			controlling=true
			host.camera_controls.call(turn,movement,minf(dt,.12))
		if now>=next_draw or turn or movement:
			next_draw=now+85
			host.phone.refresh()
		turn=Vector2.ZERO
	elif controlling or dragging or turn:stop_camera()

func field(area:Rect2,hint:String,limit:int,value:="") -> LineEdit:
	var edit:=LineEdit.new()
	edit.placeholder_text=hint
	edit.max_length=limit
	edit.text=value
	_style_field(edit)
	UI.place(view,edit,area)
	return edit

func _style_field(edit:Control) -> void:
	edit.add_theme_font_override("font",UI.font(580))
	edit.add_theme_font_size_override("font_size",21)
	edit.add_theme_color_override("font_color",INK)
	edit.add_theme_color_override("caret_color",SEA)
	edit.add_theme_color_override("font_placeholder_color",Color("58716c"))
	for mode in ["normal","focus"]:
		var skin:=UI.box(Color.WHITE,SEA if mode=="focus" else TAN,12,2)
		skin.set_content_margin_all(12)
		edit.add_theme_stylebox_override(mode,skin)

func area_edit(area:Rect2,hint:String,value:String) -> TextEdit:
	var edit:=TextEdit.new()
	edit.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	edit.placeholder_text=hint
	edit.text=value
	edit.scroll_fit_content_height=false
	_style_field(edit)
	UI.place(view,edit,area)
	return edit

func scroller(y:float,height:float) -> Control:
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(view,scroll,Rect2(0,y,w,height))
	list=Control.new()
	scroll.add_child(list)
	return list

func button(area:Rect2,title:String,fn:Callable,accent:=false,pt:=20) -> Button:
	return host.action(view,area,title,fn,accent,pt)

func para(parent:Control,area:Rect2,body:String,pt:=21,tint:=INK,center:=false) -> Label:
	var label:=UI.text(parent,area,body,pt,tint,630,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	return label

func date(ms:float) -> String:
	return Time.get_datetime_string_from_unix_time(int(ms*.001),true).left(16)+" UTC"

func _fetch(passive:=false) -> void:
	next_poll=Time.get_ticks_msec()+(25000 if comms.online or slug!="messages" else 3500)
	if slug=="messages" and contact:
		request({"action":"thread","peer":contact.id},_messages,passive)
	else:request({"action":"people","previews":slug=="messages","known":slug!="contacts"},_show_people,passive)

func _people() -> void:
	var options:Array=[["Refresh",_fetch]]
	match slug:
		"friends":
			options.push_front(["Contacts",open.bind("contacts")])
			notice("Accept invitations here. Only friends can call or exchange mail and messages.")
		"contacts":
			options.push_front(["Find friends",open.bind("finder")])
			notice("Your friends and online players with phones. Search for a character by name.")
		"messages":
			options.push_front(["Friends",open.bind("friends")])
			notice("Open a conversation to read or send a private message.")
		"call":
			options.push_front(["Friends",open.bind("friends")])
			notice(comms.feedback if comms.feedback else "Calling uses your microphone only after your friend answers." if comms.online else "Connecting to voice calls…")
	var width:=139. if w>600 else 119.
	var search:=field(Rect2(0,0,w-options.size()*width,56),"Search by name",42,query)
	search.clear_button_enabled=true
	search.text_changed.connect(func(value:String):
		query=value
		max_rows=28
		scroll.scroll_vertical=0
		_rows())
	for i in options.size():
		button(Rect2(w-(options.size()-i)*width+10,0,width-10,56),options[i][0],options[i][1],i==0,17)
	scroller(72,h-72)
	_rows()

func _show_people(data:Dictionary) -> void:
	if confirm or (slug=="call" and comms.call_state):return
	if slug=="contacts":data.people.sort_custom(func(a,b):return a.name.naturalnocasecmp_to(b.name)<0)
	if hash(roster)!=hash(data.people) or not roster:
		roster=data.people
		_rows()
	if not host.notice.text:
		host.notice.text={
			"contacts":"Your friends and online players with phones.",
			"friends":"Accept invitations here. Only friends can call, message or share photos.",
			"messages":"Choose a friend to open a private conversation.",
			"call":comms.feedback if comms.feedback else "Your microphone starts only after your friend answers." if comms.online else "Connecting to voice calls…"
		}.get(slug,"")

func _badge(root:Control,x:float,y:float,diameter:float,title:String,active:bool) -> void:
	var panel:=Panel.new()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(SEA if active else INK,Color.TRANSPARENT,int(diameter*.5)))
	UI.place(root,panel,Rect2(x,y,diameter,diameter))
	UI.text(panel,Rect2(0,0,diameter,diameter),title.left(1).to_upper(),int(diameter*.53),MINT,790,HORIZONTAL_ALIGNMENT_CENTER,true)

func _rows() -> void:
	if not is_instance_valid(list):return
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var y:=0.
	var end:=w-18.
	var stacked:=end<590
	var row_h:=145. if stacked else 96.
	var rows:=0
	for p in roster:
		if query and not str(p.name).to_lower().contains(query.strip_edges().to_lower()):continue
		if slug in ["messages","mail","call"] and p.relation!="friend":continue
		if slug=="friends" and p.relation=="online":continue
		if rows>=max_rows:
			host.action(list,Rect2(0,y,end,55),"Show more",_more_rows)
			y+=64
			break
		rows+=1
		var status:String={"incoming":"Friend request","friend":"Friends","online":"Available","sent":"Invitation sent","blocked":"Blocked"}[p.relation]
		var choices:Array={"incoming":[["Accept","accept"],["Decline","cancel"],["Block","block"]],"friend":[["Message","chat"],["Remove","remove"],["Block","block"]],"online":[["Add friend","request"],["Block","block"]],"sent":[["Withdraw","cancel"]],"blocked":[["Unblock","unblock"]]}[p.relation]
		if p.relation=="friend":
			match slug:
				"contacts":choices=[["Message","chat"],["Mail","compose"],["Call","dial"]]
				"messages":choices=[["Open  ·  %d"%int(p.unread) if p.unread else "Open","chat"]]
				"call":choices=[["Call","dial"]]
		if slug=="messages":status=p.preview if p.preview else "Start a conversation"
		elif p.relation!="blocked":status+="   ·   Online" if p.online else "   ·   Offline"
		var accent:bool=p.relation=="incoming" or (p.unread and slug=="messages")
		UI.block(list,Rect2(0,y,end,row_h-8),MINT if accent else TAN)
		_badge(list,12,y+14,54,p.name,bool(p.online))
		var action_w:=121. if choices.size()==1 else 111.
		var label_w:=end-94-(0. if stacked else choices.size()*action_w)
		UI.text(list,Rect2(80,y+5,label_w,38),p.name,23,INK,790)
		UI.text(list,Rect2(80,y+42,label_w,34),status,18,SEA,690)
		for i in choices.size():
			var c:Array=choices[i]
			var x:=end-(choices.size()-i)*action_w
			var b:Button=host.action(list,Rect2(x,y+(79 if stacked else 18),action_w-9,50),c[0],_decide.bind(p,c[1]),i==0,17)
			if c[1]=="dial":
				b.disabled=not comms.online or not p.online or not comms.call_state.is_empty()
				if not p.online:b.text="Offline"
		y+=row_h
	if y==0:
		var empty:String={"messages":"Add a friend in Contacts to start messaging.","friends":"Find your first friend in Contacts.","call":"Add a friend to make a voice call."}.get(slug,"No contacts available yet.")
		para(list,Rect2(4,50,end-8,90),"No matching contacts" if query else empty,23,INK,true)
	list.custom_minimum_size=Vector2(end,maxf(165,y))
	host.phone.refresh()

func _more_rows() -> void:
	max_rows+=28
	_rows()

func _decide(p:Dictionary,action:String) -> void:
	if host.busy:return
	match action:
		"chat":open("messages",p)
		"compose":open("mail",p)
		"dial":open("call",p)
		"block","remove":
			contact=p
			confirm=action
			draw()
		_:_change(p,action)

func _confirm_contact() -> void:
	var y:=h*.5-150
	UI.text(view,Rect2(10,y,w-20,62),confirm.capitalize()+" "+contact.name+"?",30,INK,760,HORIZONTAL_ALIGNMENT_CENTER)
	var message:="This deletes both players’ mail and messages and ends calls and photo sharing."
	if confirm=="block":message+=" They will no longer see you on their phone."
	para(view,Rect2(24,y+62,w-48,142),message,21,INK,true)
	button(Rect2(w*.5-190,y+224,180,58),"Cancel",back)
	button(Rect2(w*.5+10,y+224,180,58),confirm.capitalize(),_change.bind(contact,confirm),true)
	notice("")

func _change(p:Dictionary,action:String) -> void:
	request({"action":action,"peer":p.id},func(data:Dictionary):
		confirm=""
		contact={}
		roster=data.people
		draw()
		notice({"block":"Contact blocked.","remove":"Friend removed.","accept":"You’re now friends.","cancel":"Invitation closed.","request":"Invitation sent.","unblock":"Contact unblocked."}[action]))

func _conversation() -> void:
	button(Rect2(0,0,136,52),"‹ Messages",open.bind("messages"),false,17)
	UI.text(view,Rect2(148,0,w-285,52),contact.name,25,INK,790)
	button(Rect2(w-120,0,120,52),"Mail",open.bind("mail",contact))
	scroller(68,h-150)
	input=field(Rect2(0,h-62,w-145,60),"Message "+contact.name,200,draft)
	input.text_changed.connect(func(value):draft=value)
	input.text_submitted.connect(func(_text:String):_send())
	button(Rect2(w-132,h-62,132,60),"Send",_send,true)
	_draw_thread(true)
	notice("Private conversation   ·   Latest 80 messages")

func _send() -> void:
	if host.busy:return
	if not input.text.strip_edges():
		notice("Write a message first.")
		return
	draft=input.text
	if previous!=draft:
		previous=draft
		nonce=_nonce()
	request({"action":"send","peer":contact.id,"nonce":nonce,"text":draft},func(data:Dictionary):
		if input.text==previous:
			input.clear()
			draft=""
		previous=""
		_messages(data,true))

func _messages(data:Dictionary,follow:=false) -> void:
	notice("Private conversation   ·   Latest 80 messages")
	if hash(messages)==hash(data.messages):return
	follow=follow or not messages or scroll.scroll_vertical+scroll.size.y>=list.custom_minimum_size.y-8
	messages=data.messages
	unread_until=0
	for row in messages:
		if row.unread:unread_until=int(row.id)
	_draw_thread(follow)

func _draw_thread(follow:bool) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var y:=0.
	var line_w:=floorf(minf(w*.81,780))
	for m in messages:
		var mine:bool=m.sender==host.game.bootstrap.character.id
		var x:=w-20-line_w if mine else 0.
		var label:=para(list,Rect2(x+17,y+9,line_w-34,34),m.body,20)
		label.size.y=maxf(34,label.get_line_count()*(label.get_line_height()+5))
		var bg:=UI.block(list,Rect2(x,y,line_w,label.size.y+42),MINT if mine else TAN)
		list.move_child(bg,label.get_index())
		UI.text(list,Rect2(x+16,y+label.size.y+8,line_w-32,24),date(m.sent),14,SEA,650,HORIZONTAL_ALIGNMENT_RIGHT)
		y+=bg.size.y+10
	if not messages:UI.text(list,Rect2(0,44,w-18,78),"Say hello to "+contact.name,23,SEA,690,HORIZONTAL_ALIGNMENT_CENTER)
	list.custom_minimum_size=Vector2(w-18,maxf(y,170))
	if follow:scroll.set_deferred("scroll_vertical",int(y))
	host.phone.refresh()

func _read_visible() -> void:
	if not messages or not is_instance_valid(scroll) or not scroll.is_visible_in_tree() or scroll.scroll_vertical+scroll.size.y<list.custom_minimum_size.y-8:return
	var latest:=unread_until
	var peer:String=contact.id
	reading=latest
	host.game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"read","id":latest,"peer":peer,"character":host.game.bootstrap.character.id},
		func(ok:bool,_data:Dictionary,_code:int):
			if peer!=contact.get("id") or latest!=reading:return
			if ok:
				for row in messages:
					if int(row.id)<=latest:row.unread=false
				if unread_until<=latest:unread_until=0
				reading=0
			else:notice("Couldn’t mark messages read. Reopen this conversation to retry."),true)

func _in_call() -> void:
	var state:Dictionary=comms.call_state
	var y:=h*.5-213
	var dialing:bool=state.state=="outgoing"
	var active:bool=state.state=="active"
	_badge(view,w*.5-57,y,114,state.name,active)
	UI.text(view,Rect2(0,y+123,w,54),state.name,34,INK,820,HORIZONTAL_ALIGNMENT_CENTER,true)
	var status:="Microphone muted" if comms.muted else "Microphone on"
	if not active:status="Calling…" if dialing else "Incoming voice call"
	UI.text(view,Rect2(0,y+185,w,40),status,23,SEA,720,HORIZONTAL_ALIGNMENT_CENTER)
	if active:
		elapsed=-1
		clock=UI.text(view,Rect2(0,y+230,w,65),"",32,INK,810,HORIZONTAL_ALIGNMENT_CENTER)
		button(Rect2(w*.5-218,y+332,208,66),"Unmute" if comms.muted else "Mute",comms.toggle_mute,true)
	elif not dialing:
		para(view,Rect2(0,y+224,w,94),"Answering connects your microphone to this friend.",20,INK,true)
		button(Rect2(w*.5-218,y+332,208,66),"Answer",comms.answer,true).disabled=comms.consent
	var hangup:=button(Rect2(w*.5-104 if dialing else w*.5+10,y+332,208,66),"Hang up" if active else "Cancel" if dialing else "Decline",comms.hangup,true)
	UI.skin(hangup,RUST,Color.TRANSPARENT,Color("b75a3e"),10)
	notice(comms.feedback if comms.feedback else "Microphone off until answered.   ·   F10   End call")

func framing() -> bool:
	return focused and slug=="camera" and not shot and not host.busy and not host.is_queued_for_deletion() \
		and is_instance_valid(host.lens) and is_instance_valid(preview) and preview.is_visible_in_tree() \
		and host.phone.is_visible_in_tree() and not host.phone.is_editing() and not is_instance_valid(host.studio) \
		and not is_instance_valid(host.market) and not is_instance_valid(host.game.get("game_menu"))

func stop_camera() -> void:
	dragging=false
	turn=Vector2.ZERO
	if controlling and is_instance_valid(host) and host.camera_controls.is_valid():host.camera_controls.call(Vector2.ZERO,Vector2.ZERO,0.)
	controlling=false

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		stop_camera()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:focused=true

func _aim(event:InputEvent) -> void:
	if not framing():return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging=event.pressed
	elif dragging and event is InputEventMouseMotion:
		dragging=bool(event.button_mask&MOUSE_BUTTON_MASK_LEFT)
		if dragging:turn+=event.relative/zoom

# Landscape places controls beside the frame. Portrait places them below.
func _panel() -> Rect2:
	if w>h:
		var edge:=minf((h-12)*16./9.,w-362)
		return Rect2(edge+28,0,w-edge-28,h)
	var y:=minf((h-266)*.5+w*9./32.+32,h-240)
	return Rect2(0,y,w,h-y)

func _frame() -> TextureRect:
	var panel:=_panel()
	var available:=Vector2(panel.position.x-28,h) if w>h else Vector2(w,h-266)
	var width:=floorf(minf(available.x-12,(available.y-12)*16./9.))
	var size:=Vector2(width,width*9./16.)
	var area:=Rect2((available-size)*.5,size)
	UI.block(view,area.grow(5),INK)
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UI.place(view,image,area)
	return image

func _camera() -> void:
	var panel:=_panel()
	var x:=panel.position.x
	var width:=panel.size.x
	var y:=panel.position.y+maxf(0,(panel.size.y-220)*.5)
	if shot:
		_frame().texture=ImageTexture.create_from_image(shot)
		caption=field(Rect2(x,y,width,58),"Add a caption",72,draft)
		caption.text_changed.connect(func(value):draft=value)
		button(Rect2(x,y+73,width*.5-5,60),"Retake",open.bind("camera"))
		button(Rect2(x+width*.5+5,y+73,width*.5-5,60),"Save privately",_post.bind("save"),false,18)
		button(Rect2(x,y+148,width,60),"Share photo",_choose_share,true)
		notice("Friends see shared photos only. Album keeps 12 private and 12 shared.")
		return
	if not is_instance_valid(host.lens):
		para(view,Rect2(12,h*.5-120,w-24,90),"Step into your home, the street or a restaurant to use the camera.",22,INK,true)
		button(Rect2(w*.5-130,h*.5+12,260,62),"Open album",open.bind("album"),true)
		return
	preview=_frame()
	preview.clip_contents=true
	preview.mouse_filter=Control.MOUSE_FILTER_STOP
	preview.mouse_default_cursor_shape=Control.CURSOR_DRAG
	preview.gui_input.connect(_aim)
	var scene:=TextureRect.new()
	scene.mouse_filter=Control.MOUSE_FILTER_IGNORE
	scene.texture=host.lens.get_viewport().get_texture()
	scene.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UI.place(preview,scene,Rect2((preview.size-preview.size*zoom)*.5,preview.size*zoom))
	var buttons:Array[Button]=[]
	for i in 3:
		var magnification:=1.+.5*i
		buttons.append(button(Rect2(x+i*(width+9)/3.,y,(width-18)/3.,58),["1×","1.5×","2×"][i],func():
			zoom=magnification
			scene.size=preview.size*zoom
			scene.position=(preview.size-scene.size)*.5
			for j in buttons.size():buttons[j].disabled=j==i
			host.phone.refresh()))
		buttons[i].disabled=magnification==zoom
	button(Rect2(x,y+74,width,70),"Take photo",_capture,true,22)
	button(Rect2(x,y+160,width,56),"Open album",open.bind("album"))
	notice(Bindings.hint("Drag to look around   ·   WASD to walk on foot   ·   Review before sharing"))

func _capture() -> void:
	if not framing():return
	var frame:Image=host.lens.get_viewport().get_texture().get_image()
	if not frame or frame.is_empty():
		notice("No image available. Try again.")
		return
	_review(frame)

func _review(frame:Image) -> void:
	var height:=maxi(1,floori(minf(frame.get_height(),frame.get_width()*9./16.)/zoom))
	var width:=maxi(1,floori(height*16./9.))
	var size:=Vector2i(width,height)
	shot=frame.get_region(Rect2i((frame.get_size()-size)/2,size))
	shot.convert(Image.FORMAT_RGB8)
	shot.resize(Images.WIDTH,Images.HEIGHT,Image.INTERPOLATE_LANCZOS)
	nonce=_nonce()
	draw()

func _choose_share() -> void:
	if shot:draft=caption.text
	confirm="share"
	draw()

func _audience() -> void:
	_frame().texture=ImageTexture.create_from_image(shot) if shot else Images.texture(photo)
	var panel:=_panel()
	var width:=panel.size.x
	var x:=panel.position.x
	var y:=panel.position.y+maxf(0.,(panel.size.y-238)*.5)
	var action:="post" if shot else "share"
	UI.text(view,Rect2(x,y,width,47),"Who can see this photo?",23,INK,820,HORIZONTAL_ALIGNMENT_CENTER)
	button(Rect2(x,y+55,width,54),"Friends only",_post.bind(action,"friends"),true)
	button(Rect2(x,y+120,width,54),"Everyone in the game",_post.bind(action,"everyone"))
	button(Rect2(x,y+185,width,50),"Cancel",back)
	notice("Sharing posts your photo on Social. You can delete it from Photos or Social.")

func _post(action:String,audience:="friends") -> void:
	var payload:={"action":action,"caption":draft if shot else photo.caption,"nonce":nonce,"audience":audience}
	if shot:payload.frame=Images.pack(shot)
	else:payload.id=photo.id
	request(payload,func(_data):open("album" if action=="save" else "feed"))

func _album(before:=-1) -> void:
	var cursor:=int(pages.back()) if before<0 else before
	if before==0 and pages.size()>1:cursor=pages[-2]
	var body:={"action":"album","full":true}
	if cursor:body.before=cursor
	request(body,func(data):
		if before>0:pages.append(before)
		elif before==0 and pages.size()>1:pages.pop_back()
		photo=data.photo if data.get("photo") else {}
		more=data.get("more",false)
		nonce=_nonce()
		confirm=""
		draw())

func _show_photo() -> void:
	if not photo:
		UI.text(view,Rect2(0,h*.5-147,w,80),"No photos here yet.",30,INK,790,HORIZONTAL_ALIGNMENT_CENTER)
		button(Rect2(w*.5-151,h*.5-36,302,60),"Open camera",open.bind("camera"),true)
		button(Rect2(w*.5-151,h*.5+42,302,56),"Newest photo" if pages.size()>1 else "Refresh",open.bind(slug))
		return
	var image:=Images.texture(photo)
	if not image:
		notice("Photo unavailable.")
		return
	_frame().texture=image
	var panel:=_panel()
	var width:=panel.size.x
	var x:=panel.position.x
	var y:=panel.position.y+maxf(0.,(panel.size.y-238)*.5)
	var private:=not bool(photo.shared)
	var audience:="Private" if private else "Everyone" if photo.get("audience")=="everyone" else "Friends"
	para(view,Rect2(x,y,width,93),photo.caption if photo.caption else "Audience   ·   "+audience,19,INK,true)
	var half:=width*.5-5
	button(Rect2(x,y+107,half,54),"‹ Newer",_album.bind(0)).disabled=pages.size()<2
	button(Rect2(x+half+10,y+107,half,54),"Older ›",_album.bind(int(photo.id))).disabled=not more
	if photo.author==host.game.bootstrap.character.id:
		var deleting:=confirm=="delete"
		button(Rect2(x,y+175,half,54),"Confirm deletion" if deleting else "Delete photo",_delete_photo,false,16)
		if deleting:
			button(Rect2(x+half+10,y+175,half,54),"Cancel",back)
		elif private:
			button(Rect2(x+half+10,y+175,half,54),"Share photo",_choose_share,true,17)
		else:
			button(Rect2(x+half+10,y+175,half,54),"Camera",open.bind("camera"),true)
	else:
		button(Rect2(x,y+175,width,54),"Open camera",open.bind("camera"),true)
	notice(photo.name+"   ·   "+date(photo.posted)+"   ·   "+audience)

func _delete_photo() -> void:
	if confirm!="delete":
		confirm="delete"
		draw()
		return
	request({"action":"delete","id":photo.id},func(_d):open(slug))
