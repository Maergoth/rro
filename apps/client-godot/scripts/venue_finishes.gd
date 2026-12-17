extends RefCounted
## NPC dining rooms reuse the builder materials. Keep this purely visual so
## it never rewrites a saved plan, its appraisal or the floor's room type.
## Main floor, outer walls, accent wall and private dining floor.
const COLLECTIONS:={
	"coast":[["ash-plank","white-bead","ocean-plaster","pecan-parquet"],
		["maple-herringbone","linen-plaster","denim-stripe","ash-plank"]],
	"cafe":[["oat-parquet","sage-plaster","pistachio-bead","ash-plank"],
		["bistro-mosaic","milk-brick","coral-stripe","oat-parquet"]],
	"counter":[["ink-checker","white-bead","rhubarb-plaster","ash-plank"],
		["ash-plank","pistachio-bead","milk-brick","ink-checker"]],
	"pub":[["fumed-chestnut","kiln-brick","moss-plaster","pecan-parquet"],
		["pecan-parquet","moss-plaster","walnut-flutes","fumed-chestnut"]],
	"pacific":[["honey-bamboo","linen-plaster","indigo-fan","ash-plank"],
		["ash-plank","sage-plaster","bamboo-flutes","honey-bamboo"]],
	"market":[["bistro-mosaic","milk-brick","saffron-zellige","ash-plank"],
		["maple-herringbone","linen-plaster","kiln-brick","oat-parquet"]],
	"supper":[["pecan-parquet","walnut-flutes","ivy-trellis","fumed-chestnut"],
		["fumed-chestnut","linen-plaster","berry-trellis","pecan-parquet"]],
	"garden":[["maple-herringbone","sage-plaster","garden-fan","ash-plank"],
		["oat-parquet","milk-brick","ivy-trellis","honey-bamboo"]]
}
const CONCEPTS:={
	"pacific":["noodle","sushi","ramen","japanese","pacific"],
	"coast":["seafood","coast","pier","gulf","harbor","oyster","fish"],
	"cafe":["cafe","café","bakery","brunch","coffee"],
	"counter":["breakfast","diner","counter","griddle"],
	"pub":["pub","smoke","tavern","grill"],
	"market":["market","lunch","taco","cantina"],
	"garden":["garden","natural","seasonal","farm"]
}

static func collection(venue:Dictionary) -> String:
	var description:="%s %s %s"%[venue.get("concept",""),venue.get("name",""),venue.get("style","")]
	description=description.to_lower()
	for category:String in CONCEPTS:
		for word:String in CONCEPTS[category]:
			if word in description:return category
	return "supper"

static func materials(layout:Dictionary,venue:Dictionary) -> Dictionary:
	if not venue.get("isNpc",false) or venue.get("ownerCharacterId"):return layout
	var options:Array=COLLECTIONS[collection(venue)]
	var palette:Array=options[str(venue.get("id","")).hash()%options.size()]
	var private_room:=Rect2i()
	for zone in layout.get("rooms",[]):
		if zone.name=="Private dining":private_room=Rect2i(zone.x,zone.y,zone.width,zone.height)
	var dining:Dictionary[Vector2i,bool]={}
	var cells:Array=layout.cells.duplicate()
	for i in cells.size():
		var tile:Dictionary=cells[i]
		if tile.get("roomTag")!="dining":continue
		var at:=Vector2i(tile.x,tile.y)
		dining[at]=true
		if tile.surfaceId in ["sealed-concrete","white-hex","oak-plank","commercial-vinyl","walnut-plank","pattern-cement"]:
			cells[i]=tile.merged({"surfaceId":palette[3 if private_room.has_point(at) else 0]},true)
	var walls:Array=layout.walls.duplicate()
	for i in walls.size():
		var edge:Dictionary=walls[i]
		if edge.wallStyleId not in ["painted-plaster","oak-panel","subway-tile","exposed-brick"]:continue
		var at:=Vector2i(edge.x,edge.y)
		if not dining.has(at):continue
		var accent:bool=edge.edge=="west" or private_room.has_point(at)
		walls[i]=edge.merged({"wallStyleId":palette[2 if accent else 1]},true)
	return {"walls":walls,"cells":cells}
