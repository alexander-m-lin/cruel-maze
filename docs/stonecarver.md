# Stonecarver: spec and decisions

The third monster hero (added 2026-11-27, built on `phase-4` before the bot-v-bot runs). The user's spec is first, as given. The decisions taken with the user follow it; **where they differ, the decisions win.**

## Where it stands (2026-11-28)

**Built and tried in the sandbox:**
- **His abilities:**
  - `HeroData/Stonecarver` and `HeroAbilities/Stonecarver`.
  - Body: `ServerStorage.StonecarverRig` (concept B, kinematic joints, 1.25x), animated by `HeroVisuals/Stonecarver`.
- **Shatter:**
  - An auto-targeted catch, then the execution (`kill` in HeroData).
  - He knocks them face down, head away from him, on the line he faces; they look up, push up a little on the left arm and reach out along the floor with the right. He crouches over them, the stake held overhand with its edge on the back of their head, raises the hammer and brings its face down on the stake's top. His arms reach by IK (`reachArm` in HeroVisuals.Stonecarver), so the tools meet whatever the tools' sizes or his crouch.
  - At the strike (1.1 s) they shatter (`Victims.shatter`), and the pieces fly away from him.
  - Checked with a dummy: the pose in a frozen frame, then the pieces.
- **Carve:**
  - `ServerStorage/Effigies`, body `ServerStorage.EffigyRig` (in `MaterialService`'s `EffigyMarble`), posed by `EffigyAnimate`.
  - Checked: chase, freeze, touch.
  - The monster side gets a mark over each effigy (a stone diamond, with an eye while watched; a BillboardGui on top of the fog) and a minimap dot (white while watched).
- **Petrify:**
  - Targeted. Hold E for a ring on the effigy nearest the aim.
  - The effigy locks and cracks for 0.8 s: a red outline, a red eye growing at its `CrackEye`, floor cracks and a loud crack. Survivors within 45 studs see it through the fog (`ThreatRange`).
  - He shudders and crumbles where he stands. A stun calls it off; the cooldown is spent anyway.
  - Then he's at the effigy, which bursts into its pieces (moved by script, not physics: loose, they shoved characters about), and survivors within 80 studs (35 at first; raised 2026-11-29 after playtesting, the user's call: as far as a survivor sees) who have him in their cone, in a clear line, are stunned for 3 s.
  - Checked: the teleport, the effigy consumed, a dummy facing it stunned, and the eye and the burst.
- **AI Stonecarver** (reworked 2026-11-29, the user's rules):
  - Shatters whenever a survivor is within its range (16 studs) in a clear line, chased or not.
  - Carves whenever Carve is ready, just ahead of him.
  - Petrifies to his effigy that's been watched without a break for 2+ s (`PETRIFY_WATCHED` in MonsterAI; the longest-watched first), once someone watching it is within Petrify's stun range (not encrypted, not in a sanctuary). With the range at 80, as far as watching counts from, that's anyone watching it who can be stunned; at 35 it had burst out where nobody could be. Petrify comes before Carve.
- **Survivor bots:**
  - A bot faces an effigy within 30 studs in a clear line when no monster is within 35, paying the facing-rule slowdown.
  - It faces away from one cracking within 45.

**Notable:**
- **The hammer and chisel were oversized** (the user's call).
  - `ScaleTo` grew them about 2.3x more than the body: they were welded on after the avatar had been scaled.
  - They were cut down, then replaced (2026-11-29) by plain ones: the hammer 1.5 rig units long (about 1.9 studs in play on his 13.8-stud body), the stake 1.3.
  - If the rig is rebuilt from the avatar, re-check the tools' sizes in play.
- **Petrify's stun skips encrypted survivors and those in sanctuaries,** as Crush's does. The spec didn't say.
- **The capture counts when he catches them,** 0.3 s before the knockdown finishes.

**Not covered or not checked:**
- **Sounds are placeholders:** the game's own sounds re-pitched (`StoneStep`, `ShatterStrike`, `ShatterBreak`, `CarveScrape`, `EffigyCrack`, `PetrifyCrumble`, `PetrifyBurst` in `Sounds`). He needs his own: a stone scrape, a chisel ring, crumbling.
- **The effigy's texture is a generated MaterialVariant** (Studio's material generator: worn grey marble, 4 studs per tile), not the baked texture planned. Its cracks are only the sculpt's geometry, and there's no painted crack in the face (the red eye just appears at `CrackEye`).
- **Not seen on screen:**
  - the monster side's marks (screenshots don't show BillboardGuis)
  - the Petrify aim ring (needs E held)
  - the victim's raised hand (the test dummy is blocky)
  - a cracking effigy through the fog to a survivor
  - survivor bots watching effigies
