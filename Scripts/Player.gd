extends CharacterBody3D
class_name Player

# ── Movement constants ───────────────────────────────────────────────
const WALK_SPEED        := 4.5
const SPRINT_SPEED      := 8.0
const JUMP_VELOCITY     := 8.2
const GRAVITY           := 22.0
const MOUSE_SENSITIVITY := 0.0022

# ── Camera wobble ────────────────────────────────────────────────────
const WALK_BOB_SPEED    := 8.0
const WALK_BOB_AMOUNT   := 0.008
const RUN_BOB_SPEED     := 14.0
const RUN_BOB_AMOUNT    := 0.018

# ── Camera shake (random jitter while sprinting) ─────────────────────
const SPRINT_SHAKE_AMOUNT := 0.00
# ── Movement sound effects ───────────────────────────────────────────
@export var walk_sfx: AudioStream = preload("res://Assets/SFX/Walking.mp3")
@export var walk_Breath_sfx: AudioStream = preload("res://Assets/SFX/Walk_BREATHING.mp3")
@export var run_sfx: AudioStream = preload("res://Assets/SFX/Running.mp3")
@export var run_Breath_sfx: AudioStream = preload("res://Assets/SFX/Running_BREATHING.mp3")
@export var idle_breath_sfx: AudioStream = preload("res://Assets/SFX/Idle_BREATHING.mp3")
@export var pick_sfx: AudioStream = preload("res://Assets/SFX/Pick.mp3")
# ── Recoil / fire push effect ─────────────────────────────────────────
const FIRE_RECOIL_AMOUNT        := 0.06
const FIRE_RECOIL_SIDE_SHAKE    := 0.01
const FIRE_RECOIL_RECOVER_SPEED := 12.0
# ── Pitch clamp ──────────────────────────────────────────────────────
const PITCH_MIN := -80.0
const PITCH_MAX :=  75.0

# ── Node refs ────────────────────────────────────────────────────────
@onready var chest_pivot : Node3D   = $ChestPivot
@onready var camera      : Camera3D = $ChestPivot/Camera3D
@onready var weapon      : Node3D   = $ChestPivot/Camera3D/Weapon
@onready var hud_pickup_hint: Label = $HUD/PickupHint
@onready var inventory_ui = $HUD/InventoryUi
@onready var battery_segments_container = $CameraHUD/BottomLeft/Battery/Segments
@onready var ammo_container = $CameraHUD/BottomLeft/AmmoContainer
@onready var rec_dot = $CameraHUD/REC_Container/Dot
var _pickup_animation_player: AnimationPlayer
var current_pickup_target: Node = null
@onready var inventory = $Inventory

# ── State ────────────────────────────────────────────────────────────
var _pitch           := 0.0
var _bob_time        := 0.0
var _is_sprinting    := false
var _is_grounded     := false
var _move_direction  := Vector3.ZERO
var _recoil_offset   := Vector3.ZERO

enum MovementState { IDLE, WALK, RUN }
var _movement_state := MovementState.IDLE
var _walk_sfx_player: AudioStreamPlayer
var _walk_breath_sfx_player: AudioStreamPlayer
var _run_sfx_player: AudioStreamPlayer
var _run_breath_sfx_player: AudioStreamPlayer
var _idle_breath_sfx_player: AudioStreamPlayer
var _pickup_sfx_player: AudioStreamPlayer

# ── Stats ────────────────────────────────────────────────────────────
var health: int = 100
var max_health: int = 100
var reserve_ammo: int = 0
var is_dead: bool = false

# ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	add_to_group("player")
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	set_process_input(true)
	if not inventory:
		push_error("Player.gd: Missing Inventory node on Player")
	if not inventory_ui:
		push_error("Player.gd: Missing InventoryUi node under HUD")
	print("Player.gd ready, inventory_ui=", inventory_ui, "inventory=", inventory)
	_setup_movement_sfx_players()
	_update_movement_sfx()
	_setup_pickup_animation_player()
	update_hud()

# ─────────────────────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_handle_mouse_look(event.relative)
	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if event.is_action_pressed("pickup") and current_pickup_target:
		_pick_item(current_pickup_target)

	if event.is_action_pressed("ui_inventory"):
		_toggle_inventory()

