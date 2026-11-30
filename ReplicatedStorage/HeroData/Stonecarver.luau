-- STONECARVER, monster: a living stone sculptor, an ancient weathered Greek of dark stone with red
-- eyes, hammer in one hand and chisel in the other. He fills the maze with his unfinished work.
-- His abilities are carried out in ServerStorage.HeroAbilities.Stonecarver (the effigies themselves
-- in ServerStorage.Effigies); his body is ServerStorage.StonecarverRig (concept B), moved and
-- animated by StarterPlayerScripts.HeroVisuals.Stonecarver (the effigies by EffigyAnimate).
--
-- Shatter (left click, auto-targeted) is his catch, a long lunge that slams them off their feet,
-- ending in an execution: face down, a chisel to the back of the head, the hammer, and they shatter. Carve makes a Weeping Effigy that roams
-- the maze, freezing whenever a survivor looks at it, slowing and revealing those it touches.
-- Petrify (E) takes him to one of his effigies, stunning those looking at him as he bursts out.
-- The full spec and the decisions: docs/stonecarver.md.

return {
	name = "Stonecarver",
	title = "Sculptor",
	role = "Monster",
	blurb = "A living statue who fills the maze with weeping effigies that move only when nobody is looking.",   -- (the lobby shows these)
	rig = "StonecarverRig",    -- ServerStorage model
	rigScale = 1.25,           -- (as the Minotaur: he looms; his effigies are scaled the same)
	lunge = false,             -- no stand-in lunge: Shatter is the catch

	-- SHATTER's execution, in seconds from the catch (the capture counts at the knockdown). The
	-- server holds the victim (and him) this long; HeroVisuals.Stonecarver draws it.
	kill = {
		KNOCK = 0.3,     -- knocked face down before him (then they push up a little and reach out)
		CHISEL = 0.55,   -- he bends over them, the chisel set against the back of their head...
		RAISE = 0.85,    -- ...the hammer raised high...
		STRIKE = 1.1,    -- ...and brought down: they shatter into pieces
		RELEASE = 1.1,   -- (the server removes the body just after this)
		DONE = 1.5,      -- he moves again
	},
	DEBRIS_TIME = 2,           -- seconds the pieces lie about
	abilities = {
		-- AUTO-TARGETED (left click), as Tear Asunder: the nearest survivor he can see in front of
		-- him within `range`; `windup`, then caught if still within catchRange in a clear line.
		Primary = {
			id = "Shatter", name = "Shatter", cooldown = 5,
			blurb = "Automatic: a long lunge at the nearest survivor in front of you.",
			autoTarget = true,      -- (AutoCatch carries it out; FearMarks rings who it'd go for)
			windup = 0.3,
			range = 16,             -- studs: who he can target (he lunges further than the others)
			catchRange = 26,        -- includes a runner's travel during the windup
			dashSpeed = 70,         -- studs per second he lunges
			missDistance = 12,      -- studs he lunges after a miss (he overcommits)
		},
		-- A WEEPING EFFIGY just in front of him (pulled back out of walls and sanctuaries). It roams
		-- the maze at `speed` (in stop-and-go fits: ServerStorage.EffigyGait) and goes after survivors
		-- it sees itself (its own cone and ring, as a survivor's sight) or who are revealed. Whenever
		-- any survivor has it in their sight cone (not the ring), in a clear line, it's frozen: it
		-- doesn't move or see. Touching a survivor (frozen or not) slows them to `slow` x their speed
		-- and reveals them for `contactTime`, at most once per `contactCooldown` per survivor. At most
		-- `maxActive` of his: a new one replaces the oldest. They last until the round ends.
		Secondary = {
			id = "Carve", name = "Carve", cooldown = 20,
			blurb = "Carve a weeping effigy. It roams and hunts on its own, frozen while any survivor looks at it; its touch slows and reveals them.",
			maxActive = 3,
			placeDistance = 7,      -- studs in front of him
			speed = 20,             -- studs per second (survivors run 24 forward)
			slow = 0.8,             -- x a touched survivor's speed...
			contactTime = 2,        -- ...and revealed, for this many seconds
			contactRadius = 4.5,    -- studs (flat) that count as touching
			contactCooldown = 4,    -- seconds before the same survivor can be touched again
			bodyRadius = 2.5,       -- studs: how wide it is, for walls and corners
		},
		-- He picks one of his effigies (hold E to aim: the one nearest the aimed point is marked; E
		-- with no aim takes the one nearest the way he faces), watched or not, any distance. It
		-- cracks for `warning` seconds (a red eye opening in its face; survivors within threatRange
		-- see it through the fog, everyone hears it), while he stands crumbling where he cast it (a
		-- stun calls it off). Then he bursts out of it - the effigy is gone - and every survivor
		-- within stunRange who has him in their sight cone, in a clear line (not in a sanctuary, not
		-- encrypted), is stunned for `stun`. He can't move for `recovery`.
		Ultimate = {
			id = "Petrify", name = "Petrify", cooldown = 30,
			blurb = "Pick one of your effigies: it cracks, then you burst out of it, stunning survivors who are looking at you.",
			targeted = true,        -- (AbilityControls sends the point under the mouse)
			warning = 0.8,          -- seconds
			threatRange = 45,       -- studs: survivors this close see the cracking effigy through the fog
			stunRange = 80,         -- studs
			stun = 3,               -- seconds
			recovery = 0.4,         -- seconds
		},
	},
}