- **His hands are fists round the tools** (the user's call, 2026-11-29): the avatar's open hands bent into fists and uploaded as our own meshes (`assets/meshes/README.md`); the tools are plain parts (a wooden-handled iron hammer, an iron stake as the chisel, held overhand). The walk carries them low, the stake pointing back; only the kill poses the hands round their work.
- **`MatchTest:Invoke("monsterAbility", ...)` is broken.** It checks `monster.Devour`, which AI monsters no longer have, so every monster answers "not an AI monster". This predates Stonecarver.
- **Performance is unchecked:** each effigy is about 20,000 triangles, and a Stonecarver can have 3.

## Decisions (2026-11-27)

**Process:** the models come first, built together: concepts in `ServerStorage.ModelConcepts` (viewed with the sandbox's "Concepts"), refined, then rigged. Abilities after.

**Models**
- Stonecarver: concept B of the generated avatars (a rigged R15 body: a bearded, middle-aged Greek man of weathered stone in a chiton and himation), about the Minotaur's height (he looms). Eyes are not part of the model: `LeftEye`/`RightEye` attachments in the head are where red eyes go (graphics or a separate model). Forearms brought in to about 10° from vertical at rest. Hammer in the right hand, chisel in the left. **Red eyes.** He has elbows (upper arm and forearm pieces; the tools are part of the hand), for Shatter's chisel-and-hammer work.
- Weeping Effigy (revised 2026-11-28): a **stone zombie** with erratic, twitchy movement whose disproportion and posing let it freeze in a different, unsettling pose each time it's watched. **Slightly larger than Stonecarver (1.1x his height), not the spec's 70% of a survivor**, since Petrify has him burst out of it. Look: worn, greyish marble, somewhat dark but lighter than Stonecarver; not emaciated or badly damaged, but with visible cracks and imperfections; no clothing; otherwise featureless (silhouette and texture only); a blank face apart from cracks. **Fully articulated** (neck, waist, shoulders, elbows, wrists, hips, knees), as rigid stone pieces split at the joints on Motor6Ds; the disproportion (long arms, narrow torso, long neck, uneven legs) is in the skeleton. Sculpted with Meshy (image-to-3D from a generated concept image; `assets/meshes/Effigy1.fbx`: long neck thrust forward, blank egg head, club-like mitten hands below the knee, right shoulder lower) and cut into its pieces by `tools/meshes/effigy_meshy_blender.py`, which also sinks the right side a little (a shorter right leg, tilted hips); the rig is `ModelConcepts.EffigyConceptMeshy` (see `assets/meshes/README.md`). The earlier procedural body (`tools/meshes/effigy_blender.py`) read as a smooth mannequin, and the block-built version as cubes. Texture still to do: a baked worn-marble texture with darkened cracks (Meshy's own texture wasn't liked); Roblox Marble meanwhile. Movement is procedural (`StarterPlayerScripts/EffigyAnimate`, on each player's computer, from the server's `Pivot` and `Watched` attributes): it switches between a hunched stagger (arms dangling), a crawl on its club hands (planted by IK, a diagonal walk) and a bound; each step differs, the right foot drags; joints snap into odd angles and back (head most), tremors; the server moves it in lurches and stalls (`ServerStorage/EffigyGait`: 0.25x / 1x / 1.5x of its speed, averaging about 1). Watched, it freezes dead on the frame; watched again within 1.5 s of a glance away, it's found in one of five exaggerated poses 60% of the time. It reads as "his work", so seeing one tells survivors which monster they face, and must not be mistaken for Stonecarver. Its face is featureless, except in Petrify's warning: **a single red eye opens from a crack in its face**.

**Controls and targeting**
- Shatter is his catch on **left click** (the spec's "RMB" is the catch slot: monsters catch on LMB here).
- Carve places just in front of him (pulled back out of walls and sanctuaries), not aimed: a tap on mobile.
- Petrify: hold E to aim like Crush; the effigy nearest the aimed point is highlighted, release casts. His effigies are always marked for him through the fog, on screen and on the minimap. On touch the look stick aims. E with no aim takes the effigy nearest the way he faces.

**Shatter**
- Targets at 16 studs (8 at first; raised 2026-11-29, the user's call: the longest lunge of the three monsters), catch checked at 26 (allowing the runner's travel in the windup), a miss carries him 12. The catch slams them off their feet, face first, into the kill.
- The capture counts at the knockdown; the pieces start at the chisel strike (about 1.1 s in); he moves again at 1.5 s. Reuse `Victims.shatter`.

**Effigies**
- Speed 20 (survivors 24 forward, 19.2 sideways, 10.8 backwards): watching while backing off loses ground on purpose.
- Chase using what the effigy itself sees, Revealed survivors, and (changed 2026-11-28) the monster side's sight: they chase survivors their side sees within 120 studs, and roaming they hunt down the side's sightings from the last 15 s. With nothing to hunt they roam to cells away from the other effigies (and where those are heading) and the monsters, so they spread out. **One effigy per survivor** (2026-11-29, the user's call): a survivor chased or searched for by one effigy is left alone by the others, except that one which sees them takes them over from one only searching.
- Vision when unwatched: a monster's cone (110°, 80 studs) the way it walks, plus the 12-stud ring.
- "Being watched" is shown to the whole monster side and the Maze Master (shared vision), not only Stonecarver.
- Survivors pass through them (no body-blocking: the maze never truly traps). Per-survivor contact cooldown 4 s.
- Survivor abilities treat them as they treat monsters: Flash Grenade, Flourish and The Big One stun them, the Whip pulls them, The Big One knocks them back, Scanner shows them, Encrypted survivors are hidden from them and can't be slowed by their touch. **EMP doesn't affect them.** Crushing walls don't, and they can't be destroyed. An Encrypted survivor's gaze still freezes them.
- Doors and Breached walls: same pathing as AI monsters, so the Maze Master can steer them.

**Petrify**
- In the 0.8 s warning he stays visible where he cast it, crumbling; a stun then cancels it (like the Charge's windup). The cracking effigy (and its red eye) shows through the fog to survivors within about 45 studs, like Crush's ring; the sound carries further.
- Cooldown 30 s (lowered from the spec's 60 on 2026-11-28). Otherwise the spec's numbers; Petrify into Shatter is near-certain for anyone caught facing him, which is the point, given the 60 s cooldown.

**Bots**
- Survivor bots: one that sees an effigy within about 30 studs and isn't being chased faces it while backing off or finishing a collect; it turns away from a cracking effigy it can see.
- AI Stonecarver: as the spec's section 7.

## The spec (as given)

### 1. Character Appearance

**Character:** Stonecarver · **Role:** Monster · **Theme:** Living stone sculptor

Main model: large humanoid statue with a cracked, weathered stone body. Wields a hammer in one hand and a chisel in the other; both stay visible in normal play. Heavy, deliberate movement animations.

Weeping Effigy: smaller, unfinished humanoid stone sculpture, about 70% of survivor height. Hunched, narrow body, disproportionately long arms. Roughly sculpted, featureless face. Pale limestone, contrasting with Stonecarver's darker body. No tools. Rigid, unnatural walking animation. Completely motionless when watched.

### 2. Abilities

RMB Shatter · Q Carve · E Petrify (Ultimate). Existing monster movement, vision, chase acceleration and capture systems. No passive.

### 3. Shatter

Short-range capture with a unique execution. Auto-targets a nearby survivor in front, needs line of sight, standard capture validation.

Execution: (1) he lunges and knocks the survivor onto their back; (2) the survivor lies there reaching one hand upward; (3) he sets his chisel against their head; (4) raises his hammer and strikes the chisel; (5) at the impact, the survivor's whole avatar shatters into disconnected body parts; (6) the parts scatter with a brief impulse and disappear after a short delay. Like Roblox parts breaking apart, no blood or gore.

| Target range | Windup | Cooldown | Execution | Debris lifetime |
|---|---|---|---|---|
| 8 studs | 0.3 s | 5 s | ~1.5 s | ~2 s |

Register the capture once the knockdown succeeds. Synchronise both animations. At the impact marker, replace the victim with a breakable copy (keeping their appearance, compatible clothing and accessories), detach its parts with outward impulses, hide the original without breaking capture/respawn. Shared capture counter and respawn. Clean up debris. No duplicate capture.

### 4. Carve

Creates a Weeping Effigy that roams the maze. At a valid nearby spot; at most 3 active, a fourth removes the oldest; not in sanctuaries or geometry; they last until replaced or the round ends.

| Cooldown | Max active | Speed | Contact slow | Contact duration |
|---|---|---|---|---|
| 20 s | 3 | 20 studs/s | 20% | 2 s |

Roam corridors; approach a survivor it sees, otherwise wander. No hidden positions for navigation. Around walls and closed doors; never into sanctuaries.

Gaze: frozen whenever any survivor looks directly at it: inside that survivor's directional cone, within normal vision range, unobstructed. The omnidirectional ring doesn't count. While watched: stops at once, gives no monster vision, Stonecarver sees it's watched, the watcher isn't revealed. Unwatched: moves, and gives monster vision by normal line-of-sight rules.

Contact: 20% slow and Revealed for 2 s. No capture or stun. Per-survivor contact cooldown. Works while frozen.

### 5. Petrify

Teleports to a chosen effigy and stuns survivors looking toward him as he emerges. Needs an active effigy; watched or unwatched; no line-of-sight or distance limit; destination locks on use.

Execution: lock an effigy; it cracks visibly and audibly; after the warning he teleports there; survivors facing him in line of sight are stunned; the effigy is consumed; brief arrival recovery.

| Cooldown | Warning | Stun range | Stun | Arrival recovery |
|---|---|---|---|---|
| 60 s | 0.8 s | 35 studs | 3 s | 0.4 s |

Stun only within range, with him inside their directional cone at the moment he emerges, in a clear line. Looking away avoids it; the ring doesn't trigger it; several can be stunned; walls block it; survivors can turn during the warning; the destination must be walkable.

### 6. Integration

In monster selection with the no-duplicate rule. Effigies in shared monster vision and fog. Reuse capture, stun, respawn. PC and mobile targeting. Server-authoritative gaze, capture and teleport. Effigies path round doors and destroyed walls. Everything cleared at round end. Numbers configurable.

### 7. Basic AI

Shatter a survivor in range. Place effigies near junctions, corridors or recently seen survivors. Effigies use only legitimately acquired sight. Petrify to approach or intercept. No hidden information.

### 8. Constraints

Effigies move and give vision only unwatched; being watched doesn't reveal the watcher; Petrify stuns those looking at him, works from watched effigies; contact slows and reveals but doesn't capture; Shatter is synchronised with a timed breakup that doesn't interfere with captures or respawns; no other abilities or mechanics.
