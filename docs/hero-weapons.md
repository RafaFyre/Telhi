# Hero weapons

In the game since 2026-12-26: `wields` and `arsenal` in `src/shared/Heroes.luau`. Change a row there too.

- **May carry** takes a class (Light, Medium, Heavy, Super Heavy) or a kind of gun (Pistol, SMG, Rifle, Shotgun, Marksman, LMG, Sniper, Launcher). A class covers every weapon of that weight; a kind covers every gun of that kind, whatever its weight.
- A hero can always go back to its own weapon, listed or not. Fists, claws, blades, the Branch, the Scepter and the like are part of their hero, so nobody else can pick them.
- **Starts with** is the default. **Bold** was a change on 2026-12-26.
- The pattern follows your Captain: strong on one side, light on the other. Small heroes stay Light.
- New defaults skip guns with real makers' names, since you haven't settled those.
- All damage stays on the weapons. The heroes don't change.

## Fighters (melee out first)

| Hero | Title | Melee: may carry | Melee: starts with | Ranged: may carry | Ranged: starts with | Why |
|---|---|---|---|---|---|---|
| Kett | Beetle Warrior | Heavy, Super Heavy | Branch | Light | **Hand Cannon** | Big and slow, one hard shot |
| Captain | Army Ant Captain | Heavy | Masher | Light, Shotgun | Shotgun | Yours, already in the game |
| Armet | Army Ant Captain | Heavy | Masher | Light, Shotgun | Shotgun | Yours, already in the game |
| Clovis | Spider Assassin | Light, Medium | Blades | Light | **Compact 45** | Close and quick |
| Astra | Moth Magician | Light | Claws | Pistol | **Compact 45** | Her skills do the work |
| Sira | Mantis Blade | Light, Medium | Blades | Pistol | **Compact 45** | A blade first; the gun is a backup |
| Vey | Firefly Scout | Light | Claws | Light | **Stubby SMG** | Small and fast, sprays while moving |
| Drum | Dung Roller | Heavy | Fists | Light, Shotgun | **Shorty 12g** | Rolls in close, so a close-range gun |
| Nix | Weevil Sapper | Light | Claws | Light, Launcher | **Drum Launcher** | A sapper brings explosives |
| Oru | Stag Warden | Heavy | Fists | Light | **Hand Cannon** | As Kett |
| Lumen | Moth Seer | Light | Claws | Pistol | **Compact 45** | As Astra |
| Kleet | RumbleBee | Heavy, Super Heavy | Fists | Light | **Shorty 12g** | Brawler, always close |
| Kaido | Bee Prince | Light | **Light Fists** | Light | **Hand Cannon** | You: he's a light weapons user |
| Mereum | Ant King | none | Scepter | Pistol | **Hand Cannon** | The Scepter is his whole swing |

## Shooters (gun out first)

| Hero | Title | Melee: may carry | Melee: starts with | Ranged: may carry | Ranged: starts with | Why |
|---|---|---|---|---|---|---|
| Gnar | Army Ant Ranger | Light, Medium | Sword | Marksman, Sniper | **Long Rifle** | A ranger picks off targets |
| Ace | Ant Gunner | Light, Medium | Sword | Rifle, LMG | **Carbine** | The plain rifleman |
| Maus | Ant Bombardier | Medium | Sword | Launcher | Mortar | Keeps his Mortar |
| Pillbug | Pillbug Autocannon | Heavy | **Masher** | LMG | Heavy MG | Keeps his autocannon |
| Dalgo | Fire Moth | Light, Medium | Sword | Light | Fireball | Keeps his fire |
| Sara | Bee Captain | Medium | Sword | SMG, Rifle | **Bullpup** | Your call: switches with Q as everyone does; Overpower hits harder with whichever is out |
| Vashka | Queensguard Captain | Medium | Sword | Rifle, Shotgun | **Bullpup** | A guard's rifle |
| Zell | Royal Lancer | Medium | Sword | Marksman | Piercing Gun | Keeps the shot that goes through bugs |
| Nim | Kaiju Rider | Light | Sword | SMG | **Stubby SMG** | Small, fast fire |
| Silk | Conclave Puppeteer | Light | Sword | Light, Marksman | **Lever Gun** | Stands back while her thralls fight |
| Brask | Republic Engineer | Medium | Sword | Shotgun, LMG | **Shotgun** | An engineer's shotgun |

## What the new gun defaults do to damage

Damage a second while firing, before armor and without reloads. A shotgun's number assumes every pellet hits.

| Hero | Before | Now |
|---|---|---|
| Brask | Long Gun 48 | Shotgun 36 |
| Nim | Rapid Gun 40 | Stubby SMG 35 |
| Gnar | Gun 36 | Long Rifle 34 |
| Ace | Gun 36 | Carbine 38 |
| Sara, Vashka | Gun 36 | Bullpup 40 |
| Silk | Gun 36 | Lever Gun 40 |
| Vey | Pistol 27 | Stubby SMG 35 |
| Nix | Pistol 27 | Drum Launcher 31 |
| Drum, Kleet | Pistol 27 | Shorty 12g 30 |
| Kett, Oru, Kaido, Mereum | Pistol 27 | Hand Cannon 29 |
| Clovis, Astra, Sira, Lumen | Pistol 27 | Compact 45 26 |

## Settled on 2026-12-26

- **Kaido:** has Light Fists of his own (same numbers as Fists: 24 damage), so he gets Light upgrades.
- **Sara:** one weapon in hand, switched with Q. Weapon Swap became Overpower: one blow or shot at 3 times the damage and 2 more AP, every 8 seconds. A blow also reaches 30% farther and knocks back twice as hard; a shot spends no round.

## Melee choices are thin until the meshes are uploaded

Only the Sword (Medium), Hammer and Masher (both Heavy) can be handed to a hero today, so most heroes would have one melee choice. These are modelled and approved, and join the lists by class once their meshes are uploaded and you set their stats. The classes are my earlier suggestions:

- **Light:** Fork, Knife, Razor Dagger
- **Medium:** Claw Hammer, Straight Hammer, Razor, Razor Sword
- **Heavy:** Kanabo, Sledge Hammer, Storm Axe
- **Super Heavy:** Great Kanabo, Jishin Kanabo, Super Masher

Better defaults to move to then: Knife for Kaido, Silk and Nim; Razor Dagger for Clovis; Straight Hammer for Brask.
