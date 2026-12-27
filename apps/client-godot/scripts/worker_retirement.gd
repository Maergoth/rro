extends RefCounted
## Cancel scene-free imports without blocking the frame that drops the
## street or room. Keep the worker receiver alive until its task is joined.
## Only the main thread submits work. Shutdown and excessive churn drain
## synchronously so unfinished imports cannot accumulate indefinitely.
static var tasks:={}

static func submit(job:Variant,task:int,buffers:Array=[]) -> void:
	var tree:=Engine.get_main_loop() as SceneTree
	if not tree or not is_instance_valid(tree.root) or not tree.root.is_inside_tree() or tasks.size()>=8:
		if task>=0:WorkerThreadPool.wait_for_task_completion(task)
		return
	var release:=buffers.any(func(entry):return not entry.is_empty())
	if task<0 and not release:return
	if not tasks:
		tree.process_frame.connect(poll)
		tree.root.tree_exiting.connect(drain)
	if task>=0:tasks[task]=job
	if release:
		var cleanup:=WorkerThreadPool.add_task(buffers.clear,false,"Release unused guest cuts")
		tasks[cleanup]=buffers

static func poll() -> void:
	for task in tasks.keys():
		if not WorkerThreadPool.is_task_completed(task):continue
		WorkerThreadPool.wait_for_task_completion(task)
		tasks.erase(task)
	if not tasks:drain()

static func drain() -> void:
	for task in tasks:WorkerThreadPool.wait_for_task_completion(task)
	tasks.clear()
	var tree:=Engine.get_main_loop() as SceneTree
	tree.process_frame.disconnect(poll)
	tree.root.tree_exiting.disconnect(drain)
