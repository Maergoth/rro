extends RefCounted
## A trim sets the factory finish. A separate draw sets the base pigment
## for this delivery or owned car. Discounts and loan terms have no effect.
static var profiles:Dictionary={}
static var references:Dictionary={}

# Stable palette order. The first 24 slots cover every color. Extra slots
# favor common neutrals without tying colors to price or special finishes.
const COLORS:=[
	["White","f1f2ed"],["Grey","868e97"],["Black","1c2027"],["Silver","c3cbd2"],
	["Pearl White","f5efdd"],["Graphite","464e59"],["Steel Grey","636f7c"],["Navy","1b355b"],
	["Royal Blue","2056ac"],["Sky Blue","70afd3"],["Teal","198582"],["Forest Green","235340"],
	["Olive","717646"],["Sage","89a795"],["Sand","c7b497"],["Champagne","d9c4a1"],
	["Bronze","a8774a"],["Espresso","573d33"],["Burgundy","7c253e"],["Red","ca292a"],
	["Cherry Red","a51932"],["Orange","eb6828"],["Yellow","f5bd27"],["Plum","613c71"]
]
const EXTRA_NEUTRALS:=[0,0,1,1,2,2,3,5]

static func slot(roll:int) -> int:
	var index:=posmod(roll-1,COLORS.size()+EXTRA_NEUTRALS.size())
	return index if index<COLORS.size() else EXTRA_NEUTRALS[index-COLORS.size()]

static func color(roll:int) -> Color:
	return Color(COLORS[slot(roll)][1])

static func color_name(roll:int) -> String:
	return COLORS[slot(roll)][0] if roll>0 else ""

static func paint_reference(key:String) -> Vector4:
	if profiles.is_empty():for_car(key)
	return references.get(key,Vector4.ZERO)

# A vehicle SKU can only be owned once at a restaurant. Both the supplier
# and the parking lot can reproduce the same color without a server lookup.
static func business_seed(restaurant_id:String,sku:String) -> int:
	return 1+posmod(hash([restaurant_id,sku]),65535)

static func apply_color(material:ShaderMaterial,key:String,roll:int) -> Color:
	var mask:=paint_reference(key)
	if roll<=0 or mask.w<=0.:return Color.TRANSPARENT
	var body:=color(roll)
	var linear:=body.srgb_to_linear()
	material.set_shader_parameter("paint_reference",mask)
	material.set_shader_parameter("body_rgb",Vector3(linear.r,linear.g,linear.b))
	return body

static func for_car(key:String) -> Dictionary:
	if profiles.is_empty():
		var catalog:="res://runtime3d/data/vehicles.bin"
		if not FileAccess.file_exists(catalog):catalog="res://operations/index.json"
		var stock:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(catalog))
		for item in stock.items:
			if item.get("bay","") not in ["fleet","display","personal"]:continue
			for i in item.variants.size():
				var paint:=factory(item,i)
				var variant:Dictionary=item.variants[i]
				if variant.has("frame"):
					paint.frame=variant.frame
					paint.recipe=item.recipe
					paint.price=roundi(float(variant.priceCents)/100.)
					paint.base=roundi(float(item.variants[0].priceCents)/100.)
					paint.length=float(variant.size[0])
					paint.width=float(variant.size[1])
				var model_key:String=item.code+"-V"+str(i)
				var rgb:Array=item.variants[i].get("pigment",[])
				if rgb.size()==3:
					var primary:=Vector3(rgb[0],rgb[1],rgb[2])
					references[model_key]=Vector4(primary.x,primary.y,primary.z,1./primary.length_squared())
				profiles[model_key]=paint
				profiles[item.variants[i].key]=paint
	return profiles.get(key,{"name":"Satin","gloss":.06,"rainbow":false})

static func factory(item:Dictionary,index:int) -> Dictionary:
	var v:Dictionary=item.variants[index]
	var limited:bool=item.code in ["O253","O257"] # Altair Vesper and Zenith
	# The dealer draws Signature Line in its Epic slot and Signature Arc
	# in its Legendary slot. Both are independently ownable and tradable.
	if limited and v.key.ends_with("-20"):
		return {"name":"Matte","gloss":0.,"rainbow":false}
	if limited and v.key.ends_with("-21"):
		return {"name":"Rainbow Sheen","gloss":.96,"rainbow":true}
	var base:=float(item.variants[0].priceCents)
	var trim:=clampf((float(v.priceCents)/maxf(1.,base)-1.)/3.33,0.,1.)
	# Keep the *model* in its paint class even on expensive trims. Fleet
	# equipment and refrigeration costs do not buy supercar paint.
	var gloss:float
	if limited:gloss=.80+.09*clampf((base-650000.)/430000.,0.,1.)+.16*trim
	elif item.bay!="personal":gloss=.15+.19*trim
	elif base>=260000.:gloss=.47+.18*trim
	elif base>=150000.:gloss=.18+.15*trim
	else:gloss=.035+.055*trim
	return {"name":"High Gloss" if limited else "Gloss" if gloss>=.4 else "Satin","gloss":minf(gloss,.96),"rainbow":false}
