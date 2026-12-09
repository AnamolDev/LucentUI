--[[
	UILibrary.lua  ·  Lucent UI  ·  v1.0.0
	================================================================================
	A self-contained, reusable liquid-glass interface library for Roblox.

	Design goals
		• One file, no dependencies. Drop it into ReplicatedStorage or loadstring it.
		• Clear API: Window → Tab → Section → Element.
		• Fully themeable: colours, transparency, corner radius, animation speed.
		• Polished glass look: translucent charcoal, soft rim light, gradients,
		  restrained accent glow, smooth 200–300ms easing.
		• Works on desktop and touch. No external images required (icons optional).

	API at a glance
		local UI = loadstring(game:HttpGet("..."))()
		local Window = UI:CreateWindow({ Title = "My Script", Subtitle = "Settings" })
		local Tab = Window:AddTab("General", "sliders")
		local Section = Tab:AddLeftSection("Appearance", { Description = "..." })
		Section:AddToggle("Blur", { Text = "Glass blur", Default = true, Callback = fn })
		Section:AddSlider("Radius", { Text = "Corner radius", Min = 0, Max = 24, Default = 14 })
		UI:Notify({ Title = "Saved", Text = "Settings applied", Type = "success" })
		UI:Dialog({ Title = "Reset?", Text = "This cannot be undone.", ... })

	License: MIT.  Original work — no code copied from other libraries.
	================================================================================
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")

local Library = {}
Library.__index = Library
Library.Name = "Lucent"
Library.Version = "1.0.0"

-- Optional icon pack. Any Lucide-compatible pack works; see README.
Library.IconPackUrl = "https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua"
Library.Icons = {}
Library.IconsLoaded = false

Library.Presets = {
	Lavender = Color3.fromRGB(162, 155, 254),
	Sky = Color3.fromRGB(116, 185, 255),
	Mint = Color3.fromRGB(85, 239, 196),
	Peach = Color3.fromRGB(255, 159, 130),
	Rose = Color3.fromRGB(255, 118, 168),
	Amber = Color3.fromRGB(253, 203, 110),
	Coral = Color3.fromRGB(255, 107, 107),
	Mono = Color3.fromRGB(226, 232, 240),
}

--------------------------------------------------------------------------------
-- Theme
--------------------------------------------------------------------------------

local Theme = {
	-- Surfaces (charcoal glass)
	Window = Color3.fromRGB(22, 23, 27),
	Surface = Color3.fromRGB(30, 32, 37),
	SurfaceAlt = Color3.fromRGB(42, 45, 52),
	Raised = Color3.fromRGB(52, 56, 64),
	Stroke = Color3.fromRGB(255, 255, 255),
	Shadow = Color3.fromRGB(0, 0, 0),

	-- Text
	Text = Color3.fromRGB(238, 240, 246),
	SubText = Color3.fromRGB(148, 153, 165),
	Muted = Color3.fromRGB(104, 109, 121),

	-- Accent
	Accent = Color3.fromRGB(162, 155, 254),
	AccentAlt = Color3.fromRGB(116, 185, 255),
	OnAccent = Color3.fromRGB(18, 19, 24),

	-- Success / warning / error for notifications
	Success = Color3.fromRGB(85, 239, 196),
	Warning = Color3.fromRGB(253, 203, 110),
	Error = Color3.fromRGB(255, 107, 107),
	Info = Color3.fromRGB(116, 185, 255),

	-- Transparency 0 = opaque, 1 = invisible
	Transparency = 0.16,          -- window pane
	SurfaceTransparency = 0.55,   -- sections / rows
	StrokeTransparency = 0.86,
	TextTransparency = 0,
	AccentTransparency = 0,

	-- Shape
	Radius = 14,
	RadiusSmall = 10,
	RadiusPill = 999,

	-- Motion
	Animate = true,
	AnimationSpeed = 1,
	AnimationTime = 0.22,

	-- Typography
	Font = Enum.Font.Gotham,
	FontMedium = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,

	-- Backdrop
	Blur = 18,
	BlurEnabled = true,
}

Library.Theme = Theme

--------------------------------------------------------------------------------
-- Small utilities
--------------------------------------------------------------------------------

local function new(class, props, children)
	local instance = Instance.new(class)
	if props then
		for key, value in pairs(props) do
			if key ~= "Parent" then
				instance[key] = value
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = instance
		end
	end
	if props and props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end
Library.New = new

local function corner(instance, radius)
	local value = radius
	if value == nil then
		value = Theme.Radius
	end
	return new("UICorner", {
		CornerRadius = UDim.new(0, value),
		Parent = instance,
	})
end

local function stroke(instance, transparency, thickness, color)
	return new("UIStroke", {
		Color = color or Theme.Stroke,
		Transparency = transparency or Theme.StrokeTransparency,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = instance,
	})
end

local function padding(instance, top, right, bottom, left)
	return new("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingRight = UDim.new(0, right or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		PaddingLeft = UDim.new(0, left or 0),
		Parent = instance,
	})
end

local function list(parent, gap, horizontal, align)
	return new("UIListLayout", {
		FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, gap or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

local function tween(instance, goal, duration, style)
	if not Theme.Animate then
		for key, value in pairs(goal) do
			instance[key] = value
		end
		return nil
	end
	local speed = math.max(Theme.AnimationSpeed, 0.05)
	local info = TweenInfo.new(
		(duration or Theme.AnimationTime) / speed,
		style or Enum.EasingStyle.Quint,
		Enum.EasingDirection.Out
	)
	local anim = TweenService:Create(instance, info, goal)
	anim:Play()
	return anim
end

local function clamp(value, minValue, maxValue)
	if value < minValue then return minValue end
	if value > maxValue then return maxValue end
	return value
end

local function round(value, places)
	local mult = 10 ^ (places or 0)
	return math.floor(value * mult + 0.5) / mult
end

local function colorToHex(color)
	return string.format("#%02X%02X%02X",
		math.floor(clamp(color.R, 0, 1) * 255 + 0.5),
		math.floor(clamp(color.G, 0, 1) * 255 + 0.5),
		math.floor(clamp(color.B, 0, 1) * 255 + 0.5))
end

local function hexToColor(text)
	text = tostring(text or ""):gsub("%s", "")
	local hex = text:match("^#?(%x%x%x%x%x%x)$")
	if not hex then return nil end
	return Color3.fromRGB(
		tonumber(hex:sub(1, 2), 16),
		tonumber(hex:sub(3, 4), 16),
		tonumber(hex:sub(5, 6), 16)
	)
end

local function formatNumber(value, places)
	if places and places > 0 then
		return string.format("%." .. places .. "f", value)
	end
	return tostring(math.floor(value + 0.5))
end

local function copyTable(source)
	local result = {}
	for key, value in pairs(source) do
		result[key] = value
	end
	return result
end

--------------------------------------------------------------------------------
-- Icons
--------------------------------------------------------------------------------

local iconRegistry = setmetatable({}, { __mode = "k" })

local function applyIcon(holder)
	local record = iconRegistry[holder]
	if not record then return end
	local pack = Library.Icons[record.name]
	if pack and pack.Image then
		record.image.Image = pack.Image
		record.image.ImageRectSize = pack.RectSize or Vector2.new(0, 0)
		record.image.ImageRectOffset = pack.RectOffset or Vector2.new(0, 0)
		record.image.ImageColor3 = record.color or Color3.new(1, 1, 1)
		record.image.ImageTransparency = 0
		record.letter.Visible = false
	else
		record.image.ImageTransparency = 1
		record.letter.Visible = true
		record.letter.TextColor3 = record.color or Color3.new(1, 1, 1)
	end
end

local function refreshIcons()
	for holder in pairs(iconRegistry) do
		applyIcon(holder)
	end
end

local function createIcon(parent, name, size, color)
	size = size or 16
	local holder = new("Frame", {
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local image = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Parent = holder,
	})
	local letter = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = size,
		TextColor3 = color or Color3.new(1, 1, 1),
		Text = string.upper(string.sub(tostring(name or "?"), 1, 1)),
		Parent = holder,
	})
	iconRegistry[holder] = {
		image = image,
		letter = letter,
		name = name,
		color = color,
	}
	applyIcon(holder)
	return holder
end
Library.CreateIcon = createIcon

function Library:SetIcon(name, value)
	if type(value) == "table" then
		self.Icons[name] = {
			Image = value.Image or value.image or value[1],
			RectSize = value.ImageRectSize or value.imageRectSize or value[2],
			RectOffset = value.ImageRectOffset or value.imageRectOffset or value[3],
		}
	elseif type(value) == "string" then
		self.Icons[name] = { Image = value }
	end
	refreshIcons()
end

function Library:HasIcon(name)
	return self.Icons[name] ~= nil
end

function Library:RefreshIcons()
	refreshIcons()
end

function Library:LoadIcons(url)
	if self.IconsLoaded then return true end
	url = url or self.IconPackUrl
	if type(game.HttpGet) ~= "function" then
		return false
	end
	local okSource, source = pcall(function()
		return game:HttpGet(url)
	end)
	if not okSource or type(source) ~= "string" or #source == 0 then
		return false
	end
	local chunk = loadstring(source)
	if not chunk then return false end
	local okData, data = pcall(chunk)
	if not okData or type(data) ~= "table" then
		return false
	end
	for name, value in pairs(data) do
		self:SetIcon(name, value)
	end
	self.IconsLoaded = true
	refreshIcons()
	return true
end

--------------------------------------------------------------------------------
-- File system (optional: configs work in memory if executors lack these)
--------------------------------------------------------------------------------

local function hasFileApi()
	return type(writefile) == "function"
		and type(readfile) == "function"
		and type(isfile) == "function"
		and type(makefolder) == "function"
		and type(isfolder) == "function"
end
Library.HasFileApi = hasFileApi

local function ensureFolder(path)
	if not hasFileApi() then return end
	if isfolder and not isfolder(path) and type(makefolder) == "function" then
		pcall(makefolder, path)
	end
end

--------------------------------------------------------------------------------
-- Library instance
--------------------------------------------------------------------------------

local Lib = setmetatable({}, Library)
Lib.Theme = Theme
Lib.Icons = Library.Icons

Lib.Windows = {}
Lib.Toggles = {}
Lib.Options = {}
Lib.Flags = {}
Lib.Registry = {}      -- ordered list of elements, used by search + configs
Lib.Refreshers = {}    -- live theme refresh hooks

function Lib:Refresh()
	for _, fn in ipairs(self.Refreshers) do
		pcall(fn)
	end
end

function Lib:SetTheme(overrides)
	for key, value in pairs(overrides or {}) do
		if type(value) == "table" and type(self.Theme[key]) == "table" then
			for innerKey, innerValue in pairs(value) do
				self.Theme[key][innerKey] = innerValue
			end
		else
			self.Theme[key] = value
		end
	end
	if self.Theme == Theme then
		-- shared table; nothing further required
	end
	if self.Window then
		self.Window:_ApplyTheme()
	end
	self:Refresh()
end

function Lib:SetAccent(color)
	self.Theme.Accent = color or self.Presets.Lavender
	self:Refresh()
end

function Lib:SetTransparency(value)
	self.Theme.Transparency = clamp(value, 0.05, 0.85)
	if self.Window then
		self.Window:_ApplyTheme()
	end
	self:Refresh()
end

function Lib:SetRadius(value)
	self.Theme.Radius = clamp(math.floor(value), 0, 32)
	self.Theme.RadiusSmall = clamp(math.floor(value * 0.7), 0, 24)
	if self.Window then
		self.Window:_ApplyTheme()
	end
	self:Refresh()
end

function Lib:SetAnimation(enabled, speed)
	self.Theme.Animate = enabled ~= false
	if type(speed) == "number" then
		self.Theme.AnimationSpeed = clamp(speed, 0.25, 4)
	end
end

function Lib:SetBlur(size)
	self.Theme.Blur = clamp(size or 18, 0, 32)
	if self.Window and self.Window._Blur then
		self.Window._Blur.Size = self.Theme.BlurEnabled and self.Theme.Blur or 0
	end
end

--------------------------------------------------------------------------------
-- Shared layout constants
--------------------------------------------------------------------------------

local HEADER_HEIGHT = 54
local SIDEBAR_WIDTH = 176
local STATUS_HEIGHT = 26
local MIN_WIDTH = 360
local MIN_HEIGHT = 300

local function viewportSize()
	local camera = workspace.CurrentCamera
	if camera then
		return camera.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function isPrimaryInput(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

--------------------------------------------------------------------------------
-- Dragging / resizing
--------------------------------------------------------------------------------

local function makeDraggable(frame, handle, isLocked, onMoved)
	local active = false
	local startMouse = Vector2.new()
	local startPosition = UDim2.new()
	local connection

	handle.InputBegan:Connect(function(input)
		if not isPrimaryInput(input) then return end
		if isLocked and isLocked() then return end
		active = true
		startMouse = UserInputService:GetMouseLocation()
		startPosition = frame.Position
		if connection then
			connection:Disconnect()
		end
		connection = RunService.RenderStepped:Connect(function()
			if not active then return end
			local delta = UserInputService:GetMouseLocation() - startMouse
			frame.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end)
	end)

	local function finish()
		if not active then return end
		active = false
		if connection then
			connection:Disconnect()
			connection = nil
		end
		local viewport = viewportSize()
		local position = frame.AbsolutePosition
		local size = frame.AbsoluteSize
		local x = clamp(position.X, 8, math.max(8, viewport.X - size.X - 8))
		local y = clamp(position.Y, 8, math.max(8, viewport.Y - size.Y - 8))
		frame.AnchorPoint = Vector2.new(0, 0)
		frame.Position = UDim2.fromOffset(x, y)
		if onMoved then
			onMoved()
		end
	end

	UserInputService.InputEnded:Connect(function(input)
		if isPrimaryInput(input) then
			finish()
		end
	end)
end

local function makeResizable(frame, handle, onResized)
	local active = false
	local startMouse = Vector2.new()
	local startSize = Vector2.new()
	local connection

	handle.InputBegan:Connect(function(input)
		if not isPrimaryInput(input) then return end
		active = true
		startMouse = UserInputService:GetMouseLocation()
		startSize = Vector2.new(frame.AbsoluteSize.X, frame.AbsoluteSize.Y)
		if connection then
			connection:Disconnect()
		end
		connection = RunService.RenderStepped:Connect(function()
			if not active then return end
			local delta = UserInputService:GetMouseLocation() - startMouse
			local width = math.max(MIN_WIDTH, startSize.X + delta.X)
			local height = math.max(MIN_HEIGHT, startSize.Y + delta.Y)
			frame.Size = UDim2.fromOffset(width, height)
			if onResized then
				onResized()
			end
		end)
	end)

	UserInputService.InputEnded:Connect(function(input)
		if isPrimaryInput(input) then
			active = false
			if connection then
				connection:Disconnect()
				connection = nil
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

local WindowClass = {}
WindowClass.__index = WindowClass

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, result = pcall(gethui)
		if ok and result then
			return result
		end
	end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Lib:CreateWindow(options)
	options = options or {}

	-- Unload a previous instance instead of stacking windows.
	if self.Window then
		pcall(function()
			self.Window:Destroy()
		end)
	end

	local title = options.Title or "Lucent"
	local subtitle = options.Subtitle or "Settings"
	local folder = options.Folder or "Lucent"
	local toggleKey = options.ToggleKey or Enum.KeyCode.RightShift

	local ScreenGui = new("ScreenGui", {
		Name = "LucentUI",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
		Parent = getGuiParent(),
	})

	local blur = new("BlurEffect", {
		Name = "LucentBlur",
		Size = Theme.BlurEnabled and Theme.Blur or 0,
		Parent = Lighting,
	})

	local viewport = viewportSize()
	local defaultWidth = clamp(viewport.X - 160, 380, 700)
	local defaultHeight = clamp(viewport.Y - 160, 340, 470)
	local size = options.Size or UDim2.fromOffset(defaultWidth, defaultHeight)

	local window = new("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = Theme.Transparency,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = ScreenGui,
	})
	local windowCorner = corner(window, Theme.Radius + 2)
	local windowStroke = stroke(window, Theme.StrokeTransparency, 1)

	-- Soft inner sheen: light falls from the top-left like real glass.
	local gloss = new("Frame", {
		Name = "Gloss",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Text,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = window,
	})
	corner(gloss, Theme.Radius + 2)
	new("UIGradient", {
		Rotation = 115,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.965),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(1, 0.975),
		}),
		Parent = gloss,
	})
	gloss.Active = false

	local Win = setmetatable({
		UI = self,
		Options = options,
		Title = title,
		Subtitle = subtitle,
		Folder = folder,
		ToggleKey = toggleKey,
		Root = ScreenGui,
		Blur = blur,
		Frame = window,
		_Stroke = windowStroke,
		_Corner = windowCorner,
		_Gloss = gloss,
		_Tabs = {},
		_ActiveTab = nil,
		_Minimized = false,
		_Visible = true,
		_Locked = false,
		_Search = nil,
	}, WindowClass)

	self.Window = Win
	Lib.Folder = folder

	-- ── Header ──────────────────────────────────────────────────────────────
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 10,
		Parent = window,
	})

	local logo = new("Frame", {
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(0, 15, 0.5, -15),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 11,
		Parent = header,
	})
	corner(logo, 9)
	new("UIGradient", {
		Rotation = 135,
		Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
		Parent = logo,
	})
	local logoIcon = createIcon(logo, options.Icon or "hexagon", 15, Color3.new(1, 1, 1))
	logoIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	logoIcon.Position = UDim2.fromScale(0.5, 0.5)

	local titleLabel = new("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 56, 0, 11),
		Size = UDim2.new(0.55, 0, 0, 18),
		Font = Theme.FontBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = title,
		ZIndex = 11,
		Parent = header,
	})
	local subtitleLabel = new("TextLabel", {
		Name = "Subtitle",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 56, 0, 29),
		Size = UDim2.new(0.55, 0, 0, 14),
		Font = Theme.Font,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SubText,
		Text = subtitle,
		ZIndex = 11,
		Parent = header,
	})

	-- Window controls (drawn from primitives, no font dependency).
	local controls = new("Frame", {
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(96, 28),
		BackgroundTransparency = 1,
		ZIndex = 11,
		Parent = header,
	})
	list(controls, 4, true, Enum.HorizontalAlignment.Right)

	local function makeControl(name, glyph, hoverColor, callback)
		local button = new("TextButton", {
			Name = name,
			Size = UDim2.fromOffset(28, 28),
			BackgroundColor3 = hoverColor or Theme.SurfaceAlt,
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 12,
			Parent = controls,
		})
		corner(button, 8)
		local iconHolder = createIcon(button, glyph, 14, Theme.SubText)
		iconHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		iconHolder.Position = UDim2.fromScale(0.5, 0.5)
		button.MouseEnter:Connect(function()
			tween(button, { BackgroundTransparency = 0.88 })
			iconHolder:FindFirstChildOfClass("ImageLabel").ImageColor3 = Theme.Text
			iconHolder:FindFirstChildOfClass("TextLabel").TextColor3 = Theme.Text
		end)
		button.MouseLeave:Connect(function()
			tween(button, { BackgroundTransparency = 1 })
			iconHolder:FindFirstChildOfClass("ImageLabel").ImageColor3 = Theme.SubText
			iconHolder:FindFirstChildOfClass("TextLabel").TextColor3 = Theme.SubText
		end)
		button.Activated:Connect(callback)
		return button
	end

	makeControl("Minimize", "minus", nil, function()
		Win:SetMinimized(not Win._Minimized)
	end)
	makeControl("Close", "x", Theme.Error, function()
		Win:SetVisible(false)
	end)

	-- Header drag + double click to minimize.
	makeDraggable(window, header, function()
		return Win._Locked
	end)
	makeDraggable(window, titleLabel, function()
		return Win._Locked
	end)
	local lastHeaderClick = 0
	header.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local now = os.clock()
		if now - lastHeaderClick < 0.35 then
			Win:SetMinimized(not Win._Minimized)
			lastHeaderClick = 0
		else
			lastHeaderClick = now
		end
	end)

	-- Divider under the header.
	local divider = new("Frame", {
		Size = UDim2.new(1, -28, 0, 1),
		Position = UDim2.new(0, 14, 0, HEADER_HEIGHT - 1),
		BackgroundColor3 = Theme.Stroke,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		ZIndex = 11,
		Parent = window,
	})
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.5, 0.92),
			NumberSequenceKeypoint.new(1, 0.75),
		}),
		Parent = divider,
	})

	-- ── Sidebar ─────────────────────────────────────────────────────────────
	local sidebar = new("Frame", {
		Name = "Sidebar",
		Position = UDim2.new(0, 0, 0, HEADER_HEIGHT),
		Size = UDim2.new(0, SIDEBAR_WIDTH, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = window,
	})

	local sidebarLine = new("Frame", {
		Size = UDim2.new(0, 1, 1, -20),
		Position = UDim2.new(0, SIDEBAR_WIDTH - 1, 0, 10),
		BackgroundColor3 = Theme.Stroke,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Parent = sidebar,
	})
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.92),
			NumberSequenceKeypoint.new(0.7, 0.92),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = sidebarLine,
	})

	local tabListPadding = new("Frame", {
		Size = UDim2.new(1, 0, 1, -64),
		BackgroundTransparency = 1,
		Parent = sidebar,
	})
	padding(tabListPadding, 10, 10, 4, 10)

	local tabList = new("ScrollingFrame", {
		Name = "Tabs",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Stroke,
		ScrollBarImageTransparency = 0.8,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = tabListPadding,
	})
	list(tabList, 4)

	-- Footer / account chip.
	local footer = new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		Parent = sidebar,
	})
	local footerCard = new("TextButton", {
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.75,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.new(0, 10, 0, 4),
		Parent = footer,
	})
	corner(footerCard, Theme.RadiusSmall)
	stroke(footerCard, 0.93, 1)
	local avatar = new("Frame", {
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.new(0, 7, 0.5, -13),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = footerCard,
	})
	corner(avatar, 8)
	new("UIGradient", {
		Rotation = 135,
		Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
		Parent = avatar,
	})
	local localPlayer = Players.LocalPlayer
	local displayName = localPlayer and (localPlayer.DisplayName) or "Player"
	local initial = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = string.upper(string.sub(displayName, 1, 1)),
		Font = Theme.FontBold,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = avatar,
	})
	local nameLabel = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 40, 0, 6),
		Size = UDim2.new(1, -46, 0, 14),
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = displayName,
		Parent = footerCard,
	})
	local versionLabel = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 40, 0, 20),
		Size = UDim2.new(1, -46, 0, 12),
		Font = Theme.Font,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Muted,
		Text = string.format("%s v%s", self.Name, self.Version),
		Parent = footerCard,
	})

	-- ── Content ─────────────────────────────────────────────────────────────
	local content = new("Frame", {
		Name = "Content",
		Position = UDim2.new(0, SIDEBAR_WIDTH, 0, HEADER_HEIGHT),
		Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = window,
	})

	local contentHeader = new("Frame", {
		Name = "ContentHeader",
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = content,
	})

	local tabTitle = new("TextLabel", {
		Name = "TabTitle",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 18, 0, 0),
		Size = UDim2.new(0.45, 0, 1, 0),
		Font = Theme.FontBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = "",
		Parent = contentHeader,
	})

	local subtabBar = new("Frame", {
		Name = "SubTabs",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.6, 0, 0.5, 0),
		Size = UDim2.fromOffset(10, 26),
		BackgroundTransparency = 1,
		Parent = contentHeader,
	})
	list(subtabBar, 4, true, Enum.HorizontalAlignment.Center)
	subtabBar.AutomaticSize = Enum.AutomaticSize.X

	local searchButton = new("TextButton", {
		Name = "Search",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.9,
		Text = "",
		AutoButtonColor = false,
		Parent = contentHeader,
	})
	corner(searchButton, 8)
	stroke(searchButton, 0.9, 1)
	local searchIcon = createIcon(searchButton, "search", 14, Theme.SubText)
	searchIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	searchIcon.Position = UDim2.fromScale(0.5, 0.5)
	searchButton.MouseEnter:Connect(function()
		tween(searchButton, { BackgroundTransparency = 0.75 })
	end)
	searchButton.MouseLeave:Connect(function()
		tween(searchButton, { BackgroundTransparency = 0.9 })
	end)

	local body = new("ScrollingFrame", {
		Name = "Body",
		Position = UDim2.new(0, 0, 0, 44),
		Size = UDim2.new(1, 0, 1, -44 - STATUS_HEIGHT),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Stroke,
		ScrollBarImageTransparency = 0.75,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = content,
	})
	local bodyPadding = new("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 16),
		PaddingLeft = UDim.new(0, 16),
		PaddingRight = UDim.new(0, 16),
		Parent = body,
	})

	local leftColumn = new("Frame", {
		Name = "Left",
		Size = UDim2.new(0.5, -6, 0, 0),
		BackgroundTransparency = 1,
		Parent = body,
	})
	leftColumn.AutomaticSize = Enum.AutomaticSize.Y
	list(leftColumn, 10)

	local rightColumn = new("Frame", {
		Name = "Right",
		Position = UDim2.new(0.5, 6, 0, 0),
		Size = UDim2.new(0.5, -6, 0, 0),
		BackgroundTransparency = 1,
		Parent = body,
	})
	rightColumn.AutomaticSize = Enum.AutomaticSize.Y
	list(rightColumn, 10)

	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Win:_Layout()
	end)
	leftColumn:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if Win._Stacked then
			rightColumn.Position = UDim2.new(0, 0, 0, leftColumn.AbsoluteSize.Y + 10)
		end
	end)
	task.defer(function()
		Win:_Layout()
	end)

	-- Status bar.
	local statusBar = new("Frame", {
		Name = "Status",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, STATUS_HEIGHT),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local hint = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 18, 0, 0),
		Size = UDim2.new(0.6, 0, 1, 0),
		Font = Theme.Font,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Muted,
		Text = string.format("Press %s to toggle  ·  drag header to move  ·  drag corner to resize", (tostring(toggleKey):gsub("Enum.KeyCode.", ""))),
		Parent = statusBar,
	})
	local statusRight = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 0),
		Size = UDim2.new(0.35, 0, 1, 0),
		Font = Theme.Font,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.Muted,
		Text = "Lucent · ready",
		Parent = statusBar,
	})

	-- Resize grip.
	local grip = new("Frame", {
		Name = "ResizeGrip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -4, 1, -4),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		ZIndex = 15,
		Parent = window,
	})
	for i = 1, 3 do
		local line = new("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -2 - (i - 1) * 4, 1, -2),
			Size = UDim2.fromOffset(2 + (i - 1) * 4, 2),
			Rotation = -45,
			BackgroundColor3 = Theme.Stroke,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			Parent = grip,
		})
		line.BorderSizePixel = 0
	end

	Win.Header = header
	Win.Sidebar = sidebar
	Win.TabList = tabList
	Win.Content = content
	Win.ContentHeader = contentHeader
	Win.TabTitle = tabTitle
	Win.SubTabBar = subtabBar
	Win.Body = body
	Win.LeftColumn = leftColumn
	Win.RightColumn = rightColumn
	Win.TitleLabel = titleLabel
	Win.SubtitleLabel = subtitleLabel
	Win.StatusRight = statusRight
	Win.Grip = grip
	Win.SearchButton = searchButton

	-- Popup layer lives above the body so dropdowns are never clipped.
	local popupLayer = new("Frame", {
		Name = "PopupLayer",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = false,
		ZIndex = 300,
		Parent = window,
	})
	Win.PopupLayer = popupLayer

	-- ── Behaviour ───────────────────────────────────────────────────────────
	makeResizable(window, grip, function()
		Win:_Layout()
	end)

	local toggleConnection = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Win.ToggleKey then
			Win:ToggleVisible()
		end
	end)
	Win._ToggleConnection = toggleConnection

	Win:_ApplyTheme()
	searchButton.Activated:Connect(function()
		Win:ToggleSearch()
	end)
	task.spawn(function()
		pcall(function()
			self:LoadIcons()
		end)
	end)
	task.defer(function()
		Win:_RefreshSearchLabel()
	end)

	return Win
