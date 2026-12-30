# macOS Clipboard

The Windows clipboard history (Win+V), for the Mac. Press **⇧⌘V** anywhere, pick something you copied earlier, and it is pasted where you were typing.

<img src="Resources/screenshot.png" width="720" alt="The clipboard panel in light and dark mode">

- Text, images and files, with their formatting
- Opens at your text cursor and never takes focus from the app you're in
- Type to search, pin what you use often
- Your recent [Wispr Flow](https://wisprflow.ai) dictations in a second tab, if you have it installed
- Native Swift, no dependencies, no network access

## Install

Needs macOS 14 or later and Xcode 26 to build.

```sh
git clone https://github.com/mylesndavid/macos-clipboard.git
cd macos-clipboard
make install
```

To paste for you, the app needs to be allowed under System Settings → Privacy & Security → Accessibility. Without that, choosing an item copies it and you press ⌘V yourself.

## Keys

| | |
|---|---|
| ⇧⌘V | Open or close (change it in Settings) |
| ↑ ↓ | Move |
| ↩ | Paste |
| ⇧↩ | Paste as plain text |
| ⌘1 to ⌘9 | Paste that row |
| ⇥ | Switch between Clipboard and Wispr Flow |
| ⌘P | Pin or unpin |
| ⌘⌫ | Delete |
| esc | Clear the search, then close |

⇧⌘V is "Paste and Match Style" in some apps. ⇧↩ does the same job here, or you can choose another shortcut.

## Privacy

Everything stays on your Mac, in `~/Library/Application Support/macOS Clipboard`, in a file only your user account can read. It is not encrypted beyond FileVault. The last 500 copies are kept, plus anything pinned.

Copies that password managers [mark as private](https://nspasteboard.org) are never recorded. An app that doesn't mark them can't be told apart from any other, so delete those with ⌘⌫.

Wispr Flow's history is read from its local database when you open that tab. Nothing is written to it.

## Development

`make test` runs the tests. `CLIPBOARD_DEMO=clipboard swift run` shows the panel with sample data, away from your real clipboard.

MIT licensed. Not affiliated with Apple, Microsoft or Wispr.
