local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local FlashTrajectory = require(game:GetService("ReplicatedStorage").FlashTrajectory)
local MazeBreach = require(ServerStorage.MazeBreach)
local Pull = require(ServerStorage.Pull)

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
	for _, monster in ctx.match.bodies and ctx.match.bodies() or ctx.match.monsters do   -- (effigies too)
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
	for _, monster in match.bodies and match.bodies() or match.monsters do   -- (effigies too)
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

-- BREACH: no cast time. A charge goes on the wall at once (players' computers draw it: a red dot
-- pulsing at def.pulses) and blows it def.fuse later, wherever the Demolitionist has gone by then.
function handlers.Breach(ctx, cast)
	local match, def = ctx.match, cast.def
	local wall, at, normal = MazeBreach.aim(ctx, cast, def.range, true, def.aimForgiveness)
	if not wall then return false, "Aim at an adjacent interior wall or shut door" end
	ctx.fx:FireAllClients("BreachFuse", cast.user.UserId, at - normal * 0.5, normal, def.fuse)
	task.delay(def.fuse, function()
		if active(match, ctx) and wall.Parent then openWall(ctx, match, wall, cast.user, true) end
	end)
	return true
end

---------------------------------------------------------------- The Big One
-- The bomb: a bundle of seven big sticks of dynamite on a pallet, bound with iron bands, a detonator
-- box strapped to its front with a lamp (the "Device" part: amber while arming, red once armed) and
-- a wick on top. About the size of a person. `base` is the floor point under its middle; it faces
-- `facing` (its front, with the detonator, toward it).
local DYNAMITE = Color3.fromRGB(196, 44, 36)
local IRON = Color3.fromRGB(38, 36, 40)
local WOOD = Color3.fromRGB(124, 92, 58)
local BOMB_RADIUS = 1.9        -- studs, from its middle to its outer edge

