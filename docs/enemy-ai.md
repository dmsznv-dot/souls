# Enemy AI

Follows the enemy AI specification (code snapshot `53a7f66`). Numbers are starting values for
tuning; HP, armour and damage are unchanged.

## Layers

- `scenes/duel/guard.gd` keeps the outer modes (IDLE, HUNT, SEARCH, RETURN), perception,
  alarms, leash and the motor. In HUNT a foe with a tactics profile runs the tactics layer; the
  courtyard watcher (no profile) and the Ash Gatekeeper keep their own planning.
- `scenes/ai/tactics_profile.gd` (`EnemyTacticsProfile`): tier, working band, hysteresis,
  reaction ticks, whether it may reposition or retreat, memory, variation, and the moves (attack,
  start range, cooldown, token cost, base score, tags).
- `scenes/ai/tactics_profiles.gd`: the profiles per role.
- `scenes/ai/tactics_solver.gd`: `base + 25 range_fit + 20 cue + 15 space + 10 role -
  repeat_penalty - risk` (last move -20, twice in three -12 more); picks among moves within 8
  points of the best with the foe's own seeded generator, or the best when variation is off.

| Role | Tier | Band | Moves |
| --- | --- | --- | --- |
| Husk / Hollow | I | 1.2-1.8 m | claw; reach (the lunge) only after the target stepped out of the near band. No reposition, no retreat, no variation |
| Spearman | II | 2.1-3.0 m | thrust; long lunge (new `spear_lunge.tres`) only along an open corridor; steps back when crowded, then decides again |
| Shieldbearer / Bone Sentry | II | 1.4-2.3 m | strike; the sentry's own heavy; the shield's answer within 1 s of a blocked blow, player in front |
| Cinder Thrower | II | 5-8 m | throw only along a line clear of walls and allies; after a throw it moves to another spot; one step away when crowded |
| Crawler (ghoul) | III | 2.5-4.7 m | claws; pounce only with a checked landing; reacts in 9-13 ticks; remembers |
| Brute | III | 2.1-3.4 m | stepping blow; slam; wide sweep (new `brute_sweep.tres`, body turns 150 degrees through the cut) only against a flank and with the sides clear; remembers |

## Perception and reactions

- Sight is sampled every 6-10 ticks near, 15-24 far, phases spread by instance id. The last
  sighting is where the ray actually reached the player; between samples the live position is
  used only while it stays within 1.5 m of it, and for 0.25 s after sight is lost. After that the
  foe goes to the last sighting; there (or after 6 s) it searches for 5 s, then returns. A foe
  that cannot move searches after 2.5 s. Allies' alarms give a place, not the player.
- A cue (a windup by its action serial, a stumble, a recovery) is recorded the first time it is
  seen with one reaction time drawn for it (12-17 ticks, 9-13 for quick foes). A dodge and a
  punish are decided once per cue; a swing the foe cannot see is no cue. The roll checks its way
  out (capsule and floor) before it starts and may begin up to 0.07 s before the blow.
- Tier III-IV remember up to four facts for 5 s: the player backing off (+8 to the lunge or the
  pounce after two) and working one flank (+10 to the sweep after two).

## Intents and motor

Re-decided every 6-10 ticks or on an event (sight changed, the chosen move became illegal, the
player left the band past its hysteresis). Intents last 14-27 ticks; a retreat or a reposition
runs to its point (or its time) and then the foe decides again: a step back is never followed
by an automatic lunge.

- Close: a straight step in sight when the capsule probe is clear (checked every 6 ticks), the
  navigation path otherwise; it eases off before the stop. Without a token it stops at the
  outer edge of its band.
- Attack: a short step into range, a token, a beat of reaction, a fresh check of the move
  (range, sight, the corridor, the landing, the arc), then the start. Waiting for a token it
  keeps just outside its reach and keeps its place in the queue; quick foes shift sideways.
- Reposition: 2-4 side spots at 65-115 degrees, 0.7-1.5 m, the current side first, checked by
  probe and clear of allies.
- Retreat: 0.6-1.1 m straight back or on a back diagonal, only onto checked ground.
- Probes (`_probe`): the foe's own capsule cast along the way on the world layer, then floor rays
  at half and full length (no drop or rise over 0.3 m). `_landing_for`: a spot a metre short of
  the player, floor within 0.6 m, no ceiling, the arc sampled against walls.

