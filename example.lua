print("[Ubun-LuaU] starting showcase...")

local UbunLuaU

local ok, err = xpcall(function()
-- Ubun-LuaU showcase. Flag = first string argument of an element ("AutoFarm"); it saves the value in configs and reads it back through UbunLuaU.Flags / UbunLuaU.Options. The flag is optional. beta picks the beta or stable build.
local beta = false -- keep this false unless you want to use the beta.

if beta then
    UbunLuaU = loadstring(game:HttpGet("https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/beta/src/library.lua"))()
else
    UbunLuaU = loadstring(game:HttpGet("https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/src/library.lua"))()
end

-- UbunLuaU:CreateWindow(config) -> Window. Creates the window. Every field is optional.
-- Title, SubTitle: header text. Size: UDim2 or Vector2. Theme, Font, FontWeight, Accent: the look.
-- Transparent, Transparency (0-0.9): see-through. TextScale (0.8-1.4), Roundness (0-2).
-- ToggleKey: shows/hides the window. Folder: where configs are saved. PlayerInfo: player card.
-- NotificationPosition: "Top" or "Bottom". UnloadOnClose: closing removes the UI. AnimationSpeed: speed multiplier.
local Window = UbunLuaU:CreateWindow({
	Title = "Ubun-LuaU",
	SubTitle = "showcase",
	Size = UDim2.fromOffset(620, 460),
	Theme = "Ubuntu Dark",
	Font = "Ubuntu",
	Transparent = false,
	Transparency = 0.25,
	TextScale = 1,
	Roundness = 1,
	PlayerInfo = true,
	NotificationPosition = "Top",
	ToggleKey = Enum.KeyCode.RightControl,
	UnloadOnClose = true,
	AnimationSpeed = 0.75,
	Folder = "Ubun-LuaU-Example",

	-- More options (uncomment to use):
	-- Icon = 118685771787843,            -- logo in the title bar and Open UI pill
	-- SearchIcon = "Search",             -- title bar search button image
	-- MenuIcon = "Menu",                 -- title bar menu button image
	-- Position = UDim2.fromScale(0.5, 0.5),
	-- MinSize = Vector2.new(440, 290),   -- smallest size when resizing
	-- TabWidth = 188,                    -- sidebar width
	-- Scale = 1,                         -- starting interface size
	-- AutoScale = true,                  -- false = don't adapt to the screen size
	-- Resizable = true,
	-- Draggable = true,
	-- Shadow = true,
	-- Search = true,                     -- false = no search
	-- CornerRadius = 12,
	-- ControlStyle = "macOS",            -- or "Ubuntu"
	-- RightToLeft = false,               -- Inverted is another name for it
	-- Animations = true,
	-- Accent = Color3.fromRGB(233, 84, 32),
	-- FontWeight = "Medium",
	-- ToggleButton = "Auto",             -- "Always" / "Never"
	-- ToggleButtonText = "Open UI",
	-- HideButtonText = "Hide UI",
	-- ToggleButtonPosition = UDim2.new(0.5, 0, 0, 10),
})

--[==[ ICONS
Every Icon / Image option accepts:
  118685771787843 or "118685771787843"   asset id
  "rbxassetid://118685771787843"         content url
  "folder/icon.png"                      file in the executor's workspace (needs getcustomasset)
  "Search", "Menu", "Close", "Minus", "Maximize", "Restore"   built in (needs getcustomasset + writefile)
Tab icons are tinted with the text colour, so use white images.
]==]

-- Window:AddTab({ Title, Icon }) -> Tab. Adds a sidebar page. Tabs and sections share all the Add... functions.
-- This one sits outside any tab section.
local Home = Window:AddTab({ Title = "Home", Icon = "Menu" })

-- AddGUI(opts) -> Greeting. Avatar card with a greeting by time and special day.
-- opts: Name, Greeting, Description, AvatarSize, UserId.
Home:AddGUI()
-- AddDivider(). Adds a separator line.
Home:AddDivider()

-- UbunLuaU:SetCustomCursor(enabled) -> boolean. Turns the custom cursor on or off; true means it worked.
if UbunLuaU.SetCustomCursor and UbunLuaU:SetCustomCursor(true) then
	-- AddToggle(flag, opts) -> Toggle. On/off switch.
	-- opts: Title, Description, Default, Callback(on), Style = "Checkbox".
	Home:AddToggle("CustomCursor", {
		Title = "Custom cursor",
		Description = "Replaces the mouse cursor while it is over the window",
		Default = true,
		Callback = function(on)
			UbunLuaU:SetCustomCursor(on)
		end,
	})
end

-- AddParagraph({ Title, Content }) -> Paragraph. Text block; supports rich text tags like <b>.
Home:AddParagraph({
	Title = "Welcome to Ubun-LuaU",
	Content = "The round buttons at the top right minimize the window into the Open UI pill, "
		.. "maximize it (double-clicking the title bar does the same) and close it. "
		.. "Drag a maximized window to shrink it back, or drag it to the top edge to maximize it. "
		.. "Drag any edge or corner to resize the window. "
		.. "<b>Right Ctrl</b> shows or hides the window.",
})

-- AddButton(opts) -> Button. opts: Title, Description, Tooltip, Callback(), Style = "Primary" or "Danger",
-- SubButtons (list of { Title, Description, Callback }), Expanded (start open).
Home:AddButton({
	Title = "Say hello",
	Description = "Sends a notification with buttons",
	Tooltip = "Hover over any element, or long-press it on mobile, to see its tooltip",
	Callback = function()
		-- UbunLuaU:Notify(config or string) -> notification. Popup message.
		-- Title, Content, SubContent, Duration (seconds, 0 = stays), Type = "Info" / "Success" / "Warning" / "Error",
		-- Buttons = { { Title, Style, Callback } }. notification:Close() removes it.
		UbunLuaU:Notify({
			Title = "Hello!",
			Content = "Swipe me left or right to dismiss. Hovering pauses the timer.",
			Duration = 8,
			Buttons = {
				{ Title = "Nice", Callback = function() print("nice") end },
				{ Title = "Dismiss" },
			},
		})
	end,
})

Home:AddButton({
	Title = "Primary action",
	Style = "Primary",
	Callback = function()
		print("primary pressed")
	end,
})

local teleports = Home:AddButton({
	Title = "Teleports",
	Description = "A button with sub-buttons. Click it to expand.",
	SubButtons = {
		{ Title = "Spawn", Callback = function() print("-> spawn") end },
		{ Title = "Shop", Description = "safe zone", Callback = function() print("-> shop") end },
	},
})
-- Button:AddSubButton({ Title, Description, Callback }) -> SubButton. Adds an entry under an expandable button.
teleports:AddSubButton({ Title = "Boss arena", Callback = function() print("-> boss") end })

-- AddButtonGroup({ Buttons = { { Title, Style, Callback } }, Height }) -> group. Buttons side by side; group.Buttons holds them.
Home:AddButtonGroup({
	Buttons = {
		{ Title = "Rejoin", Callback = function() print("rejoin") end },
		{ Title = "Copy ID", Callback = function() print(game.PlaceId) end },
		{ Title = "Execute", Style = "Primary", Callback = function() print("run") end },
	},
})

-- AddSegmented(flag, { Title, Values, Default, Callback(value) }) -> Segmented. Pick one from a row.
Home:AddSegmented("AimMode", {
	Title = "Aim mode",
	Values = { "Legit", "Blatant", "Off" },
	Default = "Legit",
	Callback = function(mode)
		print("mode", mode)
	end,
})

-- AddProgress({ Title, Description, Default, Max, Suffix }) -> Progress. Read-only bar.
local loading = Home:AddProgress({ Title = "Farm progress", Description = "Display only", Default = 35 })

Home:AddDivider()
-- AddLabel(text, { Color, Center }) -> Label. Plain or rich text. Label:SetText(text) changes it.
local status = Home:AddLabel("Status: <b>idle</b>")

-- Window:CreateTabSection(name, { Opened, Collapsible }) -> TabSection. Collapsible group of tabs in the sidebar.
-- Both options default to true. TabSection has AddTab, AddSettingsTab, SelectTab(tab or number),
-- Open, Close, Toggle, SetOpened(bool) and SetTitle(text). It is optional.
local Elements = Window:CreateTabSection("Elements", { Opened = true })

local Controls = Elements:AddTab({ Title = "Controls" })

-- Tab:AddSection(title, opts) -> Section. Groups elements.
-- opts: Description, Opened (false = starts closed), Collapsible, Boxed (false = separate cards).
local toggles = Controls:AddSection("Toggles", { Description = "Sections are boxed lists, like Ubuntu's Settings app." })
local autoFarm = toggles:AddToggle("AutoFarm", {
	Title = "Auto farm",
	Description = "Tap it, or drag the knob left and right",
	Default = false,
	Callback = function(on)
		-- Label:SetText(text). Changes the label.
		status:SetText("Status: <b>" .. (on and "farming" or "idle") .. "</b>")
		-- Progress:SetValue(value, silent). Moves the bar. silent = true skips callbacks.
		loading:SetValue(on and 100 or 35)
	end,
})
-- Toggle:AddSubOptions() -> container. Elements added to it show only while the toggle is on.
local farmOptions = autoFarm:AddSubOptions()
-- AddSlider(flag, opts) -> Slider. Drag to pick a number.
-- opts: Title, Description, Min, Max, Default, Increment, Suffix, Finished (fire only on release), Callback(value).
farmOptions:AddSlider("FarmRange", { Title = "Range", Min = 10, Max = 200, Default = 60, Suffix = " studs" })
farmOptions:AddToggle("FarmBosses", { Title = "Include bosses", Description = "Only shows while auto farm is on" })
toggles:AddToggle("AutoSell", { Title = "Auto sell", Style = "Checkbox", Default = true })
-- element:Lock(reason). Blocks input and shows the reason. Works on any element.
toggles:AddToggle("Premium", { Title = "Premium feature" }):Lock("Premium only")

local numbers = Controls:AddSection("Numbers")
numbers:AddSlider("WalkSpeed", {
	Title = "Walk speed",
	Min = 16,
	Max = 200,
	Default = 16,
	Increment = 1,
	Suffix = " studs",
	Callback = function(value)
		print("speed", value)
	end,
})
numbers:AddSlider("FOV", {
	Title = "Field of view",
	Description = "Only fires when you let go",
	Min = 70,
	Max = 120,
	Default = 70,
	Finished = true,
	Callback = function(value)
		print("fov", value)
	end,
})
-- AddStepper(flag, opts) -> Stepper. Number with - and + buttons.
-- opts: Title, Description, Min, Max, Step, Default, Suffix, Callback(value).
numbers:AddStepper("Clones", {
	Title = "Clones",
	Description = "Tap or hold - / +",
	Min = 0,
	Max = 20,
	Step = 1,
	Default = 2,
	Callback = function(value)
		print("clones", value)
	end,
})

local inputs = Controls:AddSection("Inputs", { Opened = false })
-- AddInput(flag, opts) -> Input. Text box.
-- opts: Title, Description, Placeholder, Default, MaxLength, Numeric, Min, Max,
-- Finished (fire when done typing), Clearable (X button), ClearOnFocus, Callback(text).
inputs:AddInput("Message", { Title = "Message", Placeholder = "type something", MaxLength = 32, Callback = print })
inputs:AddInput("Amount", { Title = "Amount", Description = "1 to 100", Numeric = true, Min = 1, Max = 100, Finished = true, Default = "10", Callback = print })

local Selection = Elements:AddTab({ Title = "Selection" })

-- AddDropdown(flag, opts) -> Dropdown. List to pick from.
-- opts: Title, Description, Values, Default, Multi, AllowNull, Placeholder, Search, CloseOnSelect, Callback(value).
-- With Multi, value is a table like { Zombie = true }.
local weapon = Selection:AddDropdown("Weapon", {
	Title = "Weapon",
	Values = { "Sword", "Bow", "Staff" },
	Default = "Sword",
	Callback = function(value)
		print("weapon", value)
	end,
})

Selection:AddDropdown("Targets", {
	Title = "Targets",
	Description = "Multi-select with search, Select all and Clear",
	Values = { "Zombie", "Skeleton", "Spider", "Slime", "Golem", "Wraith", "Dragon", "Bandit", "Knight" },
	Multi = true,
	Default = { "Zombie", "Slime" },
	Callback = function(selected)
		local names = {}
		for name in selected do
			table.insert(names, name)
		end
		print("targets", table.concat(names, ", "))
	end,
})

-- AddPlayerDropdown(flag, opts) -> Dropdown. Players in the server, kept up to date.
-- opts: Title, Description, Multi, IncludeLocal, Avatars, Callback(name).
Selection:AddPlayerDropdown("Victim", {
	Title = "Player",
	Description = "Lists the server's players and stays up to date",
	Callback = function(name)
		print("player", name)
	end,
})

Selection:AddButton({
	Title = "Refresh weapons",
	Callback = function()
		-- Dropdown:SetValues(list). Replaces all the choices.
		weapon:SetValues({ "Sword", "Bow", "Staff", "Spear", "Axe" })
	end,
})

-- AddKeybind(flag, opts) -> Keybind. Key the player can rebind.
-- opts: Title, Default (string or KeyCode), Mode = "Toggle" / "Hold" / "Always", Callback(active), ChangedCallback(key).
Selection:AddKeybind("FlyKey", {
	Title = "Fly",
	Default = "F",
	Mode = "Toggle",
	Callback = function(active)
		print("fly", active)
	end,
	ChangedCallback = function(newKey)
		print("fly key is now", newKey)
	end,
})
Selection:AddKeybind("SprintKey", { Title = "Sprint (hold)", Default = Enum.KeyCode.LeftShift, Mode = "Hold" })

-- AddColorPicker(flag, opts) -> ColorPicker.
-- opts: Title, Description, Default (Color3), Transparency (adds the alpha slider), Swatches,
-- Rainbow, RainbowSpeed, Callback(color, transparency).
Selection:AddColorPicker("EspColor", {
	Title = "ESP colour",
	Description = "Presets, recent colours, copy / paste and rainbow are inside",
	Default = Color3.fromRGB(255, 80, 120),
	Transparency = 0,
	Callback = function(color, transparency)
		print("esp", color, transparency)
	end,
})

local More = Elements:AddTab({ Title = "More" })

-- AddTeamDropdown(flag, opts) -> Dropdown. Server teams with their colours. opts: Title, Description, Callback(team).
More:AddTeamDropdown("Team", {
	Title = "Team",
	Description = "Lists the server's teams with their colours",
	Callback = function(team)
		print("team", team)
	end,
})

-- AddRadio(flag, { Title, Values, Default, Callback(value) }) -> Radio. Pick one from a list.
More:AddRadio("Quality", {
	Title = "Quality",
	Values = { "Low", "Medium", "High" },
	Default = "Medium",
	Callback = function(value)
		print("quality", value)
	end,
})

-- AddViewport(opts) -> Viewport. 3D preview. opts: Title, Description, Height, Object (default is your character),
-- Spin, Pitch, Zoom, FieldOfView.
More:AddViewport({
	Title = "Your character",
	Description = "Drag to turn it",
	Height = 200,
})

-- AddImage({ Title, Image, Height, ScaleType }) -> Picture. Image is an asset id or url.
More:AddImage({
	Title = "Image",
	Image = 118685771787843,
	Height = 90,
})

-- AddCode({ Title, Code }) -> Code. Code block with a copy button.
More:AddCode({
	Title = "Loader",
	Code = 'loadstring(game:HttpGet("https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/src/library.lua"))()',
})

local Extras = Window:AddTab({ Title = "Extras" })

Extras:AddButton({
	Title = "Notifications",
	SubButtons = {
		{ Title = "Info", Callback = function()
			UbunLuaU:Notify({ Title = "Info", Content = "Uses the accent colour.", Duration = 4 })
		end },
		{ Title = "Success", Callback = function()
			UbunLuaU:Notify({ Title = "Saved", Content = "Everything went fine.", Type = "Success", Duration = 4 })
		end },
		{ Title = "Warning", Callback = function()
			UbunLuaU:Notify({ Title = "Careful", Content = "Something looks off.", Type = "Warning", Duration = 4 })
		end },
		{ Title = "Error (stays until closed)", Callback = function()
			UbunLuaU:Notify({ Title = "Failed", Content = "Close me with the X.", Type = "Error", Duration = 0 })
		end },
	},
})

Extras:AddButton({
	Title = "Open dialog",
	Callback = function()
		-- Window:Dialog(config) -> dialog. Popup over the window.
		-- Title, Content, Buttons = { { Title, Style, Callback } }, Dismissible, OnDismiss. dialog:Close() closes it.
		Window:Dialog({
			Title = "Reset settings?",
			Content = "This turns auto farm off. Tap outside to cancel.",
			Buttons = {
				{ Title = "Cancel", Style = "Default" },
				{ Title = "Reset", Style = "Danger", Callback = function()
					-- element:SetValue(value, silent). Sets the value from code; silent = true skips callbacks.
					autoFarm:SetValue(false)
				end },
			},
		})
	end,
})

Extras:AddButton({
	-- Window:Minimize(state), Window:Maximize(state, instant): no state = switch.
	-- Window:SetControlStyle("macOS" or "Ubuntu"): title bar buttons. Window:SetSidebarCollapsed(bool).
	-- Window:SetScale(0.3-2): interface size. UbunLuaU:SetRightToLeft(bool): mirrors the UI.
	-- UbunLuaU:SetTransparent(bool). UbunLuaU:SetFont(name, weight). UbunLuaU:SetRoundness(0-2).
	-- UbunLuaU:SetColor(key, Color3 or nil): overrides one theme colour. UbunLuaU:ResetColors(): removes overrides.
	-- UbunLuaU:SetTheme(name).
	Title = "Window",
	SubButtons = {
		{ Title = "Minimize", Callback = function() Window:Minimize() end },
		{ Title = "Buttons: macOS", Callback = function() Window:SetControlStyle("macOS") end },
		{ Title = "Buttons: Ubuntu", Callback = function() Window:SetControlStyle("Ubuntu") end },
		{ Title = "Invert UI on / off", Callback = function() UbunLuaU:SetRightToLeft(not UbunLuaU.RightToLeft) end },
		{ Title = "Maximize / restore", Callback = function() Window:Maximize() end },
		{ Title = "Collapse sidebar", Callback = function() Window:SetSidebarCollapsed(not Window.SidebarCollapsed) end },
		{ Title = "Scale 80%", Callback = function() Window:SetScale(0.8) end },
		{ Title = "Scale 100%", Callback = function() Window:SetScale(1) end },
		{ Title = "Transparent on / off", Callback = function() UbunLuaU:SetTransparent(not UbunLuaU.Transparent) end },
		{ Title = "Font: Gotham", Callback = function() UbunLuaU:SetFont("Gotham") end },
		{ Title = "Font: Ubuntu Bold", Callback = function() UbunLuaU:SetFont("Ubuntu", "Bold") end },
		{ Title = "Font: Ubuntu Regular", Callback = function() UbunLuaU:SetFont("Ubuntu", "Regular") end },
		{ Title = "Rounder corners", Callback = function() UbunLuaU:SetRoundness(1.6) end },
		{ Title = "Custom background", Callback = function() UbunLuaU:SetColor("Background", Color3.fromRGB(18, 22, 34)) end },
		{ Title = "Reset colours", Callback = function() UbunLuaU:ResetColors() end },
		{ Title = "Theme: Ubuntu Light", Callback = function() UbunLuaU:SetTheme("Ubuntu Light") end },
		{ Title = "Theme: Ubuntu Dark", Callback = function() UbunLuaU:SetTheme("Ubuntu Dark") end },
	},
})

-- element:OnChanged(callback). Runs callback(value) on every change.
-- UbunLuaU.Flags[flag] is the value; UbunLuaU.Options[flag] is the element.
autoFarm:OnChanged(function(on)
	print("AutoFarm flag:", UbunLuaU.Flags.AutoFarm, "option value:", UbunLuaU.Options.AutoFarm.Value, on)
end)

do
	local Advanced = Window:AddTab({ Title = "Advanced" })

	local live = Advanced:AddSection("Live updates")
	local note = live:AddParagraph({ Title = "Paragraph", Content = "Press a button below to change me." })
	local code = live:AddCode({ Title = "Code", Code = "print('hello')" })
	local meter = live:AddProgress({ Title = "Meter", Default = 20 })
	local level = live:AddSlider("Level", { Title = "Level", Min = 0, Max = 100, Default = 50 })
	local counter = live:AddStepper("Counter", { Title = "Counter", Min = 0, Max = 10, Default = 0 })
	local target = live:AddButton({ Title = "Target", Callback = function() print("target pressed") end })

	live:AddButtonGroup({
		Buttons = {
			{ Title = "Update", Callback = function()
				-- Paragraph:SetContent(text). Changes the body text.
				note:SetContent("Updated at " .. os.date("%X"))
				-- Code:SetCode(text). Changes the code.
				code:SetCode("print('updated')")
				-- Progress:SetMax(number). Changes the full amount.
				meter:SetMax(200)
				meter:SetValue(150)
				-- Slider:SetMin(number) and Slider:SetMax(number). Change the limits.
				level:SetMin(10)
				level:SetMax(500)
				-- Stepper:Increment(direction) -> boolean. 1 = up, -1 = down; true if the value changed.
				counter:Increment(1)
			end },
			{ Title = "Rename", Callback = function()
				-- element:SetTitle(text), SetDesc(text), SetTooltip(text), SetCallback(fn). Work on any element.
				target:SetTitle("Renamed")
				target:SetDesc("New description")
				target:SetTooltip("New tooltip")
				target:SetCallback(function() print("new callback") end)
			end },
			{ Title = "Hide / show", Callback = function()
				-- element:SetVisible(bool). Shows or hides it.
				target:SetVisible(not target.Frame.Visible)
			end },
		},
	})
	live:AddButtonGroup({
		Buttons = {
			-- element:Lock(reason) locks, element:Unlock() unlocks.
			{ Title = "Lock", Callback = function() level:Lock("Locked from code") end },
			{ Title = "Unlock", Callback = function() level:Unlock() end },
			-- Button:Fire(). Presses the button from code.
			{ Title = "Fire target", Callback = function() target:Fire() end },
		},
	})

	local lists = Advanced:AddSection("Lists and keys")
	local items = lists:AddDropdown("Items", { Title = "Items", Values = { "Apple", "Banana" }, Multi = true })
	local bind = lists:AddKeybind("MenuKey", { Title = "Test key", Default = "G", Mode = "Toggle" })
	-- Keybind:OnClick(fn) runs fn when the key is used. Keybind:GetState() -> boolean, whether it is active.
	bind:OnClick(function() print("key state", bind:GetState()) end)
	local tint = lists:AddColorPicker("Tint", { Title = "Tint", Default = Color3.fromRGB(233, 84, 32) })

	lists:AddButtonGroup({
		Buttons = {
			-- Dropdown:AddValue(v), RemoveValue(v), GetActiveValues() -> list of picked values.
			{ Title = "Add item", Callback = function() items:AddValue("Cherry") end },
			{ Title = "Remove item", Callback = function() items:RemoveValue("Cherry") end },
			{ Title = "Print picked", Callback = function() print(table.concat(items:GetActiveValues(), ", ")) end },
		},
	})
	lists:AddButtonGroup({
		Buttons = {
			-- Keybind:SetMode(mode). ColorPicker:SetRainbow(bool). UbunLuaU:SetAccent(Color3): main colour.
			{ Title = "Hold mode", Callback = function() bind:SetMode("Hold") end },
			{ Title = "Rainbow", Callback = function() tint:SetRainbow(not tint.Rainbow) end },
			{ Title = "Use as accent", Callback = function() UbunLuaU:SetAccent(tint.Value) end },
		},
	})

	local media = Advanced:AddSection("Media")
	local greeting = media:AddGUI()
	local viewport = media:AddViewport({ Title = "Preview", Height = 160 })
	local picture = media:AddImage({ Image = 118685771787843, Height = 60 })
	media:AddButton({
		Title = "Change media",
		Callback = function()
			-- Greeting:SetName(name). Viewport:SetSpin(speed), SetZoom(zoom), Refresh() reloads the model.
			-- Picture:SetHeight(pixels).
			greeting:SetName("friend")
			viewport:SetSpin(1)
			viewport:SetZoom(1.5)
			viewport:Refresh()
			picture:SetHeight(120)
		end,
	})

	local configs = Advanced:AddSection("Configs")
	-- UbunLuaU:SetFolder(name). Folder for configs and themes.
	UbunLuaU:SetFolder("Ubun-LuaU-Example")
	local function report(success, message)
		UbunLuaU:Notify({ Title = "Config", Content = success and "Done." or tostring(message), Type = success and "Success" or "Error", Duration = 4 })
	end
	configs:AddButtonGroup({
		Buttons = {
			-- SaveConfig(name), LoadConfig(name), DeleteConfig(name) -> success, errorMessage.
			{ Title = "Save", Callback = function() report(UbunLuaU:SaveConfig("example")) end },
			{ Title = "Load", Callback = function() report(UbunLuaU:LoadConfig("example")) end },
			{ Title = "Delete", Callback = function() report(UbunLuaU:DeleteConfig("example")) end },
		},
	})
	configs:AddButtonGroup({
		Buttons = {
			-- SetAutoload(name or nil): config loaded at start. GetAutoload() -> name. ListConfigs() -> names.
			-- GetSupport() -> { feature = boolean } for what the executor can do.
			{ Title = "Autoload", Callback = function() report(UbunLuaU:SetAutoload("example")) end },
			{ Title = "List", Callback = function() print(table.concat(UbunLuaU:ListConfigs(), ", "), UbunLuaU:GetAutoload()) end },
			{ Title = "Support", Callback = function()
				for name, supported in UbunLuaU:GetSupport() do
					print(name, supported)
				end
			end },
		},
	})

	local appearance = Advanced:AddSection("Appearance and window")
	-- UbunLuaU:AddTheme(name, colours): new theme; missing colours come from the base theme.
	-- UbunLuaU:AddFont(name, Enum.Font / asset id / path) -> boolean: registers a font.
	UbunLuaU:AddTheme("Midnight", { Accent = Color3.fromRGB(90, 130, 255), Background = Color3.fromRGB(18, 20, 30) })
	UbunLuaU:AddFont("Pixel", Enum.Font.Arcade)
	-- OnThemeChanged(fn), OnFontChanged(fn), OnUnload(fn): run fn when that happens.
	UbunLuaU:OnThemeChanged(function() print("theme changed", UbunLuaU.ThemeName) end)
	UbunLuaU:OnFontChanged(function() print("font changed", UbunLuaU.FontName) end)
	UbunLuaU:OnUnload(function() print("unloaded") end)

	appearance:AddButtonGroup({
		Buttons = {
			{ Title = "Midnight", Callback = function() UbunLuaU:SetTheme("Midnight") end },
			{ Title = "Pixel font", Callback = function() UbunLuaU:SetFont("Pixel") end },
			-- UbunLuaU:SetFontWeight(weight). Changes only the font weight.
			{ Title = "Bold", Callback = function() UbunLuaU:SetFontWeight("Bold") end },
		},
	})
	appearance:AddButtonGroup({
		Buttons = {
			-- SetTextScale(0.8-1.4): text size. SetTransparency(0-0.9): how see-through.
			-- SetAnimations(bool): animations on or off.
			{ Title = "Big text", Callback = function() UbunLuaU:SetTextScale(1.2) end },
			{ Title = "More clear", Callback = function() UbunLuaU:SetTransparent(true) UbunLuaU:SetTransparency(0.5) end },
			{ Title = "Animations", Callback = function() UbunLuaU:SetAnimations(not UbunLuaU.Animations) end },
		},
	})
	appearance:AddButtonGroup({
		Buttons = {
			-- SetNotificationPosition("Top" or "Bottom").
			-- Window:SetSearchOpen(bool): search bar. Window:SelectTab(tab): switches page.
			{ Title = "Notify bottom", Callback = function() UbunLuaU:SetNotificationPosition("Bottom") end },
			{ Title = "Search", Callback = function() Window:SetSearchOpen(not Window.SearchOpen) end },
			{ Title = "Home tab", Callback = function() Window:SelectTab(Home) end },
		},
	})
	appearance:AddButtonGroup({
		Buttons = {
			-- Window:SetTitle(text), SetSubTitle(text), SetSize(Vector2 or UDim2), SetToggleKey(KeyCode).
			{ Title = "Retitle", Callback = function() Window:SetTitle("My Hub") Window:SetSubTitle("v1.0") end },
			{ Title = "Resize", Callback = function() Window:SetSize(Vector2.new(560, 400)) end },
			{ Title = "Use F4", Callback = function() Window:SetToggleKey(Enum.KeyCode.F4) end },
		},
	})
	appearance:AddButton({
		Title = "Unload UI",
		Style = "Danger",
		Callback = function()
			Window:Dialog({
				Title = "Unload?",
				Content = "This removes the whole UI.",
				Buttons = {
					{ Title = "Cancel" },
					-- UbunLuaU:Destroy(). Removes the whole UI.
					{ Title = "Unload", Style = "Danger", Callback = function() UbunLuaU:Destroy() end },
				},
			})
		end,
	})
end

do
	-- cconsole: styled logs in the Roblox developer console (F9).
	local cconsole = UbunLuaU.cconsole

	-- cconsole.error / warn / print / info / success(title, description, font, weight)
	-- Expandable log. Everything is optional.
	cconsole.error("Failed to load config", "config.json was not found.")
	cconsole.warn("Slow response", "The request took 4.2 seconds.", Enum.Font.Gotham)
	cconsole.print("Loaded", "All modules started.\nNo problems found.", "Code", 700)
	cconsole.info("Version", "You are on version 1.0.", "SourceSans", "SemiBold")
	cconsole.success("Saved", "Your settings were saved.")

	-- cconsole.serror / swarn / sprint / sinfo / ssuccess(title, font, weight). One-line log.
	cconsole.serror("Connection lost")
	cconsole.swarn("Low memory", Enum.Font.Gotham, Enum.FontWeight.Bold)
	cconsole.sprint("Ready")
	cconsole.ssuccess("All tests passed")

	for index = 1, 3 do
		cconsole.sinfo(`Message {index}`)
	end

	-- cconsole.custom(isSimple, title, description, font, weight, entries, hasCopy, color, icon,
	--                 copyText, copyLabel, open, onClick)
	-- isSimple: one line. entries: strings or { text, color, icon, copy, onclick }.
	-- hasCopy: copy button. icon: a name from cconsole.enum.icons. open: starts expanded.
	cconsole.custom(false, "Custom dropdown", "This is the description.", "Gotham", "Bold", {
		"A plain line",
		{ text = "A green line", color = Color3.fromRGB(90, 225, 190), icon = "circle-check" },
		{ text = "Copy the link", copy = "https://example.com", icon = "chain-link" },
		{ text = "Click me", onclick = function() cconsole.sinfo("Clicked") end, icon = "flag" },
	}, true, Color3.fromRGB(205, 165, 255), "star", nil, "Copy all", true)

	cconsole.custom(true, "Custom simple row (click to copy)", nil, nil, nil, nil, true, Color3.fromRGB(90, 225, 190), "circle-check")

	local entries = {}
	for name, icon in cconsole.enum.icons do
		table.insert(entries, { text = name, icon = icon })
	end
	table.sort(entries, function(a, b)
		return a.text < b.text
	end)
	cconsole.custom(false, "All icons", nil, nil, nil, entries, false, nil, cconsole.enum.icons.passed)

	cconsole.print("<b>Bold</b> and <i>italic</i>", '<font color="#00BFA5">Colored</font> description, <u>underlined</u>.')

	Extras:AddButton({
		Title = "Open console",
		Description = "Shows the cconsole demo logs",
		-- cconsole.open(). Opens the developer console.
		Callback = cconsole.open,
	})

	local prints = Extras:AddSection("Console prints", { Description = "Each button logs one line" })

	local function addPrint(title, callback)
		prints:AddButton({
			Title = title,
			Callback = function()
				callback()
				cconsole.open()
			end,
		})
	end

	addPrint("Print", function() cconsole.print("Print", "This is a print.") end)
	addPrint("Info", function() cconsole.info("Info", "This is an info message.") end)
	addPrint("Success", function() cconsole.success("Success", "This is a success message.") end)
	addPrint("Warn", function() cconsole.warn("Warn", "This is a warning.") end)
	addPrint("Error", function() cconsole.error("Error", "This is an error.") end)
	addPrint("Simple print", function() cconsole.sprint("Simple print") end)
	addPrint("Simple info", function() cconsole.sinfo("Simple info") end)
	addPrint("Simple success", function() cconsole.ssuccess("Simple success") end)
	addPrint("Simple warn", function() cconsole.swarn("Simple warn") end)
	addPrint("Simple error", function() cconsole.serror("Simple error") end)

	local custom = Extras:AddSection("Custom print", { Description = "Make your own" })
	local customTitle = custom:AddInput("PrintTitle", { Title = "Title", Placeholder = "My message" })
	local customText = custom:AddInput("PrintText", { Title = "Description", Placeholder = "optional" })

	local iconNames = {}
	for name in cconsole.enum.icons do
		table.insert(iconNames, name)
	end
	table.sort(iconNames)

	local customIcon = custom:AddDropdown("PrintIcon", { Title = "Icon", Values = iconNames, Default = "info" })
	local customColor = custom:AddColorPicker("PrintColor", { Title = "Colour", Default = Color3.fromRGB(80, 170, 255) })

	custom:AddButton({
		Title = "Send",
		Style = "Primary",
		Callback = function()
			local title = customTitle.Value ~= "" and customTitle.Value or "My message"
			local text = customText.Value
			cconsole.custom(text == "", title, text, nil, nil, nil, true, customColor.Value, cconsole.enum.icons[customIcon.Value], nil, "Copy", true)
			cconsole.open()
		end,
	})
end

do
	local Tests = Window:AddTab({ Title = "Tests" })

	Tests:AddButton({
		Title = "Erroring button",
		Description = "Press me to test the callback error report",
		Callback = function()
			error("test error from button")
		end,
	})

	Tests:AddToggle("ErrorToggle", {
		Title = "Erroring toggle",
		Description = "Errors every time you flip it",
		Callback = function(on)
			error("test error from toggle: " .. tostring(on))
		end,
	})

	Tests:AddToggle("EmptyDependency", {
		Title = "Empty dependency",
		Description = "Turn off and on to show or hide its empty options",
		Default = true,
	}):AddSubOptions()

	Tests:AddSection("Empty section")

	Window:AddTab({ Title = "Empty" })
end

do
	local Demo = Window:AddTab({ Title = "Icons & text", Icon = 118685771787843 })

	local icons = Demo:AddSection("Tab icons", { Description = "Tab:SetIcon(icon) changes it at any time" })
	icons:AddButtonGroup({
		Buttons = {
			{ Title = "Search", Callback = function() Demo:SetIcon("Search") end },
			{ Title = "Close", Callback = function() Demo:SetIcon("Close") end },
			{ Title = "Asset id", Callback = function() Demo:SetIcon(90812069520281) end },
		},
	})
	icons:AddInput("CustomIcon", {
		Title = "Your own icon",
		Placeholder = "asset id or file path",
		Finished = true,
		Callback = function(text)
			if text ~= "" then
				Demo:SetIcon(text)
			end
		end,
	})

	-- Blank (empty or only spaces) text is hidden, not removed. Set text to show it.
	local blank = Demo:AddSection("Blank text")
	local hiddenParagraph = blank:AddParagraph({ Title = "   ", Content = "" })
	local hiddenLabel = blank:AddLabel("   ")
	local toggle = blank:AddToggle("BlankDesc", { Title = "Toggle", Description = "   " })
	blank:AddButtonGroup({
		Buttons = {
			{ Title = "Fill in", Style = "Primary", Callback = function()
				hiddenParagraph:SetTitle("Hello")
				hiddenParagraph:SetContent("I was here all along.")
				hiddenLabel:SetText("So was this label.")
				toggle:SetDesc("And this description.")
			end },
			{ Title = "Blank again", Callback = function()
				hiddenParagraph:SetTitle("")
				hiddenParagraph:SetContent("")
				hiddenLabel:SetText("")
				toggle:SetDesc("")
			end },
		},
	})

	local extra = Demo:AddSection("Extra options")
	-- Any element: Tooltip, Flag, Save = false (leave out of configs).
	extra:AddSlider("Precise", { Title = "Decimals", Min = 0, Max = 1, Step = 0.05, Rounding = 2, Default = 0.5, Tooltip = "Step + Rounding", Save = false })
	extra:AddProgress({ Title = "Coins", Min = 0, Max = 500, Default = 120, Suffix = " coins", Rounding = 0, Save = true, Flag = "Coins" })
	-- Dropdown: MaxHeight, Width, Search, CloseOnSelect, AllowNull, Placeholder,
	-- OptionText(value), OptionImage(value), OptionColor(value), OptionFont(value).
	extra:AddDropdown("Rarity", {
		Title = "Custom rows",
		Values = { "Common", "Rare", "Epic" },
		AllowNull = true,
		Placeholder = "None",
		Width = 180,
		MaxHeight = 160,
		OptionText = function(value) return value .. " item" end,
		OptionColor = function(value)
			return ({ Common = Color3.fromRGB(170, 170, 170), Rare = Color3.fromRGB(80, 170, 255), Epic = Color3.fromRGB(190, 110, 255) })[value]
		end,
	})
	extra:AddDropdown("Pictures", {
		Title = "Rows with icons",
		Values = { "Search", "Menu", "Close" },
		OptionImage = function(value) return value end,
		OptionFont = function() return Font.fromEnum(Enum.Font.Arcade) end,
	})
	extra:AddInput("Wide", { Title = "Input options", Width = 220, ClearOnFocus = true, Clearable = false })
	-- Greeting(name, date) returns the title and the line under it.
	extra:AddGUI({
		Name = "friend",
		AvatarSize = 56,
		UserId = 1,
		Greeting = function(name, date)
			return "Hey " .. name, "It is " .. date.hour .. ":00"
		end,
	})
	extra:AddViewport({ Title = "Viewport options", Height = 140, Yaw = 45, Pitch = 15, Spin = 0, Zoom = 1.2, FieldOfView = 50 })
	extra:AddImage({ Image = "Search", Height = 60, ScaleType = "Fit" })
	extra:AddNotificationPosition({ Title = "Where notifications appear", Default = "Top" })
	extra:AddButtonGroup({
		Height = 40,
		Buttons = {
			{ Title = "Anonymous", Callback = function() UbunLuaU:SetAnonymous(true) end },
			{ Title = "Show name", Callback = function() UbunLuaU:SetAnonymous(false) end },
		},
	})

	-- Notifications and dialogs: SetTitle / SetContent update them while open.
	extra:AddButton({
		Title = "Live notification",
		Callback = function()
			local note = UbunLuaU:Notify({
				Title = "Working...",
				SubContent = "SubContent is the small third line",
				Duration = 0,
				Buttons = { { Title = "Keep open", KeepOpen = true, Callback = function() print("still here") end } },
			})
			task.delay(2, function()
				note:SetTitle("Done"):SetContent("This line was blank before.")
			end)
		end,
	})
end

-- Window:AddSettingsTab({ Title, Icon }). Ready-made settings page: look, configs, saved themes, about.
Window:AddSettingsTab()
-- UbunLuaU:LoadAutoload() -> success, errorMessage. Loads the autoload config, then the autoload theme.
-- Call it after every element is created.
UbunLuaU:LoadAutoload()

UbunLuaU:Notify({ Title = "Ubun-LuaU loaded", Content = "Press Right Ctrl or the minimize button to hide the window. Open UI at the top brings it back.", Duration = 5 })

end, function(e)
	local trace = debug.traceback(tostring(e), 2)
	if UbunLuaU and UbunLuaU.cconsole then
		UbunLuaU.cconsole.reportError(e, trace)
	end
	return trace
end)

