# BOES Gym

<p>
  <img src="Artwork/Previews/AppIcon-Light.png" width="112" height="112" alt="BOES Gym light app icon with !B engraved in a weight plate">
  <img src="Artwork/Previews/AppIcon-Dark.png" width="112" height="112" alt="BOES Gym dark app icon with !B engraved in a weight plate">
</p>

I built BOES Gym for my iPhone 15 Pro so I could start a rest timer and check the next exercise without leaving the same screen. The app combines three one-tap countdowns with a Markdown workout library. It uses native SwiftUI and Liquid Glass and follows the iPhone’s light and dark appearance. The interface is in Italian.

<p>
  <img src="Artwork/Previews/Split-Dark.png" width="235" alt="Dark split view with a running countdown above the current workout">
  <img src="Artwork/Previews/Timer-Light.png" width="235" alt="Light timer view showing the end-of-timer alert and three rest presets">
</p>

## Between sets

- **Start and stop.** Tap the 30, 60 or 90 second preset to start. Tap the active preset again to stop, or tap a different preset to start its countdown. The sliders button lets you change all three durations.
- **See when rest ends.** The ring shows the time remaining and pulses when the countdown ends. Tap the dial to dismiss the alert. The countdown keeps time when you switch apps. With Live Activities enabled, it also appears on the Lock Screen and on supported iPhones in the Dynamic Island.
- **Keep the workout visible.** The split view puts the countdown above the current plan. Jump to a workout section from the menu, or switch to the centered timer when you want the whole screen for the countdown.

## Workout plans

Open **Schede** (Workouts) to create a plan. Give it a start date and write the plan in the full-height Markdown editor. **Anteprima** (Preview) shows the formatted plan. The newest plan is the current one, and its start date tells you how many weeks you’ve been using it. Plans are stored as local Markdown files.

Use the Italian column labels below to make exercise rows editable from the preview. Exercise names can be in any language. Reps can be a single number or a range. Enter rest as a single number of seconds and leave the weight blank for a bodyweight exercise.

```markdown
# Forza A/B

## Giorno A · Parte superiore

| Esercizio | Serie | Ripetizioni | Peso (kg) | Recupero (s) |
| --- | ---: | ---: | ---: | ---: |
| Panca piana | 4 | 6 | 45 | 90 |
| Rematore al cavo | 3 | 8–12 | 35 | 75 |
```

Tap an exercise in the preview to change its sets, reps, weight or rest. The weight controls move by 1 kg, and the rest controls move by 5 seconds. When the same exercise has the same previous values elsewhere in the plan, the editor offers to update those rows too.

## Build and run

The app targets **iOS 26 or later**. I tested it using **Xcode 27.2** on both an iPhone 15 Pro simulator and an iPhone 15 Pro.

```sh
git clone https://github.com/boesbo/BOES-Gym.git
cd BOES-Gym
open BOESGym.xcodeproj
```

- **Simulator.** Select the `BOESGym` scheme and an iPhone simulator, then press **⌘R**. Xcode resolves the Swift Markdown dependency through Swift Package Manager. [Swift Markdown](https://github.com/swiftlang/swift-markdown)
- **Physical iPhone.** In **Signing & Capabilities**, select your Apple development team for `BOESGym` and `BOESGymTimer`. If you need a new app bundle identifier, give the timer extension the same identifier with `.timer` appended. Connect the iPhone, select it as the run destination and press **⌘R**. Keep Developer Mode enabled to use the development build. [Apple’s Developer Mode guide](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)

To keep your signing team in a local file, set `DEVELOPMENT_TEAM` in `Configuration/Signing.local.xcconfig`. Git ignores that file. Apple’s free Personal Team provisioning profiles expire after seven days. Run the project from Xcode again to renew them. [Apple’s developer account guide](https://developer.apple.com/help/account/basics/about-your-developer-account/)

## Tests and artwork

Run **Product → Test** in Xcode with an iPhone simulator selected. The UI tests cover preset persistence, countdown expiry after leaving the app, split layout, rest-time editing and updates to matching exercises.

The app icon is a layered Icon Composer document with light and dark appearances. The original **!B** mark is engraved into the weight plate. [Icon Composer source](App/AppIcon.icon) · [Apple Icon Composer](https://developer.apple.com/icon-composer/)
