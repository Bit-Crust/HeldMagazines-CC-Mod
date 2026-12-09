# Held Munitions — Loads Plan

Goal: a held round always means one specific round, held once in its home module, and a module can supply alternative loads of an existing chambering (incendiary 12 gauge, AP 7.62x39mm) that every gun of that chambering can fire as written. Nothing here is built. What exists is in `STATUS.md`, and this supersedes its lines on held rounds being one preset per chambering and different loads getting separate chamberings.

## Model

- A **load** is what a round semantically is: a chambering plus what the cartridge does (standard, incendiary, AP). It is the unit a held round and a held magazine stack stand for, and what the player buys.
- A **logical round** is a `Round` preset: one load as fired from one gun. FireVel and the rest legitimately depend on the barrel, so one load may have many logical rounds. Rounds are only tagged, never merged.
- A **physical magazine** is a `Magazine` preset: one load in one gun's feed. A magazine holds one regular and one tracer round preset; neither can be set from Lua, nor can any `Round` property (`LuaBindingsEntities.cpp:1121-1133`, all getters). A gun's next magazine can be set (`SetNextMagazineName`), so firing another load means pointing the gun at a magazine that holds it.
- So a held stack stands for a load, and each gun that can fire it needs a physical magazine for it: for a detachable magazine, at least one that the gun's pattern accepts, and ideally one per gun with that gun's logical round; for an integral magazine, one per gun regardless, since the magazine is the gun's own tube or chamber, capacity included. To have one shell fit every gun, you need many shells that each fit one gun.

## Loads

- A round's load is a group `Load: X`, beside `Chambering: Y`. A chambered round with no load is its chambering's **standard load**, named as the chambering, so the existing data and every base round need nothing new.
- One held stack per load, kept in the load's **home module**: the earliest module in load order with a round of that load. 12 gauge, 9x19mm and 7.62x39mm are Base's; 5.56x45mm is Ronin's. A stack supplied elsewhere (BaseMunitions.rte) is copied once into the home module, not into every gun's module.
- Base is module 0, which the buy menu always lists and never prices as foreign (`BuyMenuGUI.cpp:2089`, `SceneObject.cpp:220`), so standard Base loads are visible and natively priced to every faction. A load whose home is another module is foreign elsewhere; two modules sharing a chambering Base lacks should each supply their own loads anyway.
- Today's per-gun-module copies (`Base.rte`, `Coalition.rte` and `Ronin.rte/12 Gauge Shells`) go away. Stacks already merge across modules by `StackOf`, so play is unchanged; only the buy menu and prices change.

## How a gun finds its magazines

- `Firearms.lua` gives every hooked gun one string value per load it can fire, `Load: <stack key>` = the qualified physical magazine to load for it. Clones carry it, saves write it, and `RequireHeldMagazine.lua` reads only this, so the gun's own magazine, pattern-mates and alternative loads are all one lookup. `HeldStack` stays as the gun's default stack, its own magazine's or its standard load's, for the free grant and Void Wanderers; it becomes qualified.
- For each gun and each load, the magazine is chosen in this order:
  1. a magazine tailored to the gun (`ForFirearm` names the gun) whose round has the load;
  2. for its standard load, the gun's own magazine;
  3. for a detachable feed, any magazine of a pattern the gun accepts whose round has the load, which fires that magazine's round as it is;
  4. nothing: the gun can't take that load.
- A held round's stack key is its load; a held magazine stack's is the semantic magazine, its `StackOf` as now, and each physical magazine for it names that key in `HeldAs`.

## Supplying a load

The supplier writes everything; we make that mechanical and tell them what's missing.

- **Contract.** On a held stack: `RepresentingLoad`, replacing `RepresentingChambering`. On a logical round: the groups `Chambering: Y` and `Load: X`. On a physical magazine: `ForFirearm` when tailored, and `HeldAs` when it belongs to a held magazine stack. All are custom values and groups, inert without us.
- **Each magazine is a short `CopyOf`.** A tailored magazine copies the gun's own magazine, which brings its sprite, capacity and pattern, and replaces only its rounds and adds `ForFirearm`. A tailored round copies the special round and changes only what depends on the gun. `SUPPORT.md` gets a template for both.
- **Gap report.** At load, for every supplied load, the console lists each gun of its chambering that can't take it (step 4 above), with the magazine the supplier would copy for it. The supplier writes those and reloads until the list is empty, or accepts the gaps.

