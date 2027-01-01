-- Круг 1 — «Преддверие: Пустошь забытых сладостей».
-- Весь уровень строится кодом из примитивов: стартовый остров, вафельные мостики,
-- бисквитный уступ, рассыпающиеся пряничные плитки, карамельная арка с ветром,
-- парящие крошки (полётный участок), пряничный водопад с финишем и комната спуска.
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Palette = Config.Palette
local M = Enum.Material

local Circle1 = {}

-- ============================================================
--  Освещение, туман, солнце, нижний туман вместо бездны
-- ============================================================

local function setupLighting(world, WB)
	Lighting.ClockTime = 18.7
	Lighting.GeographicLatitude = 0
	Lighting.Brightness = 2.1
	Lighting.Ambient = Color3.fromRGB(86, 68, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(96, 74, 108)
	Lighting.FogColor = Palette.Fog
	Lighting.FogStart = 40
	Lighting.FogEnd = 230
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.7
	Lighting.EnvironmentSpecularScale = 0.15

	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			child:Destroy()
		end
	end
	local atmo = Instance.new("Atmosphere")
	atmo.Density = 0.32
	atmo.Offset = 0.12
	atmo.Color = Color3.fromRGB(128, 80, 108)
	atmo.Decay = Color3.fromRGB(62, 32, 52)
	atmo.Glare = 0.25
	atmo.Haze = 1.4
	atmo.Parent = Lighting

	-- Огромное багровое солнце на горизонте
	local sun = WB.ball(world, Vector3.new(0, 105, -540), 96, Color3.fromRGB(255, 146, 96), M.Neon)
	sun.Name = "BigSun"
	WB.decor(sun)
	local halo = WB.ball(world, Vector3.new(0, 105, -548), 150, Color3.fromRGB(255, 120, 90), M.Neon, { Transparency = 0.72 })
	halo.Name = "SunHalo"
	WB.decor(halo)

	-- Нижний туман (в него «падают» — и возвращаются на чекпоинт)
	local mist = WB.plat(world, 5, 0, -40, 560, 460, Palette.Mist, M.SmoothPlastic, {
		thickness = 1,
		Transparency = 0.42,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Name = "BottomMist",
	})
	mist.CastShadow = false
end

-- ============================================================
--  Декоративные элементы круга 1
-- ============================================================

local function candyCane(parent, x, baseY, z, height, WB, colorA, colorB)
	local segments = 5
	local segH = height / segments
	for i = 0, segments - 1 do
		local c = (i % 2 == 0) and colorA or colorB
		local seg = WB.cyl(parent, Vector3.new(x, baseY + segH * (i + 0.5), z), segH, 1.3, c, M.SmoothPlastic)
		WB.decor(seg)
	end
	local hook = WB.cyl(parent, Vector3.new(x + 1.1, baseY + height + 0.4, z), 2.6, 1.3, colorA, M.SmoothPlastic, CFrame.Angles(0, 0, math.rad(25)))
	WB.decor(hook)
end

local function caramelArch(parent, centerX, baseY, z, radius, WB)
	local segs = 7
	local arcSegLen = math.pi * radius / segs + 0.25
	local arcCenterY = baseY + radius * 0.55

	for i = 0, segs - 1 do
		local a = math.pi * (i + 0.5) / segs
		local px = centerX + radius * math.cos(a)
		local py = arcCenterY + radius * math.sin(a)
		local seg = WB.box(parent, Vector3.new(px, py, z), Vector3.new(arcSegLen, 1.8, 2.0), Palette.Caramel, M.SmoothPlastic, CFrame.Angles(0, 0, a - math.pi * 0.5))
		WB.decor(seg)
	end

	for _, side in ipairs({ -1, 1 }) do
		local postH = arcCenterY - baseY
		if postH > 0.5 then
			local post = WB.cyl(parent, Vector3.new(centerX + radius * side, baseY + postH * 0.5, z), postH, 2.2, Palette.CaramelDark, M.SmoothPlastic)
			WB.decor(post)
		end
		local drop = WB.ball(parent, Vector3.new(centerX + radius * side, arcCenterY, z), 2.4, Palette.Icing, M.SmoothPlastic)
		WB.decor(drop)
	end

	for i = 1, 5 do
		local a = math.pi * i / 6
		local drip = WB.ball(parent, Vector3.new(centerX + radius * math.cos(a), arcCenterY + radius * math.sin(a) + 0.4, z + 0.9), 1.3, Palette.Icing, M.SmoothPlastic)
		WB.decor(drip)
	end
end

local function buildWaterfall(deco, WB)
	local z = -98.5

	for _, x in ipairs({ -10, 12 }) do
		local col = WB.box(deco, Vector3.new(x, 36, z), Vector3.new(3, 18, 4), Palette.Ginger, M.SmoothPlastic)
		WB.decor(col)
		local cap = WB.box(deco, Vector3.new(x, 45.5, z), Vector3.new(4, 2, 5), Palette.Icing, M.SmoothPlastic)
		WB.decor(cap)
	end
	local beam = WB.box(deco, Vector3.new(1, 45.5, z), Vector3.new(24, 2.6, 4.5), Palette.GingerDark, M.SmoothPlastic)
	WB.decor(beam)
	local beamTop = WB.box(deco, Vector3.new(1, 44.2, z + 0.5), Vector3.new(21, 1.4, 3.0), Palette.Icing, M.SmoothPlastic)
	WB.decor(beamTop)

	-- Полупрозрачные струи карамели
	local streams = {
		{ -5.0, 5.5, Palette.Caramel, 0.30 },
		{ 0.0, 7.0, Color3.fromRGB(210, 126, 52), 0.25 },
		{ 5.0, 5.5, Palette.Caramel, 0.30 },
		{ 8.5, 2.2, Palette.Icing, 0.40 },
	}
	for _, s in ipairs(streams) do
		local sheet = WB.box(deco, Vector3.new(1 + s[1], 34, z + 1.6), Vector3.new(s[2], 22, 0.5), s[3], M.Neon, CFrame.new(), { Transparency = s[4] })
		WB.decor(sheet)
		sheet.CastShadow = false
	end

	-- Падающие капли карамели
	local dripPart = WB.box(deco, Vector3.new(1, 43.6, z + 2.2), Vector3.new(20, 0.4, 0.4), Palette.Caramel, M.SmoothPlastic, CFrame.new(), { Transparency = 1 })
	WB.decor(dripPart)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "CaramelDrops"
	emitter.Rate = 36
	emitter.Lifetime = NumberRange.new(1.2, 1.8)
	emitter.Speed = NumberRange.new(4, 9)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Acceleration = Vector3.new(0, -28, 0)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.LightEmission = 0.4
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 0.8),
	})
	emitter.Color = ColorSequence.new(Palette.Caramel, Palette.CandyGold)
	emitter.Parent = dripPart
