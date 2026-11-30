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

local CLOAK = Color3.fromRGB(46, 38, 56)
local CLOAK_DEEP = Color3.fromRGB(8, 6, 12)
local BONE = Color3.fromRGB(226, 220, 204)
local GHOST = Color3.fromRGB(190, 240, 255)
local HIDE = Color3.fromRGB(110, 66, 42)
local HIDE_LIGHT = Color3.fromRGB(150, 98, 64)
local HORN = Color3.fromRGB(238, 222, 186)
local BRONZE = Color3.fromRGB(214, 160, 76)
local PURPLE = Color3.fromRGB(150, 84, 220)
local PURPLE_BRIGHT = Color3.fromRGB(205, 150, 255)
local STONE = Color3.fromRGB(128, 122, 116)
local STONE_LIGHT = Color3.fromRGB(160, 154, 146)
local STONE_DARK = Color3.fromRGB(72, 68, 64)
local EMBER = Color3.fromRGB(255, 50, 36)
local PUPIL = Color3.fromRGB(20, 8, 30)
local INK = Color3.fromRGB(10, 8, 10)

-- a dark rim round a shape, so its silhouette reads on any background
local function outline(frame, thickness)
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = thickness or 1
	stroke.Transparency = 0.15
	stroke.Parent = frame
	return frame
end

-- drawn here: [hero id] = function(icon)
local DRAWN = {
	-- Fear Eater: an empty hood with two pale eyes, bony claws reaching up from below
	FearEater = function(icon)
		outline(layer(icon, 3, 0, 18, 21, CLOAK, 9))      -- hood
		layer(icon, 4, 1, 5, 12, Color3.fromRGB(64, 54, 78), 3)   -- its lit edge
		layer(icon, 7, 5, 10, 13, CLOAK_DEEP, 5)          -- the dark inside
		layer(icon, 9, 9, 2, 3, GHOST, 1)                 -- eyes
		layer(icon, 13, 9, 2, 3, GHOST, 1)
		outline(layer(icon, 1, 13, 3, 8, BONE, 1, -12))   -- claws at either side
		outline(layer(icon, 20, 13, 3, 8, BONE, 1, 12))
	end,
	-- the Minotaur: a bull's head, horns sweeping out, a bronze ring through the nose
	Minotaur = function(icon)
		outline(layer(icon, -1, 3, 11, 4, HORN, 2, 38))   -- horns, up and out from the head
		outline(layer(icon, 14, 3, 11, 4, HORN, 2, -38))
		outline(layer(icon, 6, 4, 12, 13, HIDE, 5))       -- head
		outline(layer(icon, 7, 12, 10, 8, HIDE_LIGHT, 4)) -- muzzle
		layer(icon, 8, 8, 3, 2, EMBER, 1)                 -- eyes
		layer(icon, 13, 8, 3, 2, EMBER, 1)
		layer(icon, 9, 14, 2, 2, INK, 1)                  -- nostrils
		layer(icon, 13, 14, 2, 2, INK, 1)
		outline(layer(icon, 10, 17, 4, 4, BRONZE, 2))     -- nose ring
	end,
	-- Stonecarver: a weathered stone head with a heavy brow, red eyes and a curled beard
	Stonecarver = function(icon)
		outline(layer(icon, 5, 0, 14, 14, STONE, 6))      -- head
		layer(icon, 6, 1, 5, 6, STONE_LIGHT, 3)           -- lit brow
		outline(layer(icon, 6, 12, 12, 9, STONE_DARK, 5))   -- beard
		for _, x in { 8, 11, 14 } do layer(icon, x, 14, 1, 5, Color3.fromRGB(52, 48, 46), 0) end   -- its curls
		layer(icon, 6, 5, 12, 2, STONE_DARK, 1)           -- brow ridge
		layer(icon, 7, 7, 4, 2, EMBER, 1)                 -- eyes
		layer(icon, 13, 7, 4, 2, EMBER, 1)
		layer(icon, 11, 7, 2, 5, STONE_LIGHT, 1)          -- nose
		layer(icon, 14, 1, 1, 5, STONE_DARK, 0)           -- a crack down the brow
	end,
}

-- the Maze Master: a watching purple eye with a slit pupil
local function mazeMaster(icon)
	outline(layer(icon, 0, 4, 24, 13, PURPLE, 7))
	layer(icon, 3, 6, 18, 9, Color3.fromRGB(236, 224, 250), 5)
	outline(layer(icon, 8, 5, 8, 11, PURPLE_BRIGHT, 4))
	layer(icon, 11, 5, 2, 11, PUPIL, 1)
	layer(icon, 8, 6, 2, 2, Color3.new(1, 1, 1), 1)   -- a glint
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
			presentation.drawIcon(icon, layer)
		else
			unknown(icon)
		end
	end
	return icon
end

return HeroIcons
