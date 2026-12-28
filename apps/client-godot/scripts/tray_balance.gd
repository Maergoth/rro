extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Arrange the real servings above the worker's hand. Only the center of
## gravity and the grabbed item's footprint are drawn in screen space.
const UI=preload("res://scripts/atlas_ui.gd")
const Trays=preload("res://scripts/carried_tray.gd")
const Props=preload("res://scripts/service_props.gd")
const CENTER:=Vector2(540,252)
const DURATION:=.34
const INK:=Color("112d39ec")
const MINT:=Color("77f1c0")
const AMBER:=Color("ffbe5b")
const BAD:=Color("ff7451")
const FOV:=34.
signal played(inputs:Array)
var instruction:="Drag the plates and glasses to balance the tray."
var activity
var room
var view
var home:={}
var lens:Camera3D
var source:Transform3D
var target:Transform3D
var elapsed:=0.
var tray:MeshInstance3D
var grip:MeshInstance3D
var balance:Dictionary
var positions:Array[Vector2]=[]
var items:Array=[]
var pieces:={}
var r:float=Trays.BIG
var held:=-1
var previous:=Vector2.ZERO
var offset:=Vector2.ZERO
var hover:=-1
var concealed:Array[Node3D]=[]
var carry:Button
var cancel:Button
var caption:Label
var hint:Label
var submitted:=false
var bare:=false

static func available(host,t:Dictionary) -> bool:
	if t.get("challengeKind")!="tray" or int(t.get("phaseIndex",0))!=0:return false
	var c:Dictionary=t.get("context",{})
	if c.get("drinkCarried") or c.get("practice") or c.get("guestChallenge"):return false
	if not host.latest_snapshot.get("layout",{}).get("walkToWork"):return false
	var floor_view=host.current_floor.get("iso") if is_instance_valid(host.current_floor) else null
	return is_instance_valid(floor_view) and is_instance_valid(floor_view.lens) and floor_view.lens.is_inside_tree()

func setup(challenge:Dictionary,_phase:int) -> void:
	var game=activity.game
	room=game.current_floor
	view=room.iso
	lens=view.lens
	balance=challenge.balance
	items=challenge.parts
	var row:Dictionary=activity.last_seen.context.duplicate()
	var ctx:Dictionary=row.duplicate()
	var worker:Dictionary={}
	for person in game.latest_snapshot.get("presences",[]):
		if person.characterId==room.local_id:
			worker=person
			break
	ctx.traySize=worker.get("traySize",ctx.get("traySize",""))
	if not ctx.traySize and items.size()==1:
		# A single glass or plate can be taken in one hand with no balancing.
		bare=true
		positions.append(CENTER)
		call_deferred("_carry")
		return
	r=Trays.radius_for(ctx.traySize)
	for order in game.latest_snapshot.get("pass",[]):
		if order.taskId==activity.last_seen.id:
			row=order
			break
	var drinks:=[]
	var glasses:Array=ctx.get("drinks",[])
	for part in items:
		if part.kind!="drink":continue
		var fallback:Dictionary=glasses[0] if glasses else challenge.recipe.get("drinkArt",{"id":ctx.get("drinkId","water")})
		drinks.append(part.get("drinkArt",fallback))
	ctx.drinks=drinks
	ctx.includeDrink=not drinks.is_empty()
	ctx.drinkOnly=drinks.size()==items.size()
	if not ctx.drinkOnly and items.any(func(part):return part.has("index")):
		ctx.balanceItems=items
		for code in challenge.sequence:positions.append(Vector2(int(code)%1024,int(code)>>10))
	_stage()
	if ctx.drinkOnly:
		ctx.trayCup=balance.radii[0]
		_keep_prior(game.latest_snapshot)
	ctx.trayPositions=_inputs()
	tray=view.serving_trays.make_load(view.room,row,ctx)
	tray.name="BalancingTray"
	for item in tray.get_children():pieces[item.get_meta("index")]=item
	_hand(worker)
	home={"pose":lens.global_transform,"projection":lens.projection,"aspect":lens.keep_aspect,"near":lens.near,"fov":lens.fov}
	room.set_meta("overhead_grill",true)
	var right:=lens.global_basis.x.slide(Vector3.UP).normalized()
	var back:=right.cross(Vector3.UP)
	var basis:=Basis(right,Vector3.UP,back)
	var center:=lens.global_position-Vector3.UP*.255-back*.12
	tray.global_transform=Transform3D(basis,center)
	source=lens.global_transform
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	_frame()
	_clear_view()
	caption=UI.text(self,Rect2(480,32,640,44),"",20,MINT,770,HORIZONTAL_ALIGNMENT_CENTER)
	caption.add_theme_stylebox_override("normal",UI.box(INK,Color.TRANSPARENT,20))
	hint=UI.text(self,Rect2(524,810,552,52),"",18,Color.WHITE,700,HORIZONTAL_ALIGNMENT_CENTER)
	hint.add_theme_stylebox_override("normal",UI.box(INK,Color.TRANSPARENT,23))
	cancel=UI.button(self,Rect2(328,810,175,52),"Put back   Esc",activity.return_ticket,17)
	UI.skin(cancel,INK,INK,Color("255069"),23)
	carry=UI.button(self,Rect2(1097,810,175,52),"Carry   E",_carry,18)
	UI.skin(carry,Color("007468"),Color("007468"),Color("009989"),23)
	carry.disabled=true
	_feedback()

