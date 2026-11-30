-- STONECARVER on players' computers: how his body moves (MonsterAnimate slides it into place and
-- calls `animate` here every frame), and how his abilities look. Procedural, like the Minotaur's:
-- each frame works out the joints' Transforms. His numbers and the kill's timing: HeroData.Stonecarver.
--
--   WALKING  - heavy and deliberate: long slow strides (feet placed by IK, so they don't slide),
--              the body sinking onto each step, a slight stoop, the hammer (right) and chisel (left)
--              carried low with little swing, the head turning slowly as if studying everything.
--              Chasing ("Mode" chase), he leans in with the hammer cocked at his shoulder.
--   SHATTER  - ("DevourAt"/"DevourGo", as Devour) the windup raises the hammer high, the chisel
--              forward; he throws himself into the lunge, the chisel fist driving ahead, and the
--              one he catches is slammed off their feet, face first, starting the kill.
--   THE KILL - ("KillStart"/"KillVictim") he knocks them face down on the floor before him, head
--              away from him; they look up, push themselves up a little on the left arm and reach
--              out along the floor with the right, trembling. He crouches over them, his left fist
--              holding the iron stake overhand, its edge on the back of their head, raises the
--              hammer high and brings its face down on the stake's top (both arms by IK: reachArm):
--              a clang, and they shatter into pieces (Victims.shatter) flying away from him, gone
--              after DEBRIS_TIME.
--   CARVE    - ("Carve" from the server) a burst of stone dust where the effigy appears, a scrape.
--   PETRIFY  - ("PetrifyAt" on his body) he shudders where he stands, crumbling: grit pouring off
--              him; ("PetrifyArrive") he's at the effigy (which EffigyAnimate bursts apart), flung
--              upright with his arms out, a burst of dust and rubble. Survivors stunned by it get the
--              usual stars (HeroEffects).
--   AIMING PETRIFY - (hold E) a ring round the effigy of his nearest the aimed point, drawn above
--              the fog and the walls.
--   SOUNDS   - (ReplicatedStorage.Sounds) a heavy step, the chisel's clang and the shatter, Carve's
--              scrape, Petrify's crumble and burst (the effigy's crack: EffigyAnimate).
--
-- Joints (ServerStorage.StonecarverRig: concept B, an R15 avatar): AnimationConstraints (kinematic)
-- named as R15's Motor6Ds, frames lined up with the body (facing -Z): about X a hanging limb swings
-- forward (+) and an upright torso tips back (+); about Z the left limb goes out with -. The
-- shoulders' attachments sit under the torso's skinning bones (LeftClavicle, RightClavicle). His
-- hands are fists (tools/meshes/stonecarver_fists.luau) round a wooden-handled iron hammer (right)
-- and an iron stake held overhand, his chisel (left; its edge the attachment "Tip"): plain parts
-- welded on (tools/meshes/stonecarver_tools.luau).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local Characters = require(ReplicatedStorage:WaitForChild("Characters"))
local Sounds = require(ReplicatedStorage:WaitForChild("Sounds"))
local Victims = require(script.Parent.Parent:WaitForChild("Victims"))
local FxKit = require(script.Parent.Parent:WaitForChild("FxKit"))

local HERO = Heroes.list.Stonecarver
local K = HERO.kill
local PETRIFY = HERO.abilities.Ultimate
local player = Players.LocalPlayer
local fxEvent = Net.event("AbilityFx")

