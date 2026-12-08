# Held Magazines — Status & Open Problems

Targets v6.2.2. Tested in-game with every base game item and about twice as many modded items. Every base weapon works. Modded weapons are categorized correctly and mostly work; weapons with unusual mechanisms don't fit the system's reading of them, which is accepted.

## History

The four prototype versions (WH40k 2025-04-08 and 2025-04-15, Discord 2025-04-26, CCCP stash 2025-04-27) are in commit `c3b998c` under `archive/`, with their origins in that commit's `STATUS.md`. `HeldMagazines.rte` is built from the newest one, which was written against the CCCP development branch of that time.

## Chambering (branch `chambering`)

Goal: decide what fits what the way real ammunition does, by two interfaces, and make loose rounds held items alongside magazines. Nothing on this branch is implemented yet.

### Model

- A **round** has a chambering. A **feed device** (magazine) has a feed pattern, a chambering and a capacity, and is detachable or integral. A **weapon** has a chambering and accepts zero or more feed patterns; with none, it is loaded only round by round.
- A round fits a feed device of its chambering. A feed device fits a weapon that accepts its pattern. A round fits a weapon directly only if the weapon single-loads.
- In the engine, chambering is a group on `Round` presets (`Chambering: 7.62x39`), repeated on weapons and magazines. Feed pattern is a group on magazine and weapon presets (`Feed: AK`). Detachable vs. integral is `Discardable` plus a group.
- The cases:
  - **Detachable:** box, drum, belt and en-bloc clip, one pattern per family.
  - **Integral:** a tube or cylinder, single-loaded from held rounds. A speed loader is a held stack whose pattern is the cylinder. A moon clip is a detachable magazine with its own pattern.
  - **Single-shot** (RPG, M79, RPC): an integral magazine of capacity 1, loaded from a held round.
  - **Power cell:** a magazine whose round is a charge. Recharging is scripted, and spare cells are magazine stacks.

### Logical rounds stay distinct

- The base game names rounds per weapon. Sharing between different weapons is rare:
  - `Round 7.62x39` and `Round SMG` among the Old Stock guns.
  - Coalition: Assault and Compact Assault Rifle, Shotgun and Auto Shotgun, the Gatling Gun and its drone version, and Pistol and Auto Pistol (same bullet, different round names).
  - Dummy nailers, Techion pulse weapons, Uzira muskets and blunderbusses, and the diggers.
  - Every Ronin and Browncoat gun has its own round.
- Distinct rounds of one chambering are kept as they are, not merged. The preset says what the cartridge does fired from that gun; FireVel, a property of the logical Round, legitimately depends on the barrel of the gun it's coupled to. The preset's group memberships say what the cartridge is semantically, the preset itself remains distinct logically. The system only ever reads chambering from a Round.
### Held rounds are semantic

- A held round is our own item and has exactly one preset per chambering, such as `7.62x39 Cartridges`. Stamped stacks are associated with every gun that accepts a given magazine; a held round is associated with every magazine and gun whose round is in its chambering group.
- It never fires and has no ballistics. It stands in for every logical round of its chambering, so all of them are interchangeable here. Loading it into any magazine or gun of that chambering is `RoundCount + n`, and the magazine keeps firing its own logical round.
- One stack serves every use of that chambering: topping off a shotgun tube, loading a cylinder or a single-shot weapon, and charging an empty detachable magazine. The same shells that top off the SPAS 12 load an empty auto shotgun magazine.
- Held rounds replace the `Held Shells` fallback and the round-counted SPAS 12, Model 590 and Kar98k stacks. Their stack sizes in rounds carry over.
- Charging a magazine needs magazines that each have their own fill. Today a held magazine stack counts only full magazines.

### Tagging presets

