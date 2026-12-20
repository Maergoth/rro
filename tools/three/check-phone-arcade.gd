extends SceneTree
## Run with --headless --path apps/client-godot --script <absolute path>.
## Pure device input with a controllable transport. The optional JSON output
## is consumed by tests/arcade.test.mjs for client/server replay parity.
const UI=preload("res://scripts/atlas_ui.gd")
const Arcade=preload("res://scripts/phone_arcade.gd")
const Rules=preload("res://scripts/phone_run.gd")

class Device extends Control:
	var phone:=self
	var page:=Control.new()
	var notice:=Label.new()
	var surface:=SubViewport.new()
	var game:Dictionary
	var apps:=self
	var request:Dictionary
	var reply:Callable
	var draws:=0
	var sounds:Array[String]=[]
	func setup() -> void:
		game={"bootstrap":{"character":{"id":"chef"}},"api":self,"sound":self}
		add_child(surface)
		surface.size=Vector2i(980,772)
		surface.disable_3d=true
		surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
		surface.add_child(page)
		page.size=Vector2(980,772)
		page.add_child(notice)
	func request_json(path:String,method:int,payload:Dictionary,callback:Callable,quiet:bool) -> void:
		assert(path=="/v1/character/phone" and method==HTTPClient.METHOD_POST and quiet)
		assert(payload.character=="chef")
		request=payload
		reply=callback
	func action(parent:Control,where:Rect2,caption:String,fn:Callable,_accent:=false,pt:=18) -> Button:
		return UI.button(parent,where,caption,fn,pt)
	func play_effect(key:String) -> void:
		sounds.append(key)
	func refresh() -> void:
		draws+=1
	func open(_tab:String) -> void:
		pass

var host:=Device.new()
var arcade:=Arcade.new()
var failures:=0
var count:=0

func _initialize() -> void:
	call_deferred("check_games")

func check(ok:bool,label:String) -> void:
	count+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func tap(at:Vector2) -> void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=at
		e.global_position=at
		e.pressed=down
		host.surface.push_input(e,true)

func click(caption:String,index:=0) -> void:
	for b in host.page.find_children("*","Button",true,false):
		if b.text==caption and b.is_visible_in_tree():
			if index==0:
				check(not b.disabled,caption+" enabled")
				tap(b.get_global_rect().get_center())
				return
			index-=1
	check(false,"missing "+caption)

func press(key:Key) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=key
		host.surface.push_input(e,true)

func advance(ticks:int) -> void:
	for i in ticks:arcade._process(.05)

func layout() -> void:
	var area:=arcade.get_global_rect().grow(1)
	for node in arcade.find_children("*","Control",true,false):
		if not node.is_visible_in_tree():continue
		check(area.encloses(node.get_global_rect()),"inside phone "+str(node.name))
		if node is Label and node.autowrap_mode==TextServer.AUTOWRAP_OFF:
			var face:Font=node.get_theme_font("font")
			var pt:int=node.get_theme_font_size("font_size")
			for line in node.text.split("\n"):
				check(face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=node.size.x+1,"text fits "+line)
			check(node.get_line_height()*node.get_line_count()<=node.size.y+1,"label height "+node.text)

