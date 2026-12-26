extends TestCase

## The effects, through their settings: off until asked, reaching what they draw, and
## following SPEED. The contract every one of them signs is first.


func test_every_effect_signs_the_contract():
	# SPEED, CHAOS, GLOW and the R key reach the effects by walking these two lists. An
	# effect left out, or without one of these, would ignore them in silence.
	for effect in show.instruments:
		for property in ["speed_scale", "chaos", "halo_amount"]:
			check(property in effect, "%s has %s" % [effect, property])
		check(effect.has_method("randomize_look"), "%s answers to the R key" % effect)
	for effect in show.passes:
		check(effect is ScreenPass, "%s is a ScreenPass" % effect)
	param("global/speed").set_value(2.0)
	param("global/chaos").set_value(0.5)
	param("global/glow").set_value(0.4)
	for effect in show.instruments + show.passes:
		same(effect.speed_scale, 2.0, "%s follows SPEED" % effect)
		same(effect.chaos, 0.5, "%s follows CHAOS" % effect)
	for effect in show.instruments:
		check(is_equal_approx(effect.halo_amount, 0.4), "%s follows GLOW" % effect)
	param("global/speed").set_value(1.0)
	param("global/chaos").set_value(0.0)
	param("global/glow").set_value(0.0)


func test_every_effect_in_the_scene_is_in_a_list():
	for node in show.show_viewport.get_children():
		if node is LaserLine:
			continue
		check(show.instruments.has(node) or show.passes.has(node),
			"%s is in the scene but in neither `instruments` nor `passes`" % node.name)


func test_the_effects_section_reads_effects_and_keeps_its_old_key_and_addresses():
	same(Lang.TEXTS["section.blur"], ["EFFECTS", "EFFETS"], "what the operator reads")
	check(PanelLayout.PLAY_SECTIONS.has("section.blur"), "the key is what saved layouts hold, so it stays, and the layout places it with the instruments")
	check(param("blur/amount") != null, "and TRAIL keeps the address a console is mapped to")
	same(param("blur/amount").section, "section.blur", "in the same section as the new ones")


func test_the_aberration_is_off_by_default_and_costs_nothing_until_asked():
	for slug in ["fx/aberration", "fx/aberration_radial", "fx/aberration_angle"]:
		check(param(slug) != null, "%s is declared" % slug)
		same(show.get_meta("defaults")[slug], 0.0, "%s starts at 0, so a show saved before it comes up unchanged" % slug)
		same(param(slug).section, "section.blur", "%s sits in the effects section" % slug)
	# Whatever an earlier case left it at: SHUFFLE rolls these like any other setting.
	param("fx/aberration").set_value(0.0)
	check(not show.aberration.rect.visible, "the pass is switched off at 0")
	param("fx/aberration").set_value(0.5)
	check(show.aberration.rect.visible, "and on above it")
	param("fx/aberration").set_value(0.0)
	check(not show.aberration.rect.visible, "and off again")


func test_the_aberration_settings_reach_the_shader():
	var material: ShaderMaterial = show.aberration.rect.material
	param("fx/aberration").set_value(1.0)
	param("fx/aberration_radial").set_value(0.5)
	param("fx/aberration_angle").set_value(0.25)
	same(material.get_shader_parameter("shift"), show.aberration.MAX_SHIFT, "the top of the slider is the most it moves")
	same(material.get_shader_parameter("radial"), 0.5, "the lens mix")
	check(is_equal_approx(material.get_shader_parameter("angle"), PI * 0.5), "a quarter turn, in radians")
	param("fx/aberration").set_value(0.5)
	check(is_equal_approx(material.get_shader_parameter("shift"), show.aberration.MAX_SHIFT * 0.5), "half way is half the distance")
	param("fx/aberration").set_value(0.0)
	param("fx/aberration_radial").set_value(0.0)
	param("fx/aberration_angle").set_value(0.0)


func test_the_drawn_aberration_follows_the_sound_and_comes_back_to_the_setting():
	param("fx/aberration").set_value(0.0)
	show.aberration.draw_amount(0.4)
	check(show.aberration.rect.visible, "the pass is on while the sound holds it open")
	same(show.aberration.rect.material.get_shader_parameter("shift"), 0.4 * show.aberration.MAX_SHIFT, "at the drawn strength")
	same(param("fx/aberration").value, 0.0, "and the setting still says 0")
	param("fx/aberration").set_value(0.0)
	check(not show.aberration.rect.visible, "the setting puts the drawing back, and the pass off")