## Example: a supplier module

It adds incendiary 12 gauge shells, AP 7.62x39mm, and an AP magazine for the AK platform, all buyable. It touches no other module's presets.

- **Incendiary 12 gauge.** A held stack with `RepresentingLoad = Incendiary 12 gauge`. One round copying `Browncoats.rte/Round Browncoat SG-10` with the groups `Chambering: 12 gauge` and `Load: Incendiary 12 gauge`, plus optional per-gun copies of it. One magazine per single-load 12 gauge gun, each copying that gun's magazine with `ForFirearm` set: Base Shotgun, Old Stock Shotgun, Coalition Shotgun, Ronin SPAS 12, Model 590. Coalition's Auto Shotgun and Ronin's Double-Barrel Shotgun take detachable magazines, so a held shell fits neither; an incendiary magazine stack for them is a separate item.
- **AP 7.62x39mm and the AP AK magazine.** One round with `Load: AP 7.62x39mm`. One magazine copying `Ronin.rte/Magazine Ronin AK-47`, pattern `AK`, with the AP round, as a held magazine stack. Every gun accepting `AK` fires it with that round's ballistics; a gun that should fire it differently gets a magazine tailored to it.
- A held AP round fits no base gun, since no base gun single-loads 7.62x39mm. Until magazines can be charged from rounds (`STATUS.md`, Open), the AP load is sold as the magazine only.

## Switching loads

- A detachable gun swaps whole magazines, so changing loads is just a reload; the ejected partial magazine is the existing open problem.
- A single-load gun can't mix loads. `ShotgunReload.lua` reloads once per shell, and each reload loads a fresh clone of the next magazine and restores `RoundCount`, so changing the next magazine in a partly full tube retypes every shell in it. A single-load gun keeps its current load while any is carried and changes only once the tube is empty, or once the rounds in it are returned to the inventory as held rounds of their load.
- A gun keeps loading what it last loaded while it can, as now. Choosing a load by hand (pie slice) is open.

## Rejected

- **One physical magazine per semantic magazine, retyped at fire time.** A gun's `Magazine` can be set from Lua, so a script could replace it with the tailored magazine, keeping `RoundCount`, before every shot. This works for anything under 3600 RPM, and nothing faster needs it, but it needs the tailored magazines anyway, so it saves the supplier nothing.
- **One default logical round per load for every gun.** Allowed: a supplier may write one round and let every gun fire it. It isn't the target, because FireVel belongs to the barrel.

## Steps

1. **Loads and home modules.** Add the `Load` group with the standard default, one held stack per load in its home module, and drop the per-gun-module copies. `RepresentingChambering` stays readable as the standard load of that chambering. A save holding a dropped copy loses that item, which is accepted before release.
2. **Gun-side load map.** `Load: <key>` values on guns. Rewrite `RequireHeldMagazine.lua`'s matching to use them, and qualify `HeldStack` in it and in `FactionAmmunition.lua`. Stamping keys by load and home module too.
3. **Supplied loads.** Add `ForFirearm` and `HeldAs`, the gap report, and the templates in `SUPPORT.md`.
4. **Example module.** Build the module above as a test module outside `BaseMunitions.rte`, with placeholder sprites.
5. **Load switching.** For single loaders: hold the current load until the tube is empty or unloaded.

## Open

- **Tagging another module's rounds and magazines.** `ForFirearm` and `HeldAs` on a supplier's own presets need nothing new. A load for another module's rounds would go in `Support/HeldMunitions.lua` as a `loads` table beside `chamberings`.
- **Load names.** Loads and chamberings are unqualified names, so two suppliers both calling theirs `AP 7.62x39mm` are one load: their stacks merge and either's magazines serve both. Whether that is desired or needs qualifying is undecided.
- **Generated magazines.** `Firearms.lua`'s first run happens before `UserScenes.rte` reads its folder, so INI written then could load in the same launch, and tailored magazines could be generated instead of hand-written. Untested, and it only sees modules loaded before ours.
