extends SceneTree
## No server, account, or display required.
const Feedback=preload("res://scripts/player_feedback.gd")
var received: Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var client:=RroRealtimeClient.new()
	root.add_child(client)
	var bar=preload("res://scripts/action_bar.gd").new()
	root.add_child(bar)
	bar.setup(client)
	client.command_rejected.connect(func(_id,msg):received.append(msg))
	client.connection_started=true
	client.set_process(false)
	for kind in ["task.claim","task.release"]:
		var id:=client.send_command(kind,"test",{"taskId":"greet"})
		assert(client.active_actions.has(id) and not bar.visible)
		client.apply_reply({"commandId":id,"result":{"claimed":kind=="task.claim"}})
		assert(not client.active_actions and not bar.visible)
	var mark:=client.send_command("host.block","test",{"tableObjectId":"dining","blocked":true})
	assert(client.active_actions.has(mark) and not bar.visible)
	client.apply_reply({"commandId":mark,"result":{"tableObjectId":"dining","blocked":true}})
	assert(not client.active_actions and not bar.visible)
	var greeting:=client.send_command("task.action","test",{"taskId":"greet"})
	client.apply_reply({"commandId":greeting,"result":{"completed":true,"rapport":75,"greetingSatisfaction":2}})
	assert(not client.active_actions and not bar.visible)
	for message in ["Move closer to T2.","Regain your footing first."]:
		var id:=client.send_command("floor.check","test",{})
		client.apply_reply({"commandId":id,"error":{"status":409,"message":message}})
		if bar.visible or client.active_actions:quit(1);return
	var command:=client.send_command("task.action","test",{})
	client.apply_reply({"commandId":command,"error":{"status":500,"message":"Error: private details","requestId":"abc123"}})
	if not bar.visible or bar.label.text!=Feedback.RETRY or received.back()!=Feedback.RETRY:quit(1);return
	if Feedback.record("HTTP",400,{"message":"SQLITE_ERROR: private details"})!=Feedback.RETRY:quit(1);return
	if Feedback.record("HTTP",0)!=Feedback.OFFLINE:quit(1);return
	var instruction:="Return your cleaning tool first."
	if Feedback.record("HTTP",409,{"message":instruction})!=instruction:quit(1);return
	print("Player feedback and quiet movement checks passed")
	quit()
