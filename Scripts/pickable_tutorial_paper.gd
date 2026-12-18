extends Node3D

@export var inventory_icon: Texture2D
@onready var prompt_label: Label3D = $Label3D

var is_being_picked_up = false

func _ready():
	add_to_group("tutorial_paper")
	prompt_label.visible = false

func interact(player):
	if is_being_picked_up:
		player.is_picking_up = false
		return
	is_being_picked_up = true

	var hold_point = player.find_child("HoldPoint", true, false)
	if hold_point == null:
		is_being_picked_up = false
		player.is_picking_up = false
		push_error("HoldPoint not found!")
		return
	if hold_point.get_child_count() > 0:
		is_being_picked_up = false
		player.is_picking_up = false
		return

	var body = $StaticBody3D
	var collision = $StaticBody3D/CollisionShape3D
	prompt_label.visible = false
	body.set_deferred("collision_layer", 0)
	body.set_deferred("collision_mask", 0)
	collision.set_deferred("disabled", true)

	var tween = create_tween()
	tween.tween_property(
		self,
		"global_position",
		hold_point.global_position,
		0.3
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished

	reparent(hold_point)
	position = Vector3.ZERO
	rotation = Vector3.ZERO

	player.is_picking_up = false
	if player.is_multiplayer_authority():
		player.update_held_item_prompt()

func show_prompt():
	if not is_being_picked_up:
		prompt_label.visible = true

func hide_prompt():
	prompt_label.visible = false


func open_tutorial(player: Node) -> void:
	if not player.is_multiplayer_authority():
		return
	var controller := get_tree().current_scene.get_node_or_null("FieldGuide")
	if controller and controller.has_method("interact"):
		controller.interact(player)
	else:
		push_warning("Field guide UI controller was not found in the current scene.")
