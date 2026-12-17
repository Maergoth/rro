extends "res://scripts/service_props.gd"
## A complete opaque bath wrap replaces everyday clothes. No uncovered chest
## or pelvis geometry exists. The bars are a sight gag, never the only cover.
const COTTON:="f6edda"
const PIPING:="1c7178"
var bars:Array[Node3D]=[]
var model
var water:=false
var time:=0.

func build_wrap(tone:String,broad:bool) -> ArrayMesh:
	_start()
	var rings:=[Vector3(.495,.251,.184),Vector3(.507,.257,.191),Vector3(.54,.256,.189),
		Vector3(.552,.254,.186),Vector3(.565,.254,.186),Vector3(.594,.251,.182),
		Vector3(.925,.222,.16),Vector3(1.048,.193,.143),Vector3(1.255,.218,.177),
		Vector3(1.355,.217,.168),Vector3(1.372,.219,.17),Vector3(1.39,.216,.164)]
	const N:=40
	var rows:Array=[]
	for ring:Vector3 in rings:
		var points:=PackedVector3Array()
		for i in N:
			var a:=TAU*i/float(N)
			var ripple:=(1.-smoothstep(.49,1.03,ring.x))*(.008*cos(9.*a)+.004*sin(13.*a))
			var overlap:=.01*smoothstep(.32,.5,a)*(1.-smoothstep(.5,.54,a))
			points.append(Vector3((ring.y+ripple+overlap+(.019 if broad else 0.))*sin(a),
				ring.x+.012*sin(a)*smoothstep(1.,1.39,ring.x),.01+(ring.z+ripple+overlap)*cos(a)))
		rows.append(points)
	# Taper, pleats and the woven lower stripe are one opaque two-sided shell.
	for j in rows.size()-1:
		surface.set_color(Color(PIPING if j in [2,4,9] else "d6cebb" if j==0 else COTTON))
		for i in N:
			var k:=(i+1)%N
			var a:Vector3=rows[j][i]
			var b:Vector3=rows[j+1][i]
			var c:Vector3=rows[j][k]
			var d:Vector3=rows[j+1][k]
			surface.set_normal((c-a).cross(b-a).normalized())
			for p in [a,b,c,c,b,d]:surface.add_vertex(p)
	# Cover the base from below too, including in a reflected or clipped view.
	surface.set_color(Color("c6b8a0"))
	surface.set_normal(Vector3.DOWN)
	for i in N:
		for p in [Vector3(0,.495,0),rows[0][i],rows[0][(i+1)%N]]:surface.add_vertex(p)
	for s in [-1.,1.]:
		var x:float=.108*s
		_part("bowl",Vector3(x,.305,.0),Vector3(.063,.243,.067),tone)
		_part("ball",Vector3(x,.379,-.006),Vector3(.067,.157,.069),tone)
		_part("ball",Vector3(x,.054,.049),Vector3(.069,.05,.131),tone)
		_part("ball",Vector3(x,.076,.0),Vector3(.046,.064,.05),tone)
		for digit in 5:
			var r:=.021-.0018*digit
			_part("ball",Vector3(x+s*(.024*digit-.046),.029,.162-.006*digit),Vector3(r,.022,.032-.002*digit),tone)
	_part("ball",Vector3(.135,1.297,.163),Vector3(.068,.074,.047),COTTON)
	_part("bowl",Vector3(.143,1.225,.167),Vector3(.051,.064,.024),COTTON,Vector3(.11,0,-.12))
	var bath_wrap:=_finish("wrap")
	var mat:=bath_wrap.surface_get_material(0) as StandardMaterial3D
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1.
	return bath_wrap

func begin(room,actor,profile:Dictionary,shower:bool) -> void:
	model=actor
	water=shower
	var look:Dictionary=room.appearance.account(profile.merged({"accessories":[]},true))
	var tone:String=room.appearance.SKIN[int(look.tone)]
	look.merge({"top":0,"legs":0,"shoes":0,"apron":2,"primary":tone,"secondary":tone},true)
	var outfit:PackedStringArray=room.wardrobe.outfit(look)
	for layer in ["slacks","slacks_upper","slacks_belt","derby"]:outfit.remove_at(outfit.find(layer))
	actor.equip(outfit)
	actor.style(look)
	room.renderer.contours.clear()
	var towel:=MeshInstance3D.new()
	towel.mesh=build_wrap(tone,look.broad)
	actor.add_child(towel)
	for y in [1.273,.883]:
		var band:=MeshInstance3D.new()
		var panel:=QuadMesh.new()
		panel.size=Vector2(.655,.157)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("090b10")
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		panel.material=mat
		band.mesh=panel
		band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		actor.add_child(band)
		band.position.y=y
		var caption:=Label3D.new()
		caption.text="[CENSORED]"
		caption.font=preload("res://scripts/atlas_ui.gd").font(800)
		caption.pixel_size=.0017
		caption.font_size=52
		caption.outline_size=0
		band.add_child(caption)
		bars.append(band)

func animate(camera:Camera3D,dt:float) -> void:
	time+=dt
	model.pose(0,0.,1.,sin(time*3.))
	var wave:=sin(time*5.9)
	model.swing_joint("Spine",Basis(Vector3.UP,.06*wave))
	model.swing_joint("Head",Basis(Vector3.RIGHT,.1+.068*sin(time*4.1)))
	for s in [-1.,1.]:
		var target:=Vector3(.105*s,1.18+s*.123*wave,.224)
		var tangent:=Vector3(-s,.2,.12)
		if water:
			target=Vector3(.136*s,1.65+s*.045*wave,.105+.052*cos(time*6.7))
			tangent=Vector3(-s,.86,-.34)
		model.grip("_R" if s<0 else "_L",target,tangent)
	for i in bars.size():
		var anchor:Node3D=bars[i]
		var center:=Vector3(0,1.273 if i==0 else .883,.01)
		var eye:Vector3=model.to_local(camera.global_position)
		var offset:Vector3=eye-center
		# Preserve the projected width even when the viewer walks right up.
		# Depth testing still hides the bar behind walls and other bystanders.
		var depth:=maxf(.01,offset.length())
		var shift:=minf(.39,depth*.78)
		var toward:=offset/depth
		if camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
			toward=(model.global_basis.inverse()*camera.global_basis.z).normalized()
			depth=INF
		anchor.position=center+toward*shift
		anchor.scale=Vector3.ONE*(1.-shift/depth)
		anchor.get_child(0).position=toward*.008
		anchor.get_child(0).basis=model.global_basis.orthonormalized().inverse()*camera.global_basis.orthonormalized()
