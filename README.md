# Cape Watch

A Minecraft Java Edition cape tracker for Windows and macOS. It checks sources on launch, every three hours while running, and after waking when overdue. Desktop alerts open the source in your browser.

- [Project site](https://dr4lera.github.io/cape-watch/)
- [Downloads](https://github.com/dr4lera/cape-watch/releases/latest)

## Run

On Windows x64, extract the ZIP, open `Cape Watch.exe`, and keep its folder intact. On Apple silicon with macOS 26, open the DMG and drag Cape Watch into Applications. Use the tray or menu bar icon to reopen the dashboard or send a test alert. Enable Run at Windows startup or Open at Login to start Cape Watch in the background when you sign in.

The first successful fetch establishes a baseline. New announcements can notify on subsequent checks. The Activity tab includes community cape sightings without alerting for every ownership-count change. The app reads public Minecraft, YouTube and mcindex feeds. Community entries may point to original X posts. The app needs no Minecraft or social login.

## Source

`windows/` is the Electron app, `mac/` the native SwiftUI app, and `docs/` the static GitHub Pages site. Windows uses the official Electron 45.6.1 x64 distribution with the app files in `resources/app`. The Mac source builds with the macOS 26 SDK.

Cape Watch is an independent fan project.

## Discord bot

The [Python Discord bot](discord-bot/) adds server setup, cape owner counts, claim guides, and opt-in DM alerts.