func check_games() -> void:
	root.add_child(host)
	host.setup()
	host.page.add_child(arcade)
	arcade.setup(host)
	await process_frame
	layout()
	check(arcade.phase=="menu" and not arcade.is_processing(),"menu sleeps")
	click("Leaderboard",2)
	check(host.request.game=="pearl","pearl board selected")
	var stale:=host.reply
	click("Back to games")
	stale.call(true,{"best":99,"rows":[]},200)
	check(arcade.phase=="menu","return ignores a late board reply")
	for mode in 4:
		click("Play",mode)
		check(host.request.game==Rules.IDS[mode] and host.request.action=="arcade-start","selected game %d"%mode)
		host.reply.call(true,{"ticket":"one","seed":77},200)
		check(arcade.phase=="ready" and arcade.run.ticks==0,"wait for first input")
		layout()
		match mode:
			0:
				tap(arcade.field.get_global_rect().get_center())
				advance(1)
				check(arcade.run.dy<0,"projected kite lift")
				advance(16)
				press(KEY_SPACE)
				advance(17)
				press(KEY_SPACE)
				advance(11)
				check(arcade.run.points==60,"kite gate")
			1:
				press(KEY_RIGHT)
				advance(1)
				check(arcade.run.x==4,"move right")
				click("Turn")
				advance(1)
				check(arcade.run.rot==1,"turn")
				for i in 6:
					click("Drop")
					advance(1)
				check(arcade.phase=="draft","glass draft")
				layout()
				var ticks:int=arcade.run.ticks
				advance(20)
				check(arcade.run.ticks==ticks,"draft freezes time")
				press(KEY_2)
				check(arcade.phase=="playing" and arcade.run.draft<0,"take second perk")
			2:
				click("Aim left")
				check(arcade.field.aim==14,"aim one notch")
				press(KEY_RIGHT)
				press(KEY_SPACE)
				advance(20)
				check(arcade.run.points>0 and arcade.run.balls==5,"shoot and score")
				check(arcade.special.disabled and arcade.aim_left.disabled and arcade.aim_right.disabled,"launch and aim locked in flight")
				press(KEY_SPACE)
				advance(1)
				check(arcade.run.balls==5,"no mid-shot relaunch")
			3:
				tap(arcade.field.get_global_rect().get_center()+Vector2(130,80))
				advance(8)
				check(arcade.run.hero.x>300 and arcade.run.hero.y>180,"tap to walk")
				press(KEY_SPACE)
				advance(1)
				check(arcade.run.cooldown==90 and arcade.special.disabled,"burst cooldown")
				press(KEY_SPACE)
				advance(1)
				check(arcade.run.cooldown==89,"no instant recharge")
		arcade._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		var paused_at:int=arcade.run.ticks
		advance(20)
		check(arcade.phase=="paused" and arcade.run.ticks==paused_at,"focus pause")
		layout()
		arcade._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		click("Resume")
		advance(1)
		check(arcade.run.ticks==paused_at+1,"resume")
		click("Pause")
		click("Finish and save")
		check(host.request.action=="arcade-finish" and host.request.ticket=="one" and host.request.tape.size()>0 and not host.request.has("points"),"submit input only")
		var original:=host.request
		host.reply.call(false,{"error":{"message":"Disconnected"}},0)
		click("Retry")
		check(host.request==original,"retry same tape")
		host.reply.call(true,{"result":42,"best":42,"rows":[{"name":"Chef","points":42,"mine":1}]},200)
		check(arcade.phase=="board","show results")
		layout()
		click("‹ Games")
	click("Play")
	host.reply.call(true,{"ticket":"auto","seed":88},200)
	press(KEY_SPACE)
	advance(120)
	check(arcade.phase=="loading" and host.request.action=="arcade-finish","automatic bank on loss")
	host.reply.call(false,{"error":{"message":"Expired"}},409)
	check(arcade.phase=="error" and host.notice.text=="Expired","expired run")
	click("Back to games")
	click("Play",3)
	host.reply.call(true,{"ticket":"time","seed":99},200)
	press(KEY_SPACE)
	advance(3)
	host.game.game_menu=host
	advance(1)
	check(arcade.phase=="paused" and arcade.run.ticks==3,"game menu pauses play")
	host.game.erase("game_menu")
	press(KEY_ENTER)
	arcade.run.ticks=Rules.LIMIT-1
	advance(1)
	check(host.request.ticks==Rules.LIMIT and arcade.phase=="loading","automatic bank on time limit")
	click("Back to games")
	click("Classics")
	var old=host.page.get_child(-1)
	check(old.buttons.size()==16,"classic memory board")
	old.start(2)
	old.tap(old.selected)
	check(old.solved==1 and old.deadline>0,"classic quick serve")
	check(host.sounds.has("tap") and host.sounds.has("complete"),"sound feedback")
	traces()
	print("Phone arcade   ",count," checks   ",failures," failed")
	quit(1 if failures else 0)

func traces() -> void:
	var results:=[]
	var start:=Time.get_ticks_usec()
	var total:=0
	for mode in 4:
		for n in 12:
			var initial:=2147483646-n*135781912
			var run=Rules.create(mode,initial)
			for i in Rules.LIMIT:
				var action:=0
				if run.draft>=0:action=1+(n+i)%3
				else:
					match mode:
						0:
							var nearest:=999
							var center:=180
							for t in run.towers:
								if t.x<nearest and t.x>77:
									nearest=t.x
									center=t.y
							if run.dy>=0 and run.y+run.dy>center+12:action=1
						1:action=4 if i%6==0 else [1,2,3][(i+n+floori(i/6.))%3]
						2:
							if not run.age:action=(n+i)%29+1
						3:
							if run.cooldown<=0 and i>45:action=1
							elif i%32==0:action=(n*45+i*780)%216000+2
				run.tick(action)
				if run.ended:break
			check(run.level>1 and run.points>0 and run.ended,"seeded progression "+str([mode,n]))
			total+=run.ticks
			results.append([mode,initial,run.ticks,run.tape,run.points,run.level])
	print("Phone arcade   ",total," local ticks   ",Time.get_ticks_usec()-start," microseconds")
	var path:=OS.get_environment("RRO_ARCADE_TRACES")
	if path:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(results))
		file.close()
