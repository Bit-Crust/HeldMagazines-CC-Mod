# Held Munitions — Status

Targets v6.2.2. Tested in-game with every base game item and about twice as many modded items. Every base weapon works. Modded weapons are categorized correctly and mostly work; weapons with unusual mechanisms don't fit the system's reading of them, which is accepted. The contract for supporting modules is in `SUPPORT.md`.

## History

The four prototype versions (WH40k 2025-04-08 and 2025-04-15, Discord 2025-04-26, CCCP stash 2025-04-27) are in commit `c3b998c` under `archive/`, with their origins in that commit's `STATUS.md`. `HeldMunitions.rte`, named `HeldMagazines.rte` until it grew past magazines, is built from the newest one, which was written against the CCCP development branch of that time.

## Modules

- `HeldMunitions.rte` is the system. Unless named, a path below is in it.
- `BaseMunitions.rte` is our data and supplied stacks for the Base modules: a supporting module like any other, inert without the system. Every round fired by a Base weapon has a chambering; every hooked gun has a supplied stack, so nothing in the Base modules is stamped. One INI per faction under `Devices/`. Each stack copies `Supplied Stack` and carries its sprite as an attachment and as its `IconFile`, with price at the stereotype's ratio of the gun's; stack size and mass are hand-tuned. Only the moon clip, stripper clip and shell box sprites are our own; every other sprite is a placeholder copied from the magazine, the projectile or a fallback to the path the real one replaces, with a `SpriteOffset` fitted to the placeholder's size.

## Model

- A **round** has a chambering. A **magazine** has a feed pattern, a chambering and a capacity. A **gun** has a chambering and accepts zero or more feed patterns; with none, it is loaded only round by round.
- A round fits a magazine of its chambering. A magazine fits a gun that accepts its pattern. A round fits a gun directly only if the gun single-loads.
- Chambering is a group on `Round` presets (`Chambering: 7.62x39mm`); a magazine's or gun's chambering is its round's. Saves don't write groups, but a loaded instance is cloned from its preset, which is marked at load; saves write custom values in full, so an instance keeps the values its preset had when saved. So a preset's yes-or-no facts are groups (`SingleLoads`, `NoHeldMagazine`, `Stamped`), its other facts are StringValues read from the preset, never the instance (a gun's accepted patterns are one comma-separated `FeedPattern`), and NumberValues on an instance are only its own state (`StackRepresented`, `FreeMagazines`). Rounds aren't MovableObjects and hold no custom values, so their facts are groups of the form `Chambering: X`.
- The cases: **detachable** (box, drum, belt, en-bloc clip; one pattern per family); **integral** (tube or cylinder, single-loaded from held rounds; a moon clip is a detachable magazine with its own pattern); **single-shot** (RPG, M79, RPC: an integral magazine of capacity 1, loaded from a held round); **power cell** (a magazine whose round is a charge; not built).
- A **held round** is one preset per chambering. It never fires; it stands in for every logical round of its chambering, so all of them are interchangeable here. Only chamberings some single-load gun fires get one.
- Different loads of one chambering (AP vs. ball, slug vs. buckshot) get separate chamberings; the base game has almost none.

## Loading

