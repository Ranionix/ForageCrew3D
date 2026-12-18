extends Control

const ITEM_PREVIEW_SCENE: PackedScene = preload("res://Scenes/item_preview.tscn")

const SLOT_PANEL_PATHS: Array[String] = [
	"Panel/MarginContainer/GridContainer/Panel",
	"Panel/MarginContainer/GridContainer/Panel2",
	"Panel/MarginContainer/GridContainer/Panel3",
	"Panel/MarginContainer/GridContainer/Panel4"
]

const PREVIEW_NODE_NAMES := {
	"mushroom_common": "Mushroom1",
	"mushroom_laetiporus": "Mushroom2",
	"flower": "Flower1"
}
const PAPER_INVENTORY_ICON: Texture2D = preload("res://Assets/Texrures/paper_writing.png")

var slot_items: Array[String] = ["", "", "", ""]
var preview_viewports: Array[SubViewport] = []
var preview_rects: Array[TextureRect] = []
var paper_icon_rects: Array[TextureRect] = []
var message_label: Label
var message_tween: Tween


func _ready() -> void:
	var player := get_parent().get_parent().get_parent().get_parent() as CharacterBody3D
	if player == null or not player.is_multiplayer_authority():
		hide()
		return

	_create_slot_previews()
	_create_message_label()


func _create_slot_previews() -> void:
	for i in range(SLOT_PANEL_PATHS.size()):
		var slot_panel := get_node(SLOT_PANEL_PATHS[i]) as Panel
		var preview_viewport := ITEM_PREVIEW_SCENE.instantiate() as SubViewport
		preview_viewport.name = "SlotPreview%d" % (i + 1)
		preview_viewport.size = Vector2i(128, 128)
		# Keep the preview scene completely separate from the playable 3D world.
		preview_viewport.own_world_3d = true
		preview_viewport.world_3d = World3D.new()
		preview_viewport.transparent_bg = true
		var preview_environment := Environment.new()
		preview_environment.background_mode = Environment.BG_COLOR
		preview_environment.background_color = Color(0, 0, 0, 0)
		preview_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		preview_environment.ambient_light_color = Color.WHITE
		preview_environment.ambient_light_energy = 0.8
		preview_viewport.world_3d.environment = preview_environment
		preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(preview_viewport)

		var preview_camera := preview_viewport.get_node("Camera3D") as Camera3D
		preview_camera.current = true

		# Draw the preview inside the existing slot without changing its panel style.
		var preview_rect := TextureRect.new()
		preview_rect.name = "ItemPreview"
		preview_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview_rect.offset_left = 4.0
		preview_rect.offset_top = 4.0
		preview_rect.offset_right = -4.0
		preview_rect.offset_bottom = -4.0
		preview_rect.texture = preview_viewport.get_texture()
		preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_rect.modulate = Color.WHITE
		slot_panel.add_child(preview_rect)
		preview_rects.append(preview_rect)

		var paper_icon := TextureRect.new()
		paper_icon.name = "PaperInventoryIcon"
		paper_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper_icon.offset_left = 8.0
		paper_icon.offset_top = 8.0
		paper_icon.offset_right = -8.0
		paper_icon.offset_bottom = -8.0
		paper_icon.texture = PAPER_INVENTORY_ICON
		paper_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		paper_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		paper_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paper_icon.hide()
		slot_panel.add_child(paper_icon)
		paper_icon_rects.append(paper_icon)
		preview_viewports.append(preview_viewport)


func _create_message_label() -> void:
	message_label = Label.new()
	message_label.name = "InventoryMessage"
	message_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	message_label.position = Vector2(-180.0, -145.0)
	message_label.size = Vector2(360.0, 36.0)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.add_theme_color_override("font_color", Color.WHITE)
	message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	message_label.add_theme_constant_override("outline_size", 5)
	message_label.add_theme_font_size_override("font_size", 22)
	message_label.visible = false
	add_child(message_label)


func is_slot_full(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= slot_items.size():
		return true
	return not slot_items[slot_index].is_empty()


func store_item(slot_index: int, item_id: String) -> bool:
	if slot_index < 0 or slot_index >= slot_items.size():
		return false
	if not slot_items[slot_index].is_empty():
		return false
	if not PREVIEW_NODE_NAMES.has(item_id) and item_id != "tutorial_paper":
		push_warning("No inventory preview is configured for item: " + item_id)
		return false

	slot_items[slot_index] = item_id
	if slot_index < preview_viewports.size():
		_set_slot_preview(slot_index, item_id)
	return true


func remove_item(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= slot_items.size():
		return
	slot_items[slot_index] = ""
	if slot_index < preview_viewports.size():
		_set_slot_preview(slot_index, "")


func _set_slot_preview(slot_index: int, item_id: String) -> void:
	var preview_viewport := preview_viewports[slot_index]
	for preview_name in PREVIEW_NODE_NAMES.values():
		var preview_model := preview_viewport.get_node_or_null(str(preview_name))
		if preview_model:
			preview_model.visible = false

	var is_paper := item_id == "tutorial_paper"
	preview_rects[slot_index].visible = not is_paper
	paper_icon_rects[slot_index].visible = is_paper
	if item_id.is_empty() or is_paper:
		return

	var selected_preview_name: String = PREVIEW_NODE_NAMES[item_id]
	var selected_preview := preview_viewport.get_node_or_null(selected_preview_name)
	if selected_preview:
		selected_preview.visible = true


func show_full_message(slot_number: int) -> void:
	show_message("Slot %d is full!" % slot_number)


func show_message(message: String) -> void:
	if message_label == null:
		return

	message_label.text = message
	message_label.show()

	if message_tween and message_tween.is_running():
		message_tween.kill()

	message_tween = create_tween()
	message_tween.tween_interval(1.5)
	message_tween.tween_callback(message_label.hide)
