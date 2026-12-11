extends RefCounted
## Presentation only; receives perceived events, not global enemy positions.
const Player = preload("res://voxel3d/o01_action_player.gd")
var clip := "idle"
var time := 0.0
var quiet := 0.0
var pending_noise := false
var noise_yaw := 0.0
var noise_age := 0.0
var body_yaw := NAN

func switch(name: String) -> void:
	if name!=clip:
		clip=name
		time=0.0

func hear(world_yaw: float) -> void:
	if is_finite(world_yaw):
		pending_noise=true
		noise_yaw=world_yaw
		noise_age=0.0

func update(delta: float,busy: bool,water: bool,moving: bool,threat: bool,threat_yaw: float,heading: float) -> void:
	var dt := clampf(delta,0.0,0.1)
	time+=dt
	noise_age+=dt
	if noise_age>1.8: pending_noise=false
	body_yaw=NAN
	if busy:
		switch("idle")
		quiet=0.0
		return
	if water:
		switch("swim" if moving else "tread")
		pending_noise=false
		return
	if threat:
		quiet=0.0
		pending_noise=false
		body_yaw=threat_yaw
		if clip not in ["startle","guard"]: switch("startle")
		if clip=="startle" and time>=Player.duration(clip): switch("guard")
		return
	quiet+=dt
	if clip in ["guard","startle"]:
		if quiet>=0.6: switch("relax")
	elif pending_noise and not clip.begins_with("listen") and clip!="search":
		pending_noise=false
		var relative := wrapf(noise_yaw-heading,-PI,PI)
		switch("listen_left" if relative<0.0 else "listen_right")
	elif clip.begins_with("listen") and time>=Player.duration(clip):
		switch("search")
	elif clip in ["search","relax"] and time>=Player.duration(clip):
		switch("idle")
	elif clip in ["swim","tread"]:
		switch("idle")
	if clip.begins_with("listen"):
		var relative := wrapf(noise_yaw-heading,-PI,PI)
		if absf(relative)>deg_to_rad(53.0):
			body_yaw=noise_yaw-signf(relative)*deg_to_rad(53.0)

func sample_time() -> float:
	var length := Player.duration(clip)
	if length<=0.0: return 0.0
	return fposmod(time,length) if clip in ["idle","guard","swim","tread"] else minf(time,length)
