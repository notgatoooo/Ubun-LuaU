type Callback = (...any) -> ...any

type ThemeData = { [string]: Color3 | number }

type ElementOptions = {
	Title: string?,
	Description: string?,
	Desc: string?,
	Content: string?,
	Tooltip: string?,
	Flag: string?,
	Save: boolean?,
	Style: string?,
	Callback: Callback?,
	[string]: any,
}

type NotifyConfig = {
	Title: string?,
	Content: string?,
	SubContent: string?,
	Type: ("Info" | "Success" | "Warning" | "Error")?,
	Duration: number?,
	Buttons: { { Title: string?, Style: string?, Callback: Callback? } }?,
}

type WindowConfig = {
	Title: string?,
	SubTitle: string?,
	Size: (UDim2 | Vector2 | { number })?,
	Theme: string?,
	Font: (string | number | Font | EnumItem)?,
	Accent: Color3?,
	ToggleKey: (Enum.KeyCode | string)?,
	Folder: string?,
	[string]: any,
}

type ConfigCallback = (success: boolean, message: string?) -> ()

local beta = true

local CConsole = (function()
	local CoreGui = game:GetService("CoreGui")
	local RunService = game:GetService("RunService")
	local StarterGui = game:GetService("StarterGui")
	local TextService = game:GetService("TextService")

	local tinsert = table.insert
	local tremove = table.remove
	local tclear = table.clear
	local tconcat = table.concat
	local osclock = os.clock
	local tspawn = task.spawn
	local tdelay = task.delay
	local twait = task.wait
	local newObject = Instance.new
	local rgb255 = Color3.fromRGB
	local offset2 = UDim2.fromOffset
	local scale2 = UDim2.fromScale

	local MAX_ROWS, MAX_CHARS = 500, 16000
	local ICONS = "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json"
	local Clipboard = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)

	local Kinds = {
		Error = {Color = rgb255(255, 90, 110), Icon = "circle-x", Output = warn},
		Warn = {Color = rgb255(255, 205, 100), Icon = "triangle-exclamation", Output = warn},
		Print = {Color = rgb255(255, 255, 255), Icon = "", Output = print},
		Info = {Color = rgb255(80, 170, 255), Icon = "circle-i", Output = print},
	}

	Kinds.Success = {Color = rgb255(90, 225, 190), Icon = "circle-check", Output = print}

	local Rows, Connections = {}, {}
	local Log, Block, Holder, Search
	local LogConnections = {}
	local LastPosition, Resized, Dead = 0, false, false
	local TAG, BASE, TOTAL, FOLLOW = "CConsoleOrder", "CConsoleBase", "CConsoleTotal", "CConsoleFollow"
	local Serial = os.clock() + math.random() * 1e-6
	local Dirty, LastLookup = false, 0
	local Container, RootOpen, Stale = nil, true, false
	local RootTitle, RootLabel = "Script Logs", nil
	local INDENT = 31

	local function Width(Text)
		return TextService:GetTextSize(Text, 15, Enum.Font.Code, Vector2.new(1000, 1000)).X
	end

	local ArrowX = 13 + Width("[00:00:00] -")
	local TextX = 20 + Width("[00:00:00] -- ")
	local ChildX = ArrowX + 40

	local function ResolveFont(Family, Weight)
		local Success, Result = pcall(function()
			local Path
			if typeof(Family) == "Font" then
				Path, Weight = Family.Family, Weight or Family.Weight
			elseif typeof(Family) == "string" and Family:find("^rbx") then
				Path = Family
			elseif typeof(Family) == "string" then
				Path = Font.fromEnum(Enum.Font[Family]).Family
			else
				Path = Font.fromEnum(Family or Enum.Font.Code).Family
			end
			if typeof(Weight) == "string" then
				Weight = Enum.FontWeight[Weight]
			elseif typeof(Weight) == "number" then
				for _, Item in Enum.FontWeight:GetEnumItems() do
					if Item.Value == Weight then
						Weight = Item
						break
					end
				end
			end
			return Font.new(Path, Weight or Enum.FontWeight.Regular)
		end)
		return if Success then Result else Font.fromEnum(Enum.Font.Code)
	end

	local function Label(Parent, Text, Color, Face, Size, X)
		local Item = newObject("TextLabel")
		Item.BackgroundTransparency = 1
		Item.FontFace = Face
		Item.TextSize = Size
		Item.TextColor3 = Color
		Item.TextXAlignment = Enum.TextXAlignment.Left
		Item.TextYAlignment = Enum.TextYAlignment.Top
		Item.Position = offset2(X, 0)
		Item.Text = Text
		Item.Parent = Parent
		return Item
	end

	local function Glyph(Parent, Name, Color, X)
		local Item = Label(Parent, Name, Color, Font.new(ICONS, Enum.FontWeight.Bold), 14, X)
		Item.Name = "Icon"
		Item.Size = offset2(14, 14)
		Item.Position = offset2(X, 1)
		return Item
	end

	local function Line(Parent, Order, Text, Color, Face, X, OnClick)
		local Button = newObject("TextButton")
		Button.AutoButtonColor = false
		Button.AutomaticSize = Enum.AutomaticSize.Y
		Button.BackgroundColor3 = Color3.new(1, 1, 1)
		Button.BackgroundTransparency = 1
		Button.BorderSizePixel = 0
		Button.Size = scale2(1, 0)
		Button.LayoutOrder = Order
		Button.Text = ""

		local Message = Label(Button, Text, Color, Face, 15, X)
		Message.RichText = true
		Message.AutomaticSize = Enum.AutomaticSize.Y
		Message.TextWrapped = true
		Message.Size = UDim2.new(1, -X - 3, 0, 0)

		if OnClick then
			Button.MouseEnter:Connect(function()
				Button.BackgroundTransparency = 0.88
			end)
			Button.MouseLeave:Connect(function()
				Button.BackgroundTransparency = 1
			end)
			Button.Activated:Connect(function()
				OnClick(Message)
			end)
		end

		Button.Parent = Parent
		return Button, Message
	end

	local function Bar(Parent, Name, Color, Position)
		local Item = newObject("TextLabel")
		Item.BackgroundTransparency = 1
		Item.FontFace = Font.new(ICONS)
		Item.TextSize = 14
		Item.TextColor3 = Color:Lerp(rgb255(45, 45, 45), 0.4)
		Item.Size = offset2(14, 2)
		Item.Position = Position
		Item.Text = Name
		Item.Parent = Parent
		return Item
	end

	local function Matches(Row)
		local Query = if Search then Search.Text:lower() else ""
		return Row.Pinned or Query == "" or Row.Search:find(Query, 1, true) ~= nil
	end

	local TAGS = {b = true, i = true, u = true, s = true, font = true, br = true, stroke = true, uc = true, sc = true, uppercase = true, smallcaps = true, mark = true}

	local function Strip(Text)
		Text = Text:gsub("<(/?)(%a+)([^<>]*)>", function(_, Name)
			if TAGS[Name] then
				return if Name == "br" then "\n" else ""
			end
			return nil
		end)
		return (Text:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
	end

	local function CopyHandler(Text)
		Text = Strip(Text)
		local Busy = false
		return function(Message)
			if Busy then
				return
			end
			Busy = true

			local Success = Clipboard ~= nil and pcall(Clipboard, Text)
			local Kind = if Success then Kinds.Success else Kinds.Error
			local Icon = Message.Parent:FindFirstChild("Icon")
			local Time = Message.Parent:FindFirstChild("Time")
			local OldText, OldColor, OldIcon = Message.Text, Message.TextColor3, Icon and Icon.Text

			local function Paint(Color, Glyph)
				Message.TextColor3 = Color
				if Time then
					Time.TextColor3 = Color
				end
				if Icon then
					Icon.TextColor3 = Color
					Icon.Text = if OldIcon == "" then "" else Glyph
				end
			end

			Paint(Kind.Color, Kind.Icon)
			if not Success then
				Message.Text = if Clipboard then "Copy failed" else "This executor has no clipboard function"
			end

			tdelay(1.5, function()
				Paint(OldColor, OldIcon)
				Message.Text = OldText
				Busy = false
			end)
		end
	end

	local function List(Parent, Padding)
		local Item = newObject("UIListLayout")
		Item.Padding = UDim.new(0, Padding)
		Item.SortOrder = Enum.SortOrder.LayoutOrder
		Item.Parent = Parent
	end

	local function Stack(Order)
		local Item = newObject("Frame")
		Item.AutomaticSize = Enum.AutomaticSize.Y
		Item.BackgroundTransparency = 1
		Item.Size = scale2(1, 0)
		Item.LayoutOrder = Order
		return Item
	end

	local function Nest(Row, Content)
		local Color = rgb255(190, 210, 235)
		local Wrapper = newObject("Frame")
		Wrapper.BackgroundTransparency = 1
		Wrapper.Size = UDim2.new(1, 0, 0, 16)
		Wrapper.LayoutOrder = Row.Order
		Wrapper.Visible = Matches(Row)

		local Trunk = newObject("Frame")
		Trunk.BorderSizePixel = 0
		Trunk.BackgroundColor3 = Color:Lerp(rgb255(45, 45, 45), 0.4)
		Trunk.Position = offset2(10, -2)
		Trunk.Size = offset2(1, 3)
		Trunk.Parent = Wrapper
		Bar(Wrapper, "corner-radius-bottom-left", Color, offset2(7, 3))
		Bar(Wrapper, "line-horizontal", Color, offset2(16, 7))

		Content.Position = offset2(INDENT, 0)
		Content.Size = UDim2.new(1, -INDENT, 0, 0)
		Content.Parent = Wrapper

		local function Resize()
			Wrapper.Size = UDim2.new(1, 0, 0, math.max(math.ceil(Content.AbsoluteSize.Y), 16))
			Stale = true
		end
		local Queued = false
		Content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if not Queued then
				Queued = true
				tdelay(0, function()
					Queued = false
					Resize()
				end)
			end
		end)

		Row.Frame, Row.Trunk = Wrapper, Trunk
		Wrapper.Parent = Container
		Resize()
	end

	local function Relink()
		Stale = false
		local Last
		for _, Row in Rows do
			if Row.Frame and Row.Frame.Visible then
				Last = Row
			end
		end
		for _, Row in Rows do
			if Row.Frame then
				Row.Trunk.Size = offset2(1, if Row == Last then 3 else Row.Frame.Size.Y.Offset + 2)
			end
		end
	end

	local function BuildRoot()
		local Color = rgb255(190, 210, 235)
		local Arrow
		Container = Stack(1)
		Container.Visible = RootOpen
		List(Container, 2)

		local Header, Message = Line(Block, 0, RootTitle, Color, Font.fromEnum(Enum.Font.Code), 37, function()
			Log:SetAttribute(FOLLOW, false)
			RootOpen = not RootOpen
			Container.Visible = RootOpen
			Arrow.Text = if RootOpen then "chevron-small-down" else "chevron-small-right"
			Stale = true
		end)
		Arrow = Glyph(Header, if RootOpen then "chevron-small-down" else "chevron-small-right", Color, 3)
		Glyph(Header, "file-box", Color, 20)
		RootLabel = Message
		Container.Parent = Block
	end

	local function Build(Row)
		local Color = Row.Color
		local Shift = if Row.Icon == "" then 17 else 0
		local TextX, ArrowX, ChildX = TextX - Shift, ArrowX - Shift, ChildX - Shift
		local Frame = Stack(0)
		List(Frame, 0)

		local Children, Trunk, Arrow, Header = {}, {}, nil, nil

		local function UpdateTrunk()
			local Shown = Row.Open and Header.AbsoluteSize.Y > 20
			for _, Piece in Trunk do
				Piece.Visible = Shown
			end
		end

		local Click = Row.OnClick
		if #Row.Items > 0 then
			Click = function()
				Log:SetAttribute(FOLLOW, false)
				Row.Open = not Row.Open
				Arrow.Text = if Row.Open then "chevron-small-down" else "chevron-small-right"
				for _, Child in Children do
					Child.Visible = Row.Open
				end
				UpdateTrunk()
			end
		end

		Header = Line(Frame, 0, Row.Title, Color, Row.Face, TextX, Click)
		Glyph(Header, Row.Icon, Color, 3)
		local Time = Label(Header, if #Row.Items > 0 then Row.Time else `{Row.Time} --`, Color, Font.fromEnum(Enum.Font.Code), 15, 20 - Shift)
		Time.Name = "Time"
		Time.Size = offset2(TextX - 20 + Shift, 16)

		if #Row.Items > 0 then
			Arrow = Glyph(Header, if Row.Open then "chevron-small-down" else "chevron-small-right", Color, ArrowX)
			for Scale = 0, 1, 0.125 do
				tinsert(Trunk, Bar(Header, "line-vertical", Color, UDim2.new(0, ArrowX, Scale, 19 - Scale * 24)))
			end
			Header:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateTrunk)
			UpdateTrunk()
		end

		for Index, Item in Row.Items do
			local Child = Line(Frame, Index, Item.Text, Item.Color, Item.Face, if Item.Icon == "" then ChildX else ChildX + 17, Item.OnClick)
			Glyph(Child, Item.Icon, Item.Color, ChildX)
			Bar(Child, "corner-radius-bottom-left", Color, offset2(ArrowX + 4, 3))
			Bar(Child, "line-horizontal", Color, offset2(ArrowX + 13, 7))
			Bar(Child, "line-horizontal", Color, offset2(ArrowX + 24, 7))
			if Index < #Row.Items then
				for Scale = 0, 1, 0.125 do
					Bar(Child, "line-vertical", Color, UDim2.new(0, ArrowX, Scale, 4 - Scale * 10))
				end
			end
			Child.Visible = Row.Open
			tinsert(Children, Child)
		end

		Nest(Row, Frame)
	end

	local function Measure()
		local Above, Total = 0, 0
		for _, Child in Log:GetChildren() do
			local Order = Child:GetAttribute(TAG)
			local Frame = Order and Child:FindFirstChildWhichIsA("Frame")
			if Frame then
				local Height = math.ceil(Frame.AbsoluteSize.Y) + 4
				Total += Height
				if Order < Serial then
					Above += Height
				end
			end
		end
		return Above, Total
	end

	local function Resize()
		local Above, Total = Measure()
		local Base = Log:GetAttribute(BASE) or 0
		local Full = Base + Total
		Log:SetAttribute(TOTAL, Full)
		if Log.CanvasSize.Y.Offset ~= Full then
			Log.CanvasSize = offset2(0, Full)
		end
		return Base + Above, Full
	end

	local function Layout()
		Resized = false
		if not Block or not Log then
			return
		end
		local Top, Full = Resize()
		Block.Position = offset2(0, Top)
		local Limit = math.max(Full - Log.AbsoluteWindowSize.Y, 0)
		LastPosition = if Log:GetAttribute(FOLLOW) then Limit else math.clamp(LastPosition, 0, Limit)
		Log.CanvasPosition = Vector2.new(0, LastPosition)
	end

	local function Invalidate()
		Resized = true
	end

	local function Detach()
		for _, Connection in LogConnections do
			Connection:Disconnect()
		end
		tclear(LogConnections)
		if Holder then
			Holder:Destroy()
		end
		if Log and Log.Parent then
			Resize()
		end
		Log, Block, Holder, Search, Container = nil, nil, nil, nil, nil
		for _, Row in Rows do
			Row.Frame = nil
		end
	end

	local function Attach(Master, NewLog)
		Detach()
		Log = NewLog
		if Log.CanvasSize.Y.Offset ~= Log:GetAttribute(TOTAL) then
			Log:SetAttribute(BASE, Log.CanvasSize.Y.Offset)
		end
		Log:SetAttribute(FOLLOW, true)
		Holder = newObject("Folder")
		Holder:SetAttribute(TAG, Serial)
		Block = newObject("Frame")
		Block.AutomaticSize = Enum.AutomaticSize.Y
		Block.BackgroundTransparency = 1
		Block.Size = scale2(1, 0)
		local List = newObject("UIListLayout")
		List.Padding = UDim.new(0, 2)
		List.SortOrder = Enum.SortOrder.LayoutOrder
		List.Parent = Block
		BuildRoot()
		Block.Parent = Holder
		Holder.Parent = Log

		local Bar = Master:FindFirstChild("SearchBar", true)
		Search = Bar and Bar:FindFirstChildWhichIsA("TextBox", true)
		if Search then
			tinsert(LogConnections, Search:GetPropertyChangedSignal("Text"):Connect(function()
				for _, Row in Rows do
					if Row.Frame then
						Row.Frame.Visible = Matches(Row)
					end
				end
				Stale = true
			end))
		end

		tinsert(LogConnections, Block:GetPropertyChangedSignal("AbsoluteSize"):Connect(Invalidate))
		tinsert(LogConnections, Log:GetPropertyChangedSignal("CanvasSize"):Connect(function()
			if Log.CanvasSize.Y.Offset ~= Log:GetAttribute(TOTAL) then
				Log:SetAttribute(BASE, Log.CanvasSize.Y.Offset)
			end
			Invalidate()
		end))
		tinsert(LogConnections, Log:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			if Log.CanvasSize.Y.Offset == Log:GetAttribute(TOTAL) then
				LastPosition = Log.CanvasPosition.Y
				Log:SetAttribute(FOLLOW, LastPosition >= Log.AbsoluteCanvasSize.Y - Log.AbsoluteWindowSize.Y - 20)
			end
		end))
		Dirty = true
		Layout()
	end

	local AttachFailures = 0
	local Available = pcall(function()
		return CoreGui:GetChildren()
	end)

	if Available then
		tinsert(Rows, {
			Pinned = true,
			Order = 1000000000,
			Title = 'Credits to <font family="rbxasset://fonts/families/Ubuntu.json" weight="bold"><font color="#FFFFFF">deb</font><font color="#00BFA5">UNC</font></font> for the Advanced logging (click to copy)',
			Color = Kinds.Info.Color,
			Icon = Kinds.Info.Icon,
			Items = {},
			OnClick = CopyHandler("https://discord.gg/aNC5GZc2V"),
			Search = "",
			Time = os.date("[%H:%M:%S]"),
			Face = Font.fromEnum(Enum.Font.Code),
			Open = false,
		})
		Dirty = true

		tinsert(Connections, RunService.Heartbeat:Connect(function()
			if shared.cconsole_destroy then
				pcall(shared.cconsole_destroy)
				shared.cconsole_destroy = nil
				Invalidate()
			end
			if not (Block and Block:IsDescendantOf(CoreGui)) then
				if osclock() - LastLookup < 0.25 then
					return
				end
				LastLookup = osclock()
				local Master = CoreGui:FindFirstChild("DevConsoleMaster")
				local Found = Master and Master:FindFirstChild("ClientLog", true)
				if not Found then
					return
				end
				local Attached, Problem = pcall(Attach, Master, Found)
				if not Attached then
					pcall(Detach)
					AttachFailures += 1
					if AttachFailures >= 3 then
						warn(`cconsole: console styling unavailable: {Problem}`)
						for _, Connection in Connections do
							Connection:Disconnect()
						end
						tclear(Connections)
						Available = false
					end
					return
				end
			end
			if Stale then
				Relink()
			end
			if Resized then
				Layout()
			end
			if not Dirty then
				return
			end
			local Start = osclock()
			for _, Row in Rows do
				if not Row.Frame and not Row.Failed then
					local Success, Problem = pcall(Build, Row)
					if not Success then
						Row.Failed = true
						warn(`cconsole: couldn't draw '{Row.Title}': {Problem}`)
					end
					if osclock() - Start > 0.01 then
						return
					end
				end
			end
			Dirty = false
		end))
	end

	local Count = 0

	local function Clean(Value)
		local Text = tostring(Value)
		if not utf8.len(Text) then
			Text = Text:gsub("[\128-\255]", "?")
		end
		return Text
	end

	local function Callback(Function)
		if typeof(Function) ~= "function" then
			return nil
		end
		return function()
			tspawn(Function)
		end
	end

	local function Custom(IsSimple, Title, Description, Family, Weight, Dropdown, HasCopy, Color, Icon, CopyText, CopyLabel, Open, OnClick, Output)
		if Dead then
			return
		end
		Title = Clean(if Title == nil then "" else Title)
		Color = if typeof(Color) == "Color3" then Color else Color3.new(1, 1, 1)
		Icon = if typeof(Icon) == "string" then Icon else ""

		local Face = ResolveFont(Family, Weight)
		local Items, Texts = {}, {Title}

		local function Item(Text, ItemIcon, ItemColor, OnItemClick, ItemFace)
			tinsert(Items, {
				Text = Text:sub(1, MAX_CHARS),
				Icon = if typeof(ItemIcon) == "string" then ItemIcon else Icon,
				Color = if typeof(ItemColor) == "Color3" then ItemColor else Color,
				OnClick = OnItemClick,
				Face = ItemFace or Face,
			})
		end

		if Description ~= nil then
			Description = Clean(Description)
			tinsert(Texts, Description)
			if not IsSimple and Description ~= "" then
				Item(Description)
			end
		end

		if not IsSimple and typeof(Dropdown) == "table" then
			for _, Entry in Dropdown do
				local Data = if typeof(Entry) == "table" then Entry else {text = Entry}
				local Text = Clean(if Data.text == nil then "" else Data.text)
				local OnItemClick = if Data.copy ~= nil then CopyHandler(Clean(Data.copy)) else Callback(Data.onclick)
				tinsert(Texts, Text)
				local EntryIcon = Data.icon or (if Data.copy ~= nil and Icon == "" then "chain-link" else nil)
				Item(Text, EntryIcon, Data.color, OnItemClick)
			end
		end

		local Full_ = tconcat(Texts, "\n")
		local RowClick = Callback(OnClick)

		if HasCopy then
			local Copy = CopyHandler(if CopyText ~= nil then Clean(CopyText) else Full_)
			if IsSimple then
				RowClick = Copy
			else
				Item(Clean(CopyLabel or "Copy"), "chain-link", nil, Copy, Font.fromEnum(Enum.Font.Code))
			end
		end

		if not Available then
			(Output or print)(Full_)
			return
		end

		Count += 1
		tinsert(Rows, #Rows, {
			Order = Count,
			Title = Title:sub(1, MAX_CHARS),
			Color = Color,
			Icon = Icon,
			Items = Items,
			OnClick = RowClick,
			Search = Strip(Full_):lower(),
			Time = os.date("[%H:%M:%S]"),
			Face = Face,
			Open = Open == true,
		})

		if #Rows > MAX_ROWS + 1 then
			local Oldest = tremove(Rows, 1)
			if Oldest.Frame then
				Oldest.Frame:Destroy()
				Stale = true
			end
		end
		Dirty = true
	end

	local Library = {}

	function Library.destroy()
		if Dead then
			return
		end
		Dead = true
		for _, Connection in Connections do
			Connection:Disconnect()
		end
		tclear(Connections)
		Detach()
		tclear(Rows)
	end

	function Library.setTitle(Title)
		RootTitle = "Script Logs"
		if Title ~= nil and tostring(Title) ~= "" then
			local Safe = tostring(Title):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
			RootTitle = `{Safe} Logs`
		end
		if RootLabel then
			RootLabel.Text = RootTitle
			Stale = true
		end
	end

	function Library.custom(IsSimple, Title, Description, Family, Weight, Dropdown, HasCopy, Color, Icon, CopyText, CopyLabel, Open, OnClick)
		Custom(IsSimple, Title, Description, Family, Weight, Dropdown, HasCopy, Color, Icon, CopyText, CopyLabel, Open, OnClick)
	end

	for Name, Kind in Kinds do
		local Lower = Name:lower()
		Library[Lower] = function(Title, Description, Family, Weight)
			Custom(false, if Title == nil then Name else Title, Description or "", Family, Weight, nil, true, Kind.Color, Kind.Icon, nil, `Copy {Name}`, false, nil, Kind.Output)
		end
		Library[`s{Lower}`] = function(Title, Family, Weight)
			Custom(true, if Title == nil then Name else Title, nil, Family, Weight, nil, false, Kind.Color, Kind.Icon, nil, nil, false, nil, Kind.Output)
		end
	end

	Library.sucess = Library.success
	Library.ssucess = Library.ssuccess
	Library.sscucess = Library.ssuccess

	function Library.open()
		if Dead then
			return
		end
		tspawn(function()
			for _ = 1, 20 do
				if pcall(StarterGui.SetCore, StarterGui, "DevConsoleVisible", true) then
					return
				end
				twait(0.25)
			end
		end)
	end

	local Reported = {}

	local function Escape(Value)
		return (Clean(Value):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end

	function Library.reportError(Problem, Trace)
		if Dead then
			return
		end
		local Message = Clean(Problem)
		if Reported[Message] then
			return
		end
		Reported[Message] = true

		local ErrorLine = Message:match(":(%d+):") or (Trace and Clean(Trace):match(":(%d+)")) or "unknown"
		local Entries = {
			{text = `Error: {Escape(Message)}`},
			{text = `Line: {ErrorLine}`},
		}
		local Full = {`Error: {Message}`, `Line: {ErrorLine}`}
		if Trace then
			tinsert(Full, Clean(Trace))
			for TraceLine in Clean(Trace):gmatch("[^\n]+") do
				tinsert(Entries, {text = Escape(TraceLine), icon = "flag"})
			end
		end

		Custom(false, "An error Occured while the UI was Loading.", nil, nil, nil, Entries, true,
			Kinds.Error.Color, Kinds.Error.Icon, tconcat(Full, "\n"), "Copy error", true, nil, warn)
		Library.open()
	end

	Library.enum = {
		icons = table.freeze({
			passed = "circle-check",
			failed = "circle-x",
			skipped = "circle-slash",
			unknown = "circle-question",
			running = "arrow-spin-clockwise",
			retry = "arrow-rotate-right",
			info = "circle-i",
			warning = "triangle-exclamation",
			score = "star",
			time = "clock",
			trace = "flag",
			link = "chain-link",
			visibility = "eye",
			file = "file-box",
			settings = "gear",
			discord = "discord",
			expanded = "chevron-small-down",
			collapsed = "chevron-small-right",
			linevertical = "line-vertical",
			linehorizontal = "line-horizontal",
			corner = "corner-radius-bottom-left",
		}),
	}

	return Library
end)()

local function LoadLibrary()

local typeof, type, ipairs, next = typeof, type, ipairs, next
local tostring, tonumber, pcall, warn, setmetatable = tostring, tonumber, pcall, warn, setmetatable
local math, string, table, task, Enum, Color3, Font = math, string, table, task, Enum, Color3, Font

local floor, clamp, abs, max, min = math.floor, math.clamp, math.abs, math.max, math.min
local insert, remove, find, clear, clone = table.insert, table.remove, table.find, table.clear, table.clone
local lower, format = string.lower, string.format
local spawn, delay, defer, clock = task.spawn, task.delay, task.defer, os.clock
local udim, udim2, fromOffset, fromScale = UDim.new, UDim2.new, UDim2.fromOffset, UDim2.fromScale
local vector2, RGB, HSV = Vector2.new, Color3.fromRGB, Color3.fromHSV
local newInstance, newTweenInfo = Instance.new, TweenInfo.new

local UbunLuaU = {
	Version = "2.4.0",
	Options = {},
	Flags = {},
	Themes = {},
	ThemeNames = {},
	Windows = {},
	Folder = "Ubun-LuaU",
	ThemeName = "Ubuntu Dark",
	Transparent = false,
	Transparency = 0.25,
	Animations = true,
	AnimationSpeed = 0.75,
	FontName = "Ubuntu",
	FontNames = {},
	FontWeight = "Regular",
	FontWeights = { "Thin", "Extra Light", "Light", "Regular", "Medium", "Semi Bold", "Bold", "Extra Bold", "Heavy" },
	Overrides = {},
	RightToLeft = false,
	Unloaded = false,
	_unload = {},
	_catalog = {},
	MonoFontName = "Roboto Mono",
}

local cloneref = typeof(cloneref) == "function" and cloneref or nil

local function Service(name)
	local service = game:GetService(name)
	if cloneref then
		local ok, copy = pcall(cloneref, service)
		if ok and typeof(copy) == "Instance" then
			return copy
		end
	end
	return service
end

local function CopyText(text)
	local write = (type(setclipboard) == "function" and setclipboard)
		or (type(toclipboard) == "function" and toclipboard)
		or (type(set_clipboard) == "function" and set_clipboard)
		or (type(syn) == "table" and type(syn.write_clipboard) == "function" and syn.write_clipboard)
		or (type(Clipboard) == "table" and type(Clipboard.set) == "function" and Clipboard.set)
	return write ~= nil and (pcall(write, tostring(text)))
end

pcall(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
end)

local Players = Service("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = Service("UserInputService")
local HttpService = Service("HttpService")
local RunService = Service("RunService")
local GuiService = Service("GuiService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end
local IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
UbunLuaU.IsMobile = IsMobile

local INPUT = Enum.UserInputType
local AUTO = Enum.AutomaticSize
local XALIGN = Enum.TextXAlignment
local PILL = udim(1, 0)
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local TOPBAR, TAB_HEIGHT, TAB_GAP = 46, 34, 3

local Theme, ThemeBase = {}, nil
local Keep
do
	local watched = {}
	local function claim(map, instance, value)
		if value == nil then
			return
		end
		local owners = watched[instance]
		if not owners then
			owners = {}
			watched[instance] = owners
			instance.Destroying:Once(function()
				watched[instance] = nil
				for _, owner in owners do
					rawset(owner, instance, nil)
				end
			end)
		end
		insert(owners, map)
		rawset(map, instance, value)
	end
	local meta = { __newindex = claim }
	function Keep()
		return setmetatable({}, meta)
	end
end

local ThemeRegistry, AlphaRegistry, ThemeListeners = Keep(), Keep(), {}
local Fonts, FontRegistry, FontListeners, CornerRegistry, Surfaces = {}, Keep(), {}, Keep(), {}
local Connections = {}
local TextScale, Roundness = 1, 1
local PreferredTransparency, ReducedMotion = 1, false

pcall(function()
	PreferredTransparency = GuiService.PreferredTransparency
	ReducedMotion = GuiService.ReducedMotionEnabled
end)
UbunLuaU.Animations = not ReducedMotion

local function Connect(signal: RBXScriptSignal, callback: Callback): RBXScriptConnection
	local connection = signal:Connect(callback)
	Connections[connection] = true
	return connection
end

local Schedule
do
	local pending, connection = {}, nil
	local function flush()
		connection:Disconnect()
		connection = nil
		local batch = pending
		pending = {}
		for _, job in batch do
			local ok, err = pcall(job)
			if not ok then
				warn("[Ubun-LuaU] Layout error: " .. tostring(err))
			end
		end
	end
	function Schedule(key: any, job: () -> ())
		pending[key] = job
		if not connection then
			connection = game:GetService("RunService").Heartbeat:Connect(flush)
		end
	end
end

local SafeCall: (source: any, callback: Callback?, ...any) -> ()
local Trap, Report
do
	local traceback = debug.traceback
	local THROTTLE, LIMIT = 3, 100
	local seen, count = {}, 0

	local function Escape(value: string): string
		if not utf8.len(value) then
			value = value:gsub("[\128-\255]", "?")
		end
		return (value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end

	local function Location(source): string
		local tab, container = source.Tab, source.Container
		local path, depth = "", 0
		while container and container ~= tab and depth < 8 do
			local owner = container.Owner
			local name = if owner then owner.Title else container.Title
			if name then
				path = ` > {name}{path}`
			end
			container = owner and owner.Container
			depth += 1
		end
		return tostring(tab and tab.Title or "Unknown") .. path
	end

	function Trap(problem)
		return { tostring(problem), traceback(nil, 2) }
	end

	function Report(source, failure)
		local problem, trace = failure[1], failure[2]
		local kind = source and source.Type or "Library"
		local name = tostring(source and source.Title or "Listener")
		local key = `{kind}\0{name}\0{problem}`
		local now = clock()
		local last = seen[key]
		if last and now - last < THROTTLE then
			return
		end
		if not last then
			if count >= LIMIT then
				clear(seen)
				count = 0
			end
			count += 1
		end
		seen[key] = now

		local line = problem:match(":(%d+):") or trace:match(":(%d+)") or "unknown"
		local where = source and Location(source) or "Library"
		local safe = Escape(problem)

		CConsole.error(
			`An error occurred on instance: {Escape(name)} click to show more.`,
			`Error: {safe}\nLine: {line}\nInstance Info: {kind}, {Escape(name)} @ {Escape(where)}`
		)

		UbunLuaU:Notify({
			Title = "Callback Error",
			Content = `Callback Error: {safe}`,
			Type = "Error",
			Duration = 10,
			Buttons = {
				{
					Title = "Copy Error",
					Style = "Primary",
					KeepOpen = true,
					Callback = function()
						local copied = CopyText(problem)
						UbunLuaU:Notify({
							Title = if copied then "Error copied" else "Can't copy",
							Content = if copied then nil else "Your executor has no clipboard function.",
							Type = if copied then "Success" else "Error",
							Duration = 3,
						})
					end,
				},
				{ Title = "Open Console", KeepOpen = true, Callback = CConsole.open },
				{ Title = "Dismiss" },
			},
		})
	end

	local function Finish(source, ok: boolean, failure, ...)
		if not ok then
			Report(source, failure)
		end
	end

	local function Run(source, callback: Callback, ...: any)
		Finish(source, xpcall(callback, Trap, ...))
	end

	function SafeCall(source, callback: Callback?, ...: any)
		if type(callback) == "function" then
			spawn(Run, source, callback, ...)
		end
	end
end

local SettingsListeners = {}

local function SettingsChanged()
	for _, listener in ipairs(SettingsListeners) do
		local ok, err = pcall(listener)
		if not ok then
			warn("[Ubun-LuaU] Settings sync error: " .. tostring(err))
		end
	end
end

local Hide = {
	Tags = nil,
	Rng = Random.new(),
	Root = nil,
	Leaf = nil,
}

Hide.Tags = Keep()

function Hide.RandomName()
	local length = Hide.Rng:NextInteger(8, 18)
	local bytes = table.create(length)
	for i = 1, length do
		bytes[i] = string.char(Hide.Rng:NextInteger(0, 255))
	end
	return table.concat(bytes)
end

function Hide.Find(parent, tag)
	for _, child in ipairs(parent:GetChildren()) do
		if Hide.Tags[child] == tag then
			return child
		end
	end
	return nil
end

function Hide.Fit(label, entry)
	if not entry.Base or label.Size ~= entry.Applied then
		return
	end
	local base, grow = entry.Base, max(TextScale, 1)
	entry.Applied = UDim2.new(
		base.X.Scale, floor(base.X.Offset * (base.X.Offset > 0 and grow or 1) + 0.5),
		base.Y.Scale, floor(base.Y.Offset * (base.Y.Offset > 0 and grow or 1) + 0.5)
	)
	label.Size = entry.Applied
end

local Create
do
	local Gui2D = {
		Frame = true, TextLabel = true, TextButton = true, TextBox = true, ImageLabel = true,
		ImageButton = true, ScrollingFrame = true, CanvasGroup = true, ViewportFrame = true,
	}
	local Buttons = { TextButton = true, ImageButton = true }
	local Typed = { TextButton = true, TextBox = true }

	function Create(className, props)
		local instance = newInstance(className)
		if Gui2D[className] then
			instance.BorderSizePixel = 0
			if Buttons[className] then
				instance.AutoButtonColor = false
			end
			if Typed[className] then
				instance.Text = ""
			end
			if className == "TextBox" then
				instance.ClipsDescendants = true
				instance.TextTruncate = Enum.TextTruncate.AtEnd
				instance.Focused:Connect(function()
					instance.TextTruncate = Enum.TextTruncate.None
				end)
				instance.FocusLost:Connect(function()
					instance.TextTruncate = Enum.TextTruncate.AtEnd
				end)
			end
		end
		for key, value in props do
			if key ~= "Parent" and key ~= "Weight" then
				instance[key] = value
			end
		end
		if props.Weight then
			local size = props.TextSize or instance.TextSize
			FontRegistry[instance] = { Weight = props.Weight, Size = size }
			instance.FontFace = Fonts[props.Weight] or Fonts.Regular
			instance.TextSize = floor(size * TextScale + 0.5)
			local box = props.Size
			if className == "TextLabel" and box and not props.AutomaticSize then
				if not props.TextWrapped and not props.TextTruncate and (box.X.Scale > 0 or box.X.Offset > 0) then
					instance.TextTruncate = Enum.TextTruncate.AtEnd
				end
				local entry = FontRegistry[instance]
				entry.Base, entry.Applied = box, box
				Hide.Fit(instance, entry)
			end
		end
		Hide.Tags[instance] = props.Name
		instance.Name = Hide.RandomName()
		instance.Parent = props.Parent
		return instance
	end
end

Hide.Assets = {}
Hide.Scrolls = Keep()
Hide.PointerData = {
	{ Name = "Dropper", Tip = Vector2.new(18/128, 110/128), Ball = Vector2.new(86/128, 42/128), Fill = 36/128,
		Data = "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" },
	{ Name = "Pin", Tip = Vector2.new(18/128, 110/128), Ball = Vector2.new(82/128, 46/128), Fill = 48/128,
		Data = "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" },
	{ Name = "Arrow", Tip = Vector2.new(17/128, 15/128), Ball = Vector2.new(86/128, 87/128), Fill = 40/128,
		Data = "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" },
}

Hide.IconData = {
	Menu = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAABqElEQVR42u2aPU7EMBCFPy8BWpBo6JBWNFAgAQ0SLeIC3ISCM1BwEw6wBQeAAiQKaNBKFFBDy8/GFInFCuJsst3Yb6rVWi7mm+eJ5yXOe0/OMSDzEAABEAABEAAByDiKGesukTz9PABc20ZjEc2l6EBttf7tDFbdAe99FRASXQcugU3jAMbACfDadByKSGOcAFvAQQLyXwO2gRdgoc7tt9oN02Co9DJwCuwBpUEFlMAicAecA59NCnC5j8NFh3XrhBzwHV2UIaKrsAAIgAAIgAAIgAAIgGaBGCDrtpivJ8PeAFzbRoMDUS9LLGzYBTaM+gG+VvAYuI9BiDlCJbAP3CTQJybAIXBNgyM0iFQ/FS/grx/gu/oBQS47wND4EXimssVcHwCtjSOHJjhNMNvHIAk9BnUTFAABEAABEAABEAABEICeV2G9Hs9RAWH6WwLOqGyxL4PHJUyzt8AF8DH1f6sCgm10DIwSKfQRcEWDJVZERmAHPFB5gkNsfyb3BDwScbln9QAHrBgH8NaaoCyx2QRTiLk+liYhBegmKAACIAACIAACIAD/4gfXeHFpr5vEOwAAAABJRU5ErkJggg==",
	Maximize = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAADKElEQVR42u2bPW/TQBjHf2e7SUcGBkZUxB7RSmVgQ/Qb8A1AKgtDUIv4CCDBwggjn4KZoQwgmFigwMbAwEhJ7GPwc/SIEseOnei5S046WXGSi///5+Wel4ux1rLOI2HNx4aAdScgC0BApuUaFihCJMBUPfgCa9mQCHAPfA24LESYBSSfAKfAh1kkZErVvgD2gLcd+KkxcB14562t2gkaTziLBCkFkMv8I+vsTKytWgNyedATYBe4UtMEMuAXcATcEsmnQuIoNCdoBfBHmXXHHeCGkJh5ZJoQ4wDnxNKKmQHb8vlj4IW8ToHXdUxIexxQ1Hj+38AQeCw23wPuAp+Bg5gjwUzsfAg89cAfAy+BizFEgk3BPwCeiWDzWHOBeeD7TSLIJDLwWV3Jh0hAHfDjpsFTEhn4KOsBSwMfAgFLBa+dgKWD1xwHdAHeeg7RhkRAV5Lf8pKgrdk0WatpJnId2nKcyXUo97MGa+xaawv5/mDivX9TE/hUroctwLtp5Lpnrd2fuPffNEo6Q65e1wd+ABfkfhuH59cAZxZFtewCLvcfAa+Ar8C9lt7eryfMlLJR2hvsA2dMKWJ2rnoKCXDqmjZNbGIJhFw9MF/Fj2mNBFemlpvu8Ipte20JSD3bXjsCXIGyv0rb7oqAtCVJmezjh8An4Lmsp8b3VMUBtULJBlkdlL27SxLkGA0akcwBv0/Zpm5qv9NSWoBHAj5VYw4V6eRAsrFCUsup6eSUmc1JaRNNKXhSsV1d9V7v1NzK6hQzCk1OsKoiNPLUdKSlhrdKAvy+uokRfFdxQLDguyAgaPBtCQgefBsCogC/CAEmJvCLEJDGBL4pAYmEsdGAb0JAKhHcUUzgmxDwk/IQ4pOYwM+LBN0YSxZ3IKFxD3go4Lc5P5I6M9/SFv83JcAIeHf4+D7lOTwoDynW3T1saAT4/fWxfPYN8B24Tb3+fAJ8oTzvq5KEKgJcfz3nvEtzk/IkdpORUx5gPmFF3Z62BDgpnYqUe23Lbp626OvDzagJOnUdSDGkzV9WvgHvtZpA3aIoHWhBkE5w6X9b074Nqn1wTRWhDQEbAgIefwE/lF1mBlXUYwAAAABJRU5ErkJggg==",
	Restore = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAADI0lEQVR42u2bT2sTQRjGf5NdGy2KCgXxVvAjFNSTH0As3sWLQj0qjbRfwJOKCvamxaN3T34E/3yH4lGEgqjFJtrs66HvkDVkm9nNbDqzyQvDJMvMZJ5n3vnzPjsxIsIsW4sZtzkBcwKabck4jGnDB7evnw0gs+QBCZABV4EVBW9iISBRzzQV66c68uvAB+AzcEVJSGKYAv0J6qbAAdABnmlbSc79JWQPsH1ZBbaA5ZJ9HAb/R8F31AtaOi3+NxEJIRnNF0Xkqxzatj5LHerbMh2t29O8o8+TorqhrQEncyO5VOS2DiO/ADwEnufWhCjOAaLJgsID+IPYDkJmKK8NfMznAC/gYyXAG/gYCfAKPjYCvIOPiYBawMdCQG3gQyfAaP96dYGPgYAM2KgLfOgE/ALWgCd1gQcwgcjiVrE5D+xovqvxgBUzNoGnQNsRvIyM/iKSxJY0iPkL3Ade6/Oe7xU2xHkvOTGjC1wDrjuMqFV9vgGPgS+FOkCgBPSBRSXC9u0ccLtCWwvA3VgIEO3oT2AbuDW0SJeRyTJgD3jnoieYQN8NnlXwQjlx1JbvAvsx7QLDW3M2rXZC9QDjaVpFtwuU6rwvd5tpS0N0yxAJmOrCFCIBGXCKQ92+6taUAT9i84BEDyE3NQo7XXLdSHIEArwFHuQIOf7tZsw2aMPON8AdD7+3D1xUTzAhrAmpg+sDPNKY/IJ6hHGY63vADT3V2cDmNyNeUYfsAZPYGvASOJED/R24pHkQHtAqUS5xSG0tvwG80u+JihtBmisBmbrxUckwEDCtjGWAe8D7ClFdVCfBIul6U5WcM004CZYFbwXMVognQF8eMA58m4HE1TgCan1jEzoBjQBflYDGgK9CQKPAlyWgceDLENBI8K4E+AAvoSpCrSmNvC1n8COtTYWAxAN4C3Y3V74blAsU3KFtab5ecPc2dbwDbNtZFpEtEVkden7saZQeYIXLy8CnnJgR/YLnGgzlr6pmDK6cv5gAvGFwbz+okLhIEbJqzYoqOh8ZCKSNsqMksbxkFZyePw09wL6zN00ceVdBJKPhNv/n6JyAGbd/og6nkAZCxyEAAAAASUVORK5CYII=",
	Minus = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAABbUlEQVR42u3ab0rDQBAF8LfdeCKh9kp+s+k51GMp3siaOn7wBYdS0SZ0ZkvewLJJCMzOr0v/TFPMDEuOFRYeAhCAAAQgAAEIQAACEIAABCAAAQhAAAIQQGxUjrTokvEP7vhzSTugsuANgDse16UAdHzltwBeALwC6HktfkeaWeToOPf2HR8cxmv+npCRWfzefmKfhZBV/Dvnew5/LRQhs/idu2eXhZBVvC/wP/dcJcA5haUhtFB8KkIrxachtFR8CkJrxYcjtFh8KEKrxYchtFx8SI45C6uBb1Z/IdRogBXnbeBn9m8ID0drujjAmGjNBQyBX11P/Zw2M9tM3QlTGhDFzWMnpwfwzIbGcMH2xcAcTzx/5BrGnGc/9FgmPihZmOwWwA27OtX1+CJaagcAa56/uTWFAOAoYUZT0+ecVPxcgHERJfCVP7UTMCf/XAD9MSIAAQhAAAIQgAAEIAABCEAAAhCAAAQgAAFcV3wBOF+Y+mgu/V4AAAAASUVORK5CYII=",
	Close = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAB2UlEQVR42u2ab26DMAzFH5CeqFPXK/Vboedod61pN5oKeB/maBHqupI0DhPPUkSLUOz3i/mTxJWIYM1WY+VGAARAAARAAARAAARAAAQQZ422UtakaqgSJkMVAAlAjgUGb7wRi0kGeIc7baNxJjTqcw9gq7FUUT2JyNxW6/FFRAb5tk7PuYj+5jbvo1Xfg4i86rlmbn915OgDgNMM6gGcAXT622Uceac+OgAXAIPG4NNfLDIgzIKjjsKnQSb4PruJz3YS06yWElDzS0A5ILg/fDWxfecOzBmIT/KBhQeYHbBVirqFZhdgeJ+6pYl/NoBnBe4MH66A4evqEQGm4nMBiBViLj4ngLmCiojPDeBRYcXEWwC4B+EUXHMqId4KwD0IB21FxFsCCAX50e7lx/pJVjiruCwBQEQ2ejyo6Ku2Xs+F15i01S+K8hbgQ5CvQX4I8VOYkyFOh7kgwiUxLopyWZwbI9wai9gcbRewOXq03hz1jnaTmZzFp+sUwlWP+9hMcAn1AVVQGdIBeAv273OZrz+46P+zxtDH1gfE1gj5EpktgA2AdwUxGJbIDFqeAwAfsXVCqy+SSgHgg6gMR/5WJiDFfyoAVooSAAEQAAEQAAEQAAEQAAH8T/sCmTNKTbdvghkAAAAASUVORK5CYII=",
	Search = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAGPUlEQVR42u2bXYhVVRTHf+fcmzpNFjNqkjX5RUWh0INkWWJFpVaQEJEWBhnUQy81Sh8+1UtD6UjRQyU+hJAiBEEgEaGWfRAqZn5kFiamlU2gjUzTzHjn/ntoHVie7r1z7z1n7r3NuGBzPu4+e+/1X2uvvfZa+waSGM0UMsrpAgCjHYBsjfoJXImTXBkxAASmXQEwWCaDoZW8ldpIJuVVwDPtaQJwFTAJuNSA7wPOAKeAX4De2DcZA0L/BwAiiUeMNwMLgIXAXGAm0GJMxelvoAv4DtgJfAx8EwNisJEB8AO8BngCeAiYUWV7g8Au4F1gE9Dj7Ee+kQDwUp8MrAYeB8bH6h0FDgGHgZPAaSAHNNmUmAbMBm4AJsa+/RFYA2ywqZC1b9MjSdWU0N0vl/Srzqejkl6VNE9SU5ltTpb0oKTNks7G2vtM0myrl6lyzAVLEubHSFofG+gRSU9KGh/7JiMp60r8OYjVnympU1KPa7tH0mOuvaAeAETMt0ra5gZ3TlJHjPFshQMNrL6X8CxJH1kfebu+nCYI1TDfImm3Y/64pDtijCcdWGjtRM8vSBqUlLM+O1xfNQEgks5YSTsc8/skTU2R8UJARBqxRFKfaZskvZgGCOVWjDrZ4Jj/VtLEtCQxRLnIrosl9TsQ7k9qGMupFDX+iHU6KOmEpLbhsMplgLDUjeMPSVeYpoTDAUDU8CRJXdbpOUnzayT5YiCsdZq4JYkgypX+m67Djjox723RGEn73cqwoFoQyrH6MyT1mvSPSrrYfgvqAIBn8k63PG4v4KCVVcIygiVPmdsaAq/Yri2s1/7dXO8MsN02TgFwO3Cz7RUyaUSEAvO5m4FlxuxxYHOR7W49KAA63f2KNENi0fv5QJt1sMWkn6mj9L0WAOywTRbAIhPYYJHIU8UaALDYrnngA3vfKHH0jGnph/bcBsypNNYZDoHwXLv+DOwz5vMNAkAkiG3u3a0xAVYFQCTlVovkAOy3EFamgTQgEsQBoNvub4yBUzUAkUq12P3hSpGtIXUBJ+x+WgycRABMckvKiQZkXC6KfMoFX8fZb0ESG4BFbyM606B5jYjJbheMHZtWZsjnDHKVzq0aU86tDEFaAPS5+6YGtgGY2gMMVOqklQLAq/3EBmU8Mnatdj1reYZEAERq/jvQb/fTG3T+y+b8FLci5Cpx2EoBcNJAAJgVc5AayQC2AVe6PAKVbIjCEstLL/C9A2BCJctLDSjKQ85xNmB32puhnW59nW8dZhoEgCjjfK9bCb5IwxHyDWx1ar+UOubxC6h/3jzVRTamA+axBmkBENgeYK91cB9wtf1W75Ml0Z7kYfNYA+D9NAMiUSd5YL11cAnQ7mxEvaU/FnjWxtMDbKxU/f+dSKUDkIHFAI9ZTLBX0rX2PqxTTDAKxra7QO1bwxEU9Q2ucJ19UseosA/UdptQzlqOoiqhlBuFzUj60oHwfCxOX8uQeFbS524sK4czL+BRv96mQM5C0Q/UEITAadz62LmBMEmmuNJY/HKXDu+zXF0EQjCMah+13Wn95yT9IGlaUntUjfF5yQ2iX9KyAkClLfWspHes37/s+ro7qFGzAxLRgDpcglKS1kgaF0tpBykwjqTrJH0aO4lyzqbhqqQGuVpDhKTVsUHtlXRPAcAybkkt1mbo6kbvm8zAnXF9/CTpDaeBsuWwahCS5ueWSPotBsRWSYuKDCh0q0oxLblc0tOSDsXa3SZputVZZe/6k4KQRpKyTdJ7+i8dlPSapIWSppSwD03mXD0qaWMBQE8bw2Fs1WlPA4SkByX9Icm7gOeAuwvU+9PiC6csgBmdE2yxvfwUt6X132wC1gLHOP+wZHResN3ygwPAGGAlsI5KzhOmZK39MnSbpLdtvlZKA5L2mH2ZOsTqkk1DE9I8LB0/3NxswYp5lrGZaju3Zqs7YDG8LuAIsAf4CjhYYNeXLxG5TqYJw3SAodh8HyfpMjtqN76EF5mtwLlJpAm18t1L+QWhq1ftyZOhQMjUA4BSW+xgCN+AFEF4ptTxmbT/MFFvituEnL27BfiaAv89yDKyKGJ4nT13mgEtmtobaRoQ909usuddxZIlIxUAXOqcUpmiLCOXfIS4aEZrJGtA4rD4BQAuADAK6B8Ko6hiesQMDQAAAABJRU5ErkJggg==",
}

function Hide.Decode(text)
	local native = (type(crypt) == "table" and (crypt.base64decode or crypt.base64_decode)) or base64_decode or base64decode
	if type(native) == "function" then
		local ok, result = pcall(native, text)
		if ok and type(result) == "string" and string.sub(result, 2, 4) == "PNG" then
			return result
		end
	end
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local values = {}
	for i = 1, 64 do
		values[string.byte(alphabet, i)] = i - 1
	end
	local out, count, pending, bits = {}, 0, 0, 0
	for i = 1, #text do
		local value = values[string.byte(text, i)]
		if value then
			pending = pending * 64 + value
			bits += 6
			if bits >= 8 then
				bits -= 8
				local scale = 2 ^ bits
				count += 1
				out[count] = string.char(pending // scale)
				pending %= scale
			end
		end
	end
	return table.concat(out)
end

function Hide.Asset(name, data)
	local cached = Hide.Assets[name]
	if cached ~= nil then
		return cached or nil
	end
	local load = (type(getcustomasset) == "function" and getcustomasset) or (type(getsynasset) == "function" and getsynasset)
	if not load or type(writefile) ~= "function" then
		return nil
	end
	local ok, result = pcall(function()
		local file = "UbunLuaU_" .. name .. ".png"
		writefile(file, Hide.Decode(data))
		return load(file)
	end)
	Hide.Assets[name] = ok and result or false
	return ok and result or nil
end

function Hide.Icon(name)
	return Hide.Asset("icon_" .. name, Hide.IconData[name])
end

function Hide.Stash(page)
	local bin = Hide.Bin
	if not bin then
		bin = Create("Folder", {})
		Hide.Bin = bin
	end
	if page.Parent == bin then
		return
	end
	Hide.Scrolls[page] = page.CanvasPosition
	page.Visible = false
	if not pcall(function()
		page.Parent = bin
	end) then
		bin.Parent = game:GetService("Lighting")
		page.Parent = bin
	end
end

function Hide.Attach(page, parent)
	local stashed = Hide.Bin and page.Parent == Hide.Bin
	local scroll = (stashed and Hide.Scrolls[page]) or page.CanvasPosition
	page.Parent = parent
	if scroll then
		page.CanvasPosition = scroll
		task.defer(function()
			if page.Parent == parent then
				page.CanvasPosition = scroll
			end
		end)
	end
end

local Mirrored = Keep()
local MirrorSkip = Keep()

local function MirrorValue(key, value)
	if key == "Position" then
		return udim2(1 - value.X.Scale, -value.X.Offset, value.Y.Scale, value.Y.Offset)
	elseif key == "AnchorPoint" then
		return vector2(1 - value.X, value.Y)
	elseif key == "Rotation" then
		return value ~= 0 and -value or 0
	end
	return value
end

local Running = Keep()
local TweenInfos = {}
local CUBIC, OUT = Enum.EasingStyle.Cubic, Enum.EasingDirection.Out

local function Tween(object, props, duration)
	if next(props) == nil then
		return nil, 0
	end
	local goal = props
	if Mirrored[object] then
		goal = {}
		for key, value in props do
			goal[key] = MirrorValue(key, value)
		end
	end
	local moves = props.Position ~= nil or props.AnchorPoint ~= nil or props.Rotation ~= nil
	local running = moves and Running[object]
	if running then
		Running[object] = nil
		running.Tween:Cancel()
	end
	local time = (duration or 0.2) / max(UbunLuaU.AnimationSpeed, 0.05)
	if not UbunLuaU.Animations or time <= 0 or (Hide.Bin and object:IsDescendantOf(Hide.Bin)) then
		for key, value in goal do
			object[key] = value
		end
		return nil, 0
	end
	local key = floor(time * 1000 + 0.5)
	local info = TweenInfos[key]
	if not info then
		info = newTweenInfo(key / 1000, CUBIC, OUT)
		TweenInfos[key] = info
	end
	local tween = TweenService:Create(object, info, goal)
	tween:Play()
	if moves then
		Running[object] = { Tween = tween, Goal = props, Ends = clock() + time }
	end
	return tween, time
end

local function Set(object, props)
	return Tween(object, props, 0)
end

local MirrorTree
do
	local TextOpposite = {
		[Enum.TextXAlignment.Left] = Enum.TextXAlignment.Right,
		[Enum.TextXAlignment.Right] = Enum.TextXAlignment.Left,
	}
	local AlignOpposite = {
		[Enum.HorizontalAlignment.Left] = Enum.HorizontalAlignment.Right,
		[Enum.HorizontalAlignment.Right] = Enum.HorizontalAlignment.Left,
	}

	local function Flip(instance)
		if instance:IsA("GuiObject") then
			instance.Position = MirrorValue("Position", instance.Position)
			instance.AnchorPoint = MirrorValue("AnchorPoint", instance.AnchorPoint)
			if instance.Rotation ~= 0 then
				instance.Rotation = -instance.Rotation
			end
			local layout = instance.Parent and instance.Parent:FindFirstChildOfClass("UIListLayout")
			if layout and layout.FillDirection == Enum.FillDirection.Horizontal then
				instance.LayoutOrder = -instance.LayoutOrder
			end
			local text = (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) and TextOpposite[instance.TextXAlignment]
			if text then
				instance.TextXAlignment = text
			elseif instance:IsA("ScrollingFrame") then
				pcall(function()
					local left = instance.VerticalScrollBarPosition == Enum.VerticalScrollBarPosition.Left
					instance.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition[left and "Right" or "Left"]
				end)
			end
		elseif instance:IsA("UIPadding") then
			instance.PaddingLeft, instance.PaddingRight = instance.PaddingRight, instance.PaddingLeft
		elseif instance:IsA("UIListLayout") and AlignOpposite[instance.HorizontalAlignment] then
			instance.HorizontalAlignment = AlignOpposite[instance.HorizontalAlignment]
		end
	end

	function MirrorTree(root, state)
		local skip = MirrorSkip[root]
		if skip ~= "self" and skip ~= "all" and (Mirrored[root] == true) ~= state then
			local running = Running[root]
			if running then
				Running[root] = nil
				running.Tween:Cancel()
			end
			Flip(root)
			Mirrored[root] = state or nil
			if running then
				local left = running.Ends - clock()
				Tween(root, running.Goal, left > 0.02 and left * max(UbunLuaU.AnimationSpeed, 0.05) or 0)
			end
		end
		if skip ~= "children" and skip ~= "all" then
			for _, child in ipairs(root:GetChildren()) do
				MirrorTree(child, state)
			end
		end
	end
end

local function Adopt(root)
	if UbunLuaU.RightToLeft and root then
		MirrorTree(root, true)
	end
end

local function Lighten(color: Color3, amount: number?): Color3
	return color:Lerp(WHITE, amount or 0.12)
end

local function Darken(color: Color3, amount: number?): Color3
	return color:Lerp(BLACK, amount or 0.12)
end

local function Luminance(color: Color3): number
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
end

local function ContrastText(color: Color3): Color3
	return Luminance(color) > 0.6 and RGB(16, 16, 20) or WHITE
end

local function Clearness(): number
	return UbunLuaU.Transparent and UbunLuaU.Transparency or 0
end

local function ToVector2(value, default)
	if typeof(value) == "Vector2" then
		return value
	elseif typeof(value) == "UDim2" then
		return vector2(value.X.Offset, value.Y.Offset)
	elseif type(value) == "table" then
		return vector2(value[1] or value.X or default.X, value[2] or value.Y or default.Y)
	end
	return default
end

local function Decimals(number: number): number
	local fraction = tostring(number):match("%.(%d+)$")
	return fraction and #fraction or 0
end

local function Args(a, b)
	if type(a) == "table" then
		return a
	elseif type(a) == "string" and type(b) == "table" then
		b.Flag = b.Flag or a
		return b
	elseif type(a) == "string" then
		return { Title = a, Callback = type(b) == "function" and b or nil }
	end
	return {}
end

local KeyName
do
	local KeyAliases = {
		LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
		LeftAlt = "LAlt", RightAlt = "RAlt", LeftSuper = "LWin", RightSuper = "RWin",
		MouseButton1 = "MB1", MouseButton2 = "MB2", MouseButton3 = "MB3", Return = "Enter",
		Backspace = "Back", CapsLock = "Caps", Escape = "Esc", PageUp = "PgUp", PageDown = "PgDn",
		Insert = "Ins", Delete = "Del", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
		Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Minus = "-", Equals = "=",
		LeftBracket = "[", RightBracket = "]", Semicolon = ";", Quote = "'", Comma = ",",
		Period = ".", Slash = "/", BackSlash = "\\", Backquote = "`",
	}

	function KeyName(key)
		if typeof(key) == "EnumItem" then
			key = key.Name
		end
		key = tostring(key or "None")
		return KeyAliases[key] or key
	end
end

local function NormalizeKey(key: any): string
	if typeof(key) == "EnumItem" then
		return key.Name
	elseif type(key) == "string" and key ~= "" then
		return key
	end
	return "None"
end

local function ToKeyCode(key: any): Enum.KeyCode?
	if typeof(key) == "EnumItem" then
		return key
	end
	if type(key) ~= "string" or key == "None" then
		return nil
	end
	local ok, code = pcall(function()
		return Enum.KeyCode[key]
	end)
	return ok and code or nil
end

function UbunLuaU:_CatalogChanged()
	for _, listener in ipairs(self._catalog) do
		SafeCall(nil, listener)
	end
end

function UbunLuaU:AddTheme(name: string, data: ThemeData)
	local theme = {}
	for key, value in ThemeBase or {} do
		theme[key] = value
	end
	for key, value in data do
		theme[key] = value
	end
	theme.__explicit = {}
	for key in data do
		theme.__explicit[key] = true
	end
	if not self.Themes[name] then
		insert(self.ThemeNames, name)
	end
	self.Themes[name] = theme
	ThemeBase = ThemeBase or theme
	self:_CatalogChanged()
	return theme
end

UbunLuaU:AddTheme("Ubuntu Dark", {
	Accent = RGB(233, 84, 32),
	Background = RGB(44, 44, 44),
	Sidebar = RGB(37, 37, 37),
	Headerbar = RGB(48, 48, 48),
	ControlButton = RGB(64, 64, 64),
	Border = RGB(22, 22, 22),
	Element = RGB(54, 54, 54),
	ElementHover = RGB(63, 63, 63),
	ElementBorder = RGB(30, 30, 30),
	ElementTransparency = 0,
	Text = RGB(247, 247, 247),
	SubText = RGB(171, 171, 171),
	Placeholder = RGB(126, 126, 126),
	Input = RGB(36, 36, 36),
	InputBorder = RGB(28, 28, 28),
	Track = RGB(84, 84, 84),
	ToggleBorder = RGB(58, 58, 58),
	Knob = RGB(247, 247, 247),
	Divider = RGB(30, 30, 30),
	TabHover = RGB(51, 51, 51),
	Notification = RGB(53, 53, 53),
	Overlay = RGB(0, 0, 0),
	Shadow = RGB(0, 0, 0),
	ShadowTransparency = 0.45,
	Success = RGB(46, 194, 126),
	Warning = RGB(229, 165, 10),
	Error = RGB(224, 27, 36),
})

UbunLuaU:AddTheme("Ubuntu Light", {
	Accent = RGB(233, 84, 32),
	Background = RGB(250, 250, 250),
	Sidebar = RGB(255, 255, 255),
	Headerbar = RGB(235, 235, 235),
	ControlButton = RGB(218, 218, 218),
	Border = RGB(200, 200, 200),
	Element = RGB(255, 255, 255),
	ElementHover = RGB(245, 245, 245),
	ElementBorder = RGB(218, 218, 218),
	Text = RGB(61, 61, 61),
	SubText = RGB(119, 118, 123),
	Placeholder = RGB(160, 160, 160),
	Input = RGB(255, 255, 255),
	InputBorder = RGB(205, 199, 194),
	Track = RGB(210, 210, 210),
	ToggleBorder = RGB(191, 184, 177),
	Knob = RGB(255, 255, 255),
	Divider = RGB(224, 224, 224),
	TabHover = RGB(237, 237, 237),
	Notification = RGB(255, 255, 255),
	ShadowTransparency = 0.75,
})

local Bind, BindAlpha, Refresh
do
	local function Resolve(key)
		if type(key) == "function" then
			return key()
		end
		return Theme[key]
	end

	function Bind(instance, props)
		local entry = ThemeRegistry[instance] or {}
		ThemeRegistry[instance] = entry
		for prop, key in props do
			entry[prop] = key
			local value = Resolve(key)
			if value ~= nil then
				instance[prop] = value
			end
		end
		return instance
	end

	function BindAlpha(instance, prop, getter)
		local entry = AlphaRegistry[instance] or {}
		AlphaRegistry[instance] = entry
		entry[prop] = function()
			return getter() * PreferredTransparency
		end
		instance[prop] = entry[prop]()
		return instance
	end

	local Tweenable = { number = true, Color3 = true, UDim2 = true, UDim = true, Vector2 = true }

	function Refresh(instance, duration)
		local entry = ThemeRegistry[instance]
		if not entry then
			return
		end
		local goal = {}
		for prop, key in entry do
			local value = Resolve(key)
			if Tweenable[typeof(value)] then
				goal[prop] = value
			elseif value ~= nil then
				instance[prop] = value
			end
		end
		return Tween(instance, goal, duration or 0.18)
	end
end

local function RefreshTree(root, duration)
	local registry, refresh = ThemeRegistry, Refresh
	refresh(root, duration)
	for _, descendant in ipairs(root:GetDescendants()) do
		if registry[descendant] then
			refresh(descendant, duration)
		end
	end
end

local function ApplyAlpha()
	local registry = AlphaRegistry
	for instance, entry in registry do
		if instance.Parent == nil then
			registry[instance] = nil
		else
			for prop, getter in entry do
				instance[prop] = getter()
			end
		end
	end
end

local function OnScreen(gui, seen)
	local known = seen[gui]
	if known ~= nil then
		return known
	end
	local result
	if gui:IsA("LayerCollector") then
		result = gui.Enabled
	elseif gui:IsA("GuiObject") and not gui.Visible then
		result = false
	else
		local parent = gui.Parent
		result = parent ~= nil and OnScreen(parent, seen)
	end
	seen[gui] = result
	return result
end

local function ApplyTheme(animate)
	local seen = {}
	for instance in ThemeRegistry do
		if instance.Parent == nil then
			ThemeRegistry[instance] = nil
		else
			local ok, err = pcall(Refresh, instance, animate and OnScreen(instance, seen) and 0.3 or 0)
			if not ok then
				warn("[Ubun-LuaU] Theme error: " .. tostring(err))
			end
		end
	end
	ApplyAlpha()
	for _, listener in ipairs(ThemeListeners) do
		SafeCall(nil, listener)
	end
end

local QueueApply
do
	local applyQueued = false
	function QueueApply()
		if applyQueued then
			return
		end
		applyQueued = true
		defer(function()
			applyQueued = false
			ApplyTheme(false)
		end)
	end
end

local function BuildTheme(name)
	local base = UbunLuaU.Themes[name] or ThemeBase
	clear(Theme)
	for key, value in base do
		if key ~= "__explicit" then
			Theme[key] = value
		end
	end
	if UbunLuaU.Accent then
		Theme.Accent = UbunLuaU.Accent
	end
	local overrides = UbunLuaU.Overrides
	for key, value in overrides do
		Theme[key] = value
	end

	local explicit = base.__explicit or {}
	local bg, text = Theme.Background, Theme.Text
	local dark = Luminance(bg) < 0.5
	if overrides.Background or not explicit.Sidebar then
		Theme.Sidebar = dark and bg:Lerp(BLACK, 0.14) or bg:Lerp(WHITE, 0.6)
	end
	if overrides.Background or not explicit.Headerbar then
		Theme.Headerbar = dark and bg:Lerp(WHITE, 0.035) or bg:Lerp(BLACK, 0.06)
	end
	if overrides.Background or not explicit.ControlButton then
		Theme.ControlButton = bg:Lerp(text, dark and 0.14 or 0.12)
	end
	if overrides.Background then
		Theme.Notification = bg:Lerp(text, 0.05)
		Theme.Input = dark and bg:Lerp(BLACK, 0.18) or bg:Lerp(WHITE, 0.8)
		Theme.InputBorder = dark and bg:Lerp(BLACK, 0.35) or bg:Lerp(text, 0.18)
		Theme.Divider = dark and bg:Lerp(BLACK, 0.3) or bg:Lerp(text, 0.1)
		Theme.Border = dark and bg:Lerp(BLACK, 0.5) or bg:Lerp(text, 0.2)
		Theme.TabHover = bg:Lerp(text, 0.05)
	end
	if overrides.Element then
		local element = Theme.Element
		Theme.ElementHover = element:Lerp(text, 0.05)
		Theme.ElementBorder = dark and element:Lerp(BLACK, 0.4) or element:Lerp(text, 0.12)
		Theme.Track = element:Lerp(text, 0.2)
	end
	if explicit.Background then
		local element = (explicit.Element or overrides.Element) and Theme.Element or bg:Lerp(text, 0.045)
		local derived = {
			Element = element,
			ElementHover = element:Lerp(text, 0.05),
			ElementBorder = dark and element:Lerp(BLACK, 0.4) or element:Lerp(text, 0.12),
			Track = element:Lerp(text, 0.2),
			ToggleBorder = element:Lerp(text, 0.1),
			Notification = bg:Lerp(text, 0.05),
			Input = dark and bg:Lerp(BLACK, 0.18) or bg:Lerp(WHITE, 0.8),
			InputBorder = dark and bg:Lerp(BLACK, 0.35) or bg:Lerp(text, 0.18),
			Divider = dark and bg:Lerp(BLACK, 0.3) or bg:Lerp(text, 0.1),
			Border = dark and bg:Lerp(BLACK, 0.5) or bg:Lerp(text, 0.2),
			TabHover = bg:Lerp(text, 0.05),
		}
		for key, value in derived do
			if not explicit[key] and not overrides[key] then
				Theme[key] = value
			end
		end
	end
	if overrides.Text then
		Theme.SubText = text:Lerp(bg, 0.35)
		Theme.Placeholder = text:Lerp(bg, 0.55)
		Theme.ToggleBorder = text:Lerp(bg, 0.55)
	end

	for key, value in overrides do
		Theme[key] = value
	end
	local outline = overrides.Outline
	if outline then
		Theme.Border, Theme.ElementBorder, Theme.Divider = outline, outline, outline
		Theme.InputBorder, Theme.ToggleBorder = outline, outline
	end
	Theme.Outline = outline or Theme.ElementBorder

	Theme.Raised = dark and Theme.Element:Lerp(WHITE, 0.12) or WHITE
	Theme.ElementPress = dark and Theme.Element:Lerp(text, 0.1) or Theme.Element:Lerp(BLACK, 0.05)
	Theme.InputHover = Theme.Input:Lerp(text, 0.05)
	Theme.InputBorderHover = Theme.InputBorder:Lerp(text, 0.22)
	Theme.TrackHover = Theme.Track:Lerp(text, 0.08)
	Theme.AccentText = ContrastText(Theme.Accent)
end

BuildTheme(UbunLuaU.ThemeName)

local FontFamily, WeightName, WeightLabel, FontAt, BuildFonts, ApplyTypography, SetTextSize, SetFace
do
	local ExtraFonts = {
		Montserrat = "rbxasset://fonts/families/Montserrat.json",
	}
	local FontSourceByName: { [string]: string } = {}
	local FamilyCache: { [string]: string } = {}
	local FaceCache: { [string]: Font } = {}
	local WeightOrder: { string } = {}

	local function Spaced(name: string): string
		return (string.gsub(name, "(%l)(%u)", "%1 %2"))
	end

	local function RegisterFont(name: string, source: string)
		if not FontSourceByName[name] then
			insert(UbunLuaU.FontNames, name)
		end
		FontSourceByName[name] = source
		FamilyCache[name] = nil
	end

	local weights = Enum.FontWeight:GetEnumItems()
	table.sort(weights, function(x, y)
		return x.Value < y.Value
	end)
	clear(UbunLuaU.FontWeights)
	for _, item in ipairs(weights) do
		insert(WeightOrder, item.Name)
		insert(UbunLuaU.FontWeights, Spaced(item.Name))
	end

	function FontFamily(name)
		if typeof(name) == "Font" then
			return name.Family
		end
		if typeof(name) == "EnumItem" then
			name = name.Name
		end
		if type(name) == "number" then
			return "rbxassetid://" .. name
		end
		if type(name) ~= "string" or name == "" then
			return nil
		end
		local cached = FamilyCache[name]
		if cached then
			return cached
		end
		local source = FontSourceByName[name] or name
		if string.find(source, "^rbxasset") then
			FamilyCache[name] = source
			return source
		end
		local ok, font = pcall(function()
			return Font.fromEnum(Enum.Font[(string.gsub(source, "[%s%-]", ""))])
		end)
		local family = ok and font and font.Family or nil
		FamilyCache[name] = family
		return family
	end

	function WeightName(weight)
		if typeof(weight) == "EnumItem" then
			weight = weight.Name
		end
		if type(weight) ~= "string" then
			return nil
		end
		local compact = lower((string.gsub(weight, "%s", "")))
		for index, name in ipairs(WeightOrder) do
			if lower(name) == compact then
				return name, index
			end
		end
		return nil
	end

	function WeightLabel(weight)
		return Spaced(WeightName(weight) or "Regular")
	end

	function FontAt(family: string, weight: string): Font
		local key = family .. "|" .. weight
		local face = FaceCache[key]
		if not face then
			local ok, font = pcall(Font.new, family, Enum.FontWeight[weight])
			face = ok and font or Font.fromEnum(Enum.Font.Gotham)
			FaceCache[key] = face
		end
		return face
	end

	function BuildFonts()
		local _, base = WeightName(UbunLuaU.FontWeight)
		local regular = find(WeightOrder, "Regular")
		base = base or regular
		for offset, role in ipairs({ "Regular", "Medium", "SemiBold", "Bold" }) do
			Fonts[role] = FontAt(UbunLuaU.Font, WeightOrder[clamp(base + offset - 1, 1, #WeightOrder)])
		end
	end

	function ApplyTypography()
		for instance, entry in FontRegistry do
			if instance.Parent == nil then
				FontRegistry[instance] = nil
			else
				local ok, face = pcall(entry.Face or function() end)
				instance.FontFace = ok and typeof(face) == "Font" and face or Fonts[entry.Weight] or Fonts.Regular
				instance.TextSize = floor(entry.Size * TextScale + 0.5)
				Hide.Fit(instance, entry)
			end
		end
	end

	function SetTextSize(label, size)
		if FontRegistry[label] then
			FontRegistry[label].Size = size
		end
		label.TextSize = floor(size * TextScale + 0.5)
	end

	function SetFace(label, getter)
		local entry = FontRegistry[label]
		if not entry then
			return
		end
		entry.Face = getter
		local ok, face = pcall(getter)
		if ok and typeof(face) == "Font" then
			label.FontFace = face
		end
	end

	local families: { [string]: string } = {}
	for _, item in ipairs(Enum.Font:GetEnumItems()) do
		local ok, font = pcall(Font.fromEnum, item)
		if ok and font then
			local current = families[font.Family]
			if not current or #item.Name < #current then
				families[font.Family] = item.Name
			end
		end
	end
	for family, name in families do
		RegisterFont(Spaced(name), family)
	end
	for name, source in ExtraFonts do
		RegisterFont(name, source)
	end
	table.sort(UbunLuaU.FontNames)

	function UbunLuaU:AddFont(name: string, source: string | number): boolean
		local family = FontFamily(source)
		if not family then
			return false
		end
		RegisterFont(name, family)
		table.sort(self.FontNames)
		self:_CatalogChanged()
		return true
	end
end
UbunLuaU.Font = FontFamily(UbunLuaU.FontName) or Font.fromEnum(Enum.Font.Gotham).Family
BuildFonts()

local function Text(parent, text, size, weight, color, props)
	local label = Create("TextLabel", {
		BackgroundTransparency = 1,
		Text = text or "",
		TextSize = size or 14,
		Weight = weight or "Regular",
		TextXAlignment = XALIGN.Left,
		Parent = parent,
	})
	for key, value in props or {} do
		label[key] = value
	end
	Bind(label, { TextColor3 = color or "Text" })
	return label
end

local function Corner(parent, radius)
	if typeof(radius) == "UDim" then
		return Create("UICorner", { CornerRadius = radius, Parent = parent })
	end
	local corner = Create("UICorner", { CornerRadius = udim(0, floor(radius * Roundness + 0.5)), Parent = parent })
	CornerRegistry[corner] = radius
	return corner
end

local function Stroke(parent, color)
	local stroke = Create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Parent = parent })
	Bind(stroke, { Color = color or "ElementBorder" })
	return stroke
end

local function Padding(parent, top, right, bottom, left)
	return Create("UIPadding", {
		PaddingTop = udim(0, top or 0),
		PaddingRight = udim(0, right or top or 0),
		PaddingBottom = udim(0, bottom or top or 0),
		PaddingLeft = udim(0, left or right or top or 0),
		Parent = parent,
	})
end

local function List(parent, padding, direction, hAlign, vAlign)
	return Create("UIListLayout", {
		Padding = udim(0, padding or 0),
		FillDirection = direction or Enum.FillDirection.Vertical,
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

local function Line(parent, x1, y1, x2, y2, thickness, color)
	local dx, dy = x2 - x1, y2 - y1
	local bar = Create("Frame", {
		Name = "Line",
		AnchorPoint = vector2(0.5, 0.5),
		Position = fromOffset((x1 + x2) / 2, (y1 + y2) / 2),
		Size = fromOffset(math.sqrt(dx * dx + dy * dy) + thickness, thickness),
		Rotation = math.deg(math.atan2(dy, dx)),
		ZIndex = parent.ZIndex,
		Parent = parent,
	})
	Corner(bar, PILL)
	Bind(bar, { BackgroundColor3 = color or "SubText" })
	return bar
end

local Icon
do
	function Icon(kind, parent, size, color, props)
		local box = Create("Frame", { Name = kind, BackgroundTransparency = 1, Size = fromOffset(size, size), Parent = parent })
		for key, value in props or {} do
			box[key] = value
		end
		local thickness = max(1.5, floor(size / 7 + 0.5))
		for _, path in ipairs(UbunLuaU.Enums.Glyphs[kind]) do
			Line(box, path[1] * size, path[2] * size, path[3] * size, path[4] * size, thickness, color)
		end
		if kind ~= "ChevronRight" then
			MirrorSkip[box] = "children"
		end
		return box
	end
end

local function ResolveImage(icon: (string | number)?): string
	if type(icon) == "number" or (type(icon) == "string" and icon:match("^%d+$")) then
		return "rbxassetid://" .. icon
	end
	if type(icon) == "string" and not icon:find("^rbx") and not icon:find("^http") then
		local load = (type(getcustomasset) == "function" and getcustomasset)
			or (type(getsynasset) == "function" and getsynasset)
			or (type(syn) == "table" and syn.getcustomasset)
		if type(load) == "function" then
			local ok, asset = pcall(load, icon)
			if ok and asset then
				return asset
			end
		end
	end
	return icon or ""
end
UbunLuaU.ResolveImage = ResolveImage

local NewSurface
do
	local Surface = {}
	Surface.__index = Surface

	local CornerSpots = {
		TopLeft = { 0, 0, 0, 0, 0, 0 },
		TopRight = { 1, -1, 0, 0, -1, 0 },
		BottomLeft = { 0, 0, 1, -1, 0, -1 },
		BottomRight = { 1, -1, 1, -1, -1, -1 },
	}

	function NewSurface(parent, props)
		local surface = setmetatable({ Radius = props.Radius, Corners = props.Corners }, Surface)
		local frame = Create("Frame", {
			Name = props.Name,
			BackgroundTransparency = 1,
			Position = props.Position or udim2(),
			Size = props.Size,
			Parent = parent,
		})
		local function paint(piece)
			Bind(piece, { BackgroundColor3 = props.Color })
			BindAlpha(piece, "BackgroundTransparency", props.Alpha)
			return piece
		end
		surface.Middle = paint(Create("Frame", { Name = "Middle", Parent = frame }))
		surface.Top = paint(Create("Frame", { Name = "Top", Parent = frame }))
		surface.Bottom = paint(Create("Frame", { Name = "Bottom", Parent = frame }))
		for name in CornerSpots do
			local clip = Create("Frame", { Name = name, BackgroundTransparency = 1, ClipsDescendants = true, Parent = frame })
			local disc = paint(Create("Frame", { Name = "Disc", Parent = clip }))
			surface[name] = { Clip = clip, Disc = disc, Round = Create("UICorner", { Parent = disc }) }
		end
		surface.Frame = frame
		surface:Layout()
		insert(Surfaces, surface)
		return surface
	end

	function Surface:Layout()
		local r = floor(self.Radius * Roundness + 0.5)
		Set(self.Middle, { Position = fromOffset(0, r), Size = udim2(1, 0, 1, -2 * r) })
		Set(self.Top, { Position = fromOffset(r, 0), Size = udim2(1, -2 * r, 0, r) })
		Set(self.Bottom, { Position = udim2(0, r, 1, -r), Size = udim2(1, -2 * r, 0, r) })
		for name, spot in CornerSpots do
			local corner = self[name]
			Set(corner.Clip, { Position = udim2(spot[1], spot[2] * r, spot[3], spot[4] * r), Size = fromOffset(r, r) })
			Set(corner.Disc, { Position = fromOffset(spot[5] * r, spot[6] * r), Size = fromOffset(r * 2, r * 2) })
			corner.Round.CornerRadius = udim(0, self.Corners[name] and r or 0)
		end
	end
end

local function IsPointer(input)
	return input.UserInputType == INPUT.MouseButton1 or input.UserInputType == INPUT.Touch
end

local function IsTouchInput(): boolean
	return UserInputService:GetLastInputType() == INPUT.Touch
end

local function TrackPress(button: GuiObject, onChange: (pressed: boolean) -> ())
	button.InputBegan:Connect(function(input)
		if IsPointer(input) then
			onChange(true)
		end
	end)
	button.InputEnded:Connect(function(input)
		if IsPointer(input) then
			onChange(false)
		end
	end)
end

local HoverActive = {}
local LastMouse = vector2(-1, -1)
local Pulse = { Jobs = {} }

do
	local queue = {}

	function Pulse.Step(dt: number)
		local jobs = Pulse.Jobs
		clear(queue)
		for job in jobs do
			insert(queue, job)
		end
		for _, job in ipairs(queue) do
			if jobs[job] then
				local ok, err = pcall(job, dt)
				if not ok then
					jobs[job] = nil
					warn("[Ubun-LuaU] Animation error: " .. tostring(err))
				end
			end
		end
		local connection = Pulse.Connection
		if connection and next(jobs) == nil then
			connection:Disconnect()
			Connections[connection] = nil
			Pulse.Connection = nil
		end
	end
end

function Pulse.Add(job: (dt: number) -> ())
	Pulse.Jobs[job] = true
	if not Pulse.Connection then
		Pulse.Connection = Connect(RunService.Heartbeat, Pulse.Step)
	end
end

function Pulse.Remove(job)
	Pulse.Jobs[job] = nil
end

local function IsShown(gui)
	local current = gui
	while current and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return current ~= nil and current ~= Hide.Bin
end

local Hover
do
	local function CheckHover()
		local active, m, isShown = HoverActive, LastMouse, IsShown
		for gui, leave in active do
			local p, s = gui.AbsolutePosition, gui.AbsoluteSize
			local x, y = m.X, m.Y
			if not gui.Parent or x < p.X or y < p.Y or x > p.X + s.X or y > p.Y + s.Y or not isShown(gui) then
				leave()
			end
		end
		if next(active) == nil then
			Pulse.Remove(CheckHover)
		end
	end

	function Hover(gui, onEnter, onLeave)
		local hovering = false
		local function leave()
			if hovering then
				hovering = false
				HoverActive[gui] = nil
				onLeave()
			end
		end
		gui.MouseEnter:Connect(function()
			if hovering or IsTouchInput() then
				return
			end
			hovering = true
			HoverActive[gui] = leave
			Pulse.Add(CheckHover)
			onEnter()
		end)
		gui.MouseLeave:Connect(leave)
	end
end

local function HoverFade(button: GuiObject, shown: number?, onLeave: (() -> ())?)
	Hover(button, function()
		Tween(button, { BackgroundTransparency = shown or 0 }, 0.15)
	end, function()
		if onLeave then
			onLeave()
		end
		Tween(button, { BackgroundTransparency = 1 }, 0.2)
	end)
end

local function FirstLetter(text: string): string
	return string.upper(string.match(text, utf8.charpattern) or "")
end

local function ResolveChoice(values: { any }, value: any): any
	if type(value) == "number" and not find(values, value) then
		return values[value]
	end
	return value
end

local function Field(instance, isActive, focusBox)
	local hovered = false
	if focusBox == nil and instance:IsA("TextBox") then
		focusBox = instance
	end
	local function active()
		return (isActive and isActive()) or (focusBox and focusBox:IsFocused()) or false
	end
	Bind(instance, {
		BackgroundColor3 = function()
			return (hovered or active()) and Theme.InputHover or Theme.Input
		end,
	})
	BindAlpha(instance, "BackgroundTransparency", function()
		return clamp(Clearness() * 0.4, 0, 0.9)
	end)
	local stroke = Stroke(instance, function()
		if active() then
			return Theme.Accent
		end
		return hovered and Theme.InputBorderHover or Theme.InputBorder
	end)
	Bind(stroke, {
		Thickness = function()
			return active() and 2 or 1
		end,
	})
	local function refresh()
		Refresh(instance, 0.15)
		Refresh(stroke, 0.15)
	end
	Hover(instance, function()
		hovered = true
		refresh()
	end, function()
		hovered = false
		refresh()
	end)
	if focusBox then
		focusBox.Focused:Connect(refresh)
		focusBox.FocusLost:Connect(refresh)
	end
	return stroke
end

local function FitLabels(element, control, gap: number?)
	local function fit()
		local width = control.AbsoluteSize.X / max(element.Window:GetScale(), 0.01)
		if width > 0 then
			local offset = -floor(width + (gap or 12) + 0.5)

			if abs(element.Labels.Size.X.Offset - offset) > 1 then
				element.Labels.Size = udim2(1, offset, 0, 0)
			end
		end
	end
	control:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Schedule(fit, fit)
	end)
	fit()
end

local function Roll(state, label, ghost, text: string, home: UDim2, shift: number, animate: boolean)
	state.Token = (state.Token or 0) + 1
	local token = state.Token
	local now = clock()
	local rapid = now - (state.At or 0) < 0.3
	state.At = now
	if not animate or not UbunLuaU.Animations then
		ghost.Visible = false
		label.Text = text
		Set(label, { Position = home, TextTransparency = 0 })
		return
	end
	local offset = fromOffset(0, shift)
	ghost.Text = label.Text
	Set(ghost, {
		Position = udim2(home.X.Scale, home.X.Offset, home.Y.Scale, label.Position.Y.Offset),
		TextTransparency = label.TextTransparency,
	})
	ghost.Visible = true
	label.Text = text
	Set(label, { Position = home + offset, TextTransparency = 1 })
	local _, leaving = Tween(ghost, { Position = home - offset, TextTransparency = 1 }, 0.22)
	local function arrive()
		if token ~= state.Token then
			return
		end
		local _, arriving = Tween(label, { Position = home, TextTransparency = 0 }, 0.28)
		delay(arriving, function()
			if token == state.Token then
				ghost.Visible = false
			end
		end)
	end
	if rapid then
		arrive()
	else
		delay(leaving * 0.45, arrive)
	end
end

local ActiveDrag
local Keybinds = {}
local KeyListener, KeyListenerOwner

local function EndDrag(expected)
	local drag = ActiveDrag
	if not drag or (expected and drag ~= expected) then
		return
	end
	ActiveDrag = nil
	if drag.Watch then
		drag.Watch:Disconnect()
	end
	if drag.End then
		local ok, err = pcall(drag.End)
		if not ok then
			warn("[Ubun-LuaU] Drag error: " .. tostring(err))
		end
	end
end

local function BeginDrag(input, onMove, onEnd)
	EndDrag()
	local drag = { Input = input, Mouse = input.UserInputType == INPUT.MouseButton1, Move = onMove, End = onEnd }
	ActiveDrag = drag

	pcall(function()
		drag.Watch = input.Changed:Connect(function()
			local state = input.UserInputState
			if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				EndDrag(drag)
			end
		end)
	end)
	if onMove then
		onMove(input.Position)
	end
end

do
	local function InputName(input)
		if input.UserInputType == INPUT.Keyboard then
			return input.KeyCode.Name
		end
		return input.UserInputType.Name
	end

	pcall(function()
		Connect(GuiService:GetPropertyChangedSignal("PreferredTransparency"), function()
			PreferredTransparency = GuiService.PreferredTransparency
			ApplyAlpha()
		end)
		Connect(GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"), function()
			UbunLuaU:SetAnimations(not GuiService.ReducedMotionEnabled)
		end)
	end)

	Connect(UserInputService.InputChanged, function(input)
		local mouse = input.UserInputType == INPUT.MouseMovement
		if mouse then
			local position = input.Position
			LastMouse = vector2(position.X, position.Y)
		end
		local drag = ActiveDrag
		if drag and drag.Mouse and mouse then

			local ok, down = pcall(UserInputService.IsMouseButtonPressed, UserInputService, INPUT.MouseButton1)
			if ok and not down then
				EndDrag(drag)
				return
			end
		end
		if drag and drag.Move and ((drag.Mouse and mouse) or input == drag.Input) then
			drag.Move(input.Position)
		end
	end)

	Connect(UserInputService.InputBegan, function(input, processed)
		if UbunLuaU.Unloaded then
			return
		end
		if KeyListener then
			local kind = input.UserInputType
			if kind == INPUT.Keyboard or kind == INPUT.MouseButton1 or kind == INPUT.MouseButton2
				or kind == INPUT.MouseButton3 or kind == INPUT.Touch then
				local listener = KeyListener
				KeyListener, KeyListenerOwner = nil, nil
				listener(input)
			end
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.UserInputType == INPUT.Keyboard then
			for _, window in ipairs(UbunLuaU.Windows) do
				if window.ToggleKey and input.KeyCode == window.ToggleKey then
					window:Toggle()
				end
			end
		end
		if not processed then
			local name = InputName(input)
			for keybind in clone(Keybinds) do
				keybind:_Handle(name, true)
			end
		end
	end)

	Connect(UserInputService.WindowFocusReleased, function()
		EndDrag()
	end)

	Connect(UserInputService.InputEnded, function(input)
		local drag = ActiveDrag
		if drag and (input == drag.Input or (drag.Mouse and input.UserInputType == INPUT.MouseButton1)) then
			EndDrag(drag)
		end
		if UbunLuaU.Unloaded or KeyListener then
			return
		end
		local name = InputName(input)
		for keybind in clone(Keybinds) do
			keybind:_Handle(name, false)
		end
	end)
end

local Gui
local Notices = { Count = 0 }

local NotifyTop, PlaceNotifications, ExternalScale, SyncNotifyScale, EnsureGui

Notices.Spots = {
	TopLeft = { 0, 0, "Top left" }, Top = { 0.5, 0, "Top middle" }, TopRight = { 1, 0, "Top right" },
	BottomLeft = { 0, 1, "Bottom left" }, BottomCenter = { 0.5, 1, "Bottom middle" }, BottomRight = { 1, 1, "Bottom right" },
}

local Peers = {}
do
	local TOP_ORDER = 2147483647
	local env = shared
	if type(getgenv) == "function" then
		local ok, result = pcall(getgenv)
		if ok and type(result) == "table" then
			env = result
		end
	end
	local hub = env.UbunLuaUHub
	if type(hub) ~= "table" then
		hub = { Slots = {} }
		env.UbunLuaUHub = hub
	end

	local function contains(object, point: Vector2): boolean
		if not object or not object.Visible then
			return false
		end
		local p, s = object.AbsolutePosition, object.AbsoluteSize
		return point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y
	end

	local function each(callback)
		for _, peer in hub.Slots do
			pcall(callback, peer)
		end
	end

	function Peers.Slot(): number
		return Peers.Self and Peers.Self.Slot or 1
	end

	function Peers.Order(): number
		local me = Peers.Self
		return (not me or me.Front) and TOP_ORDER or TOP_ORDER - 1
	end

	function Peers.Focus()
		each(function(peer)
			peer.SetFront(peer == Peers.Self)
		end)
	end

	function Peers.Relayout(after: number)
		each(function(peer)
			if peer.Slot > after then
				peer.Relayout()
			end
		end)
	end

	function Peers.Owns(point: Vector2): boolean
		local me = Peers.Self
		if not me or me.Front then
			return true
		end
		for _, peer in hub.Slots do
			if peer.Front then
				local ok, inside = pcall(peer.Contains, point)
				if ok and inside then
					return false
				end
			end
		end
		return true
	end

	function Peers.Press(point: Vector2)
		local me = Peers.Self
		if me and not me.Front and me.Contains(point) and Peers.Owns(point) then
			Peers.Focus()
		end
	end

	function Peers.Below(spot: string, top: boolean, offset: number): number
		local mine = Peers.Slot()
		local result = top and offset or 0
		each(function(peer)

			local theirs = peer.AtTop == true and "Top" or peer.AtTop == false and "BottomRight" or peer.AtTop
			if peer.Slot < mine and theirs == spot then
				if top then
					result = max(result, peer.Bottom)
				elseif peer.Height > 0 then
					result += peer.Height + 8
				end
			end
		end)
		return result
	end

	function Peers.Report(top: string, height: number, bottom: number)
		local me = Peers.Self
		if me and (me.AtTop ~= top or me.Height ~= height or me.Bottom ~= bottom) then
			me.AtTop, me.Height, me.Bottom = top, height, bottom
			Peers.Relayout(me.Slot)
		end
	end

	function Peers.Join()
		if Peers.Self then
			return
		end
		local slot = 1
		while hub.Slots[slot] do
			slot += 1
		end
		local me = { Slot = slot, Front = true, AtTop = true, Height = 0, Bottom = 0 }
		function me.SetFront(front: boolean)
			me.Front = front
			if Gui then
				Gui.DisplayOrder = Peers.Order()
			end
		end
		function me.Relayout()
			defer(function()
				if Peers.Self == me then
					PlaceNotifications()
				end
			end)
		end
		function me.Contains(point: Vector2): boolean
			for _, window in ipairs(UbunLuaU.Windows) do
				if (window.Visible and contains(window.Main, point)) or contains(window.ToggleButton, point) then
					return true
				end
			end
			return false
		end
		hub.Slots[slot] = me
		Peers.Self = me
		Peers.Focus()
	end

	function Peers.TakeCursor(): boolean
		local me = Peers.Self
		if not me or (hub.Cursor and hub.Cursor ~= me and not me.Front) then
			return false
		end
		hub.Cursor = me
		if hub.Icon == nil then
			hub.Icon = UserInputService.MouseIconEnabled
		end
		UserInputService.MouseIconEnabled = false
		return true
	end

	function Peers.DropCursor()
		if Peers.Self and hub.Cursor == Peers.Self then
			hub.Cursor = nil
			if hub.Icon ~= nil then
				UserInputService.MouseIconEnabled = hub.Icon
				hub.Icon = nil
			end
		end
	end

	function Peers.Leave()
		local me = Peers.Self
		if not me then
			return
		end
		Peers.DropCursor()
		hub.Slots[me.Slot] = nil
		Peers.Self = nil
		if me.Front then
			local last
			for _, peer in hub.Slots do
				if not last or peer.Slot > last.Slot then
					last = peer
				end
			end
			if last then
				pcall(last.SetFront, true)
			end
		end
		Peers.Relayout(0)
	end
end
do
	local Targets: { { Name: string, Get: () -> Instance } } = {
		{ Name = "CoreGui", Get = function()
			return Service("CoreGui")
		end },
		{ Name = "gethui", Get = function()
			return gethui()
		end },
		{ Name = "PlayerGui", Get = function()
			return LocalPlayer:WaitForChild("PlayerGui")
		end },
	}

	local MIN_DEPTH, MAX_DEPTH = 15, 30

	local function BuildFolders()
		Hide.Root = Create("Folder", {})
		Hide.Leaf = Hide.Root
		for _ = 2, Hide.Rng:NextInteger(MIN_DEPTH, MAX_DEPTH) do
			Hide.Leaf = Create("Folder", { Parent = Hide.Leaf })
		end
	end

	local function Mount(gui: ScreenGui): boolean
		for _, target in ipairs(Targets) do
			local ok = pcall(function()
				gui.Parent = Hide.Leaf
				Hide.Root.Parent = target.Get()
			end)
			if ok and Hide.Root.Parent then
				UbunLuaU.GuiParentName = target.Name
				return true
			end
		end
		return false
	end

	local function KeepOnTop(gui: ScreenGui)
		local function enforce(property: string, wanted: () -> any)
			Connect(gui:GetPropertyChangedSignal(property), function()
				local value = wanted()
				if Gui == gui and (gui :: any)[property] ~= value then
					(gui :: any)[property] = value
				end
			end)
		end
		enforce("DisplayOrder", Peers.Order)
		enforce("Enabled", function()
			return true
		end)
		Connect(gui.AncestryChanged, function()
			defer(function()
				if not UbunLuaU.Unloaded and Gui == gui and (gui.Parent ~= Hide.Leaf or not Hide.Root.Parent) then
					Mount(gui)
				end
			end)
		end)
	end

	function Notices.Spot(value: string?): string
		local name = value or UbunLuaU.NotificationPosition
		if name == "Bottom" then
			return "BottomRight"
		end
		return Notices.Spots[name] and name or "Top"
	end

	function NotifyTop()
		return Notices.Spots[Notices.Spot()][2] == 0
	end

	local function NotifyOffset()
		for _, window in ipairs(UbunLuaU.Windows) do
			local pill = window.ToggleButton
			if window._pillShown and pill and pill.Position.Y.Scale == 0 and pill.Position.Y.Offset < 240 then
				return pill.Position.Y.Offset + pill.Size.Y.Offset * window.BaseScale + 8
			end
		end
		return 10
	end

	function PlaceNotifications()
		if not Notices.Holder then
			return
		end
		local spot = Notices.Spot()
		local x, y = Notices.Spots[spot][1], Notices.Spots[spot][2]
		local top = y == 0
		local height = Notices.List.AbsoluteContentSize.Y
		local offset = NotifyOffset()

		if top and x ~= 0.5 then
			offset = max(offset, GuiService:GetGuiInset().Y + 4)
		end
		local below = Peers.Below(spot, top, offset)
		local margin = 16 - 32 * x
		local target = udim2(x, margin, y, top and below or -16 - below)
		if Notices.Target ~= target then
			local first = Notices.Target == nil
			Notices.Target = target
			Set(Notices.Holder, { AnchorPoint = vector2(x, y) })
			Tween(Notices.Holder, { Position = target }, first and 0 or 0.3)
			for _, child in ipairs(Notices.Holder:GetChildren()) do
				if child:IsA("Frame") then
					child.LayoutOrder = top and -abs(child.LayoutOrder) or abs(child.LayoutOrder)
				end
			end
		end
		Notices.List.VerticalAlignment = top and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom
		Notices.List.HorizontalAlignment = Enum.HorizontalAlignment[x == 0 and "Left" or x == 1 and "Right" or "Center"]
		Peers.Report(spot, height, height > 0 and below + height + 8 or (top and offset or 0))
	end

	function ExternalScale()
		for _, window in ipairs(UbunLuaU.Windows) do
			if not window.Destroyed then
				return window.BaseScale
			end
		end
		return IsMobile and 0.9 or 1
	end

	function SyncNotifyScale()
		if not Notices.Scale then
			return
		end
		local scale, width = ExternalScale(), Gui.AbsoluteSize.X
		if width > 0 then
			scale = min(scale, (width - 20) / 360)
		end
		Notices.Scale.Scale = max(scale, 0.3)
	end

	function EnsureGui()
		if Gui and Gui.Parent then
			return Gui
		end
		Peers.Join()
		Gui = Create("ScreenGui", {
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			DisplayOrder = Peers.Order(),
		})
		for property, value in {
			ScreenInsets = Enum.ScreenInsets.None,
			ClipToDeviceSafeArea = false,
			SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
			OnTopOfCoreBlur = true,
		} do
			pcall(function()
				(Gui :: any)[property] = value
			end)
		end
		pcall(function()
			if syn and syn.protect_gui then
				syn.protect_gui(Gui)
			elseif protect_gui then
				protect_gui(Gui)
			end
		end)
		BuildFolders()
		Mount(Gui)
		KeepOnTop(Gui)

		Notices.Holder = Create("Frame", {
			Name = "Notifications",
			BackgroundTransparency = 1,
			Size = udim2(0, 360, 1, -32),
			ZIndex = 100,
			Parent = Gui,
		})
		MirrorSkip[Notices.Holder] = "self"
		Notices.Scale = Create("UIScale", { Parent = Notices.Holder })
		Notices.List = List(Notices.Holder, 8)
		Notices.Target = nil
		Connect(Notices.List:GetPropertyChangedSignal("AbsoluteContentSize"), PlaceNotifications)
		Connect(UserInputService.InputBegan, function(input)
			if input.UserInputType == INPUT.MouseButton1 or input.UserInputType == INPUT.Touch then
				Peers.Press(vector2(input.Position.X, input.Position.Y))
			end
		end)
		PlaceNotifications()
		SyncNotifyScale()

		Connect(Gui:GetPropertyChangedSignal("AbsoluteSize"), function()
			for _, window in ipairs(UbunLuaU.Windows) do
				window:_UpdateScale()
			end
			SyncNotifyScale()
		end)
		return Gui
	end
end

local function AutoCanvas(window, frame: ScrollingFrame, content: Instance, property: string, extra: number)
	local function update()

		if not window.Gui or not frame:IsDescendantOf(window.Gui) then
			return
		end
		local scale = max(window.UIScale.Scale, 0.01)
		local height = math.ceil((content :: any)[property].Y / scale + extra - 0.01)
		if frame.CanvasSize.Y.Offset ~= height then
			frame.CanvasSize = fromOffset(0, height)
		end
	end
	local function queue()
		Schedule(update, update)
	end
	content:GetPropertyChangedSignal(property):Connect(queue)
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(queue)
	frame:GetPropertyChangedSignal("Visible"):Connect(queue)
	frame.AncestryChanged:Connect(queue)
	queue()
end

local Tooltip = { Token = 0 }

local function ShowTooltip(text, position)
	if not text or text == "" or not Gui or not Gui.Parent then
		return nil
	end
	if not Tooltip.Group then
		Tooltip.Group = Create("CanvasGroup", {
			Name = "Tooltip",
			BackgroundTransparency = 1,
			Size = fromOffset(0, 0),
			AutomaticSize = AUTO.XY,
			ZIndex = 200,
			Visible = false,
			Parent = Gui,
		})
		Padding(Tooltip.Group, 1)
		Tooltip.Scale = Create("UIScale", { Parent = Tooltip.Group })
		local body = Create("Frame", {
			Name = "Body",
			Size = fromOffset(0, 0),
			AutomaticSize = AUTO.XY,
			BackgroundTransparency = 0.05,
			ZIndex = 200,
			Parent = Tooltip.Group,
		})
		Bind(body, { BackgroundColor3 = "Notification" })
		Stroke(body, "Border")
		Corner(body, 6)
		Padding(body, 6, 10, 6, 10)
		Tooltip.Label = Text(body, "", 12, "Regular", "Text", {
			Size = fromOffset(0, 0),
			AutomaticSize = AUTO.XY,
			TextWrapped = true,
			ZIndex = 201,
		})
		Create("UISizeConstraint", { MaxSize = vector2(240, math.huge), Parent = Tooltip.Label })
	end
	Tooltip.Token += 1
	Tooltip.Label.Text = text
	local scale = ExternalScale()
	Tooltip.Scale.Scale = scale
	local origin, view = Gui.AbsolutePosition, Gui.AbsoluteSize
	local function place()
		local size = Tooltip.Group.AbsoluteSize
		Tooltip.Group.Position = fromOffset(
			clamp(position.X - origin.X + 14, 4, max(view.X - size.X - 4, 4)),
			clamp(position.Y - origin.Y + 16, 4, max(view.Y - size.Y - 4, 4))
		)
	end
	Tooltip.Group.Visible = true
	place()
	defer(place)
	Tooltip.Group.GroupTransparency = 1
	Tween(Tooltip.Group, { GroupTransparency = 0 }, 0.15)
	return Tooltip.Token
end

local function HideTooltip(token)
	if not Tooltip.Group or (token ~= nil and token ~= Tooltip.Token) then
		return
	end
	Tooltip.Token += 1
	local current = Tooltip.Token
	local _, time = Tween(Tooltip.Group, { GroupTransparency = 1 }, 0.12)
	delay(time, function()
		if current == Tooltip.Token and Tooltip.Group then
			Tooltip.Group.Visible = false
		end
	end)
end

function UbunLuaU:Notify(config: (NotifyConfig | string)?)
	if self.Unloaded then
		return
	end
	EnsureGui()
	if type(config) == "string" then
		config = { Title = "Notification", Content = config }
	end
	config = config or {}
	Notices.Count += 1

	local notification = { Closed = false }
	local duration = config.Duration
	if duration == nil then
		duration = 5
	end

	local spot = Notices.Spots[Notices.Spot()]
	local hidden = spot[1] == 0.5 and fromOffset(0, spot[2] == 0 and -14 or 14) or fromOffset(spot[1] == 0 and -36 or 36, 0)

	local wrap = Create("Frame", {
		Name = "Notification",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		LayoutOrder = NotifyTop() and -Notices.Count or Notices.Count,
		Parent = Notices.Holder,
	})
	local fader = Create("CanvasGroup", {
		Name = "Fader",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Position = hidden,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		Parent = wrap,
	})
	MirrorSkip[fader] = "self"
	Padding(fader, 1)
	local card = Create("Frame", { Name = "Card", Size = udim2(1, 0, 0, 0), AutomaticSize = AUTO.Y, Active = true, Parent = fader })
	Corner(card, 12)
	Stroke(card, "Border")
	Bind(card, { BackgroundColor3 = "Notification" })
	local swipe = { At = 0 }
	local function swiping()
		return swipe.Active or clock() - swipe.At < 0.15
	end
	BindAlpha(card, "BackgroundTransparency", function()
		return clamp(Clearness() * 0.5, 0, 0.9)
	end)
	Padding(card, 12, 12, 12, 52)

	local function typeColor()
		return Theme[config.Type or ""] or Theme.Accent
	end
	local badge = Create("Frame", { Name = "Icon", Position = fromOffset(-40, 0), Size = fromOffset(28, 28), Parent = card })
	Corner(badge, PILL)
	Bind(badge, { BackgroundColor3 = typeColor })
	local glyph = UbunLuaU.Enums.NotificationGlyphs[config.Type or ""] or "Info"
	Icon(glyph, badge, 14, "AccentText", { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(0.5, 0.5) })

	local stack = Create("Frame", {
		Name = "Stack",
		BackgroundTransparency = 1,
		Size = udim2(1, -24, 0, 0),
		AutomaticSize = AUTO.Y,
		Parent = card,
	})
	List(stack, 3)
	Text(stack, config.Title or "Notification", 14, "Bold", "Text", {
		Size = udim2(1, 0, 0, 18),
		AutomaticSize = AUTO.Y,
		TextWrapped = true,
		LayoutOrder = 1,
	})
	if config.Content then
		Text(stack, config.Content, 13, "Regular", "SubText", {
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextWrapped = true,
			RichText = true,
			LayoutOrder = 2,
		})
	end
	if config.SubContent then
		Text(stack, config.SubContent, 12, "Regular", "Placeholder", {
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextWrapped = true,
			LayoutOrder = 3,
		})
	end

	if config.Buttons then
		local actions = Create("Frame", {
			Name = "Actions",
			BackgroundTransparency = 1,
			Size = udim2(1, 24, 0, 0),
			AutomaticSize = AUTO.Y,
			LayoutOrder = 4,
			Parent = stack,
		})
		Padding(actions, 4, 0, 0, 0)
		List(actions, 6, Enum.FillDirection.Horizontal).Wraps = true
		for index, action in ipairs(config.Buttons) do
			local primary = action.Style == "Primary" or (action.Style == nil and index == 1)
			local hovered = false
			local button = Create("TextButton", {
				Name = "Action",
				Size = fromOffset(0, 26),
				AutomaticSize = AUTO.X,
				LayoutOrder = index,
				Parent = actions,
			})
			Create("UISizeConstraint", { MinSize = vector2(64, 26), Parent = button })
			Padding(button, 0, 12, 0, 12)
			List(button, 0, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
			Corner(button, PILL)
			Bind(button, {
				BackgroundColor3 = function()
					local base = primary and Theme.Accent or Theme.Element
					return hovered and (primary and Lighten(base, 0.12) or Theme.ElementHover) or base
				end,
			})
			if not primary then
				Stroke(button, "ElementBorder")
			end
			Text(button, action.Title or "OK", 12, "Medium", primary and "AccentText" or "Text", {
				Size = fromScale(0, 1),
				AutomaticSize = AUTO.X,
				TextXAlignment = XALIGN.Center,
			})
			Hover(button, function()
				hovered = true
				Refresh(button, 0.15)
			end, function()
				hovered = false
				Refresh(button, 0.2)
			end)
			button.Activated:Connect(function()
				if notification.Closed or swiping() then
					return
				end
				SafeCall({ Type = "NotificationButton", Title = action.Title or "OK", Tab = { Title = "Notification" } }, action.Callback)
				if not action.KeepOpen then
					notification:Close()
				end
			end)
		end
	end

	local fill
	if duration and duration > 0 then
		local row = Create("Frame", {
			Name = "Progress",
			BackgroundTransparency = 1,
			Size = udim2(1, 24, 0, 8),
			LayoutOrder = 5,
			Parent = stack,
		})
		local track = Create("Frame", {
			AnchorPoint = vector2(0, 1),
			Position = fromScale(0, 1),
			Size = udim2(1, 0, 0, 2),
			Parent = row,
		})
		Corner(track, PILL)
		Bind(track, { BackgroundColor3 = "Divider" })
		fill = Create("Frame", { Size = fromScale(1, 1), Parent = track })
		Corner(fill, PILL)
		Bind(fill, { BackgroundColor3 = typeColor })
	end

	local closeSize = IsMobile and 28 or 22
	local close = Create("TextButton", {
		Name = "Close",
		AnchorPoint = vector2(1, 0),
		Position = udim2(1, 4, 0, -2),
		Size = fromOffset(closeSize, closeSize),
		BackgroundTransparency = 1,
		Parent = card,
	})
	Corner(close, 6)
	Bind(close, { BackgroundColor3 = "ElementHover" })
	Icon("Close", close, 10, "SubText", { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(0.5, 0.5) })
	HoverFade(close)

	local function scale()
		return max(Notices.Scale.Scale, 0.01)
	end
	local function measure()
		return fader.AbsoluteSize.Y / scale()
	end

	local timer = { Left = duration, Token = 0 }
	local hovered, held = false, false
	local function pause()
		if not timer.Started then
			return
		end
		timer.Token += 1
		timer.Left = max(timer.Left - (clock() - timer.Started), 1)
		timer.Started = nil
		if timer.Tween then
			timer.Tween:Cancel()
		end
	end
	local function resume()
		if not fill or not notification.Shown or notification.Closed or timer.Started or hovered or held then
			return
		end
		timer.Started = clock()
		timer.Token += 1
		local token = timer.Token
		timer.Tween = TweenService:Create(fill, newTweenInfo(timer.Left, Enum.EasingStyle.Linear), { Size = fromScale(0, 1) })
		timer.Tween:Play()
		delay(timer.Left, function()
			if token == timer.Token then
				notification:Close()
			end
		end)
	end

	function notification:Close(direction)
		if self.Closed then
			return
		end
		self.Closed = true
		timer.Token += 1
		local target = hidden
		if direction then
			target = fromOffset(direction * (fader.AbsoluteSize.X / scale() + 24), 0)
		end
		local _, time = Tween(fader, { Position = target, GroupTransparency = 1 }, direction and 0.22 or 0.25)
		delay(time, function()
			local _, shrink = Tween(wrap, { Size = udim2(1, 0, 0, 0) }, 0.22)
			delay(shrink, function()
				wrap:Destroy()
			end)
		end)
	end

	Hover(card, function()
		hovered = true
		pause()
	end, function()
		hovered = false
		resume()
	end)

	card.InputBegan:Connect(function(input)
		if notification.Closed or not IsPointer(input) then
			return
		end
		local startX = input.Position.X
		local width = max(fader.AbsoluteSize.X, 1)
		local offset, samples = 0, {}
		held = true
		pause()
		BeginDrag(input, function(position)
			local dx = position.X - startX
			if not swipe.Active and abs(dx) < 8 then
				return
			end
			swipe.Active = true
			offset = dx
			insert(samples, { clock(), dx })
			if #samples > 4 then
				remove(samples, 1)
			end
			fader.Position = fromOffset(dx / scale(), 0)
			fader.GroupTransparency = clamp(abs(dx) / width, 0, 0.85)
		end, function()
			held = false
			if not swipe.Active then
				resume()
				return
			end
			swipe.Active = false
			swipe.At = clock()
			local speed = 0
			local first, last = samples[1], samples[#samples]
			if first and last ~= first and last[1] > first[1] then
				speed = (last[2] - first[2]) / (last[1] - first[1])
			end
			local direction = offset >= 0 and 1 or -1
			if abs(offset) > width * 0.35 or (abs(speed) > 700 and math.sign(speed) == direction) then
				notification:Close(direction)
			else
				Tween(fader, { Position = fromOffset(0, 0), GroupTransparency = 0 }, 0.3)
				resume()
			end
		end)
	end)

	close.Activated:Connect(function()
		if not swiping() then
			notification:Close()
		end
	end)
	local function resizeWrap()
		if notification.Shown and not notification.Closed then
			wrap.Size = udim2(1, 0, 0, measure())
		end
	end
	fader:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Schedule(resizeWrap, resizeWrap)
	end)

	spawn(function()
		task.wait()
		if notification.Closed or not wrap.Parent then
			return
		end
		notification.Shown = true
		Tween(wrap, { Size = udim2(1, 0, 0, measure()) }, 0.3)
		Tween(fader, { Position = fromOffset(0, 0), GroupTransparency = 0 }, 0.35)
		resume()
	end)

	Adopt(wrap)
	return notification
end

local Element = {}
Element.__index = Element

function Element._Edges(corner, top, bottom)
	CornerRegistry[corner] = { top, bottom }
	local upper = udim(0, floor(top * Roundness + 0.5))
	local lower = udim(0, floor(bottom * Roundness + 0.5))
	pcall(function()
		corner.TopLeftRadius = upper
		corner.TopRightRadius = upper
		corner.BottomLeftRadius = lower
		corner.BottomRightRadius = lower
	end)
end

local function Class()
	local class = setmetatable({}, { __index = Element })
	class.__index = class
	return class
end

local Button, Toggle, Slider, Dropdown = Class(), Class(), Class(), Class()
local Input, Keybind, ColorPicker, Paragraph = Class(), Class(), Class(), Class()
local Segmented, Progress, Stepper = Class(), Class(), Class()

local function NextOrder(container)
	container._order = (container._order or 0) + 1
	return container._order
end

local function SetScrolling(element, enabled)
	local page = element.Container.Page
	if page then
		page.ScrollingEnabled = enabled
	end
end

local function Register(element)
	Adopt(element.Frame)
	element.Window._elements[element] = true
	if element.Flag then
		UbunLuaU.Options[element.Flag] = element
		UbunLuaU.Flags[element.Flag] = element:_FlagValue()
	end
end

local function Card(container, opts: ElementOptions, kind: string, clickable: boolean)
	local element = setmetatable({
		Type = kind,
		Title = opts.Title or kind,
		Description = opts.Description or opts.Desc or opts.Content,
		Tooltip = opts.Tooltip,
		Callback = opts.Callback,
		Container = container,
		Window = container.Window,
		Tab = container.Tab or container,
		Flag = opts.Flag,
		Save = opts.Save ~= false,
		Style = opts.Style,
		Boxed = container.Boxed == true,
		Locked = false,
		Hovered = false,
		Pressed = false,
		_changed = {},
	}, Element)
	local boxed = element.Boxed
	local styled = element.Style == "Primary" or element.Style == "Danger"

	local frame = Create("Frame", {
		Name = kind,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		ClipsDescendants = true,
		LayoutOrder = NextOrder(container),
		Parent = container.Holder,
	})
	element._corner = Corner(frame, (boxed or container.Owner) and 8 or 12)
	element.Stroke = Stroke(frame, function()
		if element.Style == "Primary" then
			return Theme.Accent
		elseif element.Style == "Danger" then
			return Theme.Error
		end
		return Theme.ElementBorder
	end)
	Bind(frame, {
		BackgroundColor3 = function()
			local base, hover, press = Theme.Element, Theme.ElementHover, Theme.ElementPress
			if styled then
				base = element.Style == "Primary" and Theme.Accent or Theme.Error
				hover, press = Lighten(base, 0.12), Darken(base, 0.1)
			end
			return element.Pressed and press or (element.Hovered and hover or base)
		end,
	})
	if boxed then
		element.Stroke.Enabled = false
		Bind(frame, {
			BackgroundTransparency = function()
				return (styled or element.Hovered or element.Pressed) and 0 or 1
			end,
		})
		element._separator = Create("Frame", { Name = "Separator", Size = udim2(1, 0, 0, 1), ZIndex = 2, Parent = frame })
		Bind(element._separator, { BackgroundColor3 = "Divider" })
		insert(container._cards, element)
	else
		BindAlpha(frame, "BackgroundTransparency", function()
			return clamp(Theme.ElementTransparency + Clearness() * 0.6, 0, 0.95)
		end)
	end

	local stack = Create("Frame", {
		Name = "Stack",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		Parent = frame,
	})
	List(stack, 0)

	local header = Create(clickable and "TextButton" or "Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		LayoutOrder = 1,
		Parent = stack,
	})
	Padding(header, 12, 14, opts._padBottom or 12, 14)

	local tipInside, tipId, tipToken = false, 0, nil
	local tipPosition = vector2(0, 0)
	header.InputChanged:Connect(function(input)
		if input.UserInputType == INPUT.MouseMovement then
			tipPosition = vector2(input.Position.X, input.Position.Y)
		end
	end)
	header.MouseEnter:Connect(function()
		if IsTouchInput() or not element.Tooltip then
			return
		end
		tipInside = true
		tipId += 1
		local id = tipId
		delay(0.45, function()
			if id == tipId and tipInside then
				tipToken = ShowTooltip(element.Tooltip, tipPosition)
			end
		end)
	end)
	header.MouseLeave:Connect(function()
		tipInside = false
		tipId += 1
		if tipToken then
			HideTooltip(tipToken)
			tipToken = nil
		end
	end)
	header.InputBegan:Connect(function(input)
		if input.UserInputType ~= INPUT.Touch or not element.Tooltip then
			return
		end
		tipId += 1
		local id = tipId
		local position = vector2(input.Position.X, input.Position.Y)
		delay(0.5, function()
			if id == tipId then
				local token = ShowTooltip(element.Tooltip, position)
				delay(2.5, function()
					HideTooltip(token)
				end)
			end
		end)
	end)
	header.InputEnded:Connect(function(input)
		if input.UserInputType == INPUT.Touch then
			tipId += 1
		end
	end)

	local labels = Create("Frame", {
		Name = "Labels",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		Parent = header,
	})
	List(labels, 2)
	local function textColor(fallback)
		return function()
			if element.Style == "Primary" then
				return Theme.AccentText
			elseif element.Style == "Danger" then
				return WHITE
			end
			return Theme[fallback]
		end
	end
	element.TitleLabel = Text(labels, element.Title, 14, "Medium", textColor("Text"), {
		Size = udim2(1, 0, 0, 18),
		AutomaticSize = AUTO.Y,
		TextWrapped = true,
		LayoutOrder = 1,
	})
	element.DescLabel = Text(labels, element.Description or "", 12, "Regular", textColor("SubText"), {
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		TextWrapped = true,
		RichText = true,
		LayoutOrder = 2,
		Visible = (element.Description or "") ~= "",
	})
	if styled then
		element.DescLabel.TextTransparency = 0.25
	end

	element.Frame, element.Stack, element.Header, element.Labels = frame, stack, header, labels
	if boxed then
		container:_QueueSeparators()
	end
	return element
end

local function Interactive(element, onClick)
	local header = element.Header
	local function setPressed(state)
		if element.Pressed == state then
			return
		end
		element.Pressed = state
		Refresh(element.Frame, state and 0.08 or 0.2)
		if element._OnPress then
			element._OnPress()
		end
	end
	Hover(header, function()
		element.Hovered = true
		Refresh(element.Frame, 0.15)
		if element._OnHover then
			element._OnHover()
		end
	end, function()
		element.Hovered = false
		Refresh(element.Frame, 0.2)
		setPressed(false)
		if element._OnHover then
			element._OnHover()
		end
	end)
	header.InputBegan:Connect(function(input)
		if element.Locked or not IsPointer(input) then
			return
		end
		setPressed(true)
		if input.UserInputType == INPUT.Touch then
			delay(0.45, function()
				setPressed(false)
			end)
		end
	end)
	header.InputEnded:Connect(function(input)
		if IsPointer(input) then
			setPressed(false)
		end
	end)
	header.Activated:Connect(function(input)
		if not element.Locked then
			onClick(input)
		end
	end)
end

function Element:SetTitle(text)
	self.Title = text
	self.TitleLabel.Text = text
	return self
end

function Element:SetDesc(text)
	self.Description = text
	self.DescLabel.Text = text or ""
	self.DescLabel.Visible = (text or "") ~= ""
	return self
end
Element.SetDescription = Element.SetDesc

function Element:SetTooltip(text)
	self.Tooltip = text
	return self
end

function Element:SetVisible(visible)
	self._hidden = visible == false
	self.Frame.Visible = not self._hidden
	if self.Container._UpdateSeparators then
		self.Container:_UpdateSeparators()
	end
	if self.Window._query ~= "" then
		self.Window:_Filter(self.Window._query)
	end
	return self
end

function Element:SetCallback(callback)
	self.Callback = callback
	return self
end

function Element:OnChanged(callback)
	insert(self._changed, callback)
	return self
end

function Element:_FlagValue()
	return self.Value
end

function Element:_Emit(...)
	if self.Flag then
		UbunLuaU.Flags[self.Flag] = self:_FlagValue()
	end
	SafeCall(self, self.Callback, ...)
	for _, callback in ipairs(self._changed) do
		SafeCall(self, callback, ...)
	end
end

function Element:_Quiet()
	if self.Flag then
		UbunLuaU.Flags[self.Flag] = self:_FlagValue()
	end
end

function Element:Lock(reason)
	self.Locked = true
	if not self._lock then
		self._lock = Create("TextButton", {
			Name = "Lock",
			Size = fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 20,
			Parent = self.Frame,
		})
		Bind(self._lock, { BackgroundColor3 = "Background" })
		self._lockCorner = Corner(self._lock, (self.Boxed or self.Container.Owner) and 8 or 12)
		if self._edgeTop then
			Element._Edges(self._lockCorner, self._edgeTop, self._edgeBottom)
		end
		self._lockLabel = Text(self._lock, "", 12, "Medium", "SubText", {
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -14, 0.5, 0),
			Size = udim2(0.6, 0, 0, 16),
			TextXAlignment = XALIGN.Right,
			TextTransparency = 1,
			ZIndex = 21,
		})
	end
	self._lock.Visible = true
	self._lockLabel.Text = "🔒  " .. tostring(reason or "Locked")
	Tween(self._lock, { BackgroundTransparency = 0.3 }, 0.2)
	Tween(self._lockLabel, { TextTransparency = 0 }, 0.2)
	return self
end

function Element:Unlock()
	self.Locked = false
	if self._lock then
		local cover = self._lock
		Tween(self._lockLabel, { TextTransparency = 1 }, 0.15)
		local _, time = Tween(cover, { BackgroundTransparency = 1 }, 0.2)
		delay(time, function()
			if not self.Locked then
				cover.Visible = false
			end
		end)
	end
	return self
end

function Element:_Track(signal: RBXScriptSignal, callback: Callback)
	self._connections = self._connections or {}
	insert(self._connections, Connect(signal, callback))
end

function Element:_Release()
	for _, connection in ipairs(self._connections or {}) do
		connection:Disconnect()
		Connections[connection] = nil
	end
	self._connections = nil
end

function Element:Destroy()
	self:_Release()
	HideTooltip()
	if self.Flag and UbunLuaU.Options[self.Flag] == self then
		UbunLuaU.Options[self.Flag] = nil
		UbunLuaU.Flags[self.Flag] = nil
	end
	Keybinds[self] = nil
	self.Window._elements[self] = nil
	self.Frame:Destroy()
	local cards = self.Container._cards
	if cards and find(cards, self) then
		remove(cards, find(cards, self))
		self.Container:_UpdateSeparators()
	end
end

local Container = {}

function Container._Chickens(holder, height: number?, changed: (() -> ())?)
	local label = Text(holder, "Nobody here but us chickens!", 13, "Regular", "SubText", {
		Size = udim2(1, 0, 0, height or 44),
		TextWrapped = true,
		TextXAlignment = XALIGN.Center,
		LayoutOrder = 2147483647,
	})
	local watched, shown = {}, 0

	holder.ChildAdded:Connect(function(child)
		if child == label or not child:IsA("GuiObject") then
			return
		end
		local visible = child.Visible
		local entry = { Visible = visible }
		watched[child] = entry
		if visible then
			shown += 1
			label.Visible = false
		end
		if changed then
			changed()
		end
		entry.Connection = child:GetPropertyChangedSignal("Visible"):Connect(function()
			if entry.Visible ~= child.Visible then
				entry.Visible = child.Visible
				shown += if entry.Visible then 1 else -1
				label.Visible = shown == 0
				if changed then
					changed()
				end
			end
		end)
	end)

	holder.ChildRemoved:Connect(function(child)
		local entry = watched[child]
		if not entry then
			return
		end
		watched[child] = nil
		entry.Connection:Disconnect()
		if entry.Visible then
			shown -= 1
			label.Visible = shown == 0
		end
		if changed then
			changed()
		end
	end)

	return label
end

function Container:AddButton(a, b)
	local opts = Args(a, b)
	local element = setmetatable(Card(self, opts, "Button", true), Button)
	element.SubButtons = {}
	element.Expanded = false
	element.Labels.Size = udim2(1, -26, 0, 0)

	local body = Create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		ClipsDescendants = true,
		LayoutOrder = 2,
		Parent = element.Stack,
	})
	element._guide = Create("Frame", { Name = "Guide", Position = fromOffset(22, 0), Size = fromOffset(1, 0), Parent = body })
	Bind(element._guide, { BackgroundColor3 = "Divider" })
	local list = Create("Frame", {
		Name = "List",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		Parent = body,
	})
	Padding(list, 1, 14, 12, 32)
	List(list, 2)
	element.Body, element.SubList = body, list
	element:_SetIcon("ChevronRight")

	Interactive(element, function()
		if #element.SubButtons > 0 then
			element:SetExpanded(not element.Expanded)
		end
		element:_Emit()
	end)
	for _, sub in ipairs(opts.SubButtons or {}) do
		element:AddSubButton(sub)
	end
	if opts.Expanded then
		element:SetExpanded(true, true)
	end
	element.Window._elements[element] = true
	Adopt(element.Frame)
	return element
end

function Button:_SetIcon(kind)
	if self._iconKind == kind then
		return
	end
	if self._icon then
		self._icon:Destroy()
	end
	self._iconKind = kind
	self._icon = Icon(kind, self.Header, 14, function()
		if self.Style == "Primary" then
			return Theme.AccentText
		elseif self.Style == "Danger" then
			return WHITE
		end
		return Theme.SubText
	end, {
		AnchorPoint = vector2(1, 0.5),
		Position = udim2(1, 0, 0.5, 0),
		Rotation = (kind == "ChevronDown" and self.Expanded) and 180 or 0,
	})
end

function Button:_Layout(instant)
	local count = #self.SubButtons
	local rows = count * 30 + max(count - 1, 0) * 2
	self._guide.Size = fromOffset(1, max(rows - 15, 0))
	local height = (self.Expanded and count > 0) and (rows + 13) or 0
	Tween(self.Body, { Size = udim2(1, 0, 0, height) }, instant and 0 or 0.35)
end

function Button:SetExpanded(state, instant)
	self.Expanded = state and #self.SubButtons > 0
	self:_Layout(instant)
	if self._iconKind == "ChevronDown" then
		Tween(self._icon, { Rotation = self.Expanded and 180 or 0 }, instant and 0 or 0.3)
	end
	return self
end

function Button:Expand()
	return self:SetExpanded(true)
end

function Button:Collapse()
	return self:SetExpanded(false)
end

function Button:Fire()
	self:_Emit()
	return self
end

local SubButton = {}
SubButton.__index = SubButton

function Button:AddSubButton(a, b)
	local opts = Args(a, b)
	local parent = self
	local sub = setmetatable({ Title = opts.Title or "Button", Callback = opts.Callback, Parent = parent, Pressed = false, Type = "SubButton", Tab = parent.Tab, Container = parent.Container }, SubButton)

	local row = Create("Frame", {
		Name = "SubButton",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 30),
		LayoutOrder = #self.SubButtons + 1,
		Parent = self.SubList,
	})
	local tick = Create("Frame", {
		Name = "Tick",
		AnchorPoint = vector2(0, 0.5),
		Position = udim2(0, -10, 0.5, 0),
		Size = fromOffset(7, 1),
		Parent = row,
	})
	Bind(tick, { BackgroundColor3 = "Divider" })

	local button = Create("TextButton", {
		Name = "Button",
		Size = fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = row,
	})
	Corner(button, 6)
	Bind(button, {
		BackgroundColor3 = function()
			return sub.Pressed and Theme.ElementPress or Theme.ElementHover
		end,
	})
	sub.TitleLabel = Text(button, sub.Title, 13, "Medium", "Text", {
		Position = fromOffset(10, 0),
		Size = udim2(1, -20, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if opts.Description then
		sub.TitleLabel.Size = udim2(0.55, -10, 1, 0)
		sub.DescLabel = Text(button, opts.Description, 12, "Regular", "SubText", {
			AnchorPoint = vector2(1, 0),
			Position = udim2(1, -10, 0, 0),
			Size = udim2(0.45, -10, 1, 0),
			TextXAlignment = XALIGN.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end

	Hover(button, function()
		Tween(button, { BackgroundTransparency = 0 }, 0.15)
	end, function()
		sub.Pressed = false
		Refresh(button, 0.2)
		Tween(button, { BackgroundTransparency = 1 }, 0.2)
	end)
	TrackPress(button, function(pressed)
		sub.Pressed = pressed
		Refresh(button, pressed and 0.08 or 0.2)
	end)
	button.Activated:Connect(function()
		if not parent.Locked then
			SafeCall(sub, sub.Callback)
		end
	end)

	sub.Frame, sub.Button = row, button
	insert(self.SubButtons, sub)
	Adopt(row)
	self:_SetIcon("ChevronDown")
	self:_Layout()
	return sub
end

function SubButton:SetTitle(text)
	self.Title = text
	self.TitleLabel.Text = text
	return self
end

function SubButton:SetCallback(callback)
	self.Callback = callback
	return self
end

function SubButton:Fire()
	SafeCall(self, self.Callback)
	return self
end

function SubButton:Destroy()
	local list = self.Parent.SubButtons
	remove(list, find(list, self))
	self.Frame:Destroy()
	if #list == 0 then
		self.Parent.Expanded = false
		self.Parent:_SetIcon("ChevronRight")
	end
	self.Parent:_Layout()
end

function Container:AddButtonGroup(opts)
	opts = opts or {}
	local buttons = opts.Buttons or (opts[1] and opts) or {}
	local count = max(#buttons, 1)
	local gap = 6
	local holder = Create("Frame", {
		Name = "ButtonGroup",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, (opts.Height or 34) + (self.Boxed and 24 or 0)),
		LayoutOrder = NextOrder(self),
		Parent = self.Holder,
	})
	if self.Boxed then
		Padding(holder, 12, 14, 12, 14)
	end
	List(holder, gap, Enum.FillDirection.Horizontal)
	local group = { Frame = holder, Buttons = {} }

	for index, config in ipairs(buttons) do
		local state = { Hovered = false, Pressed = false }
		local primary = config.Style == "Primary"
		local button = Create("TextButton", {
			Name = "Button",
			Size = udim2(1 / count, -gap * (count - 1) / count, 1, 0),
			ClipsDescendants = true,
			LayoutOrder = index,
			Parent = holder,
		})
		Corner(button, 6)
		Stroke(button, primary and "Accent" or "ElementBorder")
		Bind(button, {
			BackgroundColor3 = function()
				local base = primary and Theme.Accent or Theme.Element
				if state.Pressed then
					return primary and Darken(base, 0.1) or Theme.ElementPress
				end
				return state.Hovered and (primary and Lighten(base, 0.12) or Theme.ElementHover) or base
			end,
		})
		BindAlpha(button, "BackgroundTransparency", function()
			return clamp(Theme.ElementTransparency + Clearness() * 0.6, 0, 0.95)
		end)
		local label = Text(button, config.Title or ("Button " .. index), 13, "Medium", primary and "AccentText" or "Text", {
			Size = fromScale(1, 1),
			TextXAlignment = XALIGN.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		Hover(button, function()
			state.Hovered = true
			Refresh(button, 0.15)
		end, function()
			state.Hovered, state.Pressed = false, false
			Refresh(button, 0.2)
		end)
		TrackPress(button, function(pressed)
			state.Pressed = pressed
			Refresh(button, pressed and 0.08 or 0.2)
		end)
		local source = { Type = "Button", Title = label.Text, Tab = self.Tab or self, Container = self }
		button.Activated:Connect(function()
			SafeCall(source, config.Callback)
		end)
		group.Buttons[index] = {
			Button = button,
			SetTitle = function(_, text)
				label.Text = text
				source.Title = text
			end,
		}
	end

	function group:SetVisible(visible)
		self._hidden = visible == false
		holder.Visible = not self._hidden
	end
	function group:Destroy()
		holder:Destroy()
	end
	insert((self.Tab or self)._misc, group)
	Adopt(holder)
	return group
end

function Container:AddToggle(a, b)
	local opts = Args(a, b)
	local element = setmetatable(Card(self, opts, "Toggle", true), Toggle)
	element.Value = opts.Default == true or opts.Value == true
	element.Kind = opts.Style == "Checkbox" and "Checkbox" or "Switch"
	element.Style = nil
	element.Labels.Size = udim2(1, element.Kind == "Checkbox" and -32 or -66, 0, 0)
	local header = element.Header

	if element.Kind == "Checkbox" then
		local box = Create("Frame", {
			Name = "Checkbox",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = fromOffset(20, 20),
			Parent = header,
		})
		Corner(box, 5)
		Bind(box, {
			BackgroundColor3 = function()
				return element.Value and Theme.Accent or (element.Hovered and Theme.InputHover or Theme.Input)
			end,
		})
		local stroke = Stroke(box, function()
			return element.Value and Theme.Accent or Theme.ToggleBorder
		end)
		local mark = Icon("Check", box, 20, "AccentText", { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(0.5, 0.5) })
		local markScale = Create("UIScale", { Scale = 0, Parent = mark })
		element._Render = function(instant)
			local time = instant and 0 or 0.22
			Refresh(box, time)
			Refresh(stroke, time)
			RefreshTree(mark, time)
			Tween(markScale, { Scale = element.Value and 1 or 0 }, instant and 0 or 0.3)
		end
	else
		local span, rest, stretch = 54, 28, 32
		local track = Create("Frame", {
			Name = "Switch",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = fromOffset(span, 24),
			Parent = header,
		})
		Corner(track, PILL)
		Bind(track, {
			BackgroundColor3 = function()
				return element.Value and Theme.Accent or (element.Hovered and Theme.TrackHover or Theme.Track)
			end,
		})
		local stroke = Stroke(track, function()
			return element.Value and Theme.Accent or Theme.ToggleBorder
		end)
		for index, mark in ipairs({ "I", "O" }) do
			local side = index - 1
			Text(track, mark, 12, "Bold", index == 1 and "AccentText" or "SubText", {
				AnchorPoint = vector2(0.5, 0.5),
				Position = udim2(side, (1 - 2 * side) * (span - rest) / 2, 0.5, 0),
				Size = fromOffset(span - rest, 24),
				TextXAlignment = XALIGN.Center,
			})
		end
		local knob = Create("Frame", {
			Name = "Knob",
			AnchorPoint = vector2(0, 0.5),
			Position = udim2(0, 2, 0.5, 0),
			Size = fromOffset(rest, 20),
			Parent = track,
		})
		Corner(knob, PILL)
		Bind(knob, { BackgroundColor3 = "Knob" })
		element._Render = function(instant)
			local time = instant and 0 or 0.25
			local width = element.Pressed and stretch or rest
			local x = element.Value and (span - 2 - width) or 2
			if element._dragX then
				x, time = clamp(element._dragX, 2, span - 2 - width), 0.06
			end
			Tween(knob, { Position = udim2(0, x, 0.5, 0), Size = fromOffset(width, 20) }, time)
			Refresh(track, time)
			Refresh(stroke, time)
		end
		element._OnPress = function()
			element._Render()
		end
		header.InputBegan:Connect(function(input)
			if element.Locked or not IsPointer(input) then
				return
			end
			local point, p, s = input.Position, track.AbsolutePosition, track.AbsoluteSize
			if point.X < p.X - 12 or point.X > p.X + s.X + 12 or point.Y < p.Y - 12 or point.Y > p.Y + s.Y + 12 then
				return
			end
			local start = vector2(point.X, point.Y)
			local from = element.Value and span - 2 - stretch or 2
			local factor = max(element.Window:GetScale(), 0.01)
			local dragging, abandoned = false, false
			BeginDrag(input, function(position)
				if abandoned then
					return
				end
				local dx, dy = position.X - start.X, position.Y - start.Y
				if not dragging then
					if abs(dy) >= 8 and abs(dy) > abs(dx) then
						abandoned = true
						return
					end
					if abs(dx) < 6 then
						return
					end
					dragging = true
					element.Dragging = true
					SetScrolling(element, false)
				end
				element._dragX = from + (Mirrored[track] and -dx or dx) / factor
				element._Render()
			end, function()
				if not dragging then
					return
				end
				SetScrolling(element, true)
				local x = element._dragX or from
				element._dragX = nil
				element.Dragging = false
				element.Pressed = false
				element._dragEnded = clock()
				Refresh(element.Frame, 0.2)
				local value = x > (span - stretch) / 2
				if value ~= element.Value then
					element:SetValue(value)
				else
					element._Render()
				end
			end)
		end)
	end

	element._OnHover = function()
		element._Render()
	end
	Interactive(element, function()
		if element.Dragging or clock() - (element._dragEnded or 0) < 0.3 then
			return
		end
		element:SetValue(not element.Value)
	end)
	Register(element)
	element._Render(true)
	return element
end

function Toggle:AddSubOptions()
	if self.SubOptions then
		return self.SubOptions
	end
	local body = Create("Frame", {
		Name = "SubOptions",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = self.Value and AUTO.Y or AUTO.None,
		ClipsDescendants = true,
		LayoutOrder = 2,
		Visible = self.Value,
		Parent = self.Stack,
	})
	local inner = Create("Frame", { Name = "Inner", BackgroundTransparency = 1, Size = udim2(1, 0, 0, 0), AutomaticSize = AUTO.Y, Parent = body })
	Padding(inner, 1, 12, 12, 12)
	local list = Create("Frame", { Name = "List", BackgroundTransparency = 1, Size = udim2(1, 0, 0, 0), AutomaticSize = AUTO.Y, Parent = inner })
	List(list, 8)
	self.SubOptions = setmetatable({
		Window = self.Window,
		Tab = self.Tab,
		Page = self.Container.Page,
		Holder = list,
		Owner = self,
		_cards = {},
	}, { __index = Container })
	Container._Chickens(list, 28)
	self._subBody, self._subInner, self._subToken = body, inner, 0
	Adopt(body)
	return self.SubOptions
end

function Toggle:_ShowSubOptions()
	local body = self._subBody
	if not body then
		return
	end
	self._subToken += 1
	local token, open = self._subToken, self.Value
	if open then
		body.Visible = true
	end
	local height = floor(self._subInner.AbsoluteSize.Y / self.Window:GetScale() + 0.5)
	body.AutomaticSize = AUTO.None
	if open then
		body.Size = udim2(1, 0, 0, 0)
		local _, time = Tween(body, { Size = udim2(1, 0, 0, height) }, 0.35)
		delay(time, function()
			if token == self._subToken and self.Value then
				body.AutomaticSize = AUTO.Y
				body.Size = udim2(1, 0, 0, 0)
			end
		end)
	else
		body.Size = udim2(1, 0, 0, height)
		local _, time = Tween(body, { Size = udim2(1, 0, 0, 0) }, 0.3)
		delay(time, function()
			if token == self._subToken and not self.Value then
				body.Visible = false
			end
		end)
	end
end

function Toggle:SetValue(value, silent)
	value = value and true or false
	if value == self.Value then
		return self
	end
	self.Value = value
	self._Render()
	self:_ShowSubOptions()
	if silent then
		self:_Quiet()
	else
		self:_Emit(value)
	end
	return self
end

function Toggle:Toggle()
	return self:SetValue(not self.Value)
end

function Toggle:_Save()
	return self.Value
end

function Toggle:_Load(value)
	self:SetValue(value == true)
end

function Container:AddSlider(a, b)
	local opts = Args(a, b)
	opts._padBottom = 4
	local element = setmetatable(Card(self, opts, "Slider", false), Slider)
	element.Min = opts.Min or 0
	element.Max = opts.Max or 100
	element.Increment = opts.Increment or opts.Step
	element.Decimals = opts.Rounding or (element.Increment and Decimals(element.Increment)) or 0
	element.Suffix = opts.Suffix or ""
	element.Finished = opts.Finished == true
	element.Value = element:_Clean(opts.Default or opts.Value or element.Min)

	local box = Create("TextBox", {
		Name = "Value",
		AnchorPoint = vector2(1, 0.5),
		Position = udim2(1, 0, 0.5, 0),
		Size = fromOffset(40, 24),
		AutomaticSize = AUTO.X,
		ClearTextOnFocus = false,
		Weight = "Medium",
		TextSize = 12,
		TextXAlignment = XALIGN.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = element.Header,
	})
	Create("UISizeConstraint", { MaxSize = vector2(96, 24), Parent = box })
	Corner(box, 6)
	Field(box)
	Padding(box, 0, 7, 0, 7)
	Bind(box, { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" })
	element.Labels.Size = udim2(1, -108, 0, 0)
	FitLabels(element, box)

	local rail = Create("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 28),
		LayoutOrder = 2,
		Parent = element.Stack,
	})
	Padding(rail, 0, 14, 10, 14)
	local track = Create("Frame", {
		Name = "Track",
		AnchorPoint = vector2(0, 0.5),
		Position = fromScale(0, 0.5),
		Size = udim2(1, 0, 0, 4),
		Parent = rail,
	})
	Corner(track, PILL)
	Bind(track, { BackgroundColor3 = "Track" })
	local fill = Create("Frame", { Name = "Fill", Size = fromScale(0, 1), Parent = track })
	Corner(fill, PILL)
	Bind(fill, { BackgroundColor3 = "Accent" })
	local knob = Create("Frame", {
		Name = "Knob",
		AnchorPoint = vector2(0.5, 0.5),
		Position = fromScale(0, 0.5),
		Size = fromOffset(18, 18),
		ZIndex = 2,
		Parent = track,
	})
	Corner(knob, PILL)
	Stroke(knob, "ElementBorder")
	Bind(knob, { BackgroundColor3 = "Knob" })
	local hit = Create("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		AnchorPoint = vector2(0, 0.5),
		Position = udim2(0, -8, 0.5, 0),
		Size = udim2(1, 16, 0, 28),
		ZIndex = 3,
		Parent = track,
	})
	element._fill, element._knob, element._box = fill, knob, box

	local hovered = false
	local grips
	local function gripColor()
		return Darken(Theme.Knob, 0.3)
	end
	local function sizeKnob()
		local held = element.Dragging
		local size = hovered and 20 or 18
		Tween(knob, { Size = held and fromOffset(26, 18) or fromOffset(size, size) }, 0.2)
		if held and not grips then
			grips = {}
			for index = -1, 1 do
				local grip = Create("Frame", {
					Name = "Grip",
					AnchorPoint = vector2(0.5, 0.5),
					Position = udim2(0.5, index * 4, 0.5, 0),
					Size = fromOffset(2, 8),
					BackgroundTransparency = 1,
					ZIndex = 2,
					Parent = knob,
				})
				Corner(grip, PILL)
				Bind(grip, { BackgroundColor3 = gripColor })
				insert(grips, grip)
			end
		end
		if grips then
			for _, grip in grips do
				Tween(grip, { BackgroundTransparency = held and 0 or 1 }, 0.15)
			end
		end
	end
	Hover(hit, function()
		hovered = true
		sizeKnob()
	end, function()
		hovered = false
		sizeKnob()
	end)

	local function update(position)
		local x, width = track.AbsolutePosition.X, track.AbsoluteSize.X
		if width > 0 then
			local ratio = clamp((position.X - x) / width, 0, 1)
			if Mirrored[track] then
				ratio = 1 - ratio
			end
			element:SetValue(element.Min + (element.Max - element.Min) * ratio, false, true)
		end
	end

	hit.InputBegan:Connect(function(input)
		if element.Locked or not IsPointer(input) then
			return
		end
		element.Dragging = true
		element._dragStart = element.Value
		SetScrolling(element, false)
		sizeKnob()
		BeginDrag(input, update, function()
			element.Dragging = false
			SetScrolling(element, true)
			sizeKnob()
			if element.Finished and element.Value ~= element._dragStart then
				element:_Emit(element.Value)
			end
		end)
	end)

	box.Focused:Connect(function()
		box.Text = format("%." .. element.Decimals .. "f", element.Value)
	end)
	box.FocusLost:Connect(function()
		local number = tonumber((box.Text:gsub("[^%d%.%-]", "")))
		if number and not element.Locked then
			element:SetValue(number)
		end
		box.Text = element:_Format()
	end)

	Register(element)
	element:_Render(true)
	return element
end

function Slider:_Clean(value)
	local low, high = min(self.Min, self.Max), max(self.Min, self.Max)
	value = clamp(tonumber(value) or self.Min, low, high)
	if self.Increment and self.Increment > 0 then
		value = clamp(self.Min + floor((value - self.Min) / self.Increment + 0.5) * self.Increment, low, high)
	end
	local factor = 10 ^ self.Decimals
	return floor(value * factor + 0.5) / factor
end

function Slider:_Format()
	return format("%." .. self.Decimals .. "f", self.Value) .. self.Suffix
end

function Slider:_Render(instant, dragging)
	local range = self.Max - self.Min
	local ratio = range ~= 0 and (self.Value - self.Min) / range or 0
	local time = instant and 0 or (dragging and 0.08 or 0.25)
	Tween(self._fill, { Size = fromScale(ratio, 1) }, time)
	Tween(self._knob, { Position = fromScale(ratio, 0.5) }, time)
	if not self._box:IsFocused() then
		self._box.Text = self:_Format()
	end
end

function Slider:SetValue(value, silent, dragging)
	value = self:_Clean(value)
	if value == self.Value then
		return self
	end
	self.Value = value
	self:_Render(false, dragging)
	if silent or (dragging and self.Finished) then
		self:_Quiet()
	else
		self:_Emit(value)
	end
	return self
end

function Slider:SetMin(value)
	self.Min = value
	self.Value = self:_Clean(self.Value)
	self:_Render()
	return self
end

function Slider:SetMax(value)
	self.Max = value
	self.Value = self:_Clean(self.Value)
	self:_Render()
	return self
end

function Slider:_Save()
	return self.Value
end

function Slider:_Load(value)
	if type(value) == "number" then
		self:SetValue(value)
	end
end

do
	local function IsArray(t)
		return #t > 0 and t[1] ~= true
	end

	local PlayerByName, TeamByName = {}, {}

	local function PlayerNames(includeLocal, leaving)
		local names = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= leaving and (includeLocal or player ~= LocalPlayer) then
				PlayerByName[player.Name] = player
				insert(names, player.Name)
			end
		end
		table.sort(names, function(x, y)
			return lower(x) < lower(y)
		end)
		return names
	end

	function Container:AddDropdown(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "Dropdown", true), Dropdown)
		local playerMode = opts.Values == "Players" or opts.Players == true
		element.Values = playerMode and PlayerNames(opts.IncludeLocal) or clone(opts.Values or opts.Options or {})
		element.Multi = opts.Multi == true
		element.AllowNull = opts.AllowNull == true or element.Multi
		element.MaxHeight = opts.MaxHeight or 172
		element.Placeholder = opts.Placeholder or "Select..."
		element.CloseOnSelect = opts.CloseOnSelect ~= false
		element.OptionFont = opts.OptionFont
		element.OptionText = opts.OptionText
		element.OptionImage = opts.OptionImage
		element.OptionColor = opts.OptionColor
		element.Opened = false
		element.Rows = {}
		local search = opts.Search
		if search == nil then
			search = opts.Searchable
		end
		if search == nil then
			search = #element.Values > 7
		end
		element.Searchable = search == true

		local default = opts.Default
		if opts.Value ~= nil then
			default = opts.Value
		end
		if element.Multi then
			element.Value = {}
			if type(default) == "table" then
				if IsArray(default) then
					for _, value in ipairs(default) do
						element.Value[value] = true
					end
				else
					for value, on in default do
						element.Value[value] = on and true or nil
					end
				end
			elseif default ~= nil then
				element.Value[default] = true
			end
		else
			if type(default) == "number" and not find(element.Values, default) then
				default = element.Values[default]
			end
			element.Value = default
		end

		element.Labels.Size = udim2(0.55, -10, 0, 0)
		local display = Create("TextButton", {
			Name = "Display",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = udim2(0.45, 0, 0, 30),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = element.Header,
		})
		Create("UISizeConstraint", { MaxSize = vector2(opts.Width or 200, 30), Parent = display })
		FitLabels(element, display)
		element._dText = Text(display, "", 13, "Regular", "SubText", {
			Size = udim2(1, -22, 1, 0),
			TextXAlignment = XALIGN.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		element._chevron = Icon("ChevronDown", display, 12, "SubText", {
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -2, 0.5, 0),
		})

		local body = Create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 0),
			ClipsDescendants = true,
			LayoutOrder = 2,
			Visible = false,
			Parent = element.Stack,
		})
		local inner = Create("Frame", { Name = "Inner", BackgroundTransparency = 1, Size = fromScale(1, 1), Parent = body })
		Padding(inner, 2, 14, 12, 14)

		local top = 0
		if element.Searchable then
			local searchBox = Create("TextBox", {
				Name = "Search",
				Size = udim2(1, 0, 0, 28),
				ClearTextOnFocus = false,
				PlaceholderText = "Search...",
				Weight = "Regular",
				TextSize = 13,
				TextXAlignment = XALIGN.Left,
				Parent = inner,
			})
			Corner(searchBox, 6)
			Field(searchBox)
			Padding(searchBox, 0, 10, 0, 10)
			Bind(searchBox, { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" })
			searchBox:GetPropertyChangedSignal("Text"):Connect(function()
				element:_Filter(searchBox.Text)
			end)
			searchBox.FocusLost:Connect(function(enter)
				if not enter or element.Multi or element.Locked then
					return
				end
				for _, row in ipairs(element.Rows) do
					if row.Button.Visible then
						element:_Pick(row.Value)
						break
					end
				end
			end)
			element._search = searchBox
			top = 34
		end
		if element.Multi then
			local actions = Create("Frame", {
				Name = "Actions",
				BackgroundTransparency = 1,
				Position = fromOffset(0, top),
				Size = udim2(1, 0, 0, 24),
				Parent = inner,
			})
			List(actions, 4, Enum.FillDirection.Horizontal)
			local function action(title, order, callback)
				local button = Create("TextButton", {
					Name = title,
					Size = fromOffset(0, 24),
					AutomaticSize = AUTO.X,
					BackgroundTransparency = 1,
					LayoutOrder = order,
					Parent = actions,
				})
				Padding(button, 0, 10, 0, 10)
				List(button, 0, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
				Corner(button, PILL)
				Bind(button, { BackgroundColor3 = "ElementHover" })
				Text(button, title, 12, "Medium", "Accent", { Size = fromScale(0, 1), AutomaticSize = AUTO.X })
				HoverFade(button)
				button.Activated:Connect(function()
					if not element.Locked then
						callback()
					end
				end)
			end
			action("Select all", 1, function()
				element:SetValue(clone(element.Values))
			end)
			action("Clear", 2, function()
				element:SetValue({})
			end)
			top += 28
		end

		local list = Create("ScrollingFrame", {
			Name = "List",
			BackgroundTransparency = 1,
			Position = fromOffset(0, top),
			Size = udim2(1, 0, 0, 0),
			CanvasSize = udim2(),
			VerticalScrollBarInset = Enum.ScrollBarInset.Always,
			ScrollBarThickness = 2,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Parent = inner,
		})
		Bind(list, { ScrollBarImageColor3 = "SubText" })
		AutoCanvas(element.Window, list, List(list, 2), "AbsoluteContentSize", 0)
		element._empty = Text(inner, "No options", 12, "Regular", "Placeholder", {
			Position = fromOffset(4, top),
			Size = udim2(1, -8, 0, 30),
			Visible = false,
		})
		element._list, element._body, element._top = list, body, top

		Interactive(element, function()
			element:SetOpen(not element.Opened)
		end)
		display.Activated:Connect(function()
			if not element.Locked then
				element:SetOpen(not element.Opened)
			end
		end)

		element:_Build()
		element:_UpdateDisplay()
		Register(element)
		if playerMode then
			local function refresh(leaving)
				if element.Frame.Parent then
					element:SetValues(PlayerNames(opts.IncludeLocal, leaving))
				end
			end
			element:_Track(Players.PlayerAdded, function()
				refresh()
			end)
			element:_Track(Players.PlayerRemoving, refresh)
		end
		return element
	end

	function Container:AddPlayerDropdown(a, b)
		local opts = Args(a, b)
		opts.Players = true
		opts.OptionText = opts.OptionText or function(name)
			local player = PlayerByName[name]
			local display = player and player.DisplayName
			if display and display ~= name then
				return display .. "  @" .. name
			end
			return name
		end
		if opts.Avatars ~= false then
			opts.OptionImage = opts.OptionImage or function(name)
				local player = PlayerByName[name]
				return player and player.UserId and ("rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=48&h=48")
			end
		end
		opts.Placeholder = opts.Placeholder or "Pick a player"
		return self:AddDropdown(opts)
	end

	local function TeamNames()
		local names = {}
		clear(TeamByName)
		pcall(function()
			for _, team in ipairs(Service("Teams"):GetTeams()) do
				TeamByName[team.Name] = team
				insert(names, team.Name)
			end
		end)
		table.sort(names)
		return names
	end

	function Container:AddTeamDropdown(a, b)
		local opts = Args(a, b)
		local placeholder = opts.Placeholder
		opts.Values = TeamNames()
		opts.Search = opts.Search or false
		opts.Placeholder = placeholder or (#opts.Values == 0 and "No teams" or "Pick a team")
		opts.OptionColor = opts.OptionColor or function(name)
			local team = TeamByName[name]
			return team and team.TeamColor.Color
		end
		local element = self:AddDropdown(opts)
		element.Type = "TeamDropdown"
		pcall(function()
			local teams = Service("Teams")
			local function refresh()
				if element.Frame.Parent then
					element.Placeholder = placeholder or "Pick a team"
					element:SetValues(TeamNames())
					if #element.Values == 0 and not placeholder then
						element.Placeholder = "No teams"
						element:_UpdateDisplay()
					end
				end
			end
			element:_Track(teams.ChildAdded, function()
				defer(refresh)
			end)
			element:_Track(teams.ChildRemoved, function()
				defer(refresh)
			end)
		end)
		return element
	end
	Container.AddTeamsDropdown = Container.AddTeamDropdown

	function Dropdown:IsSelected(value)
		if self.Multi then
			return self.Value[value] == true
		end
		return self.Value == value
	end

	function Dropdown:_Build()
		for _, row in ipairs(self.Rows) do
			row.Button:Destroy()
		end
		clear(self.Rows)
		self._stale = not self.Opened
		if self._stale then
			local count = #self.Values
			self._count = count
			self._empty.Visible = count == 0
			self._list.Visible = count > 0
			return
		end
		for index, value in ipairs(self.Values) do
			local row = { Value = value, Hovered = false }
			local button = Create("TextButton", {
				Name = "Option",
				Size = udim2(1, -4, 0, 30),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				LayoutOrder = index,
				Parent = self._list,
			})
			Corner(button, 6)
			Bind(button, { BackgroundColor3 = "ElementHover" })
			local inset = 10
			local image = self.OptionImage and self:_Hook(self.OptionImage, value)
			local color = self.OptionColor and self:_Hook(self.OptionColor, value)
			if image then
				local picture = Create("ImageLabel", {
					Name = "Image",
					AnchorPoint = vector2(0, 0.5),
					Position = udim2(0, 6, 0.5, 0),
					Size = fromOffset(22, 22),
					Image = ResolveImage(image),
					Parent = button,
				})
				Corner(picture, PILL)
				Bind(picture, { BackgroundColor3 = "Input" })
				inset = 36
			elseif typeof(color) == "Color3" then
				local dot = Create("Frame", {
					Name = "Swatch",
					AnchorPoint = vector2(0, 0.5),
					Position = udim2(0, 11, 0.5, 0),
					Size = fromOffset(12, 12),
					BackgroundColor3 = color,
					Parent = button,
				})
				Corner(dot, PILL)
				Stroke(dot, "ElementBorder")
				inset = 31
			end
			local name = self:_Label(value)
			row.Key = lower(tostring(value)) .. "\0" .. lower(name)
			local label = Text(button, name, 13, "Regular", "Text", {
				Position = fromOffset(inset, 0),
				Size = udim2(1, -(inset + 30), 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			if self.OptionFont then
				SetFace(label, function()
					return self.OptionFont(value)
				end)
			end
			local check = Icon("Check", button, 14, "Accent", { AnchorPoint = vector2(1, 0.5), Position = udim2(1, -10, 0.5, 0) })
			local checkScale = Create("UIScale", { Scale = 0, Parent = check })

			row.Render = function(instant)
				local time = instant and 0 or 0.2
				Tween(button, { BackgroundTransparency = row.Hovered and 0 or 1 }, time)
				Tween(checkScale, { Scale = self:IsSelected(value) and 1 or 0 }, time)
			end
			Hover(button, function()
				row.Hovered = true
				row.Render()
			end, function()
				row.Hovered = false
				row.Render()
			end)
			button.Activated:Connect(function()
				if self.Locked then
					return
				end
				button.BackgroundTransparency = 0.4
				self:_Pick(value)
				row.Render()
			end)

			row.Button = button
			row.Render(true)
			insert(self.Rows, row)
			Adopt(button)
		end
		self:_Filter(self._search and self._search.Text or "")
	end

	function Dropdown:_Hook(hook, value)
		local ok, result = xpcall(hook, Trap, value)
		if ok then
			return result
		end
		spawn(Report, self, result)
		return nil
	end

	function Dropdown:_Label(value)
		local text = self.OptionText and self:_Hook(self.OptionText, value)
		return text ~= nil and tostring(text) or tostring(value)
	end

	function Dropdown:_Filter(query)
		query = lower(query or "")
		local count = 0
		for _, row in ipairs(self.Rows) do
			local visible = query == "" or string.find(row.Key, query, 1, true) ~= nil
			row.Button.Visible = visible
			if visible then
				count += 1
			end
		end
		self._count = count
		self._empty.Visible = count == 0
		self._list.Visible = count > 0
		if self.Opened then
			self:_Resize(0.2)
		end
	end

	function Dropdown:_Resize(time)
		local count = self._count or #self.Rows
		local listHeight = count > 0 and min(count * 30 + (count - 1) * 2, self.MaxHeight) or 30
		self._list.Size = udim2(1, 0, 0, listHeight)
		local _, duration = Tween(self._body, { Size = udim2(1, 0, 0, self.Opened and (self._top + listHeight + 14) or 0) }, time or 0.35)
		return duration
	end

	function Dropdown:SetOpen(state)
		self.Opened = state and true or false
		if not self.Opened and self._search and self._search.Text ~= "" then
			self._search.Text = ""
		end
		self._foldToken = (self._foldToken or 0) + 1
		local token = self._foldToken
		if self.Opened then
			self._body.Visible = true
			if self._stale then
				self:_Build()
			end
		end
		local time = self:_Resize()
		if self.Opened then
			self:_ScrollToSelection()
		else
			delay(time, function()
				if token == self._foldToken then
					self._body.Visible = false
				end
			end)
		end
		Tween(self._chevron, { Rotation = self.Opened and 180 or 0 }, 0.3)
		return self
	end

	function Dropdown:_ScrollToSelection()
		if self.Multi or self.Value == nil then
			return
		end
		local index = 0
		for _, row in ipairs(self.Rows) do
			if row.Button.Visible then
				index += 1
				if row.Value == self.Value then
					local height = self._list.Size.Y.Offset
					local top = max((index - 1) * 32 - (height - 30) / 2, 0)
					local scale = self.Window.UIScale.Scale
					local target = vector2(0, min(top, max(self._count * 32 - 2 - height, 0)) * scale)
					local list = self._list

					delay(0.05, function()
						if list.Parent then
							list.CanvasPosition = target
						end
					end)
					return
				end
			end
		end
	end

	function Dropdown:Open()
		return self:SetOpen(true)
	end

	function Dropdown:Close()
		return self:SetOpen(false)
	end

	function Dropdown:_Pick(value)
		if self.Multi then
			local selection = clone(self.Value)
			selection[value] = (not selection[value]) or nil
			self:SetValue(selection)
			return
		end
		if self.Value ~= value then
			self:SetValue(value)
		elseif self.AllowNull then
			self:SetValue(nil)
		end
		if self.CloseOnSelect then
			self:SetOpen(false)
		end
	end

	function Dropdown:GetActiveValues()
		if not self.Multi then
			return self.Value ~= nil and { self.Value } or {}
		end
		local active = {}
		for _, value in ipairs(self.Values) do
			if self.Value[value] then
				insert(active, value)
			end
		end
		return active
	end

	function Dropdown:_UpdateDisplay()
		local names = {}
		for index, value in ipairs(self:GetActiveValues()) do
			names[index] = self:_Label(value)
		end
		local text = #names > 0 and table.concat(names, ", ") or nil
		if self.Multi and #names > 2 then
			text = names[1] .. ", " .. names[2] .. " +" .. (#names - 2)
		end
		self._dText.Text = text or self.Placeholder
		Bind(self._dText, { TextColor3 = text and "SubText" or "Placeholder" })
	end

	function Dropdown:SetValue(value, silent)
		if self.Multi then
			local selection = {}
			if type(value) == "table" then
				if IsArray(value) then
					for _, v in ipairs(value) do
						if find(self.Values, v) then
							selection[v] = true
						end
					end
				else
					for v, on in value do
						if on and find(self.Values, v) then
							selection[v] = true
						end
					end
				end
			elseif value ~= nil and find(self.Values, value) then
				selection[value] = true
			end
			self.Value = selection
		else
			if value ~= nil and not find(self.Values, value) then
				return self
			end
			if value == self.Value or (value == nil and not self.AllowNull) then
				return self
			end
			self.Value = value
		end
		for _, row in ipairs(self.Rows) do
			row.Render()
		end
		self:_UpdateDisplay()
		if silent then
			self:_Quiet()
		else
			self:_Emit(self.Value)
		end
		return self
	end

	function Dropdown:SetValues(values)
		self.Values = clone(values or {})
		if self.Multi then
			for value in self.Value do
				if not find(self.Values, value) then
					self.Value[value] = nil
				end
			end
		elseif self.Value ~= nil and not find(self.Values, self.Value) then
			self.Value = nil
		end
		self:_Build()
		self:_UpdateDisplay()
		self:_Quiet()
		return self
	end
	Dropdown.Refresh = Dropdown.SetValues

	function Dropdown:AddValue(value)
		if not find(self.Values, value) then
			local values = clone(self.Values)
			insert(values, value)
			self:SetValues(values)
		end
		return self
	end

	function Dropdown:RemoveValue(value)
		local index = find(self.Values, value)
		if index then
			local values = clone(self.Values)
			remove(values, index)
			self:SetValues(values)
		end
		return self
	end

	function Dropdown:_FlagValue()
		return self.Multi and clone(self.Value) or self.Value
	end

	function Dropdown:_Save()
		return self.Multi and self:GetActiveValues() or self.Value
	end

	function Dropdown:_Load(value)
		self:SetValue(value)
	end
end

function Container:AddInput(a, b)
	local opts = Args(a, b)
	local element = setmetatable(Card(self, opts, "Input", true), Input)
	element.Value = tostring(opts.Default or opts.Value or "")
	element.Numeric = opts.Numeric == true
	element.Finished = opts.Finished == true
	element.MaxLength = opts.MaxLength
	element.Min, element.Max = opts.Min, opts.Max
	element.Focused = false
	element.Labels.Size = udim2(0.55, -10, 0, 0)

	local frame = Create("Frame", {
		Name = "InputBox",
		AnchorPoint = vector2(1, 0.5),
		Position = udim2(1, 0, 0.5, 0),
		Size = udim2(0.45, 0, 0, 30),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = element.Header,
	})
	Create("UISizeConstraint", { MaxSize = vector2(opts.Width or 200, 30), Parent = frame })
	Corner(frame, 6)
	FitLabels(element, frame)
	local stroke = Field(frame, function()
		return element.Focused
	end)
	local box = Create("TextBox", {
		Name = "Box",
		BackgroundTransparency = 1,
		Position = fromOffset(10, 0),
		Size = udim2(1, opts.Clearable == false and -20 or -38, 1, 0),
		Text = element.Value,
		PlaceholderText = opts.Placeholder or "Type here...",
		ClearTextOnFocus = opts.ClearOnFocus == true,
		Weight = "Regular",
		TextSize = 13,
		TextXAlignment = XALIGN.Left,
		ZIndex = 2,
		Parent = frame,
	})
	Bind(box, { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" })
	local placeCounter
	if element.MaxLength then
		local room = (#tostring(element.MaxLength) * 2 + 1) * 7
		element._counter = Text(frame, (utf8.len(element.Value) or #element.Value) .. "/" .. element.MaxLength, 11, "Regular", "Placeholder", {
			Name = "Counter",
			AnchorPoint = vector2(1, 0.5),
			Size = fromOffset(room, 20),
			TextXAlignment = XALIGN.Right,
			ZIndex = 2,
		})
		local current
		function placeCounter()
			local right = (opts.Clearable ~= false and box.Text ~= "") and 30 or 8
			if right ~= current then
				local time = current and 0.2 or 0
				current = right
				box.Size = udim2(1, -(10 + right + room + 6), 1, 0)
				Tween(element._counter, { Position = udim2(1, -right, 0.5, 0) }, time)
			end
		end
		placeCounter()
	end

	local showClear
	if opts.Clearable ~= false then
		local clearButton = Create("TextButton", {
			Name = "Clear",
			AnchorPoint = vector2(0.5, 0.5),
			Position = udim2(1, -16, 0.5, 0),
			Size = fromOffset(22, 22),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Visible = element.Value ~= "",
			Parent = frame,
		})
		Corner(clearButton, PILL)
		Bind(clearButton, { BackgroundColor3 = "ElementHover" })
		Icon("Close", clearButton, 8, "SubText", { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(0.5, 0.5) })
		HoverFade(clearButton)
		clearButton.Activated:Connect(function()
			if not element.Locked then
				element:SetValue("")
			end
		end)
		element._clear = clearButton
		local shown, token = element.Value ~= "", 0
		local pop = Create("UIScale", { Scale = shown and 1 or 0, Parent = clearButton })
		function showClear(state)
			if state == shown then
				return
			end
			shown = state
			token += 1
			local current = token
			if state then
				clearButton.Visible = true
				Tween(pop, { Scale = 1 }, 0.2)
				return
			end
			local _, time = Tween(pop, { Scale = 0 }, 0.15)
			if time == 0 then
				clearButton.Visible = false
				return
			end
			delay(time, function()
				if current == token then
					clearButton.Visible = false
				end
			end)
		end
	end

	box.Focused:Connect(function()
		element.Focused = true
		Refresh(stroke, 0.2)
		Refresh(frame, 0.2)
	end)
	box.FocusLost:Connect(function()
		element.Focused = false
		Refresh(stroke, 0.2)
		Refresh(frame, 0.2)
		if element.Numeric and (element.Min or element.Max) then
			local number = tonumber(box.Text)
			if number then
				local text = tostring(clamp(number, element.Min or -math.huge, element.Max or math.huge))
				if text ~= box.Text then
					box.Text = text
				end
			end
		end
		if element.Finished then
			element:SetValue(box.Text)
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if showClear then
			showClear(box.Text ~= "")
		end
		if placeCounter then
			placeCounter()
			element._counter.Text = (utf8.len(box.Text) or #box.Text) .. "/" .. element.MaxLength
		end
		if element._setting then
			return
		end
		local text = box.Text
		if element.Numeric then
			local cleaned = text:gsub("[^%d%.%-]", "")
			if cleaned ~= text then
				box.Text = cleaned
				return
			end
		end
		if element.MaxLength and (utf8.len(text) or #text) > element.MaxLength then
			local cut = utf8.offset(text, element.MaxLength + 1)
			box.Text = text:sub(1, cut and cut - 1 or element.MaxLength)
			return
		end
		if not element.Finished then
			element:SetValue(text)
		end
	end)

	Interactive(element, function()
		box:CaptureFocus()
	end)
	element._box = box
	Register(element)
	return element
end

function Input:SetValue(text, silent)
	text = tostring(text or "")
	if self._box.Text ~= text then
		self._setting = true
		self._box.Text = text
		self._setting = false
	end
	if text == self.Value then
		return self
	end
	self.Value = text
	if silent then
		self:_Quiet()
	else
		self:_Emit(text)
	end
	return self
end

function Input:_Save()
	return self.Value
end

function Input:_Load(value)
	self:SetValue(value)
end

do
	local function IsDown(name)
		local code = ToKeyCode(name)
		if code then
			return UserInputService:IsKeyDown(code)
		end
		local ok, kind = pcall(function()
			return INPUT[name]
		end)
		return ok and kind and UserInputService:IsMouseButtonPressed(kind) or false
	end

	function Container:AddKeybind(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "Keybind", true), Keybind)
		element.Value = NormalizeKey(opts.Default or opts.Value)
		element.Mode = opts.Mode or "Toggle"
		element.Toggled = false
		element.Listening = false
		element.ChangedCallback = opts.ChangedCallback
		element._clicked = {}
		element.Tooltip = element.Tooltip or "Right-click or long-press the key to switch between Toggle, Hold and Always."

		local pill = Create("TextButton", {
			Name = "Bind",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = fromOffset(0, 26),
			AutomaticSize = AUTO.X,
			Weight = "Bold",
			TextSize = 12,
			ZIndex = 2,
			Parent = element.Header,
		})
		Create("UISizeConstraint", { MinSize = vector2(48, 26), Parent = pill })
		Padding(pill, 0, 10, 0, 10)
		Corner(pill, 6)
		element._stroke = Field(pill, function()
			return element.Listening
		end)
		Bind(pill, {
			TextColor3 = function()
				return element.Listening and Theme.Accent or Theme.Text
			end,
		})
		element._pill = pill
		element._mode = Text(element.Header, element.Mode, 11, "Medium", "Placeholder", {
			Name = "Mode",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -56, 0.5, 0),
			Size = fromOffset(50, 20),
			AutomaticSize = AUTO.X,
			TextXAlignment = XALIGN.Right,
		})
		element.Labels.Size = udim2(1, -170, 0, 0)
		local function place()
			local scale = max(element.Window:GetScale(), 0.01)
			local width = pill.AbsoluteSize.X / scale
			if width > 0 then
				local offset = -floor(width + element._mode.AbsoluteSize.X / scale + 20.5)
				if abs(element.Labels.Size.X.Offset - offset) > 1 then
					Set(element._mode, { Position = udim2(1, -(width + 8), 0.5, 0) })
					element.Labels.Size = udim2(1, offset, 0, 0)
				end
			end
		end
		local function queuePlace()
			Schedule(place, place)
		end
		pill:GetPropertyChangedSignal("AbsoluteSize"):Connect(queuePlace)
		element._mode:GetPropertyChangedSignal("AbsoluteSize"):Connect(queuePlace)

		local held, skipClick = 0, false
		local function modeInput(input)
			if element.Locked then
				return
			end
			if input.UserInputType == INPUT.MouseButton2 then
				element:CycleMode()
			elseif input.UserInputType == INPUT.Touch then
				held += 1
				local mine = held
				delay(0.6, function()
					if mine == held then
						skipClick = true
						element:CycleMode()
					end
				end)
			end
		end
		pill.InputBegan:Connect(modeInput)
		pill.InputEnded:Connect(function(input)
			if input.UserInputType == INPUT.Touch then
				held += 1
			end
		end)
		element.Header.InputBegan:Connect(function(input)
			if input.UserInputType == INPUT.MouseButton2 then
				modeInput(input)
			end
		end)

		local function listen()
			if skipClick then
				skipClick = false
				return
			end
			if element.Locked or element.Listening then
				return
			end
			if KeyListenerOwner and KeyListenerOwner ~= element then
				KeyListenerOwner.Listening = false
				KeyListenerOwner:_Render()
			end
			element.Listening = true
			element:_Render()
			KeyListenerOwner = element
			KeyListener = function(input)
				element.Listening = false
				local kind = input.UserInputType
				if kind == INPUT.Keyboard then
					local code = input.KeyCode
					if code == Enum.KeyCode.Backspace or code == Enum.KeyCode.Delete then
						element:SetValue("None")
					elseif code ~= Enum.KeyCode.Escape then
						element:SetValue(code.Name)
					end
				elseif kind == INPUT.MouseButton2 or kind == INPUT.MouseButton3 then
					element:SetValue(kind.Name)
				end
				element:_Render()
			end
		end

		Interactive(element, listen)
		pill.Activated:Connect(listen)
		Keybinds[element] = true
		element:_Render()
		Register(element)
		return element
	end

	function Keybind:_Render()
		self._pill.Text = self.Listening and "..." or KeyName(self.Value)
		self._mode.Text = self.Mode
		Refresh(self._pill, 0.15)
		Refresh(self._stroke, 0.15)
	end

	local Modes = { "Toggle", "Hold", "Always" }

	function Keybind:CycleMode()
		local index = find(Modes, self.Mode) or 0
		return self:SetMode(Modes[index % #Modes + 1])
	end

	function Keybind:_Handle(name, began)
		if self.Locked or self.Value == "None" or name ~= self.Value then
			return
		end
		if self.Mode == "Toggle" then
			if began then
				self.Toggled = not self.Toggled
				self:_Press(self.Toggled)
			end
		elseif self.Mode == "Hold" then
			self.Toggled = began
			self:_Press(began)
		elseif began then
			self:_Press(true)
		end
	end

	function Keybind:_Press(state)
		SafeCall(self, self.Callback, state)
		for _, callback in ipairs(self._clicked) do
			SafeCall(self, callback, state)
		end
	end

	function Keybind:OnClick(callback)
		insert(self._clicked, callback)
		return self
	end

	function Keybind:GetState()
		if self.Mode == "Always" then
			return true
		elseif self.Mode == "Hold" then
			return self.Value ~= "None" and IsDown(self.Value)
		end
		return self.Toggled
	end

	function Keybind:SetValue(key, mode)
		key = NormalizeKey(key)
		if mode then
			self.Mode = mode
		end
		local changed = key ~= self.Value
		self.Value = key
		self:_Render()
		self:_Quiet()
		if changed then
			SafeCall(self, self.ChangedCallback, key)
			for _, callback in ipairs(self._changed) do
				SafeCall(self, callback, key)
			end
		end
		return self
	end

	function Keybind:SetMode(mode)
		if not find(Modes, mode) then
			return self
		end
		self.Mode = mode
		self.Toggled = false
		self:_Render()
		self:_Quiet()
		return self
	end

	function Keybind:_Save()
		return { Key = self.Value, Mode = self.Mode }
	end

	function Keybind:_Load(value)
		if type(value) == "table" then
			self:SetValue(value.Key, value.Mode)
		elseif type(value) == "string" then
			self:SetValue(value)
		end
	end
end

do
	local ColorPalette, RecentColors, CopiedColor, Remember, PaletteChip, RainbowTick
	local Pickers = setmetatable({}, { __mode = "k" })

	ColorPalette = {
		"Accent", RGB(255, 255, 255), RGB(30, 30, 30), RGB(237, 51, 59), RGB(255, 120, 0),
		RGB(246, 211, 45), RGB(51, 209, 122), RGB(38, 162, 214), RGB(53, 132, 228), RGB(145, 65, 172),
	}
	RecentColors = {}

	function Remember(color)
		for index = #RecentColors, 1, -1 do
			local other = RecentColors[index]
			if abs(other.R - color.R) + abs(other.G - color.G) + abs(other.B - color.B) < 0.01 then
				remove(RecentColors, index)
			end
		end
		insert(RecentColors, 1, color)
		RecentColors[11] = nil
		for picker in Pickers do
			if picker.Frame.Parent then
				picker:_RenderRecent()
			else
				Pickers[picker] = nil
			end
		end
	end

	function PaletteChip(parent, color, order)
		local chip = Create("TextButton", { Name = "Chip", Size = fromOffset(20, 20), LayoutOrder = order, Parent = parent })
		Corner(chip, 5)
		Stroke(chip, "InputBorder")
		if color == "Accent" then
			Bind(chip, { BackgroundColor3 = "Accent" })
		else
			chip.BackgroundColor3 = color
		end
		return chip
	end

	local lastRainbow = 0
	function RainbowTick(dt)
		local now = clock()
		local any, emit = false, now - lastRainbow > 1 / 30
		if emit then
			lastRainbow = now
		end
		for picker in Pickers do
			if picker.Rainbow and picker.Frame.Parent then
				any = true
				picker.Hue = (picker.Hue + dt * picker.RainbowSpeed) % 1
				picker.Value = HSV(picker.Hue, picker.Sat, picker.Vib)
				if IsShown(picker.Frame) then
					picker:_Render()
				end
				if emit then
					picker:_Emit(picker.Value, picker.Transparency)
				end
			end
		end
		if not any then
			Pulse.Remove(RainbowTick)
		end
	end

	function Container:AddColorPicker(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "ColorPicker", true), ColorPicker)
		element.Value = opts.Default or opts.Value or WHITE
		element.Transparency = opts.Transparency
		element.Hue, element.Sat, element.Vib = element.Value:ToHSV()
		element.Opened = false

		local swatch = Create("TextButton", {
			Name = "Swatch",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = fromOffset(38, 22),
			ZIndex = 2,
			Parent = element.Header,
		})
		Corner(swatch, 6)
		local swatchHovered = false
		element._swatchStroke = Stroke(swatch, function()
			if element.Opened then
				return Theme.Accent
			end
			return swatchHovered and Theme.InputBorderHover or Theme.InputBorder
		end)
		Hover(swatch, function()
			swatchHovered = true
			Refresh(element._swatchStroke, 0.15)
		end, function()
			swatchHovered = false
			Refresh(element._swatchStroke, 0.2)
		end)

		local body = Create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 0),
			ClipsDescendants = true,
			LayoutOrder = 2,
			Visible = false,
			Parent = element.Stack,
		})
		local inner = Create("Frame", { Name = "Inner", BackgroundTransparency = 1, Size = fromScale(1, 1), Parent = body })
		MirrorSkip[inner] = "children"
		Padding(inner, 9, 14, 12, 14)

		local svHeight = 120
		local sv = Create("TextButton", { Name = "Saturation", Size = udim2(1, -30, 0, svHeight), Parent = inner })
		Corner(sv, 6)
		local whiteLayer = Create("Frame", { Size = fromScale(1, 1), BackgroundColor3 = WHITE, Parent = sv })
		Corner(whiteLayer, 6)
		Create("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = whiteLayer })
		local blackLayer = Create("Frame", { Size = fromScale(1, 1), BackgroundColor3 = BLACK, Parent = sv })
		Corner(blackLayer, 6)
		Create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = blackLayer })
		local svCursor = Create("Frame", {
			Name = "Cursor",
			AnchorPoint = vector2(0.5, 0.5),
			Size = fromOffset(14, 14),
			ZIndex = 3,
			Parent = sv,
		})
		Corner(svCursor, PILL)
		Create("UIStroke", { Color = WHITE, Thickness = 2, Parent = svCursor })
		local svPointer = Create("Frame", { Name = "Pointer", BackgroundTransparency = 1, Size = fromOffset(40, 40), ZIndex = 9000, Visible = false })
		local svFill = Create("Frame", { Name = "PointFill", AnchorPoint = vector2(0.5, 0.5), Parent = svPointer })
		Corner(svFill, PILL)
		local svImage = Create("ImageLabel", { Name = "PointImage", BackgroundTransparency = 1, Size = fromScale(1, 1), ZIndex = 2, Parent = svPointer })
		MirrorSkip[svPointer] = "all"
		element.Pointer = clamp(floor(tonumber(opts.Pointer) or 1), 1, #Hide.PointerData)

		local hue = Create("TextButton", {
			Name = "Hue",
			AnchorPoint = vector2(1, 0),
			Position = fromScale(1, 0),
			Size = udim2(0, 18, 0, svHeight),
			BackgroundColor3 = WHITE,
			Parent = inner,
		})
		Corner(hue, 6)
		local stops = {}
		for i = 0, 6 do
			stops[#stops + 1] = ColorSequenceKeypoint.new(i / 6, HSV(i / 6, 1, 1))
		end
		Create("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops), Parent = hue })
		local hueCursor = Create("Frame", {
			Name = "Cursor",
			AnchorPoint = vector2(0.5, 0.5),
			Size = udim2(1, 6, 0, 6),
			BackgroundColor3 = WHITE,
			ZIndex = 3,
			Parent = hue,
		})
		Corner(hueCursor, 3)
		Create("UIStroke", { Color = BLACK, Transparency = 0.6, Parent = hueCursor })

		local y = svHeight + 10
		local alpha, alphaCursor
		if element.Transparency ~= nil then
			alpha = Create("TextButton", { Name = "Alpha", Position = fromOffset(0, y), Size = udim2(1, 0, 0, 14), Parent = inner })
			Corner(alpha, PILL)
			Stroke(alpha, "InputBorder")
			Create("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = alpha })
			alphaCursor = Create("Frame", {
				Name = "Cursor",
				AnchorPoint = vector2(0.5, 0.5),
				Size = fromOffset(6, 20),
				BackgroundColor3 = WHITE,
				ZIndex = 3,
				Parent = alpha,
			})
			Corner(alphaCursor, 3)
			Create("UIStroke", { Color = BLACK, Transparency = 0.6, Parent = alphaCursor })
			y += 24
		end

		local function field(name, position, size)
			local box = Create("TextBox", {
				Name = name,
				Position = position,
				Size = size,
				ClearTextOnFocus = false,
				Weight = "Medium",
				TextSize = 12,
				Parent = inner,
			})
			Corner(box, 6)
			Field(box)
			Bind(box, { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" })
			return box
		end
		local hex = field("Hex", fromOffset(0, y), udim2(0.5, -4, 0, 28))
		local rgb = field("RGB", udim2(0.5, 4, 0, y), udim2(0.5, -4, 0, 28))
		y += 36

		local function row(name, height)
			local frame = Create("Frame", { Name = name, BackgroundTransparency = 1, Position = fromOffset(0, y), Size = udim2(1, 0, 0, height), Parent = inner })
			List(frame, 5, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
			y += height + 8
			return frame
		end
		local pointAssets, pointFills, pointStrokes = {}, {}, {}
		if UserInputService.MouseEnabled then
			local points = row("Points", 30)
			for index, style in ipairs(Hide.PointerData) do
				local asset = Hide.Asset("pointer_" .. style.Name, style.Data)
				pointAssets[index] = asset
				local button = Create("TextButton", { Name = style.Name, Size = fromOffset(30, 30), LayoutOrder = index, Parent = points })
				Corner(button, 6)
				Bind(button, { BackgroundColor3 = "Element" })
				pointStrokes[index] = Stroke(button, function()
					return element.Pointer == index and Theme.Accent or Theme.InputBorder
				end)
				if asset then
					local fill = Create("Frame", { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(style.Ball.X, style.Ball.Y), Size = fromScale(style.Fill, style.Fill), Parent = button })
					Corner(fill, PILL)
					pointFills[index] = fill
					Create("ImageLabel", { BackgroundTransparency = 1, Size = fromScale(1, 1), Image = asset, ZIndex = 2, Parent = button })
				else
					Text(button, tostring(index), 12, "Medium", "Text", { Size = fromScale(1, 1), TextXAlignment = XALIGN.Center })
				end
				button.Activated:Connect(function()
					if not element.Locked then
						element:SetPointer(index)
					end
				end)
			end
		end

		local palette = row("Palette", 20)
		for index, color in ipairs(opts.Swatches or ColorPalette) do
			local chip = PaletteChip(palette, color, index)
			chip.Activated:Connect(function()
				if not element.Locked then
					element:_Commit(color == "Accent" and Theme.Accent or color)
				end
			end)
		end
		local recent = row("Recent", 20)
		element._empty = Text(recent, "Colours you pick show up here", 11, "Regular", "Placeholder", { Size = udim2(1, 0, 1, 0), LayoutOrder = 99 })
		local actions = row("Actions", 26)
		local buttons = {}
		for index, name in ipairs({ "Copy", "Paste", "Rainbow", "Reset" }) do
			local button = Create("TextButton", { Name = name, Size = udim2(0.25, -4, 1, 0), LayoutOrder = index, Parent = actions })
			Corner(button, PILL)
			Stroke(button, "ElementBorder")
			local hovered = false
			Bind(button, {
				BackgroundColor3 = function()
					if name == "Rainbow" and element.Rainbow then
						return Theme.Accent
					end
					return hovered and Theme.ElementHover or Theme.Element
				end,
			})
			buttons[name] = Text(button, name, 12, "Medium", function()
				return name == "Rainbow" and element.Rainbow and Theme.AccentText or Theme.Text
			end, { Size = fromScale(1, 1), TextXAlignment = XALIGN.Center })
			Hover(button, function()
				hovered = true
				Refresh(button, 0.15)
			end, function()
				hovered = false
				Refresh(button, 0.2)
			end)
			button.Activated:Connect(function()
				if not element.Locked then
					element["_" .. name](element)
				end
			end)
			buttons[name .. "Button"] = button
		end

		element._height = y + 13
		element._body = body
		element._ui = {
			Swatch = swatch, SV = sv, SVCursor = svCursor, HueCursor = hueCursor, Alpha = alpha, AlphaCursor = alphaCursor,
			Hex = hex, RGB = rgb, Recent = recent, Buttons = buttons,
			SVPointer = svPointer, SVFill = svFill, SVImage = svImage, PointAssets = pointAssets, PointFills = pointFills, PointStrokes = pointStrokes,
		}
		MirrorSkip[svCursor] = "all"
		MirrorSkip[hueCursor] = "all"
		if alphaCursor then
			MirrorSkip[alphaCursor] = "all"
		end
		element.Default, element.DefaultTransparency = element.Value, element.Transparency
		element.Rainbow = opts.Rainbow == true
		element.RainbowSpeed = opts.RainbowSpeed or 0.2
		element._hexLabel = Text(element.Header, "", 12, "Regular", "SubText", {
			Name = "HexCode",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -46, 0.5, 0),
			Size = fromOffset(64, 20),
			AutomaticSize = AUTO.X,
			TextXAlignment = XALIGN.Right,
		})
		element.Labels.Size = udim2(1, -120, 0, 0)
		FitLabels(element, element._hexLabel, 58)
		Pickers[element] = true

		local function dragOn(target, apply, picking)
			target.InputBegan:Connect(function(input)
				if element.Locked or not IsPointer(input) then
					return
				end
				SetScrolling(element, false)
				if picking and input.UserInputType == INPUT.MouseButton1 then
					element._dragging = true
					element:_StartPointer()
				end
				BeginDrag(input, function(position)
					local p, s = target.AbsolutePosition, target.AbsoluteSize
					if s.X > 0 and s.Y > 0 then
						apply(clamp((position.X - p.X) / s.X, 0, 1), clamp((position.Y - p.Y) / s.Y, 0, 1))
					end
				end, function()
					SetScrolling(element, true)
					element._dragging = false
					Remember(element.Value)
				end)
			end)
		end
		dragOn(sv, function(x, yRatio)
			element.Sat, element.Vib = x, 1 - yRatio
			element:_Apply()
		end, true)
		dragOn(hue, function(_, yRatio)
			element.Hue = yRatio
			element:_Apply()
		end)
		if alpha then
			dragOn(alpha, function(x)
				element.Transparency = floor(x * 100 + 0.5) / 100
				element:_Apply()
			end)
		end

		hex.FocusLost:Connect(function()
			local ok, color = pcall(Color3.fromHex, (hex.Text:gsub("[^%x]", "")))
			if ok and color and not element.Locked then
				element:_Commit(color)
			else
				element:_Render()
			end
		end)
		rgb.FocusLost:Connect(function()
			local r, g, bl = rgb.Text:match("(%d+)%D+(%d+)%D+(%d+)")
			if r and not element.Locked then
				element:_Commit(RGB(clamp(tonumber(r), 0, 255), clamp(tonumber(g), 0, 255), clamp(tonumber(bl), 0, 255)))
			else
				element:_Render()
			end
		end)

		Interactive(element, function()
			element:SetOpen(not element.Opened)
		end)
		swatch.Activated:Connect(function()
			if not element.Locked then
				element:SetOpen(not element.Opened)
			end
		end)

		element:_ApplyPointer()
		element:_Render()
		element:_RenderRecent()
		sv.InputChanged:Connect(function(input)
			if input.UserInputType == INPUT.MouseMovement then
				element:_StartPointer()
			end
		end)
		UbunLuaU:OnUnload(function()
			element:_StopPointer()
		end)
		if element.Rainbow then
			Pulse.Add(RainbowTick)
		end
		Register(element)
		return element
	end

	function ColorPicker:_Render()
		local ui = self._ui
		local hex = "#" .. string.upper(self.Value:ToHex())
		self._hexLabel.Text = hex
		ui.Swatch.BackgroundColor3 = self.Value
		ui.Swatch.BackgroundTransparency = self.Transparency or 0
		if not self.Opened then
			return
		end
		ui.SV.BackgroundColor3 = HSV(self.Hue, 1, 1)
		ui.SVCursor.Position = fromScale(self.Sat, 1 - self.Vib)
		ui.SVCursor.BackgroundColor3 = self.Value
		for _, fill in ui.PointFills do
			fill.BackgroundColor3 = self.Value
		end
		ui.SVFill.BackgroundColor3 = self.Value
		ui.HueCursor.Position = fromScale(0.5, self.Hue)
		if ui.Alpha then
			ui.Alpha.BackgroundColor3 = self.Value
			ui.AlphaCursor.Position = fromScale(self.Transparency or 0, 0.5)
		end
		if not ui.Hex:IsFocused() then
			ui.Hex.Text = hex
		end
		if not ui.RGB:IsFocused() then
			local v = self.Value
			ui.RGB.Text = format("%d, %d, %d", floor(v.R * 255 + 0.5), floor(v.G * 255 + 0.5), floor(v.B * 255 + 0.5))
		end
	end

	function ColorPicker:_ApplyPointer()
		local ui = self._ui
		local style, asset = Hide.PointerData[self.Pointer], ui.PointAssets[self.Pointer]
		if asset then
			ui.SVImage.Image = asset
			ui.SVPointer.AnchorPoint = style.Tip
			ui.SVFill.Position = fromScale(style.Ball.X, style.Ball.Y)
			ui.SVFill.Size = fromScale(style.Fill, style.Fill)
		end
	end

	function ColorPicker:_StartPointer()
		if self._hover or self.Locked or UbunLuaU.PickingColor or not self._ui.PointAssets[self.Pointer] then
			return
		end
		UbunLuaU.PickingColor = true
		self._mouseIcon = UserInputService.MouseIconEnabled
		UserInputService.MouseIconEnabled = false
		self._hover = Connect(RunService.RenderStepped, function()
			self:_PlacePointer()
		end)
		self:_PlacePointer()
	end

	function ColorPicker:_StopPointer()
		if not self._hover then
			return
		end
		self._hover:Disconnect()
		Connections[self._hover] = nil
		self._hover = nil
		self._ui.SVPointer.Visible = false
		UserInputService.MouseIconEnabled = self._mouseIcon
		UbunLuaU.PickingColor = false
	end

	function ColorPicker:_PlacePointer()
		local pointer, sv, window = self._ui.SVPointer, self._ui.SV, self.Window
		local point = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local corner, size = sv.AbsolutePosition, sv.AbsoluteSize
		local inside = point.X >= corner.X and point.Y >= corner.Y and point.X <= corner.X + size.X and point.Y <= corner.Y + size.Y
		if not (self.Opened and window.Visible and window.Holder.Visible and IsShown(sv) and (self._dragging or inside)) then
			self:_StopPointer()
			return
		end
		local gui = EnsureGui()
		pointer.Parent = gui
		pointer.Position = fromOffset(point.X - gui.AbsolutePosition.X, point.Y - gui.AbsolutePosition.Y)
		pointer.Visible = true
	end

	function ColorPicker:Destroy()
		self:_StopPointer()
		self._ui.SVPointer:Destroy()
		Element.Destroy(self)
	end

	function ColorPicker:SetPointer(index)
		self.Pointer = clamp(floor(tonumber(index) or 1), 1, #Hide.PointerData)
		self:_ApplyPointer()
		self:_Render()
		for _, stroke in ipairs(self._ui.PointStrokes) do
			Refresh(stroke, 0.15)
		end
		self:_Quiet()
		return self
	end

	function ColorPicker:_Apply()
		self.Value = HSV(self.Hue, self.Sat, self.Vib)
		self:_Render()
		self:_Emit(self.Value, self.Transparency)
	end

	function ColorPicker:_Commit(color, transparency)
		self:SetRainbow(false)
		self:SetValue(color, transparency)
		Remember(self.Value)
	end

	function ColorPicker:_RenderRecent()
		local row = self._ui.Recent
		for _, child in ipairs(row:GetChildren()) do
			if Hide.Tags[child] == "Chip" then
				child:Destroy()
			end
		end
		for index, color in ipairs(RecentColors) do
			local chip = PaletteChip(row, color, index)
			chip.Activated:Connect(function()
				if not self.Locked then
					self:_Commit(color)
				end
			end)
			Adopt(chip)
		end
		self._empty.Visible = #RecentColors == 0
	end

	function ColorPicker:_Copy()
		CopiedColor = { Color = self.Value, Transparency = self.Transparency }
		CopyText("#" .. string.upper(self.Value:ToHex()))
		local label = self._ui.Buttons.Copy
		label.Text = "Copied"
		delay(1.2, function()
			label.Text = "Copy"
		end)
	end

	function ColorPicker:_Paste()
		if not CopiedColor then
			UbunLuaU:Notify({ Title = "Nothing to paste", Content = "Press Copy on any colour picker first.", Duration = 3 })
			return
		end
		self:_Commit(CopiedColor.Color, CopiedColor.Transparency)
	end

	function ColorPicker:_Rainbow()
		self:SetRainbow(not self.Rainbow)
	end

	function ColorPicker:_Reset()
		self:_Commit(self.Default, self.DefaultTransparency)
	end

	function ColorPicker:SetRainbow(state)
		state = state == true
		if state == self.Rainbow then
			return self
		end
		self.Rainbow = state
		if state then
			self.Sat, self.Vib = max(self.Sat, 0.7), max(self.Vib, 0.7)
			Pulse.Add(RainbowTick)
		end
		self:_Render()
		local buttons = self._ui.Buttons
		Refresh(buttons.RainbowButton, 0.2)
		Refresh(buttons.Rainbow, 0.2)
		self:_Quiet()
		return self
	end

	function ColorPicker:SetOpen(state)
		self.Opened = state and true or false
		self._foldToken = (self._foldToken or 0) + 1
		local token = self._foldToken
		if self.Opened then
			self._body.Visible = true
			self:_Render()
		else
			self:_StopPointer()
		end
		local _, time = Tween(self._body, { Size = udim2(1, 0, 0, self.Opened and self._height or 0) }, 0.35)
		if not self.Opened then
			delay(time, function()
				if token == self._foldToken then
					self._body.Visible = false
				end
			end)
		end
		Refresh(self._swatchStroke, 0.2)
		return self
	end

	function ColorPicker:Open()
		return self:SetOpen(true)
	end

	function ColorPicker:Close()
		return self:SetOpen(false)
	end

	function ColorPicker:SetValue(color, transparency, silent)
		if typeof(color) ~= "Color3" then
			return self
		end
		local h, s, v = color:ToHSV()
		if v > 0 then
			self.Hue, self.Sat = h, s
		end
		self.Vib = v
		self.Value = color
		if transparency ~= nil and self.Transparency ~= nil then
			self.Transparency = clamp(transparency, 0, 1)
		end
		self:_Render()
		if silent then
			self:_Quiet()
		else
			self:_Emit(self.Value, self.Transparency)
		end
		return self
	end
	ColorPicker.SetValueRGB = ColorPicker.SetValue

	function ColorPicker:_Save()
		return { Color = self.Value:ToHex(), Transparency = self.Transparency, Rainbow = self.Rainbow or nil, Pointer = self.Pointer }
	end

	function ColorPicker:_Load(value)
		if type(value) == "table" and type(value.Color) == "string" then
			local ok, color = pcall(Color3.fromHex, value.Color)
			if ok then
				self:SetValue(color, value.Transparency)
			end
			self:SetRainbow(value.Rainbow == true)
			if value.Pointer then
				self:SetPointer(value.Pointer)
			end
		end
	end
end

function Container:AddSegmented(a, b)
	local opts = Args(a, b)
	opts._padBottom = 6
	local element = setmetatable(Card(self, opts, "Segmented", false), Segmented)
	element.Values = clone(opts.Values or opts.Options or { "Off", "On" })
	local default = opts.Value
	if default == nil then
		default = opts.Default
	end
	default = ResolveChoice(element.Values, default)
	if default == nil or not find(element.Values, default) then
		default = element.Values[1]
	end
	element.Value = default

	local rail = Create("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 42),
		LayoutOrder = 2,
		Parent = element.Stack,
	})
	Padding(rail, 0, 14, 10, 14)
	local track = Create("Frame", { Name = "Track", Size = fromScale(1, 1), Parent = rail })
	Corner(track, 6)
	Field(track)
	local lens = Create("Frame", { Name = "Lens", Parent = track })
	Corner(lens, 4)
	Bind(lens, { BackgroundColor3 = "Raised" })
	Stroke(lens, "ElementBorder")
	element._track, element._lens = track, lens
	element:_Build()
	element:_Move(true)
	Register(element)
	return element
end

function Segmented:_Build()
	for _, option in ipairs(self._options or {}) do
		option.Button:Destroy()
	end
	self._options = {}
	local count = max(#self.Values, 1)
	for index, value in ipairs(self.Values) do
		local option = { Value = value, Hovered = false }
		local button = Create("TextButton", {
			Name = "Segment",
			BackgroundTransparency = 1,
			Position = fromScale((index - 1) / count, 0),
			Size = fromScale(1 / count, 1),
			ZIndex = 2,
			Parent = self._track,
		})
		local label = Text(button, tostring(value), 13, "Medium", function()
			if self.Value == value or option.Hovered then
				return Theme.Text
			end
			return Theme.SubText
		end, {
			Position = fromOffset(4, 0),
			Size = udim2(1, -8, 1, 0),
			TextXAlignment = XALIGN.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
		})
		Hover(button, function()
			option.Hovered = true
			Refresh(label, 0.15)
		end, function()
			option.Hovered = false
			Refresh(label, 0.2)
		end)
		button.Activated:Connect(function()
			if not self.Locked then
				self:SetValue(value)
			end
		end)
		option.Button, option.Label = button, label
		insert(self._options, option)
	end
end

function Segmented:_Move(instant)
	local count = max(#self.Values, 1)
	local index = find(self.Values, self.Value) or 1
	for _, option in ipairs(self._options) do
		Refresh(option.Label, instant and 0 or 0.2)
	end
	Tween(self._lens, {
		Position = udim2((index - 1) / count, 2, 0, 2),
		Size = udim2(1 / count, -4, 1, -4),
	}, instant and 0 or 0.3)
end

function Segmented:SetValue(value, silent)
	value = ResolveChoice(self.Values, value)
	if value == nil or value == self.Value or not find(self.Values, value) then
		return self
	end
	self.Value = value
	self:_Move()
	if silent then
		self:_Quiet()
	else
		self:_Emit(value)
	end
	return self
end

function Segmented:SetValues(values)
	self.Values = clone(values or {})
	if not find(self.Values, self.Value) then
		self.Value = self.Values[1]
	end
	self:_Build()
	self:_Move(true)
	self:_Quiet()
	return self
end

function Segmented:_Save()
	return self.Value
end

function Segmented:_Load(value)
	self:SetValue(value)
end

do
	local MARGIN, WIDTH, HEIGHT = 8, 64, 24
	local PositionPicker = Class()

	local function place(x, y)
		return udim2(x, MARGIN - 2 * MARGIN * x, y, MARGIN - 2 * MARGIN * y)
	end

	function PositionPicker:_Mark(name)
		local old = self._hot
		if old == name then
			return
		end
		self._hot = name
		if old then
			RefreshTree(self._spots[old], 0.15)
		end
		RefreshTree(self._spots[name], 0.15)
	end

	function PositionPicker:_Snap(instant)
		local spot = Notices.Spots[self.Value]
		self:_Mark(self.Value)
		self._name.Text = spot[3]
		Tween(self._card, { AnchorPoint = vector2(spot[1], spot[2]), Position = place(spot[1], spot[2]) }, instant and 0 or 0.3)
	end

	function PositionPicker:SetValue(value, silent)
		if value ~= "Bottom" and not Notices.Spots[value] then
			return self
		end
		value = Notices.Spot(value)
		if value == self.Value then
			return self
		end
		self.Value = value
		self:_Snap()
		if silent then
			self:_Quiet()
		else
			self:_Emit(value)
		end
		return self
	end

	function PositionPicker:_Save()
		return self.Value
	end

	function PositionPicker:_Load(value)
		self:SetValue(value)
	end

	function PositionPicker:_Drag(input)
		if self.Locked or not IsPointer(input) then
			return
		end
		local pad, card = self._pad, self._card
		local scale = max(self.Window.UIScale.Scale, 0.01)
		local size = pad.AbsoluteSize / scale
		local start = input.Position
		local grab

		local point = vector2(start.X, start.Y)
		local corner, extent = card.AbsolutePosition, card.AbsoluteSize
		if point.X >= corner.X and point.X <= corner.X + extent.X and point.Y >= corner.Y and point.Y <= corner.Y + extent.Y then
			grab = corner + extent / 2 - point
		else
			grab = vector2(0, 0)
		end

		local target = self.Value
		local function move(position)
			local at = (vector2(position.X, position.Y) + grab - pad.AbsolutePosition) / scale
			local x = clamp(at.X, WIDTH / 2, max(size.X - WIDTH / 2, WIDTH / 2))
			local y = clamp(at.Y, HEIGHT / 2, max(size.Y - HEIGHT / 2, HEIGHT / 2))
			Set(card, { AnchorPoint = vector2(0.5, 0.5), Position = fromOffset(x, y) })
			local column = at.X < size.X / 3 and "Left" or at.X > size.X * 2 / 3 and "Right" or "Middle"
			if at.Y < size.Y / 2 then
				target = column == "Middle" and "Top" or "Top" .. column
			else
				target = column == "Middle" and "BottomCenter" or "Bottom" .. column
			end
			self:_Mark(target)
		end

		BeginDrag(input, move, function()
			SetScrolling(self, true)
			if target ~= self.Value then
				self:SetValue(target)
			else
				self:_Snap()
			end

			if self._sample then
				self._sample:Close()
			end
			self._sample = UbunLuaU:Notify({
				Title = "Notification preview",
				Content = Notices.Spots[self.Value][3],
				Duration = 2,
			})
		end)
		SetScrolling(self, false)
	end

	function Container:AddNotificationPosition(a, b)
		local opts = Args(a, b)
		opts.Title = opts.Title or "Notification position"
		opts._padBottom = 6
		local element = setmetatable(Card(self, opts, "PositionPicker", false), PositionPicker)
		element.Value = Notices.Spot(opts.Default)

		local rail = Create("Frame", {
			Name = "Rail",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 162),
			LayoutOrder = 2,
			Parent = element.Stack,
		})
		Padding(rail, 0, 14, 12, 14)
		local pad = Create("TextButton", { Name = "Screen", Text = "", AutoButtonColor = false, Size = fromScale(1, 1), Parent = rail })

		MirrorSkip[pad] = "all"
		Corner(pad, 8)
		Bind(pad, { BackgroundColor3 = "Background" })
		Stroke(pad, "ElementBorder")

		element._spots = {}
		for name, spot in Notices.Spots do
			local marker = Create("Frame", {
				Name = name,
				AnchorPoint = vector2(spot[1], spot[2]),
				Position = place(spot[1], spot[2]),
				Size = fromOffset(WIDTH, HEIGHT),
				Parent = pad,
			})
			Corner(marker, 6)
			Bind(marker, {
				BackgroundColor3 = "Accent",
				BackgroundTransparency = function()
					return element._hot == name and 0.75 or 1
				end,
			})
			Stroke(marker, function()
				return element._hot == name and Theme.Accent or Theme.ElementBorder
			end)
			element._spots[name] = marker
		end

		element._name = Text(pad, "", 12, "Medium", "Text", {
			AnchorPoint = vector2(0.5, 0.5),
			Position = udim2(0.5, 0, 0.5, -8),
			Size = udim2(1, -16, 0, 14),
			TextXAlignment = XALIGN.Center,
		})
		Text(pad, "Drag the card to move", 11, "Regular", "SubText", {
			AnchorPoint = vector2(0.5, 0.5),
			Position = udim2(0.5, 0, 0.5, 8),
			Size = udim2(1, -16, 0, 14),
			TextXAlignment = XALIGN.Center,
		})

		local card = Create("Frame", { Name = "Sample", Size = fromOffset(WIDTH, HEIGHT), ZIndex = 3, Parent = pad })
		Corner(card, 6)
		Bind(card, { BackgroundColor3 = "Notification" })
		Stroke(card, "Accent")
		local dot = Create("Frame", { Position = fromOffset(6, 6), Size = fromOffset(12, 12), ZIndex = 3, Parent = card })
		Corner(dot, PILL)
		Bind(dot, { BackgroundColor3 = "Accent" })
		for row, width in { 34, 24 } do
			local line = Create("Frame", { Position = fromOffset(23, row * 7 - 1), Size = fromOffset(width, 3), ZIndex = 3, Parent = card })
			Corner(line, PILL)
			Bind(line, { BackgroundColor3 = row == 1 and "Text" or "SubText" })
		end

		element._pad, element._card = pad, card
		element:_Snap(true)
		pad.InputBegan:Connect(function(input)
			element:_Drag(input)
		end)
		Register(element)
		return element
	end
end

function Container:AddProgress(a, b)
	local opts = Args(a, b)
	opts._padBottom = 4
	local element = setmetatable(Card(self, opts, "Progress", false), Progress)
	element.Min, element.Max = opts.Min or 0, opts.Max or 100
	element.Decimals = opts.Rounding or 0
	element.Suffix = opts.Suffix or ((element.Min == 0 and element.Max == 100) and "%" or "")
	element.Save = opts.Save == true
	element.Labels.Size = udim2(1, -72, 0, 0)
	element._label = Text(element.Header, "", 12, "Medium", "SubText", {
		Name = "Value",
		AnchorPoint = vector2(1, 0.5),
		Position = udim2(1, 0, 0.5, 0),
		Size = fromOffset(64, 16),
		AutomaticSize = AUTO.X,
		TextXAlignment = XALIGN.Right,
	})
	FitLabels(element, element._label)
	local rail = Create("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 22),
		LayoutOrder = 2,
		Parent = element.Stack,
	})
	Padding(rail, 0, 14, 10, 14)
	local track = Create("Frame", {
		Name = "Track",
		AnchorPoint = vector2(0, 0.5),
		Position = fromScale(0, 0.5),
		Size = udim2(1, 0, 0, 6),
		Parent = rail,
	})
	Corner(track, PILL)
	Bind(track, { BackgroundColor3 = "Track" })
	element._fill = Create("Frame", { Name = "Fill", Size = fromScale(0, 1), Parent = track })
	Corner(element._fill, PILL)
	Bind(element._fill, { BackgroundColor3 = "Accent" })
	element.Value = element:_Clean(opts.Default or opts.Value or element.Min)
	element:_Render(true)
	Register(element)
	return element
end

function Progress:_Clean(value)
	local low, high = min(self.Min, self.Max), max(self.Min, self.Max)
	local factor = 10 ^ self.Decimals
	return floor(clamp(tonumber(value) or self.Min, low, high) * factor + 0.5) / factor
end

function Progress:_Render(instant)
	local range = self.Max - self.Min
	local ratio = range ~= 0 and (self.Value - self.Min) / range or 0
	Tween(self._fill, { Size = fromScale(ratio, 1) }, instant and 0 or 0.45)
	self._label.Text = format("%." .. self.Decimals .. "f", self.Value) .. self.Suffix
end

function Progress:SetValue(value, silent)
	value = self:_Clean(value)
	if value == self.Value then
		return self
	end
	self.Value = value
	self:_Render()
	if silent then
		self:_Quiet()
	else
		self:_Emit(value)
	end
	return self
end

function Progress:SetMax(value)
	self.Max = value
	self.Value = self:_Clean(self.Value)
	self:_Render()
	return self
end

function Progress:_Save()
	return self.Value
end

function Progress:_Load(value)
	if type(value) == "number" then
		self:SetValue(value)
	end
end

function Container:AddStepper(a, b)
	local opts = Args(a, b)
	local element = setmetatable(Card(self, opts, "Stepper", false), Stepper)
	element.Min, element.Max = opts.Min or 0, opts.Max or 100
	element.Step = opts.Step or opts.Increment or 1
	if element.Step <= 0 then
		element.Step = 1
	end
	if element.Min > element.Max then
		element.Min, element.Max = element.Max, element.Min
	end
	element.Decimals = opts.Rounding or Decimals(element.Step)
	element.Suffix = opts.Suffix or ""
	element.Value = element:_Clean(opts.Default or opts.Value or element.Min)
	local capsule = Create("Frame", {
		Name = "Stepper",
		AnchorPoint = vector2(1, 0.5),
		Position = udim2(1, 0, 0.5, 0),
		Size = fromOffset(116, 30),
		ClipsDescendants = true,
		Parent = element.Header,
	})
	Corner(capsule, 6)
	Field(capsule)
	element._valueLabel = Text(capsule, "", 13, "Bold", "Text", {
		Name = "Value",
		Position = fromOffset(32, 0),
		Size = udim2(1, -64, 1, 0),
		TextXAlignment = XALIGN.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	element._valueOut = Text(capsule, "", 13, "Bold", "Text", {
		Name = "ValueOut",
		Position = fromOffset(32, 0),
		Size = udim2(1, -64, 1, 0),
		TextXAlignment = XALIGN.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = false,
	})
	element._roll = {}

	local low = format("%." .. element.Decimals .. "f", element.Min) .. element.Suffix
	local high = format("%." .. element.Decimals .. "f", element.Max) .. element.Suffix
	local sizer = Text(capsule, #low > #high and low or high, 13, "Bold", "Text", {
		Name = "Sizer",
		Size = fromOffset(0, 16),
		AutomaticSize = AUTO.X,
		TextTransparency = 1,
	})
	local function widen()
		local width = sizer.AbsoluteSize.X / max(element.Window:GetScale(), 0.01)
		local target = clamp(floor(width + 72.5), 116, 180)
		if abs(capsule.Size.X.Offset - target) > 1 then
			capsule.Size = fromOffset(target, 30)
		end
	end
	sizer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Schedule(widen, widen)
	end)
	widen()
	FitLabels(element, capsule)

	local function stepButton(kind, direction)
		local held = { Down = false, Id = 0 }
		local right = direction > 0
		local button = Create("TextButton", {
			Name = kind,
			AnchorPoint = vector2(right and 1 or 0, 0.5),
			Position = udim2(right and 1 or 0, right and -2 or 2, 0.5, 0),
			Size = fromOffset(28, 26),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = capsule,
		})
		Corner(button, 4)
		Bind(button, { BackgroundColor3 = "ElementHover" })
		Icon(kind, button, 12, function()
			local blocked = (direction < 0 and element.Value <= element.Min) or (direction > 0 and element.Value >= element.Max)
			return blocked and Theme.Placeholder or Theme.Text
		end, { AnchorPoint = vector2(0.5, 0.5), Position = fromScale(0.5, 0.5) })
		HoverFade(button, 0, function()
			held.Down = false
		end)
		button.InputBegan:Connect(function(input)
			if element.Locked or not IsPointer(input) then
				return
			end
			held.Down = true
			held.Id += 1
			local id = held.Id
			element:Increment(direction)
			delay(0.4, function()
				while held.Down and held.Id == id and element.Frame.Parent do
					if not element:Increment(direction) then
						break
					end
					task.wait(0.06)
				end
			end)
		end)
		button.InputEnded:Connect(function(input)
			if IsPointer(input) then
				held.Down = false
			end
		end)
		return button
	end
	element._minus = stepButton("Minus", -1)
	element._plus = stepButton("Plus", 1)
	element:_Render(true)
	Register(element)
	return element
end

function Stepper:_Clean(value)
	value = clamp(tonumber(value) or self.Min, self.Min, self.Max)
	value = clamp(self.Min + floor((value - self.Min) / self.Step + 0.5) * self.Step, self.Min, self.Max)
	local factor = 10 ^ self.Decimals
	return floor(value * factor + 0.5) / factor
end

function Stepper:_Render(instant, direction)
	local text = format("%." .. self.Decimals .. "f", self.Value) .. self.Suffix
	local animate = not instant and direction ~= nil
	Roll(self._roll, self._valueLabel, self._valueOut, text, fromOffset(32, 0), 14 * (direction or 1), animate)
	local low, high = self.Value <= self.Min, self.Value >= self.Max
	if instant or low ~= self._atMin or high ~= self._atMax then
		self._atMin, self._atMax = low, high
		RefreshTree(self._minus, instant and 0 or 0.15)
		RefreshTree(self._plus, instant and 0 or 0.15)
	end
end

function Stepper:Increment(direction)
	local before = self.Value
	self:SetValue(self.Value + self.Step * (direction or 1))
	return self.Value ~= before
end

function Stepper:SetValue(value, silent)
	value = self:_Clean(value)
	if value == self.Value then
		return self
	end
	local direction = value > self.Value and 1 or -1
	self.Value = value
	self:_Render(false, direction)
	if silent then
		self:_Quiet()
	else
		self:_Emit(value)
	end
	return self
end

function Stepper:_Save()
	return self.Value
end

function Stepper:_Load(value)
	if type(value) == "number" then
		self:SetValue(value)
	end
end

function Container:AddParagraph(a, b)
	local opts = type(a) == "string" and { Title = a, Content = type(b) == "string" and b or nil } or (a or {})
	local element = setmetatable(Card(self, {
		Title = opts.Title or "Paragraph",
		Description = opts.Content or opts.Description or "",
	}, "Paragraph", false), Paragraph)
	SetTextSize(element.DescLabel, 13)
	element.Window._elements[element] = true
	Adopt(element.Frame)
	return element
end

function Paragraph:SetContent(text)
	return self:SetDesc(text)
end

function Container:AddLabel(text, opts)
	if type(text) == "table" then
		opts, text = text, text.Text or text.Title
	end
	opts = opts or {}
	local frame = Create("Frame", {
		Name = "Label",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		LayoutOrder = NextOrder(self),
		Parent = self.Holder,
	})
	if self.Boxed then
		Padding(frame, 12, 14, 12, 14)
	else
		Padding(frame, 2, 6, 2, 6)
	end
	local label = Text(frame, text or "", opts.TextSize or 13, opts.Weight or "Regular", opts.Color or "SubText", {
		Size = udim2(1, 0, 0, 16),
		AutomaticSize = AUTO.Y,
		TextWrapped = true,
		RichText = true,
		TextXAlignment = opts.Center and XALIGN.Center or XALIGN.Left,
	})
	local object = {
		Frame = frame,
		Label = label,
		SetText = function(_, value)
			label.Text = tostring(value)
		end,
		SetVisible = function(item, visible)
			item._hidden = visible == false
			frame.Visible = not item._hidden
		end,
		Destroy = function()
			frame:Destroy()
		end,
	}
	insert((self.Tab or self)._misc, object)
	Adopt(frame)
	return object
end

function Container:AddDivider()
	local boxes = self._boxes
	local frame = Create("Frame", {
		Name = "Divider",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 12),
		LayoutOrder = NextOrder(self),
		Parent = boxes and self.Inner or self.Holder,
	})
	local box = boxes and self:_AddBox(frame)
	local object = {
		Frame = frame,
		Destroy = function()
			for index, entry in ipairs(boxes or {}) do
				if entry.Frame == box then
					local previous = boxes[index - 1].Frame
					for _, child in ipairs(box:GetChildren()) do
						if child:IsA("GuiObject") then
							child.Parent = previous
						end
					end
					if self.Holder == box then
						self.Holder = previous
					end
					remove(boxes, index)
					box:Destroy()
					self:_QueueSeparators()
					break
				end
			end
			frame:Destroy()
		end,
	}
	insert((self.Tab or self)._misc, object)
	Adopt(frame)
	return object
end

do
	local Greeting = Class()
	local Greetings = setmetatable({}, { __mode = "k" })
	local lastGreeting = clock()

	local function TickGreetings()
		if clock() - lastGreeting < 20 then
			return
		end
		lastGreeting = clock()
		for greeting in Greetings do
			if greeting.Frame.Parent then
				greeting:Refresh()
			else
				Greetings[greeting] = nil
			end
		end
		if next(Greetings) == nil then
			Pulse.Remove(TickGreetings)
		end
	end

	local Months = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
	local Weekdays = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
	local Holidays = {
		["1-1"] = { "Happy New Year, %s!", "Here's to a great year." },
		["2-14"] = { "Happy Valentine's Day, %s!", "Hope it's a sweet one." },
		["10-31"] = { "Happy Halloween, %s!", "Trick or treat?" },
		["12-24"] = { "It's Christmas Eve, %s!", "Almost time." },
		["12-25"] = { "Merry Christmas, %s!", "Hope you got something nice." },
		["12-31"] = { "Happy New Year's Eve, %s!", "Last day of the year." },
		["2-29"] = { "Happy Leap Day, %s!", "A bonus day, use it well." },
		["3-14"] = { "Happy Pi Day, %s!", "3.14159 and counting." },
		["3-17"] = { "Happy St. Patrick's Day, %s!", "May luck be on your side." },
		["4-1"] = { "Happy April Fools, %s!", "Trust nothing today." },
		["4-22"] = { "Happy Earth Day, %s!", "Be kind to the planet." },
		["5-4"] = { "May the 4th be with you, %s!", "Use the force wisely." },
		["6-21"] = { "Happy Music Day, %s!", "Play something good." },
		["7-30"] = { "Happy Friendship Day, %s!", "Say hi to a friend." },
		["8-8"] = { "Happy Cat Day, %s!", "Meow." },
		["8-26"] = { "Happy Dog Day, %s!", "Woof." },
		["9-19"] = { "Ahoy, %s!", "It's Talk Like a Pirate Day." },
		["10-1"] = { "Happy Coffee Day, %s!", "Fuel up." },
		["12-26"] = { "Happy Boxing Day, %s!", "Enjoy the leftovers." },
	}

	local Easter = { "Happy Easter, %s!", "Happy egg hunting." }
	local Thanksgiving = { "Happy Thanksgiving, %s!", "Lots to be thankful for." }

	local function MovableHoliday(now)
		local month, day = now.month, now.day
		if month == 11 then
			return if now.wday == 5 and day >= 22 and day <= 28 then Thanksgiving else nil
		end
		if month ~= 3 and month ~= 4 then
			return nil
		end
		local year = now.year or os.date("*t").year
		local a, b, c = year % 19, floor(year / 100), year % 100
		local h = (19 * a + b - floor(b / 4) - floor((b - floor((b + 8) / 25) + 1) / 3) + 15) % 30
		local l = (32 + 2 * (b % 4) + 2 * floor(c / 4) - h - c % 4) % 7
		local n = h + l - 7 * floor((a + 11 * h + 22 * l) / 451) + 114
		return if month == floor(n / 31) and day == n % 31 + 1 then Easter else nil
	end

	local function GreetingText(name, now)
		local hour = now.hour
		local title, line
		if hour < 3 then
			title, line = "Night owl, %s?", "Don't forget to sleep."
		elseif hour < 5 then
			title, line = "Still up, %s?", "The sun's almost up."
		elseif hour < 7 then
			title, line = "Early bird, %s!", "Up before everyone else."
		elseif hour < 12 then
			title, line = "Good morning, %s", "Have a great day."
		elseif hour < 17 then
			title, line = "Good afternoon, %s", "Hope your day's going well."
		elseif hour < 21 then
			title, line = "Good evening, %s", "Hope you had a good day."
		else
			title, line = "Good night, %s", "One more round before bed?"
		end
		local holiday = MovableHoliday(now) or Holidays[now.month .. "-" .. now.day]
		if holiday then
			title, line = holiday[1], holiday[2]
		elseif hour >= 7 then
			if now.wday == 6 then
				line = "It's Friday!"
			elseif now.wday == 7 or now.wday == 1 then
				line = "Enjoy your weekend."
			elseif now.wday == 2 and hour < 12 then
				line = "New week, fresh start."
			end
		end
		local date = Weekdays[now.wday] .. ", " .. now.day .. " " .. Months[now.month]
		return (string.gsub(title, "%%s", function()
			return name
		end)), date .. "  |  " .. line
	end

	function Container:AddGUI(opts)
		opts = opts or {}
		local element = setmetatable(Card(self, opts, "Greeting", false), Greeting)
		element.Name = opts.Name or LocalPlayer.DisplayName
		element.Greeting = opts.Greeting
		element.Static = opts.Description
		local size = opts.AvatarSize or 44
		local avatar = Create("ImageLabel", {
			Name = "Avatar",
			Size = fromOffset(size, size),
			Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(opts.UserId or LocalPlayer.UserId) .. "&w=150&h=150",
			Parent = element.Header,
		})
		Corner(avatar, PILL)
		Bind(avatar, { BackgroundColor3 = "Input" })
		Stroke(avatar, "Accent").Thickness = 2
		element.Avatar = avatar
		Set(element.Labels, { Position = fromOffset(size + 12, max(floor((size - 36) / 2), 0)) })
		element.Labels.Size = udim2(1, -(size + 12), 0, 0)
		SetTextSize(element.TitleLabel, 17)
		FontRegistry[element.TitleLabel].Weight = "Bold"
		element.TitleLabel.FontFace = Fonts.Bold
		element.DescLabel.Visible = true

		Greetings[element] = true
		Pulse.Add(TickGreetings)
		Register(element)
		element:Refresh()
		return element
	end
	Container.AddGreeting = Container.AddGUI

	function Greeting:Refresh(date)
		local now = type(date) == "table" and date or os.date("*t")
		local title, line = GreetingText(self.Name, now)
		if self.Greeting then
			local ok, customTitle, customLine = xpcall(self.Greeting, Trap, self.Name, now)
			if not ok then
				spawn(Report, self, customTitle)
			elseif customTitle then
				title, line = customTitle, customLine or line
			end
		end
		self.Title, self.Description = title, self.Static or line
		self.TitleLabel.Text = title
		self.DescLabel.Text = self.Description
		return self
	end

	function Greeting:SetName(name)
		self.Name = name
		return self:Refresh()
	end
end

do
	local function BareCard(element, opts)
		if opts.Title == nil and (element.Description or "") == "" then
			element.Header.Visible = false
			return 12
		end
		return 0
	end

	local Viewport, Picture, Radio, Code = Class(), Class(), Class(), Class()
	local Spinning = setmetatable({}, { __mode = "k" })
	local rad, sin, cos = math.rad, math.sin, math.cos
	local CFrame, Vector3 = CFrame, Vector3

	local function Spin(dt)
		for viewport in Spinning do
			if not viewport.Frame.Parent then
				Spinning[viewport] = nil
			elseif viewport.Spin ~= 0 and not viewport.Dragging and IsShown(viewport._view) then
				viewport.Yaw += rad(viewport.Spin) * dt
				viewport:_Aim()
			end
		end
		if next(Spinning) == nil then
			Pulse.Remove(Spin)
		end
	end

	function Container:AddViewport(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "Viewport", false), Viewport)
		element.Spin = opts.Spin == nil and 20 or (opts.Spin or 0)
		element.Yaw, element.Pitch = rad(opts.Yaw or 20), rad(opts.Pitch or 10)
		element.Zoom = opts.Zoom or 1
		local top = BareCard(element, opts)
		local box = Create("Frame", {
			Name = "Viewport",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, (opts.Height or 180) + 12 + top),
			LayoutOrder = 2,
			Parent = element.Stack,
		})
		Padding(box, top, 14, 12, 14)
		local view = Create("ViewportFrame", {
			Name = "View",
			Size = fromScale(1, 1),
			Ambient = RGB(170, 170, 170),
			LightColor = WHITE,
			LightDirection = Vector3.new(-1, -1, -1),
			Active = true,
			Parent = box,
		})
		Corner(view, 8)
		Bind(view, { BackgroundColor3 = "Input" })
		local camera = Create("Camera", { FieldOfView = opts.FieldOfView or 40, Parent = view })
		view.CurrentCamera = camera
		element._view, element._camera = view, camera

		view.InputBegan:Connect(function(input)
			if not IsPointer(input) then
				return
			end
			local last = input.Position
			element.Dragging = true
			SetScrolling(element, false)
			BeginDrag(input, function(position)
				local dx, dy = position.X - last.X, position.Y - last.Y
				last = position
				element.Yaw += rad(dx * 0.6)
				element.Pitch = clamp(element.Pitch + rad(dy * 0.4), rad(-70), rad(70))
				element:_Aim()
			end, function()
				element.Dragging = false
				SetScrolling(element, true)
			end)
		end)

		Register(element)
		element:SetObject(opts.Object or "Character")
		pcall(function()
			element:_Track(LocalPlayer.CharacterAdded, function()
				task.wait(1)
				if element.Object == "Character" and element.Frame.Parent then
					element:SetObject("Character")
				end
			end)
		end)
		Spinning[element] = true
		Pulse.Add(Spin)
		return element
	end

	function Viewport:SetObject(object)
		if self._model then
			self._model:Destroy()
			self._model = nil
		end
		self.Object = object
		local source = object == "Character" and LocalPlayer.Character or object
		if typeof(source) == "Instance" then
			local ok, copy = pcall(function()
				local archivable = source.Archivable
				source.Archivable = true
				local copy = source:Clone()
				source.Archivable = archivable
				return copy
			end)
			if ok and copy then
				for _, item in ipairs(copy:GetDescendants()) do
					if item:IsA("BaseScript") or item:IsA("Sound") then
						item:Destroy()
					end
				end
				copy.Parent = self._view
				self._model = copy
			end
		end
		local model, frame, size = self._model, nil, nil
		if model and model:IsA("Model") then
			frame, size = model:GetBoundingBox()
		elseif model and model:IsA("BasePart") then
			frame, size = model.CFrame, model.Size
		end
		self._frame = frame or CFrame.new()
		self._radius = size and size.Magnitude / 2 or 3
		self:_Aim()
		return self
	end

	function Viewport:_Aim()
		local frame, radius = self._frame or CFrame.new(), self._radius or 3
		local distance = radius / sin(rad(self._camera.FieldOfView) / 2) / max(self.Zoom, 0.1)
		local flat = frame.LookVector * cos(self.Yaw) + frame.RightVector * sin(self.Yaw)
		local direction = flat * cos(self.Pitch) + frame.UpVector * sin(self.Pitch)
		self._camera.CFrame = CFrame.lookAt(frame.Position + direction * distance, frame.Position)
	end

	function Viewport:SetSpin(speed)
		self.Spin = tonumber(speed) or 0
		return self
	end

	function Viewport:SetZoom(zoom)
		self.Zoom = tonumber(zoom) or 1
		self:_Aim()
		return self
	end

	function Viewport:Refresh()
		return self:SetObject(self.Object)
	end

	function Container:AddImage(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "Image", false), Picture)
		local top = BareCard(element, opts)
		local box = Create("Frame", {
			Name = "Picture",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, (opts.Height or 160) + 12 + top),
			LayoutOrder = 2,
			Parent = element.Stack,
		})
		Padding(box, top, 14, 12, 14)
		element._image = Create("ImageLabel", {
			Name = "Image",
			Size = fromScale(1, 1),
			ScaleType = Enum.ScaleType[opts.ScaleType or "Fit"],
			Image = ResolveImage(opts.Image),
			Parent = box,
		})
		Corner(element._image, 8)
		Bind(element._image, { BackgroundColor3 = "Input" })
		element._box = box
		element._top = top
		Register(element)
		return element
	end

	function Picture:SetImage(image)
		self._image.Image = ResolveImage(image)
		return self
	end

	function Picture:SetHeight(height)
		self._box.Size = udim2(1, 0, 0, height + 12 + self._top)
		return self
	end

	function Container:AddRadio(a, b)
		local opts = Args(a, b)
		local element = setmetatable(Card(self, opts, "Radio", false), Radio)
		element.Values = clone(opts.Values or opts.Options or {})
		local default = opts.Value
		if default == nil then
			default = opts.Default
		end
		default = ResolveChoice(element.Values, default)
		element.Value = find(element.Values, default) and default or element.Values[1]
		element.Rows = {}
		local list = Create("Frame", {
			Name = "Choices",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			LayoutOrder = 2,
			Parent = element.Stack,
		})
		Padding(list, 0, 8, 8, 8)
		List(list, 0)
		element._list = list
		element:_Build()
		Register(element)
		return element
	end

	function Radio:_Build()
		for _, row in ipairs(self.Rows) do
			row.Button:Destroy()
		end
		clear(self.Rows)
		for index, value in ipairs(self.Values) do
			local row = { Value = value, Hovered = false }
			local button = Create("TextButton", {
				Name = "Choice",
				Size = udim2(1, 0, 0, 34),
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Parent = self._list,
			})
			Corner(button, 6)
			Bind(button, { BackgroundColor3 = "ElementHover" })
			local ring = Create("Frame", {
				Name = "Ring",
				AnchorPoint = vector2(0, 0.5),
				Position = udim2(0, 8, 0.5, 0),
				Size = fromOffset(18, 18),
				BackgroundTransparency = 1,
				Parent = button,
			})
			Corner(ring, PILL)
			local stroke = Stroke(ring, function()
				return self.Value == value and Theme.Accent or Theme.ToggleBorder
			end)
			stroke.Thickness = 2
			local dot = Create("Frame", {
				Name = "Dot",
				AnchorPoint = vector2(0.5, 0.5),
				Position = fromScale(0.5, 0.5),
				Size = fromOffset(8, 8),
				Parent = ring,
			})
			Corner(dot, PILL)
			Bind(dot, { BackgroundColor3 = "Accent" })
			local grow = Create("UIScale", { Scale = 0, Parent = dot })
			Text(button, tostring(value), 13, "Regular", "Text", {
				Position = fromOffset(36, 0),
				Size = udim2(1, -44, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			row.Render = function(instant)
				local time = instant and 0 or 0.2
				Tween(button, { BackgroundTransparency = row.Hovered and 0 or 1 }, time)
				Tween(grow, { Scale = self.Value == value and 1 or 0 }, instant and 0 or 0.25)
				Refresh(stroke, time)
			end
			Hover(button, function()
				row.Hovered = true
				row.Render()
			end, function()
				row.Hovered = false
				row.Render()
			end)
			button.Activated:Connect(function()
				if not self.Locked then
					self:SetValue(value)
				end
			end)
			row.Button = button
			row.Render(true)
			insert(self.Rows, row)
			Adopt(button)
		end
	end

	function Radio:SetValue(value, silent)
		value = ResolveChoice(self.Values, value)
		if value == self.Value or not find(self.Values, value) then
			return self
		end
		self.Value = value
		for _, row in ipairs(self.Rows) do
			row.Render()
		end
		if silent then
			self:_Quiet()
		else
			self:_Emit(value)
		end
		return self
	end

	function Radio:SetValues(values)
		self.Values = clone(values or {})
		if not find(self.Values, self.Value) then
			self.Value = self.Values[1]
		end
		self:_Build()
		self:_Quiet()
		return self
	end

	function Radio:_Save()
		return self.Value
	end

	function Radio:_Load(value)
		self:SetValue(value)
	end

	function Container:AddCode(a, b)
		local opts = Args(a, b)
		opts.Title = opts.Title or "Code"
		local element = setmetatable(Card(self, opts, "Code", false), Code)
		element.Code = tostring(opts.Code or "")
		element.Labels.Size = udim2(1, -76, 0, 0)

		local copy = Create("TextButton", {
			Name = "Copy",
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, 0, 0.5, 0),
			Size = fromOffset(64, 26),
			ZIndex = 2,
			Parent = element.Header,
		})
		Corner(copy, PILL)
		Stroke(copy, "ElementBorder")
		local hovered = false
		Bind(copy, {
			BackgroundColor3 = function()
				return hovered and Theme.ElementHover or Theme.Element
			end,
		})
		local copyLabel = Text(copy, "Copy", 12, "Medium", "Text", { Size = fromScale(1, 1), TextXAlignment = XALIGN.Center })
		Hover(copy, function()
			hovered = true
			Refresh(copy, 0.15)
		end, function()
			hovered = false
			Refresh(copy, 0.2)
		end)
		local copies = 0
		copy.Activated:Connect(function()
			if not CopyText(element.Code) then
				UbunLuaU:Notify({ Title = "Can't copy", Content = "Your executor has no clipboard function.", Type = "Error", Duration = 3 })
				return
			end
			copies += 1
			local mine = copies
			copyLabel.Text = "Copied"
			delay(1.5, function()
				if mine == copies then
					copyLabel.Text = "Copy"
				end
			end)
		end)

		local box = Create("Frame", {
			Name = "Code",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			LayoutOrder = 2,
			Parent = element.Stack,
		})
		Padding(box, 0, 14, 12, 14)
		local inner = Create("Frame", { Name = "Block", Size = udim2(1, 0, 0, 0), AutomaticSize = AUTO.Y, Parent = box })
		Corner(inner, 8)
		Stroke(inner, "InputBorder")
		Bind(inner, { BackgroundColor3 = "Input" })
		element._text = Text(inner, element.Code, 12, "Regular", "Text", {
			Name = "Source",
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		Padding(element._text, 10, 12, 10, 12)
		SetFace(element._text, function()
			return FontAt(FontFamily(UbunLuaU.MonoFontName) or UbunLuaU.Font, "Regular")
		end)
		MirrorSkip[element._text] = "all"
		element._copy = copy
		Register(element)
		return element
	end

	function Code:SetCode(text)
		self.Code = tostring(text or "")
		self._text.Text = self.Code
		return self
	end
end

local Tab = setmetatable({}, { __index = Container })
Tab.__index = Tab
local Section = setmetatable({}, { __index = Container })
Section.__index = Section

function Tab:Select()
	self.Window:SelectTab(self)
	return self
end

function Tab:SetTitle(text: string)
	self.Title = text
	self._label.Text = text
	if self._initial then
		self._initial.Text = FirstLetter(text)
	end
	if self.Selected then
		self.Window.PageTitle.Text = text
	end
	return self
end

function Tab:_Render(instant)
	local time = instant and 0 or 0.22
	Tween(self.Button, { BackgroundTransparency = (self.Hovered and not self.Selected) and 0.45 or 1 }, time)
	Refresh(self._label, time)
	if self._initial then
		Refresh(self._initial, time)
	end
	if self._icon then
		Refresh(self._icon, time)
	end
end

function Tab:AddSection(title, opts)
	if type(title) == "table" then
		opts, title = title, title.Title
	end
	opts = opts or {}
	local section = setmetatable({
		Window = self.Window,
		Tab = self,
		Page = self.Page,
		Title = title or "Section",
		Collapsible = opts.Collapsible ~= false,
		Opened = opts.Opened ~= false,
		Boxed = opts.Boxed ~= false,
		_cards = {},
		_token = 0,
	}, Section)

	local frame = Create("Frame", {
		Name = "Section",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		LayoutOrder = NextOrder(self),
		Parent = self.Holder,
	})
	Padding(frame, self._order > 1 and 8 or 0, 0, 0, 0)
	List(frame, 6)
	local header = Create("TextButton", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 28),
		LayoutOrder = 1,
		Parent = frame,
	})
	section._label = Text(header, section.Title, 14, "Bold", "Text", {
		Position = fromOffset(6, 0),
		Size = udim2(1, -36, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if section.Collapsible then
		local hovered = false
		Corner(header, 6)
		Bind(header, { BackgroundColor3 = "ElementHover" })
		section._chevron = Icon("ChevronDown", header, 14, function()
			return hovered and Theme.Text or Theme.SubText
		end, {
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -8, 0.5, 0),
			Rotation = section.Opened and 0 or -90,
		})
		Hover(header, function()
			hovered = true
			Tween(header, { BackgroundTransparency = 0.6 }, 0.15)
			RefreshTree(section._chevron, 0.15)
		end, function()
			hovered = false
			Tween(header, { BackgroundTransparency = 1 }, 0.2)
			RefreshTree(section._chevron, 0.2)
		end)
		header.Activated:Connect(function()
			section:SetOpened(not section.Opened)
		end)
	end
	if opts.Description then
		section._description = Text(frame, opts.Description, 12, "Regular", "SubText", {
			Size = udim2(1, -12, 0, 0),
			AutomaticSize = AUTO.Y,
			TextWrapped = true,
			LayoutOrder = 2,
		})
		Padding(section._description, 0, 0, 2, 6)
	end

	local content = Create("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = section.Opened and AUTO.Y or AUTO.None,
		ClipsDescendants = true,
		LayoutOrder = 3,
		Parent = frame,
	})
	Padding(content, 1)
	local inner = Create("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		Visible = section.Opened,
		Parent = content,
	})
	section.Frame, section.Content, section.Inner = frame, content, inner
	if section.Boxed then
		List(inner, 0)
		section._boxes = {}
		local box = section:_AddBox()
		section._empty = Text(box, "Nobody here but us chickens!", 13, "Regular", "SubText", {
			Size = udim2(1, 0, 0, 44),
			TextWrapped = true,
			TextXAlignment = XALIGN.Center,
			LayoutOrder = 2147483647,
		})
	else
		List(inner, 8)
		Container._Chickens(inner)
		section.Holder = inner
	end
	insert(self._sections, section)
	Adopt(frame)
	return section
end

function Section:_AddBox(spacer)
	local box = Create("Frame", {
		Name = "Box",
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		LayoutOrder = NextOrder(self),
		Parent = self.Inner,
	})
	Corner(box, 12)
	Stroke(box, "ElementBorder")
	Bind(box, { BackgroundColor3 = "Element" })
	BindAlpha(box, "BackgroundTransparency", function()
		return clamp(Theme.ElementTransparency + Clearness() * 0.6, 0, 0.95)
	end)
	List(box, 0)

	local function queue()
		self:_QueueSeparators()
	end
	box.ChildAdded:Connect(function(child)
		if child:IsA("GuiObject") then
			child:GetPropertyChangedSignal("Visible"):Connect(queue)
			queue()
		end
	end)
	box.ChildRemoved:Connect(queue)

	insert(self._boxes, { Frame = box, Spacer = spacer })
	self.Holder = box
	Adopt(box)
	return box
end

function Section:_UpdateSeparators()
	if not self.Boxed then
		return
	end

	local owners = {}
	for _, element in ipairs(self._cards) do
		owners[element.Frame] = element
	end

	local shown = false
	for _, box in ipairs(self._boxes) do
		local visible = {}
		for _, child in ipairs(box.Frame:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible and child ~= self._empty then
				insert(visible, child)
			end
		end
		table.sort(visible, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)

		local count = #visible
		for index, child in ipairs(visible) do
			local element = owners[child]
			if element then
				element._separator.Visible = index > 1

				local top = index == 1 and 12 or 0
				local bottom = index == count and 12 or 0
				if element._edgeTop ~= top or element._edgeBottom ~= bottom then
					element._edgeTop, element._edgeBottom = top, bottom
					Element._Edges(element._corner, top, bottom)
					if element._lockCorner then
						Element._Edges(element._lockCorner, top, bottom)
					end
				end
			end
		end

		box.Frame.Visible = count > 0
		if box.Spacer then
			box.Spacer.Visible = shown and count > 0
		end
		shown = shown or count > 0
	end

	if self._empty then
		self._empty.Visible = not shown
		if not shown then
			self._boxes[1].Frame.Visible = true
		end
	end
end

function Section:_QueueSeparators()
	if self._queued then
		return
	end
	self._queued = true
	defer(function()
		self._queued = false
		self:_UpdateSeparators()
	end)
end

function Section:SetOpened(state)
	state = state and true or false
	if state == self.Opened then
		return self
	end
	self.Opened = state
	self._token += 1
	local token = self._token
	local content, inner = self.Content, self.Inner
	if state then
		inner.Visible = true
	end
	local height = floor(inner.AbsoluteSize.Y / self.Window:GetScale() + 0.5) + 2
	content.AutomaticSize = AUTO.None
	if state then
		content.Size = udim2(1, 0, 0, 0)
		local _, time = Tween(content, { Size = udim2(1, 0, 0, height) }, 0.35)
		delay(time, function()
			if token == self._token and self.Opened then
				content.AutomaticSize = AUTO.Y
				content.Size = udim2(1, 0, 0, 0)
			end
		end)
	else
		content.Size = udim2(1, 0, 0, height)
		local _, time = Tween(content, { Size = udim2(1, 0, 0, 0) }, 0.3)
		delay(time, function()
			if token == self._token and not self.Opened then
				inner.Visible = false
			end
		end)
	end
	if self._chevron then
		Tween(self._chevron, { Rotation = state and 0 or -90 }, 0.3)
	end
	return self
end

function Section:SetTitle(text)
	self.Title = text
	self._label.Text = text
	return self
end

function Section:SetVisible(visible)
	self._hidden = visible == false
	self.Frame.Visible = not self._hidden
	if self.Window._query ~= "" then
		self.Window:_Filter(self.Window._query)
	end
	return self
end

local Window = {}
Window.__index = Window

do
	local function ControlButton(parent, name, size, hit, order, color)
		local state = { Hovered = false, Pressed = false }
		local button = Create("TextButton", {
			Name = name,
			BackgroundTransparency = 1,
			Size = fromOffset(hit, hit),
			LayoutOrder = order,
			ZIndex = 3,
			Parent = parent,
		})
		local face = Create("Frame", {
			Name = "Face",
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = fromOffset(size, size),
			ZIndex = 3,
			Parent = button,
		})
		Bind(face, {
			BackgroundColor3 = function()
				local base = color or Theme.ControlButton
				if state.Pressed then
					return color and Darken(base, 0.18) or base:Lerp(Theme.Text, 0.22)
				elseif state.Hovered then
					return color and Lighten(base, 0.15) or base:Lerp(Theme.Text, 0.11)
				end
				return base
			end,
		})
		TrackPress(button, function(pressed)
			state.Pressed = pressed
			Refresh(face, pressed and 0.08 or 0.15)
		end)
		Hover(button, function()
			state.Hovered = true
			Refresh(face, 0.15)
		end, function()
			state.Hovered, state.Pressed = false, false
			Refresh(face, 0.2)
		end)
		return button, face
	end

	local function RoundButton(parent, name, iconKind, size, hit, order)
		local button, face = ControlButton(parent, name, size, hit, order)
		Corner(face, PILL)
		local function icon(kind)
			local asset = Hide.Icon(kind)
			local image = Create("ImageLabel", {
				Name = kind,
				AnchorPoint = vector2(0.5, 0.5),
				Position = fromScale(0.5, 0.5),
				Size = asset and fromOffset(14, 14) or fromOffset(12, 12),
				BackgroundTransparency = 1,
				Image = asset or "rbxassetid://" .. UbunLuaU.Enums.Images[kind],
				ZIndex = 3,
				Parent = face,
			})
			Bind(image, { ImageColor3 = "Text" })
			return image
		end
		return button, icon(iconKind), icon
	end

	local function LightButton(parent, name, size, hit, order)
		local button, face = ControlButton(parent, name, size, hit, order, UbunLuaU.Enums.WindowButtonColors[name])
		Corner(face, PILL)
		Create("UIStroke", { Color = BLACK, Transparency = 0.82, Parent = face })
		return button
	end

	local function HeaderButton(parent, name, image, anchorX, position)
		local button = Create("TextButton", {
			Name = name,
			AnchorPoint = vector2(anchorX, 0.5),
			Position = position,
			Size = fromOffset(28, 28),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = parent,
		})
		Corner(button, 6)
		Bind(button, { BackgroundColor3 = "ControlButton" })
		Bind(Create("ImageLabel", {
			Name = "Icon",
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = fromOffset(18, 18),
			BackgroundTransparency = 1,
			Image = ResolveImage(image),
			ZIndex = 3,
			Parent = button,
		}), { ImageColor3 = "Text" })
		HoverFade(button, 0.3)
		return button
	end

	function UbunLuaU:CreateWindow(config: WindowConfig?)
		local config: WindowConfig = config or {}
		local family = config.Font and FontFamily(config.Font)
		if family then
			self.Font = family
			self.FontName = type(config.Font) == "string" and config.Font or family
		end
		self.FontWeight = WeightName(config.FontWeight) or self.FontWeight
		if config.TextScale then
			TextScale = clamp(config.TextScale, 0.8, 1.4)
		end
		BuildFonts()
		ApplyTypography()
		if config.Roundness then
			Roundness = clamp(config.Roundness, 0, 2)
		end
		if config.NotificationPosition then
			self.NotificationPosition = config.NotificationPosition
		end
		if config.Animations ~= nil then
			self.Animations = config.Animations
		end
		if config.AnimationSpeed then
			self.AnimationSpeed = config.AnimationSpeed
		end
		if config.Transparency then
			self.Transparency = clamp(config.Transparency, 0, 0.9)
			self.Transparent = config.Transparency > 0
		end
		if config.Transparent ~= nil then
			self.Transparent = config.Transparent == true
		end
		if config.Accent then
			self.Accent = config.Accent
		end
		if config.Folder then
			self.Folder = config.Folder
		end
		if self.Themes[config.Theme or ""] then
			self.ThemeName = config.Theme
		end
		BuildTheme(self.ThemeName)
		local gui = EnsureGui()

		local size = ToVector2(config.Size, IsMobile and vector2(520, 340) or vector2(620, 460))
		local radius = config.CornerRadius or 12
		local toggleKey = config.ToggleKey
		if toggleKey == nil then
			toggleKey = Enum.KeyCode.RightControl
		end
		local buttonMode = config.ToggleButton
		if buttonMode == false or buttonMode == "Never" then
			buttonMode = "Never"
		elseif buttonMode == true or buttonMode == "Always" then
			buttonMode = "Always"
		else
			buttonMode = "Auto"
		end

		local window = setmetatable({
			Title = config.Title or "Ubun-LuaU",
			SubTitle = config.SubTitle or "",
			Size = size,
			MinSize = ToVector2(config.MinSize, vector2(440, 290)),
			TabWidth = config.TabWidth or (IsMobile and 168 or 188),
			ToggleKey = ToKeyCode(toggleKey),
			AutoScale = config.AutoScale ~= false,
			UserScale = config.Scale or 1,
			BaseScale = 1,
			Resizable = config.Resizable ~= false,
			Draggable = config.Draggable ~= false,
			UnloadOnClose = config.UnloadOnClose ~= false,
			ToggleButtonMode = buttonMode,
			Radius = radius,
			Tabs = {},
			Visible = false,
			Maximized = false,
			SearchOpen = false,
			SidebarCollapsed = false,
			_query = "",
			_listTop = 0,
			_elements = {},
		}, Window)
		local tabWidth = window.TabWidth
		CConsole.setTitle(config.Title)

		local cascade = ((Peers.Slot() - 1) % 6) * 32
		local holder = Create("Frame", {
			Name = "UbunLuaUWindow",
			AnchorPoint = vector2(0.5, 0.5),
			Position = config.Position or udim2(0.5, cascade, 0.5, cascade),
			Size = fromOffset(size.X, size.Y),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = gui,
		})
		local scale = Create("UIScale", { Parent = holder })
		local body = Create("Frame", { Name = "Body", BackgroundTransparency = 1, Size = fromScale(1, 1), Parent = holder })
		local fade = Create("CanvasGroup", {
			Name = "Fade",
			BackgroundTransparency = 1,
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = udim2(1, 48, 1, 48),
			Visible = false,
			Parent = holder,
		})
		local slot = Create("Frame", {
			Name = "Slot",
			BackgroundTransparency = 1,
			Position = fromOffset(24, 24),
			Size = udim2(1, -48, 1, -48),
			Parent = fade,
		})
		window._fade, window._slot, window._progress = fade, slot, 0
		local shadow = Create("ImageLabel", {
			Name = "Shadow",
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = udim2(1, 47, 1, 47),
			BackgroundTransparency = 1,
			Image = "rbxassetid://" .. UbunLuaU.Enums.Images.Shadow,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(49, 49, 450, 450),
			ZIndex = 0,
			Visible = config.Shadow ~= false,
			Parent = body,
		})
		Bind(shadow, { ImageColor3 = "Shadow" })
		BindAlpha(shadow, "ImageTransparency", function()
			return min(1, Theme.ShadowTransparency + Clearness() * 0.6)
		end)

		local main = Create("Frame", {
			Name = "Main",
			Size = fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Active = true,
			Parent = body,
		})
		Corner(main, radius)
		Stroke(main, "Border")

		local function shell()
			return clamp(Clearness(), 0, 0.9)
		end
		window._surfaces = {
			Header = NewSurface(main, {
				Name = "HeaderBackground",
				Size = udim2(1, 0, 0, TOPBAR),
				Radius = radius,
				Corners = { TopLeft = true, TopRight = true },
				Color = "Headerbar",
				Alpha = shell,
			}),
			Sidebar = NewSurface(main, {
				Name = "SidebarBackground",
				Position = fromOffset(0, TOPBAR),
				Size = udim2(0, tabWidth, 1, -TOPBAR),
				Radius = radius,
				Corners = { BottomLeft = true },
				Color = "Sidebar",
				Alpha = shell,
			}),
			Content = NewSurface(main, {
				Name = "ContentBackground",
				Position = fromOffset(tabWidth, TOPBAR),
				Size = udim2(1, -tabWidth, 1, -TOPBAR),
				Radius = radius,
				Corners = { BottomRight = true },
				Color = "Background",
				Alpha = shell,
			}),
		}

		local topbar = Create("Frame", { Name = "Topbar", BackgroundTransparency = 1, Size = udim2(1, 0, 0, TOPBAR), ZIndex = 2, Parent = main })
		local leftZone = Create("Frame", {
			Name = "SidebarHeader",
			BackgroundTransparency = 1,
			Size = udim2(0, tabWidth, 1, 0),
			ClipsDescendants = true,
			ZIndex = 2,
			Parent = topbar,
		})
		local rightZone = Create("Frame", {
			Name = "ContentHeader",
			BackgroundTransparency = 1,
			Position = fromOffset(tabWidth, 0),
			Size = udim2(1, -tabWidth, 1, 0),
			ZIndex = 2,
			Parent = topbar,
		})

		local circleSize, hit, gap = IsMobile and 26 or 22, IsMobile and 30 or 24, IsMobile and 6 or 8
		local controls = Create("Frame", {
			Name = "Controls",
			BackgroundTransparency = 1,
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -10, 0.5, 0),
			Size = fromOffset(hit * 3 + gap * 2, hit),
			ZIndex = 3,
			Parent = rightZone,
		})
		List(controls, gap, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
		RoundButton(controls, "Minimize", "Minus", circleSize, hit, 1)
		local _, maximizeIcon, makeIcon = RoundButton(controls, "Maximize", "Maximize", circleSize, hit, 2)
		local restoreIcon = makeIcon("Restore")
		restoreIcon.Visible = false
		RoundButton(controls, "Close", "Close", circleSize, hit, 3)
		local controlsWidth = hit * 3 + gap * 2 + 10

		local lightSize, lightHit = IsMobile and 15 or 13, IsMobile and 26 or 21
		local lights = Create("Frame", {
			Name = "Lights",
			BackgroundTransparency = 1,
			AnchorPoint = vector2(1, 0.5),
			Position = udim2(1, -10, 0.5, 0),
			Size = fromOffset(lightHit * 3, lightHit),
			Visible = false,
			ZIndex = 3,
			Parent = rightZone,
		})
		List(lights, 0, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
		LightButton(lights, "Minimize", lightSize, lightHit, 1)
		LightButton(lights, "Maximize", lightSize, lightHit, 2)
		LightButton(lights, "Close", lightSize, lightHit, 3)

		local searchButton = HeaderButton(leftZone, "SearchButton", config.SearchIcon or Hide.Icon("Search") or 118685771787843, 0, udim2(0, 6, 0.5, 0))
		local menuButton = HeaderButton(leftZone, "MenuButton", config.MenuIcon or Hide.Icon("Menu") or 90812069520281, 1, udim2(1, -6, 0.5, 0))

		local titleRow = Create("CanvasGroup", {
			Name = "Title",
			BackgroundTransparency = 1,
			Position = fromOffset(40, 0),
			Size = udim2(0, tabWidth - 80, 1, 0),
			ClipsDescendants = true,
			ZIndex = 3,
			Parent = leftZone,
		})
		local logo
		if config.Icon then
			logo = Create("ImageLabel", {
				Name = "Logo",
				AnchorPoint = vector2(0, 0.5),
				Position = fromScale(0, 0.5),
				Size = fromOffset(18, 18),
				BackgroundTransparency = 1,
				Image = ResolveImage(config.Icon),
				ZIndex = 3,
				Parent = titleRow,
			})
		else
			logo = Create("Frame", {
				Name = "Logo",
				AnchorPoint = vector2(0, 0.5),
				Position = fromScale(0, 0.5),
				Size = fromOffset(18, 18),
				ZIndex = 3,
				Parent = titleRow,
			})
			Corner(logo, 5)
			Bind(logo, { BackgroundColor3 = "Accent" })
			Text(logo, FirstLetter(window.Title), 12, "Bold", "AccentText", {
				Size = fromScale(1, 1),
				TextXAlignment = XALIGN.Center,
				ZIndex = 3,
			})
		end
		local titleStack = Create("Frame", {
			Name = "Text",
			BackgroundTransparency = 1,
			Size = fromScale(1, 1),
			ZIndex = 3,
			Parent = titleRow,
		})
		Padding(titleStack, 0, 0, 0, 24)
		List(titleStack, 0, nil, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		window.TitleLabel = Text(titleStack, window.Title, 14, "Bold", "Text", {
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 1,
			ZIndex = 3,
		})
		window.SubTitleLabel = Text(titleStack, window.SubTitle, 11, "Regular", "SubText", {
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 2,
			Visible = window.SubTitle ~= "",
			ZIndex = 3,
		})
		local pageTitle = Text(rightZone, "", 14, "Bold", "Text", {
			Name = "PageTitle",
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = udim2(1, -(controlsWidth * 2 + 16), 0, 20),
			TextXAlignment = XALIGN.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
		})

		local headerRule = Create("Frame", { Name = "Divider", Position = fromOffset(0, TOPBAR - 1), Size = udim2(1, 0, 0, 1), ZIndex = 3, Parent = main })
		Bind(headerRule, { BackgroundColor3 = "Divider" })
		local sideRule = Create("Frame", { Name = "Separator", Position = fromOffset(tabWidth - 1, 0), Size = udim2(0, 1, 1, 0), ZIndex = 3, Parent = main })
		Bind(sideRule, { BackgroundColor3 = "Divider" })

		local sidebar = Create("Frame", {
			Name = "Sidebar",
			BackgroundTransparency = 1,
			Position = fromOffset(0, TOPBAR),
			Size = udim2(0, tabWidth - 1, 1, -TOPBAR),
			ClipsDescendants = true,
			ZIndex = 2,
			Parent = main,
		})
		if config.Search ~= false then
			local search = Create("Frame", {
				Name = "Search",
				Position = fromOffset(8, -38),
				Size = udim2(1, -16, 0, 30),
				ZIndex = 4,
				Parent = sidebar,
			})
			Corner(search, 6)
			local box = Create("TextBox", {
				Name = "Box",
				BackgroundTransparency = 1,
				Position = fromOffset(10, 0),
				Size = udim2(1, -20, 1, 0),
				PlaceholderText = "Search",
				ClearTextOnFocus = false,
				Weight = "Regular",
				TextSize = 13,
				TextXAlignment = XALIGN.Left,
				ZIndex = 4,
				Parent = search,
			})
			Bind(box, { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" })
			Field(search, nil, box)
			box:GetPropertyChangedSignal("Text"):Connect(function()
				window:_Filter(box.Text)
			end)
			window.SearchBox, window._searchFrame = box, search
		else
			searchButton.Visible = false
		end

		local footerHeight = config.PlayerInfo ~= false and 56 or 0
		local tabList = Create("ScrollingFrame", {
			Name = "Tabs",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 1, -footerHeight),
			CanvasSize = udim2(),
			ScrollBarThickness = 0,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 3,
			Parent = sidebar,
		})
		local rows = Create("Frame", {
			Name = "Rows",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			Parent = tabList,
		})
		Padding(rows, 6, 8, 8, 8)
		List(rows, TAB_GAP)
		window._rows = rows

		AutoCanvas(window, tabList, rows, "AbsoluteSize", 0)

		local lens = Create("Frame", {
			Name = "Selection",
			Position = fromOffset(11, 15),
			Size = fromOffset(3, 16),
			ZIndex = 2,
			Visible = false,
			Parent = tabList,
		})
		Corner(lens, 2)
		Bind(lens, { BackgroundColor3 = "Accent" })

		if footerHeight > 0 then
			local footer = Create("Frame", {
				Name = "Player",
				BackgroundTransparency = 1,
				AnchorPoint = vector2(0, 1),
				Position = fromScale(0, 1),
				Size = udim2(1, 0, 0, footerHeight),
				ZIndex = 4,
				Parent = sidebar,
			})
			local rule = Create("Frame", { Name = "Rule", Size = udim2(1, 0, 0, 1), ZIndex = 4, Parent = footer })
			Bind(rule, { BackgroundColor3 = "Divider" })
			local avatar = Create("ImageLabel", {
				Name = "Avatar",
				AnchorPoint = vector2(0, 0.5),
				Position = udim2(0, 10, 0.5, 0),
				Size = fromOffset(32, 32),
				Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150",
				ZIndex = 4,
				Parent = footer,
			})
			Corner(avatar, PILL)
			Stroke(avatar, "ElementBorder")
			Bind(avatar, { BackgroundColor3 = "Input" })
			local displayName = Text(footer, LocalPlayer.DisplayName, 13, "Bold", "Text", {
				Name = "DisplayName",
				AnchorPoint = vector2(0, 1),
				Position = fromOffset(50, footerHeight / 2 + 1),
				Size = fromOffset(tabWidth - 59, 16),
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 4,
			})
			local userName = Text(footer, "@" .. LocalPlayer.Name, 11, "Regular", "SubText", {
				Name = "Username",
				Position = fromOffset(50, footerHeight / 2 + 1),
				Size = fromOffset(tabWidth - 59, 14),
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 4,
			})
			window.PlayerCard = footer
			window._playerLabels = { displayName, userName }
		end

		local content = Create("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = fromOffset(tabWidth, TOPBAR),
			Size = udim2(1, -tabWidth, 1, -TOPBAR),
			ZIndex = 2,
			Parent = main,
		})
		local pages = Create("Frame", { Name = "Pages", BackgroundTransparency = 1, ClipsDescendants = true, Size = fromScale(1, 1), ZIndex = 2, Parent = content })
		window._groups = {
			Create("CanvasGroup", { Name = "Transition", BackgroundTransparency = 1, Size = fromScale(1, 1), ZIndex = 2, Visible = false, Parent = pages }),
			Create("CanvasGroup", { Name = "Transition", BackgroundTransparency = 1, Size = fromScale(1, 1), ZIndex = 2, Visible = false, Parent = pages }),
		}

		local handles = {}
		local outside, inside = IsMobile and 14 or 6, IsMobile and 10 or 4
		local thick, corner = outside + inside, IsMobile and 30 or 18
		local middle = (inside - outside) / 2
		for _, spec in ipairs({
			{ "ns", 0, -1 }, { "ns", 0, 1 }, { "ew", -1, 0 }, { "ew", 1, 0 },
			{ "nwse", -1, -1 }, { "nesw", 1, -1 }, { "nesw", -1, 1 }, { "nwse", 1, 1 },
		}) do
			local kind, sx, sy = spec[1], spec[2], spec[3]
			local isCorner = sx ~= 0 and sy ~= 0
			local handle = Create("TextButton", {
				Name = "Resize",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				AnchorPoint = vector2(0.5, 0.5),
				Position = udim2((sx + 1) / 2, isCorner and 0 or -sx * middle, (sy + 1) / 2, isCorner and 0 or -sy * middle),
				Size = isCorner and fromOffset(corner, corner)
					or sx == 0 and udim2(1, -corner, 0, thick)
					or udim2(0, thick, 1, -corner),
				ZIndex = isCorner and 51 or 50,
				Visible = window.Resizable,
				Parent = holder,
			})
			insert(handles, { Object = handle, Kind = kind, X = sx, Y = sy })
		end

		window.Gui, window.Holder, window.UIScale, window.Body, window.Main = gui, holder, scale, body, main
		window.Topbar, window.TabList, window.PageTitle, window.Pages = topbar, tabList, pageTitle, pages
		window.Logo, window._titleRow = logo, titleRow
		window._lens, window._home, window._handles = lens, holder.Position, handles
		window._titleOut = Text(rightZone, "", 14, "Bold", "Text", {
			Name = "PageTitleOut",
			AnchorPoint = vector2(0.5, 0.5),
			Position = fromScale(0.5, 0.5),
			Size = udim2(1, -(controlsWidth * 2 + 16), 0, 20),
			TextXAlignment = XALIGN.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Visible = false,
			ZIndex = 3,
		})
		window._shadow = shadow
		window._searchButton, window._menuButton = searchButton, menuButton
		window._maximizeIcon, window._restoreIcon = maximizeIcon, restoreIcon
		window._zones = { Left = leftZone, Right = rightZone, Sidebar = sidebar, Content = content, Rule = sideRule }

		local lastTap = 0
		topbar.InputBegan:Connect(function(input)
			if not IsPointer(input) or not Peers.Owns(vector2(input.Position.X, input.Position.Y)) then
				return
			end
			local point = input.Position
			for _, handle in ipairs(handles) do
				local object = handle.Object
				local p, s = object.AbsolutePosition, object.AbsoluteSize
				if object.Visible and point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y then
					return
				end
			end
			for _, area in ipairs({ controls, lights, searchButton, menuButton }) do
				local p, s = area.AbsolutePosition, area.AbsoluteSize
				if area.Visible and point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y then
					return
				end
			end
			local now = clock()
			if now - lastTap < 0.35 then
				lastTap = 0
				window:Maximize()
				return
			end
			lastTap = now
			if not window.Draggable then
				return
			end
			local start = vector2(point.X, point.Y)
			local origin = holder.AbsolutePosition - gui.AbsolutePosition + holder.AbsoluteSize / 2
			local before = window._home
			local moved, last = false, start
			BeginDrag(input, function(position)
				local delta = vector2(position.X, position.Y) - start
				if not moved and delta.Magnitude < 6 then
					return
				end
				if not moved then
					moved = true
					lastTap = 0
					if window.Maximized then
						local size = holder.AbsoluteSize
						local ratio = clamp((start.X - holder.AbsolutePosition.X) / max(size.X, 1), 0, 1)
						local grab = start.Y - holder.AbsolutePosition.Y
						window:Maximize(false, true)
						local restored = window.Size * window.BaseScale
						origin = start - gui.AbsolutePosition + vector2((0.5 - ratio) * restored.X, restored.Y / 2 - grab)
						before = window._home
					end
				end
				last = vector2(position.X, position.Y)
				local view = gui.AbsoluteSize
				local target = origin + delta
				window._home = fromOffset(clamp(target.X, 0, view.X), clamp(target.Y, 0, view.Y))
				Tween(holder, { Position = window._home }, 0.08)
			end, function()
				if moved and not window.Maximized and last.Y <= gui.AbsolutePosition.Y + 2 then
					window._home = before
					window:Maximize(true)
				end
			end)
		end)

		for _, handle in ipairs(handles) do
			handle.Object.InputBegan:Connect(function(input)
				if not window.Resizable or window.Maximized or not IsPointer(input) then
					return
				end
				if not Peers.Owns(vector2(input.Position.X, input.Position.Y)) then
					return
				end
				local sx, sy = handle.X, handle.Y
				local start = vector2(input.Position.X, input.Position.Y)
				local startSize = window.Size
				local origin = holder.AbsolutePosition - gui.AbsolutePosition + holder.AbsoluteSize / 2
				window._resizing = handle.Kind
				local nextLayout = 0
				BeginDrag(input, function(position)
					local factor = window:GetScale()
					local delta = vector2(position.X, position.Y) - start
					local view = gui.AbsoluteSize
					local width, height = startSize.X, startSize.Y
					if sx ~= 0 then
						width = clamp(width + sx * delta.X / factor, window.MinSize.X, max(window.MinSize.X, view.X / factor))
					end
					if sy ~= 0 then
						height = clamp(height + sy * delta.Y / factor, window.MinSize.Y, max(window.MinSize.Y, view.Y / factor))
					end
					holder.Position = fromOffset(origin.X + sx * (width - startSize.X) * factor / 2, origin.Y + sy * (height - startSize.Y) * factor / 2)
					holder.Size = fromOffset(width, height)
					window.Size = vector2(width, height)
					window._home = holder.Position
					local now = clock()
					if now >= nextLayout then
						nextLayout = now + 1 / 30
						window:_PinPages()
					end
				end, function()
					window._resizing = nil
					window.Pages.Size = fromScale(1, 1)
				end)
			end)
		end

		local actions = {
			Minimize = function()
				window:Minimize()
			end,
			Maximize = function()
				window:Maximize()
			end,
			Close = function()
				window:_Close()
			end,
		}
		for _, set in ipairs({ controls, lights }) do
			for name, action in actions do
				Hide.Find(set, name).Activated:Connect(action)
			end
		end
		window._controls = { Ubuntu = controls, macOS = lights }
		window:SetControlStyle(config.ControlStyle)
		searchButton.Activated:Connect(function()
			window:SetSearchOpen(not window.SearchOpen)
		end)
		menuButton.Activated:Connect(function()
			window:SetSidebarCollapsed(not window.SidebarCollapsed)
		end)

		if buttonMode ~= "Never" then
			window:_CreateToggleButton(config)
		end

		Adopt(window.Body)
		Adopt(window.ToggleButton)
		insert(self.Windows, window)
		window:_UpdateScale()
		local inverted = config.RightToLeft
		if inverted == nil then
			inverted = config.Inverted
		end
		if inverted ~= nil then
			self:SetRightToLeft(inverted)
		end
		window._defaults = {
			Theme = self.ThemeName, Accent = self.Accent, Font = self.FontName, FontWeight = self.FontWeight,
			TextScale = TextScale, Roundness = Roundness, Scale = window.UserScale,
			Transparent = self.Transparent, Transparency = self.Transparency,
			Animations = self.Animations, AnimationSpeed = self.AnimationSpeed,
			NotificationPosition = self.NotificationPosition or "Top", ControlStyle = window.ControlStyle,
			RightToLeft = self.RightToLeft, ToggleKey = window.ToggleKey,
		}
		window:Show()
		return window
	end
end

function Window:_Close()
	if not self.UnloadOnClose then
		self:Hide()
		if not self._hinted then
			self._hinted = true
			local ways = {}
			if self.ToggleKey then
				insert(ways, "press " .. KeyName(self.ToggleKey))
			end
			if self.ToggleButton then
				insert(ways, "tap Open UI at the top")
			end
			local how = "Call Window:Show() to reopen it."
			if #ways > 0 then
				how = (ways[1]:gsub("^%l", string.upper)) .. (ways[2] and (" or " .. ways[2]) or "") .. " to reopen it."
			end
			UbunLuaU:Notify({ Title = "Interface hidden", Content = how, Duration = 4 })
		end
		return
	end
	if self._closing then
		return
	end
	self._closing = self:Dialog({
		Title = "Close " .. self.Title .. "?",
		Content = "This unloads the interface and disconnects everything it created. Use the minimize button to just hide it.",
		Buttons = {
			{ Title = "Cancel", Style = "Default" },
			{ Title = "Close", Style = "Danger", Callback = function()
				UbunLuaU:Destroy()
			end },
		},
	})
	self._closing.OnClose = function()
		self._closing = nil
	end
end

function Window:_CreateToggleButton(config)
	local height = IsMobile and 36 or 32
	local holder = Create("Frame", {
		Name = "UbunLuaUToggle",
		BackgroundTransparency = 1,
		AnchorPoint = vector2(0.5, 0),
		Position = config.ToggleButtonPosition or udim2(0.5, 0, 0, 10 + (Peers.Slot() - 1) * (height + 8)),
		Size = fromOffset(0, height),
		AutomaticSize = AUTO.X,
		ZIndex = 90,
		Visible = false,
		Parent = self.Gui,
	})
	local fit = Create("UIScale", { Scale = self.BaseScale, Parent = holder })
	local popFrame = Create("Frame", {
		Name = "Pop",
		BackgroundTransparency = 1,
		AnchorPoint = vector2(0.5, 0),
		Position = fromScale(0.5, 0),
		Size = udim2(0, 0, 1, 0),
		AutomaticSize = AUTO.X,
		ZIndex = 90,
		Parent = holder,
	})
	local pop = Create("UIScale", { Scale = 0, Parent = popFrame })
	local button = Create("TextButton", {
		Name = "Button",
		Size = udim2(0, 0, 1, 0),
		AutomaticSize = AUTO.X,
		ZIndex = 90,
		Parent = popFrame,
	})
	Corner(button, PILL)
	Stroke(button, "Border")
	Bind(button, { BackgroundColor3 = "Headerbar" })
	BindAlpha(button, "BackgroundTransparency", function()
		return clamp(Clearness() * 0.5, 0, 0.9)
	end)
	Padding(button, 0, 16, 0, config.Icon and 12 or 16)
	List(button, 8, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
	if config.Icon then
		Create("ImageLabel", {
			Name = "Logo",
			Size = fromOffset(18, 18),
			BackgroundTransparency = 1,
			Image = ResolveImage(config.Icon),
			LayoutOrder = 1,
			ZIndex = 91,
			Parent = button,
		})
	end
	self._openText = config.ToggleButtonText or "Open UI"
	self._hideText = config.HideButtonText or "Hide UI"
	local label = Text(button, self._openText, 13, "SemiBold", "Text", {
		Name = "Label",
		Size = fromScale(0, 1),
		AutomaticSize = AUTO.X,
		LayoutOrder = 2,
		ZIndex = 91,
	})

	local press = Create("UIScale", { Parent = button })
	local hovered = false
	Hover(button, function()
		hovered = true
		Tween(press, { Scale = 1.04 }, 0.15)
	end, function()
		hovered = false
		Tween(press, { Scale = 1 }, 0.2)
	end)
	button.InputBegan:Connect(function(input)
		if IsPointer(input) then
			Tween(press, { Scale = 0.94 }, 0.1)
		end
	end)
	button.InputEnded:Connect(function(input)
		if IsPointer(input) then
			Tween(press, { Scale = hovered and 1.04 or 1 }, 0.2)
		end
	end)
	button.Activated:Connect(function()
		self:Toggle()
	end)
	self.ToggleButton, self._togglePop, self._buttonScale, self._toggleLabel = holder, pop, fit, label
end

function Window:_WantsToggleButton()
	if not self.ToggleButton or self.ToggleButtonMode == "Never" or self._toggleHidden then
		return false
	end
	return self.ToggleButtonMode == "Always" or not self.Visible
end

function Window:_UpdateToggleButton()
	local holder = self.ToggleButton
	if not holder then
		return
	end
	local wanted = self:_WantsToggleButton()
	if wanted then
		self._toggleLabel.Text = self.Visible and self._hideText or self._openText
	end
	self._pillShown = wanted
	PlaceNotifications()
	self._toggleToken = (self._toggleToken or 0) + 1
	local token = self._toggleToken
	if wanted then
		holder.Visible = true
		if UbunLuaU.Animations then
			local seconds = 0.4 / max(UbunLuaU.AnimationSpeed, 0.05)
			TweenService:Create(self._togglePop, newTweenInfo(seconds, Enum.EasingStyle.Back, OUT), { Scale = 1 }):Play()
		else
			self._togglePop.Scale = 1
		end
	else
		local _, time = Tween(self._togglePop, { Scale = 0 }, 0.2)
		delay(time, function()
			if token == self._toggleToken then
				holder.Visible = false
			end
		end)
	end
end

function Window:GetScale()
	local width = self.Holder.Size.X.Offset
	local absolute = self.Holder.AbsoluteSize.X
	if width <= 0 or absolute <= 0 then
		return 1
	end
	return absolute / width
end

function Window:_MaximizedSize()
	local view, factor = self.Gui.AbsoluteSize, max(self.BaseScale, 0.01)
	return vector2(floor((view.X - 24) / factor), floor((view.Y - 24) / factor))
end

function Window:_UpdateScale()
	local base = 1
	local reference = self.Maximized and self._restore.Size or self.Size
	local view = self.Gui.AbsoluteSize
	if self.AutoScale and view.X > 0 and view.Y > 0 then
		base = min(1, (view.X - 24) / reference.X, (view.Y - 24) / reference.Y)
	end
	self.BaseScale = clamp(base, 0.35, 1) * self.UserScale
	if self._buttonScale then
		self._buttonScale.Scale = self.BaseScale
	end
	SyncNotifyScale()
	PlaceNotifications()
	if self.Maximized then
		self.Size = self:_MaximizedSize()
		self.Holder.Size = fromOffset(self.Size.X, self.Size.Y)
	end
	if self.Visible and not self._fadeJob then
		Tween(self.UIScale, { Scale = self.BaseScale }, 0.3)
	end
end

function Window:SetScale(value: number)
	self.UserScale = clamp(tonumber(value) or 1, 0.3, 2)
	self:_UpdateScale()
	SettingsChanged()
	return self
end

do
	local SHRUNK = 0.7

	local function Stop(window)
		if window._fadeJob then
			Pulse.Remove(window._fadeJob)
			window._fadeJob = nil
		end
	end

	local function Settle(window)
		Stop(window)
		if window.Body.Parent ~= window.Holder then
			window.Body.Parent = window.Holder
		end
		window._fade.Visible = false
		window._progress = window.Visible and 1 or 0
		window.Holder.Visible = window.Visible
		window.UIScale.Scale = window.BaseScale
	end

	local function Apply(window)
		local eased = TweenService:GetValue(window._progress, Enum.EasingStyle.Quad, OUT)
		window._fade.GroupTransparency = 1 - eased
		window.UIScale.Scale = window.BaseScale * (SHRUNK + (1 - SHRUNK) * eased)
	end

	local function Fade(window)
		Stop(window)
		local goal = window.Visible and 1 or 0
		if not UbunLuaU.Animations or window._progress == goal then
			Settle(window)
			return
		end
		window._fade.Visible = true
		window.Body.Parent = window._slot
		window.Holder.Visible = true
		Apply(window)
		local speed = 4 * max(UbunLuaU.AnimationSpeed, 0.05)
		local function job(dt: number)
			local step = min(dt, 1 / 30) * speed
			window._progress = goal == 1 and min(window._progress + step, 1) or max(window._progress - step, 0)
			Apply(window)
			if window._progress == goal then
				Settle(window)
			end
		end
		window._fadeJob = job
		Pulse.Add(job)
	end

	function Window:_CancelFade()
		Stop(self)
	end

	function Window:Show()
		if self.Destroyed then
			return self
		end
		local wasHidden = not self.Visible
		self.Visible = true
		self.Holder.Position = self._home
		if wasHidden then
			Fade(self)
		elseif not self._fadeJob then
			Settle(self)
		end
		self:_UpdateToggleButton()
		return self
	end

	function Window:Hide()
		if self.Destroyed or not self.Visible then
			return self
		end
		self.Visible = false
		HideTooltip()
		Fade(self)
		self:_UpdateToggleButton()
		return self
	end
end

function Window:Toggle()
	if self.Visible then
		return self:Hide()
	end
	return self:Show()
end

function Window:Minimize(state: boolean?)
	if state == nil then
		state = self.Visible
	end
	if state then
		return self:Hide()
	end
	return self:Show()
end

function Window:_PinPages()
	local size = self.Size
	self.Pages.Size = fromOffset(size.X - (self.SidebarCollapsed and 52 or self.TabWidth), size.Y - TOPBAR)
end

function Window:Maximize(state: boolean?, instant: boolean?)
	if state == nil then
		state = not self.Maximized
	end
	state = state and true or false
	if state == self.Maximized then
		return self
	end
	self.Maximized = state
	if state then
		self._restore = { Size = self.Size, Position = self._home }
		self.Size = self:_MaximizedSize()
		self._home = fromScale(0.5, 0.5)
	else
		self.Size, self._home = self._restore.Size, self._restore.Position
	end
	self.Pages.Size = fromScale(1, 1)
	Tween(self.Holder, { Size = fromOffset(self.Size.X, self.Size.Y), Position = self._home }, instant and 0 or 0.35)
	for _, handle in ipairs(self._handles) do
		handle.Object.Visible = self.Resizable and not state
	end
	self._maximizeIcon.Visible = not state
	self._restoreIcon.Visible = state
	return self
end

function Window:ResetSettings()
	local defaults = self._defaults
	UbunLuaU:SetTheme(defaults.Theme)
	if defaults.Accent then
		UbunLuaU:SetAccent(defaults.Accent)
	end
	UbunLuaU:SetFont(defaults.Font, defaults.FontWeight)
	UbunLuaU:SetTextScale(defaults.TextScale)
	UbunLuaU:SetRoundness(defaults.Roundness)
	self:SetScale(defaults.Scale)
	UbunLuaU.Transparency = defaults.Transparency
	UbunLuaU:SetTransparent(defaults.Transparent)
	UbunLuaU:SetAnimations(defaults.Animations)
	UbunLuaU.AnimationSpeed = defaults.AnimationSpeed
	UbunLuaU:SetNotificationPosition(defaults.NotificationPosition)
	self:SetControlStyle(defaults.ControlStyle)
	UbunLuaU:SetRightToLeft(defaults.RightToLeft)
	self:SetToggleKey(defaults.ToggleKey)
	SettingsChanged()
	return self
end

local function ControlButtons(set)
	local parts = {}
	for _, button in ipairs(set:GetChildren()) do
		local face = button:IsA("TextButton") and Hide.Find(button, "Face")
		if face then
			parts[Hide.Tags[button]] = { Button = button, Face = face }
		end
	end
	return parts
end

function Window:SetControlStyle(style)
	local mac = type(style) == "string" and string.find(lower(style), "^mac") ~= nil
	local name = mac and "macOS" or "Ubuntu"
	local previous = self.ControlStyle
	self.ControlStyle = name
	local round, lights = self._controls.Ubuntu, self._controls.macOS
	if previous == name then
		SettingsChanged()
		return self
	end

	local layout = round:FindFirstChildOfClass("UIListLayout")
	local parts, flat = ControlButtons(round), ControlButtons(lights)
	local base = self._controlBase
	if not base then
		base = { Size = round.Size, Padding = layout.Padding, Buttons = {} }
		for key, part in parts do
			local icons = {}
			for _, icon in ipairs(part.Face:GetChildren()) do
				if icon:IsA("ImageLabel") then
					icons[icon] = icon.Size
				end
			end
			base.Buttons[key] = { Button = part.Button.Size, Face = part.Face.Size, Icons = icons }
		end
		self._controlBase = base
	end

	self._styleToken = (self._styleToken or 0) + 1
	local token = self._styleToken

	local function morph(toMac, duration)
		local _, time = Tween(round, { Size = toMac and lights.Size or base.Size }, duration)
		Tween(layout, { Padding = toMac and udim(0, 0) or base.Padding }, duration)
		for key, part in parts do
			local own, light = base.Buttons[key], flat[key]
			Tween(part.Button, { Size = toMac and light.Button.Size or own.Button }, duration)
			Tween(part.Face, { Size = toMac and light.Face.Size or own.Face }, duration)
			if toMac then
				Tween(part.Face, { BackgroundColor3 = light.Face.BackgroundColor3 }, duration)
			else
				Refresh(part.Face, duration)
			end
			for icon, size in own.Icons do
				Tween(icon, {
					ImageTransparency = toMac and 1 or 0,
					Size = toMac and fromOffset(0, 0) or size,
				}, duration)
			end
		end
		return time
	end

	if previous == nil then
		round.Visible, lights.Visible = not mac, mac
		return self
	end

	if not round.Visible then
		morph(true, 0)
		round.Visible, lights.Visible = true, false
	end
	local time = morph(mac, 0.25)
	if mac then
		delay(time, function()
			if token == self._styleToken then
				round.Visible, lights.Visible = false, true
			end
		end)
	end
	SettingsChanged()
	return self
end

function Window:SetTitle(text)
	CConsole.setTitle(text)
	self.Title = text
	self.TitleLabel.Text = text
	return self
end

function Window:SetSubTitle(text)
	self.SubTitle = text or ""
	self.SubTitleLabel.Text = self.SubTitle
	self.SubTitleLabel.Visible = self.SubTitle ~= ""
	return self
end

function Window:SetSize(size)
	if self.Maximized then
		self:Maximize(false)
	end
	self.Size = ToVector2(size, self.Size)
	self.Pages.Size = fromScale(1, 1)
	Tween(self.Holder, { Size = fromOffset(self.Size.X, self.Size.Y) }, 0.35)
	return self
end

function Window:SetToggleKey(key)
	self.ToggleKey = ToKeyCode(key)
	SettingsChanged()
	return self
end

function Window:SetToggleButtonVisible(visible)
	self._toggleHidden = visible == false
	if not self.ToggleButton and visible then
		self.ToggleButtonMode = "Always"
		self:_CreateToggleButton({})
	end
	self:_UpdateToggleButton()
	return self
end

function Window:SetSearchOpen(open)
	if not self._searchFrame then
		return self
	end
	self.SearchOpen = open and true or false
	self._listTop = self.SearchOpen and 44 or 0
	local footer = self.PlayerCard and 56 or 0
	Tween(self._searchFrame, { Position = fromOffset(8, self.SearchOpen and 8 or -38) }, 0.3)
	Tween(self.TabList, { Position = fromOffset(0, self._listTop), Size = udim2(1, 0, 1, -(self._listTop + footer)) }, 0.3)
	if self.SearchOpen then
		self.SearchBox:CaptureFocus()
	else
		self.SearchBox.Text = ""
	end
	return self
end

function Window:SetSidebarCollapsed(collapsed)
	self.SidebarCollapsed = collapsed and true or false
	if self.SidebarCollapsed and self.SearchOpen then
		self:SetSearchOpen(false)
	end
	local width, zones, time = self.SidebarCollapsed and 52 or self.TabWidth, self._zones, 0.35
	self.Pages.Size = fromScale(1, 1)
	Tween(zones.Left, { Size = udim2(0, width, 1, 0) }, time)
	Tween(zones.Right, { Position = fromOffset(width, 0), Size = udim2(1, -width, 1, 0) }, time)
	Tween(zones.Sidebar, { Size = udim2(0, width - 1, 1, -TOPBAR) }, time)
	Tween(zones.Content, { Position = fromOffset(width, TOPBAR), Size = udim2(1, -width, 1, -TOPBAR) }, time)
	Tween(zones.Rule, { Position = fromOffset(width - 1, 0) }, time)
	Tween(self._surfaces.Sidebar.Frame, { Size = udim2(0, width, 1, -TOPBAR) }, time)
	Tween(self._surfaces.Content.Frame, { Position = fromOffset(width, TOPBAR), Size = udim2(1, -width, 1, -TOPBAR) }, time)
	local fade = self.SidebarCollapsed and 1 or 0
	Tween(self._titleRow, { GroupTransparency = fade }, 0.2)
	self._searchButton.Visible = not self.SidebarCollapsed and self._searchFrame ~= nil
	Tween(self._menuButton, {
		AnchorPoint = vector2(self.SidebarCollapsed and 0.5 or 1, 0.5),
		Position = self.SidebarCollapsed and fromScale(0.5, 0.5) or udim2(1, -6, 0.5, 0),
	}, time)
	for _, label in ipairs(self._playerLabels or {}) do
		Tween(label, { TextTransparency = fade }, 0.2)
	end
	for _, item in self._items or {} do
		if item.Tabs then
			item:_Compact(self.SidebarCollapsed, 0.35)
		end
	end
	for _, tab in ipairs(self.Tabs) do
		Tween(tab._label, { TextTransparency = fade }, 0.2)
		if tab._initial then
			Tween(tab._initial, { TextTransparency = 1 - fade }, 0.2)
		end
		if tab._icon then
			Tween(tab._icon, { Position = self.SidebarCollapsed and udim2(0.5, -8, 0.5, 0) or udim2(0, 14, 0.5, 0) }, time)
		end
	end
	return self
end

function Window:AddTab(config, icon)
	if type(config) == "string" then
		config = { Title = config, Icon = icon }
	end
	config = config or {}
	local index = #self.Tabs + 1
	local section = config.Section
	if section and section.Window ~= self then
		section = nil
	end
	self._items = self._items or {}
	local slot = section and #section.Tabs + 1 or #self._items + 1
	local tab = setmetatable({
		Window = self,
		Section = section,
		_slot = slot,
		Title = config.Title or ("Tab " .. index),
		Index = index,
		Selected = false,
		Hovered = false,
		_order = 0,
		_misc = {},
		_sections = {},
	}, Tab)

	local button = Create("TextButton", {
		Name = "Tab",
		Size = udim2(1, 0, 0, TAB_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = slot,
		Parent = section and section._body or self._rows,
	})
	Corner(button, 6)
	Bind(button, { BackgroundColor3 = "TabHover" })
	local function color()
		return Theme.Text
	end

	local textX = 14
	if config.Icon then
		tab._icon = Create("ImageLabel", {
			Name = "Icon",
			AnchorPoint = vector2(0, 0.5),
			Position = self.SidebarCollapsed and udim2(0.5, -8, 0.5, 0) or udim2(0, 14, 0.5, 0),
			Size = fromOffset(16, 16),
			BackgroundTransparency = 1,
			Image = ResolveImage(config.Icon),
			Parent = button,
		})
		Bind(tab._icon, { ImageColor3 = color })
		textX = 38
	else
		tab._initial = Text(button, FirstLetter(tab.Title), 14, "Bold", color, {
			Size = fromScale(1, 1),
			TextXAlignment = XALIGN.Center,
			TextTransparency = self.SidebarCollapsed and 0 or 1,
		})
	end
	tab._label = Text(button, tab.Title, 14, "Regular", color, {
		Position = fromOffset(textX, 0),
		Size = udim2(0, self.TabWidth - textX - (section and 37 or 25), 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextTransparency = self.SidebarCollapsed and 1 or 0,
	})

	local page = Create("ScrollingFrame", {
		Name = "Page",
		BackgroundTransparency = 1,
		Size = fromScale(1, 1),
		CanvasSize = udim2(),

		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = self.Pages,
	})
	Bind(page, { ScrollBarImageColor3 = "SubText" })
	Padding(page, 16, 16, 16, 16)
	AutoCanvas(self, page, List(page, 8), "AbsoluteContentSize", 32)
	tab.Button, tab.Page, tab.Holder = button, page, page
	local label = Container._Chickens(page)
	local function Centre()
		label.Size = udim2(1, 0, 0, max(floor(page.AbsoluteSize.Y / self:GetScale()) - 32, 44))
	end
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Schedule(Centre, Centre)
	end)
	defer(Centre)

	Hover(button, function()
		tab.Hovered = true
		tab:_Render()
	end, function()
		tab.Hovered = false
		tab:_Render()
	end)
	button.Activated:Connect(function()
		self:SelectTab(tab)
	end)

	Adopt(button)
	Adopt(page)
	insert(self.Tabs, tab)
	if section then
		insert(section.Tabs, tab)
		section:_Resize(0)
	else
		insert(self._items, tab)
	end
	tab:_Render(true)
	if not self.SelectedTab then
		self:SelectTab(tab)
	else
		Hide.Stash(page)
	end
	return tab
end

do
	local HEADER, INDENT, FOOT, INSET = 26, 2, 6, 5
	local TabSection = Class()

	local function Height(section)
		return HEADER + (section.Opened and #section.Tabs * (TAB_HEIGHT + TAB_GAP) + FOOT or 0)
	end

	function Window:_LensY(index)
		local target = self.Tabs[index]
		local section = target.Section
		local y = 0
		for _, item in self._items do
			if item == target then
				y += (TAB_HEIGHT - 16) / 2
				break
			elseif item == section then
				y += section.Opened and HEADER + TAB_GAP + (target._slot - 1) * (TAB_HEIGHT + TAB_GAP) + (TAB_HEIGHT - 16) / 2
					or (HEADER - 16) / 2
				break
			end
			y += (item.Tabs and Height(item) or TAB_HEIGHT) + TAB_GAP
		end
		return 6 + y
	end

	function Window:_MarkSections(time)
		local selected = self.SelectedTab
		local hidden = false
		for _, item in self._items or {} do
			if item.Tabs then
				item._active = not item.Opened and selected ~= nil and selected.Section == item
				hidden = hidden or (item._active and not self.SidebarCollapsed)
				Refresh(item._label, time)
			end
		end
		Tween(self._lens, { BackgroundTransparency = hidden and 1 or 0 }, time)
	end

	function TabSection:_Resize(time)
		local height = Height(self)
		Tween(self.Frame, { Size = udim2(1, 0, 0, height) }, time)
		Tween(self._guide, { Size = fromOffset(1, max(height - HEADER - TAB_GAP * 2 - FOOT - INSET * 2, 0)) }, time)
		self._body.Size = udim2(1, -self._indent, 0, max(#self.Tabs * (TAB_HEIGHT + TAB_GAP) - TAB_GAP, 0))
		local window = self.Window
		local index = window._lensIndex
		if index then
			window._lensToken = (window._lensToken or 0) + 1
			Tween(window._lens, { Position = fromOffset(11, window:_LensY(index)), Size = fromOffset(3, 16) }, time)
		end
		window:_MarkSections(time)
	end

	function TabSection:_Compact(collapsed, time)
		local indent = collapsed and 0 or INDENT
		Tween(self._label, { TextTransparency = collapsed and 1 or 0 }, time)
		Tween(self._body, { Position = fromOffset(indent, HEADER + TAB_GAP) }, time)
		self._indent = indent
		self:_Resize(time)
		if self._chevron then
			Tween(self._chevron, { Position = collapsed and fromScale(0.5, 0.5) or udim2(1, -14, 0.5, 0) }, time)
		end
	end

	function TabSection:SetOpened(opened)
		opened = opened and true or false
		if not self.Collapsible or opened == self.Opened then
			return self
		end
		self.Opened = opened
		Tween(self._chevron, { Rotation = opened and 0 or -90 }, 0.25)
		self:_Resize(0.25)
		return self
	end

	function TabSection:Open()
		return self:SetOpened(true)
	end

	function TabSection:Close()
		return self:SetOpened(false)
	end

	function TabSection:Toggle()
		return self:SetOpened(not self.Opened)
	end

	function TabSection:SetTitle(text)
		self.Title = text
		self._label.Text = text
		return self
	end

	function TabSection:AddTab(config, icon)
		if type(config) == "string" then
			config = { Title = config, Icon = icon }
		end
		config = clone(config or {})
		config.Section = self
		return self.Window:AddTab(config)
	end

	function TabSection:AddSettingsTab(config)
		config = clone(config or {})
		config.Section = self
		return self.Window:AddSettingsTab(config)
	end

	function TabSection:SelectTab(tab)
		if type(tab) == "number" then
			tab = self.Tabs[tab]
		end
		if tab and tab.Section == self then
			self.Window:SelectTab(tab)
		end
		return self
	end

	function Window:CreateTabSection(name, opts)
		opts = opts or {}
		self._items = self._items or {}
		local collapsible = opts.Collapsible ~= false
		local section = setmetatable({
			Window = self,
			Title = name or "Section",
			Collapsible = collapsible,
			Opened = not collapsible or opts.Opened ~= false,
			Tabs = {},
		}, TabSection)

		local frame = Create("Frame", {
			Name = "TabSection",
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Size = udim2(1, 0, 0, HEADER),
			LayoutOrder = #self._items + 1,
			Parent = self._rows,
		})
		local header = Create("TextButton", {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = udim2(1, 0, 0, HEADER),
			Parent = frame,
		})
		section._label = Text(header, section.Title, 11, "Bold", function()
			return section._active and Theme.Accent or Theme.SubText
		end, {
			Position = fromOffset(14, 0),
			Size = udim2(0, self.TabWidth - 49, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextTransparency = self.SidebarCollapsed and 1 or 0,
		})
		if collapsible then
			section._chevron = Icon("ChevronDown", header, 12, "SubText", {
				AnchorPoint = vector2(0.5, 0.5),
				Position = self.SidebarCollapsed and fromScale(0.5, 0.5) or udim2(1, -14, 0.5, 0),
				Rotation = section.Opened and 0 or -90,
			})
			header.Activated:Connect(function()
				section:Toggle()
			end)
		end
		local body = Create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Position = fromOffset(self.SidebarCollapsed and 0 or INDENT, HEADER + TAB_GAP),
			Size = udim2(1, 0, 0, 0),
			Parent = frame,
		})
		List(body, TAB_GAP)
		section._indent = self.SidebarCollapsed and 0 or INDENT
		local guide = Create("Frame", {
			Name = "Guide",
			Position = fromOffset(4, HEADER + TAB_GAP + INSET),
			Size = fromOffset(1, 0),
			BackgroundTransparency = 0.5,
			Parent = frame,
		})
		Bind(guide, { BackgroundColor3 = "Accent" })
		section._guide = guide
		Create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.08, 0),
				NumberSequenceKeypoint.new(0.92, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = guide,
		})
		section.Frame, section._body = frame, body
		Adopt(frame)
		insert(self._items, section)
		return section
	end
end

function Window:_MoveLens(index: number, instant: boolean?)
	self._lensIndex = index
	self._lensToken = (self._lensToken or 0) + 1
	local token = self._lensToken
	local lens = self._lens
	local full = fromOffset(3, 16)
	local target = self:_LensY(index)
	if instant or not UbunLuaU.Animations then
		Set(lens, { Position = fromOffset(11, target), Size = full })
		return
	end
	local current = lens.Position.Y.Offset
	local top = min(current, target)
	local bottom = max(current + lens.Size.Y.Offset, target + 16)
	local _, time = Tween(lens, { Position = fromOffset(11, top), Size = fromOffset(3, bottom - top) }, 0.14)
	delay(time * 0.8, function()
		if token == self._lensToken and not self.Destroyed then
			Tween(lens, { Position = fromOffset(11, self:_LensY(index)), Size = full }, 0.24)
		end
	end)
end

function Window:_ShowTitle(text: string, direction: number, animate: boolean)
	self._titleRoll = self._titleRoll or {}
	Roll(self._titleRoll, self.PageTitle, self._titleOut, text, fromScale(0.5, 0.5), 14 * direction, animate)
end

function Window:SelectTab(tab)
	if type(tab) == "number" then
		tab = self.Tabs[tab]
	end
	if not tab or tab == self.SelectedTab or tab.Window ~= self then
		return self
	end
	local previous = self.SelectedTab
	self.SelectedTab = tab
	local direction = (previous and self:_LensY(previous.Index) > self:_LensY(tab.Index)) and -1 or 1
	if previous then
		previous.Selected = false
		previous.Page.Visible = false
		previous:_Render()
	end
	tab.Selected = true
	tab:_Render()
	self._lens.Visible = true
	self:_MoveLens(tab.Index, previous == nil)
	self:_MarkSections(0.2)
	self:_ShowPage(tab.Page, direction, previous and previous.Page)

	self:_ShowTitle(tab.Title, direction, previous ~= nil)
	self:_Filter(self._query)
	return self
end

function Window:_ShowPage(page: GuiObject, direction: number, previous: GuiObject?)
	self._pageToken = (self._pageToken or 0) + 1
	local token = self._pageToken
	local pages = self.Pages
	local first, second = self._groups[1], self._groups[2]

	local function held(group: CanvasGroup): GuiObject?
		return group:FindFirstChildOfClass("ScrollingFrame")
	end

	local function release(group: CanvasGroup)
		local child = held(group)
		if child then
			if child == self.SelectedTab.Page then
				child.Visible = true
				Hide.Attach(child, pages)
			else
				Hide.Stash(child)
			end
		end
		group.Visible = false
	end

	if not UbunLuaU.Animations or not previous then
		release(first)
		release(second)
		for _, tab in ipairs(self.Tabs) do
			if tab.Page ~= page and tab.Page.Parent == pages then
				Hide.Stash(tab.Page)
			end
		end
		Hide.Attach(page, pages)
		page.Visible = true
		return
	end

	local incoming, outgoing = first, second
	if held(second) == page or (held(first) ~= page and held(first) == previous) then
		incoming, outgoing = second, first
	end

	if held(incoming) ~= page then
		release(incoming)
		Set(incoming, { Position = fromOffset(40 * direction, 0), GroupTransparency = 1 })
		Hide.Attach(page, incoming)
	end
	if held(outgoing) ~= previous then
		release(outgoing)
		Set(outgoing, { Position = fromOffset(0, 0), GroupTransparency = 0 })
		Hide.Attach(previous, outgoing)
	end
	page.Visible, previous.Visible = true, true
	incoming.ZIndex, outgoing.ZIndex = 3, 2
	incoming.Visible, outgoing.Visible = true, true

	local _, leaving = Tween(outgoing, { Position = fromOffset(-40 * direction, 0), GroupTransparency = 1 }, 0.22)

	delay(leaving * 0.45, function()
		if token ~= self._pageToken or self.Destroyed then
			return
		end
		local _, arriving = Tween(incoming, { Position = fromOffset(0, 0), GroupTransparency = 0 }, 0.28)
		delay(arriving, function()
			if token == self._pageToken and not self.Destroyed then
				release(incoming)
				release(outgoing)
			end
		end)
	end)
end

function Window:_Filter(query)
	local q = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
	q = lower(q)
	self._query = q
	local tab = self.SelectedTab
	if not tab then
		return
	end
	local searching = q ~= ""
	if not searching and not tab._filtered then
		return
	end
	tab._filtered = searching
	local sectionHits = {}
	for element in self._elements do
		if element.Tab == tab then
			local match = not searching
				or string.find(lower(tostring(element.Title or "")), q, 1, true) ~= nil
				or string.find(lower(tostring(element.Description or "")), q, 1, true) ~= nil
			local shown = match and not element._hidden
			element.Frame.Visible = shown
			if shown and element.Container ~= tab then
				sectionHits[element.Container] = true
			end
		end
	end
	for _, item in ipairs(tab._misc) do
		item.Frame.Visible = not searching and not item._hidden
	end
	for _, section in ipairs(tab._sections) do
		section.Frame.Visible = not section._hidden and (not searching or sectionHits[section] == true)
		section:_UpdateSeparators()
	end
end

function Window:Dialog(config)
	config = config or {}
	local dialog = { Closed = false }
	local overlay = Create("TextButton", {
		Name = "Dialog",
		Size = fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = self.Main,
	})
	Corner(overlay, self.Radius)
	Bind(overlay, { BackgroundColor3 = "Overlay" })

	local pop = Create("CanvasGroup", {
		Name = "Pop",
		AnchorPoint = vector2(0.5, 0.5),
		Position = fromScale(0.5, 0.5),
		Size = udim2(0.82, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ZIndex = 51,
		Parent = overlay,
	})
	Create("UISizeConstraint", { MaxSize = vector2(360, math.huge), Parent = pop })
	local scale = Create("UIScale", { Scale = 0.96, Parent = pop })
	Padding(pop, 1)
	local card = Create("Frame", { Name = "Card", Size = udim2(1, 0, 0, 0), AutomaticSize = AUTO.Y, Active = true, Parent = pop })
	Corner(card, 12)
	Stroke(card, "Border")
	Bind(card, { BackgroundColor3 = "Notification" })
	List(card, 0)

	local message = Create("Frame", {
		Name = "Message",
		BackgroundTransparency = 1,
		Size = udim2(1, 0, 0, 0),
		AutomaticSize = AUTO.Y,
		LayoutOrder = 1,
		Parent = card,
	})
	Padding(message, 20, 20, 20, 20)
	List(message, 8, nil, Enum.HorizontalAlignment.Center)
	Text(message, config.Title or "Dialog", 16, "Bold", "Text", {
		Size = udim2(1, 0, 0, 20),
		AutomaticSize = AUTO.Y,
		TextWrapped = true,
		TextXAlignment = XALIGN.Center,
		LayoutOrder = 1,
	})
	if config.Content then
		Text(message, config.Content, 13, "Regular", "SubText", {
			Size = udim2(1, 0, 0, 0),
			AutomaticSize = AUTO.Y,
			TextWrapped = true,
			RichText = true,
			TextXAlignment = XALIGN.Center,
			LayoutOrder = 2,
		})
	end
	local rule = Create("Frame", { Name = "Rule", Size = udim2(1, 0, 0, 1), LayoutOrder = 2, Parent = card })
	Bind(rule, { BackgroundColor3 = "Divider" })
	local row = Create("Frame", { Name = "Buttons", BackgroundTransparency = 1, Size = udim2(1, 0, 0, 46), LayoutOrder = 3, Parent = card })

	function dialog:Close()
		if self.Closed then
			return
		end
		self.Closed = true
		if self.OnClose then
			self.OnClose()
		end
		Tween(scale, { Scale = 0.97 }, 0.2)
		Tween(pop, { GroupTransparency = 1 }, 0.2)
		local _, time = Tween(overlay, { BackgroundTransparency = 1 }, 0.22)
		delay(time, function()
			overlay:Destroy()
		end)
	end

	local buttons = config.Buttons or { { Title = "OK" } }
	for index, buttonConfig in ipairs(buttons) do
		local kind = buttonConfig.Style or (index == 1 and "Suggested" or "Default")
		local hovered = false
		local button = Create("TextButton", {
			Name = "Button",
			Position = fromScale((index - 1) / #buttons, 0),
			Size = fromScale(1 / #buttons, 1),
			BackgroundTransparency = 1,
			LayoutOrder = index,
			ZIndex = 52,
			Parent = row,
		})
		if index > 1 then
			local split = Create("Frame", { Name = "Split", Size = udim2(0, 1, 1, 0), ZIndex = 53, Parent = button })
			Bind(split, { BackgroundColor3 = "Divider" })
		end
		local label = Text(button, buttonConfig.Title or "OK", 14, kind == "Default" and "Regular" or "Bold", function()
			local color = Theme.Text
			if kind == "Suggested" or kind == "Primary" then
				color = Theme.Accent
			elseif kind == "Danger" then
				color = Theme.Error
			end
			return hovered and color:Lerp(Theme.Text, 0.25) or color
		end, {
			Position = fromOffset(6, 0),
			Size = udim2(1, -12, 1, 0),
			TextXAlignment = XALIGN.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 53,
		})
		Hover(button, function()
			hovered = true
			Refresh(label, 0.15)
		end, function()
			hovered = false
			Refresh(label, 0.2)
		end)
		button.Activated:Connect(function()
			if not dialog.Closed then
				dialog:Close()
				SafeCall({ Type = "DialogButton", Title = buttonConfig.Title or "OK", Tab = { Title = config.Title or "Dialog" } }, buttonConfig.Callback)
			end
		end)
	end

	overlay.Activated:Connect(function(input)
		if dialog.Closed or config.Dismissible == false then
			return
		end
		local point = typeof(input) == "Instance" and input.Position
		if point then
			local p, s = card.AbsolutePosition, card.AbsoluteSize
			if point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y then
				return
			end
		end
		dialog:Close()
		SafeCall({ Type = "Dialog", Title = config.Title or "Dialog", Tab = { Title = "Window" } }, config.OnDismiss)
	end)

	Adopt(overlay)
	Tween(overlay, { BackgroundTransparency = 0.45 }, 0.25)
	Tween(pop, { GroupTransparency = 0 }, 0.25)
	Tween(scale, { Scale = 1 }, 0.3)
	return dialog
end

function Window:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self.Visible = false
	self:_CancelFade()
	for element in self._elements do
		Keybinds[element] = nil
		element:_Release()
		if element.Flag and UbunLuaU.Options[element.Flag] == element then
			UbunLuaU.Options[element.Flag] = nil
			UbunLuaU.Flags[element.Flag] = nil
		end
	end
	remove(UbunLuaU.Windows, find(UbunLuaU.Windows, self))
	local sync = find(SettingsListeners, self._settingsSync)
	if sync then
		remove(SettingsListeners, sync)
	end
	if self.ToggleButton then
		self.ToggleButton:Destroy()
	end
	for _, tab in ipairs(self.Tabs) do
		tab.Page:Destroy()
	end
	self.Holder:Destroy()
end

function UbunLuaU:SetRightToLeft(state: boolean)
	state = state == true
	if state ~= self.RightToLeft then
		self.RightToLeft = state
		for _, window in ipairs(self.Windows) do
			MirrorTree(window.Body, state)
			for _, tab in ipairs(window.Tabs) do
				if Hide.Bin and tab.Page.Parent == Hide.Bin then
					MirrorTree(tab.Page, state)
				end
			end
			if window.ToggleButton then
				MirrorTree(window.ToggleButton, state)
			end
		end
		if Notices.Holder then
			MirrorTree(Notices.Holder, state)
			PlaceNotifications()
			PlaceNotifications()
		end
	end
	SettingsChanged()
	return self
end
UbunLuaU.SetInverted = UbunLuaU.SetRightToLeft

function UbunLuaU:SetTheme(name: string)
	if not self.Themes[name] then
		warn("[Ubun-LuaU] Unknown theme: " .. tostring(name))
		return false
	end
	self.ThemeName = name
	self.Accent = nil
	clear(self.Overrides)
	BuildTheme(name)
	ApplyTheme(true)
	return true
end

function UbunLuaU:SetAccent(color: Color3)
	self.Accent = typeof(color) == "Color3" and color or nil
	BuildTheme(self.ThemeName)
	QueueApply()
end

function UbunLuaU:SetTransparent(enabled: boolean)
	self.Transparent = enabled == true
	ApplyAlpha()
	SettingsChanged()
end

function UbunLuaU:SetTransparency(value: number)
	value = clamp(tonumber(value) or 0, 0, 0.9)
	if value > 0 then
		self.Transparency = value
	end
	self.Transparent = value > 0
	ApplyAlpha()
	SettingsChanged()
end

function UbunLuaU:SetAnimations(enabled: boolean)
	self.Animations = enabled ~= false
	SettingsChanged()
end

do
	local function FontChanged()
		BuildFonts()
		ApplyTypography()
		for _, listener in ipairs(FontListeners) do
			SafeCall(nil, listener, UbunLuaU.FontName, WeightLabel(UbunLuaU.FontWeight))
		end
		SettingsChanged()
	end

	function UbunLuaU:SetFont(name, weight)
		local family = FontFamily(name)
		if not family then
			return false
		end
		self.Font = family
		self.FontName = type(name) == "string" and name or family
		self.FontWeight = WeightName(weight) or self.FontWeight
		FontChanged()
		return true
	end

	function UbunLuaU:SetFontWeight(weight)
		local name = WeightName(weight)
		if not name then
			return false
		end
		self.FontWeight = name
		FontChanged()
		return true
	end

	function UbunLuaU:OnFontChanged(callback)
		insert(FontListeners, callback)
	end
end

function UbunLuaU:SetTextScale(scale: number)
	TextScale = clamp(tonumber(scale) or 1, 0.8, 1.4)
	ApplyTypography()
	SettingsChanged()
end

function UbunLuaU:SetRoundness(scale: number)
	Roundness = clamp(tonumber(scale) or 1, 0, 2)
	for corner, base in CornerRegistry do
		if corner.Parent == nil then
			CornerRegistry[corner] = nil
		elseif type(base) == "table" then
			Element._Edges(corner, base[1], base[2])
		else
			corner.CornerRadius = udim(0, floor(base * Roundness + 0.5))
		end
	end
	for index = #Surfaces, 1, -1 do
		if Surfaces[index].Frame.Parent == nil then
			remove(Surfaces, index)
		else
			Surfaces[index]:Layout()
		end
	end
	SettingsChanged()
end

function UbunLuaU:SetColor(key: string, color: Color3?)
	self.Overrides[key] = typeof(color) == "Color3" and color or nil
	BuildTheme(self.ThemeName)
	QueueApply()
end

function UbunLuaU:ResetColors()
	self.Accent = nil
	clear(self.Overrides)
	BuildTheme(self.ThemeName)
	ApplyTheme(true)
end

function UbunLuaU:SetNotificationPosition(position)
	self.NotificationPosition = Notices.Spot(position)
	PlaceNotifications()
	SettingsChanged()
end

function UbunLuaU:GetTheme()
	return clone(Theme)
end

function UbunLuaU:OnThemeChanged(callback)
	insert(ThemeListeners, callback)
end

function UbunLuaU:OnUnload(callback)
	insert(self._unload, callback)
end

function UbunLuaU:Destroy()
	if self.Unloaded then
		return
	end
	self.Unloaded = true
	for _, callback in ipairs(self._unload) do
		pcall(callback)
	end
	for connection in Connections do
		pcall(function()
			connection:Disconnect()
		end)
	end
	clear(Connections)
	for _, window in ipairs(clone(self.Windows)) do
		window:Destroy()
	end
	clear(Pulse.Jobs)
	Pulse.Connection = nil
	clear(HoverActive)
	if Gui then
		Gui:Destroy()
		Gui = nil
	end
	if Hide.Bin then
		Hide.Bin:Destroy()
		Hide.Bin = nil
	end
	if Hide.Root then
		Hide.Root:Destroy()
		Hide.Root, Hide.Leaf = nil, nil
	end
	Peers.Leave()
	CConsole.destroy()
	Tooltip.Group, Tooltip.Scale, Tooltip.Label = nil, nil, nil
	Notices.Holder, Notices.Scale, Notices.List = nil, nil, nil
	clear(FontRegistry)
	clear(CornerRegistry)
	clear(Surfaces)
	clear(ThemeListeners)
	clear(FontListeners)
	clear(SettingsListeners)
	clear(self._catalog)
	clear(ThemeRegistry)
	clear(AlphaRegistry)
	clear(Keybinds)
	clear(self.Options)
	clear(self.Flags)
	KeyListener, KeyListenerOwner, ActiveDrag = nil, nil, nil
end
UbunLuaU.Unload = UbunLuaU.Destroy

do
	local File = {}
	local flat = false

	local function call(fn, ...)
		if type(fn) ~= "function" then
			return false
		end
		return pcall(fn, ...)
	end

	local function flatten(path)
		return (string.gsub(path, "[/\\]", "_"))
	end

	function File.Supported()
		return type(writefile) == "function" and type(readfile) == "function"
	end

	function File.Read(path)
		for _, candidate in ipairs({ flat and flatten(path) or path, flatten(path) }) do
			local exists = true
			if type(isfile) == "function" then
				local ok, result = pcall(isfile, candidate)
				exists = not ok or result == true
			end
			if exists then
				local ok, data = call(readfile, candidate)
				if ok and type(data) == "string" and data ~= "" then
					return data
				end
			end
		end
		return nil
	end

	function File.Write(path, data)
		if not flat then
			local built = ""
			for part in string.gmatch(path, "([^/]+)/") do
				built = built == "" and part or built .. "/" .. part
				local ok, exists = call(isfolder, built)
				if not (ok and exists) then
					call(makefolder, built)
				end
			end
			if call(writefile, path, data) then
				return true
			end
			flat = true
		end
		local ok, err = call(writefile, flatten(path), data)
		return ok, err
	end

	function File.Delete(path)
		local done = false
		for _, candidate in ipairs({ path, flatten(path) }) do
			if call(delfile, candidate) or call(writefile, candidate, "") then
				done = true
			end
		end
		return done
	end

	function File.List(folder)
		if flat or type(listfiles) ~= "function" then
			return nil
		end
		local ok, files = pcall(listfiles, folder)
		return ok and type(files) == "table" and files or nil
	end

	local function CleanName(name)
		return (tostring(name or ""):gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", ""))
	end

	local Unsupported = "Your executor can't save files."

	local function ReadIndex(kind)
		local names = {}
		for name in string.gmatch(File.Read(UbunLuaU.Folder .. "/" .. (kind or "configs") .. "/index.txt") or "", "[^\n]+") do
			insert(names, name)
		end
		return names
	end

	local function WriteIndex(names, kind)
		File.Write(UbunLuaU.Folder .. "/" .. (kind or "configs") .. "/index.txt", table.concat(names, "\n"))
	end

	local function ListSaved(kind)
		if not File.Supported() then
			return {}
		end
		local names, seen = {}, {}
		local folder = UbunLuaU.Folder .. "/" .. kind
		local files = File.List(folder)
		if files then
			for _, file in ipairs(files) do
				local name = tostring(file):match("([^/\\]+)%.json$")
				if name and not seen[name] then
					seen[name] = true
					insert(names, name)
				end
			end
		else
			for _, name in ipairs(ReadIndex(kind)) do
				if not seen[name] and File.Read(folder .. "/" .. name .. ".json") then
					seen[name] = true
					insert(names, name)
				end
			end
		end
		table.sort(names)
		return names
	end

	UbunLuaU.Executor = "Unknown"
	pcall(function()
		if type(identifyexecutor) == "function" then
			UbunLuaU.Executor = tostring((identifyexecutor()))
		elseif type(getexecutorname) == "function" then
			UbunLuaU.Executor = tostring((getexecutorname()))
		end
	end)

	function UbunLuaU:GetSupport()
		return {
			Files = File.Supported(),
			Folders = type(makefolder) == "function" and not flat,
			ListFiles = type(listfiles) == "function",
			Clipboard = type(setclipboard) == "function" or type(toclipboard) == "function" or type(set_clipboard) == "function"
				or (type(syn) == "table" and type(syn.write_clipboard) == "function"),
			CustomAssets = type(getcustomasset) == "function" or type(getsynasset) == "function",
			HiddenGui = type(gethui) == "function",
		}
	end

	function UbunLuaU:SetFolder(folder: string)
		if type(folder) ~= "string" or folder == "" then
			return
		end
		self.Folder = folder
	end

	function UbunLuaU:_ConfigPath(name)
		return self.Folder .. "/configs/" .. name .. ".json"
	end

	function UbunLuaU:Serialize()
		local data = {}
		for flag, element in self.Options do
			if element.Save and element._Save then
				data[flag] = element:_Save()
			end
		end
		return data
	end

	function UbunLuaU:SaveConfig(name: string): (boolean, string?)
		if self.Unloaded then
			return false, "The library is unloaded."
		end
		name = CleanName(name)
		if name == "" then
			return false, "Enter a config name first."
		end
		if not File.Supported() then
			return false, Unsupported
		end
		local encodedOk, encoded = pcall(function()
			return HttpService:JSONEncode({ Version = 1, Flags = self:Serialize() })
		end)
		if not encodedOk then
			return false, "Couldn't encode the settings: " .. tostring(encoded)
		end
		local ok, err = File.Write(self:_ConfigPath(name), encoded)
		if not ok then
			return false, tostring(err or "Couldn't write the file.")
		end
		local names = ReadIndex()
		if not find(names, name) then
			insert(names, name)
			WriteIndex(names)
		end
		return true
	end

	function UbunLuaU:_ReadConfig(name: string): ({ [string]: any }?, string?)
		name = CleanName(name)
		if not File.Supported() then
			return nil, Unsupported
		end
		local raw = name ~= "" and File.Read(self:_ConfigPath(name))
		if not raw then
			return nil, "Config \"" .. name .. "\" was not found."
		end
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if not ok or type(decoded) ~= "table" then
			return nil, "Config \"" .. name .. "\" is corrupted."
		end
		local flags = decoded.Flags or decoded
		if type(flags) ~= "table" then
			return nil, "Config \"" .. name .. "\" is corrupted."
		end
		return flags
	end

	function UbunLuaU:_LoadFlag(flag: string, value: any)
		local element = self.Options[flag]
		if element and element.Save and element._Load then
			local ok, err = pcall(element._Load, element, value)
			if not ok then
				warn("[Ubun-LuaU] Couldn't load \"" .. tostring(flag) .. "\": " .. tostring(err))
			end
		end
	end

	function UbunLuaU:_ApplyConfig(name: string, token: number, perFrame: number?): (boolean, string?)
		local flags, err = self:_ReadConfig(name)
		if not flags then
			return false, err
		end
		if flags.UbunLuaUTheme ~= nil then
			self:_LoadFlag("UbunLuaUTheme", flags.UbunLuaUTheme)
		end
		local count = 0
		for flag, value in flags do
			if flag ~= "UbunLuaUTheme" then
				self:_LoadFlag(flag, value)
				count += 1
				if perFrame and count % perFrame == 0 then
					task.wait()
					if self.Unloaded or token ~= self._loadToken then
						return false, "Loading was cancelled."
					end
				end
			end
		end
		return true
	end

	function UbunLuaU:LoadConfig(name: string): (boolean, string?)
		self._loadToken = (self._loadToken or 0) + 1
		return self:_ApplyConfig(name, self._loadToken)
	end

	function UbunLuaU:LoadConfigAsync(name: string, callback: ConfigCallback?, perFrame: number?): thread
		self._loadToken = (self._loadToken or 0) + 1
		local token = self._loadToken
		return defer(function()
			if self.Unloaded or token ~= self._loadToken then
				SafeCall(nil, callback, false, "Loading was cancelled.")
				return
			end
			SafeCall(nil, callback, self:_ApplyConfig(name, token, max(floor(perFrame or 8), 1)))
		end)
	end

	function UbunLuaU:SaveConfigAsync(name: string, callback: ConfigCallback?): thread
		return defer(function()
			SafeCall(nil, callback, self:SaveConfig(name))
		end)
	end

	function UbunLuaU:ListConfigsAsync(callback: (names: { string }) -> ()): thread
		return defer(function()
			SafeCall(nil, callback, self:ListConfigs())
		end)
	end

	function UbunLuaU:DeleteConfig(name)
		name = CleanName(name)
		if name == "" or not File.Read(self:_ConfigPath(name)) then
			return false, "Config \"" .. name .. "\" was not found."
		end
		if not File.Delete(self:_ConfigPath(name)) then
			return false, "Couldn't delete the file."
		end
		local names = ReadIndex()
		local index = find(names, name)
		if index then
			remove(names, index)
			WriteIndex(names)
		end
		return true
	end

	function UbunLuaU:ListConfigs()
		return ListSaved("configs")
	end

	function UbunLuaU:_ThemePath(name)
		return self.Folder .. "/themes/" .. name .. ".json"
	end

	function UbunLuaU:ListThemes()
		return ListSaved("themes")
	end

	function UbunLuaU:SaveTheme(name: string): (boolean, string?)
		name = CleanName(name)
		if name == "" then
			return false, "Enter a theme name first."
		end
		if not File.Supported() then
			return false, Unsupported
		end
		local colors = {}
		for key, color in self.Overrides do
			if typeof(color) == "Color3" then
				colors[key] = color:ToHex()
			end
		end
		local window = self.Windows[1]
		local encodedOk, encoded = pcall(HttpService.JSONEncode, HttpService, {
			TextScale = TextScale,
			Scale = window and window.UserScale or nil,
			Base = self.ThemeName,
			Accent = self.Accent and self.Accent:ToHex() or nil,
			Colors = colors,
			Font = self.FontName,
			Weight = self.FontWeight,
			Roundness = Roundness,
			Transparent = self.Transparent,
			Transparency = self.Transparency,
		})
		if not encodedOk then
			return false, "Couldn't encode the theme."
		end
		local ok, err = File.Write(self:_ThemePath(name), encoded)
		if not ok then
			return false, tostring(err or "Couldn't write the file.")
		end
		local names = ReadIndex("themes")
		if not find(names, name) then
			insert(names, name)
			WriteIndex(names, "themes")
		end
		return true
	end

	function UbunLuaU:LoadTheme(name: string): (boolean, string?)
		name = CleanName(name)
		local raw = name ~= "" and File.Supported() and File.Read(self:_ThemePath(name))
		if not raw then
			return false, "Theme \"" .. name .. "\" was not found."
		end
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if not ok or type(data) ~= "table" then
			return false, "Theme \"" .. name .. "\" is corrupted."
		end
		local function color(hex)
			local parsed, result = pcall(Color3.fromHex, hex)
			return parsed and result or nil
		end
		if self.Themes[data.Base] then
			self.ThemeName = data.Base
		end
		self.Accent = data.Accent and color(data.Accent) or nil
		clear(self.Overrides)
		if type(data.Colors) == "table" then
			for key, hex in data.Colors do
				self.Overrides[key] = color(hex)
			end
		end
		BuildTheme(self.ThemeName)
		ApplyTheme(true)
		if data.Font and not self:SetFont(data.Font, data.Weight) then
			self:SetFontWeight(data.Weight)
		end
		if tonumber(data.Roundness) then
			self:SetRoundness(data.Roundness)
		end
		if tonumber(data.Transparency) then
			self.Transparency = clamp(tonumber(data.Transparency), 0, 0.9)
		end
		if data.Transparent ~= nil then
			self:SetTransparent(data.Transparent)
		end
		if tonumber(data.TextScale) then
			self:SetTextScale(tonumber(data.TextScale))
		end
		if tonumber(data.Scale) then
			for _, window in ipairs(self.Windows) do
				window:SetScale(tonumber(data.Scale))
			end
		end
		return true
	end

	function UbunLuaU:DeleteTheme(name: string): (boolean, string?)
		name = CleanName(name)
		if name == "" or not File.Read(self:_ThemePath(name)) then
			return false, "Theme \"" .. name .. "\" was not found."
		end
		if not File.Delete(self:_ThemePath(name)) then
			return false, "Couldn't delete the file."
		end
		local names = ReadIndex("themes")
		local index = find(names, name)
		if index then
			remove(names, index)
			WriteIndex(names, "themes")
		end
		return true
	end

	function UbunLuaU:SetAutoload(name)
		if not File.Supported() then
			return false, Unsupported
		end
		local path = self.Folder .. "/autoload.txt"
		name = CleanName(name)
		local ok, err
		if name == "" then
			ok = File.Delete(path)
		else
			ok, err = File.Write(path, name)
		end
		return ok, if ok then nil else tostring(err or "Couldn't write the file.")
	end

	function UbunLuaU:GetAutoload()
		local name = CleanName(File.Read(self.Folder .. "/autoload.txt") or "")
		return name ~= "" and name or nil
	end

	function UbunLuaU:SetThemeAutoload(name)
		if not File.Supported() then
			return false, Unsupported
		end
		local path = self.Folder .. "/theme-autoload.txt"
		name = CleanName(name)
		local ok, err
		if name == "" then
			ok = File.Delete(path)
		else
			ok, err = File.Write(path, name)
		end
		return ok, if ok then nil else tostring(err or "Couldn't write the file.")
	end

	function UbunLuaU:GetThemeAutoload()
		local name = CleanName(File.Read(self.Folder .. "/theme-autoload.txt") or "")
		return name ~= "" and name or nil
	end

	function UbunLuaU:LoadThemeAutoload()
		local name = self:GetThemeAutoload()
		if not name then
			return false, "No autoload theme set."
		end
		return self:LoadTheme(name)
	end

	function UbunLuaU:LoadAutoload()
		local name = self:GetAutoload()
		local ok, err = false, "No autoload config set."
		if name then
			ok, err = self:LoadConfig(name)
		end
		self:LoadThemeAutoload()
		return ok, err
	end

	function UbunLuaU:LoadAutoloadAsync(callback: ConfigCallback?): thread?
		local name = self:GetAutoload()
		if not name then
			self:LoadThemeAutoload()
			SafeCall(nil, callback, false, "No autoload config set.")
			return nil
		end
		return self:LoadConfigAsync(name, function(ok, err)
			if err ~= "Loading was cancelled." then
				self:LoadThemeAutoload()
			end
			SafeCall(nil, callback, ok, err)
		end)
	end

	local AccentPresets = {
		{ "Orange", RGB(233, 84, 32) },
		{ "Bark", RGB(120, 120, 89) },
		{ "Sage", RGB(101, 123, 105) },
		{ "Olive", RGB(75, 133, 1) },
		{ "Viridian", RGB(3, 135, 91) },
		{ "Prussian Green", RGB(48, 130, 128) },
		{ "Blue", RGB(0, 115, 229) },
		{ "Purple", RGB(119, 100, 216) },
		{ "Magenta", RGB(179, 76, 179) },
		{ "Red", RGB(218, 52, 80) },
	}

	local function SameColor(a, b)
		if typeof(a) ~= "Color3" or typeof(b) ~= "Color3" then
			return false
		end
		return abs(a.R - b.R) + abs(a.G - b.G) + abs(a.B - b.B) < 0.01
	end

	local function Percent(value)
		return floor(value * 100 + 0.5)
	end

	function Window:AddSettingsTab(config)
		config = config or {}
		local window = self
		local tab = self:AddTab({ Title = config.Title or "Settings", Icon = config.Icon, Section = config.Section })

		local themes = tab:AddSection("Theme")
		local themePicker = themes:AddDropdown("UbunLuaUTheme", {
			Title = "Theme",
			Values = UbunLuaU.ThemeNames,
			Default = UbunLuaU.ThemeName,
			Search = false,
			Callback = function(name)
				if name then
					UbunLuaU:SetTheme(name)
				end
			end,
		})
		themePicker._Load = function(_, name)
			if UbunLuaU.Themes[name] then
				UbunLuaU:SetTheme(name)
			end
		end

		local accentNames = { "Theme default" }
		for _, preset in ipairs(AccentPresets) do
			insert(accentNames, preset[1])
		end
		insert(accentNames, "Custom")
		local accentPicker, customAccent
		local function accentName()
			if not UbunLuaU.Accent then
				return "Theme default"
			end
			if accentPicker and accentPicker.Value == "Custom" then
				return "Custom"
			end
			for _, preset in ipairs(AccentPresets) do
				if SameColor(preset[2], UbunLuaU.Accent) then
					return preset[1]
				end
			end
			return "Custom"
		end
		accentPicker = themes:AddDropdown("UbunLuaUAccentPreset", {
			Title = "Accent colour",
			Description = "Used by switches, sliders and primary buttons.",
			Values = accentNames,
			Default = accentName(),
			Search = false,
			Save = false,
			Callback = function(name)
				customAccent:SetVisible(name == "Custom")
				if name == "Custom" then
					UbunLuaU:SetAccent(customAccent.Value)
					customAccent:Open()
				elseif name == "Theme default" then
					UbunLuaU:SetAccent(nil)
				else
					for _, preset in ipairs(AccentPresets) do
						if preset[1] == name then
							UbunLuaU:SetAccent(preset[2])
						end
					end
				end
			end,
		})
		customAccent = themes:AddColorPicker("UbunLuaUAccent", {
			Title = "Custom accent",
			Default = Theme.Accent,
			Callback = function(color)
				UbunLuaU:SetAccent(color)
			end,
		})
		customAccent._Save = function(picker)
			return UbunLuaU.Accent and ColorPicker._Save(picker) or nil
		end
		customAccent:SetVisible(accentName() == "Custom")

		local look = tab:AddSection("Window")
		local inverted = look:AddToggle("UbunLuaURightToLeft", {
			Title = "Invert UI",
			Description = "Mirrors the layout, for languages that read right to left.",
			Default = UbunLuaU.RightToLeft,
			Callback = function(on)
				UbunLuaU:SetRightToLeft(on)
			end,
		})
		local buttons = look:AddSegmented("UbunLuaUControls", {
			Title = "Window buttons",
			Values = { "Ubuntu", "macOS" },
			Default = window.ControlStyle,
			Callback = function(style)
				window:SetControlStyle(style)
			end,
		})
		local transparent = look:AddToggle("UbunLuaUTransparent", {
			Title = "See-through",
			Description = "Lets the game show through the window.",
			Default = UbunLuaU.Transparent,
			Callback = function(on)
				UbunLuaU:SetTransparent(on)
			end,
		})
		local transparency = look:AddSlider("UbunLuaUTransparency", {
			Title = "How see-through",
			Min = 10,
			Max = 80,
			Increment = 5,
			Default = Percent(UbunLuaU.Transparency),
			Suffix = "%",
			Callback = function(value)
				UbunLuaU.Transparency = value / 100
				ApplyAlpha()
			end,
		})
		local roundness = look:AddSlider("UbunLuaURoundness", {
			Title = "Corner roundness",
			Min = 0,
			Max = 200,
			Increment = 10,
			Default = Percent(Roundness),
			Suffix = "%",
			Callback = function(value)
				UbunLuaU:SetRoundness(value / 100)
			end,
		})
		local scale = look:AddSlider("UbunLuaUScale", {
			Title = "Interface size",
			Description = "Applies when you let go.",
			Min = 50,
			Max = 150,
			Increment = 5,
			Default = Percent(window.UserScale),
			Suffix = "%",
			Finished = true,
			Callback = function(value)
				window:SetScale(value / 100)
			end,
		})

		local text = tab:AddSection("Text")
		local fontPicker = text:AddDropdown("UbunLuaUFont", {
			Title = "Font",
			Values = UbunLuaU.FontNames,
			Default = find(UbunLuaU.FontNames, UbunLuaU.FontName) and UbunLuaU.FontName or nil,
			Placeholder = "Custom",
			OptionFont = function(name)
				return FontAt(FontFamily(name) or UbunLuaU.Font, WeightName(UbunLuaU.FontWeight) or "Regular")
			end,
			Callback = function(name)
				if name then
					UbunLuaU:SetFont(name)
				end
			end,
		})
		local weightPicker = text:AddDropdown("UbunLuaUFontWeight", {
			Title = "Weight",
			Description = "Fonts without that weight use the closest one they have.",
			Values = UbunLuaU.FontWeights,
			Default = WeightLabel(UbunLuaU.FontWeight),
			Search = false,
			OptionFont = function(label)
				return FontAt(UbunLuaU.Font, WeightName(label) or "Regular")
			end,
			Callback = function(label)
				if label then
					UbunLuaU:SetFontWeight(label)
				end
			end,
		})
		local textSize = text:AddSlider("UbunLuaUTextSize", {
			Title = "Size",
			Description = "Applies when you let go.",
			Min = 85,
			Max = 130,
			Increment = 5,
			Default = Percent(TextScale),
			Suffix = "%",
			Finished = true,
			Callback = function(value)
				UbunLuaU:SetTextScale(value / 100)
			end,
		})

		local colors = tab:AddSection("Custom colours", { Opened = false, Description = "Picking a theme resets these." })
		local pickers = {}
		for _, entry in ipairs({
			{ "Background", "Background" },
			{ "Sidebar", "Sidebar" },
			{ "Headerbar", "Title bar" },
			{ "Element", "Cards" },
			{ "Text", "Text" },
			{ "Outline", "Borders and dividers" },
		}) do
			local key = entry[1]
			local picker = colors:AddColorPicker("UbunLuaUColor" .. key, {
				Title = entry[2],
				Default = Theme[key],
				Callback = function(color)
					UbunLuaU:SetColor(key, color)
				end,
			})
			picker._Save = function(self)
				return UbunLuaU.Overrides[key] and ColorPicker._Save(self) or nil
			end
			pickers[key] = picker
		end
		colors:AddButton({
			Title = "Reset colours",
			Description = "Back to the theme's own colours and accent.",
			Callback = function()
				UbunLuaU:ResetColors()
			end,
		})

		UbunLuaU:OnThemeChanged(function()
			if themePicker.Value ~= UbunLuaU.ThemeName then
				themePicker:SetValue(UbunLuaU.ThemeName, true)
			end
			local name = accentName()
			if accentPicker.Value ~= name then
				accentPicker:SetValue(name, true)
			end
			customAccent:SetVisible(accentPicker.Value == "Custom")
			if not SameColor(customAccent.Value, Theme.Accent) then
				customAccent:SetValue(Theme.Accent, nil, true)
			end
			for key, picker in pickers do
				if not SameColor(picker.Value, Theme[key]) then
					picker:SetValue(Theme[key], nil, true)
				end
			end
		end)

		local behaviour = tab:AddSection("Behaviour")
		local animations = behaviour:AddToggle("UbunLuaUAnimations", {
			Title = "Animations",
			Default = UbunLuaU.Animations,
			Callback = function(on)
				UbunLuaU:SetAnimations(on)
			end,
		})
		local speed = behaviour:AddSlider("UbunLuaUAnimationSpeed", {
			Title = "Animation speed",
			Min = 50,
			Max = 200,
			Increment = 10,
			Default = Percent(UbunLuaU.AnimationSpeed),
			Suffix = "%",
			Callback = function(value)
				UbunLuaU.AnimationSpeed = value / 100
			end,
		})
		local notifications = behaviour:AddNotificationPosition("UbunLuaUNotifications", {
			Title = "Notification position",
			Default = Notices.Spot(),
			Callback = function(value)
				UbunLuaU:SetNotificationPosition(value)
			end,
		})
		local toggleKey = behaviour:AddKeybind("UbunLuaUToggleKey", {
			Title = "Show / hide key",
			Description = "Backspace clears it.",
			Default = window.ToggleKey and window.ToggleKey.Name or "None",
			ChangedCallback = function(key)
				window:SetToggleKey(key)
			end,
		})

		local configs = tab:AddSection("Configs", { Description = "A config saves every setting and option in this window." })
		local nameInput = configs:AddInput("UbunLuaUConfigName", { Title = "Name", Placeholder = "my config", Save = false })
		local list, actions
		local function notify(ok, success, err, title)
			UbunLuaU:Notify({
				Title = title or "Configs",
				Content = ok and success or err,
				Type = ok and "Success" or "Error",
				Duration = 3,
			})
		end
		local function showAutoload()
			local auto = UbunLuaU:GetAutoload()
			list:SetDesc(auto and ("\"" .. auto .. "\" loads automatically when the script runs.") or "Nothing loads automatically.")
			actions.Buttons[4]:SetTitle(auto and list.Value == auto and "Stop autoload" or "Autoload")
		end
		local function refresh(pick)
			list:SetValues(UbunLuaU:ListConfigs())
			if pick then
				list:SetValue(pick, true)
			end
			showAutoload()
		end
		local function selected(action)
			return function()
				if not list.Value then
					return notify(false, nil, "Pick a config from the list first.")
				end
				action(list.Value)
			end
		end
		configs:AddButton({
			Title = "Save config",
			Description = "Saves under the name above. A config with the same name is replaced.",
			Callback = function()
				local name = CleanName(nameInput.Value)
				if name == "" then
					return notify(false, nil, "Type a name for the config first.")
				end
				local existed = find(UbunLuaU:ListConfigs(), name) ~= nil
				local ok, err = UbunLuaU:SaveConfig(name)
				notify(ok, (existed and "Replaced \"" or "Saved \"") .. name .. "\".", err)
				refresh(ok and name or nil)
			end,
		})
		list = configs:AddDropdown("UbunLuaUConfigList", {
			Title = "Saved configs",
			Values = UbunLuaU:ListConfigs(),
			AllowNull = true,
			Save = false,
			Placeholder = "Pick one",
			Callback = function(name)
				if name then
					nameInput:SetValue(name, true)
				end
				showAutoload()
			end,
		})
		actions = configs:AddButtonGroup({
			Buttons = {
				{ Title = "Overwrite", Callback = selected(function(name)
					window:Dialog({
						Title = "Overwrite \"" .. name .. "\"?",
						Content = "Warning: the saved config will be replaced with your current settings. This can't be undone.",
						Buttons = {
							{ Title = "Cancel", Style = "Default" },
							{ Title = "Overwrite", Style = "Danger", Callback = function()
								local ok, err = UbunLuaU:SaveConfig(name)
								notify(ok, "Overwrote \"" .. name .. "\".", err)
								refresh(ok and name or nil)
							end },
						},
					})
				end) },
				{ Title = "Load", Callback = selected(function(name)
					local ok, err = UbunLuaU:LoadConfig(name)
					notify(ok, "Loaded \"" .. name .. "\".", err)
				end) },
				{ Title = "Delete", Callback = selected(function(name)
					window:Dialog({
						Title = "Delete \"" .. name .. "\"?",
						Content = "This permanently removes the config file.",
						Buttons = {
							{ Title = "Cancel", Style = "Default" },
							{ Title = "Delete", Style = "Danger", Callback = function()
								if UbunLuaU:GetAutoload() == name then
									UbunLuaU:SetAutoload(nil)
								end
								local ok, err = UbunLuaU:DeleteConfig(name)
								notify(ok, "Deleted \"" .. name .. "\".", err)
								refresh()
							end },
						},
					})
				end) },
				{ Title = "Autoload", Callback = selected(function(name)
					if UbunLuaU:GetAutoload() == name then
						local ok, err = UbunLuaU:SetAutoload(nil)
						notify(ok, "Nothing loads automatically now.", err)
					else
						local ok, err = UbunLuaU:SetAutoload(name)
						notify(ok, "\"" .. name .. "\" will load automatically.", err)
					end
					showAutoload()
				end) },
			},
		})
		showAutoload()

		local saved = tab:AddSection("Saved themes", { Description = "Saves the theme, colours, font, roundness, see-through, text size and interface size." })
		local themeName = saved:AddInput("UbunLuaUThemeName", { Title = "Name", Placeholder = "my theme", Save = false })
		local themeList, themeActions
		local function showThemeAutoload()
			local auto = UbunLuaU:GetThemeAutoload()
			themeList:SetDesc(auto and ("\"" .. auto .. "\" loads automatically when the script runs.") or "Nothing loads automatically.")
			themeActions.Buttons[4]:SetTitle(auto and themeList.Value == auto and "Stop autoload" or "Autoload")
		end
		local function refreshThemes(pick)
			themeList:SetValues(UbunLuaU:ListThemes())
			if pick then
				themeList:SetValue(pick, true)
			end
			showThemeAutoload()
		end
		local function selectedTheme(action)
			return function()
				if not themeList.Value then
					return notify(false, nil, "Pick a theme from the list first.", "Themes")
				end
				action(themeList.Value)
			end
		end
		saved:AddButton({
			Title = "Save theme",
			Description = "Saves under the name above. A theme with the same name is replaced.",
			Callback = function()
				local name = CleanName(themeName.Value)
				if name == "" then
					return notify(false, nil, "Type a name for the theme first.", "Themes")
				end
				local ok, err = UbunLuaU:SaveTheme(name)
				notify(ok, "Saved \"" .. name .. "\".", err, "Themes")
				refreshThemes(ok and name or nil)
			end,
		})
		themeList = saved:AddDropdown("UbunLuaUThemeList", {
			Title = "Saved themes",
			Values = UbunLuaU:ListThemes(),
			AllowNull = true,
			Save = false,
			Placeholder = "Pick one",
			Callback = function(name)
				if name then
					themeName:SetValue(name, true)
				end
				showThemeAutoload()
			end,
		})
		themeActions = saved:AddButtonGroup({
			Buttons = {
				{ Title = "Overwrite", Callback = selectedTheme(function(name)
					window:Dialog({
						Title = "Overwrite \"" .. name .. "\"?",
						Content = "Warning: the saved theme will be replaced with your current look. This can't be undone.",
						Buttons = {
							{ Title = "Cancel", Style = "Default" },
							{ Title = "Overwrite", Style = "Danger", Callback = function()
								local ok, err = UbunLuaU:SaveTheme(name)
								notify(ok, "Overwrote \"" .. name .. "\".", err, "Themes")
								refreshThemes(ok and name or nil)
							end },
						},
					})
				end) },
				{ Title = "Load", Callback = selectedTheme(function(name)
					local ok, err = UbunLuaU:LoadTheme(name)
					notify(ok, "Loaded \"" .. name .. "\".", err, "Themes")
				end) },
				{ Title = "Delete", Callback = selectedTheme(function(name)
					window:Dialog({
						Title = "Delete \"" .. name .. "\"?",
						Content = "This permanently removes the theme file.",
						Buttons = {
							{ Title = "Cancel", Style = "Default" },
							{ Title = "Delete", Style = "Danger", Callback = function()
								if UbunLuaU:GetThemeAutoload() == name then
									UbunLuaU:SetThemeAutoload(nil)
								end
								local ok, err = UbunLuaU:DeleteTheme(name)
								notify(ok, "Deleted \"" .. name .. "\".", err, "Themes")
								refreshThemes()
							end },
						},
					})
				end) },
				{ Title = "Autoload", Callback = selectedTheme(function(name)
					if UbunLuaU:GetThemeAutoload() == name then
						local ok, err = UbunLuaU:SetThemeAutoload(nil)
						notify(ok, "No theme loads automatically now.", err, "Themes")
					else
						local ok, err = UbunLuaU:SetThemeAutoload(name)
						notify(ok, "\"" .. name .. "\" will load automatically.", err, "Themes")
					end
					showThemeAutoload()
				end) },
			},
		})

		showThemeAutoload()

		local about = tab:AddSection("About")
		about:AddLabel('This UI Library is made by <font color="#3FBF5F">not_.gato</font> on <font color="#5865F2">Discord</font>')
		about:AddLabel('This UI Library is on <font color="#FFFF00">Beta Testing</font> and may break!')
		about:AddButton({
			Title = "Reset settings",
			Description = "Puts the look and behaviour back to how the script started. Your configs are kept.",
			Callback = function()
				window:Dialog({
					Title = "Reset settings?",
					Content = "Theme, colours, text, window buttons, scale and behaviour go back to their defaults.",
					Buttons = {
						{ Title = "Cancel", Style = "Default" },
						{ Title = "Reset", Style = "Danger", Callback = function()
							window:ResetSettings()
							UbunLuaU:Notify({ Title = "Settings", Content = "Everything is back to its defaults.", Type = "Success", Duration = 3 })
						end },
					},
				})
			end,
		})

		insert(UbunLuaU._catalog, function()
			if not window.Destroyed then
				themePicker:SetValues(UbunLuaU.ThemeNames)
				fontPicker:SetValues(UbunLuaU.FontNames)
			end
		end)

		local function sync()
			inverted:SetValue(UbunLuaU.RightToLeft, true)
			buttons:SetValue(window.ControlStyle, true)
			transparent:SetValue(UbunLuaU.Transparent, true)
			transparency:SetVisible(UbunLuaU.Transparent)
			transparency:SetValue(Percent(UbunLuaU.Transparency), true)
			roundness:SetValue(Percent(Roundness), true)
			scale:SetValue(Percent(window.UserScale), true)
			textSize:SetValue(Percent(TextScale), true)
			animations:SetValue(UbunLuaU.Animations, true)
			speed:SetVisible(UbunLuaU.Animations)
			speed:SetValue(Percent(UbunLuaU.AnimationSpeed), true)
			notifications:SetValue(Notices.Spot(), true)
			if find(UbunLuaU.FontNames, UbunLuaU.FontName) and fontPicker.Value ~= UbunLuaU.FontName then
				fontPicker:SetValue(UbunLuaU.FontName, true)
			end
			if weightPicker.Value ~= WeightLabel(UbunLuaU.FontWeight) then
				weightPicker:SetValue(WeightLabel(UbunLuaU.FontWeight), true)
			end
			local key = window.ToggleKey and window.ToggleKey.Name or "None"
			if toggleKey.Value ~= key then
				toggleKey:SetValue(key)
			end
		end
		sync()
		window._settingsSync = sync
		insert(SettingsListeners, sync)
		return tab
	end
end

do
	local DATA = {
		arrow = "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",
		ew = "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",
		ns = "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",
		nwse = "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",
		nesw = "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",
	}
	local HOTSPOTS = { arrow = vector2(56 / 256, 51 / 256) }
	local CENTER = vector2(0.5, 0.5)
	local SIZE = 48
	local image, connection, shown = nil, nil, nil
	local hooked = false

	local function LoadAsset(kind)
		return Hide.Asset("cursor_" .. kind, DATA[kind])
	end

	local function Restore()
		if image then
			image.Visible = false
		end
		Peers.DropCursor()
	end

	local function Inside(object, point)
		if not object or not object.Visible then
			return false
		end
		local position, size = object.AbsolutePosition, object.AbsoluteSize
		return point.X >= position.X and point.Y >= position.Y and point.X <= position.X + size.X and point.Y <= position.Y + size.Y
	end

	local function Step()
		if UbunLuaU.PickingColor then
			image.Visible = false
			return
		end
		local point = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local over, kind = false, "arrow"
		for _, window in ipairs(UbunLuaU.Windows) do
			if window._resizing then
				over, kind = true, window._resizing
				break
			end
			local visible = window.Visible and window.Holder.Visible
			if visible then
				for index = #window._handles, 1, -1 do
					local handle = window._handles[index]
					if Inside(handle.Object, point) then
						over, kind = true, handle.Kind
						break
					end
				end
				if over then
					break
				end
			end
			if (visible and Inside(window.Main, point)) or Inside(window.ToggleButton, point) then
				over = true
				break
			end
		end
		if not over and Notices.Holder then
			for _, child in ipairs(Notices.Holder:GetChildren()) do
				if child:IsA("GuiObject") and Inside(child, point) then
					over = true
					break
				end
			end
		end
		local gui = image.Parent
		if not over or not gui then
			Restore()
			return
		end
		if not Peers.TakeCursor() then
			image.Visible = false
			return
		end
		if kind ~= shown then
			local asset = LoadAsset(kind)
			if asset then
				image.Image = asset
				image.AnchorPoint = HOTSPOTS[kind] or CENTER
				shown = kind
			end
		end
		local relative = point - gui.AbsolutePosition
		image.Position = fromOffset(relative.X, relative.Y)
		image.Visible = true
	end

	local function Disable()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		Restore()
	end

	function UbunLuaU:SetCustomCursor(enabled)
		if enabled == false or self.Unloaded then
			Disable()
			self.CustomCursor = false
			return true
		end
		if not UserInputService.MouseEnabled or not LoadAsset("arrow") then
			return false
		end
		if not image or not image.Parent then
			image = Create("ImageLabel", {
				Name = "Cursor",
				BackgroundTransparency = 1,
				AnchorPoint = HOTSPOTS.arrow,
				Size = fromOffset(SIZE, SIZE),
				Image = LoadAsset("arrow"),
				Visible = false,
				ZIndex = 10000,
				Parent = EnsureGui(),
			})
			shown = "arrow"
		end
		if not hooked then
			hooked = true
			self:OnUnload(Disable)
		end
		connection = connection or RunService.RenderStepped:Connect(Step)
		self.CustomCursor = true
		return true
	end
end

UbunLuaU.cconsole = CConsole

UbunLuaU.ThemeIds = table.freeze({
	Dark = "Ubuntu Dark",
	Light = "Ubuntu Light",
})

UbunLuaU.ThemeColors = table.freeze({
	Accent = "Accent",
	Background = "Background",
	Element = "Element",
	Sidebar = "Sidebar",
	Headerbar = "Headerbar",
	Outline = "Outline",
	Text = "Text",
	SubText = "SubText",
	Success = "Success",
	Warning = "Warning",
	Error = "Error",
})

UbunLuaU.Accents = table.freeze({
	Orange = RGB(233, 84, 32),
	Bark = RGB(120, 120, 89),
	Sage = RGB(101, 123, 105),
	Olive = RGB(75, 133, 1),
	Viridian = RGB(3, 135, 91),
	PrussianGreen = RGB(48, 130, 128),
	Blue = RGB(0, 115, 229),
	Purple = RGB(119, 100, 216),
	Magenta = RGB(179, 76, 179),
	Red = RGB(218, 52, 80),
})

UbunLuaU.ButtonStyles = table.freeze({ Default = "Default", Primary = "Primary", Danger = "Danger" })
UbunLuaU.DialogStyles = table.freeze({ Default = "Default", Suggested = "Suggested", Danger = "Danger" })
UbunLuaU.ToggleStyles = table.freeze({ Switch = "Switch", Checkbox = "Checkbox" })
UbunLuaU.KeybindModes = table.freeze({ Toggle = "Toggle", Hold = "Hold", Always = "Always" })
UbunLuaU.NotificationTypes = table.freeze({ Info = "Info", Success = "Success", Warning = "Warning", Error = "Error" })
UbunLuaU.NotificationPositions = table.freeze({
	TopLeft = "TopLeft", Top = "Top", TopRight = "TopRight",
	BottomLeft = "BottomLeft", BottomCenter = "BottomCenter", BottomRight = "BottomRight",
	Bottom = "Bottom",
})
UbunLuaU.ControlStyles = table.freeze({ Ubuntu = "Ubuntu", MacOS = "macOS" })
UbunLuaU.ToggleButtonModes = table.freeze({ Auto = "Auto", Always = "Always", Never = "Never" })

UbunLuaU.FontPresets = table.freeze({
	Ubuntu = "Ubuntu",
	Gotham = "Gotham",
	BuilderSans = "Builder Sans",
	SourceSans = "Source Sans",
	RobotoMono = "Roboto Mono",
	Code = "Code",
	Nunito = "Nunito",
	Oswald = "Oswald",
	Michroma = "Michroma",
	Arcade = "Arcade",
})

UbunLuaU.WeightPresets = table.freeze({
	Thin = "Thin",
	ExtraLight = "Extra Light",
	Light = "Light",
	Regular = "Regular",
	Medium = "Medium",
	SemiBold = "Semi Bold",
	Bold = "Bold",
	ExtraBold = "Extra Bold",
	Heavy = "Heavy",
})

UbunLuaU.ToggleKeys = table.freeze({
	RightControl = Enum.KeyCode.RightControl,
	RightShift = Enum.KeyCode.RightShift,
	Insert = Enum.KeyCode.Insert,
	End = Enum.KeyCode.End,
	F4 = Enum.KeyCode.F4,
})

UbunLuaU.WindowSizes = table.freeze({
	Compact = vector2(480, 340),
	Mobile = vector2(520, 340),
	Default = vector2(620, 460),
	Large = vector2(760, 540),
})

UbunLuaU.SpeedPresets = table.freeze({ Slow = 0.5, Normal = 0.75, Fast = 1.25, Snappy = 2 })
UbunLuaU.TextScales = table.freeze({ Small = 0.9, Normal = 1, Large = 1.2 })
UbunLuaU.RoundnessPresets = table.freeze({ Square = 0, Normal = 1, Round = 1.6 })
UbunLuaU.TransparencyPresets = table.freeze({ Light = 0.15, Normal = 0.25, Strong = 0.5 })

UbunLuaU.ConsoleKinds = table.freeze({ Print = "print", Info = "info", Success = "success", Warn = "warn", Error = "error" })

do
	local enums: { [string]: { [string]: any } } = {
		Icons = CConsole.enum.icons,
		Images = {
			Minus = 15698701198,
			Maximize = 104249430704982,
			Restore = 133914337903555,
			Close = 130629964514885,
			Shadow = 6014261993,
		},
		Glyphs = {
			ChevronDown = { { 0.26, 0.38, 0.5, 0.62 }, { 0.5, 0.62, 0.74, 0.38 } },
			ChevronRight = { { 0.38, 0.26, 0.62, 0.5 }, { 0.62, 0.5, 0.38, 0.74 } },
			Close = { { 0.2, 0.2, 0.8, 0.8 }, { 0.8, 0.2, 0.2, 0.8 } },
			Minus = { { 0.18, 0.5, 0.82, 0.5 } },
			Check = { { 0.2, 0.52, 0.42, 0.72 }, { 0.42, 0.72, 0.8, 0.3 } },
			Plus = { { 0.5, 0.2, 0.5, 0.8 }, { 0.2, 0.5, 0.8, 0.5 } },
			Info = { { 0.5, 0.44, 0.5, 0.76 }, { 0.5, 0.25, 0.5, 0.25 } },
			Warning = { { 0.5, 0.22, 0.5, 0.56 }, { 0.5, 0.76, 0.5, 0.76 } },
			Maximize = { { 0.22, 0.22, 0.78, 0.22 }, { 0.78, 0.22, 0.78, 0.78 }, { 0.78, 0.78, 0.22, 0.78 }, { 0.22, 0.78, 0.22, 0.22 } },
			Restore = {
				{ 0.18, 0.36, 0.64, 0.36 }, { 0.64, 0.36, 0.64, 0.82 }, { 0.64, 0.82, 0.18, 0.82 }, { 0.18, 0.82, 0.18, 0.36 },
				{ 0.36, 0.18, 0.82, 0.18 }, { 0.82, 0.18, 0.82, 0.64 },
			},
		},
		WindowButtonColors = {
			Close = RGB(255, 95, 87),
			Minimize = RGB(254, 188, 46),
			Maximize = RGB(40, 200, 64),
		},
		NotificationGlyphs = {
			Success = "Check",
			Error = "Close",
			Warning = "Warning",
			Info = "Info",
		},
		FontFiles = {
			Ubuntu = "rbxasset://fonts/families/Ubuntu.json",
			Montserrat = "rbxasset://fonts/families/Montserrat.json",
			BuilderIcons = "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json",
		},
	}
	local ok, result = pcall(function()
	    if beta then
		    return loadstring(game:HttpGet("https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/beta/src/enums.lua"))()
        else
            return loadstring(game:HttpGet("https://raw.githubusercontent.com/notgatoooo/Ubun-LuaU/refs/heads/main/src/enums.lua"))()
		end
	end)
	if ok and type(result) == "table" then
		for name, values in result do
			local merged = if enums[name] then clone(enums[name]) else {}
			for key, value in values do
				merged[key] = value
			end
			enums[name] = table.freeze(merged)
		end
	else
		warn("[Ubun-LuaU] Couldn't load enums.lua, using the built-in copies: " .. tostring(result))
	end
	UbunLuaU.Enums = table.freeze(enums)
	CConsole.enum = { icons = enums.Icons }
end

do
	local function Guard(original)
		return function(...)
			local args = table.pack(...)
			local results = table.pack(xpcall(function()
				return original(table.unpack(args, 1, args.n))
			end, function(problem)
				CConsole.reportError(problem, debug.traceback(nil, 2))
				return problem
			end))
			if not results[1] then
				error(results[2], 0)
			end
			return table.unpack(results, 2, results.n)
		end
	end

	for _, class in { UbunLuaU, Window, Container, Button, Toggle } do
		local names = {}
		for name, value in class do
			if type(value) == "function" and (name == "CreateWindow" or string.sub(name, 1, 3) == "Add") then
				insert(names, name)
			end
		end
		for _, name in names do
			class[name] = Guard(class[name])
		end
	end
end

return UbunLuaU
end

local loaded, result = xpcall(LoadLibrary, function(problem)
	CConsole.reportError(problem, debug.traceback(nil, 2))
	return problem
end)
if not loaded then
	error(result, 0)
end

return result
