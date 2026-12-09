# Held Magazines — Supporting Modules

Any module can supply its own held stacks, art and values included, at no cost when Held Magazines is absent, and have them used exactly as written when it is present. A module can also give data for presets it doesn't own. Our own stacks and data for the Base modules use the same contract. Stamping is only the fallback for guns no one supplied a stack for. How `Firearms.lua` carries this out is in `STATUS.md`.

## Precedence

- A value a preset already has is kept. Its owner's INI comes first, then data from the earliest module in load order.
- A gun's stack is the one its `HeldStack` names; else a stack supplied in the gun's own module; else the first supplied in load order; else a stamped one.
- Each run converges, so a supplied stack arriving after a stamped one replaces it, and a run with nothing new changes nothing. Everything later in load order ranks lower than whatever an earlier run already saw, so nothing but a stamped stack ever has to give way.

## Hiding while we're absent

A supplied stack must be invisible everywhere a buyable preset is listed. `Buyable` and `BuyableMode` are read-only from Lua (`LuaBindingsEntities.cpp:1226`, `1228`), so a stack can't start unbuyable and be made buyable when we adopt it. It stays `Buyable = 1` and is hidden by other means:

| Lister | Selects by | Hidden by |
|---|---|---|
| Buy menu (`BuyMenuGUI.cpp:1906-1912`, `2090-2096`) | group: `Tools` or `Shields` for a `HeldDevice` | no `Tools` |
| Editor object picker (`ObjectPickerGUI.cpp:243`, `374-387`) | group | same |
| VW faction autoload (`Factions/Factions.lua:150-160`) | `Buyable` `HeldDevice`, not `MissionCritical`, any group | `MissionCritical = 1` |
| VW artifacts (`Extensions/Artifacts_Everything.lua`, on by default; only modules without `IsFaction`) | `Buyable` and `RandomWeight ~= 0`, or group `Artifact` | `RandomWeight = 0` |
| `GetRandomBuyableOfGroup` and similar | group and `RandomWeight` | either |

- `MissionCritical` is writable from Lua (`LuaBindingsEntities.cpp:916`) and cloned, so adoption clears it on the preset before any instance exists. While set it would stop gibbing (`MOSRotating.cpp:855`), settling (`MovableObject.cpp:878`) and sticking (`Atom.cpp:941`), none of which matters for a preset nothing spawns.
- `RandomWeight` is read-only from Lua and stays 0 once adopted. That only keeps random group picks from choosing a stack, which is wanted anyway.
- Once adopted, a stack in `Tools` without `MissionCritical` is listed by VW's faction autoload as a rifle, as stamped stacks are. `FactionAmmunition.lua` turns those into `TOOL`s.

## Contract

On a supplied stack, a `HeldDevice` in any module:
- `RepresentingMagazine` (StringValue): the magazine's module and preset name, `Module.rte/Magazine Preset`. A held round has `RepresentingChambering` instead: the chambering, unqualified.
- `MissionCritical = 1`, `RandomWeight = 0`, and no buy menu group.
- Optional: `StackRepresented`, `DropQuantity`, `MassPerStack`, `StackOf`. Without them: 1, 1, `Mass / StackRepresented`, and, for a copy in another module, its original's module and preset name, so copies merge.
- No `ScriptPath` to anything of ours and no `CopyOf` of anything of ours, since either would fail to load without us. Adoption adds `HeldStack.lua`. `HeldMagazines.rte/Devices/Supplied.ini` is a base to copy into the supplier's own module: `Held Stack`'s physical properties, hidden.
- Not `Stamped` or `SuppliedBy`, which mark the stacks we make.

On a gun, all optional:
- `HeldStack` (StringValue): the stack's preset name in the gun's module, kept as given.
- `FreeMagazines` (NumberValue): the grant, instead of our default of 4; 0 for none.
- `NoHeldMagazine` (NumberValue): nonzero for never hooking this gun.
- `SingleLoads` (NumberValue): nonzero for loading round by round; 0 also keeps others' data from making it so.
- `FeedPattern: X` (NumberValue): accepts magazines of pattern X, besides its own magazine's.

On a magazine: `FeedPattern` (StringValue). On a round: the group `Chambering: X`.

All of these are custom values and groups, which do nothing without us.

## Data for others' presets

INI can't mark another module's presets without redefining them, so a module gives such data in `Support/HeldMagazines.lua`, found in every loaded module as Void Wanderers finds `Support/VoidWanderers.lua`. It returns a table; every part is optional, and every key is a module and preset name:

```lua
return {
	chamberings = { ["Base.rte/Round SMG"] = "9x19mm" },
	feedPatterns = { ["Base.rte/Magazine Old Stock SMG"] = "Old Stock SMG" },
	acceptedFeedPatterns = { ["Coalition.rte/Auto Pistol"] = { "Coalition Pistol" } },
	singleLoaders = { ["Ronin.rte/M79"] = true },
};
```

A key naming a preset that isn't loaded is skipped, so one data file can cover mods that may be absent. Supplying a stack for another module's magazine needs no data: the stack's qualified `RepresentingMagazine` already says which.

## Remaining

- **Split.** The system as one module and our Base data (`Support/HeldMagazines.lua`, `Devices/Supplied.ini`, `Devices/Ronin/`) as a supporting module of its own, which reaches the system the same way a third party's would and serves as the worked example. Our copies' `StackOf` then names the new module, so stacks saved before the split stop merging with new ones, though they still feed their guns.
- **Fill-out.** Data and supplied stacks, with a sprite and `IconFile` each, for the other Base modules, in the data module. The placeholder icon of stamped stacks then only remains on modded guns nobody supplied for.

## Open

- **Two non-owning suppliers for one magazine.** The first in load order wins, silently. Whether to report the conflict is undecided.
- **A supplied stack for a gun that reloads round by round** without being single-load (`ShotgunReload.lua` alone): the supplier's `DropQuantity` and `StackRepresented` decide the unit, and nothing checks that against the gun consuming one count per round. Whether to check is undecided.
