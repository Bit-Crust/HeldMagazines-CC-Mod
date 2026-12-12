# Held Munitions — Supporting Modules

Any module can supply its own held stacks, art and values included, at no cost when Held Munitions is absent, and have them used exactly as written when it is present. A module can also give data for presets it doesn't own. Our own stacks and data for the Base modules use the same contract, from `BaseMunitions.rte`, which is the worked example. Stamping is only the fallback for guns no one supplied a stack for. How `Firearms.lua` carries this out is in `STATUS.md`.

## Precedence

- A value a preset already has is kept. Its owner's INI comes first, then data from the earliest module in load order.
- A stack is kept once, in its home module: a magazine's stack in the magazine's module, a held round in its load's, the earliest module in load order with a round of that load. A stack supplied elsewhere is copied there.
- A gun's stack is the one its `HeldStack` names; else a stack supplied in the stack's home module; else the first supplied in load order; else a stamped one.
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

On a supplied stack, any held device but a gun (a `HeldDevice`, `ThrownDevice` or `TDExplosive`, which goes off when thrown), in any module:
- `RepresentingMagazine` (StringValue): the magazine's module and preset name, `Module.rte/Magazine Preset`. A held round has `RepresentingLoad` instead: the load, unqualified. `RepresentingChambering`, the chambering, is still read as its standard load.
- `MissionCritical = 1`, `RandomWeight = 0`, and no buy menu group.
- Optional: `StackRepresented`, `DropQuantity`, `MassPerStack`, `StackOf`. Without them: 1, 1, `Mass / StackRepresented`, and, for a copy in another module, its original's module and preset name, so copies merge.
- Optional: `MunitionsSlice` (StringValue): the module and preset name of a `PieSlice` to list the stack with in the munitions menu, for its own icon; its `PresetName`, `Description` and function are replaced. Without it, `HeldMunitions.rte/Held Munitions Stack`.
- No `ScriptPath` to anything of ours and no `CopyOf` of anything of ours, since either would fail to load without us. Adoption adds `HeldStack.lua`. `BaseMunitions.rte/Devices/Supplied.ini` is a base to copy into the supplier's own module: `Held Stack`'s physical properties, hidden, and a pistol's wounds and gibs; a stack copying it gives its own sprite and `AtomGroup`.
- Not in the group `Stamped`, and no `SuppliedBy`: these mark the stacks we make.

On a gun, all optional:
- `HeldStack` (StringValue): the stack's module and preset name, kept as given; unqualified, it names a stack in the gun's module.
- `FreeMagazines` (NumberValue): the grant, instead of our default of 4; 0 for none.
- `NoHeldMagazine` (group): never hook this gun.
- `SingleLoads` (group): loads round by round.
- `FeedPattern` (StringValue): the patterns of the magazines it accepts besides its own magazine's, comma-separated, as `Coalition Pistol, Coalition Heavy Pistol`.

On a magazine, all optional:
- `FeedPattern` (StringValue): its pattern.
- `ForFirearm` (StringValue): the gun's module and preset name, for a magazine tailored to one gun. Its rounds are what that gun fires of their load, from whichever magazine; and the gun loads it for the stack its `HeldAs` names.
- `HeldAs` (StringValue): the key of the held magazine stack it is loaded for, the stack's `StackOf` or else its module and preset name. Without it, a magazine is held as the stack whose `RepresentingMagazine` names it.

On a round: the group `Chambering: X`, and `Load: Y` for a load other than its chambering's standard one; `ForFirearm: Z`, a gun's module and preset name, for a round tailored to one gun, which that gun fires of the round's load from whichever magazine.

All of these are custom values and groups, which do nothing without us. A yes-or-no fact is a group, a value is a StringValue, several values are one comma-separated StringValue, and a round, which can't hold custom values, has groups of the form `Name: value`. A group written in INI is listed in its module's groups in the editor's object picker; one we add from Lua isn't, since registering a group has no Lua binding.

## Supplying a load

A load other than a chambering's standard one, incendiary 12 gauge say, is a round with `Load: Incendiary 12 gauge` and a stack, and for a held magazine, the magazine. `ExampleMunitions.rte` is a worked example.