if ok then
	print("[Ubun-LuaU] showcase loaded")
else
	warn("[Ubun-LuaU] failed to load:\n" .. tostring(err))
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Ubun-LuaU failed",
			Text = tostring(err):sub(1, 200),
			Duration = 30,
		})
	end)
end

--[[
MORE FUNCTIONS (not used above)

Window
  Window:Show() / Hide() / Toggle()        show, hide or switch the window
  Window:GetScale()                        current interface scale
  Window:CreateTabSection(name, opts)      group of sidebar tabs
  Window:ResetSettings()                   back to the starting look and behaviour
  Window:SetToggleButtonVisible(bool)      show or hide the Open UI button
  Window:Destroy()                         removes this window

Tabs and sections
  Tab:Select()                             opens the tab
  Tab:SetTitle(text)                       renames the tab
  Section:SetOpened(bool)                  opens or closes the section
  Section:SetTitle(text)                   renames the section
  Section:SetVisible(bool)                 shows or hides the section

Any element
  element:Destroy()                        removes it

Buttons
  Button:Expand() / Collapse()             opens or closes the sub-buttons
  Button:SetExpanded(bool, instant)        same, instant skips the animation
  SubButton:SetTitle(text)                 renames it
  SubButton:SetCallback(fn)                changes what it does
  SubButton:Fire()                         presses it
  SubButton:Destroy()                      removes it
  group:SetVisible(bool) / Destroy()       button group: show, hide or remove

Values
  Toggle:Toggle()                          flips the toggle
  Dropdown:Open() / Close() / SetOpen(bool)
  Dropdown:IsSelected(value)               true if picked
  Dropdown:SetValue(value, silent)         Multi takes a list or { name = true }
  ColorPicker:Open() / Close() / SetOpen(bool)
  ColorPicker:SetValue(color, transparency, silent)
  Keybind:SetValue(key, mode)              changes the key, and the mode if given
  Keybind:CycleMode()                      next mode
  Segmented:SetValues(list) / Radio:SetValues(list)

Display
  Greeting:Refresh(date)                   redraws it; date is an os.date("*t") table, optional
  Viewport:SetObject(instance)             shows another model; "Character" is you
  Picture:SetImage(image)                  changes the image

Themes and colours
  UbunLuaU:GetTheme()                      copy of the current colours
  UbunLuaU:SaveTheme(name)                 saves colours, font, roundness, see-through and sizes
  UbunLuaU:LoadTheme(name)                 applies a saved theme
  UbunLuaU:DeleteTheme(name)               deletes it
  UbunLuaU:ListThemes()                    names of saved themes
  UbunLuaU:SetThemeAutoload(name or nil)   theme loaded at start
  UbunLuaU:GetThemeAutoload()              its name
  UbunLuaU:LoadThemeAutoload()             loads it now

Configs
  UbunLuaU:Serialize()                     current flag values as a table
  UbunLuaU:SaveConfigAsync(name, fn)       fn(success, message)
  UbunLuaU:LoadConfigAsync(name, fn, perFrame)   loads over several frames
  UbunLuaU:ListConfigsAsync(fn)            fn(names)
  UbunLuaU:LoadAutoloadAsync(fn)           autoload without freezing

Console
  cconsole.setTitle(name)                  log header becomes "name Logs"
  cconsole.reportError(problem, trace)     logs an error once, with its traceback
  cconsole.destroy()                       stops the console styling
]]
