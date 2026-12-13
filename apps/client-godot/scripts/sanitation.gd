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
	var hours:=maxi(0,ceili((float(data.restaurant.get("inspectionWarningUntil",0))-float(data.serverTime))/3600000.))
	var reports: Array=data.get("specialReviews",[])
	var growth: Dictionary=data.get("friendGrowth") if data.get("friendGrowth") else {}
	var friends:=float(data.restaurant.get("friendChanceBp",100))/100.
	var recent: bool=not reports.is_empty() and data.serverTime-reports[0].at<12000
	text="Inspector here" if people else "Sanitation  %d%%"%score
	var critic_review: bool=recent and reports[0].kind=="critic"
	if critic_review:
		text="Critic review"
	elif not people:
		if recent:text="Friend  %.1f / 5"%float(reports[0].rating)
		elif hours>0:text="Appeal  −50%"
		elif growth and data.serverTime-growth.at<9000:text="Friends  %.1f%%"%friends
	tooltip_text="Open room check for sanitation, guest reviews and friend chance."
	if critic_review:
		tooltip_text="A food critic reviewed %s   ·   %.1f / 5\n%s\n"%[reports[0].label,reports[0].rating,reports[0].summary]+tooltip_text
		if people:tooltip_text+="\nAn inspector is also here."
	if hours>0:tooltip_text+="\nFailed inspection. Appeal halved for up to %d more hours. Pass an inspection to recover early."%hours
	var accent: Color=UI.GOLD if critic_review or people or hours>0 or (marks and marks[0].loss>=4) else UI.MINT
	add_theme_color_override("font_color",accent)
	if not is_instance_valid(card):return
	var jobs: Dictionary={}
	for t in data.tasks:
		if t.context.get("surface"):
			jobs[t.context.surface]=t.id if not t.claimedByCharacterId else ""
	var key:=hash([score,marks,jobs,visit,hours,reports,friends,growth])
	if stamp==key:return
	stamp=key
	buttons.clear()
	var old_scroll: int=0
	for child in card.get_children():
		if child is ScrollContainer:old_scroll=child.scroll_vertical
		card.remove_child(child)
		child.queue_free()
	var h:=clampi(52*marks.size()+4,44,212)
	var y:=78
	UI.text(card,Rect2(22,12,320,36),"Room check",25,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(card,Rect2(22,46,312,22),"Sanitation   %d%%"%score,16,accent,700)
	var network:=UI.text(card,Rect2(176,46,204,22),"Friend chance   %.1f%%"%friends,16,UI.MINT,700,HORIZONTAL_ALIGNMENT_RIGHT)
	network.mouse_filter=Control.MOUSE_FILTER_STOP
	network.tooltip_text="Starts at 1%. Each guest who leaves extraordinarily happy adds 0.1 percentage points, up to 10%.\nA 4.7-star visit delights everyone. Guests with modest expectations can be delighted from 4.4.\nFriends cannot raise their own odds."
	UI.button(card,Rect2(326,16,60,32),"Close",close,14)
	if growth:
		var thanks:=UI.text(card,Rect2(22,y,366,23),"%s   ·   %d delighted   ·   +%.1f%% friend chance"%[growth.label,roundi(growth.gainBp/10.),float(growth.gainBp)/100.],15,UI.MINT,700)
		thanks.mouse_filter=Control.MOUSE_FILTER_STOP
		thanks.tooltip_text=network.tooltip_text
		y+=28
	if hours>0:
		UI.text(card,Rect2(22,y,366,23),"Appeal halved   ·   Up to %d h left"%hours,17,UI.GOLD,760)
		UI.text(card,Rect2(22,y+23,366,22),"Pass with guests present to recover early.",15,UI.PAPER)
		y+=52
	if visit!=null:
		var delta:=int(visit.change)
		var label: String="Inspection   ·   "+("Cleaning bill −25%" if delta<0 else "Cleaning bill +50%" if delta>0 else "No guests present")
		var tint: Color=UI.GOLD if delta>0 else UI.MINT
		UI.text(card,Rect2(22,y,366,24),label,17,tint,730)
		y+=26
		var detail: String=", ".join(visit.findings) if delta>0 else "No issues when the inspector arrived."
		if delta==0:
			var earlier:=int(visit.get("invoiceChange",0))
			detail="No new discount. "+("Earlier +50% charge still applies." if earlier>0 else "Earlier 25% discount still applies." if earlier<0 else "Serve guests to qualify.")
		var findings:=UI.text(card,Rect2(22,y,360,42),detail,15,UI.PAPER)
		findings.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		findings.tooltip_text=detail
		findings.mouse_filter=Control.MOUSE_FILTER_STOP
		y+=50
	if reports:
		UI.block(card,Rect2(22,y,362,1),UI.RULE)
		y+=6
		for r in reports:
			var name_text: String="Critic review" if r.kind=="critic" else "Friend"
			UI.text(card,Rect2(22,y,363,23),"%s    ·    %s    ·    %.1f / 5"%[r.label,name_text,r.rating],16,UI.MINT,740)
			var note:=UI.text(card,Rect2(22,y+22,366,22),str(r.summary),15,UI.PAPER)
			note.tooltip_text=str(r.summary)
			note.mouse_filter=Control.MOUSE_FILTER_STOP
			y+=49
	UI.block(card,Rect2(22,y,362,1),UI.RULE)
	y+=12
	h=mini(h,maxi(50,int(game.size.y-global_position.y-size.y)-y-70))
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
	UI.text(card,Rect2(22,y,366,24),"Paid cleaning removes 80% of dirt at close.",15,UI.DIM)
	card.size=Vector2(406,y+39)
	card.global_position=Vector2(clampf(global_position.x+size.x+24,10,game.size.x-426),global_position.y+size.y+8)
