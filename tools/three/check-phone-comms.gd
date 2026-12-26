extends SceneTree
const Voice=preload("res://scripts/phone_voice.gd")
const Directory=preload("res://scripts/local_directory.gd")

class User extends Control:
	var api=preload("res://scripts/api_client.gd").new()
	var phone_comms=preload("res://scripts/phone_comms.gd").new()
	var phone_services=preload("res://scripts/phone_services.gd").new()
	var sound:=self
	var settings:={"muted":false}
	var personal_music:=false
	var directory_view
	var bootstrap:Dictionary={}
	var camera:=Camera3D.new()
	var current_floor
	var game_menu
	var travel
	func setup(token:String) -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(api)
		add_child(camera)
		api.server_url=OS.get_environment("RRO_PHONE_URL")
		api.session_token=token
		api.add_child(phone_comms)
		phone_comms.setup(self)
		api.add_child(phone_services)
		phone_services.setup(self)
		api.get_json("/v1/bootstrap",func(ok,data,_status):
			if ok:bootstrap=data)
	func device() -> void:
		directory_view=Directory.new()
		add_child(directory_view)
		directory_view.setup(self,"phone",Callable(),{},camera)
	func play_effect(_name:String) -> void:
		pass
	func level(_key:String,_amount:float) -> float:
		return -80.

var a:=User.new()
var b:=User.new()
var count:=0
var failures:=0

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool,label:String) -> void:
	count+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func until(condition:Callable,label:String) -> bool:
	var deadline:=Time.get_ticks_msec()+4000
	while not condition.call() and Time.get_ticks_msec()<deadline:await process_frame
	var value:bool=condition.call()
	check(value,label)
	if not value:quit(1)
	return value

func idle(panel) -> void:
	await process_frame
	await until(func():return not panel.busy and not panel.apps.loading,"completed "+panel.tab)
	await process_frame

func open(panel,tab:String) -> void:
	if panel.busy:await idle(panel)
	panel.launcher.open_app(tab)
	await idle(panel)
	check(panel.tab==tab,"opened "+tab)

func btn(panel,title:String) -> Button:
	for child in panel.page.find_children("*","Button",true,false):
		if (child.text==title or (title=="Write post" and child.name=="WritePost")) and child.is_visible_in_tree():return child
	return null

func press(panel,title:String) -> void:
	var button:=btn(panel,title)
	if not button:
		print("Visible buttons ",panel.page.find_children("*","Button",true,false).filter(func(child):return child.is_visible_in_tree()).map(func(child):return child.text))
		if panel.apps.mail:print("Mode ",panel.apps.mail.mode," recipients ",panel.apps.mail.recipients.size())
	check(button!=null and not button.disabled,"button "+title+" in "+panel.tab+" / "+panel.notice.text)
	if button:button.pressed.emit()
	await idle(panel)

func edit(panel,kind:String,index:int,value:String) -> void:
	var nodes:Array=panel.apps.view.find_children("*",kind,true,false)
	if index>=nodes.size():
		check(false,"missing "+kind+" in "+panel.tab)
		return
	nodes[index].text=value
	if kind=="LineEdit":nodes[index].text_changed.emit(value)
	else:nodes[index].text_changed.emit()

func rotate(panel) -> void:
	panel.phone.set_wide(not panel.phone.wide)
	await process_frame
	await process_frame
	var area:Rect2=panel.page.get_global_rect().grow(1)
	for child in panel.page.find_children("*","Button",true,false):
		if not child.is_visible_in_tree():continue
		var p=child.get_parent()
		var scrolled:=false
		while p and p!=panel.page:
			if p is ScrollContainer:scrolled=true
			p=p.get_parent()
		if not scrolled:check(area.encloses(child.get_global_rect()),panel.tab+" fits "+child.text)
		var font:Font=child.get_theme_font("font")
		var size:=font.get_string_size(child.text,HORIZONTAL_ALIGNMENT_LEFT,-1,child.get_theme_font_size("font_size"))
		check(child.size.x+1>=size.x,"button fits "+child.text)

