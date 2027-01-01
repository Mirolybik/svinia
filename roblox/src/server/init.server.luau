-- Сервер: собирает мир, настраивает игроков, обрабатывает рестарт круга.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WorldBuilder = require(script.WorldBuilder)
local CrumbleService = require(script.CrumbleService)
local CandyService = require(script.CandyService)
local LevelService = require(script.LevelService)
local PigSkin = require(script.PigSkin)
local Circle1 = require(script.Levels.Circle1)

-- RemoteEvent для событий сервер → клиент
local remote = ReplicatedStorage:FindFirstChild("GameEvent")
if remote == nil then
	remote = Instance.new("RemoteEvent")
	remote.Name = "GameEvent"
	remote.Parent = ReplicatedStorage
end

CandyService.init(remote)
LevelService.init(remote, CandyService)

-- Убираем стандартные объекты шаблона (Baseplate / SpawnLocation), если они есть
for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
	local existing = workspace:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
end
local oldWorld = workspace:FindFirstChild("World")
if oldWorld then
	oldWorld:Destroy()
end
local oldWind = workspace:FindFirstChild("WindZones")
if oldWind then
	oldWind:Destroy()
end

workspace.FallenPartsDestroyHeight = -300

local world = Instance.new("Folder")
world.Name = "World"
world.Parent = workspace

local env = {
	world = world,
	builder = WorldBuilder,
	candy = CandyService,
	crumble = CrumbleService,
	level = LevelService,
	remote = remote,
}

Circle1.build(env)

-- ===== Игроки =====

local function setupPlayer(player)
	player:SetAttribute("Candies", 0)
	player:SetAttribute("CircleCandies", 0)
	player:SetAttribute("HasSparkCandy", false)
	player:SetAttribute("Checkpoint", 1)
	player:SetAttribute("Circle1Complete", false)

	local function onCharacter(char)
		local hrp = char:WaitForChild("HumanoidRootPart", 10)
		local hum = char:WaitForChild("Humanoid", 10)
		if not hrp or not hum then return end
		hum.UseJumpPower = true
		hum.JumpPower = Config.Character.JumpPower
		hum.WalkSpeed = Config.Character.WalkSpeed
		task.wait(0.1)
		if char.Parent then
			LevelService.teleport(player, LevelService.getSpawnCFrame(player))
			PigSkin.apply(char, hum)
		end
	end

	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	setupPlayer(p)
end

-- Клиент → сервер: "restart" (клавиша R или синяя площадка на спуске)
remote.OnServerEvent:Connect(function(player, action)
	if action == "restart" then
		LevelService.restart(player)
	end
end)
