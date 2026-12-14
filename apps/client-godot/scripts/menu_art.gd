extends RefCounted
## The generator resolves each valid topping combination in the same coordinates
## as the Menu Book. Only decode and composite the plates the player actually sees.
const ROOT:="res://assets/menu/"
static var layouts:Dictionary={}
static var sprites:Dictionary={}
static var source:FileAccess
static var layers:Dictionary={}
static var cache:Dictionary={}

static func _layer(key:String,w:int,h:int) -> Image:
	var variant:="%s/%s/%s"%[key,w,h]
	if layers.has(variant):return layers[variant]
	var entry:Array=sprites[key]
	source.seek(int(entry[0]))
	var image:=Image.new()
	if image.load_webp_from_buffer(source.get_buffer(int(entry[1])))!=OK:return null
	image.convert(Image.FORMAT_RGBA8)
	image.resize(w,h,Image.INTERPOLATE_LANCZOS)
	if layers.size()>=256:layers.erase(layers.keys()[0])
	layers[variant]=image
	return image

static func texture(item_id:String,toppings:Array=[],temperature:String="",mode:String="plate") -> Texture2D:
	if layouts.is_empty():
		source=FileAccess.open(ROOT+"illustrations.bank",FileAccess.READ)
		if source==null:return null
		var size:=source.get_32()
		sprites=JSON.parse_string(source.get_buffer(size).get_string_from_utf8())
		var start:=source.get_position()
		for entry in sprites.values():entry[0]=int(entry[0])+start
		layouts=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"layouts.bank"))
	var base:="cold-"+item_id if temperature=="cold" and layouts.has("cold-"+item_id) else item_id
	if not layouts.has(base):return null
	var choices:=PackedStringArray()
	for topping in toppings:
		var id:=str(topping.get("id","")) if topping is Dictionary else str(topping)
		if not choices.has(id) and layouts[base].has(id):choices.append(id)
	choices.sort()
	var option:=",".join(choices)
	if not layouts[base].has(option):option=""
	var key:=base+"/"+option+"/"+mode
	if cache.has(key):return cache[key]
	var plate:=Image.create(320,256,false,Image.FORMAT_RGBA8)
	for part in layouts[base][option]:
		# The pass can show just the additions before they land on the dish.
		if mode=="toppings" and layouts[base][""].has(part):continue
		if mode=="side" and part[0]=="fries":
			# The pass already has a plate. Use the loose fries from the atlas.
			part=["+chips",33,26,255,194]
		if mode!="plate" and part[0]=="+oval":continue
		var slice:bool=part[0] in ["+fan-tomato","+burger-tomato"]
		if (mode=="base" and slice) or (mode=="finish" and not slice):continue
		var img:=_layer(part[0],part[3],part[4])
		if img==null:return null
		var dest:=Vector2i(int(part[1]),int(part[2]))
		if mode=="finish":dest=Vector2i(160,128)-img.get_size()/2
		plate.blend_rect(img,Rect2i(Vector2i.ZERO,img.get_size()),dest)
	plate.generate_mipmaps()
	var result:=ImageTexture.create_from_image(plate)
	if cache.size()>=192:cache.erase(cache.keys()[0])
	cache[key]=result
	return result
