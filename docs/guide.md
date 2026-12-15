# Ondo guide

[Ondo](../README.md) · [Build](#build-and-signing) · [Privacy](../SECURITY.md)

<p align="center">
  <a href="media/ondo-demo.mp4">
    <img src="media/ondo-showcase.webp" width="640" alt="The number pad, vertical sliders, playback controls and a custom Reopen tab button.">
  </a>
</p>

<p align="center"><a href="media/ondo-demo.mp4">Watch the full walkthrough</a></p>

## Number pad modes

Both layouts keep volume and brightness on the left. Choose when to send the number.

### Direct

**Numpad · Direct** is the default on a fresh install. Tap a digit or the decimal point to type it in the active field. Hold **⌫** to keep deleting in that field.

Release the keys or press **Esc** to close the panel. Anything you typed stays in the document.

[Watch Direct](media/desktop.mp4) · [Watch without zoom](media/desktop-fixed.mp4)

### Buffered

**Numpad · Buffered** shows the number above the keys. Use **⌫** to correct it before it reaches your app.

<p align="center">
  <a href="media/number-buffered.mp4">
    <img src="media/number-buffered.webp" width="744" alt="The number 129.6 appears above the keys. The document changes only when the panel closes.">
  </a>
</p>

Release the keys to enter the number once. Press **Esc** to discard it. To change the release action, select the input field in the editor and open **When you let go**.

[Watch Buffered](media/number-buffered.mp4)

### Switch layouts

1. Choose **Edit zones** from the menu bar.
2. Select **Profile → New profile** to keep your current layout.
3. Open **Templates** and click **Replace** beside your preferred number pad.

Updates preserve your bindings.

## Slider appearance

Select a slider under **Zones**. Choose **Wave** for a moving signal or **Tide** for a filled bar. You can change the style and direction of each slider without moving its touch area.

- Slide up on vertical sliders to increase the value.
- Slide right on horizontal sliders to increase the value.

Older profiles use **Wave** by default.

### Stack two sliders

1. Click **Add page** to keep your layout.
2. Open **Templates** and click **Replace** for **Volume & brightness · horizontal**.
3. Click the eye to preview live system values. A dash means there’s no reading.

Preview skips slider scripts. The editor canvas uses sample values.

### Add playback controls

**Media & windows** pairs vertical sliders with playback and window controls. The track title comes from Music and may require Automation access. The artwork is a placeholder.

[Watch the vertical sliders](media/media-controls.mp4)

## Pages and swipes

The panel opens on the first page. Use the **Page** picker above the canvas to edit another page.

- **Add page** creates a blank page. Click **…** to rename, move or delete pages.
- In **Templates**, **Add** keeps existing zones. **Replace** clears the current page first.
- **Undo** and **Redo** work with both options.

### Move between pages

Add a **Swipe zone** and swipe with one finger. Swipe left for the next page or right for the previous one. The last page wraps back to the first.

Use the inspector to adjust the swipe distance and assign actions to all four directions. For a button or grid cell, open **Overlay** and choose **Next page**, **Previous page** or **Go to page**. The last option lets you pick a specific page.

Changing pages cancels active gestures. Lift your fingers before using the new page. Buffered input carries over between pages. Direct keys still type straight into your app.

## Profiles and gestures

### Choose a profile for an app

1. Create a layout with **Profile → New profile** and **Templates**, or import a profile.
2. Choose **Use this profile in…** and select the app.
3. Switch back to the profile you want everywhere else.

Manual selection sets the default. Ondo matches apps by bundle ID. **Disable panel in…** overrides every profile. Switching profiles ends the current gesture and clears buffered input.

### Keep the panel open

Enable **Sticky mode** and press the full key combination twice within 0.4 seconds. Repeat to close the panel, or press **Esc** to cancel. Under **Feedback**, set sound and haptics separately.

### Use multiple fingers

Use Force Click or tap a button or grid cell with two or three fingers.

- Start all touches on the same trackpad and in the same cell. The first lift triggers the gesture.
- Force Click requires a stage-two pressure event and one clear contact.
- When bindings compete, a regular tap fires on release and auto-repeat turns off.

### Run several actions

Ondo runs actions in order. Each step waits for the previous one to finish, including scripts.

- Use the arrows to reorder steps or insert **Chain → Pause** to add a delay.
- Choose **Add app condition…** to limit a step to one foreground app.
- Press **Esc** while the panel is open to cancel pending steps.

Completed actions stay in effect. External commands that have already started can keep running.

### Show a live value

**Status** refreshes while visible. Set the interval from 0.5 seconds to one hour. For track details, keep Music open and allow Automation access if prompted.

System sliders show percentages. Script sliders use the units your command returns.

## Build and signing

Follow the [build instructions](../README.md#build-and-run) to create `dist/Ondo.app`. The build verifies the signed bundle before replacing your existing copy.

Keep the same certificate and bundle identifier across builds. Set `TZ_SIGN_IDENTITY` to a certificate name or fingerprint to choose a signing identity.

Run `scripts/check_signing.sh` to compare signatures.

### Grant permissions

Open **System Settings → Privacy & Security** and enable both permissions for Ondo.

- **Accessibility** allows typing and window actions.
- **Input Monitoring** detects the keys you hold to open the panel.

Click **Show this app in Finder** if you need to add the app manually. Reopen Ondo if macOS asks. The menu shows **Ready** once the input service starts.

## Privacy and compatibility

Local builds have no analytics or automatic update checks. Profiles can type text, launch apps, run commands and make network requests. Review them before importing or sharing.

[Read the security notes](../SECURITY.md)

### Trackpads and displays

Ondo uses two private macOS frameworks, MultitouchSupport and DisplayServices. Support can change with macOS updates.

- Three- and four-finger gestures can still trigger system shortcuts.
- Some external displays don’t support brightness changes.

### Older profiles

Ondo keeps profiles at the same path used by Trackpad Zones.

```text
~/Library/Application Support/TrackpadZones/profiles.json
```

- Version 1 layouts move to a single **Main** page with their zones and actions intact.
- Version 2 layouts keep their pages. New exports use version 3.

Ondo saves the library on your first edit and leaves the original single-profile file untouched.

## For maintainers

Local builds omit the updater. Distribution builds let users opt in to automatic checks from the menu.

### Prepare a distribution build

1. Run `scripts/prepare_sparkle.sh` to verify and extract the pinned Sparkle release.
2. Run `.build/update-kit/bin/generate_keys` once per channel.
3. Keep the private key in Keychain and set the variables below.
4. Run `scripts/build_app.sh --distribution`. The output goes to `dist/distribution`.

| Variable | Value |
| --- | --- |
| `TZ_PUBLIC_KEY` | Sparkle public key |
| `TZ_FEED_URL` | HTTPS appcast URL |
| `TZ_VERSION` | Release version |
| `TZ_BUILD` | Increasing build number |
| `TZ_SIGN_IDENTITY` | Developer ID Application certificate name |

### Publish an approved release

1. Set `TZ_NOTARY_PROFILE` to your notarytool Keychain profile.
2. Run `scripts/notarize.sh` to build the ZIP, submit it to Apple, staple the ticket and check the app.
3. Run `.build/update-kit/bin/generate_appcast` on the release archives.
4. Publish the appcast and archives on your update server.
