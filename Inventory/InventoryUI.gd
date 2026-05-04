extends Control

@onready var grid = $Panel/GridContainer
@onready var context_menu: PopupMenu = $ContextMenu if has_node("ContextMenu") else null

var player = null
var inventory = null
var current_slot_index: int = -1

func _ready():
	# Find player properly
	player = get_tree().get_first_node_in_group("player")
	if not player:
		# Fallback: search up the tree
		var p = get_parent()
		while p:
			if p.has_node("Inventory") or p.name.contains("Player"):
				player = p
				break
			p = p.get_parent()
			
	if not player:
		push_error("InventoryUI: Could not find player node")
		return
		
	inventory = player.get_node_or_null("Inventory")
	if not inventory:
		# Search all children of player for any script that looks like an inventory
		for child in player.get_children():
			if child.has_method("add_item"):
				inventory = child
				break
				
	if not inventory:
		push_error("InventoryUI: Could not find Inventory node on Player")
		return
		
	print("InventoryUI connected to player: ", player.name, " inventory node: ", inventory.name)
	
	# Setup slots
	var slot_nodes = grid.get_children()
	for i in slot_nodes.size():
		var slot = slot_nodes[i]
		slot.set_index(i)
		slot.slot_right_clicked.connect(_on_slot_right_clicked)
		
	# Setup context menu if it doesn't exist
	if not context_menu:
		context_menu = PopupMenu.new()
		context_menu.name = "ContextMenu"
		context_menu.add_item("Use", 0)
		context_menu.add_item("Drop", 1)
		context_menu.id_pressed.connect(_on_menu_id_pressed)
		add_child(context_menu)
	
	refresh()

func refresh():
	if not inventory: 
		print("InventoryUI: refresh failed - no inventory")
		return
	
	var slot_nodes = grid.get_children()
	print("InventoryUI: refreshing %d slots" % slot_nodes.size())
	
	for i in slot_nodes.size():
		var slot_ui = slot_nodes[i]
		if i >= inventory.slots.size(): break
		
		var data = inventory.slots[i]
		if data == null:
			slot_ui.clear()
		else:
			print("InventoryUI: setting slot %d to %s" % [i, data.id])
			slot_ui.set_item(data.id, data.count)

func _on_slot_right_clicked(index: int):
	current_slot_index = index
	var item = inventory.slots[index]
	if not item or item.get("fixed", false): 
		return # No context menu for empty or fixed items (Gun)
	
	# Popup at mouse position
	context_menu.position = get_screen_transform().origin + get_local_mouse_position()
	context_menu.popup()

func _on_menu_id_pressed(id: int):
	if current_slot_index == -1: return
	
	match id:
		0: # Use
			player._use_item(current_slot_index)
		1: # Drop
			player.drop_item(current_slot_index)
			
	refresh()
