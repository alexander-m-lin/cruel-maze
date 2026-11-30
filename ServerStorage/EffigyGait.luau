-- The Weeping Effigy's stop-and-go: it doesn't move at a steady speed but in random-length cycles.
-- A STOP: it halts dead (twitching where it stands, limbs left mid-stride). A GO: it lurches off at
-- a random speed in a random gait, until the next stop. The speeds and lengths average about its set
-- speed overall. The server moves an effigy at its speed x the multiplier; its "Style" attribute
-- tells each player's computer (EffigyAnimate) which gait to show.
--
--   local gait = EffigyGait.new(seed)
--   local multiplier, style = gait:Step(dt)   -- every frame

local EffigyGait = {}
EffigyGait.__index = EffigyGait

EffigyGait.STOP = { 0.15, 0.4 }      -- seconds stopped
EffigyGait.GO = { 0.6, 0.9 }         -- seconds going
EffigyGait.GO_SPEED = { 0.9, 1.9 }   -- a go's speed, x the set speed (with the stops: about 1 overall)
EffigyGait.EASE = 0.02               -- seconds to reach a go's speed, or to halt: abrupt
-- the gaits a go can be in, and how often (see EffigyAnimate)
EffigyGait.STYLES = { { "stagger", 0.25 }, { "hunch", 0.2 }, { "crawl", 0.35 }, { "bound", 0.2 } }

function EffigyGait.new(seed: number)
	local self = setmetatable({}, EffigyGait)
	self.rng = Random.new(seed)
	self.going = true
	self.left = 0                    -- (starts a stop on the first step)
	self.multiplier = 0
	self.target = 0
	self.style = "stagger"
	return self
end

function EffigyGait:Step(dt: number): (number, string)
	self.left -= dt
	if self.left <= 0 then
		local rng = self.rng
		self.going = not self.going
		if self.going then
			self.left = rng:NextNumber(EffigyGait.GO[1], EffigyGait.GO[2])
			self.target = rng:NextNumber(EffigyGait.GO_SPEED[1], EffigyGait.GO_SPEED[2])
			local r = rng:NextNumber()
			for _, style in EffigyGait.STYLES do
				r -= style[2]
				if r <= 0 then self.style = style[1] break end
			end
		else
			self.left = rng:NextNumber(EffigyGait.STOP[1], EffigyGait.STOP[2])
			self.target = 0
		end
	end
	self.multiplier += (self.target - self.multiplier) * math.min(1, dt / EffigyGait.EASE)
	return self.multiplier, self.style
end

return EffigyGait
