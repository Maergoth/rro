extends Node3D
## Cached dial faces or a glass cluster. The digital gauge reveals a slice
## of one strip without rasterizing on speed/load changes. Artwork is in mm.
const UI=preload("res://scripts/atlas_ui.gd")
enum Style { CITY, CLASSIC, TRAIL, SPORT, ELECTRIC, TOURING }
const AXLE:=.103
const IDLE:=830.
const FORWARD_RATIOS:=[4.17,2.63,1.83,1.29,.97,.78]
const REVERSE_RATIO:=3.61
const INPUT_RPM_PER_MPS:=60.*4.22/(TAU*.30) # 4.22 final drive, 30 cm tire radius
const DIGITS:=[
	"M4 0Q0 0 0 6T4 12Q8 12 8 6T4 0Z",
	"M1 3L5 0V12M2 12H8",
	"M0 3Q1 0 4 0C9 0 9 4 6 6L0 12H8",
	"M0 0H8L3 5C10 4 10 12 4 12Q1 12 0 10",
	"M6 12V0L0 8H8",
	"M8 0H1L0 6C10 1 10 12 4 12Q1 12 0 10",
	"M7 1C2 -2 0 3 0 7C0 14 8 13 8 9C8 4 3 4 0 7",
	"M0 0H8L2 12",
	"M4 6C-1 6 -1 0 4 0S9 6 4 6C-2 6 -1 12 4 12S10 6 4 6Z",
	"M1 11C6 14 8 9 8 5C8 -2 0 -1 0 3C0 8 5 8 8 5"
]
static var faces:Dictionary={}
static var pointers:Dictionary={}
static var door_icon:Texture2D
static var shift_icon:Texture2D
static var energy_strip:Texture2D
static var energy_faces:Dictionary={}
var energy_panel:=Node3D.new()
var energy_bar:=Sprite3D.new()
var energy_label:=Label3D.new()
var last_percent:=-1
const DIPPED:=Color("57ee87")
const HIGH:=Color("5fa6ff")
static var headlamp_icons:Array[Texture2D]=[]
var beam_signal:=Sprite3D.new()
var beam_mode:=0
var style:=Style.CITY
var tier:=0
var sweep:=132.
var glow:="#86ced8"
var electric:=false
var motor_load:=0.
var shift_lamp:Sprite3D
var plate:=MeshInstance3D.new()
var paint:=StandardMaterial3D.new()
var tach:Sprite3D
var speedometer:Sprite3D
var meter:Sprite3D
var digital:=false
var door_warning:=Sprite3D.new()
var speed:=Label3D.new()
var gear:=Label3D.new()
var last_speed:=-1
var last_unit:=""
var engine_rpm:=IDLE
var throttle:=0.
var gear_index:=0
var previous_speed:=0.
var shift_lock:=0.

static func texture(svg:String) -> Texture2D:
	var img:=Image.new()
	if img.load_svg_from_string(svg+"</svg>")!=OK:return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func numerals(value:int,theta:float,ink:String) -> String:
	var digits:=str(value)
	var scale_factor:=.70 if digits.length()==3 else .90 if digits.length()==2 else 1.
	var x:=46.*sin(theta)-(digits.length()*11.-3.)*scale_factor*.5
	var y:=-46.*cos(theta)-6.*scale_factor
	var art:='<g fill="none" stroke="%s" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'%ink
	for digit in digits:
		art+='<path transform="translate(%.2f %.2f) scale(%.2f)" d="%s"/>'%[x,y,scale_factor,DIGITS[int(digit)]]
		x+=11.*scale_factor
	return art+"</g>"

