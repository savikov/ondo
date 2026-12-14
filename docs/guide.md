# Ondo guide

[Back to Ondo](../README.md) · [Security and privacy](../SECURITY.md)

## Number pad modes

On a fresh install, **Numpad · Direct** sends digits and the decimal point to the focused field as you tap. **⌫** deletes in that field. Releasing the activation keys or pressing **Esc** closes the panel without sending anything else.

Choose **Edit zones → Profile → New profile** to keep your old layout. In **Templates**, click **Replace** next to **Numpad · Buffered** if you prefer to check a number before entering it.

<p align="center">
  <a href="media/number-buffered.mp4">
    <img src="media/number-buffered.webp" width="744" alt="Buffered mode collects 129.6 above the keypad. The document changes only after the panel closes.">
  </a>
</p>

In Buffered mode, **⌫** edits the number in Ondo and **Esc** discards it. By default releasing the keys types the number once. Select the input field and use **When you let go** to change that behavior. Both templates keep the volume and brightness sliders on the left.

[Watch Direct](media/desktop.mp4) · [Watch Buffered](media/number-buffered.mp4)

## Slider appearance

Select a slider under **Zones**. Pick **Wave** for a moving signal or **Tide** for a filled level. Each zone has its own style and direction. Vertical sliders increase from bottom to top, horizontal sliders from left to right. Changing the style keeps the touch area in place. Older profiles use Wave by default.

For two stacked horizontal sliders, add an empty page and open **Templates**, then click **Replace** next to **Volume & brightness · horizontal**. Use **Preview** to check live system readings. A dash means no value was available. Preview does not execute slider scripts.

Use **Add page** before choosing **Replace** to keep your current layout. **Media & windows** pairs vertical sliders with playback controls and window shortcuts. Its track title comes from Music when available and may require macOS Automation access. The artwork is decorative.

[Watch the vertical sliders in action](media/media-controls.mp4)

## Pages and swipes

Use the **Page** picker above the canvas to edit a page. **Add page** creates an empty page. The **…** button renames, reorders or deletes it. In **Templates**, click **Add** to keep existing zones or **Replace** to replace the current page. Both support Undo and Redo. The first page in the list opens each time you activate the panel.

Add a **Swipe zone** to a page to navigate with one finger. Its defaults are swipe left → next page and swipe right → previous page, wrapping at either end. The inspector lets you assign actions to all four directions and adjust the movement distance. Buttons and grid cells can also run **Overlay → Next page / Previous page / Go to page**. The last option provides a page picker.

Page changes cancel captured gestures. Fingers already down must lift before triggering the new page. Buffered input is shared between pages. Direct keys bypass the buffer. Existing version 1 profiles migrate to a single **Main** page, preserving their zones and actions. Exports now use version 3. Version 2 layouts retain their pages. The original single profile file stays untouched. The library is saved on the first edit.

## Profiles and gestures

* **Profile → New profile** adds an empty layout. Use **Templates** to fill it. Import adds a profile alongside your existing ones. Manual selection changes the default. **Use this profile in…** selects an app by bundle ID. Select your normal default again after creating the app-specific profile. **Disable panel in…** takes priority across profiles. Profile switches end the current gesture and clear the input buffer.
* **Sticky mode** is optional. Press the full combination twice within 0.4 seconds to open or close. Esc cancels. **Feedback** enables sound and haptics independently.
* Bind Force Click or two- and three-finger taps on buttons or grid cells. A chord must start on the same device and in the same cell. The first lift resolves the chord. Force Click requires a system stage-2 pressure event and one unambiguous active contact. With competing bindings, ordinary taps fire on release and auto-repeat is disabled.
* Actions run in list order for each gesture. Reorder with the arrows, insert **Chain → Pause**, or use **Add app condition…** to run a step only in the selected foreground app. A step waits for the previous command to finish, including scripts. Esc while armed cancels remaining steps. It cannot undo completed actions or terminate an already launched external command.
* **Status** refreshes while visible, at intervals of 0.5 to 3600 seconds. The Music source requires a running Music app and may request Automation access. System sliders use percentages, script sliders use the command’s units. Preview data on the editor canvas is illustrative.

## Build and signing

The build produces `dist/Ondo.app`. Keep using the same certificate and bundle identifier across builds. Set `TZ_SIGN_IDENTITY` to a certificate name or fingerprint to select one. The build verifies the signed bundle before replacing an older copy. To compare signatures across builds, run `scripts/check_signing.sh`.

Open **System Settings → Privacy & Security**. Enable **Accessibility** for keyboard and window actions and **Input Monitoring** for the activation keys. Use **Show this app in Finder** if you need to add the bundle manually. Reopen Ondo if macOS asks. The menu shows **Ready** once the input service starts.

## Privacy and compatibility

Profiles stay in `~/Library/Application Support/TrackpadZones/profiles.json` for compatibility with earlier builds. The local build has no analytics or automatic update checks. Actions you configure can send text, launch programs, run commands or make network requests. Review profiles before importing or sharing them. See [SECURITY.md](../SECURITY.md).

Ondo uses the private MultitouchSupport and DisplayServices frameworks. Compatibility can change with macOS updates. Three- and four-finger gestures may still activate system shortcuts. External displays may not support brightness changes.

## For maintainers

The local build includes no updater. For distribution, run `scripts/prepare_sparkle.sh` to verify and extract the pinned Sparkle release. Run `.build/update-kit/bin/generate_keys` once for a new update channel. Preserve the private key in Keychain. Set `TZ_PUBLIC_KEY` to the public key, `TZ_FEED_URL` to the HTTPS appcast URL, `TZ_VERSION` and an increasing numeric `TZ_BUILD`. Set `TZ_SIGN_IDENTITY` to the Developer ID Application certificate name. `scripts/build_app.sh --distribution` builds separately in `dist/distribution`. Automatic checks require opt-in in the menu.

Only for an approved public release, set `TZ_NOTARY_PROFILE` to a configured notarytool Keychain profile. `scripts/notarize.sh` builds and submits the ZIP to Apple, staples the ticket and checks the app. Generate the signed appcast using `.build/update-kit/bin/generate_appcast` on the release archives. Hosting the appcast and archives is a separate publishing step.
