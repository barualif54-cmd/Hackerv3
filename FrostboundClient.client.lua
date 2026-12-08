--[[
	FROSTBOUND: THE LAST CAMP — Client (UI baru)
	Letakkan sebagai LOCALSCRIPT di StarterPlayer > StarterPlayerScripts.
	HUD: Health/Hunger/Temperature, kompas, misi, minimap, hotbar 5 slot,
	menu Inventory [B] / Crafting [C] / Map [M] / Settings [P] / Bangun [V].
	Skala otomatis untuk HP & PC.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local Net = RS:WaitForChild("Frostbound")
local Notify = Net:WaitForChild("Notify")
local BuildEvt = Net:WaitForChild("Build")
local ActionEvt = Net:WaitForChild("Action")
local WeatherVal = Net:WaitForChild("Weather")
local DayVal = Net:WaitForChild("Day")
local V3 = Vector3.new

-- sembunyikan UI bawaan Roblox yang diganti
task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

------------------------------------------------------------------ HELPER UI
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o)
end
local C_BG = Color3.fromRGB(12, 24, 44)
local C_LINE = Color3.fromRGB(60, 170, 220)
local C_TEXT = Color3.fromRGB(232, 242, 255)

local function card(parent, props, radius)
	props.BackgroundColor3 = props.BackgroundColor3 or C_BG
	props.BackgroundTransparency = props.BackgroundTransparency or 0.2
	props.BorderSizePixel = 0
	local f = make("Frame", props, parent)
	corner(f, radius or 10)
	make("UIStroke", { Color = C_LINE, Transparency = 0.35, Thickness = 1.5 }, f)
	return f
end
local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.GothamMedium
	props.TextColor3 = props.TextColor3 or C_TEXT
	props.TextSize = props.TextSize or 16
	props.TextWrapped = props.TextWrapped == nil and false or props.TextWrapped
	props.TextTruncate = props.TextTruncate or Enum.TextTruncate.AtEnd
	return make("TextLabel", props, parent)
end

local gui = make("ScreenGui", { Name = "FrostHUD", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

-- efek dingin di layar penuh
local cold = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(150, 205, 255), BackgroundTransparency = 1, BorderSizePixel = 0, Active = false }, gui)

-- root dengan skala otomatis (desain 1280x640)
local root = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, gui)
local uiscale = make("UIScale", {}, root)
local function rescale()
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or V3(1280, 640, 0)
	local s = math.clamp(math.min(vp.X / 1280, vp.Y / 640), 0.6, 1.3)
	if math.abs(uiscale.Scale - s) > 0.01 then
		uiscale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
end
rescale()

------------------------------------------------------------------ BAR STATUS (kiri)
local function statBar(y, icon, name, barColor, iconBg)
	local f = card(root, { Position = UDim2.new(0, 14, 0, y), Size = UDim2.new(0, 270, 0, 58) })
	local ic = make("TextLabel", { Position = UDim2.new(0, 6, 0, 6), Size = UDim2.new(0, 46, 0, 46), BackgroundColor3 = iconBg, Text = icon, TextSize = 24, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1) }, f)
	corner(ic, 23)
	label(f, { Position = UDim2.new(0, 60, 0, 7), Size = UDim2.new(0, 100, 0, 20), Text = name, TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left })
	local val = label(f, { Position = UDim2.new(0, 160, 0, 7), Size = UDim2.new(0, 100, 0, 20), Text = "", TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right })
	local bg = make("Frame", { Position = UDim2.new(0, 60, 0, 33), Size = UDim2.new(0, 200, 0, 14), BackgroundColor3 = Color3.fromRGB(24, 34, 56), BorderSizePixel = 0 }, f)
	corner(bg, 7)
	local fill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = barColor, BorderSizePixel = 0 }, bg)
	corner(fill, 7)
	return fill, val
end
local hpFill, hpVal = statBar(96, "❤", "Health", Color3.fromRGB(60, 205, 70), Color3.fromRGB(30, 140, 150))
local hgFill, hgVal = statBar(164, "🍖", "Hunger", Color3.fromRGB(245, 160, 40), Color3.fromRGB(150, 90, 30))
local tpFill, tpVal = statBar(232, "❄", "Temperature", Color3.fromRGB(50, 190, 240), Color3.fromRGB(30, 110, 170))

