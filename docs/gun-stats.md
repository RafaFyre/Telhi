# Gun stats: draft

In the game as `src/shared/Guns.luau`: change a number there too. Heroes carry them (`docs/hero-weapons.md`), and so does every creep that shoots (`src/shared/Units.luau`), but a creep keeps its own damage, rate and range: these numbers are for heroes only. All 66 exported guns: 19 Light, 31 Medium, 16 Heavy, no Super Heavy.

- **Class** is how heavy the gun is, not its role. It decides which upgrades a hero can buy for it (`docs/weapon-upgrades.md`).
- **Damage** is per shot, before armor. **Damage a second** is while firing, not counting reloads; if you change the other two, it's damage / seconds.
- Measured against today's guns: Pistol 8 every 0.30 (27 a second), Gun 9 every 0.25 (36), Long Gun 12 every 0.25 (48), Heavy MG 8 every 0.25 (32).
- Guns of one kind stay close in damage a second. They differ in feel: light and fast, or slow and hard. Small hits lose more to light armor.

## Pistols

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| 93R | Light | 5 | 0.18 | 28 |
| Compact 45 | Light | 9 | 0.34 | 26 |
| CZ-75 | Light | 8 | 0.30 | 27 |
| Deagle 44 | Light | 16 | 0.55 | 29 |
| FN57 | Light | 8 | 0.28 | 29 |
| G18 | Light | 4 | 0.15 | 27 |
| Hand Cannon | Light | 20 | 0.70 | 29 |
| M1911 | Light | 10 | 0.36 | 28 |
| M9 | Light | 8 | 0.29 | 28 |
| MP412 Rex | Light | 17 | 0.60 | 28 |
| MP443 | Light | 7 | 0.26 | 27 |
| P226 | Light | 9 | 0.32 | 28 |

## SMGs

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| CBJ-MS | Light | 6 | 0.17 | 35 |
| CZ-3A1 | Light | 6 | 0.16 | 38 |
| JS2 | Light | 6 | 0.18 | 33 |
| MP7 | Light | 5 | 0.15 | 33 |
| Stubby SMG | Light | 7 | 0.20 | 35 |
| UMP-9 | Light | 9 | 0.26 | 35 |

## Rifles

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| A-91 | Medium | 7 | 0.19 | 37 |
| ACE 21 CQB | Medium | 8 | 0.22 | 36 |
| ACE 52 CQB | Medium | 11 | 0.29 | 38 |
| ACW-R | Medium | 7 | 0.18 | 39 |
| AK 5C | Medium | 10 | 0.28 | 36 |
| AKU-12 | Medium | 9 | 0.23 | 39 |
| Bullpup | Medium | 8 | 0.20 | 40 |
| Carbine | Medium | 9 | 0.24 | 38 |
| CZ-805 | Medium | 10 | 0.26 | 38 |
| F2000 | Medium | 7 | 0.17 | 41 |
| Groza-4 | Medium | 10 | 0.27 | 37 |
| L85A2 | Medium | 9 | 0.22 | 41 |
| M16A4 | Medium | 10 | 0.25 | 40 |
| QBZ-95-1 | Medium | 8 | 0.21 | 38 |
| SAR-21 | Medium | 11 | 0.28 | 39 |
| SCAR-H | Medium | 13 | 0.34 | 38 |

## Shotguns

Damage is each pellet's, and armor is taken off each one. Damage a second is with every pellet hitting; further away, fewer do.

| Gun | Class | Pellets | Damage | Spread (degrees) | Seconds between shots | Damage a second |
|---|---|---|---|---|---|---|
| Hawk 12g | Medium | 6 | 5 | 14 | 0.85 | 35 |
| M1014 | Medium | 5 | 5 | 14 | 0.70 | 36 |
| QBS-09 | Medium | 7 | 4 | 16 | 0.75 | 37 |
| Saiga 12K | Medium | 5 | 4 | 16 | 0.55 | 36 |
| Shorty 12g | Light | 8 | 3 | 26 | 0.80 | 30 |
| Shotgun | Medium | 8 | 4 | 18 | 0.90 | 36 |
| UTS 15 | Medium | 7 | 5 | 16 | 0.95 | 37 |

## Marksman rifles

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| ACE 53 SV | Medium | 18 | 0.45 | 40 |
| Lever Gun | Medium | 26 | 0.65 | 40 |
| M39 EMR | Heavy | 24 | 0.58 | 41 |
| MK11 MOD 0 | Medium | 20 | 0.50 | 40 |
| QBU-88 | Medium | 17 | 0.42 | 40 |

## LMGs

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| AWS | Medium | 7 | 0.20 | 35 |
| Box LMG | Heavy | 9 | 0.24 | 38 |
| L86A1 | Medium | 9 | 0.25 | 36 |
| LSAT | Medium | 8 | 0.22 | 36 |
| M240B | Heavy | 12 | 0.32 | 38 |
| M60E4 | Heavy | 12 | 0.34 | 35 |
| MG4 | Heavy | 8 | 0.21 | 38 |
| PKP Pecheneg | Heavy | 11 | 0.29 | 38 |
| QBB-95-1 | Medium | 8 | 0.23 | 35 |
| RPK-12 | Medium | 9 | 0.26 | 35 |

## Snipers

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| GOL Magnum | Heavy | 62 | 1.80 | 34 |
| JNG-90 | Heavy | 52 | 1.50 | 35 |
| L96A1 | Heavy | 55 | 1.60 | 34 |
| Long Rifle | Heavy | 58 | 1.70 | 34 |
| M40A5 | Heavy | 50 | 1.45 | 34 |
| Scout Elite | Heavy | 40 | 1.20 | 33 |
| SR338 | Heavy | 34 | 1.00 | 34 |
| SRR-61 | Heavy | 75 | 2.20 | 34 |
| SV98 | Heavy | 48 | 1.40 | 34 |

## Launcher

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| Drum Launcher | Heavy | 22 | 0.70 | 31 |

## The rest, by kind

The game also needs these for every gun. One starting set for each kind, to be tuned per gun later.

| Kind | Armor piercing | Range (studs) | Clip | Reload (seconds) |
|---|---|---|---|---|
| Pistols | 1 | 35 | 10 | 1.5 |
| SMGs | 1 | 35 | 25 | 2 |
| Rifles | 2 | 45 | 20 | 2 |
| Shotguns | 2 | 25 | 6 | 2.5 |
| Marksman rifles | 4 | 55 | 10 | 2.5 |
| LMGs | 2 | 50 | 60 | 5 |
| Snipers | 6 | 75 | 5 | 3 |
| Launcher | 3 | 45 | 6 | 3.5 |

## To settle

- **Drum Launcher** needs a blast size: 4 studs to start (the Fireball's is 2.5, the Mortar's 7).
- **Names:** the chart guns still have their real makers' names.