- `Firearms.ini` declares an unregistered copy of `Base.rte/Test Activity` whose `ScriptPath` is `Firearms.lua`. An activity's script runs once, in the master state only, when it is read; a DataModule `ScriptPath` would also run in every threaded state and on every script reload. `CopyOf` must precede `ScriptPath`, as it replaces everything read before it.
- `Firearms.lua` writes `Hook/_HeldMunitionsHook.ini` and `.lua` into `Userdata/UserScenes.rte` when missing. That module reads every INI in its folder and loads after all mods, so its copy of the fake activity runs `Firearms.lua` again once every mod is present; the stub does nothing without `HeldMunitions.rte`. The first run is what makes the mod work alone under `-module`, which skips `Userdata/`.
- The engine writes `UserScenes.rte` and its `Index.ini` at the end of the first launch, which also makes `Mods/`, so the folder is missing only in an instance that never finished it. Then `Firearms.lua` does nothing and says to restart, in the dialog the engine shows for a missing saved game, the only dialog a script can raise.
- Each run converges: it brings the registry to what everything loaded so far asks for, and one with nothing new changes nothing. The order is: every module's `Support/HeldMunitions.lua` data, a gun's default pattern from its magazine, then a stack for every gun, then bandoliers. Precedence and adoption are in `SUPPORT.md`.
- A gun is hooked if it is a buyable `Weapons` gun with a finite magazine, or an unbuyable one whose magazine's pattern a buyable gun accepts, so its magazines can be bought for that gun. Hooking gives it `HeldStack`, `FreeMagazines` unless it has one, and `Scripts/RequireHeldMagazine.lua`. Stacks are added in the order their first gun is read, so the buy menu lists them in the same order as their guns.
- A gun's next magazine is found by the name and module of the magazine it was read with (`HDFirearm.cpp:383`); `GetNextMagazineName` gives only the name.
- `AddPreset` sets the module of the preset it's given to the module it adds a copy to (`DataModule.cpp:310`), and Lua can't set a module back. So a preset is never itself added to another module: it is added to its own module again as `<name> (working copy)`, which moves nothing, and that copy is changed and added in its place. The working copy is in the group `WorkingCopy`, which every scan skips, and is hidden as a supplied stack is; the next add overwrites it from the preset (`AddPreset` with overwrite clones over the existing preset in place, `DataModule.cpp:290`). Overwriting deletes the copy's attachables outright, so nothing may keep a handle to one.
- `GetPreset` returns a const preset; `MovableMan:FindObjectByUniqueID` returns the same preset as non-const. A module-scoped lookup that misses falls back to the official modules, so a found preset's module is checked. `AddPreset` accepts an original preset but never a clone made in Lua, and never overwrites. Clones load every script in the preset's script list, so every gun spawned afterwards has what was added to its preset.

## Stamping

- One held stack per (gun module, magazine), or per (gun module, chambering) for a held round, when nothing is supplied. Stamping changes and adds a working copy of the stereotype, never the stereotype itself (below).
- A stamped stack carries a copy of the gun's magazine as an attachment, with its scripts disabled and its mass zeroed. A gun reloading round by round (`ShotgunReload.lua`) gets `Held Shells` instead, counted in rounds. A magazine without a sprite gets `Held Shells` (`Weapons - CQB`), `Held Rockets` (`Weapons - Explosive`) or `Held Generic Magazine`, each from its own stereotype whose `IconFile` is its sprite. The fallback sprites are placeholders: our shell box, Base's rocket and Base's battle rifle magazine.
- A stamped held round copies `Held Shells Stereotype` with the per-round values of the first gun of its chambering read, hooked ones included, so every run stamps it the same; it is named `<chambering> Rounds`.
- Stack size, rounds per stack, price relative to the gun and the free grant are custom values on `Held Magazine Stereotype`.
- `Held Stack` has `RandomWeight = 0`, which every stack stamped from it keeps: Void Wanderers' artifact extension otherwise lists every buyable item of a module that isn't a faction, our stereotypes included.

## Mechanics

