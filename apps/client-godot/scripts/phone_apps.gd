extends Node
const Bindings=preload("res://scripts/control_bindings.gd")
## Keep private messages and photographs out of shift and street streams.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const MINT:=Color("c3efde")
var host
var roster:Array=[]
var contact:Dictionary={}
var thread:Control
var input:LineEdit
var scroll:ScrollContainer
var last_id:=-1
var next_poll:=0
var loading:=false
var version:=0
var shot:Image
var preview:TextureRect
var caption:LineEdit
var pages:Array[int]=[0]
var nonce:=""
var query:=""
var list:Control
var next_draw:=0
var draft:=""
var zoom:=1.
var dragging:=false
var turn:=Vector2.ZERO
var controlling:=false
var focused:=true

func _nonce() -> String:
	return "%d-%d"%[Time.get_ticks_usec(),randi()]

func back() -> bool:
	if host.tab=="people" and contact:
		open("people")
		return true
	if host.tab=="camera" and shot:
		open("camera")
		return true
	return false

func open(tab:String) -> void:
	if host.busy:return
	version+=1
	loading=false
	contact={}
	shot=null
	draft=""
	host.tab=tab
	host.shell()
	match tab:
		"people":_people()
		"camera":_camera()
		"feed":
			pages=[0]
			_feed()
		"games":
			var arcade:=preload("res://scripts/phone_arcade.gd").new()
			host.page.add_child(arcade)
			arcade.setup(host)
	host.phone.refresh()

func _request(body:Dictionary,cb:Callable,passive:=false) -> void:
	if host.busy or (passive and loading):return
	body.character=host.game.bootstrap.character.id
	var here:Control=host.page
	version+=1
	var token:=version
	loading=true
	if not passive:
		host.busy=true
		host.notice.text="Connecting…"
	host.game.api.request_json("/v1/character/phone",HTTPClient.METHOD_POST,body,func(ok:bool,data:Dictionary,code:int):
		if token!=version or not is_instance_valid(host):return
		loading=false
		host.busy=false
		if not is_instance_valid(here) or here!=host.page:return
		if ok:
			host.notice.text=""
			cb.call(data)
		else:
			if code in [403,404] and contact:open("people")
			host.notice.text=data.get("error",{}).get("message","Couldn’t connect. Try again.")
		host.phone.refresh(),true)

func _process(dt:float) -> void:
	if not is_instance_valid(host):return
	if not host.phone.visible:
		if controlling:stop_camera()
		return
	var now:=Time.get_ticks_msec()
	if host.tab=="people" and not host.busy and not loading and now>next_poll:
		next_poll=now+(3500 if contact else 15000)
		if contact:_request({"action":"thread","peer":contact.id},_messages,true)
		else:_request({"action":"people"},_show_people,true)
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

func framing() -> bool:
	return focused and host.tab=="camera" and not shot and not host.busy and not host.is_queued_for_deletion() \
		and is_instance_valid(host.lens) and is_instance_valid(preview) and preview.is_visible_in_tree() \
		and host.phone.is_visible_in_tree() and not host.phone.is_editing() and not is_instance_valid(host.studio) \
		and not is_instance_valid(host.market) and not is_instance_valid(host.game.get("game_menu"))

func stop_camera() -> void:
	dragging=false
	turn=Vector2.ZERO
	if controlling and host.camera_controls.is_valid():host.camera_controls.call(Vector2.ZERO,Vector2.ZERO,0.)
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

func _field(area:Rect2,hint:String,limit:int) -> LineEdit:
	var field:=LineEdit.new()
	field.placeholder_text=hint
	field.max_length=limit
	field.add_theme_font_size_override("font_size",21)
	field.add_theme_color_override("font_color",INK)
	field.add_theme_color_override("font_placeholder_color",Color("58716c"))
	for mode in ["normal","focus"]:
		var skin:=UI.box(Color.WHITE,SEA if mode=="focus" else TAN,12,2)
		skin.content_margin_left=14
		field.add_theme_stylebox_override(mode,skin)
	UI.place(host.page,field,area)
	return field

func _scroll(y:int,height:int) -> Control:
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(host.page,scroll,Rect2(46,y,890,height))
	var contents:=Control.new()
	scroll.add_child(contents)
	return contents

func _people() -> void:
	var search:=_field(Rect2(46,123,690,56),"Search by character name",42)
	search.text=query
	search.text_changed.connect(func(value:String):
		query=value
		_rows())
	host.action(host.page,Rect2(750,123,183,56),"Refresh",open.bind("people"),true)
	list=_scroll(202,473)
	next_poll=Time.get_ticks_msec()+15000
	_request({"action":"people"},_show_people)

func _show_people(data:Dictionary) -> void:
	if hash(roster)!=hash(data.people) or list.get_child_count()==0:
		roster=data.people
		_rows()
	host.notice.text="Only players with phones appear here. Messages and photos are for friends."