end

--------------------------------------------------------------------------------
-- Window behaviour
--------------------------------------------------------------------------------

function WindowClass:_ApplyTheme()
	local cornerRadius = Theme.Radius
	self.Frame.BackgroundColor3 = Theme.Window
	self.Frame.BackgroundTransparency = Theme.Transparency
	self._Stroke.Transparency = Theme.StrokeTransparency
	self._Corner.CornerRadius = UDim.new(0, cornerRadius + 2)
	local glossCorner = self._Gloss:FindFirstChildOfClass("UICorner")
	if glossCorner then
		glossCorner.CornerRadius = UDim.new(0, cornerRadius + 2)
	end
	self.TitleLabel.TextColor3 = Theme.Text
	self.SubtitleLabel.TextColor3 = Theme.SubText
	self.TitleLabel.Text = self.Title
	self.SubtitleLabel.Text = self.Subtitle
end

function WindowClass:_Layout()
	local stacked = self.Body.AbsoluteSize.X < 430
	self._Stacked = stacked
	if stacked then
		self.LeftColumn.Size = UDim2.new(1, 0, 0, 0)
		self.RightColumn.Size = UDim2.new(1, 0, 0, 0)
		self.RightColumn.Position = UDim2.new(0, 0, 0, self.LeftColumn.AbsoluteSize.Y + 10)
	else
		self.LeftColumn.Size = UDim2.new(0.5, -6, 0, 0)
		self.RightColumn.Size = UDim2.new(0.5, -6, 0, 0)
		self.RightColumn.Position = UDim2.new(0.5, 6, 0, 0)
	end
end

function WindowClass:_RefreshSearchLabel()
	local count = #self.UI.Registry
	self.StatusRight.Text = string.format("%d options  ·  %s v%s", count, self.UI.Name, self.UI.Version)
end

function WindowClass:_Layer(name, zIndex)
	self._Layers = self._Layers or {}
	local layer = self._Layers[name]
	if layer and layer.Parent then
		return layer
	end
	layer = new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = zIndex or 500,
		Parent = self.Root,
	})
	layer:SetAttribute("LucentLayer", name)
	self._Layers[name] = layer
	return layer
end

function WindowClass:SetTitle(text)
	self.Title = tostring(text or "")
	self.TitleLabel.Text = self.Title
end

function WindowClass:SetSubtitle(text)
	self.Subtitle = tostring(text or "")
	self.SubtitleLabel.Text = self.Subtitle
end

function WindowClass:SetLocked(state)
	self._Locked = state == true
end

function WindowClass:SetTransparency(value)
	self.UI:SetTransparency(value)
end

function WindowClass:SetMinimized(state)
	state = state == true
	if state == self._Minimized then return end
	self._Minimized = state
	local body = self.Body
	local contentHeader = self.ContentHeader
	local sidebar = self.Sidebar
	local status = self.Content:FindFirstChild("Status")

	if state then
		self._Restore = {
			Size = self.Frame.Size,
			Position = self.Frame.Position,
			AnchorPoint = self.Frame.AnchorPoint,
			Visible = {
				body = body.Visible,
				sidebar = sidebar.Visible,
				status = status and status.Visible,
			},
		}
		local topLeft = self.Frame.AbsolutePosition
		self.Frame.AnchorPoint = Vector2.new(0, 0)
		self.Frame.Position = UDim2.fromOffset(topLeft.X, topLeft.Y)
		body.Visible = false
		sidebar.Visible = false
		if status then status.Visible = false end
		tween(self.Frame, {
			Size = UDim2.fromOffset(self.Frame.AbsoluteSize.X, HEADER_HEIGHT),
		})
		if self._Search and self._Search.Open then
			self:_CloseSearch()
		end
	else
		local restore = self._Restore
		body.Visible = true
		sidebar.Visible = true
		if status then status.Visible = true end
		if restore then
			self.Frame.AnchorPoint = restore.AnchorPoint
			self.Frame.Position = restore.Position
			tween(self.Frame, { Size = restore.Size })
			self._Restore = nil
		end
	end
end

function WindowClass:ToggleMinimize()
	self:SetMinimized(not self._Minimized)
end

function WindowClass:_EnsureBubble()
	if self._Bubble then return end
	local bubble = new("TextButton", {
		Name = "LucentBubble",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.1,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 700,
		Parent = self.Root,
	})
	corner(bubble, 13)
	stroke(bubble, 0.8)
	local icon = createIcon(bubble, "settings-2", 18, Theme.Text)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	bubble.Activated:Connect(function()
		self:SetVisible(true)
	end)
	self._Bubble = bubble
end

function WindowClass:SetVisible(state)
	state = state ~= false
	self._Visible = state
	self.Frame.Visible = state
	if self.Blur then
		self.Blur.Size = (state and Theme.BlurEnabled) and Theme.Blur or 0
	end
	if not state then
		self:_EnsureBubble()
		self._Bubble.Visible = true
		if self._Search and self._Search.Open then
			self:_CloseSearch()
		end
	else
		if self._Bubble then
			self._Bubble.Visible = false
		end
	end
end

