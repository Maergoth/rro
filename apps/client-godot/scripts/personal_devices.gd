extends Control
## The catalogue and the physical device use the same case, trim and proportions.
const UI=preload("res://scripts/atlas_ui.gd")
const STYLES={
	"basic":{"shell":"2e302d","trim":"d3a336","inner":"555642","height":.074,"edge":.011,"curve":.006,"label":"Brick · recycled plastic"},
	"slate":{"shell":"152c37","trim":"88bbbc","inner":"254e5a","height":.085,"edge":.007,"curve":.012,"label":"Graphite · satin alloy"},
	"tide":{"shell":"068b95","trim":"c2f9ed","inner":"2dd6bd","height":.075,"edge":.006,"curve":.015,"label":"Compact · sea glass"},
	"ridge":{"shell":"272734","trim":"ff9342","inner":"713221","height":.087,"edge":.009,"curve":.008,"label":"Rugged · orange guards"},
	"harbor":{"shell":"503e83","trim":"f9d28e","inner":"8469d2","height":.122,"edge":.006,"curve":.010,"label":"Tablet · violet and gold"}
}
const INK=Color("102e3c")
const GREEN=Color("007667")
var cards:Dictionary={}
var confirm:Button

func setup(offers:Array,cash:int,current:String,choose:Callable,checkout:=false) -> void:
	for i in offers.size():
		var item:Dictionary=offers[i]
		var id:String=item.id
		if id=="basic" or not STYLES.has(id):continue
		var sold:=current==id
		var available:=int(item.price)<=cash
		var b:=UI.button(self,Rect2(450*(i%2),183*floori(i/2.),436,171),"",select.bind(item,choose,checkout,current))
		b.name=id
		b.tooltip_text=item.name+"   ·   "+UI.money(item.price)
		cards[id]=b
		UI.skin(b,Color("edfaf8") if sold else Color.WHITE,GREEN if sold else Color("c9dfdf"),Color("ddf6ec"),16)
		b.disabled=not available or (sold and not checkout)
		var art:=Control.new()
		art.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(b,art,Rect2(10,8,135,152))
		art.draw.connect(draw_model.bind(art,id))
		UI.text(b,Rect2(151,19,266,38),item.name,25,INK,830)
		UI.text(b,Rect2(151,59,269,32),STYLES[id].label,17,Color("476675"),600)
		UI.text(b,Rect2(151,94,265,32),UI.money(item.price),21,GREEN,830)
		var label:="Selected" if checkout and sold else "Owned" if sold else "Select" if checkout else "Review purchase"
		if not available and not (sold and not checkout):label="Need "+UI.money(item.price-cash)+" more"
		UI.text(b,Rect2(151,126,260,27),label,16,GREEN if available or sold else Color("a24430"),740)
	var caption:="Paid models include weather, pocket games and a full color display."
	UI.text(self,Rect2(0,358,886,38),caption,18,INK,650,HORIZONTAL_ALIGNMENT_CENTER)
	if checkout:
		confirm=UI.button(self,Rect2(120,406,646,55),"Brick 5    ·    $0    ·    Basic phone with GPS",choose.bind("basic"),21)
		UI.skin(confirm,Color("54563c"),Color("ecc25e"),Color("65694c"),12)
	else:
		UI.text(self,Rect2(0,408,886,40),"Select a model to review the purchase.",18,GREEN,660,HORIZONTAL_ALIGNMENT_CENTER)

func select(item:Dictionary,choose:Callable,checkout:bool,current:String) -> void:
	if checkout:
		choose.call(item.id)
		return
	if confirm:
		remove_child(confirm)
		confirm.queue_free()
	var label:String=("Replace your device with " if current else "Buy ")+item.name+"    ·    "+UI.money(item.price)
	confirm=UI.button(self,Rect2(0,401,886,57),label,choose.bind(item))
	UI.skin(confirm,GREEN,Color.TRANSPARENT,GREEN.lightened(.1),12)

func draw_model(art:Control,id:String) -> void:
	var style:Dictionary=STYLES[id]
	var h:float=style.height*760.
	var rim:float=style.edge*760.
	var r:=roundi(style.curve*760.)
	var outline:=Rect2((135.-h)/2.,76.-.855*h,h,1.71*h).grow(rim)
	var trim:=Color(style.trim)
	art.draw_style_box(UI.box(Color("16233b23"),Color.TRANSPARENT,r),Rect2(outline.position+Vector2(2,4),outline.size))
	art.draw_style_box(UI.box(Color(style.shell),trim,r,2),outline)
	art.draw_style_box(UI.box(Color(style.inner),INK,r-3,2),outline.grow(-rim))
	var origin:=outline.position+Vector2(rim,rim)
	var center:=origin+Vector2(h*.5,h*.62)
	art.draw_circle(center,h*.32,trim)
	art.draw_circle(center,h*.26,Color(style.inner))
	art.draw_colored_polygon(PackedVector2Array([center+Vector2(.1,-.2)*h,center+Vector2(.08,.14)*h,center+Vector2(-.03,.06)*h,center+Vector2(-.19,.08)*h]),Color.WHITE)
	for row in 2:
		for col in 3:
			art.draw_style_box(UI.box([trim,Color("d4e7ff"),Color("eeae86")][(col+row)%3],Color.TRANSPARENT,3),Rect2(origin+Vector2(.15+col*.25,1.06+row*.23)*h,Vector2.ONE*h*.17))
	art.draw_circle(Vector2(67,origin.y-rim*.5),1.8,INK)
	art.draw_style_box(UI.box(trim),Rect2(outline.end.x-1,origin.y+.44*h,3,13))
	if id=="ridge":
		for x in [outline.position.x,outline.end.x-9]:
			for y in [outline.position.y,outline.end.y-9]:
				art.draw_style_box(UI.box(trim,INK,2),Rect2(x,y,9,9))
				art.draw_circle(Vector2(x+4.5,y+4.5),1.5,INK)
	elif id=="harbor":
		art.draw_style_box(UI.box(trim,INK,3),Rect2(outline.position.x-9,origin.y+16,6,h*1.3))