func dial(left:bool,mph:bool) -> String:
	var art:='<g transform="translate(%d 0)">'%(-103 if left else 103)
	var rim:="url(#metal)" if tier>0 else "#4b5b65"
	var cream:=style==Style.CLASSIC
	var paper:="#302621" if cream else "#fff7e2"
	var legend:="#5c4631" if cream else glow
	var rpm:=left
	art+='<circle r="77" fill="#070e16"/><circle r="75" fill="%s"/>'%rim
	match style:
		Style.CLASSIC:
			art+='<circle r="73" fill="#935c32" stroke="#f3d498" stroke-width="2"/><circle r="68" fill="#f0dcb0"/><circle r="32" fill="#e5c487" stroke="#886133" stroke-width="2"/><circle r="27" fill="#f5e3bd" stroke="#b48f54"/>'
		Style.TRAIL:
			art+='<rect x="-73" y="-73" width="146" height="146" rx="32" fill="#4e5650" stroke="#92907c" stroke-width="2"/><circle r="69" fill="#122422"/><path d="M-30 -12L-15 -27H15L30 -12V12L15 27H-15L-30 12Z" stroke="#5f6f61" stroke-width="3" fill="#21352e"/>'
			for x:int in [-58,58]:
				for y:int in [-58,58]:
					art+='<circle cx="%d" cy="%d" r="4" fill="#172122"/>'%[x,y]
		Style.SPORT:
			art+='<circle r="72" fill="#101319"/><circle r="32" fill="#241b21" stroke="%s" stroke-width="2"/><circle r="22" fill="#0a0e13"/>'%glow
		Style.TOURING:
			art+='<circle r="72" fill="#1b1c26"/><circle r="34" fill="#0b1320" stroke="#c09056" stroke-width="2"/><circle r="30" fill="none" stroke="#c09056"/>'
		_:
			art+='<circle r="68" fill="url(#face)" stroke="#060f18" stroke-width="3"/><circle r="33" fill="#152836" stroke="#314b5a"/><circle r="22" fill="#0a1724"/>'
	if tier>=2:art+='<circle r="70" fill="none" stroke="%s" stroke-width="2.2"/>'%glow
	if tier>=3:art+='<circle r="75" fill="none" stroke="%s" stroke-width="1.5"/>'%glow
	var divisions:=8 if left else 6 if mph else 5
	var steps:=divisions*5
	for i in steps+1:
		var theta:=lerpf(-sweep,sweep,float(i)/steps)
		var major:=i%5==0
		var red:=rpm and i>=32
		var ink:=paper if major else legend
		if red:ink="#b52316" if cream else "#ff654b"
		var thick:=style in [Style.TRAIL,Style.SPORT]
		var width:=5.8 if major and thick else 3.7 if major else 3.2 if thick else 1.6
		art+='<path transform="rotate(%.2f)" d="M0 -66V-%d" stroke="%s" stroke-width="%.1f"/>'%[theta,55 if major else 61,ink,width]
		if major:
			var value:=roundi(float(i)/5.)*(1 if rpm else 10 if mph else 20)
			art+=numerals(value,deg_to_rad(theta),ink)
	# Draw the legends as strokes so they survive SVG import without fonts.
	var unit:="M0 8V0L3 5L6 0V8M9 8V0H12Q16 2 12 4H9M17 0V8M17 4H22M22 0V8" if mph else "M0 8V0M5 0L0 4L5 8M8 8V0L11 5L14 0V8M17 0V8M17 4H22M22 0V8"
	if rpm:unit="M0 8V0H3Q7 2 3 4H0L5 8M8 8V0H11Q15 2 11 4H8M16 8V0L19 5L22 0V8"
	art+='<path transform="translate(-11 36)" d="%s" fill="none" stroke="%s" stroke-width="1.5" stroke-linejoin="round"/>'%[unit,legend]
	if rpm:
		art+='<path d="M-13 48L-9 52M-9 48L-13 52M-6 48V52M-3 48H0V52H-3ZM3 48H6V52H3ZM9 48H12V52H9Z" stroke="%s" fill="none"/>'%legend
	else:
		art+='<path d="M-12 50H12" stroke="%s" stroke-width="2"/>'%legend
	return art+"</g>"

func segments(lit:bool) -> String:
	var art:=""
	for i in 32:
		var ink:="#204052" if electric else "#33212a" if i>=25 else "#233241"
		if lit:
			if electric:ink="#39ffab" if i<16 else "#65e7ff"
			else:ink="#ff3b28" if i>=25 else "#ffcb4c" if i>=20 else glow
		var h:=18 if electric else 10+mini(i,13)
		art+='<rect x="%d" y="%d" width="8" height="%d" rx="2" fill="%s"/>'%[10*i+1,24-h,h,ink]
	return art