func _hand(worker:Dictionary) -> void:
	var props:=Props.new()
	var skin:=Color.from_string(str(worker.get("skinTone","")),Color("c78860"))
	var dye:=skin.to_html(false)
	var cloth:=Color.from_string(str(worker.get("primaryColor","")),Color("30646c"))
	props._start()
	props._part("ball",Vector3(-.046,-.057,.158),Vector3(.043,.038,.111),cloth.to_html(false),Vector3(.19,-.24,0))
	props._part("ball",Vector3(-.029,-.039,.086),Vector3(.044,.034,.04),cloth.lightened(.15).to_html(false))
	props._part("ball",Vector3(-.012,-.022,.045),Vector3(.039,.022,.066),dye,Vector3(.13,-.31,0))
	for i in 4:
		props._part("ball",Vector3(.02,-.02,.004+i*.016),Vector3(.042,.011,.01),skin.darkened(.12).to_html(false),Vector3(0,-.12,.02))
	props._part("ball",Vector3(-.02,.002,.025),Vector3(.016,.023,.032),dye,Vector3(.51,0,.33))
	props._part("ball",Vector3(-.004,.019,.009),Vector3(.025,.011,.013),dye,Vector3(0,.6,.15))
	props._part("ball",Vector3(.006,.029,.003),Vector3(.009,.0015,.007),skin.lerp(Color("ffe0c9"),.4).to_html(false),Vector3(0,.6,.15))
	grip=MeshInstance3D.new()
	grip.mesh=props._finish("grip")
	grip.material_override=Props.hand_material()
	tray.add_child(grip)
	grip.position=Vector3(-r*.95,0,r*.25)

# A compact but uneven starting load. Place the incoming glasses first and
# include any earlier orders in the same weight calculation and submission.
func _stage() -> void:
	if positions.is_empty():_space_ticket()
	var shift:=45.
	for i in positions.size():
		var delta:=positions[i]-CENTER
		var end:=float(balance.radius)-float(balance.radii[i])-1.
		shift=minf(shift,sqrt(maxf(0.,end*end-delta.y*delta.y))-delta.x)
	for i in positions.size():positions[i]=(positions[i]+Vector2.RIGHT*shift).round()

func _space_ticket() -> void:
	var plates:=items.filter(func(p):return p.kind=="plate").size()
	if plates:
		var back:=28. if items.size()>plates else 0.
		for i in plates:
			positions.append(CENTER+Vector2(-72. if i==0 and plates==2 else 72. if plates==2 else 0.,back))
		if items.size()>plates:positions.append(CENTER+Vector2(0,back-116.))
	else:
		var count:=items.size()
		var cols:=ceili(sqrt(count))
		var rows:=ceili(float(count)/cols)
		var step:=float(balance.radii[0])*2.+3.
		for i in count:
			var line:=floori(float(i)/cols)
			var width:=mini(cols,count-line*cols)
			positions.append(CENTER+Vector2(i%cols-(width-1)*.5,line-(rows-1)*.5)*step)

