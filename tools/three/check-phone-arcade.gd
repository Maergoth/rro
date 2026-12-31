extends SceneTree
## Run with --headless --path apps/client-godot --script <absolute path>.
## Pure device input with a controllable transport. The optional JSON output
## is consumed by tests/arcade.test.mjs for client/server replay parity.
const UI=preload("res://scripts/atlas_ui.gd")
const Arcade=preload("res://scripts/phone_arcade.gd")
const Rules=preload("res://scripts/phone_run.gd")
const Apps=preload("res://scripts/phone_apps.gd")
const Phone=preload("res://scripts/personal_phone.gd")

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
		surface.notify_mouse_entered()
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
	func reflow() -> void:
		var layout_apps:=Apps.new()
		layout_apps.host=self
		layout_apps.slug="games"
		layout_apps.reflow()
		layout_apps.free()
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
		check(area.encloses(node.get_global_rect()),"inside phone "+str(node.name)+" "+(node.text if node is Label else "")+str(node.get_global_rect()))
		if node is Label and node.autowrap_mode==TextServer.AUTOWRAP_OFF:
			var face:Font=node.get_theme_font("font")
			var pt:int=node.get_theme_font_size("font_size")
			for line in node.text.split("\n"):
				check(face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=node.size.x+1,"text fits "+line)
			check(node.get_line_height()*node.get_line_count()<=node.size.y+1,"label height %dx%d in %f "%[node.get_line_height(),node.get_line_count(),node.size.y]+node.text)

func visible_text(needle:String) -> bool:
	for row in arcade.find_children("*","Label",true,false):
		if row.is_visible_in_tree() and needle in row.text:return true
	return false

func check_crypt_classes() -> void:
	var apps:=Apps.new()
	apps.host=host
	apps.slug="games"
	var original:=host.page.size
	for id in 3:
		var run=Rules.create(3,73+id)
		arcade._play(run)
		for screen in [Phone.PANEL,Vector2(Phone.PANEL.y,Phone.PANEL.x)]:
			host.surface.size=Vector2i(screen)
			host.page.size=screen-Vector2(0,112)
			apps.reflow()
			layout()
			check(visible_text(run.CLASSES[id]) and not arcade.is_processing(),"Choice waits on rotated phone")
		var card=arcade.overlay.find_child("Class%d"%(id+1),true,false)
		tap(card.get_global_rect().get_center())
		check(arcade.phase=="ready" and run.archetype==id and run.tape==[0,id+1],"Tap class "+str(id))
		check(run.hp==[28,38,22][id] and run.power_name() in arcade.special.text,"Class action and health")
		layout()
		check(arcade.crypt.chart.get_global_rect().position.y>arcade.field.get_global_rect().end.y,"Map below portrait room")
		check(arcade.crypt.chart.get_global_rect().size.x>host.page.size.x*.4,"Readable portrait map")
		check(host.page.get_global_rect().encloses(arcade.get_global_rect()),"Room and map fit portrait")
		press(KEY_I)
		layout()
		check(arcade.phase=="pack" and arcade.size.y==565,"Pack replaces portrait controls")
		press(KEY_I)
		check(arcade.phase=="ready" and arcade.size.y>1000,"Resume portrait play")
		var vault=arcade.field.crypt.vault
		check(vault.world_3d!=host.surface.world_3d and vault.enemy_models.size()==run.enemies.size(),"Only the local room appears on the device")
		var floor_mesh:Mesh=vault.atelier.meshes.get("slate")
		check(floor_mesh!=null,"Physical floor")
		if floor_mesh:
			var material:StandardMaterial3D=floor_mesh.surface_get_material(0)
			check(material.albedo_texture!=null and material.normal_texture!=null,"Slate pigment and normal")
		for p in [Vector2(24,28),Vector2(300,180),Vector2(576,332)]:
			var projected:Vector2=vault.lens.unproject_position(vault.floor_point(p))
			check(projected.distance_to(p*2.)<.02,"Projected contact "+str(projected)+" at "+str(p))
		for kind in 8:
			var mesh:ArrayMesh=vault.atelier.beast(kind)
			check(mesh.get_surface_count()<=5 and mesh.get_aabb().size.length()>.8,"Detailed batched creature "+str(kind))
		press(KEY_SPACE)
		advance(1)
		check(arcade.special.disabled and run.cooldown==90 and run.guard==(24 if id==1 else 0),"Class cast")
		run._visit(run.rooms.find(run.SPRING),1)
		check(run.event and run.draft==run.MAP and run.enemies.is_empty(),"A walkable spring replaces combat")
		press(KEY_SPACE)
		advance(48)
		check(run.draft==run.SPRING and vault.landmark.visible,"Reach the modeled spring")
		layout()
		press(KEY_3)
		check(run.hp==run.maximum()-6 and run.draft==run.SKILL,"Spring oath grants a skill")
		press(KEY_1)
		run._visit(run.rooms.find(run.FORGE),-5)
		advance(1)
		press(KEY_SPACE)
		advance(40)
		layout()
		var old:int=run.hp
		press(KEY_2)
		check(run.draft==run.LOOT and run.pending.slot==1 and run.gear[1].quality==0,"Forge offers a separate mantle")
		press(KEY_4)
		check(run.stash.size()==1 and run.hp==old and run.draft==run.MAP,"Stow without equipping")
		press(KEY_I)
		var spare:Button=arcade.crypt.pack.find_child("Stored0",true,false)
		tap(spare.get_global_rect().get_center())
		advance(1)
		check(run.from_pack==0 and run.draft==run.LOOT,"Compare from inventory")
		press(KEY_1)
		check(run.gear[1].quality>0 and run.stash.is_empty() and run.hp==old,"Swap outside combat without free healing")
		layout()
		var from:int=run.cell
		for step:int in run.DOORS:
			if not run.can_exit(step):continue
			tap(arcade.crypt.routes[step].get_global_rect().get_center())
			advance(1)
			break
		check(run.walking and run.cell==from,"Walk to a door with the direction button")
	host.surface.size=Vector2i(original)
	host.page.size=original
	apps.free()

