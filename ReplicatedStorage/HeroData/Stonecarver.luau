-- STONECARVER, monster: a living stone sculptor, an ancient weathered Greek of dark stone with red
-- eyes, hammer in one hand and chisel in the other. He fills the maze with his unfinished work.
-- His abilities are carried out in ServerStorage.HeroAbilities.Stonecarver (the effigies themselves
-- in ServerStorage.Effigies); his body is ServerStorage.StonecarverRig (concept B), moved and
-- animated by MonsterAnimate's own gait for now (no HeroVisuals module yet).
--
-- Shatter (left click, auto-targeted) is his catch: for now an ordinary catch with the stand-in's
-- kill (the shattering execution comes later). Carve makes a Weeping Effigy that roams the maze,
-- freezing whenever a survivor looks at it, slowing and revealing those it touches. Petrify (E) is
-- still to come. The full spec and the decisions: docs/stonecarver.md.

return {
	name = "Stonecarver",
	title = "Sculptor",
	role = "Monster",
	rig = "StonecarverRig",    -- ServerStorage model
	rigScale = 1.25,           -- (as the Minotaur: he looms; his effigies are scaled the same)
	lunge = false,             -- no stand-in lunge: Shatter is the catch

	abilities = {
		-- AUTO-TARGETED (left click), as Tear Asunder: the nearest survivor he can see in front of
		-- him within `range`; `windup`, then caught if still within catchRange in a clear line.
		Primary = {
			id = "Shatter", name = "Shatter", cooldown = 5,
			autoTarget = true,      -- (AutoCatch carries it out; FearMarks rings who it'd go for)
			windup = 0.3,
			range = 8,              -- studs: who he can target
			catchRange = 16,        -- includes a runner's travel during the windup
			dashSpeed = 70,         -- studs per second he lunges
			missDistance = 8,       -- studs he lunges after a miss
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
			maxActive = 3,
			placeDistance = 7,      -- studs in front of him
			speed = 20,             -- studs per second (survivors run 24 forward)
			slow = 0.8,             -- x a touched survivor's speed...
			contactTime = 2,        -- ...and revealed, for this many seconds
			contactRadius = 4.5,    -- studs (flat) that count as touching
			contactCooldown = 4,    -- seconds before the same survivor can be touched again
			bodyRadius = 2.5,       -- studs: how wide it is, for walls and corners
		},
		-- (to come: teleport to an effigy and stun those looking at him as he bursts out)
		Ultimate = {
			id = "Petrify", name = "Petrify", cooldown = 60,
			notYet = true,
		},
	},
}
