-- HERO ICONS: one small drawn icon (24 x 21, built from rounded frames) for every hero, the Maze
-- Master, and an unknown monster ("?": blind selection, see ServerStorage.Scoreboard).
--   HeroIcons.new(parent, heroId, role) -> Frame
-- Survivors' icons come from their presentation module (HeroVisuals/<presentation>.drawIcon, also
-- used by their nameplates and the lobby); monsters' and the Maze Master's are drawn here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local UIKit = require(ReplicatedStorage:WaitForChild("UIKit"))

local visuals = script.Parent:WaitForChild("HeroVisuals")

local HeroIcons = {}

local function layer(parent, x, y, width, height, color, radius, rotation)
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(width, height)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = rotation or 0
	f.ZIndex = parent.ZIndex
	f.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = f
	return f
end

local CLOAK = Color3.fromRGB(34, 28, 40)
local BONE = Color3.fromRGB(226, 220, 204)
local CLAW = Color3.fromRGB(70, 60, 64)
local HIDE = Color3.fromRGB(96, 58, 38)
local HORN = Color3.fromRGB(232, 214, 176)
local BRONZE = Color3.fromRGB(176, 122, 58)
local PURPLE = Color3.fromRGB(150, 84, 220)
local STONE = Color3.fromRGB(92, 88, 84)
local STONE_DARK = Color3.fromRGB(58, 55, 52)
local EMBER = Color3.fromRGB(255, 40, 30)
local PUPIL = Color3.fromRGB(28, 12, 40)

-- drawn here: [hero id] = function(icon)
local DRAWN = {
	-- Fear Eater: a pale clawed hand out of the dark
	FearEater = function(icon)
		layer(icon, 1, 0, 22, 21, CLOAK, 8)
		layer(icon, 5, 11, 14, 7, BONE, 3)              -- palm
		layer(icon, 5, 4, 3, 10, BONE, 1)               -- fingers
		layer(icon, 9, 2, 3, 12, BONE, 1)
		layer(icon, 13, 2, 3, 12, BONE, 1)
		layer(icon, 17, 5, 3, 9, BONE, 1)
		for _, x in { 5, 9, 13, 17 } do
			layer(icon, x, x == 5 and 2 or x == 17 and 3 or 0, 3, 3, CLAW, 1)    -- claw tips
		end
	end,
	-- the Minotaur: a bull's head with two big horns, in a bronze helm band
	Minotaur = function(icon)
		layer(icon, 0, 1, 9, 4, HORN, 2, -25)           -- horns, sweeping up and out
		layer(icon, 15, 1, 9, 4, HORN, 2, 25)
		layer(icon, 1, 0, 3, 5, HORN, 1)
		layer(icon, 20, 0, 3, 5, HORN, 1)
		layer(icon, 6, 4, 12, 15, HIDE, 5)              -- head
		layer(icon, 6, 6, 12, 3, BRONZE, 1)             -- helm band
		layer(icon, 8, 14, 8, 6, Color3.fromRGB(70, 42, 28), 3)   -- muzzle
	end,
	-- Stonecarver: a bearded stone head with red eyes
	Stonecarver = function(icon)
		layer(icon, 5, 1, 14, 15, STONE, 6)              -- head
		layer(icon, 6, 11, 12, 10, STONE_DARK, 5)        -- beard
		layer(icon, 7, 7, 4, 2, EMBER, 1)                -- eyes
		layer(icon, 13, 7, 4, 2, EMBER, 1)
		layer(icon, 11, 3, 1, 7, STONE_DARK, 0)          -- a crack down the brow
	end,
}

-- the Maze Master: a watching purple eye
local function mazeMaster(icon)
	layer(icon, 1, 5, 22, 11, PURPLE, 6)
	layer(icon, 4, 7, 16, 7, Color3.fromRGB(230, 214, 250), 4)
	layer(icon, 9, 6, 6, 9, PUPIL, 3)
end

local function unknown(icon)
	layer(icon, 2, 0, 20, 21, Color3.fromRGB(40, 36, 44), 6)
	UIKit.label(icon, "?", "number", {
		Size = UDim2.fromScale(1, 1), TextSize = 18, ZIndex = icon.ZIndex,
		TextColor3 = Color3.fromRGB(210, 200, 190), TextXAlignment = Enum.TextXAlignment.Center,
	})
end

-- role: Config.Roles; heroId nil for an unknown monster
function HeroIcons.new(parent, heroId, role)
	local icon = Instance.new("Frame")
	icon.Name = "HeroIcon"
	icon.Size = UDim2.fromOffset(24, 21)
	icon.BackgroundTransparency = 1
	icon.ZIndex = parent.ZIndex + 1
	icon.Parent = parent
	if role == Config.Roles.MazeMaster then
		mazeMaster(icon)
	elseif heroId and DRAWN[heroId] then
		DRAWN[heroId](icon)
	else
		local hero = heroId and Heroes.get(heroId)
		local module = hero and hero.presentation and visuals:FindFirstChild(hero.presentation)
		local presentation = module and require(module)
		if presentation and presentation.drawIcon then
			presentation.drawIcon(icon, function(p, x, y, w, h, color, radius) layer(p, x, y, w, h, color, radius) end)
		else
			unknown(icon)
		end
	end
	return icon
end

return HeroIcons
