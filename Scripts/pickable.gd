
extends Node3D

@export var inventory_icon: Texture2D
@onready var prompt_label: Label3D = $Label3D

var is_being_picked_up = false

func _ready():
	prompt_label.visible = false

func interact():
	if is_being_picked_up:
		return

	is_being_picked_up = true

	var player = get_tree().get_first_node_in_group("player")
	if not player:
		is_being_picked_up = false
		return

	var hold_point = player.find_child("HoldPoint", true, false)
	if hold_point == null:
		is_being_picked_up = false
		push_error("HoldPoint not found!")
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

	player.drop_prompt.visible = true

func show_prompt():
	if not is_being_picked_up:
		prompt_label.visible = true

func hide_prompt():
	prompt_label.visible = false