- **Held rounds.** A stack with `RepresentingLoad`. Every single-load gun of the chambering then takes the load into its own tube, its round written over as it fires with the load's first round in load order. A gun that should fire the load differently, with its own FireVel say, gets its own copy of the round, tailored to it with `ForFirearm: Z`.

```ini
AddAmmo = Round
	CopyOf = Browncoats.rte/Tracer Browncoat SG-10
	PresetName = Round Incendiary 12 Gauge
	AddToGroup = Chambering: 12 gauge
	AddToGroup = Load: Incendiary 12 gauge

AddAmmo = Round
	CopyOf = Round Incendiary 12 Gauge
	PresetName = Round Incendiary 12 Gauge Model 590
	AddToGroup = ForFirearm: Ronin.rte/Model 590
	FireVelocity = 20
```

- **Held magazines.** A stack with `RepresentingMagazine` naming a magazine of the load, with its own `FeedPattern`. Every gun accepting that pattern fires it as it is, unless it has a round of that load of its own; a gun that should fire it differently gets a magazine tailored to it with `ForFirearm`, holding its own round. Set `TracerRound` too, or a copied magazine keeps firing its original tracers.

```ini
AddAmmo = Magazine
	CopyOf = Ronin.rte/Magazine Ronin AK-47
	PresetName = Magazine AP AK
	RegularRound = Round
		CopyOf = Round AP 7.62x39
	TracerRound = Round
		CopyOf = Tracer AP 7.62x39
	AddCustomValue = StringValue
		FeedPattern = AK
```

- **Gap report.** Once every mod has loaded, the console lists each hooked gun of a supplied load's chambering that nothing loads it into, a detachable gun without a magazine of that load it accepts, with the magazine to copy for it. Write those and restart until the list is empty, or leave the gaps.
- A stack is kept in its home module, a held round's in its load's, so a supplied load is listed only by the faction whose module first has a round of it.

## Data for others' presets

INI can't mark another module's presets without redefining them, so a module gives such data in `Support/HeldMunitions.lua`, found in every loaded module as Void Wanderers finds `Support/VoidWanderers.lua`. It returns a table; every part is optional, and every key is a module and preset name:

```lua
return {
	chamberings = { ["Base.rte/Round SMG"] = "9x19mm" },
	feedPatterns = { ["Base.rte/Magazine Old Stock SMG"] = "Old Stock SMG" },
	acceptedFeedPatterns = { ["Coalition.rte/Auto Pistol"] = { "Coalition Pistol" } },
	singleLoaders = { ["Ronin.rte/M79"] = true },
	loads = { ["Browncoats.rte/Round GL-1 Fire"] = "Magmaul fire canister" },
	tailoredMagazines = { ["Browncoats.rte/Magazine GL-1 Fire"] = "Browncoats.rte/GL-01 Magmaul" },
	tailoredRounds = { ["Browncoats.rte/Round GL-1 Fire"] = "Browncoats.rte/GL-01 Magmaul" },
	replacedScripts = { ["Browncoats.rte/GL-01 Magmaul"] = { ["Browncoats.rte/Devices/Weapons/Magmaul/Magmaul.lua"] = "BaseMunitions.rte/Scripts/Magmaul.lua" } },
};
```

`loads` is a round's `Load` group, `tailoredMagazines` a magazine's `ForFirearm`, `tailoredRounds` a round's `ForFirearm` group. `replacedScripts` disables a gun's script for another, for a gun whose own script chooses its magazine, from its pie menu say, which the munitions menu does instead.

A key naming a preset that isn't loaded is skipped, so one data file can cover mods that may be absent. Supplying a stack for another module's magazine needs no data: the stack's qualified `RepresentingMagazine` already says which.

## Open

- **Two non-owning suppliers for one magazine.** The first in load order wins, silently. Whether to report the conflict is undecided.
- **A supplied stack for a gun that reloads round by round** without being single-load (`ShotgunReload.lua` alone): the supplier's `DropQuantity` and `StackRepresented` decide the unit, and nothing checks that against the gun consuming one count per round. Whether to check is undecided.
- **`HeldAs` on another module's magazine.** `Support/HeldMunitions.lua` has no key for it.
- **Load names.** Loads and chamberings are unqualified names, so two suppliers both calling theirs `AP 7.62x39mm` supply one load: their stacks merge and either's magazines serve both. Whether that is desired or needs qualifying is undecided.
