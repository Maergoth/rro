extends RefCounted
## Supplier models use metres. Only the fixed millwork and sign are local.
const TILE=Color("d8e9ea")
const INK=Color("193b52")
const TEAL=Color("207b7a")
const BRASS=Color("e4af60")
const FOAM=Color("e9f6f5")

static func block(parent:Node3D,p:Vector3,span:Vector3,tint:Color) -> void:
	var box:=BoxMesh.new()
	box.size=span
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=.76
	box.material=mat
	var part:=MeshInstance3D.new()
	parent.add_child(part)
	part.mesh=box
	part.position=p

static func sign_at(parent:Node3D,p:Vector3,word:String,tint:Color,span:float) -> void:
	block(parent,p,Vector3(.04,.204,span),tint)
	for side in [-1,1]:
		var nameplate:=Label3D.new()
		parent.add_child(nameplate)
		nameplate.text=word
		nameplate.rotation.y=side*PI*.5
		nameplate.position=p+Vector3(side*.026,0,0)
		nameplate.modulate=FOAM
		nameplate.font_size=64
		nameplate.outline_size=0
		nameplate.pixel_size=.0022
		nameplate.double_sided=false

static func place(view,layout:Dictionary) -> void:
	if not layout.get("restroom"):return
	var area:Dictionary=layout.restroom
	var shell:=Node3D.new()
	shell.name="Restroom"
	view.dressing.add_child(shell)
	shell.position=Vector3(area.x,0,area.y)*.5
	# Shallow supply cupboard backing; leave its working face and floor
	# available for the carried mop and bucket.
	var hook:=Vector3(layout.janitorDock.x,0,layout.janitorDock.y)*.5-shell.position
	block(shell,hook+Vector3(-.413,.59,0),Vector3(.08,1.18,.94),TEAL)
	block(shell,hook+Vector3(-.39,1.18,0),Vector3(.145,.045,.97),BRASS)
	block(shell,hook+Vector3(-.35,.08,0),Vector3(.18,.16,.92),INK)
	sign_at(shell,hook+Vector3(-.357,.99,0),"SUPPLIES",INK,.84)
	# Behind the plumbing, a tile splashback supports the mirror. The
	# narrow trim keeps the back low and the front fully open in cutaway.
	block(shell,Vector3(1.927,.958,1.49),Vector3(.049,1.88,.94),TILE)
	block(shell,Vector3(1.927,1.903,1.49),Vector3(.072,.03,.96),TEAL)
	var mirror:Node3D=view.mounted_art(shell,"wall-mirror-10",Vector3(1.856,1.1,1.49))
	mirror.rotation.y=-PI*.5
	mirror.scale=Vector3.ONE*.9
	block(shell,Vector3(1.63,.326,1.49),Vector3(.51,.65,.82),TEAL)
	block(shell,Vector3(1.615,.648,1.49),Vector3(.57,.058,.87),FOAM)
	for side in [-1,1]:
		block(shell,Vector3(1.366,.33,1.49+.193*side),Vector3(.026,.54,.364),Color("3b9890"))
		block(shell,Vector3(1.341,.47,1.49+.081*side),Vector3(.044,.031,.066),BRASS)
	var sink:Node3D=view.mounted_art(shell,"vanity-basin-10",Vector3(1.636,.66,1.49))
	sink.name="HandSink"
	sink.rotation.y=-PI*.5
	sink.scale=Vector3(1.,.67,1.)
	var soap:Node3D=view.mounted_art(shell,"hand-soap-pump-10",Vector3(1.735,.678,1.836))
	soap.scale=Vector3.ONE*.72
	var wc:Node3D=view.mounted_art(shell,"toilet-11",Vector3(1.54,.016,.493))
	wc.name="Toilet"
	wc.rotation.y=-PI*.5
	view.mounted_art(shell,"toilet-paper-10",Vector3(1.304,.68,.107))
	block(shell,Vector3(1.304,.663,.073),Vector3(.19,.023,.09),INK)
	sign_at(shell,Vector3(-.065,2.466,1.),"WC",TEAL,.44)
