-- The Weeping Effigy's lurching pace: it doesn't move at a steady speed but in fits, bursts and
-- stalls, so its approach is hard to judge. The server moves an effigy at its speed x surge(t, seed);
-- its body on each player's computer (EffigyAnimate) follows that movement, so the limbs lurch with it.
--
-- Time is cut into beats of about BEAT seconds (jittered, so there's no steady rhythm). Each beat is
-- one of the PACES, chosen by chance from the effigy's seed and the beat's number (so it's the same
-- answer for the same moment), and the speed moves to the new beat's pace in the first EASE of it:
-- fast, so it lurches rather than accelerates.

local EffigyGait = {}

EffigyGait.BEAT = 0.42
EffigyGait.EASE = 0.3          -- of a beat
-- { multiplier, chance }: the multipliers average about 1, so the effigy keeps its set speed overall
EffigyGait.PACES = {
	{ 0.25, 0.25 },   -- stall: nearly stops, twitching
	{ 1.0, 0.45 },    -- stride
	{ 1.5, 0.30 },    -- lurch forward
}

local function paceOf(seed, beat)
	local r = Random.new(seed * 100003 + beat):NextNumber()
	for _, pace in EffigyGait.PACES do
		r -= pace[2]
		if r <= 0 then return pace[1] end
	end
	return 1
end

-- The speed multiplier at time t (seconds, e.g. workspace:GetServerTimeNow()) for the effigy with
-- this seed (an integer)
function EffigyGait.surge(t: number, seed: number): number
	local warped = t / EffigyGait.BEAT + 0.35 * math.sin(t * 1.7 + seed)
	local beat = math.floor(warped)
	local into = (warped - beat) / EffigyGait.EASE
	local now, before = paceOf(seed, beat), paceOf(seed, beat - 1)
	local k = math.clamp(into, 0, 1)
	k = k * k * (3 - 2 * k)
	return before + (now - before) * k
end

return EffigyGait