func glass_face(mph:bool) -> String:
	var art:='<rect x="-184" y="-85" width="368" height="170" fill="#081a28"/>' if electric else '<rect x="-184" y="-85" width="368" height="170" fill="#070e16"/>'
	var bar_transform:="translate(-160 21)" if electric else "translate(-112 -42) scale(.7 1)"
	art+='<g transform="%s">%s</g>'%[bar_transform,segments(false)]
	var unit:="M0 8V0L3 5L6 0V8M9 8V0H12Q16 2 12 4H9M17 0V8M17 4H22M22 0V8" if mph else "M0 8V0M5 0L0 4L5 8M8 8V0L11 5L14 0V8M17 0V8M17 4H22M22 0V8"
	art+='<path transform="translate(%d %d) scale(1.8)" d="%s" fill="none" stroke="#b8daed" stroke-width="1.7"/>'%[-20 if electric else 94,1 if electric else 19,unit]
	if electric:
		art+='<g fill="none" stroke-width="3"><circle cx="-106" cy="-13" r="31" stroke="#42ccde"/><path d="M-158 21H-63L-53 11M158 21H63L53 11M0 22V51" stroke="#568599"/><path d="M-165 10H-149M149 10H165M157 2V18" stroke="#c4edf7"/></g>'
		art+='<path d="M105 -35L89 -13H102L94 5L117 -18H104Z" fill="#65e7ff"/>'
	else:
		art+='<path d="M-150 46V2L-136 -12H-72V46L-86 60H-150Z" stroke="%s" fill="#172333" stroke-width="3"/>'%glow
		for i in 9:
			art+='<path transform="translate(%d -58) scale(.90)" d="%s" stroke="%s" fill="none" stroke-width="2.7"/>'%[28*i-116,DIGITS[i],"#ff624a" if i>=7 else "#f3f9fd"]
		art+='<path transform="translate(81 45) scale(1.65)" d="M0 8V0H3Q7 2 3 4H0L5 8M8 8V0H11Q15 2 11 4H8M16 8V0L19 5L22 0V8" stroke="#b8daed" fill="none" stroke-width="1.6"/>'
		art+='<path d="M122 58L128 50M122 50L128 58M133 50V58M137 50H141V58H137ZM145 50H149V58H145ZM153 50H157V58H153Z" stroke="#b8daed" fill="none" stroke-width="1.3"/>'
	return art

func energy_segments(ink:String) -> String:
	var art:=""
	for i in 10:
		art+='<rect x="%d" width="6.2" height="8" rx="1.5" fill="%s"/>'%[i*7,ink]
	return art

func energy_face() -> String:
	# Kept separate from the load meter on electric cars.
	var icon:='<path fill="#dbebfa" d="M-28 68V53Q-28 51-26 51H-19Q-17 51-17 53V68H-15V70H-30V68Z"/><rect x="-26" y="53" width="7" height="5" fill="#121d29"/><path d="M-17 61Q-14 61-14 64V66Q-11 70-11 65V56L-14 53" stroke="#dbebfa" stroke-width="2" fill="none"/>'
	if electric:
		icon='<rect x="-29" y="54" width="17" height="12" rx="2" stroke="#70efda" stroke-width="2" fill="none"/><path d="M-10 57H-8V63H-10ZM-19 54L-24 61H-21L-22 66L-17 59H-20Z" fill="#70efda"/>'
	return '<g transform="translate(-5 0)">'+icon+'</g>'+'<g transform="translate(-35 72)">'+energy_segments("#33495a")+'</g>'

