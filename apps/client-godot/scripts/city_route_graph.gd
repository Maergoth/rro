extends RefCounted
## One point per surveyed junction or bend. Only explicit shared vertices
## connect streets, so crossing lines at different heights do not join.
var graph:=AStar2D.new()
var edges:Array
var names:Array
var nodes:PackedVector2Array

func setup(network:Dictionary,coordinates:PackedVector2Array) -> void:
	edges=network.edges
	names=network.names
	nodes=coordinates
	graph.clear()
	if nodes.size()+2>graph.get_point_capacity():graph.reserve_space(nodes.size()+2)
	for i in nodes.size():graph.add_point(i,nodes[i])
	for edge:Array in edges:graph.connect_points(int(edge[0]),int(edge[1]))

func name_at(index:int) -> String:
	if index<0:return ""
	var edge:Array=edges[index]
	# The survey owns the complete label, including any local route prefix.
	return names[int(edge[4])]

# Connect a query to both ends of its street with exact partial lengths.
# No permanent nodes, extra junctions or mutations of the shared survey.
func _attach(id:int,hit:Dictionary) -> void:
	var edge:Array=edges[hit.edge]
	graph.add_point(id,hit.pos)
	graph.connect_points(id,int(edge[0]))
	graph.connect_points(id,int(edge[1]))

func route(first:Dictionary,final:Dictionary) -> PackedVector2Array:
	if not first or not final:return PackedVector2Array()
	if first.edge==final.edge:return PackedVector2Array([first.pos,final.pos])
	var start:=nodes.size()
	_attach(start,first)
	_attach(start+1,final)
	var path:=graph.get_point_path(start,start+1)
	graph.remove_point(start+1)
	graph.remove_point(start)
	return path