---------------------------------------------------------------- tuning
local STRIDE_SWING = 0.36   -- radians a leg swings at walking pace (the stride follows)
local FULL_SPEED   = 22     -- speed counted as full pace
local LIFT         = 0.1    -- how high a stepping foot lifts (of the leg's length)
local STOOP        = 0.12   -- radians he stoops forward walking...
local CHASE_LEAN   = 0.22   -- ...and leaning in, chasing
local SINK         = 0.035  -- (of the leg's length) how far he sinks onto each step: weight
local ARM_SWING    = 0.12   -- radians the arms swing (heavy, the tools held)
local REACH_EASE   = 3      -- how quickly the chase pose comes and goes
local SHATTER_SPEED = 22    -- how fast the pieces fly
local VICTIM_BACK  = 0.55   -- studs from the floor to a lying victim's root (their body's thickness)
local KNOCK_LIFT   = 0.6    -- studs a victim is lifted off their feet as he slams into them
-- The victim, face down: after the knock they rise into this over PRONE_RISE seconds, then hold
local PRONE_RISE  = 0.3
local PRONE_ARCH  = 0.4     -- radians their upper body is pushed up off the floor (at the waist)
local PRONE_TWIST = 0.2     -- radians their upper body turns, the reaching (right) shoulder ahead
-- THE KILL's pose, bent over them (limb angles from hanging straight down, + forward). His arms
-- reach by IK (reachArm): the stake's edge onto the back of their head, the hammer's face onto the
-- stake's top.
local KILL_STOOP = 1.15        -- radians his torso bends forward...
local KILL_TURN = 0.1          -- ...and turns to his left
local KILL_CROUCH = 0.56       -- (of the leg's length) how low he gets
local KILL_FOOT_OUT = -0.12    -- (of the leg's length) his left foot set out, clear of their legs
local KILL_REACH = 0.68        -- (of the leg's length) how far ahead of him their head lies
local STAKE_LEAN = 0.15        -- radians the stake's top leans back toward him
local HAMMER_TILT = 0.35       -- radians the hammer's face turns away from his shoulder (its swing)
local ELBOW_POLE = Vector3.new(1, 0.3, 0.8)  -- (his torso's space, the right arm's; mirrored for the
                               -- left) the way the elbows point: out, a little up, back
local KILL_HAMMER_UP = 3.0     -- the hammer arm raised straight up before the blow...
local KILL_HAMMER_WRIST_UP = -0.6  -- ...the wrist cocked back
local DUST = Color3.fromRGB(150, 144, 136)
local RED = Color3.fromRGB(255, 45, 30)
local ABOVE_FOG = 1.3

local function lerp(a, b, t) return a + (b - a) * t end
local function smooth(x) x = math.clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function ang(v: Vector2) return math.atan2(v.X, -v.Y) end
local function dir(a) return Vector2.new(math.sin(a), -math.cos(a)) end

-- two bones from origin toward target (lengths a, b): their angles (bend +1: the joint forward)
local function ik(origin: Vector2, target: Vector2, a, b, bend)
	local d = target - origin
	local dist = math.clamp(d.Magnitude, math.abs(a - b) + 1e-3, a + b - 1e-3)
	local first = ang(d) + bend * math.acos(math.clamp((a * a + dist * dist - b * b) / (2 * a * dist), -1, 1))
	return first, ang(target - (origin + dir(first) * a))
end

-- Seconds since `start` (server time); in Studio a number in the Workspace attribute `hold` freezes
-- it there instead ("KillPreviewAt", "DevourPreviewAt", "CastPreviewAt"), for screenshots
local IS_STUDIO = RunService:IsStudio()
local function clock(start, hold)
	local held = IS_STUDIO and workspace:GetAttribute(hold)
	if typeof(held) == "number" then return held end
	return workspace:GetServerTimeNow() - start
end

local folder = Instance.new("Folder")
folder.Name = "StonecarverEffects"
folder.Parent = workspace

local function maze() return workspace:FindFirstChild("Maze") end
local function floorY()
	local m = maze()
	return m and m:GetAttribute("FloorY") or 0
end
local function wallTop()
	local m = maze()
	return floorY() + (m and m:GetAttribute("WallHeight") or 7)
end
local function aboveFog(y)
	local raise = wallTop() + ABOVE_FOG - y
	local d = Config.CAMERA_DIRECTION
	return Vector3.new(d.X, 0, d.Z) * (raise / d.Y) + Vector3.yAxis * raise
end

local function playAt(name, at)
	local def = Sounds[name]
	if not def or typeof(at) ~= "Vector3" then return end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = at
	holder.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume or 1
	s.PlaybackSpeed = def.speed or 1
	if def.range then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 10
		s.RollOffMaxDistance = def.range
	end
	s.Parent = holder
	s:Play()
	Debris:AddItem(holder, def.stopAfter or 6)
end

-- A puff of dust (and grit) at `at`
local function dustBurst(at, count, speed, color)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = at
	p.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color or DUST)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 5) })
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(180, 60)
	e.Drag = 4
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	Debris:AddItem(p, 2)
end

-- Grit pouring off a part for `seconds` (Petrify's crumbling)
local function grit(parent, seconds)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(120, 114, 106))
	e.LightEmission = 0
	e.Size = NumberSequence.new(0.25)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(1, 3)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 120
	e.Parent = parent
	Debris:AddItem(e, seconds)
	return e
end

local function onMonsterSide()
	local role = player:GetAttribute("Role")
	return role == Config.Roles.Monster or role == Config.Roles.MazeMaster
end

local Stonecarver = {}
local animate = {}
Stonecarver.animate = animate

