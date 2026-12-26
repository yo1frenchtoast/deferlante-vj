class_name LaunchOptions
extends RefCounted

## The words of the start-up rows, and which one is picked.
##
## Two screens offer these settings: the launcher and the start-up tab of the web page.
## The values are in `Launch`; this is how they read, written once so that the two cannot
## offer different lists. Every list opens on an entry that is a word and not a number —
## the screen's own size, no limit, off — and goes on in the order `Launch` holds.


static func renderers(lang: Lang) -> Array:
	return [lang.text("launch.renderer.compat"), lang.text("launch.renderer.forward")]


static func resolutions(lang: Lang) -> Array:
	var out: Array = [lang.text("launch.resolution.native")]
	for size in Launch.RESOLUTIONS.slice(1):
		out.append("%d × %d" % [size.x, size.y])
	return out


## `format` holds one `%d`: the launcher has the room for a unit, the phone has not.
static func msaa(lang: Lang, format: String) -> Array:
	return _numbers(lang.text("launch.msaa.off"), Launch.MSAA_SAMPLES, format)


static func frame_rates(lang: Lang, format: String) -> Array:
	return _numbers(lang.text("launch.maxfps.free"), Launch.MAX_FPS, format)


## Loopback first, then the addresses a phone could actually reach. Offered as a list
## rather than a free field: the useful answers are few and the machine already knows
## them, and a typo here is a surface that never comes up.
static func addresses(lang: Lang, reachable: PackedStringArray) -> Array:
	var out: Array = [lang.text("launch.access.local")]
	out.append_array(reachable)
	return out


## The address behind a place in `addresses()`. Out of range reads as loopback rather
## than as the nearest guess: a stale index should narrow what can reach the show, never
## widen it.
static func address_at(index: int, reachable: PackedStringArray) -> String:
	if index <= 0 or index > reachable.size():
		return Launch.LOCAL
	return reachable[index - 1]


static func index_of_address(address: String, reachable: PackedStringArray) -> int:
	return reachable.find(address) + 1


## The nine slots, each saying whether it holds anything. An empty slot is still
## offered rather than hidden — you can save into it after the show is up, and a
## list whose length changed with the disk would be a puzzle. But it says it is
## empty, because a row that quietly does nothing is the failure the launcher
## keeps trying to avoid.
static func auto_start(lang: Lang, used: Array) -> Array:
	var out: Array = [lang.text("launch.autostart.none")]
	for slot in range(1, Presets.SLOTS + 1):
		out.append(lang.text(
			"launch.autostart.slot" if used.has(slot) else "launch.autostart.empty") % slot)
	return out


## Where a saved value sits in the list it was chosen from, or the first entry when the
## list no longer has it.
static func index_in(values: Array, value: Variant) -> int:
	return maxi(0, values.find(value))


## The value at a place in a list, whatever a phone sent as the place.
static func at(values: Array, index: int) -> Variant:
	return values[clampi(index, 0, values.size() - 1)]


static func _numbers(first: String, values: Array, format: String) -> Array:
	var out: Array = [first]
	for value in values.slice(1):
		out.append(format % value)
	return out
