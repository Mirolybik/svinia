-- Рассыпающиеся платформы: при касании игроком плитка дрожит, исчезает и возвращается.
local CrumbleService = {}
local TweenService = game:GetService("TweenService")

function CrumbleService.bind(part, delay, respawn)
	delay = delay or 1.4
	respawn = respawn or 4.0
	local busy = false

	part.Touched:Connect(function(hit)
		if busy then return end
		local character = hit.Parent
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then return end

		busy = true
		local origCF = part.CFrame
		local targetCF = origCF + Vector3.new(0, -0.25, 0)
		local shakeInfo = TweenInfo.new(delay, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, false, 0)
		local shake = TweenService:Create(part, shakeInfo, { CFrame = targetCF })
		shake:Play()

		task.delay(delay, function()
			part.CanCollide = false
			part.CanTouch = false
			part.Transparency = 1
			task.delay(respawn, function()
				part.CFrame = origCF
				part.CanCollide = true
				part.CanTouch = true
				part.Transparency = 0
				busy = false
			end)
		end)
	end)
end

return CrumbleService
