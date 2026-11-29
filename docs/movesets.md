# Movesets

Each melee weapon has its own light chain, a heavy, a **finisher** (heavy pressed in a light's
chain window or within 0.3 s after it), a **running attack** (light while sprinting), a
**rolling attack** (light buffered during a roll or within 0.45 s after it) and a **jump attack**
(light or heavy in the air). This is the structure Souls
games share ([Elden Ring attack types](https://eldenring.wiki.fextralife.com/Attacks),
[Bandai Namco combat guide](https://www.bandainamcoent.com/news/elden-ring-introduction-part-4-combat-guide)).
The two swords now differ the way Dark Souls' straight swords and katanas do: the longsword
works with the point, as straight swords with thrusting heavies
([Long Sword, DS3](https://darksouls3.wiki.fextralife.com/Long+Sword)); the tachi cuts in wide arcs.

| Weapon | Light chain | Heavy | Finisher | Running | Rolling | Jump |
| --- | --- | --- | --- | --- | --- | --- |
| Ashen Longsword | slash, return cut, lunging thrust (pierce) | lunging thrust (pierce, 32) | overhead cleave | leaping thrust | thrust rising from the roll | overhead from the air |
| Ashen Tachi | diagonal down-cut, rising cut, stepping sweep (160 degrees) | draw-dash | whirl (a full turn through its cut) | leaping sweep | rising cut from the roll | overhead from the air |
| Gatebreaker Greatsword | wide cut, return cut | charged overhead | overhead cleave (hyper armour) | leaping cleave | rising sweep from the roll | crashing overhead (hyper armour) |
| Bone Shiv | three quick cuts | pounce | flurry stab | leaping stab | low thrust from the roll (x3 to the back) | stab from the air |
| Bellbreaker | overhead, backhand return | charged slam with shockwave | smash with a small shockwave | leaping smash | (none: too heavy) | smash with a small shockwave |
| Ember Staff | unchanged (bolts, nova) | | | | | |

## Flowing out of movement

The running, rolling and jump attacks have their own body motion (`run_cleave`, `run_thrust`,
`run_sweep`, `roll_thrust`, `roll_rise`, `jump_strike` in `scenes/characters/duelist_poses.gd`),
built so the movement flows into the blow:

- The running leap's first pose is the push off the back foot out of a run, then a visible hop
  (knees drawn up, the weapon drawn), the landing deep in a lunge takes the blow. The rolling
  attacks start where the roll ends, low on both knees, and spring up into the cut or thrust.
- These clips blend in over 0.16 s from the pose the body is in (other attacks 0.075 s).
- Momentum carries (`momentum_carry` on the attack): the speed of the run eases to three
  quarters through the windup and runs out through the cut and 0.12 s of recovery while the
  lunge takes over, along the facing. It used to be cut to 30 % on the first tick and then
  burst again in the lunge (6.3 to 1.2 to 9.9 m/s); now 5.0, 4.1, a 7.3 peak, then easing out.
  A carrying blow's lunge eases out over the same tail.
- Measured in `tests/movesets.gd` through the player's own input: the head's sharpest jolt
  handing over from a sprint to the leap is no larger than the sprint's own (0.017-0.047
  against 0.046 m/tick²), and from a roll to the rolling attack about the roll's own.

Rules (`scenes/duel/combat/combatant.gd`):

- A heavy may cut a light's recovery only to become the finisher, from
  `min(chain_point, 0.4)` of the recovery; the windup and the cut never cancel.
- The running and rolling attacks open the chain: the next light is its second link.
- A light half a second after a roll is the first link again (the rolling window is 0.45 s).
- In the air, light or heavy starts the jump attack from 0.06 s after leaving the ground; it
  lands into a fresh chain.
- Timings of the existing links (longsword L1 windows, greatsword hyper armour) are unchanged;
  `tests/duel.gd` still checks L1 on ticks 23/24 and 27/28.

New blade paths: `diag_cut` and `rising_cut` (tachi); `sweep_cut`, `lunge_thrust` and `cleave`
borrow the paths and body timelines of the light cut, the thrust and the overhead.

`tests/movesets.gd`: the two swords' chains and heavies differ; every weapon's finisher opens
only at its window; running, rolling and jump attacks through the player's input, with their
own motion and no seam; the tachi's whirl turns the body round; every new blow lands.