func test_the_aberration_amount_is_off_by_default():
	same(show.get_meta("defaults")["audio/aberration"], 0.0, "a show saved before it existed hears no change")
	same(AudioModulation.new(show.registry, show.audio, show.rig, show.circle, show.sphere, show.warp).amounts["aberration"], 0.0, "and the modulation agrees")


func test_the_tunnel_runs_the_trail_pass_on_its_own_and_only_then():
	var blur = show.blur
	param("blur/amount").set_value(0.0)
	param("fx/tunnel").set_value(0.0)
	check(not blur.rect.visible, "trail 0 and tunnel 0: the pass is off, and the copy stops")
	param("fx/tunnel").set_value(0.5)
	check(blur.rect.visible, "the tunnel alone switches it on")
	same(blur.echo.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "and the copy of the frame starts")
	param("fx/tunnel").set_value(-0.5)
	check(blur.rect.visible, "backwards too")
	param("fx/tunnel").set_value(0.0)
	check(not blur.rect.visible, "and back off")


func test_the_tunnel_falls_outwards_forwards_and_inwards_backwards():
	var blur = show.blur
	var material: ShaderMaterial = blur.rect.material
	param("fx/tunnel").set_value(0.5)
	blur._process(1.0 / 60.0)
	check(material.get_shader_parameter("zoom") > 1.0, "positive magnifies the ghost: flying forward")
	param("fx/tunnel").set_value(-0.5)
	blur._process(1.0 / 60.0)
	check(material.get_shader_parameter("zoom") < 1.0, "negative shrinks it")
	param("fx/tunnel").set_value(0.0)


func test_the_tunnel_is_a_rate_not_a_step():
	var blur = show.blur
	var material: ShaderMaterial = blur.rect.material
	param("fx/tunnel").set_value(1.0)
	blur._process(1.0 / 60.0)
	var at_60: float = material.get_shader_parameter("zoom")
	blur._process(1.0 / 30.0)
	var at_30: float = material.get_shader_parameter("zoom")
	check(is_equal_approx(at_30, at_60 * at_60), "a slow frame falls twice as far, so the speed is the same at 30 fps")
	param("fx/tunnel").set_value(0.0)


func test_the_twist_turns_only_while_the_tunnel_is_on():
	var blur = show.blur
	var material: ShaderMaterial = blur.rect.material
	param("blur/amount").set_value(0.3)
	param("fx/tunnel_twist").set_value(1.0)
	blur._process(1.0 / 60.0)
	same(material.get_shader_parameter("turn"), 0.0, "twist alone does nothing to a plain trail")
	param("fx/tunnel").set_value(0.5)
	blur._process(1.0 / 60.0)
	check(material.get_shader_parameter("turn") > 0.0, "with the tunnel it turns")
	param("fx/tunnel_twist").set_value(-1.0)
	blur._process(1.0 / 60.0)
	check(material.get_shader_parameter("turn") < 0.0, "and the other way")
	param("fx/tunnel").set_value(0.0)
	param("fx/tunnel_twist").set_value(0.0)
	param("blur/amount").set_value(0.0)


func test_a_plain_trail_is_exactly_what_it_was():
	var blur = show.blur
	var material: ShaderMaterial = blur.rect.material
	param("blur/amount").set_value(0.5)
	blur._process(1.0 / 60.0)
	same(material.get_shader_parameter("zoom"), 1.0, "no magnification")
	same(material.get_shader_parameter("turn"), 0.0, "no turn")
	var expected := exp(-(1.0 / 60.0) / lerpf(blur.SHORTEST, blur.LONGEST, 0.5))
	check(is_equal_approx(material.get_shader_parameter("keep"), expected), "and the same decay as before the tunnel existed")
	param("blur/amount").set_value(0.0)


