extends Node
## Owns the scene pause while a batch of weapon contacts is being emphasized.

signal resumed
signal shortcut_received(event: InputEvent)

var _pending := 0.0
var _deferred := false
var _owns_pause := false
var _deadline := 0.0


func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)


func request(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0 or (get_tree().paused and not _owns_pause):
		return
	_pending = maxf(_pending, seconds)
	if not _deferred:
		_deferred = true
		_begin.call_deferred()


func cancel() -> void:
	_pending = 0.0
	_release()


func _begin() -> void:
	_deferred = false
	var seconds := _pending
	_pending = 0.0
	if seconds <= 0.0 or not is_inside_tree() or (get_tree().paused and not _owns_pause):
		return
	_deadline = maxf(_deadline, _now_seconds() + seconds)
	_owns_pause = true
	get_tree().paused = true
	set_process(true)
	set_process_unhandled_input(true)


func _process(_delta: float) -> void:
	if not get_tree().paused or _now_seconds() >= _deadline:
		_release()


func _unhandled_input(event: InputEvent) -> void:
	if _owns_pause:
		shortcut_received.emit(event)


func _release() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	_deadline = 0.0
	get_tree().paused = false
	set_process(false)
	set_process_unhandled_input(false)
	resumed.emit()


func _now_seconds() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0


func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
