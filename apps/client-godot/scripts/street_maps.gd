extends Control
## Maps shares the glass with Audio on a dashboard. All coordinates are
## logical device pixels. Rotating the handheld keeps the same live route.
const UI=preload("res://scripts/atlas_ui.gd")
const BASE:=Color("081f30")
const MINT:=Color("8deacf")
var hud
var body:=Control.new()
var drawer:=Control.new()
var feedback:Label
var title:Label
var audio_page:Panel
var track:Label
var volume:Label
var power:Button
var audio:Button
var clear:Button
var done:Button
var here:Button
var plus:Button
var minus:Button
var grip:Label
var wide:=true

func action(parent:Control,caption:String,handler:Callable,pt:=21) -> Button:
	var b:=UI.button(parent,Rect2(),caption,handler,pt)
	UI.skin(b,Color("16435a"),Color("31596d"),Color("19696b"),16)
	return b

func build(owner_hud,dashboard:bool,handheld:bool) -> void:
	hud=owner_hud
	UI.block(self,Rect2(),BASE).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(body)
	title=UI.text(body,Rect2(26,6,380,68),"Maps   /   "+hud.region,27,UI.PAPER,800)
	here=action(body,"Locate",hud.locate)
	minus=action(body,"−",_zoom.bind(.72),30)
	hud.zoom_value=action(body,"Full map",hud.reset_map,18)
	plus=action(body,"+",_zoom.bind(1./.72),30)
	done=action(body,"Done",hud.close_map)
	clear=action(body,"Clear route",hud.select.bind({}),18)
	clear.visible=hud.route_allowed() and not hud.view.destination.is_empty()
	feedback=UI.text(body,Rect2(),"",19,MINT,620)
	var chart:=Control.new()
	body.add_child(chart)
	chart.name="District"
	chart.clip_contents=true
	chart.mouse_default_cursor_shape=CURSOR_DRAG
	chart.draw.connect(hud.sketch.bind(chart,true))
	chart.gui_input.connect(hud.map_click)
	chart.mouse_exited.connect(func():
		if not hud.panning:hud.focus_pin({}))
	hud.chart=chart
	body.add_child(drawer)
	drawer.size=Vector2(500,664)
	if hud.map_trip:hud.map_trip.mount_choices(drawer)
	else:
		UI.text(drawer,Rect2(20,0,460,48),"Nearby stops",25,UI.PAPER,780)
		var list:=ScrollContainer.new()
		list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		list.follow_focus=true
		UI.place(drawer,list,Rect2(20,54,464,609))
		hud.stop_list=VBoxContainer.new()
		hud.stop_list.add_theme_constant_override("separation",9)
		list.add_child(hud.stop_list)
		hud.stop_signature=""
	if dashboard:build_audio()
	if handheld:
		grip=UI.text(self,Rect2(),"↶  ↷",34,MINT,760,HORIZONTAL_ALIGNMENT_CENTER)
	var credit:=UI.text(body,Rect2(22,0,760,30),"OpenFreeMap   ·   © OpenMapTiles   ·   © OpenStreetMap contributors",15,Color("a5bbc7"),540)
	credit.name="Attribution"
	layout()
	hud.refresh_stops()
	hud.reset_map()

func layout() -> void:
	wide=size.x>=size.y
	body.size=Vector2(1440,810) if wide else Vector2(810,1440)
	body.scale=size/body.size
	var chart:Control=hud.chart
	var ratio:float=hud.factor/hud.base_factor
	chart.position=Vector2(16,82)
	chart.size=Vector2(888,664) if wide else Vector2(778,560)
	hud.origin=chart.size*.5
	var dims:Vector2=chart.size/hud.view.extent
	hud.base_factor=minf(dims.x,dims.y)*.95
	hud.factor=hud.base_factor*ratio
	hud.recenter(hud.map_center)
	drawer.position=Vector2(924,82) if wide else Vector2(149,704)
	feedback.position=Vector2(22,748 if wide else 647)
	feedback.size=Vector2(880 if wide else 758,34)
	body.get_node("Attribution").position.y=779 if wide else 1390
	title.size.x=340 if wide else 144
	title.text="Maps   /   "+hud.region if wide else "Maps"
	var left:=372 if wide else 145
	place(here,left,108)
	place(minus,left+120,56)
	place(hud.zoom_value,left+184,142)
	place(plus,left+334,56)
	place(clear,786 if wide else 546,140)
	place(done,body.size.x-114,98)
	if audio:place(audio,1194,116)
	if grip:
		var grip_rect:Rect2=hud.device.grip_rect()
		grip.position=grip_rect.position
		grip.size=grip_rect.size
	detail(hud.active_pin)
	hud.refresh_device()

func place(b:Button,x:float,w:float) -> void:
	b.position=Vector2(x,12)
	b.size=Vector2(w,56)

func detail(pin:Dictionary) -> void:
	if pin:
		feedback.text=pin.name+("   ·   "+pin.address if pin.get("address","") else "")
	elif hud.route_allowed():feedback.text="Drag to pan    /    Scroll to zoom    /    Right-click to drop a pin"
	elif hud.passenger():feedback.text="Explore the district   ·   The driver sets the route"
	else:feedback.text="Explore the district   ·   Get a phone or tablet to set a route"

func _zoom(ratio:float) -> void:
	hud.magnify(ratio,hud.origin)

func update_zoom() -> void:
	minus.disabled=hud.factor<=hud.base_factor+.00001
	plus.disabled=hud.factor>=hud.base_factor*14.-.00001

func build_audio() -> void:
	audio=action(body,"Audio",switch_app)
	audio_page=hud.panel(body,Rect2(12,80,1416,706),Color("113448"),23)
	audio_page.mouse_filter=MOUSE_FILTER_STOP
	UI.text(audio_page,Rect2(72,82,990,80),"CAR AUDIO",26,MINT,750)
	track=UI.text(audio_page,Rect2(68,169,1290,100),"",53,UI.PAPER,810)
	volume=UI.text(audio_page,Rect2(72,269,1210,71),"",27,MINT,600)
	for i in 6:
		var key:String=["radio","station","next","quieter","louder","mute"][i]
		var b:=action(audio_page,["","Station","Next","Vol −","Vol +","Mute"][i],press_media.bind(key),25)
		b.position=Vector2(70+214*i,422)
		b.size=Vector2(196,100)
		if i==0:power=b
		if key=="mute":b.name="Mute"
	audio_page.hide()

func switch_app() -> void:
	audio_page.visible=not audio_page.visible
	for element in [here,plus,minus,hud.zoom_value]:element.visible=not audio_page.visible
	clear.visible=not audio_page.visible and hud.route_allowed() and not hud.view.destination.is_empty()
	audio.text="Maps" if audio_page.visible else "Audio"
	title.text="Audio" if audio_page.visible else "Maps   /   "+hud.region
	if audio_page.visible:sync_audio()
	hud.refresh_device()

func press_media(key:String) -> void:
	hud.view.cockpit.cabin_view.press_media(hud.view,key)
	sync_audio()
	hud.refresh_device()

func sync_audio() -> void:
	var media=hud.view.cockpit.cabin_view.media
	track.text=media.labels.song.text
	power.text="Turn off" if media.station else "Turn on"
	audio_page.get_node("Mute").text="Mute" if media.setting else "Unmute"
	volume.text=media.labels.station.text+"   /   Volume  %d%%"%(media.setting*10)
