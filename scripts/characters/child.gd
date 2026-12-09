extends "res://scripts/thrower.gd"
## Ребёнок: быстрый и неточный бросок; яйца всегда урон 0, отбиваются ракеткой
## (тег диалога не повышает урон).

func _init() -> void:
    character_id = "child"