## Special moves

- Combat leaps (`landing_strike`): damage only after a real touchdown inside the active window;
  a leap that never lands does none. The forest's `leap_in` ambush is not an attack and never
  hurts.
- The Gatekeeper's backstep-and-charge decides again after the step (only across an open gap
  of 2.6-6.5 m); with no room behind it uses its close cuts instead.

## Director

Reservations for a move a short step away, lapsing after 15 ticks unless the attack starts; one
pending reservation at a time; starts of different foes 27+ ticks apart; budget 3 (ordinary 1,
heavy 2) with no exceptions; a foe waiting 3 s with a legal move goes before newer requests and
keeps its place for 1.5 s if it steps aside. Death, leaving the fight, AI off and unloading clear
everything a foe holds.

## Fixed along the way

- Zone foes took their post (the leash centre) at the zone's origin because they were placed
  after entering the tree: they walked home instead of fighting.
- Husks and crawlers missed every blow: the husk's rake reached furthest before the cutting
  window opened (the clip is now retimed), and crawlers used a sword clip that kept their claws
  behind them (they rake now).
- Sightings: a player who vanished behind a wall between two sight checks was remembered on the
  far side.

## Fixes from playing past the bonfire

Foes past the bonfire got lost, walked past the hero, struck at nothing or the wrong way. An
audit of every kind in every zone inside the forest (where the Barrow Downs and the Ashen Hamlet
sit turned 90 degrees across its axis) found five causes, all fixed:

| Cause | Fix |
| --- | --- |
| The AI aims with world directions but wrote them to the heading's local yaw; under a turned zone every foe faced 90 degrees off (strikes 60-170 degrees from the hero). | `guard.gd` levels a foe's body with the world when it enters it and hands the zone's turn to the heading, so local yaw is world yaw everywhere. |
| Sight ran hip to hip: every headstone, low wall or rise of the ground hid a standing hero; foes in the downs did not see a hero 7 m in front of them. | Sight from the eyes (1.55 m) to the hero's head or chest: low cover hides only what is low. |
| Move ranges were longer than the blows: a husk struck from 1.85 m with claws reaching 1.12 m, a ghoul from 1.85 with 0.94. | Every range's far end is the strike's measured reach (blade or claws ahead of the body in the cutting window) plus the hero's 0.39 m capsule, less a margin. |
| A pounce's hop (a fixed 4.2 m/s up) kept the ghoul in the air past its cutting window, and its pace, recomputed over the whole flight each tick, slowed it a metre short. | The hop is timed to come down mid-window; the pace is what is left of the way over what is left of the time; it lands 0.85 m before the hero. |
| A body risen from a grave or through a door only heard an alarm and went to look where the hero had stood. | Risen bodies turn to the hero and fight at once (`rouse`); an alert foe (searching) sees all round within its notice distance. |

`tests/zone_foes.gd` (9) runs every kind in both turned zones inside the forest: noticed within
1.5 s from 5 m, every blow facing the hero (within 15 degrees), every kind wounding a hero in
reach, and the risen hunting at once.

## Checks

`tests/tactics.gd` (23): solver scoring, legality, variation and replay with one seed; the last
sighting behind a wall; one reaction per seen swing and none for a hidden one; no straight
retreat into a wall; pounce landing short of the player, damage only on landing, a wall rules it
out; the sweep only against a flank, turning the body; reservations, the 27-tick spacing and the
budget in a pack. `tests/ai.gd` now checks that waiting husks stay outside their reach (the spec
lets them press) and the spec's G2 (a heavy's queue wait) instead of the time between its swings.

## Not done yet

- Sector reservation around the target (one melee claimant per place) beyond keeping waiting
  foes outside their reach and clear of allies.
- Hitstop-aware scheduling of dangerous windows and an "overlapping AoE" check.
- Replay of recorded player input (R1) and the per-foe decision log file; F2 shows the nearest
  foe's mode, intent, sight, token and refused moves.
- Retimed windows from the spec's attack matrix for existing moves (the current, already tuned
  timings are kept; the new lunge and sweep use the spec's).

The ghoul's pounce now has a follow-up: landing in reach, it rakes with its claws at once. It
used to land a metre from the hero, stand there for three seconds and back off to pounce again
(in the Barrow Downs it went whole bouts without a wound).