function WindowClass:ToggleVisible()
	self:SetVisible(not self._Visible)
end

function WindowClass:IsVisible()
	return self._Visible
end

function WindowClass:Destroy()
	if self._ToggleConnection then
		self._ToggleConnection:Disconnect()
	end
	if self.Blur then
		self.Blur:Destroy()
	end
	if self.Root then
		self.Root:Destroy()
	end
	if self.UI.Window == self then
		self.UI.Window = nil
	end
end

Lib.Unload = nil

--------------------------------------------------------------------------------
-- Tabs
--------------------------------------------------------------------------------

local TabClass = {}
TabClass.__index = TabClass

local function normalizeOptions(nameOrTable, fallback)
	if type(nameOrTable) == "table" then
		return nameOrTable
	end
	local result = { Name = nameOrTable or fallback }
	return result
end

local function styleTabButton(tab, active)
	local accent = Theme.Accent
	if active then
		tween(tab.Button, { BackgroundTransparency = 0.82 })
		tween(tab.Indicator, { BackgroundTransparency = 0 })
		tab.Label.TextColor3 = Theme.Text
		tab.IconHolder:FindFirstChildOfClass("ImageLabel").ImageColor3 = accent
		tab.IconHolder:FindFirstChildOfClass("TextLabel").TextColor3 = accent
	else
		tween(tab.Button, { BackgroundTransparency = 1 })
		tween(tab.Indicator, { BackgroundTransparency = 1 })
		tab.Label.TextColor3 = Theme.SubText
		tab.IconHolder:FindFirstChildOfClass("ImageLabel").ImageColor3 = Theme.SubText
		tab.IconHolder:FindFirstChildOfClass("TextLabel").TextColor3 = Theme.SubText
	end
end

function TabClass:_SetActive(active)
	self._Active = active
	styleTabButton(self, active)
end

function TabClass:_DefaultPage()
	if not self._ActivePage then
		self:AddSubTab("Main")
	end
	return self._ActivePage
end

