# Lucent UI

A self-contained liquid-glass interface library for Roblox. One file, no dependencies, built for script hubs, admin panels, settings menus and tool windows.

Translucent charcoal panes over a softly blurred backdrop, hairline rim light, restrained accent gradients, generous spacing, and 200 ms eased motion. Everything is configurable at runtime: colour, transparency, corner radius, blur strength and animation speed.

> **Original work.** The library was written from scratch. A separate public UI library was used only as a study of how reusable components can be organised; no code was copied. The reference screenshot informed the visual language (charcoal glass, soft blur, thin borders), not the layout.

---

## Files

| File | Purpose |
| --- | --- |
| `UILibrary.lua` | The whole library. Load it with `loadstring` or `require`. |
| `Demo.lua` | A focused example: one window, four tabs, example settings. |
| `README.md` | This document. |

---

## Install

**Executor / hosted script**

```lua
local UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/AnamolDev/LucentUI/main/UILibrary.lua"))()
```

**Studio / Rojo**

```lua
local UI = require(script.Parent.UILibrary)
```

The library creates its `ScreenGui` in `gethui()` when available, otherwise `PlayerGui`. It does not require file access, HTTP access, or any executor-specific function to run — those features degrade gracefully (see [Icons](#icons) and [Configs](#configs)).

---

## Quick start

```lua
local UI = loadstring(game:HttpGet(".../UILibrary.lua"))()

local Window = UI:CreateWindow({
    Title = "My Hub",
    Subtitle = "Settings",
})

local Tab = Window:AddTab("General", "home")
local Section = Tab:AddLeftSection("Appearance", {
    Icon = "palette",
    Description = "Example settings.",
})

Section:AddToggle("Blur", {
    Text = "Glass blur",
    Default = true,
    Callback = function(state) print("blur", state) end,
})

Section:AddSlider("Radius", {
    Text = "Corner radius",
    Min = 0, Max = 24, Default = 14,
    Callback = function(value) UI:SetRadius(value) end,
})

Section:AddButton({
    Text = "Say hello",
    Icon = "bell",
    Func = function()
        UI:Notify({ Title = "Hello", Text = "It works.", Type = "success" })
    end,
})

UI:Notify({ Text = "Loaded", Type = "info" })
```

Press `RightShift` to hide/show the window. Drag the header to move it, drag the bottom-right grip to resize.

---

## Window

### `UI:CreateWindow(options)`

Every field is optional.

| Option | Type | Default | Notes |
| --- | --- | --- | --- |
| `Title` | string | `"Lucent"` | Header title |
| `Subtitle` | string | `"Settings"` | Header subtitle |
| `Icon` | string | `"hexagon"` | Icon name (see Icons) |
| `Folder` | string | `"Lucent"` | Folder used for config files |
| `Size` | `UDim2` | auto | Auto-sizes to the viewport when omitted |
| `ToggleKey` | `Enum.KeyCode` | `RightShift` | Hides/shows the interface |

### Window methods

```lua
Window:AddTab(name, icon)          -- returns a Tab
Window:SelectTab(tabOrName)
Window:SetTitle(text)
Window:SetSubtitle(text)
Window:SetMinimized(true)          -- or Window:ToggleMinimize()
Window:SetVisible(false)           -- or Window:ToggleVisible()
Window:IsVisible()
Window:SetLocked(true)             -- stops header dragging
Window:SetTransparency(0.2)
Window:ToggleSearch()              -- opens the live search panel
Window:GetActiveTab()
Window:Destroy()
```

When the window is hidden a small glass bubble appears in the top-left; tapping it brings the interface back. A `BlurEffect` is added to `Lighting` while the window is visible and removed on hide/destroy.

---

## Tabs and sub-tabs

```lua
local Tab = Window:AddTab("Visuals", "eye")
local Left  = Tab:AddLeftSection("World", { Icon = "globe" })
local Right = Tab:AddRightSection("Players", { Icon = "users" })

-- Sub-tabs become pill buttons in the content header.
local Aim = Tab:AddSubTab("Aim")
local Esp = Tab:AddSubTab("ESP")
Aim:AddLeftSection("Aim settings")
```

`AddGroupbox`, `AddLeftGroupbox` and `AddRightGroupbox` are aliases for `AddSection`, `AddLeftSection` and `AddRightSection`.

Sections are collapsible by default (`Collapsible = false` to disable) and accept `Name`, `Icon`, `Description`, `Side` (`"left"` / `"right"`).

```lua
Section:SetTitle("New title")
Section:SetVisible(false)
Section:SetCollapsed(true)
```

On narrow windows the two columns stack automatically.

---

## Elements

Every element takes an optional `Id` as its first argument. Ids are used for `UI.Flags`, configs, and `UI.Toggles` / `UI.Options`. Pass `nil` for a throwaway control. Ids beginning with `__` are never written to configs.

```lua
Section:AddToggle("Id", options)
```

Options shared by most elements: `Text` (label), `Description` (small second line), `Keywords` (extra search terms), `Callback`, `IgnoreConfig`, `IgnoreSearch`.

### Toggle / checkbox

```lua
Section:AddToggle("StreamerMode", {
    Text = "Streamer mode",
    Description = "Hide names in screenshots.",
    Default = true,
    Callback = function(state) end,
})
Section:AddCheckbox("ConfirmBeforeApply", { Text = "Ask before applying" })
```

Methods: `SetValue(v, silent)`, `GetValue()`, `OnChanged(fn)`, `Highlight()`.
`UI.Toggles.Id.Value` and `UI.Flags.Id` both mirror the state.

### Button / button row

```lua
Section:AddButton({
    Text = "Apply",
    Icon = "check",
    Description = "Optional second line",
    Func = function() end,
})
Section:AddButton({
    Text = "Delete everything",
    DoubleClick = true,          -- requires two clicks within 450 ms
    Func = function() end,
})
Section:AddButton({
    Text = "Locked feature",
    Disabled = true,
    DisabledText = "Coming soon", -- shows a toast on click
})
Section:AddButtonRow({
    { Text = "Save", Func = save },
    { Text = "Load", Func = load },
})
```

Methods: `SetText(text)`, `SetDisabled(state, reason)`, `Fire()`.

### Slider

```lua
Section:AddSlider("Fov", {
    Text = "Field of view",
    Min = 10, Max = 500, Default = 120,
    Step = 5,                 -- optional snapping
    Rounding = 0,             -- decimal places
    Prefix = "", Suffix = "px",
    Display = function(value) return value .. "px" end, -- optional formatter
    Callback = function(value) end,
})
```

Methods: `SetValue(v, silent)`, `GetValue()`, `SetMin(n)`, `SetMax(n)`, `SetText(s)`.

### Range

```lua
Section:AddRange("Distance", {
    Text = "Distance band",
    Min = 0, Max = 1000, Default = { 50, 400 },
    Suffix = "m",
    Callback = function(range)
        print(range[1], range[2])
    end,
})
```

The value is an array `{ low, high }`. Dragging picks the nearer knob.

### Dropdown

```lua
Section:AddDropdown("Mode", {
    Text = "Mode",
    Values = { "Default", "Performance", "Quality" },
    Default = "Default",      -- value or 1-based index
    Callback = function(value) end,
})

Section:AddDropdown("Filters", {
    Text = "Filters",
    Values = { "A", "B", "C", "D" },
    Multi = true,
    Default = { "A", "C" },
    Searchable = true,        -- added automatically for long lists
})
```

Single-select values are strings. Multi-select values are arrays. Methods: `SetValue(v)`, `GetValue()`, `GetActive()`, `SetValues(list)`, `SetText(s)`.

### Text field / text area

```lua
Section:AddInput("Name", {
    Text = "Display name",
    Placeholder = "Type here...",
    Default = "Operator",
    MaxLength = 24,
    Numeric = false,
    Live = false,             -- true fires the callback on every keystroke
    Callback = function(text) end,
})

Section:AddTextArea("Notes", {
    Text = "Notes",
    Height = 80,
    Placeholder = "Write something...",
    Callback = function(text) end,
})
```

Methods: `SetValue(text)`, `GetValue()`, `SetText(label)`.

### Segmented control

```lua
Section:AddSegmented("Quality", {
    Text = "Quality",
    Values = { "Low", "Mid", "High" },
    Default = "Mid",
    Callback = function(value) end,
})
```

### Colour picker

```lua
Section:AddColorPicker("Accent", {
    Text = "Accent",
    Default = Color3.fromRGB(162, 155, 254),
    Transparency = 0,
    Callback = function(color, transparency) end,
})
```

The popup contains a saturation/value field, hue bar, alpha bar, hex input with copy button, and preset chips.
Methods: `SetValue(color)`, `GetValue()`, `SetTransparency(a)`, `GetTransparency()`.

### Keybind

```lua
Section:AddKeybind("MenuKey", {
    Text = "Menu key",
    Default = "F",            -- string or Enum.KeyCode
    Mode = "Toggle",          -- Toggle | Hold | Always
    Callback = function(key, state) end,
})
```

Click the key chip to listen for a new key. Right-click the chip to cycle mode. Methods: `SetValue(key)`, `GetValue()`, `SetMode(mode)`, `GetMode()`, `GetState()`.

### Display elements

```lua
Section:AddLabel("Plain text that wraps when long.")
Section:AddParagraph("Title", "Body copy for explanations.")
Section:AddDivider("Section break")
Section:AddBlank(8)
Section:AddCallout("Heads up", "warn", "Optional body")
    -- types: info | success | warn | error
Section:AddImage({ Image = "rbxassetid://123456", Height = 90 })
Section:AddProgress("Progress", { Text = "Download", Default = 25 })  -- :SetValue(60)
Section:AddStat("Kills", { Text = "Kills", Default = "0" })           -- :SetValue("12", color)
local log = Section:AddLog({ Text = "Activity", Height = 120 })
log:Log("Started", "good")   -- info | good | warn | bad
log:Clear()
```

### Dependency box

```lua
local Box = Section:AddDependencyBox()
Box:AddSlider("Thickness", { Text = "Outline", Min = 1, Max = 5, Default = 2 })
Box:SetupDependencies({ { UI.Toggles.ShowOutline, true } })
```

The box shows while every dependency matches. Each dependency is `{ element, expectedValue }`.

---

## Notifications

```lua
UI:Notify({
    Title = "Saved",
    Text = "Your settings were written.",
    Type = "success",        -- info | success | warn | error
    Duration = 4,            -- seconds; 0 keeps it open
    OnClick = function() end,
})
UI:Notify("Short form works too")
UI:SetNotificationsEnabled(false)   -- errors still appear
```

Toasts stack in the top-right, show a draining progress bar, and can be dismissed individually.

## Dialogs

```lua
UI:Dialog({
    Title = "Apply settings?",
    Text = "This changes the current profile.",
    ConfirmText = "Apply",
    CancelText = "Cancel",
    OnConfirm = function() end,
    OnCancel = function() end,
    Dismissable = true,
})
```

Custom buttons:

```lua
UI:Dialog({
    Title = "Pick one",
    Text = "Three-way choice.",
    Buttons = {
        { Text = "Later" },
        { Text = "Keep", Primary = true, Callback = keep },
        { Text = "Reset", Callback = reset },
    },
})
```

Text prompt:

```lua
UI:Prompt({ Title = "Rename", Default = "Lucent", Confirm = "Save" }, function(text)
    print(text)
end)
```

---

## Theming

```lua
UI:SetAccent(Color3.fromRGB(162, 155, 254))
UI:SetTransparency(0.2)      -- window transparency, 0.05 – 0.85
UI:SetRadius(16)             -- corner radius in pixels
UI:SetBlur(24)               -- backdrop blur strength, 0 – 32
UI:SetAnimation(true, 1.2)   -- enabled, speed multiplier
UI:SetTheme({ Accent = Color3.fromRGB(255, 118, 168) })
```

`UI.Theme` is a live table. Common keys:

| Key | Meaning |
| --- | --- |
| `Window`, `Surface`, `SurfaceAlt`, `Raised` | charcoal surface ramp |
| `Text`, `SubText`, `Muted` | type colours |
| `Accent`, `AccentAlt`, `OnAccent` | accent pair and text on accent |
| `Transparency`, `SurfaceTransparency`, `StrokeTransparency` | glass levels |
| `Radius`, `RadiusSmall`, `RadiusPill` | corner radii |
| `Animate`, `AnimationSpeed`, `AnimationTime` | motion |
| `Font`, `FontMedium`, `FontBold` | `Enum.Font` values |
| `Blur`, `BlurEnabled` | backdrop |

Accent presets: `UI.Presets` — `Lavender`, `Sky`, `Mint`, `Peach`, `Rose`, `Amber`, `Coral`, `Mono`.

A ready-made settings tab (appearance, notifications, configs, about) is available:

```lua
UI:BuildSettingsTab()
```

---

## Icons

Icons are named. By default the library tries to download a Lucide-compatible pack (the URL is in `UI.IconPackUrl`). If the download is unavailable — for example in Studio — each icon falls back to a styled initial, so the UI still renders correctly.

```lua
UI:SetIcon("crown", "rbxassetid://1234567890")   -- register your own
UI:HasIcon("crown")
UI:LoadIcons("https://example.com/Icons.lua")    -- load another pack
UI:RefreshIcons()
```

Any `rbxassetid://` or `rbxasset://` string works, as does a table with `Image`, `ImageRectSize` and `ImageRectOffset` for spritesheets.

---

## Configs

Configs serialise every element with an `Id` (unless `IgnoreConfig` or an id starting with `__`) into JSON. When the executor exposes `writefile`/`readfile`, they live in `<Folder>/configs/*.json`; otherwise they are kept in memory for the session.

```lua
UI:SaveConfig("pvp")        -- returns ok, name
UI:LoadConfig("pvp")
UI:DeleteConfig("pvp")
UI:ListConfigs()            -- array of names

UI:SetAutoload("pvp")       -- empty string clears
UI:GetAutoload()
UI:LoadAutoload()

local data = UI:SerializeConfig()
UI:ApplyConfig(data)
UI:ResetAll()
```

`Color3` values and key codes are encoded into portable JSON. Configs do not include chat or server state — only the controls registered by your script.

---

## Reading values

```lua
UI.Toggles.StreamerMode.Value      -- boolean
UI.Options.Fov.Value               -- number
UI.Options.Filters.Value           -- array (multi dropdown)
UI.Flags.StreamerMode              -- boolean, same value

UI.Options.Fov:SetValue(90)
UI.Options.Fov:SetValue(90, true)  -- silent: no callback
UI.Options.Fov:OnChanged(function(value) end)
```

---

## Watermark and keybind list

```lua
local mark = UI:CreateWatermark({ Title = "My Hub" })
mark:SetVisible(false)
mark:SetTitle("New title")

local keys = UI:CreateKeybindList()
keys:Refresh()
keys:SetVisible(false)
```

---

## Lifecycle

```lua
UI:SetToggleKey(Enum.KeyCode.Insert)
UI:Unload()      -- destroys the interface, blur and widgets
```

---

## Design notes

- **Surfaces.** The window is `Window` at `Transparency`, sections are `Surface` at `SurfaceTransparency`, rows sit one step lighter. Rim light is a 1 px `UIStroke` at `StrokeTransparency`, plus a diagonal sheen gradient.
- **Motion.** Tweens use `Quint` easing at 0.22 s by default. Set `Theme.Animate = false` or `UI:SetAnimation(false)` to make everything instant.
- **Layout.** Two columns inside one scrolling body, 10 px gutters, 16 px page padding, sections auto-size. Below ~430 px of content width the columns stack.
- **Popups.** Dropdowns and colour pickers render on a window-level popup layer, so they never clip inside a scrolling section.
- **Touch.** Dragging, resizing, sliders, the colour field and key capture all accept touch input.

---

## Compatibility

- Needs `loadstring` only if you load the file from a string. `require` works too.
- Optional: `gethui` (safer GUI parent), `writefile` / `readfile` / `isfile` / `isfolder` / `makefolder` / `listfiles` / `delfile` (configs), `setclipboard` (copy hex), `game:HttpGet` (icon pack).
- No `HttpService` requests are made by the library itself; config encoding uses `HttpService:JSONEncode`, which is available in Studio.

---

## License

MIT. Use it, fork it, ship it.
