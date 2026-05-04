extends Panel

signal slot_right_clicked(index: int)

@onready var label = $Count
var slot_index: int = -1

func set_index(index: int):
	slot_index = index

func set_item(item_id: String, count: int):
	label.text = "%s\nx%d" % [item_id, count]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Make it look more "premium"
	modulate = Color(1, 1, 1, 1)
	label.modulate = Color(1, 1, 1, 1) # Force white

func clear():
	label.text = "-"
	label.modulate = Color(1, 1, 1, 0.2)
	modulate = Color(1, 1, 1, 0.5)

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if label.text != "Empty":
				slot_right_clicked.emit(slot_index)