------------------------------------------------------------------ LOGO (kanan atas)
local logo = card(root, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.new(0, 300, 0, 66) })
label(logo, { Position = UDim2.new(0, 10, 0, 4), Size = UDim2.new(1, -20, 0, 36), Text = "❄ FROSTBOUND", TextSize = 28, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(190, 232, 255), TextXAlignment = Enum.TextXAlignment.Center })
label(logo, { Position = UDim2.new(0, 10, 0, 40), Size = UDim2.new(1, -20, 0, 20), Text = "The Last Camp", TextSize = 15, TextColor3 = Color3.fromRGB(150, 200, 235), TextXAlignment = Enum.TextXAlignment.Center })

------------------------------------------------------------------ KOMPAS
local compass = card(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.new(0, 520, 0, 42) }, 8)
local strip = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true }, compass)
make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 3), Size = UDim2.new(0, 10, 0, 10), BackgroundColor3 = Color3.fromRGB(120, 220, 255), Rotation = 45, BorderSizePixel = 0, ZIndex = 3 }, compass)
local DIRS = { { "N", 0 }, { "NE", 45 }, { "E", 90 }, { "SE", 135 }, { "S", 180 }, { "SW", 225 }, { "W", 270 }, { "NW", 315 } }
local dirLabels = {}
for _, d in ipairs(DIRS) do
	local l = label(strip, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 44, 0, 26), Position = UDim2.new(0.5, 0, 0.62, 0), Text = d[1], TextSize = 18, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center })
	table.insert(dirLabels, { l = l, deg = d[2] })
end

local chip = card(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 62), Size = UDim2.new(0, 380, 0, 28) }, 14)
local chipText = label(chip, { Size = UDim2.fromScale(1, 1), Text = "", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center })

------------------------------------------------------------------ NOTIFIKASI
local toast = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 98),
	Size = UDim2.new(0, 340, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = C_BG,
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 15,
	TextColor3 = Color3.new(1, 1, 1),
	TextTransparency = 1,
	TextWrapped = true,
	Text = "",
	ZIndex = 5,
}, root)
corner(toast, 8)
make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, toast)
local toastId = 0
local function showToast(text)
	toastId += 1
	local id = toastId
	toast.Text = text
	toast.BackgroundTransparency = 0.2
	toast.TextTransparency = 0
	task.delay(4, function()
		if id == toastId then
			TweenService:Create(toast, TweenInfo.new(0.6), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		end
	end)
end
Notify.OnClientEvent:Connect(showToast)

------------------------------------------------------------------ MISI + MINIMAP (kanan)
local mini = card(root, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 92), Size = UDim2.new(0, 190, 0, 190), BackgroundColor3 = Color3.fromRGB(16, 38, 64) }, 95)
mini.UIStroke.Thickness = 3

local quest = card(root, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -216, 0, 150), Size = UDim2.new(0, 270, 0, 92) })
local badge = make("TextLabel", { Position = UDim2.new(0, 10, 0, 8), Size = UDim2.new(0, 26, 0, 26), BackgroundColor3 = Color3.fromRGB(40, 120, 190), Text = "!", Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Color3.new(1, 1, 1) }, quest)
corner(badge, 6)
label(quest, { Position = UDim2.new(0, 44, 0, 8), Size = UDim2.new(1, -54, 0, 26), Text = "Misi Saat Ini", TextSize = 16, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(140, 215, 255), TextXAlignment = Enum.TextXAlignment.Left })
local questText = label(quest, { Position = UDim2.new(0, 14, 0, 38), Size = UDim2.new(1, -28, 0, 22), Text = "", TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left })
local questProg = label(quest, { Position = UDim2.new(0, 14, 0, 62), Size = UDim2.new(1, -28, 0, 22), Text = "", TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left })