func check_equipment() -> void:
	var apps:=Apps.new()
	apps.host=host
	apps.slug="games"
	var original:=host.page.size
	# Check the real game fit and input transforms without rebuilding a
	# run when the player rotates during a choice or inventory inspection.
	for slot in 3:
		for action in [1,2,3,4]:
			var run=Rules.create(3,77+slot+action)
			run.tick(1)
			arcade._play(run)
			run._drop(1,slot)
			run._decide(1)
			run._drop(2,slot)
			run.hp=2
			var item:Dictionary=run.pending
			var prior:String=run.gear[slot].name
			var found:String=item.name
			var worn:Array=run.gear.duplicate()
			arcade.crypt.prompt()
			for wide in [true,false] if slot==1 else [false,true]:
				var screen:=Phone.PANEL if wide else Vector2(Phone.PANEL.y,Phone.PANEL.x)
				host.surface.size=Vector2i(screen)
				host.page.size=screen-Vector2(0,112)
				apps.reflow()
				layout()
				check(host.page.get_global_rect().encloses(arcade.get_global_rect()),"Equipment panel fits the device")
				check(visible_text(run.SLOTS[slot]) and visible_text(prior) and visible_text(found),"See both items and slot")
				check(visible_text("Damage ") and visible_text("Range ") and visible_text("Pace ") and visible_text("HP 2/"),"Compare effective stats")
				check(arcade.overlay.find_child("Choice2",true,false).text.contains("%d gold"%item.value),"Item sale price")
				click("Inventory   ·   I")
				layout()
				check(arcade.phase=="pack" and visible_text(prior),"Inspect the current item and pending drop")
				advance(3)
				press(KEY_I)
				check(arcade.phase=="draft" and run.ticks==1 and run.gear==worn and run.tape==[0,1],"Inspection and reflow leave the choice untouched")
			var choice:Button=arcade.overlay.find_child("Choice%d"%action,true,false)
			check(choice!=null and choice.is_visible_in_tree(),"Loot action "+str(action))
			if choice:tap(choice.get_global_rect().get_center())
			if action==1:worn[slot]=item
			check(run.tape==[0,1,1,action] and run.gear==worn and run.draft==run.MAP,"Commit just one choice")
			check(run.gold==(item.value if action==2 else 0) and run.tonics==(2 if action==3 else 1),"Keep current item and collect the selected reward")
			check(run.hp==2 and run.stash.size()==int(action in [1,4]),"Swap keeps old gear and does not refill health")
			press(KEY_I)
			check(visible_text(found if action==1 else prior) and not visible_text("Comparing with"),"Inventory reflects the committed item")
			press(KEY_I)
	host.surface.size=Vector2i(original)
	host.page.size=original
	apps.free()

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
		if mode==3:
			layout()
			check(arcade.phase=="draft" and not arcade.run.ticks,"class selection stops combat")
			press(KEY_1)
		check(arcade.phase=="ready" and arcade.run.ticks==(1 if mode==3 else 0),"wait for first input")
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
				var boost:=InputEventKey.new()
				boost.keycode=KEY_SHIFT
				boost.pressed=true
				host.surface.push_input(boost,true)
				var offset:int=arcade.run.scroll
				advance(1)
				check(arcade.run.scroll==offset+12,"holding Shift doubles flight speed")
				arcade._process(.016)
				check(arcade.field.fraction>0 and arcade.field.fraction<1,"kite frame between ticks")
				boost.pressed=false
				host.surface.push_input(boost,true)
				advance(1)
				check(arcade.run.scroll==offset+18,"normal speed on release")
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
				var pointer:=InputEventMouseMotion.new()
				pointer.position=arcade.field.get_global_rect().get_center()+Vector2(168,0)
				pointer.global_position=pointer.position
				host.surface.push_input(pointer,true)
				check(arcade.field.aim>15,"mouse aims right")
				pointer.position=arcade.field.get_global_rect().get_center()
				host.surface.push_input(pointer,true)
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
				click("Inventory   ·   I")
				layout()
				check(arcade.phase=="pack" and not arcade.is_processing(),"inspect gear before combat")
				press(KEY_I)
				tap(arcade.field.get_global_rect().get_center()+Vector2(130,80))
				advance(8)
				check(arcade.run.hero.x>300 and arcade.run.hero.y>180,"tap to walk")
				arcade._process(.016)
				check(arcade.field.fraction>0 and arcade.field.fraction<1,"crypt frame between ticks")
				press(KEY_I)
				advance(10)
				check(arcade.phase=="pack" and arcade.run.ticks==9,"inventory freezes combat")
				click("Back   ·   I")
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
	press(KEY_3)
	press(KEY_SPACE)
	advance(3)
	host.game.game_menu=host
	advance(1)
	check(arcade.phase=="paused" and arcade.run.ticks==4,"game menu pauses play")
	host.game.erase("game_menu")
	press(KEY_ENTER)
	arcade.run.ticks=Rules.LIMIT-1
	advance(1)
	check(host.request.ticks==Rules.LIMIT and arcade.phase=="loading","automatic bank on time limit")
	click("Back to games")
	click("Play",3)
	host.reply.call(true,{"ticket":"route","seed":77},200)
	press(KEY_1)
	var crypt=arcade.run
	var idle=Rules.create(3,77)
	idle.tick(1)
	for i in 37:idle.tick(0)
	check(idle.hp==idle.maximum() and idle.warnings.size()==1,"Warning before the first hit")
	for i in 500:idle.tick(0)
	check(idle.ended and idle.draft<0 and idle.enemies[0].kind==1,"A stationary hero cannot clear the patrol")
	for i in 400:
		if crypt.ended or crypt.draft>=0:break
		var cmd:=crypt_move(crypt,i,0)
		if cmd:arcade._command(cmd)
		advance(1)
	check(arcade.phase=="draft" and crypt.visited==1,"first patrol survived")
	if crypt.draft==crypt.LOOT:press(KEY_1)
	layout()
	var origin:int=crypt.cell
	var neighbor:int=crypt.cell+1
	var tile:Button=arcade.crypt.routes[1]
	check(arcade.field.is_visible_in_tree() and arcade.crypt.chart.is_visible_in_tree() and not tile.disabled,"Side map offered alongside the live room")
	var prior_size:=host.page.size
	host.surface.size=Vector2i(Phone.PANEL.y,Phone.PANEL.x)
	host.page.size=Vector2(host.surface.size)-Vector2(0,112)
	host.reflow()
	layout()
	var chart:Control=arcade.crypt.chart
	tap(chart.get_global_transform()*arcade.crypt._position(neighbor))
	advance(1)
	host.surface.size=Vector2i(prior_size)
	host.page.size=prior_size
	host.reflow()
	check(chart.get_global_rect().position.x>arcade.field.get_global_rect().end.x,"Map alongside landscape room")
	check(crypt.cell==origin and crypt.walking,"Direction starts a walk, not a teleport")
	for i in 120:
		if crypt.cell==neighbor:break
		advance(1)
	check(crypt.hero.x==64,"Enter through the opposite door")
	check(crypt.cell==neighbor and crypt.visited==2 and crypt.multiplier()==112,"step into a harder room")
	var steps:=0
	var prompts:={}
	while not crypt.ended and crypt.depth==1 and steps<Rules.LIMIT:
		if crypt.draft==crypt.MAP:prompts[crypt.MAP]=true
		if crypt.draft>=0:
			if not prompts.has(crypt.draft):
				layout()
				prompts[crypt.draft]=true
				var before:int=crypt.ticks
				press(KEY_I)
				advance(5)
				press(KEY_I)
				check(arcade.phase=="draft" and crypt.ticks==before,"inspect pack and resume the same choice")
			var cmd:=crypt_move(crypt,steps,0)
			arcade.crypt._choose(cmd)
		else:
			var cmd:=crypt_move(crypt,steps,0)
			if cmd:arcade._command(cmd)
			advance(1)
		steps+=1
	check(crypt.depth==2 and crypt.sealed and crypt.level>1 and crypt.area()==1,"defeat guardian and descend with gear")
	check(prompts.has_all([crypt.MAP,crypt.SKILL,crypt.MARKET,crypt.LOOT]) and crypt.gear.any(func(g):return g.quality>0) and crypt.skills.max()>0,"skill, map, trade and loot choices")
	layout()
	check_crypt_classes()
	check_equipment()
	arcade._menu()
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

