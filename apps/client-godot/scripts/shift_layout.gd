extends RefCounted
## Local preferences for the employee floor. A shared geometry calculation keeps
## the editor preview and the playable layout inside the same safe margins.
const ROLES:={"host-busser":"Host / Busser","server":"Server","bartender":"Bartender","cook":"Cook","chef":"Chef","dishwasher":"Dishwasher","manager":"Manager"}
const PANELS:={"physical":"Physical","mental":"Mental","prompt":"Actions","crew":"Crew"}
const Common=preload("res://scripts/ui_layout.gd")
const SCALES=Common.SCALES
const CORNERS:=["Top left","Top right","Bottom left","Bottom right"]
const EDGES:=["Top","Bottom"]
const METERS:=["Always","After a cost","Low only"]
const FILTERS:={"physical":METERS,"mental":METERS,"prompt":["All prompts","Essential only"],"crew":["All messages","Handoffs only"]}
const DEFAULTS:={"physical":2,"mental":3,"prompt":1,"crew":1}
var path:String=Common.PATH
var profiles:Dictionary={}

static func anchors(key:String) -> Array:
	return CORNERS if key in ["physical","mental"] else EDGES

static func _valid(value:Variant,allowed:Array,fallback:int) -> int:
	# JSON decodes numbers as floats. Match integer choices without truncating
	# fractions or converting arbitrary input into a control index.
	if typeof(value) in [TYPE_FLOAT,TYPE_INT]:
		for choice in allowed:
			if value==choice:return choice
	return fallback

static func profile(raw:Variant=null) -> Dictionary:
	var result:={}
	for key in PANELS:
		var item:Variant=raw.get(key) if raw is Dictionary else null
		if not item is Dictionary:item={}
		result[key]={"scale":_valid(item.get("scale"),SCALES,100),
			"slot":_valid(item.get("slot"),range(anchors(key).size()),DEFAULTS[key]),
			"filter":_valid(item.get("filter"),range(FILTERS[key].size()),0)}
		var center:=Common.read_center(item.get("center"))
		if center:result[key].center=center
	if result.physical.slot==result.mental.slot:result.mental.slot^=1
	return result

static func move(layout:Dictionary,key:String,slot:int) -> void:
	layout[key].erase("center")
	if key in ["physical","mental"]:
		var other:String="mental" if key=="physical" else "physical"
		if layout[other].slot==slot:
			layout[other].slot=layout[key].slot
			layout[other].erase("center")
	layout[key].slot=slot

static func _normalize(raw:Variant) -> Dictionary:
	var result:={}
	for key in ROLES:result[key]=profile(raw.get(key) if raw is Dictionary else null)
	return result

func read() -> void:
	var json:=JSON.new()
	var raw:Variant=null
	if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path))==OK:
		if json.data is Dictionary and (json.data.get("version")==1 or json.data.get("version")==2):raw=json.data.get("roles")
	profiles=_normalize(raw)

func save(drafts:Dictionary,zoom:=Common.percent,panels:=Common.panels) -> Error:
	var safe:=_normalize(drafts)
	var all:={"version":2,"roles":safe,"zoom":Common.valid_scale(zoom),"panels":Common.normalize(panels)}
	var temp:String=path+".tmp"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if not file:return FileAccess.get_open_error()
	file.store_string(JSON.stringify(all,"",true,true))
	file.flush()
	var error:=file.get_error()
	file.close()
	if error==OK:error=DirAccess.rename_absolute(temp,path)
	if error==OK:
		profiles=safe
		Common.restore(all)
	else:DirAccess.remove_absolute(temp)
	return error

static func meter_visible(mode:int,value:float,cap:float,spent:bool,exhausted:bool,menu:bool) -> bool:
	return mode==0 or menu or exhausted or value<=cap*.25 or (mode==1 and spent)

static func geometry(layout:Dictionary,area:Vector2,zoom:=Common.factor()) -> Dictionary:
	# Reserve the header and notice row. At small sizes shrink oversized
	# requests without changing the player's saved percentages.
	var result:={}
	var limit:=clampf(minf(area.x/900.,(area.y-94.)/350.),.7,1.4)
	var gutter:=0.
	for key in ["physical","mental"]:
		var factor:=minf(limit,layout[key].scale*.01*zoom)
		var slot:int=layout[key].slot
		var center:=Vector2(91*factor,94+85*factor)
		if slot%2:center.x=area.x-center.x
		if slot>=2:center.y=area.y-80*factor
		if layout[key].has("center"):
			var radius:=Vector2.ONE*52.*factor
			center=Common.positioned(Rect2(center-radius,radius*2.),area,layout[key].center).get_center()
		result[key]={"center":center.round(),"factor":factor}
		gutter=maxf(gutter,168*factor+10.)
	var inner:=maxf(120.,area.x-2.*gutter)
	var size_limit:=maxf(.82,limit)
	var prompt_scale:=minf(size_limit,layout.prompt.scale*.01*zoom)
	var width:=minf(480.*prompt_scale,inner)
	var height:=ceilf((38. if width>=460.*prompt_scale else 64.)*prompt_scale)
	var bottom:bool=layout.prompt.slot==1
	var pos:=Vector2((area.x-width)*.5,area.y-height-36. if bottom else 94.)
	result.prompt={"bounds":Common.positioned(Rect2(pos.round(),Vector2(width,height)),area,layout.prompt.get("center",[])),"pt":roundi(17.*prompt_scale)}
	var crew_scale:=minf(layout.crew.scale*.01*zoom,size_limit)
	var near_bottom:bool=layout.crew.slot==1
	var inset:=36. if near_bottom else 94.
	if layout.prompt.slot==layout.crew.slot:inset+=height+16.
	result.crew={"width":minf(inner,640.*crew_scale),"bottom":near_bottom,"inset":inset,"factor":crew_scale,"center":layout.crew.get("center",[])}
	return result
