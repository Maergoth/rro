extends "check-street-loading.gd"
## Run with the populated loopback street from check-commute-live.mjs.
## This entry point must load as a SceneTree even when called directly.
func run() -> void:
	if OS.get_environment("RRO_TEST_STREET")!="materials" or not OS.get_environment("RRO_TEST_URL"):
		printerr("Run node tools/three/check-commute-live.mjs --profile-street --materials to start the test district.")
		quit(1)
		return
	await super.run()