-- penanda lokasi
local MARK_INFO = {
	Camp = { "Camp", Color3.fromRGB(90, 230, 200) },
	Spawn = { "Awal", Color3.fromRGB(200, 200, 255) },
	Helikopter = { "Heli", Color3.fromRGB(255, 180, 70) },
	Menara = { "Menara", Color3.fromRGB(235, 235, 120) },
	Gua = { "Gua", Color3.fromRGB(175, 145, 255) },
	Dermaga = { "Danau", Color3.fromRGB(90, 170, 255) },
	WolfDen = { "Serigala", Color3.fromRGB(255, 90, 90) },
}
local markerList = {}
task.spawn(function()
	local m = Workspace:WaitForChild("FrostboundMap", 120)
	local mk = m and m:WaitForChild("Markers", 30)
	if not mk then
		return
	end
	for name, info in pairs(MARK_INFO) do
		local p = mk:FindFirstChild(name)
		if p then
			table.insert(markerList, { pos = p.Position, name = info[1], color = info[2] })
		end
	end
	markerList.ready = true
end)

local function makeDots(parent, labels)
	local out = {}
	for _, mkr in ipairs(markerList) do
		local dot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, labels and 12 or 9, 0, labels and 12 or 9), BackgroundColor3 = mkr.color, BorderSizePixel = 0, ZIndex = 3 }, parent)
		corner(dot, 6)
		local lb
		if labels then
			lb = label(parent, { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(0, 70, 0, 16), Text = mkr.name, TextSize = 12, TextColor3 = mkr.color, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
		end
		table.insert(out, { m = mkr, dot = dot, lb = lb })
	end
	return out
end

local miniDots
local miniArrow = label(mini, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, 24, 0, 24), Text = "▲", TextSize = 22, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })

------------------------------------------------------------------ HOTBAR
local SLOTS = {
	{ kind = "tool", name = "Kapak", icon = "🪓" },
	{ kind = "tool", name = "Beliung", icon = "⛏️" },
	{ kind = "tool", name = "Tombak", icon = "🗡️" },
	{ kind = "item", name = "Perban", icon = "🩹" },
	{ kind = "item", name = "Matang", icon = "🍖" },
}
local hotbar = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(0, 5 * 82 + 4 * 8, 0, 82), BackgroundTransparency = 1 }, root)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, hotbar)
local slotUI = {}
local function useSlot(i)
	local s = SLOTS[i]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if s.kind == "tool" then
		if char:FindFirstChild(s.name) then
			hum:UnequipTools()
		else
			local bp = player:FindFirstChildOfClass("Backpack")
			local t = bp and bp:FindFirstChild(s.name)
			if t then
				hum:EquipTool(t)
			end
		end
	else
		ActionEvt:FireServer("Use", s.name)
	end
end
for i, s in ipairs(SLOTS) do
	local b = make("TextButton", { Size = UDim2.new(0, 82, 0, 82), BackgroundColor3 = C_BG, BackgroundTransparency = 0.15, Text = "", AutoButtonColor = false, LayoutOrder = i }, hotbar)
	corner(b, 10)
	local st = make("UIStroke", { Color = C_LINE, Transparency = 0.4, Thickness = 1.5 }, b)
	label(b, { Size = UDim2.new(1, 0, 0, 52), Position = UDim2.new(0, 0, 0, 14), Text = s.icon, TextSize = 38, TextXAlignment = Enum.TextXAlignment.Center })
	local num = make("TextLabel", { Position = UDim2.new(0, 4, 0, 4), Size = UDim2.new(0, 20, 0, 20), BackgroundColor3 = Color3.fromRGB(30, 90, 140), Text = tostring(i), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.new(1, 1, 1) }, b)
	corner(num, 5)
	local cnt = label(b, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -5, 1, -3), Size = UDim2.new(0, 40, 0, 18), Text = "", TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right })
	b.Activated:Connect(function()
		useSlot(i)
	end)
	slotUI[i] = { b = b, stroke = st, cnt = cnt }
end

