# The double: the last boss at the bell

**THE LOST ONE** («Пропащий») waits on the Summit, the platform in the clouds the Proving's plate rises to
(`scenes/zones/belfry_area.gd`), once the Grown-Together has fallen. He has the hero's own shape, size and longsword, in ash and soot
(`scenes/expedition/enemies/double.tscn`, rig `shade = &"double"`); he is human, quick, and
hard to read. When he falls, touching his body carries the hero into the Wastes (`docs/story.md`).

**Three health bars** of 320 (`Combatant.lives`): when one runs out the double comes back
full as its next self, with its own weapon and moveset (`scenes/ai/double_mind.gd`):

| Phase | Weapon | Moveset | Pace |
| --- | --- | --- | --- |
| 1 | the hero's longsword | cuts and held cuts, thrusts and held thrusts, feints like the cleave, sweep, rising cut, dash, leap, rolling cut | quick, rests 0.3 s, evades 35 % |
| 2, "he takes up what he carried" | greatsword | overhead and held overhead, sweep, spin, ground slam with a shockwave, charging lunge, leaping slam with a shockwave, a fan of five ash bolts, a feint into any of them | 3.4 m/s, steady (not staggered), blows 1.4x, longer openings after heavy blows |
| 3, "what is left of him" | knife | flurries of two to five cuts, stab and held stab, rising cut, spin, long dash, pounce, quick ash bolt, feints; strings often run one blow longer | 5.2 m/s, rests 0.1 s, evades 70 %, turns faster, blows 1.6x |

## Reading the hero

Each string is chosen afresh from what the hero is doing now and what he has done so far:

- **Now**: swinging in reach, it favours counters and quick blows; guarding, guard breakers
  (and held blows); recovering from a blow, the quickest punish; backing off, gap closers;
  just rolled, a held blow or a closer timed for the end of the roll.
- **Over the fight**: for each of its strings it notes whether he rolled early in its windup,
  held his guard, or struck back into it (counts that fade, so he can change). Against an
  early roller it leans on held blows and feints (68 % of openers against 44 % in the test);
  against a turtle, guard breakers (2.6 times as often); against a trader, armoured and quick
  blows. The choice stays weighted chance, never the same opener twice running.
- It also leads him like every foe: closing in to where he will be, turning its swing toward
  where he will be when the blade comes through, landing leaps and throwing ash ahead of him.

## What makes a moveset hard to predict

Read from player guides and design writing on FromSoftware bosses (community analysis, not
developer statements):

- **One look, several endings.** Genichiro's leap and stab into the ground leads to either a
  perilous thrust or a perilous sweep, and they need different answers (dodge into the thrust,
  jump the sweep); Isshin's close sweep leads into a perilous attack. The fighting-game term is
  a mix-up: attacks that look alike in the same situation.
- **Delays.** Delayed attacks hold the windup and punish a roll made by habit; they became more
  frequent across the later games, and players argue about how many are too many.
- **Feints.** A windup that turns into something else subverts the expectation it set up.
- **Fairness.** The deception should come from how a tell is read, not from an unreadable tell;
  random patterns need recovery windows to stay fair; wins by luck feel unearned.

## How the double does it (`guard.gd` `_double_plan()`)

- **Pairs with one look:** `cut` and `cut_late`, `thrust` and `thrust_late` share their clip and
  windup; the late one holds for about 0.4 s before the blow (`delay`).
- **Feints:** `feint` opens exactly like the `cleave` (same clip, a shorter windup), cuts
  nothing, and turns into a thrust, a sweep, a held cut or the real cleave; from mid range into
  a dash or a held thrust.
- **Strings of one to four blows** with different finishers: a cut may stop there, go on to a
  back cut, a back cut and a thrust, a rising cut and a cleave, a back cut and a held cut; in
  the second phase a rising cut and a spin are added.
- **Reading rolls:** for 0.66 s after the hero rolls, from more than 2.2 m away, the double
  answers with the held thrust or a dash.
- **Range:** close (under 2.4 m) cuts, sweeps, rising cuts, feints, the cleave; middle (to 5 m)
  thrusts, the dash, a feint into a dash; far, the dash and the leap.
- **Never the same opener twice running.** The rolls come from the foe's own seeded generator,
  so the same fight replays the same choices.
- **Evasion:** rolls away from 35 % of the hero's swings it sees in time, 50 % in the second
  phase (below half health).
- **Fairness kept:** every move has the same windup tell as its pair or its feint; after a
  string of two or more blows or a heavy one it is winded for 0.45-0.6 s; between strings it
  rests about 0.3 s.

Measured ranges (the blade's sweep and the lunge, not the `reach` field alone): cuts, sweep,
spin 2.0 m; thrust, cleave, rolling cut 2.5-3.0 m; dash 5.0 m.

`tests/double.gd` checks the pairs and the feint, that its moves land in range and miss 2.6 m
further, that a roll is answered by a held thrust or a dash, and that in a 70 s fight over
both phases (70 s) it uses at least ten moves and six openers, never the same opener twice running.

## Sources

- [Sekiro: Genichiro (wiki)](https://sekiro-shadows-die-twice.fandom.com/wiki/Genichiro_Ashina),
  [Inner Genichiro](https://sekiroshadowsdietwice.wiki.fextralife.com/Inner+Genichiro),
  [Isshin, the Sword Saint](https://sekiroshadowsdietwice.wiki.fextralife.com/Isshin,+The+Sword+Saint)
- [The art of the fakeout: deceptive combat design](https://www.wayline.io/blog/the-art-of-the-fakeout-deceptive-combat-design)
- [The impact of Dark Souls on boss design](https://gamedeveloper.com/design/the-impact-of-dark-souls-on-boss-design)
- [FromSoftware is starting to betray its own boss design philosophy](https://exputer.com/features/fromsoftware-boss-design/)
- [Elden Ring discussion on delayed attacks](https://steamcommunity.com/app/1245620/discussions/0/3719440044270966891)
