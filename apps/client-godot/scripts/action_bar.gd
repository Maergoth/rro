extends Control
## A prediction is never a receipt. Finish this bar only on the actual reply.
const UI=preload("res://scripts/atlas_ui.gd")
const Feedback=preload("res://scripts/player_feedback.gd")
const LABELS={
	"shift.seating":"Changing seating","social.dm":"Sending message","social.mute":"Updating messages",
	"task.action":"Working",
	"kitchen.portion":"Stocking the drawer",
	"kitchen.prep":"Stocking the prep counter",
	"kitchen.start":"Starting grill","kitchen.leave":"Stepping away","kitchen.turn":"Finishing food","kitchen.focus":"Switching cuts",
	"kitchen.flip":"Flipping food","kitchen.side":"Starting side","kitchen.check":"Checking temperature",
	"task.perk":"Using skill","floor.check":"Checking station","manager.recover":"Sending offer","manager.call":"Updating cover",
	"guest.challenge":"Placing order","guest.reorder":"Adding to order","guest.course":"At your table"
}
const MINT=Color("8ff1d3")
const CORAL=Color("ffae88")
var link: RroRealtimeClient
var label: Label
var fraction:=0.
var failed:=false
var hide_at:=0
var track:=UI.box(Color("33657d"),Color.TRANSPARENT,3)
var fill:=UI.box(MINT,Color.TRANSPARENT,3)

func setup(client: RroRealtimeClient) -> void:
	link=client
	name="ActionBar"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=70
	# Keep the shared action bar below the station, clear of the pan cues.
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_top=-46
	offset_bottom=-6
	var pill:=Panel.new()
	pill.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pill.show_behind_parent=true
	pill.add_theme_stylebox_override("panel",UI.box(Color("0c324cfb"),Color("4088ac"),20))
	add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label=UI.text(self,Rect2(34,2,300,26),"",16,MINT,740,HORIZONTAL_ALIGNMENT_CENTER)
	link.action_queued.connect(start)
	link.command_acknowledged.connect(receipt)
	link.command_rejected.connect(rejected)
	link.realtime_error.connect(warning)
	hide()

func caption(text: String) -> void:
	label.text=text
	var width:=clampf(label.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+78,258,720)
	offset_left=-width*.5
	offset_right=width*.5
	label.size.x=width-52.
	label.add_theme_color_override("font_color",CORAL if failed else MINT)
	fill.bg_color=CORAL if failed else MINT
	modulate.a=1.
	show()
	queue_redraw()

func start() -> void:
	# Reservations synchronize workers in the background. Only show real work.
	var actions:=link.active_actions.values().filter(func(action):
		return not action.type.begins_with("timer.") and action.type not in ["task.claim","task.release","host.block","guest.sip","guest.course"])
	if not actions:
		hide()
		return
	failed=false
	hide_at=0
	var title: String=LABELS.get(actions.back().type,"Working")
	if actions.size()>1:title+="   ·   %d pending"%actions.size()
	caption(title)

func receipt(id: String,result: Dictionary) -> void:
	if id.begins_with("move-") or id.begins_with("timer.") or failed:return
	if id.begins_with("guest.sip-") or id.begins_with("guest.course-"):return
	if id.begins_with("task.claim-") or id.begins_with("task.release-") or id.begins_with("host.block-"):return
	if result.has("rapport"):
		# The guest's reaction is the confirmation for this interaction.
		if link.active_actions:start()
		else:hide()
		return
	if link.active_actions:
		start()
		return
	fraction=1.
	hide_at=Time.get_ticks_msec()+630
	var text:="Confirmed"
	if result.get("sent"):text="Message sent"
	elif result.get("scheduled"):
		var minutes:=int(result.get("seatingLeadMinutes",0))+int(result.get("lastSeatingMinutes",0))
		text="Stop seating %d min before close"%minutes if minutes else "Automatic stop off"
	elif result.has("seatingLimit"):text={0:"New arrivals paused",3:"Up to three parties",8:"Seating open"}[int(result.seatingLimit)]
	elif result.has("muted"):text="Player muted" if result.muted else "Player unmuted"
	elif result.get("completed"):text="Ticket complete"
	elif result.has("score"):text="Step recorded"
	elif id.begins_with("kitchen.start-"):text="Pan started"
	elif id.begins_with("kitchen.portion-"):
		var discarded:=int(result.get("discarded",0))
		text="%d portions ready"%(5-discarded)
		if discarded:text+="   ·   %d discarded"%discarded
	elif id.begins_with("kitchen.prep-"):text="%d portions ready"%result.portions
	caption(text)

func rejected(_id: String,message: String) -> void:
	if _id.begins_with("timer."):return
	if Feedback.quiet(_id,message):
		if not link.active_actions and not hide_at:hide()
		return
	if RroRealtimeClient.claim_race(_id,message):
		fraction=1.
		hide_at=Time.get_ticks_msec()+1600
		caption("A teammate is on it" if message!="Available task not found." else "Already handled")
		return
	if message in ["A coworker already owns this task.","A coworker owns this task."]:
		message="A teammate is on it."
	elif message=="Available task not found.":message="Already handled."
	warning(message)

func warning(message: String) -> void:
	failed=true
	fraction=1.
	hide_at=Time.get_ticks_msec()+2450
	caption(message)

func _process(_delta: float) -> void:
	if not visible:return
	var now:=Time.get_ticks_msec()
	if hide_at:
		modulate.a=clampf((hide_at-now)/180.,0.,1.)
		if now>=hide_at:
			if link.active_actions:start()
			else:hide()
		return
	if not link.active_actions:
		hide()
		return
	var at:=int(link.active_actions.values()[0].at)
	var finish: float=link.boundary_after(at,link.action_ms)+link.GRACE_MS+link.round_trip*.5
	fraction=clampf(float(now-at)/(finish-at),.03,.94)
	queue_redraw()

func _draw() -> void:
	if not visible:return
	var point:=Vector2(23,16)
	var tint:=CORAL if failed else MINT
	if failed:
		draw_line(point+Vector2(-4,-4),point+Vector2(4,4),tint,2,true)
		draw_line(point+Vector2(-4,4),point+Vector2(4,-4),tint,2,true)
	elif hide_at:
		draw_polyline(PackedVector2Array([point+Vector2(-6,0),point+Vector2(-2,4),point+Vector2(6,-5)]),tint,2.3,true)
	else:
		var angle:=Time.get_ticks_msec()*.007
		draw_arc(point,6,angle,angle+4.7,24,tint,2.3,true)
	draw_style_box(track,Rect2(24,29,size.x-48,4))
	draw_style_box(fill,Rect2(24,29,(size.x-48)*fraction,4))