- **Stack state.** `StackRepresented` (a NumberValue, so it survives saves) is the count. It changes only through the `change_stack` and `set_stack` messages, which keep `Mass = MassPerStack × StackRepresented` and gold value proportional to the count. Any scripted call initializes an object's scripts first, so messages reach clones and bought items that have never run `Create`.
- **Merging.** Stacks merge on `StackOf`, else their own module and preset name. A copy of a supplied stack has its original's name unless the supplier set one; a stamped magazine stack has its magazine's, prefixed `Rounds of ` when counted in rounds; a stamped held round has `HeldMunitions.rte/<name>`. So stacks of one magazine in different modules merge, keeping the held one's name and price. While a stack is held, it absorbs every stack of its key in the inventory. A clone loads its scripts in no fixed order (`m_AllLoadedScripts` is an `unordered_map`), so no script on a stack may depend on another's `Create`.
- **Drop vs. swap.** A detach splits off `DropQuantity` and puts the rest at the front of the inventory only while the holder's controller is in `WEAPON_DROP` (`AHuman.cpp:1843`; pie-menu and AI drops set it too, `583`) or `UpperBodyState` is `THROWING_RELEASE` (set before the arm releases, `1741-1745`). Swaps, pickups, `Equip*`, death and the inventory menu's drop button move the whole stack. A drop with both arms full detaches the background item only to hand it to the emptied foreground arm, so a stack whose foreground arm held something else at its last `Update` moves whole. The remainder is deactivated, since clones keep activation and a thrown device's is a lit fuse. `OnDetach` runs before the arm clears its held device (`MOSRotating.cpp:1454` vs `1459`), so `AddInventoryItem` appends there and doesn't equip. After a throw, the engine equips the next inventory item (`1768`), which is the remainder.
- **Throwing.** Throw velocity is divided by `sqrt(Mass + 1)` of the held device at release (`ThrownDevice.cpp:100`), so a thrown stack holds one unit's mass during `THROWING_PREP`.
- **Pickup.** Picking up a stack while holding one puts the held one into the inventory whole; the picked-up one then absorbs it. No `ToDelete`, no `ItemInReach`.
- **Free magazines.** The first time a gun updates while held by an AHuman, it adds a stack of `FreeMagazines × DropQuantity` of its `HeldStack` to the holder's inventory and sets its `FreeMagazines` to 0. Zeroed, not removed: a save is a `CopyOf` the preset plus the values present, so a removed value would come back on load. Guns update only when held, so a gun bought into the inventory grants when first equipped.
- **Reloading.** A held gun shows the total count of its ammo carried in the inventory, and is `Reloadable` exactly while its holder carries some. Unsetting `Reloadable` also cancels a reload in progress, so losing the ammo mid-reload gets nothing loaded. `DoneReloading()` is seen once per reload (`HDFirearm.cpp:678`, `865-876`) and consumes one count; single-load guns consume one round per reload.
- **What fits.** A gun takes a stack of its next magazine; a stack whose magazine's `FeedPattern` its preset's list accepts; and, if it single-loads, any held round of its round's chambering, read once in `Create` from the preset since `NextRound` is nil for an empty magazine. A stack of the next magazine is drawn from first, so a gun keeps loading what it last loaded while it can. Drawing from a pattern-mate sets the gun's next magazine to it with `SetNextMagazineName`, since a reload loads a clone of the next magazine, and the gun fires that magazine's round. A completed reload uses up a stack only of the magazine it loaded; should that stack be lost in the very frame the engine clones the magazine, nothing is used up.

## Bandoliers

Every preset with `GrenadeBandolier.lua` and a finite `GrenadeCount` has that script disabled on the preset (clones keep it disabled), and gets `HeldStack.lua`, `StackRepresented = GrenadeCount`, `MassPerStack` = the grenade's mass (or `GrenadeMass`), and `StackOf` = its grenade; the grenade preset gets `HeldStack.lua` too. Only Base's Frag Grenade Bandolier is a `CopyOf` its grenade; the rest are their own presets without the grenade's gibs or scripts, so a bandolier is never what gets thrown. It also gets `HeldBandolier.lua`: on its first update while held, it adds an empty stack of its grenade and equips that, which puts the bandolier back in the inventory, where the grenade absorbs it by `StackOf`. A bandolier in the inventory is absorbed the same way by a held stack of its grenade. `BandolierMass` and `ReplenishDelay` (only the Warp Grenade's) are dropped. Actors saved with the base `Grenade Bandolier` attachable keep the base behaviour.

