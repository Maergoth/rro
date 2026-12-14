extends SceneTree

const Walk=preload("res://scripts/movement.gd")

func _initialize() -> void:
	var motion:=Walk.new()
	var map:={"width":12,"height":8,"speed":2,"cells":[],"boxes":[],
		"pad":[[12.35,.85,14.15,4.15],[11.5,2.,12.5,3.]]}
	map.cells.resize(96)
	map.cells.fill(0)
	motion.reconcile(map,{"x":11.5,"y":2.5})
	motion.exhausted=true
	motion.energy=17.
	for frame in 60:motion.sample(Vector2.RIGHT,true)
	assert(is_equal_approx(motion.position.x,13.5) and not motion.fast)
	for frame in 60:motion.sample(Vector2.ZERO)
	assert(motion.energy==17.)
	for frame in 30:motion.sample(Vector2.DOWN)
	for frame in 60:motion.sample(Vector2.LEFT)
	assert(motion.position.x>=12.35)
	for frame in 30:motion.sample(Vector2.UP)
	for frame in 60:motion.sample(Vector2.LEFT)
	assert(motion.position.x<11.)
	motion.exhausted=false
	motion.sample(Vector2.ZERO)
	assert(motion.energy>17.)
	print("Recovery movement and exterior pad verified.")
	quit()