func _rows() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var y:=0
	for p in roster:
		if query and not str(p.name).to_lower().contains(query.strip_edges().to_lower()):continue
		var status:String={"incoming":"Wants to be friends","friend":"Friends","online":"Nearby network","sent":"Invitation sent","blocked":"Blocked"}[p.relation]
		UI.block(list,Rect2(0,y,862,86),MINT if p.relation=="incoming" else TAN)
		UI.text(list,Rect2(18,y+7,443,38),p.name,24,INK,780)
		UI.text(list,Rect2(18,y+43,430,34),status+("   ·   Online" if p.online else "   ·   Offline"),17,SEA,660)
		var choices:Array={"incoming":[["Accept","accept"],["Decline","cancel"],["Block","block"]],"friend":[["Message","chat"],["Remove","remove"],["Block","block"]],"online":[["Add friend","request"],["Block","block"]],"sent":[["Withdraw","cancel"]],"blocked":[["Unblock","unblock"]]}[p.relation]
		for i in choices.size():
			var c:Array=choices[i]
			host.action(list,Rect2(847-(choices.size()-i)*135,y+17,125,52),c[0],_decide.bind(p,c[1]),i==0,17)
		y+=95
	if y==0:UI.text(list,Rect2(0,80,854,84),"No matches" if query else "No friends or online players yet.",23,INK,690,HORIZONTAL_ALIGNMENT_CENTER)
	list.custom_minimum_size=Vector2(862,maxi(180,y))
	host.phone.refresh()

func _decide(p:Dictionary,action:String) -> void:
	if host.busy:return
	if action=="chat":
		contact=p
		host.shell()
		host.action(host.page,Rect2(46,121,135,51),"‹ Friends",open.bind("people"))
		UI.text(host.page,Rect2(203,116,685,55),p.name,26,INK,790)
		thread=_scroll(193,394)
		input=_field(Rect2(46,614,727,56),"Message "+p.name,200)
		input.text_submitted.connect(func(_text:String):_send())
		host.action(host.page,Rect2(791,614,145,56),"Send",_send,true)
		last_id=-1
		next_poll=Time.get_ticks_msec()+3500
		_request({"action":"thread","peer":p.id},_messages)
	elif action in ["block","remove"]:
		host.shell()
		UI.text(host.page,Rect2(50,173,870,69),action.capitalize()+" "+p.name+"?",30,INK,760)
		var warning:=UI.text(host.page,Rect2(50,245,844,110),"This deletes the conversation for both people and ends photo sharing."+(" They will no longer see you on their phone." if action=="block" else ""),21,INK,620)
		warning.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		host.action(host.page,Rect2(48,390,174,54),"Cancel",open.bind("people"))
		host.action(host.page,Rect2(242,390,240,54),action.capitalize(),_change.bind(p,action),true)
		next_poll=9223372036854775807
	else:_change(p,action)

func _change(p:Dictionary,action:String) -> void:
	_request({"action":action,"peer":p.id},func(data:Dictionary):
		host.shell()
		roster=data.people
		_people())

func _send() -> void:
	if host.busy or not input.text.strip_edges():return
	if draft!=input.text:
		draft=input.text
		nonce=_nonce()
	_request({"action":"send","peer":contact.id,"nonce":nonce,"text":draft},func(data:Dictionary):
		if input.text==draft:input.clear()
		draft=""
		last_id=-1
		_messages(data))

func _messages(data:Dictionary) -> void:
	var rows:Array=data.messages
	var latest:=int(rows.back().id) if rows.size() else 0
	host.notice.text="Private conversation   ·   Latest 80 messages"
	if last_id==latest:return
	var follow:=last_id<0 or scroll.scroll_vertical+scroll.size.y>=thread.custom_minimum_size.y-8
	last_id=latest
	for child in thread.get_children():child.queue_free()
	var y:=0
	for m in rows:
		var mine:bool=m.sender==host.game.bootstrap.character.id
		var x:=170 if mine else 0
		var label:=UI.text(thread,Rect2(x+18,y+10,652,34),m.body,19,INK,620)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		label.size.y=maxf(34,label.get_line_count()*label.get_line_height()+label.get_line_count()*5)
		var bg:=UI.block(thread,Rect2(x,y,693,label.size.y+43),MINT if mine else TAN)
		thread.move_child(bg,label.get_index())
		UI.text(thread,Rect2(x+18,y+label.size.y+9,650,24),_date(m.sent),14,SEA,600,HORIZONTAL_ALIGNMENT_RIGHT)
		y+=int(bg.size.y)+10
	if not rows:UI.text(thread,Rect2(0,44,860,78),"Say hello to "+contact.name,23,SEA,690,HORIZONTAL_ALIGNMENT_CENTER)
	thread.custom_minimum_size=Vector2(864,maxi(y,170))
	if follow:scroll.set_deferred("scroll_vertical",y)
	host.phone.refresh()