- The chambering and pattern assignment is hand-written data in the mod, covering every base round, magazine and gun. It's applied at load alongside stamping, because INI can't add groups to another module's presets without redefining them. Base presets and their scripts may still be hand-tuned where data alone can't do it, such as making a gun single-load.
- `Round` isn't a MovableObject, so `MovableMan:FindObjectByUniqueID` doesn't reach it. `PresetMan:GetAllEntities()` and its group-filtered forms return non-const entities. That's slow, but it runs once per load. Every later read is `IsInGroup`, which works on the const rounds from `NextRound` and `GetPreset`.
- Groups added from Lua don't survive save and load. That's harmless: they're reapplied at every load, and magazines reference rounds by preset name.

### Engine limits

- A magazine holds one regular and one tracer round preset. Only `RoundCount` can be set from Lua, not the round. Different loads of one chambering (AP vs. ball, slug vs. buckshot) can't share a magazine: topping off with a different load must be refused, or there must be a preset per magazine and load. The base game has almost no such variants.
- The engine fires the magazine's round, so a magazine moved to another gun of the same pattern fires with its first gun's ballistics.
- A reload swaps the whole magazine and replaces the MO, so handles to it don't survive. This is the engine's problem. The only remedy would be homebrewing MOHandle's identity preservation, and that's out of scope.
- Every `HDFirearm` has a magazine. "No feed device" is an integral magazine of capacity 1, which is fine.

### Open

- **Ballistics on cross-gun insertion.**
  - Accept the magazine's ballistics and keep FireVel within a pattern close by hand.
  - Or, on insertion, convert to the gun's own magazine preset of that pattern and carry `RoundCount` over. That loses identity, as any reload does.
  - Leaning toward accepting.
- **Magazine fill.** Partial and empty magazines as items, and how a magazine stack holds them: stack only full magazines and keep partial ones separate, or something else.
- **Assignment.** Chambering and pattern for every base round, magazine and gun. It's hand work, and partly a balance decision.
- **Loading actions.** How a held round loads a gun (reload while carrying rounds, as now) and how it charges an empty magazine (no action decided).

## Layout

