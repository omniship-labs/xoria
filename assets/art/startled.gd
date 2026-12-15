extends Node3D
## An animal that shies away when a mark lands close by (issue #203): a quick
## hop away from the mark, a pause, then a slow wander back to where it stood.
## The land's post-import script puts this on each sheep and adds it to the
## game's mark reactor group.

## How close a landing mark must be to startle it, in metres.
@export var reach := 3.4
## How far it hops away, in metres.
@export var shy := 0.9

var _home := Vector3.ZERO
var _tween: Tween


func _ready() -> void:
	_home = position


func mark_landed(_field: int, _mark: Node3D, pose: Transform3D) -> void:
	# pose is in the land's space; the animal's position is too (child of the land's root).
	var away := position - pose.origin
	away.y = 0.0
	if away.length() > reach:
		return
	if away.length() < 0.01:
		away = Vector3.RIGHT
	var to := _home + away.normalized() * shy
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position", to + Vector3.UP * 0.18, 0.18).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", to, 0.16).set_ease(Tween.EASE_IN)
	_tween.tween_interval(randf_range(1.2, 2.2))
	_tween.tween_property(self, "position", _home, 2.4).set_trans(Tween.TRANS_SINE)
