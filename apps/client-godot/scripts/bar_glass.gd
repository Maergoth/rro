extends RefCounted
## Profiles are height and radius in metres. One surface per glass at the well,
## on a tray and at a seat. Preserve the same lip and grip as the level falls.
const SHAPES:={
	"rocks":[Vector2(.017,.041),Vector2(.097,.045)],
	"wine":[Vector2(.083,.014),Vector2(.102,.04),Vector2(.132,.047),Vector2(.161,.044),Vector2(.193,.036)],
	"coupe":[Vector2(.101,.016),Vector2(.122,.05),Vector2(.14,.061),Vector2(.158,.063)],
	"tall":[Vector2(.016,.034),Vector2(.173,.04)],
	"pint":[Vector2(.014,.032),Vector2(.127,.044),Vector2(.142,.047),Vector2(.16,.044)],
	"hurricane":[Vector2(.045,.019),Vector2(.065,.043),Vector2(.089,.048),Vector2(.131,.036),Vector2(.164,.035),Vector2(.202,.047)]
}
const EDGE:="bee7ed"
const FOOT:="78aec1"
const SEGMENTS:=16
const MenuGlass=preload("res://scripts/menu_glass.gd")
const Meal=preload("res://scripts/meal_finish.gd")

const Optics=preload("res://scripts/bar_optics.gd")
static var _shells:Dictionary={}

# Only the glass directly under the player's hand needs a separate clear
# wall. The same shape stays on the mat through all six liquid levels.
static func shell(shape:String) -> ArrayMesh:
	if shape=="mug":return null
	if not SHAPES.has(shape):shape="tall"
	if _shells.has(shape):return _shells[shape]
	var curve:Array=[]
	for ring:Vector2 in SHAPES[shape]:
		curve.append(Vector3(ring.x*1000.,ring.y*1000.+.38,.14))
	var top:Vector3=curve.back()
	curve.append(top+Vector3(.6,-.6,.15))
	curve.append(top+Vector3(0,-1.4,.04))
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	Optics.turn(tool,Vector3.ZERO,curve,Color("a6e1fb33"),Optics.GLASS,SEGMENTS)
	tool.set_material(Optics.glass())
	tool.index()
	_shells[shape]=tool.commit()
	return _shells[shape]

static func _ice(info:Dictionary) -> int:
	if info.get("temperature")=="hot" or info.get("glass") in ["mug","pint","wine"]:return 0
	for extra in info.get("modifiers",[]):
		if str(extra).to_lower() in ["no-ice","no ice","noice"]:return 0
	return clampi(int(info.get("iceScoops",1 if info.get("glass")=="rocks" else 0)),0,2)

static func style_key(info:Dictionary) -> int:
	return hash([info.get("drinkId",info.get("id")),info.get("glass"),info.get("color"),info.get("garnish"),info.get("modifiers",[]),_ice(info)])

static func vessel(info:Dictionary) -> Dictionary:
	var shape:String=info.get("glass","tall")
	if shape=="mug":return MenuGlass.vessel(info.get("drinkId",info.get("id","")),"hot")
	var profile:Array=SHAPES.get(shape,SHAPES.tall)
	# The sip animation grips a wine stem below the bowl. The hurricane
	# has a short foot and a straw, so the palm wraps around the body.
	return {"h":profile.back().x,"bottom":profile.front().x,"w":profile.back().y,"straw":shape in ["hurricane","tall"],
		"warm":false,"beer":shape=="pint","mule":false,"stem":shape in ["wine","coupe"]}

static func _point(v:Vector2,theta:float) -> Vector3:
	return Vector3(v.y*sin(theta),v.x,v.y*cos(theta))

static func _band(tool:SurfaceTool,a:Vector2,b:Vector2,paint:Color) -> void:
	var slope:=(a.y-b.y)/(b.x-a.x)
	tool.set_uv(Vector2(0,Meal.LIQUID))
	tool.set_color(paint)
	for j in SEGMENTS:
		var t:=TAU*j/SEGMENTS
		var end:=TAU*(j+1)/SEGMENTS
		var n:=Vector3(sin(t),slope,cos(t)).normalized()
		var m:=Vector3(sin(end),slope,cos(end)).normalized()
		var p:=_point(a,t)
		var q:=_point(b,end)
		tool.set_normal(n)
		tool.add_vertex(p)
		tool.add_vertex(_point(b,t))
		tool.set_normal(m)
		tool.add_vertex(q)
		tool.set_normal(n)
		tool.add_vertex(p)
		tool.set_normal(m)
		tool.add_vertex(q)
		tool.add_vertex(_point(a,end))

static func _accent(art,drink:String,r:float,h:float,top:float,name:String) -> void:
	var garnish:=name.to_lower()
	if garnish in ["lime","orange","lemon"]:
		var p:=Vector3(-r,h+.004,0)
		var green:=garnish=="lime"
		art._part("disk",p,Vector3(.026,.004,.026),"54913b" if green else "f27027",Vector3(1.5,0,0))
		art._part("disk",p,Vector3(.021,.005,.021),"cde36e" if green else "ffcd68",Vector3(1.5,0,0))
	elif garnish=="cherry":
		var p:=Vector3(-.012,top+.013,.009)
		if drink.ends_with("-shake"):p.y+=.014
		art._part("ball",p,Vector3.ONE*.013,"ca283d")
		art._part("button",p+Vector3(-.005,.018,0),Vector3(.0017,.014,.0017),"733833",Vector3(0,0,.32))
	elif garnish=="mint":
		for i in [-1,0,1]:
			art._part("pearl",Vector3(i*.013,top+.007,.016),Vector3(.011,.005,.02),"5d9a42",Vector3(.25,.56*i,0))

