-- Логика круга: чекпоинты, возврат после падения в туман, финиш и рестарт.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Palette = Config.Palette

local LevelService = {}

local remote = nil
local candyServiceRef = nil
local checkpoints = {} -- [index] = Vector3 (центр верхней поверхности)
local playerCheckpoint = {} -- [Player] = index
local fallCooldown = {} -- [Player] = os.clock()
local completed = {} -- [Player] = bool

function LevelService.init(remoteEvent, candyService)
	remote = remoteEvent
	candyServiceRef = candyService

	-- Проверка падения в туман
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp.Position.Y < Config.World.FallY then
				if (fallCooldown[player] or 0) < now then
					fallCooldown[player] = now + 1.0
					LevelService.teleport(player, LevelService.getSpawnCFrame(player))
					LevelService.notify(player, "toast", "Ой! Упала в туман — возвращаемся на остров", 2.0)
				end
			end
		end
	end)
end

function LevelService.notify(player, kind, ...)
	if remote then
		remote:FireClient(player, kind, ...)
	end
end

function LevelService.getSpawnCFrame(player)
	local idx = playerCheckpoint[player] or 1
	local pos = checkpoints[idx] or Config.World.SpawnPosition
	return CFrame.new(pos + Vector3.new(0, 4.5, 0))
end

function LevelService.teleport(player, cf)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	hrp.CFrame = cf
end

-- Светящаяся площадка-чекпоинт.
function LevelService.addCheckpoint(parent, index, position)
	checkpoints[index] = position

	local pad = Instance.new("Part")
	pad.Name = "Checkpoint_" .. index
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.3, 5, 5)
	pad.CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanTouch = true
	pad.CanQuery = false
	pad.CastShadow = false
	pad.Material = Enum.Material.Neon
	pad.Color = Color3.fromRGB(150, 110, 210)
	pad.Transparency = 0.25
	pad.Parent = parent

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 130, 240)
	light.Brightness = 1.1
	light.Range = 10
	light.Parent = pad

	pad.Touched:Connect(function(hit)
		local character = hit.Parent
		if not character then return end
		if not character:FindFirstChildOfClass("Humanoid") then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end
		LevelService.reachCheckpoint(player, index)
	end)

	return pad
end

function LevelService.reachCheckpoint(player, index)
	local current = playerCheckpoint[player] or 1
	if index > current then
		playerCheckpoint[player] = index
		player:SetAttribute("Checkpoint", index)
		LevelService.notify(player, "toast", "Контрольная точка " .. index .. " из 5", 1.6)
	end
end

-- Финишная площадка круга.
function LevelService.createFinishPad(parent, position, radius)
	local pad = Instance.new("Part")
	pad.Name = "FinishPad"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.35, radius * 2, radius * 2)
	pad.CFrame = CFrame.new(position + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanTouch = true
	pad.CanQuery = false
	pad.CastShadow = false
	pad.Material = Enum.Material.Neon
	pad.Color = Palette.NeonPink
	pad.Transparency = 0.15
	pad.Parent = parent

	local light = Instance.new("PointLight")
	light.Color = Palette.NeonPink
	light.Brightness = 2.5
	light.Range = 18
	light.Parent = pad

	pad.Touched:Connect(function(hit)
		local character = hit.Parent
		if not character then return end
		if not character:FindFirstChildOfClass("Humanoid") then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end
		LevelService.complete(player)
	end)

	return pad
end

function LevelService.complete(player)
	if completed[player] then return end
	completed[player] = true
	player:SetAttribute("Circle1Complete", true)

	local candies = player:GetAttribute("Candies") or 0
	local circleCandies = player:GetAttribute("CircleCandies") or 0
	LevelService.notify(player, "levelComplete", candies, Config.World.TotalRegularCandies, circleCandies, Config.World.TotalCircleCandies)

	task.delay(1.6, function()
		if player.Parent and player.Character then
			LevelService.teleport(player, CFrame.new(Config.World.DescentPosition))
			LevelService.notify(player, "toast", "Спуск ко второму кругу...", 2.6)
		end
	end)
end

-- Синяя площадка «начать круг заново» в комнате спуска.
function LevelService.addReturnPad(parent, position)
	local pad = Instance.new("Part")
	pad.Name = "ReturnPad"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.35, 7, 7)
	pad.CFrame = CFrame.new(position + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanTouch = true
	pad.CanQuery = false
	pad.CastShadow = false
	pad.Material = Enum.Material.Neon
	pad.Color = Color3.fromRGB(120, 200, 255)
	pad.Transparency = 0.2
	pad.Parent = parent

	local bill = Instance.new("BillboardGui")
	bill.Size = UDim2.new(0, 240, 0, 42)
	bill.StudsOffset = Vector3.new(0, 3.5, 0)
	bill.AlwaysOnTop = true
	bill.Parent = pad

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "Нажми, чтобы начать заново"
	label.TextScaled = true
	label.Font = Enum.Font.SourceSansBold
	label.TextColor3 = Color3.fromRGB(220, 235, 255)
	label.Parent = bill

	local cooldown = {}
	pad.Touched:Connect(function(hit)
		local character = hit.Parent
		if not character then return end
		if not character:FindFirstChildOfClass("Humanoid") then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end
		local now = os.clock()
		if (cooldown[player] or 0) > now then return end
		cooldown[player] = now + 2.0
		LevelService.restart(player)
	end)

	return pad
end

function LevelService.restart(player)
	completed[player] = false
	playerCheckpoint[player] = 1
	player:SetAttribute("Checkpoint", 1)
	player:SetAttribute("Candies", 0)
	player:SetAttribute("CircleCandies", 0)
	player:SetAttribute("HasSparkCandy", false)
	player:SetAttribute("Circle1Complete", false)
	fallCooldown[player] = os.clock() + 0.5
	if candyServiceRef then
		candyServiceRef.resetAll()
	end
	LevelService.teleport(player, CFrame.new(Config.World.SpawnPosition))
	LevelService.notify(player, "restart")
end

return LevelService
