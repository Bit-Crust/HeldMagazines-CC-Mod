# Held Magazines — Status & Open Problems

Targets v6.2.2. Nothing has been run in-game yet; everything below is from reading scripts against the engine source.

## History

The four prototype versions (WH40k 2025-04-08 and 2025-04-15, Discord 2025-04-26, CCCP stash 2025-04-27) are in commit `c3b998c` under `archive/`, with their origins in that commit's `STATUS.md`. `HeldMagazines.rte` is built from the newest one, which was written against the CCCP development branch of that time.

## Layout

- `Index.ini` includes the stereotype, the hand-made held items, `Firearms.ini`, then `Devices/Ronin/Supplemented.ini`.
- `Firearms.ini` declares an unregistered copy of `Base.rte/Test Activity` whose `ScriptPath` is `Firearms.lua`. An activity's script runs once, in the master state only, when it is read; a DataModule `ScriptPath` would also run in every threaded state and on every script reload. `CopyOf` must precede `ScriptPath`, as it replaces everything read before it.
- `Firearms.lua` also writes `Hook/_HeldMagazinesHook.ini` and `.lua` into `Userdata/UserScenes.rte` when missing. That module reads every INI in its folder and loads after all mods, so its copy of the fake activity runs `Firearms.lua` again once every mod is present; the stub does nothing if `HeldMagazines.rte` isn't loaded. It waits for `UserScenes.rte/Index.ini` to exist, since the engine writes that only after mods load and skips it if the folder already exists, so on a fresh install the hook appears from the second launch. `-module` runs skip `Userdata/` and get only the first run.
- `Firearms.lua` is idempotent: it skips guns that already have `RequireHeldMagazine.lua`, and a gun is hooked only once its stack is registered. It stamps one held stack per (gun module, magazine) for every buyable `Weapons` gun with a finite magazine, unless a hand-made preset already names that magazine in `RepresentingMagazine`; that preset is added to the gun's module instead. Stacks of either kind are added in the order their first gun is read, so the buy menu lists them in the same order as their guns. It edits the registry's own stereotype for the stack's attachment (an original preset, so `PresetMan:AddPreset` accepts it; a clone made in Lua never is), adds it to the gun's module, and resets it. It then adds `Scripts/RequireHeldMagazine.lua` to every gun with a stack. `GetPreset` returns a const preset; `MovableMan:FindObjectByUniqueID` returns the same preset as non-const. Clones load every script in the preset's script list, so every gun spawned afterwards has it.
- A stamped stack carries a copy of the gun's magazine as an attachment, with its scripts disabled and its mass zeroed. If the gun reloads round by round (`ShotgunReload.lua`), it gets `Held Shells` instead and is counted in rounds. If the magazine has no sprite, it gets `Held Shells` (`Weapons - CQB`), `Held Rockets` (`Weapons - Explosive`) or `Held Generic Magazine`. Each fallback has its own stereotype, `Held Shells Stereotype` and so on, whose `IconFile` is the fallback's sprite; a stack carrying the gun's magazine comes from `Held Magazine Stereotype`, whose `IconFile` is a placeholder. Stack size, rounds-per-stack and price relative to the gun are custom values on `Held Magazine Stereotype`.
- `Devices/Stereotype.ini` holds `Held Stack`, `Held Magazine Stereotype` (`Held Stack` plus the stamping tunables), and the three fallback attachments, each followed by its stereotype. The fallback sprites are placeholders: our SPAS 12 shell box, Base's rocket and Base's battle rifle magazine.
- `Scripts/HeldStack.lua` is the stacking script for any held item. `Scripts/HeldStackThrown.lua` goes after it on thrown devices (it reads `massPerStack` and `stack`, so script order matters); nothing uses it yet.
- `Devices/Ronin/Ronin.ini` defines the hand-made held items: only those whose magazine has no sprite and whose stamped fallback would be wrong (.357 moon clips, Kar98k, Model 590, M79, RPC). Each copies `Held Stack` and carries its sprite as an attachment, as a stamped stack does, and as its `IconFile`, with price at the stereotype's ratio of the gun's; stack size and mass stay hand-tuned. Every other gun is stamped. `Devices/Ronin/Supplemented.ini` is read after `Firearms.ini` and redefines each original unbuyable, since a preset can't be removed or made unbuyable from Lua; its `PresetName` also resets the `ModuleID` that `AddPreset` set on the original.

