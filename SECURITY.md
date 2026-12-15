# Security and privacy

## macOS permissions

- **Input Monitoring** lets Ondo detect the keys you hold to open the panel.
- **Accessibility** lets Ondo type, send shortcuts and move windows.

If you stop using Ondo, revoke both permissions in **System Settings → Privacy & Security**.

## Before you import a profile

**Profiles can run commands with your account’s permissions.** A status field or slider can run a script as soon as the panel opens.

Read the entire JSON file before importing it. Cancel the import if you don’t understand an action. The confirmation dialog lets you review the profile, but it can’t isolate commands from your Mac.

Check what each action can do.

- Text and shortcuts go to the frontmost window.
- Shell commands and AppleScript can open files and launch programs.
- HTTP actions and scripts can send data over the network.

## Before you share a profile

Saved and exported profiles are plain JSON. Keep passwords and tokens out of them. Check URLs, command arguments and text snippets for private information before sharing.

## Network access

Ondo’s HTTP actions use a temporary session with cookies, credential storage and response caching disabled. Prefer HTTPS. Custom commands can use their own network clients.

Local builds skip update checks. Distribution builds can offer updates through Sparkle.

## Reporting a concern

Use GitHub’s private vulnerability reporting option if it’s available. Otherwise, open an issue asking for a private contact. Keep details of the vulnerability out of public issues.

In your private report, include the Ondo and macOS versions. Leave out real profiles, signing keys, account details and recordings of private windows.
