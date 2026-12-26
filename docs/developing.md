# Developing

New here? [AGENTS.md](../AGENTS.md) is the one-page version of this file: where things
are, what must stay true, and how to check your work.

How the pieces fit, how to add to them, and how to see what is going on. For the
measurements and the decisions behind the code — why Compatibility, why no
antialiasing, what the projector needs — see [the code](the-code.md).

## The shape of it

One idea holds the project together: **you declare a setting once, and every surface
derives from that declaration.** One line in
`scripts/show/show_settings.gd` creates all of the following:

- A row in the on-screen panel, with its keyboard navigation.
- An OSC address, plus its normalized `0..1` twin.
- A REST endpoint, and its entry in the OpenAPI specification.
- A slider on the web surface.
- A command in the Chataigne module, after you regenerate it.

That is the property to protect. Anything that must know which settings exist has to
derive that list, and never keep a copy. The failure mode of a copy is silence, and
this project has already been bitten by one. See [Describing the
show](the-code.md#describing-the-show-to-other-tools).

### Who knows whom

```
                    ┌─────────────────┐
   keyboard ───────▶│                 │
   gamepad  ───────▶│    VJParam      │──── changed ──▶ panel row
   OSC      ───────▶│  set_value()    │                 web surface
   REST     ───────▶│                 │──── _apply ───▶ the effect itself
   web      ───────▶└─────────────────┘
```

`vj_controller.gd` is the only script that knows that the others exist. It declares
the settings through `ShowSettings`, builds the small objects that do the work, and
hands each collaborator what it needs. `rest_api.gd`, `presets.gd`, `autopilot.gd`,
`midi_input.gd` and `gamepad.gd` get the registry. None of them can reach back, which
is what keeps the controller about a show rather than about JSON.

What the controller builds, and where each one lives:

| Object | Does |
| --- | --- |
| `ShowSettings` | Declares every setting, and says what it drives. |
| `ParamRegistry` | Holds the settings in declaration order. Finds one by slug. |
| `ShowActions` | The one-shots, and the one door they go through: `fire(name)`. |
| `OscRouter` | An OSC address in, a setting moved or an action fired. |
| `WebBridge` | The schema, the values that moved, the meter, and what a phone may ask for. |
| `LaunchSurface` | The start-up tab of the web page: describes it, applies a change. |
| `LaserRig` | The strokes, the settings they inherit, and the fan's angle. |
| `AudioModulation` | What each band of the sound does to which setting. |
| `StatusLine` | The line under the panel: addresses, meter, what is plugged in. |
| `MidiMap` | What a controller's controls do. No hardware in it. |
| `ShowDump` | Describes the show to a generator, then quits. |

All of these except the last one are plain objects (`RefCounted`) that take what they
need in their constructor. That is deliberate: you can build one in a test with
stand-ins, and you cannot forget to give it something. A `Callable` made from a method
of a `RefCounted` does **not** keep that object alive, so whoever binds one must also
hold the object in a variable.

### The effects

The effects know nothing about settings at all. They expose properties, and
`ShowSettings` points settings at them. When a property needs work done as it changes,
it has a setter: there are no `set_…()` functions beside the properties.

| Base | For | Gives you | You write |
| --- | --- | --- | --- |
| `Swarm` | Many small things drawn in one canvas item: stars, curves, characters | `count`, the colours and their drift, the palette, no work at 0 | `_resize()`, `_spawn()`, `_process()`, `_draw()` |
| `ScreenPass` | A full-screen shader | `amount`, `draw_amount()` for the sound, switched off at 0 | `_send()`, and `_process()` if it moves |

The spotlight, the sphere and the lasers are neither, because each one is made of
`Line2D` nodes in its own way. What all of them share is a **contract**, because SPEED,
CHAOS, GLOW and the R key reach every effect at once:

- What draws strokes is in `VJController.instruments`. It has `speed_scale`, `chaos`,
  `halo_amount` and `randomize_look()`.
- What is a pass is in `VJController.passes`. It has `speed_scale` and `chaos`, from its
  base.

`tests/cases/test_effects.gd` holds each effect to it, and fails if a node of the scene is
in neither list.

### VJParam is the one door

Every change goes through `VJParam.set_value()` — slider, key press, OSC packet, HTTP
request, and phone. It clamps to the bounds, it snaps to the step, it applies the
value, and it emits `changed`. Nothing downstream has to know where a change came
from, and nothing upstream has to know who listens.

The `slug` is the stable identity, and it becomes the OSC address. Thus **a new label
can never break a console that is already wired to an address**. The words are in
`Lang.LABELS`, keyed by that same slug.

## Recipes

### Add a setting

Two edits, then regenerate.

1. Write a line in the function of its section, in `show_settings.gd`.

   ```gdscript
   _prop("sphere/wobble", 0, 100, 1, 10.0, sphere, "wobble_amount")
   _choice("sphere/order", ["order.spiral", "order.grid"], 0, sphere, "order")
   _fn("global/tempo", 20, 240, 1, 120.0, _set_tempo)
   ```

   `_prop` writes a property and is the one to aim for. Its arguments are
   `(slug, min, max, step, default, target, property, signed = false)`. Pass `true` for
   `signed` when the sign means a *direction* rather than a smaller number. The panel
   then shows an arrow, which reads at a glance in the dark. `_choice` is the same for a
   list of names, which are `Lang` keys. `_fn` calls a function, for the few settings
   that need logic.

   `Object.set()` **fails silently on a property that does not exist**: the slider moves
   and drives nothing. Thus `_prop` asserts that the property is there, and a typo stops
   the show at start-up in the editor and in the tests.

2. Write its words in `Lang.LABELS`, English first and French second:

   ```gdscript
   "sphere/wobble": ["WOBBLE", "OSCILLATION"],
   ```

   English is first in every table because the source is English throughout.
   Which tongue the operator meets first is a different question, and `Lang.ORDER`
   answers it: the launcher still lists FRANÇAIS at the top.

   A missing label falls back to the slug rather than crashes. Thus you can try a
   setting out before you name it, but it reads `sphere/wobble` on screen and in the
   Chataigne command.

3. Run `python3 tools/build_chataigne_module.py`, and commit what it writes. CI fails
   if you forget.

The helpers return the `VJParam`, thus you can refine anything unusual on the spot:

```gdscript
_fn("color/red", 0, 1, 0.02, 1.0, _set_channel.bind(0)).tint = Color(1, 0.45, 0.4)
```

Add the slug to `NOT_RANDOMIZABLE`, at the top of the same file, for anything that is a
decision about the room or the track — glow, saturation, tempo — rather than a variation
to play with. The auto-pilot then keeps off it.

### Add a section

Write a function in `show_settings.gd` that starts with `_section = "section.<name>"`,
call it from `declare()`, and put the key in `Lang.TEXTS`. Sections are panel groupings and Chataigne menus. The panel breaks
into columns between them and never splits one in two.

### Add a one-shot action

Actions are not settings. They have no value, they only happen. This one costs three
edits, because the wiring is genuinely per-surface.

1. Name it in `ShowActions.LIST`, and give it a `match` arm in `ShowActions.fire()`.
   The REST specification, the web page, the MIDI profiles and the Chataigne module
   all read that list, thus none of them can advertise something that the show does
   not have.
2. Add its label to `Lang.TEXTS` as `action.<name>`.
3. Wire its OSC address in `OscRouter.handle()`.

The web page and the REST API need no edit: they go through `ShowActions.fire()`.

The show then generates the Chataigne command. If you want it to read as something
other than its slug on the console, add a line to `ACTION_NAMES` in the generator.
That table exists to *keep* names that people have already mapped, not to invent them.

### Add a start-up setting

This one is expensive, and deliberately so. These are the few things that Godot fixes
before a script runs, or binds before anything can listen. To add one:

1. In `launch_config.gd`, the variable, and its line in `STORED`. Without the line it is
   not saved.
2. In `launcher.gd`, its row in `_build()`, and one line each in `_load_values()` and
   `_collect()`.
3. In `launch_surface.gd`, `describe()` and `apply()`, so that the web tab offers it too.
   If it is a list, write its words once in `launch_options.gd`, for both screens.
4. In `lang.gd`, its words. In `tests/cases/test_launcher.gd`, its name in `FIELDS`.

If a setting *can* live among the ordinary ones, put it there. A setting that you
cannot reach in the middle of a set is of no use.

### Add an effect

1. Write its script in `scripts/effects/`, on `Swarm` or `ScreenPass` if it is one of
   those (see [the effects](#the-effects)). `letters.gd` and `wave.gd` are the ones to
   read first. It must not import anything about settings, OSC or the panel.
2. Add its node to `ShowViewport` in `main.tscn`. A pass wants a `Rect` child with its
   shader material, and a `layer` that says which picture it reads.
3. In `vj_controller.gd`, add its `@onready` line, and put it in `instruments` or `passes`
   in `_build_the_picture()`.
4. Give it settings, off by default, in a new section or an existing one.

To make it react to sound, add an entry to `AudioModulation._build()`: a slug, a band
(`BASS` / `MID` / `TREBLE`), the amount that governs it, a weight, and a setter. A new
amount also wants its default in `AudioModulation.amounts`, and an `_amount()` line in
`show_settings.gd`.

## Releases

A push to `main` builds and checks. A **tag** that starts with `v` builds the three
exports again and attaches them to a GitHub release. So a release is: change the version,
push, tag, write the notes.

1. In `export_presets.cfg`, in the Android preset, set `version/name` and `version/code`.
2. Commit it as `Call the next build 1.10.1` and push `main`.
3. Tag it, `git tag v1.10.1`, and push the tag. Watch the run: the release appears when it
   ends, with the four files.
4. Write the notes on the release, with the title `v1.10.1`, the same as the tag.

### Minor and patch versions

- **A minor version (`1.11`)** is for a new feature, or anything that changes what an
  operator sees or has to learn again. Automatic layouts are the example: if the panel
  does not look the same when you install it, it is a minor version, and the notes say so
  in their first lines.
- **A patch version (`1.10.1`)** is for a fix, or for a small addition that stands on its
  own and changes nothing that was already there: a new gesture, a corrected behaviour. A
  show saved with the version before it comes up the same. You can install it over the top
  without reading anything first, and the notes say only what changed. It can come out
  alone, the day it is needed, so there is no reason to keep a fix waiting for a feature.
- **Not every commit is a release.** A change to the tests, the documentation or the
  tooling alone does not need one. A patch is worth cutting when somebody who downloads the
  release gets something out of it.

The Android `version/code` has to grow with every release, and that is all it has to do.
It has been `major × 100 + minor × 10 + patch` (`1.4.1` is 141, `1.10` is 200). Add **1**
for a patch and **10** for a minor version, and round up to the next hundred for a major
one, so that it never goes down.

## The pictures of the README

The two clips and the still at the top of the README are played by the show itself, and not
filmed. They come from three small scenes in `tools/demo/`:

```
tools/make_demo.sh                  # the opening clip, docs/demo.gif
tools/make_demo.sh kaleidoscope     # the second clip, docs/kaleidoscope.gif
tools/make_demo.sh screenshot       # the still, docs/screenshot.png
tools/make_demo.sh all
```

Each scene sets the show up and then does something at chosen times, and the script films
it with `--write-movie` and turns the frames into a GIF. Two things to know before you
change one:

- **Every beat is a timer or a tween on game time.** A movie is rendered on its own clock,
  and a script that drives the show over HTTP drifts. It drifted by eight seconds against a
  fifteen-second plan the first time.
- **A GIF pays for every pixel that changes.** The picture is strokes on black, so the black
  is what makes it cheap. The wave and the tunnel change almost every pixel, and the first
  take of the opening clip was 13 MB. The clip is kept short, at 8 frames a second and with
  few strokes, and it is 5 MB. Check the size before you commit one: GitHub loads it every
  time somebody opens the page.

`sphere/count` cannot be swept in a scene, because its setter rebuilds every circle and the
sphere renders as nothing. Step it once.

If you change the recipe under the second clip in the README, change
`tools/demo/kaleidoscope.gd` with it.

## Tests

```
tools/check.sh                      # these, plus the two generators: before a commit
tests/run.sh                        # all the cases
tests/run.sh --only=test_osc        # one file
```

The scripts look for Godot in `$GODOT`, then on the PATH, then for the flatpak.

The cases in `tests/cases/` run the real show headless. There is no test addon to
install, and the CI runs the same script before the exports. A file is a class that
extends `TestCase`, and a method named `test_…` is a test. Declare
`const NEEDS_SHOW := false` in a file that builds its own objects, so that it cannot
depend on the show by accident.

What they hold in place:

- The effects: the contract, off by default, and their settings reaching the shader.
- The launcher: what it opens on is what it hands back, and the keys of `launch.cfg`.
- The settings: unique slugs, a label in both languages, a section, and every string
  in the code that *looks like* a slug must be one. `param()` answers null for a typo,
  and the compiler cannot see that a string is an address.
- The surfaces that write to a setting: OSC, REST and the web bridge.
- The MIDI behaviour (takeover, toggles, held pads), with no controller plugged in.
- The MIDI profiles, against the settings, and the checker's lists against the
  engine's.

To check a refactor that must change nothing, photograph the show before and after, and
compare. There are two photographs, and two of the same code are identical because the
seed is fixed:

```
tests/run.sh --only=zz_snapshot --snap=$HOME/before.json   # what every surface answers
tests/pixels.sh ~/before                                   # what is drawn, 30 frames
```

The first one runs headless and thus sees no picture. The second one drives every effect
and every pass, and needs a display or `cage`. For the "before", use a `git worktree`
under your home, where the flatpak can see it.

## Running it

From the editor, press F5. From a terminal, a headless run is usually what you want,
because it starts the servers without a screen:

```
godot --headless --path .                       # from source
./build/linux/deferlante.x86_64 --headless      # from an export
```

`--headless` skips the launcher on its own, because there is nobody to answer it. To
skip it with a window, pass `-- --skip-launcher`. After a bare `--`, Godot stops
interpreting and gives the rest to the project.

**The ports are the trap.** The show binds 7331 (page), 7332 (WebSocket) and 9000
(OSC). A copy that still runs in the editor holds them. The second copy warns
`cannot listen on ports 7331/7332` and then quietly serves nothing. The *first* one
continues to answer your requests, with its own older copy of the page. When something
that you just changed does not appear, examine that first:

```
ss -tlnp | grep 7331
```

## Debugging

### Poking it from a terminal

```
curl -s localhost:7331/api/params | python3 -m json.tool | head
curl -s -X PUT localhost:7331/api/params/global/chaos -d '{"value": 0.4}'
curl -s -X POST localhost:7331/api/actions/glitch
```

The API answers in English whatever language the screen is in. The page and the panel
follow the launcher. That is on purpose: nobody can write a client against a
specification whose labels change with the room.

`/docs` serves Swagger against the live show, which is the fastest way to see what the
endpoints do.

### Asking what settings exist

```
godot --headless --path . -- --dump-params /some/where/params.json
```

This builds the settings, writes them down and quits without a frame drawn. It is what
the Chataigne generator consumes. It is also a quick way to make sure that a new
setting came out with the bounds that you meant.

### On an Android device

```
adb connect <ip>:5555
adb install -r build/android/deferlante-release.apk
adb shell monkey -p org.deferlante.vj -c android.intent.category.LAUNCHER 1
adb logcat -s godot                       # push_error / push_warning land here
adb shell input keyevent DPAD_DOWN        # the remote, from your desk
```

Screenshots need a file. `adb exec-out screencap -p` comes back corrupt, because the
shell of the device prints a line of its own first.

```
adb shell screencap -p /sdcard/s.png && adb pull /sdcard/s.png
```

If the show binds to loopback there, `adb forward tcp:8331 tcp:7331` cannot get to it.
The show listens on the address of the device, not on `127.0.0.1`. Read
`/proc/net/tcp` to see which one, or point curl at the IP of the device.

Frame times: `dumpsys gfxinfo` does not see the SurfaceView of Godot, and F3 never
gets to the app. Use SurfaceFlinger, second column, differences between rows. See
[the code](the-code.md#android-specifics).

### Things that have wasted an afternoon

- **The flatpak build of Godot cannot see the `/tmp` of the host.** Write anywhere
  under `~/Godot/` instead. This silently produces "no output file" rather than an
  error.
- **An export piped into `tail` never returns.** The gradle daemon holds the pipe open
  long after the APK is finished and signed. Redirect to a file.
- **`pkill -f deferlante` kills your own shell**, whose command line holds the
  pattern. Match on the process name instead: `ps -eo pid,comm`.
- **A new `class_name` needs a re-import** before anything else can parse it:
  `godot --headless --path . --import`.

## Before pushing

```
tools/check.sh
```

CI runs on every push. It exports Linux, Windows and Android, and it makes sure that
the module matches the settings. It also starts the Linux build to make sure that the
build serves the control page. That page ships through the export *filter* rather than
through the code. Thus it is the one piece that can go missing while every build
passes.

Commit messages here explain the *why*, and say what was measured. The history is
meant to read as an account of the decisions, not as a list of changes.