# Prefer an adjacent passage on a shortest route to the chosen room.
func route(run,goal:int) -> int:
	var queue:=[goal]
	var seen:={goal:true}
	while queue:
		var here:int=queue.pop_front()
		for i in 20:
			if not run.rooms[i] or seen.has(i) or not run.adjacent(i,here):continue
			if run.rooms[i]==run.BOSS and run.sealed:continue
			if i==run.cell:
				var gate:Vector2i=run.DOORS[here-i]
				return 2+gate.x+600*gate.y
			seen[i]=true
			queue.append(i)
	return 0

func crypt_move(run,i:int,n:int) -> int:
	if run.draft==run.CLASS:return 1+n%3
	if run.draft==run.SPRING:return 1 if run.hp<=run.maximum()-12 else 2
	if run.draft==run.FORGE:return 1+n%3
	if run.draft==run.MAP:
		if run.walking:return 0
		if run.allows(1):return 1
		for kind in [run.CHEST,run.TRADER]:
			var goal:int=run.rooms.find(kind)
			if not run.seen.has(goal) and (n%2==0 or kind==run.CHEST):
				var step:=route(run,goal)
				if step:return step
		return route(run,run.rooms.find(run.WARDEN if run.sealed else run.BOSS))
	if run.draft==run.LOOT:return 1 if run.gear[run.pending.slot].quality<=run.pending.quality else 3
	if run.draft==run.MARKET:return 1 if run.allows(1) else 2 if run.allows(2) else 3
	if run.draft==run.SKILL:
		for skill in [4,0,2,1,7,5,3,6]:
			if skill in run.options:return run.options.find(skill)+1
		return 1
	if run.tonics and run.hp<=run.maximum()-12:return run.POTION
	if run.cooldown<=0 and run.enemies.any(func(e):return run.hero.distance_squared_to(e.at)<132*132):return 1
	if i%12==0:
		var theta:=i*.037+n*.36
		return 2+roundi(300+170*cos(theta))+600*roundi(180+117*sin(theta))
	return 0