---------------------------------------------------------------- setup
function animate.setup(model, s)
	local mt = { joints = {}, t = math.random() * 10, phase = 0, reach = 0 }
	for _, d in model:GetDescendants() do
		if d:IsA("AnimationConstraint") or d:IsA("Motor6D") then mt.joints[d.Name] = d end
	end
	local j = mt.joints
	local pivot = model:GetPivot()
	local function at(joint)
		if not joint then return nil end
		local p = joint:IsA("AnimationConstraint") and joint.Attachment0.WorldPosition or (joint.Part0.CFrame * joint.C0).Position
		local o = pivot:PointToObjectSpace(p)
		return Vector2.new(-o.Z, o.Y)
	end
	local foot = model:FindFirstChild("LeftFoot", true)
	local floor = foot and pivot:PointToObjectSpace(foot.Position).Y - foot.Size.Y / 2 or -5
	local hip, knee, ankle = at(j.LeftHip), at(j.LeftKnee), at(j.LeftAnkle)
	if hip and knee and ankle then
		mt.hip, mt.thigh, mt.shin = hip, (knee - hip).Magnitude, (ankle - knee).Magnitude
		mt.thighRest, mt.shinRest = ang(knee - hip), ang(ankle - knee)
		mt.ankleUp = ankle.Y - floor
		mt.hipR = at(j.RightHip)
	end
	mt.floor = floor
	mt.legLength = (mt.thigh or 2.5) + (mt.shin or 2.5)
	mt.chisel = model:FindFirstChild("Chisel", true)
	mt.hammer = model:FindFirstChild("Hammer", true)
	-- (for the arms' IK: each part's joint from its parent, and the tools' working points in the
	-- hands' space)
	-- (a joint's attachments can sit under skinning bones, e.g. a shoulder's under the torso's
	-- LeftClavicle bone, so each is kept as a frame in the part that carries it)
	mt.into, mt.jointOf = {}, {}
	for _, d in model:GetDescendants() do
		local a0, a1 = d:IsA("AnimationConstraint") and d.Attachment0, d:IsA("AnimationConstraint") and d.Attachment1
		local p0 = a0 and a0:FindFirstAncestorWhichIsA("BasePart")
		local p1 = a1 and a1:FindFirstAncestorWhichIsA("BasePart")
		if p0 and p1 then
			local info = { joint = d, p0 = p0, p1 = p1,
				a0 = p0.CFrame:ToObjectSpace(a0.WorldCFrame), a1 = p1.CFrame:ToObjectSpace(a1.WorldCFrame) }
			mt.into[p1], mt.jointOf[d] = info, info
		end
	end
	local lh, rh = model:FindFirstChild("LeftHand", true), model:FindFirstChild("RightHand", true)
	local tip = mt.chisel and mt.chisel:FindFirstChild("Tip", true)
	local shaft = mt.chisel and mt.chisel:FindFirstChild("Shaft")
	local head = mt.hammer and mt.hammer:FindFirstChild("Head")
	if lh and tip and shaft then
		mt.stakeEdge = lh.CFrame:PointToObjectSpace(tip.WorldPosition)
		mt.stakeTop = lh.CFrame:PointToObjectSpace(shaft.CFrame * Vector3.new(0, shaft.Size.Y / 2, 0))
	end
	if rh and head then
		-- the striking face: the head's end on the fingertip side of the fist
		mt.hammerFace = rh.CFrame:PointToObjectSpace(head.CFrame * Vector3.new(0, -head.Size.Y / 2, 0))
		mt.hammerOut = rh.CFrame:VectorToObjectSpace(-head.CFrame.UpVector)
	end
	s.mt = mt
end

---------------------------------------------------------------- arm IK
-- An AnimationConstraint puts its Part1 at Part0 * Attachment0 * Transform * Attachment1:Inverse().
-- A part's place this frame, from the root part (where MonsterAnimate has put him) down through
-- the Transforms set so far.
local function worldOf(mt, part)
	local info = mt.into[part]
	if not info then return part.CFrame end
	return worldOf(mt, info.p0) * info.a0 * info.joint.Transform * info.a1:Inverse()
end

-- The turn taking direction a (and b, made square to it) to A (and B, likewise)
local function turnBetween(a, b, A, B)
	local function frame(x, y)
		x = x.Unit
		y = (y - x * y:Dot(x)).Unit
		return CFrame.fromMatrix(Vector3.zero, x, y)
	end
	return frame(A, B) * frame(a, b):Inverse()
end

-- Where a hand goes to put its tool's point `pointL` (hand space) at `spot`, the tool's direction
-- `axisL` along `axis`, and the hand's direction `rollL` as near `roll` as that allows
local function handFor(spot, axis, roll, pointL, axisL, rollL)
	local turn = turnBetween(axisL, rollL, axis, roll)
	return CFrame.new(spot - turn * pointL) * turn
end

local function shoulderAt(mt, side)
	local sh = mt.jointOf[mt.joints[side .. "Shoulder"]]
	return sh and (worldOf(mt, sh.p0) * sh.a0).Position
end

-- Sets `side`'s shoulder, elbow and wrist so the hand lands at `hand` (a world CFrame), the elbow
-- bending toward `pole` (a world direction); `w` blends from the pose already set (0) to this (1).
-- Two bones: the elbow's place from the arm's lengths; the elbow's hinge (its Attachment0's X) square
-- to the arm's bend; the wrist takes the rest.
local function reachArm(mt, side, hand, pole, w)
	local j = mt.joints
	local sh, el, wr = mt.jointOf[j[side .. "Shoulder"]], mt.jointOf[j[side .. "Elbow"]], mt.jointOf[j[side .. "Wrist"]]
	if w <= 0 or not (sh and el and wr) then return end
	local base = worldOf(mt, sh.p0)
	local s = (base * sh.a0).Position
	local uShoulder, uElbow = sh.a1.Position, el.a0.Position   -- (in the upper arm)
	local fElbow, fWrist = el.a1.Position, wr.a0.Position      -- (in the forearm)
	local l1, l2 = (uElbow - uShoulder).Magnitude, (fWrist - fElbow).Magnitude
	local d = (hand * wr.a1).Position - s
	local dist = math.clamp(d.Magnitude, math.abs(l1 - l2) + 0.01, l1 + l2 - 0.01)
	local dir = d.Unit
	local out = pole - dir * pole:Dot(dir)
	if out.Magnitude < 1e-3 then out = dir:Cross(Vector3.xAxis) end
	out = out.Unit
	local cosA = math.clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1, 1)
	local e = s + dir * (l1 * cosA) + out * (l1 * math.sqrt(1 - cosA * cosA))
	local a1, a2 = (e - s).Unit, (s + dir * dist - e).Unit
	local hinge = a1:Cross(a2)
	hinge = hinge.Magnitude > 1e-4 and hinge.Unit or out:Cross(a1).Unit
	local upperTurn = turnBetween(uElbow - uShoulder, el.a0.RightVector, a1, hinge)
	local upper = CFrame.new(s - upperTurn * uShoulder) * upperTurn
	local foreTurn = turnBetween(fWrist - fElbow, el.a1.RightVector, a2, hinge)
	local fore = CFrame.new(e - foreTurn * fElbow) * foreTurn
	local function set(info, parent, child)
		local t = ((parent * info.a0):Inverse() * child * info.a1).Rotation
		info.joint.Transform = info.joint.Transform:Lerp(t, w)
	end
	set(sh, base, upper)
	set(el, upper, fore)
	set(wr, fore, hand)
end

