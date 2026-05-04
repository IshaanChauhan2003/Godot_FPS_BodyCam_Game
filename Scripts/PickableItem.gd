extends Area3D

@export var item_name: String = "Item"
@export var item_type: String = "Misc"
@export var amount: int = 1
@export var color: Color = Color(0.8, 0.8, 1.0)

func _ready() -> void:
	add_to_group("pickable")
	if has_node("MeshInstance3D"):
		var mesh = $MeshInstance3D
		var material = StandardMaterial3D.new()
		material.albedo_color = color
		mesh.set_surface_override_material(0, material)

func pick(player: Node) -> void:
	if player.has_method("_add_to_inventory"):
		player._add_to_inventory(item_name, amount)
	queue_free()
