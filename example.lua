local BETA = false
local BASE = "https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/"
local SOURCE = BASE .. (BETA and "beta/src/library.lua" or "src/library.lua")

local UbunLuaU

local function notify(title, content, kind, duration)
	UbunLuaU:Notify({ Title = title, Content = content, Type = kind, Duration = duration or 4 })
end

local function printer(...)
	local prefix = table.pack(...)
	return function(...)
		print(table.unpack(prefix), ...)
	end
end


local function row(section, ...)
	local buttons = {}
	for _, pair in { ... } do
		table.insert(buttons, { Title = pair[1], Callback = pair[2] })
	end
	return section:AddButtonGroup({ Buttons = buttons })
end


local function buildHome(Window)
	local Home = Window:AddTab({ Title = "Home" })
	Home:AddGUI()

	Home:AddParagraph({
		Title = "Welcome to Ubun-LuaU",
		Content = "Drag the title bar to move, drag edges to resize, double-click to maximize. <b>Right Ctrl</b> shows or hides the window.",
	})

	local privacy = Home:AddSection("Privacy and cursor")
	privacy:AddToggle("Anonamize", {
		Title = "Anonymous mode",
		Description = "Shows you as \"Player\" with a placeholder picture",
		Callback = function(on)
			UbunLuaU:Anonamize(on)
		end,
	})
	if UbunLuaU:SetCustomCursor(true) then
		privacy:AddToggle("CustomCursor", {
			Title = "Custom cursor",
			Default = true,
			Callback = function(on)
				UbunLuaU:SetCustomCursor(on)
			end,
		})
	end

	local actions = Home:AddSection("Buttons")
	actions:AddButton({
		Title = "Say hello",
		Description = "A notification with buttons",
		Tooltip = "Every element can have a tooltip",
		Callback = function()
			UbunLuaU:Notify({
				Title = "Hello!",
				Content = "Swipe to dismiss. Hovering pauses the timer.",
				Duration = 8,
				Buttons = { { Title = "Nice", Callback = printer("nice") }, { Title = "Dismiss" } },
			})
		end,
	})
	actions:AddButton({ Title = "Primary action", Style = "Primary", Callback = printer("primary") })

	local teleports = actions:AddButton({
		Title = "Teleports",
		Description = "Click to expand sub-buttons",
		SubButtons = {
			{ Title = "Spawn", Callback = printer("-> spawn") },
			{ Title = "Shop", Description = "safe zone", Callback = printer("-> shop") },
		},
	})
	teleports:AddSubButton({ Title = "Boss arena", Callback = printer("-> boss") })

	actions:AddButton({
		Title = "Notification types",
		SubButtons = {
			{ Title = "Info", Callback = function() notify("Info", "Uses the accent colour.") end },
			{ Title = "Success", Callback = function() notify("Saved", "Everything went fine.", "Success") end },
			{ Title = "Warning", Callback = function() notify("Careful", "Something looks off.", "Warning") end },
			{ Title = "Error (stays)", Callback = function() notify("Failed", "Close me with the X.", "Error", 0) end },
		},
	})
	actions:AddButton({
		Title = "Open dialog",
		Callback = function()
			Window:Dialog({
				Title = "Are you sure?",
				Content = "Tap outside to cancel.",
				Buttons = {
					{ Title = "Cancel", Style = "Default" },
					{ Title = "Yes", Style = "Danger", Callback = printer("confirmed") },
				},
			})
		end,
	})
	row(actions, { "Rejoin", printer("rejoin") }, { "Place ID", printer(game.PlaceId) })

	return Home
end


