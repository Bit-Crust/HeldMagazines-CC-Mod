# Held Munitions — Loads Plan

Goal: a held round always means one specific round, held once in its home module, and a module can supply alternative loads of an existing chambering (incendiary 12 gauge, AP 7.62x39mm) that every gun of that chambering can fire as written. Progress is under Steps; what is built is in `STATUS.md`, which this plan supersedes wherever they differ.

## Model

- A **load** is what a round semantically is: a chambering plus what the cartridge does (standard, incendiary, AP). It is the unit a held round and a held magazine stack stand for, and what the player buys.
- A **logical round** is a `Round` preset: one load as fired from one gun. FireVel and the rest legitimately depend on the barrel, so one load may have many logical rounds. Rounds are only tagged, never merged.
- A **physical magazine** is a `Magazine` preset: one load in one gun's feed. A magazine holds one regular and one tracer round preset; neither can be set from Lua, nor can any `Round` property (`LuaBindingsEntities.cpp:1121-1133`, all getters). A gun's next magazine can be set (`SetNextMagazineName`), so firing another load means pointing the gun at a magazine that holds it.
- So a held stack stands for a load, and each gun that can fire it needs a physical magazine for it: for a detachable magazine, at least one that the gun's pattern accepts, and ideally one per gun with that gun's logical round; for an integral magazine, one per gun regardless, since the magazine is the gun's own tube or chamber, capacity included. To have one shell fit every gun, you need many shells that each fit one gun. Step 7 would remove this need, by rewriting the round preset itself at fire time.

## Loads

Supply belongs to a belligerent; fit belongs to the pattern. Every munition is made by one faction and listed only by it. A shared feed pattern means a captured magazine fits, not that two factions share a supply. A faction whose guns should have a load supplies its own.

- A round's load is a group `Load: X`, beside `Chambering: Y`. A chambered round with no load is its chambering's **standard load**, named as the chambering, so the existing data and every base round need nothing new.
- One held stack per load, kept in the load's **home module**: the earliest module in load order with a round of that load. 12 gauge, 9x19mm and 7.62x39mm are Base's; 5.56x45mm is Ronin's. A stack supplied elsewhere (BaseMunitions.rte) is copied once into the home module, not into every gun's module.
- A held magazine stack is kept in its magazine's module, the one its qualified `RepresentingMagazine` names, and copied there the same way when supplied elsewhere. This holds for stamped stacks too, whatever the gun's module: a mod's gun using another module's magazine gets that module's stack, foreign to it unless that module is native (UniTec's sub-faction modules all use `UniTec.rte` magazines), and a mod's gun using a Base magazine adds its stamped stack to Base, visible everywhere. Decided, and intended.
- No two modules hold visible copies of one preset. A load or magazine is listed only in its home module.
- Base is module 0, which the buy menu always lists and never prices as foreign (`BuyMenuGUI.cpp:2089`, `SceneObject.cpp:220`), so standard Base loads are visible and natively priced to every faction. A load whose home is another module is foreign elsewhere, and unlisted there while foreign items are hidden; that is intended. A faction supplies the loads its own guns fire, even several within one chambering: Ronin might ship birdshot, buckshot and slugs in 12 gauge, while Base ships only standard buckshot, and each gun's own round says which it fires by default. A faction's gun whose round names no load fires the chambering's standard load, wherever that is kept.
- Today's per-gun-module copies (`Base.rte`, `Coalition.rte` and `Ronin.rte/12 Gauge Shells`) go away. Stacks already merge across modules by `StackOf`, so play is unchanged; only the buy menu and prices change.

## Working copies

`AddPreset` sets the module of the preset it's given to the module it adds a copy to (`DataModule.cpp:310`), and Lua can't set a module back. So a preset is never itself added to another module:

