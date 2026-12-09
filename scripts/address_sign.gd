extends StaticBody3D
## Табличка с номером дома у подъезда. При наведении и нажатии «E»
## открывает полный паспорт здания в HUD.

const INTERACT_LAYER := 16

var card: Dictionary = {}
var house_number := ""

func _ready() -> void:
    add_to_group("address_signs")
    collision_layer = INTERACT_LAYER
    collision_mask = 0
    set_meta("address_sign", true)
    set_meta("passport_card", card)

func setup(number: String, passport_card: Dictionary) -> void:
    house_number = number
    card = passport_card.duplicate(true)
    set_meta("passport_card", card)
    set_meta("housenumber", number)
