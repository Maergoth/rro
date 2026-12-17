extends Panel
## Keep hand-cut and pre-sliced stock separate, even at the same thickness.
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
var heading:Label
var bins: Dictionary={}
var prepared:Dictionary={}
var sources:Dictionary={}
var hand_cut:=false
var picked:=false
var stock: Dictionary={}
var protein:=""
var chosen:=0
var ticket:=""
var locked:=false
var summary: Label
var guidance: Label
var last_view: Array=[]
var reserve:=0
var practice:=false

static func raw_color(kind:String) -> Color:
	match kind:
		"tuna":return Color("bf3b52")
		"trout","salmon":return Color("fa8963")
		"chicken","pork","shrimp","lobster":return Color("eea392")
		"swordfish","fish","scallops","cauliflower","tofu","halloumi":return Color("edd9af")
		"egg","griddle":return Color("efbf5d")
		"vegetables":return Color("8bb649")
		"bean","portobello":return Color("985b3c")
		"eggplant":return Color("925681")
		"patty":return Color("dd7263")
		"medallion":return Color("bc4146")
		_:return Color("d95852")

class Pile:
	extends Control
	var kind: String
	var pieces: int
	var percent: int
	var top:Color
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
			var base:=top.darkened(.44)
			if kind in ["steak","tuna","fish","salmon","swordfish","trout"]:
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
	UI.text(self,Rect2(16,11,220,38),"Sample drawer" if practice else "Protein drawer",23,UI.PAPER,820)
	summary=UI.text(self,Rect2(16,48,220,24),"",15,MINT,650)
	heading=UI.text(self,Rect2(16,78,218,55),"",22,GOLD,800)
	heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for source in [true,false]:
		var y:=149 if source else 316
		headings[source]=UI.text(self,Rect2(16,y,218,28),"",16,MINT,780)
		var buttons:={}
		for i in CUTS.size():
			var pct:int=CUTS[i]
			var b:=UI.button(self,Rect2(11.+i*46.,y+32,42,102),"",pick.bind(source,pct))
			buttons[pct]=b
			UI.text(b,Rect2(0,4,42,23),("%+d%%"%pct) if pct else "0%",14,SILVER,800,HORIZONTAL_ALIGNMENT_CENTER).name="Cut"
			var image:=Pile.new()
			image.percent=pct
			image.name="Pile"
			image.mouse_filter=MOUSE_FILTER_IGNORE
			UI.place(b,image,Rect2(1,28,40,43))
			UI.text(b,Rect2(0,70,42,26),"",16,UI.PAPER,810,HORIZONTAL_ALIGNMENT_CENTER).name="Count"
		sources[source]=buttons
	guidance=UI.text(self,Rect2(14,472,224,108),"",16,SILVER,680)
	guidance.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func refresh(rows:Array,id:String,recipe:Dictionary,busy:bool,drawers:Array=[]) -> void:
	var kind:String=recipe.get("protein",MENU.get(recipe.get("id",""),"") if recipe.get("portion") else "")
	reserve=0
	for drawer in drawers:
		if drawer.kind=="protein":
			for row in drawer.items:
				if row.id==kind:reserve=int(row.reserve)
	if last_view==[id,kind,busy,rows,reserve]:return
	last_view=[id,kind,busy,rows.duplicate(true),reserve]
	if ticket!=id or protein!=kind:
		picked=false
		bins.clear()
		prepared.clear()
		if kind:
			bins[kind]=sources[false]
			prepared[kind]=sources[true]
	ticket=id
	protein=kind
	heading.text=recipe.get("proteinLabel",VESSELS.get(kind,kind.capitalize()))
	locked=busy
	stock={true:{},false:{}}
	for row in rows:
		if row.protein!=protein:continue
		var group:Dictionary=stock[bool(row.get("handCut",false))]
		var pct:=int(row.thickness)
		group[pct]=int(group.get(pct,0))+int(row.portions)
	# Never move a selection to another source or silently reselect after a restock.
	if picked and not available() and not busy:picked=false
	render_bins()

func available() -> bool:
	return protein.is_empty() or (picked and stock[hand_cut].get(chosen,0)>0)

func select_label() -> String:
	var origin:="Hand-cut" if hand_cut else "Pre-sliced"
	if chosen==0:return origin+"   ·   Standard cut (0%)"
	return "%s   ·   %d%% %s"%[origin,absi(chosen),"thinner" if chosen<0 else "thicker"]

func pick(source:bool,pct:int) -> void:
	if locked or not protein or stock[source].get(pct,0)<1:return
	chosen=pct
	hand_cut=source
	picked=true
	render_bins()
	changed.emit()

func render_bins() -> void:
	summary.text="Cut selected" if picked else "Choose a cut" if protein and not locked else "Remaining portions"
	guidance.text="Thinner cuts cook faster."
	var total:=0
	for source in [true,false]:
		var n:=0
		for pct in CUTS:
			var amount:=int(stock[source].get(pct,0))
			n+=amount
			var selected:bool=picked and source==hand_cut and pct==chosen and amount>0
			var b:Button=sources[source][pct]
			b.disabled=locked or amount<1
			var fill:=Color("704731") if selected else Color("165767") if amount else INK
			var edge:=GOLD if selected else MINT if amount else Color("38637a")
			UI.skin(b,fill,edge,fill.lightened(.14),12)
			b.get_node("Cut").add_theme_color_override("font_color",GOLD if selected else SILVER)
			b.get_node("Count").text=str(amount)
			var image:Pile=b.get_node("Pile")
			image.kind=protein
			image.top=raw_color(protein)
			image.pieces=amount
			image.queue_redraw()
			b.tooltip_text="%s   ·   %d left\n%s"%[heading.text,amount,"Standard thickness" if not pct else "%d%% %s than standard"%[absi(pct),"thinner" if pct<0 else "thicker"]]
		headings[source].text="%s   ·   %d"%["Hand-cut" if source else "Pre-sliced",n]
		total+=n
	if practice:guidance.text="Practice uses sample cuts."
	elif not total and reserve:guidance.text="%d in the walk-in. Bring portions to the grill."%reserve
	elif not total:guidance.text="Prep a whole cut or order pre-sliced portions."
	elif picked:guidance.text=select_label()+"\nChoose a burner to start."
