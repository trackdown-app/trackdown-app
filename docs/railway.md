# The model railway

The game is played out on a 3D model railway, the same one as on trackdown.nl. A crate marked "?" stands over the mystery station. Six tracks run into it, one per guess. Each guess sends its trains down its own track towards the crate, and once the game is over the crate lifts off.

The website's side is [`docs/railway.md` in trackdown-website](https://github.com/trackdown-app/trackdown-website/blob/main/docs/railway.md). The two are drawn by different code from the same numbers, so change them together.

`RailwayView` (package `Railway`) puts it on a screen: give it a `RailwayState`, made from the guesses and the game's status. It is a drawing only, hidden from VoiceOver and without gestures: the guess list says the same in words.

## What it may show

`RailwayState` is made from what the guess list has, and nothing else. So the drawing cannot give the station away: an unknown change is a platform with a "?", and the station under the crate is the same model for every puzzle.

## On the playing screen

`PlayingView` is the railway's stage. The whole screen has the railway's ground color, `hero`. The header stands on it, the railway stays below the toolbar, and the guess list slides over it on one pane of glass (`railwayGlassPane()`). A new guess scrolls the list back, so its trains are in sight.

- **Its height** is at most 38% of the clues' height, so a guess fits below it. The keyboard makes it smaller; the suggestions do not, or it would jump with every letter. On the smallest iPhones the list has to be scrolled to read a guess while the keyboard is up.
- **Beside a side toolbar**, as on iPhone Duo, the pane slides under the toolbar where the column reaches it, and sticks out 16 points where it does not. The railway keeps to the guesses' column.
- **Its drawing is larger than the railway** (`RailwayMargins`): the sky goes on behind the header, so the crate flies off the screen, and the tracks go on behind the pane's round corners.
- **It leaves** at accessibility text sizes, in iPhone Duo's tabletop pose, at a compact height, and when it cannot be drawn. The guess list has the whole screen then.
- **The ending.** `RailwayView.endingDuration` after the last guess the results open. They open right away with Reduce Motion, with VoiceOver and where there is no railway. "See results" does not wait either. A finished game that is opened again shows the station without the lift.

## In How to play

The Maastricht example runs in on a small railway of its own, above the trip line that the text explains. It leaves at accessibility text sizes and when it cannot be drawn.

## The tracks

`RailwayLayout` lays a trip on its track:

- **Length is time**, on the guess list's own scale (`TripLineGeometry.lineFraction`): 150 minutes fill the track. The website's scale differs per network; here a train and the line below it agree.
- **A ride** is a bed in its line's color with a train on it, in `line1`, `line2` and `line3` in the order of the changes.
- **A change** is a round platform between two rides, with a "?" while its station is unknown.
- **The guess** is the dot where the trip starts.
- **The gantries** stand at every half hour, measured from where the trips end.
- **The correct guess** has no trip. Its station is the one in the crate.

A ride or change too short to see gets a least length, so the railway is approximate; the guess list is the exact reading.

## Movement

| When | What moves |
| --- | --- |
| The screen opens | The tracks run out, the crate drops on and the trees and houses pop up, once, in about 1.3s. Kept guesses are simply there. |
| A guess | Its trains leave the dot one after the other and the platforms rise as they pass, longer the longer the trip. |
| The game is over | The crate tugs, lifts and flies off, and the station's clock tower rises. Only a win throws paper. |
| Another network or puzzle | Nothing. What was still moving ends at once, and the other game is simply there. |
| The phone is tilted | The table turns up to about 10 degrees with it ([Tilt](#tilt)). |

With Reduce Motion every movement jumps to its end (`Timeline.isStill`) and the table does not turn. A movement goes on by at most 60ms per frame, so a slow device plays it slower rather than skipping it.

## Tilt

On the website the table turns with the mouse; here it turns as the phone is tilted. The camera moves the way the player's eyes do, as if the table stood behind the glass: turn the right side of the phone away and more of the railway's left shows.

- **A change of grip counts, not the grip.** `Tilt` takes the way the phone is held as the rest, and a new grip becomes the rest within a few seconds. So the railway is seen from its own place whether the player sits, stands or lies down.
- **A phone lying still draws nothing.** Changes under about 0.2 degrees are left out.
- **Off** with Reduce Motion, in Low Power Mode, while the guess list covers the railway and while another app is in front. The sensor is off then too.
- `DeviceMotion` reads gravity 30 times a second, with the view as Core Motion's reference body, so it follows the screen when that rotates. It asks for no permission; see [privacy.md](privacy.md#motion).

The simulator has no such sensor, so tilt has to be checked on an iPhone. `TiltTests` covers the maths.

## Drawing

RealityKit draws it, through `RealityRenderer` rather than a `RealityView`. A `RealityView` draws every frame for as long as it is on screen; `RealityRenderer` draws when it is asked to. `RailwayCanvasView` asks for a frame when something changed and for the next one while something moves, so a railway at rest costs nothing.

- `RailwayScene` holds the parts and moves them. The models are built off the main actor.
- `RailwayRenderer` draws the scene into a texture. It builds and draws on macOS too, which is how the colors below were measured.
- `RailwayCanvasView` puts that texture on the screen at no more than 2 pixels per point.

When the scene cannot be built, `RailwayView` calls `onFailure` and the screen goes on without the railway.

## The models

`RailwayModel` has every part: the crate, the station, the tracks, the trains, the platforms, the gantries, the trees and the houses. They are the website's (`railway-models.ts`), built in code from the same shapes at the same sizes. `Geometry` makes those shapes, because RealityKit's own have other facets and corners. There are no model or texture files.

## Day and night

`RailwayPalette` holds the colors for day and night, those of the website's `railway-materials.ts`. At night the windows, the clock and the gantries' lamps are lit.

RealityKit does not light a scene the way three.js does, so three things are made up for:

- **Paint.** RealityKit draws a light matte color brighter than asked, by 0.495 times the color itself, and mixes light and paint in Display P3. `MatteLight` works out the base color that comes out as on the website.
- **The sky light** is a two-colored picture of the surroundings, which lights a matte surface the same way.
- **The ground** is not drawn, only the shadows on it, so it is exactly the `hero` color of the screen around it. The sun is a "real world proxy" and the table an occlusion material: what an AR app uses to drop shadows on a real table.

Measured at the same points in the website's still pictures, most painted faces are within a few steps out of 255 of each other. Shadows on the ground are a little lighter, most at night.

## Tests

`RailwayTests` covers the layout, the movements' clock, the shapes, the tilt, the camera's framing and the paint correction. The drawing itself has no automated test: look at it after changing it, in light and dark. The previews in `RailwayView.swift` show no guesses, four guesses, solved and missed.