func test_the_tunnel_brings_its_own_ghost_and_the_trail_can_lengthen_it():
	var blur = show.blur
	param("blur/amount").set_value(0.0)
	param("fx/tunnel").set_value(0.5)
	same(blur._seconds(), blur.TUNNEL_SECONDS, "a tunnel with no trail still lasts long enough to be one")
	param("blur/amount").set_value(1.0)
	same(blur._seconds(), blur.LONGEST, "TRAIL makes it longer")
	param("blur/amount").set_value(0.1)
	same(blur._seconds(), blur.TUNNEL_SECONDS, "a short trail does not make it shorter")
	param("fx/tunnel").set_value(0.0)
	param("blur/amount").set_value(0.0)


func test_the_wave_is_off_by_default_and_costs_nothing_until_asked():
	same(show.get_meta("defaults")["fx/wave"], 0.0, "a show saved before it existed comes up unchanged")
	param("fx/wave").set_value(0.0)
	check(not show.wave.rect.visible, "the pass is off at 0")
	param("fx/wave").set_value(0.5)
	check(show.wave.rect.visible, "and on above it")
	param("fx/wave").set_value(0.0)
	check(not show.wave.rect.visible, "and off again")


func test_the_wave_settings_reach_the_shader():
	var material: ShaderMaterial = show.wave.rect.material
	param("fx/wave").set_value(1.0)
	param("fx/wave_count").set_value(9.0)
	same(material.get_shader_parameter("amplitude"), show.wave.MAX_AMPLITUDE, "the top of the slider is the most it pulls")
	same(material.get_shader_parameter("count"), 9.0, "the number of waves")
	param("fx/wave").set_value(0.5)
	check(is_equal_approx(material.get_shader_parameter("amplitude"), show.wave.MAX_AMPLITUDE * 0.5), "half way is half the pull")
	param("fx/wave").set_value(0.0)
	param("fx/wave_count").set_value(4.0)


func test_the_waves_travel_the_way_the_speed_says_and_stand_still_at_zero():
	var wave = show.wave
	var material: ShaderMaterial = wave.rect.material
	param("fx/wave").set_value(0.5)
	param("fx/wave_speed").set_value(1.0)
	wave._phase = 0.0
	wave._process(0.1)
	var forward: float = material.get_shader_parameter("phase")
	check(forward > 0.0, "positive moves the phase on")
	wave._phase = 0.0
	param("fx/wave_speed").set_value(-1.0)
	wave._process(0.1)
	check(material.get_shader_parameter("phase") != forward, "negative goes the other way round")
	param("fx/wave_speed").set_value(0.0)
	var before: float = wave._phase
	wave._process(0.5)
	same(wave._phase, before, "0 holds them still")
	param("fx/wave").set_value(0.0)


func test_the_waves_follow_the_global_speed():
	var wave = show.wave
	param("fx/wave").set_value(0.5)
	param("fx/wave_speed").set_value(1.0)
	param("global/speed").set_value(0.0)
	var before: float = wave._phase
	wave._process(0.5)
	same(wave._phase, before, "global speed 0 freezes the ripple with everything else")
	param("global/speed").set_value(1.0)
	wave._process(0.5)
	check(wave._phase != before, "and it moves again with the speed")
	param("fx/wave").set_value(0.0)
	param("fx/wave_speed").set_value(0.3)


func test_the_phase_stays_small_however_long_the_show_runs():
	var wave = show.wave
	param("fx/wave").set_value(0.5)
	param("fx/wave_speed").set_value(1.0)
	for i in 400:
		wave._process(1.0)
	check(wave._phase >= 0.0 and wave._phase < TAU * 4.0 + 0.001, "wrapped, so a sine never loses its precision")
	param("fx/wave").set_value(0.0)
	param("fx/wave_speed").set_value(0.3)


func test_the_curves_are_off_by_default_and_cost_nothing_until_asked():
	same(show.get_meta("defaults")["bezier/count"], 0.0, "a show saved before it existed comes up unchanged")
	same(show.get_meta("defaults")["bezier/length"], 1.0, "and its curves are whole until asked otherwise")
	param("bezier/count").set_value(0.0)
	check(not show.curves.is_processing(), "no curves, no per-frame work")
	param("bezier/count").set_value(3.0)
	check(show.curves.is_processing(), "and it runs above 0")
	same(show.curves._hues.size(), 3, "one colour per curve")
	same(show.curves._pos.size(), 3 * show.curves.POINTS, "four points each")
	param("bezier/count").set_value(0.0)
	check(not show.curves.is_processing(), "and stops again")


