-- STONECARVER's abilities on the server (his numbers: ReplicatedStorage.HeroData.Stonecarver).
-- Each handler gets (ctx, cast): see Abilities for both.
--
-- SHATTER: auto-targeted (AutoCatch, as Devour and Tear Asunder); the execution is his kill
-- (HeroData's `kill`, drawn by HeroVisuals.Stonecarver).
-- CARVE: a Weeping Effigy just in front of him (ServerStorage.Effigies, reached through
-- ctx.match.effigies: requiring it here would loop back through MonsterAI to Abilities).
-- PETRIFY: one of his effigies is locked (it stops; "PetrifyAt" etc. on it: it cracks), he's held
-- crumbling where he stands (monster:PetrifyStart); after def.warning he's put where it was
-- (monster:PetrifyArrive), it's gone, and survivors looking at him are stunned. A stun on him in
-- the warning calls it off (the effigy carries on; the cooldown is spent).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AutoCatch = require(game:GetService("ServerStorage").AutoCatch)
local Config = require(ReplicatedStorage.Config)
local Protection = require(ReplicatedStorage.Protection)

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

-- which of his effigies: the one nearest the aimed point, else nearest the way he faces
local function pickEffigy(effigies, owner, from, aim, point)
	local best, bestScore
	for _, e in effigies.list do
		if e.owner ~= owner or not e.active or e.petrifying then continue end
		local score
		if point then
			score = flat(e.pos - point).Magnitude
		else
			local to = flat(e.pos - from)
			score = to.Magnitude > 0.1 and -to.Unit:Dot(aim) or 0       -- (smallest angle off his facing)
		end
		if not bestScore or score < bestScore then best, bestScore = e, score end
	end
	return best
end

function handlers.Petrify(ctx, cast)
	local match, def, monster = ctx.match, cast.def, cast.monster
	local effigies = match.effigies
	if not (effigies and monster and monster.PetrifyStart and monster.pos) or not monster.active then return false end
	local owner = cast.user or cast.monster
	local aim = flat(cast.aim)
	aim = aim.Magnitude > 0.01 and aim.Unit or Vector3.new(0, 0, -1)
	local effigy = pickEffigy(effigies, owner, monster.pos, aim, cast.point and flat(cast.point) + Vector3.new(0, monster.pos.Y, 0))
	if not effigy then return false, "No effigy to go to" end
	local castClock = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	effigy:Petrify(def, serverNow)
	monster:PetrifyStart(effigy.pos, def)
	ctx.fx:FireAllClients("PetrifyCast", cast.user and cast.user.UserId or 0, effigy.pos)
	task.delay(def.warning, function()
		if ctx.match ~= match then return end
		-- stunned in the warning (or the effigy's gone): called off
		if (monster.stunUntil or 0) > castClock or not monster.active or not effigy.active then
			effigy:PetrifyCancel()
			monster:PetrifyCancel()
			return
		end
		local to = effigy.pos
		local facing = effigy.facing
		effigy:Destroy()
		monster:PetrifyArrive(to, facing, def)
		-- everyone looking at him as he bursts out: stunned
		local now = workspace:GetServerTimeNow()
		local objectives = match.objectives
		local stunned = {}
		for _, survivor in match.survivors() do
			local root = ctx.rootOf(survivor)
			if not root or survivor:GetAttribute("Seized") or survivor:GetAttribute("Respawning") then continue end
			if Protection.encrypted(survivor) or objectives:IsSafe(root.Position) then continue end
			local offset = flat(to - root.Position)
			if offset.Magnitude > def.stunRange then continue end
			local look = flat(root.CFrame.LookVector)
			if offset.Magnitude > 0.5 and look.Magnitude > 0.01
				and math.deg(math.acos(math.clamp(offset.Unit:Dot(look.Unit), -1, 1))) > Config.VIEW_CONE / 2 then continue end
			if ctx.wallBetween(root.Position, to) then continue end
			survivor:SetAttribute("StunnedUntil", math.max(survivor:GetAttribute("StunnedUntil") or 0, now + def.stun))
			table.insert(stunned, survivor.UserId)
		end
		ctx.fx:FireAllClients("PetrifyBurst", cast.user and cast.user.UserId or 0, to, table.concat(stunned, ","))
	end)
	return true
end

return handlers