------------------------------------------------------------------ PANEL (Inventory/Crafting/Map/Settings)
local panels = {}
local openName
local function makePanel(key, title, w, h)
	local p = card(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, w, 0, h), Visible = false, ZIndex = 10, BackgroundTransparency = 0.08 })
	label(p, { Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(1, -70, 0, 30), Text = title, TextSize = 22, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11 })
	local x = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.new(0, 34, 0, 34), BackgroundColor3 = Color3.fromRGB(190, 70, 60), Text = "X", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), ZIndex = 11 }, p)
	corner(x, 8)
	panels[key] = p
	x.Activated:Connect(function()
		p.Visible = false
		openName = nil
	end)
	return p
end
local function togglePanel(key)
	local was = openName == key
	for _, p in pairs(panels) do
		p.Visible = false
	end
	openName = nil
	if not was and panels[key] then
		panels[key].Visible = true
		openName = key
	end
end

local function lsVal(n)
	local ls = player:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(n)
	return v and v.Value or 0
end

-- INVENTORY
local invPanel = makePanel("inv", "Inventory", 460, 400)
local invList = make("ScrollingFrame", { Position = UDim2.new(0, 14, 0, 54), Size = UDim2.new(1, -28, 1, -68), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 11 }, invPanel)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, invList)
local ITEMS = {
	{ "Kayu", "Kayu", "🪵" },
	{ "Batu", "Batu", "🪨" },
	{ "Daging", "Daging Mentah", "🥩" },
	{ "Matang", "Daging Matang", "🍖", true },
	{ "Kristal", "Kristal", "💎" },
	{ "Scrap", "Scrap", "🔩" },
	{ "Perban", "Perban", "🩹", true },
	{ "Hangat", "Kantong Hangat", "♨️", true },
}
local invCounts = {}
for i, it in ipairs(ITEMS) do
	local row = make("Frame", { Size = UDim2.new(1, -8, 0, 40), BackgroundColor3 = Color3.fromRGB(22, 38, 64), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 11 }, invList)
	corner(row, 8)
	label(row, { Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(0, 34, 1, 0), Text = it[3], TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12 })
	label(row, { Position = UDim2.new(0, 48, 0, 0), Size = UDim2.new(0, 170, 1, 0), Text = it[2], TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 })
	invCounts[it[1]] = label(row, { Position = UDim2.new(0, 222, 0, 0), Size = UDim2.new(0, 60, 1, 0), Text = "0", TextSize = 16, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 12 })
	if it[4] then
		local u = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0, 70, 0, 28), BackgroundColor3 = Color3.fromRGB(50, 160, 80), Text = "Pakai", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), ZIndex = 12 }, row)
		corner(u, 6)
		u.Activated:Connect(function()
			ActionEvt:FireServer("Use", it[1])
		end)
	end
end

-- CRAFTING
local craftPanel = makePanel("craft", "Crafting", 460, 260)
local RECIPES = {
	{ "Perban", "Perban", "🩹", "2 Kayu + 1 Scrap", "Memulihkan 30 HP" },
	{ "Hangat", "Kantong Hangat", "♨️", "2 Kayu + 1 Kristal", "Menambah 40 suhu tubuh" },
}
for i, r in ipairs(RECIPES) do
	local row = make("Frame", { Position = UDim2.new(0, 14, 0, 54 + (i - 1) * 84), Size = UDim2.new(1, -28, 0, 76), BackgroundColor3 = Color3.fromRGB(22, 38, 64), BorderSizePixel = 0, ZIndex = 11 }, craftPanel)
	corner(row, 8)
	label(row, { Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(0, 46, 1, 0), Text = r[3], TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12 })
	label(row, { Position = UDim2.new(0, 62, 0, 8), Size = UDim2.new(0, 230, 0, 22), Text = r[2], TextSize = 17, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 })
	label(row, { Position = UDim2.new(0, 62, 0, 32), Size = UDim2.new(0, 230, 0, 18), Text = "Bahan: " .. r[4], TextSize = 13, TextColor3 = Color3.fromRGB(170, 205, 240), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 })
	label(row, { Position = UDim2.new(0, 62, 0, 50), Size = UDim2.new(0, 230, 0, 18), Text = r[5], TextSize = 13, TextColor3 = Color3.fromRGB(170, 205, 240), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 })
	local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0, 80, 0, 34), BackgroundColor3 = Color3.fromRGB(50, 160, 80), Text = "Buat", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), ZIndex = 12 }, row)
	corner(b, 8)
	b.Activated:Connect(function()
		ActionEvt:FireServer("Craft", r[1])
	end)
