# [k]Weather

A weather app where one 3D object becomes the weather. iPhone, iOS 18 or later. Build with Xcode 27.1 or later for iPhone Duo (`Views/Fold.swift` says how to build without it).

## Run it on your iPhone
1. Open `kWeather.xcodeproj`.
2. Click the blue project icon, then the kWeather target, then Signing & Capabilities. Choose your Apple ID under Team. If Xcode says the bundle identifier is taken, change it slightly.
3. Connect the iPhone, choose it at the top of the window and press Run (Cmd R).
4. The first time, turn on Developer Mode on the iPhone (Settings, Privacy & Security) and trust your Apple ID (Settings, General, VPN & Device Management).

With a free Apple ID the app stops opening after 7 days. Press Run again to renew it.

## Where things are
- `Object/Object.metal`: every shape, colour and light. No images are used.
- `Object/Glass.metal`, `Object/GlassView.swift`: water drops on the screen. They sleep until the rain cloud is tapped or flicked.
- `Object/LightModel.swift`: where the sun is, for the shadow of the big number. The light on the screen itself is `lightField` in `Object.metal`.
- `Object/Tilt.swift`: which way is down. Rain slants and drops run that way.
- `Object/ObjectMotion.swift`: springs, spin and melting between forms.
- `Object/Figure.swift`: draws the character on a thread of its own, so that text, layout and touches never hold it up.
- `Shared/OpenMeteoSource.swift`: live weather for testing. Its free tier is non-commercial, so replace it with WeatherKit before release.
- `Shared/Weather.swift`: `WeatherSource` is the one protocol WeatherKit has to conform to.
- Places, then "Meet the characters", shows all twelve forms.

## Tests
`swift test` in this folder checks the forecast logic in `Shared`: gaps in the reply, the shift to what is measured now, the rain line, days across clock changes, and places without a sunrise. `Package.swift` is only for tests. The tests never go online: they build their replies in `ForecastTests/SampleReply.swift` or read real ones saved in `ForecastTests/Samples` (weather data by [Open-Meteo.com](https://open-meteo.com/), CC BY 4.0).

`MotionTests` plays the movement without a screen: a bounce is the same at every pace, the pace doesn't change in the middle of one, forms melt back without a jump, and rain comes and goes drop by drop.

## Measuring
`tools/measure.sh simulator <id>` or `tools/measure.sh phone <id> <team>` builds a separate app, "kWeather measure", with weather made up for each scene. It writes pictures a second, late pictures, processor time, graphics time and memory for each one. `Measure.swift` is left out of the normal app. Compare two versions on the same device, one after the other. The simulator says nothing about battery or heat, and little about a phone's graphics chip.

## Widgets
`kWeatherWidgets` is a second target. `Shared` belongs to both.
- Now (small, medium, large, tall), Next hours, Umbrella, One measure, Now and tomorrow (a pair for iPhone Duo), Lock Screen.
- `LiveCharacter.swift` explains how they move: clocks with special fonts work as shutters. Only the eyes move: they blink every 10 seconds. Drops are part of the picture and hold still. Nothing should fall, turn or fly in a widget: an iPhone draws its clocks at most about 20 times a second, and that stutters. Only public features are used. iOS stops a widget at 30 MB, so keep the pictures few. Everything holds still in Low Power Mode, with Reduce Motion, on the dimmed Always-On screen, and when Animate is off in the settings of the widget.
- The pictures in `Characters.xcassets` are made from `Object.metal`. If a character changes there, they must be made again. The drops under the clouds were placed by hand, so that they stand evenly.
- App and widgets share places and unit through the App Group in `Support/kWeather.entitlements`. If you change the bundle identifier, change it there too.

## Sounds
`Services/SoundBox.swift`. All sounds are generated, so there are no licences to clear. Places has a switch for sounds, and one for silent mode.
`playScene` plays the weather of a character once when it appears: at launch, in another city, behind another tab, in "Meet the characters", and after ten minutes away.

## Smooth scrolling
- The light (`lightFragment`) fills the screen at 1.5 pixels per point. The object (`objectFragment`) has its own sharp view inside the scrolling page, so the system moves it.
- `StageView.draw` holds the object still while the page scrolls if one picture of it takes more than 4 ms.
- Stars, rain and snow are in `Sky.metal`.

## Battery and speed
- `Object/Pacing.swift` holds these rules. It keeps the pace for 0.3 seconds after a movement, so it doesn't change in the middle of a swing. `ObjectMotion.step` always counts in 120ths of a second, so movement looks the same at every pace.
- When the phone gets warm, the object gets no sharper. When it gets hot, it also gets less sharp, in steps.
- Nobody has touched the app for 45 seconds: the light, rain and snow behind the character get by with half as many pictures. The character keeps its pace.
- Widgets ask for weather every 30 minutes, at night every 60, and share one request.
- The character is drawn 60 times a second, also at rest, so that its slow sway is smooth. Under a finger, and until it has come to rest after that, 120 times on phones that can show it (`Support/App-Info.plist` allows it). It falls back to 60 if the graphics chip is too slow for that, and to 30 in Low Power Mode, on a hot phone, or while it holds still with Reduce Motion.
- The light is drawn only 10 times a second unless it moves. Empty layers are switched off.
- On the folded lake and in previews the character is part of the whole picture. There the main thread draws it, 30 times a second at rest and 60 while it moves.
- Drops on the glass: 60 pictures a second, and 30 in the cases of the first line (`GlassFeed.isSlow`).
- `reach` in `Object.metal` is the area that gets drawn. If a form grows, its limits there must grow too, or its edge is cut off. The Android shaders hold the same numbers.
- `StageView.adapt` lowers the sharpness only if pictures nearly miss their turn many times in a row, and raises it again.
- `DetailSections` is `Equatable`, `SunShadow` alone follows the light: scrubbing and dragging redraw only what changes.
- `WeatherCache` is shared by app and widgets. Location is asked for at most every ten minutes. Everything stops when the app isn't in front.

## What it says
`Shared/Talk.swift` holds the playful lines, by weather, warmth and time of day.

## iPhone Duo
Choose the iPhone Duo simulator (iOS 27.1 or later) and use its hinge controls.
- One stage (`StageLayer`) lies behind the whole main screen and stays alive when the phone folds. `StageView.noticeNewScreen` sees the change and lets the object roll in from the fold or the left border.
- Open: object left, numbers right, all tabs along the bottom of the whole screen.
- On a table: the fold is a waterline. Closing is a sunset, opening a sunrise.
- `ObjectMotion.rollIn` holds the speed of the entrance, `HingeFeed.openness` the hinge angles.

## Automatic build
GitHub builds the app and its widgets for the simulator, without signing, on every pull request and every change on `main` that touches this folder. See `.github/workflows/ios.yml`. It shows compile errors, but not how anything looks or moves.

## Not built yet
WeatherKit, severe weather alerts.
