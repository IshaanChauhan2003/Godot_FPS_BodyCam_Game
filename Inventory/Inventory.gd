extends Node

const MAX_SLOTS := 8
const MAX_STACK := 4

var slots: Array = []

func _ready():
	# Create empty slots
	for i in MAX_SLOTS:
		slots.append(null)

	# Slot 0 = Gun (fixed)
	slots[0] = {
		"id": "Gun",
		"count": 1,
		"fixed": true
	}

func add_item(item_id: String) -> bool:
	# Try stacking
	for i in slots.size():
		var slot = slots[i]
		if slot and slot.id == item_id and slot.count < MAX_STACK:
			slot.count += 1
			return true

	# Find empty slot
	for i in slots.size():
		if slots[i] == null:
			slots[i] = {
				"id": item_id,
				"count": 1
			}
			return true

	return false

func remove_item(index: int):
	if slots[index] == null:
		return

	if slots[index].count > 1:
		slots[index].count -= 1
	else:
		slots[index] = null

func can_drop(index: int) -> bool:
	if slots[index] == null:
		return false
	return !slots[index].get("fixed", false)