func test_the_curve_settings_reach_the_node():
	param("bezier/speed").set_value(2.5)
	param("bezier/width").set_value(6.0)
	param("bezier/length").set_value(0.4)
	param("bezier/drift").set_value(0.0)
	same(show.curves.pace, 2.5, "speed")
	same(show.curves.line_width, 6.0, "width")
	same(show.curves.length, 0.4, "length")
	same(show.curves.hue_drift, 0.0, "drift")
	param("bezier/speed").set_value(1.0)
	param("bezier/width").set_value(2.0)
	param("bezier/length").set_value(1.0)
	param("bezier/drift").set_value(0.3)


func test_the_curves_follow_the_global_speed_and_stay_on_screen():
	var curves = show.curves
	param("bezier/count").set_value(4.0)
	param("global/speed").set_value(0.0)
	var before: PackedVector2Array = curves._pos.duplicate()
	curves._process(0.5)
	same(curves._pos, before, "global speed 0 holds the points still")
	param("global/speed").set_value(-1.0)
	for i in 600:
		curves._process(0.05)
	var inside := true
	for p in curves._pos:
		inside = inside and p.x >= 0.0 and p.x <= 1.0 and p.y >= 0.0 and p.y <= 1.0
	check(inside, "bouncing keeps every point in the picture, run backwards as well")
	param("global/speed").set_value(1.0)
	param("bezier/count").set_value(0.0)


func test_a_curve_count_that_moves_keeps_the_curves_already_on_screen():
	var curves = show.curves
	param("bezier/count").set_value(2.0)
	var first: Vector2 = curves._pos[0]
	param("bezier/count").set_value(5.0)
	same(curves._pos[0], first, "growing does not respawn what is there")
	param("bezier/count").set_value(0.0)


func test_the_letters_are_off_by_default_and_cost_nothing_until_asked():
	same(show.get_meta("defaults")["letters/count"], 0.0, "a show saved before it existed comes up unchanged")
	param("letters/count").set_value(0.0)
	check(not show.letters.is_processing(), "no letters, no per-frame work")
	param("letters/count").set_value(6.0)
	check(show.letters.is_processing(), "and it runs above 0")
	same(show.letters._chars.size(), 6, "one character each")
	param("letters/count").set_value(0.0)


func test_the_letter_settings_reach_the_node_and_the_case_holds():
	var l = show.letters
	param("letters/count").set_value(12.0)
	param("letters/case").set_value(1.0)
	var upper := true
	for c in l._chars:
		upper = upper and c == c.to_upper()
		check(c.is_valid_int() or c != c.to_lower(), "a capital or a digit at CASE 1: " + c)
	check(upper, "capitals only at CASE 1")
	param("letters/case").set_value(0.0)
	var lower := true
	for c in l._chars:
		lower = lower and c == c.to_lower()
	check(lower, "lower case only at CASE 0")
	param("letters/font").set_value(3.0)
	same(l.font_index, 3, "font")
	param("letters/font").set_value(0.0)
	param("letters/case").set_value(1.0)
	param("letters/count").set_value(0.0)


