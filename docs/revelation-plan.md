# The Revelation plan

Goal: a game mode for players who want something they can't get anywhere else. Up to 64 players fight a micro campaign of
six battles, in the sky and on the ground, around ten flying hives that carry a million soldiers each.

Written 2026-12-28. Built so far: the mega map in grey, without troops or
pathfinding (step 4, `src/server/MegaMap.luau`), and on it ten hiveliners that move up with the fronts and drop Elder Shellrazers
(parts of steps 1, 7 and 8, `src/client/Hiveliners.client.luau`). They are scenery so far: nobody can board, fly or sink one.
The mode itself is on the main menu with its war room, cards, roles and timers (the council half of step 6, `src/server/Revelation.luau`);
in an assault both armies are the game's own soldiers, near and far (`src/server/MegaArmy.luau`): divisions of 10,000 by the chosen cards, who come down the ramps of their landed hives and march to their fronts round every fort and cover block (`Nav.wide`), and the generals'
orders move them (`src/shared/March.luau`, `src/shared/Orders.luau`). They fight as in a grand Clash until one side is gone or the
assault ends. Ground heroes start at the foot of their landed hive with their creeps, and can take command of a block (hold **G**).
Over each front 10,000 dragonflies or more fight between the hives (`src/shared/SkyArmy.luau`): numbers drawn as photos far off, the game's real dragonflies near a hero in the air (`src/server/AirFight.luau`, at most 80 a side at once), and fort flak hits both, and ability 6 calls a transport (`src/server/Transport.luau`).
Each front's live sector has three capture points, and holding all three breaks it (`src/shared/Points.luau`, `src/server/Capture.luau`):
only heroes take a point, the troops left in the files that face it lend strength. All twelve sectors broken wins it for the attackers, five assaults survived for the
defenders; the Huge fort and the hive come later. With PVP on, AI heroes fill
both sides and heroes can hurt each other (`src/server/Rivals.luau`). Heroes and soldiers hurt each other as anywhere, PVP or not. While an assault is on, the mega map is the ground the battle code stands on, so a server holds a Revelation or another battle, never both. Limits: soldiers shoot through cover and forts, a division far from every hero is drawn as rows that can cut across a cover block, only a hero's creeps can enter a medium fort and nobody a large or huge one on foot in ranks, no piles of the dead rise up there, troops at a capture point count where their orders have them, and Shellrazers dropped from hives aren't real ones.

**How to read this:** each section lists what is **decided** (by the designer) and what is **suggested** (first guesses,
free to change). Section 13 lists the questions still open.

## 1. The match

**Decided**

- Two sides, 5 hiveliners each, usually 2 on the ground and 3 in the air. Each hiveliner carries 1,000,000 soldiers.
- It plays like Operations in Battlefield 1: one side attacks sector by sector, the other defends.
- Each assault is 1,000,000 soldiers, about 300,000 on each of three fronts. Each front is 4 sectors deep.
- A failed assault costs the attackers soldiers only, never a hiveliner.
- The whole match is one mega map, not a map for each battle.
- Breaking the Huge fort is the penultimate battle. The last is fought inside the hive, to kill the queen.

**Suggested**

- Up to five assaults to break the four sectors, then the hive. Breaking through early leaves more tries at the queen.
- Inside a sector, 2 or 3 points change hands freely. Once the attackers hold them all at once, the sector is lost for good.
- Each front advances on its own, but never more than one sector ahead of the others.
- An assault lasts 10 minutes and the war council 2, as Clash's day and night do: about 72 minutes for six battles.
- Survivors go back aboard. The dead are gone, and a sunk hiveliner takes everyone still aboard with it. A side starts
  with 5,000,000 soldiers, so five assaults lost to the last soldier end the war.
- The attackers win by killing the queen. The defenders win when the assaults or the attackers' soldiers run out.
- The land's owner defends and the world map's attacker attacks, as in the other modes.

## 2. The hiveliner

**Decided**

- A huge round zeppelin turned into a mobile hive, pioneered by the bee kingdom. Its inside is a hollow city.
- The inside is a battlefield on a ring: a grid that switches between dense cities and open fields, wide enough for six Elder
  Shellrazers end to end.
