-- THE LOOK STICK, for touch screens: a stick at the bottom right that turns you to face the way it's
-- pushed (Roblox's own stick on the left still moves you). Your abilities aim the way you face, so
-- it aims them too; their buttons sit in an arc round it (AbilityControls, from TouchLook.LAYOUT).
--
-- Shown on a touch screen during a match, to survivors and monsters with a body (not the Maze
-- Master). While it's pushed past its dead zone you face that way, as a mouse makes you face the
-- cursor (Controls reads TouchLook.direction(), and moving away from it costs speed the same way).
-- Let go and you face the way you move again.
--
--   local TouchLook = require(StarterPlayerScripts.TouchLook)
--   TouchLook.direction()   -> flat unit Vector3 in the world while it's pushed, else nil
--   TouchLook.push()        -> direction, strength (0..1 past the dead zone) while it's pushed, else nil
--   TouchLook.held()        -> true while a thumb is on it (pushed or not)
--   TouchLook.Released      -> an event, fired when the thumb comes off: (direction, strength), or
--                              (nil) if it was let go in the dead zone (AbilityControls: an armed
--                              ability is cast there, or called off)
--   TouchLook.active()      -> true while the stick is shown
--   TouchLook.LAYOUT        -> where it sits: its centre's offset from the bottom-right corner, sizes

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")

local TouchLook = {}

TouchLook.LAYOUT = {
	center = Vector2.new(80, 78),     -- the stick's centre, from the bottom-right corner of the safe area (px)
	radius = 56,                      -- the base's radius; the knob travels this far
	grabRadius = 64,                  -- a touch starting this close to the centre takes the stick (keep it
	                                  -- inside buttonRing - buttonSize / 2: a tap on a button mustn't turn you)
	deadZone = 0.22,                  -- of the radius: pushed less than this, it doesn't aim
	buttonRing = 96,                  -- the ability buttons' distance from the centre
	buttonSize = 60,
	moveStickLift = 40,               -- Roblox's movement stick (left) is lifted this far from where it sits
}
local L = TouchLook.LAYOUT
local GOLD = Color3.fromRGB(235, 190, 90)

local gui = Instance.new("ScreenGui")
gui.Name = "TouchLook"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false        -- (the same as the ability bar, so the buttons line up with it)
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets   -- (tucked in the corner: kept clear of a notch)
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local base = Instance.new("Frame")
base.Name = "Base"
base.AnchorPoint = Vector2.new(0.5, 0.5)
base.Position = UDim2.new(1, -L.center.X, 1, -L.center.Y)
base.Size = UDim2.fromOffset(L.radius * 2, L.radius * 2)
base.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
base.BackgroundTransparency = 0.45
base.Parent = gui
Instance.new("UICorner", base).CornerRadius = UDim.new(0.5, 0)
local baseStroke = Instance.new("UIStroke")
baseStroke.Color = GOLD
baseStroke.Transparency = 0.55
baseStroke.Thickness = 1.5
baseStroke.Parent = base

local knob = Instance.new("Frame")
knob.Name = "Knob"
knob.AnchorPoint = Vector2.new(0.5, 0.5)
knob.Position = UDim2.fromScale(0.5, 0.5)
knob.Size = UDim2.fromOffset(L.radius * 0.9, L.radius * 0.9)
knob.BackgroundColor3 = Color3.fromRGB(70, 62, 52)
knob.BackgroundTransparency = 0.15
knob.Parent = base
Instance.new("UICorner", knob).CornerRadius = UDim.new(0.5, 0)
local knobStroke = Instance.new("UIStroke")
knobStroke.Color = GOLD
knobStroke.Transparency = 0.3
knobStroke.Thickness = 2
knobStroke.Parent = knob

local released = Instance.new("BindableEvent")
TouchLook.Released = released.Event

local touch = nil        -- the InputObject holding the stick
local offset = nil       -- its push, as a fraction of the radius (Vector2, screen space: +Y down)

local function shown()
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then return false end
	local role = player:GetAttribute("Role")
	if role ~= Config.Roles.Survivor and role ~= Config.Roles.Monster then return false end
	local state = match:GetAttribute("State")
	if state ~= Config.States.Playing and state ~= Config.States.Countdown then return false end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function centre()
	return base.AbsolutePosition + base.AbsoluteSize / 2
end

local function release()
	touch, offset = nil, nil
	knob.Position = UDim2.fromScale(0.5, 0.5)
	baseStroke.Transparency = 0.55
end

local function follow(position)
	local push = (Vector2.new(position.X, position.Y) - centre()) / L.radius
	if push.Magnitude > 1 then push = push.Unit end
	offset = push
	knob.Position = UDim2.new(0.5, push.X * L.radius, 0.5, push.Y * L.radius)
	baseStroke.Transparency = push.Magnitude >= L.deadZone and 0.1 or 0.55
end

UserInputService.TouchStarted:Connect(function(input, processed)
	-- (processed: it landed on a button, e.g. an ability's; that's a tap, not a push on the stick)
	if touch or processed or not gui.Enabled then return end
	-- (touch positions are in the same space as AbsolutePosition here: the gui keeps the inset)
	local at = Vector2.new(input.Position.X, input.Position.Y)
	if (at - centre()).Magnitude > L.grabRadius then return end
	touch = input
	follow(input.Position)
end)
UserInputService.TouchMoved:Connect(function(input)
	if input == touch then follow(input.Position) end
end)
UserInputService.TouchEnded:Connect(function(input)
	if input ~= touch then return end
	local direction, strength = TouchLook.push()
	release()
	released:Fire(direction, strength)
end)

RunService.RenderStepped:Connect(function()
	gui.Enabled = shown()
	if not gui.Enabled and touch then release() end
end)

-- ROBLOX'S MOVEMENT STICK (left): lifted by LAYOUT.moveStickLift, so the left thumb rests a little
-- higher. Its frame (the dynamic stick's, or the classic one's, if a player picks it in Roblox's
-- settings) is moved up; Roblox may lay it out again (a resize), so the lift is put back each time.
local lifting = {}
local function liftStick(frame)
	if lifting[frame] then return end
	lifting[frame] = true
	local placed = nil                        -- the position we last set
	local function lift()
		if frame.Position == placed then return end
		local base = frame.Position           -- Roblox's own layout
		placed = base - UDim2.fromOffset(0, L.moveStickLift)
		frame.Position = placed
	end
	frame:GetPropertyChangedSignal("Position"):Connect(lift)
	lift()
	frame.Destroying:Connect(function() lifting[frame] = nil end)
end
local function watchTouchGui(touchGui)
	for _, d in touchGui:GetDescendants() do
		if d.Name == "DynamicThumbstickFrame" or d.Name == "ThumbstickFrame" then liftStick(d) end
	end
	touchGui.DescendantAdded:Connect(function(d)
		if d.Name == "DynamicThumbstickFrame" or d.Name == "ThumbstickFrame" then liftStick(d) end
	end)
end
local playerGui = player:WaitForChild("PlayerGui")
if playerGui:FindFirstChild("TouchGui") then watchTouchGui(playerGui.TouchGui) end
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "TouchGui" then watchTouchGui(child) end
end)

function TouchLook.active()
	return gui.Enabled
end

function TouchLook.held()
	return touch ~= nil
end

-- The way the stick points, in the world (the camera never turns, so up the screen is the camera's
-- flat look direction)
function TouchLook.direction()
	if not (gui.Enabled and offset) or offset.Magnitude < L.deadZone then return nil end
	local camera = workspace.CurrentCamera
	local up = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local right = camera.CFrame.RightVector * Vector3.new(1, 0, 1)
	if up.Magnitude < 1e-3 or right.Magnitude < 1e-3 then return nil end
	local world = right.Unit * offset.X - up.Unit * offset.Y
	return world.Magnitude > 1e-3 and world.Unit or nil
end

function TouchLook.push()
	local direction = TouchLook.direction()
	if not direction then return nil end
	return direction, math.clamp((offset.Magnitude - L.deadZone) / (1 - L.deadZone), 0, 1)
end

return TouchLook
