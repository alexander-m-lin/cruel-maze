# Cruel Maze Roadmap

How to get from the current maze prototype to the game described in [CLAUDE.md](../CLAUDE.md).
Shareable page version: https://claude.ai/artifact/24EfH6ojjcwjumoSHATgF7 (private; share from its Share menu).

Tick a phase's box when its "Done when" is met. Update this file as plans change.

## Duration estimates

Estimated 2026-11-18, after Phase 1. Hours of active work together, including playtesting in
Studio; not counting waiting (asset approval, finding testers). Phase 0 and 1 showed that building
the planned features is fast and the time goes into playtest-driven changes and polish, so the
ranges are wide: the low end assumes the first design mostly works, the high end allows Phase 1's
level of polish.

| Phase | Estimate | What drives it |
|---|---|---|
| 2. Maze that changes mid-match | 3-6 h | Mostly technical: fog, monster routing and line of sight all assume fixed walls |
| 3. Human roles and the Maze Master | 10-20 h | Biggest design risk; finding what's fun for the Maze Master takes several rounds; needs 3+ real players to test |
| 4. Heroes and abilities | 10-20 h | The ability system is quick; designing and balancing 4-5 distinct characters is open-ended |
| 5. Bots and matchmaking | 8-15 h | Bot survivors and Maze Master are harder than the monster AI; matchmaking needs the game published to test |
| 6. Content, platforms, performance | 10-25 h | Elastic: a fog rewrite for phones, mobile and controller controls, as much art and audio as wanted |
| 7. Progression and monetization | 6-12 h | Well-trodden ground; some setup on the Creator Dashboard; purchases need testing |

Total: roughly 50-100 hours to the full design; about 25-45 hours to a playable 3v2+1 game with
heroes (through Phase 4).

Actual so far:
- Phase 0: about 30 minutes of building (branch 12:53 → last commit 13:19 on 2026-11-18), plus two 2-player test sessions and design decisions. The 1-week guess was far too high: with Claude Code, writing code is fast, and the time goes into testing, feel and decisions. Phase 1 (more design decisions) will be a better benchmark before estimating the rest.
- Phase 1: about 6.5 hours (13:54 → 20:16 on 2026-11-18, 29 commits). The core rules (relics, spawn rooms, lives, timer) took about 35 minutes. The rest went on reworking rules after playtesting (relic barriers → vision rings, click-to-collect) and on polish that wasn't in the plan: textures, sounds and music, the kill animation, the minimap, skull relics. Building the planned features is quick; iterating on feel and adding polish is where the time goes.
- Phase 3: 2026-11-19 15:20 → 2026-11-20 (12 commits on `phase-3`, over two days with breaks). As predicted, most of it went on playtest-driven additions rather than the planned build: survivor bots pulled forward, wards and haunt for the Maze Master's vision, a lobby, the speed check, and bugs found on the published server (streaming, draw distance, the minimap's EditableImage setting).

## Where the prototype stands (2026-11-27, Phase 4 in progress)

Working: 3 survivors vs 2 monsters and a Maze Master, with a bot in any empty slot. Bots of every role use their heroes' abilities. There are three survivor heroes (Raider, Hacker, Demolitionist) and two monster heroes (Fear Eater, Minotaur), picked in the lobby. Each pick is unique within a team and hidden from the other team. Also working: sanctuaries, a ward field, a scoreboard and results table, a first version of touch controls, a UI kit, and a dev sandbox for QA. The game is published privately as "Cruel Maze 0.1".

Not started: matchmaking beyond the one-server lobby, saved progress and purchases, the fog rewrite for phones, testing on a real phone, and a six-human match.

## Phases

The notes below are summaries. For the details of a change (numbers, attribute names, test results), see the commit messages (`git log`), the README and the settings at the top of each script.

### [x] 0. Foundation and refactor (done 2026-11-18)
Restructured the single round loop into a match state machine (lobby → roles → match → results), shared ReplicatedStorage modules, server-authoritative remotes, and screen-relative WASD with mouse facing.

**Kept from playtesting:** moving away from where you face is slower (full speed in a 100° cone, 80% to the sides, 45% backwards). This stops "turret" vision and gives chases texture. Each round opens with a 3-second frozen countdown.

### [x] 1. Core loop: survivors against a bot monster (done 2026-11-18)
Answered "is collecting relics while being hunted fun?" Yes: a 2-player session said "gameplay feels good."
- Relics sit in junction cells spread across the maze. Collecting is a click, then 3 s standing on the relic. Leaving or being caught resets it; a monster turning up doesn't.
- **Anti-camping by visibility, not barriers:** the first plan kept monsters out of relic rooms. Playtesting replaced that: once survivors spot a relic, their team keeps seeing the area around it, so a monster camping it is visible.
- Spawn rooms (later called sanctuaries): monsters can't enter, survivors capture them by walking in, and a caught survivor picks a captured one to respawn in.
- Polish beyond the plan (textures, sound, music, minimap, kill animation) took most of the time. **The lesson for estimates: building features is fast, and the time goes into iterating on feel.**