function TabClass:AddSubTab(name, icon)
	local page = {
		Name = name or "Page",
		Icon = icon,
		Tab = self,
		Sections = {},
	}
	local button = new("TextButton", {
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = self.Window.SubTabBar,
	})
	corner(button, 12)
	local label = new("TextLabel", {
		Size = UDim2.new(1, -16, 1, 0),
		Position = UDim2.new(0, 8, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Text = page.Name,
		Parent = button,
	})
	page.Button = button
	page.Label = label
	function page:AddSection(nameOrTable, options, side)
		local merged = normalizeOptions(nameOrTable, "Section")
		if type(options) == "table" then
			for key, value in pairs(options) do
				if merged[key] == nil then
					merged[key] = value
				end
			end
		end
		merged.Page = self
		return self.Tab:AddSection(merged, nil, side)
	end
	function page:AddLeftSection(nameOrTable, options)
		return self:AddSection(nameOrTable, options, "left")
	end
	function page:AddRightSection(nameOrTable, options)
		return self:AddSection(nameOrTable, options, "right")
	end
	page.AddGroupbox = page.AddSection
	page.AddLeftGroupbox = page.AddLeftSection
	page.AddRightGroupbox = page.AddRightSection
	button.Activated:Connect(function()
		self:_ShowPage(page)
	end)
	table.insert(self._Pages, page)
	if #self._Pages == 1 then
		self._ActivePage = page
	end
	return page
end

function TabClass:_ShowPage(page)
	if not page then return end
	self._ActivePage = page
	self.Window.SubTabBar.Visible = #self._Pages > 1
	for _, other in ipairs(self._Pages) do
		local active = other == page
		tween(other.Button, {
			BackgroundTransparency = active and 0.8 or 1,
		})
		other.Label.TextColor3 = active and Theme.Text or Theme.SubText
	end
	for _, section in ipairs(self._Sections) do
		section.Frame.Visible = section.Page == page
	end
	self.Window.Body.CanvasPosition = Vector2.new(0, 0)
	self.Window:_Layout()
end

function TabClass:AddSection(nameOrTable, options, side)
	local options = normalizeOptions(nameOrTable, "Section")
	if type(options) == "table" and options.Side then
		side = options.Side
	end
	local page = options.Page or self:_DefaultPage()
	local section = self.UI:_CreateSection(self, page, options, side or "left")
	table.insert(self._Sections, section)
	table.insert(page.Sections, section)
	return section
end

function TabClass:AddLeftSection(name, options)
	return self:AddSection(name, options, "left")
end

function TabClass:AddRightSection(name, options)
	return self:AddSection(name, options, "right")
end

-- Familiar aliases for people coming from other libraries.
TabClass.AddLeftGroupbox = TabClass.AddLeftSection
TabClass.AddRightGroupbox = TabClass.AddRightSection
TabClass.AddGroupbox = TabClass.AddSection

function TabClass:Select()
	self.Window:SelectTab(self)
end

function WindowClass:AddTab(nameOrTable, icon, hidden)
	local options = normalizeOptions(nameOrTable, "Tab")
	local tab = setmetatable({
		UI = self.UI,
		Window = self,
		Name = options.Name or nameOrTable or "Tab",
		Icon = options.Icon or icon or "circle",
		Hidden = options.Hidden == true or hidden == true,
		_Pages = {},
		_Sections = {},
	}, TabClass)

	local button = new("TextButton", {
		Name = tab.Name,
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Visible = not tab.Hidden,
		Parent = self.TabList,
	})
	corner(button, Theme.RadiusSmall)

	local indicator = new("Frame", {
		Size = UDim2.fromOffset(3, 18),
		Position = UDim2.new(0, 0, 0.5, -9),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = button,
	})
	corner(indicator, 2)

	local iconHolder = createIcon(button, tab.Icon, 16, Theme.SubText)
	iconHolder.AnchorPoint = Vector2.new(0, 0.5)
	iconHolder.Position = UDim2.new(0, 12, 0.5, 0)

	local label = new("TextLabel", {
		Size = UDim2.new(1, -44, 1, 0),
		Position = UDim2.new(0, 38, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.SubText,
		Text = tab.Name,
		Parent = button,
	})

	tab.Button = button
	tab.Indicator = indicator
	tab.Label = label
	tab.IconHolder = iconHolder

	button.MouseEnter:Connect(function()
		if not tab._Active then
			tween(button, { BackgroundTransparency = 0.9 })
		end
	end)
	button.MouseLeave:Connect(function()
		if not tab._Active then
			tween(button, { BackgroundTransparency = 1 })
		end
	end)
	button.Activated:Connect(function()
		self:SelectTab(tab)
	end)

	table.insert(self._Tabs, tab)

	if not self._ActiveTab and not tab.Hidden then
		self:SelectTab(tab)
	end

	return tab
end

function WindowClass:SelectTab(target)
	local tab = target
	if type(target) == "string" then
		for _, candidate in ipairs(self._Tabs) do
			if candidate.Name == target then
				tab = candidate
				break
			end
		end
	end
	if not tab then return end
	self._ActiveTab = tab
	for _, other in ipairs(self._Tabs) do
		other:_SetActive(other == tab)
	end
	self.TabTitle.Text = tab.Name
	local page = tab._ActivePage or tab:_DefaultPage()
	tab:_ShowPage(page)
	self:_CloseSearch()
	self:_ClosePopup()
end

function WindowClass:GetActiveTab()
	return self._ActiveTab
end

--------------------------------------------------------------------------------
-- Global pointer drag (one loop for sliders, pickers, colour wheels)
--------------------------------------------------------------------------------

local currentDrag = nil
local dragConnection = nil

local function beginDrag(update, finish)
	currentDrag = { update = update, finish = finish }
	if not dragConnection then
		dragConnection = RunService.RenderStepped:Connect(function()
			if currentDrag then
				local ok, err = pcall(currentDrag.update)
				if not ok then
					warn("[Lucent] drag update: " .. tostring(err))
				end
			end
		end)
	end
	update()
end

UserInputService.InputEnded:Connect(function(input)
	if currentDrag and isPrimaryInput(input) then
		local drag = currentDrag
		currentDrag = nil
		if drag.finish then
			pcall(drag.finish)
		end
	end
end)

local function bindHorizontalDrag(track, onRatio, onFinish)
	track.InputBegan:Connect(function(input)
		if not isPrimaryInput(input) then return end
		beginDrag(function()
			local mouse = UserInputService:GetMouseLocation()
			local ratio = (mouse.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
			onRatio(clamp(ratio, 0, 1))
		end, onFinish)
	end)
end

--------------------------------------------------------------------------------
-- Sections
--------------------------------------------------------------------------------

local SectionClass = {}
SectionClass.__index = SectionClass

function SectionClass:_Append(frame, meta)
	frame.LayoutOrder = #self.Elements + 1
	frame.Parent = self.Body
	table.insert(self.Elements, frame)
	return frame
end

function SectionClass:SetTitle(text)
	self.Title = tostring(text or "")
	self.TitleLabel.Text = self.Title
end

function SectionClass:SetVisible(state)
	self.Frame.Visible = state ~= false
end

function SectionClass:SetCollapsed(state)
	if not self.Collapsible then return end
	self.Collapsed = state == true
	if self.Collapsed then
		tween(self.BodyClip, { Size = UDim2.new(1, 0, 0, 0) })
	else
		self:_SyncHeight()
	end
	tween(self.Chevron, { Rotation = self.Collapsed and -90 or 0 })
end

function SectionClass:_SyncHeight()
	if self.Collapsed then return end
	self.BodyClip.Size = UDim2.new(1, 0, 0, self.Body.AbsoluteSize.Y)
end

function Lib:_CreateSection(tab, page, options, side)
	local parent = side == "right" and self.Window.RightColumn or self.Window.LeftColumn
	local section = setmetatable({
		UI = self,
		Tab = tab,
		Page = page,
		Side = side,
		Title = options.Name or options.Title or "Section",
		Description = options.Description,
		Collapsible = options.Collapsible ~= false,
		Collapsed = false,
		Elements = {},
	}, SectionClass)

	local frame = new("Frame", {
		Name = section.Title,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = Theme.SurfaceTransparency,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = parent,
	})
	corner(frame, Theme.Radius)
	local frameStroke = stroke(frame, Theme.StrokeTransparency, 1)

	local header = new("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = frame,
	})
	local headerIcon = createIcon(header, options.Icon or "layers", 14, Theme.SubText)
	headerIcon.AnchorPoint = Vector2.new(0, 0.5)
	headerIcon.Position = UDim2.new(0, 12, 0.5, 0)

	local titleLabel = new("TextLabel", {
		Size = UDim2.new(1, -60, 1, 0),
		Position = UDim2.new(0, 36, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = section.Title,
		Parent = header,
	})
	local chevron = createIcon(header, "chevron-down", 14, Theme.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -12, 0.5, 0)

	local bodyClip = new("Frame", {
		Name = "BodyClip",
		Position = UDim2.new(0, 0, 0, 36),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = frame,
	})
	local body = new("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = bodyClip,
	})
	padding(body, 2, 8, 10, 8)
	list(body, 6)

	section.Frame = frame
	section.Stroke = frameStroke
	section.Body = body
	section.BodyClip = bodyClip
	section.Header = header
	section.TitleLabel = titleLabel
	section.Chevron = chevron
	section.Icon = headerIcon
	section.HeaderHeight = 36

	if section.Description then
		local description = new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 11,
			TextWrapped = true,
			RichText = false,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.SubText,
			Text = section.Description,
			LayoutOrder = -1,
			Parent = body,
		})
		padding(description, 0, 0, 2, 0)
		description.Size = UDim2.new(1, 0, 0, 0)
		section.DescriptionLabel = description
	end

	if section.Collapsible then
		header.MouseEnter:Connect(function()
			tween(header, { BackgroundTransparency = 0.94 })
		end)
		header.MouseLeave:Connect(function()
			tween(header, { BackgroundTransparency = 1 })
		end)
		header.Activated:Connect(function()
			section:SetCollapsed(not section.Collapsed)
		end)
	else
		chevron.Visible = false
	end

	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		section:_SyncHeight()
	end)
	task.defer(function()
		section:_SyncHeight()
	end)

	self.Refreshers[#self.Refreshers + 1] = function()
		frame.BackgroundColor3 = Theme.Surface
		frameStroke.Transparency = Theme.StrokeTransparency
		local cornerObject = frame:FindFirstChildOfClass("UICorner")
		if cornerObject then
			cornerObject.CornerRadius = UDim.new(0, Theme.Radius)
		end
		titleLabel.TextColor3 = Theme.Text
	end

	return section
end

function Lib:_CreateRow(section, options)
	options = options or {}
	local row = new("TextButton", {
		Name = options.Name or "Row",
		Size = UDim2.new(1, 0, 0, options.Height or 40),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = #section.Elements + 1,
		Parent = section.Body,
	})
	corner(row, Theme.RadiusSmall)

	local highlight = new("Frame", {
		Name = "Highlight",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = row,
	})
	corner(highlight, Theme.RadiusSmall)

	local content = new("Frame", {
		Name = "Content",
		Size = UDim2.new(1, -16, 1, 0),
		Position = UDim2.new(0, 8, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = row,
	})

	return row, content, highlight
end

function Lib:_RegisterElement(element, meta)
	element.Id = meta.Id
	element.Name = meta.Name or meta.Id or "Option"
	element.Description = meta.Description
	element.Keywords = meta.Keywords
	element.IgnoreConfig = meta.IgnoreConfig == true
	element.Tab = meta.Section and meta.Section.Tab or meta.Tab
	element.Page = meta.Section and meta.Section.Page or meta.Page
	element.Section = meta.Section
	if element._Default == nil then
		element._Default = element.Value
	end

	if meta.Section then
		local exists = false
		for _, frame in ipairs(meta.Section.Elements) do
			if frame == element.Frame then
				exists = true
				break
			end
		end
		if not exists then
			table.insert(meta.Section.Elements, element.Frame)
		end
	end
	if meta.Id and element.Value ~= nil then
		self.Flags[meta.Id] = element.Value
	end
	if meta.Register ~= false then
		table.insert(self.Registry, element)
	end
	if meta.Id and meta.Register ~= false then
		if element.Kind == "toggle" or element.Kind == "checkbox" then
			self.Toggles[meta.Id] = element
		else
			self.Options[meta.Id] = element
		end
	end
	if self.Window then
		self.Window:_RefreshSearchLabel()
	end
	return element
end

function Lib:_Highlight(element)
	if not element or not element._Highlight then return end
	local highlight = element._Highlight
	highlight.BackgroundTransparency = 0.82
	tween(highlight, { BackgroundTransparency = 1 }, 0.9)
end

--------------------------------------------------------------------------------
-- Toggle
--------------------------------------------------------------------------------

function SectionClass:AddToggle(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id or options.Name
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Toggle"
	local description = options.Description

	local row, content, highlight = self.UI:_CreateRow(self, { Name = name, Height = description and 52 or 40 })
	local label = new("TextLabel", {
		Size = UDim2.new(1, -60, 0, description and 16 or 40),
		Position = UDim2.new(0, 6, 0, description and 8 or 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	if description then
		local descriptionLabel = new("TextLabel", {
			Size = UDim2.new(1, -10, 0, 14),
			Position = UDim2.new(0, 6, 0, 26),
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.SubText,
			Text = description,
			Parent = content,
		})
	end

	local switch = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(42, 23),
		BackgroundColor3 = Theme.Raised,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = content,
	})
	corner(switch, 12)
	local switchStroke = stroke(switch, 0.9, 1)

	local knob = new("Frame", {
		Size = UDim2.fromOffset(17, 17),
		Position = UDim2.new(0, 3, 0.5, -8.5),
		BackgroundColor3 = Theme.Text,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = switch,
	})
	corner(knob, 9)

	local element = {
		Kind = "toggle",
		Frame = row,
		Value = options.Default == true,
		Callbacks = {},
		_Controls = { switch },
		_Visuals = { switch = switch, knob = knob, label = label },
		_Highlight = highlight,
		_SwitchStroke = switchStroke,
		_Switch = switch,
		_Knob = knob,
	}
	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		value = value == true
		this.Value = value
		if value then
			tween(switch, { BackgroundColor3 = Theme.Accent })
			tween(switchStroke, { Transparency = 0.5 })
			tween(knob, {
				Position = UDim2.new(1, -20, 0.5, -8.5),
				BackgroundColor3 = Theme.OnAccent,
			})
		else
			tween(switch, { BackgroundColor3 = Theme.Raised })
			tween(switchStroke, { Transparency = 0.9 })
			tween(knob, {
				Position = UDim2.new(0, 3, 0.5, -8.5),
				BackgroundColor3 = Theme.Text,
			})
		end
		if this.Id then
			self.UI.Flags[this.Id] = value
		end
		if not silent then
			this:Fire(value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	row.Activated:Connect(function()
		element:SetValue(not element.Value)
	end)
	row.MouseEnter:Connect(function()
		tween(row, { BackgroundTransparency = 0.9 })
	end)
	row.MouseLeave:Connect(function()
		tween(row, { BackgroundTransparency = 1 })
	end)

	element:SetValue(element.Value, true)
	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end
	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Description = description,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddCheckbox(id, options)
	local element = self:AddToggle(id, options)
	element.Kind = "checkbox"
	return element
end

--------------------------------------------------------------------------------
-- Dependency box
--------------------------------------------------------------------------------

function SectionClass:AddDependencyBox(options)
	options = options or {}
	local holder = new("Frame", {
		Name = options.Name or "Dependency",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	list(holder, 6)

	local group = setmetatable({
		UI = self.UI,
		Tab = self.Tab,
		Page = self.Page,
		Side = self.Side,
		Title = self.Title,
		Collapsible = false,
		Collapsed = false,
		Elements = {},
		Frame = holder,
		Body = holder,
		_Dependencies = {},
	}, SectionClass)

	function group:SetupDependencies(dependencies)
		self._Dependencies = dependencies or {}
		local function evaluate()
			local visible = true
			for _, dependency in ipairs(self._Dependencies) do
				local element = dependency[1]
				local expected = dependency[2]
				local actual = nil
				if type(element) == "table" then
					if element.GetValue then
						actual = element:GetValue()
					elseif element.Id then
						actual = self.UI.Flags[element.Id]
					end
				end
				if actual ~= expected then
					visible = false
					break
				end
			end
			self.Frame.Visible = visible
			self.Visible = visible
		end
		for _, dependency in ipairs(self._Dependencies) do
			local element = dependency[1]
			if type(element) == "table" and element.OnChanged then
				element:OnChanged(function()
					evaluate()
				end)
			end
		end
		evaluate()
		return self
	end

	group:SetupDependencies({})
	return group
end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------

function SectionClass:AddButton(options)
	if type(options) ~= "table" then
		options = { Text = tostring(options) }
	end
	local text = options.Text or options.Name or "Button"
	local iconName = options.Icon
	local description = options.Description

	local row = new("TextButton", {
		Name = text,
		Size = UDim2.new(1, 0, 0, description and 48 or 38),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.6,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	corner(row, Theme.RadiusSmall)
	local rowStroke = stroke(row, 0.88, 1)
	local highlight = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = row,
	})
	corner(highlight, Theme.RadiusSmall)

	local textX = 12
	if iconName then
		local icon = createIcon(row, iconName, 15, Theme.Text)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 12, 0.5, 0)
		textX = 36
	end

	local label = new("TextLabel", {
		Size = UDim2.new(1, -textX - 30, 1, 0),
		Position = UDim2.new(0, textX, 0, description and -4 or 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = text,
		ZIndex = 2,
		Parent = row,
	})
	if description then
		label.Position = UDim2.new(0, textX, 0, 6)
		label.Size = UDim2.new(1, -textX - 30, 0, 16)
		new("TextLabel", {
			Size = UDim2.new(1, -textX - 30, 0, 12),
			Position = UDim2.new(0, textX, 0, 24),
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.SubText,
			Text = description,
			ZIndex = 2,
			Parent = row,
		})
	end

	local chevron = createIcon(row, "chevron-right", 13, Theme.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -12, 0.5, 0)

	local lastClick = 0
	local disabled = options.Disabled == true
	local disabledText = options.DisabledText or "Unavailable"

	local element = {
		Kind = "button",
		Frame = row,
		Value = nil,
		Callbacks = {},
		_Highlight = highlight,
		_Label = label,
		_Disabled = disabled,
	}

	local function fire()
		if disabled then
			if options.DisabledNotify ~= false then
				self.UI:Notify({
					Title = options.DisabledTitle or text,
					Text = disabledText,
					Type = options.DisabledType or "info",
					Duration = 3,
				})
			end
			return
		end
		if options.DoubleClick then
			local now = os.clock()
			if now - lastClick > 0.45 then
				lastClick = now
				self.UI:Notify({ Text = "Click again to confirm", Type = "info", Duration = 1.6 })
				return
			end
			lastClick = 0
		end
		if options.Func then
			task.spawn(options.Func)
		end
		if options.Callback then
			task.spawn(options.Callback)
		end
		for _, callback in ipairs(element.Callbacks) do
			task.spawn(callback)
		end
	end

	element.SetText = function(this, value)
		label.Text = tostring(value or "")
		this.Name = label.Text
		return this
	end
	element.SetDisabled = function(this, state, reason)
		disabled = state == true
		this._Disabled = disabled
		if reason then
			disabledText = reason
		end
		tween(row, { BackgroundTransparency = disabled and 0.85 or 0.6 })
		tween(label, { TextColor3 = disabled and Theme.Muted or Theme.Text })
		return this
	end
	element.Fire = fire
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	row.MouseEnter:Connect(function()
		if disabled then return end
		tween(row, { BackgroundTransparency = 0.45 })
		tween(rowStroke, { Transparency = 0.7, Color = Theme.Accent })
		tween(chevron, { Rotation = 0 })
	end)
	row.MouseLeave:Connect(function()
		if disabled then return end
		tween(row, { BackgroundTransparency = 0.6 })
		tween(rowStroke, { Transparency = 0.88, Color = Theme.Stroke })
	end)
	row.Activated:Connect(fire)

	if disabled then
		row.BackgroundTransparency = 0.85
		label.TextColor3 = Theme.Muted
	end

	return self.UI:_RegisterElement(element, {
		Id = options.Id,
		Name = text,
		Description = description,
		Keywords = options.Keywords,
		Section = self,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddButtonRow(buttons)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	list(row, 6, true)
	table.insert(self.Elements, row)

	local built = {}
	for index, definition in ipairs(buttons or {}) do
		local text = definition.Text or ("Button " .. index)
		local button = new("TextButton", {
			Size = UDim2.new(1 / math.max(#buttons, 1), -4, 1, 0),
			BackgroundColor3 = Theme.SurfaceAlt,
			BackgroundTransparency = 0.6,
			Text = "",
			AutoButtonColor = false,
			Parent = row,
		})
		corner(button, Theme.RadiusSmall)
		stroke(button, 0.88, 1)
		local label = new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.FontMedium,
			TextSize = 11,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.Text,
			Text = text,
			Parent = button,
		})
		button.MouseEnter:Connect(function()
			tween(button, { BackgroundTransparency = 0.45 })
		end)
		button.MouseLeave:Connect(function()
			tween(button, { BackgroundTransparency = 0.6 })
		end)
		button.Activated:Connect(function()
			if definition.Func then
				task.spawn(definition.Func)
			end
			if definition.Callback then
				task.spawn(definition.Callback)
			end
		end)
		built[index] = { Frame = button, Label = label }
	end
	return built
end

--------------------------------------------------------------------------------
-- Slider
--------------------------------------------------------------------------------

local function buildSliderVisuals(section, name, description, height)
	local row, content, highlight = section.UI:_CreateRow(section, {
		Name = name,
		Height = height or 48,
	})
	local title = new("TextLabel", {
		Size = UDim2.new(1, -90, 0, 16),
		Position = UDim2.new(0, 6, 0, 6),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	local valuePill = new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 3),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.35,
		Parent = content,
	})
	corner(valuePill, 6)
	padding(valuePill, 0, 7, 0, 7)
	local valueLabel = new("TextLabel", {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = Theme.Text,
		Text = "0",
		Parent = valuePill,
	})

	local track = new("Frame", {
		Size = UDim2.new(1, -10, 0, 5),
		Position = UDim2.new(0, 6, 0, 32),
		BackgroundColor3 = Theme.Raised,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = content,
	})
	corner(track, 3)
	local fill = new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = track,
	})
	corner(fill, 3)
	local fillGradient = new("UIGradient", {
		Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
		Parent = fill,
	})
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.Text,
		BorderSizePixel = 0,
		Parent = track,
	})
	corner(knob, 8)
	stroke(knob, 0.6, 1, Theme.Accent)

	if description then
		local descriptionLabel = new("TextLabel", {
			Size = UDim2.new(1, -12, 0, 12),
			Position = UDim2.new(0, 6, 0, 18),
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.SubText,
			Text = description,
			Parent = content,
		})
	end

	section.UI.Refreshers[#section.UI.Refreshers + 1] = function()
		fillGradient.Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt)
		valueLabel.TextColor3 = Theme.Text
	end

	return row, highlight, valueLabel, track, fill, knob
end

function SectionClass:AddSlider(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Slider"
	local minValue = tonumber(options.Min) or 0
	local maxValue = tonumber(options.Max) or 100
	local step = tonumber(options.Step) or 0
	local places = tonumber(options.Rounding) or 0
	local suffix = options.Suffix or ""
	local prefix = options.Prefix or ""
	local formatValue = options.Display
	local description = options.Description

	local row, highlight, valueLabel, track, fill, knob =
		buildSliderVisuals(self, name, description, description and 62 or 52)

	local element = {
		Kind = "slider",
		Frame = row,
		Value = clamp(tonumber(options.Default) or minValue, minValue, maxValue),
		Callbacks = {},
		_Highlight = highlight,
		_Min = minValue,
		_Max = maxValue,
	}

	local function quantize(value)
		value = clamp(tonumber(value) or minValue, minValue, maxValue)
		if step > 0 then
			value = math.floor((value - minValue) / step + 0.5) * step + minValue
		end
		return round(value, places)
	end

	local function format(value)
		if formatValue then
			return tostring(formatValue(value))
		end
		return prefix .. formatNumber(value, places) .. suffix
	end

	local function paint()
		local ratio = 0
		if maxValue > minValue then
			ratio = (element.Value - minValue) / (maxValue - minValue)
		end
		fill.Size = UDim2.fromScale(ratio, 1)
		knob.Position = UDim2.new(ratio, 0, 0.5, 0)
		valueLabel.Text = format(element.Value)
	end

	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		this.Value = quantize(value)
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.SetMin = function(this, value)
		minValue = tonumber(value) or minValue
		this._Min = minValue
		this:SetValue(this.Value, true)
		return this
	end
	element.SetMax = function(this, value)
		maxValue = tonumber(value) or maxValue
		this._Max = maxValue
		this:SetValue(this.Value, true)
		return this
	end
	element.SetText = function(this, value)
		name = tostring(value or name)
		local title = row:FindFirstChild("Content")
		if title then
			local label = title:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text = name
			end
		end
		return this
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	bindHorizontalDrag(track, function(ratio)
		element:SetValue(minValue + (maxValue - minValue) * ratio)
	end)

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end
	element:SetValue(element.Value, true)
	paint()

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Description = description,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Popups (dropdowns, colour pickers)
--------------------------------------------------------------------------------

local function stylePopupPanel(popup)
	corner(popup, Theme.RadiusSmall)
	stroke(popup, 0.82, 1)
end

function WindowClass:_ClosePopup()
	local state = self._OpenPopup
	if not state then return end
	self._OpenPopup = nil
	if state.blocker then
		state.blocker:Destroy()
	end
	if state.popup then
		state.popup:Destroy()
	end
	if state.onClose then
		state.onClose()
	end
end

function Lib:_CreatePopup(anchor, width, height, onClose)
	local win = self.Window
	if not win then return nil, function() end end
	win:_ClosePopup()

	local windowSize = win.Frame.AbsoluteSize
	width = math.max(180, math.min(width, windowSize.X - 16))

	local blocker = new("TextButton", {
		Name = "PopupBlocker",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 280,
		Parent = win.Frame,
	})

	local popup = new("Frame", {
		Name = "Popup",
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 290,
		Parent = win.Frame,
	})
	stylePopupPanel(popup)

	local scale = new("UIScale", { Scale = 0.96, Parent = popup })
	tween(scale, { Scale = 1 }, 0.18)

	local anchorPosition = anchor.AbsolutePosition
	local windowPosition = win.Frame.AbsolutePosition
	local anchorSize = anchor.AbsoluteSize
	local x = anchorPosition.X - windowPosition.X
	local y = anchorPosition.Y - windowPosition.Y + anchorSize.Y + 6
	if y + height > windowSize.Y - 8 then
		y = anchorPosition.Y - windowPosition.Y - height - 6
	end
	if y < 8 then
		y = 8
	end
	x = clamp(x, 8, math.max(8, windowSize.X - width - 8))
	y = clamp(y, 8, math.max(8, windowSize.Y - height - 8))
	popup.Position = UDim2.fromOffset(x, y)

	local state = {
		popup = popup,
		blocker = blocker,
		onClose = onClose,
	}
	win._OpenPopup = state
	blocker.Activated:Connect(function()
		win:_ClosePopup()
	end)

	return popup, function()
		win:_ClosePopup()
	end
end

--------------------------------------------------------------------------------
-- Text field
--------------------------------------------------------------------------------

local function createTextBox(parent, placeholder, multiline)
	local box = new("TextBox", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextColor3 = Theme.Text,
		PlaceholderText = placeholder or "",
		PlaceholderColor3 = Theme.Muted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = multiline and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center,
		MultiLine = multiline == true,
		ClearTextOnFocus = false,
		TextWrapped = multiline == true,
		TextTruncate = multiline and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
		Parent = parent,
	})
	return box
end

function SectionClass:AddInput(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Input"
	local description = options.Description

	local row, content, highlight = self.UI:_CreateRow(self, {
		Name = name,
		Height = description and 56 or 42,
	})
	local label = new("TextLabel", {
		Size = UDim2.new(1, -174, 0, 20),
		Position = UDim2.new(0, 6, 0, description and 8 or 11),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	if description then
		local descriptionLabel = new("TextLabel", {
			Size = UDim2.new(1, -174, 0, 12),
			Position = UDim2.new(0, 6, 0, 26),
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.SubText,
			Text = description,
			Parent = content,
		})
	end

	local boxFrame = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(156, 28),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Parent = content,
	})
	corner(boxFrame, 7)
	local boxStroke = stroke(boxFrame, 0.9, 1)
	padding(boxFrame, 0, 8, 0, 8)
	local box = createTextBox(boxFrame, options.Placeholder or "Type here...")
	box.Text = tostring(options.Default or "")

	local element = {
		Kind = "input",
		Frame = row,
		Value = box.Text,
		Callbacks = {},
		_Highlight = highlight,
		_Box = box,
	}

	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		this.Value = tostring(value or "")
		box.Text = this.Value
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.SetText = function(this, value)
		label.Text = tostring(value or "")
		return this
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	local function commit()
		local value = box.Text
		if options.Numeric then
			value = tostring(tonumber(value) or "")
			box.Text = value
		end
		if options.MaxLength and #value > options.MaxLength then
			value = string.sub(value, 1, options.MaxLength)
			box.Text = value
		end
		element.Value = value
		if element.Id then
			self.UI.Flags[element.Id] = value
		end
		if not options.Live then
			element:Fire(value)
		end
	end

	box.Focused:Connect(function()
		tween(boxFrame, { BackgroundTransparency = 0.3 })
		tween(boxStroke, { Transparency = 0.4, Color = Theme.Accent })
	end)
	box.FocusLost:Connect(function(enterPressed)
		tween(boxFrame, { BackgroundTransparency = 0.5 })
		tween(boxStroke, { Transparency = 0.9, Color = Theme.Stroke })
		commit()
		if enterPressed and options.OnEnter then
			task.spawn(options.OnEnter, element.Value)
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if options.Live then
			commit()
		end
	end)

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Description = description,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddTextArea(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Notes"
	local height = tonumber(options.Height) or 74

	local container = new("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0, height + 30),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, container)
	local label = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = container,
	})
	local boxFrame = new("Frame", {
		Position = UDim2.new(0, 0, 0, 24),
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Parent = container,
	})
	corner(boxFrame, 8)
	local boxStroke = stroke(boxFrame, 0.9, 1)
	padding(boxFrame, 8, 10, 8, 10)
	local box = createTextBox(boxFrame, options.Placeholder or "Write something...", true)
	box.Text = tostring(options.Default or "")

	local element = {
		Kind = "textarea",
		Frame = container,
		Value = box.Text,
		Callbacks = {},
		_Box = box,
	}
	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		this.Value = tostring(value or "")
		box.Text = this.Value
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	box.Focused:Connect(function()
		tween(boxFrame, { BackgroundTransparency = 0.3 })
		tween(boxStroke, { Transparency = 0.4, Color = Theme.Accent })
	end)
	box.FocusLost:Connect(function()
		tween(boxFrame, { BackgroundTransparency = 0.5 })
		tween(boxStroke, { Transparency = 0.9, Color = Theme.Stroke })
		element.Value = box.Text
		if element.Id then
			self.UI.Flags[element.Id] = element.Value
		end
		element:Fire(element.Value)
	end)

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Dropdown
--------------------------------------------------------------------------------

function SectionClass:AddDropdown(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Dropdown"
	local values = options.Values or {}
	local multi = options.Multi == true
	local searchable = options.Searchable == true or #values > 8
	local description = options.Description

	local row, content, highlight = self.UI:_CreateRow(self, {
		Name = name,
		Height = description and 54 or 40,
	})
	local label = new("TextLabel", {
		Size = UDim2.new(1, -160, 0, 20),
		Position = UDim2.new(0, 6, 0, description and 8 or 10),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	if description then
		new("TextLabel", {
			Size = UDim2.new(1, -160, 0, 12),
			Position = UDim2.new(0, 6, 0, 27),
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.SubText,
			Text = description,
			Parent = content,
		})
	end

	local valueLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -26, 0.5, 0),
		Size = UDim2.fromOffset(130, 20),
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.SubText,
		Text = "",
		Parent = content,
	})
	local chevron = createIcon(content, "chevron-down", 13, Theme.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -6, 0.5, 0)

	local function resolve(value)
		if type(value) == "number" then
			return values[value] or values[1]
		end
		return value
	end

	local element = {
		Kind = "dropdown",
		Frame = row,
		Value = nil,
		Callbacks = {},
		_Highlight = highlight,
		_Multi = multi,
		_Values = values,
	}

	if multi then
		element.Value = {}
		local defaults = options.Default
		if type(defaults) ~= "table" then
			defaults = defaults ~= nil and { defaults } or {}
		end
		local lookup = {}
		for _, value in ipairs(values) do
			lookup[value] = true
		end
		for _, value in ipairs(defaults) do
			local resolved = resolve(value)
			if resolved ~= nil and lookup[resolved] then
				table.insert(element.Value, resolved)
			end
		end
	else
		element.Value = resolve(options.Default)
		if element.Value == nil then
			element.Value = values[1]
		end
	end

	local function summary()
		if multi then
			local count = #element.Value
			if count == 0 then return "None" end
			if count <= 2 then return table.concat(element.Value, ", ") end
			return string.format("%s +%d", table.concat({ element.Value[1], element.Value[2] }, ", "), count - 2)
		end
		return tostring(element.Value or "None")
	end

	local function paint()
		valueLabel.Text = summary()
	end

	local function isSelected(value)
		if multi then
			for _, item in ipairs(element.Value) do
				if item == value then return true end
			end
			return false
		end
		return element.Value == value
	end

	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		if multi then
			local nextValue = {}
			if type(value) == "table" then
				for _, entry in ipairs(value) do
					local resolved = resolve(entry)
					if resolved ~= nil then
						table.insert(nextValue, resolved)
					end
				end
			elseif value ~= nil then
				table.insert(nextValue, resolve(value))
			end
			this.Value = nextValue
		else
			local resolved = resolve(value)
			if resolved ~= nil then
				this.Value = resolved
			end
		end
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.GetActive = function(this)
		if this._Multi then
			return this.Value
		end
		return this.Value
	end
	element.SetValues = function(this, newValues)
		values = newValues or {}
		this._Values = values
		return this
	end
	element.SetText = function(this, value)
		label.Text = tostring(value or "")
		return this
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	local function open()
		local win = self.UI.Window
		if not win then return end
		local width = math.min(math.max(row.AbsoluteSize.X - 16, 210), 300)
		local itemHeight = 30
		local popup, close = self.UI:_CreatePopup(row, width, math.min(#values * itemHeight + 14 + (searchable and 34 or 0), 240))
		if not popup then return end

		local layout = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = popup,
		})
		padding(layout, searchable and 6 or 6, 6, 6, 6)

		local searchBox = nil
		if searchable then
			local searchFrame = new("Frame", {
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundColor3 = Theme.SurfaceAlt,
				BackgroundTransparency = 0.5,
				BorderSizePixel = 0,
				Parent = layout,
			})
			corner(searchFrame, 7)
			padding(searchFrame, 0, 22, 0, 8)
			searchBox = createTextBox(searchFrame, "Search...")
			searchBox.TextSize = 11
			searchBox.Text = ""
			local searchIcon = createIcon(searchFrame, "search", 12, Theme.Muted)
			searchIcon.AnchorPoint = Vector2.new(1, 0.5)
			searchIcon.Position = UDim2.new(1, 0, 0.5, 0)
		end

		local scroll = new("ScrollingFrame", {
			Position = UDim2.new(0, 0, 0, searchable and 34 or 0),
			Size = UDim2.new(1, 0, 1, searchable and -34 or 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = Theme.Stroke,
			ScrollBarImageTransparency = 0.7,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			Parent = layout,
		})
		list(scroll, 2)

		local function refresh()
			for _, child in ipairs(scroll:GetChildren()) do
				if child:IsA("TextButton") or child:IsA("Frame") then
					child:Destroy()
				end
			end
			local query = searchBox and string.lower(searchBox.Text) or ""
			local order = 0
			for _, value in ipairs(values) do
				if query == "" or string.find(string.lower(tostring(value)), query, 1, true) then
					order = order + 1
					local item = new("TextButton", {
						Size = UDim2.new(1, 0, 0, itemHeight),
						BackgroundColor3 = Theme.SurfaceAlt,
						BackgroundTransparency = 1,
						Text = "",
						AutoButtonColor = false,
						LayoutOrder = order,
						Parent = scroll,
					})
					corner(item, 7)
					local selected = isSelected(value)
					local itemLabel = new("TextLabel", {
						Size = UDim2.new(1, -32, 1, 0),
						Position = UDim2.new(0, 9, 0, 0),
						BackgroundTransparency = 1,
						Font = Theme.Font,
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = selected and Theme.Text or Theme.SubText,
						Text = tostring(value),
						Parent = item,
					})
					if selected then
						local check = createIcon(item, "check", 13, Theme.Accent)
						check.AnchorPoint = Vector2.new(1, 0.5)
						check.Position = UDim2.new(1, -9, 0.5, 0)
					end
					item.MouseEnter:Connect(function()
						tween(item, { BackgroundTransparency = 0.88 })
					end)
					item.MouseLeave:Connect(function()
						tween(item, { BackgroundTransparency = 1 })
					end)
					item.Activated:Connect(function()
						if multi then
							local found = nil
							for index, entry in ipairs(element.Value) do
								if entry == value then
									found = index
									break
								end
							end
							if found then
								table.remove(element.Value, found)
							else
								table.insert(element.Value, value)
							end
							paint()
							if element.Id then
								self.UI.Flags[element.Id] = element.Value
							end
							element:Fire(element.Value)
							refresh()
						else
							element:SetValue(value)
							close()
						end
					end)
				end
			end
			local rows = math.max(order, 1)
			local height = rows * (itemHeight + 2) + 10 + (searchable and 34 or 0)
			popup.Size = UDim2.fromOffset(width, math.min(height, 240))
		end

		if searchBox then
			searchBox:GetPropertyChangedSignal("Text"):Connect(refresh)
			task.defer(function()
				if searchBox and searchBox.Parent then
					searchBox:CaptureFocus()
				end
			end)
		end
		refresh()
	end

	row.Activated:Connect(function()
		open()
	end)
	row.MouseEnter:Connect(function()
		tween(row, { BackgroundTransparency = 0.9 })
	end)
	row.MouseLeave:Connect(function()
		tween(row, { BackgroundTransparency = 1 })
	end)

	paint()
	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Description = description,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Segmented control
--------------------------------------------------------------------------------

function SectionClass:AddSegmented(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Style"
	local values = options.Values or { "Low", "Mid", "High" }

	local row, content, highlight = self.UI:_CreateRow(self, { Name = name, Height = 62 })
	local label = new("TextLabel", {
		Size = UDim2.new(1, -8, 0, 18),
		Position = UDim2.new(0, 6, 0, 6),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	local bar = new("Frame", {
		Position = UDim2.new(0, 2, 0, 28),
		Size = UDim2.new(1, -4, 0, 28),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Parent = content,
	})
	corner(bar, 8)
	padding(bar, 3, 3, 3, 3)
	list(bar, 3, true)

	local buttons = {}
	local defaultValue = options.Default
	if type(defaultValue) == "number" then
		defaultValue = values[defaultValue]
	end
	local element = {
		Kind = "segmented",
		Frame = row,
		Value = defaultValue or values[1],
		Callbacks = {},
		_Highlight = highlight,
	}

	local function paint()
		for _, entry in ipairs(buttons) do
			local active = entry.Value == element.Value
			tween(entry.Frame, {
				BackgroundTransparency = active and 0 or 1,
			})
			entry.Gradient.Transparency = NumberSequence.new(active and 0 or 1)
			entry.Label.TextColor3 = active and Theme.OnAccent or Theme.SubText
			entry.Label.Font = active and Theme.FontBold or Theme.FontMedium
		end
	end

	for index, value in ipairs(values) do
		local button = new("TextButton", {
			Size = UDim2.new(1 / math.max(#values, 1), -2, 1, 0),
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = index,
			Parent = bar,
		})
		corner(button, 6)
		local gradient = new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
			Transparency = NumberSequence.new(1),
			Parent = button,
		})
		local buttonLabel = new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.FontMedium,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			Text = tostring(value),
			Parent = button,
		})
		button.Activated:Connect(function()
			element:SetValue(value)
		end)
		buttons[index] = { Frame = button, Label = buttonLabel, Gradient = gradient, Value = value }
	end

	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		if type(value) == "number" then
			value = values[value]
		end
		if value == nil then return this end
		this.Value = value
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Keybind
--------------------------------------------------------------------------------

local modifierKeys = {
	[Enum.KeyCode.LeftShift] = true,
	[Enum.KeyCode.RightShift] = true,
	[Enum.KeyCode.LeftControl] = true,
	[Enum.KeyCode.RightControl] = true,
	[Enum.KeyCode.LeftAlt] = true,
	[Enum.KeyCode.RightAlt] = true,
}

function SectionClass:AddKeybind(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Keybind"

	local row, content, highlight = self.UI:_CreateRow(self, { Name = name, Height = 42 })
	local label = new("TextLabel", {
		Size = UDim2.new(1, -140, 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})

	local keyButton = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(112, 26),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		Text = "",
		AutoButtonColor = false,
		Parent = content,
	})
	corner(keyButton, 7)
	local keyStroke = stroke(keyButton, 0.88, 1)
	local keyLabel = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 11,
		TextColor3 = Theme.Text,
		Text = "",
		Parent = keyButton,
	})

	local mode = options.Mode or "Toggle"
	local element = {
		Kind = "keybind",
		Frame = row,
		Value = options.Default or Enum.KeyCode.F,
		Callbacks = {},
		_Highlight = highlight,
		_Mode = mode,
	}
	if type(element.Value) == "string" then
		local ok, key = pcall(function()
			return Enum.KeyCode[element.Value]
		end)
		element.Value = ok and key or Enum.KeyCode.F
	end

	local listening = false

	local function paint()
		if listening then
			keyLabel.Text = "Press a key..."
			return
		end
		local stored = element.Value
		if type(stored) == "string" then
			keyLabel.Text = stored
		else
			keyLabel.Text = tostring(stored.Name or stored)
		end
	end

	local function setListening(state)
		listening = state
		tween(keyStroke, {
			Transparency = state and 0.35 or 0.88,
			Color = state and Theme.Accent or Theme.Stroke,
		})
		paint()
	end

	element.Fire = function(this, value, state)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, state, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		if type(value) == "string" then
			local ok, key = pcall(function()
				return Enum.KeyCode[value]
			end)
			if not ok or not key then
				return this
			end
			value = key
		end
		this.Value = value
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = value
		end
		if not silent then
			this:Fire(value, false)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.GetMode = function(this)
		return mode
	end
	element.SetMode = function(this, newMode)
		mode = newMode
		this._Mode = newMode
		return this
	end
	element.GetState = function(this)
		if mode == "Hold" then
			return this._Held == true
		end
		return this._Active == true
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	keyButton.Activated:Connect(function()
		setListening(not listening)
	end)
	keyButton.MouseButton2Click:Connect(function()
		local modes = { "Toggle", "Hold", "Always" }
		local nextMode = modes[1]
		for index, candidate in ipairs(modes) do
			if candidate == mode then
				nextMode = modes[index % #modes + 1]
				break
			end
		end
		element:SetMode(nextMode)
		self.UI:Notify({ Text = "Mode: " .. nextMode, Type = "info", Duration = 2 })
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if listening then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if modifierKeys[input.KeyCode] then return end
				element:SetValue(input.KeyCode)
				setListening(false)
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3 then
				element:SetValue(input.UserInputType == Enum.UserInputType.MouseButton2 and "MouseButton2" or "MouseButton3")
				setListening(false)
				return
			end
			return
		end
		if processed then return end
		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == element.Value then
			if mode == "Toggle" then
				element._Active = not element._Active
				element:Fire(element.Value, element._Active)
				self.UI:Notify({ Text = name .. ": " .. (element._Active and "on" or "off"), Type = "info", Duration = 1.4 })
			elseif mode == "Hold" then
				element._Held = true
				element:Fire(element.Value, true)
			else
				element._Active = true
				element:Fire(element.Value, true)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input, processed)
		if mode == "Hold" and element._Held then
			if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == element.Value then
				element._Held = false
				element:Fire(element.Value, false)
			end
		elseif mode == "Always" and element._Active then
			if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == element.Value then
				element._Active = false
			end
		end
	end)

	paint()
	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Range slider
--------------------------------------------------------------------------------

function SectionClass:AddRange(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Range"
	local minValue = tonumber(options.Min) or 0
	local maxValue = tonumber(options.Max) or 100
	local places = tonumber(options.Rounding) or 0
	local suffix = options.Suffix or ""
	local prefix = options.Prefix or ""
	local defaults = options.Default or { minValue, maxValue }

	local row, content, highlight = self.UI:_CreateRow(self, { Name = name, Height = 56 })
	local title = new("TextLabel", {
		Size = UDim2.new(1, -100, 0, 16),
		Position = UDim2.new(0, 6, 0, 6),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})
	local valuePill = new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 3),
		Size = UDim2.new(0, 0, 0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.35,
		Parent = content,
	})
	corner(valuePill, 6)
	padding(valuePill, 0, 7, 0, 7)
	local valueLabel = new("TextLabel", {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = Theme.Text,
		Text = "",
		Parent = valuePill,
	})

	local track = new("Frame", {
		Size = UDim2.new(1, -10, 0, 5),
		Position = UDim2.new(0, 6, 0, 36),
		BackgroundColor3 = Theme.Raised,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = content,
	})
	corner(track, 3)
	local fill = new("Frame", {
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = track,
	})
	corner(fill, 3)
	local fillGradient = new("UIGradient", {
		Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
		Parent = fill,
	})

	local function makeKnob()
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = Theme.Text,
			BorderSizePixel = 0,
			Parent = track,
		})
		corner(knob, 8)
		stroke(knob, 0.6, 1, Theme.Accent)
		return knob
	end
	local knobLow = makeKnob()
	local knobHigh = makeKnob()

	local element = {
		Kind = "range",
		Frame = row,
		Value = { tonumber(defaults[1]) or minValue, tonumber(defaults[2]) or maxValue },
		Callbacks = {},
		_Highlight = highlight,
	}
	element.Value[1] = clamp(element.Value[1], minValue, maxValue)
	element.Value[2] = clamp(element.Value[2], minValue, maxValue)
	if element.Value[1] > element.Value[2] then
		element.Value[1], element.Value[2] = element.Value[2], element.Value[1]
	end

	local function ratioOf(value)
		if maxValue <= minValue then return 0 end
		return (value - minValue) / (maxValue - minValue)
	end

	local function paint()
		local lowRatio = ratioOf(element.Value[1])
		local highRatio = ratioOf(element.Value[2])
		fill.Position = UDim2.fromScale(lowRatio, 0)
		fill.Size = UDim2.fromScale(math.max(highRatio - lowRatio, 0), 1)
		knobLow.Position = UDim2.new(lowRatio, 0, 0.5, 0)
		knobHigh.Position = UDim2.new(highRatio, 0, 0.5, 0)
		valueLabel.Text = prefix .. formatNumber(element.Value[1], places) .. suffix
			.. "  –  " .. prefix .. formatNumber(element.Value[2], places) .. suffix
	end

	element.Fire = function(this, value)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.SetValue = function(this, value, silent)
		if type(value) ~= "table" then return this end
		local low = clamp(tonumber(value[1]) or minValue, minValue, maxValue)
		local high = clamp(tonumber(value[2]) or maxValue, minValue, maxValue)
		if low > high then
			low, high = high, low
		end
		this.Value = { round(low, places), round(high, places) }
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			this:Fire(this.Value)
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	element.Value = { round(element.Value[1], places), round(element.Value[2], places) }
	paint()

	bindHorizontalDrag(track, function(ratio)
		local distanceLow = math.abs(ratio - ratioOf(element.Value[1]))
		local distanceHigh = math.abs(ratio - ratioOf(element.Value[2]))
		local newValue = minValue + (maxValue - minValue) * ratio
		if distanceLow <= distanceHigh then
			element:SetValue({ newValue, element.Value[2] })
		else
			element:SetValue({ element.Value[1], newValue })
		end
	end)

	self.UI.Refreshers[#self.UI.Refreshers + 1] = function()
		fillGradient.Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt)
	end

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Display elements
--------------------------------------------------------------------------------

function SectionClass:AddLabel(text, options)
	options = options or {}
	local label = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		Font = options.Bold and Theme.FontBold or Theme.Font,
		TextSize = options.Size or 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = options.Color or Theme.SubText,
		Text = tostring(text or ""),
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, label)

	local element = {
		Kind = "label",
		Frame = label,
		Value = label.Text,
		Callbacks = {},
	}
	element.SetText = function(this, value)
		label.Text = tostring(value or "")
		this.Value = label.Text
		return this
	end
	element.SetValue = element.SetText
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		this.Frame.BackgroundTransparency = 0.8
		tween(this.Frame, { BackgroundTransparency = 1 }, 0.9)
	end
	return self.UI:_RegisterElement(element, {
		Name = tostring(text or "Label"),
		Keywords = options.Keywords,
		Section = self,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddParagraph(title, content, options)
	options = options or {}
	local container = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	list(container, 3)
	table.insert(self.Elements, container)

	local heading = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = tostring(title or "Info"),
		Parent = container,
	})
	local bodyLabel = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SubText,
		Text = tostring(content or ""),
		Parent = container,
	})

	local element = {
		Kind = "paragraph",
		Frame = container,
		Value = bodyLabel.Text,
		Callbacks = {},
	}
	element.SetText = function(this, value)
		bodyLabel.Text = tostring(value or "")
		this.Value = bodyLabel.Text
		return this
	end
	element.SetValue = element.SetText
	element.SetTitle = function(this, value)
		heading.Text = tostring(value or "")
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		heading.TextColor3 = Theme.Accent
		tween(heading, { TextColor3 = Theme.Text }, 1)
	end
	return self.UI:_RegisterElement(element, {
		Name = tostring(title or "Paragraph"),
		Keywords = options.Keywords,
		Section = self,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddDivider(text)
	local container = new("Frame", {
		Size = UDim2.new(1, 0, 0, text and 20 or 12),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, container)
	local line = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.Stroke,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		Parent = container,
	})
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.9),
			NumberSequenceKeypoint.new(0.8, 0.9),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = line,
	})
	if text then
		local label = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Theme.Surface,
			BackgroundTransparency = 0.15,
			Font = Theme.Font,
			TextSize = 9,
			TextColor3 = Theme.Muted,
			Text = "  " .. tostring(text) .. "  ",
			Parent = container,
		})
		corner(label, 4)
	end
	return container
