-- THE UI KIT: one look for every screen (the lobby, the HUD, the ability bar, prompts): carved dark
-- stone panels in a fine bronze frame, bevelled buttons, parchment text, gold for what matters.
-- The textures are grey-scale and tinted here (assets/textures/UI, made by tools/textures/ui_kit.py).
--
--   local UIKit = require(ReplicatedStorage.UIKit)
--   local outer, face = UIKit.panel(parent, { size = UDim2..., position = ..., anchor = ... })
--          -- outer: place and size it (it holds the drop shadow); face: put things in it
--   local button = UIKit.button(parent, "Start match", { kind = "primary" | "secondary" | "choice", color = ... })
--          -- button.Label is its text; UIKit.setSelected(button, on) for a choice
--   UIKit.label(parent, text, "display" | "title" | "heading" | "body" | "small" | "number", props)
--   UIKit.divider(parent, props)        -- a fine rule with a diamond in the middle
--   UIKit.pop(guiObject)                -- a quick swell, for something that just changed
--
-- Fonts: GrenzeGotisch (a gothic blackletter) only for big moments (the title, Victory/Defeat);
-- Merriweather (a sturdy serif) for headings and buttons; Builder Sans for small text and numbers.

local TweenService = game:GetService("TweenService")

local UIKit = {}

local function family(name) return "rbxasset://fonts/families/" .. name .. ".json" end
UIKit.FONT = {
	display = Font.new(family("GrenzeGotisch"), Enum.FontWeight.Bold),
	heading = Font.new(family("Merriweather"), Enum.FontWeight.Bold),
	body = Font.new(family("BuilderSans"), Enum.FontWeight.Medium),
	bold = Font.new(family("BuilderSans"), Enum.FontWeight.Bold),
	number = Font.new(family("BuilderSans"), Enum.FontWeight.Heavy),
}

UIKit.COLOR = {
	stone = Color3.fromRGB(38, 33, 42),       -- panels (tinted over the grey slab)
	stoneDeep = Color3.fromRGB(24, 21, 28),   -- wells inside panels (lists, slots)
	plate = Color3.fromRGB(62, 54, 64),       -- a button at rest
	bronze = Color3.fromRGB(176, 136, 78),    -- frames, rules
	gold = Color3.fromRGB(255, 208, 118),     -- what matters: the selected, the ready, victory
	ember = Color3.fromRGB(214, 92, 38),      -- the main action
	text = Color3.fromRGB(238, 226, 204),     -- parchment
	dim = Color3.fromRGB(160, 148, 132),
	good = Color3.fromRGB(132, 228, 150),
	bad = Color3.fromRGB(240, 104, 88),
	survivor = Color3.fromRGB(78, 196, 200),  -- (the sanctuaries' teal)
	monster = Color3.fromRGB(168, 78, 226),
	master = Color3.fromRGB(230, 170, 70),
	outline = Color3.fromRGB(12, 9, 10),      -- text outlines
}

UIKit.IMAGE = {
	panel = "rbxassetid://92074375849914",
	button = "rbxassetid://121040692354376",
	frame = "rbxassetid://119500555787281",
	shadow = "rbxassetid://110470384401566",
	grain = "rbxassetid://99349408836764",
	divider = "rbxassetid://136476767923612",
	ring = "rbxassetid://94923472290015",
	vignette = "rbxassetid://83111138306720",
}
local SLICE = Rect.new(32, 32, 96, 96)

-- Load them all early, so nothing pops in blank
task.spawn(function()
	local list = {}
	for _, id in UIKit.IMAGE do
		local i = Instance.new("ImageLabel")
		i.Image = id
		table.insert(list, i)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end)

local function sliced(parent, name, image, color, transparency)
	local i = Instance.new("ImageLabel")
	i.Name = name
	i.BackgroundTransparency = 1
	i.Image = image
	i.ImageColor3 = color or Color3.new(1, 1, 1)
	i.ImageTransparency = transparency or 0
	i.ScaleType = Enum.ScaleType.Slice
	i.SliceCenter = SLICE
	i.Size = UDim2.fromScale(1, 1)
	i.Parent = parent
	return i
end

-- A darker gradient top to bottom (laid on a slab: light from above)
local function shade(parent, top, bottom)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.new(top, top, top), Color3.new(bottom, bottom, bottom))
	g.Parent = parent
	return g
end