local function buildElements(Window)
	local Elements = Window:AddTab({ Title = "Elements" })

	local toggles = Elements:AddSection("Toggles")
	local status = toggles:AddLabel("Status: <b>idle</b>")
	local progress
	local autoFarm = toggles:AddToggle("AutoFarm", {
		Title = "Auto farm",
		Description = "Tap or drag the knob",
		Callback = function(on)
			status:SetText("Status: <b>" .. (on and "farming" or "idle") .. "</b>")
			progress:SetValue(on and 100 or 35)
		end,
	})
	autoFarm:OnChanged(function()
		print("flag:", UbunLuaU.Flags.AutoFarm, "option:", UbunLuaU.Options.AutoFarm.Value)
	end)
	local farm = autoFarm:AddSubOptions()
	farm:AddSlider("FarmRange", { Title = "Range", Min = 10, Max = 200, Default = 60, Suffix = " studs" })
	farm:AddToggle("FarmBosses", { Title = "Include bosses" })
	toggles:AddToggle("AutoSell", { Title = "Auto sell", Style = "Checkbox", Default = true })
	toggles:AddToggle("Premium", { Title = "Premium feature" }):Lock("Premium only")
	progress = toggles:AddProgress({ Title = "Farm progress", Default = 35 })

	local numbers = Elements:AddSection("Numbers and text", { Opened = false })
	numbers:AddSlider("WalkSpeed", { Title = "Walk speed", Min = 16, Max = 200, Increment = 1, Suffix = " studs", Callback = printer("speed") })
	numbers:AddSlider("FOV", { Title = "Field of view", Description = "Fires on release", Min = 70, Max = 120, Finished = true, Callback = printer("fov") })
	numbers:AddStepper("Clones", { Title = "Clones", Min = 0, Max = 20, Default = 2, Callback = printer("clones") })
	numbers:AddDivider()
	numbers:AddInput("Message", { Title = "Message", Placeholder = "type something", MaxLength = 32, Callback = printer("message") })
	numbers:AddInput("Amount", { Title = "Amount", Numeric = true, Min = 1, Max = 100, Finished = true, Default = "10", Callback = printer("amount") })

	local choices = Elements:AddSection("Choices and keys", { Opened = false })
	choices:AddSegmented("AimMode", { Title = "Aim mode", Values = { "Legit", "Blatant", "Off" }, Callback = printer("mode") })
	choices:AddRadio("Quality", { Title = "Quality", Values = { "Low", "Medium", "High" }, Default = "Medium", Callback = printer("quality") })
	local weapon = choices:AddDropdown("Weapon", { Title = "Weapon", Values = { "Sword", "Bow", "Staff" }, Default = "Sword", Callback = printer("weapon") })
	choices:AddDropdown("Targets", {
		Title = "Targets",
		Description = "Multi-select with search",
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
	choices:AddPlayerDropdown("Victim", { Title = "Player", Callback = printer("player") })
	choices:AddTeamDropdown("Team", { Title = "Team", Callback = printer("team") })
	choices:AddKeybind("FlyKey", { Title = "Fly", Default = "F", Callback = printer("fly"), ChangedCallback = printer("fly key") })
	choices:AddKeybind("SprintKey", { Title = "Sprint (hold)", Default = Enum.KeyCode.LeftShift, Mode = "Hold" })
	choices:AddColorPicker("EspColor", { Title = "ESP colour", Default = Color3.fromRGB(255, 80, 120), Transparency = 0, Callback = printer("esp") })

	local media = Elements:AddSection("Media and code", { Opened = false })
	local greeting = media:AddGUI()
	local viewport = media:AddViewport({ Title = "Your character", Description = "Drag to turn it", Height = 180 })
	local picture = media:AddImage({ Title = "Image", Image = 118685771787843, Height = 70 })
	media:AddCode({ Title = "Loader", Code = `loadstring(game:HttpGet("{SOURCE}"))()` })
	row(media, { "Change media", function()
		greeting:SetName("friend")
		viewport:SetSpin(1)
		viewport:SetZoom(1.5)
		viewport:Refresh()
		picture:SetHeight(120)
	end })

	local live = Elements:AddSection("Live updates from code", { Opened = false })
	local note = live:AddParagraph({ Title = "Paragraph", Content = "Press Update to change me." })
	local code = live:AddCode({ Title = "Code", Code = "print('hello')" })
	local meter = live:AddProgress({ Title = "Meter", Default = 20 })
	local level = live:AddSlider("Level", { Title = "Level", Min = 0, Max = 100, Default = 50 })
	local counter = live:AddStepper("Counter", { Title = "Counter", Min = 0, Max = 10 })
	local target = live:AddButton({ Title = "Target", Callback = printer("target") })
	local items = live:AddDropdown("Items", { Title = "Items", Values = { "Apple", "Banana" }, Multi = true })
	local bind = live:AddKeybind("MenuKey", { Title = "Test key", Default = "G" })
	bind:OnClick(function()
		print("key state", bind:GetState())
	end)
	local tint = live:AddColorPicker("Tint", { Title = "Tint", Default = Color3.fromRGB(233, 84, 32) })

	row(live,
		{ "Update", function()
			note:SetContent("Updated at " .. os.date("%X"))
			code:SetCode("print('updated')")
			meter:SetMax(200)
			meter:SetValue(150)
			level:SetMin(10)
			level:SetMax(500)
			counter:Increment(1)
		end },
		{ "Rename", function()
			target:SetTitle("Renamed")
			target:SetDesc("New description")
			target:SetTooltip("New tooltip")
			target:SetCallback(printer("new callback"))
		end },
		{ "Hide / show", function() target:SetVisible(not target.Frame.Visible) end })
	row(live,
		{ "Lock", function() level:Lock("Locked from code") end },
		{ "Unlock", function() level:Unlock() end },
		{ "Fire target", function() target:Fire() end })
	row(live,
		{ "Add item", function() items:AddValue("Cherry") end },
		{ "Remove item", function() items:RemoveValue("Cherry") end },
		{ "Print picked", function() print(table.concat(items:GetActiveValues(), ", ")) end })
	row(live,
		{ "Hold mode", function() bind:SetMode("Hold") end },
		{ "Rainbow", function() tint:SetRainbow(not tint.Rainbow) end },
		{ "Use as accent", function() UbunLuaU:SetAccent(tint.Value) end },
		{ "More weapons", function() weapon:SetValues({ "Sword", "Bow", "Staff", "Spear", "Axe" }) end })
end


local function buildConsole(Window)
	local cconsole = UbunLuaU.cconsole
	local Console = Window:AddTab({ Title = "Console" })

	local demo = Console:AddSection("Demo logs")
	demo:AddButton({
		Title = "Send demo logs",
		Style = "Primary",
		Callback = function()
			cconsole.error("Failed to load config", "config.json was not found.")
			cconsole.warn("Slow response", "The request took 4.2 seconds.", Enum.Font.Gotham)
			cconsole.print("<b>Bold</b> and <i>italic</i>", '<font color="#00BFA5">Coloured</font>, <u>underlined</u>.', "Code", 700)
			cconsole.info("Version", "You are on version 1.0.", "SourceSans", "SemiBold")
			cconsole.success("Saved", "Your settings were saved.")
			cconsole.serror("Connection lost")
			cconsole.swarn("Low memory", Enum.Font.Gotham, Enum.FontWeight.Bold)
			cconsole.sprint("Ready")
			cconsole.ssuccess("All tests passed")
			cconsole.sinfo("Simple info")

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
			table.sort(entries, function(a, b) return a.text < b.text end)
			cconsole.custom(false, "All icons", nil, nil, nil, entries, false, nil, cconsole.enum.icons.passed)
			cconsole.open()
		end,
	})
	demo:AddButton({ Title = "Open console", Callback = cconsole.open })

	local custom = Console:AddSection("Make your own", { Opened = false })
	local title = custom:AddInput("PrintTitle", { Title = "Title", Placeholder = "My message" })
	local text = custom:AddInput("PrintText", { Title = "Description", Placeholder = "optional" })
	local iconNames = {}
	for name in cconsole.enum.icons do
		table.insert(iconNames, name)
	end
	table.sort(iconNames)
	local icon = custom:AddDropdown("PrintIcon", { Title = "Icon", Values = iconNames, Default = "info" })
	local color = custom:AddColorPicker("PrintColor", { Title = "Colour", Default = Color3.fromRGB(80, 170, 255) })
	custom:AddButton({
		Title = "Send",
		Style = "Primary",
		Callback = function()
			local heading = title.Value ~= "" and title.Value or "My message"
			cconsole.custom(text.Value == "", heading, text.Value, nil, nil, nil, true, color.Value, cconsole.enum.icons[icon.Value], nil, "Copy", true)
			cconsole.open()
		end,
	})

	local tests = Console:AddSection("Error tests", { Opened = false })
	tests:AddButton({ Title = "Erroring button", Callback = function() error("test error from button") end })
	tests:AddToggle("ErrorToggle", {
		Title = "Erroring toggle",
		Callback = function(on) error("test error from toggle: " .. tostring(on)) end,
	})
	tests:AddToggle("EmptyDependency", { Title = "Empty dependency", Default = true }):AddSubOptions()

	Console:AddSection("Empty section")
end


local function buildConfigs(Window, Home)

	local Configs = Window:AddSettingsTab({ Title = "Configs" })

	UbunLuaU:AddTheme("Midnight", { Accent = Color3.fromRGB(90, 130, 255), Background = Color3.fromRGB(18, 20, 30) })
	UbunLuaU:AddFont("Pixel", Enum.Font.Arcade)
	UbunLuaU:OnThemeChanged(function() print("theme", UbunLuaU.ThemeName) end)
	UbunLuaU:OnFontChanged(function() print("font", UbunLuaU.FontName) end)
	UbunLuaU:OnUnload(printer("unloaded"))

	local function report(success, message)
		notify("Config", success and "Done." or tostring(message), success and "Success" or "Error")
	end
	local files = Configs:AddSection("Config API from code", { Opened = false })
	row(files,
		{ "Save", function() report(UbunLuaU:SaveConfig("example")) end },
		{ "Load", function() report(UbunLuaU:LoadConfig("example")) end },
		{ "Delete", function() report(UbunLuaU:DeleteConfig("example")) end })
	row(files,
		{ "Autoload", function() report(UbunLuaU:SetAutoload("example")) end },
		{ "List", function() print(table.concat(UbunLuaU:ListConfigs(), ", "), UbunLuaU:GetAutoload()) end },
		{ "Support", function()
			for name, supported in UbunLuaU:GetSupport() do
				print(name, supported)
			end
		end })

	local look = Configs:AddSection("Appearance API from code", { Opened = false })
	row(look,
		{ "Midnight", function() UbunLuaU:SetTheme("Midnight") end },
		{ "Light", function() UbunLuaU:SetTheme("Ubuntu Light") end },
		{ "Dark", function() UbunLuaU:SetTheme("Ubuntu Dark") end })
	row(look,
		{ "Pixel font", function() UbunLuaU:SetFont("Pixel") end },
		{ "Bold", function() UbunLuaU:SetFontWeight("Bold") end },
		{ "Big text", function() UbunLuaU:SetTextScale(1.2) end })
	row(look,
		{ "Round", function() UbunLuaU:SetRoundness(1.6) end },
		{ "Navy", function() UbunLuaU:SetColor("Background", Color3.fromRGB(18, 22, 34)) end },
		{ "Reset colours", function() UbunLuaU:ResetColors() end })
	row(look,
		{ "See-through", function() UbunLuaU:SetTransparent(true) UbunLuaU:SetTransparency(0.5) end },
		{ "Animations", function() UbunLuaU:SetAnimations(not UbunLuaU.Animations) end },
		{ "Invert", function() UbunLuaU:SetRightToLeft(not UbunLuaU.RightToLeft) end })

	local window = Configs:AddSection("Window API from code", { Opened = false })
	row(window,
		{ "Minimize", function() Window:Minimize() end },
		{ "Maximize", function() Window:Maximize() end },
		{ "Sidebar", function() Window:SetSidebarCollapsed(not Window.SidebarCollapsed) end })
	row(window,
		{ "macOS", function() Window:SetControlStyle("macOS") end },
		{ "Ubuntu", function() Window:SetControlStyle("Ubuntu") end },
		{ "Notify bottom", function() UbunLuaU:SetNotificationPosition("Bottom") end })
	row(window,
		{ "Scale 80%", function() Window:SetScale(0.8) end },
		{ "Scale 100%", function() Window:SetScale(1) end },
		{ "Resize", function() Window:SetSize(Vector2.new(560, 400)) end })
	row(window,
		{ "Retitle", function() Window:SetTitle("My Hub") Window:SetSubTitle("v1.0") end },
		{ "Use F4", function() Window:SetToggleKey(Enum.KeyCode.F4) end },
		{ "Search", function() Window:SetSearchOpen(not Window.SearchOpen) end },
		{ "Home", function() Window:SelectTab(Home) end })
end


local ok, err = xpcall(function()
	UbunLuaU = loadstring(game:HttpGet(SOURCE))()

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
	})

	local Home = buildHome(Window)
	buildElements(Window)
	buildConsole(Window)
	buildConfigs(Window, Home)

	UbunLuaU:LoadAutoload()
	notify("Ubun-LuaU loaded", "Right Ctrl hides the window.")
end, function(problem)
	local trace = debug.traceback(tostring(problem), 2)
	if UbunLuaU and UbunLuaU.cconsole then
		UbunLuaU.cconsole.reportError(problem, trace)
	end
	return trace
end)

if not ok then
	warn("[Ubun-LuaU] failed to load:\n" .. tostring(err))
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Ubun-LuaU failed", Text = tostring(err):sub(1, 200), Duration = 30 })
	end)
end
