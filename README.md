# Lately

<img src="Resources/screenshot.png" width="720" alt="The All tab with a copy, a screenshot and a dictation, and the Screenshots tab">

What you copied, said and captured lately, one shortcut away. It is the Windows clipboard history (Win+V) for the Mac, and then some: press **⇧⌘V** anywhere, pick something, and it is pasted where you were typing.

- **All:** your latest copy, screenshot and dictation at a glance, then everything else by time.
- **Clipboard:** text, images and files, with their formatting. Pin what you use often.
- **Screenshots:** everything you take with ⇧⌘3, ⇧⌘4 and ⇧⌘5. Lately keeps a small copy, so you can paste one even after deleting the file.
- **Wispr Flow:** your recent [dictations](https://wisprflow.ai), if you have it installed.

It opens at your text cursor, on the tab you left, and never takes focus from the app you're in. Native Swift, no dependencies, no network access.

## Install

Paste this into Terminal. Run it again to update.

```sh
curl -fsSL https://raw.githubusercontent.com/mylesndavid/lately/main/install.sh | bash
```

Needs macOS 14 or later. You can also download the app from [Releases](https://github.com/mylesndavid/lately/releases/latest). Lately isn't signed with an Apple certificate yet, so macOS will block that copy the first time: open System Settings → Privacy & Security and choose Open Anyway.

macOS asks for two permissions:

- **Accessibility**, to press ⌘V for you. Without it, choosing an item copies it and you paste yourself. You can also choose that in Settings.
- **Desktop folder**, or wherever your screenshots are saved, the first time you open Lately.

Until the app is signed, both have to be allowed again after an update.

The first time it runs, Lately turns off the floating preview macOS shows in the corner after a screenshot. macOS only saves the file once that preview is gone, so without it your screenshots are in Lately right away. To bring the preview back, press ⇧⌘5 and choose Options → Show Floating Thumbnail.

## Keys

| | |
|---|---|
| ⇧⌘V | Open or close (change it in Settings) |
| ⇥ | Next tab |
| ↑ ↓ | Move, and ← → among screenshots |
| ↩ | Paste |
| ⌘↩ or ⌘C | Copy without pasting |
| ⇧↩ | Paste as plain text |
| ⌘1 to ⌘9 | Paste that item |
| ⌘P | Pin or unpin |
| ⌘⌫ | Delete. For a screenshot, its file goes to the Trash |
| esc | Clear the search, then close |

⇧⌘V is "Paste and Match Style" in some apps. ⇧↩ does the same job here, or you can choose another shortcut.

## Privacy

Everything stays on your Mac, in `~/Library/Application Support/Lately`, in a file only your user account can read. It is not encrypted beyond FileVault. The last 500 copies are kept, plus anything pinned, and the last 200 screenshots at about a seventh of their original size.

Copies that password managers [mark as private](https://nspasteboard.org) are never recorded. An app that doesn't mark them can't be told apart from any other, so delete those with ⌘⌫.

Your screenshot files are only touched when you delete one in Lately. Wispr Flow's local database is read when you open Lately, and never changed.

## Development

With Xcode 26, `make install` builds the app and installs it. If you have an Apple development certificate it is used for signing, and macOS then remembers the permissions between builds.

`make test` runs the tests. `LATELY_DEMO=clipboard swift run` shows the panel with sample data, away from your real clipboard.

MIT licensed. Not affiliated with Apple, Microsoft or Wispr.