end

function SectionClass:AddBlank(height)
	local blank = new("Frame", {
		Size = UDim2.new(1, 0, 0, tonumber(height) or 8),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, blank)
	return blank
end

function SectionClass:AddCallout(title, kind, content)
	if type(title) == "table" then
		local options = title
		title = options.Title
		kind = options.Type
		content = options.Text
	end
	kind = kind or "info"
	local color = kind == "success" and Theme.Success
		or kind == "warn" and Theme.Warning
		or kind == "error" and Theme.Error
		or Theme.Info

	local container = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color,
		BackgroundTransparency = 0.94,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	corner(container, 8)
	stroke(container, 0.88, 1, color)
	padding(container, 8, 10, 8, 14)
	list(container, 2)
	table.insert(self.Elements, container)

	local accent = new("Frame", {
		Size = UDim2.new(0, 2, 1, -12),
		Position = UDim2.new(0, 0, 0, 6),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = container,
	})
	corner(accent, 1)

	local heading = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color,
		Text = tostring(title or kind),
		Parent = container,
	})
	if content then
		new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.SubText,
			Text = tostring(content),
			Parent = container,
		})
	end
	return container
end

function SectionClass:AddProgress(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Progress"
	local maxValue = tonumber(options.Max) or 100

	local container = new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, container)
	local label = new("TextLabel", {
		Size = UDim2.new(1, -40, 0, 16),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = container,
	})
	local valueLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(40, 16),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.Accent,
		Text = "0%",
		Parent = container,
	})
	local bar = new("Frame", {
		Position = UDim2.new(0, 0, 0, 24),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = Theme.Raised,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = container,
	})
	corner(bar, 3)
	local fill = new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = bar,
	})
	corner(fill, 3)
	local gradient = new("UIGradient", {
		Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
		Parent = fill,
	})

	local element = {
		Kind = "progress",
		Frame = container,
		Value = tonumber(options.Default) or 0,
		Callbacks = {},
	}
	local function paint()
		local ratio = clamp(element.Value / maxValue, 0, 1)
		tween(fill, { Size = UDim2.fromScale(ratio, 1) })
		valueLabel.Text = string.format("%d%%", math.floor(ratio * 100 + 0.5))
	end
	element.SetValue = function(this, value, silent)
		this.Value = clamp(tonumber(value) or 0, 0, maxValue)
		paint()
		if this.Id then
			self.UI.Flags[this.Id] = this.Value
		end
		if not silent then
			for _, callback in ipairs(this.Callbacks) do
				task.spawn(callback, this.Value)
			end
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.SetText = function(this, value)
		label.Text = tostring(value or "")
		return this
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.Highlight = function(this)
		container.BackgroundTransparency = 0.92
		container.BackgroundColor3 = Theme.Accent
		tween(container, {
			BackgroundTransparency = 1,
			BackgroundColor3 = Theme.SurfaceAlt,
		}, 1)
	end

	paint()
	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddStat(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Stat"

	local row, content = self.UI:_CreateRow(self, { Name = name, Height = 32 })
	local label = new("TextLabel", {
		Size = UDim2.new(0.6, 0, 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SubText,
		Text = name,
		Parent = content,
	})
	local value = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.new(0.45, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Text,
		Text = tostring(options.Default or "—"),
		Parent = content,
	})

	local element = {
		Kind = "stat",
		Frame = row,
		Value = value.Text,
		Callbacks = {},
	}
	element.SetValue = function(this, newValue, color)
		this.Value = tostring(newValue or "")
		value.Text = this.Value
		if color then
			value.TextColor3 = color
		end
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.Highlight = function(this)
		value.TextColor3 = Theme.Accent
		tween(value, { TextColor3 = Theme.Text }, 1)
	end
	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		Register = options.IgnoreSearch ~= true,
	})
