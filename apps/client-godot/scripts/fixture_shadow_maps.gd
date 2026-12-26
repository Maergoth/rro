extends RefCounted
## Sixteen equal 512 px raster tiles. A spot takes one tile, an omni
## takes two. Two spare tiles let the next source fade in during a swap.
const SIZE:=2048
const OVERLAP:=2
const ACTIVE:=16-OVERLAP
const FADE_RATE:=3.6

static func configure(viewport:SubViewport,size:int) -> void:
	if viewport.positional_shadow_atlas_size!=size:viewport.positional_shadow_atlas_size=size
	if size<=0:return
	viewport.positional_shadow_atlas_16_bits=true
	# Mixed tile sizes make a moving camera reallocate individual maps
	# when a beam crosses a projected-size threshold.
	for i in 4:
		if viewport.get_positional_shadow_atlas_quadrant_subdiv(i)!=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4:
			viewport.set_positional_shadow_atlas_quadrant_subdiv(i,Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4)

static func cost(light:Light3D) -> int:
	return 2 if light is OmniLight3D else 1

static func clear(active:Array) -> void:
	for light in active:
		if is_instance_valid(light):
			light.shadow_enabled=false
			light.shadow_opacity=1.
	active.clear()

static func approach(light:Light3D,target:float,step:float) -> bool:
	if is_equal_approx(light.shadow_opacity,target):return false
	light.shadow_opacity=move_toward(light.shadow_opacity,target,step)
	return not is_equal_approx(light.shadow_opacity,target)

# Rank only when the eye moves. Finish fading even when the player stops.
# A switch-off releases its tile immediately. Newly assigned maps start
# fully transparent, including when they replace the last outgoing light.
static func advance(active:Array,wanted:Array,targets:Dictionary,limit:int,dt:float,instant:=false) -> bool:
	var step:=1. if instant else minf(dt,.05)*FADE_RATE
	var remaining:=limit
	var fading:=false
	for i in range(active.size()-1,-1,-1):
		if not is_instance_valid(active[i]):
			active.remove_at(i)
			continue
		var light:=active[i] as Light3D
		if not wanted.has(light):
			if light.visible and light.light_energy>0. and approach(light,0.,step):
				fading=true
			else:
				light.shadow_enabled=false
				light.shadow_opacity=1.
				active.remove_at(i)
				continue
		remaining-=cost(light)
	for light:Light3D in wanted:
		if not active.has(light):
			if remaining<cost(light):
				fading=true
				continue
			remaining-=cost(light)
			light.shadow_opacity=0.
			light.shadow_enabled=true
			active.append(light)
		if approach(light,targets[light],step):fading=true
	return fading