- The Shellrazers stand on the bottom level. They are armed and stomp anyone who comes close, but they are vulnerable there.
- Boarders sink it by reaching its helium tanks and setting off a nuclear bomb. Everyone aboard dies.
- A crashed hull joins the battlefield below as terrain.
- It can ram any fort to destroy it. Ramming kills everyone aboard, so an empty one is the likely rammer and the
  defenders have to stay vigilant.
- It has three kinds of guns: 70% of its guns are Capital guns that shoot at other hives, the rest are Broadsides, and all of its CIWS
  shoot down Capital shells from enemy hives, which blow up in the air (built 2026-12-28, no damage yet).
- Shellrazers can be dropped from it. The doors stay open while it drops them, and boarders can fly in that way.

**Suggested**

| | Value | Why |
|---|---|---|
| Ring width | 1,620 studs | the user picked 75% of the first size on 2026-12-28; six Elders of 360 studs still park in the hold |
| Ring diameter | 1,620 studs | the proportions of the reference picture |
| Rings | 3, so 4,860 studs long | the picture shows three sections |
| Floor | 8.2 million square studs a ring, 24.7 million in all | the inside wall, unrolled |
| Room for the garrison | 1,000,000 soldiers need 25 million square studs, all of it | 25 square studs each at today's `Field.spacing` of 5; they have to stand closer, or fewer be aboard at once |

- One helium tank to a ring. Losing one makes the ship sag and slow down; losing all three brings it down. Damage carries over
  to the next battle.
- Both ends are open, so fighters can fly down the barrel between a million soldiers.
- Bugs climb, so the city wraps the whole way round. Shellrazers can't, which is why they stand at the bottom.
- When the last tank goes, the captain has about 60 seconds to steer where it falls.
- A ram is announced: engines flare, a siren sounds, and it takes 90 seconds to arrive. One ram destroys a Huge fort. The
  sector still has to be taken on foot.
- A dropped Elder tucks into its shell, falls like a meteor, crushes what is under it, then stands up firing. The doors
  stay open for 20 seconds. One killed in the hold can't be dropped.
- A hiveliner sunk over its own side's fort falls on that fort.

## 3. The six roles

**Decided**

| Role | Job |
|---|---|
| Captain | Drives an airship, the hiveliner being the biggest: screens for fighters and capital ships, or holds the line for boarding craft |
| Fighter | Dogfights for the sky and clears the way for boarders |
| Boarder | The most important role: lands, reaches the helium tank, plants the bomb and sets it off |
| Hiveliner defender | Holds their own hive against boarders |
| Ground hero | Fights the land battle |
| Dropship lander | Picks up allies who call for a dropship (section 4) |

- Plan for all 64 players wanting to fight on the ground. Most will.

**Suggested**

- AI flies and defends whatever players don't, so the sky war runs with nobody in it.
- Roles aren't locked. Players change at each respawn, and a ground hero can take a craft up, raid for five minutes and
  jump back down.
- The bomb: one boarder carries it, slowed and unable to fly, and drops it on death. Planted, it has a 90 second timer that
  defenders can stop.
- Defenders guard the fleet, not one ship: an alarm sounds when a hive is boarded, and they can redeploy to any friendly
  hive. Between raids they man the hull guns. They choose which districts the garrison holds.
- Each front shows how many players it has, and the emptiest one respawns faster. AI heroes fill thin fronts.

## 4. Ability 6: call in dropship

**Decided.** This exists in Revelation only, in no other mode.

- A player too far from the action calls it to reposition. It can be called even under fire.
- The dropship is a unit and can be destroyed, so a badly chosen moment is punished.
- The lander sits in a ship inside a hiveliner. When an ally calls, the bay opens and the ship drops face first toward the battle.
- The pilot gets a beacon, a timer and the name of the player to pick up.
- After the pickup they bring that player back to the hiveliner, or the passenger names a new position, once.
- Players can turn off player pickups in settings. If every allied player in the match has, nobody can pick the lander role.

**Built 2026-12-31, not yet tried in Studio:** the call (6, down on the D-pad, or its slot on a touch screen), flown by an AI pilot from the side's nearest hive. It waits 20 seconds within
45 studs of you, takes you and your creeps within 400 studs back to the landed hive, or where you right-click (hold, on a touch screen) on the map (**M**), once, but not in a
fort's reach. 600 studs a second, 90 seconds between calls, 1,500 health; shot down, you die with it. All those numbers are guesses. Still owed: the lander's role, the setting, shooting from the door, supplies.