### [x] 2. A maze that changes mid-match (done 2026-11-19)
**Decisions:**
- Doors only. Swappable sections wait until doors prove fun (still deferred).
- **Doors never make a match unwinnable:** each maze is generated so that every cell, relic and sanctuary stays reachable with every door shut. Doors redirect and pseudo-trap; they never truly trap anyone. Corridor doors start open; shortcut doors replace walls and start shut.
- Doors look like walls, with slightly darker posts as the tell. Before moving, a door rumbles for about 2 s (shaking, dust), so attentive players can react.
- Fog and the minimap remember a door as it was last seen.

### [x] 3. Human roles and the Maze Master (done 2026-11-20)
**Done when** was met in multi-client tests and in the published game, with bots filling slots. **A full six-human match is still to be played.**

**Decisions that still shape the game:**
- **Build for mobile from here on:** facing comes from an aim direction each device supplies, and every action has a tappable button. No hover-only interactions.
- **Vision:** monsters have the same fog and cone as survivors, shared within their team. The Maze Master shares the monster team's sight and knows the layout, doors, traps and every relic, but sees survivors only where their side does.
- **The Maze Master's view:** the same isometric camera, free to pan, with zoom-out capped at 1.6x (low graphics settings stopped drawing far walls beyond that).
- **Tools:**
  - doors
  - false relics: real-looking, with a subtle eye blink as the tell; clicking one reveals and slows the survivor, at most 2 a match
  - crushing walls: built into the maze; a survivor caught between them loses a life, a monster caught is stunned
  - wards: floating eyes that give sight; survivors destroy them by standing close for 2 s
- **Dark mana is switched off** (`Config.DARK_MANA_ENABLED`). Tools have their own cooldowns only. The mana code stays in case resource pressure is needed.
- **Testing found the Maze Master starved of information.** Wards and crushing-wall sight were the fix. Haunt was added too and later removed (see Phase 4).
- An AI Maze Master (pulled forward from Phase 5) uses the same tools as a person and knows only what the monster side sees.
- Also done here: a bare-bones lobby, a server-side speed check (`SpeedCheck`), and the private published build.

**Still open:** once, both survivor bots flew off-screen at the same moment. It hasn't been reproduced. SurvivorBot now puts a bot back if it strays above or below the floor and warns in the output, so watch for that warning.

### [ ] 4. Heroes and abilities
- Ability system with server-checked cooldowns and use
- A first roster: 2–3 survivors and 2 monsters with clearly different counterplay
- Character select where each team can't see the other's picks
- Recognizable cues so survivors can tell which monster they're facing

**Done when:** every pick has a role in a match and no matchup is effectively unwinnable.

**Where it stands (2026-11-27):** the first three items are built. The roster has 3 survivors and 2 monsters. Picks are unique within a team and blind across teams, and bots take the heroes left over. Cues: each monster has its own silhouette, sounds and telegraphs. On the scoreboard, a monster's icon shows "?" to survivors until their team has seen it or been caught by it. What's left is the "done when": **playtest the matchups, especially with real people, and balance them.**

**System decisions:**
- **Controls:** survivors collect relics with left click and use abilities on right click, Q and E. A monster's catch is on left click and its abilities on Q and E.
- **Shared mechanics** that heroes build on:
  - stun: can't move, catch or cast
  - pull
  - knockback
  - reveal: the monster side sees the survivor, plus a small ring of sight round them
  - slows
- Each hero is a data module (`HeroData`), a server module (`HeroAbilities`) and a client module (`HeroVisuals`). Players, bots and AI monsters all cast through the same `Abilities` path. The README has the details.
- Monsters mid-kill can't be stunned or pulled.
- **Monsters catch with auto-targeted lunges.** The first version was an aimed lunge. It felt clunky on PC and couldn't work on mobile, while a guaranteed hit would remove counterplay. Now the catch locks onto a nearby survivor in sight and holds a short, readable windup before the lunge. During it the target's screen flashes red, and a teammate's stun or pull calls it off. Survivors escape by breaking line of sight or getting out of range. With no target the catch isn't spent.
- **Escaping a chase means breaking line of sight:** monster players speed up the longer they see a survivor, and the bonus resets soon after they lose sight.
- **Character models come after the abilities.** Survivors use the player's own avatar plus a kit accessory (fedora, visor, dynamite pack). Monsters have their own bodies. Whether the accessories read well across varied avatars and at playing distance is still open.