func traces() -> void:
	var kiln=Rules.create(1,77)
	for i in 6:kiln.tick(4)
	check(kiln.points==0 and kiln.draft>=0,"level without a clear gives zero points")
	var tide=Rules.create(2,77)
	tide.pegs=[Vector2i(300,50),Vector2i(215,70)] as Array[Vector2i]
	tide.orange={Vector2i(300,50):true}
	tide.tick(15)
	check(tide.orange.is_empty() and tide.age and tide.draft<0,"last orange does not stop a live ball")
	while tide.age:tide.tick(0)
	check(tide.draft>=0 and tide.level==2 and tide.orange.size()==4,"level ends after the ball")
	var kite=Rules.create(0,47)
	for i in 40:
		kite.towers[0]=Vector2i(108,180)
		kite.y=180
		kite.dy=0
		kite.tick(0)
		check((kite.draft>=0)==(i==39),"40 gates at level one")
	check(kite.options.size()==3 and kite.options[0]!=kite.options[1] and kite.options[0]!=kite.options[2] and kite.options[1]!=kite.options[2],"unique perks")
	var results:=[]
	var start:=Time.get_ticks_usec()
	var total:=0
	for mode in 4:
		var best:=1
		for n in 12:
			var initial:=2147483646-n*135781912
			var run=Rules.create(mode,initial)
			for i in Rules.LIMIT:
				var action:=0
				if mode==3:action=crypt_move(run,i,n)
				elif run.draft>=0:action=1+(n+i)%3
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
							if n%2 and i==0:action|=4
						1:action=4 if i%6==0 else [1,2,3][(i+n+floori(i/6.))%3]
						2:
							if not run.age:action=(n+i)%29+1
				run.tick(action)
				if run.ended:break
			best=maxi(best,run.level)
			check((run.level>1 or mode==2) and (run.points>0 or mode==1) and run.ended,"seeded run "+str([mode,n]))
			total+=run.ticks
			results.append([mode,initial,run.ticks,run.tape,run.points,run.level])
		check(best>=3,"seeded progression through multiple levels "+str(mode))
	print("Phone arcade   ",total," local ticks   ",Time.get_ticks_usec()-start," microseconds")
	var path:=OS.get_environment("RRO_ARCADE_TRACES")
	if path:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(results))
		file.close()