---------------------------------------------------------------- the pose, every frame
function animate.pose(model, s, dt)
	local mt = s.mt
	local j = mt.joints
	if not (j.Root and mt.thigh) then return end
	mt.t += dt
	s.speed += ((s.targetSpeed or 0) - s.speed) * math.min(1, dt * 6)
	local speed = s.speed
	local move = math.clamp(speed / 4, 0, 1)
	local run = math.clamp(speed / FULL_SPEED, 0, 1)
	local L = mt.legLength

	-- the stride runs on the distance his body has actually moved, along the way he's going (he
	-- faces where he aims, not always where he walks)
	local pivot = model:GetPivot()
	local moved = (pivot.Position - (mt.lastPos or pivot.Position)) * Vector3.new(1, 0, 1)
	mt.lastPos = pivot.Position
	if moved.Magnitude > 20 then moved = Vector3.zero end
	local localMove = pivot:VectorToObjectSpace(moved)
	if localMove.Magnitude > 0.02 then
		mt.moveDir = (mt.moveDir or Vector3.new(0, 0, -1)):Lerp(localMove.Unit, math.min(1, localMove.Magnitude * 0.5))
	end
	local mdir = mt.moveDir or Vector3.new(0, 0, -1)
	local ahead, aside = -mdir.Z, mdir.X
	local swing = STRIDE_SWING * lerp(0.85, 1.1, run)
	local reach = L * math.sin(swing) * move
	local stride = math.max(2, 4 * L * math.sin(swing))
	local lastPhase = mt.phase
	mt.phase = (mt.phase + moved.Magnitude / (stride * math.max(move, 0.3))) % 1
	local stepped = mt.phase ~= lastPhase and ((mt.phase < lastPhase) or (lastPhase < 0.5 and mt.phase >= 0.5))
	if stepped and move > 0.6 and not s.killStart and model:GetAttribute("FogState") ~= "hidden" then
		playAt("StoneStep", pivot.Position)
	end
	mt.reach += ((s.mode == "chase" and 1 or 0) - mt.reach) * math.min(1, dt * REACH_EASE)
	local chase = mt.reach

	-- WALKING: each foot planted for half its cycle (sliding back as he goes forward: still in the
	-- world), then lifted forward
	local function footAt(phase)
		if phase < 0.5 then return reach * (1 - 4 * phase), 0 end
		local q = (phase - 0.5) / 0.5
		return -reach * math.cos(math.pi * q), math.sin(math.pi * q)
	end
	local xL, upL = footAt(mt.phase)
	local xR, upR = footAt((mt.phase + 0.5) % 1)
	local planted = mt.phase < 0.5 and xL or xR
	local drop = (L - math.sqrt(math.max(0, L * L - planted * planted))) + SINK * L * move * (1 - math.cos(mt.phase * math.pi * 4)) / 2
	local feet = {
		Left = { x = xL * ahead, side = xL * aside, up = upL * LIFT * L * move },
		Right = { x = xR * ahead, side = xR * aside, up = upR * LIFT * L * move },
	}
	local p = mt.phase * math.pi * 2
	local stoop = lerp(STOOP, CHASE_LEAN, math.max(chase, run * 0.5))
	local roll = math.sin(p) * 0.05 * move
	local yaw = math.sin(p) * 0.06 * move
	local neck = stoop * 0.6 + math.noise(mt.t * 0.25, 1) * 0.15
	local neckYaw = math.noise(mt.t * 0.2, 2) * 0.6 * (1 - move * 0.5)   -- studying everything
	local armSwing = math.sin(p) * ARM_SWING * move
	-- right: the hammer, low and a little forward; chasing, cocked at his shoulder
	local shR, outR, elR, wrR = lerp(0.15 - armSwing, 1.1, chase), lerp(0.12, 0.35, chase), lerp(0.25, 1.7, chase), lerp(0, -0.3, chase)
	-- left: the chisel held before him
	local shL, outL, elL, wrL = 0.25 + armSwing + 0.2 * chase, 0.08, 0.55 + 0.3 * chase, 0

	-- SHATTER: the hammer up and the chisel forward, then the lunge drives the chisel ahead
	local devourAt = model:GetAttribute("DevourAt")
	if devourAt and not s.killStart then
		local d = clock(devourAt, "DevourPreviewAt")
		local windup = model:GetAttribute("DevourWindup") or 0.3
		local go = model:GetAttribute("DevourGo")
		if go and go >= devourAt and go - devourAt < windup + 0.5 then windup = go - devourAt end
		local dashTime = model:GetAttribute("DevourTime") or 0.3
		if d < windup + dashTime + 0.6 then
			local into = smooth((d - windup) / 0.08)
			local gather = smooth(d / math.max(windup, 0.01)) * (1 - into)
			local thrust = into * (1 - smooth((d - windup - dashTime - 0.2) / 0.35))
			shR = lerp(lerp(shR, 2.6, gather), 2.2, thrust)
			elR = lerp(lerp(elR, 0.9, gather), 0.7, thrust)
			outR = lerp(outR, 0.3, math.max(gather, thrust))
			shL = lerp(lerp(shL, 1.1, gather), 1.55, thrust)
			elL = lerp(lerp(elL, 0.4, gather), 0.05, thrust)
			stoop = lerp(lerp(stoop, -0.05, gather), 0.6, thrust)     -- (he throws himself into it)
			feet.Left.x = lerp(feet.Left.x, 0.35 * L, thrust)
			feet.Right.x = lerp(feet.Right.x, -0.3 * L, thrust)
			drop = math.max(drop, 0.12 * L * thrust)
		end
	end

	-- THE KILL: shove, bend over them, chisel to the head, hammer up, and down
	local k = s.killStart and clock(s.killStart, "KillPreviewAt") or nil
	local killBend, killStrike = 0, 0      -- (how far the arms' IK has taken over)
	if k and k < K.DONE + 0.4 then
		local settle = 1 - smooth((k - K.STRIKE - 0.15) / (K.DONE + 0.4 - K.STRIKE - 0.15))
		local shove = smooth(k / (K.KNOCK * 0.6)) * (1 - smooth((k - K.KNOCK * 0.6) / (K.KNOCK * 0.5)))
		local bend = smooth((k - K.KNOCK * 0.7) / (K.CHISEL - K.KNOCK * 0.7)) * settle
		local raise = smooth((k - K.CHISEL) / (K.RAISE - K.CHISEL)) * settle
		local strike = smooth((k - (K.STRIKE - 0.1)) / 0.1) * settle
		local quake = k > K.STRIKE and k < K.STRIKE + 0.25 and math.sin(k * 80) * 0.03 * (1 - (k - K.STRIKE) / 0.25) or 0
		-- the shove: the chisel arm thrust out
		shL = lerp(shL, 1.5, shove)
		elL = lerp(elL, 0.05, shove)
		-- bent over them: stooped low, knees bent, the chisel arm reaching down to their head
		stoop = lerp(stoop, KILL_STOOP, bend)
		drop = lerp(drop, KILL_CROUCH * L, bend)
		feet.Left.x, feet.Right.x = lerp(feet.Left.x, 0.28 * L, bend), lerp(feet.Right.x, -0.22 * L, bend)
		feet.Left.side, feet.Right.side = lerp(feet.Left.side, KILL_FOOT_OUT * L, bend), lerp(feet.Right.side, 0, bend)
		feet.Left.up, feet.Right.up = feet.Left.up * (1 - bend), feet.Right.up * (1 - bend)
		-- (the chisel arm reaches to their head by IK, below, as he bends)
		neck = lerp(neck, -0.35, bend)
		neckYaw = lerp(neckYaw, 0, bend)
		-- the hammer: raised high over his head (the shoulder's angle is the world angle plus the
		-- stoop), then brought down onto the stake by IK, below
		shR = lerp(lerp(shR, 0.6, bend), KILL_HAMMER_UP + KILL_STOOP, raise)
		elR = lerp(elR, 0.6, raise)
		wrR = lerp(wrR, KILL_HAMMER_WRIST_UP, raise)
		stoop += quake
		roll, yaw = lerp(roll, 0, bend), lerp(yaw, KILL_TURN, bend)
		killBend, killStrike = bend, strike
	end

	-- PETRIFY: shuddering where he stands, crumbling (until he's at the effigy)...
	local now = workspace:GetServerTimeNow()
	local petAt, arrive = model:GetAttribute("PetrifyAt"), model:GetAttribute("PetrifyArrive")
	local cancel = model:GetAttribute("PetrifyCancel")
	local warning = model:GetAttribute("PetrifyWarning") or PETRIFY.warning
	local cracking = petAt and now - petAt < warning + 0.3 and not (arrive and arrive >= petAt) and not (cancel and cancel >= petAt)
	if cracking then
		local c = clock(petAt, "CastPreviewAt")
		local shake = math.min(1, c / warning)
		roll += math.sin(c * 60) * 0.04 * shake
		yaw += math.sin(c * 47) * 0.04 * shake
		stoop = lerp(stoop, 0.3, smooth(c / 0.3))
		shL, shR = lerp(shL, 0.1, shake), lerp(shR, 0.1, shake)
		outL, outR = lerp(outL, 0.25, shake), lerp(outR, 0.25, shake)
		neck = lerp(neck, -0.4, shake)
	end
	-- ...and bursting out of it: flung upright, arms out, settling over his recovery
	if arrive and now - arrive < PETRIFY.recovery + 0.4 then
		local a = 1 - smooth((now - arrive - PETRIFY.recovery) / 0.4)
		stoop = lerp(stoop, -0.2, a)
		shL, shR = lerp(shL, 1.2, a), lerp(shR, 1.2, a)
		outL, outR = lerp(outL, 1.1, a), lerp(outR, 1.1, a)
		elL, elR = lerp(elL, 0.2, a), lerp(elR, 0.2, a)
		neck = lerp(neck, 0.35, a)
	end

	-- the body
	j.Root.Transform = CFrame.new(0, -drop, 0) * CFrame.Angles(0, yaw, roll)
	if j.Waist then j.Waist.Transform = CFrame.Angles(-stoop, -yaw * 0.5, -roll * 0.5) end
	if j.Neck then j.Neck.Transform = CFrame.Angles(neck, neckYaw, 0) end
	-- legs: each foot where it should be, by IK from its hip (knee forward), the foot kept flat
	for _, side in { "Left", "Right" } do
		local f = feet[side]
		local hip = (side == "Left" and mt.hip or mt.hipR or mt.hip) + Vector2.new(0, -drop)
		local target = Vector2.new(hip.X + f.x, mt.floor + mt.ankleUp + f.up)
		local thigh, shin = ik(hip, target, mt.thigh, mt.shin, 1)
		local hipA = thigh - mt.thighRest
		local kneeA = shin - thigh + mt.thighRest - mt.shinRest
		local spread = math.asin(math.clamp(f.side / L, -1, 1)) + (side == "Left" and -0.03 or 0.03)
		if j[side .. "Hip"] then j[side .. "Hip"].Transform = CFrame.Angles(hipA, 0, spread) end
		if j[side .. "Knee"] then j[side .. "Knee"].Transform = CFrame.Angles(kneeA, 0, 0) end
		if j[side .. "Ankle"] then j[side .. "Ankle"].Transform = CFrame.Angles(-(hipA + kneeA), 0, -spread) end
	end
	-- arms
	if j.LeftShoulder then j.LeftShoulder.Transform = CFrame.Angles(shL, 0, -outL) end
	if j.RightShoulder then j.RightShoulder.Transform = CFrame.Angles(shR, 0, outR) end
	if j.LeftElbow then j.LeftElbow.Transform = CFrame.Angles(elL, 0, 0) end
	if j.RightElbow then j.RightElbow.Transform = CFrame.Angles(elR, 0, 0) end
	if j.LeftWrist then j.LeftWrist.Transform = CFrame.Angles(wrL, 0, 0) end
	if j.RightWrist then j.RightWrist.Transform = CFrame.Angles(wrR, 0, 0) end

	-- THE KILL's reach: the stake's edge on the back of their head, upright (its top leaning back
	-- toward him); at the blow, the hammer's face square on the stake's top
	if killBend > 0 and mt.stakeEdge and mt.into then
		local flat = pivot.LookVector * Vector3.new(1, 0, 1)
		local ahead = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
		local v = mt.victim
		local head = v and v.character.Parent and v.character:FindFirstChild("Head")
		local spot = head and head.CFrame * Vector3.new(0, head.Size.Y * 0.2, head.Size.Z * 0.5)
			or Vector3.new(pivot.Position.X, floorY() + 2.2, pivot.Position.Z) + ahead * (KILL_REACH * L)
		local torso = worldOf(mt, mt.jointOf[mt.joints.LeftShoulder].p0)
		local function pole(mirror) return torso:VectorToWorldSpace(ELBOW_POLE * Vector3.new(mirror, 1, 1)) end
		local stakeUp = (Vector3.yAxis - ahead * math.tan(STAKE_LEAN)).Unit
		local chiselHand = handFor(spot, stakeUp, shoulderAt(mt, "Left") - spot,
			mt.stakeEdge, mt.stakeTop - mt.stakeEdge, Vector3.yAxis)
		reachArm(mt, "Left", chiselHand, pole(-1), killBend)
		if killStrike > 0 and mt.hammerFace then
			local top = chiselHand * mt.stakeTop
			local shoulder = shoulderAt(mt, "Right")
			local toShoulder = (shoulder - top) * Vector3.new(1, 0, 1)
			local away = toShoulder.Magnitude > 0.01 and -toShoulder.Unit or ahead
			local faceOut = (-Vector3.yAxis + away * math.tan(HAMMER_TILT)).Unit
			local hammerHand = handFor(top, faceOut, -away, mt.hammerFace, mt.hammerOut, -mt.hammerFace)
			-- the blow: the hand carried from where it's raised (the pose above) forward and down
			-- onto the stake, on a curve whose middle point is above the stake at the raised height
			-- (over the top, no further out than the stake). Blending the joints' turns instead goes
			-- the short way round: back and under, as the raised shoulder is turned past half a turn.
			local raised = worldOf(mt, mt.jointOf[mt.joints.RightWrist].p1)
			local p0, p2 = raised.Position, hammerHand.Position
			local over = Vector3.new(p2.X, p0.Y, p2.Z)
			local t = killStrike
			local at = p0 * (1 - t) ^ 2 + over * (2 * t * (1 - t)) + p2 * t * t
			local swung = CFrame.new(at) * raised.Rotation:Lerp(hammerHand.Rotation, killStrike)
			reachArm(mt, "Right", swung, pole(1), math.min(1, killStrike * 4))
		end
	end
end

---------------------------------------------------------------- the victim
-- Knocked face down on the floor before him, head away from him with the chisel's tip on the back
-- of it; they look up, push up on the left arm and reach out along the floor with the right. At the
-- strike they shatter, the pieces flying away from him.
-- `rise` (0..1): how far they've pushed up (their head moves back and up as they do, so their root
-- is set back to keep the head under the chisel).
-- Slammed forward off their feet as he catches them (t 0..1 through the knock): turned to face the
-- way he lunged, lifted a little, pitched face first about their feet, and down into the lying frame
local function knockFrame(v, lying, ahead, t)
	local h = v.footDrop
	local standing = CFrame.lookAt(Vector3.zero, ahead)                   -- upright, facing away
	local turn = v.from.Rotation:Lerp(standing, smooth(t / 0.3))
	local fall = CFrame.fromAxisAngle(Vector3.yAxis:Cross(ahead).Unit, math.pi / 2 * t ^ 1.6)   -- (head over toward ahead)
	local feet = (v.from.Position - Vector3.yAxis * h):Lerp(lying.Position - ahead * h, smooth(t))
		+ Vector3.yAxis * (KNOCK_LIFT * math.sin(math.pi * t))
	local frame = CFrame.new(feet + fall * (Vector3.yAxis * h)) * fall * turn
	return frame:Lerp(lying, smooth((t - 0.85) / 0.15))
end

local function lyingFrame(model, mt, v, rise)
	local pivot = model:GetPivot()
	local ahead = pivot.LookVector * Vector3.new(1, 0, 1)
	ahead = ahead.Magnitude > 0.01 and ahead.Unit or Vector3.new(0, 0, -1)
	-- on the line he faces, KILL_REACH ahead (his arms reach the stake to the back of their head)
	local head = Vector3.new(pivot.Position.X, floorY(), pivot.Position.Z) + ahead * (KILL_REACH * mt.legLength + v.headBack)
	-- their head is v.headUp studs up their body from their root: lying, that's away from him
	local reach = v.headUp * (v.waist and math.cos(PRONE_ARCH * rise) or 1)
	local at = head - ahead * reach + Vector3.new(0, VICTIM_BACK, 0)
	-- their front faces down (so their back vector points up), their head away from him
	local up, back = ahead, Vector3.yAxis
	local frame = CFrame.fromMatrix(at, up:Cross(back), up, back)
	if not v.waist then frame *= CFrame.Angles(PRONE_ARCH * rise, 0, 0) end   -- (no waist: tip it all)
	return frame, ahead
end

-- The face-down pose (amount 0..1 of the way into it; rise 0..1 of the push up and the reach; k for
-- the tremble). Joint angles as Victims': about X a limb swings forward (+, here toward the floor),
-- an upright torso or head tips back (+, here up off the floor); the left limb goes out with -.
-- Worked out each frame into v.pose, and set just before physics (posing, below): an avatar's
-- Animator writes its joints after the render step, so angles set then never show.
local function pronePose(v, amount, rise, k)
	local j = v.joints
	v.pose = {}
	local function set(joint, cf) if joint then v.pose[joint] = { cf, amount } end end
	local arch = PRONE_ARCH * rise
	local shake = math.sin(k * 31) * 0.04 * rise
	-- (twisted a little, the reaching shoulder leading; the head turned back to look ahead)
	set(v.waist, CFrame.Angles(arch, 0, PRONE_TWIST * rise))
	-- looking up: the head lifted back off the floor, toward the way they face
	set(j.Neck, CFrame.Angles(lerp(0.2, 1.05, rise) - arch * 0.5, 0, -PRONE_TWIST * rise))
	-- the left arm pushing them up: the upper arm straight down under the shoulder, the forearm flat
	-- on the floor ahead
	set(j.LeftShoulder, CFrame.Angles(lerp(0.4, math.pi / 2 - arch, rise), 0, lerp(-0.5, -0.2, rise)))
	set(j.LeftElbow, CFrame.Angles(lerp(0.3, 1.45, rise), 0, 0))
	-- the right arm stretched out past their head, just off the floor, trembling
	set(j.RightShoulder, CFrame.Angles(lerp(0.4, math.pi - arch - 0.35, rise) + shake, 0, lerp(0.5, 0.15, rise) + shake * 0.5))
	set(j.RightElbow, CFrame.Angles(lerp(0.3, 0.05, rise), 0, 0))
	-- legs out behind them, a little apart, one knee bent with the shin lifted
	set(j.LeftHip, CFrame.Angles(0, 0, -0.12))
	set(j.RightHip, CFrame.Angles(0.05, 0, 0.1))
	set(j.LeftKnee, CFrame.Angles(-0.15, 0, 0))
	set(j.RightKnee, CFrame.Angles(-0.7, 0, 0))
end

local posing = {}   -- victim -> the monster's state (while it's still his victim)
RunService.PreSimulation:Connect(function()
	for v, mt in posing do
		if mt.victim ~= v or not v.character.Parent then
			posing[v] = nil
		elseif v.pose then
			for joint, set in v.pose do joint.Transform = joint.Transform:Lerp(set[1], set[2]) end
		end
	end
end)

