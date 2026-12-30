extends SceneTree
## Renders still views of the game and reports the frame time.
## godot --path . -s tools/capture.gd -- <out dir> <name:x,z,height,yaw,pitch[,hour]>...

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	print("load ", Time.get_ticks_msec() - t0, " ms on ", RenderingServer.get_video_adapter_name())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main.get_node("HUD").hide()
	main.player.set_physics_process(false)
	# Software rendering takes seconds per frame: keep only what is needed to settle.
	var frames := 2 if "llvmpipe" in RenderingServer.get_video_adapter_name() else 20
	for a in args.slice(1):
		var p := a.get_slice(":", 1).split_floats(",")
		var pl: Player = main.player
		pl.position = Vector3(p[0], main.DATA.height_at(p[0], p[1]) + p[2] - Player.EYE, p[1])
		pl.rotation_degrees.y = p[3]
		pl.camera.rotation_degrees.x = p[4]
		if p.size() > 5:
			main.daylight._now = Daylight.HOURS[int(p[5])].duplicate()
			main.daylight._apply()
		for _f in frames:
			await process_frame
		var t := Time.get_ticks_usec()
		for _f in frames:
			await process_frame
		var ms := (Time.get_ticks_usec() - t) / (1000.0 * frames)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg(args[0].path_join(a.get_slice(":", 0) + ".jpg"), 0.9)
		print("%s %.1f ms/frame, %d draws, %d k tris" % [a, ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()
