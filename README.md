<p align="center">
  <img src="docs/media/ondo.png" width="100" alt="Ondo app icon">
</p>

<h1 align="center">Ondo</h1>

<p align="center">Hold <strong>fn + Control</strong> to turn your Mac trackpad into a control panel.</p>

<p align="center">
  <a href="docs/media/ondo-demo.mp4">
    <img src="docs/media/ondo-showcase.webp" width="744" alt="Adjusting volume and brightness and tapping the full-height number pad, with the media panel and a close-up of the Reopen tab shortcut below. Open the full demo.">
  </a>
</p>

<p align="center">
  <a href="docs/media/ondo-demo.mp4"><strong>Watch the demo · 41s</strong></a> ·
  <a href="#build-and-run">Build from source</a> ·
  <a href="docs/guide.md">Guide</a>
</p>

<p align="center"><sub>macOS 13+ · Source preview 0.7.0 · Demos use native views and simulated touches.</sub></p>

## Use Ondo on your desktop

Select a number in your document and hold **fn + Control**. With **Direct**, each tap types straight into the active field. In the clip, the rider enters `129.5`, taps **⌫** and fixes the distance to `129.6` while the panel stays open.

<p align="center">
  <a href="docs/media/desktop.mp4">
    <img src="docs/media/desktop.webp" width="744" alt="The Ondo number pad opens beside a cycling log on macOS. The distance updates with each tap, including Backspace.">
  </a>
</p>

Release the keys to return to the pointer. **Esc** closes the panel and keeps what you typed. [Watch the desktop clip · 8s](docs/media/desktop.mp4)

## Pick a layout

Choose **Edit zones** in the menu bar, then **Profile → New profile** to keep your current layout. Open **Templates**, click **Replace** beside your preferred number pad and click the eye to preview it.

- **Numpad · Direct** is the default on a fresh install. All four rows fill the panel height. Hold **⌫** to delete repeatedly in the active app.
- **Numpad · Buffered** lets you check the number in Ondo first. Release to type it, or press **Esc** to discard it. [See how Buffered works](docs/guide.md#number-pad-modes).

Existing profiles keep their original bindings when you update.

<p align="center">
  <a href="docs/media/template.mp4">
    <img src="docs/media/template.webp" width="744" alt="Choosing Numpad Direct and previewing the finished panel. Open the setup video.">
  </a>
</p>

Turn on **Live touches** to check where your fingers land. Actions pause while Ondo is active. Switch back to your document to try the panel.

## Give a shortcut its own button

Closed a browser tab by mistake? Add a button below the playback controls to reopen it.

1. In a new profile, apply the **Media** template. Select **Button** and drag a rectangle below the controls.
2. Set **Label** to `Reopen tab`. Under **On tap → Press key / shortcut**, replace `return` with `cmd+shift+t`.
3. Switch to your browser, close a test tab, then hold **fn + Control** and tap the new button.

<p align="center">
  <a href="docs/media/reopen-tab.mp4">
    <img src="docs/media/reopen-tab.webp" width="744" alt="Drawing a Reopen tab button and assigning Command Shift T. Open the shortcut video.">
  </a>
</p>

[View the example profile](docs/release/reopen-tab.json). Save the JSON and choose **Profile → Import** to add it alongside your own layouts. Review profiles before importing them, since actions can run commands.

## Control music and windows

Pick **Media & windows** to put volume and brightness on two vertical sliders. Slide up to increase either value, tap to pause playback, or move the active window to the left half of the screen.

<p align="center">
  <a href="docs/media/media-controls.mp4">
    <img src="docs/media/media-controls.webp" width="744" alt="Vertical controls for volume and brightness next to playback and window buttons. Open the media controls video.">
  </a>
</p>

[Watch the controls in action](docs/media/media-controls.mp4) · [Explore pages, gestures and slider styles](docs/guide.md)

Want this layout only in Music? Choose **Profile → Use this profile in…**, select Music and switch back to your usual profile.

## Build and run

You need a compatible trackpad, the Xcode command line tools and an Apple Development signing identity. This preview ships as source.

```bash
swift test
scripts/build_app.sh --run
```

Open **System Settings → Privacy & Security** and enable **Accessibility** for keyboard and window actions and **Input Monitoring** for the activation keys. Use **Show this app in Finder** to locate `dist/Ondo.app` if needed. Reopen Ondo if macOS asks. Look for **Ready** in the menu bar.

Keep the same signing identity and bundle identifier across builds. [Build and compatibility notes](docs/guide.md#build-and-signing) · [Security and privacy](SECURITY.md)

## Feedback

Found a bug or have a layout idea? [Open an issue](https://github.com/savikov/ondo/issues/new/choose) or [message me on Telegram](https://t.me/savikov). For bugs, include your macOS version, trackpad model and steps to reproduce. [Report security concerns privately](SECURITY.md#reporting-a-concern).

Ondo is developed by [Smokin'SexyDrew](https://t.co/w948AYxyPh) and released under the [MIT license](LICENSE).
