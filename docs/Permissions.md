# PeekPack permissions

PeekPack asks for no macOS privacy permission (no TCC prompt): no Accessibility, Full Disk Access, Screen
Recording, camera, microphone, contacts or location. Everything runs in the App Sandbox. This table matches
the entitlements files in `App/` and `Extensions/*/`.

| Capability | Who | Mechanism | Why |
| --- | --- | --- | --- |
| App Sandbox | App and all 7 extensions | `com.apple.security.app-sandbox` | Quick Look extensions must be sandboxed; the app is too. |
| App Group `YOURTEAMID.com.macloving.peekpack` | App and all 7 extensions | `com.apple.security.application-groups` | The app writes the settings (theme, font, size, types on and off); the extensions read them. |
| The previewed file | Extensions | Granted by Quick Look per file | Quick Look hands each extension the one file it previews. Nothing else is opened. |
| Images next to a Markdown file | PeekPack Markdown, PeekPack Text, the app | `com.apple.security.temporary-exception.files.absolute-path.read-only` = `/` | A Markdown file's `![…](picture.png)` points at a file next to it, which the sandbox would otherwise hide. Read only; only image files referenced by the Markdown are opened, up to 24 MB each. Never written. |
| Files the person opens or drops | App | `com.apple.security.files.user-selected.read-only` | Proof (drop a file or File › Open) reads that file to show it. Read only. |
| Network (outgoing) | App only | `com.apple.security.network.client` | Update checks through Sparkle (MaclovingKit), and the Macloving sign-in if PeekPack becomes a membership app. No extension has network access, and previews never fetch anything (remote images are named, not loaded). |
| Sparkle installer | App only | `com.apple.security.temporary-exception.mach-lookup.global-name` for `-spks`, `-spki` | Sparkle's launcher services install updates from inside the sandbox. |
| Hardened Runtime | App and extensions | `ENABLE_HARDENED_RUNTIME = YES` | Required for notarization. No runtime exceptions. |

Not used: launch at login, notifications, Keychain (a free app needs no sign-in; a membership build would add
MaclovingKit's Keychain sharing group `com.airlystudio.macloving`, see OWNER-TODO.md), privileged helpers,
Apple Events.

## Logging and privacy

PeekPack keeps no logs of file names, paths or contents and sends nothing anywhere. There is no telemetry.
