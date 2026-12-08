--[[
	FROSTBOUND: THE LAST CAMP — MapGenerator
	Letakkan sebagai SCRIPT biasa di ServerScriptService.
	Saat Play, script ini membangun seluruh map (terrain halus, danau beku + air,
	gunung, pohon pinus, camp, helikopter, menara, gua, dermaga) lalu baru memunculkan pemain.
	Proses ±10–30 detik di awal. Setelah itu GameSystems.server.lua berjalan otomatis.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local Terrain = Workspace.Terrain

Players.CharacterAutoLoads = false

------------------------------------------------------------------ KONFIGURASI
local MAP_HALF = 300 -- map 600 x 600 stud
local RES = 4 -- resolusi voxel terrain
local Y_MIN, Y_MAX = -24, 204
local WATER_TOP = -4
local SEED = 20261
local V3 = Vector3.new
local CF = CFrame.new

local SPAWN = { x = 0, z = 205 }
local CAMP = { x = 0, z = 130 }
local HELI = { x = 0, z = -145 }
local TOWER = { x = 175, z = 35 }
local LAKE = { x = 125, z = -105 }
local LAKE_R = 44
local WOLF = { x = -165, z = 20 }
local CAVE = { x = -200, z = -158 }
local CAVE_DIR = V3(-0.78, 0, -0.62).Unit

local rng = Random.new(SEED)

------------------------------------------------------------------ UTIL
local function sstep(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function dist2(x1, z1, x2, z2)
	return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
end

local function n2(x, z, f, o)
	return math.noise(x * f + 0.173 + (o or 0), z * f + 0.719, SEED * 0.0137)
end

local function pathX(z)
	return 14 * math.sin(z / 55)
end

------------------------------------------------------------------ BENTUK TANAH
local MOUND = { x = CAVE.x + CAVE_DIR.X * 40, z = CAVE.z + CAVE_DIR.Z * 40 }

local function rawHeight(x, z)
	local d = math.sqrt(x * x + z * z)
	local h = n2(x, z, 0.012) * 14 + n2(x, z, 0.04) * 3 + n2(x, z, 0.11) * 0.7
	if h < -1 then
		h = -1 + (h + 1) * 0.3
	end
	local m = math.max(sstep(215, 290, d), sstep(235, 285, math.max(math.abs(x), math.abs(z))))
	if m > 0 then
		local ridge = math.clamp(1 - math.abs(n2(x, z, 0.011)) * 2, 0, 1)
		local peaks = ridge ^ 2 * 110 + (n2(x, z, 0.02, 500) * 0.5 + 0.5) * 40
		h += m * (55 + peaks) + n2(x, z, 0.05) * m * 8
	end
	local dm = dist2(x, z, MOUND.x, MOUND.z)
	if dm < 34 then
		h += 30 * (1 - sstep(0, 34, dm))
	end
	return h
end

local caveY = rawHeight(CAVE.x, CAVE.z)

local zones = {
	{ x = SPAWN.x, z = SPAWN.z, r1 = 18, r2 = 40, y = 0 },
	{ x = CAMP.x, z = CAMP.z, r1 = 34, r2 = 62, y = 0 },
	{ x = HELI.x, z = HELI.z, r1 = 26, r2 = 50, y = 0 },
	{ x = TOWER.x, z = TOWER.z, r1 = 14, r2 = 32, y = 0 },
	{ x = CAVE.x, z = CAVE.z, r1 = 10, r2 = 24, y = caveY },
}

local function terrainHeight(x, z)
	local h = rawHeight(x, z)
	for _, zn in ipairs(zones) do
		local d = dist2(x, z, zn.x, zn.z)
		if d < zn.r2 then
			h = h + (zn.y - h) * (1 - sstep(zn.r1, zn.r2, d))
		end
	end
	local dl = dist2(x, z, LAKE.x, LAKE.z)
	if dl < LAKE_R * 1.5 then
		h = h + (-8 - h) * (1 - sstep(LAKE_R * 0.85, LAKE_R * 1.5, dl))
	end
	return math.clamp(h, -20, 190)
end

-- kolam lubang es (air terbuka) dekat dermaga, arah ke camp
local ux, uz = CAMP.x - LAKE.x, CAMP.z - LAKE.z
local ul = math.sqrt(ux * ux + uz * uz)
ux, uz = ux / ul, uz / ul
local POND = { x = LAKE.x + ux * LAKE_R * 0.55, z = LAKE.z + uz * LAKE_R * 0.55 }
local POND_R = 9

------------------------------------------------------------------ TERRAIN
local function generateTerrain()
	local N = (MAP_HALF * 2) // RES
	local J0 = Y_MIN // RES
	local NY = (Y_MAX - Y_MIN) // RES
	local CH = 25

	local function sample(i)
		return -MAP_HALF + (i + 0.5) * RES
	end

	local H = {}
	for i = 0, N - 1 do
		H[i] = {}
		local x = sample(i)
		for k = 0, N - 1 do
			H[i][k] = terrainHeight(x, sample(k))
		end
		if i % 10 == 0 then
			task.wait()
		end
	end

	local Mat = Enum.Material
	local SM = {}
	for i = 0, N - 1 do
		SM[i] = {}
		local x = sample(i)
		for k = 0, N - 1 do
			local z = sample(k)
			local h = H[i][k]
			local dl = dist2(x, z, LAKE.x, LAKE.z)
			local m = Mat.Snow
			if dl < LAKE_R * 1.25 and h < -3 then
				m = Mat.Mud
			else
				local hx1 = H[math.min(i + 1, N - 1)][k]
				local hx0 = H[math.max(i - 1, 0)][k]
				local hz1 = H[i][math.min(k + 1, N - 1)]
				local hz0 = H[i][math.max(k - 1, 0)]
				local slope = math.max(math.abs(hx1 - hx0), math.abs(hz1 - hz0)) / (2 * RES)
				if slope > 0.95 or (slope > 0.62 and n2(x, z, 0.09) > 0) then
					m = Mat.Rock
				elseif h > 70 and n2(x, z, 0.05, 90) > 0.1 then
					m = Mat.Glacier
				elseif math.abs(x - pathX(z)) < 4.5 and z > -150 and z < 210 and h < 12 then
					m = Mat.Ground
				end
			end
			SM[i][k] = m
		end
		if i % 10 == 0 then
			task.wait()
		end
	end

	local Air, Water, Ice, Rock = Mat.Air, Mat.Water, Mat.Ice, Mat.Rock
	for ci = 0, N // CH - 1 do
		for ck = 0, N // CH - 1 do
			local mat, occ = {}, {}
			for a = 1, CH do
				local i = ci * CH + a - 1
				local x = sample(i)
				mat[a], occ[a] = {}, {}
				for b = 1, NY do
					mat[a][b], occ[a][b] = {}, {}
				end
				for c = 1, CH do
					local k = ck * CH + c - 1
					local z = sample(k)
					local h = H[i][k]
					local sm = SM[i][k]
					local dl = dist2(x, z, LAKE.x, LAKE.z)
					local inLake = dl < LAKE_R * 1.3
					local iceOK = dl < LAKE_R and dist2(x, z, POND.x, POND.z) >= POND_R
					for b = 1, NY do
						local bottom = (J0 + b - 1) * RES
						local o = math.clamp((h - bottom) / RES, 0, 1)
						local m, v = Air, 0
						if o >= 0.5 or (o > 0 and not inLake) then
							v = o
							m = ((h - (bottom + RES)) < 5) and sm or Rock
						elseif inLake and bottom < WATER_TOP then
							m, v = Water, 1
						elseif inLake and bottom == WATER_TOP and iceOK then
							m, v = Ice, 0.75
						elseif o > 0 then
							m, v = sm, o
						end
						mat[a][b][c] = m
						occ[a][b][c] = v
					end
				end
			end
			local rmin = V3(-MAP_HALF + ci * CH * RES, Y_MIN, -MAP_HALF + ck * CH * RES)
			local rmax = V3(-MAP_HALF + (ci + 1) * CH * RES, Y_MAX, -MAP_HALF + (ck + 1) * CH * RES)
			Terrain:WriteVoxels(Region3.new(rmin, rmax), RES, mat, occ)
			task.wait()
		end
	end
end

local function styleWorld()
	Terrain:SetMaterialColor(Enum.Material.Snow, Color3.fromRGB(238, 244, 252))
	Terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(98, 104, 118))
	Terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(112, 92, 76))
	Terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(64, 58, 56))
	Terrain:SetMaterialColor(Enum.Material.Ice, Color3.fromRGB(172, 218, 242))
	Terrain:SetMaterialColor(Enum.Material.Glacier, Color3.fromRGB(150, 205, 236))
	Terrain.WaterColor = Color3.fromRGB(38, 108, 150)
	Terrain.WaterTransparency = 0.72
	Terrain.WaterReflectance = 0.8
	Terrain.WaterWaveSize = 0.12
	Terrain.WaterWaveSpeed = 8

	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("Atmosphere") or c:IsA("BloomEffect") or c:IsA("ColorCorrectionEffect") or c:IsA("SunRaysEffect") then
			c:Destroy()
		end
	end
	if not Lighting:FindFirstChildOfClass("Sky") then
		Instance.new("Sky").Parent = Lighting
	end
	local at = Instance.new("Atmosphere")
	at.Density = 0.32
	at.Offset = 0.25
	at.Color = Color3.fromRGB(199, 215, 235)
	at.Decay = Color3.fromRGB(106, 112, 125)
	at.Glare = 0
	at.Haze = 1
	at.Parent = Lighting
	local bl = Instance.new("BloomEffect")
	bl.Intensity = 0.35
	bl.Size = 24
	bl.Threshold = 0.95
	bl.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.TintColor = Color3.fromRGB(232, 243, 255)
	cc.Saturation = -0.05
	cc.Contrast = 0.1
	cc.Parent = Lighting
	local sr = Instance.new("SunRaysEffect")
	sr.Intensity = 0.08
	sr.Spread = 0.6
	sr.Parent = Lighting
	Lighting.ClockTime = 8
	Lighting.GlobalShadows = true
	Lighting.GeographicLatitude = 50
