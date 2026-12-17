extends Control
## Keep hourly offers unchanged until the owner saves the new rates.
signal closed(settings: Dictionary)

const UI=preload("res://scripts/atlas_ui.gd")
var ui
var house: String
var policy: Dictionary
var amounts: Dictionary={}
var decreases: Dictionary={}
var increases: Dictionary={}
var save_button: Button
var cancel_button: Button
var feedback: Label
var pending:=false
const SHARE:="bar-share"

func _posted(id:String) -> int:
	return int(policy.barShareBp) if id==SHARE else int(policy.rates[id])

func _minimum(id:String) -> int:
	return 0 if id==SHARE else int(policy.minCents)

func _maximum(id:String) -> int:
	return 10000 if id==SHARE else int(policy.maxCents)

func setup(view,venue: String,settings: Dictionary,roles: Array) -> void:
	ui=view
	house=venue
	policy=settings
	var box=ui.panel(self,Rect2(425,79,750,742),ui.WHITE,45,true)
	ui.label(box,Rect2(45,13,655,58),"Payroll",36,ui.BLUE,860)
	ui.label(box,Rect2(46,64,661,38),"Paid at clock-out. Set hourly rates between %s and %s."%[
		ui.money(policy.minCents),ui.money(policy.maxCents)],18,ui.MID,660)
	if not policy.get("barWells",0):roles=roles.filter(func(r):return r.id!="bartender")
	elif policy.has("barShareBp"):roles=roles+[{"id":SHARE,"label":"Bar sales share"}]
	for i in roles.size():
		var job: Dictionary=roles[i]
		var id: String=job.id
		var row=ui.panel(box,Rect2(39,104+i*61,672,58),ui.PALE,22)
		UI.mark(row,"bartender" if id==SHARE else id,20,14,30,ui.SEA)
		ui.label(row,Rect2(66,0,257,58),job.label,20,ui.BLUE,780)
		if id=="server":ui.label(row,Rect2(144,0,117,58),"+ tips",18,ui.SEA,760)
		decreases[id]=ui.button(row,Rect2(317,6,46,46),"−",adjust.bind(id,-100),ui.WHITE,ui.BLUE,24)
		if id!=SHARE:ui.label(row,Rect2(383,0,23,58),"$",21,ui.BLUE,760).name="UnitPrefix"
		var edit:=LineEdit.new()
		edit.name="BarShare" if id==SHARE else "Hourly_"+id
		edit.alignment=HORIZONTAL_ALIGNMENT_CENTER
		edit.select_all_on_focus=true
		edit.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
		edit.add_theme_font_override("font",UI.font(780))
		edit.add_theme_font_size_override("font_size",21)
		edit.add_theme_color_override("font_color",ui.BLUE)
		edit.add_theme_color_override("caret_color",ui.BLUE)
		edit.add_theme_color_override("selection_color",Color("93e6d4"))
		edit.add_theme_stylebox_override("normal",UI.box(ui.WHITE,Color("c5e3eb"),12,1))
		edit.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,ui.SEA,12,2))
		edit.text="%.2f"%(_posted(id)/100.)
		UI.place(row,edit,Rect2(406,6,119,46))
		amounts[id]=edit
		edit.text_changed.connect(func(_value:String):refresh())
		ui.label(row,Rect2(537,0,59,58),"%" if id==SHARE else "/ hr",18,ui.MID,670).name="Unit"
		increases[id]=ui.button(row,Rect2(604,6,46,46),"+",adjust.bind(id,100),ui.WHITE,ui.BLUE,24)
	feedback=ui.label(box,Rect2(45,587,655,52),"",17,ui.CORAL,730,HORIZONTAL_ALIGNMENT_CENTER)
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	cancel_button=ui.button(box,Rect2(42,646,210,59),"Cancel",cancel,ui.PALE,ui.BLUE,19)
	save_button=ui.button(box,Rect2(276,646,433,59),"Save wages",save,ui.LIME,ui.BLUE,19)
	save_button.add_theme_color_override("font_disabled_color",ui.BLUE)
	refresh()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()

func cancel() -> void:
	if not pending:finish({})

func finish(settings: Dictionary) -> void:
	hide()
	closed.emit(settings)
	queue_free()

func cents(id: String) -> int:
	var value: String=amounts[id].text.strip_edges()
	value=value.trim_suffix("%") if id==SHARE else value.trim_prefix("$")
	var parts:=value.split(".")
	if parts.size()>2 or parts[0].length()>3 or (parts.size()==2 and parts[1].length()>2):return -1
	for part in parts:
		if part.is_empty():return -1
		for digit in part:
			if digit not in "0123456789":return -1
	return int(parts[0])*100+(int((parts[1]+"0").left(2)) if parts.size()==2 else 0)

func adjust(id: String,by: int) -> void:
	if pending:return
	var value:=cents(id)
	if value<0:value=_posted(id)
	amounts[id].text="%.2f"%(clampi(value+by,_minimum(id),_maximum(id))/100.)
	refresh()

func refresh() -> void:
	var valid:=true
	var changed:=false
	for id in amounts:
		var rate:=cents(id)
		var okay: bool=rate>=_minimum(id) and rate<=_maximum(id)
		if not okay:valid=false
		if rate!=_posted(id):changed=true
		amounts[id].editable=not pending
		if id==SHARE:amounts[id].get_node("../Unit").visible=not amounts[id].text.strip_edges().ends_with("%")
		else:amounts[id].get_node("../UnitPrefix").visible=not amounts[id].text.strip_edges().begins_with("$")
		amounts[id].add_theme_color_override("font_color",ui.BLUE if okay else ui.CORAL)
		decreases[id].disabled=pending or rate==_minimum(id)
		increases[id].disabled=pending or rate==_maximum(id)
	feedback.text="Each bartender earns a share of net sales for drinks they mix." if amounts.has(SHARE) else ""
	feedback.add_theme_color_override("font_color",ui.MID if valid else ui.CORAL)
	if not valid:feedback.text="Enter an hourly rate in range or a share from 0% to 100%. Use up to two decimals." if amounts.has(SHARE) else "Enter an hourly rate in range. Use up to two decimals."
	save_button.disabled=pending or not valid or not changed
	save_button.text="Saving…" if pending else "Save wages"
	cancel_button.disabled=pending

func save() -> void:
	refresh()
	if save_button.disabled:return
	var rates:={}
	var changes:={"rates":rates}
	for id in amounts:
		if cents(id)==_posted(id):continue
		if id==SHARE:changes.barShareBp=cents(id)
		else:rates[id]=cents(id)
	pending=true
	refresh()
	ui.game.api.put_json("/v1/restaurants/%s/wages"%house,changes,_saved)

func _saved(ok: bool,data: Dictionary,_status: int) -> void:
	if not is_inside_tree():return
	if ok:
		finish(data)
		return
	pending=false
	refresh()
	feedback.text=data.get("error",{}).get("message","Could not save hourly wages.")
