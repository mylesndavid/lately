# Lately

<img src="Resources/screenshot.png" width="720" alt="Lately showing copied items and recent screenshots">

What you copied, said and captured lately, one shortcut away. It is the Windows clipboard history (Win+V) for the Mac, and then some: press **⇧⌘V** anywhere, pick something, and it is pasted where you were typing.

- **Clipboard:** text, images and files, with their formatting. Pin what you use often.
- **Screenshots:** everything you take with ⇧⌘3, ⇧⌘4 and ⇧⌘5, without hunting for the file.
- **Wispr Flow:** your recent [dictations](https://wisprflow.ai), if you have it installed.

It opens at your text cursor and never takes focus from the app you're in. Native Swift, no dependencies, no network access.

## Install

Needs macOS 14 or later and Xcode 26 to build.

```sh
git clone https://github.com/mylesndavid/lately.git
cd lately
make install
```

macOS asks for two permissions:

- **Accessibility**, to press ⌘V for you. Without it, choosing an item copies it and you paste yourself. You can also choose that in Settings.
- **Desktop folder**, or wherever your screenshots are saved, the first time you open that tab.

If you are signed in to Xcode with an Apple ID and have a development certificate, the build uses it and macOS remembers these permissions between builds. Otherwise it asks again after each one.

New screenshots appear once the floating preview in the corner is gone. To get them at once, press ⇧⌘5 and turn off Options → Show Floating Thumbnail.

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
| ⌘⌫ | Delete |
| esc | Clear the search, then close |

⇧⌘V is "Paste and Match Style" in some apps. ⇧↩ does the same job here, or you can choose another shortcut.

## Privacy

Everything stays on your Mac, in `~/Library/Application Support/Lately`, in a file only your user account can read. It is not encrypted beyond FileVault. The last 500 copies are kept, plus anything pinned.

Copies that password managers [mark as private](https://nspasteboard.org) are never recorded. An app that doesn't mark them can't be told apart from any other, so delete those with ⌘⌫.

Screenshots and Wispr Flow's local database are only read when you open their tabs, and never changed.

## Development

`make test` runs the tests. `LATELY_DEMO=clipboard swift run` shows the panel with sample data, away from your real clipboard.

MIT licensed. Not affiliated with Apple, Microsoft or Wispr.
