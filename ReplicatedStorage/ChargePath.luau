-- THE MINOTAUR'S CHARGE PATH: a charge runs straight until a wall stops it, or glances off a wall it
-- meets at a shallow angle (a RICOCHET) and runs on the reflected way. So its path is a list of floor
-- points: where he sets off, each ricochet, where he stops. The server plans it
-- (HeroAbilities.Minotaur) and publishes it on his body as "ChargePath" (a string: encode/decode);
-- his player's computer carries him along it (MonsterControls) and everyone's draws the lane
-- (HeroVisuals.Minotaur).
--
--   ChargePath.encode(points) -> string           ChargePath.decode(text, y) -> points (at height y)
--   ChargePath.length(points)                      -- studs along it
--   ChargePath.at(points, s) -> point, dir, leg    -- s studs along it (clamped); dir: that leg's way
--   ChargePath.project(points, p) -> s             -- how far along it the nearest point to p is
--   ChargePath.cut(points, p) -> points            -- it, ending at the nearest point to p

local ChargePath = {}

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

function ChargePath.encode(points)
	local parts = table.create(#points)
	for i, p in points do parts[i] = string.format("%.2f,%.2f", p.X, p.Z) end
	return table.concat(parts, ";")
end

function ChargePath.decode(text, y)
	local points = {}
	if typeof(text) ~= "string" then return points end
	for x, z in string.gmatch(text, "([%-%d%.]+),([%-%d%.]+)") do
		table.insert(points, Vector3.new(tonumber(x), y or 0, tonumber(z)))
	end
	return points
end

function ChargePath.length(points)
	local total = 0
	for i = 2, #points do total += flat(points[i] - points[i - 1]).Magnitude end
	return total
end

-- the way leg i (from point i to point i + 1) goes, or nil if it's too short to say
local function legDir(points, i)
	local d = flat(points[i + 1] - points[i])
	return d.Magnitude > 0.01 and d.Unit or nil
end

function ChargePath.at(points, s)
	local n = #points
	if n == 0 then return Vector3.zero, Vector3.new(0, 0, -1), 0 end
	local lastDir = Vector3.new(0, 0, -1)
	for i = 1, n - 1 do
		local length = flat(points[i + 1] - points[i]).Magnitude
		lastDir = legDir(points, i) or lastDir
		if s <= length or i == n - 1 then
			local k = length > 0.01 and math.clamp(s / length, 0, 1) or 1
			return points[i]:Lerp(points[i + 1], k), lastDir, i
		end
		s -= length
	end
	return points[n], lastDir, math.max(1, n - 1)
end

function ChargePath.project(points, p)
	local best, bestS, walked = math.huge, 0, 0
	for i = 1, #points - 1 do
		local a, b = flat(points[i]), flat(points[i + 1])
		local length = (b - a).Magnitude
		local along = length > 0.01 and math.clamp((flat(p) - a):Dot((b - a).Unit), 0, length) or 0
		local closest = length > 0.01 and a + (b - a).Unit * along or a
		local d = (flat(p) - closest).Magnitude
		if d < best then best, bestS = d, walked + along end
		walked += length
	end
	return bestS
end

function ChargePath.cut(points, p)
	if #points < 2 then return points end
	local point, _, leg = ChargePath.at(points, ChargePath.project(points, p))
	local out = table.move(points, 1, leg, 1, {})
	table.insert(out, Vector3.new(point.X, points[1].Y, point.Z))
	return out
end

return ChargePath
