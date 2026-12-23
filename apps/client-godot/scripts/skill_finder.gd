extends Panel
## One lookup table for the whole map. Reuse eight rows for every query,
## with availability read from the same live perk dictionaries as the map.
const UI=preload("res://scripts/atlas_ui.gd")
const ROWS:=8
const SHELL:=Color("142e48")
signal chosen(id:String)
var graph
var inspector:Panel
var field:=LineEdit.new()
var ready_only:Button
var title:Label
var page:Label
var prev:Button
var next:Button
var rows:Array[Button]=[]
var index:Array=[]
var results:Array=[]
var cursor:=0
var previous_center:Vector2
var previous_zoom:float

func setup(web,canvas,panel:Panel)->void:
	graph=canvas
	inspector=panel
	hide()
	add_theme_stylebox_override("panel",UI.box(SHELL,Color.TRANSPARENT,18))
	title=UI.text(self,Rect2(18,9,286,40),"",19,UI.PAPER,780)
	UI.button(self,Rect2(319,9,96,38),"Close",dismiss,16)
	for i in ROWS:
		var row:=UI.button(self,Rect2(15,56+i*58,403,54),"",_choose.bind(i))
		UI.text(row,Rect2(12,2,378,27),"",17,UI.PAPER,750).name="Skill"
		UI.text(row,Rect2(12,27,378,21),"",14,UI.MINT,620).name="Job"
		rows.append(row)
	prev=UI.button(self,Rect2(16,526,98,39),"Previous",_page.bind(-1),15)
	page=UI.text(self,Rect2(118,526,196,39),"",15,UI.DIM,620,HORIZONTAL_ALIGNMENT_CENTER)
	next=UI.button(self,Rect2(318,526,98,39),"Next",_page.bind(1),15)
	field.placeholder_text="Search all skills and jobs"
	field.tooltip_text="Find a skill by name, effect, job, branch or stat. Up and Down move through matches. Enter focuses a skill."
	field.clear_button_enabled=true
	field.max_length=80
	field.add_theme_font_override("font",UI.font(620))
	field.add_theme_font_size_override("font_size",17)
	field.add_theme_color_override("font_color",UI.PAPER)
	field.add_theme_color_override("font_placeholder_color",Color("acc6da"))
	for mode in ["normal","focus"]:
		var skin:=UI.box(UI.INK,UI.MINT if mode=="focus" else Color("486682"),10)
		skin.content_margin_left=13
		skin.content_margin_right=8
		field.add_theme_stylebox_override(mode,skin)
	UI.place(web,field,Rect2(335,590,324,41))
	field.text_changed.connect(func(_text):refresh())
	field.gui_input.connect(_keys)
	ready_only=UI.button(web,Rect2(668,590,159,41),"Available",refresh,16)
	ready_only.toggle_mode=true
	ready_only.tooltip_text="Highlight skills whose prerequisites you have met across every job."
	for id in graph.stars:
		var star:Dictionary=graph.stars[id]
		var group:Dictionary=star.group
		var perk:Dictionary=graph.perk_for(id)
		var heading:String=graph.zones[group.role].label+"   ·   "+group.label
		var text:String=perk.label+" "+heading+" "+group.statId+" "+perk.effect
		index.append({"id":id,"title":perk.label.to_lower(),"job":heading,"all":text.to_lower()})

func refresh()->void:
	var query:=field.text.strip_edges().to_lower()
	var available:=ready_only.button_pressed
	UI.skin(ready_only,Color("176657") if available else UI.TILE,UI.MINT if available else UI.RULE,Color("286778"))
	if not query and not available:
		dismiss()
		return
	if not visible:
		previous_center=graph.center
		previous_zoom=graph.zoom
		graph.fit()
		inspector.hide()
		show()
	var buckets:=[[],[],[],[]]
	var words:=query.split(" ",false)
	graph.matches.clear()
	graph.filtering=true
	for record in index:
		if available and not graph.perk_for(record.id).available:continue
		var hit:=true
		for word in words:
			if not record.all.contains(word):
				hit=false
				break
		if not hit:continue
		var score:=0 if record.title==query else 1 if record.title.begins_with(query) else 2 if record.title.contains(query) else 3
		buckets[score].append(record)
		graph.matches[record.id]=true
	graph.queue_redraw()
	results.clear()
	for bucket in buckets:results.append_array(bucket)
	title.text="1 matching skill" if results.size()==1 else "%d matching skills"%results.size()
	cursor=0
	_rows()

func _rows()->void:
	var first:=floori(cursor/float(ROWS))*ROWS
	for i in ROWS:
		var row:=rows[i]
		row.visible=first+i<results.size()
		if not row.visible:continue
		var record:Dictionary=results[first+i]
		var star:Dictionary=graph.stars[record.id]
		var perk:Dictionary=graph.perk_for(record.id)
		var state:="Learned" if perk.level else "Available" if perk.available else "Locked"
		row.get_node("Skill").text=perk.label
		row.get_node("Job").text=record.job+"   ·   "+state
		row.get_node("Job").add_theme_color_override("font_color",star.tint)
		row.tooltip_text=perk.label+"\n"+perk.effect
		var here:=cursor==first+i
		UI.skin(row,UI.INK.lerp(star.tint,.16 if here else .04),star.tint if here else UI.RULE,Color("26516a"))
	prev.disabled=first==0
	next.disabled=first+ROWS>=results.size()
	page.text="%d–%d of %d"%[first+1,mini(first+ROWS,results.size()),results.size()] if results else "Try a different search"

func _page(step:int)->void:
	cursor=clampi(cursor+step*ROWS,0,maxi(0,results.size()-1))
	_rows()

func _choose(offset:int)->void:
	var i:=floori(cursor/float(ROWS))*ROWS+offset
	if i>=results.size():return
	var id:String=results[i].id
	dismiss(false)
	chosen.emit(id)

func dismiss(restore:=true)->void:
	if not visible and not field.has_focus():return
	if visible and restore:graph._move(previous_center,previous_zoom)
	hide()
	field.text=""
	field.release_focus()
	ready_only.set_pressed_no_signal(false)
	UI.skin(ready_only,UI.TILE,UI.RULE,Color("263e53"))
	graph.matches.clear()
	graph.filtering=false
	graph.queue_redraw()
	inspector.show()

func _keys(event:InputEvent)->void:
	if not (event is InputEventKey and event.pressed):return
	if event.keycode==KEY_ESCAPE:
		dismiss()
		graph.grab_focus()
	elif not visible or not results:return
	elif event.keycode in [KEY_DOWN,KEY_UP]:
		cursor=posmod(cursor+(1 if event.keycode==KEY_DOWN else -1),results.size())
		_rows()
	elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]:_choose(cursor%ROWS)
	else:return
	field.accept_event()
