# Permanent weapon upgrades

Built 2026-12-26 (`src/shared/WeaponUpgrades.luau`: one row each, for a class or for named weapons), sold under Weapons on the hero screen. Numbers and prices are starting guesses. They do nothing in the Proving Grounds, like skills.

A hero can get the upgrades of its two weapon tags (`weaponTags` in `src/shared/Heroes.luau`; weapons are classed in `Gear.classes`, `src/shared/Gear.luau`).

- Each upgrade has levels I to III, bought per hero with saved Coin: 1,000 / 2,500 / 5,000.
- A class is how heavy a weapon is, not its role.
- Heroes have no base damage: all of it comes from the weapon (`Gear.stats`).
- Every hero has a melee and a ranged weapon (`docs/hero-weapons.md`).
- An upgrade only affects the weapon on its own side (Melee or Ranged).
- Heavy has its own two upgrades and both of Super Heavy's.

## Melee

| Class | Upgrade | I / II / III |
|---|---|---|
| Light | Quick Hands | strikes 8 / 16 / 25% faster |
| Light | Find the Gap | +1 / 2 / 3 armor piercing |
| Medium | Honed Edge | +8 / 16 / 25% damage |
| Medium | Long Grip | +5 / 10 / 15% reach |
| Heavy | Dead Weight | +15 / 30 / 50% knockback |
| Heavy | Armor Breaker | +2 / 4 / 6 armor piercing |
| Heavy, Super Heavy | Wide Swing | hits also strike bugs within 2 / 3 / 4 studs |
| Heavy, Super Heavy | Unstoppable | 5 / 10 / 15% less damage taken while swinging |

## Ranged

| Class | Upgrade | I / II / III |
|---|---|---|
| Light | Fast Reload | reloads 10 / 20 / 30% faster |
| Light | Hair Trigger | fires 8 / 16 / 25% faster |
| Medium | Deep Magazine | +15 / 30 / 50% clip size |
| Medium | Steady Aim | +8 / 16 / 25% range |
| Heavy | Heavy Load | +10 / 20 / 30% damage |
| Heavy | High Velocity | shots fly 15 / 30 / 45% faster |
| Heavy, Super Heavy | Ammo Belt | +20 / 40 / 60% clip size, at least one shot a level |
| Heavy, Super Heavy | Dense Rounds | +1 / 2 / 3 armor piercing |

## To settle

- The skill tree also sells damage and armor piercing; the two stack.

## Archive: final upgrades

Not in the plan for now. These suit effects unique to each weapon better than a whole class; kept as ideas for that.

| From | Name | Effect |
|---|---|---|
| Light Melee | Backstab | double damage from behind |
| Medium Melee | Follow Through | every third strike hits everything in front of you |
| Heavy Melee | Stagger | strikes briefly stun smaller bugs |
| Super Heavy Melee | Earthshaker | every fourth strike sends out a shockwave |
| Light Ranged | Run and Gun | a kill gives +20% move speed for 3 seconds |
| Medium Ranged | Punch Through | shots pass through the first bug they hit (Zell's already pierce) |
| Heavy Ranged | Direct Hit | the bug hit directly takes 50% more damage |
| Super Heavy Ranged | Spin Up | fires up to 40% faster the longer the trigger is held |
