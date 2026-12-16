extends Node3D
class_name ArenaBase
## Destructible lane base. Defeat only when HP reaches 0.

signal destroyed(side_name: String)
signal hp_changed(current_hp: int, max_hp_value: int)

@export var max_hp: int = 1500
@export var side: String = "left"
@export var armour_type: String = "armoured"
@export var hp_bar_height: float = 3.2

var current_hp: int = 1500
var is_alive: bool = true

var _hp_bar: HpBar2D
var _flash_tween: Tween


func _ready() -> void:
	current_hp = max_hp
	is_alive = true
	add_to_group("bases")
	add_to_group("%s_base" % side)
	call_deferred("_create_hp_bar")


func take_damage(amount: int) -> void:
	if not is_alive or amount <= 0:
		return
	current_hp = maxi(current_hp - amount, 0)
	hp_changed.emit(current_hp, max_hp)
	_refresh_hp_visuals()
	_flash_hit()
	if current_hp <= 0:
		_defeat()


func get_armour_type() -> String:
	return armour_type


func _create_hp_bar() -> void:
	var layer: Node = get_tree().get_first_node_in_group("hp_bars_layer")
	if layer == null:
		push_warning("ArenaBase: missing hp_bars_layer")
		return
	_hp_bar = HpBar2D.new()
	layer.add_child(_hp_bar)
	_hp_bar.bind(self, Vector3(0.0, hp_bar_height, 0.0), Vector2(110.0, 12.0), true)
	_refresh_hp_visuals()


func _defeat() -> void:
	if not is_alive:
		return
	if current_hp > 0:
		return
	current_hp = 0
	is_alive = false
	_refresh_hp_visuals()
	destroyed.emit(side)


func _refresh_hp_visuals() -> void:
	if _hp_bar == null:
		return
	_hp_bar.set_ratio(0.0 if max_hp <= 0 else float(current_hp) / float(max_hp))
	_hp_bar.set_value_text("%d / %d" % [current_hp, max_hp])


func _flash_hit() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	scale = Vector3.ONE
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "scale", Vector3(1.06, 1.06, 1.06), 0.05)
	_flash_tween.tween_property(self, "scale", Vector3.ONE, 0.08)


func _exit_tree() -> void:
	if _hp_bar != null and is_instance_valid(_hp_bar):
		_hp_bar.queue_free()
		_hp_bar = null