**Survivors:**
- **Raider** (internal id `Sara`), mobility and peel:
  - Whip: grapples to a wall or relic, or pulls a monster in and stuns it briefly. Teammates are no longer pulled; the reworked spec dropped that.
  - Treasure Hunt: spots the nearest unseen relic, real or false.
  - Flourish: a 1 s spin that deflects ordinary catches, then stuns nearby monsters. The Minotaur's Charge goes through it, and a stun or knockback breaks it. It went through several rounds of tuning, from an instant stun to one at the end of a protected cast, because each earlier version felt too punishing or too weak.
- **Hacker** (`Kai`), information and evasion:
  - Scanner: a cone that sees through walls for a moment.
  - EMP: an area where doors jam open, crushing walls can't fire and wards go blind. It's the Maze Master counter.
  - Encrypt: 5 s uncatchable and hidden. Decoy circuits split off at junctions to mislead monsters. It ends early if he uses an ability, collects a relic or destroys a ward.
- **Demolitionist**, map changes and area control:
  - Flash Grenade: a lob over walls that stuns briefly and reveals the area round it to survivors.
  - Breach: blows a wall open for good. It can also destroy a shut door.
  - The Big One: a bomb he places and sets off with a second press. It knocks everyone back and stuns monsters.

**Monsters:**
- **Fear Eater**, a floating wraith who works through the fear status:
  - Instill Fear gives **dread**: 5 s to reach a sanctuary or another survivor. Failing that makes the survivor **feared** (revealed and slowed).
  - Devour, his catch, reaches much further against feared survivors.
  - Living Nightmare: he passes through inner walls and doors, moves faster toward feared survivors, and keeps their fear going until it ends.
  - Because feared means an almost-certain kill, Instill Fear's cooldown may need to rise.
- **Minotaur**, a slow bruiser with telegraphed bursts:
  - He walks at 70% speed.
  - Thundering Steps (passive): survivors near him while he moves are slowed. His chase bonus is smaller to make up for it.
  - Tear Asunder: his catch.
  - Devastating Charge: a locked-direction run with a visible lane. It glances off shallow walls, stops at a wall met head-on, and carries the survivors it catches to the end.
  - Crush: a leap over walls to an aimed point. A warning ring shows where he'll land, then he stuns survivors there.
  - Crush's warning, cooldown and radius have each been tuned to give survivors time to react without making him toothless.
  - The Charge treats a closing door as shut from the moment it starts to move. That gives the Maze Master a way to cut a Charge short.