**Suggested**

- With no lander free, or player pickups turned off, an AI pilot flies the call, slower and worse at dodging.
- The ship hovers about 3 seconds for a pickup, and the passenger can shoot from the door.
- If it is shot down, both die. Pilots score for the delivery, not only the pickup.
- Between calls, landers drop supplies.
- 90 second cooldown. Keys 1 to 5 are taken and 6 is free; it still needs a gamepad and a touch button.

## 5. The Supreme General and the war council

**Decided**

- Each side has a player as its Supreme General: the highest ranked one who wasn't general in their last match.
- A dev command overrides that, or picks a player.
- Later, when players make their own factions in The Ruin and two of them play a Revelation, the limit is gone.
- Before each assault both generals get 12 cards, each a split of the troops over the three fronts. The general discards 6
  and the team votes on the other 6.
- Players have 2 minutes to vote, talk, and change equipment, weapons and creeps. Once all of both sides are ready, the assault starts at once.
- The attackers' war room is on their flagship hiveliner, and moves to another if that one is destroyed. The defenders'
  is in their Huge fort, and moves to a surviving Large fort if that falls.
- Landed hiveliners lie across the map. Creeps and lobby beasts pour out of both ends to their battlefields, in the card's numbers.
- Under the Supreme General are a Left Wing, a Centre and a Right Wing General: volunteers, first come first served. The Supreme
  General can dismiss one and appoint another, up to 2 times.
- They place orders that steer the AI general, one every 6 seconds: capture this point, hold here, let them break through, encircle,
  hide here, attack here, encircle and bombard (long range only, melee guards the shooters), form up for a push to there (with a
  time), bomb, artillery strike, deep strike. Players who follow them earn extra Coin and XP.

**Suggested**

- The Supreme General can order any wing. The AI general keeps 30% of a wing in line; an order stands 3 minutes, four to a wing.
- 25 Coin and 5 Prestige for each 20 seconds of following, five times an order at most; whoever gave it isn't paid for it. Strikes
  are "followed" aboard a landed hiveliner, where the guns are loaded.

| Cards | Split, in thousands | Reserve |
|---|---|---|
| Even (1) | 300 / 300 / 300 | 100 |
| Main push (3, one per front) | 500 on one, 200 on the others | 100 |
| Two fists (3) | 400 / 400 / 100 | 100 |
| All in (3) | 700 on one, 100 on the others | 100 |
| Hold back (1) | 200 / 200 / 200 | 400 |
| Everything (1) | 400 / 300 / 300 | 0 |

- The general sends the reserve to any front during the assault.
- Neither side sees the other's card before the assault begins.
- After 30 idle seconds six cards are discarded at random. The general breaks a tied vote.

## 6. Fortifications

**Decided**

| Sector | What stands there |
|---|---|
| 1 | Mostly empty, maybe an outpost or two |
| 2 | Some turrets and outposts, maybe a Medium fort |
| 3 | Three Medium forts for certain, and a Large fort somewhere |
| 4 | Three Large forts, and a Huge fort somewhere |

