local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local FlashTrajectory = require(game:GetService("ReplicatedStorage").FlashTrajectory)
local MazeBreach = require(ServerStorage.MazeBreach)

local handlers, charges = {}, {}

local function device(ctx, name, at, size, shape, color)
	local model = Instance.new("Model")
	model.Name = name
	local body = Instance.new("Part")
	body.Name = "Device"
	body.Anchored = true
	body.CanCollide, body.CanTouch, body.CanQuery = false, false, false
	body.Size, body.Shape, body.Color = size, shape, color
	body.Material = Enum.Material.Metal
	body.Position = at
	body.Parent = model
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = color, 8, 1.5
	light.Parent = body
	model.PrimaryPart = body
	CollectionService:AddTag(model, "DemolitionDevice")
	model.Parent = ctx.effects
	return model, body, light
end

local function active(match, ctx)
	return ctx.match == match and (not match.canPlay or match.canPlay())
end

local function canFinish(ctx, match, cast)
	return active(match, ctx) and cast.user.Parent and ctx.rootOf(cast.user) == cast.root
		and not cast.user:GetAttribute("Seized") and not cast.user:GetAttribute("Respawning")
end

local function blast(ctx, at, def)
	for _, monster in ctx.match.monsters do
		if monster.active and monster.pos then
			local offset = (monster.pos - at) * Vector3.new(1, 0, 1)
			if offset.Magnitude <= def.stunRadius and not ctx.wallBetween(at, monster.pos) then
				ctx.match.stun(monster, def.stun)
			end
		end
	end
end

local function reveal(ctx, at, def)
	local mark = Instance.new("Configuration")
	mark.Name = "FlashReveal"
	mark:SetAttribute("Center", at)
	mark:SetAttribute("Radius", def.revealRadius)
	mark:SetAttribute("Until", workspace:GetServerTimeNow() + def.revealDuration)
	mark.Parent = ctx.effects
	task.delay(def.revealDuration, function() mark:Destroy() end)
end

-- The server keeps monster positions at floor level. Check a body-sized capsule
-- at each position along this step of the grenade's flight, up to the first wall.
local function monsterContact(match, from, to, def, rays)
	local travel = to - from
	local flatTravel = Vector3.new(travel.X, 0, travel.Z)
	local lengthSquared = flatTravel:Dot(flatTravel)
	local radius = def.monsterContactRadius + def.projectileRadius
	local best, first
	for _, monster in match.monsters do
		if not monster.active or not monster.pos then continue end
		local t = lengthSquared > 0 and math.clamp((monster.pos - from):Dot(flatTravel) / lengthSquared, 0, 1) or 0.5
		if first and t >= first then continue end
		local point = from + travel * t
		local body = Vector3.new(monster.pos.X,
			math.clamp(point.Y, monster.pos.Y + 1, monster.pos.Y + def.monsterContactHeight), monster.pos.Z)
		local toward = body - point
		if toward.Magnitude <= radius and (toward.Magnitude < 0.001 or not workspace:Raycast(point, toward, rays)) then
			best, first = point, t
		end
	end
	return best
end

function handlers.FlashGrenade(ctx, cast)
	local match, def = ctx.match, cast.def
	local maze = match.maze
	local from = cast.root.Position
	local target = FlashTrajectory.target(from, cast.point, cast.aim, maze.floorY, maze.half, def)
	local wallTop = maze.floorY + maze.model:GetAttribute("WallHeight")
	local grenade, body = device(ctx, "FlashGrenade", from, Vector3.one * (def.projectileRadius * 2),
		Enum.PartType.Ball, Color3.fromRGB(122, 163, 172))
	grenade:SetAttribute("OwnerUserId", cast.user.UserId)
	grenade:SetAttribute("TravelRevealRadius", def.travelRevealRadius)
	ctx.fx:FireAllClients("DemolitionThrow", cast.user.UserId, target)
	local gravity = -Vector3.yAxis * def.gravity
	local rays = ctx.rayParams
	task.spawn(function()
		local at, velocity = from, Vector3.zero
		local simulated = 0
		local lobbing, contacted = true, false
		local started = os.clock()
		while simulated < def.fuse and not contacted do
			RunService.Heartbeat:Wait()
			if not grenade.Parent or not active(match, ctx) then return end
			local elapsed = math.min(os.clock() - started, def.fuse)
			while simulated < elapsed do
				local dt = math.min(def.physicsStep, elapsed - simulated)
				if lobbing then dt = math.min(dt, def.lobDuration - simulated) end
				simulated += dt
				local displacement
				if lobbing then
					local nextPoint = FlashTrajectory.at(from, target, wallTop, def, simulated / def.lobDuration)
					displacement = nextPoint - at
					velocity = displacement / dt
				else
					displacement = (velocity + gravity * (dt / 2)) * dt
					velocity += gravity * dt
				end
				local hit = displacement.Magnitude > 1e-5 and workspace:Spherecast(at, def.projectileRadius, displacement, rays)
				local nextAt = hit and (at + displacement.Unit * hit.Distance + hit.Normal * 0.025) or at + displacement
				local contact = monsterContact(match, at, nextAt, def, rays)
				if contact then
					at, contacted = contact, true
					break
				end
				at = nextAt
				local normal = hit and hit.Normal
				if lobbing and (hit or simulated >= def.lobDuration) then
					local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
					if simulated / def.lobDuration > 1 - def.lobDescentFraction then
						-- Descend straight down to clear a wall beside the landing point.
						-- Carry the throw's forward momentum into the first bounce.
						horizontal = ((target - from) * Vector3.new(1, 0, 1)) / def.lobDuration
					end
					if horizontal.Magnitude > def.landingSpeed then horizontal = horizontal.Unit * def.landingSpeed end
					velocity = horizontal + Vector3.yAxis * math.max(velocity.Y, -def.landingDropSpeed)
					lobbing = false
					if not normal then
						normal = Vector3.yAxis
						at += normal * 0.025
					end
				end
				if normal then
					velocity -= normal * ((1 + def.bounce) * math.min(velocity:Dot(normal), 0))
				end
			end
			body.Position = at
		end
		grenade:Destroy()
		blast(ctx, at, def)
		reveal(ctx, at, def)
		ctx.fx:FireAllClients("FlashBurst", cast.user.UserId, at, def.stunRadius)
	end)
	return true
