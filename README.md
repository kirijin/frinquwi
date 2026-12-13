# frinquwi — FreeInference Quota Widget

<img src="assets/frinquwi.svg" width="96" alt="frinquwi icon">

I built frinquwi because checking your remaining quota meant opening a browser tab every time. It sits in your panel as a single number, something like `$8.02`. Click it and you get the full picture without leaving the desktop.

For the GitHub share card, upload `assets/social-preview.png` under repo Settings → General → Social preview. Until you do, GitHub generates its own card and ignores the SVG in this repo.

## Data source

FreeInference includes a `usage.quota` object in every `/v1/chat/completions` response, with remaining, spent, limit, reset time, scope and window. The helper in `contents/code/fetch_quota.py` reads your key from `~/.config/frinquwi/.env` under `FREEINFERENCE_API_KEY`, sends one `max_tokens=1` ping (about $0.000005) and prints normalized JSON. Your key is never printed, and we don't use the dashboard session endpoints because those need a browser cookie rather than an API key.

## Importing your own API key

No key ships with this repo, so you'll need to bring your own before the widget can talk to FreeInference.

1. Register at https://freeinference.org and open the dashboard's API Keys page. Create a key and you'll get a value starting with `hyi-`.
2. The easy way is to copy the key, open the popup and click the key button in the bottom-right corner. Nothing is read until you press that button. The helper then works out which provider the copied token belongs to, checks it against that provider with a read-only probe, stores it under that provider's variable in `~/.config/frinquwi/.env` (mode 0600) and refreshes. It stores nothing unless a probe succeeds.
3. If you'd rather do it by hand, create the file yourself:

   ```sh
   mkdir -p ~/.config/frinquwi
   printf 'FREEINFERENCE_API_KEY=hyi-your-key-here\n' > ~/.config/frinquwi/.env
   chmod 600 ~/.config/frinquwi/.env
   ```

   `FREEINFERENCE` works as the variable name too, if you prefer it shorter.

4. You can verify the setup with one more tiny ping:

   ```sh
   python3 contents/code/fetch_quota.py
   ```

   A single JSON line with `"ok": true` and a `remaining_usd` field means you're good to go.

On security, the honest summary is short. The key is read at runtime only, it's never printed, and it lives in that one private env file with mode 0600 while the widget itself stores nothing. KWallet doesn't expose a QML binding plasmoids can call, and I didn't want to assume a secret-service Python library on every machine, so a private file it is. Please don't commit your `.env` anywhere. The repo's `.gitignore` covers it, but your key deserves better than git history.

## Refresh policy

Manual only. No timers poll the provider, and opening the popup doesn't refresh anything by itself. The Refresh button in the popup is the trigger, although the key button also refreshes once after a successful import. Until you press something, the panel shows the last cached values from the shared state file.

Compact width is TextMetrics-fixed per provider on the widest probed amount for that provider. Before the first probe it mirrors the placeholder label width, and we add 1x theme spacing total on top. No quota figure is baked into the widget, so a provider-side limit change can't clip the number.

## Popup contents

- Tabs with the full provider name on the first line and a quota summary on the second line, alphabetical by default or in your manual order
- Big remaining amount with percent left pinned to the right edge and colored by state
- Quota bar (red under 20% left, amber under 50%, green otherwise), plus window rows for providers that report several windows
- Limit, spent, remaining, scope/window, reset time in your local timezone, a live reset countdown, and probe cost/tokens where the provider reports them
- Sample bars showing remaining at each refresh you've done (last 48 per provider)
- Key button in the bottom-right corner for clipboard import, and a gear button beside it that opens Settings
- Errors inline, with the stale value left visible when a fetch fails

## Configuration

Presentation settings live in `~/.config/frinquwi/config.json`, separate from your keys in `.env`. The Settings panel, opened by the gear button in the popup footer, edits them with checkboxes for panel providers, a slug mode switch, tab ordering controls and a figures font chooser. A provider can only be ticked for the panel after its key import succeeded once. Provider slugs (FI, OR, OC, NP, DS, VC, CE, GQ, KC) show automatically only when more than one provider is ticked.

## Ports (experimental)

One shared core drives every port. `contents/code/fetch_quota.py` gets installed to `~/.local/share/frinquwi/` by `install.sh`, and per-provider quota records plus samples live in `~/.local/state/frinquwi/state.json`. Adapters read that state without touching the network, and nothing pings the provider until you press Refresh.

- KDE Plasma is the canonical plasmoid in this repo.
- Quickshell gets a profile in `adapters/quickshell/`. Run `quickshell -c frinquwi`, or instantiate `QuotaWidget.qml` inside your own bar layout if Quickshell already runs as your shell.
- Waybar (which covers Hyprland, Niri and other wlroots bars) uses the custom module in `adapters/waybar/`. Clicking it refreshes with one ping, the tooltip shows the details, and the installer writes an example snippet for you. Passing `--apply-waybar` merges strict-JSON configs automatically and keeps a backup first.
- GNOME Shell has an extension in `adapters/gnome/` with a panel label and popup menu written in GJS. Install it via `./install.sh --only gnome`, restart GNOME Shell, then run `gnome-extensions enable frinquwi@kirijin`.
- Noctalia gets a Luau plugin in `adapters/noctalia/` with bar text, a details tooltip, click to refresh and right-click to import your key. Install it with `./install.sh --only noctalia`, enable it via `noctalia msg plugins enable kirijin/frinquwi`, and add the `kirijin/frinquwi:quota` widget to a bar.

The universal installer probes your running shell first, then falls back to session variables and installed binaries. A dry run shows you the plan without writing anything:

```sh
./install.sh --dry-run   # probe only, writes nothing
./install.sh             # install core + detected adapters
```

## Install

The one-liner detects your shell and installs the matching adapter:

```sh
curl -fsSL https://frinquwi.cache-node.online | sh
```

Options pass through after `--`, for example `| sh -s -- --dry-run` to preview. From a cloned repo root, the KDE install is two commands:

```sh
# from the cloned repo root:
kpackagetool6 -t Plasma/Applet -i .
# update:
kpackagetool6 -t Plasma/Applet -u .
```

After that, add "FreeInference Quota Widget" from the widget picker and you're done.

## Verify helper alone

Run the helper straight from the repo root with:

```sh
python3 contents/code/fetch_quota.py
```

It prints one JSON line, and `ok:true` with `remaining_usd` present means the helper is healthy.

## License

AGPL-3.0-or-later, with the full text in `LICENSE`.

Status: v0.1.34, built 2026-12-12, live-verified on the panel by the user (compact sizing, popup, countdown). Errors, if any: `journalctl --user -u plasma-plasmashell.service -f -o cat`
