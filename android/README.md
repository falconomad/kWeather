# [k]Weather for Android

A native Android app in Java, without any extra libraries. Android 8 or later.

## Run it

1. Open Android Studio, choose **Open**, and select this folder.
2. Wait until the sync at the bottom has finished. The first time it downloads the build tools.
3. Connect a phone with USB debugging on, or create an emulator, and press the green **Run** button.

Widgets: hold an empty spot on the home screen, choose **Widgets**, then **[k]Weather**.

## Where things are

Code is in `app/src/main/java/com/falconomad/kweather`.

| What | File |
| --- | --- |
| Weather service and city search | `OpenMeteo.java` (the only file that knows the service) |
| Main screen and its layouts | `HomeView.java` |
| Movement of the characters | `ObjectMotion.java`, `Stage.java` |
| Drawing on the graphics chip | `Painter.java`, `assets/shaders` |
| Messages | `Talk.java` |
| Sounds | `SoundBox.java`, `assets/sounds` |
| Widgets | `Widgets.java`, `WidgetArt.java`, `WidgetSetup.java` |

The shaders are translated from the iPhone app's Metal files. If a character changes there, translate them again instead of editing them here.

On the widgets only the character moves: it sways slowly by one and a half degrees to each side, in step with the screen (`sway_*.xml`), and it blinks (`blink_*.xml`). Drops and flakes are part of the picture and hold still. Everything stops when the widget is out of sight, and stays away in battery saver and when animations are switched off.

## Battery and speed
The same rules as on the iPhone, see `ios/README.md`. `Pace` decides when the next picture is due, so that a scene runs equally fast on screens with 60, 90, 120 or 144 pictures a second. The object and the drops on the glass each have their own pace. It also holds the rules for how many pictures a second make sense.

## Tests

`./gradlew testDebugUnitTest` checks the forecast, the rain timing and the movement. The iPhone app has the same cases: change both together.

## Weather data

Weather data by [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). The free service is for non-commercial use: no ads, no subscriptions.
The credit below the list of days has to stay as long as this service is used.

To switch to Apple's WeatherKit later, replace `OpenMeteo.java`. Apple's private key must stay on a small server, never inside the app.

## Font

Nunito, SIL Open Font License. The licence is in `assets/fonts/OFL.txt`.
