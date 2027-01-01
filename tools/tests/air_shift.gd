extends SceneTree
## Jumps taken leaning: the middle of the bike must follow its speed, without any sideways step.
func _initialize(): _run.call_deferred()
func _run():
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var b: Motorcycle=m.moto
	while m._scout: await process_frame
	b.mount(m.player); b.collision_mask=0
	for c in [["droit",0.0,0.0],["penche en virage",.5,0.0],["whip",0.0,1.0],["penche et whip",-.5,1.0]]:
		b.place(Vector3(-15,0,-42),.8); b.velocity=-b.global_basis.z*14
		for i in 5: await physics_frame
		b.lean=c[1]; b._rise=6.0; Input.action_press("bike_left",c[2]); Input.action_press("bike_whip",c[2]); await process_frame
		var last=null; var cam=null; var step:=0.0; var view:=0.0; var n:=0; var after:=0; var flew:=false
		while after<20 and n<300 and not b.crashed:
			await physics_frame; m._process(1.0/120.0); n+=1; flew=flew or not b.grounded
			if n==60: Input.action_release("bike_left"); Input.action_release("bike_whip")
			if flew and b.grounded: after+=1
			var at: Vector3=b.model.global_transform*Vector3(0,.55,0); var eye: Vector3=b.rider.camera.global_position; var side:=b.velocity.cross(Vector3.UP).normalized()
			if last!=null: step=maxf(step,absf((at-last-b.velocity/120.0).dot(side))); view=maxf(view,absf((eye-cam-b.velocity/120.0).dot(side)))
			last=at; cam=eye
		print(c[0],": plus grand ecart lateral en une image: moto ",snappedf(step*100,.1)," cm, camera ",snappedf(view*100,.1)," cm, vol ",flew,", chute ",b.crashed); Input.action_release("bike_left")
	quit()