-- How far below a character's root the soles of its feet are (studs, positive)
local function footDrop(character, root)
	local lowest = 0
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.Name:find("Foot") then
			lowest = math.min(lowest, root.CFrame:PointToObjectSpace(part.Position).Y - part.Size.Y / 2)
		end
	end
	return lowest < -0.5 and -lowest or 2.5
end

local function updateVictim(model, mt)
	local killStart = model:GetAttribute("KillStart")
	if killStart and killStart ~= mt.killSeen then
		mt.killSeen = killStart
		local character = Characters.of(model:GetAttribute("KillVictim"))
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			character.Archivable = true
			local head = character:FindFirstChild("Head")
			local waist = character:FindFirstChild("Waist", true)
			mt.victim = { character = character, root = root, from = root.CFrame, copy = character:Clone(),
				start = killStart, joints = Victims.joints(character),
				waist = waist and (waist:IsA("Motor6D") or waist:IsA("AnimationConstraint")) and waist or nil,
				headUp = head and math.max(0.5, root.CFrame:PointToObjectSpace(head.Position).Y) or 1.6,
				headBack = head and head.Size.Z / 2 or 0.6,
				footDrop = footDrop(character, root) }
		end
	end
	local v = mt.victim
	if not v then return end
	local k = clock(v.start, "KillPreviewAt")
	local hidden = model:GetAttribute("FogState") == "hidden"
	if k < K.STRIKE then
		if not v.root.Parent then return end
		if v.hidden ~= hidden then
			v.hidden = hidden
			Victims.hide(v.character, hidden)
		end
		local rise = smooth((k - K.KNOCK) / PRONE_RISE)
		local lying, ahead = lyingFrame(model, mt, v, rise)
		v.root.CFrame = k < K.KNOCK and knockFrame(v, lying, ahead, k / K.KNOCK) or lying
		v.away = ahead
		if v.joints then
			pronePose(v, smooth(k / K.KNOCK), rise, k)
			posing[v] = mt
		end
		return
	end
	if v.character.Parent and v.copy then
		if hidden then
			Victims.hide(v.character)                    -- out of sight: no pieces to see
		else
			local at = v.root.Position
			Victims.shatter(v.character, v.copy, v.away or Vector3.xAxis, SHATTER_SPEED, HERO.DEBRIS_TIME)
			dustBurst(at, 18, 9)
			playAt("ShatterStrike", at)
			playAt("ShatterBreak", at)
		end
		mt.broken = mt.broken or {}
		table.insert(mt.broken, v.character)
	end
	mt.victim = nil
