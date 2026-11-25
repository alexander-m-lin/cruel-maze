-- First landing point and lob arc, shared by the throw and its aiming preview.
local FlashTrajectory = {}

function FlashTrajectory.target(from, point, direction, floor, half, def)
	local flat = Vector3.new(1, 0, 1)
	local offset = ((point or (from + direction * def.range)) - from) * flat
	local distance = offset.Magnitude
	if distance >= math.huge or distance ~= distance then
		offset = direction * def.range * flat
	elseif distance > def.range then
		offset = offset.Unit * def.range
	end
	local edge = half - def.projectileRadius
	return Vector3.new(math.clamp(from.X + offset.X, -edge, edge),
		floor + def.projectileRadius, math.clamp(from.Z + offset.Z, -edge, edge))
end

function FlashTrajectory.at(from, target, wallTop, clearance, t)
	local horizontal = from:Lerp(target, t ^ 1.5)
	local height = math.max(0, wallTop + clearance - (from.Y + target.Y) / 2)
	local y = from.Y + (target.Y - from.Y) * t + 4 * height * t * (1 - t)
	return Vector3.new(horizontal.X, y, horizontal.Z)
end

return FlashTrajectory
