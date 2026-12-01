return {
	name = "Demolitionist",
	presentation = "Demolitionist",
	role = "Survivor",
	blurb = "Why take the long way round? The Demolitionist blinds pursuers with flashbangs and blasts fresh routes through solid stone, turning dead ends into exits.",   -- (the lobby shows these)
	abilities = {
		Primary = {
			id = "FlashGrenade", name = "Flash Grenade", cooldown = 6,
			blurb = "Lob a flashbang on a short fuse. Monsters caught in the blast are stunned and revealed.",
			targeted = true, facingOnButton = true, range = 26,
			fuse = 1.5, stunRadius = 18, stun = 0.5,
			revealRadius = 45, revealDuration = 2,
			travelRevealRadius = 4,
			lobDuration = 0.65, lobClearance = 4, landingSpeed = 48, landingDropSpeed = 20,
			lobRiseFraction = 0.25, lobDescentFraction = 0.25,
			gravity = 100, bounce = 0.8, projectileRadius = 0.55,
			monsterContactRadius = 2.4, monsterContactHeight = 6,
			physicsStep = 1 / 120,
		},
		Secondary = {
			-- no cast time: a charge goes on the wall (a red dot that pulses once, then twice) and
			-- blows it fuse seconds later. Aimed within aimForgiveness degrees of a wall it takes it.
			id = "Breach", name = "Breach", cooldown = 25,
			blurb = "Slap a charge on a wall. Moments later it blows, opening a brand-new path.",
			targeted = true, surfaceTarget = true, range = 13, fuse = 1, aimForgiveness = 40,
			pulses = { 0, 0.55, 0.78 },     -- seconds into the fuse the dot pulses
		},
		Ultimate = {
			-- THE BIG ONE: a bomb the size of a person, set down (against a wall if aimed at one) and
			-- set off with a second press: it blows that wall and knocks everyone in stunRadius
			-- (survivors and monsters, not through walls) up to knockback studs away; monsters are
			-- stunned too. (Its id stays "Detonation".)
			id = "Detonation", name = "The Big One", cooldown = 60,
			blurb = "Deploy a massive bomb, then detonate it on command. The blast levels the wall behind it and hurls back everyone nearby, friend or foe, stunning any monster caught in it.",
			targeted = true, surfaceTarget = true, range = 13, defaultDistance = 5,
			placement = 0.75, armingDelay = 1, warning = 0.5, stunRadius = 25, stun = 2,
			knockback = 16, knockbackMin = 7, knockSpeed = 70,
			maxActive = 1,
		},
	},
}
