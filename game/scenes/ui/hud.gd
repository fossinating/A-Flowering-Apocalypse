extends CanvasLayer
## Shows the player's stamina and scent.

const FRESH := Color(0.55, 0.85, 0.4)
const WINDED := Color(0.9, 0.35, 0.25)

var body: PlayerBody

@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var winded_label: Label = %WindedLabel
@onready var scent_label: Label = %ScentLabel


func _process(_delta: float) -> void:
	if body == null:
		return
	stamina_bar.value = body.stamina
	stamina_bar.self_modulate = WINDED if body.winded else FRESH
	winded_label.visible = body.winded
	scent_label.text = "Scent  %.1f m" % body.scent()
