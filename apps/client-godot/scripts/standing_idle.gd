extends RefCounted
## Standing gestures in the wardrobe skeleton's model space (+Z forward).
## Only the host or the queue decides where to stand and who to talk to.
const Props=preload("res://scripts/service_props.gd")
static var phone_mesh:ArrayMesh

static func _phone(g:Dictionary) -> MeshInstance3D:
	if g.has("phone"):return g.phone
	if not phone_mesh:
		var art:=Props.new()
		art._start()
		art._part("box",Vector3.ZERO,Vector3(.049,.092,.008),"102134")
		art._part("box",Vector3(0,0,.006),Vector3(.047,.09,.004),"376775")
		art._part("disk",Vector3(-.029,.07,.011),Vector3(.011,.002,.011),"101e2e",Vector3(PI*.5,0,0))
		art._part("box",Vector3(0,0,-.008),Vector3(.043,.081,.001),"83d4e7")
		art._part("box",Vector3(.008,.038,-.009),Vector3(.028,.012,.001),"fff7e5")
		art._part("box",Vector3(-.013,.007,-.009),Vector3(.023,.012,.001),"257985")
		art._part("box",Vector3(0,-.07,-.009),Vector3(.016,.002,.001),"fff7e5")
		phone_mesh=art._finish("phone")
	var phone:=MeshInstance3D.new()
	phone.name="Phone"
	phone.mesh=phone_mesh
	phone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	phone.hide()
	g.actor.add_child(phone)
	g.phone=phone
	return phone

static func clear(g:Dictionary) -> void:
	if g.has("phone") and g.phone.visible:
		g.phone.hide()
		g.actor.hold(0.)

static func _beat(t:float,start:float,peak:float,release:float,end:float) -> float:
	return smoothstep(start,peak,t)*(1.-smoothstep(release,end,t))

static func _hand(actor,s:float,at:Vector3,tip:Vector3,lift:float) -> void:
	var home:=Vector3(.312,.757,.046) if s>0. else Vector3(-.307,.74,.131)
	var p:=home.lerp(at,lift)
	# Let the wrist swing clear of the hip and apron as the elbow folds.
	p.z+=.105*sin(PI*lift)
	var direction:=Vector3(0,-1,.22).lerp(tip.normalized(),lift)
	actor.grip("_L" if s>0. else "_R",p,direction)

static func _read(g:Dictionary,t:float,left:float,arrival:float) -> void:
	var lift:=smoothstep(.12,.85,arrival)*smoothstep(.12,.8,left)
	var tap:=_beat(fmod(t,1.88),.14,.34,.4,.61)
	var scroll:=_beat(fmod(t,1.88),.69,.91,1.24,1.52)
	var center:=Vector3(.053+.013*sin(t*2.4),1.27+.019*sin(t*2.9),.429+.011*sin(t*1.8))
	var angle:=Basis(Vector3.RIGHT,.59+.039*sin(t*2.3))*Basis(Vector3.UP,.13)
	var contact:=center+angle*Vector3(.047,-.037,.015)
	_hand(g.actor,1.,contact,Vector3(-.53,.82,.24),lift)
	_hand(g.actor,-1.,center+angle*Vector3(-.083+.026*tap,-.066+.05*scroll,-.084+.025*(tap+scroll)),
		Vector3(.85,.27,.52),smoothstep(.32,1.,arrival)*smoothstep(.24,.95,left))
	if lift<.025:
		clear(g)
		return
	var phone:=_phone(g)
	if not phone.visible:
		phone.show()
		g.actor.hold(.34)
	# Follow the solved palm even during the pickup, including the wrist arc.
	var wrist:Transform3D=g.actor.rig.get_bone_global_pose(g.actor.bind.Hand_L[0])
	var palm:Vector3=wrist.origin+wrist.basis*g.actor.rests.Hand_L.basis.inverse()*(Vector3(.312,.757,.046)-g.actor.rests.Hand_L.origin)
	phone.basis=Basis(Vector3.RIGHT,1.4).slerp(angle,lift)
	phone.position=palm-phone.basis*Vector3(.047,-.037,.015)