1. It is added to its own module again as `<name> (working copy)`, with overwrite, which moves nothing and remakes the copy from it if a previous add made one.
2. The copy is renamed and changed as the add needs, and added to the other module; the copy's module moves, the preset's never does.
3. The copy takes its working name again, joins the group `WorkingCopy`, which every scan skips, and is hidden as a supplied stack is.

This is `addCopy` in `Firearms.lua`, used for copying supplied stacks into home modules and for stamping, which changes the stereotype's working copy and never the stereotype. It replaces restoring the source from a backup written over it: an overwrite clone deletes the target's attachables outright (`MOSRotating.cpp:536-553`), so restoring a stereotype would delete the attachment stamping still holds. Step 7 makes its hidden copies the same way (below).

## How a gun finds its magazines

- Values follow `STATUS.md`'s conventions: a preset's yes-or-no facts are groups, its other facts StringValues (several values in one, comma-separated), read from the preset and never from an instance; NumberValues on an instance are only its own state.
- `Firearms.lua` gives every hooked gun two kinds of string value, one per stack it can take, each naming the qualified physical magazine to load for it:
  - `Load: <load>`, on a single-load gun, for a held round of that load;
  - `Magazine: <key>`, on any hooked gun, for a held magazine stack of that key: the semantic magazine, its `StackOf` as now. Each physical magazine for a held magazine stack names that key in `HeldAs`.
- These are derived, not part of the supplier contract, so every run rewrites them; runs only add modules, so a key is overwritten by a better match but never left stale. Each magazine preset likewise gets `Load`, its round's load, so the runtime never reads groups.
- `RequireHeldMagazine.lua` reads these from the gun's preset, not from the gun itself: saves write custom values in full, so a gun saved under another mod list would keep a stale map. The gun's own magazine, pattern-mates and alternative loads are then all one lookup. `HeldStack` stays as the gun's default stack, its own magazine's or its own round's load's, for the free grant and Void Wanderers; it becomes qualified.
- For a `Load:` value, the magazine is, in this order:
  1. a magazine tailored to the gun (`ForFirearm` names the gun) whose round has the load;
  2. for its own round's load, which need not be the standard one, the gun's own magazine;
  3. nothing: the gun can't take that load.
- For a `Magazine:` value:
  1. a magazine tailored to the gun with that `HeldAs`;
  2. the gun's own magazine, for its own stack's key;
  3. a magazine with that `HeldAs` of a pattern the gun accepts, the first in load order, which fires that magazine's round as it is;
  4. nothing: the gun can't take that stack.
- A magazine without `HeldAs` has the key of the stack representing it, so before suppliers write `HeldAs` the map holds the gun's own magazine and those of its accepted patterns, as matching does today. That default is kept in the run's own table, not stamped as `HeldAs`: a stamped value couldn't be told from a given one on the next run.
- Of the stacks the gun can take, a reload draws from the first in inventory order, front first, so the player chooses by arranging the inventory: a special load in front of the standard one is used before it. The munitions menu (below) chooses without rearranging.
- A gun is re-pointed only when the stack drawn doesn't fit its current next magazine: the next magazine is the one its map names, or, for a held round, one whose `Load` is the round's. Some guns' own scripts set their next magazine from the pie menu (the Magmaul, the Coalition Missile Launcher, the RPG-7), and re-pointing on every reload would undo that choice until the munitions menu replaces those slices.

## Supplying a load

The supplier writes everything; we make that mechanical and tell them what's missing.

- **Contract.** On a held stack: `RepresentingLoad`, replacing `RepresentingChambering`. On a logical round: the groups `Chambering: Y` and `Load: X`. On a physical magazine: `ForFirearm` when tailored, and `HeldAs` when it belongs to a held magazine stack. All are custom values and groups, inert without us.
- **Each magazine is a short `CopyOf`.** A tailored magazine copies the gun's own magazine, which brings its sprite, capacity and pattern, and replaces only its rounds and adds `ForFirearm`. A tailored round copies the special round and changes only what depends on the gun. `SUPPORT.md` gets a template for both.
- **Gap report.** At load, for every supplied load, the console lists each gun of its chambering that can't take it (nothing found above), with the magazine the supplier would copy for it. The supplier writes those and reloads until the list is empty, or accepts the gaps.

