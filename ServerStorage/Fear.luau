-- FEAR (Fear Eater's Instill Fear): marking a survivor as feared. Shared by the ability
-- (HeroAbilities.FearEater) and the dev Sandbox's "feared" spawns, so both are the same thing.
--
--   Fear.apply(survivor, def[, at])   -- def: Instill Fear's numbers (fearTime, fearSlow); at: server time
--   Fear.lastUntil(survivors, untilServer)   -- whoever's feared now stays feared (and revealed) until
--                                            then at least (Living Nightmare: see HeroAbilities.FearEater)
--
-- Feared = "FearedUntil" (server time), "FearSlow" (Movement slows them) and "RevealedUntil" (the
-- monster side sees them). Any dread they had is over.

local Fear = {}

function Fear.apply(survivor, def, at)
	at = at or workspace:GetServerTimeNow()
	survivor:SetAttribute("DreadUntil", nil)
	survivor:SetAttribute("FearSlow", def.fearSlow)
	survivor:SetAttribute("FearedUntil", math.max(survivor:GetAttribute("FearedUntil") or 0, at + def.fearTime))   -- (never shortened)
	survivor:SetAttribute("RevealedUntil", math.max(survivor:GetAttribute("RevealedUntil") or 0, at + def.fearTime))
end

function Fear.lastUntil(survivors, untilServer)
	local now = workspace:GetServerTimeNow()
	for _, survivor in survivors do
		local feared = survivor:GetAttribute("FearedUntil") or 0
		if feared > now and feared < untilServer then
			survivor:SetAttribute("FearedUntil", untilServer)
			survivor:SetAttribute("RevealedUntil", math.max(survivor:GetAttribute("RevealedUntil") or 0, untilServer))
		end
	end
end

return Fear
