# Bodies that read as alive: research and decisions

What makes a moving body read as heavy and alive rather than scripted, what each source says,
and what the rig (`scenes/characters/duelist_rig.gd`) now does with it. Numbers are tuning
targets measured on our rig (`tests/rig_life.gd`, `tests/gait.gd`), not values from any game.

## Sources and what they say

| Topic | Finding | Source |
| --- | --- | --- |
| Arm swing | Arms in walking are close to passive swinging masses (trunk and shoulders act as elastic linkages); the elbow stays nearly straight walking and bends running | [Control and function of arm swing (Meyns et al., 2009)](https://pubmed.ncbi.nlm.nih.gov/19181900/), [Straight arm walking, bent arm running](https://hsrc.himmelfarb.gwu.edu/smhs_psych_facpubs/1801) |
| Arm swing and speed | Shoulder and elbow range grow with walking speed | [MDPI Applied Sciences 15(12) 6593 (2025)](https://mdpi.com/2076-3417/15/12/6593) |
| Starting to run | Early acceleration: forward-leaning trunk, short ground contacts, higher step frequency; strides lengthen after the first steps | [Bissas et al. (2021)](https://eprints.glos.ac.uk/9874/1/9874-Bissas-%282021%29-Kinematic-factors-associated-with-start.pdf), [JSSM 16:154](https://www.jssm.org/jssm-16-154.xml-Fulltext), [Sports Med review (2019)](https://link.springer.com/article/10.1007/s40279-019-01138-1) |
| Starts and stops in games | RDR2 horses use separate acceleration and deceleration cycles per gait rather than one-to-one transition clips; Gears of War 4 matches foot phase across transitions; acceleration-driven additive impulses are the common cheap approach | [Making the horses of RDR2 (GDC 2021)](https://gta.com.ua/img/news/making-horses-rdr2-gdc2021.pdf), [Bollo, Gears of War 4 (SIGGRAPH 2017)](https://history.siggraph.org/wp-content/uploads/2022/09/2017-Talks-Bollo_High-Performance-Animation-in-Gears-of-War-4.pdf), [UE forum: starts and stops with inertia](https://forums.unrealengine.com/t/how-to-implement-realistic-acceleration-starts-stops-and-pivot-animations-with-inertia-in-ue5/2744897) |
| Life in NPCs | Additive layers keep a base motion's texture (head and arm sway); fidgets as short additive clips; symmetric poses look artificial; several idle variants per type so nearby NPCs never move identically | [Uncharted: Creating a character (Naughty Dog)](https://www2.slideshare.net/naughty_dog/creating-a-character-in-uncharted-drakes-fortune), [AnimSchool on idles](https://blog.animschool.edu/?p=709), [Idle animation guide](https://mocaponline.com/blogs/mocap-news/idle-animation-game-dev-guide) |
| Look-at | Horizon Zero Dawn replaced IK look-at with additive rotation; spring easing rather than linear | [Beyond Killzone: AI for Horizon Zero Dawn](https://fr.slideshare.net/guerrillagames/beyond-killzone-creating-new-ai-systems-for-horizon-zero-dawn-slide-78), [Springs and IK](https://gamejuice.pages.dev/articles/procedural-animation-springs-ik) |
| Procedural with few keys | Overgrowth: interactive, fluid animation from very few key poses plus procedural layers | [Rosen, An Indie Approach to Procedural Animation (GDC 2014)](https://gdcvault.com/play/1020049/Animation-Bootcamp-An-Indie-Approach) |
| Limping | Antalgic gait: the painful leg's stance (and step) is shortened; the trunk leans over the bad side for hip pain; the knee is held stiff | [StatPearls: Antalgic gait](https://www.ncbi.nlm.nih.gov/books/NBK559243/), [Physiopedia: gait deviations](https://www.physio-pedia.com/Gait_Disturbances) |

No source gives FromSoftware's frame data for reaching run speed; the motor's own numbers (32
m/s² up, 90 % of run speed in 8 ticks) stay as specified in `movement-and-combat.md`.

## What the rig does

| Layer | Now | Was |
| --- | --- | --- |
| Arm swing | each arm's swing is scaled about its cycle mean: x0.42 at a walk (carried close and heavy), x0.85 at a run, x1.05 at a sprint, +0.35 while driving off. Hand travel at a walk 0.20 m against 0.78 m at a run | the clip's full swing at any pace (cartoonish at a walk) |
| Driving off | forward acceleration raises a drive value at once; it decays over about 0.45 s (the first two or three steps). While it lasts: steps shorter and quicker (stride warp x0.72, floor 0.42; the cadence rises to keep the foot planted), trunk pitched forward 0.2 rad from the chest and 0.07 from the pelvis with the head lifting to look ahead, arms pumping. A push-off dip from a stand; a settling dip on a hard stop | a full run stride from the first tick |
| Individual foes | seeded per foe from its post: gait and breath phase (a pack is out of step), cadence x0.92-1.08 (stride follows, feet still planted), breath rate x0.8-1.25, chest hunch and list, head cocked, arm swing x0.8-1.2, standing weight shift | every foe of a kind in lock-step, the same posture |
| Limps | husks 45 %, brutes 30 %, men 18 %, ghouls never; severity 0.45-1. The bad leg's stance is cut short (the clock hurries while it is the lower foot, holds on the good one), its knee swings through stiff (x0.5-0.78), the body lurches over it | none |
| Look-at | a foe in a fight that sees the hero keeps its head on him: additive yaw up to 60 degrees (a quarter of it in the chest while it moves; in a strike only the head turns, so blade and claw paths stay where they were calibrated), pitch up to 26 degrees, spring-eased; unaware foes glance about every 1.2-4.5 s | heads fixed to the body |
| Twitches | husks (and every body grafted onto the Gatekeeper) jerk a head, shoulder or arm every 0.7-3.4 s, dying out in a fraction of a second | none |

The hero gets the arm swing and the drive; individual traits, limps and twitches are for foes.

## Checks

`tests/rig_life.gd`: arms swing less at a walk than at a run; driving off registers, the first
steps are quicker than the settled stride at the same speed and the trunk pitches forward, the
drive settles within a second; a pack of husks is out of step and carries itself differently;
some limp, not all; a limper's bad leg bears weight for less time; husks twitch; a foe's head
turns to the hero. `tests/gait.gd` measures the base gait with the traits removed.