## Example: a supplier module

It adds incendiary 12 gauge shells, AP 7.62x39mm, and an AP magazine for the AK platform, all buyable. It touches no other module's presets.

- **Incendiary 12 gauge.** A held stack with `RepresentingLoad = Incendiary 12 gauge`. One round copying `Browncoats.rte/Round Browncoat SG-10` with the groups `Chambering: 12 gauge` and `Load: Incendiary 12 gauge`, plus optional per-gun copies of it. Before step 7, one magazine per single-load 12 gauge gun, each copying that gun's magazine with `ForFirearm` set: Base Shotgun, Old Stock Shotgun, Coalition Shotgun, Ronin SPAS 12, Model 590; since, one magazine holding the round. Coalition's Auto Shotgun and Ronin's Double-Barrel Shotgun take detachable magazines, so a held shell fits neither; an incendiary magazine stack for them is a separate item.
- **AP 7.62x39mm and the AP AK magazine.** One round with `Load: AP 7.62x39mm`. One magazine copying `Ronin.rte/Magazine Ronin AK-47`, pattern `AK`, with the AP round, as a held magazine stack. Every gun accepting `AK` fires it with that round's ballistics; a gun that should fire it differently gets a magazine tailored to it.
- A held AP round fits no base gun, since no base gun single-loads 7.62x39mm. Until magazines can be charged from rounds (`STATUS.md`, Open), the AP load is sold as the magazine only.

## Switching loads

- A detachable gun swaps whole magazines, so changing loads is just a reload; the ejected partial magazine is the existing open problem.
- A single-load gun can't mix loads. `ShotgunReload.lua` reloads once per shell, and each reload loads a fresh clone of the next magazine and restores `RoundCount`, so changing the next magazine in a partly full tube retypes every shell in it. A single-load gun keeps its current load while any is carried and changes only once the tube is empty. Once a reload starts, `ShotgunReload.lua` loads a shell every 75 ms until the tube is full or the gun fires, so with the current load gone and shells left in the tube, the gun stays unreloadable until the tube is empty; otherwise the next shell of another load would retype the rest. Unloading a tube into the inventory as held rounds would also allow a switch, but no step builds it.
- A reload removes the magazine before scripts see it (`HDFirearm.cpp:590-603`), so the script counts the tube itself: the last `RoundCount` seen, less `RoundsFired`, which a script sees from the frame before. The tube's load is the `Load` of the loaded magazine's preset.
- Which load comes next is the first the gun can take in inventory order, unless chosen in the munitions menu.

## Munitions menu

The full inventory menu is unwieldy in combat, so a held gun gets a munitions slice in the pie menu, a sub-menu listing what it can load.

