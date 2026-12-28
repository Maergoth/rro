extends RefCounted
## The server sends one finish-to-space map per layout. Old previews
## can still specify rooms directly. Protected washrooms share quarry
## tile with dish return, so their structural tag takes precedence.
static func index(layout:Dictionary) -> Dictionary[Vector2i,String]:
	var spaces:Dictionary[Vector2i,String]={}
	var types:Dictionary=layout.get("floorTypes",{})
	for cell in layout.get("cells",[]):
		var surface:String=cell.get("surfaceId","")
		var tag:String=cell.get("roomTag","")
		var area:String=types.get(surface,tag)
		if tag in ["restroom","bathroom"]:area="bathroom"
		elif surface=="rubber-kitchen" or area=="storage":area="kitchen"
		elif surface=="outdoor-paver":area="outdoor"
		elif area not in ["dining","kitchen","bar","bathroom","outdoor"]:area="dining"
		spaces[Vector2i(cell.x,cell.y)]=area
	# Older restaurants installed the well over the dining room finish.
	for obj in layout.get("objects",[]):
		if int(obj.get("level",0))!=int(layout.get("editLevel",0)):continue
		if obj.definitionId not in ["bar-well","bar-seat","bar-pair"]:continue
		var span:=Vector2i(obj.get("width",4),obj.get("height",2))
		if int(obj.get("rotation",0))%180:span=Vector2i(span.y,span.x)
		for y in span.y:
			for x in span.x:
				var key:=Vector2i(obj.x+x,obj.y+y)
				if spaces.get(key)=="dining":spaces[key]="bar"
	return spaces
