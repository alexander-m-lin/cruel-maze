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

function FlashTrajectory.at(from, target, wallTop, def, t)
	local height = math.max(from.Y, wallTop + def.projectileRadius + def.lobClearance)
	local riseEnd, descentStart = def.lobRiseFraction, 1 - def.lobDescentFraction
	if t < riseEnd then
		local u = t / riseEnd
		local y = from.Y + (height - from.Y) * (1 - (1 - u)^2)
		return Vector3.new(from.X, y, from.Z)
	elseif t <= descentStart then
		local u = (t - riseEnd) / (descentStart - riseEnd)
		local at = from:Lerp(target, u * u * (3 - 2 * u))
		return Vector3.new(at.X, height, at.Z)
	else
		local u = (t - descentStart) / def.lobDescentFraction
		return Vector3.new(target.X, height + (target.Y - height) * u * u, target.Z)
	end
end

return FlashTrajectory
