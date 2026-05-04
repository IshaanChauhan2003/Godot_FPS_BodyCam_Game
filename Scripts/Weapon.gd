extends Node3D

@export var max_ammo: int = 12
var current_ammo: int = 12

@export var fire_sfx: AudioStream = preload("res://Assets/SFX/Fire.mp3")
@export var fire_empty_sfx: AudioStream = preload("res://Assets/SFX/Fire_EMPTY.mp3")
@export var reload_sfx: AudioStream = preload("res://Assets/SFX/Reload.mp3")
@export var jump_sfx: AudioStream = preload("res://Assets/SFX/Jump.mp3")
@export var jump_end_sfx: AudioStream = preload("res://Assets/SFX/Jump_END.mp3")

@onready var animation_player: AnimationPlayer = $playerArms/AnimationPlayer
@onready var player: Player = owner # Typed as Player

var is_reloading: bool = false
var is_firing: bool = false
var _fire_sfx_player: AudioStreamPlayer
var _reload_sfx_player: AudioStreamPlayer
var _jump_sfx_player: AudioStreamPlayer
var _jump_end_sfx_player: AudioStreamPlayer

func _ready() -> void:
	current_ammo = max_ammo
	_setup_sfx_players()
	animation_player.animation_finished.connect(_on_animation_finished)
	_play_idle()

func _input(event: InputEvent) -> void:
	if is_reloading:
		return
		
	if event.is_action_pressed("shoot") and not is_firing:
		_fire()
		
	if event.is_action_pressed("reload") and current_ammo < max_ammo:
		if player.reserve_ammo > 0:
			_reload()
		else:
			print("No reserve ammo!")

func _process(_delta: float) -> void:
	if is_reloading or is_firing:
		return
		
	_handle_movement_animations()

func _fire() -> void:
	is_firing = true
	player.apply_fire_recoil()
	if current_ammo > 0:
		_play_sfx(_fire_sfx_player, fire_sfx)
		current_ammo -= 1
		player.update_hud()
		animation_player.play("Pistol_FIRE", -1, 1.5)
		
		# Perform hit detection
		_hit_scan()
	else:
		_play_sfx(_fire_sfx_player, fire_empty_sfx)
		animation_player.play("Pistol_FIRE_EMPTY", -1, 1.5)

func _hit_scan() -> void:
	var space_state = get_world_3d().direct_space_state
	var cam = player.camera
	var center = get_viewport().get_visible_rect().size / 2
	
	var from = cam.project_ray_origin(center)
	var to = from + cam.project_ray_normal(center) * 500.0 # 500 meters range
	
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player]
	
	var result = space_state.intersect_ray(query)
	if result:
		var target = result.collider
		if target.has_method("take_damage"):
			target.take_damage(20)
			print("CRITICAL: Hit Enemy %s! Dealt 20 damage." % target.name)
		else:
			print("Hit: %s (Environment)" % target.name)

func _reload() -> void:
	is_reloading = true
	_play_sfx(_reload_sfx_player, reload_sfx)
	animation_player.play("Pistol_RELOAD", -1, 1.2)
	await animation_player.animation_finished
	
	var needed = max_ammo - current_ammo
	var to_add = min(needed, player.reserve_ammo)
	
	current_ammo += to_add
	player.reserve_ammo -= to_add
	player.update_hud()
	
	print("Reloaded. Mag: %d, Reserve: %d" % [current_ammo, player.reserve_ammo])
	is_reloading = false

func _setup_sfx_players() -> void:
	_fire_sfx_player = AudioStreamPlayer.new()
	_reload_sfx_player = AudioStreamPlayer.new()
	_jump_sfx_player = AudioStreamPlayer.new()
	_jump_end_sfx_player = AudioStreamPlayer.new()
	add_child(_fire_sfx_player)
	add_child(_reload_sfx_player)
	add_child(_jump_sfx_player)
	add_child(_jump_end_sfx_player)

func _play_sfx(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if not stream:
		push_warning("Weapon SFX stream is not assigned")
		return
	player.stream = stream
	player.play()
	print_debug("Playing Weapon SFX", stream)

func _handle_movement_animations() -> void:
	var suffix = _get_ammo_suffix()

	if not player.is_grounded():
		var jump_anim = "Pistol_JUMP" + suffix
		if not animation_player.current_animation.begins_with("Pistol_JUMP"):
			animation_player.play(jump_anim)
			_play_sfx(_jump_sfx_player, jump_sfx)
		return

	if animation_player.current_animation.begins_with("Pistol_JUMP"):
		_play_jump_end()
		return

	if animation_player.current_animation.begins_with("Pistol_JUMP_END"):
		return

	var speed = player.velocity.length()
	if speed > 0.1:
		if player.is_sprinting():
			animation_player.play("Pistol_RUN" + suffix)
		else:
			animation_player.play("Pistol_WALK" + suffix)
	else:
		_play_idle()

func _play_jump_end() -> void:
	var suffix = _get_ammo_suffix()
	var end_anim = "Pistol_JUMP_END" + suffix
	if animation_player.current_animation != end_anim:
		animation_player.play(end_anim)
		_play_sfx(_jump_end_sfx_player, jump_end_sfx)

func _get_ammo_suffix() -> String:
	return "_EMPTY" if current_ammo == 0 else ""

func _play_idle() -> void:
	var suffix = _get_ammo_suffix()
	# To avoid restarting IDLE animation every frame if we are already playing it
	if animation_player.current_animation != "Pistol_IDLE" + suffix:
		animation_player.play("Pistol_IDLE" + suffix)

func _on_animation_finished(anim_name: String) -> void:
	if anim_name.begins_with("Pistol_FIRE"):
		is_firing = false
		_play_idle()
	elif anim_name.begins_with("Pistol_JUMP_END"):
		_handle_movement_animations()
	elif anim_name == "Pistol_JUMP" or anim_name == "Pistol_JUMP_EMPTY":
		_play_jump_end()
