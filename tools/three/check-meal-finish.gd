extends SceneTree
## Shared serving surfaces across the pass, glassware, guest seats and
## interruptions. No account, window or network required.
const Art=preload("res://scripts/service_props.gd")
const Meal=preload("res://scripts/meal_finish.gd")
const Events=preload("res://scripts/floor_events.gd")
const Cup=preload("res://scripts/table_glass.gd")
const Bite=preload("res://scripts/guest_bite.gd")
const Hold=preload("res://scripts/hot_hold.gd")
var errors:=[]

func _initialize() -> void:
	run.call_deferred()

func tags(mesh:Mesh,crock:="") -> Dictionary:
	if mesh.get_surface_count()!=1 or mesh.surface_get_material(0)!=Meal.served():
		errors.append("Each plate and glass needs one shared surface")
	var data:=mesh.surface_get_arrays(0)
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var colors:PackedColorArray=data[Mesh.ARRAY_COLOR]
	var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var result:={}
	var found:=false
	for i in uv.size():
		result[uv[i]]=true
		if crock and colors[i].to_html(false)==crock:
			found=true
			if uv[i].x!=0.:
				errors.append("Serving vessel included in food mask "+crock)
				break
	if crock and not found:errors.append("Missing serving vessel "+crock)
	for j in range(0,indices.size(),3):
		if uv[indices[j]]!=uv[indices[j+1]] or uv[indices[j]]!=uv[indices[j+2]]:
			errors.append("Finish codes interpolated across one triangle")
			break
	return result

func quality(level:int) -> void:
	Engine.set_meta("rro_video",{"surfaces":level})
	Meal.refresh(level)

func verify() -> void:
	quality(0)
	var art:=Art.new()
	var soup:=art.serving({"menuId":"tomato-soup"})
	var common:=Meal.served()
	if common.get_shader_parameter("meal_map") or common.get_shader_parameter("meal_quality")!=0:errors.append("Low loaded the map")
	if not tags(soup,"397776").has(Vector2(1,Meal.LIQUID)):errors.append("Soup missing edible liquid")
	quality(3)
	var page:Texture2D=common.get_shader_parameter("meal_map")
	if not page or page.get_width()!=512 or page.get_height()!=512:errors.append("Meal detail resolution")
	var cuts:Texture2D=common.get_shader_parameter("cut_map")
	if not cuts or cuts.get_width()!=512 or cuts==page:errors.append("Missing meat and fish detail page")
	for item in [["salmon",Meal.FLAKE],["ribeye",Meal.SEARED],["garden",Meal.PRODUCE],["cake",Meal.BAKED],["reuben",Meal.GLAZE]]:
		if not tags(art.serving({"menuId":item[0]})).has(Vector2(1,item[1])):errors.append("Missing finish "+item[0])
	var burger:=art.serving({"menuId":"house","side":"mac"})
	var steak:=art.serving({"menuId":"ribeye"})
	if not tags(steak,"2c6b70").has(Vector2(0.,Meal.CERAMIC)):errors.append("Missing glazed rim")
	var original:PackedColorArray=steak.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for finish in ["underdone","overdone"]:
		var cooked:=art.serving({"menuId":"ribeye","cookFinish":finish})
		var colors:PackedColorArray=cooked.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var codes:PackedVector2Array=cooked.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		if original==colors:errors.append("Grilling result absent on "+finish)
		for i in codes.size():
			if original[i]!=colors[i] and codes[i].y!=Meal.SEARED:
				errors.append("Grilling affected a side or the plate")
				break
	if not tags(burger,"27646b").has(Vector2(1,Meal.BASE)):errors.append("Missing food on plated burger")
	var warmer:=Hold.new()
	tags(warmer.side_pan("peas",4),"344252")
	if not warmer.counter().surface_get_material(0) is StandardMaterial3D:errors.append("Meal shader applied to unrelated prop")
	var cup:=Cup.new()
	var beer:={"drinkId":"lager","glass":"pint","color":"b27633"}
	for sips in 7:
		beer.sips=sips
		cup.fill_with("lager",beer,0,art)
		var codes:=tags(cup.mesh)
		if not codes.has(Vector2(0,Meal.CHILLED)) or codes.has(Vector2(0,Meal.LIQUID))!=(sips<6) or codes.has(Vector2(0,Meal.FOAM))!=(sips<6):
			errors.append("Bar glass at sip "+str(sips))
	cup.fill_with("latte",{"sips":2,"temperature":"hot","modifiers":["side-cream"]},0,art)
	if not tags(cup.mesh).has(Vector2(0,Meal.FOAM)):errors.append("Latte missing foam")
	tags(cup.condiments.mesh,"ffeed2")
	cup.fill_with("sunrise",{"sips":3},0,art)
	if not tags(cup.mesh).has(Vector2(0,Meal.GARNISH)) or cup.condiments.visible:errors.append("Condiments or garnish after refill")
	cup.free()
	var kitchen:=Events.new()
	var a:=MeshInstance3D.new()
	var b:=MeshInstance3D.new()
	a.mesh=burger
	b.mesh=soup
	kitchen._age(a,14.)
	kitchen._age(b,14.)
	if a.material_override!=b.material_override:errors.append("Equivalent heat buckets duplicated")
	var aged:=a.material_override as ShaderMaterial
	var browning:float=aged.get_shader_parameter("browning")
	kitchen._age(b,0.)
	if b.material_override!=common or browning<=0.:errors.append("Fresh and aged material separation")
	var bite:=Bite.new()
	bite.setup({"plate":b,"room":{"snapshot":{}},"seated":true,"handoff":{}})
	var serving:={"partyId":"one","plateIndex":0,"bites":1,"portions":5,"nextBiteAt":0}
	var snapshot:={"serverTime":50,"visit":{"plate":serving,"lines":[{"id":"tomato-soup"}]}}
	bite.refresh(snapshot)
	for tier in [3,0,1,2,3]:
		quality(tier)
		for mat in [common,aged,bite.portion]:
			if mat.get_shader_parameter("meal_quality")!=tier or mat.get_shader_parameter("meal_map")!=(page if tier else null):
				errors.append("Lost shared binding on quality change "+str(tier))
			if mat.get_shader_parameter("cut_map")!=(cuts if tier else null) or (mat.get_shader_parameter("leaf_map")!=null)!=(tier>=2):
				errors.append("Ingredient detail did not follow quality "+str(tier))
		if not bite.portion.get_shader_parameter("soup") or not is_equal_approx(bite.portion.get_shader_parameter("eaten"),.2) or aged.get_shader_parameter("browning")!=browning:
			errors.append("Lost bite or aging progress")
	bite.pending=900
	bite.elapsed=.37
	bite.refresh({})
	if bite.state or bite.pending>0 or bite.elapsed>=0.:errors.append("Aborted bite survived leaving table")
	b.mesh=burger
	serving.partyId="two"
	serving.bites=0
	snapshot.visit.lines[0].id="house"
	bite.refresh(snapshot)
	if bite.portion.get_shader_parameter("soup") or bite.portion.get_shader_parameter("eaten")!=0.:errors.append("Previous course bled into new order")
	bite.free()
	a.free()
	b.free()

func run() -> void:
	verify()
	await process_frame
	Meal.prune()
	if Meal.live:errors.append("Unused meal materials retained after all guests left")
	for issue in errors:push_error(issue)
	if not errors:print("PASS shared serving detail, dish masks, sips, age, interrupted bite, quality and unload")
	quit(0 if errors.is_empty() else 1)