func face(mph:bool) -> Texture2D:
	var key:="%d-%d-%s-%s-%s"%[style,tier,glow,mph,digital]
	if not faces.has(key):
		var art:="""<svg xmlns="http://www.w3.org/2000/svg" width="1104" height="510" viewBox="-184 -85 368 170">
		<defs>
			<linearGradient id="metal" x1="0" y1="0" x2="0.32" y2="1">
				<stop offset="0" stop-color="#e0edf0"/><stop offset=".47" stop-color="#657e89"/>
				<stop offset=".55" stop-color="#30434f"/><stop offset="1" stop-color="#9cabb6"/>
			</linearGradient>
			<radialGradient id="face">
				<stop offset=".65" stop-color="#091725"/><stop offset=".93" stop-color="#153949"/>
				<stop offset="1" stop-color="#0d1a26"/>
			</radialGradient>
		</defs>
		<rect x="-184" y="-85" width="368" height="170" fill="#09121c"/>
		<rect x="-28" y="-60" width="56" height="120" rx="10" fill="#07101c" stroke="#284352" stroke-width="2"/>
		<path d="M-16 -31H16M-16 21H16" stroke="#548797" stroke-width="1.5"/>
		"""
		# A catalog preview can cycle through every trim. Avoid retaining
		# full-size dial textures for every vehicle and both speed units.
		if faces.size()>=3:faces.erase(faces.keys()[0])
		faces[key]=texture(art+(glass_face(mph) if digital else dial(true,mph)+dial(false,mph)))
	return faces[key]

func pointer_art() -> Texture2D:
	if not pointers.has(style):
		var art:="""<svg xmlns="http://www.w3.org/2000/svg" width="90" height="420" viewBox="-15 -70 30 140">"""
		match style:
			Style.CLASSIC,Style.TOURING:
				var ink:="#b82b1e" if style==Style.CLASSIC else "#ffcc83"
				art+='<path d="M0 -66L4 -46L2 -20L3 19H-3L-2 -20L-4 -46Z" fill="%s"/><circle r="10" fill="#38281b"/><circle r="7" fill="#edbd6e"/><circle r="4" fill="#96602e"/>'%ink
			Style.SPORT:
				art+='<path d="M-1 -67L6 -6L3 16H-4Z" fill="#ff4a32"/><path d="M0 -67L2 -12H-1Z" fill="#fff691"/><circle r="9" fill="#0a0d17" stroke="#808ca1" stroke-width="2"/><circle r="4" fill="#ff4a32"/>'
			Style.TRAIL:
				art+='<path d="M-3 -63H3L4 15H-4Z" fill="#ff9138"/><circle r="10" fill="#152620" stroke="#aeaea0" stroke-width="3"/><path d="M-5 0H5" stroke="#aeaea0" stroke-width="2"/>'
			_:
				art+='<path d="M0 -65L5 16H-5Z" fill="#611f1c"/><path d="M-1 -65H1L3 16H-3Z" fill="#ff5a40"/><path d="M-1 -65H.5L0 -10H-2Z" fill="#ffbf86"/><circle r="10" fill="#060d15"/><circle r="8" fill="#7d94a2"/><circle r="6" fill="#1e3241"/><circle r="2.5" fill="#fa593d"/>'
		pointers[style]=texture(art)
	return pointers[style]

