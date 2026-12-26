class_name FpsReadout
extends Label

## The frame time, in the top right corner (`F3`). See `docs/in-the-room.md`.

## Averaged over this many seconds, otherwise the number is unreadable.
const REFRESH := 0.25

var lang: Lang
var _elapsed: float = 0.0
var _frames: int = 0


func toggle():
	visible = not visible
	_elapsed = 0.0
	_frames = 0


func _process(delta: float):
	if not visible:
		return
	_elapsed += delta
	_frames += 1
	if _elapsed < REFRESH:
		return

	# Averaged milliseconds per frame: that is the number that matters, not the
	# FPS count. A 0.3 ms difference costs hundreds of FPS when already running
	# very high, without weighing anything on the frame budget.
	var avg_ms := (_elapsed / _frames) * 1000.0
	text = "%.0f FPS   %.2f ms" % [1000.0 / avg_ms, avg_ms]

	# The screen (or projector) refresh rate: that is the real target to hold.
	var refresh := DisplayServer.screen_get_refresh_rate(
		DisplayServer.window_get_current_screen()
	)
	if refresh > 0.0:
		text += "   " + lang.text("fps.screen") % refresh

	_elapsed = 0.0
	_frames = 0
