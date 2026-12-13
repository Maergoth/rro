extends Button
## A live room check. The only action here previews an existing job.
const UI:=preload("res://scripts/atlas_ui.gd")
var game
var card: Panel
var last: Dictionary={}
var stamp: int
var buttons: Dictionary={}

func setup(owner_game,data: Dictionary) -> void:
	game=owner_game
	name="Sanitation"
	tooltip_text="Check the room and preview a wipe. Clean restaurants attract more guests."
	custom_minimum_size.x=142
	pressed.connect(toggle)
	refresh(data)

func toggle() -> void:
	if is_instance_valid(card):
		close()
		return
	card=Panel.new()
	game.add_child(card)
	card.add_theme_stylebox_override("panel",UI.box(Color("102638"),Color("3b6670"),18))
	stamp=-1
	refresh(last)

func close() -> void:
	if is_instance_valid(card):
		card.queue_free()
		card=null
	buttons.clear()

func _input(event: InputEvent) -> void:
	if not is_instance_valid(card):return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not card.get_global_rect().has_point(event.position) and not get_global_rect().has_point(event.position):
			close()

func _preview(ticket: String) -> void:
	close()
	for t in game.current_task_panel.all_tasks:
		if t.id==ticket and not t.claimedByCharacterId:
			game.current_task_panel.preview_from_floor(t)
			return

func refresh(data: Dictionary) -> void:
	last=data
	visible=data.has("sanitation") and data.shift.state=="open"
	if not visible:
		close()
		return
	var visit=data.sanitation.visit
	var people: bool=visit!=null and data.serverTime-visit.at<30000
	var marks: Array=data.sanitation.stations
	var score:=int(data.restaurant.sanitation)
	text="Inspector here" if people else "Sanitation  %d%%"%score
	var accent: Color=UI.GOLD if people or (marks and marks[0].loss>=4) else UI.MINT
	add_theme_color_override("font_color",accent)
	if not is_instance_valid(card):return
	var jobs: Dictionary={}
	for t in data.tasks:
		if t.context.get("surface"):
			jobs[t.context.surface]=t.id if not t.claimedByCharacterId else ""
	var key:=hash([score,marks,jobs,visit])
	if stamp==key:return
	stamp=key
	buttons.clear()
	var old_scroll: int=0
	for child in card.get_children():
		if child is ScrollContainer:old_scroll=child.scroll_vertical
		card.remove_child(child)
		child.queue_free()
	var h:=clampi(52*marks.size()+4,68,264)
	var y:=78
	UI.text(card,Rect2(22,12,320,36),"Room check",25,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(card,Rect2(22,46,312,22),"Sanitation   %d%%"%score,16,accent,700)
	UI.button(card,Rect2(326,16,60,32),"Close",close,14)
	if visit!=null:
		var delta:=int(visit.change)
		var label: String="Inspection   ·   "+("Cleaning bill −25%" if delta<0 else "Cleaning bill +50%" if delta>0 else "No guests yet")
		var tint: Color=UI.GOLD if delta>0 else UI.MINT
		UI.text(card,Rect2(22,y,366,24),label,17,tint,730)
		y+=26
		var detail: String=", ".join(visit.findings) if delta>0 else "No issues when the inspector arrived."
		var findings:=UI.text(card,Rect2(22,y,360,42),detail,15,UI.PAPER)
		findings.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		findings.tooltip_text=detail
		findings.mouse_filter=Control.MOUSE_FILTER_STOP
		y+=50
	UI.block(card,Rect2(22,y,362,1),UI.RULE)
	y+=12
	if marks.is_empty():
		UI.text(card,Rect2(22,y,362,h),"Surfaces look clean.",17,UI.MINT)
	else:
		var scroll:=ScrollContainer.new()
		UI.place(card,scroll,Rect2(18,y,376,h))
		var rows:=VBoxContainer.new()
		rows.add_theme_constant_override("separation",4)
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(rows)
		for spot in marks:
			var line:=Control.new()
			line.custom_minimum_size=Vector2(350,46)
			rows.add_child(line)
			UI.text(line,Rect2(6,0,232,23),spot.name,17,UI.PAPER,715)
			var risk: bool=spot.loss>=4
			UI.text(line,Rect2(6,21,246,22),spot.mess+("   ·   Inspection risk" if risk else ""),14,UI.GOLD if risk else UI.DIM)
			var target: String=jobs.get(spot.key,"")
			var caption: String="Preview" if target else "Cleaning" if jobs.has(spot.key) else "In use"
			var btn:=UI.button(line,Rect2(251,6,98,34),caption,_preview.bind(target),15)
			btn.disabled=not target
			buttons[spot.key]=btn
		scroll.set_deferred("scroll_vertical",old_scroll)
	y+=h+10
	UI.text(card,Rect2(22,y,366,24),"Guests may notice crumbs on their chairs." if marks.any(func(m):return m.key.begins_with("chairs:")) else "Sanitation affects how many guests you attract.",15,UI.DIM)
	card.size=Vector2(406,y+39)
	card.global_position=Vector2(clampf(global_position.x+size.x+24,10,game.size.x-426),global_position.y+size.y+8)