end

------------------------------------------------------------------ HELPER OBJEK
local map = Instance.new("Folder")
map.Name = "FrostboundMap"
map.Parent = Workspace

local function folder(n)
	local f = Instance.new("Folder")
	f.Name = n
	f.Parent = map
	return f
end
local F_TREES, F_ROCKS, F_CAMP, F_HELI = folder("Pohon"), folder("Batu"), folder("Camp"), folder("Helikopter")
local F_TOWER, F_CAVE, F_LAKE, F_MISC = folder("Menara"), folder("Gua"), folder("Danau"), folder("Dekorasi")
local F_MARK = folder("Markers")

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { Terrain }

local function ground(x, z)
	return Workspace:Raycast(V3(x, Y_MAX + 40, z), V3(0, -(Y_MAX - Y_MIN + 80), 0), rayParams)
end

local function gp(x, z)
	local r = ground(x, z)
	return r and r.Position or V3(x, 0, z)
end

local function part(parent, p)
	local x = Instance.new("Part")
	x.Anchored = true
	x.TopSurface = Enum.SurfaceType.Smooth
	x.BottomSurface = Enum.SurfaceType.Smooth
	x.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(p) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

-- elips halus (bukan kotak)
local function blob(parent, cf, size, color, mat, collide, name)
	local p
	if collide then
		p = part(parent, { Name = name or "Blob", CFrame = cf, Size = size * 0.62, Color = color, Material = mat or Enum.Material.SmoothPlastic, CanCollide = true })
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Scale = V3(1, 1, 1) / 0.62
		m.Parent = p
	else
		p = part(parent, { Name = name or "Blob", CFrame = cf, Size = size, Color = color, Material = mat or Enum.Material.SmoothPlastic, CanCollide = false })
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	return p
end

local function upFor(d)
	return math.abs(d.Unit.Y) > 0.99 and V3(1, 0, 0) or V3(0, 1, 0)
end

-- batang silinder dari titik p1 ke p2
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

-- balok dari titik p1 ke p2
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

local WOOD = Color3.fromRGB(122, 84, 52)
local LOG = Color3.fromRGB(86, 58, 38)
local DARK = Color3.fromRGB(48, 44, 46)
local SNOWC = Color3.fromRGB(246, 250, 255)
local AMBER = Color3.fromRGB(255, 176, 90)

local function addLight(p, range, bright, color)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = bright
	l.Color = color or AMBER
	l.Shadows = false
	l.Parent = p
	return l
end