end

function SectionClass:AddImage(options)
	options = options or {}
	local height = tonumber(options.Height) or 90
	local frame = new("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		ClipsDescendants = true,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	corner(frame, Theme.RadiusSmall)
	stroke(frame, 0.88, 1)
	table.insert(self.Elements, frame)
	local image = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = options.Image or "rbxassetid://0",
		ScaleType = Enum.ScaleType.Crop,
		Parent = frame,
	})
	return frame
end

--------------------------------------------------------------------------------
-- Colour picker
--------------------------------------------------------------------------------

local function isLight(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) > 0.62
end

function SectionClass:AddColorPicker(id, options)
	if type(id) == "table" then
		options = id
		id = options.Id
	end
	options = options or {}
	local name = options.Text or options.Name or id or "Colour"

	local initial = options.Default
	if type(initial) == "string" then
		initial = hexToColor(initial)
	end
	initial = initial or Theme.Accent
	local color = initial
	local transparency = tonumber(options.Transparency) or 0
	local hue, saturation, value = color:ToHSV()

	local row, content, highlight = self.UI:_CreateRow(self, { Name = name, Height = 42 })
	local label = new("TextLabel", {
		Size = UDim2.new(1, -140, 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = name,
		Parent = content,
	})

	local swatch = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(118, 26),
		BackgroundColor3 = color,
		Text = "",
		AutoButtonColor = false,
		Parent = content,
	})
	corner(swatch, 7)
	stroke(swatch, 0.6, 1, Theme.Stroke)
	local hexLabel = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = isLight(color) and Color3.fromRGB(20, 20, 24) or Color3.fromRGB(245, 245, 250),
		Text = colorToHex(color),
		Parent = swatch,
	})

	local element = {
		Kind = "color",
		Frame = row,
		Value = color,
		Transparency = transparency,
		Callbacks = {},
		_Highlight = highlight,
		_Swatch = swatch,
		_Hex = hexLabel,
	}
	element.Fire = function(this, value, alpha)
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, value, alpha, this)
		end
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.GetValue = function(this)
		return this.Value
	end
	element.GetTransparency = function(this)
		return this.Transparency
	end
	element.SetTransparency = function(this, alpha, silent)
		this.Transparency = clamp(tonumber(alpha) or 0, 0, 1)
		if not silent then
			this:Fire(this.Value, this.Transparency)
		end
		return this
	end
	element.SetValue = function(this, newColor, silent)
		if type(newColor) == "string" then
			newColor = hexToColor(newColor)
		end
		if typeof(newColor) ~= "Color3" then return this end
		this.Value = newColor
		swatch.BackgroundColor3 = newColor
		hexLabel.Text = colorToHex(newColor)
		hexLabel.TextColor3 = isLight(newColor) and Color3.fromRGB(20, 20, 24) or Color3.fromRGB(245, 245, 250)
		hue, saturation, value = newColor:ToHSV()
		if this.Id then
			self.UI.Flags[this.Id] = newColor
		end
		if not silent then
			this:Fire(newColor, this.Transparency)
		end
		return this
	end
	element.Highlight = function(this)
		self.UI:_Highlight(this)
	end

	local function apply()
		color = Color3.fromHSV(hue, saturation, value)
		swatch.BackgroundColor3 = color
		hexLabel.Text = colorToHex(color)
		hexLabel.TextColor3 = isLight(color) and Color3.fromRGB(20, 20, 24) or Color3.fromRGB(245, 245, 250)
		element.Value = color
		if element.Id then
			self.UI.Flags[element.Id] = color
		end
		element:Fire(color, element.Transparency)
	end

	local function open()
		local popup, close = self.UI:_CreatePopup(row, 252, 262)
		if not popup then return end
		padding(popup, 14, 14, 14, 14)

		local sv = new("Frame", {
			Size = UDim2.fromOffset(224, 112),
			BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
			BorderSizePixel = 0,
			Parent = popup,
		})
		corner(sv, 8)
		stroke(sv, 0.75, 1, Theme.Stroke)
		new("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1)),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Rotation = 0,
			Parent = sv,
		})
		local blackGradient = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			Parent = sv,
		})
		corner(blackGradient, 8)
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Rotation = 90,
			Parent = blackGradient,
		})

		local svMarker = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(saturation, 1 - value),
			ZIndex = 3,
			Parent = sv,
		})
		corner(svMarker, 6)
		stroke(svMarker, 0, 2, Color3.new(1, 1, 1))

		local hueBar = new("Frame", {
			Position = UDim2.new(0, 0, 0, 124),
			Size = UDim2.fromOffset(224, 12),
			BorderSizePixel = 0,
			Parent = popup,
		})
		corner(hueBar, 6)
		new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
			}),
			Parent = hueBar,
		})
		local hueMarker = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(hue, 0, 0.5, 0),
			Size = UDim2.fromOffset(10, 18),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = hueBar,
		})
		corner(hueMarker, 5)
		stroke(hueMarker, 0.4, 1, Theme.Shadow)

		local alphaBar = new("Frame", {
			Position = UDim2.new(0, 0, 0, 146),
			Size = UDim2.fromOffset(224, 12),
			BackgroundColor3 = Theme.SurfaceAlt,
			BorderSizePixel = 0,
			Parent = popup,
		})
		corner(alphaBar, 6)
		stroke(alphaBar, 0.85, 1, Theme.Stroke)
		local alphaFill = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = alphaBar,
		})
		corner(alphaFill, 6)
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, transparency),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = alphaFill,
		})
		local alphaMarker = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(transparency, 0, 0.5, 0),
			Size = UDim2.fromOffset(10, 18),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = alphaBar,
		})
		corner(alphaMarker, 5)
		stroke(alphaMarker, 0.4, 1, Theme.Shadow)

		local hexFrame = new("Frame", {
			Position = UDim2.new(0, 0, 0, 170),
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = Theme.SurfaceAlt,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			Parent = popup,
		})
		corner(hexFrame, 7)
		padding(hexFrame, 0, 64, 0, 9)
		local hexBox = new("TextBox", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.FontBold,
			TextSize = 11,
			TextColor3 = Theme.Text,
			Text = colorToHex(color),
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			Parent = hexFrame,
		})
		local copyButton = new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.fromOffset(52, 22),
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = 0.1,
			Text = "",
			AutoButtonColor = false,
			Parent = hexFrame,
		})
		corner(copyButton, 6)
		local copyLabel = new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.FontBold,
			TextSize = 9,
			TextColor3 = Theme.OnAccent,
			Text = "COPY",
			Parent = copyButton,
		})
		copyButton.Activated:Connect(function()
			if type(setclipboard) == "function" then
				setclipboard(colorToHex(color))
				copyLabel.Text = "COPIED"
				task.delay(1, function()
					if copyLabel.Parent then
						copyLabel.Text = "COPY"
					end
				end)
			end
		end)

		local presets = new("Frame", {
			Position = UDim2.new(0, 0, 0, 206),
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			Parent = popup,
		})
		list(presets, 4, true)
		local index = 0
		local presetColors = {}
		for _, preset in pairs(self.UI.Presets) do
			table.insert(presetColors, preset)
		end
		table.insert(presetColors, Color3.fromRGB(255, 255, 255))
		table.insert(presetColors, Color3.fromRGB(20, 20, 24))
		local syncPopup
		for _, preset in ipairs(presetColors) do
			index = index + 1
			local chip = new("TextButton", {
				Size = UDim2.fromOffset(18, 18),
				BackgroundColor3 = preset,
				Text = "",
				AutoButtonColor = false,
				LayoutOrder = index,
				Parent = presets,
			})
			corner(chip, 6)
			stroke(chip, 0.75, 1, Theme.Stroke)
			chip.Activated:Connect(function()
				hue, saturation, value = preset:ToHSV()
				apply()
				syncPopup()
			end)
		end

		syncPopup = function()
			sv.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
			svMarker.Position = UDim2.fromScale(saturation, 1 - value)
			hueMarker.Position = UDim2.new(hue, 0, 0.5, 0)
			alphaMarker.Position = UDim2.new(element.Transparency, 0, 0.5, 0)
			alphaFill.BackgroundColor3 = color
			alphaFill:FindFirstChildOfClass("UIGradient").Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, element.Transparency),
				NumberSequenceKeypoint.new(1, 1),
			})
			hexBox.Text = colorToHex(color)
		end

		local function bindSquare(frame, onPoint)
			frame.InputBegan:Connect(function(input)
				if not isPrimaryInput(input) then return end
				beginDrag(function()
					local mouse = UserInputService:GetMouseLocation()
					local px = clamp((mouse.X - frame.AbsolutePosition.X) / math.max(frame.AbsoluteSize.X, 1), 0, 1)
					local py = clamp((mouse.Y - frame.AbsolutePosition.Y) / math.max(frame.AbsoluteSize.Y, 1), 0, 1)
					onPoint(px, py)
				end)
			end)
		end

		bindSquare(sv, function(px, py)
			saturation = px
			value = 1 - py
			apply()
			syncPopup()
		end)
		bindSquare(hueBar, function(px)
			hue = px
			apply()
			syncPopup()
		end)
		bindSquare(alphaBar, function(px)
			element.Transparency = px
			if element.Id then
				self.UI.Flags[element.Id .. "_Alpha"] = px
			end
			apply()
			syncPopup()
		end)

		hexBox.FocusLost:Connect(function()
			local parsed = hexToColor(hexBox.Text)
			if parsed then
				color = parsed
				hue, saturation, value = parsed:ToHSV()
				element.Transparency = element.Transparency
				swatch.BackgroundColor3 = color
				hexLabel.Text = colorToHex(color)
				hexLabel.TextColor3 = isLight(color) and Color3.fromRGB(20, 20, 24) or Color3.fromRGB(245, 245, 250)
				element.Value = color
				element:Fire(color, element.Transparency)
				syncPopup()
			else
				hexBox.Text = colorToHex(color)
			end
		end)
	end

	swatch.Activated:Connect(open)
	swatch.MouseEnter:Connect(function()
		tween(swatch, { BackgroundTransparency = 0.0 })
	end)

	if options.Callback then
		table.insert(element.Callbacks, options.Callback)
	end

	return self.UI:_RegisterElement(element, {
		Id = id,
		Name = name,
		Keywords = options.Keywords,
		Section = self,
		IgnoreConfig = options.IgnoreConfig,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Log
--------------------------------------------------------------------------------

function SectionClass:AddLog(options)
	options = options or {}
	local title = options.Text or options.Name or "Log"
	local height = tonumber(options.Height) or 130

	local container = new("Frame", {
		Size = UDim2.new(1, 0, 0, height + 24),
		BackgroundTransparency = 1,
		LayoutOrder = #self.Elements + 1,
		Parent = self.Body,
	})
	table.insert(self.Elements, container)
	local heading = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Font = Theme.FontMedium,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = title,
		Parent = container,
	})
	local scroll = new("ScrollingFrame", {
		Position = UDim2.new(0, 0, 0, 22),
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Stroke,
		ScrollBarImageTransparency = 0.75,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = container,
	})
	corner(scroll, 8)
	stroke(scroll, 0.9, 1)
	padding(scroll, 6, 8, 6, 8)
	list(scroll, 3)

	local element = {
		Kind = "log",
		Frame = container,
		Value = {},
		Callbacks = {},
		_Lines = {},
	}
	local function addLine(text, kind)
		local color = kind == "good" and Theme.Success
			or kind == "warn" and Theme.Warning
			or kind == "bad" and Theme.Error
			or kind == "info" and Theme.Info
			or Theme.SubText
		local line = new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Theme.Font,
			TextSize = 10,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = color,
			Text = string.format("[%s] %s", os.date("%H:%M:%S"), tostring(text or "")),
			Parent = scroll,
		})
		table.insert(element._Lines, { Frame = line, Text = tostring(text or "") })
		task.defer(function()
			if scroll.Parent then
				scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.AbsoluteCanvasSize.Y))
			end
		end)
	end
	element.Log = function(this, text, kind)
		addLine(text, kind)
		table.insert(this.Value, tostring(text or ""))
		for _, callback in ipairs(this.Callbacks) do
			task.spawn(callback, this.Value)
		end
		return this
	end
	element.Line = element.Log
	element.Clear = function(this)
		for _, entry in ipairs(this._Lines) do
			entry.Frame:Destroy()
		end
		this._Lines = {}
		this.Value = {}
		return this
	end
	element.SetValue = function(this, value, silent)
		if type(value) == "table" then
			this:Clear()
			for _, line in ipairs(value) do
				addLine(line)
			end
			this.Value = value
			return this
		end
		return this
	end
	element.OnChanged = function(this, callback)
		table.insert(this.Callbacks, callback)
		return this
	end
	element.Highlight = function(this)
		scroll.BackgroundTransparency = 0.1
		tween(scroll, { BackgroundTransparency = 0.35 }, 1)
	end

	return self.UI:_RegisterElement(element, {
		Name = title,
		Keywords = options.Keywords,
		Section = self,
		Register = options.IgnoreSearch ~= true,
	})
