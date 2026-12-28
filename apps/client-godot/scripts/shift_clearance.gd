extends RefCounted
## Workstations can belong to the floor, a scaled activity canvas or the
## top-level game. Measure the actual UI in the caller's local coordinates.
const GAP:=8.

static func band(control:Control,game) -> Vector2:
	var limits:=Vector2(0.,control.size.y)
	if not control.is_inside_tree() or not game or not control.size.x:return limits
	var frame:=control.get_global_transform_with_canvas()
	if is_zero_approx(frame.determinant()):return limits
	var local:=frame.affine_inverse()
	for part in [game.get("shift_bar"),game.get("fps_counter")]:
		if not is_instance_valid(part) or not part is Control:continue
		if not part.is_visible_in_tree() or part.get_viewport()!=control.get_viewport():continue
		var extent:Vector2=part.size.max(part.get_combined_minimum_size())
		var bounds:Rect2=local*part.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,extent)
		if not bounds.has_area() or bounds.end.x<=0. or bounds.position.x>=control.size.x:continue
		if bounds.end.y<=limits.x or bounds.position.y>=limits.y:continue
		# Players can drag the entire header to the bottom or middle.
		# Keep controls on the roomier side and never outside the canvas.
		if bounds.position.y-limits.x>limits.y-bounds.end.y:
			limits.y=maxf(limits.x,floorf(bounds.position.y-GAP))
		else:limits.x=minf(limits.y,ceilf(bounds.end.y+GAP))
	return limits

static func top(control:Control,game) -> float:
	return band(control,game).x

static func bottom(control:Control,game) -> float:
	return band(control,game).y

## Keep screen-space controls together. Prefer translating them into the free
## strip and shrink uniformly only when the strip cannot contain the group.
## Pass the original positions every time so resizing the HUD is reversible.
static func fit(widget:Control,limits:Vector2,y:float,span:=0.,offset:=0.) -> void:
	if not is_instance_valid(widget):return
	var height:=span if span>0. else widget.size.y
	if height<=0. or limits.y<=limits.x:return
	var factor:=minf(1.,(limits.y-limits.x)/height)
	var origin:=clampf(y,limits.x,maxf(limits.x,limits.y-height*factor))
	var next_y:=origin+offset*factor
	if not is_equal_approx(widget.scale.x,factor):widget.scale=Vector2.ONE*factor
	if not is_equal_approx(widget.position.y,next_y):widget.position.y=next_y
