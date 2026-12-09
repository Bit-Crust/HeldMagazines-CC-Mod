# Held Munitions — Chambering Plan

Goal: decide what fits what the way real ammunition does, by two interfaces, and make loose rounds held items alongside magazines. Steps 1, 2 and 4 are done and tested in-game, step 1 as far as step 2 reads it; step 3 is written but untested; what exists otherwise is in `STATUS.md`.

## Model

- A **round** has a chambering. A **feed device** (magazine) has a feed pattern, a chambering and a capacity, and is detachable or integral. A **weapon** has a chambering and accepts zero or more feed patterns; with none, it is loaded only round by round.
- A round fits a feed device of its chambering. A feed device fits a weapon that accepts its pattern. A round fits a weapon directly only if the weapon single-loads.
- In the engine, chambering is a group on `Round` presets (`Chambering: 7.62x39mm`); a magazine's or weapon's chambering is its round's. Feed pattern is a `FeedPattern` string value on magazine presets. A weapon accepts each pattern it has a `FeedPattern: <pattern>` number value for, so it can accept any number of them; by default that is its own magazine's pattern. Another mod can add a magazine for an existing gun by giving it that gun's pattern, or a new pattern by marking the gun, within the sharing rule below. Single-loading is a `SingleLoads` number value on weapon presets. Groups are only for rounds, which aren't MovableObjects; everything else uses custom values, which saves write in full.
- The cases:
  - **Detachable:** box, drum, belt and en-bloc clip, one pattern per family.
  - **Integral:** a tube or cylinder, single-loaded from held rounds. A speed loader is a held stack whose pattern is the cylinder. A moon clip is a detachable magazine with its own pattern.
  - **Single-shot** (RPG, M79, RPC): an integral magazine of capacity 1, loaded from a held round.
  - **Power cell:** a magazine whose round is a charge. Recharging is scripted, and spare cells are magazine stacks.
- Distinct logical rounds of one chambering are kept as they are, not merged. The preset says what the cartridge does fired from that gun; FireVel legitimately depends on the barrel of the gun it's coupled to. Group memberships say what the cartridge is semantically. The system only ever reads chambering from a Round.
- Two different magazines share a pattern only when assigned by hand, and only when their rounds' FireVel is close enough not to matter. A magazine fires its own round, and the same cartridge leaves a short and a long barrel at different velocities; a magazine per round and gun can't be made from data. Where the base game shares a round family between guns, the magazines differ anyway, and so does FireVel where the guns differ in build: Coalition's Assault and Compact Assault Rifle (100–105 against 90–92) keep separate patterns; its Pistol and Auto Pistol (79 against 77, 10 and 18 rounds) could share one.
- Sharing a round between different base weapons is rare: `Round 7.62x39` and `Round SMG` among the Old Stock guns; Coalition's Assault and Compact Assault Rifle, Shotgun and Auto Shotgun, Gatling Gun and its drone version, Pistol and Auto Pistol (same bullet, different round names); Dummy nailers, Techion pulse weapons, Uzira muskets and blunderbusses, and the diggers. Every Ronin and Browncoat gun has its own round.

## Steps

### 1. Assignment data and tagging

- `Support/HeldMunitions.lua` is hand-written data keyed by module and preset name: chambering for every base round (tracers included), pattern for every detachable magazine, patterns a gun accepts beyond its own magazine's, and single-load for every gun loaded round by round. Single-load is not `ShotgunReload.lua`: the M79 and RPC single-load without it.
- A pass at the start of `Firearms.lua` applies it before stamping. INI can't mark another module's presets without redefining them.
- `Round` isn't a MovableObject, so it's reached through `PresetMan:GetAllEntitiesOfGroup("All", "Round")`, which returns non-const entities. Every later read is `IsInGroup` on the const rounds from `NextRound` and `GetPreset`. Magazines and guns are reached as everywhere else, through `FindObjectByUniqueID`.
- Saves don't write groups, but a loaded instance is cloned from its preset, which the pass has already marked, so nothing is lost.
- Base presets and their scripts may still be hand-tuned where data alone can't do it, such as making a gun single-load.
- The first data covers one representative of each case: Old Stock and Ronin 7.62x39 (one chambering across modules, detachable), Old Stock SMG and Pistol (one round, two patterns), the Old Stock and Ronin shotguns (tube, one chambering across modules), the Kar98k, the .357 (moon clip), the M79 and RPC (single-shot). The rest is filled in after.
- Different loads of one chambering (AP vs. ball, slug vs. buckshot) get separate chamberings; the base game has almost none.