end

--------------------------------------------------------------------------------
-- Live search
--------------------------------------------------------------------------------

function WindowClass:_EnsureSearch()
	if self._Search then
		return self._Search
	end
	local blocker = new("TextButton", {
		Name = "SearchBlocker",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 240,
		Parent = self.Frame,
	})
	local panel = new("TextButton", {
		Name = "SearchPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, HEADER_HEIGHT + 10),
		Size = UDim2.fromOffset(330, 316),
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.03,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 250,
		Parent = self.Frame,
	})
	corner(panel, Theme.Radius)
	stroke(panel, 0.82, 1)
	local scale = new("UIScale", { Scale = 0.97, Parent = panel })

	local searchField = new("Frame", {
		Position = UDim2.new(0, 12, 0, 12),
		Size = UDim2.new(1, -24, 0, 32),
		BackgroundColor3 = Theme.SurfaceAlt,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Parent = panel,
	})
	corner(searchField, 8)
	padding(searchField, 0, 30, 0, 10)
	local box = createTextBox(searchField, "Search settings...")
	box.TextSize = 12
	local searchGlyph = createIcon(searchField, "search", 14, Theme.Muted)
	searchGlyph.AnchorPoint = Vector2.new(1, 0.5)
	searchGlyph.Position = UDim2.new(1, -10, 0.5, 0)

	local results = new("ScrollingFrame", {
		Position = UDim2.new(0, 12, 0, 52),
		Size = UDim2.new(1, -24, 1, -64),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Stroke,
		ScrollBarImageTransparency = 0.7,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	list(results, 3)

	local state = {
		Open = false,
		Blocker = blocker,
		Panel = panel,
		Box = box,
		Results = results,
		Scale = scale,
	}
	self._Search = state

	local function clearResults()
		for _, child in ipairs(results:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function jumpTo(entry)
		self:_CloseSearch()
		self:SelectTab(entry.Tab)
		if entry.Page and entry.Tab._ShowPage then
			entry.Tab:_ShowPage(entry.Page)
		end
		if entry.Section then
			if entry.Section.SetCollapsed then
				pcall(entry.Section.SetCollapsed, entry.Section, false)
			end
			if entry.Section.SetVisible then
				pcall(entry.Section.SetVisible, entry.Section, true)
			end
		end
		task.defer(function()
			local frame = entry.Frame
			if not frame or not frame.Parent then return end
			local target = frame.AbsolutePosition.Y - self.Body.AbsolutePosition.Y + self.Body.CanvasPosition.Y
			tween(self.Body, { CanvasPosition = Vector2.new(0, math.max(0, target - 24)) })
			pcall(function()
				entry:Highlight()
			end)
		end)
	end

	local function refresh()
		clearResults()
		local query = string.lower(box.Text or "")
		local matches = 0
		for _, entry in ipairs(self.UI.Registry) do
			local haystack = string.lower(table.concat({
				tostring(entry.Name or ""),
				tostring(entry.Description or ""),
				tostring(entry.Keywords or ""),
				tostring(entry.Tab and entry.Tab.Name or ""),
				tostring(entry.Section and entry.Section.Title or ""),
			}, " "))
			if query == "" or string.find(haystack, query, 1, true) then
				matches = matches + 1
				if matches <= 60 then
					local item = new("TextButton", {
						Size = UDim2.new(1, 0, 0, 40),
						BackgroundColor3 = Theme.SurfaceAlt,
						BackgroundTransparency = 1,
						Text = "",
						AutoButtonColor = false,
						LayoutOrder = matches,
						Parent = results,
					})
					corner(item, 8)
					local dot = new("Frame", {
						Size = UDim2.fromOffset(5, 5),
						Position = UDim2.new(0, 10, 0.5, -2.5),
						BackgroundColor3 = Theme.Accent,
						BorderSizePixel = 0,
						Parent = item,
					})
					corner(dot, 3)
					local itemLabel = new("TextLabel", {
						Size = UDim2.new(1, -28, 0, 15),
						Position = UDim2.new(0, 24, 0, 7),
						BackgroundTransparency = 1,
						Font = Theme.FontMedium,
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = Theme.Text,
						Text = tostring(entry.Name or entry.Id or "Option"),
						Parent = item,
					})
					local sectionName = entry.Section and entry.Section.Title or "General"
					new("TextLabel", {
						Size = UDim2.new(1, -28, 0, 12),
						Position = UDim2.new(0, 24, 0, 22),
						BackgroundTransparency = 1,
						Font = Theme.Font,
						TextSize = 9,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = Theme.Muted,
						Text = string.format("%s  ·  %s", entry.Tab and entry.Tab.Name or "Tab", sectionName),
						Parent = item,
					})
					item.MouseEnter:Connect(function()
						tween(item, { BackgroundTransparency = 0.85 })
					end)
					item.MouseLeave:Connect(function()
						tween(item, { BackgroundTransparency = 1 })
					end)
					item.Activated:Connect(function()
						jumpTo(entry)
					end)
				end
			end
		end
		if matches == 0 then
			local empty = new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 44),
				BackgroundTransparency = 1,
				Font = Theme.Font,
				TextSize = 11,
				TextColor3 = Theme.Muted,
				Text = "Nothing matches \"" .. tostring(box.Text) .. "\"",
				Parent = results,
			})
		end
	end

	box:GetPropertyChangedSignal("Text"):Connect(refresh)
	blocker.Activated:Connect(function()
		self:_CloseSearch()
	end)
	state.Refresh = refresh
	return state
end

function WindowClass:_OpenSearch()
	local state = self:_EnsureSearch()
	state.Open = true
	state.Blocker.Visible = true
	state.Panel.Visible = true
	state.Refresh()
	state.Scale.Scale = 0.97
	tween(state.Scale, { Scale = 1 }, 0.16)
	task.defer(function()
		if state.Box and state.Box.Parent then
			state.Box:CaptureFocus()
		end
	end)
end

function WindowClass:_CloseSearch()
	local state = self._Search
	if not state or not state.Open then return end
	state.Open = false
	state.Blocker.Visible = false
	state.Panel.Visible = false
	if state.Box then
		state.Box:ReleaseFocus()
	end
end

function WindowClass:ToggleSearch()
	local state = self._Search
	if state and state.Open then
		self:_CloseSearch()
	else
		self:_OpenSearch()
	end
end

--------------------------------------------------------------------------------
-- Notifications
--------------------------------------------------------------------------------

local toastStyles = {
	info = { color = Color3.fromRGB(116, 185, 255), icon = "info" },
	success = { color = Color3.fromRGB(85, 239, 196), icon = "circle-check" },
	warn = { color = Color3.fromRGB(253, 203, 110), icon = "triangle-alert" },
	error = { color = Color3.fromRGB(255, 107, 107), icon = "circle-x" },
}

function Lib:SetNotificationsEnabled(state)
	self.NotificationsMuted = state == false
end

function Lib:Notify(options)
	if type(options) == "string" then
		options = { Text = options }
	end
	options = options or {}
	local kind = string.lower(tostring(options.Type or "info"))
	local style = toastStyles[kind] or toastStyles.info
	if self.NotificationsMuted and kind ~= "error" then
		return
	end
	local win = self.Window
	if not win then
		return
	end

	local layer = win:_Layer("Notifications", 800)
	local stack = layer:FindFirstChild("Stack")
	if not stack then
		stack = new("Frame", {
			Name = "Stack",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -20, 0, 20),
			Size = UDim2.fromOffset(320, 10),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = layer,
		})
		list(stack, 10)
	end

	self._Toasts = self._Toasts or {}
	while #self._Toasts >= 6 do
		local oldest = table.remove(self._Toasts, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end

	local duration = options.Duration
	if duration == nil then
		duration = 4
	end

	local holder = new("CanvasGroup", {
		Name = "Toast",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = stack,
	})
	local holderScale = new("UIScale", { Scale = 0.96, Parent = holder })

	local panel = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = holder,
	})
	corner(panel, Theme.RadiusSmall)
	stroke(panel, 0.82, 1)
	padding(panel, 12, 36, 13, 50)
	list(panel, 3)

	local iconBox = new("Frame", {
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.new(0, 12, 0, 12),
		BackgroundColor3 = style.color,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		Parent = panel,
	})
	corner(iconBox, 9)
	stroke(iconBox, 0.75, 1, style.color)
	local toastIcon = createIcon(iconBox, style.icon, 14, style.color)
	toastIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	toastIcon.Position = UDim2.fromScale(0.5, 0.5)

	local accent = new("Frame", {
		Size = UDim2.new(0, 2, 1, -16),
		Position = UDim2.new(0, 0, 0, 8),
		BackgroundColor3 = style.color,
		BorderSizePixel = 0,
		Parent = panel,
	})
	corner(accent, 1)

	local title = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 15),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = tostring(options.Title or (kind:gsub("^%l", string.upper))),
		LayoutOrder = 1,
		Parent = panel,
	})
	local body = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SubText,
		Text = tostring(options.Text or ""),
		LayoutOrder = 2,
		Parent = panel,
	})

	local progress
	if duration > 0 then
		progress = new("Frame", {
			Size = UDim2.new(1, 0, 0, 2),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = style.color,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			Parent = panel,
		})
	end

	local closed = false
	local function dismiss()
		if closed then return end
		closed = true
		tween(holderScale, { Scale = 0.95 }, 0.15)
		tween(holder, { GroupTransparency = 1 }, 0.15)
		task.delay(0.16, function()
			if holder and holder.Parent then
				holder:Destroy()
			end
			for index, toast in ipairs(self._Toasts) do
				if toast == holder then
					table.remove(self._Toasts, index)
					break
				end
			end
		end)
	end

	local closeButton = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = panel,
	})
	local closeIcon = createIcon(closeButton, "x", 12, Theme.Muted)
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	closeButton.Activated:Connect(dismiss)

	table.insert(self._Toasts, holder)
	tween(holderScale, { Scale = 1 }, 0.22)
	tween(holder, { GroupTransparency = 0 }, 0.22)

	if progress and duration > 0 then
		local barTween = TweenService:Create(
			progress,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ Size = UDim2.new(0, 0, 0, 2) }
		)
		barTween:Play()
		task.delay(duration, dismiss)
	end

	if options.OnClick then
		local click = new("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 0,
			Parent = panel,
		})
		click.Activated:Connect(function()
			task.spawn(options.OnClick)
			if options.DismissOnClick ~= false then
				dismiss()
			end
		end)
	end

	return holder
end

--------------------------------------------------------------------------------
-- Dialogs and prompts
--------------------------------------------------------------------------------

function Lib:Dialog(options)
	options = options or {}
	local win = self.Window
	if not win then return nil end
	local layer = win:_Layer("Dialogs", 900)

	local overlay = new("TextButton", {
		Name = "DialogOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Shadow,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 900,
		Parent = layer,
	})
	tween(overlay, { BackgroundTransparency = 0.45 }, 0.2)

	local panel = new("TextButton", {
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.02,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 901,
		Parent = overlay,
	})
	corner(panel, Theme.Radius + 2)
	stroke(panel, 0.8, 1)
	padding(panel, 20, 20, 18, 20)
	list(panel, 8)

	local panelScale = new("UIScale", { Scale = 0.94, Parent = panel })
	tween(panelScale, { Scale = 1 }, 0.24)

	local title = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text,
		Text = tostring(options.Title or "Confirm"),
		LayoutOrder = 1,
		Parent = panel,
	})

	local bodyText = options.Text or options.Body or ""
	local body = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SubText,
		Text = tostring(bodyText),
		LayoutOrder = 2,
		Parent = panel,
	})

	local field
	if options.Input == true then
		local fieldFrame = new("Frame", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = Theme.SurfaceAlt,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			LayoutOrder = 3,
			Parent = panel,
		})
		corner(fieldFrame, 8)
		padding(fieldFrame, 0, 10, 0, 10)
		field = createTextBox(fieldFrame, options.Placeholder or "Type here...")
		field.Text = tostring(options.Default or "")
		field.TextSize = 12
	end

	local buttonRow = new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = panel,
	})
	local buttonLayout = list(buttonRow, 8, true, Enum.HorizontalAlignment.Right)

	if field then
		task.defer(function()
			if field and field.Parent then
				field:CaptureFocus()
			end
		end)
	end

	local closed = false
	local function close()
		if closed then return end
		closed = true
		tween(overlay, { BackgroundTransparency = 1 }, 0.16)
		tween(panelScale, { Scale = 0.96 }, 0.16)
		task.delay(0.17, function()
			overlay:Destroy()
		end)
	end

	local buttons = options.Buttons
	if not buttons then
		buttons = {
			{ Text = options.CancelText or "Cancel", Primary = false },
			{ Text = options.ConfirmText or "Confirm", Primary = true },
		}
	end

	local function run(callback)
		if callback then
			task.spawn(callback, field and field.Text or nil)
		end
	end

	for index, definition in ipairs(buttons) do
		local primary = definition.Primary == true
		local button = new("TextButton", {
			Size = UDim2.fromOffset(definition.Width or 104, 32),
			BackgroundColor3 = primary and Theme.Accent or Theme.SurfaceAlt,
			BackgroundTransparency = primary and 0 or 0.4,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = index,
			Parent = buttonRow,
		})
		corner(button, 8)
		if primary then
			new("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Theme.Accent, Theme.AccentAlt),
				Parent = button,
			})
		else
			stroke(button, 0.85, 1)
		end
		local buttonLabel = new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.FontBold,
			TextSize = 11,
			TextColor3 = primary and Theme.OnAccent or Theme.Text,
			Text = tostring(definition.Text or ("Option " .. index)),
			Parent = button,
		})
		button.MouseEnter:Connect(function()
			tween(button, { BackgroundTransparency = primary and 0 or 0.55 })
		end)
		button.MouseLeave:Connect(function()
			tween(button, { BackgroundTransparency = primary and 0 or 0.4 })
		end)
		button.Activated:Connect(function()
			if definition.Callback then
				run(definition.Callback)
			elseif primary then
				run(options.OnConfirm)
			else
				run(options.OnCancel)
			end
			close()
		end)
	end

	overlay.Activated:Connect(function()
		if options.Dismissable ~= false then
			run(options.OnCancel)
			close()
		end
	end)

	return {
		Close = close,
		Dialog = panel,
		Field = field,
	}