end

-- (a body broken into pieces stays hidden until the server removes it: fog would show it again)
local function keepBrokenHidden(mt)
	if not mt.broken then return end
	for i = #mt.broken, 1, -1 do
		local character = mt.broken[i]
		if character.Parent then Victims.hide(character) else table.remove(mt.broken, i) end
	end
	if #mt.broken == 0 then mt.broken = nil end
end

-- Petrify's crumbling and arrival, on his body
local function petrifyEffects(model, mt)
	local petAt, arrive = model:GetAttribute("PetrifyAt"), model:GetAttribute("PetrifyArrive")
	local root = model:FindFirstChild("HumanoidRootPart")
	local hidden = model:GetAttribute("FogState") == "hidden"
	if petAt and petAt ~= mt.petSeen then
		mt.petSeen = petAt
		if workspace:GetServerTimeNow() - petAt < 0.5 and root and not hidden then
			playAt("PetrifyCrumble", root.Position)
			local torso = model:FindFirstChild("UpperTorso", true)
			if torso then grit(torso, (model:GetAttribute("PetrifyWarning") or PETRIFY.warning) + 0.1) end
		end
	end
	if arrive and arrive ~= mt.arriveSeen then
		mt.arriveSeen = arrive
		if workspace:GetServerTimeNow() - arrive < 0.5 and root and not hidden then
			local at = Vector3.new(root.Position.X, floorY() + 1, root.Position.Z)
			dustBurst(at, 30, 16)
		end
	end
