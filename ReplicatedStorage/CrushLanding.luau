-- WHERE THE MINOTAUR'S CRUSH LANDS, worked out the same way by the server (HeroAbilities.Minotaur,
-- which decides) and his player's computer (HeroVisuals.Minotaur's aiming preview, so the target
-- shows where he'll really land).
--
--   CrushLanding.find(from, want, def, mazeModel) -> point
--
-- The aimed point `want`, brought within def.range of `from`. If he can't stand there (inside a
-- wall or too close to one, in a sanctuary, outside the maze), the NEAREST spot he can stand on
-- within range instead (searched in rings out from the aim, up to SEARCH studs); failing that, the
-- aim pulled back toward him until he can, or where he is. Points keep from's height.
--
-- He can stand where the maze has no solid part within def.bodyRadius (a box at waist height:
-- walls, shut doors, sanctuary barriers) and the spot isn't in a sanctuary (ReplicatedStorage.Match
-- .Sanctuaries: their Min / Max corners).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CrushLanding = {}

local SEARCH = 24          -- studs out from the aim the nearest spot is looked for
local RING_STEP = 1        -- studs between the rings searched
local ARC_STEP = 2         -- studs (about) between the spots tried on a ring

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function inSanctuary(p)
	local match = ReplicatedStorage:FindFirstChild("Match")
	local folder = match and match:FindFirstChild("Sanctuaries")
	if not folder then return false end
	for _, info in folder:GetChildren() do
		local lo, hi = info:GetAttribute("Min"), info:GetAttribute("Max")
		if typeof(lo) == "Vector3" and typeof(hi) == "Vector3"
			and p.X >= lo.X and p.X <= hi.X and p.Z >= lo.Z and p.Z <= hi.Z then
			return true
		end
	end
	return false
end

function CrushLanding.canStand(p, def, mazeModel)
	local n, size = mazeModel:GetAttribute("Cells"), mazeModel:GetAttribute("CellSize")
	local floorY = mazeModel:GetAttribute("FloorY") or 0
	if n and size then
		local half = n * size / 2
		if math.abs(p.X) > half - def.bodyRadius or math.abs(p.Z) > half - def.bodyRadius then return false end
	end
	if inSanctuary(p) then return false end
	overlap.FilterDescendantsInstances = { mazeModel }
	local box = CFrame.new(p.X, floorY + 3, p.Z)
	for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(def.bodyRadius * 2, 4, def.bodyRadius * 2), overlap) do
		if part.CanCollide then return false end
	end
	return true
end

function CrushLanding.find(from, want, def, mazeModel)
	local offset = flat(want - from)
	if offset.Magnitude > def.range then offset = offset.Unit * def.range end
	local aim = from + offset
	if CrushLanding.canStand(aim, def, mazeModel) then return aim end
	-- the nearest spot he can stand on: ring by ring out from the aim, the first ring with one
	-- (on it, the spot nearest him)
	for r = RING_STEP, SEARCH, RING_STEP do
		local best, bestD = nil, math.huge
		local count = math.max(8, math.ceil(2 * math.pi * r / ARC_STEP))
		for i = 0, count - 1 do
			local a = i / count * 2 * math.pi
			local p = aim + Vector3.new(math.cos(a), 0, math.sin(a)) * r
			local d = flat(p - from).Magnitude
			if d <= def.range and d < bestD and CrushLanding.canStand(p, def, mazeModel) then
				best, bestD = p, d
			end
		end
		if best then return best end
	end
	-- nowhere near: pulled back toward him
	local steps = math.ceil(offset.Magnitude)
	for i = steps - 1, 1, -1 do
		local p = from + offset * (i / steps)
		if CrushLanding.canStand(p, def, mazeModel) then return p end
	end
	return from
end

return CrushLanding
