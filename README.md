# Weather3D

Weather for Godot 4 3D scenes, made to sit next to [Sky3D](https://github.com/TokisanGames/Sky3D)
and [Terrain3D](https://github.com/TokisanGames/Terrain3D):

- clouds, sunlight, shadows, fog and wind on a Sky3D sky;
- rain around the camera, with splashes and sound, that stops under roofs;
- lightning bolts and flashes, with thunder that arrives after the time sound takes;
- a world that gets wet in the rain and dries afterwards: materials and Terrain3D textures
  darken and shine;
- a seeded forecast that moves between weather presets.

Sky3D and Terrain3D are optional. Weather3D talks to them only through their properties,
so it has no compile-time dependency on either.

## Setup

1. Put this repository in your project's `addons/weather_3d/` folder, either as a git
   submodule (`git submodule add https://github.com/steinaech/weather3d.git addons/weather_3d`)
   or by cloning or copying it there. Then enable **Weather3D** in
   Project Settings > Plugins. Enabling it adds the `weather_wetness` and `weather_rain`
   shader globals.
2. Add a **Weather3D** node to your scene. It adds its rain nodes as children
   (`Rain`, `RainSplashes`, `RainCollision`, `RainSound`); save the scene to keep them.
3. Set **Links > Sky Path** to your Sky3D node and **Terrain Path** to your Terrain3D node.
4. Pick the starting weather in **Weather > Preset**, and list the presets the forecast may
   use in **Forecast > Forecast**.
5. Add the materials that should get wet (roads, pavements) to **Wetness > Wet Materials**.

Turn on **Editor > Editor Preview** to see the weather in the editor. Everything it changes
on the sky, materials and terrain is put back before each save.

## Presets

A `WeatherPreset` is a resource. Eight come with the addon in `presets/`: clear, partly
cloudy, overcast, drizzle, rain, storm, thunderstorm and fog.

| Group | Settings |
| --- | --- |
| Clouds | Cumulus and cirrus coverage (absolute); cloud brightness (scales the sky's) |
| Light | Sunlight and shadow strength (scale the sky's) |
| Fog | Fog (scales the sky's fog density) |
| Wind | Speed (m/s) and direction it comes from (Sky3D's convention: 0 north) |
| Rain | 0 dry to 1 heaviest |
| Lightning | Strikes per minute, on average |
| Forecast | Chance (weight), shortest and longest duration |

Because light, cloud brightness and fog are scales, a preset works with any Sky3D look:
tune the sky for clear weather, and the presets darken and thicken it from there.

## Lightning and thunder

A preset's **Lightning** sets how often lightning strikes. How strikes look and sound is one
`WeatherLightningSettings` resource, `presets/lightning.tres` unless you give Weather3D's
**Lightning** another: brightness, colour, how near and far strikes are, bolt shape, and the
near and far thunder sounds.

Flashing light can harm people with photosensitive epilepsy. Strikes are always at least
1.5 seconds apart and flash at most twice, so there are never three flashes in a second.
Also give players a setting for `flash_strength`: at 0 they only hear the thunder.

## What it drives on Sky3D

Cumulus coverage, cirrus coverage, wind speed and wind direction (set from the preset), and
sun energy, sun shadow opacity, cloud intensity and fog density (the sky's own values times
the preset). Set those through presets rather than on the sky while Weather3D runs.

## Scripting

```gdscript
weather.set_weather(preload("res://addons/weather_3d/presets/storm.tres"), 20.0)
weather.strike_lightning()  # one strike now, in any weather
weather.reseed(day_number)  # replayable forecast; picks a settled weather at once
weather.wetness_changed.connect(func(wetness): print(wetness))
```

Signals: `weather_changed(preset)`, `rain_changed(intensity)`, `wetness_changed(wetness)`,
`wind_changed(speed, direction)`, `lightning_struck(at, distance)`. `get_current()` returns the
weather of the moment (a blended preset). After editing the preset in force, or changing the
weather while the game is paused, call `refresh()` to show it at once. `set_wetness(share)`
wets or dries the world.

Custom shaders can read `global uniform float weather_wetness;` and
`global uniform float weather_rain;`.

## Performance

The rain is one GPU particle system (about 10,000 drops over a 60 m square at full rain,
scaled down by rain strength) plus a splash sub-emitter and a 512 × 512 collision
heightfield that re-renders when the camera moves. Sky and material updates run every
**Updates > Update Interval** (0.1 s), since each sky change re-renders its lighting.

## Sounds

The rain and thunder in `sounds/` were generated with ElevenLabs Sound Effects.

## License

MIT. See `LICENSE.txt`.
