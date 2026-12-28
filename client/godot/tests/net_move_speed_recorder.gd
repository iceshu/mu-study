extends Node
## Helper for net_move_speed_probe.gd — samples target position each process frame.
## Only records while the entity is still chasing (_net_has_target), so arrival
## snaps and idle gaps between early arrival and the next tile are excluded.

var target: Node3D
var armed := false
var elapsed := 0.0
var speeds: Array = []
var frame_rows: Array = []
var _prev := Vector3.ZERO
var _have_prev := false

func _process(delta: float) -> void:
	if not armed or target == null or delta <= 0.0:
		return
	elapsed += delta
	var cur := target.position
	if not _have_prev:
		_prev = cur
		_have_prev = true
		return
	var dist := Vector2(cur.x - _prev.x, cur.z - _prev.z).length()
	var v := dist / delta
	# EntityView._process runs before this sibling; still-chasing ⇒ mid-segment frame.
	if bool(target.get("_net_has_target")):
		speeds.append(v)
		frame_rows.append({"t": elapsed, "x": cur.x, "v": v, "dist": dist, "dt": delta})
	_prev = cur
