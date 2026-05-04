extends CharacterBody3D

# ── Stats ────────────────────────────────────────────────────────────
@export var max_health: int = 100
var health: int = 100
@export var damage: int = 50
@export var speed: float = 4.5
@export var detection_range: float = 30.0 # Reduced from 50 for more natural detection
@export var attack_range: float = 1.8

# Mixamo FBX usually needs 180 degrees rotation offset
@export var visual_rotation_offset: float = 180.0 

# ── State Machine ────────────────────────────────────────────────────
enum State { IDLE, SCREAM, CHASE, ATTACK, LOST, RETURN, DEATH }
var current_state: State = State.IDLE

# ── Optimization & Pathing ───────────────────────────────────────────
var path_update_time: float = 0.2 # Update path every 200ms
var path_timer: float = 0.0
var rotation_speed: float = 8.0

# ── References ───────────────────────────────────────────────────────
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var visuals: Node3D = $Visuals
var animation_player: AnimationPlayer = null
var detection_ray: RayCast3D

# NOTE: Changed type to Node3D to prevent "Player class not found" errors, 
# you can change it back to Player if you have a class_name Player script.
var player: Node3D = null 
var spawn_position: Vector3
var is_dead: bool = false

const GRAVITY = 15.0

# ── Animation Mapping ────────────────────────────────────────────────
var anim_map = {
	"idle": "zombie/idle",
	"run": "zombie/run",
	"scream": "zombie/scream",
	"punch": "zombie/punch",
	"death": "zombie/death"
}

# ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	add_to_group("enemy")
	spawn_position = global_position
	health = max_health
	
	# Create Detection RayCast
	detection_ray = RayCast3D.new()
	detection_ray.enabled = true
	detection_ray.collision_mask = 1 # Static geometry and Player
	add_child(detection_ray)
	
	# Find player
	player = get_tree().get_first_node_in_group("player")
	
	# Build the Animation Library from separate FBX files
	_build_animation_library()
	
	# FIX: Wait one physics frame so the NavigationServer is fully initialized
	# before attempting to request a path.
	await get_tree().physics_frame
	
	_enter_state(State.IDLE)

func _build_animation_library() -> void:
	animation_player = _find_animation_player(visuals)
	if not animation_player: return
		
	var library = AnimationLibrary.new()
	animation_player.add_animation_library("zombie", library)
	
	_import_anim_from_fbx("idle", "res://Enemies/Zombie Idle.fbx", library)
	_import_anim_from_fbx("run", "res://Enemies/Zombie Running.fbx", library)
	_import_anim_from_fbx("scream", "res://Enemies/Zombie Scream.fbx", library)
	_import_anim_from_fbx("punch", "res://Enemies/Zombie Punching.fbx", library)
	_import_anim_from_fbx("death", "res://Enemies/Zombie Death.fbx", library)

func _import_anim_from_fbx(anim_name: String, fbx_path: String, library: AnimationLibrary) -> void:
	if not FileAccess.file_exists(fbx_path): return
	var res = load(fbx_path)
	if not res: return
	var scene = res.instantiate()
	var player_in_fbx = _find_animation_player(scene)
	if player_in_fbx:
		var anim_list = player_in_fbx.get_animation_list()
		if anim_list.size() > 0:
			var actual_anim_name = anim_list[0]
			for a in anim_list:
				if a != "RESET":
					actual_anim_name = a
					break
			var animation = player_in_fbx.get_animation(actual_anim_name)
			library.add_animation(anim_name, animation)
	scene.queue_free()

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer: return node
	for i in range(node.get_child_count()):
		var found = _find_animation_player(node.get_child(i))
		if found: return found
	return null

# ─────────────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	if is_dead: return
	
	# FIX: Apply Gravity. Removed the `velocity.y = 0` else condition 
	# to stop the CharacterBody from gluing itself to the floor geometry.
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	match current_state:
		State.IDLE: 
			velocity.x = 0
			velocity.z = 0
			_state_idle()
		State.CHASE: _state_chase(delta)
		State.ATTACK: _state_attack(delta)
		State.RETURN: _state_return(delta)
		
	move_and_slide()

# ── State Logic ──────────────────────────────────────────────────────

func _enter_state(new_state: State) -> void:
	current_state = new_state
	
	match current_state:
		State.IDLE: _play_anim("idle")
		State.SCREAM:
			velocity = Vector3.ZERO
			_look_at_target(player.global_position if player else Vector3.ZERO, 1.0) # Snap look during scream
			var wait_time = _play_anim("scream")
			get_tree().create_timer(wait_time).timeout.connect(func(): 
				if current_state == State.SCREAM and not is_dead: 
					_enter_state(State.CHASE)
			)
		State.CHASE: _play_anim("run")
		State.ATTACK:
			velocity = Vector3.ZERO
			_play_anim("punch")
			_look_at_target(player.global_position if player else Vector3.ZERO, 1.0)
		State.LOST:
			velocity = Vector3.ZERO
			var wait_time = _play_anim("scream") # Reuse scream for lost
			get_tree().create_timer(wait_time).timeout.connect(func(): 
				if current_state == State.LOST and not is_dead: 
					_enter_state(State.RETURN)
			)
		State.RETURN: _play_anim("run")
		State.DEATH:
			is_dead = true
			velocity = Vector3.ZERO
			collision_layer = 0 # No more collisions
			_play_anim("death")
			get_tree().create_timer(3.0).timeout.connect(func(): 
				if animation_player: 
					animation_player.pause()
			)