### 2. Held rounds

Done.

- A held round has exactly one preset per chambering. It never fires and has no ballistics; it stands in for every logical round of its chambering, so all of them are interchangeable here. Only chamberings some single-load gun fires get one until step 5.
- The base ones are supplied: 12 Gauge Shells (the Model 590's shell box, 20, drop 5), 7.92x57mm Cartridges (the former Kar98k stack), 40x46mm Grenades (the former M79 stack) and Rocket Propelled Chainsaws. Any other is stamped from `Held Shells Stereotype` with the per-round values of the first gun of its chambering.
- A single-load gun accepts any held round whose chambering is its round's. Loading is `ShotgunReload.lua`'s `RoundCount + 1`, or a full magazine of capacity 1; consumption stays one count per reload, and the magazine keeps firing its own logical round.

### 3. Feed patterns

- Most of what this step was for already holds. Guns naming one magazine share its stack, matched by `RepresentingMagazine`, and stacks of one magazine stamped in different modules merge by `StackOf`.
- What remains is the hand-assigned exception of the sharing rule: a detachable stack also fits every gun accepting its magazine's pattern. Stamping still makes one stack per (gun module, magazine).
- The engine loads whatever `GetNextMagazineName()` names, so the gun is given `SetNextMagazineName` to the stack's magazine before the reload, and fires that magazine's round.
- An unbuyable gun is hooked, and its magazines stamped, when a buyable gun accepts its magazine's pattern, so they can be bought for that gun.
- The first data is the Coalition Pistol and Auto Pistol, a gun the base game dropped for being a near clone of the other; mods are where such pairs will mostly come from.

### 4. One stack, many guns

Done, with step 2, which needed it: once a gun's own stack was replaced, its stack had to be the held round.

- A single-load gun's `HeldStack` names its chambering's held round, so free magazines grant rounds.
- `FactionAmmunition.lua` gives a faction each held round once, unlocked with the first gun it sells of that chambering, rather than once per gun.

### 5. Partial and empty magazines

Separate work. Charging a magazine from held rounds depends on it: a magazine can only be charged if partial and empty magazines can be held at all, and today a held magazine stack counts only full magazines.

- A partial magazine doesn't stack with full ones. Partials arise only from a tactical reload, where a partially spent magazine is swapped out early.
- A partial magazine is the last choice for a reload, so a panicked reload doesn't load a magazine with four rounds left.
- Spent magazines go into the holder's inventory as empty held magazines, instead of falling into the world as `Magazine` debris.
- Once charging exists, held rounds are associated with every magazine whose round is in their chambering: the same shells that top off the SPAS 12 load an empty auto shotgun magazine, and carrying one magazine and many rounds is as valid as carrying many full magazines.

### 6. Power cells

Separate work. Scripted recharging; spare cells are magazine stacks.

## Engine limits

- A magazine holds one regular and one tracer round preset. Only `RoundCount` can be set from Lua, not the round. Different loads of one chambering can't share a magazine: topping off with a different load must be refused, or there must be a preset per magazine and load.
- The engine fires the magazine's round, so a magazine moved to another gun of the same pattern fires with its first gun's ballistics.
- A reload swaps the whole magazine and replaces the MO, so handles to it don't survive. The only remedy would be homebrewing MOHandle's identity preservation, and that's out of scope.
- Every `HDFirearm` has a magazine. "No feed device" is an integral magazine of capacity 1, which is fine.

## Open

- **Assignment.** Chambering and pattern for every base round, magazine and gun beyond the first representatives, Coalition's shotguns among them. It's hand work, and partly a balance decision.
- **Charging action.** How held rounds charge an empty magazine; no action decided, waits on step 5.
