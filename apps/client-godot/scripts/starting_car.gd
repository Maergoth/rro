extends Control
## Onboarding uses the same lot, previews, vehicle controls and prices as
## a return visit. This controller only owns the first offers and move-in.
const Street=preload("res://scripts/commute_street.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("0c2939")
const PAPER=Color("fbfeff")
const MINT=Color("8eeed8")
var game
var street:Street
var region:String
var status:Control
var pending:=false


func setup(host) -> void:
	game=host
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	region=game.bootstrap.character.get("homeRegionId") if game.bootstrap.character.get("homeRegionId") else "us-mid-atlantic"
	arrive()

func message(title:String,detail:String,action:Callable=Callable()) -> void:
	if status:status.queue_free()
	status=Control.new()
	UI.place(self,status,Rect2(0,0,1600,900))
	UI.block(status,Rect2(0,0,1600,900),Color("061b2cc9") if street else INK)
	var card:=Panel.new()
	card.add_theme_stylebox_override("panel",UI.box(INK,Color("2e5966"),24,2))
	UI.place(status,card,Rect2(440,317,720,266))
	UI.text(card,Rect2(33,23,654,55),title,33,PAPER,810,HORIZONTAL_ALIGNMENT_CENTER)
	var info:=UI.text(card,Rect2(36,77,648,81),detail,19,MINT,680,HORIZONTAL_ALIGNMENT_CENTER)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if action.is_valid():
		UI.button(card,Rect2(42,175,295,60),"Back to title",game.show_title,20)
		UI.button(card,Rect2(376,175,302,60),"Resume" if street else "Retry",action,20).grab_focus()

func arrive() -> void:
	if pending:return
	pending=true
	message("Motor Row","Opening the lot…")
	game.api.post_json("/v1/commute",{"action":"start","originId":"car-shop","regionId":region},entered)

func entered(ok:bool,data:Dictionary,_code:int) -> void:
	if not ok or data.origin.kind!="dealer":
		pending=false
		message("Motor Row",data.get("error",{}).get("message","Couldn’t open the dealership."),arrive)
		return
	var profile:Dictionary=game.bootstrap.character
	var choices:Array=profile.startingCar.choices
	var picking:bool=profile.startingCar.pending
	var curb:=Vector2(data.origin.x+6.,data.origin.z-7.2)
	data.parking={"kind":"street","x":curb.x,"z":curb.y,"yaw":-PI*.5}
	if picking:data.vehicle="bike" # An unclaimed bike can only be inspected at the curb.
	if profile.appearance.get("creator"):data.character_look=profile.appearance.creator
	var lot:=Street.new()
	add_child(lot)
	if not await lot.load_download(data):return
	if not is_inside_tree():return
	street=lot
	pending=false
	status.queue_free()
	status=null
	var d:=street.dealer
	d.welcome(choices,int(game.character_draft.wallet.cashCents))
	street.moved.connect(stream)
	street.boarded.connect(board)
	street.enter.connect(func(_place):d.browse())
	street.garage_request.connect(purchase)
	street.back.connect(leave)
	street.position_2d=d.entrance+Vector2(-.7,5.3) if picking else street.exit_point()
	street.nearest()
	d.face(d.entrance+Vector2(3.7,21.) if picking else curb,-.1 if picking else -.32)
	street.hud.tell("Row A   ·   Six first-car offers" if picking else "Get in to choose your first home")

func stream(x:float,z:float) -> void:
	var chunk:=street.last_chunk
	game.api.post_json("/v1/commute",{"action":"chunks","regionId":region,"x":x,"z":z},func(ok:bool,result:Dictionary,_code:int):
		if not is_instance_valid(street) or chunk!=street.last_chunk:return
		if ok:street.update_chunks(result)
		else:street.hud.tell("Couldn’t load this block. Esc to return."))

func purchase(body:Dictionary) -> void:
	if pending:return
	var key:String="bike" if body.action=="bike" else body.sku
	var payload:={"enterWorld":true,"revision":game.bootstrap.character.draftRevision}
	if key=="bike":payload.bike=true
	else:payload.merge({"sku":key,"financing":body.financing,"priceCents":body.priceCents,"monthlyCents":body.monthlyCents})
	pending=true
	game.api.post_json("/v1/character/starting-car",payload,paid.bind(key))

func paid(ok:bool,result:Dictionary,_code:int,key:String) -> void:
	pending=false
	var d:=street.dealer
	d.pending=""
	if not ok:
		d.error=result.get("error",{}).get("message","Couldn’t confirm the purchase.")
		d.sheet.reset()
		d.sheet.redraw()
		return
	game.bootstrap.character=result
	game.bootstrap.inventory.cashCents=result.cashCents
	game.character_draft=preload("res://scripts/character_draft.gd").new(game)
	d.collect(key,street.parking)
	d.offers.clear()
	if not result.movingIn:
		game.entering_career=true
		game.load_bootstrap()

func board() -> void:
	street.choosing=true
	street.release()
	street.hud.hide()
	game.choose_starting_home()

func step_out() -> void:
	game.home_picker.queue_free()
	game.home_picker=null
	street.choosing=false
	street.disembark()
	street.nearest()
	street.hud.show()
	street.hud.refresh(1.)
	street.capture()

func move_in(intent:Dictionary) -> void:
	if pending:return
	pending=true
	intent.revision=game.bootstrap.character.draftRevision
	game.api.post_json("/v1/character/starting-home",intent,func(ok:bool,result:Dictionary,_code:int):
		if ok:
			# Preserve the server checkpoint for the chosen doorstep. A
			# viewing has no residence yet, so forcing home loses that sign.
			game.force_residence=false
			game.entering_career=true
			game.load_bootstrap()
			return
		pending=false
		game.home_picker.failed(result.get("error",{}).get("message","Couldn’t confirm that address.")))

func leave() -> void:
	if pending or not street:return
	if status:resume()
	else:message("Leave Motor Row?","Your character and any purchase are saved.",resume)

func resume() -> void:
	status.queue_free()
	status=null
	street.frozen=false
	street.capture()