func test_the_characters_come_from_letters_and_digits_one_to_nine():
	var l = show.letters
	param("letters/case").set_value(2.0)
	param("letters/count").set_value(40.0)
	for i in range(5):
		l.randomize_look()
		for c in l._chars:
			check(c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ123456789", "in [a-zA-Z1-9]: " + c)
	var seen := {}
	for i in range(200):
		l._pick[0] = randf()
		seen[l._char_for(0)] = true
	var digit := false
	for c in seen:
		digit = digit or (c as String).is_valid_int()
	check(digit, "digits do come up")
	param("letters/count").set_value(0.0)
	param("letters/case").set_value(1.0)


func test_every_letter_turns_the_way_spin_says_and_global_speed_holds_them():
	var l = show.letters
	param("letters/count").set_value(5.0)
	param("letters/spin").set_value(0.0)
	var before: PackedFloat32Array = l._angle.duplicate()
	l._process(0.05)
	same(l._angle, before, "spin 0 holds them still")
	param("letters/spin").set_value(-1.0)
	l._process(0.05)
	var back := true
	for i in 5:
		back = back and fposmod(before[i] - l._angle[i], TAU) < PI
	check(back, "a negative spin turns every one of them backwards")
	param("letters/spin").set_value(0.6)
	param("letters/count").set_value(0.0)


func test_full_chaos_never_freezes_a_letter():
	var l = show.letters
	param("letters/count").set_value(1.0)
	param("letters/spin").set_value(1.0)
	param("global/chaos").set_value(1.0)
	# The slowest angle, sin(3 * angle) = -1, where the pace used to reach zero.
	var turned := 0.0
	l._angle[0] = PI / 2.0
	for i in 20:
		var a: float = l._angle[0]
		l._process(0.05)
		turned += absf(angle_difference(a, l._angle[0]))
	check(turned > 0.05, "and it keeps turning there: " + str(turned))
	param("global/chaos").set_value(0.0)
	param("letters/spin").set_value(0.6)
	param("letters/count").set_value(0.0)


func test_the_letters_drift_and_stay_in_the_picture():
	var l = show.letters
	param("letters/count").set_value(8.0)
	param("letters/travel").set_value(0.0)
	var before: PackedVector2Array = l._pos.duplicate()
	l._process(0.05)
	same(l._pos, before, "MOVE 0 leaves them where they are")
	param("letters/travel").set_value(3.0)
	for i in 600:
		l._process(0.05)
	check(l._pos != before, "above 0 they travel")
	var inside := true
	for p in l._pos:
		inside = inside and p.x >= 0.0 and p.x <= 1.0 and p.y >= 0.0 and p.y <= 1.0
	check(inside, "and bounce off the edges")
	param("letters/travel").set_value(0.5)
	param("letters/count").set_value(0.0)


func test_the_slices_are_off_by_default_and_costs_nothing_until_asked():
	same(show.get_meta("defaults")["fx/slice"], 0.0, "a show saved before it existed comes up unchanged")
	same(show.get_meta("defaults")["audio/slice"], 0.0, "and the kick does not tear it")
	param("fx/slice").set_value(0.0)
	check(not show.slices.rect.visible, "the pass is off at 0")
	param("fx/slice").set_value(0.5)
	check(show.slices.rect.visible, "and on above it")
	same(show.slices.rect.material.get_shader_parameter("strength"), 0.5, "at that strength")
	param("fx/slice_bands").set_value(20.0)
	same(show.slices.rect.material.get_shader_parameter("bands"), 20.0, "with that many bands")
	param("fx/slice").set_value(0.0)
	param("fx/slice_bands").set_value(12.0)
	check(not show.slices.rect.visible, "and off again")


func test_the_tear_changes_at_its_rate_and_holds_at_zero_speed():
	var slices = show.slices
	var material: ShaderMaterial = slices.rect.material
	param("fx/slice").set_value(0.5)
	param("fx/slice_rate").set_value(10.0)
	param("global/speed").set_value(1.0)
	slices._clock = 0.0
	slices._process(0.05)
	var first: float = material.get_shader_parameter("seed")
	slices._process(0.06)
	check(material.get_shader_parameter("seed") != first, "a new tear once the clock has passed a whole step")
	param("global/speed").set_value(0.0)
	var held: float = material.get_shader_parameter("seed")
	slices._process(1.0)
	same(material.get_shader_parameter("seed"), held, "global speed 0 holds the tear still")
	param("global/speed").set_value(1.0)
	param("fx/slice").set_value(0.0)
	param("fx/slice_rate").set_value(8.0)


func test_the_seed_stays_small_however_long_the_show_runs():
	var slices = show.slices
	param("fx/slice").set_value(0.5)
	param("fx/slice_rate").set_value(30.0)
	param("global/speed").set_value(1.0)
	for i in 300:
		slices._process(1.0)
	var seed_now: float = slices.rect.material.get_shader_parameter("seed")
	check(seed_now >= 0.0 and seed_now < 997.0, "wrapped, so the hash never loses its precision")
	param("fx/slice").set_value(0.0)
	param("fx/slice_rate").set_value(8.0)