| Size | Model |
|---|---|
| Light | the outpost, in the game |
| Medium | the Onslaught fortress inside its perimeter walls, 464 studs square; both stand on the mega map, and their 38 guns fire like the bigger forts' (`MediumGuns.luau`) |
| Large | a draft from the designer's reference, on a star fortress base (their pick), `tools/build-large-fort.py`; `tools/export-large-fort.py` fuses it into 40 meshes, uploaded and on the mega map since 2026-12-30; not yet seen in Studio; its 107 guns turn and fire like the Huge one's |
| Huge | the "mega fort": a draft from the designer's four references, `tools/build-huge-fort.py`, pictures in `assets/models/huge-fort`; look not yet approved; thirteen halls joined by ramps, hallways and stairwells, the great tower's cut into 18 floors with four working elevators (`src/client/Elevator.client.luau`; the supreme general's floor has stairs only), all furnished with cover, a double vault door, all walked by `tools/test-huge-fort.mjs`; fused by `tools/export-large-fort.py -- parts huge`; on the mega map since 2026-12-30 (`/mega huge`), not yet seen in Studio; its bridges are scenery; its guns turn and shell whatever the other side has in reach: troops, war beasts, heroes, hiveliners and captured forts (`FortGuns.luau`, `/mega fire` to see them); a fort whose sector falls shoots for the attackers; their meshes, and the smoothed ant statues, were uploaded the same day |

**Suggested**

- One Medium and one Large fort to each front, with the extra one on a front picked at random. Attackers have to scout for it.

## 7. The map

**Decided**

- One mega map for the whole match, so every wreck stays where it fell to the end. Splitting it into three maps in a row, as
  Operations does, was considered and turned down.
- It is scaled up to fit the hiveliners, not the other way round.

**Suggested:** about twice the biggest Clash map each way, four times its area.

| | Clash's biggest | Revelation |
|---|---|---|
| Width x depth, studs | 15,360 x 12,800 | 60,000 x 52,000 |
| One front's width | 5,120 | 20,000 |
| One sector's depth | 3,200 (if cut in four) | 13,000 |

- A whole hull (4,860 x 1,620) then covers about a thirtieth of one front's sector.
- At a walking speed of 16 studs a second a sector takes nearly 14 minutes to cross, so troops and players have to arrive near
  the fighting: by hiveliner, dropped Shellrazer or dropship.
- Only the live sectors are built in full: their paths, cover and small detail. The rest is ground, hills and far shapes until
  the front gets there, so the server and a phone never hold all of it at once. A sector is made ready before its front opens.
- The hive lies under the Huge fort, on the same map, and opens when the fort falls.

## 8. The last battle: the hive

**Decided:** it is fought inside the hive, and the attackers have to kill the queen.

**Suggested**

- The three fronts become three tunnels that meet at her chamber, and the cards split troops between them.
- It reuses the hiveliner's city pieces, dug into the earth, and is fought on floors, walls and ceilings.
- There is no sky, so everybody ends up in one place. The defenders' war room is her chamber.
- Rodents have no queen and need their own version, such as a king.

## 9. What the game already has

| Need | What is there |
|---|---|
| Three armies a side with day and night phases | `src/server/Clash.luau`, `Config.Clash` |
| Huge armies as blocks and numbers | `src/server/Blocks.luau`, [the band plan](band-plan.md) |
| A player's creeps as blocks | `src/server/Wing.luau` (since 2026-12-28, not yet tried in Studio) |
| Walking on walls and ceilings | `src/server/Routes.luau`, [the mobility plan](mobility-plan.md) |
| Elder Shellrazers with guns | `src/shared/Shellrazer.luau`, `src/server/WarTurtle.luau` |
| Light and Medium forts | `src/server/Structures.luau` |
| Plain dropships | `src/client/DropShip.luau`: made of plain parts, they need real models |
| AI heroes | `src/server/Rivals.luau` |
| Revelation's air battle | `src/shared/SkyArmy.luau`, `src/server/AirFight.luau`, `src/client/SkyView.client.luau` (`node tools/test-sky.mjs`) |
| Ability 6's transport | `src/server/Transport.luau` (`node tools/test-transport.mjs`) |
| Revelation's real soldiers | `src/server/MegaArmy.luau` (`node tools/test-mega-army.mjs`; the march: `node tools/test-mega-road.mjs`, `node tools/test-nav-wide.mjs`) |

Missing altogether: airships players fly, the hiveliner, the bomb, sinking and wrecks, the council, the six roles, the queen
fight, a player rank (there are only levels per hero), and Shellrazers that stomp heroes (today they crush creeps only).

## 10. The limits

Read from the code and the performance notes, not measured for this mode.

| Limit | Today | What Revelation needs |
|---|---|---|
| Players | planned for 12 heroes, tested with 12 observers | 64 |
| Live soldiers | 2,500 for the whole server | 39 a player with 64, against 208 with 12 |
| A hero's own guard | 100 creeps | 19 each with 64 players |
| Close-up soldiers sent at 10 Hz | 1,200 for the whole server | 18 a player with 64 |
| Network | a budget of 50 KB/s a player | about 3.2 MB/s in all for 64 |
| Soldiers on the field | 3,000,000 in a simulation outside Roblox | 2,000,000 in an assault |
| Client frame rate | 6-8 FPS last logged in a huge battle, before the latest speed work | playable |
| Positions on the network | up to 8,192 studs from the middle | about 15,000: half studs in place of quarter studs |
| Pathfinding grid | 3,840 x 3,200 cells of 4 studs | the three live sectors only, about the same number of cells |

**How it stays possible (suggested)**

- **A hive nobody has boarded is a few numbers.** Its garrison and city are only unpacked when boarders land. Ten million
  soldiers at once would be 50,000 blocks of 200, of the 65,535 ids there are.
- **A ring is simulated flat and drawn bent.** The crowd code expects flat ground. The ring is unrolled into a flat map, 5,089 by
  1,620 studs, and the client bends it when it draws. The seam goes behind a bulkhead. Shots across the middle need
  their own rule.
- **A wreck lands in two steps.** At once it crushes what is under it and blocks the ground. Its inside opens at the next council,
  when there is time to rebuild the paths.

## 11. Build order

Each step has a check that says it's done. Stop and rethink if one fails.

1. **One ring, landed and grey.** Walk all the way round it, with a crowd overhead. Check: it looks right from the floor and
   from the open end, and the crowd stands on the curve.
2. **The bomb run.** A garrison, one tank, one bomb. Check: it's exciting for one player.
3. **64 players on one field.** Before building more: two armies of a million with 64 heroes, real or stand-ins. Check: the server
   holds its tick, each player stays under 50 KB/s, and a phone is playable.
4. **The mega map, empty.** The full size in grey, with sectors made ready one after another. Check: it loads on a phone, a front
   opens without a stall, and positions stay right at the far corners. *Built 2026-12-28, not yet tried in Studio or on a phone:
   `/mega` in the Proving Grounds. Still owed: troop positions and pathfinding this far out.*
5. **An assault.** One front, four sectors, today's outposts and fortress. Check: the line moves and a lost sector stays lost.
6. **Three fronts and the council.** Supreme General, cards, vote, 2 minutes of changes. Check: a full vote with an idle general.
   *The council is built 2026-12-28 (rules in `src/shared/Council.luau`), not yet tried in Studio; so are the armies that
   follow the cards and the wing generals' orders (`src/shared/March.luau`). The armies are the game's own soldiers since 2026-12-31 (`src/server/MegaArmy.luau`). Still owed: sending the reserve, the room aboard the flagship and in the Huge fort, and a server of its own for 64 players.*
7. **The sky.** Flying hiveliners, fighters, boarding craft, captains. Check: a boarding from launch to explosion.
   *Dragonflies fight over each front since 2026-12-31: real blocks, on a field of their own off the map, shown three times as large between the hives. Nobody on the ground, on a hive or in a transport can hit them or be hit by them yet.*
8. **The fall.** Sinking, ramming, wrecks as terrain, dropped Shellrazers. Check: a wreck can be fought over in the next assault.
9. **Ability 6 and the lander.** Check: a pickup under fire, a drop at a new position, and a ship shot down. *The ability is built 2026-12-31 (section 4); the lander's role isn't.*
10. **The hive and the queen.** Check: a whole match from the first council to her death.

Large and Huge forts go in whenever their designs are ready; until then the Medium one stands in for them.

## 12. Main risks

- **64 players** matter more than ten million soldiers. Step 3 is there to find out early.
- **The mega map.** Sixteen times the biggest map in the game has to be loaded, filled and crossed. Step 4 tests that before it is
  decorated.
- **Length.** 72 minutes is long. AI heroes have to fill in for those who leave, and people should be able to join between
  assaults.
- **Ramming** could make forts pointless. The price is the ship, everyone aboard and one of only five hiveliners.
- **Waiting.** Defenders and landers have nothing to do between raids and calls unless they get other work.

## 13. Open questions

1. Who plays the queen: the defending Supreme General, or AI?
2. Do the attackers get a behemoth after a failed assault, such as a hiveliner brought down low over the front?
3. How do the sides choose which hiveliners fly and which land?
4. What does the Huge fort look like? The designer has the Large one in mind and will sketch it.
5. Does turning off player pickups still leave an AI dropship to call?