func synthetic_call() -> void:
	# Read the binary frame before the receiving component drops it on a
	# headless machine. No microphone, recording, speakers or playback.
	var id:=int(a.phone_comms.call_state.id)
	var samples:=PackedVector2Array()
	samples.resize(1764)
	samples.fill(Vector2(.5,.5))
	var packet:=Voice.encode(samples,id)
	var result:=Voice.decode(packet,id)
	check(result.size()==480 and absf(result[300].x-.5)<.015 and packet.size()==484,"40 ms voice packet")
	check(Voice.decode(packet,id+1).is_empty() and Voice.decode(packet.slice(0,23),id).is_empty(),"stale and partial voice packets")
	b.phone_comms.set_process(false)
	var socket:WebSocketPeer=b.phone_comms.socket
	var received:=PackedByteArray()
	check(a.phone_comms.socket.put_packet(packet)==OK,"direct audio frame sent")
	var deadline:=Time.get_ticks_msec()+1500
	while Time.get_ticks_msec()<deadline and received.is_empty():
		socket.poll()
		while socket.get_available_packet_count():
			var data:=socket.get_packet()
			if not socket.was_string_packet():received=data
		await process_frame
	b.phone_comms.set_process(true)
	check(received==packet,"authenticated clients exchanged a synthetic frame")
	var start:=Time.get_ticks_usec()
	for i in 100:
		Voice.decode(Voice.encode(samples,id),id)
	print("Voice encode + decode per 40 ms frame   ",(Time.get_ticks_usec()-start)/100.," µs")

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	for user in [a,b]:
		root.add_child(user)
		user.setup(OS.get_environment("RRO_PHONE_A" if user==a else "RRO_PHONE_B"))
	if not await until(func():return a.phone_comms.online and b.phone_comms.online,"two signed-in phone sessions"):return
	a.device()
	b.device()
	var left=a.directory_view
	var right=b.directory_view
	check(not right.launcher.available("games"),"basic has no arcade")
	await open(left,"finder")
	await press(left,"List my profile")
	edit(left,"TextEdit",0,"I fish on Sundays.")
	await rotate(left)
	check(left.apps.finder.draft.bio=="I fish on Sundays.","listing draft rotates")
	await press(left,"List me")
	await open(right,"finder")
	check(right.apps.finder.cards.size()==1,"listed character is discoverable")
	await rotate(right)
	await press(right,"Like & invite")
	await open(left,"friends")
	await press(left,"Accept")
	await open(left,"contacts")
	await rotate(left)
	await press(left,"Message")
	edit(left,"LineEdit",0,"Hello Bruno!")
	await rotate(left)
	check(left.apps.input.text=="Hello Bruno!","draft survives rotation")
	await press(left,"Send")
	await until(func():return b.phone_comms.unread.messages==1,"message notification")
	await open(right,"messages")
	await press(right,"Open  ·  1")
	await until(func():return b.phone_comms.unread.messages==0,"thread clears unread")
	check(right.apps.messages.size()==1 and right.apps.messages[0].body=="Hello Bruno!","message received")
	await press(right,"Mail")
	edit(right,"LineEdit",0,"Fishing trip")
	edit(right,"TextEdit",0,"Meet at the lake.\nBring lunch!")
	await rotate(right)
	check(right.apps.mail.subject=="Fishing trip","letter rotation")
	await press(right,"Send mail")
	await until(func():return a.phone_comms.unread.mail==1,"letter notification")
	await open(left,"mail")
	await press(left,"Unread")
	await until(func():return a.phone_comms.unread.mail==0,"letter opened")
	await rotate(left)
	check(left.apps.mail.letter.body.contains("Bring lunch!"),"letter body")
	await press(left,"Reply")
	check(left.apps.mail.subject=="Re: Fishing trip","reply subject")
	await press(left,"‹ Mail")
	await press(left,"Delete my copy")
	await press(left,"Confirm deletion")
	check(left.apps.mail.letters.size()==0,"personal deletion")
	await open(right,"mail")
	await press(right,"Sent")
	check(right.apps.mail.letters.size()==1,"sender still has original")
	await press(left,"Write mail")
	await press(left,"Write")
	check(left.apps.mail.peer.id==b.bootstrap.character.id,"address book")
	await open(left,"call")
	print("Testing two-party call")
	await press(left,"Call")
	await until(func():return b.phone_comms.call_state.get("state")=="incoming","incoming call")
	check(not a.phone_comms.voice and not b.phone_comms.voice,"no capture while ringing")
	await open(right,"call")
	await press(right,"Answer")
	await until(func():return a.phone_comms.voice and b.phone_comms.voice!=null,"explicit acceptance")
	check(a.phone_comms.voice.mic==null and b.phone_comms.voice.mic==null,"headless never opens mic")
	await rotate(right)
	check(btn(right,"Hang up")!=null,"rotated call controls")
	await synthetic_call()
	await open(left,"home")
	check(a.phone_comms.call_state.state=="active" and a.phone_comms.banner.visible,"leaving Call keeps consent indicator visible")
	await press(right,"Hang up")
	await until(func():return not a.phone_comms.call_state and not b.phone_comms.call_state,"both microphones released")
	await open(left,"camera")
	check(left.apps.framing(),"camera ready")
	left.apps.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not left.apps.framing(),"camera suspended")
	left.apps.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await press(left,"2×")
	check(left.apps.zoom==2.,"zoom")
	await rotate(left)
	check(left.apps.zoom==2.,"zoom after rotate")
	# A synthetic frame exercises crop, review, compression, private storage
	# and display without ever requesting a GPU readback.
	var frame:=Image.create(1600,900,false,Image.FORMAT_RGB8)
	frame.fill(Color("4b5e6f"))
	left.apps._review(frame)
	edit(left,"LineEdit",0,"Morning")
	await rotate(left)
	check(left.apps.shot.get_size()==Vector2i(1280,720) and left.apps.caption.text=="Morning","camera review at 720p")
	await press(left,"Save privately")
	check(left.apps.photo.shared==0 and left.apps.photo.has("frame"),"private HD album")
	await open(right,"feed")
	check(right.apps.social.posts.size()==0,"private album is private")
	await press(left,"Share photo")
	await rotate(left)
	await press(left,"Friends only")
	await press(right,"Refresh")
	await until(func():return not right.apps.social.thumbnails.is_empty(),"lazy photo preview")
	check(right.apps.social.targets.is_empty(),"loaded preview stops polling")
	await press(right,"Open photo")
	check(right.apps.social.photo.get_size()==Vector2(1280,720),"full resolution from server")
	await rotate(right)
	await press(right,"‹ Feed")
	await press(right,"Write post")
	edit(right,"TextEdit",0,"See you for breakfast.")
	await press(right,"Everyone")
	await rotate(right)
	await press(right,"Post to everyone")
	await press(left,"Refresh")
	check(left.apps.social.posts.size()==2 and left.apps.social.posts[0].audience=="everyone","mixed timeline")
	await until(func():return btn(left,"View auction")!=null,"real limited auction ad")
	await press(left,"View auction")
	await until(func():return left.apps.social.auction.offer.has("item"),"auction links to live offer")
	await rotate(left)
	await press(left,"Back")
	await press(left,"My posts")
	# A post can reuse an album photo without transferring ownership. Draft
	# text, selection order and audience survive rotation and editing.
	await open(left,"camera")
	left.apps._review(frame)
	await press(left,"Save privately")
	await open(left,"feed")
	await press(left,"Add photos")
	await press(left,"Photo 1")
	await press(left,"Photo 2")
	await rotate(left)
	await press(left,"Done")
	edit(left,"TextEdit",0,"Before and after")
	await press(left,"Remove")
	await press(left,"Edit photos")
	await press(left,"Photo 1")
	await press(left,"Done")
	await rotate(left)
	check(left.apps.social.draft=="Before and after" and left.apps.social.chosen.size()==2,"preserve caption and selection")
	await press(left,"Post to friends")
	await press(right,"Refresh")
	check(right.apps.social.posts[0].attached==2 and right.apps.social.posts[0].body=="Before and after","received photos with caption")
	await press(right,"Open photo")
	await press(right,"Next ›")
	check(right.apps.social.photo_index==1 and right.apps.social.photo.get_width()==1280,"view second HD photo")
	await rotate(right)
	await press(right,"‹ Previous")
	await press(right,"‹ Feed")
	await press(left,"My posts")
	await press(left,"Delete post")
	await press(left,"Confirm deletion")
	check(left.apps.social.posts.size()==1,"Original picture retained after deleting second post")
	await press(left,"Delete photo")
	await press(left,"Confirm deletion")
	check(left.apps.social.posts.is_empty(),"photo removed from Social")
	await open(left,"games")
	await rotate(left)
	await press(left,"Classics")
	await rotate(left)
	await press(left,"‹ Ranked games")
	await open(right,"call")
	await press(right,"Call")
	await until(func():return a.phone_comms.call_state.get("state")=="incoming","second call")
	await open(left,"call")
	await press(left,"Answer")
	await until(func():return a.phone_comms.voice and b.phone_comms.voice!=null,"second call accepted")
	await open(left,"friends")
	await press(left,"Block")
	await press(left,"Block")
	await until(func():return not a.phone_comms.voice and not b.phone_comms.voice,"blocking releases active call")
	await open(right,"messages")
	check(right.apps.roster.is_empty(),"blocking clears private channels")
	await open(left,"finder")
	await press(left,"Edit my profile")
	await press(left,"Unlist")
	check(left.apps.finder.profile.is_empty(),"discovery withdrawal")
	b.api.session_token=""
	await until(func():return not b.phone_comms.online and not b.phone_comms.call_state,"session invalidation")
	left.close()
	right.close()
	await process_frame
	a.queue_free()
	b.queue_free()
	await process_frame
	if failures==0:print("Phone communication checks passed   ",count)
	else:print("Communication failures   ",failures)
	quit(1 if failures else 0)