- `Index.ini` includes the stereotype, the hand-made held items, `Firearms.ini`, then `Devices/Ronin/Supplemented.ini`.
- `Firearms.ini` declares an unregistered copy of `Base.rte/Test Activity` whose `ScriptPath` is `Firearms.lua`. An activity's script runs once, in the master state only, when it is read; a DataModule `ScriptPath` would also run in every threaded state and on every script reload. `CopyOf` must precede `ScriptPath`, as it replaces everything read before it.
- `Firearms.lua` also writes `Hook/_HeldMagazinesHook.ini` and `.lua` into `Userdata/UserScenes.rte` when missing. That module reads every INI in its folder and loads after all mods, so its copy of the fake activity runs `Firearms.lua` again once every mod is present; the stub does nothing if `HeldMagazines.rte` isn't loaded. It waits for `UserScenes.rte/Index.ini` to exist, since the engine writes that only after mods load and skips it if the folder already exists, so on a fresh install the hook appears from the second launch. `-module` runs skip `Userdata/` and get only the first run.
- `Firearms.lua` is idempotent: it skips guns that already have `RequireHeldMagazine.lua`, and a gun is hooked only once its stack is registered. It stamps one held stack per (gun module, magazine) for every buyable `Weapons` gun with a finite magazine, unless a hand-made preset already names that magazine in `RepresentingMagazine`; that preset is added to the gun's module instead. Stacks of either kind are added in the order their first gun is read, so the buy menu lists them in the same order as their guns. It edits the registry's own stereotype for the stack's attachment (an original preset, so `PresetMan:AddPreset` accepts it; a clone made in Lua never is), adds it to the gun's module, and resets it. It then adds `Scripts/RequireHeldMagazine.lua` to every gun with a stack. `GetPreset` returns a const preset; `MovableMan:FindObjectByUniqueID` returns the same preset as non-const. Clones load every script in the preset's script list, so every gun spawned afterwards has it.
- A stamped stack carries a copy of the gun's magazine as an attachment, with its scripts disabled and its mass zeroed. If the gun reloads round by round (`ShotgunReload.lua`), it gets `Held Shells` instead and is counted in rounds. If the magazine has no sprite, it gets `Held Shells` (`Weapons - CQB`), `Held Rockets` (`Weapons - Explosive`) or `Held Generic Magazine`. Each fallback has its own stereotype, `Held Shells Stereotype` and so on, whose `IconFile` is the fallback's sprite; a stack carrying the gun's magazine comes from `Held Magazine Stereotype`, whose `IconFile` is a placeholder. Stack size, rounds-per-stack and price relative to the gun are custom values on `Held Magazine Stereotype`.
- `Devices/Stereotype.ini` holds `Held Stack`, `Held Magazine Stereotype` (`Held Stack` plus the stamping tunables), and the three fallback attachments, each followed by its stereotype. The fallback sprites are placeholders: our SPAS 12 shell box, Base's rocket and Base's battle rifle magazine.
- `Scripts/HeldStack.lua` is the stacking script for any held item, thrown devices included. Stacks merge on `StackOf` (a StringValue naming a module and preset), else their own module and preset name. A clone loads its scripts in no fixed order (`m_AllLoadedScripts` is an `unordered_map`), so no script on a stack may depend on another's `Create`.
- `Firearms.lua` also replaces base bandoliers: every preset with `GrenadeBandolier.lua` and a finite `GrenadeCount` has that script disabled on the preset (clones keep it disabled), gets `HeldStack.lua`, `StackRepresented = GrenadeCount`, `MassPerStack` = the grenade's mass (or `GrenadeMass`), and `StackOf` = its grenade; the grenade preset gets `HeldStack.lua` too. Only Base's Frag Grenade Bandolier is a `CopyOf` its grenade; the rest are their own presets without the grenade's gibs or scripts, so a bandolier is never what gets thrown. It also gets `HeldBandolier.lua`: on its first update while held, it adds an empty stack of its grenade and equips that, which puts the bandolier back in the inventory, where the grenade absorbs it by `StackOf`. A bandolier in the inventory is absorbed the same way by a held stack of its grenade. `BandolierMass` and `ReplenishDelay` (only the Warp Grenade's) are dropped. Actors saved with the base `Grenade Bandolier` attachable keep the base behaviour.
- `Devices/Ronin/Ronin.ini` defines the hand-made held items: only those whose magazine has no sprite and whose stamped fallback would be wrong (.357 moon clips, Kar98k, Model 590, M79, RPC). Each copies `Held Stack` and carries its sprite as an attachment, as a stamped stack does, and as its `IconFile`, with price at the stereotype's ratio of the gun's; stack size and mass stay hand-tuned. Every other gun is stamped. `Devices/Ronin/Supplemented.ini` is read after `Firearms.ini` and redefines each original unbuyable, since a preset can't be removed or made unbuyable from Lua; its `PresetName` also resets the `ModuleID` that `AddPreset` set on the original.
- `Support/VoidWanderers.lua` is found by Void Wanderers in every loaded module and names `Support/FactionAmmunition.lua`, which runs after its faction files. Each faction gets the stack of every hooked gun it sells, unlocked with the first such gun, as a `TOOL` of AI power 0. Stacks an autoloaded faction already listed (as rifles, from the module's buyable `HeldDevice`s) are corrected the same way; if one was picked as a starting weapon, its cheapest gun starts instead.

## Mechanics

- **Stack state.** `StackRepresented` (a NumberValue, so it survives saves) is the count. It changes only through the `change_stack` and `set_stack` messages, which keep `Mass = MassPerStack × StackRepresented` and gold value proportional to the count. Any scripted call initializes an object's scripts first, so messages reach clones and bought items that have never run `Create`.
- **Merging.** While a stack is held, it absorbs every stack of its preset in the inventory, wherever it sits.
- **Drop vs. swap.** A detach splits off `DropQuantity` and puts the rest at the front of the inventory only while the holder's controller is in `WEAPON_DROP` (`AHuman.cpp:1843`; pie-menu and AI drops set it too, `583`) or `UpperBodyState` is `THROWING_RELEASE` (set before the arm releases, `1741-1745`). Swaps, pickups, `Equip*`, death and the inventory menu's drop button move the whole stack. A drop with both arms full detaches the background item only to hand it to the emptied foreground arm, so a stack whose foreground arm held something else at its last `Update` moves whole; verified in-game with one-handed, dual-wieldable stacks, though no current stack is either. The remainder is deactivated, since clones keep activation and a thrown device's is a lit fuse. `OnDetach` runs before the arm clears its held device (`MOSRotating.cpp:1454` vs `1459`), so `AddInventoryItem` appends there and doesn't equip. After a throw, the engine equips the next inventory item (`1768`), which is the remainder.
- **Throwing.** Throw velocity is divided by `sqrt(Mass + 1)` of the held device at release (`ThrownDevice.cpp:100`), so a thrown stack holds one unit's mass during `THROWING_PREP`.
- **Pickup.** Picking up a stack while holding one puts the held one into the inventory whole; the picked-up one then absorbs it. No `ToDelete`, no `ItemInReach`.
- **Free magazines.** Stamping puts `HeldStack` (the stack's preset name, in the gun's module) and `FreeMagazines` (from `Held Magazine Stereotype`, 4) on every hooked gun. The first time a gun updates while held by an AHuman, it adds a stack of `FreeMagazines × DropQuantity` to the holder's inventory and sets its `FreeMagazines` to 0, so the grant survives saves (a save is a `CopyOf` the preset plus the values present, so a removed value would come back on load) and isn't repeated for the next holder. Every stack's `DropQuantity` is one magazine's worth of its unit. Guns update only when held, so a gun bought into the inventory grants when first equipped.
- **Reloading.** A held gun shows the total count of its ammo carried in the inventory. The gun is `Reloadable` exactly while its holder carries matching ammo. Unsetting `Reloadable` also cancels a reload in progress, so losing the ammo mid-reload gets nothing loaded. `DoneReloading()` is seen once per reload (`HDFirearm.cpp:678`, `865-876`) and consumes one count. The SPAS 12, Model 590 and Kar98k reload one round at a time through `ShotgunReload.lua`, so they consume one round per reload.

## Decided

- **Shell/cartridge stacks are intentional.** SPAS 12, Model 590 and Kar98k stacks are distributed in rounds (24/20/15), with `DropQuantity` > 1.
- **Packaging.** Its own mod; guns hooked and stacks stamped at load, no preset redefinition.
- **AI behaviour compatibility is solvable.** Options range from less invasive tweaks to replacing a `require` cache entry before it's first populated, returning a value so it isn't reset to the base version on script reload.

## Open — no decided solution

- **AI ammo budget.** AI has no survival instinct and will burn through finite ammo in seconds. How much to give it, and through what (loadouts, regen, bandolier-style replenish, difficulty scaling), is undecided.
- **Munition unit vs. magazine.** The gun's `Magazine` doesn't necessarily match the unit we distribute (shells, clips, boxes). A generic way to map held units to what a reload actually loads, beyond the per-gun special-casing, is undecided. Chambering, above, is the proposed answer.
- **No dynamic sprites from Lua.** Stack sprites/icons can't reflect count or contents, so many held mags will have default/placeholder inventory icons and sprites unless art is made per item.
- **Stacks carrying the gun's magazine have a placeholder icon.** An icon is `IconFile`, else sprite frame 0 (`MOSprite.h:187`); attachables never figure in it. Neither release nor development lets Lua set a sprite or icon, or read a sprite's path, so `Held Magazine Stereotype` has Base's battle rifle magazine as its `IconFile`. Hand-made stacks and fallback stereotypes set `IconFile` to their attachment's sprite.
