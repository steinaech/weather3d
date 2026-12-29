# Weather3D

Weather for Godot 4 3D scenes, made to sit next to [Sky3D](https://github.com/TokisanGames/Sky3D)
and [Terrain3D](https://github.com/TokisanGames/Terrain3D):

- its own raymarched clouds on a Sky3D sky, from fair-weather puffs to a dark, lumpy storm
  ceiling, with sunlight, shadows, air colour, fog and wind to match;
- a thunderstorm that can stand on the horizon while it stays dry where you are;
- rain that fills the view, streaks past a moving camera, catches the light and
  splashes where it lands, but not under roofs;
- lightning bolts and flashes that light the clouds up from inside, with thunder that arrives
  after the time sound takes;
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
2. Add a **Weather3D** node to your scene.
3. Set **Links > Sky Path** to your Sky3D node and **Terrain Path** to your Terrain3D node.
4. Pick the starting weather in **Weather > Preset**, and list the presets the forecast may
   use in **Forecast > Forecast**.
5. Add the materials that should get wet (roads, pavements) to **Wetness > Wet Materials**.

Turn on **Editor > Editor Preview** to see the weather in the editor. Everything it changes
on the sky, materials and terrain is put back before each save.

## Presets

A `WeatherPreset` is a resource. Nine come with the addon in `presets/`: clear, partly
cloudy, overcast, drizzle, rain, storm, thunderstorm, distant thunderstorm and fog.

| Group | Settings |
| --- | --- |
| Clouds | Cumulus and cirrus coverage; cloud brightness; base height and thickness (m); billow (flat sheet to heaped); relief (how far lumps sag) |
| Distant Storm | A thunderstorm on the horizon, 0 to 1. Lightning strikes inside it |
| Light | Sunlight, shadow strength and sky brightness (scale the sky's); sky greyness |
| Fog | Fog (scales the sky's fog density); sky haze (how far fog climbs over the clouds) |
| Wind | Speed (m/s) and direction it comes from (Sky3D's convention: 0 north) |
| Rain | 0 dry to 1 heaviest |
| Lightning | Strikes per minute, on average |
| Forecast | Chance (weight), shortest and longest duration |

Because light, cloud brightness and fog are scales, a preset works with any Sky3D look:
tune the sky for clear weather, and the presets darken and thicken it from there.

## Clouds

With **Clouds > Detailed Clouds** on, Weather3D puts its own shader
(`shaders/weather_sky.gdshader`) on the sky's material while it runs. The shader includes
Sky3D's, so the atmosphere, sun, moon, stars and cirrus are still Sky3D's; only its cumulus
clouds are replaced. Sky3D's files are not changed, and its shader is put back before saves.
Sky3D's cumulus settings and debug grids do nothing meanwhile.

- **Cloud Detail** lowers to simple, rounded clouds for a plainer art style.
- **Cloud Steps** trades smoothness for speed.
- **Distant Storm Distance** is how far off a preset's Distant Storm stands; its direction is
  random, from the seed.

The cloud shapes come from two engine-generated `NoiseTexture3D` files in `resources/`. This
needs Sky3D 2.2 and Forward+ or Mobile; in Compatibility the sky keeps Sky3D's own clouds.

## Ground bounce

Sunlit ground lights walls, eaves and the undersides of things. **Ground Bounce** adds that to
the sky's ambient light and reflections, from the sun's and moon's height, colour and strength,
so it follows the time of day and the weather. It is worked out where the sky's lighting is
rendered anyway, so it adds no work per pixel on screen.

- **Ground Bounce** is the strength: 1 is open ground in full sun, 0 is off.
- **Ground Color** is the average colour of the ground around the scene.

It is one light for the whole scene: it does not know about shade, so keep SSAO on. SDFGI works
out real bounce light and takes over where it reaches. Needs Detailed Clouds, and the
Environment's ambient light to come from the sky.

## Skyline

Ambient light and reflections come from the whole sky, even where buildings, trees or hills would
hide it, so without SDFGI shaded walls, roads and glass look washed out. **Skyline** holds back
the sky near the horizon, up to **Skyline Height**, in that lighting only; the sky you see stays
the same. It costs as little as the ground bounce. Leave it at 0 when SDFGI is on.

It also holds back the sky's own flat ground colour below the horizon, so use it together with
Ground Bounce: without that, the undersides of things go almost black.

## Rain

`WeatherRain` builds the rain at run time; nothing is saved in your scene.

- Drops fall around the camera (**Rain Area**, **Rain Height**), densest close by and
  mostly ahead: it reaches only 6 m behind. Each keeps to a box of
  its own size and comes back in on the other side when it leaves it, so rain fills the view up, down and at any speed.
- Streaks point the way drops move past the camera. **Speed Slant** is how much the camera's own speed
  counts. They are lit by the scene, so they sparkle in headlights.
- **Splash Count** splashes land within **Splash Area**, on whatever is highest there.
- **Shelter Layers** are the render layers that stop rain. Take moving things off them, or they leave
  dry patches where they stood when the map of roofs and ground was last drawn.
- **Rain Render Priority** draws rain after glass and Sky3D's fog when raised above theirs.

Scenes saved with an older version have `Rain`, `RainSplashes`, `RainCollision` and `RainSound` nodes
under Weather3D. Delete them.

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
sun energy, sun shadow opacity, cloud intensity, fog density and falloff, and the
atmosphere's sun intensity, sun glow (Mie intensity), day tint and horizon tint (the sky's own
values changed by the preset). Detailed Clouds also swaps the sky material's shader. Set those
through presets rather than on the sky while Weather3D runs.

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

The rain is two GPU particle systems (38,000 drops, 2,600 splashes) and a 512 × 512 heightfield
drawn again each time the camera has moved 8 m. On an RTX 3060 Ti at 3440 × 1440 the particles cost
about 1 ms of graphics time. Sky and material updates run every
**Updates > Update Interval** (0.1 s), since each sky change re-renders its lighting.

The clouds are drawn at half resolution. On an RTX 3060 Ti at 3440 × 1440 they cost
about 1 to 2 ms a frame more than Sky3D's.

## Sounds

The rain and thunder in `sounds/` were generated with ElevenLabs Sound Effects.

## License

MIT. See `LICENSE.txt`.