- **Contents.** One slice per stack the gun can take, in inventory order, from its `Load:` and `Magazine:` maps, so a gun taking both cartridges and moon clips lists both. Picking one sets the stack the next reload draws from. The engine's own reload slice sits inside it too and reloads by the inventory-order rule, so a plain menu reload is the munitions slice and then reload, while choosing a load is one flick in the same sub-menu.
- **Why it works.** A sub-menu's activated slice is reported as the whole menu's command (`PieMenu.cpp:304`), so a `Reload` slice inside a sub-menu still reloads. `SubPieMenu` is settable from Lua, and slices can be created from presets and added or removed while the menu opens; the Coalition Grenade Launcher and the Constructor already open sub-menus.
- **Reload doubles as pickup.** `AHuman::WhilePieMenuOpenListener` turns every top-level `Reload` slice into `Pickup` while an item is in reach (`AHuman.cpp:2785-2789`), so the munitions slice is its own untyped slice carrying the sub-menu. The top-level engine slice stays as it is: the `AHuman` re-enables it, and listeners run in no fixed order, so a gun can't disable it after.
- **Icons.** `PieSlice` has no Lua setter for `Icon`, so icons come from INI presets. A stack's slice gets a generic icon with the stack's name as its `Description`, the hover label; a supplied stack may name a slice preset of its own with a real icon, an optional value in the contract.
- **Base selectors.** The Magmaul chooses between fuel and fire from its pie menu: loads, chosen by hand. Its script is replaced with one without the slices, and fire becomes a load chosen in the munitions menu. The RPG-7's slice loads a carried Shovel, not a load, and is kept; the Coalition Missile Launcher's functions are attached to no slice.
- **Single loaders.** Before step 7 a choice only queues a switch, held as step 5 holds it. With step 7, a choice sets the load of the next shell into the tube.
- **The AI** never opens the pie menu and keeps the inventory-order rule.
- **Charging a dry magazine** from held rounds, an auto shotgun's for instance, waits on partial and empty magazines (`STATUS.md`, Open). A stamped stack's attachment is a real `Magazine` copy with a settable `RoundCount`; a supplied stack's is a plain `Attachable`.

## Rejected

- **One default logical round per load for every gun.** Allowed: a supplier may write one round and let every gun fire it. It isn't the target, because FireVel belongs to the barrel.
- **Copies of a stack in every module that sells it.** Visibility to a faction comes from that faction supplying its own loads, not from duplicating another's.

## Steps

Each step is checked by launching the game and having a throwaway script, read by `UserScenes.rte` after ours, print what the presets ended up with. It must reach presets as nonconst through `MovableMan:FindObjectByUniqueID` before calling anything but getters, and pass `GetPreset` all three arguments.

0. **Done.** Value conventions: the yes-or-no values became groups, and a gun's accepted patterns one `FeedPattern` list read from its preset. Working copies (above).
1. **Done.** Loads and home modules: the `Load` group with the standard default, one held stack per load in its home module, one magazine stack in its magazine's module, per-gun-module copies dropped, `HeldStack` qualified everywhere, `RepresentingChambering` read as the standard load. A save holding a dropped copy fails to load, which is accepted before release.
2. **Done.** Gun-side maps: `Load:` and `Magazine:` values on guns and `Load` on magazines, read from the preset. `RequireHeldMagazine.lua`'s matching uses them, drawing in inventory order. `ForFirearm` and `HeldAs` are already read. Step 5 landed with it: without the hold, drawing in inventory order would retype a partly full tube.
3. **Done.** Supplied loads: the gap report, `ForFirearm`, `HeldAs` and the templates in `SUPPORT.md`, and adopting a supplied stack no gun has as its own, in its home module, which the plan had missed: before, only a gun's own stack was adopted.
4. **Done.** Example module: `ExampleMunitions.rte`, the module above, with placeholder sprites. Its AP round only differs by name.
5. **Done.** Load switching, landed with step 2: a single loader holds its current load until the tube is empty. Tested with step 4's incendiary shells.
6. **Done.** Munitions menu: the sub-menu, `MunitionsSlice`, the Magmaul's loads, and foreign magazines for the RPG-7's shovel. Kept from the gun's `Update`, as a gun's `WhilePieMenuOpen` listener isn't registered unless its scripts loaded before it was attached.
7. **Done.** Retyping rounds at fire time, as below, with what a gun fires of a load found through magazines (`STATUS.md`), and only contested round presets written. Survived 420 shots from ten guns sharing contested rounds, with reloads between, in one launch; unhooked guns firing a contested round remain the open hazard.

## Retyping rounds at fire time

Just before a gun fires, its script copies the gun's tailored round for its loaded load over the round preset its magazine points to. Every gun then fires the right round from one shared magazine.

