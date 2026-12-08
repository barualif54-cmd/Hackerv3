--[[
	FROSTBOUND: THE LAST CAMP — GameSystems
	Letakkan sebagai SCRIPT biasa di ServerScriptService (di samping MapGenerator).
	Isi: sumber daya (tebang pohon / tambang batu), suhu tubuh, api unggun (hangat + masak),
	siang-malam 24 menit, badai salju dengan peringatan, serigala AI (telegraph 1.2 dtk),
	peti loot, alat (Kapak/Beliung/Tombak), dan sistem Free Build.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

while not Workspace:GetAttribute("MapReady") do
	task.wait(0.5)
end
local Map = Workspace:WaitForChild("FrostboundMap")
local Markers = Map:WaitForChild("Markers")
local V3 = Vector3.new

------------------------------------------------------------------ NETWORK
local Net = Instance.new("Folder")
Net.Name = "Frostbound"
Net.Parent = RS
local Notify = Instance.new("RemoteEvent")
Notify.Name = "Notify"
Notify.Parent = Net
local BuildEvt = Instance.new("RemoteEvent")
BuildEvt.Name = "Build"
BuildEvt.Parent = Net
local ActionEvt = Instance.new("RemoteEvent")
ActionEvt.Name = "Action"
ActionEvt.Parent = Net
local WeatherVal = Instance.new("StringValue")
WeatherVal.Name = "Weather"
WeatherVal.Value = "Clear"
WeatherVal.Parent = Net
local DayVal = Instance.new("IntValue")
DayVal.Name = "Day"
DayVal.Value = 1
DayVal.Parent = Net

local CAMP_POS = Markers:WaitForChild("Camp").Position

------------------------------------------------------------------ STATISTIK PEMAIN
local STATS = { "Kayu", "Batu", "Daging", "Matang", "Kristal", "Scrap", "Perban", "Hangat" }

local questEvent -- didefinisikan di bawah

local function add(plr, name, n, noQuest)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(name)
	if v then
		v.Value = math.max(0, v.Value + n)
	end
	if n > 0 and not noQuest and questEvent then
		questEvent(plr, name, n)
	end
end
local function get(plr, name)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(name)
	return v and v.Value or 0
end
local function say(plr, text)
	Notify:FireClient(plr, text)
end
local function broadcast(text)
	Notify:FireAllClients(text)
end

------------------------------------------------------------------ MISI
local QUESTS = {
	{ text = "Kumpulkan 5 Kayu", kind = "Kayu", goal = 5, reward = { Scrap = 1 } },
	{ text = "Beri kayu ke api unggun", kind = "Bakar", goal = 1, reward = { Batu = 2 } },
	{ text = "Kumpulkan 5 Batu", kind = "Batu", goal = 5, reward = { Kayu = 3 } },
	{ text = "Buru 1 serigala", kind = "Serigala", goal = 1, reward = { Perban = 1 } },
	{ text = "Masak 1 daging di api", kind = "Masak", goal = 1, reward = { Kayu = 3 } },
	{ text = "Buka peti helikopter", kind = "PetiHeli", goal = 1, reward = { Scrap = 2 } },
	{ text = "Bangun 3 bagian bangunan", kind = "Bangun", goal = 3, reward = { Perban = 1 } },
	{ text = "Buka peti Gua Kristal", kind = "PetiGua", goal = 1, reward = { Hangat = 1 } },
}

local function setQuest(plr, idx)
	local q = QUESTS[idx]
	plr:SetAttribute("QuestIdx", idx)
	plr:SetAttribute("QuestProg", 0)
	plr:SetAttribute("QuestText", q and q.text or "Semua misi selesai! Bertahanlah.")
	plr:SetAttribute("QuestGoal", q and q.goal or 0)
end

questEvent = function(plr, kind, n)
	local idx = plr:GetAttribute("QuestIdx")
	local q = idx and QUESTS[idx]
	if not q or q.kind ~= kind then
		return
	end
	local prog = (plr:GetAttribute("QuestProg") or 0) + n
	if prog >= q.goal then
		for item, amt in pairs(q.reward) do
			add(plr, item, amt, true)
		end
		say(plr, "Misi selesai: " .. q.text)
		setQuest(plr, idx + 1)
	else
		plr:SetAttribute("QuestProg", prog)
	end
end

------------------------------------------------------------------ ALAT
local function wpart(parent, name, size, color, mat)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.Wood
	p.CanCollide = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local TOOL_DEFS = {
	Kapak = { dmg = 16, range = 8 },
	Beliung = { dmg = 10, range = 8 },
	Tombak = { dmg = 24, range = 10 },
}

local gripBase = setmetatable({}, { __mode = "k" })
local function swingTool(tool)
	local base = gripBase[tool] or tool.Grip
	gripBase[tool] = base
	task.spawn(function()
		tool.Grip = base * CFrame.Angles(math.rad(-110), 0, 0) -- angkat
		task.wait(0.14)
		tool.Grip = base * CFrame.Angles(math.rad(35), 0, 0) -- tebas
		task.wait(0.1)
		tool.Grip = base
	end)
end

local function buildTool(kind)
	local def = TOOL_DEFS[kind]
	local tool = Instance.new("Tool")
	tool.Name = kind
	tool.ToolTip = kind
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local metal = Color3.fromRGB(165, 170, 178)
	local wood = Color3.fromRGB(120, 84, 52)
	local handle
	if kind == "Tombak" then
		handle = wpart(tool, "Handle", V3(0.3, 5.2, 0.3), wood)
		local tip = wpart(tool, "Tip", V3(0.6, 1.4, 0.6), metal, Enum.Material.Metal)
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Pyramid
		m.Parent = tip
		tip.CFrame = handle.CFrame * CFrame.new(0, 3.2, 0)
		weld(handle, tip)
	elseif kind == "Beliung" then
		handle = wpart(tool, "Handle", V3(0.4, 3.4, 0.4), wood)
		local head = wpart(tool, "Head", V3(0.35, 0.4, 3.4), metal, Enum.Material.Metal)
		head.CFrame = handle.CFrame * CFrame.new(0, 1.6, 0)
		weld(handle, head)
		for _, s in ipairs({ -1, 1 }) do
			local tip = wpart(tool, "Tip", V3(0.3, 0.3, 0.7), metal, Enum.Material.Metal)
			tip.CFrame = handle.CFrame * CFrame.new(0, 1.45, s * 1.9) * CFrame.Angles(s * 0.5, 0, 0)
			weld(handle, tip)
		end
	else
		handle = wpart(tool, "Handle", V3(0.4, 3.4, 0.4), wood)
		local head = wpart(tool, "Head", V3(0.3, 1.3, 1.5), metal, Enum.Material.Metal)
		head.CFrame = handle.CFrame * CFrame.new(0, 1.2, -0.65)
		weld(handle, head)
	end

	local cooldown = 0
	tool.Activated:Connect(function()
		local char = tool.Parent
		if not char or not char:IsA("Model") then
			return
		end
		if os.clock() < cooldown then
			return
		end
		cooldown = os.clock() + 0.6
		local plr = Players:GetPlayerFromCharacter(char)
		local root = char:FindFirstChild("HumanoidRootPart")
		if not plr or not root then
			return
		end
		swingTool(tool)
		local wolves = Workspace:FindFirstChild("Wolves")
		if not wolves then
			return
		end
		for _, w in ipairs(wolves:GetChildren()) do
			local wr = w:FindFirstChild("HumanoidRootPart")
			local wh = w:FindFirstChildOfClass("Humanoid")
			if wr and wh and wh.Health > 0 then
				local off = wr.Position - root.Position
				if off.Magnitude <= def.range and off.Unit:Dot(root.CFrame.LookVector) > 0.2 then
					w:SetAttribute("LastHit", plr.UserId)
					wh:TakeDamage(def.dmg)
				end
			end
		end
	end)
	return tool
end

local function giveTools(plr)
	local bp = plr:WaitForChild("Backpack", 5)
	if not bp then
		return
	end
	for _, k in ipairs({ "Kapak", "Beliung", "Tombak" }) do
		if not bp:FindFirstChild(k) and not (plr.Character and plr.Character:FindFirstChild(k)) then
			buildTool(k).Parent = bp
		end
	end
end

local function holding(plr, name)
	local c = plr.Character
	local t = c and c:FindFirstChildOfClass("Tool")
	return t ~= nil and t.Name == name
end

------------------------------------------------------------------ PEMAIN
local function setupCharacter(plr, char)
	plr:SetAttribute("Temp", 100)
	plr:SetAttribute("Hunger", 100)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then
		hum.Died:Connect(function()
			plr:SetAttribute("Temp", 100)
			plr:SetAttribute("Hunger", 100)
		end)
	end
	giveTools(plr)
end

local function setupPlayer(plr)
	if plr:FindFirstChild("leaderstats") then
		return
	end
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	for _, n in ipairs(STATS) do
		local v = Instance.new("IntValue")
		v.Name = n
		v.Value = 0
		v.Parent = ls
	end
	ls.Parent = plr
	plr:SetAttribute("Temp", 100)
	plr:SetAttribute("Hunger", 100)
	plr:SetAttribute("Pieces", 0)
	setQuest(plr, 1)
	plr.CharacterAdded:Connect(function(c)
		setupCharacter(plr, c)
	end)
	if plr.Character then
		task.spawn(setupCharacter, plr, plr.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	setupPlayer(p)
end

------------------------------------------------------------------ PROMPT HELPER
local function prompt(parent, action, object, hold, key, dist)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object
	pp.HoldDuration = hold or 1
	pp.KeyboardKeyCode = key or Enum.KeyCode.E
	pp.MaxActivationDistance = dist or 9
	pp.RequiresLineOfSight = false
	pp.Parent = parent
	return pp
end

------------------------------------------------------------------ POHON
local function puff(pos, color, count, speed)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = V3(1, 1, 1)
	p.Position = pos
	p.Parent = Workspace
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(0.35)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = V3(0, -35, 0)
	e.Parent = p
	e:Emit(count)
	task.delay(1.6, function()
		p:Destroy()
	end)
end

-- putar model pohon di sekitar pangkalnya (animasi goyang / tumbang)
local function rotateTree(model, basePos, axis, startCF, from, to, time, style, dir)
	local nv = Instance.new("NumberValue")
	nv.Value = from
	nv.Changed:Connect(function(a)
		if model.Parent then
			model:PivotTo(CFrame.new(basePos) * CFrame.fromAxisAngle(axis, a) * CFrame.new(-basePos) * startCF)
		end
	end)
	local tw = TweenService:Create(nv, TweenInfo.new(time, style, dir), { Value = to })
	tw:Play()
	tw.Completed:Wait()
	nv:Destroy()
end

local function chopTree(plr, model, pp)
	if model:GetAttribute("Chopped") then
		return
	end
	if not holding(plr, "Kapak") then
		say(plr, "Pegang Kapak dulu (tekan angka 1)!")
		return
	end
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local trunk = model:FindFirstChild("Trunk")
	local tool = char and char:FindFirstChildOfClass("Tool")
	if not root or not trunk or not tool then
		return
	end
	local basePos = model:GetAttribute("Base") or trunk.Position
	pp.Enabled = false -- jeda antar tebasan

	-- hadap pohon + ayun kapak
	root.CFrame = CFrame.lookAt(root.Position, V3(basePos.X, root.Position.Y, basePos.Z))
	swingTool(tool)

	task.delay(0.24, function()
		if model:GetAttribute("Chopped") or not model.Parent then
			return
		end
		local hits = (model:GetAttribute("Hits") or 5) - 1
		model:SetAttribute("Hits", hits)
		add(plr, "Kayu", 1)
		local away = (basePos - root.Position) * V3(1, 0, 1)
		away = away.Magnitude > 0.1 and away.Unit or V3(1, 0, 0)
		puff(basePos + V3(0, 3.2, 0) - away * 0.8, Color3.fromRGB(150, 105, 70), 14, 14)
		local startCF = model:GetPivot()

		if hits > 0 then
			say(plr, "+1 Kayu")
			pp.ObjectText = "Pohon (sisa " .. hits .. " tebasan)"
			task.spawn(function()
				local ax = V3(away.Z, 0, -away.X) -- goyang searah tebasan
				rotateTree(model, basePos, ax, startCF, 0, 0.05, 0.07, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
				rotateTree(model, basePos, ax, startCF, 0.05, -0.04, 0.16, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
				rotateTree(model, basePos, ax, startCF, -0.04, 0, 0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			end)
			task.delay(0.45, function()
				if model.Parent and not model:GetAttribute("Chopped") then
					pp.Enabled = true
				end
			end)
			return
		end

		-- tebasan terakhir: pohon tumbang
		model:SetAttribute("Chopped", true)
		add(plr, "Kayu", 2)
		say(plr, "Pohon tumbang! +3 Kayu")
		local stump = Instance.new("Part")
		stump.Name = "Tunggul"
		stump.Shape = Enum.PartType.Cylinder
		stump.Size = V3(1.5, 2.1, 2.1)
		stump.CFrame = CFrame.new(basePos + V3(0, 0.6, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		stump.Color = Color3.fromRGB(96, 66, 44)
		stump.Material = Enum.Material.Wood
		stump.Anchored = true
		stump.Parent = model.Parent
		local snowCap = stump:Clone()
		snowCap.Name = "SaljuTunggul"
		snowCap.Size = V3(0.2, 1.9, 1.9)
		snowCap.CFrame = CFrame.new(basePos + V3(0, 1.4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		snowCap.Color = Color3.fromRGB(246, 250, 255)
		snowCap.Material = Enum.Material.Snow
		snowCap.Parent = stump.Parent

		task.spawn(function()
			local axis = V3(0, 1, 0):Cross(away)
			-- berderit miring pelan, lalu jatuh, memantul sedikit
			rotateTree(model, basePos, axis, startCF, 0, 0.2, 0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			rotateTree(model, basePos, axis, startCF, 0.2, 1.5, 0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			puff(model:GetPivot().Position, Color3.fromRGB(245, 250, 255), 40, 22)
			rotateTree(model, basePos, axis, startCF, 1.5, 1.4, 0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			task.wait(2.2)
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CanCollide = false
					TweenService:Create(d, TweenInfo.new(1), { Transparency = 1 }):Play()
				end
			end
			task.wait(1.1)
			model:Destroy()
		end)
	end)
end

local function setupTree(model)
	local trunk = model:FindFirstChild("Trunk")
	if not trunk or trunk:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	model.PrimaryPart = trunk
	local need = model:GetAttribute("Need") or 5
	model:SetAttribute("Hits", need)
	local pp = prompt(trunk, "Tebang", "Pohon (" .. need .. " tebasan)", 0, Enum.KeyCode.E, 8)
	pp.Triggered:Connect(function(plr)
		chopTree(plr, model, pp)
	end)
end

------------------------------------------------------------------ BATU
local function setupRock(model)
	local main = model:FindFirstChild("RockMain")
	if not main then
		return
	end
	local pp = prompt(main, "Tambang", "Batu", 0, Enum.KeyCode.E, 10)
	model:SetAttribute("Hits", 0)
	pp.Triggered:Connect(function(plr)
		if not holding(plr, "Beliung") then
			say(plr, "Pegang Beliung dulu!")
			return
		end
		pp.Enabled = false
		task.delay(0.7, function()
			if model.Parent and (model:GetAttribute("Hits") or 0) < 3 then
				pp.Enabled = true
			end
		end)
		local tool = plr.Character and plr.Character:FindFirstChildOfClass("Tool")
		if tool then
			swingTool(tool)
		end
		puff(main.Position + V3(0, 1.5, 0), Color3.fromRGB(150, 155, 165), 10, 12)
		local n = math.random(2, 4)
		add(plr, "Batu", n)
		say(plr, "+" .. n .. " Batu")
		local hits = model:GetAttribute("Hits") + 1
		model:SetAttribute("Hits", hits)
		if hits >= 3 then
			pp.Enabled = false
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide = false
					TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 }):Play()
				end
			end
			task.delay(1, function()
				model:Destroy()
			end)
		end
	end)
end

------------------------------------------------------------------ API UNGGUN
local function setupCampfire(model)
	local pot = model:FindFirstChild("Pot")
	local fp = model:FindFirstChild("FirePart")
	if not pot or not fp then
		return
	end
	local fire = fp:FindFirstChildOfClass("Fire")
	local light = fp:FindFirstChildOfClass("PointLight")
	local emitters = {}
	for _, e in ipairs(fp:GetChildren()) do
		if e:IsA("ParticleEmitter") then
			table.insert(emitters, e)
		end
	end
	model:SetAttribute("Fuel", 150) -- detik bahan bakar; habis = api padam

	local feed = prompt(pot, "Tambah Kayu", "Api Unggun", 0.5, Enum.KeyCode.E, 10)
	feed.UIOffset = Vector2.new(0, -36)
	feed.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	local cook = prompt(pot, "Masak Daging", "", 2.5, Enum.KeyCode.F, 10)
	cook.UIOffset = Vector2.new(0, 36)
	cook.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow

	local function apply()
		local fuel = model:GetAttribute("Fuel") or 0
		local lit = fuel > 0
		model:SetAttribute("Lit", lit)
		if fire then
			fire.Enabled = lit
			fire.Size = 3 + 4 * math.clamp(fuel / 60, 0, 1)
		end
		if light then
			light.Enabled = lit
		end
		for _, e in ipairs(emitters) do
			e.Enabled = lit
		end
		local sec = math.floor(fuel)
		feed.ObjectText = lit and string.format("Api menyala (%d:%02d)", sec // 60, sec % 60) or "Api padam"
		cook.Enabled = lit
	end
	apply()

	task.spawn(function()
		while model.Parent do
			task.wait(1)
			local fuel = model:GetAttribute("Fuel") or 0
			if fuel > 0 then
				local nf = math.max(0, fuel - (WeatherVal.Value == "Blizzard" and 1.5 or 1))
				model:SetAttribute("Fuel", nf)
				if fuel > 30 and nf <= 30 and nf > 0 then
					broadcast("Api unggun hampir padam - tambahkan kayu!")
				elseif nf <= 0 then
					broadcast("Api unggun padam! Tambahkan kayu untuk menyalakan lagi.")
				end
				apply()
			end
		end
	end)

	feed.Triggered:Connect(function(plr)
		if get(plr, "Kayu") < 1 then
			say(plr, "Kayu habis - tebang pohon dulu!")
			return
		end
		local fuel = model:GetAttribute("Fuel") or 0
		if fuel >= 280 then
			say(plr, "Api sudah penuh.")
			return
		end
		add(plr, "Kayu", -1)
		model:SetAttribute("Fuel", math.min(300, fuel + 90))
		apply()
		questEvent(plr, "Bakar", 1)
		say(plr, "Kayu ditambahkan ke api (-1 Kayu)")
	end)

	cook.Triggered:Connect(function(plr)
		if not model:GetAttribute("Lit") then
			say(plr, "Api padam - tambahkan kayu dulu.")
			return
		end
		if get(plr, "Daging") < 1 then
			say(plr, "Tidak ada daging mentah. Buru serigala dulu!")
			return
		end
		add(plr, "Daging", -1)
		add(plr, "Matang", 1, true)
		questEvent(plr, "Masak", 1)
		say(plr, "Daging matang +1")
	end)
end

-- kedip cahaya api
local flickerSeed = 0
RunService.Heartbeat:Connect(function()
	flickerSeed = os.clock()
	for i, fire in ipairs(CollectionService:GetTagged("Campfire")) do
		local fp = fire:FindFirstChild("FirePart")
		local l = fp and fp:FindFirstChildOfClass("PointLight")
		if l then
			l.Brightness = 2.3 + math.noise(flickerSeed * 4, i * 7.31, 0.5) * 1.2
		end
	end
end)

------------------------------------------------------------------ PETI LOOT
local LOOT = {
	heli = { Scrap = { 3, 6 }, Kayu = { 4, 8 }, Daging = { 1, 2 }, Perban = { 1, 2 } },
	cave = { Kristal = { 2, 4 }, Batu = { 6, 12 }, Scrap = { 2, 4 } },
}

local function setupChest(model)
	local base = model:FindFirstChild("Base")
	local lid = model:FindFirstChild("Lid")
	if not base or not lid then
		return
	end
	local pp = prompt(base, "Buka", "Peti", 1.2, Enum.KeyCode.E, 8)
	local closedCF = lid.CFrame
	pp.Triggered:Connect(function(plr)
		if model:GetAttribute("Opened") then
			return
		end
		model:SetAttribute("Opened", true)
		pp.Enabled = false
		local parts = {}
		for item, range in pairs(LOOT[model:GetAttribute("Loot")] or {}) do
			local n = math.random(range[1], range[2])
			add(plr, item, n)
			table.insert(parts, "+" .. n .. " " .. item)
		end
		say(plr, table.concat(parts, "  "))
		questEvent(plr, model:GetAttribute("Loot") == "heli" and "PetiHeli" or "PetiGua", 1)
		local hinge = closedCF * CFrame.new(0, 0, 1.2).Position
		local open = CFrame.new(hinge) * CFrame.fromAxisAngle(closedCF.RightVector, math.rad(110)) * CFrame.new(-hinge) * closedCF
		TweenService:Create(lid, TweenInfo.new(0.6, Enum.EasingStyle.Back), { CFrame = open }):Play()
		task.delay(300, function() -- isi ulang setelah 5 menit
			TweenService:Create(lid, TweenInfo.new(0.6), { CFrame = closedCF }):Play()
			model:SetAttribute("Opened", false)
			pp.Enabled = true
		end)
	end)
end

------------------------------------------------------------------ PASANG TAG
local function hook(tag, fn)
	for _, o in ipairs(CollectionService:GetTagged(tag)) do
		task.spawn(fn, o)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(fn)
end
hook("Tree", setupTree)
hook("Rock", setupRock)
hook("Campfire", setupCampfire)
hook("LootChest", setupChest)

------------------------------------------------------------------ SIANG - MALAM (24 menit)
local atmos = Lighting:FindFirstChildOfClass("Atmosphere")
local dayColor, nightColor = Color3.fromRGB(199, 215, 235), Color3.fromRGB(70, 85, 130)

local function applyLight(clock)
	local f = math.clamp(math.sin((clock - 6) / 24 * math.pi * 2) * 1.5 + 0.25, 0, 1)
	Lighting.Ambient = Color3.fromRGB(38, 48, 78):Lerp(Color3.fromRGB(120, 135, 165), f)
	Lighting.OutdoorAmbient = Color3.fromRGB(52, 66, 104):Lerp(Color3.fromRGB(150, 165, 195), f)
	Lighting.Brightness = 1.2 + f * 1.6
	if atmos then
		atmos.Color = nightColor:Lerp(dayColor, f)
	end
	return f
end

local lastClock = Lighting.ClockTime
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	local c = (Lighting.ClockTime + dt / 60) % 24 -- 24 jam game = 24 menit nyata
	if lastClock < 6 and c >= 6 then
		DayVal.Value += 1
		broadcast("Fajar menyingsing — Hari " .. DayVal.Value .. " dimulai!")
	end
	lastClock = c
	Lighting.ClockTime = c
	acc += dt
	if acc > 1 then
		acc = 0
		applyLight(c)
	end
end)

local function isNight()
	local c = Lighting.ClockTime
	return c >= 18.5 or c < 5.5
end

------------------------------------------------------------------ CUACA / BADAI
local function setWeather(w)
	WeatherVal.Value = w
	if atmos then
		local d = ({ Clear = 0.32, Warning = 0.4, Blizzard = 0.7 })[w]
		local h = ({ Clear = 1, Warning = 2, Blizzard = 6 })[w]
		TweenService:Create(atmos, TweenInfo.new(8), { Density = d, Haze = h }):Play()
	end
end

task.spawn(function()
	while true do
		task.wait(math.random(150, 260))
		setWeather("Warning")
		broadcast("⚠ Badai salju datang dalam 60 detik! Kembali ke camp / dekati api.")
		task.wait(60)
		setWeather("Blizzard")
		broadcast("Badai salju! Suhu turun cepat — tetap dekat api unggun.")
		task.wait(90)
		setWeather("Clear")
		broadcast("Badai mereda.")
	end
end)

------------------------------------------------------------------ SUHU TUBUH
local function nearLitFire(pos, radius)
	for _, f in ipairs(CollectionService:GetTagged("Campfire")) do
		if f:GetAttribute("Lit") and (f:GetPivot().Position - pos).Magnitude < radius then
			return true
		end
	end
	return false
end

task.spawn(function()
	while true do
		task.wait(1)
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if hum and root and hum.Health > 0 then
				local t = plr:GetAttribute("Temp") or 100
				local warm = nearLitFire(root.Position, 20)
				if warm then
					t += 5
				else
					local drain = isNight() and 0.9 or 0.45
					if WeatherVal.Value == "Blizzard" then
						drain *= 2.2
					end
					if hum:GetState() == Enum.HumanoidStateType.Swimming then
						drain += 2.5
					end
					t -= drain
				end
				t = math.clamp(t, 0, 100)
				plr:SetAttribute("Temp", t)
				plr:SetAttribute("Warm", warm)
				if t <= 0 then
					hum:TakeDamage(3)
				end
				local hg = math.clamp((plr:GetAttribute("Hunger") or 100) - 0.15, 0, 100)
				plr:SetAttribute("Hunger", hg)
				if hg <= 0 then
					hum:TakeDamage(1)
				end
			end
		end
	end
end)

------------------------------------------------------------------ SERIGALA
local Wolves = Instance.new("Folder")
Wolves.Name = "Wolves"
Wolves.Parent = Workspace
local WOLF_COUNT = 5
local DEN = Markers:WaitForChild("WolfDen").Position
local animated = {}

local FUR, FUR_LIGHT = Color3.fromRGB(128, 133, 143), Color3.fromRGB(205, 210, 216)

local function isSafe(pos)
	local flat = V3(pos.X - CAMP_POS.X, 0, pos.Z - CAMP_POS.Z)
	if flat.Magnitude < 32 then
		return true
	end
	return nearLitFire(pos, 16)
end

local function nearestPlayer(pos, maxD)
	local best, bd = nil, maxD
	for _, plr in ipairs(Players:GetPlayers()) do
		local c = plr.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if r and h and h.Health > 0 and not isSafe(r.Position) then
			local d = (r.Position - pos).Magnitude
			if d < bd then
				best, bd = plr, d
			end
		end
	end
	return best, bd
end

local function ellipsoid(model, hrp, name, size, offset, color, mat)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.Fabric
	p.CanCollide = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	p.CFrame = hrp.CFrame * offset
	p.Parent = model
	weld(hrp, p)
	return p
end

local function buildWolf(pos)
	local model = Instance.new("Model")
	model.Name = "Serigala"
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = V3(2, 1.2, 4)
	hrp.Transparency = 1
	hrp.CFrame = CFrame.new(pos)
	hrp.TopSurface = Enum.SurfaceType.Smooth
	hrp.BottomSurface = Enum.SurfaceType.Smooth
	hrp.Parent = model
	model.PrimaryPart = hrp

	ellipsoid(model, hrp, "Body", V3(2, 1.9, 3.6), CFrame.new(0, 0.3, 0.1), FUR)
	ellipsoid(model, hrp, "Chest", V3(1.9, 1.7, 1.8), CFrame.new(0, 0.35, -1), FUR_LIGHT)
	ellipsoid(model, hrp, "Head", V3(1.45, 1.35, 1.6), CFrame.new(0, 0.95, -2.2), FUR)
	ellipsoid(model, hrp, "Snout", V3(0.75, 0.65, 1.2), CFrame.new(0, 0.65, -3.05), FUR_LIGHT)
	ellipsoid(model, hrp, "Nose", V3(0.34, 0.3, 0.34), CFrame.new(0, 0.78, -3.62), Color3.fromRGB(20, 20, 22))
	for _, s in ipairs({ -1, 1 }) do
		ellipsoid(model, hrp, "Ear", V3(0.5, 0.85, 0.4), CFrame.new(s * 0.5, 1.75, -2.0), FUR)
		ellipsoid(model, hrp, "Eye", V3(0.2, 0.2, 0.2), CFrame.new(s * 0.42, 1.1, -2.95), Color3.fromRGB(255, 190, 50), Enum.Material.Neon)
	end
	ellipsoid(model, hrp, "Tail", V3(0.75, 0.7, 2.3), CFrame.new(0, 0.55, 2.7) * CFrame.Angles(math.rad(-25), 0, 0), FUR_LIGHT)

	local legs = {}
	local lenLeg = 1.4
	for idx, def in ipairs({ { -0.7, -1.2 }, { 0.7, -1.2 }, { -0.7, 1.3 }, { 0.7, 1.3 } }) do
		local p = Instance.new("Part")
		p.Name = "Leg"
		p.Size = V3(0.55, lenLeg, 0.55)
		p.Color = Color3.fromRGB(105, 110, 120)
		p.Material = Enum.Material.Fabric
		p.CanCollide = false
		p.Massless = true
		p.Parent = model
		local w = Instance.new("Weld")
		w.Part0 = hrp
		w.Part1 = p
		w.C0 = CFrame.new(def[1], -0.4, def[2])
		w.C1 = CFrame.new(0, lenLeg / 2, 0)
		w.Parent = hrp
		table.insert(legs, { weld = w, x = def[1], z = def[2], phase = (idx == 1 or idx == 4) and 0 or math.pi })
	end

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 45
	hum.Health = 45
	hum.WalkSpeed = 7
	hum.HipHeight = 1.1
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model

	model.Parent = Wolves
	hrp:SetNetworkOwner(nil)
	return model, hum, hrp, legs
end

local function startWolf(spawnPos)
	local model, hum, root, legs = buildWolf(spawnPos)
	local entry = { root = root, legs = legs, t = 0 }
	animated[model] = entry

	hum.Died:Connect(function()
		animated[model] = nil
		local uid = model:GetAttribute("LastHit")
		local killer = uid and Players:GetPlayerByUserId(uid)
		if killer then
			local n = math.random(2, 3)
			add(killer, "Daging", n)
			say(killer, "Serigala tumbang! +" .. n .. " Daging mentah")
			questEvent(killer, "Serigala", 1)
		end
		root.Anchored = true
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") then
				TweenService:Create(p, TweenInfo.new(2), { Transparency = 1 }):Play()
			end
		end
		task.delay(2.5, function()
			model:Destroy()
		end)
		task.delay(75, function() -- respawn
			local r = Workspace:Raycast(DEN + V3(math.random(-30, 30), 80, math.random(-30, 30)), V3(0, -200, 0))
			startWolf((r and r.Position or DEN) + V3(0, 3, 0))
		end)
	end)

	task.spawn(function()
		local state, tState, lungeCd = "patrol", 0, 0
		local target
		local stuck = 0
		while model.Parent and hum.Health > 0 do
			task.wait(0.15)
			local pos = root.Position
			local plr, dist = nearestPlayer(pos, 48)
			local now = os.clock()
			if state == "windup" then
				if now >= tState then
					state, tState = "recover", now + 2.2
					hum.HipHeight = 1.1
					local tc = target and target.Character
					local tr = tc and tc:FindFirstChild("HumanoidRootPart")
					local th = tc and tc:FindFirstChildOfClass("Humanoid")
					if tr and th and th.Health > 0 and (tr.Position - root.Position).Magnitude <= 9 then
						local dir = (tr.Position - root.Position) * V3(1, 0, 1)
						root.AssemblyLinearVelocity = dir.Unit * 34 + V3(0, 14, 0)
						th:TakeDamage(12)
						say(target, "Digigit serigala! (-12 HP)")
					end
				end
			elseif state == "recover" then
				if now >= tState then
					state = "patrol"
				end
			elseif plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
				local tr = plr.Character.HumanoidRootPart
				hum.WalkSpeed = 17
				if dist <= 6.5 and now > lungeCd then
					state, tState, lungeCd = "windup", now + 1.2, now + 4 -- telegraph 1.2 detik
					target = plr
					hum:MoveTo(pos)
					hum.HipHeight = 0.55
					say(plr, "Serigala bersiap menerkam — menghindar!")
				else
					hum:MoveTo(tr.Position)
					local flatSpeed = (root.AssemblyLinearVelocity * V3(1, 0, 1)).Magnitude
					stuck = flatSpeed < 2 and stuck + 1 or 0
					if stuck >= 4 then
						hum.Jump = true
						stuck = 0
					end
				end
			else
				hum.WalkSpeed = 7
				if now >= tState then
					tState = now + math.random(4, 8)
					local ang = math.random() * math.pi * 2
					local r = math.random(5, 30)
					hum:MoveTo(DEN + V3(math.cos(ang) * r, 0, math.sin(ang) * r))
				end
			end
		end
	end)
end

-- animasi kaki
RunService.Heartbeat:Connect(function(dt)
	for _, e in pairs(animated) do
		local v = e.root.AssemblyLinearVelocity
		local speed = math.sqrt(v.X ^ 2 + v.Z ^ 2)
		e.t += dt * (3 + speed * 0.55)
		local amp = math.clamp(speed / 10, 0, 1) * 0.75
		for _, l in ipairs(e.legs) do
			l.weld.C0 = CFrame.new(l.x, -0.4, l.z) * CFrame.Angles(math.sin(e.t + l.phase) * amp, 0, 0)
		end
	end
end)

task.spawn(function()
	for i = 1, WOLF_COUNT do
		local a = (i / WOLF_COUNT) * math.pi * 2
		local p = DEN + V3(math.cos(a) * 18, 80, math.sin(a) * 18)
		local r = Workspace:Raycast(p, V3(0, -200, 0))
		startWolf((r and r.Position or DEN) + V3(0, 3, 0))
		task.wait(0.3)
	end
end)

------------------------------------------------------------------ FREE BUILD
local BuildFolder = Instance.new("Folder")
BuildFolder.Name = "BangunanPemain"
BuildFolder.Parent = Workspace

local PIECES = {
	Lantai = { size = V3(8, 1, 8), cost = 4, color = Color3.fromRGB(140, 100, 64) },
	Dinding = { size = V3(8, 8, 1), cost = 3, color = Color3.fromRGB(150, 108, 70) },
	Pintu = { size = V3(4, 7, 0.7), cost = 2, color = Color3.fromRGB(110, 76, 48), door = true },
	Atap = { size = V3(8, 3, 8), cost = 4, color = Color3.fromRGB(104, 72, 50), wedge = true },
	Tiang = { size = V3(8, 1.2, 1.2), cost = 2, color = Color3.fromRGB(90, 62, 40), cyl = true },
	Pagar = { size = V3(6, 4, 0.6), cost = 2, color = Color3.fromRGB(150, 108, 70) },
}

BuildEvt.OnServerEvent:Connect(function(plr, action, a, b)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	if action == "Place" then
		local def = PIECES[a]
		if not def or typeof(b) ~= "CFrame" then
			return
		end
		local pos = b.Position
		if (pos - root.Position).Magnitude > 45 or math.abs(pos.X) > 285 or math.abs(pos.Z) > 285 then
			return
		end
		if (plr:GetAttribute("Pieces") or 0) >= 400 then
			say(plr, "Batas bangunan tercapai (400).")
			return
		end
		if get(plr, "Kayu") < def.cost then
			say(plr, "Kayu tidak cukup (butuh " .. def.cost .. ")")
			return
		end
		add(plr, "Kayu", -def.cost)
		plr:SetAttribute("Pieces", (plr:GetAttribute("Pieces") or 0) + 1)
		questEvent(plr, "Bangun", 1)
		local _, yaw = b:ToOrientation()
		yaw = math.round(yaw / (math.pi / 2)) * (math.pi / 2)
		local snapped = V3(math.round(pos.X / 2) * 2, pos.Y, math.round(pos.Z / 2) * 2)
		local cf = CFrame.new(snapped) * CFrame.Angles(0, yaw, 0)
		local p
		if def.wedge then
			p = Instance.new("WedgePart")
		else
			p = Instance.new("Part")
		end
		p.Name = a
		p.Size = def.size
		p.Anchored = true
		p.Color = def.color
		p.Material = Enum.Material.WoodPlanks
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if def.cyl then
			p.Shape = Enum.PartType.Cylinder
			p.Material = Enum.Material.Wood
			cf = cf * CFrame.Angles(0, 0, math.pi / 2)
		end
		p.CFrame = cf
		p:SetAttribute("Owner", plr.UserId)
		p:SetAttribute("Cost", def.cost)
		if def.door then
			local pp = prompt(p, "Buka / Tutup", "Pintu", 0.2, Enum.KeyCode.E, 8)
			local open = false
			pp.Triggered:Connect(function()
				open = not open
				p.CanCollide = not open
				p.Transparency = open and 0.75 or 0
			end)
		end
		p.Parent = BuildFolder
	elseif action == "Remove" then
		if typeof(a) ~= "Instance" or a.Parent ~= BuildFolder or a:GetAttribute("Owner") ~= plr.UserId then
			return
		end
		if (a.Position - root.Position).Magnitude > 30 then
			return
		end
		add(plr, "Kayu", math.floor((a:GetAttribute("Cost") or 0) / 2), true)
		plr:SetAttribute("Pieces", math.max(0, (plr:GetAttribute("Pieces") or 1) - 1))
		a:Destroy()
	end
end)

------------------------------------------------------------------ PAKAI ITEM & CRAFTING
local RECIPES = {
	Perban = { Kayu = 2, Scrap = 1 },
	Hangat = { Kayu = 2, Kristal = 1 },
}
local useCd = {}
Players.PlayerRemoving:Connect(function(p)
	useCd[p] = nil
end)

ActionEvt.OnServerEvent:Connect(function(plr, kind, name)
	if typeof(kind) ~= "string" or typeof(name) ~= "string" then
		return
	end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local now = os.clock()
	if (useCd[plr] or 0) > now then
		return
	end
	useCd[plr] = now + 0.6

	if kind == "Use" then
		if get(plr, name) < 1 then
			say(plr, "Item habis.")
			return
		end
		local temp = plr:GetAttribute("Temp") or 100
		local hunger = plr:GetAttribute("Hunger") or 100
		if name == "Perban" then
			if hum.Health >= hum.MaxHealth then
				say(plr, "HP sudah penuh.")
				return
			end
			add(plr, name, -1)
			hum.Health = math.min(hum.MaxHealth, hum.Health + 30)
			say(plr, "Perban dipakai (+30 HP)")
		elseif name == "Matang" then
			if hunger >= 100 and temp >= 100 and hum.Health >= hum.MaxHealth then
				say(plr, "Kamu sudah kenyang.")
				return
			end
			add(plr, name, -1)
			plr:SetAttribute("Hunger", math.min(100, hunger + 30))
			plr:SetAttribute("Temp", math.min(100, temp + 10))
			hum.Health = math.min(hum.MaxHealth, hum.Health + 10)
			say(plr, "Makan daging matang (+30 lapar)")
		elseif name == "Hangat" then
			if temp >= 100 then
				say(plr, "Suhu tubuh sudah penuh.")
				return
			end
			add(plr, name, -1)
			plr:SetAttribute("Temp", math.min(100, temp + 40))
			say(plr, "Kantong hangat dipakai (+40 suhu)")
		end
	elseif kind == "Craft" then
		local r = RECIPES[name]
		if not r then
			return
		end
		for item, amt in pairs(r) do
			if get(plr, item) < amt then
				say(plr, "Bahan kurang.")
				return
			end
		end
		for item, amt in pairs(r) do
			add(plr, item, -amt)
		end
		add(plr, name, 1, true)
		say(plr, "Berhasil dibuat: " .. (name == "Hangat" and "Kantong Hangat" or name))
	end
end)

applyLight(Lighting.ClockTime)
print("[Frostbound] GameSystems aktif.")
