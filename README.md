# wow-addons

My World of Warcraft addons. Each folder in [`AddOns/`](AddOns) is one addon,
laid out exactly as it goes in the game's `Interface/AddOns` directory.

| Addon | What it does |
| --- | --- |
| [MyConsumableRings](AddOns/MyConsumableRings) | OPie rings that fill themselves with the potions, food, drink, scrolls etc. in your bags (and portals/teleports for mages). `/mcr` lists them. Requires [OPie](https://www.curseforge.com/wow/addons/opie). |

## Install

### Linux / macOS

```bash
git clone git@github.com:simakma5/wow-addons.git
cd wow-addons
./install.sh
```

The script asks for your WoW folder: the one with
`World of Warcraft Launcher.exe` and the `_retail_`, `_classic_`, ... folders
in it. (A game folder or its `Interface/AddOns` folder works too.) It can save
that folder for next time. On later runs it lists your saved folders, so you
can pick one, add a new one or delete old ones. Saved folders live in
`.wow-paths`, which is not committed.

If the WoW folder has more than one game version, you choose which version
to install into, or all of them.

The addons are **symlinked** into the game, so edits in this repo show up
after a `/reload`, and `git pull` is all you need to update. To copy them
instead, run:

```bash
./install.sh --copy
```

Only the addons in this repo are replaced. Your other addons are left alone.

### Windows / manually

Copy the folders inside `AddOns/` into your `Interface\AddOns` folder. Copy
the folders themselves, not the `AddOns` folder.
