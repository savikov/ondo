# Security and privacy

Ondo uses macOS Accessibility and Input Monitoring to detect activation keys and act on your behalf. Remove those permissions in System Settings if you stop using the app.

## Profiles are executable configuration

A profile can type into the frontmost window, send shortcuts, run shell or AppleScript code, open files and send HTTP requests. Script-backed status fields and sliders may run commands when the panel opens. Commands run with your account's permissions. Do not rely on the import dialog as a sandbox.

Review the entire JSON before importing it. Cancel if you do not understand an action. Do not store passwords or tokens in a profile. Saved and exported profiles are plain JSON and can include URLs, command arguments and text snippets.

## Network access

Local builds do not check for updates. HTTP actions use a separate ephemeral session with cookie storage, credential storage and response caching disabled. Prefer HTTPS. A custom command can use its own network clients. Distribution builds can offer optional Sparkle updates.

## Reporting a concern

Use GitHub private vulnerability reporting if available. Otherwise, open an issue asking for a private contact and omit sensitive details. Include the app version and macOS version. Do not attach real profiles, signing keys, account information or recordings of private windows.
