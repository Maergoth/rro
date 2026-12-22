extends RefCounted
## Factory paint travels with the existing vehicle SKU, including saved cars,
## inspected lots and nearby drivers. Discounts and loan terms have no effect.
static var profiles:Dictionary={}

static func for_car(key:String) -> Dictionary:
	if profiles.is_empty():
		var catalog:="res://runtime3d/data/vehicles.bin"
		if not FileAccess.file_exists(catalog):catalog="res://operations/index.json"
		var stock:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(catalog))
		for item in stock.items:
			if item.get("bay","") not in ["fleet","display","personal"]:continue
			for i in item.variants.size():
				var paint:=factory(item,i)
				profiles[item.code+"-V"+str(i)]=paint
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
