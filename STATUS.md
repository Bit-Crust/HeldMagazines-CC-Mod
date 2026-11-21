# Held Magazines — Status & Open Problems

Assessed 2026-11-20 against v6.2.2 source. Nothing was run in-game; findings are from reading scripts against the engine.

## Versions

| Version | Archive | Origin | State |
|---|---|---|---|
| 2025-04-08 | `archive/1-wh40k-2025-04-08/` | WH40k commit `bf33da8` (on both `main` and `behemoth`). Bandolier pair = old drive's `from-trash` copies. | Bandolier pair dead: half-renamed copy of `Base.rte/Devices/Shared/Scripts/GrenadeBandolierAttachable.lua`; rename dropped `self.rootParent`, `rootParentController`, `bandolierName`/`Key`/`Mass` assignments, and its INI definition is commented out. `HeldMagazine.lua` uses `HasStringValue`/`HasNumberValue`, which exist only on the `custom-value-synonyms` CCCP branch: Lua error on release. |
| 2025-04-15 | `archive/2-wh40k-2025-04-15/` | Uncommitted edit in WH40k `main` (= old drive's `from-trash/HeldMagazine.lua`). | Release-API port of the above, magazine side only. WH40k has no gun-side script, so the Bolter never consumes held mags. |
| 2025-04-26 | `archive/3-discord-2025-04-26/` | Discord post, with the thread. | First complete pair. Superseded. |
| **2025-04-27 (newest)** | `archive/4-cccp-stash-2025-04-27/` | CCCP stash `cfc4db3ed` "HeldMagazines for magazines", kept as branch `backup/dl-stash-2-2025-04-27`; Lua and sprites from its untracked-files commit `062da0ba7`. INIs exported whole; `stash.patch` is the diff. | Working prototype. 17 Ronin weapons + Imperatus Devastator. |

## Verified working (newest)

- **Reload consumption fires once per reload.** Attached scripts run inside `Attachable::Update`, called from `HDFirearm::Update` → `HeldDevice::Update` *before* reload completion (`HDFirearm.cpp:865-876`). `m_DoneReloading` is set after scripts in frame N and cleared after scripts in frame N+1 (`HDFirearm.cpp:678`), so `DoneReloading()` is seen exactly once.
- **Pickup merge.** In `AHuman.cpp:1904-1910` the item in reach is already `RemoveMO`'d when the old held device's `OnDetach` fires, so `itemInReach and not MovableMan:ValidMO(itemInReach)` correctly means "grabbed". The merged-away stack is set `ToDelete`, and `AddToInventoryBack` rejects ToDelete items (`Actor.cpp:841`), so no duplication.
- **Drop vs. next/prev switch.** Next/prev (`AHuman.cpp:1557`) detaches while `IsActivated()` is still true from last frame's script; drop (`AHuman.cpp:1843`) comes after the device loop calls `Deactivate()` (`AHuman.cpp:1814`). So `IsActivated()` at `OnDetach` distinguishes them.
- **Inventory mutation while iterating** removes only from the front of a `std::deque`, and luabind's iterator has already advanced past the current element, so it's safe.
- **Persistence.** Stack counts are NumberValues and re-read in `Create`; they survive saves.
- **INI data.** All 17 `RepresentingMagazine` values match real v6.2.2 magazine presets. Mass = `MassPerStack × StackRepresented` everywhere except the Kar98k.
- All bindings used exist in v6.2.2 (`DoneReloading`, `Reloadable`, `BaseReloadTime`, `GetNextMagazineName`, `RemoveInventoryItemAtIndex` (adopts), `ItemInReach`, `StringValueExists`, `EquipNamedDevice`).

## Decided

- **Shell/cartridge stacks are intentional.** SPAS 12, Model 590 and Kar98k reload one round at a time via their own Lua, so their held stacks are distributed in rounds (24/20/15), with `DropQuantity` > 1. `IgnorableReloadPeriods` (Kar98k = 900) exists so the bolt-cycle pseudo-reloads don't consume ammo.
- **Packaging.** Ships as its own mod, separate from WH40k. No preset redefinition needed: the gun-side script is added to existing presets through a non-const preset handle from `PresetMan` (runtime preset manipulation, already used in this mod). Rejected as worse: a `ScriptPath` hook that rewrites a dynamic init file on launch. Adding presets from Lua is possible but out of scope for now.
- **AI behaviour compatibility is solvable.** Options range from less invasive tweaks to replacing a `require` cache entry before it's first populated, returning a value so it isn't reset to the base version on script reload.
- **The listed bugs are all considered easy fixes.**

## Open — no decided solution

- **AI ammo budget.** AI has no survival instinct and will burn through finite ammo in seconds. How much to give it, and through what (loadouts, regen, bandolier-style replenish, difficulty scaling), is undecided.
- **Munition unit vs. magazine.** The gun's `Magazine` doesn't necessarily match the unit we distribute (shells, clips, boxes). A generic way to map held units to what a reload actually loads, beyond the per-gun special-casing, is undecided.
- **No dynamic sprites from Lua.** Stack sprites/icons can't reflect count or contents, so many held mags will have default/placeholder inventory icons and sprites unless art is made per item.

## Bugs to fix (newest version)

1. **Free reload.** `reloadingOverride` is set when reload is pressed with ammo present and only cleared on `DoneReloading()`. Press R on a full gun (no reload starts, flag stays), drop all ammo, and the next reload is free with nothing consumed. The same gate blocks auto-reload on empty and `ReloadFirearms(true)` on weapon switch until R is pressed.
2. Leftover `print(self.BaseReloadTime)` inside the `IgnorableReloadPeriods` loop.
3. **Equip paths split stacks.** `EquipFirearm`, `EquipShield`, `EquipNamedDevice` etc. (`AHuman.cpp:665`, `711`, `957`, …) call `Deactivate()` before detaching, so `OnDetach` reads it as a drop and splits. The total count is kept, but stacks only re-merge while one is held and only with matching items at the front of the inventory. Used by AI, pie-menu equips, and Lua.
4. HUD shows only the held stack's count, not the total carried.
5. `Create` doesn't apply `MassPerStack × StackRepresented`; Kar98k weighs 1.5 instead of 0.45 until its first count change. Gold value never scales with stack size.
6. Gun script has no `OnDetach`; a dropped gun keeps `self.rootParent` pointing at its previous holder and could consume their ammo if a reload completes on the ground.
7. Imperatus Devastator held mag is still on the old schema (no custom values, held item named the same as its magazine).
8. `isThisMe` sends `is_this_me` to the holder every frame; replace with `self:GetRootParent().UniqueID == self.UniqueID`.
9. Holding fire while dropping makes the drop read as a swap (no split; whole stack dropped). Minor.
10. Removed-and-rejected merged stacks in the pickup path are leaked (never added to MovableMan or deleted). Memory only.

Discord version only (for reference): `elseif "add_magazines" then` is always true, so any numeric message adds ammo; `rootParent.Inventory` indexes nil once the holder is gone; if ammo disappears mid-reload and is picked up again, it can consume twice.