end

-- MAP BESAR
local mapPanel = makePanel("map", "Peta", 420, 440)
local mapArea = make("Frame", { Position = UDim2.new(0, 30, 0, 54), Size = UDim2.new(0, 360, 0, 360), BackgroundColor3 = Color3.fromRGB(205, 225, 245), BorderSizePixel = 0, ZIndex = 11 }, mapPanel)
corner(mapArea, 10)
local bigDots
local bigArrow = label(mapArea, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 24, 0, 24), Text = "▲", TextSize = 22, TextColor3 = Color3.fromRGB(20, 40, 80), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })

-- SETTINGS
local setPanel = makePanel("set", "Pengaturan", 460, 300)
local snowOn = true
local snowBtn = make("TextButton", { Position = UDim2.new(0, 16, 0, 54), Size = UDim2.new(0, 200, 0, 38), BackgroundColor3 = Color3.fromRGB(50, 160, 80), Text = "Efek salju: ON", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), ZIndex = 11 }, setPanel)
corner(snowBtn, 8)
label(setPanel, {
	Position = UDim2.new(0, 16, 0, 104),
	Size = UDim2.new(1, -32, 0, 180),
	Text = "Kontrol PC: WASD gerak, Shift lari, Spasi lompat\n1-5 hotbar, E / F interaksi\nB tas, C crafting, M peta, V bangun, P pengaturan\nMobile: ketuk slot hotbar & tombol menu kiri",
	TextSize = 15,
	TextWrapped = true,
	TextTruncate = Enum.TextTruncate.None,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	LineHeight = 1.3,
	ZIndex = 11,
})

------------------------------------------------------------------ MENU KIRI
local building = false
local setBuilding

local function menuButton(y, icon, text, key, fn)
	local b = make("TextButton", { Position = UDim2.new(0, 14, 0, y), Size = UDim2.new(0, 178, 0, 44), BackgroundColor3 = C_BG, BackgroundTransparency = 0.2, Text = "", AutoButtonColor = true }, root)
	corner(b, 10)
	make("UIStroke", { Color = C_LINE, Transparency = 0.35, Thickness = 1.5 }, b)
	label(b, { Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(0, 32, 1, 0), Text = icon, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center })
	label(b, { Position = UDim2.new(0, 46, 0, 0), Size = UDim2.new(0, 90, 1, 0), Text = text, TextSize = 16, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left })
	label(b, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0, 34, 0, 18), Text = "[" .. key .. "]", TextSize = 12, TextColor3 = Color3.fromRGB(130, 175, 215), TextXAlignment = Enum.TextXAlignment.Right })
	b.Activated:Connect(fn)
	return b
end
menuButton(306, "🎒", "Inventory", "B", function()
	togglePanel("inv")
end)
menuButton(356, "⚒️", "Crafting", "C", function()
	togglePanel("craft")
end)
menuButton(406, "📍", "Map", "M", function()
	togglePanel("map")
end)
menuButton(456, "⚙️", "Settings", "P", function()
	togglePanel("set")
end)
menuButton(506, "🔨", "Bangun", "V", function()
	setBuilding(not building)
end)

------------------------------------------------------------------ SALJU
local snowPart = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = V3(80, 1, 80) }, Workspace)
local snow = make("ParticleEmitter", {
	Color = ColorSequence.new(Color3.new(1, 1, 1)),
	Size = NumberSequence.new(0.28),
	Transparency = NumberSequence.new(0.1),
	Lifetime = NumberRange.new(5, 7),
	Speed = NumberRange.new(10, 16),
	EmissionDirection = Enum.NormalId.Bottom,
	SpreadAngle = Vector2.new(15, 15),
	Rate = 170,
	Acceleration = V3(4, 0, 2),
	LightInfluence = 0.8,
}, snowPart)
snowBtn.Activated:Connect(function()
	snowOn = not snowOn
	snow.Enabled = snowOn
	snowBtn.Text = "Efek salju: " .. (snowOn and "ON" or "OFF")
	snowBtn.BackgroundColor3 = snowOn and Color3.fromRGB(50, 160, 80) or Color3.fromRGB(110, 70, 70)
end)

