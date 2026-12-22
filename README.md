<p align="center">
  <img src="docs/media/ondo.png" width="100" alt="Ondo app icon">
</p>

<h1 align="center">Ondo&nbsp;— Trackpad shortcuts for&nbsp;Mac</h1>

<p align="center">Type numbers, adjust volume and run shortcuts from your Mac&nbsp;trackpad.</p>

<p align="center">
  <a href="docs/media/ondo-demo.mp4">
    <img src="docs/media/ondo-showcase.webp" width="744" alt="Adjusting volume and brightness and tapping the full-height number pad, with the media panel and a close-up of the Reopen tab shortcut below. Open the full demo.">
  </a>
</p>

<p align="center">
  <a href="docs/media/ondo-demo.mp4"><strong>Full&nbsp;demo&nbsp;·&nbsp;41s</strong></a> ·
  <a href="#build-and-run">Build</a> ·
  <a href="docs/guide.md">Guide</a>
</p>

<p align="center"><sub>macOS&nbsp;13+ · Source preview 0.7.0</sub></p>

## Use Ondo on your desktop

1. Click a field in your app and hold **fn + Control**.
2. Tap the trackpad to type. Hold **⌫** to delete several digits.
3. Release to move the pointer.

<p align="center">
  <a href="docs/media/desktop.mp4">
    <img src="docs/media/desktop.webp" width="744" alt="Ondo brightens the screen, enters 129.6 km in a ride log and turns up the volume while a song plays.">
  </a>
</p>

<p align="center">
  <a href="docs/media/desktop.mp4">Desktop&nbsp;demo&nbsp;·&nbsp;15s</a> ·
  <a href="docs/media/desktop-fixed.mp4">Watch&nbsp;without&nbsp;zoom</a>
</p>

Each digit goes straight into your app. **Esc** closes the panel and keeps what you typed.

<sub>The demo uses native Ondo controls, a simulated desktop and replayed&nbsp;touches.</sub>

## Pick a layout

**Direct** is the default. Each tap types in your app.\
**Buffered** lets you check the number first. Release to type it or press **Esc** to discard it.

[Compare the two modes](docs/guide.md#number-pad-modes)

Use a new profile to keep your current layout.

1. Open Ondo in the menu bar and choose **Edit zones**.
2. Select **Profile → New profile**.
3. Open **Templates** and click **Replace** beside the layout you want.

<p align="center">
  <a href="docs/media/template.mp4">
    <img src="docs/media/template.webp" width="744" alt="Choosing Numpad · Direct in Templates and previewing the layout.">
  </a>
</p>

Click the eye to preview the panel. Turn on **Live touches** to see where your fingers land. Ondo pauses actions while you edit. Switch back to your app to try the layout.

## Reopen a closed tab

1. Start with **Media** in a new profile.
2. Choose **Button** and draw a rectangle below the playback controls.
3. Set **Label** to `Reopen tab`.
4. Under **On tap**, choose **Press key / shortcut** and replace `return` with `cmd+shift+t`.

<p align="center">
  <a href="docs/media/reopen-tab.mp4">
    <img src="docs/media/reopen-tab.webp" width="744" alt="Drawing a button and assigning Command Shift T to reopen a browser tab.">
  </a>
</p>

Close a test tab in your browser. Hold **fn + Control** and tap your button to reopen the tab.

[Get the example profile](docs/release/reopen-tab.json)

Save the JSON and choose **Profile → Import**. Check the file first. Profiles can run commands.

## Music and windows

Choose **Media & windows** to adjust volume, pause a song or move the active window.

<p align="center">
  <a href="docs/media/media-controls.mp4">
    <img src="docs/media/media-controls.webp" width="744" alt="Two vertical sliders next to playback controls and buttons for placing windows.">
  </a>
</p>

To use this layout only in Music, open **Profile** and click **Use this profile in…**. Choose Music, then switch back to your usual profile.

[Explore gestures, pages and sliders](docs/guide.md)

## Build and run

Ondo ships as source. You’ll need a compatible trackpad, the Xcode Command Line Tools and an Apple Development signing identity.

```bash
swift test
scripts/build_app.sh --run
```

Open **System Settings → Privacy & Security** and enable both permissions for Ondo.

- **Accessibility** lets Ondo type and move windows.
- **Input Monitoring** lets Ondo detect the activation keys.

If Ondo is missing, click **Show this app in Finder** and add `dist/Ondo.app` manually. Reopen Ondo if macOS asks. Look for **Ready** in the menu bar.

[Build and signing](docs/guide.md#build-and-signing) · [Security and privacy](SECURITY.md)

## Feedback

For bugs, include your macOS version, trackpad model and steps to reproduce the issue.

[Open an issue](https://github.com/savikov/ondo/issues/new) · [Security reports](SECURITY.md#reporting-a-concern)

By [Smokin'SexyDrew](https://t.co/w948AYxyPh) · [Telegram](https://t.me/savikov) · [MIT](LICENSE)