## Void Wanderers

`Support/VoidWanderers.lua` is found by Void Wanderers in every loaded module and names `Support/FactionAmmunition.lua`, which runs after its faction files. Each faction gets the stack of every hooked gun it sells, once per stack, unlocked with the first such gun, as a `TOOL` of AI power 0. Stacks an autoloaded faction already listed (as rifles, from the module's buyable `HeldDevice`s) are corrected the same way; if one was picked as a starting weapon, its cheapest gun starts instead.

## Engine limits

- A magazine holds one regular and one tracer round preset, and only `RoundCount` can be set from Lua, not the round. Different loads of one chambering can't share a magazine.
- The engine fires the magazine's round, so a magazine moved to another gun of the same pattern fires with its first gun's ballistics. Two magazines share a pattern only when assigned by hand, and only when their rounds' FireVel is close enough not to matter.
- A reload swaps the whole magazine and replaces the MO, so handles to it don't survive.
- An icon is `IconFile`, else sprite frame 0 (`MOSprite.h:187`); attachables never figure in it. Lua can't set a sprite or icon, or read a sprite's path, in release or development. So stacks can't show their count or contents, and a stamped stack carrying the gun's magazine has `Held Magazine Stereotype`'s placeholder icon, Base's battle rifle magazine; only a supplied stack has its own.

## Decided

- **Base categories.** Single-loaded: every gun with `ShotgunReload`, and every capacity-1 gun firing a physical round (rockets, grenades, shells, muzzleloaders, the crossbow). Detachable: everything else, energy cells included, as are the Marauder's and R-500's cylinders and the Flash's rocket pod, which reload whole; the Destroyer's magazine is a cell, since its script sets the charge as the round count. Unbuyable guns no buyable gun shares a pattern with stay unhooked, as do infinite ones.
- **Base patterns.** One per magazine, except the Old Stock pairs: `OldStockReplacer` swaps a gun for its Old Stock counterpart, which fires the same round, so the two magazines share a pattern. The Blaster Pistol it sometimes swaps a Pistol for fires another round and doesn't.
- **Magmaul.** Its pie menu switches its next magazine between fuel and fire; both rounds are one chambering, `Magmaul canister`, so a held canister loads either.

- **Held rounds are distributed in rounds:** 12 gauge 20 (drop 5), 7.92x57mm 15 (drop 5).
- **Distinct logical rounds of one chambering are kept as they are, not merged.** The preset says what the cartridge does fired from that gun, since FireVel legitimately depends on the barrel; group membership says what it is. The system reads chambering only from a Round.
- **Packaging.** Its own mod; guns hooked and stacks stamped at load, no preset redefinition.
- **AI behaviour compatibility is solvable.** Options range from less invasive tweaks to replacing a `require` cache entry before it's first populated, returning a value so it isn't reset to the base version on script reload.

## Open

- **Base sprites.** Placeholders await art.
- **Self-refilling magazines.** The Chainsaw refills its own fuel while idle, so a fuel stack is nearly never needed; it can't be left unhooked without a `NoHeldMagazine` in the support data, which has no key for it.
- **AI ammo budget.** AI has no survival instinct and will burn through finite ammo in seconds. How much to give it, and through what (loadouts, regen, bandolier-style replenish, difficulty scaling), is undecided.
- **Partial and empty magazines.** A held magazine stack counts only full magazines. A partial one, from a tactical reload, wouldn't stack with full ones and would be the last choice for a reload; spent magazines would go into the inventory as empty held magazines instead of falling as debris. Charging a magazine from held rounds depends on this, as does associating held rounds with every magazine of their chambering, so that one magazine and many rounds is as valid a load as many full magazines. How held rounds charge a magazine is undecided.
- **Power cells.** Scripted recharging; spare cells are magazine stacks.
