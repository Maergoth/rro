extends RefCounted
## Factory upholstery, veneer, dial illumination, fascia and steering pattern.
## Prices come from the staged model catalog. Trade-ins, character creation
## discounts and the player's wallet never change a car's physical trim.
const MODELS={
	"mini":    ["495057","353b40","ffe086","pod","bar"],
	"woody":   ["985633","884526","ffbc61","timber","banjo"],
	"trail":   ["596647","383c36","e5f692","utility","fork"],
	"tailfin": ["af3741","73bdb3","fff8cd","wing","ring"],
	"comet":   ["a7b7c8","3e576e","79eaff","glass","oval"],
	"muscle":  ["642631","7f8287","ff964d","twin","drilled"],
	"tuner":   ["403656","3e354b","ff74e9","slat","sports"],
	"rally":   ["223b62","394456","ffde55","cage","cross"],
	"speedster":["aa5932","a25629","ffdc91","scuttle","drilled"],
	"gt":      ["91502f","603023","ffe2a0","touring","fork"],
	"wedge":   ["28384c","778599","54f0de","blade","sports"],
	"hyper":   ["472629","292e34","ff5845","track","race"]
}
var recipe:String
var price:int
var grade:int
var family:String
var wheel:String
var leather:Color
var accent:Color
var trim:Color
var chrome:Color
var stitch:Color
var screen_scale:float
var rim:Color
var luxury:bool
var wood:bool
var tube_vent:bool
var sporting:bool
var piping:bool

static func built_in_tablet(model:String,dollars:int) -> bool:
	return model=="comet" or dollars>=3000

func _init(model:String,dollars:int,base:int,exterior:Color) -> void:
	recipe=model
	price=dollars
	var design:Array=MODELS.get(model,MODELS.mini)
	family=design[3]
	wheel=design[4]
	var ratio:=float(price)/maxi(1,base)
	grade=0 if ratio<1.1 else 1 if ratio<1.6 else 2 if ratio<2. else 3 if ratio<3. else 4 if ratio<4. else 5
	luxury=price>=3000
	wood=family in ["timber","touring","scuttle"]
	tube_vent=family in ["wing","scuttle","twin","touring","blade","pod"]
	sporting=family in ["track","blade","cage","slat","twin"]
	piping=grade>=2 or price>=1950 or family in ["glass","wing"]
	accent=Color(design[2])
	var hue:=Color.from_hsv(exterior.h,.48,1.)
	if grade%2==1:accent=accent.lerp(hue,.24)
	leather=Color(design[0]).lerp(Color(exterior,1.),.12 if grade%2==1 else .0)
	if grade>=4:leather=leather.lerp(Color("c6a17c") if not sporting else Color("161c26"),.41)
	trim=Color(design[1])
	if family=="wing":trim=trim.lerp(Color(exterior,1.),.28)
	if grade>=2:trim=trim.lightened(.07)
	trim.a=.25 if wood else .69 if price>=1000 or family=="wing" else 1.
	if sporting and luxury:trim=Color("343b45d4")
	chrome=Color("d1b98d98") if (wood and luxury) or grade==5 else Color("b7c9d996") if luxury or family in ["scuttle","wing","timber"] else Color("7e8d9a9e")
	stitch=accent.lerp(Color.WHITE,.48) if piping else leather.lightened(.27)
	rim=trim if family in ["scuttle","timber"] else Color("e6d8be") if family=="wing" else Color("19212b")
	# Alpha is the cabin material tag. Reserve opaque for molded resin.
	leather.a=.94
	stitch.a=.84
	if rim.a>.98:rim.a=.94
	screen_scale=clampf(.80+.073*log(maxf(1.,price/480.))+.017*grade,.8,1.14)
	if family=="glass":screen_scale=maxf(1.14,screen_scale)
	if family in ["wing","scuttle"]:screen_scale=minf(.93,screen_scale)