func _date(ms:float) -> String:
	return Time.get_datetime_string_from_unix_time(int(ms*.001),true).left(16)+" UTC"

func _frame() -> TextureRect:
	UI.block(host.page,Rect2(100,125,780,443),INK)
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UI.place(host.page,image,Rect2(106,130,768,432))
	return image

func _camera() -> void:
	if not is_instance_valid(host.lens):
		host.notice.text="Step into your home, the street or a restaurant to use the camera."
		return
	preview=_frame()
	preview.clip_contents=true
	preview.mouse_filter=Control.MOUSE_FILTER_STOP
	preview.mouse_default_cursor_shape=Control.CURSOR_DRAG
	preview.gui_input.connect(_aim)
	zoom=1.
	var scene:=TextureRect.new()
	scene.mouse_filter=Control.MOUSE_FILTER_IGNORE
	scene.texture=host.lens.get_viewport().get_texture()
	scene.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UI.place(preview,scene,Rect2(0,0,768,432))
	for i in 3:
		host.action(host.page,Rect2(104+i*93,599,82,59),["1×","1.5×","2×"][i],func():
			zoom=1.+.5*i
			scene.size=preview.size*zoom
			scene.position=(preview.size-scene.size)*.5
			host.phone.refresh())
	host.action(host.page,Rect2(581,599,296,59),"Take photo",_capture,true,21)
	host.notice.text=Bindings.hint("Drag to look around   ·   WASD to walk on foot   ·   Review before sharing")

func _capture() -> void:
	if not is_instance_valid(host.lens):return
	var frame:Image=host.lens.get_viewport().get_texture().get_image()
	if not frame or frame.is_empty():
		host.notice.text="No image available. Try again."
		return
	var h:=maxi(1,floori(minf(frame.get_height(),frame.get_width()*9./16.)/zoom))
	var w:=maxi(1,floori(h*16./9.))
	shot=frame.get_region(Rect2i((frame.get_size()-Vector2i(w,h))/2,Vector2i(w,h)))
	shot.convert(Image.FORMAT_RGB8)
	shot.resize(320,180,Image.INTERPOLATE_BILINEAR)
	nonce=_nonce()
	host.shell()
	_frame().texture=ImageTexture.create_from_image(shot)
	caption=_field(Rect2(65,596,476,64),"Add a caption",72)
	host.action(host.page,Rect2(558,596,153,64),"Retake",open.bind("camera"))
	host.action(host.page,Rect2(725,596,205,64),"Share photo",_post,true)
	host.notice.text="Friends only   ·   Your latest 12 photos are kept."
	host.phone.refresh()

func _post() -> void:
	_request({"action":"post","pixels":Marshalls.raw_to_base64(shot.get_data()),"caption":caption.text,"nonce":nonce},func(_data):open("feed"))

func _feed() -> void:
	var request:={"action":"feed"}
	if pages.back():request.before=pages.back()
	_request(request,func(data):
		if not data.get("photo"):
			UI.text(host.page,Rect2(55,238,870,92),"No photos here yet.",32,INK,780,HORIZONTAL_ALIGNMENT_CENTER)
			host.action(host.page,Rect2(327,369,322,60),"Open camera",open.bind("camera"),true)
			if pages.size()>1:host.action(host.page,Rect2(327,459,322,55),"Newest photo",open.bind("feed"))
			return
		var p:Dictionary=data.photo
		var raw:=Marshalls.base64_to_raw(p.pixels)
		if raw.size()!=172800:
			host.notice.text="Photo unavailable."
			return
		_frame().texture=ImageTexture.create_from_image(Image.create_from_data(320,180,false,Image.FORMAT_RGB8,raw))
		var label:=UI.text(host.page,Rect2(60,576,850,64),p.caption,20,INK,680,HORIZONTAL_ALIGNMENT_CENTER)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		if pages.size()>1:host.action(host.page,Rect2(100,645,160,51),"‹ Newer",_slide.bind(0))
		if data.more:host.action(host.page,Rect2(715,645,160,51),"Older ›",_slide.bind(int(p.id)))
		if p.author==host.game.bootstrap.character.id:
			host.action(host.page,Rect2(365,645,245,51),"Delete photo",func():
				var remove:Button=host.page.get_node("DeletePhoto")
				if remove.text=="Delete photo":remove.text="Confirm deletion"
				else:_request({"action":"delete","id":p.id},func(_d):open("feed"))).name="DeletePhoto"
		host.notice.text=p.name+"   ·   "+_date(p.posted))

func _slide(before:int) -> void:
	if host.busy:return
	if before:pages.append(before)
	else:pages.pop_back()
	host.shell()
	_feed()
