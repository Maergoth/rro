extends Panel
## A bin is keyed by protein and cut size. Counts come from the restaurant,
## never from the number of orders on the grill or the player's inventory.
signal changed
const UI=preload("res://scripts/atlas_ui.gd")
const VESSELS={"patty":"Burger patties","steak":"Steaks","medallion":"Medallions"}
const MENU={"house":"patty","special":"steak","tasting":"medallion"}
const CUTS=[-12,-6,0,6,12]
const MINT:=Color("98efd1")
const GOLD:=Color("ffda8f")
const INK:=Color("12334a")
const SILVER:=Color("c9dfe8")
var headings: Dictionary={}
var bins: Dictionary={}
var stock: Dictionary={}
var protein:=""
var chosen:=0
var ticket:=""
var locked:=false
var summary: Label
var guidance: Label
var last_view: Array=[]

class Pile:
	extends Control
	var kind: String
	var pieces: int
	var percent: int
	func _draw() -> void:
		if pieces<=0:
			draw_line(Vector2(12,22),Vector2(27,22),Color("648396"),2,true)
			return
		var count:=mini(4,pieces)
		var rise:=3.+percent*.065
		var scale_x:=1. if kind=="patty" else .9 if kind=="steak" else .76
		var scale_y:=.66 if kind=="patty" else .84
		var outline:=PackedVector2Array([Vector2(-15,0),Vector2(-13,-9),Vector2(0,-12),Vector2(13,-8),Vector2(16,3),Vector2(12,11),Vector2(6,12),Vector2(0,8),Vector2(-7,9),Vector2(-13,6)])
		for i in count:
			draw_set_transform(Vector2(19+(i%2),27-i*rise),.1-i*.08,Vector2(scale_x,scale_y))
			var base:=Color("7c362c")
			var top:=Color("ea8c79") if kind=="patty" else Color("c95149") if kind=="steak" else Color("dd7265")
			if kind=="steak":
				draw_colored_polygon(outline,base)
				draw_set_transform(Vector2(19+(i%2),24-i*rise),.1-i*.08,Vector2(scale_x,scale_y))
				draw_colored_polygon(outline,Color("ffcea9"))
				draw_colored_polygon(Transform2D(0.,Vector2(.83,.79),0.,Vector2.ZERO)*outline,top)
			else:
				draw_circle(Vector2.ZERO,15.,base,true,-1,true)
				draw_circle(Vector2(0,-4),14.,top,true,-1,true)
		if kind=="patty":
			for i in 9:draw_circle(Vector2(9.*sin(i*2.1),-4.+8.*cos(i*4.1)),1.3,Color("a74b42"))
		else:
			draw_line(Vector2(-6,-6),Vector2(5,2),Color("ffc1a5"),1.65,true)
			draw_line(Vector2(-2,-2),Vector2(5,-5),Color("ffc1a5"),1.3,true)
		draw_set_transform(Vector2.ZERO)

func _ready() -> void:
	add_theme_stylebox_override("panel",UI.box(Color("0d344bf7"),Color("40778c"),27,2))
	UI.text(self,Rect2(16,11,220,38),"Protein drawer",23,UI.PAPER,820)
	summary=UI.text(self,Rect2(16,48,220,24),"",15,MINT,650)
	for k in VESSELS:
		var y:=83+VESSELS.keys().find(k)*151
		headings[k]=UI.text(self,Rect2(16,y,218,28),"",17,UI.PAPER,800)
		bins[k]={}
		for i in CUTS.size():
			var pct: int=CUTS[i]
			var b:=UI.button(self,Rect2(11.+i*46.,y+32,42,102),"",pick.bind(k,pct))
			bins[k][pct]=b
			var nameplate:=UI.text(b,Rect2(0,4,42,23),("%+d%%"%pct) if pct else "0%",14,SILVER,800,HORIZONTAL_ALIGNMENT_CENTER)
			nameplate.name="Cut"
			var image:=Pile.new()
			image.kind=k
			image.percent=pct
			image.name="Pile"
			image.mouse_filter=MOUSE_FILTER_IGNORE
			UI.place(b,image,Rect2(1,28,40,43))
			UI.text(b,Rect2(0,70,42,26),"",16,UI.PAPER,810,HORIZONTAL_ALIGNMENT_CENTER).name="Count"
	guidance=UI.text(self,Rect2(14,536,224,56),"",15,SILVER,680)
	guidance.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func refresh(rows: Array,id: String,recipe: Dictionary,busy: bool) -> void:
	var kind: String=MENU.get(recipe.get("id",""),"") if recipe.get("portion") else ""
	if last_view==[id,kind,busy,rows]:return
	last_view=[id,kind,busy,rows.duplicate(true)]
	var fresh:=ticket!=id or protein!=kind
	ticket=id
	protein=kind
	locked=busy
	stock.clear()
	for key in VESSELS:stock[key]={}
	for row in rows:
		if stock.has(row.protein):stock[row.protein][int(row.thickness)]=int(row.portions)
	# Select a standard cut when available. If someone takes the highlighted
	# piece, keep the choice and request another pick rather than substituting.
	if fresh and protein:
		chosen=0
		for n in [0,-6,6,-12,12]:
			if stock[protein].get(n,0)>0:
				chosen=n
				break
	render_bins()

func available() -> bool:
	return protein.is_empty() or stock[protein].get(chosen,0)>0

func select_label() -> String:
	if chosen==0:return "Standard cut (0%)"
	return "%d%% %s"%[absi(chosen),"thinner" if chosen<0 else "thicker"]

func pick(kind: String,pct: int) -> void:
	if locked or protein!=kind or stock[kind].get(pct,0)<1:return
	chosen=pct
	render_bins()
	changed.emit()

func render_bins() -> void:
	var can_pick:=not protein.is_empty() and not locked
	summary.text="Choose a cut before grilling" if can_pick else "Remaining portions"
	guidance.text="Thinner cooks faster. Thicker takes longer."
	for key in VESSELS:
		var n:=0
		var active: bool=can_pick and protein==key
		for pct in CUTS:
			var amount:=int(stock[key].get(pct,0))
			n+=amount
			var selected: bool=active and pct==chosen and amount>0
			var b: Button=bins[key][pct]
			b.disabled=not active or amount<1
			var fill:=Color("704731") if selected else Color("165767") if active else INK
			var edge:=GOLD if selected else MINT if active and amount else Color("38637a")
			UI.skin(b,fill,edge,fill.lightened(.14),12)
			b.get_node("Cut").add_theme_color_override("font_color",GOLD if selected else SILVER)
			b.get_node("Count").text=str(amount)
			var image: Pile=b.get_node("Pile")
			image.pieces=amount
			image.modulate.a=1. if active else .72
			image.queue_redraw()
			b.tooltip_text="%s   ·   %d left\n%s"%[VESSELS[key],amount,"Standard thickness" if not pct else "%d%% %s than standard"%[absi(pct),"thinner" if pct<0 else "thicker"]]
		headings[key].text="%s   ·   %d"%[VESSELS[key],n]
		headings[key].add_theme_color_override("font_color",GOLD if active else MINT)
		if active and n==0:guidance.text="Sold out. Ask the owner or chef to order more."
