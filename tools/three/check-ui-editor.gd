extends SceneTree
## Use an isolated layout path. No mouse movement, focus grabs or display changes.
const Graphics=preload("res://scripts/graphics_panel.gd")
const Video=preload("res://scripts/video_settings.gd")
const Layout=preload("res://scripts/shift_layout.gd")
const Common=preload("res://scripts/ui_layout.gd")
var errors:PackedStringArray=[]
var output:=""
var panel:=Graphics.new()
var edit
var path:="user://test-layout-%d.json"%OS.get_process_id()

func _initialize() -> void:
	root.unfocusable=true
	var args:=OS.get_cmdline_user_args()
	if args and DisplayServer.get_name()!="headless":output=args[0]
	run.call_deferred()

func check(ok:bool,note:String) -> void:
	if ok:return
	push_error(note)
	errors.append(note)

func shot(label:String) -> void:
	if not output:return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.save_png(output.path_join("layout-"+label+".png"))==OK,"save "+label)

func click(at:Vector2,which:=MOUSE_BUTTON_LEFT,pressed:=true) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=which
	e.pressed=pressed
	e.position=at
	edit._drag(e)

func move(point:Vector2,free:=false) -> void:
	var e:=InputEventMouseMotion.new()
	e.position=point
	e.alt_pressed=free
	edit._drag(e)

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Common.restore({})
	var old:=FileAccess.open(path,FileAccess.WRITE)
	old.store_string(JSON.stringify({"version":1,"roles":{"chef":{"physical":{"scale":140}}}}))
	old.close()
	var host:=Control.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(panel)
	panel.open(false)
	await shot("options")
	panel.edit_ui.pressed.emit()
	await process_frame
	edit=panel.ui_editor
	edit.layouts.path=path
	edit.layouts.read()
	edit.drafts=edit.layouts.profiles.duplicate(true)
	check(edit.drafts.chef.physical.scale==140 and edit.zoom==100,"Upgrade old shift layouts")
	check(not panel.layout.visible and edit.visible,"Open from options")
	edit.zoom_next.pressed.emit()
	edit.pages.Street.pressed.emit()
	edit.title_button.pressed.emit()
	edit._bounds()
	var canvas:Vector2=edit.preview.size
	var original:Rect2=edit.areas.radar
	click(original.get_center())
	move(canvas*.5+Vector2(5,2))
	check(edit.guides.is_equal_approx(canvas*.5) and edit.aligned==[true,true],"Midpoint locks in both axes")
	check(edit.areas.radar.get_center().is_equal_approx(canvas*.5),"Snapped geometry")
	await shot("midpoint")
	move(canvas*.5+Vector2(4.,4.),true)
	check(edit.guides==Vector2(-1,-1) and edit.areas.radar.get_center().distance_to(canvas*.5)>5.,"Alt bypass")
	move(original.size*.5+Vector2(3,5))
	check(edit.areas.radar.position.is_zero_approx(),"Snap top left")
	click(Vector2.ZERO,MOUSE_BUTTON_LEFT,false)
	click(edit.areas.radar.get_center(),MOUSE_BUTTON_WHEEL_UP)
	edit._bounds()
	check(edit.elements.radar.scale==110,"Wheel resizes current panel")
	var box:Rect2=edit.areas.radar
	click(box.end-Vector2(3,3))
	move(box.position+box.size*1.37)
	check(edit.sizing and edit.elements.radar.scale==150,"Drag grip scales proportionately")
	edit._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not edit.sizing and not edit.dragging,"Release on focus loss")
	var rule:=Common.snap(Rect2(302,95,90,40),Vector2(1600,900),[Rect2(196,100,103,80)],7.)
	check(rule.rect.position.x==299 and not rule.aligned[0],"Align adjacent panels")
	for label in edit.PAGES:
		edit.pages[label].pressed.emit()
		edit._bounds()
		for key in edit.areas:
			check(Rect2(Vector2.ZERO,canvas).grow(1.).encloses(edit.areas[key]),label+" size "+key)
		check(edit.card.get_rect().size.y<=704.,"Tool height")
	edit.pages.Home.pressed.emit()
	await shot("home")
	# A capture resumes after the scene tree has already processed deletions.
	await process_frame
	edit.save.pressed.emit()
	await process_frame
	check(panel.layout.visible and panel.visible,"Return to settings")
	check(Common.percent==110 and Common.panels.radar.scale==150,"Committed scale")
	var reloaded:=Layout.new()
	reloaded.path=path
	reloaded.read()
	check(reloaded.profiles.chef.physical.scale==140,"Unchanged jobs survive")
	var record:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(record.version==2 and record.zoom==110 and record.panels.radar.scale==150,"Saved panel positions and overall scale")
	panel.edit_ui.pressed.emit()
	edit=panel.ui_editor
	edit.zoom_next.pressed.emit()
	edit.pages.Street.pressed.emit()
	edit._reset()
	panel.close()
	await process_frame
	check(panel.visible and panel.layout.visible and Common.panels.radar.scale==150 and Common.percent==110,"Cancel reverts and closes only the editor")
	check(Common.normalize({"alien":{},"speed":{"center":[-9,15],"scale":43},"header":null})=={},"Reject invalid saved entries")
	panel.close()
	host.free()
	DirAccess.remove_absolute(path)
	print("UI editor checks ",errors)
	quit(0 if errors.is_empty() else 1)