## Mechanics

- **Stack state.** `StackRepresented` (a NumberValue, so it survives saves) is the count. It changes only through the `change_stack` and `set_stack` messages, which keep `Mass = MassPerStack × StackRepresented` and gold value proportional to the count. Any scripted call initializes an object's scripts first, so messages reach clones and bought items that have never run `Create`.
- **Merging.** While a stack is held, it absorbs every stack of its preset in the inventory, wherever it sits.
- **Drop vs. swap.** A detach splits off `DropQuantity` and puts the rest at the front of the inventory only while the holder's controller is in `WEAPON_DROP` (`AHuman.cpp:1843`; pie-menu and AI drops set it too, `583`) or `UpperBodyState` is `THROWING_RELEASE` (set before the arm releases, `1741-1745`). Swaps, pickups, `Equip*`, death and the inventory menu's drop button move the whole stack. The remainder is deactivated, since clones keep activation and a thrown device's is a lit fuse. `OnDetach` runs before the arm clears its held device (`MOSRotating.cpp:1454` vs `1459`), so `AddInventoryItem` appends there and doesn't equip. After a throw, the engine equips the next inventory item (`1768`), which is the remainder.
- **Throwing.** Throw velocity is divided by `sqrt(Mass + 1)` of the held device at release (`ThrownDevice.cpp:100`), so `HeldStackThrown.lua` holds one unit's mass during `THROWING_PREP`.
- **Pickup.** Picking up a stack while holding one puts the held one into the inventory whole; the picked-up one then absorbs it. No `ToDelete`, no `ItemInReach`.
- **Reloading.** A held gun shows the total count of its ammo carried in the inventory. The gun is `Reloadable` exactly while its holder carries matching ammo. Unsetting `Reloadable` also cancels a reload in progress, so losing the ammo mid-reload gets nothing loaded. `DoneReloading()` is seen once per reload (`HDFirearm.cpp:678`, `865-876`) and consumes one count. The SPAS 12, Model 590 and Kar98k reload one round at a time through `ShotgunReload.lua`, so they consume one round per reload.

## Decided

- **Shell/cartridge stacks are intentional.** SPAS 12, Model 590 and Kar98k stacks are distributed in rounds (24/20/15), with `DropQuantity` > 1.
- **Packaging.** Its own mod; guns hooked and stacks stamped at load, no preset redefinition.
- **AI behaviour compatibility is solvable.** Options range from less invasive tweaks to replacing a `require` cache entry before it's first populated, returning a value so it isn't reset to the base version on script reload.

## Open — no decided solution

- **AI ammo budget.** AI has no survival instinct and will burn through finite ammo in seconds. How much to give it, and through what (loadouts, regen, bandolier-style replenish, difficulty scaling), is undecided.
- **Munition unit vs. magazine.** The gun's `Magazine` doesn't necessarily match the unit we distribute (shells, clips, boxes). A generic way to map held units to what a reload actually loads, beyond the per-gun special-casing, is undecided.
- **No dynamic sprites from Lua.** Stack sprites/icons can't reflect count or contents, so many held mags will have default/placeholder inventory icons and sprites unless art is made per item.
- **Stacks carrying the gun's magazine have a placeholder icon.** An icon is `IconFile`, else sprite frame 0 (`MOSprite.h:187`); attachables never figure in it. Neither release nor development lets Lua set a sprite or icon, or read a sprite's path, so `Held Magazine Stereotype` has Base's battle rifle magazine as its `IconFile`. Hand-made stacks and fallback stereotypes set `IconFile` to their attachment's sprite.

## Known issues

1. Drop/throw detection reads input state during `OnDetach`; that the state is still set there is from reading the source, not verified in-game.
2. A both-arms-full drop is told from a plain drop by whether the foreground arm held something at the stack's last `Update`; unverified in-game. No current stack is one-handed.
3. The userdata hook stays behind after the mod is removed; it is inert, but it is read at every startup.
4. Stamping was seen working at load: the module's own run made 60 stacks and hooked 79 guns, then the hook's run made 9 more from later mods. Nothing about stamped stacks has been seen in an activity yet: placement of the attachment, terrain collision through its atoms, buy menu listing, merging and reloading.