------------------------------------------------------------------ FREE BUILD
local PIECES = {
	{ name = "Lantai", size = V3(8, 1, 8), h = 1, cost = 4 },
	{ name = "Dinding", size = V3(8, 8, 1), h = 8, cost = 3 },
	{ name = "Pintu", size = V3(4, 7, 0.7), h = 7, cost = 2 },
	{ name = "Atap", size = V3(8, 3, 8), h = 3, cost = 4, wedge = true },
	{ name = "Tiang", size = V3(8, 1.2, 1.2), h = 8, cost = 2, cyl = true },
	{ name = "Pagar", size = V3(6, 4, 0.6), h = 4, cost = 2 },
}
local selected = PIECES[1]
local yaw = 0
local ghost
local ghostBase = CFrame.new()

local function buildGhost()
	if ghost then
		ghost:Destroy()
	end
	ghost = Instance.new(selected.wedge and "WedgePart" or "Part")
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.Size = selected.size
	ghost.Material = Enum.Material.ForceField
	ghost.Color = Color3.fromRGB(80, 255, 140)
	ghost.Transparency = 0.35
	if selected.cyl then
		ghost.Shape = Enum.PartType.Cylinder
	end
	ghost.Parent = Workspace
end

local rp = RaycastParams.new()
rp.RespectCanCollide = true
rp.FilterType = Enum.RaycastFilterType.Exclude
local OFFS = { Vector2.new(0, 0), Vector2.new(1.5, 1.5), Vector2.new(-1.5, 1.5), Vector2.new(1.5, -1.5), Vector2.new(-1.5, -1.5) }

local function updateGhost()
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	if not rootPart or not ghost then
		return
	end
	local look = rootPart.CFrame.LookVector
	local flat = V3(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	local p = rootPart.Position + flat.Unit * 12
	local sx, sz = math.round(p.X / 4) * 4, math.round(p.Z / 4) * 4
	rp.FilterDescendantsInstances = { ghost, char }
	local topY = -1e9
	for _, o in ipairs(OFFS) do
		local r = Workspace:Raycast(V3(sx + o.X, rootPart.Position.Y + 30, sz + o.Y), V3(0, -80, 0), rp)
		if r and r.Position.Y > topY then
			topY = r.Position.Y
		end
	end
	if topY < -1e8 then
		topY = rootPart.Position.Y - 3
	end
	ghostBase = CFrame.new(sx, topY + selected.h / 2, sz) * CFrame.Angles(0, yaw, 0)
	ghost.CFrame = selected.cyl and (ghostBase * CFrame.Angles(0, 0, math.pi / 2)) or ghostBase
end

-- panel bangun (di atas hotbar)
local bPanel = card(root, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -112), Size = UDim2.new(0, 6 * 78 + 5 * 6 + 16, 0, 72), Visible = false })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center }, bPanel)
local pieceBtns = {}
for _, pc in ipairs(PIECES) do
	local b = make("TextButton", { Size = UDim2.new(0, 78, 0, 58), BackgroundColor3 = Color3.fromRGB(46, 60, 88), Text = "", AutoButtonColor = false }, bPanel)
	corner(b, 8)
	label(b, { Position = UDim2.new(0, 0, 0, 8), Size = UDim2.new(1, 0, 0, 22), Text = pc.name, TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center })
	label(b, { Position = UDim2.new(0, 0, 0, 32), Size = UDim2.new(1, 0, 0, 18), Text = pc.cost .. " kayu", TextSize = 12, TextColor3 = Color3.fromRGB(170, 205, 240), TextXAlignment = Enum.TextXAlignment.Center })
	pieceBtns[pc.name] = b
	b.Activated:Connect(function()
		selected = pc
		buildGhost()
		for n, bb in pairs(pieceBtns) do
			bb.BackgroundColor3 = (n == selected.name) and Color3.fromRGB(60, 160, 90) or Color3.fromRGB(46, 60, 88)
		end
	end)
