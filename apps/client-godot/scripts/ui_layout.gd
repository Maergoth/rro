extends RefCounted
## One local layout for the shared HUD. Store centres as fractions of the
## available canvas, never a physical mouse position from a particular monitor.
const PATH:="user://shift-hud.json"
const SCALES:=[75,80,90,100,110,125,140,150]
const LABELS:={"header":"Header","inventory":"Inventory","radar":"Mini-map","speed":"Speed",
	"action":"Action","home_tools":"Tools","home_tip":"Home tips","catalog":"Catalog",
	"guest_card":"Table menu","invitation":"Invitation"}
const BARS:=["header","home_tools"]
const DEFAULTS:={"header":Rect2(0,0,1600,49),"inventory":Rect2(676,82,842,736),
	"radar":Rect2(30,635,236,235),"speed":Rect2(1416,801,154,68),"action":Rect2(392,783,816,58),
	"home_tools":Rect2(0,824,1600,76),"home_tip":Rect2(235,96,1130,42),"catalog":Rect2(1188,90,397,730),
	"guest_card":Rect2(1254,60,328,220),"invitation":Rect2(18,60,290,150)}
static var percent:=100
static var panels:Dictionary={}

static func valid_scale(value:Variant) -> int:
	if typeof(value) in [TYPE_INT,TYPE_FLOAT]:
		for n in SCALES:
			if value==n:return n
	return 100

static func read_center(value:Variant) -> Array:
	if not value is Array or value.size()!=2:return []
	for v in value:
		if typeof(v) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(v)) or v<0. or v>1.:return []
	return [float(value[0]),float(value[1])]

static func normalize(raw:Variant) -> Dictionary:
	var output:={}
	if raw is Dictionary:
		for key in LABELS:
			var item:Variant=raw.get(key)
			if not item is Dictionary:continue
			var center:=read_center(item.get("center"))
			var scale:=valid_scale(item.get("scale"))
			if center or scale!=100:output[key]={"scale":scale,"center":center}
	return output

static func restore(raw:Dictionary) -> void:
	percent=valid_scale(raw.get("zoom"))
	panels=normalize(raw.get("panels"))

static func load_local() -> void:
	var doc:=JSON.new()
	if FileAccess.file_exists(PATH) and doc.parse(FileAccess.get_file_as_string(PATH))==OK and doc.data is Dictionary and doc.data.get("version")==2:
		restore(doc.data)
	else:restore({})

static func factor() -> float:
	return percent*.01

static func bar_scale(key:String) -> float:
	return factor()*float(panels.get(key,{}).get("scale",100))*.01

static func positioned(rect:Rect2,area:Vector2,center:Array) -> Rect2:
	if center:rect.position=Vector2(center[0],center[1])*area-rect.size*.5
	rect.position=rect.position.clamp(Vector2.ZERO,(area-rect.size).max(Vector2.ZERO))
	return rect

static func transform_rect(base:Rect2,key:String,area:Vector2,prefs:Dictionary) -> Rect2:
	var item:Dictionary=prefs.get(key,{})
	var extent:=base.size
	if key not in BARS:
		var zoom:=float(item.get("scale",100))*.01
		extent*=minf(zoom,minf(area.x/maxf(1.,extent.x),area.y/maxf(1.,extent.y)))
	return positioned(Rect2(base.get_center()-extent*.5,extent),area,item.get("center",[]))

# Call after assigning the native position and scale, including the player's
# overall zoom. Stretchable bars reflow their children at bar_scale() first.
static func place(node:Control,key:String,area:Vector2) -> void:
	if not panels.has(key) or area.x<=0 or area.y<=0:return
	var base:=Rect2(node.position,node.size*node.scale)
	if base.size.x<=0 or base.size.y<=0:return
	var target:=transform_rect(base,key,area,panels)
	node.scale=target.size/node.size
	node.position=target.position

# A midpoint guide has priority over an edge or quarter guide if both
# fall within one grab. Return the active guides for the editor overlay.
static func snap(rect:Rect2,area:Vector2,others:Array,threshold:float) -> Dictionary:
	var guides:=Vector2(-1.,-1.)
	var aligned:=[false,false]
	for axis in 2:
		var span:float=area[axis]
		var half:float=rect.size[axis]*.5
		var center:float=rect.position[axis]+half
		var distance:=threshold+.001
		var line:=span*.5
		var delta:=0.
		var candidates:Array=[[line,0.],[span*.25,0.],[span*.75,0.],[0.,-half],[span,half]]
		for other:Rect2 in others:
			candidates.append([other.get_center()[axis],0.])
			for edge:float in [other.position[axis],other.end[axis]]:
				candidates.append([edge,half])
				candidates.append([edge,-half])
		for pair:Array in candidates:
			var shift:float=pair[0]-center-pair[1]
			if absf(shift)>=distance or center+shift<half or center+shift>span-half:continue
			distance=absf(shift)
			guides[axis]=pair[0]
			aligned[axis]=is_zero_approx(pair[1])
			delta=shift
			if aligned[axis] and pair[0]==line:break
		rect.position[axis]+=delta
	return {"rect":positioned(rect,area,[]),"guides":guides,"aligned":aligned}