local function bomb(ctx, base, facing)
	local model = Instance.new("Model")
	model.Name = "DemolitionCharge"
	local frame = CFrame.lookAt(base, base + facing)
	local function part(name, size, offset, color, material, shape, turn)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = name, size, color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Shape = shape or Enum.PartType.Block
		p.CFrame = frame * CFrame.new(offset) * (turn or CFrame.identity)
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		p.Parent = model
		return p
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))      -- (a cylinder's length is along X)
	part("Pallet", Vector3.new(3.8, 0.35, 3.8), Vector3.new(0, 0.175, 0), WOOD, Enum.Material.WoodPlanks)
	local sticks = { Vector3.zero }
	for i = 0, 5 do
		local a = i * math.pi / 3
		table.insert(sticks, Vector3.new(math.cos(a), 0, math.sin(a)) * 1.08)
	end
	for _, at in sticks do
		part("Dynamite", Vector3.new(4.3, 1.08, 1.08), at + Vector3.new(0, 0.35 + 2.15, 0), DYNAMITE, nil, Enum.PartType.Cylinder, upright)
		part("Cap", Vector3.new(0.08, 0.9, 0.9), at + Vector3.new(0, 4.69, 0), Color3.fromRGB(232, 206, 160), nil, Enum.PartType.Cylinder, upright)
	end
	for _, y in { 1.35, 3.65 } do
		part("Band", Vector3.new(0.4, 3.4, 3.4), Vector3.new(0, y, 0), IRON, Enum.Material.Metal, Enum.PartType.Cylinder, upright)
	end
	part("Detonator", Vector3.new(1.7, 1.15, 0.55), Vector3.new(0, 2.5, -1.85), IRON, Enum.Material.Metal)
	part("Dial", Vector3.new(0.08, 0.5, 0.5), Vector3.new(-0.35, 2.4, -2.14), Color3.fromRGB(220, 220, 200), nil, Enum.PartType.Cylinder, CFrame.Angles(0, math.rad(90), 0))
	part("Wire", Vector3.new(0.1, 1.6, 0.1), Vector3.new(0.6, 3.5, -1.75), Color3.fromRGB(230, 190, 40), nil, nil, CFrame.Angles(math.rad(-15), 0, 0))
	part("Wick", Vector3.new(1.1, 0.14, 0.14), Vector3.new(0.3, 5.0, 0), IRON, nil, Enum.PartType.Cylinder, CFrame.Angles(0, 0, math.rad(55)))
	local lamp = part("Device", Vector3.one * 0.42, Vector3.new(0.4, 2.65, -2.12), Color3.fromRGB(255, 170, 40), Enum.Material.Neon, Enum.PartType.Ball)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = lamp.Color, 10, 2
	light.Parent = lamp
	model.PrimaryPart = lamp
	CollectionService:AddTag(model, "DemolitionDevice")
	model.Parent = ctx.effects
	return model, lamp, light
end

-- Knocked back by the blast: everyone in reach (survivors, bots and monsters alike, not through a
-- wall) is thrown straight away from it, further the nearer they were (def.knockback down to
-- def.knockbackMin at the edge), stopping short of walls (and monsters short of sanctuaries).
-- Monsters are stunned while they fly and for def.stun after; survivors only fly.
local function knockAway(ctx, at, def)
	local match = ctx.match
	local floorY = match.maze.floorY
	local flat = Vector3.new(1, 0, 1)
	local function landing(pos)
		local offset = (pos - at) * flat
		local d = offset.Magnitude
		local direction = d > 0.2 and offset.Unit or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
		local distance = def.knockbackMin + (def.knockback - def.knockbackMin) * (1 - math.clamp(d / def.stunRadius, 0, 1))
		local from = Vector3.new(pos.X, floorY + 3, pos.Z)
		local hit = workspace:Spherecast(from, 1.2, direction * distance, ctx.rayParams)
		if hit then distance = math.max(0, hit.Distance - 0.5) end
		return Vector3.new(pos.X, floorY, pos.Z) + direction * distance
	end
	local function inReach(pos)
		return ((pos - at) * flat).Magnitude <= def.stunRadius and not ctx.wallBetween(at, pos)
	end
	for _, monster in match.bodies and match.bodies() or match.monsters do   -- (effigies too)
		if monster.active and monster.pos and inReach(monster.pos) then
			local to = ctx.stopOutsideSanctuaries(monster.pos, landing(monster.pos))
			local seconds = monster:Pull(to, def.knockSpeed) or 0
			match.stun(monster, seconds + def.stun)
		end
	end
	for _, survivor in match.survivors() do
		local root = ctx.rootOf(survivor)
		if root and not survivor:GetAttribute("Seized") and not survivor:GetAttribute("Respawning") and inReach(root.Position) then
			Pull.character(survivor, landing(root.Position), def.knockSpeed)
		end
	end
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
			knockAway(ctx, charge.at, def)
			ctx.fx:FireAllClients("DetonationBurst", user.UserId, charge.at, def.stunRadius)
			ctx.setCooldown(user, "Ultimate", def.cooldown)
			charge.model:Destroy()
		end)
		return true, nil, 0
	end

	if def.maxActive < 1 then return false end
	local floorY = match.maze.floorY
	local wall, at, normal = MazeBreach.aim(ctx, cast, def.range)
	local base, facing
	if wall then
		-- stood on the floor with its back against the wall
		base = Vector3.new(at.X, floorY, at.Z) + normal * (BOMB_RADIUS + 0.15 - 0.55)
		facing = normal
	else
		if not cast.point and (at - cast.root.Position).Magnitude > def.defaultDistance then
			at = cast.root.Position + cast.aim * def.defaultDistance
		end
		base = Vector3.new(at.X, floorY, at.Z)
		local toward = (cast.root.Position - base) * Vector3.new(1, 0, 1)   -- (its detonator toward you)
		facing = toward.Magnitude > 0.1 and toward.Unit or -cast.aim
	end
	at = base + Vector3.new(0, 2.5, 0)
	charge = { at = at, wall = wall }
	charges[user] = charge
	hold(user, def.placement)
	user:SetAttribute("DetonationState", "Placing")
	user:SetAttribute("DetonationAt", at)          -- (where it stands: for survivor bots, BotAbilities)
	ctx.fx:FireAllClients("DemolitionPlant", user.UserId, at, def.placement)
	task.delay(def.placement, function()
		if charges[user] ~= charge then return end
		if not canFinish(ctx, match, cast) then
			charges[user] = nil
			user:SetAttribute("DetonationState", nil)
			user:SetAttribute("DetonationAt", nil)
			return
		end
		local model, body, light = bomb(ctx, base, facing)
		charge.model = model
		charge.armedAt = workspace:GetServerTimeNow() + def.armingDelay
		user:SetAttribute("DetonationState", "Arming")
		model.Destroying:Connect(function()
			if charges[user] ~= charge then return end
			charges[user] = nil
			user:SetAttribute("DetonationState", nil)
			user:SetAttribute("DetonationAt", nil)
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
