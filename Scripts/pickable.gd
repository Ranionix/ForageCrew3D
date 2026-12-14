extends Node3D

@onready var prompt_label: Label3D = $Label3D

func interact():
	print("does This work? DiD you Interact with me?")
	queue_free()

func show_prompt():
	prompt_label.visibile = true

func hide_prompt():
	prompt_label.visibile = false
