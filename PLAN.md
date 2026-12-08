# Held Magazines — Chambering Plan

Goal: decide what fits what the way real ammunition does, by two interfaces, and make loose rounds held items alongside magazines. None of this is implemented; what exists is in `STATUS.md`.

## Model

- A **round** has a chambering. A **feed device** (magazine) has a feed pattern, a chambering and a capacity, and is detachable or integral. A **weapon** has a chambering and accepts zero or more feed patterns; with none, it is loaded only round by round.
- A round fits a feed device of its chambering. A feed device fits a weapon that accepts its pattern. A round fits a weapon directly only if the weapon single-loads.
- In the engine, chambering is a group on `Round` presets (`Chambering: 7.62x39`), repeated on weapons and magazines. Feed pattern is a group on magazine and weapon presets (`Feed: AK`). Detachable vs. integral is `Discardable` plus a group.
- The cases:
  - **Detachable:** box, drum, belt and en-bloc clip, one pattern per family.
  - **Integral:** a tube or cylinder, single-loaded from held rounds. A speed loader is a held stack whose pattern is the cylinder. A moon clip is a detachable magazine with its own pattern.
  - **Single-shot** (RPG, M79, RPC): an integral magazine of capacity 1, loaded from a held round.
  - **Power cell:** a magazine whose round is a charge. Recharging is scripted, and spare cells are magazine stacks.

## Logical rounds stay distinct

- The base game names rounds per weapon. Sharing between different weapons is rare:
  - `Round 7.62x39` and `Round SMG` among the Old Stock guns.
  - Coalition: Assault and Compact Assault Rifle, Shotgun and Auto Shotgun, the Gatling Gun and its drone version, and Pistol and Auto Pistol (same bullet, different round names).
  - Dummy nailers, Techion pulse weapons, Uzira muskets and blunderbusses, and the diggers.
  - Every Ronin and Browncoat gun has its own round.
- Distinct rounds of one chambering are kept as they are, not merged. The preset says what the cartridge does fired from that gun; FireVel, a property of the logical Round, legitimately depends on the barrel of the gun it's coupled to. The preset's group memberships say what the cartridge is semantically, the preset itself remains distinct logically. The system only ever reads chambering from a Round.

## Held rounds are semantic

- A held round is our own item and has exactly one preset per chambering, such as `7.62x39 Cartridges`. Stamped stacks are associated with every gun that accepts a given magazine; a held round is associated with every magazine and gun whose round is in its chambering group.
- It never fires and has no ballistics. It stands in for every logical round of its chambering, so all of them are interchangeable here. Loading it into any magazine or gun of that chambering is `RoundCount + n`, and the magazine keeps firing its own logical round.
- One stack serves every use of that chambering: topping off a shotgun tube, loading a cylinder or a single-shot weapon, and charging an empty detachable magazine. The same shells that top off the SPAS 12 load an empty auto shotgun magazine.
- Held rounds replace the `Held Shells` fallback and the round-counted SPAS 12, Model 590 and Kar98k stacks. Their stack sizes in rounds carry over.

## Tagging presets

- The chambering and pattern assignment is hand-written data in the mod, covering every base round, magazine and gun. It's applied at load alongside stamping, because INI can't add groups to another module's presets without redefining them. Base presets and their scripts may still be hand-tuned where data alone can't do it, such as making a gun single-load.
- `Round` isn't a MovableObject, so `MovableMan:FindObjectByUniqueID` doesn't reach it. `PresetMan:GetAllEntities()` and its group-filtered forms return non-const entities. That's slow, but it runs once per load. Every later read is `IsInGroup`, which works on the const rounds from `NextRound` and `GetPreset`.
- Groups added from Lua don't survive save and load. That's harmless: they're reapplied at every load, and magazines reference rounds by preset name.

## Partial and empty magazines

Loose end, to pursue separately. Charging a magazine from held rounds depends on it: a magazine can only be charged if partial and empty magazines can be held at all, and today a held magazine stack counts only full magazines.

- A partial magazine doesn't stack with full ones. Partials arise only from a tactical reload, where a partially spent magazine is swapped out early.
- A partial magazine is the last choice for a reload, so a panicked reload doesn't load a magazine with four rounds left.
- Spent magazines go into the holder's inventory as empty held magazines, instead of falling into the world as `Magazine` debris.
- If rounds and magazines can both be bought, carrying one magazine and many rounds is as valid as carrying many full magazines.

## Engine limits

- A magazine holds one regular and one tracer round preset. Only `RoundCount` can be set from Lua, not the round. Different loads of one chambering (AP vs. ball, slug vs. buckshot) can't share a magazine: topping off with a different load must be refused, or there must be a preset per magazine and load. The base game has almost no such variants.
- The engine fires the magazine's round, so a magazine moved to another gun of the same pattern fires with its first gun's ballistics.
- A reload swaps the whole magazine and replaces the MO, so handles to it don't survive. This is the engine's problem. The only remedy would be homebrewing MOHandle's identity preservation, and that's out of scope.
- Every `HDFirearm` has a magazine. "No feed device" is an integral magazine of capacity 1, which is fine.

## Open

- **Ballistics on cross-gun insertion.**
  - Accept the magazine's ballistics and keep FireVel within a pattern close by hand.
  - Or, on insertion, convert to the gun's own magazine preset of that pattern and carry `RoundCount` over. That loses identity, as any reload does.
  - Leaning toward accepting.
- **Assignment.** Chambering and pattern for every base round, magazine and gun. It's hand work, and partly a balance decision.
- **Loading actions.** How a held round loads a gun (reload while carrying rounds, as now) and how it charges an empty magazine (no action decided; waits on partial and empty magazines).