-- A stone PANEL. opts: size, position, anchor, color, frame (bronze frame, default on), grain
-- (default on), shadow (default on), sliceScale (how big the corners are drawn, default 0.5),
-- name, parent. Returns outer (place it) and face (fill it).
function UIKit.panel(parent, opts)
	opts = opts or {}
	local outer = Instance.new("Frame")
	outer.Name = opts.name or "Panel"
	outer.BackgroundTransparency = 1
	outer.Size = opts.size or UDim2.fromScale(1, 1)
	outer.Position = opts.position or UDim2.new()
	outer.AnchorPoint = opts.anchor or Vector2.zero
	local scale = opts.sliceScale or 0.5
	if opts.shadow ~= false then
		local s = sliced(outer, "Shadow", UIKit.IMAGE.shadow, Color3.new(0, 0, 0), 0.2)
		s.SliceScale = scale * 1.4
		s.Size = UDim2.new(1, 36, 1, 40)
		s.Position = UDim2.fromOffset(-18, -12)
		s.ZIndex = 0
	end
	local face = sliced(outer, "Face", UIKit.IMAGE.panel, opts.color or UIKit.COLOR.stone)
	face.SliceScale = scale
	face.ZIndex = 1
	shade(face, 1, 0.78)
	if opts.grain ~= false then
		local g = Instance.new("ImageLabel")
		g.Name = "Grain"
		g.BackgroundTransparency = 1
		g.Image = UIKit.IMAGE.grain
		g.ImageTransparency = 0.93
		g.ScaleType = Enum.ScaleType.Tile
		g.TileSize = UDim2.fromOffset(180, 180)
		g.Size = UDim2.new(1, -6, 1, -6)
		g.Position = UDim2.fromOffset(3, 3)
		g.Parent = face
		Instance.new("UICorner", g).CornerRadius = UDim.new(0, 6)
	end
	if opts.frame ~= false then
		local f = sliced(face, "Frame", UIKit.IMAGE.frame, opts.frameColor or UIKit.COLOR.bronze, 0.15)
		f.SliceScale = scale
		f.ZIndex = 5
	end
	outer.Parent = parent
	return outer, face
end

-- A sunken WELL inside a panel (lists, slots): darker, no frame
function UIKit.well(parent, opts)
	opts = opts or {}
	local w = sliced(parent, opts.name or "Well", UIKit.IMAGE.panel, opts.color or UIKit.COLOR.stoneDeep)
	w.SliceScale = 0.35
	w.Size = opts.size or UDim2.fromScale(1, 1)
	w.Position = opts.position or UDim2.new()
	shade(w, 0.75, 1)                    -- (sunk: darker at the top, where the lip shades it)
	return w
end

local STYLES = {
	display = { font = "display", size = 54, color = "gold", stroke = 2.5 },
	title = { font = "display", size = 34, color = "gold", stroke = 2 },
	heading = { font = "heading", size = 16, color = "text", stroke = 1 },
	body = { font = "body", size = 15, color = "text" },
	small = { font = "body", size = 13, color = "dim" },
	number = { font = "number", size = 24, color = "text", stroke = 1.5 },
	button = { font = "heading", size = 16, color = "text", stroke = 1.5 },
}

-- A LABEL in one of the styles. props: any TextLabel properties to set after
function UIKit.label(parent, text, style, props)
	local s = STYLES[style or "body"] or STYLES.body
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = UIKit.FONT[s.font]
	l.TextSize = s.size
	l.TextColor3 = UIKit.COLOR[s.color]
	l.Text = text or ""
	l.Size = UDim2.new(1, 0, 0, s.size + 6)
	if s.stroke then
		local st = Instance.new("UIStroke")
		st.Color = UIKit.COLOR.outline
		st.Thickness = s.stroke
		st.Transparency = 0.25
		st.Parent = l
	end
	if style == "display" or style == "title" then      -- gold leaf: brighter at the top
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 190)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 205, 110)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 128, 52)),
		})
		g.Parent = l
	end
	for k, v in props or {} do l[k] = v end
	l.Parent = parent
	return l
end

-- A fine rule with a diamond in the middle. props: TextLabel-like overrides (Size, Position, ...)
function UIKit.divider(parent, props)
	local d = Instance.new("ImageLabel")
	d.Name = "Divider"
	d.BackgroundTransparency = 1
	d.Image = UIKit.IMAGE.divider
	d.ImageColor3 = UIKit.COLOR.bronze
	d.ImageTransparency = 0.2
	d.Size = UDim2.new(1, 0, 0, 14)
	d.ScaleType = Enum.ScaleType.Stretch
	for k, v in props or {} do d[k] = v end
	d.Parent = parent
	return d
