-- Полёт героини (как в Godot-версии): Shift — полёт, Пробел — вверх, Ctrl — вниз.
-- Тратит шкалу выносливости, на земле восстанавливается с задержкой.
-- Здесь же применяется ветер пустоши (зоны из ZoneEffects).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FL = Config.Flight

local FlightController = {}

local KEYMAP = {
	[Enum.KeyCode.LeftShift] = "shift",
	[Enum.KeyCode.RightShift] = "shift",
	[Enum.KeyCode.Space] = "space",
	[Enum.KeyCode.LeftControl] = "ctrl",
	[Enum.KeyCode.RightControl] = "ctrl",
}

function FlightController.start(state, ZoneEffects)
	local keys = { shift = false, space = false, ctrl = false }

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		local key = KEYMAP[input.KeyCode]
		if key then
			keys[key] = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		local key = KEYMAP[input.KeyCode]
		if key then
			keys[key] = false
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		keys.shift = false
		keys.space = false
		keys.ctrl = false
	end)

	RunService.RenderStepped:Connect(function(dt)
		local player = Players.LocalPlayer
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum or hum.Health <= 0 then
			state.flying = false
			state.inWind = false
			return
		end

		local now = os.clock()
		local grounded = hum.FloorMaterial ~= Enum.Material.Air
		state.grounded = grounded

		-- Восстановление выносливости на земле с задержкой после полёта
		if grounded and not keys.shift then
			if now - state.lastDrain >= FL.RegenDelay then
				state.stamina = math.min(FL.MaxStamina, state.stamina + FL.RegenPerSecond * dt)
			end
		end

		local v = hrp.AssemblyLinearVelocity
		local wantFly = keys.shift and state.stamina > 0

		if wantFly then
			state.flying = true
			state.stamina = math.max(0, state.stamina - FL.DrainPerSecond * dt)
			state.lastDrain = now

			local vy = FL.FlyHoverSpeed
			if keys.space then
				vy = FL.FlyUpSpeed
			end
			if keys.ctrl then
				vy = FL.FlyDownSpeed
			end
			v = Vector3.new(v.X, vy, v.Z)
		else
			state.flying = false
		end

		-- Ветер пустоши (только в воздухе или в полёте)
		local push, gust = ZoneEffects.getWind(hrp.Position)
		state.inWind = gust
		if push.Magnitude > 0 and (state.flying or not grounded) then
			v = Vector3.new(v.X + push.X * dt, v.Y, v.Z + push.Z * dt)
		end

		if state.flying or (push.Magnitude > 0 and not grounded) then
			hrp.AssemblyLinearVelocity = v
		end
	end)
end

return FlightController
