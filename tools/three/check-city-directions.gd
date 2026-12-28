extends SceneTree
## A route under an overpass must go around to a real junction. Two
## queries on the same long block must use only the partial edge.
const Roads=preload("res://scripts/city_route_graph.gd")
const Survey=preload("res://scripts/city_survey.gd")
const Layers=preload("res://scripts/city_map_layers.gd")
var failures:=PackedStringArray()

func check(ok:bool,why:String) -> void:
	if not ok:failures.append(why)

func _initialize() -> void:
	var network:={"nodes":[[10,100],[210,100],[210,190],[140,220],[110,210],[110,10],[10,300],[30,300]],
		"edges":[[0,1,1,0,1],[1,2,1,0,2],[2,3,2,0,2],[3,4,2,0,2],[4,5,4,1,3],[6,7,0,0,0]],
		"names":["","Spring Street","Alder Bend","8"],"water":[]}
	var survey:=Survey.new()
	survey.setup(network,{"waterBeyondM":640.,"outlets":[]})
	var roads:=Roads.new()
	roads.setup(network,survey.nodes)
	var a:=survey.nearest_road(Vector2(84.,95.))
	var b:=survey.nearest_road(Vector2(104.,151.))
	check(roads.name_at(a.edge)=="Spring Street" and roads.name_at(b.edge)=="Route 8","Wrong road names")
	var across:=PackedVector2Array([Vector2(84,100),Vector2(210,100),Vector2(210,190),Vector2(140,220),Vector2(110,210),Vector2(110,151)])
	check(roads.route(a,b)==across,"A false junction or missing curve bypassed the approach")
	across.reverse()
	check(roads.route(b,a)==across,"Unreachable reverse route")
	var partial:=roads.route(a,survey.nearest_road(Vector2(184.,100.)))
	check(partial==PackedVector2Array([Vector2(84,100),Vector2(184,100)]),"A mid-block journey detoured to a corner")
	check(not roads.route(b,survey.nearest_road(Vector2(20,300))),"Invented a road between disconnected islands")
	check(roads.graph.get_point_count()==network.nodes.size(),"Temporary projection leaked between searches")
	var layers:=Layers.new()
	var nav:={"streets":roads,"ground":{"survey":survey}}
	var local:=layers.visible_roads(nav,Vector2(110,100),50.)
	check(local[Layers.LOCAL].size()==2 and local[Layers.BRIDGE].size()==2,"Local roads and bridges")
	var full:=layers.visible_roads(nav,Vector2(110,100),3000.)
	check(full[Layers.LOCAL].size()==10 and full[Layers.BRIDGE].size()==2,"Full map roads")
	print("Checked projections, bends, overpasses, disconnected streets, map layers ",failures)
	quit(int(not failures.is_empty()))
