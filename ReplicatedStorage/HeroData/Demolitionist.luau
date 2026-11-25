return {
	name = "Demolitionist",
	presentation = "Demolitionist",
	role = "Survivor",
	abilities = {
		Primary = {
			id = "FlashGrenade", name = "Flash Grenade", cooldown = 12,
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
			id = "Breach", name = "Breach", cooldown = 25,
			targeted = true, surfaceTarget = true, range = 13, windup = 0.6,
		},
		Ultimate = {
			id = "Detonation", name = "Detonation", cooldown = 60,
			targeted = true, surfaceTarget = true, range = 13, defaultDistance = 5,
			placement = 1.5, armingDelay = 1, warning = 0.5, stunRadius = 25, stun = 2,
			maxActive = 1,
		},
	},
}
