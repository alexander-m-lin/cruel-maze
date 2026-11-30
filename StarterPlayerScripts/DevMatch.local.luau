-- Developer buttons for testing roles. Only for developers: in Studio, or the experience's owner (the server checks).
-- They're folded away behind one "Dev" button (bottom left), closed to start with; it opens and
-- closes them and DevDoors' "Doors" button (through the local player's "DevMenuOpen" attribute).
--
--   "Role: ..."  - click to cycle the role you want next match: Random, Survivor, Monster, Maze Master
--   "AI 1: ..." / "AI 2: ..." - click to cycle the hero the next match's first / second AI monster
--                  plays: Auto (the usual pick) or a monster hero (not one a player monster has)
--   "New match"  - end this match now and start another (with your picked role)
--   "Sandbox"    - the same, but into the dev Sandbox: a small test maze with a panel for spawning
--                  bots, monsters and the rest (SandboxPanel; ServerStorage.Sandbox). "New match"
--                  goes back to a normal match.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Only for developers (in Studio, or the experience's owner; the server decides, see Dev)
local localPlayer = Players.LocalPlayer
while localPlayer:GetAttribute("Dev") ~= true do localPlayer:GetAttributeChangedSignal("Dev"):Wait() end

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local devEvent = Net.event("DevMatch")
local player = Players.LocalPlayer

local CYCLE = { false, Config.Roles.Survivor, Config.Roles.Monster, Config.Roles.MazeMaster }
local NAMES = { [Config.Roles.Survivor] = "Survivor", [Config.Roles.Monster] = "Monster", [Config.Roles.MazeMaster] = "Maze Master" }

local gui = Instance.new("ScreenGui")
gui.Name = "DevMatch"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = player:WaitForChild("PlayerGui")

local menuButtons = {}
local function button(text, x, row)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0, 1)
	b.Position = UDim2.new(0, x, 1, -12 - (row or 0) * 32)
	b.Size = UDim2.fromOffset(120, 26)
	b.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
	b.BackgroundTransparency = 0.15
	b.BorderSizePixel = 0
	b.TextColor3 = Color3.fromRGB(230, 230, 230)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.Text = text
	b.Parent = gui
	table.insert(menuButtons, b)
	return b
end

-- the menu: closed, only "Dev" shows; open, the rest sit above it (DevDoors' Doors at x = 12, row 1)
local menuToggle = button("Dev +", 12, 0)
menuToggle.Size = UDim2.fromOffset(70, 26)
table.remove(menuButtons)
local roleButton = button("", 88, 1)
local restartButton = button("New match", 214, 1)
local sandboxButton = button("Sandbox", 214, 2)   -- (above New match: the ability bar is to the right)
local aiButtons = { button("", 88, 2), button("", 88, 3) }   -- (above Role)
local function showMenu()
	local open = player:GetAttribute("DevMenuOpen") == true
	menuToggle.Text = open and "Dev -" or "Dev +"
	for _, b in menuButtons do b.Visible = open end
end
player:GetAttributeChangedSignal("DevMenuOpen"):Connect(showMenu)
showMenu()
menuToggle.Activated:Connect(function()
	player:SetAttribute("DevMenuOpen", not player:GetAttribute("DevMenuOpen") or nil)
end)
local MONSTER_CYCLE = { false }
for _, id in Heroes.monsterIds() do table.insert(MONSTER_CYCLE, id) end

local function refresh()
	local wanted = player:GetAttribute("DevRole")
	roleButton.Text = "Role: " .. (wanted and NAMES[wanted] or "Random")
end
player:GetAttributeChangedSignal("DevRole"):Connect(refresh)
refresh()

for n, b in aiButtons do
	local attribute = "DevAIMonster" .. n
	local function show()
		local id = player:GetAttribute(attribute)
		local hero = id and Heroes.get(id)
		b.Text = "AI " .. n .. ": " .. (hero and hero.name or "Auto")
	end
	player:GetAttributeChangedSignal(attribute):Connect(show)
	show()
	b.Activated:Connect(function()
		local i = table.find(MONSTER_CYCLE, player:GetAttribute(attribute) or false) or 1
		devEvent:FireServer("aiMonster", n, MONSTER_CYCLE[i % #MONSTER_CYCLE + 1] or nil)
	end)
end

roleButton.Activated:Connect(function()
	local current = player:GetAttribute("DevRole") or false
	local i = table.find(CYCLE, current) or 1
	local nextRole = CYCLE[i % #CYCLE + 1]
	devEvent:FireServer("role", nextRole or nil)
end)
restartButton.Activated:Connect(function() devEvent:FireServer("restart") end)
sandboxButton.Activated:Connect(function() devEvent:FireServer("sandbox") end)