end

local acts = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -192), Size = UDim2.new(0, 340, 0, 42), BackgroundTransparency = 1, Visible = false }, root)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, acts)
local function aBtn(text, color)
	local b = make("TextButton", { Size = UDim2.new(0, 104, 0, 40), BackgroundColor3 = color, Text = text, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1) }, acts)
	corner(b, 8)
	return b
end
local rotBtn = aBtn("Putar [R]", Color3.fromRGB(180, 130, 40))
local placeBtn = aBtn("Pasang", Color3.fromRGB(50, 160, 80))
local delBtn = aBtn("Hapus [X]", Color3.fromRGB(190, 70, 60))

local function place()
	if building and ghost then
		BuildEvt:FireServer("Place", selected.name, ghostBase)
	end
end
local function rotate()
	yaw = (yaw + math.pi / 2) % (math.pi * 2)
end
local function remove()
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return
	end
	rp.FilterDescendantsInstances = { ghost, char }
	local r = Workspace:Raycast(rootPart.Position, rootPart.CFrame.LookVector * 14, rp)
	if r and r.Instance and r.Instance.Parent and r.Instance.Parent.Name == "BangunanPemain" then
		BuildEvt:FireServer("Remove", r.Instance)
	else
		showToast("Hadapkan karakter ke bangunan milikmu, lalu tekan Hapus.")
	end
end
rotBtn.Activated:Connect(rotate)
placeBtn.Activated:Connect(place)
delBtn.Activated:Connect(remove)

setBuilding = function(on)
	building = on
	bPanel.Visible = on
	acts.Visible = on
	if on then
		buildGhost()
		for n, bb in pairs(pieceBtns) do
			bb.BackgroundColor3 = (n == selected.name) and Color3.fromRGB(60, 160, 90) or Color3.fromRGB(46, 60, 88)
		end
		showToast("Mode Bangun: berjalan ke posisi, pilih bagian, lalu Pasang.")
	elseif ghost then
		ghost:Destroy()
		ghost = nil
	end
end

------------------------------------------------------------------ INPUT
local KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5 }
UIS.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local k = input.KeyCode
	if KEYS[k] then
		useSlot(KEYS[k])
	elseif k == Enum.KeyCode.B then
		togglePanel("inv")
	elseif k == Enum.KeyCode.C then
		togglePanel("craft")
	elseif k == Enum.KeyCode.M then
		togglePanel("map")
	elseif k == Enum.KeyCode.P then
		togglePanel("set")
	elseif k == Enum.KeyCode.V then
		setBuilding(not building)
	elseif building and k == Enum.KeyCode.R then
		rotate()
	elseif building and k == Enum.KeyCode.X then
		remove()
	elseif building and input.UserInputType == Enum.UserInputType.MouseButton1 then
		place()
	end
end)

player.CharacterAdded:Connect(function()
	if building then
		setBuilding(false)
	end
end)

