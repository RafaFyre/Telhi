# Gun stats: draft

In the game as `src/shared/Guns.luau`: change a number there too. Heroes carry them (`docs/hero-weapons.md`), and so does every creep that shoots (`src/shared/Units.luau`), but a creep keeps its own damage, rate and range: these numbers are for heroes only. The first 66 guns: 19 Light, 31 Medium, 16 Heavy, no Super Heavy.

- **Class** is how heavy the gun is, not its role. It decides which upgrades a hero can buy for it (`docs/weapon-upgrades.md`).
- **Damage** is per shot, before armor. **Damage a second** is while firing, not counting reloads; if you change the other two, it's damage / seconds.
- Measured against today's guns: Pistol 8 every 0.15 (53 a second), Gun 9 every 0.125 (72), Long Gun 12 every 0.125 (96), Heavy MG 8 every 0.125 (64).
- Guns of one kind stay close in damage a second. They differ in feel: light and fast, or slow and hard. Small hits lose more to light armor.

## Pistols

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| 93R | Light | 5 | 0.09 | 56 |
| Compact 45 | Light | 9 | 0.17 | 53 |
| CZ-75 | Light | 8 | 0.15 | 53 |
| Deagle 44 | Light | 16 | 0.275 | 58 |
| FN57 | Light | 8 | 0.14 | 57 |
| G18 | Light | 4 | 0.075 | 53 |
| Hand Cannon | Light | 20 | 0.35 | 57 |
| M1911 | Light | 10 | 0.18 | 56 |
| M9 | Light | 8 | 0.145 | 55 |
| MP412 Rex | Light | 17 | 0.3 | 57 |
| MP443 | Light | 7 | 0.13 | 54 |
| P226 | Light | 9 | 0.16 | 56 |

## SMGs

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| CBJ-MS | Light | 6 | 0.085 | 71 |
| CZ-3A1 | Light | 6 | 0.08 | 75 |
| JS2 | Light | 6 | 0.09 | 67 |
| MP7 | Light | 5 | 0.075 | 67 |
| Stubby SMG | Light | 7 | 0.1 | 70 |
| UMP-9 | Light | 9 | 0.13 | 69 |

## Rifles

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| A-91 | Medium | 7 | 0.095 | 74 |
| ACE 21 CQB | Medium | 8 | 0.11 | 73 |
| ACE 52 CQB | Medium | 11 | 0.145 | 76 |
| ACW-R | Medium | 7 | 0.09 | 78 |
| AK 5C | Medium | 10 | 0.14 | 71 |
| AKU-12 | Medium | 9 | 0.115 | 78 |
| Bullpup | Medium | 8 | 0.1 | 80 |
| Carbine | Medium | 9 | 0.12 | 75 |
| CZ-805 | Medium | 10 | 0.13 | 77 |
| F2000 | Medium | 7 | 0.085 | 82 |
| Groza-4 | Medium | 10 | 0.135 | 74 |
| L85A2 | Medium | 9 | 0.11 | 82 |
| M16A4 | Medium | 10 | 0.125 | 80 |
| QBZ-95-1 | Medium | 8 | 0.105 | 76 |
| SAR-21 | Medium | 11 | 0.14 | 79 |
| SCAR-H | Medium | 13 | 0.17 | 76 |

## Shotguns

Damage is each pellet's, and armor is taken off each one. Damage a second is with every pellet hitting; further away, fewer do.

| Gun | Class | Pellets | Damage | Spread (degrees) | Seconds between shots | Damage a second |
|---|---|---|---|---|---|---|
| Auto-Shotgun | Heavy | 5 | 3 | 20 | 0.2 | 75 |
| Hawk 12g | Medium | 6 | 5 | 14 | 0.425 | 71 |
| M1014 | Medium | 5 | 5 | 14 | 0.35 | 71 |
| QBS-09 | Medium | 7 | 4 | 16 | 0.375 | 75 |
| Saiga 12K | Medium | 5 | 4 | 16 | 0.275 | 73 |
| Shorty 12g | Light | 8 | 3 | 26 | 0.4 | 60 |
| Shotgun | Medium | 8 | 4 | 18 | 0.45 | 71 |
| Super Shotgun | Super Heavy | 9 | 20 | 10 | 0.9 | 200 |
| UTS 15 | Medium | 7 | 5 | 16 | 0.475 | 74 |

## Marksman rifles

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| ACE 53 SV | Medium | 18 | 0.225 | 80 |
| Lever Gun | Medium | 26 | 0.325 | 80 |
| M39 EMR | Heavy | 24 | 0.29 | 83 |
| MK11 MOD 0 | Medium | 20 | 0.25 | 80 |
| QBU-88 | Medium | 17 | 0.21 | 81 |

## LMGs

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| AWS | Medium | 7 | 0.1 | 70 |
| Box LMG | Heavy | 9 | 0.12 | 75 |
| L86A1 | Medium | 9 | 0.125 | 72 |
| LSAT | Medium | 8 | 0.11 | 73 |
| M240B | Heavy | 12 | 0.16 | 75 |
| M60E4 | Heavy | 12 | 0.17 | 71 |
| MG4 | Heavy | 8 | 0.105 | 76 |
| PKP Pecheneg | Heavy | 11 | 0.145 | 76 |
| QBB-95-1 | Medium | 8 | 0.115 | 70 |
| RPK-12 | Medium | 9 | 0.13 | 69 |

## Snipers

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| GOL Magnum | Heavy | 62 | 0.9 | 69 |
| JNG-90 | Heavy | 52 | 0.75 | 69 |
| L96A1 | Heavy | 55 | 0.8 | 69 |
| Long Rifle | Heavy | 58 | 0.85 | 68 |
| M40A5 | Heavy | 50 | 0.725 | 69 |
| Scout Elite | Heavy | 40 | 0.6 | 67 |
| SR338 | Heavy | 34 | 0.5 | 68 |
| SRR-61 | Heavy | 75 | 1.1 | 68 |
| SV98 | Heavy | 48 | 0.7 | 69 |

## Launcher

| Gun | Class | Damage | Seconds between shots | Damage a second |
|---|---|---|---|---|
| Drum Launcher | Heavy | 22 | 0.35 | 63 |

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

- **Super Shotgun** (2026-12-29; three barrels, no stock): its numbers are first guesses, made so that one shot kills every ordinary bug (Rafa). It does nearly three times the damage a second of the other shotguns. Pump action. It borrows the Auto-Shotgun's model, a third bigger, until `BB_gun_Super_Shotgun.obj` and `BB_gun_Super_Shotgun_Pump.obj` are uploaded; then: their IDs in `guns/ids.txt`, `tools/export-guns.py` again, and `looks` out of its row in `Guns.luau`.

- **Drum Launcher** needs a blast size: 4 studs to start (the Fireball's is 2.5, the Mortar's 7).
- **Names:** the chart guns still have their real makers' names.