# ─────────────────────────────────────────────────────────────────────
func _handle_mouse_look(delta: Vector2) -> void:
	# Horizontal — rotate the whole body so weapon follows
	rotate_y(-delta.x * MOUSE_SENSITIVITY)
	# Vertical — only the chest pivot tilts
	_pitch = clamp(_pitch - delta.y * MOUSE_SENSITIVITY,
				   deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	chest_pivot.rotation.x = _pitch

# ─────────────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	_is_grounded = is_on_floor()

	# ── Gravity ──
	if not _is_grounded:
		velocity.y -= GRAVITY * delta

	# ── Jump ──
	if Input.is_action_just_pressed("jump") and _is_grounded:
		velocity.y = JUMP_VELOCITY


	# ── Sprint (only while on ground and moving) ──
	_is_sprinting = Input.is_action_pressed("sprint")

	# ── Directional movement ──
	var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_move_direction = (transform.basis * Vector3(raw.x, 0, raw.y)).normalized()

	var speed := SPRINT_SPEED if (_is_sprinting and _is_grounded) else WALK_SPEED

	if _move_direction != Vector3.ZERO:
		velocity.x = _move_direction.x * speed
		velocity.z = _move_direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()
	_update_movement_sfx()
	_apply_camera_bob(delta)
	_update_pickup_target()
	_update_rec_blink(delta)

var _rec_timer: float = 0.0
func _update_rec_blink(delta: float):
	_rec_timer += delta
	# Smooth fade - cycle every 1 second
	var alpha = (sin(_rec_timer * PI * 2.0) + 1.0) / 2.0
	rec_dot.modulate.a = alpha

# ─────────────────────────────────────────────────────────────────────
func _apply_camera_bob(delta: float) -> void:
	var is_moving := _move_direction.length() > 0.1 and _is_grounded

	var bob_x := 0.0
	var bob_y := 0.0
	var shake_x := 0.0
	var shake_y := 0.0

	if is_moving:
		var bob_spd    := RUN_BOB_SPEED   if _is_sprinting else WALK_BOB_SPEED
		var bob_amt    := RUN_BOB_AMOUNT  if _is_sprinting else WALK_BOB_AMOUNT
		_bob_time += delta * bob_spd

		bob_x = sin(_bob_time) * bob_amt
		bob_y = absf(sin(_bob_time)) * bob_amt * 0.5

		if _is_sprinting:
			shake_x = randf_range(-SPRINT_SHAKE_AMOUNT, SPRINT_SHAKE_AMOUNT)
			shake_y = randf_range(-SPRINT_SHAKE_AMOUNT * 0.5, SPRINT_SHAKE_AMOUNT * 0.5)
	else:
		_bob_time = 0.0

	var target_position = Vector3(bob_x + shake_x, bob_y + shake_y, 0.0) + _recoil_offset
	camera.position = camera.position.lerp(target_position, 0.25)

	_recoil_offset = _recoil_offset.lerp(Vector3.ZERO, clamp(delta * FIRE_RECOIL_RECOVER_SPEED, 0.0, 1.0))

func _setup_movement_sfx_players() -> void:
	_walk_sfx_player = AudioStreamPlayer.new()
	_walk_breath_sfx_player = AudioStreamPlayer.new()
	_run_sfx_player = AudioStreamPlayer.new()
	_run_breath_sfx_player = AudioStreamPlayer.new()
	_idle_breath_sfx_player = AudioStreamPlayer.new()
	_pickup_sfx_player = AudioStreamPlayer.new()
	_walk_sfx_player.autoplay = false
	_walk_breath_sfx_player.autoplay = false
	_run_sfx_player.autoplay = false
	_run_breath_sfx_player.autoplay = false
	_idle_breath_sfx_player.autoplay = false
	_pickup_sfx_player.autoplay = false
	add_child(_walk_sfx_player)
	add_child(_walk_breath_sfx_player)
	add_child(_run_sfx_player)
	add_child(_run_breath_sfx_player)
	add_child(_idle_breath_sfx_player)
	add_child(_pickup_sfx_player)

func _setup_pickup_animation_player() -> void:
	_pickup_animation_player = _find_pickup_animation_player(weapon)
	if not _pickup_animation_player:
		print_debug("Pickup animation player not found in Weapon subtree")

func _find_pickup_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer and node.has_animation("pickup"):
		return node
	for i in range(node.get_child_count()):
		var child = node.get_child(i)
		var found = _find_pickup_animation_player(child)
		if found:
			return found
	return null

func _update_movement_sfx() -> void:
	var next_state = MovementState.IDLE
	if _move_direction.length() > 0.1 and _is_grounded:
		next_state = MovementState.RUN if _is_sprinting else MovementState.WALK

	if next_state == _movement_state:
		return

	_movement_state = next_state
	match _movement_state:
		MovementState.WALK:
			_play_loop_sfx(_walk_sfx_player, walk_sfx)
			_play_loop_sfx(_walk_breath_sfx_player, walk_Breath_sfx)
			_run_sfx_player.stop()
			_run_breath_sfx_player.stop()
			_idle_breath_sfx_player.stop()
		MovementState.RUN:
			_play_loop_sfx(_run_sfx_player, run_sfx)
			_play_loop_sfx(_run_breath_sfx_player, run_Breath_sfx)
			_walk_sfx_player.stop()
			_walk_breath_sfx_player.stop()
			_idle_breath_sfx_player.stop()
		MovementState.IDLE:
			_walk_sfx_player.stop()
			_walk_breath_sfx_player.stop()
			_run_sfx_player.stop()
			_run_breath_sfx_player.stop()
			_play_loop_sfx(_idle_breath_sfx_player, idle_breath_sfx)

func _play_loop_sfx(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if not stream:
		player.stop()
		return
	if player.stream != stream:
		player.stream = stream
	if not player.playing:
		player.play()
	print_debug("Playing movement SFX", stream)

func _play_pickup_animation() -> void:
	if not _pickup_animation_player:
		return
	if _pickup_animation_player.has_animation("pickup"):
		_pickup_animation_player.play("pickup")
	else:
		print_debug("Pickup animation not found on AnimationPlayer")

func _play_pickup_sound() -> void:
	if not pick_sfx:
		return
	_pickup_sfx_player.stream = pick_sfx
	_pickup_sfx_player.play()


func pickup_item(item_id):
	var success = inventory.add_item(item_id)

	if success:
		if current_pickup_target:
			current_pickup_target.queue_free()
		_play_pickup_sound()
	else:
		print("Inventory Full")

func drop_item(index: int):
	if !inventory.can_drop(index):
		return

	var item = inventory.slots[index]
	inventory.remove_item(index)

	# Spawn in world
	var scene_path = "res://Pickables/%s.tscn" % item.id
	var scene = load(scene_path) if FileAccess.file_exists(scene_path) else load("res://Pickables/PickableItem.tscn")
	
	var dropped = scene.instantiate()
	get_parent().add_child(dropped)
	
	# Position in front of player
	var forward = -camera.global_transform.basis.z
	var spawn_pos = global_transform.origin + forward * 1.5
	
	# Raycast down to find ground
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(spawn_pos + Vector3.UP * 2.0, spawn_pos + Vector3.DOWN * 5.0)
	var result = space_state.intersect_ray(query)
	
	if result:
		dropped.global_position = result.position + Vector3.UP * 0.1 # Slightly above ground
	else:
		dropped.global_position = spawn_pos

	

func _pick_item(item: Node) -> void:
	if not item:
		return
	_play_pickup_sound()
	_play_pickup_animation()
	if item.has_method("pick"):
		item.pick(self)
	else:
		var item_name = item.get("item_name") if item.has_method("get") else "Item"
		var amount = item.get("amount") if item.has_method("get") else 1
		_add_to_inventory(item_name, amount)
		item.queue_free()

func _update_pickup_target() -> void:
	var viewport = get_viewport()
	var screen_center = viewport.get_visible_rect().size * 0.5
	var from = camera.project_ray_origin(screen_center)
	var dir = camera.project_ray_normal(screen_center)
	var to = from + dir * 4.0
	var query = PhysicsRayQueryParameters3D.new()
	query.from = from
	query.to = to
	query.exclude = [self]
	query.collide_with_areas = true
	query.collision_mask = 1
	var result = get_world_3d().direct_space_state.intersect_ray(query)

	if result and result.collider and result.collider.is_in_group("pickable"):
		current_pickup_target = result.collider
		hud_pickup_hint.visible = true
		hud_pickup_hint.text = "Press E to pick %s" % current_pickup_target.get("item_name")
		return

	_clear_pickup_target()

func _clear_pickup_target() -> void:
	current_pickup_target = null
	hud_pickup_hint.visible = false

func _add_to_inventory(name: String, amount: int = 1) -> void:
	for i in amount:
		var success = inventory.add_item(name)

		if not success:
			print("Inventory Full")
			return

	print("Picked %s x%d" % [name, amount])

	inventory_ui.refresh()

func _use_item(index: int) -> void:
	var slot = inventory.slots[index]
	if slot == null: return

	var item_id = slot.id
	var consumed = false

	match item_id:
		"MedKit":
			if health < max_health:
				health = min(health + 50, max_health)
				print("Used MedKit. New HP: ", health)
				consumed = true
			else:
				print("Health already full!")
		"Ammo":
			reserve_ammo += 16
			print("Used Ammo. New Reserve: ", reserve_ammo)
			consumed = true
		"Battery":
			print("Used Battery")
			consumed = true

	if consumed:
		inventory.remove_item(index)
		inventory_ui.refresh()
		update_hud()

func update_hud():
	_update_battery_ui()
	_update_ammo_ui()

func _update_battery_ui():
	var segments = battery_segments_container.get_children()
	if segments.size() == 0: return
	
	var threshold := 100.0 / segments.size()
	for i in range(segments.size()):
		var segment = segments[i]
		var required_hp = (i + 1) * threshold
		segment.visible = health >= required_hp
		segment.color = Color.WHITE

func _update_ammo_ui():
	if not ammo_container: return
	
	# Clear existing
	for child in ammo_container.get_children():
		child.queue_free()
		
	if not weapon: return
	
	# Current Ammo Rectangles
	for i in range(weapon.current_ammo):
		var rect = ColorRect.new()
		rect.custom_minimum_size = Vector2(6, 20)
		rect.color = Color.WHITE
		ammo_container.add_child(rect)
	
	# Reserve Ammo Label (optional small text)
	if reserve_ammo > 0:
		var space = Control.new()
		space.custom_minimum_size = Vector2(10, 0)
		ammo_container.add_child(space)
		
		var label = Label.new()
		label.text = "+%d" % reserve_ammo
		label.add_theme_font_size_override("font_size", 14)
		ammo_container.add_child(label)

# ── Public getters used by Weapon.gd ─────────────────────────────────
func is_sprinting() -> bool:
	return _is_sprinting and _is_grounded and _move_direction.length() > 0.1

func is_grounded() -> bool:
	return _is_grounded

func get_move_direction() -> Vector3:
	return _move_direction

func apply_fire_recoil() -> void:
	_recoil_offset += Vector3(
		randf_range(-FIRE_RECOIL_SIDE_SHAKE, FIRE_RECOIL_SIDE_SHAKE),
		randf_range(-FIRE_RECOIL_SIDE_SHAKE, FIRE_RECOIL_SIDE_SHAKE),
		-FIRE_RECOIL_AMOUNT
	)

func _toggle_inventory():
	print("Toggle inventory called. Current visibility: ", inventory_ui.visible if inventory_ui else "N/A")
	if not inventory_ui:
		push_error("Player.gd: inventory_ui node not found")
		return
		
	inventory_ui.visible = !inventory_ui.visible
	
	if inventory_ui.visible:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		inventory_ui.refresh()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func take_damage(amount: int) -> void:
	if is_dead:
		return
		
	health -= amount
	update_hud()
	print("Player took %d damage. Current HP: %d" % [amount, health])
	
	if health <= 0:
		die()

func die() -> void:
	is_dead = true
	print("Player died!")
	# You can add game over screen or scene reload here
	# get_tree().reload_current_scene()