end

local function hold(user, duration)
	user:SetAttribute("CastingUntil", workspace:GetServerTimeNow() + duration)
end

local function openWall(ctx, match, wall, user, allowDoor)
	local opened, at, size = MazeBreach.open(match, wall, allowDoor)
	if opened then ctx.fx:FireAllClients("BreachBurst", user.UserId, at, size) end
	return opened
end

function handlers.Breach(ctx, cast)
	local match, def = ctx.match, cast.def
	local wall, at = MazeBreach.aim(ctx, cast, def.range, true)
	if not wall then return false, "Aim at an adjacent interior wall or shut door" end
	hold(cast.user, def.windup)
	ctx.fx:FireAllClients("DemolitionPlant", cast.user.UserId, at, def.windup)
	task.delay(def.windup, function()
		if canFinish(ctx, match, cast) and MazeBreach.aim(ctx, cast, def.range, true) == wall then
			openWall(ctx, match, wall, cast.user, true)
		end
	end)
	return true
end

function handlers.Detonation(ctx, cast)
	local match, user, def = ctx.match, cast.user, cast.def
	local charge = charges[user]
	if charge then
		if not charge.model then return false, "Placing charge" end
		if charge.firing then return false, "Charge detonating" end
		if workspace:GetServerTimeNow() < charge.armedAt then return false, "Charge arming" end
		charge.firing = true
		user:SetAttribute("DetonationState", "Detonating")
		ctx.fx:FireAllClients("DetonationWarning", user.UserId, charge.at, def.stunRadius, def.warning)
		task.delay(def.warning, function()
			if charges[user] ~= charge or not active(match, ctx) or not user.Parent then return end
			-- Open the mounted wall first so the same blast reaches both sides.
			if charge.wall then openWall(ctx, match, charge.wall, user) end
			blast(ctx, charge.at, def)
			ctx.fx:FireAllClients("DetonationBurst", user.UserId, charge.at, def.stunRadius)
			ctx.setCooldown(user, "Ultimate", def.cooldown)
			charge.model:Destroy()
		end)
		return true, nil, 0
	end

	if def.maxActive < 1 then return false end
	local wall, at, normal = MazeBreach.aim(ctx, cast, def.range)
	if not wall then
		if not cast.point and (at - cast.root.Position).Magnitude > def.defaultDistance then
			at = cast.root.Position + cast.aim * def.defaultDistance
		end
		at = Vector3.new(at.X, match.maze.floorY + 0.42, at.Z)
	end
	charge = { at = at, wall = wall }
	charges[user] = charge
	hold(user, def.placement)
	user:SetAttribute("DetonationState", "Placing")
	ctx.fx:FireAllClients("DemolitionPlant", user.UserId, at, def.placement)
	task.delay(def.placement, function()
		if charges[user] ~= charge then return end
		if not canFinish(ctx, match, cast) then
			charges[user] = nil
			user:SetAttribute("DetonationState", nil)
			return
		end
		local model, body, light = device(ctx, "DemolitionCharge", at, Vector3.new(1.5, 0.9, 0.75),
			Enum.PartType.Block, Color3.fromRGB(183, 139, 54))
		if normal then body.CFrame = CFrame.lookAt(at, at + normal) end
		charge.model = model
		charge.armedAt = workspace:GetServerTimeNow() + def.armingDelay
		user:SetAttribute("DetonationState", "Arming")
		model.Destroying:Connect(function()
			if charges[user] ~= charge then return end
			charges[user] = nil
			user:SetAttribute("DetonationState", nil)
		end)
		task.delay(def.armingDelay, function()
			if not model.Parent or charges[user] ~= charge or charge.firing then return end
			body.Color = Color3.fromRGB(223, 58, 46)
			light.Color = body.Color
			user:SetAttribute("DetonationState", "Armed")
			ctx.fx:FireAllClients("DetonationArmed", user.UserId, at)
		end)
	end)
	return true, nil, 0
end

Players.PlayerRemoving:Connect(function(player)
	local charge = charges[player]
	if not charge then return end
	charges[player] = nil
	if charge.model then charge.model:Destroy() end
end)

return handlers