end

-- The victim lies at his feet, overlapping his (invisible) character: left solid, it shoves him back
-- through the kill, and him with it. So their body collides with nothing here, and if he's yours,
-- your character is held where it is until the kill's over.
local function holdForKill(model, mt)
	local k = mt.killSeen and model:GetAttribute("KillStart") == mt.killSeen and clock(mt.killSeen, "KillPreviewAt") or nil
	local v = mt.victim
	if v and v.character.Parent then
		for _, part in v.character:GetDescendants() do
			if part:IsA("BasePart") then part.CanCollide = false end
		end
	end
	if model:GetAttribute("OwnerUserId") ~= player.UserId then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local hold = k ~= nil and k >= 0.2 and k < K.DONE     -- (from just after the lunge has landed him)
	if hold and root and not mt.holding then
		mt.holding = root
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	elseif not hold and mt.holding then
		if mt.holding.Parent then mt.holding.Anchored = false end
		mt.holding = nil
	end
end

function animate.victim(model, s)
	local mt = s.mt
	-- (posed again now that MonsterAnimate has moved the body for this frame: the feet don't slide)
	animate.pose(model, s, 0)
	updateVictim(model, mt)
	holdForKill(model, mt)
	keepBrokenHidden(mt)
	petrifyEffects(model, mt)
end

---------------------------------------------------------------- events from the server
fxEvent.OnClientEvent:Connect(function(kind, userId, a, b)
	if kind == "Carve" and typeof(a) == "Vector3" then
		dustBurst(Vector3.new(a.X, floorY() + 2, a.Z), 24, 10)
		playAt("CarveScrape", a)
	elseif kind == "PetrifyBurst" and typeof(a) == "Vector3" then
		playAt("PetrifyBurst", a)
		-- (EffigyAnimate breaks the effigy apart)
	end
end)

---------------------------------------------------------------- aiming Petrify (hold E)
local aimRing = FxKit.flat("PetrifyAim", "ring_edge", nil)
local aimFill = FxKit.flat("PetrifyAimFill", "warn_fill", nil)
FxKit.tint(aimRing, RED, 2, 0.05)
FxKit.tint(aimFill, RED, 1, 0.7)

-- his effigies (the server marks each with its owner's UserId)
local function myEffigies()
	local list = {}
	for _, e in CollectionService:GetTagged("Effigy") do
		local pivot = e:GetAttribute("Pivot")
		if e.Name == "WeepingEffigy" and e:GetAttribute("OwnerUserId") == player.UserId and typeof(pivot) == "CFrame" then
			table.insert(list, pivot.Position)
		end
	end
	return list
end

Stonecarver.aim = {
	Ultimate = {
		update = function(_, def, point)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root then return end
			local y = floorY() + 0.1
			local here = Vector3.new(root.Position.X, y, root.Position.Z)
			-- the aimed point: given (the touch look stick), else the mouse on the floor; none: the
			-- one nearest the way he faces
			local target
			if point then
				target = Vector3.new(point.X, y, point.Z)
			elseif UserInputService.MouseEnabled then
				local m = UserInputService:GetMouseLocation()
				local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
				if math.abs(ray.Direction.Y) > 1e-4 then
					local t = (y - ray.Origin.Y) / ray.Direction.Y
					if t > 0 then target = ray.Origin + ray.Direction * t end
				end
			end
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			local best, bestScore
			for _, at in myEffigies() do
				local flatAt = Vector3.new(at.X, y, at.Z)
				local score
				if target then
					score = (flatAt - target).Magnitude
				else
					local to = flatAt - here
					score = to.Magnitude > 0.1 and look.Magnitude > 0.01 and -to.Unit:Dot(look.Unit) or 0
				end
				if not bestScore or score < bestScore then best, bestScore = flatAt, score end
			end
			if not best then
				aimRing.Parent, aimFill.Parent = nil, nil
				return
			end
			local center = best + aboveFog(y)
			FxKit.place(aimFill, center, 5)
			FxKit.place(aimRing, center + Vector3.new(0, 0.02, 0), 5 + math.sin(os.clock() * 6) * 0.4)
			aimRing.Parent, aimFill.Parent = folder, folder
		end,
		hide = function()
			aimRing.Parent, aimFill.Parent = nil, nil
		end,
	},
}

return Stonecarver