# When filling a second ticket, leave earlier drinks where the player put
# them. If that would block a full round, respace the load together.
func _keep_prior(data:Dictionary) -> void:
	var ctx:Dictionary=view.serving_trays.loads(data).get(room.local_id,{}).get("ctx",{})
	if not ctx.get("drinkOnly"):return
	var saved:Array=ctx.get("trayPositions",[])
	var earlier:Array[Vector2]=[]
	for i in saved.size():
		if ctx.handedOut[i]:continue
		if not saved[i]:return
		earlier.append(Vector2(int(saved[i])%1024,int(saved[i])>>10))
	var count:=earlier.size()
	var incoming:=items.size()-count
	if incoming<1 or earlier.is_empty():return
	var grid:=positions.duplicate()
	positions=earlier
	for i in earlier.size():
		if not _valid(i):
			positions=grid
			return
	for i in incoming:
		positions.append(grid[i])
		var slot:=positions.size()-1
		for k in 96:
			if _valid(slot):break
			var ring:=floori(float(k)/24.)
			positions[slot]=(CENTER+Vector2.from_angle(TAU*k/24.+ring*.14)*(float(balance.radius)-float(balance.radii[slot])-ring*41.)).round()
		if not _valid(slot):
			positions=grid
			return
	positions=positions.slice(count)+positions.slice(0,count)

func _inputs() -> Array:
	var result:=[]
	for point in positions:result.append(roundi(point.y)*1024+roundi(point.x))
	return result

func _frame() -> void:
	var pixels:=Vector2(view.viewport_3d.size).max(Vector2.ONE)
	var span:float=r*3.3*maxf(1.,pixels.y/pixels.x)
	var right:=tray.global_basis.x
	var above:float=span/(2.*tan(deg_to_rad(FOV*.5)))
	target=Transform3D(Basis(right,Vector3.UP.cross(right),Vector3.UP),tray.global_position+Vector3.UP*above)

func _hide(node:Node3D) -> void:
	if not is_instance_valid(node) or not node.visible:return
	if not concealed.has(node):concealed.append(node)
	node.hide()

func _clear_view() -> void:
	# A snapshot can replace the carried mesh during the camera move.
	var worker:Dictionary=view.actors.get(room.local_id,{})
	_hide(worker.get("serving"))
	_hide(worker.get("actor"))
	preload("res://scripts/grill_camera.gd").clear_overhead(view,tray.global_position,_hide)

func _process(delta:float) -> void:
	if not home:return
	if not is_instance_valid(tray) or not is_instance_valid(lens) or not is_instance_valid(room):
		finish()
		if is_instance_valid(activity):activity.close()
		return
	_clear_view()
	_frame()
	var just_settled:=elapsed<DURATION
	elapsed=minf(DURATION,elapsed+delta)
	var t:=smoothstep(0.,DURATION,elapsed)
	lens.fov=lerpf(home.fov,FOV,t)
	lens.near=lerpf(.035,maxf(.035,target.origin.y-tray.global_position.y-.38),t*t*t)
	lens.global_transform=source.interpolate_with(target,t) if elapsed<DURATION else target
	if just_settled and elapsed>=DURATION:_feedback()
	if is_instance_valid(view.renderer) and is_instance_valid(view.sunlight):
		view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)
	queue_redraw()

func _screen(point:Vector2,height:=0.) -> Vector2:
	var world:=tray.to_global(Trays.on_tray(point,r)+Vector3.UP*height)
	return get_global_transform_with_canvas().affine_inverse()*view.get_global_transform_with_canvas()*view.project_to_floor(world)

func _plane(point:Vector2) -> Vector2:
	var origin:=_screen(CENTER)
	var span:=Vector2(_screen(CENTER+Vector2(176.,0)).x-origin.x,_screen(CENTER+Vector2(0,176.)).y-origin.y)
	return CENTER+(point-origin)*176./span

func _pick(mouse:Vector2) -> int:
	var best:=-1
	var closest:=INF
	for i in pieces:
		var item:MeshInstance3D=pieces[i]
		var top:=item.mesh.get_aabb().end.y*item.scale.y
		var foot:=_screen(positions[i])
		var tip:=_screen(positions[i],top)
		var distance:=mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse,foot,tip))
		var radius:=foot.distance_to(_screen(positions[i]+Vector2.RIGHT*float(balance.radii[i])))
		if distance<radius and distance<closest:
			closest=distance
			best=i
	return best

func _valid(i:int) -> bool:
	if positions[i].distance_to(CENTER)>float(balance.radius)-float(balance.radii[i])+1.:return false
	for j in positions.size():
		if j!=i and positions[i].distance_to(positions[j])<float(balance.radii[i]+balance.radii[j])-1.:return false
	return true

func _mass() -> Vector2:
	var sum:=Vector2.ZERO
	var weight:=0.
	for i in positions.size():
		var w:=float(balance.weights[i])
		sum+=positions[i]*w
		weight+=w
	return sum/weight

