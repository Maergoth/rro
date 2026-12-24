extends Node
## The phone remains reachable between rooms. A change of account, server or
## character tears down the socket, microphone, banner and unread state.
signal changed
signal activity(kind:String)
const Voice=preload("res://scripts/phone_voice.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
var game
var unread:={"messages":0,"mail":0}
var call_state:Dictionary={}
var online:=false
var muted:=true
var feedback:=""
var started:=0
var focused:=true
var socket:WebSocketPeer
var voice:Voice
var character:=""
var token:=""
var server:=""
var sent_auth:=false
var retry:=0
var deadline:=0
var pulse:=0
var consent:=false
var banner:Label

func setup(host) -> void:
	game=host
	var layer:=CanvasLayer.new()
	layer.layer=9
	add_child(layer)
	banner=Label.new()
	banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	banner.add_theme_font_override("font",UI.font(760))
	banner.add_theme_font_size_override("font_size",18)
	banner.add_theme_color_override("font_color",Color("c3efde"))
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	banner.clip_text=true
	banner.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	banner.add_theme_stylebox_override("normal",UI.box(Color("112f3af5"),Color("70ceb1"),12,2))
	layer.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.offset_left=-266
	banner.offset_right=266
	banner.offset_top=8
	banner.offset_bottom=70
	banner.hide()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		if call_state and not muted:_mute("Microphone muted while the game is in the background.")
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:focused=true

func _input(event:InputEvent) -> void:
	if not call_state or not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode==KEY_F10:hangup()
	elif event.keycode==KEY_F9 and voice:toggle_mute()
	else:return
	get_viewport().set_input_as_handled()

func _update() -> void:
	if is_instance_valid(banner):
		banner.visible=not call_state.is_empty()
		if call_state:
			var name_line:=str(call_state.name).left(32)
			match call_state.state:
				"incoming":banner.text="Incoming call from "+name_line+"\n"+Bindings.hint("P   Open Call to answer   ·   F10   Decline")
				"outgoing":banner.text="Calling "+name_line+"\nF10   Cancel"
				"active":banner.text=name_line+("   ·   Mic muted" if muted else "   ·   Mic on")+"\nF9   "+("Unmute" if muted else "Mute")+"   ·   F10   Hang up"
	changed.emit()

func _send(data:Dictionary) -> bool:
	return socket and socket.get_ready_state()==WebSocketPeer.STATE_OPEN and socket.send_text(JSON.stringify(data))==OK

func dial(peer:Dictionary) -> void:
	if call_state:return
	if not online or not _send({"type":"phone.dial","peer":peer.id}):
		feedback="Phone disconnected. Try again when it reconnects."
		_update()
		return
	call_state={"state":"outgoing","name":peer.name,"peer":peer.id,"id":0}
	consent=true
	muted=not focused
	feedback=""
	deadline=Time.get_ticks_msec()+8000
	_update()

func answer() -> void:
	if call_state.get("state")!="incoming" or consent or not focused:return
	if not _send({"type":"phone.answer","id":call_state.id}):
		_drop()
		return
	consent=true
	muted=false
	feedback="Connecting…"
	deadline=Time.get_ticks_msec()+8000
	_update()

func hangup() -> void:
	if not call_state:return
	if not call_state.id or not _send({"type":"phone.hangup","id":call_state.id}):
		_drop()
		return
	_finish("Call ended.")

func _mute(reason:String) -> void:
	muted=true
	if voice:voice.mute()
	feedback=reason
	_update()

func toggle_mute() -> void:
	if not voice:return
	if not muted:
		_mute("Microphone muted.")
		return
	if not focused or game.sound.settings.muted:
		_mute("Return to the game and enable audio before unmuting.")
		return
	muted=not voice.unmute()
	feedback="Microphone unavailable. Check input permissions." if muted else "Microphone on."
	_update()

func _finish(reason:String) -> void:
	if voice:
		voice.stop()
		voice.queue_free()
		voice=null
	call_state={}
	consent=false
	muted=true
	feedback=reason
	_update()

func _drop(reset:=false) -> void:
	if socket:socket.close()
	socket=null
	sent_auth=false
	online=false
	retry=0 if reset else Time.get_ticks_msec()+5000
	if reset:unread={"messages":0,"mail":0}
	_finish("" if reset else "Phone disconnected. Reconnecting…")

func _signal(data:Dictionary,now:int) -> void:
	match data.get("type",""):
		"phone.ready","phone.update":
			var first:=not online
			online=true
			if first:feedback=""
			var counts:={"messages":int(data.unread.messages),"mail":int(data.unread.mail)}
			if first or counts!=unread:
				unread=counts
				_update()
			activity.emit(data.get("kind","ready"))
		"phone.call":
			var id:=int(data.id)
			if data.state=="incoming" and not call_state:
				consent=false
				muted=true
				feedback=""
				deadline=now+33000
				game.sound.play_effect("alert")
			elif data.state=="outgoing" and consent and call_state.get("peer")==data.peer and call_state.id==0:
				deadline=now+33000
			elif data.state=="active" and consent and call_state.get("id")==id and call_state.peer==data.peer and not voice:
				started=now
				pulse=now+2000
				deadline=now+7000
				voice=Voice.new()
				add_child(voice)
				voice.start(id)
				muted=muted or not focused or game.sound.settings.muted or not voice.unmute()
				feedback="Listen only. Unmute when your microphone is available." if muted else "Microphone on."
			else:
				_send({"type":"phone.hangup","id":id})
				return
			call_state={"id":id,"name":data.name,"peer":data.peer,"state":data.state}
			_update()
		"phone.pulse":
			if voice and int(data.id)==call_state.id:deadline=now+7000
		"phone.end":
			if call_state.get("id")==int(data.id):_finish(data.reason)
		"error":
			_finish(data.get("error",{}).get("message","Couldn’t connect the call."))

func _process(_delta:float) -> void:
	if not is_instance_valid(game):return
	var player=game.bootstrap.get("character")
	var id:=str(player.id) if player and player.get("phone",false) and game.api.session_token else ""
	if id!=character or token!=game.api.session_token or server!=game.api.server_url:
		character=id
		token=game.api.session_token
		server=game.api.server_url
		_drop(true)
	if not character:return
	var now:=Time.get_ticks_msec()
	if not socket:
		if now<retry:return
		socket=WebSocketPeer.new()
		deadline=now+10000
		var url:=server.replace("https://","wss://").replace("http://","ws://").trim_suffix("/")+"/v1/realtime"
		if socket.connect_to_url(url)!=OK:_drop()
		return
	socket.poll()
	if socket.get_ready_state() in [WebSocketPeer.STATE_CLOSING,WebSocketPeer.STATE_CLOSED] or ((not online or call_state) and now>deadline):
		_drop()
		return
	if socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:return
	if not sent_auth:
		sent_auth=_send({"type":"auth","token":token,"phone":true,"character":id})
	while socket and socket.get_available_packet_count():
		var bytes:=socket.get_packet()
		if socket.was_string_packet():
			var event=JSON.parse_string(bytes.get_string_from_utf8())
			if event is Dictionary:_signal(event,now)
		elif voice:voice.receive(bytes,game.sound.level("effects",1.))
	if not voice:return
	if now>=pulse:
		pulse=now+2000
		if not _send({"type":"phone.pulse","id":call_state.id}):
			_drop()
			return
	if not muted:
		if not focused or game.sound.settings.muted:_mute("Microphone muted.")
		elif voice.mic and not voice.mic.playing:_mute("Microphone disconnected.")
		else:voice.transmit(socket)

func _exit_tree() -> void:
	if socket:socket.close()
	if voice:voice.stop()
