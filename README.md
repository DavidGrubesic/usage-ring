# Usage ring

Claude's 5-hour usage at a glance: two thin rings in the top-left corner of every screen, for the Omarchy desktop
shell.

- **Outer ring** (accent colour): how much of the 5-hour session allowance is used.
- **Inner ring**: how much of the 5-hour window has passed, i.e. where even use would be. Outer ahead of inner means
  you are spending faster than the window allows.

No text and no clicks: the window is click-through, so the hot corner underneath keeps working.

## How it works
Reads the usage record Omarchy's agents panel keeps (`~/.local/state/omarchy/agents/usage/claude.json`) and runs
`omarchy-agent-usage-update` once a minute to refresh it.

## Tech
One QML file (~200 lines) on Quickshell, Hyprland and Wayland layers.

## Install
Copy the folder into the Omarchy shell's plugin folder and enable **Claude usage ring**.

## Licence
MIT, see `LICENSE`.

By [David Grubešić](https://github.com/DavidGrubesic).