func setup(day:float,accent:Color,recipe:String="",price:int=0) -> void:
	tier=3 if price>=6500 else 2 if price>=2500 else 1 if price>=800 else 0
	glow="#"+accent.lerp(Color.WHITE,.2).to_html(false)
	match recipe:
		"wagon","woody","tailfin","speedster":
			style=Style.CLASSIC
			sweep=124.
			glow="#e9b362"
		"trail","pickup","truck","van","reefer":
			style=Style.TRAIL
			sweep=116.
			glow="#ffc461"
		"wedge","hyper","muscle","tuner","rally","coupe":
			style=Style.SPORT
			sweep=141.
		"gt":
			style=Style.TOURING
			glow="#ffcd87"
		"comet":
			style=Style.ELECTRIC
			electric=true
			engine_rpm=0.
			sweep=120.
			glow="#51f4dc"
	var quad:=QuadMesh.new()
	quad.size=Vector2(.368,.17)
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=Color("ccdbea").lerp(Color.WHITE,day)
	paint.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material=paint
	plate.mesh=quad
	plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plate.hide()
	add_child(plate)
	digital=electric or (style==Style.SPORT and tier==3)
	if digital:
		meter=Sprite3D.new()
		meter.texture=texture('<svg xmlns="http://www.w3.org/2000/svg" width="960" height="72" viewBox="0 0 320 24">'+segments(true))
		meter.region_enabled=true
		meter.pixel_size=.001/3.
		meter.position=Vector3(0.,-.033 if electric else .030,.003)
		if not electric:meter.scale.x=.7
		meter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meter.hide()
		add_child(meter)
	else:
		tach=Sprite3D.new()
		speedometer=Sprite3D.new()
		var pointer:=pointer_art()
		for hand:Sprite3D in [tach,speedometer]:
			hand.texture=pointer
			hand.position=Vector3(-AXLE if hand==tach else AXLE,0.,.004)
			hand.pixel_size=.001/3.
			hand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(hand)
	if not door_icon:
		door_icon=texture("""<svg xmlns="http://www.w3.org/2000/svg" width="108" height="72" viewBox="-18 -12 36 24">
		<rect x="-6" y="-11" width="12" height="22" rx="4" fill="#ff654b"/>
		<path d="M-5 -6H5L4 -2H-4ZM-4 4H4L5 7H-5Z" fill="#07101c"/>
		<path d="M-6 -4L-16 4M6 -4L16 4" stroke="#ff654b" stroke-width="3"/>
		""")
	door_warning.texture=door_icon
	door_warning.position=Vector3(.155,.025 if electric else -.005,.005) if digital else Vector3(0.,.045,.003)
	door_warning.pixel_size=.00068 if digital else .001/3.
	door_warning.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door_warning.hide()
	add_child(door_warning)
	# Low beams slope towards the road. High beams project horizontally.
	# Keep the two shapes readable independently of their colours.
	if headlamp_icons.is_empty():
		for ray in ["M-20 -7L-4 -13 M-20 0L-4 -6 M-20 7L-4 1 M-20 14L-4 8","M-20 -11H-4 M-20 -4H-4 M-20 3H-4 M-20 10H-4"]:
			headlamp_icons.append(texture("""<svg xmlns="http://www.w3.org/2000/svg" width="144" height="102" viewBox="-24 -17 48 34">
			<path fill="none" stroke="white" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"
			d="M3 -13Q-1 0 3 13C26 13 26 -13 3 -13Z %s"/>"""%ray))
	beam_signal.position=Vector3(.063,.043,.004) if electric else Vector3(.076,-.003,.004) if digital else door_warning.position
	beam_signal.pixel_size=.00032 if digital else .00030
	beam_signal.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_signal.hide()
	add_child(beam_signal)
	if not electric and (style==Style.SPORT or tier>=2):
		if not shift_icon:
			shift_icon=texture("""<svg xmlns="http://www.w3.org/2000/svg" width="108" height="72" viewBox="-18 -12 36 24">
			<path d="M-13 -1L0 -9L13 -1M-13 9L0 1L13 9" stroke="#ffffff" stroke-width="4" fill="none"/>
			""")
		shift_lamp=Sprite3D.new()
		shift_lamp.texture=shift_icon
		shift_lamp.position=door_warning.position
		shift_lamp.pixel_size=door_warning.pixel_size
		shift_lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shift_lamp.hide()
		add_child(shift_lamp)
	var digits:=UI.font(780)
	# Analogue cars already have a speedometer. Keep the space between
	# its chrome rim and the tachometer clear for the fuel readout.
	speed.visible=digital
	for label:Label3D in [speed,gear]:
		label.font=digits
		label.font_size=72
		label.outline_size=0
		label.pixel_size=.00050 if label==speed else .00034
		label.position=Vector3(0.,.009 if label==speed else -.032,.003)
		label.modulate=Color("fff6df") if label==speed else accent.lerp(Color.WHITE,.28)
		label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)
	if digital:
		speed.position.y=.033 if electric else -.018
		speed.pixel_size=.00096 if electric else .00104
		gear.position=Vector3(-.106 if electric else -.111,.013 if electric else -.024,.003)
		gear.pixel_size=.00059 if electric else .00062
	if not energy_strip:
		energy_strip=texture('<svg xmlns="http://www.w3.org/2000/svg" width="210" height="24" viewBox="0 0 70 8">'+energy_segments("#ffffff"))
	if not digital:
		energy_panel.position=Vector3(0.,.009,.017)
		energy_panel.scale=Vector3(.46,.86,1.)
	elif electric:
		energy_panel.position=Vector3(.097,.009,.006)
		energy_panel.scale=Vector3(.72,.72,1.)
	else:
		energy_panel.position=Vector3(.112,.001,.006)
		energy_panel.scale=Vector3(.60,.60,1.)
	if not energy_faces.has(electric):
		energy_faces[electric]=texture('<svg xmlns="http://www.w3.org/2000/svg" width="264" height="120" viewBox="-44 45 88 40"><rect x="-44" y="45" rx="6" width="88" height="40" fill="#081523"/>'+energy_face())
	var backing:=Sprite3D.new()
	backing.texture=energy_faces[electric]
	backing.pixel_size=.001/3.
	backing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(energy_panel)
	energy_panel.add_child(backing)
	# Sprite centres sort differently as the driver looks around. Keep the
	# fill and text above the face without disabling depth against the rim.
	energy_bar.render_priority=1
	energy_bar.texture=energy_strip
	energy_bar.region_enabled=true
	energy_bar.pixel_size=.001/3.
	energy_bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	energy_panel.add_child(energy_bar)
	energy_label.position=Vector3(.014,.005,.001)
	energy_label.render_priority=1
	energy_label.font=digits
	energy_label.font_size=64
	energy_label.pixel_size=.00026
	if not digital:
		energy_label.scale.y=.68
		energy_label.scale.x=1.14
	energy_label.outline_size=0
	energy_label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	energy_panel.add_child(energy_label)

