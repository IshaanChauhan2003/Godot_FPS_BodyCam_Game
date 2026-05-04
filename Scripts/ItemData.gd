extends Resource
class_name ItemData

@export var name: String = ""
@export var id: String = "" # Used in inventory slots
@export var type: String = "Generic"
@export var amount: int = 1
@export var effect_value: float = 0.0 # e.g., Heal amount or Ammo amount
@export var color: Color = Color.WHITE