static func _chilled(art,scoops:int,radius:float,top:float,bottom:float,tint:Color) -> void:
	if not scoops:return
	# Preserve one draw per served glass from the pickup rail through the
	# tray to the last sip. Blended drinks have a fine ice crown instead.
	if not art.parts.has("bar_chip"):
		art.parts.bar_chip=Optics.ice_chip().surface_get_arrays(0)
	art.meal_coat=Meal.CHILLED
	var crushed:=scoops>1
	var half:=minf(.0105,radius*.25)*(.53 if crushed else 1.)
	var tone:=tint.lightened(.84).to_html(false)
	var count:=8 if crushed else 4
	for i in count:
		var angle:=TAU*(i+.5)/count
		var p:=Vector3(cos(angle),0.,sin(angle))*radius*(.67 if crushed else .48)
		p.y=maxf(bottom+half,top+half*(.17 if i%2 else -.14))
		art._part("bar_chip",p,Vector3.ONE*half,tone,Vector3(.12+i*.44,angle,.19*i))

static func make(art,info:Dictionary,level:int) -> ArrayMesh:
	var key:="bar/%s/%d"%[style_key(info),level]
	if art.meshes.has(key):return art.meshes[key]
	art._start(true)
	var shape:String=info.get("glass","tall")
	var drink:String=info.get("drinkId",info.get("id",""))
	if shape=="mug":
		MenuGlass.build(art,drink,"hot",info.get("modifiers",[]),level)
		return art._finish(key)
	var profile:Array=SHAPES.get(shape,SHAPES.tall)
	art.meal_coat=Meal.CHILLED
	var v:=vessel(info)
	var h:float=v.h
	var r:float=v.w
	var bottom:float=v.bottom
	var color:=Color.from_string(info.get("color","91c9db"),Color(EDGE))
	var stem:=bottom>.02
	art._part("disk",Vector3.UP*.004,Vector3(.034,.004,.034),FOOT)
	if stem:
		art._part("button",Vector3.UP*(bottom*.5),Vector3(.005,bottom*.5,.005),EDGE)
	art._part("disk",Vector3.UP*(bottom-.004),Vector3(profile[0].y,.004,profile[0].y),EDGE)
	art._part("rim",Vector3.UP*h,Vector3(r,.043,r),EDGE)
	var top:=lerpf(bottom,h-(.012 if shape=="pint" else .006),level/6.)
	var radius:float=profile[0].y
	for i in range(1,profile.size()):
		var a:Vector2=profile[i-1]
		var b:Vector2=profile[i]
		if a.x<top:
			var end:=a.lerp(b,clampf((top-a.x)/(b.x-a.x),0.,1.))
			radius=end.y
			_band(art.surface,a,end,color.lightened(.04*i))
		if i<profile.size()-1 and b.x>top:
			art._part("rim",Vector3.UP*b.x,Vector3(b.y,.018,b.y),FOOT)
		var mid:=(a+b)*.5
		var length:=b.distance_to(a)*.5
		var tilt:=atan2(b.y-a.y,b.x-a.x)
		for j in 4:
			var t:=TAU*j/4.+.49
			art._part("box",_point(mid,t),Vector3(.00065,length,.00055),EDGE if j%2 else FOOT,Vector3(tilt,t,0))
	if v.straw:
		art.meal_coat=Meal.BASE
		var half:=(h*1.3-bottom)*.5
		var at:=Vector3(.017,bottom+half,.005)
		art._part("button",at,Vector3(.004,half,.004),"d34a53",Vector3(0,0,-.18))
		art._part("button",at+Vector3(.014,half*.83,0),Vector3(.0044,.006,.0044),"fff5cf",Vector3(0,0,-.18))
	if level:
		var foam:=shape=="pint"
		art.meal_coat=Meal.FOAM if foam or drink.ends_with("-shake") else Meal.LIQUID
		art._part("disk",Vector3.UP*top,Vector3(radius,.008 if foam else .001,radius),"fff0c4" if foam else color.lightened(.21).to_html(false))
		if drink.ends_with("-shake") or drink=="island":
			art._part("ball",Vector3.UP*top,Vector3(radius,.015,radius),"fff1df" if drink.ends_with("-shake") else color.lightened(.3).to_html(false))
		var extras:Array=info.get("modifiers",[])
		var garnish:String=info.get("garnish","")
		if garnish.to_lower() in extras or garnish.to_lower()+"-wedge" in extras:garnish=""
		art.meal_coat=Meal.GARNISH
		_accent(art,drink,r,h,top,garnish)
		art.meal_coat=Meal.GARNISH
		if extras:MenuGlass.toppings(art,extras,h,top+(.014 if drink.ends_with("-shake") else .004))
	var crown:=.011 if level and (drink.ends_with("-shake") or drink=="island") else 0.
	_chilled(art,_ice(info),radius,top+crown,bottom,color)
	return art._finish(key)
