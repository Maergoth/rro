extends TextureRect
## Dish IDs select the actual restaurant recipe. A paired starter remains
## a separate serving and is never baked into a main's illustration.
const Art=preload("res://scripts/menu_art.gd")
var dish: String
var first_course:="tomato"
var paired:=false:
	set(value):
		paired=value
		queue_redraw()

func _init(id:String,toppings:Array=[],temperature:="") -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	expand_mode=EXPAND_IGNORE_SIZE
	stretch_mode=STRETCH_KEEP_ASPECT_CENTERED
	set_serving(id,toppings,temperature)

func set_serving(id:String,toppings:Array=[],temperature:="") -> void:
	dish=id
	texture=Art.texture(id,toppings,temperature)

func _draw() -> void:
	if paired:
		var starter:=Art.texture(first_course)
		if not starter:return
		var w:=minf(size.x,size.y)*.58
		var h:=w*starter.get_height()/starter.get_width()
		draw_texture_rect(starter,Rect2(0,size.y-h,w,h),false)
