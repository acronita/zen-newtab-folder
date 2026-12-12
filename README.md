# zen-newtab-folder

**New Tab in Folder for Zen Browser, without Sine.**

When the active tab is in a Zen folder, a new tab (Ctrl+T, the + button, middle-click on empty tab bar space) opens **inside that folder**, right after the active tab. The exception is the **New Tab** button below the tabs in the sidebar: it keeps Zen's default and opens the tab at the bottom, outside any folder. A search or URL typed in a folder tab's address bar that Zen opens in a new tab (`zen.tabs.open-pinned-in-new-tab`, Alt+Enter) also opens inside the folder, right after that tab. Links opened from a folder tab (middle-click, Ctrl+click, `target=_blank`) appear right below that tab instead of at the end of the folder. Ctrl+Shift+T puts a closed folder tab back in its folder, at its old position.

Works **without Sine or fx-autoconfig**: the project ships its own minimal loader built on Firefox's autoconfig.

> **Using Sine?** This repository is not compatible with Sine or fx-autoconfig: they all use the same `config.cfg`, and the installer refuses to overwrite it. The project that inspired this one, [mateusz-pietras/zen-newtab-in-folder](https://github.com/mateusz-pietras/zen-newtab-in-folder), is a Sine mod you can look into. **It has not been tested by this project's author and is not maintained or endorsed here: use it at your own risk.**

## Why not a regular extension?

WebExtensions cannot access Zen folders. This needs a privileged browser script, loaded through autoconfig.

## Install

Download the `.zip` from the [latest release](https://github.com/acronita/zen-newtab-folder/releases/latest) (or `git clone https://github.com/acronita/zen-newtab-folder.git`), extract it, and close Zen before installing.

**Windows** (asks for admin if Zen is in `Program Files`):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Options: `-ZenDir "C:\path\to\Zen"`, `-ProfileDir "...\zen\Profiles\xxxx"`, `-Uninstall`.

**Linux / macOS:**

```sh
./install.sh             # install
./install.sh --uninstall
```

Optional variables: `ZEN_DIR=...` and `PROFILE_DIR=...`. Flatpak and AppImage are not supported (the app folder is read-only). On macOS, changing `Zen.app` may require re-approving the app in Gatekeeper.

### Manual install

1. Copy `loader/config.cfg` to the Zen install folder (where `zen.exe`/`zen` lives; on macOS, `Zen.app/Contents/Resources`).
2. Copy `loader/defaults/pref/autoconfig.js` to `defaults/pref/` in that same folder.
3. Copy `chrome/JS/newtab-in-folder.uc.js` to `<profile>/chrome/JS/` (find your profile in `about:profiles`).
4. Restart Zen.

Zen updates may remove `config.cfg`. If it stops working, run the installer again.

## Settings (`about:config`)

| Preference | Default | Effect |
|---|---|---|
| `zen.newtab-in-folder.enabled` | `true` | Turns the feature on/off without uninstalling |
| `zen.uc-loader.debug` | `false` | Also logs successful script loads |
| `zen.pinned-tab-manager.close-shortcut-behavior` | (Zen) | Set to `close` so Ctrl+W closes folder tabs instead of resetting them |

Loader errors are written to `<profile>/chrome/JS/loader.log`.

## Details

- Zen folders hold pinned tabs only, so the new tab is pinned; the first page it opens becomes its pinned URL.
- Several links opened from the same tab keep their order below it, like Firefox's related tabs.
- Works with both values of `zen.urlbar.replace-newtab`.
- Live folders, split views, Essentials and Glance are left unchanged.
- Uses internal Zen APIs (`BrowserCommands.openTab`, the URL bar's `zen-newtab` attribute, `folder.addTabs`, the `TabGrouped`/`TabUngrouped`/`SSTabRestoring` events, `tab.openerTab`, `gZenWindowSync`, `gZenPinnedTabManager`). A Zen update can break it.

## Credits

Idea and behavior based on [zen-newtab-in-folder](https://github.com/mateusz-pietras/zen-newtab-in-folder) by mateusz-pietras (a Sine mod). This project rewrites the script and replaces Sine with its own loader.

## License

[MIT](LICENSE)
