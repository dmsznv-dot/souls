# The double: the last boss at the bell

**THE ONE WHO WENT** waits on the Summit, the platform in the clouds the Proving's plate rises to
(`scenes/zones/belfry_area.gd`), once the Grown-Together has fallen. He has the hero's own shape, size and longsword, in ash and soot
(`scenes/expedition/enemies/double.tscn`, rig `shade = &"double"`); he is human, quick, and
hard to read. When he falls, touching his body carries the hero into the Wastes (`docs/story.md`).

**Three phases** over 420 health: the second below 66 % (more evasion, spins and longer
strings), the third below 33 %: 1.2 times faster on its feet, half the rest between strings,
turning 1.25 times faster, its blows 1.6 times their data (1.25 before), one or two more blows
on every string (up to five), evading 65 % of the blows it sees, and only short openings after
its longer strings.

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
