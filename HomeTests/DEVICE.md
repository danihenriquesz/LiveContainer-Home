# LiveContainer Home on-device checks

Record the build SHA, variant, OS version, device and outcome for each run. These checks are pending until performed on a device with a signed build. Use test apps and disposable data.

| Area | Check | Expected result |
| --- | --- | --- |
| First launch | Start with no guest apps, then restart with an existing library | The launcher opens first. The empty view offers installation. Existing apps retain their data. |
| Installation | Import IPA and TIPA, open an install link, install from Sources, cancel and retry, replace a copy and install another copy | Original prompts, progress and errors appear. Both copies are independently selectable. |
| Launch | Tap an icon, then long-press it without choosing a command | A tap opens the selected app. A long press alone opens its menu without launching. |
| Multitasking | On iOS 16+, open two guest apps in virtual windows with extensions enabled | Windows move, resize and switch using the original controls. Tapping the icon brings its existing window forward. |
| More window modes | Change the default launch mode, check the alternate menu action, use PiP and test separate iPad windows on supported systems | The existing settings govern launch and restoration. |
| Containers | Create a second container and switch using the icon menu, including a shared app | The selected container opens with independent test data. |
| Privacy | Lock an app, cancel authentication, hide a pinned app and search for it by name and identifier | Cancelling leaves it closed. Hidden apps disappear from the Dock, launcher and results. The classic list still supports normal and strict hiding. |
| Customization | Select each theme, cancel the picker, choose a large photo, dim it, change label visibility, restart and remove the saved copy | Styling persists. The original photograph stays in the photo library. |
| Navigation | Swipe pages, rotate, change icon size, pin four apps, unpin one, reorder and remove the last icon on a page | No icons are duplicated or lost. The page selection stays valid. All shortcuts remain available in the menu. |
| Full interface | Open the classic list, use every sort mode, per-app settings, export icon and shortcut actions, then tap the house | The original actions work and the launcher returns. |
| External actions | Import a shared file, open an app URL and source URL, then change tabs | The original handlers run once and present their normal screens. |
| Advanced controls | Visit Settings, storage, Tweaks, JIT options and multiple LiveContainers. Open a secondary instance. | Original capabilities and instance restrictions apply. |
| SideStore | Repeat with the integrated variant, launch SideStore, check refresh, intents and widget | The integrated app and extensions are available. Standalone has no embedded SideStore. |
| Accessibility | Use VoiceOver, larger text, compact landscape, iPad split view and iOS 15 | Controls remain reachable. Icons have a spoken label even with captions off. The iOS 15 tab bar remains available. |
| Dock visibility | Pin four apps, hide the Dock in Customize, search, restart and show it again | Each app appears once. Pin actions are hidden while the Dock is off. The order and all shortcuts return. |
| Window indicator | Compare the global setting with per-app default, yes, no and classic mode. Lock an app. | Only apps that default to multitasking have a badge, inside the upper-right corner in Home, Dock, search and list. The lock, signing progress and VoiceOver remain clear. |
| Launch regression | Update from 1.1.0 with the same variant, existing data and unchanged settings. Cold-launch three times. Wait at least 30 seconds each time without scrolling, then swipe pages, search, toggle the Dock and switch tabs. | Home stays open and navigation works. If it closes, note the step, OS version, device and variant. Save the matching LiveContainer crash report. |
| Model | Use two test apps which log uname and hw.machine on launch. Set one to iPhone 18 Pro Max. Fully close both, reopen in normal mode and in separate windows. Update the first app and then reset its profile. | Only the chosen guest reports iPhone19,7. Other properties stay unchanged. The choice survives replacement. Reset restores the real value. |
| Local profile check | Open the per-app settings of a 64-bit test app. Choose each iPhone 18 Pro Max entry, check its code, tap Check local profile and reset to the actual device. Repeat with a second installed copy. | The choices are distinct. The settings file and local model conversion agree. Reset and selection are isolated by installation. |
| Existing windows | Have a test app open in a multitasking window. Change the profile, close all of that app's windows and return to check the profile. | An open-window notice appears at check time. Changing the setting never terminates the app. A new process uses the selected profile. |
| Storage changes | Switch a test app between private and shared storage. Replace the app while preserving settings. Reopen its preferences. | The latest saved selection is read from the current location. Other settings, data and container assignments are untouched. |
