extends HBoxContainer
## A saved layout is the baseline for one construction session. The quote
## always refers to the whole outstanding plan, including cancelled orders.
var site
var undo:Button
var redo:Button
var discard:Button
var save:Button
var balance:=Label.new()
var message:=Label.new()
var confirming:=false

func button(label:String,hint:String,callback:Callable) -> Button:
	var control:=Button.new()
	control.text=label
	control.custom_minimum_size=Vector2(84,39)
	control.tooltip_text=hint
	control.pressed.connect(callback)
	add_child(control)
	return control

func setup(editor) -> void:
	site=editor
	add_theme_constant_override("separation",8)
	undo=button("Undo","Ctrl+Z",site.history.bind(false))
	redo=button("Redo","Ctrl+Y or Ctrl+Shift+Z",site.history.bind(true))
	message.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	message.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(message)
	balance.add_theme_color_override("font_color",site.GOLD)
	add_child(balance)
	discard=button("Discard","Return to the saved plan",request_discard)
	save=button("Save plan","Ctrl+S",site.save_plan)
	save.add_theme_color_override("font_color",site.MINT)
	site.plan_changed.connect(refresh)
	refresh()

func request_discard() -> void:
	if not confirming:
		confirming=true
		discard.text="Confirm discard"
		warn("Discard all changes since the last save?")
		return
	site.discard_plan()

func warn(note:String) -> void:
	message.text=note
	message.tooltip_text=note
	message.add_theme_color_override("font_color",site.GOLD)

func refresh() -> void:
	confirming=false
	discard.text="Discard"
	var dirty:bool=not site.plan.is_empty() and site.draft.dirty()
	var busy:bool=site.pending or not site.plan
	undo.disabled=busy or not site.draft.can_undo()
	redo.disabled=busy or not site.draft.can_redo()
	discard.disabled=busy or not (dirty or site.draft.can_redo() or site.draft.can_undo())
	save.disabled=busy or not dirty
	var cost:int=site.draft.cost
	balance.text=(("Credit " if cost<0 else "Cost ")+site.cash(absi(cost))) if dirty else ""
	message.text="Loading plan…" if not site.plan else "Saving…" if site.pending else "Unsaved changes" if dirty else "Plan saved"
	message.tooltip_text=message.text
	message.add_theme_color_override("font_color",site.GOLD if dirty else site.MINT)