end

function Lib:Prompt(options, callback)
	options = options or {}
	local input = options.Default or ""
	local dialog = self:Dialog({
		Title = options.Title or "Input",
		Text = options.Text or "",
		Placeholder = options.Placeholder or "Type here...",
		Default = input,
		Input = true,
		ConfirmText = options.Confirm or "Save",
		CancelText = options.Cancel or "Cancel",
		OnConfirm = function(value)
			if callback then
				task.spawn(callback, value or "")
			end
		end,
		OnCancel = options.OnCancel,
	})
	return dialog
end

--------------------------------------------------------------------------------
-- Configs (saved to the executor workspace when file functions exist)
--------------------------------------------------------------------------------

local function encodeValue(value)
	if typeof(value) == "Color3" then
		return { __type = "Color3", R = value.R, G = value.G, B = value.B }
	end
	if typeof(value) == "EnumItem" then
		return { __type = "EnumItem", Name = value.Name }
	end
	if type(value) == "table" then
		local encoded = {}
		for key, entry in pairs(value) do
			encoded[key] = encodeValue(entry)
		end
		return encoded
	end
	return value
end

local function decodeValue(value)
	if type(value) == "table" then
		if value.__type == "Color3" then
			return Color3.new(tonumber(value.R) or 0, tonumber(value.G) or 0, tonumber(value.B) or 0)
		end
		if value.__type == "EnumItem" then
			return tostring(value.Name)
		end
		local decoded = {}
		for key, entry in pairs(value) do
			decoded[key] = decodeValue(entry)
		end
		return decoded
	end
	return value
end

local function configNameOf(element)
	if not element.Id then return nil end
	if element.IgnoreConfig then return nil end
	if string.sub(tostring(element.Id), 1, 2) == "__" then return nil end
	return element.Id
end

function Lib:SerializeConfig()
	local data = { Version = self.Version, Saved = os.time(), Values = {} }
	for _, element in ipairs(self.Registry) do
		local name = configNameOf(element)
		if name and element.Value ~= nil and element.SetValue then
			data.Values[name] = encodeValue(element.Value)
			if element.Kind == "color" then
				data.Values[name .. "__alpha"] = element.Transparency or 0
			end
		end
	end
	return data
end

function Lib:ApplyConfig(data)
	if type(data) ~= "table" then return false, "invalid config" end
	local values = data.Values or data
	for id, raw in pairs(values) do
		if string.sub(tostring(id), -7) ~= "__alpha" then
			local element = self.Options[id] or self.Toggles[id]
			if element and element.SetValue then
				local value = decodeValue(raw)
				pcall(function()
					if element.Kind == "color" then
						element:SetValue(value)
						local alpha = values[id .. "__alpha"]
						if alpha then
							element:SetTransparency(alpha)
						end
					else
						element:SetValue(value)
					end
				end)
			end
		end
	end
	return true
end

function Lib:_ConfigFolder()
	return string.format("%s/configs", self.Folder or "Lucent")
end

function Lib:_WriteFile(path, contents)
	if hasFileApi() then
		ensureFolder(self.Folder or "Lucent")
		ensureFolder(self:_ConfigFolder())
		local ok = pcall(writefile, path, contents)
		return ok
	end
	return false
end

function Lib:SaveConfig(name)
	name = tostring(name or ""):gsub("[^%w%-_ ]", "")
	if name == "" then name = "default" end
	local data = self:SerializeConfig()
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if not ok then return false, encoded end
	local path = string.format("%s/%s.json", self:_ConfigFolder(), name)
	local written = self:_WriteFile(path, encoded)
	if not written then
		self.MemoryConfigs = self.MemoryConfigs or {}
		self.MemoryConfigs[name] = encoded
	end
	return true, name
end

function Lib:LoadConfig(name)
	name = tostring(name or "")
	local path = string.format("%s/%s.json", self:_ConfigFolder(), name)
	local raw
	if hasFileApi() and isfile and isfile(path) then
		local ok, contents = pcall(readfile, path)
		if ok then raw = contents end
	end
	if not raw and self.MemoryConfigs then
		raw = self.MemoryConfigs[name]
	end
	if not raw then return false, "config not found" end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok then return false, data end
	return self:ApplyConfig(data)
end

function Lib:ListConfigs()
	local names = {}
	local seen = {}
	if hasFileApi() and isfolder and type(listfiles) == "function" then
		local folder = self:_ConfigFolder()
		if isfolder(folder) then
			local ok, files = pcall(listfiles, folder)
			if ok then
				for _, file in ipairs(files) do
					local name = string.match(file, "([^/\\]+)%.json$")
					if name and not seen[name] then
						seen[name] = true
						table.insert(names, name)
					end
				end
			end
		end
	end
	if self.MemoryConfigs then
		for name in pairs(self.MemoryConfigs) do
			if not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

function Lib:DeleteConfig(name)
	local path = string.format("%s/%s.json", self:_ConfigFolder(), name)
	if hasFileApi() and isfile and isfile(path) then
		if type(delfile) == "function" then
			pcall(delfile, path)
		end
	end
	if self.MemoryConfigs then
		self.MemoryConfigs[name] = nil
	end
	return true
end

function Lib:SetAutoload(name)
	name = tostring(name or "")
	local path = string.format("%s/autoload.txt", self.Folder or "Lucent")
	if not self:_WriteFile(path, name) then
		self.MemoryAutoload = name
	end
	return true
end

function Lib:GetAutoload()
	local path = string.format("%s/autoload.txt", self.Folder or "Lucent")
	if hasFileApi() and isfile and isfile(path) then
		local ok, contents = pcall(readfile, path)
		if ok then return contents end
	end
	return self.MemoryAutoload or ""
end

function Lib:LoadAutoload()
	local name = self:GetAutoload()
	if name and name ~= "" then
		return self:LoadConfig(name)
	end
	return false
end

function Lib:ResetAll()
	for _, element in ipairs(self.Registry) do
		if element._Default ~= nil then
			pcall(function()
				element:SetValue(element._Default, true)
			end)
		end
	end
end

--------------------------------------------------------------------------------
-- Settings tab
--------------------------------------------------------------------------------

function Lib:BuildSettingsTab()
	if self._SettingsTab then
		return self._SettingsTab
	end
	local win = self.Window
	if not win then return nil end

	local tab = win:AddTab("Settings", "settings-2")
	self._SettingsTab = tab

	local appearance = tab:AddLeftSection("Appearance", { Icon = "palette", Description = "Tune the glass until it feels right." })
	local presetNames = {}
	for name in pairs(self.Presets) do
		table.insert(presetNames, name)
	end
	table.sort(presetNames)

	appearance:AddDropdown("__accentPreset", {
		Text = "Accent preset",
		Values = presetNames,
		Default = "Lavender",
		Callback = function(value)
			self:SetAccent(self.Presets[value] or Theme.Accent)
		end,
	})
	appearance:AddColorPicker("__accentCustom", {
		Text = "Custom accent",
		Default = Theme.Accent,
		Callback = function(color)
			self:SetAccent(color)
		end,
	})
	appearance:AddSlider("__transparency", {
		Text = "Panel transparency",
		Min = 0.05, Max = 0.6, Default = Theme.Transparency, Rounding = 2,
		Callback = function(value)
			self:SetTransparency(value)
		end,
	})
	appearance:AddSlider("__radius", {
		Text = "Corner radius",
		Min = 0, Max = 24, Default = Theme.Radius, Rounding = 0,
		Callback = function(value)
			self:SetRadius(value)
		end,
	})
	appearance:AddSlider("__blur", {
		Text = "Backdrop blur",
		Min = 0, Max = 32, Default = Theme.Blur, Rounding = 0,
		Callback = function(value)
			self:SetBlur(value)
		end,
	})

	local interface = tab:AddRightSection("Interface", { Icon = "sliders-horizontal" })
	interface:AddToggle("__animations", {
		Text = "Animations",
		Default = Theme.Animate,
		Callback = function(state)
			self:SetAnimation(state, Theme.AnimationSpeed)
		end,
	})
	interface:AddSlider("__animationSpeed", {
		Text = "Animation speed",
		Min = 0.5, Max = 2, Default = 1, Rounding = 1,
		Callback = function(value)
			self:SetAnimation(Theme.Animate, value)
		end,
	})
	interface:AddToggle("__lockWindow", {
		Text = "Lock window",
		Default = false,
		Callback = function(state)
			win:SetLocked(state)
		end,
	})
	interface:AddButton({
		Text = "Reset all options",
		Icon = "rotate-ccw",
		Func = function()
			self:Dialog({
				Title = "Reset everything?",
				Text = "All options will return to their defaults.",
				ConfirmText = "Reset",
				OnConfirm = function()
					self:ResetAll()
					self:Notify({ Title = "Reset", Text = "Options restored to defaults.", Type = "success" })
				end,
			})
		end,
	})

	local notices = tab:AddLeftSection("Notifications", { Icon = "bell" })
	notices:AddToggle("__muteToasts", {
		Text = "Mute notifications",
		Default = false,
		Callback = function(state)
			self:SetNotificationsEnabled(not state)
		end,
	})
	notices:AddButtonRow({
		{
			Text = "Test toast",
			Func = function()
				self:Notify({ Title = "Test", Text = "Liquid glass, served cold.", Type = "info" })
			end,
		},
		{
			Text = "Dialog",
			Func = function()
				self:Dialog({
					Title = "Liquid glass",
					Text = "Dialogs share the same glass surface, easing, and spacing as the rest of the library.",
					OnConfirm = function()
						self:Notify({ Text = "Confirmed.", Type = "success" })
					end,
				})
			end,
		},
	})
	notices:AddButton({
		Text = "Prompt for text",
		Icon = "keyboard",
		Func = function()
			self:Prompt({ Title = "Rename profile", Text = "Pick a display name.", Default = "Lucent" }, function(value)
				self:Notify({ Title = "Saved", Text = "Hello, " .. tostring(value), Type = "success" })
			end)
		end,
	})

	local configs = tab:AddRightSection("Configs", { Icon = "database" })
	local configName = configs:AddInput("__configName", {
		Text = "Config name",
		Placeholder = "default",
	})
	local configList = configs:AddDropdown("__configList", {
		Text = "Saved configs",
		Values = { "default" },
		Default = "default",
		Searchable = false,
	})
	configs:AddButtonRow({
		{
			Text = "Save",
			Func = function()
				local name = configName:GetValue()
				if name == "" then name = "default" end
				local ok = self:SaveConfig(name)
				configList:SetValues(self:ListConfigs())
				self:Notify({
					Title = ok and "Saved" or "Could not save",
					Text = name,
					Type = ok and "success" or "error",
				})
			end,
		},
		{
			Text = "Load",
			Func = function()
				local name = configList:GetValue() or "default"
				local ok = self:LoadConfig(name)
				self:Notify({
					Title = ok and "Loaded" or "Not found",
					Text = name,
					Type = ok and "success" or "warn",
				})
			end,
		},
		{
			Text = "Delete",
			Func = function()
				local name = configList:GetValue() or "default"
				self:DeleteConfig(name)
				configList:SetValues(self:ListConfigs())
				self:Notify({ Title = "Deleted", Text = name, Type = "info" })
			end,
		},
	})
	local autoloadToggle = configs:AddToggle("__autoload", {
		Text = "Autoload on start",
		Default = false,
		Callback = function(state)
			if state then
				self:SetAutoload(configList:GetValue() or "default")
			else
				self:SetAutoload("")
			end
		end,
	})

	local about = tab:AddLeftSection("About", { Icon = "info" })
	about:AddParagraph(
		self.Name .. " UI",
		string.format("Version %s · liquid glass interface kit.\nWindows, tabs, sections, toggles, sliders, dropdowns, inputs, colour pickers, keybinds, notifications, dialogs and configs — all in one file.", self.Version)
	)
	about:AddLabel("RightShift toggles the interface. Drag the header to move, drag the corner to resize.")

	configList:SetValues(self:ListConfigs())

	return tab
end

--------------------------------------------------------------------------------
-- Watermark and keybind list
--------------------------------------------------------------------------------

function Lib:CreateWatermark(options)
	options = options or {}
	local win = self.Window
	if not win then return nil end
	local layer = win:_Layer("Watermark", 760)
	local chip = new("Frame", {
		Name = "Watermark",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		Size = UDim2.new(0, 0, 0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = layer,
	})
	corner(chip, 10)
	stroke(chip, 0.82, 1)
	padding(chip, 0, 12, 0, 10)
	list(chip, 8, true)

	local dot = new("Frame", {
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = chip,
	})
	corner(dot, 3)

	local title = new("TextLabel", {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 11,
		TextColor3 = Theme.Text,
		Text = tostring(options.Title or win.Title),
		Parent = chip,
	})
	local fps = new("TextLabel", {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 10,
		TextColor3 = Theme.Muted,
		Text = "60 fps",
		Parent = chip,
	})

	local frames = 0
	local elapsed = 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		frames = frames + 1
		elapsed = elapsed + dt
		if elapsed >= 0.5 then
			fps.Text = string.format("%d fps", math.floor(frames / elapsed + 0.5))
			frames = 0
			elapsed = 0
		end
	end)

	local object = {
		Frame = chip,
		SetVisible = function(_, state)
			chip.Visible = state ~= false
		end,
		SetTitle = function(_, text)
			title.Text = tostring(text or "")
		end,
		Destroy = function()
			if connection then
				connection:Disconnect()
			end
			chip:Destroy()
		end,
	}
	self.Watermark = object
	return object
end

function Lib:CreateKeybindList()
	local win = self.Window
	if not win then return nil end
	local layer = win:_Layer("KeybindList", 755)
	local panel = new("Frame", {
		Name = "KeybindList",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = layer,
	})
	corner(panel, 10)
	stroke(panel, 0.82, 1)
	padding(panel, 10, 10, 10, 10)
	list(panel, 5)

	local heading = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Muted,
		Text = "KEYBINDS",
		Parent = panel,
	})

	local rows = {}
	local function refresh()
		for _, row in ipairs(rows) do
			row:Destroy()
		end
		rows = {}
		for _, element in ipairs(self.Registry) do
			if element.Kind == "keybind" then
				local row = new("Frame", {
					Size = UDim2.new(1, 0, 0, 18),
					BackgroundTransparency = 1,
					Parent = panel,
				})
				table.insert(rows, row)
				new("TextLabel", {
					Size = UDim2.new(1, -50, 1, 0),
					BackgroundTransparency = 1,
					Font = Theme.Font,
					TextSize = 10,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextColor3 = Theme.SubText,
					Text = element.Name,
					Parent = row,
				})
				local keyValue = element.Value
				local keyText = type(keyValue) == "string" and keyValue or tostring(keyValue and keyValue.Name or keyValue)
				new("TextLabel", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(46, 16),
					BackgroundColor3 = Theme.SurfaceAlt,
					BackgroundTransparency = 0.5,
					Font = Theme.FontBold,
					TextSize = 9,
					TextColor3 = Theme.Text,
					Text = keyText,
					Parent = row,
				})
			end
		end
	end
	refresh()

	local object = {
		Frame = panel,
		Refresh = refresh,
		SetVisible = function(_, state)
			panel.Visible = state ~= false
		end,
		Destroy = function()
			panel:Destroy()
		end,
	}
	self.KeybindList = object
	return object
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------

function Lib:Unload()
	if self.Watermark and self.Watermark.Destroy then
		pcall(self.Watermark.Destroy)
	end
	if self.KeybindList and self.KeybindList.Destroy then
		pcall(self.KeybindList.Destroy)
	end
	if self.Window then
		self.Window:Destroy()
	end
	self.Window = nil
end

function Lib:SetToggleKey(key)
	if not self.Window then return end
	self.Window.ToggleKey = key or Enum.KeyCode.RightShift
end

return Lib

