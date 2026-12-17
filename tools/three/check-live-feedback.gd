extends SceneTree
## Exercise the actual live receipts with the same private grades used for
## practice and the recap. No service, save file or active shift is needed.
const Round=preload("res://scripts/activity_round.gd")
const Duty=preload("res://scripts/duty_progress.gd")
const Kitchen=preload("res://scripts/kitchen_games.gd")
var latest_snapshot:={"layout":{"walkToWork":true}}
var game:={"car_xp":{},"shift_start_xp":0}
var account_xp:=0

func _initialize() -> void:
	run.call_deferred()

func _panel(parent:Control,_rect:Rect2,_fill:Color,_radius:int) -> Panel:
	var panel:=Panel.new()
	parent.add_child(panel)
	return panel

func text_in(control:Control) -> String:
	var lines:=PackedStringArray()
	for label in control.find_children("*","Label",true,false):
		lines.append(label.text)
	return "\n".join(lines)

func run() -> void:
	var item:={"subject":"T3","action":"Delivery","average":82,"match":82,"count":2,"plates":[82],"score":82}
	var receipt:={"assessment":item,"score":82,"critical":"success","success":true,"outcome":"Excellent"}
	var activity:=Round.new()
	activity.game=self
	for key in ["result","cue","pan_tip","countdown","effect"]:
		var label:=Label.new()
		activity.add_child(label)
		activity.set(key,label)
	for key in ["release","risk"]:
		var button:=Button.new()
		activity.add_child(button)
		activity.set(key,button)
	activity.last_seen={"context":{"practice":true}}
	activity.show_assessment(receipt)
	assert(activity.result.text.contains("82%") and activity.result.text.contains("Plate 1"))
	activity.last_seen={"context":{"conversation":true}}
	activity.show_assessment(receipt)
	assert(activity.result.text=="")
	activity._show_handoff(2,82)
	assert(activity.result.text=="2 served")
	activity.last_seen={"context":{}}
	activity.show_assessment({"score":82,"bussed":3})
	assert(activity.result.text=="Carry 3 dishes to the pit")
	activity.command="pour"
	activity.last_seen={"context":{},"challengeKind":"pour"}
	activity.acknowledge("pour",{"completed":true,"score":82,"pourScore":82})
	assert(activity.result.text=="" and activity.effect.text=="Drink ready")
	var host:=Round.HostEscort.new()
	host.activity=activity
	host.exit_button=Button.new()
	host.add_child(host.exit_button)
	host.receipt("host",{"completed":true,"score":82})
	assert(activity.continue_button.visible and text_in(host)=="")
	host.free()
	activity.free()
	var kitchen:=Kitchen.new()
	kitchen.live_grill=true
	kitchen.record_flip(2)
	assert(kitchen._last_check=="2 flips")
	kitchen.live_grill=false
	kitchen.record_flip(2)
	assert(kitchen._last_check.contains("10%"))
	kitchen.free()

	var duty:=Duty.new()
	duty.host=self
	duty.performance=Control.new()
	duty.add_child(duty.performance)
	root.add_child(duty)
	duty._build_results()
	duty.promotion={"xp":5,"requiredXp":10,"requiredQuality":70,"quality":82,"unlocked":false}
	var assisted:=item.duplicate()
	assisted.receipt={"name":"Sam"}
	item.receipt={"tipCents":350,"checkCents":2100,"percent":17}
	var card:={"average":82,"count":4,"recent":[item,assisted]}
	duty._results({"scorecard":card,"rewardProgress":{"score":82,"basis":"tips","tables":2,
		"hours":1,"tipCents":350,"purpleChance":82,"orangeChance":2}})
	var visible_text:=text_in(duty)
	assert(not visible_text.contains("82") and not visible_text.contains("score"))
	assert(visible_text.contains("Tip goes to Sam") and visible_text.contains("$3.50 tip on $21.00"))
	assert(visible_text.contains("Delivery") and visible_text.contains("1 full hour"))
	assert(card.average==82 and item.score==82 and item.plates==[82])
	duty.free()
	print("Live feedback checks passed")
	quit()