end

-- A BUTTON: a bevelled plate with its text on it. opts: kind ("primary": ember, big; "secondary";
-- "choice": a toggle among others, gold-framed when selected), color (the plate's), textSize,
-- size, position, anchor, layoutOrder. Returns the ImageButton (button.Label: its text).
-- Hovering lightens it, pressing presses it in (a little smaller, darker).
local KINDS = {
	primary = { color = "ember", text = 20 },
	secondary = { color = "plate", text = 16 },
	choice = { color = "plate", text = 15 },
}
function UIKit.button(parent, text, opts)
	opts = opts or {}
	local kind = KINDS[opts.kind or "secondary"] or KINDS.secondary
	local base = opts.color or UIKit.COLOR[kind.color]
	local b = Instance.new("ImageButton")
	b.Name = opts.name or "Button"
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Image = UIKit.IMAGE.button
	b.ImageColor3 = base
	b.ScaleType = Enum.ScaleType.Slice
	b.SliceCenter = SLICE
	b.SliceScale = 0.4
	b.Size = opts.size or UDim2.fromOffset(160, 44)
	b.Position = opts.position or UDim2.new()
	b.AnchorPoint = opts.anchor or Vector2.zero
	b.LayoutOrder = opts.layoutOrder or 0
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local label = UIKit.label(b, text, "button", {
		Name = "Label", Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0),
		TextSize = opts.textSize or kind.text, TextWrapped = true, ZIndex = 3,
	})
	-- the selected frame (a choice): the bronze frame picture, in gold
	local rim = sliced(b, "Rim", UIKit.IMAGE.frame, UIKit.COLOR.gold, 1)
	rim.SliceScale = 0.4
	rim.ZIndex = 4
	b:SetAttribute("Base", base)

	local function look()
		local state = b.GuiState
		local c = b:GetAttribute("Base") or base
		local enabled = b:GetAttribute("Disabled") ~= true
		if not enabled then
			b.ImageColor3 = c:Lerp(Color3.new(0.2, 0.2, 0.2), 0.6)
			label.TextTransparency = 0.45
			scale.Scale = 1
			return
		end
		label.TextTransparency = 0
		if state == Enum.GuiState.Press then
			b.ImageColor3 = c:Lerp(Color3.new(0, 0, 0), 0.2)
			scale.Scale = 0.96
		elseif state == Enum.GuiState.Hover then
			b.ImageColor3 = c:Lerp(Color3.new(1, 1, 1), 0.14)
			scale.Scale = 1.02
		else
			b.ImageColor3 = c
			scale.Scale = 1
		end
	end
	b:GetPropertyChangedSignal("GuiState"):Connect(look)
	b:GetAttributeChangedSignal("Base"):Connect(look)
	b:GetAttributeChangedSignal("Disabled"):Connect(look)
	look()
	b.Parent = parent
	return b
end

-- A choice's selected look: the gold rim, its text gold
function UIKit.setSelected(button, on)
	local rim = button:FindFirstChild("Rim")
	if rim then rim.ImageTransparency = on and 0 or 1 end
	local label = button:FindFirstChild("Label")
	if label then label.TextColor3 = on and UIKit.COLOR.gold or UIKit.COLOR.text end
	-- (and a warmer face; remembering what it was)
	if button:GetAttribute("RestBase") == nil then button:SetAttribute("RestBase", button:GetAttribute("Base")) end
	local rest = button:GetAttribute("RestBase")
	button:SetAttribute("Base", on and rest:Lerp(Color3.fromRGB(130, 96, 60), 0.35) or rest)
end

-- Greyed out (and not reacting to the mouse) or not
function UIKit.setEnabled(button, on)
	button:SetAttribute("Disabled", not on or nil)
	button.Active = on
end

-- A quick swell and settle: for something that just changed
function UIKit.pop(object, amount)
	local s = object:FindFirstChild("PopScale")
	if not s then
		s = Instance.new("UIScale")
		s.Name = "PopScale"
		s.Parent = object
	end
	s.Scale = 1 + (amount or 0.12)
	TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

return UIKit