func _play_anim(key: String) -> float:
	if not animation_player:
		return 1.0

	var full_name: String = anim_map[key]
	if not animation_player.has_animation(full_name):
		return 1.0

	var anim: Animation = animation_player.get_animation(full_name)

	# Loop movement animations, keep action animations one-shot
	if key == "idle" or key == "run":
		anim.loop_mode = Animation.LOOP_LINEAR
	else:
		anim.loop_mode = Animation.LOOP_NONE

	animation_player.play(full_name)
	return anim.length

func _state_idle() -> void:
	if _can_see_player():
		_enter_state(State.SCREAM)

func _state_chase(_delta: float) -> void:
	if not _player_in_range(detection_range):
		_enter_state(State.LOST)
		return
	if _player_in_range(attack_range):
		_enter_state(State.ATTACK)
		return
	_move_towards(player.global_position, _delta)

var attack_cooldown: float = 1.5
var attack_timer: float = 0.0

func _state_attack(delta: float) -> void:
	attack_timer -= delta
	if not _player_in_range(attack_range + 0.5):
		if not animation_player.is_playing() or animation_player.current_animation != anim_map["punch"]:
			_enter_state(State.CHASE)
			return
	if attack_timer <= 0:
		_perform_attack_damage()
		attack_timer = attack_cooldown
		_look_at_target(player.global_position if player else Vector3.ZERO, 1.0)

func _perform_attack_damage() -> void:
	# Added a has_method check just to be safe if typing was changed
	if _player_in_range(attack_range + 0.5) and player:
		if player.has_method("take_damage"):
			player.take_damage(damage)

func _state_return(_delta: float) -> void:
	if _can_see_player():
		_enter_state(State.SCREAM)
		return
	if global_position.distance_to(spawn_position) < 1.0:
		_enter_state(State.IDLE)
		return
	_move_towards(spawn_position, _delta)

# ── Helper Functions ─────────────────────────────────────────────────

func _player_in_range(dist: float) -> bool:
	if not player: return false
	return global_position.distance_to(player.global_position) <= dist

func _can_see_player() -> bool:
	if not player: return false
	if not _player_in_range(detection_range): return false
	
	# Line of Sight Check
	detection_ray.global_position = global_position + Vector3.UP * 1.5 # From head height
	detection_ray.target_position = detection_ray.to_local(player.global_position + Vector3.UP * 1.0)
	detection_ray.force_raycast_update()
	
	if detection_ray.is_colliding():
		var col = detection_ray.get_collider()
		return col == player
		
	return false

func _move_towards(target_pos: Vector3, delta: float) -> void:
	path_timer -= delta
	if path_timer <= 0:
		nav_agent.target_position = target_pos
		path_timer = path_update_time
	
	# Skip if navigation isn't ready or finished
	if nav_agent.is_navigation_finished():
		# Gently slow down if we reached the target
		velocity.x = move_toward(velocity.x, 0, speed * delta * 5.0)
		velocity.z = move_toward(velocity.z, 0, speed * delta * 5.0)
		return
	
	var next_path_pos = nav_agent.get_next_path_position()
	var dir = (next_path_pos - global_position)
	
	# Calculate direction strictly on XZ plane for full horizontal speed
	dir.y = 0 
	if dir.length_squared() > 0.001:
		dir = dir.normalized()
		
		_look_at_target(next_path_pos, delta * rotation_speed)
		
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		# Path point is directly above/below or on us
		velocity.x = move_toward(velocity.x, 0, speed * delta)
		velocity.z = move_toward(velocity.z, 0, speed * delta)

func _look_at_target(target: Vector3, weight: float = 1.0) -> void:
	if target.is_equal_approx(global_position): return
	
	# Calculate desired rotation
	var local_target = target
	local_target.y = global_position.y
	
	# Determine current and target rotation
	var current_quat = quaternion
	var target_basis = Basis.looking_at(local_target - global_position, Vector3.UP)
	var target_quat = target_basis.get_rotation_quaternion()
	
	# Interpolate for smoothness
	quaternion = current_quat.slerp(target_quat, weight)
	
	# Apply visual offset (Mixamo fix)
	visuals.rotation.y = deg_to_rad(visual_rotation_offset)

func take_damage(amount: int) -> void:
	if is_dead: return
	health -= amount
	_flash_red()
	if health <= 0:
		_enter_state(State.DEATH)
	elif current_state == State.IDLE:
		_enter_state(State.SCREAM)

func _flash_red() -> void:
	var meshes = _find_all_meshes(visuals)
	for m in meshes:
		var tween = get_tree().create_tween()
		tween.tween_property(m, "scale", Vector3(1.1, 1.1, 1.1), 0.1)
		tween.parallel().tween_property(m, "transparency", 0.5, 0.1)
		tween.tween_property(m, "scale", Vector3(1.0, 1.0, 1.0), 0.1)
		tween.parallel().tween_property(m, "transparency", 0.0, 0.1)

func _find_all_meshes(node: Node) -> Array:
	var arr = []
	if node is MeshInstance3D: arr.append(node)
	for i in range(node.get_child_count()):
		arr.append_array(_find_all_meshes(node.get_child(i)))
	return arr
