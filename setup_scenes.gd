extends SceneTree

func _init():
	print("Building scenes...")
	_build_world()
	_build_player()
	print("Finished building scenes.")
	quit()

func _build_world():
	var world = Node3D.new()
	world.name = "World"
	
	var dir = DirAccess.open("res://")
	if not dir.dir_exists("World"):
		dir.make_dir("World")
	
	# Light
	var light = DirectionalLight3D.new()
	light.name = "DirectionalLight3D"
	light.shadow_enabled = true
	var current_t = light.transform
	current_t.basis = current_t.basis.rotated(Vector3(1, 0, 0), deg_to_rad(-60))
	light.transform = current_t
	world.add_child(light)
	light.owner = world
	
	# Environment
	var env = WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env_res.sky = sky
	env.environment = env_res
	world.add_child(env)
	env.owner = world
	
	# Ground
	var ground = StaticBody3D.new()
	ground.name = "Ground"
	world.add_child(ground)
	ground.owner = world
	
	var coll = CollisionShape3D.new()
	coll.name = "CollisionShape3D"
	var shape = BoxShape3D.new()
	shape.size = Vector3(100, 1, 100)
	coll.shape = shape
	coll.position.y = -0.5
	ground.add_child(coll)
	coll.owner = world
	
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "MeshInstance3D"
	var mesh = BoxMesh.new()
	mesh.size = Vector3(100, 1, 100)
	mesh_inst.mesh = mesh
	mesh_inst.position.y = -0.5
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.4, 0.2)
	mesh.material = mat
	ground.add_child(mesh_inst)
	mesh_inst.owner = world
	
	var packed_scene = PackedScene.new()
	packed_scene.pack(world)
	ResourceSaver.save(packed_scene, "res://World/World.tscn")
	print("Saved World.tscn")

func _build_player():
	var player = CharacterBody3D.new()
	player.name = "Player"
	var player_script = load("res://Scripts/Player.gd")
	if player_script:
		player.set_script(player_script)
		
	# Collision
	var coll = CollisionShape3D.new()
	coll.name = "CollisionShape3D"
	var shape = CapsuleShape3D.new()
	coll.shape = shape
	coll.position.y = 1.0 # Lift half capsule height
	player.add_child(coll)
	coll.owner = player
	
	# Chest Pivot
	var chest_pivot = Node3D.new()
	chest_pivot.name = "ChestPivot"
	chest_pivot.position.y = 1.1 # Chest height
	player.add_child(chest_pivot)
	chest_pivot.owner = player
	
	# Camera
	var camera = Camera3D.new()
	camera.name = "Camera3D"
	chest_pivot.add_child(camera)
	camera.owner = player
	
	# Weapon script node
	var weapon = Node3D.new()
	weapon.name = "Weapon"
	var weapon_script = load("res://Scripts/Weapon.gd")
	if weapon_script:
		weapon.set_script(weapon_script)
	camera.add_child(weapon)
	weapon.owner = player
	
	# Arms model
	var arms_scene = load("res://Player/playerArms.glb") as PackedScene
	if arms_scene:
		var arms = arms_scene.instantiate()
		arms.name = "playerArms"
		# Needs positioning so we can see it in camera. 1st person arms are usually pulled back/down.
		arms.position = Vector3(0.0, -1.5, 0.2) 
		var basis = Basis()
		basis = basis.rotated(Vector3(0, 1, 0), PI) # Turn around if it faces wrong way
		arms.transform.basis = basis
		weapon.add_child(arms)
		arms.owner = player
		# Recursively set owner for inherited scene root! Wait, the instantiated node itself should get an owner
	else:
		print("Warning: playerArms.glb not found!")
		
	# BodyCamLight
	var light_pivot = Node3D.new()
	light_pivot.name = "BodyCamLight"
	camera.add_child(light_pivot)
	light_pivot.owner = player
	
	var cyl = MeshInstance3D.new()
	cyl.name = "LanternMesh"
	var cmesh = CylinderMesh.new()
	cmesh.top_radius = 0.05
	cmesh.bottom_radius = 0.05
	cmesh.height = 0.2
	cyl.mesh = cmesh
	cyl.position = Vector3(0.2, -0.1, -0.1) # Next to camera, right, down, forward slightly
	# Rotate so cylinder points forward
	cyl.transform.basis = Basis().rotated(Vector3(1, 0, 0), deg_to_rad(90))
	light_pivot.add_child(cyl)
	cyl.owner = player
	
	var spot = SpotLight3D.new()
	spot.name = "SpotLight3D"
	spot.spot_range = 50.0
	spot.position = Vector3(0.2, -0.1, -0.2)
	light_pivot.add_child(spot)
	spot.owner = player
	
	var packed_scene = PackedScene.new()
	packed_scene.pack(player)
	ResourceSaver.save(packed_scene, "res://Player/Player.tscn")
	print("Saved Player.tscn")