func update_energy(percent:int) -> void:
	if percent==last_percent:return
	last_percent=percent
	var ink:=Color("73f3d1") if electric else Color("ffe4a1")
	if percent<=15:ink=Color("ff6453") if percent<=5 else Color("ffad38")
	energy_label.text="%d%%"%percent
	energy_label.modulate=ink
	energy_bar.modulate=ink
	energy_bar.visible=percent>0
	var width:=maxi(3,roundi(percent*2.10))
	energy_bar.region_rect=Rect2(0,0,width,24)
	energy_bar.position=Vector3(-.035+.5*width*energy_bar.pixel_size,-.011,.001)

func update_meter() -> void:
	var zero:=480 if electric else 0
	var value:=zero+roundi(480.*motor_load if electric else 960.*engine_rpm/8000.)
	var length:=absi(value-zero)
	meter.visible=length>0
	if meter.visible:
		meter.region_rect=Rect2(mini(value,zero),0,length,72)
		meter.position.x=(float(value+zero)*.5-480.)*meter.pixel_size*meter.scale.x

func upshift_rpm() -> float:
	return 2050.+3200.*throttle

func update_engine(velocity:float,automatic:bool,parked:bool,dt:float) -> void:
	# The route controller and driver each command longitudinal speed. Estimate
	# engine load from actual acceleration plus the street's coasting resistance.
	var travel:=absf(velocity)
	var reverse:=velocity<0.
	var acceleration:=(travel-absf(previous_speed))/dt if dt>0. else 0.
	previous_speed=velocity
	if parked or travel<.01:
		gear_index=0
		shift_lock=0.
		throttle=0.
		motor_load=0.
		if not electric:engine_rpm=IDLE if parked else move_toward(engine_rpm,IDLE,dt*10000.)
		return
	var resistance:=1.5+travel*.13
	var power:=4. if reverse else 6.3 if automatic else 6.6
	var demand:=clampf((acceleration+resistance)/(power+resistance),0.,1.)
	throttle=lerpf(throttle,demand,1.-exp(-dt*12.))
	if electric:
		# Signed motor effort. Deceleration recovers less as road speed
		# approaches zero. This readout makes no assumption about stored energy.
		gear_index=-1 if reverse else 0
		var recovery:=clampf(-acceleration/(11. if automatic else 14.),0.,1.)*smoothstep(0.,4.,travel)
		motor_load=lerpf(motor_load,-recovery if recovery>.001 else demand,1.-exp(-dt*12.))
		return
	var input_rpm:=travel*INPUT_RPM_PER_MPS
	shift_lock=maxf(0.,shift_lock-dt)
	if reverse:
		gear_index=-1
		shift_lock=0.
	else:
		gear_index=maxi(0,gear_index)
		var engaged:float=input_rpm*FORWARD_RATIOS[gear_index]
		# Delay upshifts under load and keep separate kickdown points. A brief
		# hold between changes prevents hunting as cruise speed settles.
		var upshift:=upshift_rpm()
		var downshift:=1150.+1000.*throttle
		if gear_index+1<FORWARD_RATIOS.size() and (engaged>6500. or (shift_lock<=0. and engaged>upshift)):
			gear_index+=1
			shift_lock=.36
		elif gear_index>0 and shift_lock<=0. and engaged<downshift and input_rpm*FORWARD_RATIOS[gear_index-1]<upshift-300.:
			gear_index-=1
			shift_lock=.32
	# Converter slip lets the engine rev above idle before the wheels catch up.
	var ratio:float=REVERSE_RATIO if reverse else FORWARD_RATIOS[gear_index]
	var rpm:=maxf(IDLE+throttle*1250.,input_rpm*ratio+throttle*140.)
	engine_rpm=move_toward(engine_rpm,minf(rpm,6800.),dt*(9200. if rpm>engine_rpm else 12000.))

