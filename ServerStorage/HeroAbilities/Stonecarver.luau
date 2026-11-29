-- STONECARVER's abilities on the server (his numbers: ReplicatedStorage.HeroData.Stonecarver).
-- Each handler gets (ctx, cast): see Abilities for both.
--
-- SHATTER: auto-targeted (AutoCatch, as Devour and Tear Asunder). For now an ordinary catch.
-- CARVE: a Weeping Effigy just in front of him (ServerStorage.Effigies, reached through
-- ctx.match.effigies: requiring it here would loop back through MonsterAI to Abilities).
-- PETRIFY: not yet.

local AutoCatch = require(game:GetService("ServerStorage").AutoCatch)

local handlers = {}

local function flat(v) return v * Vector3.new(1, 0, 1) end

function handlers.Shatter(ctx, cast)
	return AutoCatch.run(ctx, cast)
end

-- Where the effigy goes: def.placeDistance ahead, short of any wall (its body's width clear), not
-- in a sanctuary; if even that's blocked, where he stands
local function placeFor(ctx, from, aim, def)
	local match = ctx.match
	local floorY = match.maze.floorY
	local eye = Vector3.new(from.X, floorY + 3, from.Z)
	local spot = from + aim * def.placeDistance
	local hit = workspace:Spherecast(eye, def.bodyRadius, aim * def.placeDistance, ctx.rayParams)
	if hit and hit.Instance.CanCollide then spot = from + aim * math.max(0, hit.Distance - 0.2) end
	spot = ctx.stopOutsideSanctuaries(from, spot)
	-- (he may be pressed against a wall already: the sweep starts inside it and misses it)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { match.maze.model }
	for _, part in workspace:GetPartBoundsInRadius(Vector3.new(spot.X, floorY + 3, spot.Z), def.bodyRadius * 0.8, params) do
		if part.CanCollide then return from end
	end
	return spot
end

function handlers.Carve(ctx, cast)
	local match, def = ctx.match, cast.def
	local effigies = match.effigies
	if not effigies then return false, "Can't carve here" end
	local at = cast.root and cast.root.Position or (cast.monster and cast.monster.pos)
	if not at then return false end
	local from = Vector3.new(at.X, match.maze.floorY, at.Z)
	if match.objectives:IsSafe(from) then return false, "Not in a sanctuary" end
	local aim = flat(cast.aim)
	aim = aim.Magnitude > 0.01 and aim.Unit or Vector3.new(0, 0, -1)
	local spot = placeFor(ctx, from, aim, def)
	local owner = cast.user or cast.monster
	local effigy = effigies:Add(owner, spot, aim, def, cast.hero.rigScale or 1)
	if not effigy then return false, "Can't carve" end
	ctx.fx:FireAllClients("Carve", cast.user and cast.user.UserId or 0, spot)
	return true
end

function handlers.Petrify()
	return false, "Not yet"
end

return handlers
