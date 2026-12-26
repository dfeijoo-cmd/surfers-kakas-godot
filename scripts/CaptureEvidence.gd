extends Node
class_name CaptureEvidence

## Lightweight visual evidence capture runner triggered via `-- --capture-evidence`.
## Captures 3 real PNG screenshots from distinct camera angles/distances and exits cleanly.

@export var camera_path: NodePath = NodePath("../MainCamera")
@export var runner_path: NodePath = NodePath("../Runner")

var _enabled: bool = false
var _output_dir: String = ""


func _ready() -> void:
	var all_args: PackedStringArray = OS.get_cmdline_user_args()
	all_args.append_array(OS.get_cmdline_args())

	for arg in all_args:
		if arg == "--capture-evidence":
			_enabled = true
		elif arg.begins_with("--evidence-dir="):
			_output_dir = arg.trim_prefix("--evidence-dir=")

	if not _enabled:
		set_process(false)
		return

	if _output_dir.is_empty():
		_output_dir = ProjectSettings.globalize_path("res://screenshots")

	DirAccess.make_dir_recursive_absolute(_output_dir)
	call_deferred("_run_capture_sequence")


func _run_capture_sequence() -> void:
	var camera: Camera3D = get_node_or_null(camera_path) as Camera3D
	var runner: RunnerController = get_node_or_null(runner_path) as RunnerController
	if camera == null:
		push_error("CaptureEvidence: MainCamera not found.")
		get_tree().quit(1)
		return

	# Allow initial frames for Mixamo animation, WorldBuilder, IBL sky, and ReflectionProbe bake
	for _i in range(14):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	# Shot 1: Default low behind-the-shoulders gameplay camera
	await _capture_shot("01_gameplay_chase.png")

	# Take over camera cleanly for angles 2 and 3
	if runner != null:
		runner.camera_override = true

	# Shot 2: Low 3/4 heroic front-side angle showcasing Mixamo runner, metallic train reflections & headlights
	camera.fov = 66.0
	camera.position = Vector3(2.8, 1.95, -5.8)
	camera.look_at(Vector3(-0.9, 1.45, -18.5), Vector3.UP)
	for _j in range(5):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await _capture_shot("02_hero_train_quarter.png")

	# Shot 3: Elevated urban-canyon overview showing viaduct, trains, billboards, skyline & lower avenue traffic
	camera.fov = 74.0
	camera.position = Vector3(-9.5, 11.2, 13.5)
	camera.look_at(Vector3(0.5, 1.2, -32.0), Vector3.UP)
	for _k in range(5):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await _capture_shot("03_elevated_overview.png")

	print("CaptureEvidence: Completed 3 visual evidence captures in %s" % _output_dir)
	get_tree().quit(0)


func _capture_shot(filename: String) -> void:
	var tex: ViewportTexture = get_viewport().get_texture()
	if tex == null:
		push_warning("CaptureEvidence: ViewportTexture unavailable (headless dummy renderer?).")
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		push_warning("CaptureEvidence: Empty image for %s" % filename)
		return
	var full_path: String = _output_dir.path_join(filename)
	var err: Error = img.save_png(full_path)
	if err != OK:
		push_error("CaptureEvidence: Failed saving %s (err=%d)" % [full_path, err])
	else:
		print("CaptureEvidence: Saved %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])
