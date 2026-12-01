-- THE MINOTAUR, monster: a massive horned juggernaut in bronze armour. His attacks are devastating
-- but telegraphed, and they commit him: he exploits the maze's long corridors and predictable
-- survivors. His abilities are carried out in ServerStorage.HeroAbilities.Minotaur; his body is
-- ServerStorage.MinotaurRig, moved and animated by StarterPlayerScripts.HeroVisuals.Minotaur.
--
-- Tear Asunder (left click, auto-targeted, like Fear Eater's Devour) is his ordinary catch.
-- Devastating Charge catches everyone in its path; Crush stuns everyone where he lands, which is
-- meant to set up a Charge. Thundering Steps (passive): the ground shakes round him as he walks,
-- slowing survivors near him.

return {
	name = "Minotaur",
	title = "Juggernaut",
	role = "Monster",
	blurb = "The maze's oldest prisoner, and its most brutal. The Minotaur is slow to get going but impossible to stop: every charge and leap is telegraphed, and every one is devastating to survivors caught in the open.",   -- (the lobby shows these)
	rig = "MinotaurRig",       -- ServerStorage model
	rigScale = 1.25,           -- (the rig is concept B at its generated size; he's meant to loom)
	lunge = false,             -- no stand-in lunge: Tear Asunder is the catch
	speed = 0.7,               -- walks at this fraction of a monster's speed (Config.MONSTER_SPEED; AI
	                           -- monsters' too): slow and heavy, so his Charge and Crush are how he closes in
	chaseBoost = 0.15,         -- his chase speed-up at most, as a monster player (others: Config.CHASE_BOOST_MAX,
	                           -- 0.2): a little less, for Thundering Steps
	aiChaseMax = 1.1,          -- an AI Minotaur's chase tops out at this x the survivor's speed (others: 1.15)

	-- THUNDERING STEPS (passive): while he's on the move (at least minSpeed studs a second), every
	-- survivor within `radius` of him, in a clear line, outside sanctuaries and not encrypted, moves
	-- at `slow` x their speed; it wears off `linger` seconds after they're out of it (or he stops).
	-- (HeroAbilities.Minotaur; Movement applies it: "StompSlowUntil" + "StompSlow". Dust pulses out
	-- from each step: HeroVisuals.Minotaur.)
	passive = {
		id = "ThunderingSteps", name = "Thundering Steps",
		blurb = "The ground shakes with every stride. While you're moving, nearby survivors are slowed.",
		radius = 14,             -- studs (a corridor is 18 wide)
		slow = 0.8,              -- x their speed
		linger = 0.4,            -- seconds
		minSpeed = 3,            -- studs per second
	},

	-- TEAR ASUNDER's kill, in seconds from the catch: he grabs them, lifts them overhead and tears
	-- them in two. The server holds the victim (and him) this long; HeroVisuals.Minotaur draws it.
	kill = {
		GRAB = 0.25,     -- hands close on them
		LIFT = 0.7,      -- ...lifted overhead, struggling...
		RIP = 1.6,       -- ...torn in two (the pieces are each computer's own from here)
		RELEASE = 1.6,   -- (the server removes the body just after this)
		DONE = 2.4,      -- he moves again
	},
	-- Caught by the CHARGE: carried on his horns (he doesn't stop for it) to where it ends, and
	-- broken into pieces there. (The catch's RELEASE is worked out per catch: the end of the charge)
	trample = {
		DONE = 1.5,      -- seconds after he stops (as planned when they were caught) that the victim
		                 -- chooses where to respawn, as after any kill
	},

	abilities = {
		-- AUTO-TARGETED (left click), like Devour without the fear: the nearest survivor he can see
		-- in front of him within `range`. He gathers himself for `windup` (the target is warned),
		-- then lunges: caught if they're still within catchRange in a clear line, otherwise a miss
		-- (and the full cooldown). Nobody to target: nothing happens, no cooldown. A stun or pull in
		-- the windup calls it off.
		Primary = {
			id = "TearAsunder", name = "Tear Asunder", cooldown = 5,
			blurb = "Lunge at the nearest survivor in front of you and tear them apart.",
			autoTarget = true,      -- (AutoCatch carries it out; FearMarks rings who it'd go for)
			windup = 0.3,
			range = 10,             -- studs: who he can target
			catchRange = 18,        -- includes a normal runner's travel during the 0.3-second windup
			dashSpeed = 70,         -- studs per second he lunges
			missDistance = 8,       -- studs he lunges after a miss
		},
		-- He lowers his horns for `windup` seconds (a lane on the floor shows where), then charges
		-- straight along it at `speed` until a wall or a shut door stops him: he can't steer or stop.
		-- A wall he meets at a shallow angle (within ricochetAngle degrees of running along it) he
		-- glances off instead, running on the reflected way (at most `ricochets` times; the lane
		-- shows every leg). Every survivor the charge touches (within halfWidth of his path) is
		-- caught and carried on his horns to the end, where they're broken into pieces. Hitting the wall stuns him for `recovery`. The cooldown starts then.
		Secondary = {
			id = "Charge", name = "Devastating Charge", cooldown = 10,
			blurb = "Lower your horns and charge until a wall stops you, glancing off walls at shallow angles. Anyone in your path is caught.",
			windup = 1,             -- seconds, held still, the lane showing
			speed = 120,            -- studs per second
			halfWidth = 7,          -- studs either side of his path (a corridor is 18 wide)
			reach = 3,              -- studs ahead of him that already count as touched
			bodyRadius = 4,         -- he stops this far short of the wall (his body's front)
			maxDistance = 400,      -- studs (a safety limit: the maze is smaller)
			recovery = 0.6,         -- seconds reeling after the impact
			ricochetAngle = 30,     -- degrees: a wall met at this angle or shallower is glanced off
			ricochets = 3,          -- at most this many glances in one charge
		},
		-- He leaps to the spot you aim at (up to `range` away, locked when used), over walls if need
		-- be, landing `windup` seconds later. For the last `telegraph` seconds a ring shows where,
		-- to survivors near it even through the fog. Survivors within `radius` of the landing (in a
		-- clear line) are stunned for `stun` seconds. He has to land somewhere he could walk,
		-- outside sanctuaries (an aim inside a wall or sanctuary is pulled back toward him).
		Ultimate = {
			id = "Crush", name = "Crush", cooldown = 18,
			blurb = "Leap to a target spot, clearing walls in a single bound. Survivors near the impact are stunned, lined up for your Charge.",
			targeted = true,        -- (AbilityControls sends the point under the mouse)
			range = 100,            -- studs
			windup = 2,             -- seconds from use to impact...
			crouch = 0.3,           -- ...the first of them crouched, then airborne
			height = 16,            -- studs his arc rises (walls are 7)
			telegraph = 1.2,        -- seconds before impact the landing ring shows
			threatRange = 40,       -- survivors this close to the landing see the ring through the fog
			radius = 16,            -- studs (was 14: +15%)
			stun = 2.5,             -- seconds
			recovery = 0.3,         -- seconds before he can move after landing
			bodyRadius = 3,         -- he can't land closer than this to a wall
		},
	},
}
