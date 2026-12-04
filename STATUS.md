# Held Magazines — Status & Open Problems

Targets v6.2.2. Nothing has been run in-game yet; everything below is from reading scripts against the engine source.

## History

The four prototype versions (WH40k 2025-04-08 and 2025-04-15, Discord 2025-04-26, CCCP stash 2025-04-27) are in commit `c3b998c` under `archive/`, with their origins in that commit's `STATUS.md`. `HeldMagazines.rte` is built from the newest one, which was written against the CCCP development branch of that time.

## Layout

- `Index.ini` includes the held items, then runs `Firearms.ini.lua`.
- `Firearms.ini.lua` adds `Scripts/RequireHeldMagazine.lua` to each gun preset at load. `GetPreset` returns a const preset; `MovableMan:FindObjectByUniqueID` returns the same preset as non-const. Clones load every script in the preset's script list, so every gun spawned afterwards has it.
- `Devices/Ronin/Ronin.ini` (17 items) and `Devices/Imperatus/Imperatus.ini` (Devastator) define the held items. Only the moon clip, stripper clip and the two shell boxes are our own sprites; the rest point into `Ronin.rte` and `Imperatus.rte`.

## Mechanics

- **Stack state.** `StackRepresented` (a NumberValue, so it survives saves) is the count. It changes only through the `change_magazines` and `set_magazines` messages, which keep `Mass = MassPerStack × StackRepresented`. Any scripted call initializes an object's scripts first, so messages reach clones and bought items that have never run `Create`.
- **Merging.** While a stack is held, it absorbs every stack of its preset in the inventory, wherever it sits.
- **Drop vs. swap.** Next/prev and pickup detach while `IsActivated()` is still true from last frame (`AHuman.cpp:1567`, `1904`); drop and the `Equip*` functions detach after `Deactivate()`. A deactivated detach splits off `DropQuantity` and puts the rest at the front of the inventory. `OnDetach` runs before the arm clears its held device (`MOSRotating.cpp:1454` vs `1459`), so `AddInventoryItem` appends there and doesn't equip.
- **Pickup.** Picking up a stack while holding one puts the held one into the inventory whole; the picked-up one then absorbs it. No `ToDelete`, no `ItemInReach`.
- **Reloading.** The gun is `Reloadable` exactly while its holder carries matching ammo. Unsetting `Reloadable` also cancels a reload in progress, so losing the ammo mid-reload gets nothing loaded. `DoneReloading()` is seen once per reload (`HDFirearm.cpp:678`, `865-876`) and consumes one count. The SPAS 12, Model 590 and Kar98k reload one round at a time through `ShotgunReload.lua`, so they consume one round per reload.

## Decided

- **Shell/cartridge stacks are intentional.** SPAS 12, Model 590 and Kar98k stacks are distributed in rounds (24/20/15), with `DropQuantity` > 1.
- **Packaging.** Its own mod; guns hooked at load, no preset redefinition.
- **AI behaviour compatibility is solvable.** Options range from less invasive tweaks to replacing a `require` cache entry before it's first populated, returning a value so it isn't reset to the base version on script reload.

## Open — no decided solution

- **AI ammo budget.** AI has no survival instinct and will burn through finite ammo in seconds. How much to give it, and through what (loadouts, regen, bandolier-style replenish, difficulty scaling), is undecided.
- **Munition unit vs. magazine.** The gun's `Magazine` doesn't necessarily match the unit we distribute (shells, clips, boxes). A generic way to map held units to what a reload actually loads, beyond the per-gun special-casing, is undecided.
- **No dynamic sprites from Lua.** Stack sprites/icons can't reflect count or contents, so many held mags will have default/placeholder inventory icons and sprites unless art is made per item.

## Known issues

1. `Equip*` paths (AI, pie-menu equips, Lua) still split stacks, because they deactivate before detaching. The total is kept, and the stacks re-merge as soon as either one is held.
2. HUD shows only the held stack's count, not the total carried.
3. Gold value doesn't scale with stack size.
4. Holding fire while dropping makes the drop read as a swap (no split; whole stack dropped). Minor.
5. Devastator stack (3 magazines, 4 kg each) is a placeholder; the prototype gave it one magazine on the old schema.