------------------------------------------------------------------ UPDATE PER FRAME
RunService.RenderStepped:Connect(function()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local look = cam.CFrame.LookVector
	local heading = math.deg(math.atan2(look.X, -look.Z)) % 360

	-- kompas
	for _, d in ipairs(dirLabels) do
		local diff = ((d.deg - heading + 540) % 360) - 180
		if math.abs(diff) <= 85 then
			d.l.Visible = true
			d.l.Position = UDim2.new(0.5 + diff / 190, 0, 0.62, 0)
			d.l.TextTransparency = math.clamp(math.abs(diff) / 85, 0, 1) * 0.85
		else
			d.l.Visible = false
		end
	end

	-- salju
	snowPart.Position = cam.CFrame.Position + V3(0, 28, 0)
	local b = WeatherVal.Value == "Blizzard"
	snow.Rate = b and 700 or 170
	snow.Acceleration = b and V3(26, -2, 12) or V3(4, 0, 2)

	-- minimap & peta
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	if rootPart and markerList.ready then
		if not miniDots then
			miniDots = makeDots(mini, false)
			bigDots = makeDots(mapArea, true)
		end
		local pp = rootPart.Position
		local f = 80 / 150
		for _, d in ipairs(miniDots) do
			local px, py = (d.m.pos.X - pp.X) * f, (d.m.pos.Z - pp.Z) * f
			local len = math.sqrt(px * px + py * py)
			if len > 78 then
				px, py = px / len * 78, py / len * 78
				d.dot.BackgroundTransparency = 0.5
			else
				d.dot.BackgroundTransparency = 0
			end
			d.dot.Position = UDim2.new(0, 95 + px, 0, 95 + py)
		end
		miniArrow.Rotation = heading
		if mapPanel.Visible then
			for _, d in ipairs(bigDots) do
				local x, y = 180 + d.m.pos.X * 0.6, 180 + d.m.pos.Z * 0.6
				d.dot.Position = UDim2.new(0, x, 0, y)
				d.lb.Position = UDim2.new(0, x + 10, 0, y)
			end
			bigArrow.Position = UDim2.new(0, 180 + pp.X * 0.6, 0, 180 + pp.Z * 0.6)
			bigArrow.Rotation = heading
		end
	end
end)

------------------------------------------------------------------ UPDATE HUD (4x per detik)
local WEATHER_TEXT = { Clear = "Cerah", Warning = "Badai segera datang!", Blizzard = "BADAI SALJU" }
task.spawn(function()
	while true do
		task.wait(0.25)
		rescale()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			local hp = math.max(0, hum.Health)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / hum.MaxHealth, 0, 1), 1)
			hpVal.Text = math.floor(hp) .. " / " .. math.floor(hum.MaxHealth)
		end
		local hg = player:GetAttribute("Hunger") or 100
		hgFill.Size = UDim2.fromScale(math.clamp(hg / 100, 0, 1), 1)
		hgVal.Text = math.floor(hg) .. " / 100"

		local t = player:GetAttribute("Temp") or 100
		tpFill.Size = UDim2.fromScale(math.clamp(t / 100, 0, 1), 1)
		tpFill.BackgroundColor3 = t > 60 and Color3.fromRGB(50, 190, 240) or (t > 30 and Color3.fromRGB(235, 190, 70) or Color3.fromRGB(230, 80, 70))
		tpVal.Text = math.floor(-30 + t * 0.35) .. "°C"
		cold.BackgroundTransparency = t < 35 and (0.55 + (t / 35) * 0.45) or 1

		local c = Lighting.ClockTime
		local h = math.floor(c)
		local m = math.floor((c - h) * 60)
		local icon = (c >= 6 and c < 18) and "☀" or "☾"
		chipText.Text = string.format("Hari %d  %s %02d:%02d  -  %s", DayVal.Value, icon, h, m, WEATHER_TEXT[WeatherVal.Value] or "")
		chipText.TextColor3 = WeatherVal.Value == "Clear" and C_TEXT or Color3.fromRGB(255, 200, 120)

		local qt = player:GetAttribute("QuestText")
		if qt then
			questText.Text = qt
			local goal = player:GetAttribute("QuestGoal") or 0
			questProg.Text = goal > 0 and ((player:GetAttribute("QuestProg") or 0) .. " / " .. goal) or ""
		end

		-- hotbar
		local equipped = char and char:FindFirstChildOfClass("Tool")
		for i, s in ipairs(SLOTS) do
			local u = slotUI[i]
			local on = s.kind == "tool" and equipped ~= nil and equipped.Name == s.name
			u.stroke.Color = on and Color3.fromRGB(120, 230, 255) or C_LINE
			u.stroke.Thickness = on and 3 or 1.5
			u.stroke.Transparency = on and 0 or 0.4
			if s.kind == "item" then
				u.cnt.Text = "x" .. lsVal(s.name)
			end
		end
		if invPanel.Visible then
			for key, l in pairs(invCounts) do
				l.Text = tostring(lsVal(key))
			end
		end
	end
end)

task.delay(2, function()
	showToast("Pilih Kapak (1), lalu tekan E berkali-kali di pohon. Jaga api unggun tetap menyala!")
end)