func headlights(mode:int) -> void:
	# The small cluster has a single telltale window. Prioritize a door
	# or shift warning until it clears. The centre switch stays lit.
	beam_signal.visible=mode>0 and (digital or not (door_warning.visible or (shift_lamp and shift_lamp.visible)))
	if mode==beam_mode:return
	beam_mode=mode
	if mode>0:
		assert(mode<=headlamp_icons.size())
		beam_signal.texture=headlamp_icons[mode-1]
		beam_signal.modulate=HIGH if mode==2 else DIPPED

func update(view,dt:float) -> void:
	update_energy(view.energy.percent)
	var unit:String=view.hud.speed_unit
	var mph:=unit=="mph"
	if unit!=last_unit:
		last_unit=unit
		paint.albedo_texture=face(mph)
		plate.show()
	var velocity:float=view.speed
	var rate:=absf(velocity)*(2.23694 if mph else 3.6)
	var rounded:=roundi(rate)
	if rounded!=last_speed:
		last_speed=rounded
		if digital:speed.text=str(rounded)
	var cabin=view.cockpit.get("cabin_view")
	door_warning.visible=is_instance_valid(cabin) and cabin.door_open()

	var parked:bool=not view.driving or view.choosing or (door_warning.visible and absf(velocity)<.01)
	if view.dealer and view.dealer.seated and not view.dealer.testing:parked=true
	update_engine(velocity,view.automatic,parked,dt)
	var drive:="P" if parked else "R" if gear_index<0 else "D" if electric else ("A" if view.automatic else "D")+str(gear_index+1)
	if gear.text!=drive:gear.text=drive
	if digital:
		update_meter()
	else:
		speedometer.rotation.z=deg_to_rad(sweep*(1.-2.*minf(rate/(60. if mph else 100.),1.)))
		tach.rotation.z=deg_to_rad(sweep*(1.-engine_rpm/4000.))
	if shift_lamp:
		var approach:=engine_rpm/upshift_rpm()
		shift_lamp.visible=not door_warning.visible and not parked and gear_index>=0 and gear_index+1<FORWARD_RATIOS.size() and shift_lock<=0. and throttle>.45 and approach>.77
		if shift_lamp.visible:shift_lamp.modulate=Color("ff5c37") if approach>.94 else Color("ffdc54")
	headlights((2 if cabin.high_beams else 1) if is_instance_valid(cabin) and cabin.lights else 0)