**Maze Master changes made in this phase:**
- **Made easier to use:** doors, crushing walls and visible survivors are outlined and used by clicking them. Only wards and false relics are placement modes. There are no shared cooldowns; each door or crushing wall has its own rest.
- **Simplified to curb complexity creep (2026-11-22):**
  - Haunt was removed. An instant reveal plus slow gave survivors no warning to react to.
  - Relics no longer give the monster side sight. The monster side has to watch relics with wards, which gives survivors a real choice at a warded relic.
  - Left for later: a Maze Master ping (another thing to learn and unclear on mobile; ward buffs are preferred for coordination), merging the various reveals and slows into one status, dropping crushing-wall sight, and anti-camping for the last few relics (wait for a playtest to show it's needed).
- **Ward field trial (2026-11-25, on now):** wards are scattered at the start (one per relic, weighted toward the top quadrant) and never replaced. The Maze Master's Ward tool is off, and monsters know every relic's location from the start. This tests a match without a Maze Master placing wards. Decide from play whether to keep it.

**Match rules changed in this phase:**
- Spawn rooms were renamed **sanctuaries**. Survivors inside one are invisible to the monster side. The start sanctuary is 3x3 with 3 exits, and exits are kept at least 6 steps apart through the maze, so a sanctuary can't be camped even with vision on it.
- **Lives are now shared:** the team loses after 8 captures in total (`Config.CAPTURE_LIMIT`). Relics are placed by quadrant, weighted toward the top: 10 in total, 8 needed.
- **Balance direction:** bot-v-bot matches felt survivor-sided, which is why there were fewer captures to lose and fewer relics at the top. If it's still skewed, the next steps are faster AI roaming and searching, then a respawn time that grows with each capture.

**Supporting work:**
- The dev sandbox: a small hand-made maze with a panel for bots, dummies, monsters, wards and cooldown resets. See CLAUDE.md for using it.
- The scoreboard and results table.
- A UI kit used across the lobby and HUD.
- Effect textures and the ward eye model.

### [ ] 5. Bots and matchmaking
Lets a match start with one human player and fill up as people arrive.
- AI survivors that explore, collect relics and evade. A basic version was pulled forward into Phase 3, and survivor bots of every hero use their abilities (Phase 4).
- A simple AI Maze Master working doors and traps. Done early: `MazeMasterAI`, 2026-11-20.
- AI monsters cast both heroes' abilities (Phase 4).
- Bots fill empty slots, are labelled as bots ("Monster Bot 1", "Maze Master Bot") and give way to humans between matches.
- Lobby, parties, and grouping players into existing servers. A bare-bones lobby already exists (Phase 3). The likely shape, discussed 2026-11-20: a lobby place where players gather, party up and queue, and a match place started as a reserved server, with players teleported back afterwards. A separate private test experience would keep test builds out of the public game.

**Done when:** a solo player gets a full match, and friends can queue together.

### [ ] 6. Content, platforms and performance
- Art and audio passes, and landmarks that help players navigate
- Mobile and controller support
- A lighter fog system

**Why mobile matters (2026-11-19):** most Roblox players are on phones and tablets, and a 6-player match needs a big pool of players. Survivors and monsters (5 of 6 slots) must play well on touch. The Maze Master can be PC-first at launch but still needs tappable controls. Controllers are a small share: keep them workable, but don't design around them. Performance (the fog) and screen space (minimap, HUD, touch targets) matter as much as the controls.

**Fog is the biggest mobile risk:** each client creates about 27,000–29,000 fog parts. The line-of-sight work was done early: a fan of rays cut a fog update from about 4–5 ms to about 1.5 ms. Still to do:
- Replace the parts themselves, for example by merging tiles or using see-through sheets.
- Measure frame times and memory on a real phone during a chase and a Maze Master pan.

**Touch controls, first version (2026-11-25):** built differently from the original plan, at the user's request.
- Roblox's movement stick on the left, and a look stick in the bottom-right corner. When you let go of the look stick, you face the way you move again.
- Round ability buttons fan out from the look stick. A tap casts the way you face. Aimed abilities (Flash Grenade, Crush) arm with a tap and are placed with the look stick.
- A monster's catch fires by itself on touch once a target is locked. On PC there's an AUTO switch for this. One consequence: a feared survivor gets no "will he commit?" moment from a phone player.
- Phones are landscape-only.
- Tested in the Device Simulator only.

**Visual polish so far (2026-11-24 to 25):** the clearest cues at playing distance are the sanctuary's teal floor, the relic's pool of gold light, Fear Eater's pale hands and the Minotaur's horns. Build on those. Already done:
- the HUD is one compact row that scales down on short screens
- results are coloured by side
- the ability bar shows ready and recharging states
- area effects share one style: a bright edge over a faint fill

**Candidate polish:**
- **Maze Master readability:** an open door can read as two thin lines. Try a latch on doors and chevrons on crushers, plus a tap preview showing the action and its cooldown, which touch needs.
- **Navigation landmarks:** the repeated wall bays and flagstones make distant junctions look alike. Try distinct features at a few junctions (a broken lintel, banded caps), and check that players can find the same turn on a second lap.
- **Relics, wards and sanctuary exits:** try a pedestal that echoes the relic's map marker, shared with false relics, and markings at sanctuary exits.
- **Danger boundaries:** with sound muted and particles reduced, a spectator should still be able to point to the danger boundary and say when to move.
- **Open UI questions:**
  - icons for the monster cards in the lobby
  - where the ability bar sits on touch: the centred bar takes the bottom quarter of a small phone
  - one shared ability-bar style with a role accent, or distinct styles per role
  - ability icons instead of text-only buttons, which is art work for every kit
  - Living Nightmare's pointers are the loudest thing on screen; try outlined or half-transparent ones
  - a scroll hint in the lobby on short phones

### [ ] 7. Progression and monetization
- Saved player profiles, unlocks and premium characters
- Skins, game passes and Robux products
- Role or character priority that handles the single Maze Master slot fairly

**Done when:** players keep progress between sessions and can buy cosmetics and characters.

## Where the open design questions get answered

| Phase | Open questions it forces (from CLAUDE.md section 12) |
|---|---|
| 1 | Match length, survivor lives, capture and respawn rules, maze size |
| 2 | Procedural versus handcrafted layouts; relic relocation and anti-camping |
| 3 | Maze Master resources, cooldowns and intervention limits; how vision is shared |
| 4 | Roster size and individual abilities |
| 5 | How capable bots need to be; matchmaking behaviour |
| 7 | Progression, unlocks and final monetization details |

## Notes on order
- Phase 1 comes before the maze rework on purpose: if the chase-and-collect loop isn't fun, nothing built on top of it will save it.
- Keep what works. The AI monster becomes the monster bot, and the fog and line-of-sight code carries over. Only the assumptions that walls never change need replacing.