static func pose(g:Dictionary,intent:String,elapsed:float,variant:int=0,remaining:float=INF,settled:float=INF) -> void:
	var actor=g.actor
	var t:=maxf(0.,elapsed)
	var side:=1. if (variant & 2)==0 else -1.
	var phase:=float(variant%57)*.61
	# Local interpolation can finish after the server's conversation starts.
	# Fade in from the last footfall without shifting either speaker's beat.
	var arrival:=minf(t,settled)
	var strength:=smoothstep(0.,.52,arrival)*smoothstep(0.,.46,remaining)
	var breath:=sin(t*2.2+phase)
	var sway:=sin(phase+t*1.18+.47*sin(t*.72))
	var shift:=sway*.028
	var chest:=Vector3(.018+.016*breath,sway*.085,-sway*.047)
	var head:=Vector3(.032*breath,sway*.13,sway*.034)
	if intent!="phone":clear(g)
	# Preserve the asymmetric foot positions while the pelvis changes support.
	actor.pose(0,0.)
	if intent=="lean":shift=side*(.061+.006*breath)
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],actor.rests.Pelvis.origin+Vector3(shift,-.18*absf(shift),0.)*strength)
	actor.leg("_L",1.,0.,0.)
	actor.leg("_R",-1.,0.,0.)
	var beat:=fposmod(t,2.55)
	var speaking:=intent=="coach" or int(t/2.55)%2==variant%2
	var scan:=sin(phase+t*1.9)
	match intent:
		"phone":
			chest+=Vector3(.105,.053,0.)
			head=Vector3(.57+.04*breath,.092+.029*scan,-.06)
		"chat","coach":
			var nod:=_beat(beat,1.08,1.3,1.32,1.53)+.57*_beat(beat,1.5,1.68,1.7,1.94)
			chest.x+=.06*nod
			if speaking:
				chest.y+=.17*side*_beat(beat,.16,.78,1.,1.82)
				head=Vector3(.07*breath,.23*side*_beat(beat,.38,.64,.79,1.13),-.081*side)
			else:
				head=Vector3(.19*nod-.045,.055*sway,.116*side)
		"prep","check","wash":
			chest+=Vector3(.17+.03*scan,.084*scan,0.)
			head=Vector3(.56+.063*breath,.25*scan,.048*side)
			if intent=="check":
				var up:=_beat(fmod(t,4.2),2.43,2.87,3.58,4.2)
				head.x-=.52*up
				head.y+=.45*up*side
				chest.x-=.11*up
		"lean":
			chest+=Vector3(.045,.21*side,-.134*side)
			head.y+=.38*sin(phase+t*.86)
			head.z+=.097*side
		_:
			var glance:=_beat(fmod(t,5.73),.56,.94,1.81,2.37)-.68*_beat(fmod(t,5.73),2.53,3.,3.6,4.24)
			head.y+=.53*side*glance
			chest.y+=.18*side*glance
	actor.orient("Spine",Basis.from_euler(chest*strength))
	actor.orient("Head",Basis.from_euler(head*strength))
	match intent:
		"phone":_read(g,t,remaining,arrival)
		"chat","coach":
			# A broad opening, follow-through, then a smaller two-hand accent.
			# The other person nods on that beat and takes the next turn.
			var open:=_beat(beat,.04,.54,1.64,2.49) if speaking else 0.
			var accent:=_beat(beat,1.02,1.29,1.4,1.95) if speaking else 0.
			_hand(actor,side,Vector3(side*(.24+.117*scan),1.157+.122*accent+.068*breath,.394+.047*scan),Vector3(-side*.41,.32,.82),strength*open)
			_hand(actor,-side,Vector3(-side*.126,1.095+.053*breath,.36),Vector3(.41*side,.23,.68),strength*(.87*accent+.1*open))
		"prep","check","wash":
			var y:=float(g.get("work_height",1.12))
			var motion:=t*7.+phase
			if intent=="wash":
				for sign_x in [-1.,1.]:
					_hand(actor,sign_x,Vector3(sign_x*.046,y+.027*sin(motion)*sign_x,.42+.043*cos(motion)*sign_x),Vector3(-.34*sign_x,.06,.91),strength)
			else:
				var reach:=1. if intent=="prep" else _beat(fmod(t,4.2),0.,.66,1.82,2.68)
				_hand(actor,side,Vector3(side*(.114+.065*scan),y+.046*(1.+sin(motion)),.476+.065*cos(motion*.53)),Vector3(-side*.51,-.11,.9),strength*reach)
				_hand(actor,-side,Vector3(-side*.141,y+.015*breath,.473+.04*scan),Vector3(.35*side,-.13,.94),strength*(1. if intent=="prep" else .32*reach))
		"lean":
			_hand(actor,side,Vector3(side*.203,1.006,.104),Vector3(-side*.47,-.81,.29),strength)
		_:
			_hand(actor,side,Vector3(side*.162,.98,.195),Vector3(-side*.61,-.27,.37),strength*_beat(fmod(t,5.73),1.48,2.07,3.51,4.13))
