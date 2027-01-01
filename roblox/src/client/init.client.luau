-- Клиент: полёт, ветер, HUD, обработка событий сервера и клавиша R (начать круг заново).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FlightController = require(script.FlightController)
local ZoneEffects = require(script.ZoneEffects)
local HUD = require(script.HUD)

local remote = ReplicatedStorage:WaitForChild("GameEvent")

local state = {
	stamina = Config.Flight.MaxStamina,
	maxStamina = Config.Flight.MaxStamina,
	flying = false,
	inWind = false,
	grounded = true,
	lastDrain = -100,
}

ZoneEffects.start()
HUD.init(state)
FlightController.start(state, ZoneEffects)

remote.OnClientEvent:Connect(function(kind, ...)
	if kind == "toast" then
		local text, duration = ...
		HUD.toast(text, duration)
	elseif kind == "levelComplete" then
		local candies, totalCandies, circleCandies, totalCircleCandies = ...
		HUD.showComplete(candies, totalCandies, circleCandies, totalCircleCandies)
	elseif kind == "restart" then
		state.stamina = Config.Flight.MaxStamina
		state.flying = false
		state.lastDrain = -100
		HUD.hideComplete()
		HUD.toast("Круг 1 — начнём сначала!", 1.8)
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.R then
		remote:FireServer("restart")
	end
end)

-- Короткая заставка при входе в игру
task.delay(1.0, function()
	HUD.toast("Круг 1 — Преддверие. Найди 7 конфет и «Искру Радуги»!", 3.5)
end)
