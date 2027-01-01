-- Конфетки: создание, вращение, сбор игроком, уведомления и сброс.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Palette = Config.Palette

local CandyService = {}

local candies = {}
local remote = nil
local idCounter = 0

function CandyService.init(remoteEvent)
	remote = remoteEvent

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for _, c in ipairs(candies) do
			if not c.collected then
				local bob = math.sin(t * 1.8 + c.phase) * (c.kind == "circle" and 0.6 or 0.4)
				local center = c.basePos + Vector3.new(0, bob, 0)
				local spin = t * (c.kind == "circle" and 2.4 or 1.6) + c.phase
				c.part.CFrame = CFrame.new(center) * CFrame.Angles(0, spin, 0)
				if c.core then
					c.core.CFrame = CFrame.new(center) * CFrame.Angles(0, -spin * 1.4, spin * 0.5)
				end
			end
		end
	end)
end

function CandyService.fire(player, kind, ...)
	if remote then
		remote:FireClient(player, kind, ...)
	end
end

function CandyService.create(parent, pos, kind, color)
	idCounter += 1
	local c = {
		id = idCounter,
		kind = kind,
		basePos = pos,
		phase = idCounter * 1.37,
		collected = false,
		color = color,
	}

	local isCircle = kind == "circle"
	local diameter = isCircle and 3.2 or 2.2

	local candy = Instance.new("Part")
	candy.Name = isCircle and "CircleCandy" or "Candy"
	candy.Shape = Enum.PartType.Ball
	candy.Size = Vector3.new(diameter, diameter, diameter)
	candy.Position = pos
	candy.Anchored = true
	candy.CanCollide = false
	candy.CanTouch = true
	candy.CanQuery = false
	candy.CastShadow = false
	candy.Material = Enum.Material.Neon
	candy.Color = color
	if isCircle then
		candy.Transparency = 0.35
	end
	candy.Parent = parent
	c.part = candy

	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = isCircle and 3 or 1.3
	light.Range = isCircle and 16 or 9
	light.Parent = candy
	c.light = light

	if isCircle then
		-- Яркое радужное ядро внутри «Искры Радуги»
		local core = Instance.new("Part")
		core.Name = "Core"
		core.Shape = Enum.PartType.Ball
		core.Size = Vector3.new(1.6, 1.6, 1.6)
		core.Position = pos
		core.Anchored = true
		core.CanCollide = false
		core.CanTouch = false
		core.CanQuery = false
		core.CastShadow = false
		core.Material = Enum.Material.Neon
		core.Color = Palette.NeonPink
		core.Parent = parent
		c.core = core

		-- Искры вокруг круговой конфеты
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "Sparkles"
		sparkles.Rate = 20
		sparkles.Lifetime = NumberRange.new(0.5, 1.0)
		sparkles.Speed = NumberRange.new(1.5, 4.0)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.LightEmission = 0.8
		sparkles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkles.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparkles.Color = ColorSequence.new(Palette.CandyGold, Palette.NeonPink)
		sparkles.Parent = candy
		c.emitter = sparkles
	end

	candy.Touched:Connect(function(hit)
		if c.collected then return end
		local character = hit.Parent
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end
		CandyService.collect(c, player)
	end)

	table.insert(candies, c)
	return c
end

function CandyService.collect(c, player)
	if c.collected then return end
	c.collected = true
	c.part.CanTouch = false
	c.part.Transparency = 1
	if c.core then c.core.Transparency = 1 end
	if c.light then c.light.Enabled = false end
	if c.emitter then c.emitter.Enabled = false end

	if c.kind == "circle" then
		local newValue = (player:GetAttribute("CircleCandies") or 0) + 1
		player:SetAttribute("CircleCandies", newValue)
		player:SetAttribute("HasSparkCandy", true)
		CandyService.fire(player, "toast", "КРУГОВАЯ КОНФЕТА №1 — «Искра Радуги»!", 3.2)
	else
		local newValue = (player:GetAttribute("Candies") or 0) + 1
		player:SetAttribute("Candies", newValue)
		local total = Config.World.TotalRegularCandies
		CandyService.fire(player, "toast", "Конфетка! " .. newValue .. " / " .. total, 1.4)
	end
end

function CandyService.resetAll()
	for _, c in ipairs(candies) do
		c.collected = false
		c.part.CanTouch = true
		c.part.Transparency = (c.kind == "circle") and 0.35 or 0
		if c.core then c.core.Transparency = 0 end
		if c.light then c.light.Enabled = true end
		if c.emitter then c.emitter.Enabled = true end
	end
end

return CandyService
