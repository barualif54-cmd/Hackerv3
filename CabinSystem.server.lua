--[[
	FROSTBOUND: THE LAST CAMP — CabinSystem
	Letakkan sebagai SCRIPT biasa di ServerScriptService.
	Crafting "Rumah Kayu" (20 Kayu + 2 Batu): rumah log bersalju langsung muncul di depan pemain,
	lengkap dengan beranda, tangga, pintu yang bisa dibuka, jendela bercahaya, atap pelana bersalju,
	cerobong, tempat tidur, meja, dan perapian (pakai sistem api unggun: perlu kayu agar menyala).
	Papan nama di beranda: tahan 3 detik untuk membongkar (kembali 10 Kayu + 1 Batu).
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Terrain = Workspace.Terrain
local V3, CF = Vector3.new, CFrame.new

local Net = RS:WaitForChild("Frostbound")
local Notify = Net:WaitForChild("Notify")
local ActionEvt = Net:WaitForChild("Action")

local COST_WOOD, COST_STONE = 20, 2
local MAX_CABINS = 2

local folder = Instance.new("Folder")
folder.Name = "RumahPemain"
folder.Parent = Workspace

------------------------------------------------------------------ STAT HELPER
local function get(plr, n)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(n)
	return v and v.Value or 0
end
local function add(plr, n, d)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild(n)
	if v then
		v.Value = math.max(0, v.Value + d)
	end
end
local function say(plr, text)
	Notify:FireClient(plr, text)
end

------------------------------------------------------------------ BAHAN BANGUNAN
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { Terrain }

local STONE = Color3.fromRGB(104, 108, 118)
local WOODC = Color3.fromRGB(150, 108, 70)
local DARKW = Color3.fromRGB(82, 56, 38)
local SNOWC = Color3.fromRGB(246, 250, 255)
local GLOW = Color3.fromRGB(255, 214, 150)
local LOGS = { Color3.fromRGB(128, 86, 54), Color3.fromRGB(118, 78, 48), Color3.fromRGB(136, 94, 60), Color3.fromRGB(124, 82, 50) }
local rng = Random.new()

local function part(parent, p)
	local x = Instance.new("Part")
	x.Anchored = true
	x.TopSurface = Enum.SurfaceType.Smooth
	x.BottomSurface = Enum.SurfaceType.Smooth
	x.Material = Enum.Material.WoodPlanks
	for k, v in pairs(p) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

local function upFor(d)
	return math.abs(d.Unit.Y) > 0.99 and V3(1, 0, 0) or V3(0, 1, 0)
end

local function beamC(parent, p1, p2, thick, color, mat, collide, name)
	local d = p2 - p1
	return part(parent, {
		Name = name or "Beam",
		Shape = Enum.PartType.Cylinder,
		Size = V3(d.Magnitude, thick, thick),
		CFrame = CFrame.lookAt((p1 + p2) / 2, p2, upFor(d)) * CFrame.Angles(0, math.pi / 2, 0),
		Color = color,
		Material = mat or Enum.Material.Wood,
		CanCollide = collide or false,
	})
end

local function beamB(parent, p1, p2, thick, color, mat, collide, name)
	local d = p2 - p1
	return part(parent, {
		Name = name or "Plank",
		Size = V3(thick, thick, d.Magnitude),
		CFrame = CFrame.lookAt((p1 + p2) / 2, p2, upFor(d)),
		Color = color,
		Material = mat or Enum.Material.WoodPlanks,
		CanCollide = collide or false,
	})
end

local function blob(parent, cf, size, color, mat)
	local p = part(parent, { Name = "Blob", CFrame = cf, Size = size, Color = color, Material = mat or Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

local function pyramid(parent, cf, w, h, color, mat)
	local p = part(parent, { Name = "Tier", CFrame = cf, Size = V3(w, h, w), Color = color, Material = mat or Enum.Material.Grass, CanCollide = false })
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Pyramid
	m.Parent = p
	return p
end

local function light(p, range, bright, color)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = bright
	l.Color = color or Color3.fromRGB(255, 176, 90)
	l.Shadows = false
	l.Parent = p
	return l
end

local function smallFir(parent, pos)
	local green = Color3.fromRGB(30, 88, 68)
	for i = 1, 3 do
		local w, h = 5.4 - (i - 1) * 1.5, 3.4
		local y = pos.Y + 0.6 + (i - 1) * 1.9
		for r = 0, 1 do
			local rot = CFrame.Angles(0, r * math.pi / 4 + i, 0)
			pyramid(parent, CF(pos.X, y + h / 2, pos.Z) * rot, w, h, green, Enum.Material.Grass)
			local sn = pyramid(parent, CF(pos.X, y + h * 0.6, pos.Z) * rot, w * 0.83, h * 0.8, SNOWC, Enum.Material.Snow)
			sn.CastShadow = false
		end
	end
	part(parent, { Shape = Enum.PartType.Cylinder, Size = V3(1.6, 0.7, 0.7), CFrame = CF(pos + V3(0, 0.8, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = DARKW, Material = Enum.Material.Wood })
end

------------------------------------------------------------------ GEOMETRI RUMAH (koordinat lokal; depan = -Z)
local W, L = 14, 18 -- lebar (X) dan panjang (Z)
local HX, HZ = 7, 9
local N, COURSE = 8, 1.125 -- 8 lapis log = tinggi dinding 9
local WALL_H = N * COURSE
local GABLE_H = 7

local function segments(a, b, openings, yb, yt)
	local segs = { { a, b } }
	for _, o in ipairs(openings) do
		if o.y1 < yt and o.y2 > yb then
			local out = {}
			for _, sg in ipairs(segs) do
				if o.s2 <= sg[1] or o.s1 >= sg[2] then
					table.insert(out, sg)
				else
					if o.s1 > sg[1] then
						table.insert(out, { sg[1], o.s1 })
					end
					if o.s2 < sg[2] then
						table.insert(out, { o.s2, sg[2] })
					end
				end
			end
			segs = out
		end
	end
	return segs
end

local OPEN_FRONT = {
	{ s1 = -1.8, s2 = 1.8, y1 = 0, y2 = 7.2, kind = "door" },
	{ s1 = -6.2, s2 = -3.2, y1 = 2.8, y2 = 6.2, kind = "win" },
	{ s1 = 3.2, s2 = 6.2, y1 = 2.8, y2 = 6.2, kind = "win" },
}
local OPEN_BACK = { { s1 = -1.6, s2 = 1.6, y1 = 2.8, y2 = 6.2, kind = "win" } }
local OPEN_LEFT = { { s1 = -6, s2 = -3, y1 = 2.8, y2 = 6.2, kind = "win" }, { s1 = 3, s2 = 6, y1 = 2.8, y2 = 6.2, kind = "win" } }
local OPEN_RIGHT = { { s1 = -6.5, s2 = -3.5, y1 = 2.8, y2 = 6.2, kind = "win" } }

local function buildCabinModel(plr, base, floorY, lgAt)
	local m = Instance.new("Model")
	m.Name = "RumahKayu"
	local function Wp(v)
		return base:PointToWorldSpace(v)
	end

	-- ============ PONDASI & LANTAI
	part(m, { Name = "Pondasi", Size = V3(W + 1.2, 1.2, L + 1.2), CFrame = base * CF(0, -1.0, 0), Color = STONE, Material = Enum.Material.Cobblestone, CanCollide = true })
	part(m, { Name = "Lantai", Size = V3(W, 0.4, L), CFrame = base * CF(0, -0.2, 0), Color = WOODC, Material = Enum.Material.WoodPlanks, CanCollide = true })
	part(m, { Name = "PondasiBeranda", Size = V3(W, 0.6, 7.2), CFrame = base * CF(0, -0.7, -12.6), Color = STONE, Material = Enum.Material.Cobblestone, CanCollide = true })
	part(m, { Name = "Beranda", Size = V3(W, 0.4, 7), CFrame = base * CF(0, -0.2, -12.5), Color = Color3.fromRGB(140, 100, 64), Material = Enum.Material.WoodPlanks, CanCollide = true })
	-- tiang batu penopang sampai tanah
	local piers = { { -6, -8 }, { 0, -8 }, { 6, -8 }, { -6, 0 }, { 6, 0 }, { -6, 8 }, { 0, 8 }, { 6, 8 }, { -6, -15 }, { 0, -15 }, { 6, -15 }, { -6, -11 }, { 6, -11 } }
	for _, pr in ipairs(piers) do
		local lg = lgAt(pr[1], pr[2])
		if lg and lg < -1.5 then
			beamC(m, Wp(V3(pr[1], -1.2, pr[2])), Wp(V3(pr[1], lg - 1.2, pr[2])), 1.7, STONE, Enum.Material.Cobblestone, true, "Tiang Batu")
		end
	end

	-- ============ DINDING LOG (selang-seling di sudut, ada lubang pintu/jendela)
	local function wall(kind, c, openings)
		for i = 1, N do
			local yc = (i - 0.5) * COURSE
			local yb, yt = yc - COURSE / 2, yc + COURSE / 2
			local half = (kind == "x") and HX or HZ
			local ext = ((kind == "x") == (i % 2 == 1))
			local hl = ext and (half + 1.1) or (half - 0.575)
			for _, sg in ipairs(segments(-hl, hl, openings, yb, yt)) do
				if sg[2] - sg[1] > 0.3 then
					local a = kind == "x" and V3(sg[1], yc, c) or V3(c, yc, sg[1])
					local b = kind == "x" and V3(sg[2], yc, c) or V3(c, yc, sg[2])
					beamC(m, Wp(a), Wp(b), COURSE - 0.04, LOGS[rng:NextInteger(1, #LOGS)], Enum.Material.Wood, true, "Log")
				end
			end
		end
		-- bingkai + kaca jendela
		for _, o in ipairs(openings) do
			local sm, ym = (o.s1 + o.s2) / 2, (o.y1 + o.y2) / 2
			local w, h = o.s2 - o.s1, o.y2 - o.y1
			local function WL(s, y)
				return kind == "x" and V3(s, y, c) or V3(c, y, s)
			end
			local function SZ(len, hh, th)
				return kind == "x" and V3(len, hh, th) or V3(th, hh, len)
			end
			local fr = Color3.fromRGB(176, 130, 86)
			part(m, { Name = "BingkaiAtas", Size = SZ(w + 0.8, 0.4, 0.7), CFrame = base * CF(WL(sm, o.y2 + 0.2)), Color = fr, CanCollide = false })
			part(m, { Name = "BingkaiKiri", Size = SZ(0.4, h, 0.7), CFrame = base * CF(WL(o.s1 - 0.2, ym)), Color = fr, CanCollide = false })
			part(m, { Name = "BingkaiKanan", Size = SZ(0.4, h, 0.7), CFrame = base * CF(WL(o.s2 + 0.2, ym)), Color = fr, CanCollide = false })
			if o.kind == "win" then
				part(m, { Name = "BingkaiBawah", Size = SZ(w + 1.0, 0.4, 0.9), CFrame = base * CF(WL(sm, o.y1 - 0.2)), Color = fr, CanCollide = false })
				local glass = part(m, { Name = "Kaca", Size = SZ(w, h, 0.15), CFrame = base * CF(WL(sm, ym)), Color = GLOW, Material = Enum.Material.Glass, Transparency = 0.3, CanCollide = true })
				part(m, { Name = "Kisi", Size = SZ(0.2, h, 0.3), CFrame = base * CF(WL(sm, ym)), Color = fr, CanCollide = false })
				part(m, { Name = "Kisi", Size = SZ(w, 0.2, 0.3), CFrame = base * CF(WL(sm, ym)), Color = fr, CanCollide = false })
				if kind == "x" and c < 0 then
					light(glass, 15, 1.1, Color3.fromRGB(255, 190, 110))
				end
			end
		end
	end
	wall("x", -HZ, OPEN_FRONT)
	wall("x", HZ, OPEN_BACK)
	wall("z", -HX, OPEN_LEFT)
	wall("z", HX, OPEN_RIGHT)

	-- ============ PINTU (bisa dibuka)
	local closedL = CF(0, 3.6, -HZ)
	local hingeL = CF(-1.7, 0, -HZ)
	local openL = hingeL * CFrame.Angles(0, math.rad(100), 0) * hingeL:Inverse() * closedL
	local door = part(m, { Name = "Pintu", Size = V3(3.4, 7.2, 0.4), CFrame = base * closedL, Color = Color3.fromRGB(112, 74, 46), Material = Enum.Material.WoodPlanks, CanCollide = true })
	part(m, { Name = "PapanPintu", Size = V3(0.25, 7.2, 0.5), CFrame = base * closedL, Color = DARKW, CanCollide = false })
	part(m, { Name = "GagangPintu", Shape = Enum.PartType.Ball, Size = V3(0.5, 0.5, 0.5), CFrame = base * CF(1.1, 3.4, -HZ - 0.35), Color = Color3.fromRGB(230, 185, 70), Material = Enum.Material.Metal, CanCollide = false })
	local doorOpen = false
	local dp = Instance.new("ProximityPrompt")
	dp.ActionText = "Buka / Tutup"
	dp.ObjectText = "Pintu"
	dp.HoldDuration = 0
	dp.MaxActivationDistance = 9
	dp.RequiresLineOfSight = false
	dp.Parent = door
	dp.Triggered:Connect(function()
		doorOpen = not doorOpen
		door.CanCollide = not doorOpen
		TweenService:Create(door, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { CFrame = base * (doorOpen and openL or closedL) }):Play()
	end)

	-- ============ GABLE DEPAN (jendela kaca segitiga besar) & BELAKANG
	for _, zc in ipairs({ -HZ, HZ }) do
		for j = 1, 6 do
			local yc = WALL_H + (j - 0.5) * 1.1
			local hw = math.max(0.6, (HX + 0.5) * (1 - (yc - WALL_H) / (GABLE_H + 0.6)))
			beamC(m, Wp(V3(-hw, yc, zc)), Wp(V3(hw, yc, zc)), 1.08, LOGS[rng:NextInteger(1, #LOGS)], Enum.Material.Wood, false, "LogGable")
			if zc < 0 and j <= 5 then
				local gl = part(m, { Name = "KacaGable", Size = V3(hw * 2 * 0.64, 1.0, 0.15), CFrame = base * CF(0, yc, zc - 0.62), Color = GLOW, Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false })
				if j == 3 then
					light(gl, 22, 1.4, Color3.fromRGB(255, 190, 110))
				end
			end
		end
	end
	beamC(m, Wp(V3(0, WALL_H, -HZ - 0.7)), Wp(V3(0, WALL_H + 6.6, -HZ - 0.7)), 0.5, DARKW, Enum.Material.Wood, false, "TiangTengah")
	beamC(m, Wp(V3(-HX - 0.9, WALL_H, -HZ - 0.7)), Wp(V3(0, WALL_H + GABLE_H, -HZ - 0.7)), 0.6, DARKW, Enum.Material.Wood, false, "Kasau")
	beamC(m, Wp(V3(HX + 0.9, WALL_H, -HZ - 0.7)), Wp(V3(0, WALL_H + GABLE_H, -HZ - 0.7)), 0.6, DARKW, Enum.Material.Wood, false, "Kasau")
	for _, yy in ipairs({ WALL_H + 2.2, WALL_H + 4.4 }) do
		local hw = (HX + 0.5) * (1 - (yy - WALL_H) / (GABLE_H + 0.6)) * 0.66
		beamC(m, Wp(V3(-hw, yy, -HZ - 0.7)), Wp(V3(hw, yy, -HZ - 0.7)), 0.3, DARKW, Enum.Material.Wood, false, "Palang")
	end

	-- ============ ATAP PELANA BERSALJU (memanjang sampai menutupi beranda)
	local theta = math.atan2(GABLE_H, HX + 1.6)
	local slope = math.sqrt((HX + 1.6) ^ 2 + GABLE_H ^ 2)
	for _, s in ipairs({ 1, -1 }) do
		local cf = base * CF(s * (HX + 1.6) / 2, WALL_H + GABLE_H / 2, -3.5) * CFrame.Angles(0, 0, -s * theta)
		part(m, { Name = "Atap", Size = V3(slope + 0.4, 0.7, 29), CFrame = cf, Color = Color3.fromRGB(88, 60, 42), Material = Enum.Material.WoodPlanks, CanCollide = true })
		local sn = part(m, { Name = "SaljuAtap", Size = V3(slope + 0.9, 1.0, 29.8), CFrame = cf * CF(0, 0.85, 0), Color = SNOWC, Material = Enum.Material.Snow, CanCollide = false })
		sn.CastShadow = false
	end
	beamC(m, Wp(V3(0, WALL_H + GABLE_H + 0.15, -18)), Wp(V3(0, WALL_H + GABLE_H + 0.15, 11)), 0.9, DARKW, Enum.Material.Wood, false, "Bubungan")
	local ridge = beamC(m, Wp(V3(0, WALL_H + GABLE_H + 1.1, -18.2)), Wp(V3(0, WALL_H + GABLE_H + 1.1, 11.2)), 1.5, SNOWC, Enum.Material.Snow, false, "SaljuBubungan")
	ridge.CastShadow = false
	-- balok pengikat langit-langit
	for _, zz in ipairs({ -8, -4, 0, 4, 8 }) do
		beamC(m, Wp(V3(-HX, WALL_H + 0.45, zz)), Wp(V3(HX, WALL_H + 0.45, zz)), 0.7, DARKW, Enum.Material.Wood, false, "BalokLangit")
	end
	-- ujung kasau depan
	beamC(m, Wp(V3(-HX - 1.6, WALL_H - 0.1, -18)), Wp(V3(0, WALL_H + GABLE_H + 0.1, -18)), 0.8, DARKW, Enum.Material.Wood, false, "KasauDepan")
	beamC(m, Wp(V3(HX + 1.6, WALL_H - 0.1, -18)), Wp(V3(0, WALL_H + GABLE_H + 0.1, -18)), 0.8, DARKW, Enum.Material.Wood, false, "KasauDepan")

	-- ============ BERANDA: tiang, pagar bersalju, tangga, lampu
	for _, sx in ipairs({ -6.6, 6.6 }) do
		beamC(m, Wp(V3(sx, 0, -15.6)), Wp(V3(sx, 10.2, -15.6)), 0.95, LOGS[1], Enum.Material.Wood, true, "TiangBeranda")
		local lamp = part(m, { Name = "Lentera", Size = V3(0.9, 1.3, 0.9), CFrame = base * CF(sx * 0.82, 6.0, -16.4), Color = Color3.fromRGB(255, 205, 130), Material = Enum.Material.Neon, CanCollide = false })
		beamC(m, Wp(V3(sx, 6.8, -15.6)), Wp(V3(sx * 0.82, 6.8, -16.4)), 0.2, DARKW, Enum.Material.Wood, false, "Gantungan")
		light(lamp, 24, 1.8)
	end
	local function railLine(p1, p2)
		local d = p2 - p1
		local n = math.max(1, math.floor(d.Magnitude / 2.2))
		for i = 0, n do
			local p = p1 + d * (i / n)
			beamC(m, Wp(p), Wp(p + V3(0, 3.2, 0)), 0.42, DARKW, Enum.Material.Wood, false, "TiangPagar")
		end
		beamC(m, Wp(p1 + V3(0, 1.5, 0)), Wp(p2 + V3(0, 1.5, 0)), 0.3, WOODC, Enum.Material.Wood, false, "RelPagar")
		beamC(m, Wp(p1 + V3(0, 3.1, 0)), Wp(p2 + V3(0, 3.1, 0)), 0.5, LOGS[2], Enum.Material.Wood, true, "RelAtas")
		local sn = beamB(m, Wp(p1 + V3(0, 3.5, 0)), Wp(p2 + V3(0, 3.5, 0)), 0.4, SNOWC, Enum.Material.Snow, false, "SaljuPagar")
		sn.CastShadow = false
	end
	railLine(V3(-HX + 0.3, 0, -16.2), V3(-2.6, 0, -16.2))
	railLine(V3(2.6, 0, -16.2), V3(HX - 0.3, 0, -16.2))
	railLine(V3(-HX + 0.3, 0, -HZ - 0.6), V3(-HX + 0.3, 0, -16.2))
	railLine(V3(HX - 0.3, 0, -HZ - 0.6), V3(HX - 0.3, 0, -16.2))

	-- tangga
	local lgS = lgAt(0, -20) or -3
	local n = math.clamp(math.ceil(-lgS / 0.9), 2, 10)
	local rise = -lgS / n
	for k = 1, n do
		local top = -k * rise
		local hgt = top - lgS + 0.01
		part(m, { Name = "Anak Tangga", Size = V3(4.4, hgt, 1.3), CFrame = base * CF(0, lgS + hgt / 2, -16 - (k - 0.5) * 1.3), Color = Color3.fromRGB(146, 104, 68), Material = Enum.Material.WoodPlanks, CanCollide = true })
		local sn = part(m, { Name = "SaljuTangga", Size = V3(4.2, 0.18, 1.1), CFrame = base * CF(0, top + 0.08, -16 - (k - 0.5) * 1.3), Color = SNOWC, Material = Enum.Material.Snow, CanCollide = false })
		sn.CastShadow = false
	end
	for _, sx in ipairs({ -2.6, 2.6 }) do
		local a = V3(sx, 0, -16.2)
		local b = V3(sx, -n * rise, -16 - n * 1.3)
		beamC(m, Wp(a + V3(0, 3.1, 0)), Wp(b + V3(0, 3.1, 0)), 0.5, LOGS[3], Enum.Material.Wood, false, "RelTangga")
		beamC(m, Wp(a + V3(0, 1.5, 0)), Wp(b + V3(0, 1.5, 0)), 0.3, WOODC, Enum.Material.Wood, false, "RelTangga")
		beamC(m, Wp(a), Wp(a + V3(0, 3.2, 0)), 0.42, DARKW, Enum.Material.Wood, false, "TiangTangga")
		beamC(m, Wp(b), Wp(b + V3(0, 3.2, 0)), 0.42, DARKW, Enum.Material.Wood, false, "TiangTangga")
	end

	-- papan nama + bongkar rumah
	local sign = part(m, { Name = "PapanNama", Size = V3(4.6, 1.5, 0.25), CFrame = base * CF(-4.6, 3.9, -16.45), Color = Color3.fromRGB(112, 78, 48), Material = Enum.Material.WoodPlanks, CanCollide = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.Parent = sign
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = "Rumah " .. plr.DisplayName
	tl.TextScaled = true
	tl.Font = Enum.Font.GothamBold
	tl.TextColor3 = Color3.fromRGB(255, 244, 225)
	tl.Parent = sg
	local dism = Instance.new("ProximityPrompt")
	dism.ActionText = "Bongkar Rumah (tahan 3 detik)"
	dism.ObjectText = "Rumah " .. plr.DisplayName
	dism.HoldDuration = 3
	dism.KeyboardKeyCode = Enum.KeyCode.G
	dism.MaxActivationDistance = 8
	dism.RequiresLineOfSight = false
	dism.Parent = sign
	local ownerId = plr.UserId
	dism.Triggered:Connect(function(who)
		if who.UserId ~= ownerId then
			say(who, "Ini bukan rumahmu.")
			return
		end
		add(who, "Kayu", 10)
		add(who, "Batu", 1)
		who:SetAttribute("Cabins", math.max(0, (who:GetAttribute("Cabins") or 1) - 1))
		say(who, "Rumah dibongkar (+10 Kayu, +1 Batu)")
		m:Destroy()
	end)

	-- ============ CEROBONG ASAP BATU
	part(m, { Name = "Cerobong", Size = V3(2.6, 18.6, 2.6), CFrame = base * CF(8.2, 7.7, 2.5), Color = Color3.fromRGB(112, 116, 126), Material = Enum.Material.Cobblestone, CanCollide = true })
	part(m, { Name = "TopiCerobong", Size = V3(3.2, 0.6, 3.2), CFrame = base * CF(8.2, 17.3, 2.5), Color = STONE, Material = Enum.Material.Cobblestone, CanCollide = false })
	local csn = part(m, { Name = "SaljuCerobong", Size = V3(3.0, 0.5, 3.0), CFrame = base * CF(8.2, 17.8, 2.5), Color = SNOWC, Material = Enum.Material.Snow, CanCollide = false })
	csn.CastShadow = false
	local sp = part(m, { Name = "AsapPart", Size = V3(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = base * CF(8.2, 18.4, 2.5) })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(200, 200, 208))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5) })
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Rate = 5
	smoke.Speed = NumberRange.new(2, 4)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Acceleration = V3(1.2, 1.5, 0)
	smoke.Parent = sp

	-- ============ INTERIOR
	part(m, { Name = "Karpet", Shape = Enum.PartType.Cylinder, Size = V3(0.08, 7.5, 7.5), CFrame = base * CF(-0.5, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(128, 52, 48), Material = Enum.Material.Fabric, CanCollide = false })
	-- tempat tidur
	part(m, { Name = "RangkaTidur", Size = V3(3.2, 0.9, 6.6), CFrame = base * CF(-4.6, 0.45, 5.2), Color = DARKW, CanCollide = true })
	part(m, { Name = "Kasur", Size = V3(2.9, 0.5, 6.2), CFrame = base * CF(-4.6, 1.15, 5.2), Color = Color3.fromRGB(236, 228, 208), Material = Enum.Material.Fabric, CanCollide = false })
	part(m, { Name = "Selimut", Size = V3(2.95, 0.3, 3.2), CFrame = base * CF(-4.6, 1.45, 3.9), Color = Color3.fromRGB(150, 48, 48), Material = Enum.Material.Fabric, CanCollide = false })
	blob(m, base * CF(-4.6, 1.55, 7.6), V3(2.3, 0.6, 1.3), Color3.fromRGB(245, 245, 248), Enum.Material.Fabric)
	-- meja & bangku
	part(m, { Name = "Meja", Size = V3(4.2, 0.3, 2.6), CFrame = base * CF(1.5, 2.7, -3.5), Color = Color3.fromRGB(136, 96, 62), CanCollide = true })
	for _, sx in ipairs({ -1.8, 1.8 }) do
		for _, sz in ipairs({ -1, 1 }) do
			beamC(m, Wp(V3(1.5 + sx, 0, -3.5 + sz)), Wp(V3(1.5 + sx, 2.6, -3.5 + sz)), 0.4, DARKW, Enum.Material.Wood, false, "KakiMeja")
		end
	end
	for _, sx in ipairs({ -0.4, 3.4 }) do
		part(m, { Name = "Bangku", Shape = Enum.PartType.Cylinder, Size = V3(1.6, 1.7, 1.7), CFrame = base * CF(sx, 0.8, -3.5) * CFrame.Angles(0, 0, math.pi / 2), Color = LOGS[2], Material = Enum.Material.Wood, CanCollide = true })
	end
	-- lentera langit-langit
	local lant = part(m, { Name = "LenteraDalam", Size = V3(1, 1.3, 1), CFrame = base * CF(0, 8.0, 0), Color = Color3.fromRGB(255, 205, 130), Material = Enum.Material.Neon, CanCollide = false })
	beamC(m, Wp(V3(0, 9.5, 0)), Wp(V3(0, 8.7, 0)), 0.15, DARKW, Enum.Material.Wood, false, "Rantai")
	light(lant, 30, 1.8)

	-- perapian (memakai sistem api unggun: perlu kayu agar menyala)
	local hearth = Instance.new("Model")
	hearth.Name = "Perapian"
	local hx, hz = 5.4, 2.5
	local function hp(name, size, pos, mat)
		return part(hearth, { Name = name, Size = size, CFrame = base * CF(pos), Color = Color3.fromRGB(110, 114, 124), Material = mat or Enum.Material.Cobblestone, CanCollide = true })
	end
	hp("Alas", V3(3.4, 0.5, 3.6), V3(hx, 0.25, hz))
	hp("Belakang", V3(0.8, 4.4, 3.6), V3(6.05, 2.2, hz))
	hp("SisiA", V3(2.4, 4.4, 0.8), V3(hx - 0.6, 2.2, hz - 1.4))
	hp("SisiB", V3(2.4, 4.4, 0.8), V3(hx - 0.6, 2.2, hz + 1.4))
	hp("Rak", V3(3.4, 0.6, 3.8), V3(hx, 4.7, hz))
	local fp = part(hearth, { Name = "FirePart", Size = V3(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = base * CF(hx - 0.2, 1.5, hz) })
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 7
	fire.Color = Color3.fromRGB(255, 150, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 70, 10)
	fire.Parent = fp
	light(fp, 26, 2.2, Color3.fromRGB(255, 165, 80))
	local ember = Instance.new("ParticleEmitter")
	ember.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60))
	ember.Size = NumberSequence.new(0.2)
	ember.Lifetime = NumberRange.new(1, 1.8)
	ember.Rate = 10
	ember.Speed = NumberRange.new(3, 6)
	ember.SpreadAngle = Vector2.new(20, 20)
	ember.LightEmission = 1
	ember.EmissionDirection = Enum.NormalId.Top
	ember.Acceleration = V3(0, 3, 0)
	ember.Parent = fp
	beamC(hearth, Wp(V3(hx - 1.6, 3.9, hz)), Wp(V3(hx + 0.4, 3.9, hz)), 0.18, Color3.fromRGB(40, 40, 44), Enum.Material.Metal, false, "BatangBesi")
	part(hearth, { Name = "Pot", Shape = Enum.PartType.Cylinder, Size = V3(1.3, 1.7, 1.7), CFrame = base * CF(hx - 0.3, 3.0, hz) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(38, 38, 42), Material = Enum.Material.Metal, CanCollide = false })
	beamC(hearth, Wp(V3(hx - 0.3, 3.9, hz)), Wp(V3(hx - 0.3, 3.7, hz)), 0.12, Color3.fromRGB(40, 40, 44), Enum.Material.Metal, false, "Rantai")
	hearth:SetAttribute("Lit", true)
	CollectionService:AddTag(hearth, "Campfire")
	hearth.Parent = m

	-- ============ SALJU & CEMARA KECIL DI SEKITAR RUMAH
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2
		local x, z = math.cos(a) * 10.5, math.sin(a) * 12 - 3
		local lg = lgAt(x, z)
		if lg then
			local s = 2.4 + rng:NextNumber() * 2.4
			blob(m, base * CF(x, lg + 0.3, z) * CFrame.Angles(0, a, 0), V3(s * 1.5, s * 0.7, s), SNOWC, Enum.Material.Snow)
		end
	end
	local fx, fz = 11.5, -8
	local fg = lgAt(fx, fz)
	if fg then
		local wp = Wp(V3(fx, fg, fz))
		smallFir(m, wp)
	end

	m:SetAttribute("Owner", plr.UserId)
	m.Parent = folder
	return m
end

------------------------------------------------------------------ CRAFT: VALIDASI + SPAWN
local busy = {}

local function craftCabin(plr)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end
	if (plr:GetAttribute("Cabins") or 0) >= MAX_CABINS then
		say(plr, "Batas " .. MAX_CABINS .. " rumah per pemain. Bongkar salah satu dulu.")
		return
	end
	if get(plr, "Kayu") < COST_WOOD or get(plr, "Batu") < COST_STONE then
		say(plr, "Bahan kurang: butuh " .. COST_WOOD .. " Kayu + " .. COST_STONE .. " Batu.")
		return
	end
	local look = root.CFrame.LookVector
	local fwd = V3(look.X, 0, look.Z)
	if fwd.Magnitude < 0.1 then
		return
	end
	fwd = fwd.Unit
	local c0 = root.Position + fwd * 27
	local base0 = CFrame.lookAt(V3(c0.X, 0, c0.Z), V3(c0.X, 0, c0.Z) - fwd)

	-- cek tanah di seluruh tapak (badan rumah + beranda + tangga)
	local function rawGround(x, z)
		local wp = base0:PointToWorldSpace(V3(x, 0, z))
		if math.abs(wp.X) > 275 or math.abs(wp.Z) > 275 then
			return nil, "outside"
		end
		local r = Workspace:Raycast(V3(wp.X, 400, wp.Z), V3(0, -600, 0), rayParams)
		if not r then
			return nil, "outside"
		end
		if r.Material == Enum.Material.Water or r.Material == Enum.Material.Ice then
			return nil, "water"
		end
		return r.Position.Y
	end
	local maxY, minY = -1e9, 1e9
	for _, x in ipairs({ -9, -4.5, 0, 4.5, 9 }) do
		for _, z in ipairs({ -26, -20, -14, -8, -2, 4, 10 }) do
			local y, why = rawGround(x, z)
			if not y then
				say(plr, why == "water" and "Tidak bisa membangun di atas air/es. Pilih tanah salju." or "Terlalu dekat batas map. Pindah ke tempat lain.")
				return
			end
			maxY, minY = math.max(maxY, y), math.min(minY, y)
		end
	end
	if maxY - minY > 7 then
		say(plr, "Tanah terlalu miring. Cari tempat yang lebih datar.")
		return
	end
	local floorY = maxY + 1.6
	local base = CFrame.lookAt(V3(c0.X, floorY, c0.Z), V3(c0.X, floorY, c0.Z) - fwd)

	-- cek halangan (pohon, batu, bangunan lain)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { Terrain }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ex, p.Character)
		end
	end
	op.FilterDescendantsInstances = ex
	for _, pt in ipairs(Workspace:GetPartBoundsInBox(base * CF(0, 8.5, -7.5), V3(19, 17, 38), op)) do
		if pt.CanCollide then
			say(plr, "Area terhalang (pohon/batu/bangunan). Pindah ke tempat lapang lalu coba lagi.")
			return
		end
	end

	local function lgAt(x, z)
		local wp = base:PointToWorldSpace(V3(x, 0, z))
		local r = Workspace:Raycast(V3(wp.X, 400, wp.Z), V3(0, -600, 0), rayParams)
		return r and (r.Position.Y - floorY) or nil
	end

	local ok, err = pcall(buildCabinModel, plr, base, floorY, lgAt)
	if not ok then
		warn("[Frostbound] Gagal membuat rumah: " .. tostring(err))
		say(plr, "Gagal membuat rumah. Bahan tidak dipotong.")
		return
	end
	add(plr, "Kayu", -COST_WOOD)
	add(plr, "Batu", -COST_STONE)
	plr:SetAttribute("Cabins", (plr:GetAttribute("Cabins") or 0) + 1)
	say(plr, "Rumah kayu berdiri! Tekan E di perapian untuk menyalakan, G di papan nama untuk membongkar.")
end

ActionEvt.OnServerEvent:Connect(function(plr, kind, name)
	if kind ~= "Craft" or name ~= "Rumah" then
		return
	end
	if busy[plr] then
		return
	end
	busy[plr] = true
	craftCabin(plr)
	task.delay(2, function()
		busy[plr] = nil
	end)
end)

Players.PlayerRemoving:Connect(function(plr)
	busy[plr] = nil
end)
print("[Frostbound] CabinSystem aktif.")
