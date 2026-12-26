# Working on Déferlante

For whoever picks this project up, human or language model. It says where things are,
what must stay true, and how to check your work. The reasons are in
[docs/developing.md](docs/developing.md) and [docs/the-code.md](docs/the-code.md).

Déferlante is a VJ instrument in Godot 4 (GDScript): neon strokes on black, projected in
a dark room, and driven live from a panel, a phone, OSC, MIDI or a gamepad.

## Check your work

```
tools/check.sh                 # tests + Chataigne module + MIDI profiles, about 10 s
tests/run.sh --only=test_osc   # one file of tests
tests/pixels.sh <folder>       # photographs of the show, to compare before and after
```

They find Godot by themselves: `$GODOT`, then `godot` on the PATH, then the flatpak.
**The headless tests compile no shader and draw nothing.** After a change to a `_draw()`,
a shader or a pass, use `tests/pixels.sh` or look at the show.

## Where things are

| Folder | Holds | Start with |
| --- | --- | --- |
| `scripts/show/` | The conductor, the settings, presets, actions, auto-pilot, words | `show_settings.gd`, `vj_controller.gd` |
| `scripts/effects/` | What is drawn: strokes and full-screen passes | `swarm.gd`, `screen_pass.gd` |
| `scripts/control/` | What moves a setting from outside: OSC, web, REST, MIDI, gamepad | `osc_router.gd`, `web_bridge.gd` |
| `scripts/audio/` | Capture, analysis, and what the sound does to the picture | `audio_modulation.gd` |
| `scripts/ui/` | The panel on screen, and the console window | `control_panel.gd` |
| `scripts/launch/` | The screen before the show, and the file it writes | `launch_config.gd`, `launcher.gd` |

`scenes/main.tscn` is the show. `tests/cases/` has one file per part. `chataigne/` is
generated.

## I want to…

| …do this | Edit | Then |
| --- | --- | --- |
| add a setting | one line in `show_settings.gd`, its words in `lang.gd` | regenerate the Chataigne module |
| add an effect | a script on `Swarm` or `ScreenPass`, a node in `main.tscn`, one line in `_build_the_picture()` | give it settings |
| make the sound move something | one line in `AudioModulation._build()` | give it an amount in `show_settings.gd` |
| add a one-shot action | `ShowActions`, `lang.gd`, `OscRouter` | regenerate the Chataigne module |
| add a start-up setting | `launch_config.gd`, `launcher.gd`, `launch_surface.gd`, `lang.gd` | |
| support a MIDI controller | a file in `midi/` | see `docs/midi.md` |

To regenerate: `python3 tools/build_chataigne_module.py`, and commit what it writes. The
recipes in full are in [docs/developing.md](docs/developing.md#recipes).

## What must stay true

- **A setting is declared once.** Every surface derives its list from the
  `ParamRegistry`. Never keep a copy of the list: a copy goes stale in silence.
- **Everything goes through `VJParam.set_value()`.** It clamps, snaps, applies and
  announces. Never write to an effect from a surface.
- **A slug never changes** (`lasers/width`). It is an OSC address in people's consoles and
  a key in their saved presets. The words on screen can change freely.
- **So is the meaning of a value.** Presets store numbers. If you reorder the choices of a
  setting, write the migration in `Presets._upgrade()`.
- **A new effect is off by default.** A preset saved before it existed has no value for
  it, and must come up as it was.
- **The Chataigne module covers everything the show can do.** The generator refuses to
  write one that does not. Repair the cause, do not go around it.
- **The sound never writes to a setting.** It leans on what is drawn (`draw_…`).
- **Never send anything to a MIDI controller.** Its memory belongs to the operator. To
  test, use the virtual port: `tools/fake_midi.py`.
- **Code, comments and docs are in English.** What the operator reads is in both
  languages, in `lang.gd`.

## Traps

- A new `class_name` is unknown until an import: `godot --headless --path . --import`.
  `tools/check.sh` does it.
- A `Callable` made from a method of a `RefCounted` does not keep the object alive. Hold
  the object in a variable.
- Commit the `.uid` file with its script, and move the two together.
- The flatpak build of Godot cannot see `/tmp`. Write under your home.
- A show that still runs holds the ports 7331, 7332 and 9000, and answers in place of
  yours.

## Style

Tabs. Types on everything that has one. A comment says **why**, or what was measured, and
not what the line does. Commit messages do the same.
