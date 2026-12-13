# FreeInference Quota (Plasma 6 plasmoid)

Panel: only the number — `$[remaining_usd]`, e.g. `$8.02`.
Popup (click): everything else, with visual indicators.

## Data source

The provider returns `usage.quota` (remaining / spent / limit /
reset_at / scope / window) inside every `/v1/chat/completions`
response. `contents/code/fetch_quota.py` reads the key from
`~/.config/freeinference-quota/.env` (`FREEINFERENCE_API_KEY`);
sends one `max_tokens=1` ping (~$0.000005) and prints normalized
JSON. The key is never printed.

Dashboard session endpoints (`/user/usage` etc.) are deliberately
not used: they require a browser session cookie, not the API key.

## Importing your own API key

No key ships with this repo. Bring your own:

1. Register at https://freeinference.org and open the dashboard's
   API Keys page. Create a key — it starts with `hyi-`.
2. Easiest: copy the key, open the popup, and click the key
   button in the bottom-right corner. The helper grabs the
   clipboard (`wl-paste` on Wayland, `xclip` on X11 if installed),
   validates it, stores it at
   `~/.config/freeinference-quota/.env` with mode 0600, then
   refreshes the quota.
3. Manual alternative:

   ```sh
   mkdir -p ~/.config/freeinference-quota
   printf 'FREEINFERENCE_API_KEY=hyi-your-key-here\n' > ~/.config/freeinference-quota/.env
   chmod 600 ~/.config/freeinference-quota/.env
   ```

   The variable may also be named `FREEINFERENCE`.

4. Verify (costs one ~$0.000005 ping):

   ```sh
   python3 contents/code/fetch_quota.py
   ```

   One JSON line with `"ok": true` and `remaining_usd` = healthy.

Security: the key is read at runtime only and never printed.
It lives in the single private env file above (0600); the widget
itself stores nothing. KWallet has no QML binding for plasmoids,
and no secret-service Python library is assumed — hence the
private file. Never commit that `.env` — `.gitignore` covers it.

## Refresh policy

Manual only. No timers poll the provider, and opening the popup
never refreshes. The Refresh button in the popup is the trigger
(the key button refreshes once after a successful import).
The panel number is served from the last cached value
(persisted in plasmoid config) until the next refresh. Compact
width is TextMetrics-fixed on the widest probed amount
(max of quota_usd limit and remaining_usd; placeholder width
before the first probe) plus 1x theme spacing total.

## Popup contents

- Big remaining $, percent left (colored by state)
- Quota bar (red < 20% left, amber < 50%, green otherwise)
- Rows: daily limit, spent, remaining, scope/window,
  reset time (local), live reset countdown, probe ping cost/tokens
- Sample bars: remaining recorded at each refresh (last 48)
- Key button (bottom-right): import API key from clipboard
- Errors inline; stale value stays visible on failure

## Ports (experimental)

Shared core: `contents/code/fetch_quota.py`, installed to
`~/.local/share/freeinference-quota/` by `install.sh`.
State (last quota + samples) lives in
`~/.local/state/freeinference-quota/state.json`; adapters
read it without network and only ping on manual Refresh.

- **KDE Plasma** — the plasmoid in this repo (canonical).
- **Quickshell** — profile in `adapters/quickshell/`:
  `quickshell -c freeinference-quota`, or instantiate
  `QuotaWidget.qml` in your own bar layout.
- **Waybar (Hyprland/Niri/wlroots)** — custom module in
  `adapters/waybar/`: click refreshes (one ping), tooltip
  shows details. The installer writes an example snippet;
  `--apply-waybar` merges strict-JSON configs with backup.
- **GNOME Shell** — extension in `adapters/gnome/`:
  panel label + popup menu (GJS). Install via
  `./install.sh --only gnome`, restart GNOME Shell,
  then `gnome-extensions enable freeinference-quota@kirijin`.
- **Noctalia** — Luau plugin in `adapters/noctalia/`:
  bar text + tooltip details, click refreshes,
  right-click imports the key. Install via
  `./install.sh --only noctalia`, enable with
  `noctalia msg plugins enable kirijin/freeinference-quota`,
  add widget `kirijin/freeinference-quota:quota`.

Universal installer (probes the running shell first):

```sh
./install.sh --dry-run   # probe only, writes nothing
./install.sh             # install core + detected adapters
```

## Install

```sh
# from the cloned repo root:
kpackagetool6 -t Plasma/Applet -i .
# update:
kpackagetool6 -t Plasma/Applet -u .
```

Then add "FreeInference Quota" from the widget picker.

## Verify helper alone

```sh
python3 contents/code/fetch_quota.py
```

Prints one JSON line; `ok:true` + `remaining_usd` means healthy.

Status: v0.1.25, built 2026-12-12, live-verified on the panel
by the user (compact sizing, popup, countdown). Errors, if any:
`journalctl --user -u plasma-plasmashell.service -f -o cat`