- **Why it works.** A held gun's synchronous script `Update` runs inside the gun's own `Update`, just before the gun pops rounds: `HDFirearm::Update` → `HeldDevice::Update` → `Attachable::Update`, which runs the scripts (`Attachable.cpp:403`), and rounds are popped afterwards (`HDFirearm.cpp:727`). Guns update one at a time, after the threaded script phase (`MovableMan.cpp:1329-1395`). `PopNextRound` fires a clone of the round preset, so each gun fires a snapshot of the preset as of its own script. The writes must stay in the synchronous `Update`; `ShotgunReload.lua` runs in `ThreadedUpdate`, which is no place for them.
- **How.** No `Round` property is settable from Lua, but `PresetMan:AddPreset(round, moduleID, true, "Same")` clones an original preset over the one of its class and name in that module, in place, so magazines pointing to it still do (`DataModule::AddEntityPreset`). A source round is an original preset, reached as nonconst through `GetAllEntitiesOfGroup`. It is renamed to the target's name for the call and back afterwards; `PresetName` is settable from Lua without touching original-preset status (`Entity.h:254`). A magazine's tracer round is written the same way as its regular round.
- **Backups.** At load, every round preset that can be written over gets a hidden copy in its own module, which is what writes back its standard round; once another gun has written over it, the original is otherwise gone. Every tailored round gets a hidden copy in the module of each round it is written over, made through a working copy as above, and that copy is the source at fire time. A source already in the target's module moves nothing, so no write changes any preset's module. Every scan for rounds skips these copies by their group, and a `Round` has no attachables, so overwriting deletes nothing.
- **Every hooked gun writes.** The preset is shared by every magazine of that round, so every hooked gun firing it writes its own round each time, including writing the standard round back. Writing only when about to fire (activated, a round loaded) keeps it to one clone per firing gun per frame.
- **What it removes.**
  - Tailored magazines. A semantic magazine is one physical magazine.
  - A single-load gun's alternative magazines entirely: its own tube fires whatever it writes into the tube's round.
  - Mixed tubes. A gun keeps the sequence of loads in its tube as a value on itself, since `ShotgunReload.lua` replaces the magazine on every shell, and each shot writes the next one's round.
  
  Tailored rounds remain, one per gun and load, or one default per load.
- **The 3600 RPM limit.** One write per gun per frame. At 60 updates a second, a gun popping several rounds in one frame fires them all as one load. That only matters for a mixed tube, and nothing that fast has one.
- **Hazards to test.**
  - `Clone` destroys the target, which clears its groups, and recreates it from the source, so the overwritten preset has exactly the source's groups. A script reading `Load:` from the shared preset sees the last writer's load; `Chambering:` reads hold as long as every source keeps it.
  - Anything that reads the preset outside the firing gun's update sees the last gun's write: an unhooked gun or turret firing the same round, a magazine's `NextRound` in Lua, and AI aim. A magazine caches its AI aim velocity from its round when created (`Magazine.cpp:38-54`), and `GetAIFireVel` caches from the magazine once (`HDFirearm.cpp:443-447`).
  - Presets aren't saved. Writes live in memory only and are redone at every shot, and `ReloadEntityPreset` restores the file's version.
  - The cost of one `Round` clone per firing gun per frame.

## Open

- **Tagging another module's rounds and magazines.** `loads` and `tailoredMagazines` in `Support/HeldMunitions.lua` cover a round's load and a magazine's `ForFirearm`; a magazine's `HeldAs` on another module's preset has no key yet.
- **Load names.** Loads and chamberings are unqualified names, so two suppliers both calling theirs `AP 7.62x39mm` are one load: their stacks merge and either's magazines serve both. Whether that is desired or needs qualifying is undecided.
- **Generated magazines.** `Firearms.lua`'s first run happens before `UserScenes.rte` reads its folder, so INI written then could load in the same launch, and tailored magazines could be generated instead of hand-written. Untested, and it only sees modules loaded before ours.