local function marker(name, pos)
	part(F_MARK, { Name = name, Size = V3(1, 1, 1), CFrame = CF(pos), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
end

------------------------------------------------------------------ POHON & BATU
local PINE_COLORS = {
	Color3.fromRGB(28, 84, 66),
	Color3.fromRGB(34, 96, 74),
	Color3.fromRGB(24, 72, 62),
	Color3.fromRGB(40, 104, 80),
}

local function pyramid(parent, cf, w, h, color, mat, name)
	local p = part(parent, { Name = name or "Tier", CFrame = cf, Size = V3(w, h, w), Color = color, Material = mat or Enum.Material.Grass, CanCollide = false })
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Pyramid
	m.Parent = p
	return p
end

local function finishTree(model, pos, need)
	model:SetAttribute("Base", pos)
	model:SetAttribute("Need", need)
	CollectionService:AddTag(model, "Tree")
	model.Parent = F_TREES
end

-- Pinus: batang terlihat jelas di bawah, tajuk bertingkat runcing (bukan bola)
local function makePine(pos, scale, yaw)
	local model = Instance.new("Model")
	model.Name = "Pine"
	local Ht = (17 + rng:NextNumber() * 9) * scale
	local base = CF(pos - V3(0, 0.8, 0)) * CFrame.Angles(0, yaw, 0)
	local barkLow, barkHigh = Color3.fromRGB(92, 62, 42), Color3.fromRGB(110, 76, 52)
	part(model, { Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = V3(Ht * 0.5, 1.7 * scale, 1.7 * scale), CFrame = base * CF(0, Ht * 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = barkLow, Material = Enum.Material.Wood, CanCollide = true })
	part(model, { Name = "TrunkUp", Shape = Enum.PartType.Cylinder, Size = V3(Ht * 0.5, 1.0 * scale, 1.0 * scale), CFrame = base * CF(0, Ht * 0.75, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = barkHigh, Material = Enum.Material.Wood, CanCollide = false })
	part(model, { Name = "Root", Shape = Enum.PartType.Cylinder, Size = V3(1.6 * scale, 2.7 * scale, 2.7 * scale), CFrame = base * CF(0, 0.9 * scale, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = barkLow, Material = Enum.Material.Wood, CanCollide = false })

	local col = PINE_COLORS[rng:NextInteger(1, #PINE_COLORS)]
	local tiers = 5
	for i = 1, tiers do
		local t = (i - 1) / (tiers - 1)
		local y0 = Ht * (0.26 + 0.56 * t) -- dasar tier
		local w = (11.5 * (1 - t * 0.75) + 2) * scale
		local hh = (6.4 - t * 1.6) * scale
		local spin = rng:NextNumber() * 6.28
		for r = 0, 1 do
			local rot = CFrame.Angles(0, spin + r * math.pi / 4, 0)
			pyramid(model, base * CF(0, y0 + hh / 2, 0) * rot, w, hh, col, Enum.Material.Grass, "Tier")
			local sn = pyramid(model, base * CF(0, y0 + hh * 0.6, 0) * rot, w * 0.83, hh * 0.8, SNOWC, Enum.Material.Snow, "Snow")
			sn.CastShadow = false
		end
	end
	finishTree(model, pos, 5)
end

-- Pohon kelapa bersalju (batang melengkung bercincin, daun melengkung bersalju, buah kelapa)
local function makePalm(pos, scale, yaw)
	local model = Instance.new("Model")
	model.Name = "PalmTree"
	local Ht = (15 + rng:NextNumber() * 6) * scale
	local lean = V3(math.cos(yaw), 0, math.sin(yaw))
	local p0 = pos - V3(0, 0.8, 0)
	local p1 = p0 + lean * Ht * 0.12 + V3(0, Ht * 0.55, 0)
	local p2 = p0 + lean * Ht * 0.34 + V3(0, Ht * 0.97, 0)
	local function bez(t)
		return p0 * ((1 - t) ^ 2) + p1 * (2 * (1 - t) * t) + p2 * (t * t)
	end
	local SEG = 9
	for i = 1, SEG do
		local a, b = bez((i - 1) / SEG), bez(i / SEG)
		local th = (1.8 - 0.9 * (i / SEG)) * scale
		local c = (i % 2 == 0) and Color3.fromRGB(124, 88, 64) or Color3.fromRGB(96, 66, 48)
		beamC(model, a, b, th, c, Enum.Material.Wood, i <= 4, i == 1 and "Trunk" or "TrunkSeg")
		blob(model, CF(b), V3(th * 1.12, th * 0.7, th * 1.12), c, Enum.Material.Wood, false, "Ring")
		if i == 3 or i == 6 then
			local sn = blob(model, CF(b + V3(0, th * 0.35, 0)), V3(th * 1.25, th * 0.5, th * 1.25), SNOWC, Enum.Material.Snow, false, "Snow")
			sn.CastShadow = false
		end
	end
	local crown = p2
	for k = 1, 5 do
		local a = k / 5 * math.pi * 2
		blob(model, CF(crown + V3(math.cos(a) * scale, -0.9 * scale, math.sin(a) * scale)), V3(1.25, 1.25, 1.25) * scale, Color3.fromRGB(118, 160, 48), Enum.Material.SmoothPlastic, false, "Kelapa")
	end
	local pitches = { 32, 12, -12, -38, -60 }
	local lens = { 3.6, 3.6, 3.3, 2.9, 2.3 }
	local wids = { 2.2, 2.5, 2.2, 1.6, 0.9 }
	local FR = 9
	for f = 1, FR do
		local ang = f / FR * math.pi * 2 + rng:NextNumber() * 0.4
		local dp = rng:NextNumber(-8, 8)
		local cur = crown + V3(0, 0.3 * scale, 0)
		local leafCol = PINE_COLORS[(f % #PINE_COLORS) + 1]
		for k = 1, 5 do
			local pr = math.rad(pitches[k] + dp)
			local dir = V3(math.cos(ang) * math.cos(pr), math.sin(pr), math.sin(ang) * math.cos(pr))
			local len, wd = lens[k] * scale, wids[k] * scale
			local center = cur + dir * (len / 2)
			local cf = CFrame.lookAt(center, center + dir)
			part(model, { Name = "Frond", Size = V3(wd, 0.16, len), CFrame = cf, Color = leafCol, Material = Enum.Material.Grass, CanCollide = false })
			if k <= 4 then
				local sn = part(model, { Name = "Snow", Size = V3(wd * 0.78, 0.14, len * 0.94), CFrame = cf * CF(0, 0.12, 0), Color = SNOWC, Material = Enum.Material.Snow, CanCollide = false })
				sn.CastShadow = false
			end
			cur = cur + dir * len
		end
	end
	finishTree(model, pos, 4)
end

local function makeTuft(pos)
	for i = 1, 5 do
		local a = rng:NextNumber() * 6.28
		local h = 2 + rng:NextNumber() * 1.6
		local c = (i % 2 == 0) and Color3.fromRGB(150, 205, 225) or Color3.fromRGB(232, 244, 255)
		local pr = pyramid(F_MISC, CF(pos + V3(math.cos(a) * 0.5, h * 0.4, math.sin(a) * 0.5)) * CFrame.Angles(math.sin(a) * 0.3, a, -math.cos(a) * 0.3), 0.5, h, c, Enum.Material.SmoothPlastic, "Rumput")
		pr.CastShadow = false
	end
end

local function makeDeadTree(pos, scale, yaw)
	local model = Instance.new("Model")
	model.Name = "DeadTree"
	local Ht = (11 + rng:NextNumber() * 5) * scale
	local base = CF(pos - V3(0, 0.8, 0)) * CFrame.Angles(0, yaw, 0)
	part(model, {
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = V3(Ht, 1.2 * scale, 1.2 * scale),
		CFrame = base * CF(0, Ht / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(70, 56, 48),
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	for i = 1, 4 do
		local a = rng:NextNumber() * 6.28
		local y = Ht * (0.45 + 0.12 * i)
		local p1 = base * CF(0, y, 0)
		local p2 = p1 * CF(math.cos(a) * 3.2 * scale, 2.4 * scale, math.sin(a) * 3.2 * scale)
		beamC(model, p1.Position, p2.Position, 0.5 * scale, Color3.fromRGB(70, 56, 48), Enum.Material.Wood, false, "Branch")
	end
	local cap = blob(model, base * CF(0, Ht, 0), V3(1.6 * scale, 0.7, 1.6 * scale), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
	finishTree(model, pos, 3)
end

local function makeRock(pos, s)
	local m = Instance.new("Model")
	m.Name = "Rock"
	local gray = Color3.fromRGB(104 + rng:NextInteger(-10, 10), 110 + rng:NextInteger(-10, 10), 122 + rng:NextInteger(-10, 10))
	local rot = CFrame.Angles(rng:NextNumber() * 0.4, rng:NextNumber() * 6.28, rng:NextNumber() * 0.4)
	blob(m, CF(pos + V3(0, s * 0.3, 0)) * rot, V3(s * 1.5, s, s * 1.25), gray, Enum.Material.Slate, true, "RockMain")
	blob(m, CF(pos + V3(s * 0.7, s * 0.1, s * 0.3)) * rot, V3(s * 0.8, s * 0.6, s * 0.7), gray, Enum.Material.Slate, false)
	blob(m, CF(pos + V3(-s * 0.6, s * 0.1, -s * 0.4)) * rot, V3(s * 0.7, s * 0.55, s * 0.6), gray, Enum.Material.Slate, false)
	local cap = blob(m, CF(pos + V3(0, s * 0.62, 0)) * rot, V3(s * 1.3, s * 0.5, s * 1.05), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
	CollectionService:AddTag(m, "Rock")
	m.Parent = F_ROCKS
end

local function makeLog(pos, yaw, len)
	local d = V3(math.cos(yaw), 0, math.sin(yaw)) * len
	local p1 = pos + V3(0, 0.6, 0) - d / 2
	local p2 = pos + V3(0, 0.6, 0) + d / 2
	beamC(F_MISC, p1, p2, 1.3, LOG, Enum.Material.Wood, true, "FallenLog")
	local cap = blob(F_MISC, CF(pos + V3(0, 1.2, 0)) * CFrame.Angles(0, -yaw, 0), V3(len * 0.9, 0.7, 1.3), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
end

local function blocked(x, z)
	for _, zn in ipairs(zones) do
		if dist2(x, z, zn.x, zn.z) < zn.r1 + 10 then
			return true
		end
	end
	if dist2(x, z, LAKE.x, LAKE.z) < LAKE_R * 1.6 then
		return true
	end
	if math.abs(x - pathX(z)) < 7 and z > -155 and z < 215 then
		return true
	end
	return false
end

local function scatterNature()
	local count = 0
	for gx = -285, 285, 15 do
		for gz = -285, 285, 15 do
			local x = gx + rng:NextNumber(-6.5, 6.5)
			local z = gz + rng:NextNumber(-6.5, 6.5)
			local chance = math.clamp(0.55 + n2(x, z, 0.02) * 1.4, 0.05, 0.9)
			if rng:NextNumber() < chance and not blocked(x, z) then
				local r = ground(x, z)
				if r and r.Material == Enum.Material.Snow and r.Normal.Y > 0.84 and r.Position.Y > -2 and r.Position.Y < 62 then
					local sc = (0.8 + rng:NextNumber() * 0.7) * (1 - sstep(10, 62, r.Position.Y) * 0.35)
					local nearLake = dist2(x, z, LAKE.x, LAKE.z) < LAKE_R * 3
					local roll = rng:NextNumber()
					if roll < (nearLake and 0.35 or 0.05) then
						makePalm(r.Position, sc, rng:NextNumber() * 6.28)
					elseif roll > 0.95 then
						makeDeadTree(r.Position, sc, rng:NextNumber() * 6.28)
					else
						makePine(r.Position, sc, rng:NextNumber() * 6.28)
					end
					count += 1
					if count % 60 == 0 then
						task.wait()
					end
				end
			end
		end
	end

	local rocks, tries = 0, 0
	while rocks < 120 and tries < 600 do
		tries += 1
		local x, z = rng:NextNumber(-280, 280), rng:NextNumber(-280, 280)
		if not blocked(x, z) then
			local r = ground(x, z)
			if r and (r.Material == Enum.Material.Snow or r.Material == Enum.Material.Rock) and r.Normal.Y > 0.7 and r.Position.Y > -2 then
				makeRock(r.Position, rng:NextNumber(2.5, 8))
				rocks += 1
				if rocks % 30 == 0 then
					task.wait()
				end
			end
		end
	end

	local tufts, tries3 = 0, 0
	while tufts < 160 and tries3 < 700 do
		tries3 += 1
		local x, z = rng:NextNumber(-270, 270), rng:NextNumber(-270, 270)
		if not blocked(x, z) then
			local r = ground(x, z)
			if r and r.Material == Enum.Material.Snow and r.Normal.Y > 0.9 then
				makeTuft(r.Position)
				tufts += 1
				if tufts % 40 == 0 then
					task.wait()
				end
			end
		end
	end

	local logs, tries2 = 0, 0
	while logs < 40 and tries2 < 300 do
		tries2 += 1
		local x, z = rng:NextNumber(-250, 250), rng:NextNumber(-250, 250)
		if not blocked(x, z) then
			local r = ground(x, z)
			if r and r.Material == Enum.Material.Snow and r.Normal.Y > 0.96 then
				makeLog(r.Position, rng:NextNumber() * 6.28, rng:NextNumber(6, 10))
				logs += 1
			end
		end
	end
end

------------------------------------------------------------------ API CAMPFIRE
local function buildCampfire(parent, pos)
	local m = Instance.new("Model")
	m.Name = "Campfire"
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local p = pos + V3(math.cos(a) * 2.7, 0.4, math.sin(a) * 2.7)
		blob(m, CF(p) * CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, rng:NextNumber() * 3), V3(1.6, 1.2, 1.7) * (0.9 + rng:NextNumber() * 0.3), Color3.fromRGB(110, 115, 126), Enum.Material.Slate, true, "Stone")
	end
	part(m, {
		Name = "Ash",
		Shape = Enum.PartType.Cylinder,
		Size = V3(0.25, 4.6, 4.6),
		CFrame = CF(pos + V3(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(30, 28, 28),
		Material = Enum.Material.Slate,
	})
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2 + 0.3
		local dir = V3(math.cos(a), 0, math.sin(a))
		beamC(m, pos + dir * 1.9 + V3(0, 0.3, 0), pos + dir * 0.25 + V3(0, 3.2, 0), 0.6, Color3.fromRGB(70, 46, 30), Enum.Material.Wood, false, "FireLog")
	end

	local fp = part(m, { Name = "FirePart", Size = V3(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = CF(pos + V3(0, 1.5, 0)) })
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 8
	fire.Color = Color3.fromRGB(255, 150, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 70, 10)
	fire.Parent = fp
	addLight(fp, 30, 2.4, Color3.fromRGB(255, 165, 80))

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 90, 96))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 5) })
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Rate = 8
	smoke.Speed = NumberRange.new(3, 5)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Acceleration = V3(0.8, 1.5, 0)
	smoke.Parent = fp
	local ember = Instance.new("ParticleEmitter")
	ember.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60))
	ember.Size = NumberSequence.new(0.25)
	ember.Lifetime = NumberRange.new(1.2, 2.2)
	ember.Rate = 14
	ember.Speed = NumberRange.new(5, 9)
	ember.SpreadAngle = Vector2.new(25, 25)
	ember.LightEmission = 1
	ember.EmissionDirection = Enum.NormalId.Top
	ember.Acceleration = V3(0, 4, 0)
	ember.Parent = fp

	-- tripod + panci
	local apex = pos + V3(0, 5.2, 0)
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2 + 0.5
		beamC(m, pos + V3(math.cos(a) * 3.4, 0, math.sin(a) * 3.4), apex, 0.4, Color3.fromRGB(70, 50, 36), Enum.Material.Wood, false, "Tripod")
	end
	beamC(m, apex, pos + V3(0, 3.7, 0), 0.12, DARK, Enum.Material.Metal, false, "Chain")
	part(m, {
		Name = "Pot",
		Shape = Enum.PartType.Cylinder,
		Size = V3(1.5, 2.1, 2.1),
		CFrame = CF(pos + V3(0, 3.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(38, 38, 42),
		Material = Enum.Material.Metal,
	})
	m:SetAttribute("Lit", true)
	CollectionService:AddTag(m, "Campfire")
	m.Parent = parent
	return m
end

------------------------------------------------------------------ CAMP
local function lampPost(pos, h)
	local m = Instance.new("Model")
	m.Name = "Lentera"
	beamC(m, pos, pos + V3(0, h, 0), 0.5, LOG, Enum.Material.Wood, true, "Pole")
	local lamp = part(m, { Name = "Lamp", Size = V3(1.1, 1.5, 1.1), CFrame = CF(pos + V3(0, h + 0.5, 0)), Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, CanCollide = false })
	addLight(lamp, 22, 1.7)
	local cap = blob(m, CF(pos + V3(0, h + 1.35, 0)), V3(1.9, 0.8, 1.9), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
	m.Parent = F_CAMP
end

local function buildTent(pos, yaw)
	local m = Instance.new("Model")
	m.Name = "Tenda"
	local base = CF(pos) * CFrame.Angles(0, yaw, 0)
	local theta = math.atan2(4.2, 3)
	local L = math.sqrt(3 ^ 2 + 4.2 ^ 2)
	local cloth = Color3.fromRGB(46, 92, 140)
	part(m, { Name = "PanelR", Size = V3(L, 0.25, 8.4), CFrame = base * CF(1.5, 2.1, 0) * CFrame.Angles(0, 0, -theta), Color = cloth, Material = Enum.Material.Fabric })
	part(m, { Name = "PanelL", Size = V3(L, 0.25, 8.4), CFrame = base * CF(-1.5, 2.1, 0) * CFrame.Angles(0, 0, theta), Color = cloth, Material = Enum.Material.Fabric })
	part(m, { Name = "Floor", Size = V3(6, 0.2, 8.4), CFrame = base * CF(0, 0.1, 0), Color = Color3.fromRGB(54, 58, 66), Material = Enum.Material.Fabric, CanCollide = true })
	local top = base * CF(0, 4.25, 0)
	beamC(m, (top * CF(0, 0, -4.4)).Position, (top * CF(0, 0, 4.4)).Position, 0.35, LOG)
	for _, zz in ipairs({ -4.4, 4.4 }) do
		beamC(m, (base * CF(0, 0, zz)).Position, (base * CF(0, 4.3, zz)).Position, 0.35, LOG)
	end
	local cap = blob(m, base * CF(0, 4.35, 0), V3(3.6, 0.9, 8.2), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
	blob(m, base * CF(-0.9, 0.6, 0.6), V3(2.1, 0.8, 5.6), Color3.fromRGB(150, 50, 50), Enum.Material.Fabric, false, "SleepingBag")
	blob(m, base * CF(-0.9, 0.85, -1.9), V3(1.7, 0.55, 1.1), Color3.fromRGB(235, 235, 238), Enum.Material.Fabric, false, "Pillow")
	m.Parent = F_CAMP
end

local function crate(pos, yaw, size)
	size = size or 3
	local base = CF(pos + V3(0, size / 2, 0)) * CFrame.Angles(0, yaw, 0)
	local m = Instance.new("Model")
	m.Name = "Peti"
	part(m, { Name = "Box", Size = V3(size, size, size), CFrame = base, Color = Color3.fromRGB(140, 100, 62), Material = Enum.Material.WoodPlanks, CanCollide = true })
	for _, s in ipairs({ -1, 1 }) do
		part(m, { Size = V3(size + 0.1, 0.3, size + 0.1), CFrame = base * CF(0, s * size * 0.36, 0), Color = Color3.fromRGB(78, 54, 36), Material = Enum.Material.Wood })
	end
	m.Parent = F_CAMP
end

local function barrel(pos)
	local m = Instance.new("Model")
	m.Name = "Drum"
	part(m, { Name = "Barrel", Shape = Enum.PartType.Cylinder, Size = V3(3.2, 2.6, 2.6), CFrame = CF(pos + V3(0, 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(100, 66, 44), Material = Enum.Material.Wood, CanCollide = true })
	for _, y in ipairs({ 0.7, 2.5 }) do
		part(m, { Shape = Enum.PartType.Cylinder, Size = V3(0.25, 2.75, 2.75), CFrame = CF(pos + V3(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(60, 60, 66), Material = Enum.Material.Metal })
	end
	m.Parent = F_CAMP
end

local function workbench(pos, yaw)
	local m = Instance.new("Model")
	m.Name = "Workbench"
	local base = CF(pos) * CFrame.Angles(0, yaw, 0)
	part(m, { Name = "Top", Size = V3(6, 0.6, 2.8), CFrame = base * CF(0, 3.1, 0), Color = Color3.fromRGB(132, 94, 60), Material = Enum.Material.WoodPlanks, CanCollide = true })
	for _, sx in ipairs({ -2.6, 2.6 }) do
		for _, sz in ipairs({ -1.1, 1.1 }) do
			beamC(m, (base * CF(sx, 0, sz)).Position, (base * CF(sx, 2.8, sz)).Position, 0.5, LOG, Enum.Material.Wood, true)
		end
	end
	part(m, { Size = V3(5.4, 0.3, 2.2), CFrame = base * CF(0, 1.2, 0), Color = Color3.fromRGB(110, 78, 50), Material = Enum.Material.WoodPlanks })
	part(m, { Name = "Vise", Size = V3(0.8, 0.9, 0.8), CFrame = base * CF(2.2, 3.85, 0), Color = Color3.fromRGB(70, 74, 80), Material = Enum.Material.Metal })
	part(m, { Size = V3(1.6, 0.25, 0.9), CFrame = base * CF(-1.4, 3.55, 0.2) * CFrame.Angles(0, 0.3, 0), Color = Color3.fromRGB(170, 175, 182), Material = Enum.Material.Metal })
	CollectionService:AddTag(m, "Workbench")
	m.Parent = F_CAMP
end

local function bench(center, tangent)
	local p1 = center - tangent * 2.6 + V3(0, 0.75, 0)
	local p2 = center + tangent * 2.6 + V3(0, 0.75, 0)
	beamC(F_CAMP, p1, p2, 1.4, LOG, Enum.Material.Wood, true, "Bangku")
	local cap = blob(F_CAMP, CF(center + V3(0, 1.45, 0)) * CFrame.Angles(0, -math.atan2(tangent.Z, tangent.X), 0), V3(4.6, 0.6, 1.4), SNOWC, Enum.Material.Snow, false, "Snow")
	cap.CastShadow = false
end

local function fenceRing()
	local half = 28
	local gapC = pathX(CAMP.z + half)
	local function inGap(x, z)
		return z > CAMP.z + half - 2 and math.abs(x - gapC) < 6
	end
	local corners = {
		V3(CAMP.x - half, 0, CAMP.z - half),
		V3(CAMP.x + half, 0, CAMP.z - half),
		V3(CAMP.x + half, 0, CAMP.z + half),
		V3(CAMP.x - half, 0, CAMP.z + half),
	}
	for s = 1, 4 do
		local a, b = corners[s], corners[s % 4 + 1]
		local n = math.floor((b - a).Magnitude / 4.7)
		local prev
		for i = 0, n do
			local p = a:Lerp(b, i / n)
			local gap = inGap(p.X, p.Z)
			local g = gp(p.X, p.Z)
			local top = g + V3(0, 5.6, 0)
			if not gap then
				beamC(F_CAMP, g - V3(0, 0.6, 0), top, 0.9, LOG, Enum.Material.Wood, true, "Tiang")
				local c = blob(F_CAMP, CF(top + V3(0, 0.2, 0)), V3(1.6, 0.8, 1.6), SNOWC, Enum.Material.Snow, false, "Snow")
				c.CastShadow = false
				if prev and not inGap(prev.X, prev.Z) then
					beamB(F_CAMP, prev + V3(0, 4.4, 0), g + V3(0, 4.4, 0), 0.4, WOOD, Enum.Material.WoodPlanks, true, "Rel")
					beamB(F_CAMP, prev + V3(0, 2.2, 0), g + V3(0, 2.2, 0), 0.4, WOOD, Enum.Material.WoodPlanks, true, "Rel")
				end
				prev = g
			else
				prev = nil
			end
		end
	end
	local gx = CAMP.x + gapC
	lampPost(gp(gx - 6.5, CAMP.z + half), 8)
	lampPost(gp(gx + 6.5, CAMP.z + half), 8)
end

local function signPost(pos, lines, w)
	local m = Instance.new("Model")
	m.Name = "Papan"
	beamC(m, pos - V3(0, 0.5, 0), pos + V3(0, 8.4, 0), 0.6, LOG, Enum.Material.Wood, true, "Post")
	for i, text in ipairs(lines) do
		local b = part(m, { Name = "Board", Size = V3(w or 8, 2, 0.35), CFrame = CF(pos + V3(0, 7.2 - (i - 1) * 2.3, 0)), Color = WOOD, Material = Enum.Material.WoodPlanks })
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.Parent = b
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = text
			t.TextScaled = true
			t.Font = Enum.Font.GothamBold
			t.TextColor3 = Color3.fromRGB(255, 244, 225)
			t.Parent = g
		end
	end
	m.Parent = F_MISC
end

local function buildCamp()
	local fireP = gp(CAMP.x - 6, CAMP.z)
	buildCampfire(F_CAMP, fireP)
	for _, a in ipairs({ 0.4, 2.2, 3.8 }) do
		local c = fireP + V3(math.cos(a), 0, math.sin(a)) * 7
		local gc = gp(c.X, c.Z)
		bench(gc, V3(-math.sin(a), 0, math.cos(a)))
	end
	buildTent(gp(CAMP.x - 19, CAMP.z - 10), math.rad(25))
	buildTent(gp(CAMP.x - 19, CAMP.z + 8), math.rad(-15))
	workbench(gp(CAMP.x + 14, CAMP.z - 16), math.rad(-90))
	crate(gp(CAMP.x + 20, CAMP.z - 6), 0.2, 3)
	crate(gp(CAMP.x + 23.2, CAMP.z - 5.4), 0.5, 3)
	crate(gp(CAMP.x + 21.5, CAMP.z - 5.8) + V3(0, 3, 0), 0.9, 2.6)
	barrel(gp(CAMP.x + 22, CAMP.z + 2))
	barrel(gp(CAMP.x + 24.6, CAMP.z + 3.2))
	-- tumpukan kayu bakar
	for i = 0, 2 do
		local p = gp(CAMP.x + 6, CAMP.z - 20 + i * 1.3)
		beamC(F_CAMP, p + V3(-2.2, 0.6, 0), p + V3(2.2, 0.6, 0), 1.1, LOG, Enum.Material.Wood, true, "KayuBakar")
	end
	beamC(F_CAMP, gp(CAMP.x + 6, CAMP.z - 19.4) + V3(-2.2, 1.6, 0), gp(CAMP.x + 6, CAMP.z - 19.4) + V3(2.2, 1.6, 0), 1.1, LOG, Enum.Material.Wood, true, "KayuBakar")
	lampPost(gp(CAMP.x - 14, CAMP.z + 14), 8)
	lampPost(gp(CAMP.x + 14, CAMP.z - 24), 8)
	fenceRing()
	signPost(gp(CAMP.x + 10, CAMP.z + 36), { "CAMP AMAN", "Api unggun = hangat" }, 9)
	marker("Camp", gp(CAMP.x, CAMP.z))
end

------------------------------------------------------------------ PETI LOOT
local function lootChest(pos, yaw, loot)
	local m = Instance.new("Model")
	m.Name = "PetiLoot"
	local base = CF(pos + V3(0, 1, 0)) * CFrame.Angles(0, yaw, 0)
	part(m, { Name = "Base", Size = V3(3.4, 1.8, 2.4), CFrame = base, Color = Color3.fromRGB(116, 76, 44), Material = Enum.Material.WoodPlanks, CanCollide = true })
	part(m, { Name = "Lid", Shape = Enum.PartType.Cylinder, Size = V3(3.4, 2.4, 2.4), CFrame = base * CF(0, 0.9, 0), Color = Color3.fromRGB(128, 84, 50), Material = Enum.Material.Wood })
	for _, sx in ipairs({ -1.1, 1.1 }) do
		part(m, { Size = V3(0.3, 1.9, 2.5), CFrame = base * CF(sx, 0, 0), Color = Color3.fromRGB(60, 60, 66), Material = Enum.Material.Metal })
	end
	part(m, { Name = "Latch", Size = V3(0.5, 0.6, 0.25), CFrame = base * CF(0, 0.7, -1.25), Color = Color3.fromRGB(240, 190, 60), Material = Enum.Material.Metal })
	m:SetAttribute("Loot", loot)
	CollectionService:AddTag(m, "LootChest")
	m.Parent = F_MISC
end

------------------------------------------------------------------ HELIKOPTER
local function buildHeli()
	local g = gp(HELI.x, HELI.z)
	local base = CF(g + V3(0, 3.7, 0)) * CFrame.Angles(math.rad(7), math.rad(28), math.rad(-13))
	local function W(v)
		return base:PointToWorldSpace(v)
	end
	local white = Color3.fromRGB(215, 220, 226)
	part(F_HELI, { Name = "Scorch", Shape = Enum.PartType.Cylinder, Size = V3(0.2, 30, 30), CFrame = CF(g + V3(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(34, 30, 30), Material = Enum.Material.Slate, Transparency = 0.2, CanCollide = false })

	blob(F_HELI, base, V3(8, 7, 15), white, Enum.Material.Metal, true, "Body")
	blob(F_HELI, base * CF(0, -0.6, 0.6), V3(8.25, 1.5, 12.5), Color3.fromRGB(170, 35, 35), Enum.Material.Metal, false, "Stripe")
	local glass = blob(F_HELI, base * CF(0, 0.9, -5), V3(6.2, 4.6, 5.2), Color3.fromRGB(150, 205, 235), Enum.Material.Glass, false, "Glass")
	glass.Transparency = 0.3
	blob(F_HELI, base * CF(0, 3.9, 3), V3(4.5, 2.2, 5), Color3.fromRGB(70, 72, 78), Enum.Material.Metal, false, "Engine")
	beamC(F_HELI, W(V3(0, 1.3, 6)), W(V3(0, 1.9, 18.5)), 1.5, white, Enum.Material.Metal, false, "TailBoom")
	blob(F_HELI, base * CF(0, 4.2, 18.3), V3(0.5, 5.5, 3.2), Color3.fromRGB(170, 35, 35), Enum.Material.Metal, false, "Fin")
	blob(F_HELI, base * CF(0, 2.1, 17.8), V3(5, 0.4, 1.6), white, Enum.Material.Metal, false, "Stabilizer")
	blob(F_HELI, base * CF(0.9, 2.7, 18.6) * CFrame.Angles(0, 0, 0.5), V3(0.3, 3.8, 0.6), DARK, Enum.Material.Metal, false, "TailRotor")
	for _, sx in ipairs({ -3.2, 3.2 }) do
		beamC(F_HELI, W(V3(sx, -4.3, -5.5)), W(V3(sx, -4.4, 5.5)), 0.5, DARK, Enum.Material.Metal, false, "Skid")
		beamC(F_HELI, W(V3(sx, -4.3, -3)), W(V3(sx * 0.8, -2.6, -2.6)), 0.35, DARK, Enum.Material.Metal, false, "Strut")
		beamC(F_HELI, W(V3(sx, -4.3, 3.5)), W(V3(sx * 0.8, -2.6, 3.2)), 0.35, DARK, Enum.Material.Metal, false, "Strut")
	end
	beamC(F_HELI, W(V3(0, 3.4, 0)), W(V3(0, 5.2, 0)), 0.9, DARK, Enum.Material.Metal, false, "Mast")
	blob(F_HELI, base * CF(0, 5.4, 0), V3(1.6, 0.8, 1.6), DARK, Enum.Material.Metal, false, "Hub")
	local bladeColor = Color3.fromRGB(58, 60, 66)
	part(F_HELI, { Name = "BladeA", Size = V3(13, 0.18, 0.9), CFrame = base * CF(6, 5.5, 0) * CFrame.Angles(0, math.rad(20), math.rad(-6)), Color = bladeColor, Material = Enum.Material.Metal, CanCollide = false })
	part(F_HELI, { Name = "BladeB", Size = V3(13, 0.18, 0.9), CFrame = base * CF(-5.5, 5.2, -1.5) * CFrame.Angles(0, math.rad(-15), math.rad(14)), Color = bladeColor, Material = Enum.Material.Metal, CanCollide = false })
	part(F_HELI, { Name = "BladeBroken", Size = V3(5, 0.18, 0.9), CFrame = base * CF(1.2, 4.4, 5) * CFrame.Angles(0, math.rad(70), math.rad(-35)), Color = bladeColor, Material = Enum.Material.Metal, CanCollide = false })
	part(F_HELI, { Name = "Door", Size = V3(0.25, 4, 3.2), CFrame = base * CF(5.6, -0.2, -1) * CFrame.Angles(0, math.rad(-30), 0), Color = white, Material = Enum.Material.Metal })
	local snowTop = blob(F_HELI, base * CF(0, 3.0, 0.5), V3(6.5, 2, 12), SNOWC, Enum.Material.Snow, false, "SnowTop")
	snowTop.CastShadow = false
	blob(F_HELI, base * CF(0, 2.5, 12), V3(1.8, 0.7, 9), SNOWC, Enum.Material.Snow, false, "SnowTail").CastShadow = false

	-- asap & api kecil
	local sp = part(F_HELI, { Name = "SmokePart", Size = V3(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = base * CF(0, 5.3, 3) })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(60, 60, 66))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 9) })
	smoke.Lifetime = NumberRange.new(4, 6)
	smoke.Rate = 9
	smoke.Speed = NumberRange.new(4, 6)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Acceleration = V3(3, 2, 0)
	smoke.Parent = sp
	local fp = part(F_HELI, { Name = "FirePart", Size = V3(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = base * CF(2, 4.2, 4) })
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 5
	fire.Parent = fp
	addLight(fp, 18, 1.6, Color3.fromRGB(255, 150, 70))

	crate(gp(g.X + 11, g.Z + 6), 0.4, 3)
	crate(gp(g.X + 14, g.Z + 7), 1.1, 2.4)
	crate(gp(g.X - 12, g.Z - 6), 2.0, 3)
	barrel(gp(g.X - 10, g.Z + 9))
	lootChest(gp(g.X + 8, g.Z + 12), math.rad(200), "heli")
	-- obor di tiang dekat heli
	lampPost(gp(g.X - 15, g.Z + 14), 7)
	marker("Helikopter", g)
	CollectionService:AddTag(F_HELI, "HeliSite")
end

------------------------------------------------------------------ MENARA PENGAWAS
local function buildTower()
	local g = gp(TOWER.x, TOWER.z)
	local Ht = 24
	local fy = g.Y + Ht + 0.9 -- permukaan lantai atas
	local corners = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
	for _, c in ipairs(corners) do
		beamC(F_TOWER, g + V3(c[1] * 6, -1.5, c[2] * 6), g + V3(c[1] * 4.6, Ht, c[2] * 4.6), 1.5, LOG, Enum.Material.Wood, true, "Kaki")
	end
	for lvl = 1, 3 do
		local y0, y1 = (lvl - 1) * Ht / 3, lvl * Ht / 3
		local s0, s1 = 6 - 1.4 * (y0 / Ht), 6 - 1.4 * (y1 / Ht)
		for _, sg in ipairs({ 1, -1 }) do
			-- sisi Z
			beamC(F_TOWER, g + V3(-s0, y0, sg * s0), g + V3(s1, y1, sg * s1), 0.55, WOOD, Enum.Material.Wood, false, "Brace")
			beamC(F_TOWER, g + V3(s0, y0, sg * s0), g + V3(-s1, y1, sg * s1), 0.55, WOOD, Enum.Material.Wood, false, "Brace")
			beamC(F_TOWER, g + V3(-s1, y1, sg * s1), g + V3(s1, y1, sg * s1), 0.7, LOG, Enum.Material.Wood, false, "Ring")
			-- sisi X
			beamC(F_TOWER, g + V3(sg * s0, y0, -s0), g + V3(sg * s1, y1, s1), 0.55, WOOD, Enum.Material.Wood, false, "Brace")
			beamC(F_TOWER, g + V3(sg * s0, y0, s0), g + V3(sg * s1, y1, -s1), 0.55, WOOD, Enum.Material.Wood, false, "Brace")
			beamC(F_TOWER, g + V3(sg * s1, y1, -s1), g + V3(sg * s1, y1, s1), 0.7, LOG, Enum.Material.Wood, false, "Ring")
		end
	end
	part(F_TOWER, { Name = "Platform", Size = V3(11.4, 0.9, 11.4), CFrame = CF(g.X, g.Y + Ht + 0.45, g.Z), Color = Color3.fromRGB(128, 90, 58), Material = Enum.Material.WoodPlanks, CanCollide = true })

	-- pagar pengaman (celah di sisi selatan untuk tangga)
	local function rail(a, b)
		for _, hgt in ipairs({ 1.4, 2.8 }) do
			beamC(F_TOWER, V3(a.X, fy + hgt, a.Z), V3(b.X, fy + hgt, b.Z), 0.35, WOOD, Enum.Material.Wood, true, "Rail")
		end
	end
	local e = 5.4
	local cx, cz = g.X, g.Z
	rail(V3(cx - e, 0, cz - e), V3(cx + e, 0, cz - e))
	rail(V3(cx - e, 0, cz - e), V3(cx - e, 0, cz + e))
	rail(V3(cx + e, 0, cz - e), V3(cx + e, 0, cz + e))
	rail(V3(cx - e, 0, cz + e), V3(cx - 2.2, 0, cz + e))
	rail(V3(cx + 2.2, 0, cz + e), V3(cx + e, 0, cz + e))
	for _, c in ipairs(corners) do
		beamC(F_TOWER, V3(cx + c[1] * e, fy, cz + c[2] * e), V3(cx + c[1] * e, fy + 8.4, cz + c[2] * e), 0.6, LOG, Enum.Material.Wood, true, "TiangAtap")
	end

	-- atap pelana
	local theta = math.atan2(3, 6.6)
	local Lr = math.sqrt(6.6 ^ 2 + 3 ^ 2)
	for _, sg in ipairs({ 1, -1 }) do
		local cf = CF(cx, fy + 9.9, cz + sg * 3.3) * CFrame.Angles(sg * theta, 0, 0)
		part(F_TOWER, { Name = "Atap", Size = V3(13.5, 0.5, Lr), CFrame = cf, Color = Color3.fromRGB(96, 70, 48), Material = Enum.Material.WoodPlanks })
		local s = part(F_TOWER, { Name = "SaljuAtap", Size = V3(13.7, 0.4, Lr), CFrame = cf * CF(0, 0.42, 0), Color = SNOWC, Material = Enum.Material.Snow, CanCollide = false })
		s.CastShadow = false
	end

	-- lampu
	local lamp = part(F_TOWER, { Name = "Lamp", Size = V3(1.4, 1.4, 1.4), CFrame = CF(cx, fy + 7.4, cz), Color = Color3.fromRGB(255, 205, 130), Material = Enum.Material.Neon, CanCollide = false })
	addLight(lamp, 45, 2.2)
	beamC(F_TOWER, V3(cx, fy + 8.8, cz), lamp.Position, 0.15, DARK, Enum.Material.Metal)

	-- tangga (TrussPart bisa dipanjat)
	local bottom, topY = g.Y - 0.6, fy + 2.2
	local truss = Instance.new("TrussPart")
	truss.Name = "Tangga"
	truss.Anchored = true
	truss.Size = V3(2, topY - bottom, 2)
	truss.CFrame = CF(g.X, (bottom + topY) / 2, g.Z + 6.9)
	truss.Color = Color3.fromRGB(110, 78, 50)
	truss.Material = Enum.Material.Wood
	truss.Parent = F_TOWER

	signPost(gp(g.X + 14, g.Z + 12), { "MENARA PENGAWAS" }, 11)
	marker("Menara", g)
end

------------------------------------------------------------------ DERMAGA DANAU
local function buildDock()
	local gz = gp(LAKE.x + ux * LAKE_R * 1.4, LAKE.z + uz * LAKE_R * 1.4)
	local y = math.max(gz.Y, 0) + 0.8
	local dir = V3(-ux, 0, -uz) -- dari darat menuju tengah danau
	local right = dir:Cross(V3(0, 1, 0))
	local s0, s1 = LAKE_R * 1.4, LAKE_R * 0.4
	local step = 2.1
	local i = 0
	local s = s0
	while s > s1 do
		local p = V3(LAKE.x + ux * s, y, LAKE.z + uz * s)
		part(F_LAKE, { Name = "Papan", Size = V3(5.2, 0.4, 1.9), CFrame = CFrame.lookAt(p, p + dir), Color = Color3.fromRGB(126, 90, 58), Material = Enum.Material.WoodPlanks, CanCollide = true })
		if i % 3 == 0 then
			for _, sg in ipairs({ -1, 1 }) do
				local q = p + right * sg * 2.5
				beamC(F_LAKE, V3(q.X, -8.5, q.Z), V3(q.X, y + 2.2, q.Z), 0.8, LOG, Enum.Material.Wood, true, "Tiang")
			end
			if i % 6 == 0 then
				for _, sg in ipairs({ -1, 1 }) do
					local q = p + right * sg * 2.5
					beamC(F_LAKE, V3(q.X, y + 2.2, q.Z), V3(q.X, y + 2.2, q.Z) + dir * 6.3, 0.3, WOOD, Enum.Material.Wood, false, "Rel")
				end
			end
		end
		i += 1
		s -= step
	end
	local e = V3(LAKE.x + ux * s1, y, LAKE.z + uz * s1)
	lampPost(e + right * 2.6 + V3(0, 0.2, 0), 5)
	signPost(gz + right * 8 + V3(0, 0, 0), { "DANAU BEKU", "Memancing" }, 8)
	marker("Dermaga", e)
end

------------------------------------------------------------------ GUA
local function crystal(parent, pos, h, tilt, color)
	local up = part(parent, { Name = "Kristal", Size = V3(h * 0.4, h, h * 0.4), CFrame = CF(pos) * tilt * CF(0, h / 2, 0), Color = color, Material = Enum.Material.Neon, CanCollide = false })
	local m1 = Instance.new("SpecialMesh")
	m1.MeshType = Enum.MeshType.Pyramid
	m1.Parent = up
	local dn = part(parent, { Name = "KristalBawah", Size = V3(h * 0.4, h * 0.3, h * 0.4), CFrame = CF(pos) * tilt * CF(0, -h * 0.15, 0) * CFrame.Angles(math.pi, 0, 0), Color = color, Material = Enum.Material.Neon, CanCollide = false })
	local m2 = Instance.new("SpecialMesh")
	m2.MeshType = Enum.MeshType.Pyramid
	m2.Parent = dn
	return up
end

local function buildCave()
	local E = V3(CAVE.x, caveY, CAVE.z)
	for t = 14, 50, 4 do
		Terrain:FillBall(E + CAVE_DIR * t + V3(0, 7, 0), 7.4, Enum.Material.Air)
	end
	local chamber = E + CAVE_DIR * 60 + V3(0, 10, 0)
	Terrain:FillBall(chamber, 12, Enum.Material.Air)
	Terrain:FillBall(E + CAVE_DIR * 54 + V3(0, 8.5, 0), 9, Enum.Material.Air)

	-- batu pagar mulut gua
	local side = CAVE_DIR:Cross(V3(0, 1, 0)).Unit
	for _, sg in ipairs({ -1, 1 }) do
		for k = 1, 3 do
			local p = E + CAVE_DIR * (4 + k * 3.2) + side * sg * (8.5 + k * 0.4)
			local r = ground(p.X, p.Z)
			if r then
				makeRock(r.Position, 4.5 - k * 0.5)
			end
		end
	end
	-- rangka kayu mulut gua
	local fz = E + CAVE_DIR * 11
	local lp, rp = gp(fz.X + side.X * 7, fz.Z + side.Z * 7), gp(fz.X - side.X * 7, fz.Z - side.Z * 7)
	for _, p in ipairs({ lp, rp }) do
		beamC(F_CAVE, p - V3(0, 0.6, 0), p + V3(0, 11, 0), 1.2, LOG, Enum.Material.Wood, true, "TiangGua")
		local tp = part(F_CAVE, { Name = "Obor", Size = V3(0.8, 1.2, 0.8), CFrame = CF(p + V3(0, 7.8, 0)), Color = Color3.fromRGB(255, 190, 110), Material = Enum.Material.Neon, CanCollide = false })
		addLight(tp, 26, 1.8)
		local fr = Instance.new("Fire")
		fr.Size = 3
		fr.Heat = 4
		fr.Parent = tp
	end
	beamC(F_CAVE, lp + V3(0, 10.6, 0), rp + V3(0, 10.6, 0), 1.2, LOG, Enum.Material.Wood, true, "BalokGua")
	signPost(gp(E.X + side.X * 15, E.Z + side.Z * 15), { "GUA KRISTAL", "Waspada gelap" }, 9)

	-- isi ruang gua
	local floorR = Workspace:Raycast(chamber, V3(0, -40, 0), rayParams)
	local floorY = floorR and floorR.Position.Y or (chamber.Y - 12)
	local cols = { Color3.fromRGB(110, 205, 255), Color3.fromRGB(140, 170, 255), Color3.fromRGB(120, 235, 240) }
	for i = 1, 14 do
		local a = rng:NextNumber() * 6.28
		local rr = rng:NextNumber(4, 10)
		local px, pz = chamber.X + math.cos(a) * rr, chamber.Z + math.sin(a) * rr
		local r = Workspace:Raycast(V3(px, chamber.Y + 1, pz), V3(0, -30, 0), rayParams)
		if r then
			local c = crystal(F_CAVE, r.Position - V3(0, 0.3, 0), rng:NextNumber(2.5, 6), CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber() * 6.28, rng:NextNumber(-0.35, 0.35)), cols[rng:NextInteger(1, #cols)])
			if i % 3 == 0 then
				addLight(c, 24, 1.4, Color3.fromRGB(110, 200, 255))
			end
		end
	end
	for i = 1, 6 do -- kristal sepanjang lorong
		local t = 16 + i * 6
		local p = E + CAVE_DIR * t + side * (i % 2 == 0 and 5 or -5)
		local r = Workspace:Raycast(V3(p.X, E.Y + 9, p.Z), V3(0, -20, 0), rayParams)
		if r then
			local c = crystal(F_CAVE, r.Position - V3(0, 0.3, 0), rng:NextNumber(1.8, 3.4), CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3)), cols[1])
			if i % 2 == 0 then
				addLight(c, 18, 1.1, Color3.fromRGB(110, 200, 255))
			end
		end
	end
	local cp = V3(chamber.X + CAVE_DIR.X * 6, floorY, chamber.Z + CAVE_DIR.Z * 6)
	lootChest(cp, math.atan2(-CAVE_DIR.X, -CAVE_DIR.Z), "cave")
	marker("Gua", E)
end

------------------------------------------------------------------ AREA SERIGALA, SPAWN, DINDING BATAS
local function buildWolfDen()
	local g = gp(WOLF.x, WOLF.z)
	for i = 1, 6 do
		local a = i / 6 * 6.28
		local p = gp(g.X + math.cos(a) * 12, g.Z + math.sin(a) * 12)
		makeRock(p, rng:NextNumber(4, 6.5))
	end
	for i = 1, 3 do
		local a = rng:NextNumber() * 6.28
		local p = gp(g.X + math.cos(a) * 7, g.Z + math.sin(a) * 7)
		makeLog(p, rng:NextNumber() * 6.28, 8)
	end
	signPost(gp(g.X + 22, g.Z + 6), { "AREA BERBURU", "Serigala!" }, 9)
	marker("WolfDen", g)
end

local function buildSpawn()
	local g = gp(SPAWN.x, SPAWN.z)
	local sp = Instance.new("SpawnLocation")
	sp.Name = "SpawnUtama"
	sp.Anchored = true
	sp.Neutral = true
	sp.CanCollide = false
	sp.Transparency = 1
	sp.Size = V3(12, 1, 12)
	sp.Duration = 0
	sp.CFrame = CF(g + V3(0, 0.5, 0))
	sp.Parent = map
	signPost(gp(SPAWN.x + 12, SPAWN.z - 12), { "FROSTBOUND", "CAMP ⬆ 70m" }, 9)
	signPost(gp(pathX(100) + 9, 100), { "⬆ Helikopter", "➡ Menara & Danau", "⬅ Berburu & Gua" }, 10)
	marker("Spawn", g)
end

local function boundaryWalls()
	local f = folder("BatasMap")
	local t, h = 4, 600
	local span = MAP_HALF * 2 + 20
	local function wall(pos, size)
		part(f, { Name = "Batas", Size = size, CFrame = CF(pos), Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false })
	end
	wall(V3(MAP_HALF, 150, 0), V3(t, h, span))
	wall(V3(-MAP_HALF, 150, 0), V3(t, h, span))
	wall(V3(0, 150, MAP_HALF), V3(span, h, t))
	wall(V3(0, 150, -MAP_HALF), V3(span, h, t))
end

------------------------------------------------------------------ MAIN
local function main()
	generateTerrain()
	styleWorld()
	scatterNature()
	task.wait()
	buildCamp()
	task.wait()
	buildHeli()
	buildTower()
	buildDock()
	task.wait()
	buildCave()
	buildWolfDen()
	buildSpawn()
	boundaryWalls()
end

local ok, err = pcall(main)
if not ok then
	warn("[Frostbound] Gagal membuat map: " .. tostring(err))
end

Workspace:SetAttribute("MapReady", true)
task.wait(2) -- beri waktu GameSystems menyambungkan event pemain
Players.CharacterAutoLoads = true
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(function()
		p:LoadCharacter()
	end)
end