end

-- ============================================================
--  Сборка круга
-- ============================================================

function Circle1.build(env)
	local WB = env.builder
	local world = env.world
	local level = env.level
	local candy = env.candy

	setupLighting(world, WB)

	local platforms = Instance.new("Folder")
	platforms.Name = "Platforms"
	platforms.Parent = world

	local deco = Instance.new("Folder")
	deco.Name = "Decor"
	deco.Parent = world

	local windFolder = Instance.new("Folder")
	windFolder.Name = "WindZones"
	windFolder.Parent = workspace

	local streakFolder = Instance.new("Folder")
	streakFolder.Name = "WindStreaks"
	streakFolder.Parent = world

	-- Точка появления игрока
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "StartSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, 21.5, 44)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanTouch = false
	spawn.CanQuery = false
	spawn.Parent = world

	-- ===== Стартовый остров =====
	WB.plat(platforms, 20, 0, 40, 30, 26, Palette.Biscuit, M.SmoothPlastic, { name = "StartIsland" })
	WB.sign(deco, Vector3.new(0, 22.4, 31.5), Vector3.new(11, 2.6, 0.5), "КРУГ 1 · ПРЕДДВЕРИЕ", Palette.GingerDark, Palette.Icing, math.pi)
	candyCane(deco, -6, 20, 50.5, 8, WB, Palette.CandyPink, Palette.Icing)
	candyCane(deco, 6.5, 20, 50.5, 8, WB, Palette.CandyMint, Palette.Icing)
	candyCane(deco, -12.5, 20, 41, 6.5, WB, Palette.CandyLilac, Palette.Icing)
	candyCane(deco, 12.5, 20, 36, 7, WB, Palette.CandyPink, Palette.Icing)
	WB.deadTree(deco, -11, 20, 48, 12, nil, 11)
	WB.deadTree(deco, 11.5, 20, 46, 10.5, nil, 12)
	WB.deadTree(deco, 12.5, 20, 31, 8, nil, 13)
	WB.deadTree(deco, -12, 20, 33, 9, nil, 14)

	-- Парящие фантики (декор)
	local wrappers = {
		{ Vector3.new(-7, 25, 37), 0.4, 0.3 },
		{ Vector3.new(8, 26.5, 42), -0.3, 0.5 },
		{ Vector3.new(4, 24.5, 29), 0.5, -0.4 },
		{ Vector3.new(-9, 27, 27), -0.5, 0.2 },
	}
	for i, w in ipairs(wrappers) do
		local wrap = WB.box(deco, w[1], Vector3.new(1.8, 0.08, 1.1), (i % 2 == 0) and Palette.CandyPink or Palette.CandyLilac, M.SmoothPlastic, CFrame.Angles(w[2], i * 0.9, w[3]), { Transparency = 0.3 })
		WB.decor(wrap)
	end

	level.addCheckpoint(deco, 1, Vector3.new(0, 20, 44))

	-- ===== Вафельные мостики =====
	WB.plat(platforms, 20, -4, 25.5, 6, 5, Palette.Wafer, M.SmoothPlastic, { name = "WaferBridge1" })
	WB.plat(platforms, 20, -4, 19.5, 6, 5, Palette.Wafer, M.SmoothPlastic, { name = "WaferBridge2" })

	-- ===== Бисквитный уступ (чекпоинт 2) =====
	WB.plat(platforms, 20.5, -4, 11, 14, 12, Palette.BiscuitLight, M.SmoothPlastic, { name = "BiscuitLedge" })
	level.addCheckpoint(deco, 2, Vector3.new(-4, 20.5, 11))

	-- ===== Рассыпающиеся пряничные плитки =====
	local tiles = {
		{ 1, 20.8, 0.5 },
		{ 6, 21.0, -8 },
		{ 1, 21.2, -16.5 },
		{ -5, 21.4, -25 },
		{ -1, 21.6, -33.5 },
	}
	for i, t in ipairs(tiles) do
		local tile = WB.plat(platforms, t[2], t[1], t[3], 6, 6, Palette.Ginger, M.SmoothPlastic, { name = "CrumbleTile" .. i })
		-- глазурная нашивка сверху (декор)
		local icing = WB.box(deco, Vector3.new(t[1], t[2] + 0.06, t[3]), Vector3.new(4.4, 0.12, 1.0), Palette.Icing, M.SmoothPlastic, CFrame.Angles(0, (i * 0.7) % 1.5 - 0.75, 0))
		WB.decor(icing)
		env.crumble.bind(tile, 1.5, 4.0)
	end

	-- ===== Карамельная арка (чекпоинт 3) =====
	WB.plat(platforms, 22, -1, -42, 20, 16, Palette.Biscuit, M.SmoothPlastic, { name = "CaramelArchIsland" })
	level.addCheckpoint(deco, 3, Vector3.new(-1, 22, -40))
	caramelArch(deco, -1, 22, -48.5, 8.0, WB)
	WB.sign(deco, Vector3.new(-1, 37.0, -48.5), Vector3.new(10, 2.2, 0.5), "ДАЛЬШЕ — ТОЛЬКО ПОЛЁТ", Palette.GingerDark, Palette.Icing, math.pi)

	-- ===== Парящие бисквитные крошки (полётный участок) =====
	WB.plat(platforms, 23.5, 2, -57, 7, 7, Palette.BiscuitLight, M.SmoothPlastic, { name = "CrumbF1" })
	WB.plat(platforms, 25.5, 11, -66, 6, 6, Palette.BiscuitLight, M.SmoothPlastic, { name = "CrumbF2" })
	WB.plat(platforms, 27, 1, -76, 8, 7, Palette.Biscuit, M.SmoothPlastic, { name = "CrumbF3" })
	level.addCheckpoint(deco, 4, Vector3.new(1, 27, -75))

	-- ===== Пряничный водопад (чекпоинт 5 и финиш) =====
	WB.plat(platforms, 27.5, 1, -91, 26, 20, Palette.Biscuit, M.SmoothPlastic, { name = "WaterfallPlatform" })
	level.addCheckpoint(deco, 5, Vector3.new(1, 27.5, -84))
	buildWaterfall(deco, WB)
	level.createFinishPad(deco, Vector3.new(1, 27.5, -95.5), 4.0)

	-- ===== Комната «Спуск» (заглушка перед кругом 2) =====
	WB.plat(platforms, 15, 1, -112, 24, 18, Palette.GingerDark, M.SmoothPlastic, { name = "DescentPlatform" })
	for _, cx in ipairs({ -9, 11 }) do
		for _, cz in ipairs({ -104, -120 }) do
			local col = WB.cyl(platforms, Vector3.new(cx, 19, cz), 8, 2.4, Palette.Ginger, M.SmoothPlastic)
			WB.decor(col)
		end
	end
	WB.sign(platforms, Vector3.new(1, 19.5, -117.5), Vector3.new(18, 4, 0.6), "КРУГ 2 · ВИХРЬ КАРАМЕЛЬНЫХ БУРЬ\n(скоро)", Palette.GingerDark, Palette.CandyGold, math.pi)
	level.addReturnPad(platforms, Vector3.new(1, 15, -116))

	-- ===== Конфетки =====
	local candyFolder = Instance.new("Folder")
	candyFolder.Name = "Candies"
	candyFolder.Parent = world

	local regular = {
		{ Vector3.new(-4, 24.3, 11), Palette.CandyPink },
		{ Vector3.new(1, 24.5, 0.5), Palette.CandyMint },
		{ Vector3.new(6, 24.7, -8), Palette.CandyLilac },
		{ Vector3.new(-5, 25.1, -25), Palette.CandyGold },
		{ Vector3.new(-1, 25.7, -42), Palette.CandyPink },
		{ Vector3.new(2, 27.2, -57), Palette.CandyMint },
		{ Vector3.new(1, 30.7, -76), Palette.CandyLilac },
	}
	for _, cd in ipairs(regular) do
		candy.create(candyFolder, cd[1], "regular", cd[2])
	end
	-- Круговая конфета №1 — «Искра Радуги» (за аркой, добраться можно только полётом)
	candy.create(candyFolder, Vector3.new(15, 28.8, -44), "circle", Palette.CandyGold)

	-- ===== Ветер пустоши =====
	local streaks = {}

	local function addWindZone(center, size, dirX, dirZ, accel, period, duty, phase)
		local zone = Instance.new("Part")
		zone.Name = "WindZone"
		zone.Anchored = true
		zone.CanCollide = false
		zone.CanTouch = false
		zone.CanQuery = false
		zone.Transparency = 1
		zone.Size = size
		zone.CFrame = CFrame.new(center)
		zone:SetAttribute("IsWindZone", true)
		zone:SetAttribute("WindX", dirX)
		zone:SetAttribute("WindZ", dirZ)
		zone:SetAttribute("Accel", accel)
		zone:SetAttribute("Period", period)
		zone:SetAttribute("Duty", duty)
		zone:SetAttribute("Phase", phase)
		zone.Parent = windFolder

		local dir = Vector3.new(dirX, 0, dirZ)
		if dir.Magnitude < 0.001 then
			dir = Vector3.new(1, 0, 0)
		end
		dir = dir.Unit
		local radius = math.max(size.X, size.Z) * 0.5
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		local rng = Random.new(math.floor(math.abs(center.X * 13 + center.Z * 7 + center.Y * 3)) + 17)

		for i = 1, 16 do
			local s = Instance.new("Part")
			s.Name = "WindStreak"
			s.Anchored = true
			s.CanCollide = false
			s.CanTouch = false
			s.CanQuery = false
			s.CastShadow = false
			s.Material = M.Neon
			s.Color = Color3.fromRGB(214, 200, 232)
			s.Size = Vector3.new(0.16, 0.16, 6.0)
			s.Transparency = 0.92
			s.Parent = streakFolder

			table.insert(streaks, {
				part = s,
				dir = dir,
				perp = perp,
				center = center,
				radius = radius,
				u = rng:NextNumber(),
				side = (rng:NextNumber() - 0.5) * size.X * 0.72,
				up = (rng:NextNumber() - 0.5) * size.Y * 0.62,
				speed = rng:NextNumber(24, 36),
				period = period,
				duty = duty,
				phase = phase,
			})
		end
	end

	-- Зона А: у карамельной арки и круговой конфеты (сдувает вправо, в сторону +X)
	addWindZone(Vector3.new(5, 26, -44), Vector3.new(34, 18, 22), 1, 0, 26, 5.0, 0.4, 0.0)
	-- Зона Б: между парящими крошками F2 и F3 (сдувает влево, в сторону -X)
	addWindZone(Vector3.new(6, 29, -71), Vector3.new(24, 18, 20), -1, 0, 22, 6.0, 0.35, 1.2)

	RunService.Heartbeat:Connect(function(dt)
		local t = os.clock()
		for _, s in ipairs(streaks) do
			s.u = (s.u + s.speed * dt / (2 * s.radius)) % 1
			local pos = s.center + s.perp * s.side + Vector3.new(0, s.up, 0) + s.dir * ((s.u * 2 - 1) * s.radius)
			local p = s.part
			p.CFrame = CFrame.lookAt(pos, pos + s.dir)
			local gust = ((t + s.phase) % s.period) < s.period * s.duty
			p.Transparency = gust and 0.28 or 0.94
		end
	end)
end

return Circle1
