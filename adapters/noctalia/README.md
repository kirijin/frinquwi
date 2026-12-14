# quwi — Noctalia widget

Remaining provider quotas on the bar, click refreshes, right-click
imports the API key from the clipboard for the shown provider.

## Install

This plugin needs the shared quwi core (it shells out to
`fetch_quota.py`). Install the core first, then add this repo as a
Noctalia plugin source and enable the widget:

```sh
curl -fsSL https://quwi.cache-node.online | sh
noctalia msg plugins source add quwi git https://github.com/kirijin/quwi
noctalia msg plugins enable kirijin/quwi
```

Then add the `kirijin/quwi:quota` widget to a bar. Import keys from
the widget's popup (gear → provider row → Import), or create
`~/.config/quwi/.env` manually — see the main quwi README.

## Removal

Disable the plugin, remove the `quwi` source, and delete the core
state if you no longer want it: `~/.config/quwi`, `~/.local/state/quwi`,
`~/.local/share/quwi`.