func _accuracy() -> int:
	return roundi(100.*(1.-_mass().distance_to(CENTER)/float(balance.radius)))

func _feedback() -> void:
	var steady:=_accuracy()>=90
	var valid:=held<0 or _valid(held)
	caption.text="Steady   ·   %d%% balance"%_accuracy() if steady else "Spill risk   ·   %d%% balance"%_accuracy()
	if not valid:caption.text="Find an open spot inside the rim"
	caption.add_theme_color_override("font_color",BAD if not valid else MINT if steady else AMBER)
	hint.text="Drag to bring the weight dot inside the ring."
	if held>=0 or hover>=0:
		var i:=held if held>=0 else hover
		hint.text=str(items[i].label)+"   ·   Weight "+str(balance.weights[i])
	elif not steady and balance.get("dirty",0)>0:hint.text="Slippery tray   ·   Shift the load toward the center."
	carry.disabled=elapsed<DURATION or held>=0 or submitted
	carry.text="Carrying…" if submitted else "Carry   E" if steady else "Risk it   E"

func _drag(mouse:Vector2) -> void:
	var delta:=_plane(mouse)+offset-CENTER
	var safe_radius:=float(balance.radius)-float(balance.radii[held])
	positions[held]=(CENTER+delta.limit_length(safe_radius)).round()
	pieces[held].position=Trays.on_tray(positions[held],r)+Vector3.UP*.045
	_feedback()

func _drop(undo:=false) -> void:
	if held<0:return
	if undo or not _valid(held):positions[held]=previous
	pieces[held].position=Trays.on_tray(positions[held],r)
	held=-1
	_feedback()

func _gui_input(event:InputEvent) -> void:
	if not home or submitted or elapsed<DURATION:return
	if event is InputEventMouseMotion:
		if held>=0:_drag(event.position)
		else:
			hover=_pick(event.position)
			mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if hover>=0 else Control.CURSOR_ARROW
			_feedback()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and held<0:
			held=_pick(event.position)
			if held<0:return
			previous=positions[held]
			offset=previous-_plane(event.position)
			_drag(event.position)
		elif held>=0:
			if (_plane(event.position)-CENTER).length()>float(balance.radius)+24.:_drop(true)
			else:
				_drag(event.position)
				_drop()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		_drop(true)
		accept_event()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and held>=0:_drop(true)

func _unhandled_key_input(event:InputEvent) -> void:
	if not home or submitted or not event is InputEventKey or not event.pressed or event.echo:return
	if Bindings.code(event) in [KEY_E,KEY_ENTER,KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_carry()
	elif event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		activity.return_ticket()

func _carry() -> void:
	if submitted or not is_inside_tree() or not is_instance_valid(activity) or activity.finished:return
	if not bare and (not home or elapsed<DURATION or held>=0):return
	for i in positions.size():
		if not _valid(i):return
	submitted=true
	if not bare:
		cancel.disabled=true
		_feedback()
	played.emit(_inputs())

func _draw() -> void:
	if not home or elapsed<DURATION or not is_instance_valid(tray):return
	var center:=_screen(CENTER)
	var px:=center.distance_to(_screen(CENTER+Vector2.RIGHT*176.))/176.
	var safe:=float(balance.safe)*px
	var dot:=_screen(_mass())
	var color:=MINT if _accuracy()>=90 else AMBER
	draw_arc(center,safe,0,TAU,48,INK,6.,true)
	draw_arc(center,safe,0,TAU,48,MINT,2.,true)
	if center.distance_to(dot)>safe:draw_line(center,dot,color,2.,true)
	draw_circle(dot,9.,INK,true,-1.,true)
	draw_circle(dot,6.,color,true,-1.,true)
	if held>=0:
		var at:=_screen(positions[held])
		draw_arc(at,float(balance.radii[held])*px,0,TAU,48,MINT if _valid(held) else BAD,3.,true)

func finish() -> void:
	if not home:return
	for node in concealed:
		if is_instance_valid(node):node.show()
	concealed.clear()
	if is_instance_valid(tray):tray.free()
	if is_instance_valid(room):room.remove_meta("overhead_grill")
	if is_instance_valid(lens) and lens.is_inside_tree():
		lens.projection=home.projection
		lens.keep_aspect=home.aspect
		lens.near=home.near
		lens.fov=home.fov
		lens.global_transform=home.pose
		if is_instance_valid(view.renderer) and is_instance_valid(view.sunlight):
			view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)
	home.clear()

func _exit_tree() -> void:
	finish()
