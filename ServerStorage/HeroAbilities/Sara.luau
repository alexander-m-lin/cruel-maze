-- SARA's abilities on the server (her numbers: ReplicatedStorage.HeroData.Sara).
-- Each handler gets (ctx, cast): see Abilities for both. Return true if it was used (the cooldown
-- starts), or false (and maybe a message for the player) if not.

local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")
local Config = require(game:GetService("ReplicatedStorage").Config)
local Pull = require(ServerStorage.Pull)
local WhipHit = require(ServerStorage.WhipHit)

local handlers = {}

-- WHIP: the first wall, relic or monster along the lash, out to its range (teammates aren't hit)
function handlers.Whip(ctx, cast)
	local match, user, root, aim, def = ctx.match, cast.user, cast.root, cast.aim, cast.def
	local maze = match.maze
	local hit = WhipHit.trace(maze, match.objectives, match.bodies and match.bodies() or match.monsters, root.Position, aim, def, ctx.rayParams)
	local tip = hit.tip
	ctx.fx:FireAllClients("Whip", user.UserId, Vector3.new(tip.X, maze.floorY, tip.Z), hit.kind)
	-- what happens once the lash gets there
	task.delay(math.min(hit.t, def.range) / def.speed, function()
		if ctx.match ~= match or ctx.rootOf(user) ~= root or user:GetAttribute("Seized") then return end
		local here = root.Position
		if hit.kind == "wall" or hit.kind == "relic" then
			-- you're pulled to it (stopping short of the wall, or beside the relic)
			local stopShort = hit.kind == "wall" and WhipHit.WALL_STOP_SHORT or 3.5
			Pull.character(user, tip - aim * stopShort, def.pullSpeed, "slide")
		elseif hit.kind == "monster" then
			local monster = hit.thing
			local to = ctx.stopOutsideSanctuaries(monster.pos, Vector3.new(here.X, maze.floorY, here.Z) + aim * 5)
			local seconds = monster:Pull(to, def.pullSpeed) or 0
			match.stun(monster, seconds + def.stun)        -- stunned while dragged, then for def.stun
		end
	end)
	if hit.kind == "miss" then return false end   -- a whiff: def.missCooldown instead (no message)
	return true
end

-- TREASURE HUNT: the nearest relic the survivors haven't spotted, within range
function handlers.TreasureHunt(ctx, cast)
	local match, user, root, def = ctx.match, cast.user, cast.root, cast.def
	local best, bestDist
	local function consider(relic)
		if relic.collected or relic.discovered then return end
		local d = ((relic.center - root.Position) * Vector3.new(1, 0, 1)).Magnitude
		if d <= def.range and (not bestDist or d < bestDist) then best, bestDist = relic, d end
	end
	for _, relic in match.maze.relics do consider(relic) end
	for _, relic in match.objectives.fakes do consider(relic) end
	if not best then return false, "No hidden relics nearby" end
	match.objectives:Discover(best)
	if typeof(user) == "table" and user.isBot then user.huntedRelic = best end
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("Role") == Config.Roles.Survivor then
			ctx.fx:FireClient(other, "TreasureHunt", user.UserId, best.center)
		end
	end
	return true
end

-- FLOURISH: she stands still for castTime ("CastingUntil": Movement.held), deflecting ordinary
-- catches the whole time ("DeflectUntil": Protection); when it ends, every monster in range of her
-- is stunned. A stun or a pull/knockback on her mid-spin ("StunnedUntil" past the spin's start, or
-- a "PullAt" since it) breaks it: no more deflecting, no stun, and everyone's computer is told
-- ("FlourishBroken"). (Crushed or out of the match before then: nothing.)
local function broken(user, startedAt)
	if (user:GetAttribute("StunnedUntil") or 0) > startedAt then return true end
	local pullAt = user:GetAttribute("PullAt")
	return pullAt ~= nil and pullAt >= startedAt
end

function handlers.Flourish(ctx, cast)
	local match, user, def = ctx.match, cast.user, cast.def
	local startedAt = workspace:GetServerTimeNow()
	local endsAt = startedAt + def.castTime
	user:SetAttribute("CastingUntil", endsAt)
	user:SetAttribute("DeflectUntil", endsAt)
	ctx.fx:FireAllClients("Flourish", user.UserId)
	task.spawn(function()
		local interrupted = false
		while workspace:GetServerTimeNow() < endsAt do
			task.wait()
			if ctx.match ~= match then return end
			if broken(user, startedAt) then
				interrupted = true
				break
			end
		end
		if (user:GetAttribute("CastingUntil") or 0) <= endsAt + 0.05 then user:SetAttribute("CastingUntil", nil) end
		if (user:GetAttribute("DeflectUntil") or 0) <= endsAt + 0.05 then user:SetAttribute("DeflectUntil", nil) end
		if interrupted then
			ctx.fx:FireAllClients("FlourishBroken", user.UserId)
			return
		end
		local root = ctx.rootOf(user)
		if ctx.match ~= match or not root or user:GetAttribute("Seized") then return end
		for _, monster in match.bodies and match.bodies() or match.monsters do   -- (effigies too)
			if monster.pos and ((monster.pos - root.Position) * Vector3.new(1, 0, 1)).Magnitude <= def.range then
				match.stun(monster, def.stun)
			end
		end
	end)
	return true
end

return handlers
