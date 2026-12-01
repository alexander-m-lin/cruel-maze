-- RAIDER, survivor kit. The stable kit ID is Sara. Her abilities are carried out in ServerStorage.HeroAbilities.Sara and drawn by
-- StarterPlayerScripts.HeroEffects (still the older single script; it moves into HeroVisuals.Sara
-- next). Tune the numbers here.

return {
	name = "Raider",
	presentation = "Raider",
	role = "Survivor",
	blurb = "A fearless relic hunter who treats the maze as her playground. Raider swings across corridors on her whip, sniffs out treasure before anyone else, and makes any monster that gets too close regret it.",   -- (the lobby shows these)
	abilities = {
		-- Lash the whip out the way you face. The first thing it meets: a wall or a relic pulls
		-- you to it; a monster is pulled to you and stunned (teammates aren't hit: it passes them).
		Primary = {
			id = "Whip", name = "Whip", cooldown = 5,
			blurb = "Crack your whip forward. Latch onto a wall or relic to swing yourself to it, or snare a monster to yank it in and stun it.",
			missCooldown = 2,      -- hits nothing at all (a whiff): ready again sooner
			range = 39,            -- studs
			speed = 140,           -- studs per second the lash travels (out; it comes back faster)
			pullSpeed = 70,        -- studs per second whoever's pulled travels
			stun = 1,              -- seconds a monster is stunned (after the pull)
			monsterHitRadius = 5,  -- how close to the lash (studs, either side) a monster must be to be hit...
			relicHitRadius = 2.5,  -- ...or a relic (and nothing counts behind a wall)
			tipBonusRadius = 2,   -- wider hitbox at the tip, with up to this much extra reach
		},
		-- Find the nearest relic your team hasn't spotted yet (real or false) within range:
		-- it's spotted, as if you'd seen it.
		Secondary = {
			id = "TreasureHunt", name = "Treasure hunt", cooldown = 15,
			blurb = "Trust your instincts: reveal the nearest relic your team hasn't found yet.",
			range = 110,           -- studs, straight line
			missCooldown = 3,      -- nothing in range: try again sooner
		},
		-- Spin the whip overhead, standing still (a ring on the floor shows its reach). While she
		-- spins, a monster's ordinary catch on her (Devour, Tear Asunder, a lunge or touch) is
		-- deflected (Protection: no stun for it, only sparks); when the spin ends, every monster
		-- within range is stunned. Nothing else is stopped: the Charge still tramples her, and a stun
		-- or knockback mid-spin (Crush, The Big One...) breaks the spin (no stun goes out).
		Ultimate = {
			id = "Flourish", name = "Flourish", cooldown = 60,
			blurb = "Plant your feet and spin your whip overhead, deflecting any monster that tries to grab you. When the spin ends, every monster nearby is stunned.",
			castTime = 1,          -- seconds she stands still, spinning and deflecting
			range = 20,            -- studs
			stun = 2.5,            -- seconds, from the end of the spin
		},
	},
}