## Pressure (tests/pressure.gd)

The hero circles a foe at a walk, as on the lock-on, stepping in to 1.8 m and back to 3.5 m
every 3 s, and never strikes back, for 20 s. Before this pass most foes landed nothing on him:
they ran at where he stood, turned their swing toward where he stood and leapt at where he
stood. Measured (landed blows / damage in 20 s):

| Foe | Before | After | Harder (now) |
| --- | --- | --- | --- |
| Husk | 0 / 0 | 6 / 194 | 6 / 220 |
| Spearman | 2 / 41 | 9 / 303 | 10 / 371 |
| Ghoul | 2 / 30 | 2 / 45 | 3-5 / 77-110 |
| Watchman | 6 / 126 | 4-5 / 126-150 | 6 / 214 |
| Hooker | 0 / 0 | 6 / 233 | 6 / 264 |
| Shieldbearer | 6 / 111 | 6 / 166 | 4-5 / 116-154 |
| Thrower | 3 / 46 | 3-4 / 69-92 | 3 / 78 |
| Brute | 6 / 226 | 6 / 230 | 6 / 220 |

The test's bars: 4 blows in 20 s for each foe, 2 for the thrower, 3 for the ghoul over the mean
of two runs (it is the most variable); a short count is measured once more and averaged.

- **Harder** (`guard.gd` `_harden()`, ordinary foes, not bosses): 12 % quicker on their feet
  and 15 % quicker to speed up (not the husk, whose lurch overruns the hero when quicker),
  reaction to a cue 28 % shorter, windups 10 % shorter, the step into each blow 40 % longer
  (that is what makes a blow reach further: raising the distance a foe decides to strike from
  only made it swing at air), 20 % less rest between blows, blows 1.7x as hard (was 1.5x). The
  ghoul on top: 4.9 m/s, turns quicker, rests 0.26 s and backs off 0.4 s after a blow, its
  claw winds up in 0.22 s with a longer lunge. Each foe sharpens its own copy of an attack, one
  copy per attack (a foe whose light and heavy blow are one move keeps them one: the AI tells a
  distinct heavy by identity), and tools/ai/calibrate_attacks.gd measures the sharpened moves.
- **Cutting off** (`guard.gd` `_intercept()`): closing in, a foe runs to where the hero will be
  by the time it gets there (his seen velocity times the time to close, up to 0.9 s).
- **Leading the blow** (`_predicted_offset()`): the attack is chosen and aimed for where the
  hero will be at first contact, up to 0.45 s ahead (was 0.28 s, and less on long windups).
- **Turning the swing** (`_track_windup()`): through the first 55-60 % of the windup (was
  38-45 %), up to 45-65 degrees (was 30-50), toward where the hero will be as the blade comes
  through, at 0.9 of the turn rate (was 0.6).
- **Leaps and throws** land and fly where the hero will be (the windup and flight ahead).
- **Blows hurt**: `Combatant.damage_scale`, ordinary foes 1.7, bosses 1.25, brutes 1.0.
- **Pace**: the husk 1.15 to 1.6 m/s with a longer lurch (it reaches 2.15 m), the watchman
  1.8 to 2.6, the shieldbearer 2.05 to 2.5, the hooker 2.0 to 2.4; the ghoul's follow-up claw
  lunges further.

A hero who only walks round a foe now takes 125-300 damage in 20 s (he has 100): he has to
roll, block, parry or strike first, as in the games this follows.


## Pack (tests/pack.gd)

A kill in front of a pack does not turn the pack away (it used to: the ones behind had been sent
by the cry to the spot where it was raised, saw nothing from there within their sight and gave
up after a few seconds).

- An ally's cry (`hear_alarm()`): within 12 m the foe joins the fight at once, toward the hero;
  further off it goes to look, as before. A foe joining cries too, so a file joins down the line.
- A foe that falls (`_rally_pack()`) tells every foe within 14 m where the hero is
  (`keep_at()`): the hunting ones keep at him, the idle and searching ones join.
- Hunting, a foe sees the hero up to 14 m (or 1.6x its notice distance, whichever is more),
  stands at the last place it saw him for 3 s before it searches, and gives up only after 10 s
  without a sight (was 6). Its leash still ends a chase.
