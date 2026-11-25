-- Shared by the whip cast and the Raider bot's check for a wall grapple.
local WhipHit = {}
WhipHit.WALL_STOP_SHORT = 2.5

function WhipHit.trace(maze, objectives, monsters, position, aim, def, rays)
	local origin = Vector3.new(position.X, maze.floorY + 3, position.Z)
	local wall = workspace:Raycast(origin, aim * def.range, rays)
	local reach = wall and wall.Distance or def.range
	local tip = origin + aim * reach
	local hit = { kind = wall and "wall" or "miss", t = reach, tip = tip, normal = wall and wall.Normal }
	local function consider(kind, p, radius, thing)
		local offset = Vector3.new(p.X - origin.X, 0, p.Z - origin.Z)
		local t = offset:Dot(aim)
		if t <= 0.5 or (wall and t >= reach) or t > reach + def.tipBonusRadius then return end
		local side = offset - aim * t
		local shaftHit = t <= reach and side.Magnitude <= radius
		if shaftHit then
			if side.Magnitude > 0.5 and workspace:Raycast(origin + aim * t, side, rays) then return end
		else
			-- The lash has a wider bulb at its tip, with only a little extra reach.
			if (offset - aim * reach).Magnitude > radius + def.tipBonusRadius then return end
			if workspace:Raycast(origin, offset, rays) then return end
		end
		if hit.kind == "miss" or t < hit.t then
			hit = { kind = kind, t = t, tip = origin + aim * math.min(t, reach), thing = thing }
		end
	end
	for _, monster in monsters do
		if monster.pos then consider("monster", monster.pos, def.monsterHitRadius, monster) end
	end
	for _, relic in maze.relics do
		if not relic.collected then consider("relic", relic.center, def.relicHitRadius, relic) end
	end
	for _, relic in objectives.fakes do
		consider("relic", relic.center, def.relicHitRadius, relic)
	end
	return hit
end

return WhipHit
