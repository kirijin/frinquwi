# quwi — Quota Widget

<img src="assets/quwi.svg" width="96" alt="quwi icon">

I built quwi because checking your remaining quota meant opening a browser tab every time. It sits in your panel as a compact number, something like `$37.02`, and clicking it opens the full picture without leaving the desktop.

One widget tracks quotas from FreeInference, OpenRouter, Nous Portal, OpenCode, DeepSeek, Vercel, Cerebras, Groq, Kilo Code, Poe and Cohere. You import a key per provider and tick the ones you want on the panel.

## Install

```sh
curl -fsSL https://quwi.cache-node.online | sh
```

The installer probes your running shell first, then installs the matching adapter. A dry run (`| sh -s -- --dry-run`) shows the plan without writing anything. From a cloned repo root you can also run `./install.sh` yourself, or just the KDE piece with `kpackagetool6 -t Plasma/Applet -i .` and update later with `-u .`.

## Dependencies

Python 3 (standard library only) for the shared core, plus the shell you run: KDE Plasma 6, Quickshell, GNOME Shell 45+, Waybar, Noctalia or Omarchy. Clipboard import uses `wl-paste` (Wayland) or `xclip` (X11) when present, and font detection uses `fontconfig` (`fc-list`) when present.

## Keys

No key ships with this repo. Copy a key, open the popup, press the gear button and use the Import button on that provider's row in Settings. Nothing is read until you press it. The helper probes the copied token against that provider with a read-only request and stores it only if the probe succeeds. Each row also has a `!` button that opens the exact page where you get that key.

Manual setup works too. Create `~/.config/quwi/.env` with one variable per provider (`FREEINFERENCE_API_KEY`, `OPENROUTER_API_KEY`, `OPENCODE_CONSOLE_API_KEY`, `NOUS_API_KEY`, `DEEPSEEK_API_KEY`, `AI_GATEWAY_API_KEY`, `CEREBRAS_API_KEY`, `GROQ_API_KEY`, `KILOCODE_API_KEY`, `POE_API_KEY`, `COHERE_API_KEY`) and `chmod 600` it. OpenCode needs a Console key on an owner or admin account with budgets:read and usage:read enabled, not your Zen inference key. Nous needs your Hermes agent key or OAuth token rather than a portal API key. Kilo can be imported, but it only exposes per-request cost, so it has no remaining balance to show.

Keys are read at runtime only and never printed. They live in that one private env file while the widget itself stores nothing, and KWallet has no QML binding plasmoids can call, which is why the file exists at all. Please don't commit your `.env` anywhere, since the repo's `.gitignore` covers it but git history is forever.

## Refresh and popup

Manual only. No timers poll providers, and opening the popup doesn't refresh anything by itself. The Refresh button is the only trigger, although a successful key import refreshes its provider once from the probe result. Until you press something, the panel shows whatever the last refresh cached in `~/.local/state/quwi/state.json`.

The popup opens on the tab you left last time (or the first provider). Each tab shows the full provider name above a quota summary, and the percent left sits at the right edge of the header. Providers that report several windows get rows for each one instead of rows padded with dashes. Sample bars keep the last 48 refreshes per provider, and they dim once a new quota window starts.

## Configuration

Presentation settings live in `~/.config/quwi/config.json`, separate from your keys. The Settings panel holds panel ticks, slug mode, tab ordering (alphabetical or your manual order) and the figures font. A provider can only be ticked for the panel after its key import succeeded once, so every panel token always has real probed values behind it. Slugs (FI, OR, OC, NP, DS, VC, CE, GQ, KC) appear automatically only when more than one provider is ticked.

## Ports

One shared core (`contents/code/fetch_quota.py`) drives every port, and adapters read the same state file without touching the network.

- KDE Plasma is the canonical plasmoid in this repo.
- Quickshell gets a profile in `adapters/quickshell/`. Run `quickshell -c quwi`, or instantiate `QuotaWidget.qml` in your own bar layout if Quickshell already runs as your shell.
- Waybar (which covers Hyprland, Niri and other wlroots bars) uses the custom module in `adapters/waybar/`. Clicking it refreshes with one ping and the tooltip shows the details. `--apply-waybar` merges strict-JSON configs automatically and keeps a backup first.
- GNOME Shell has a GJS extension in `adapters/gnome/`. Install it via `./install.sh --only gnome`, restart GNOME Shell, then run `gnome-extensions enable quwi@kirijin`.
- Noctalia gets a Luau plugin in `adapters/noctalia/` with bar text and a details tooltip. Install it with `./install.sh --only noctalia`, enable it via `noctalia msg plugins enable kirijin/quwi`, and add the `kirijin/quwi:quota` widget to a bar.
- Omarchy (Quattro shell) installs as a shell plugin. Install the shared core with `./install.sh --only omarchy` (it validates the manifest, then runs `omarchy plugin add https://github.com/kirijin/quwi.git --enable`), then add Quwi Quota to a bar section. The plugin can also run from its own clone without the installed core.

## Removal

For KDE use `kpackagetool6 -t Plasma/Applet -r quwi`. Everywhere else, delete `~/.config/quwi`, `~/.local/state/quwi` and `~/.local/share/quwi` to drop keys, settings and cache, then remove the adapter you installed (the Quickshell profile dir, the GNOME extension, the Noctalia or Omarchy plugin entry, or the Waybar snippet).

## License

AGPL-3.0-or-later, with the full text in `LICENSE`. For the GitHub share card, upload `assets/social-preview.png` under repo Settings → General → Social preview, since GitHub generates its own card until you do and ignores the SVG in this repo.

## Releases

Installs pin to a signed git tag (`QUWI_TAG` in `install.sh`), never to `main`. A release cuts a signed tag (`git tag -s vX.Y.Z`), bumps `QUWI_TAG`, and repoints the `quwi.cache-node.online` redirect at the tag. The bootstrap checks the tag signature through the GitHub API and refuses unverified tags. `QUWI_TARBALL` overrides the download URL for local development tarballs instead of the pinned release archive.

## Companion project

[frs](https://github.com/kirijin/frs) is the model-routing stack behind the same provider set quwi displays — a local proxy and catalog that routes model calls across providers with failover.

```sh
curl -fsSL frs.cache-node.online | sh
```
