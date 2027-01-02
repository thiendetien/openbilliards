# Copyright (c) 2026 Bida Sim fork authors.
#
# ball_paint.gd — the paint of the game's own balls as pictures, for tools/blender/stills.py:
#   godot --path . --script res://tools/ball_paint.gd -- <folder>      -> <folder>/ball_0.png ... ball_15.png
extends SceneTree

const FINE := 2


func _init() -> void:
	await process_frame
	var dir := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dir)
	for id in 16:
		var vp := SubViewport.new()
		vp.size = Vector2i(BallTextures.W, BallTextures.H) * FINE
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.msaa_2d = Viewport.MSAA_4X
		var c := Control.new()
		c.scale = Vector2.ONE * FINE
		vp.add_child(c)
		BallTextures._paint(c, id)
		root.add_child(vp)
		for i in 2:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/ball_%d.png" % [dir, id])
		vp.queue_free()
	quit()
