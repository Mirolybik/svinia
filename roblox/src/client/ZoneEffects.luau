-- Ветер пустоши: клиент читает зоны ветра из workspace.WindZones и считает силу порыва.
local ZoneEffects = {}

local zones = {}

local function collectZones()
	zones = {}
	local folder = workspace:FindFirstChild("WindZones")
	if not folder then return end
	for _, z in ipairs(folder:GetChildren()) do
		if z:IsA("BasePart") and z:GetAttribute("IsWindZone") == true then
			table.insert(zones, z)
		end
	end
end

function ZoneEffects.start()
	collectZones()
	workspace.ChildAdded:Connect(function(child)
		if child.Name == "WindZones" then
			task.wait(0.2)
			collectZones()
		end
	end)
	workspace.ChildRemoved:Connect(function(child)
		if child.Name == "WindZones" then
			task.wait(0.2)
			collectZones()
		end
	end)
end

-- Возвращает: вектор ускорения ветра (studs/s^2) и флаг «сейчас дует порыв».
function ZoneEffects.getWind(pos)
	local t = os.clock()
	local result = Vector3.new(0, 0, 0)
	local gust = false

	for _, zone in ipairs(zones) do
		local rel = zone.CFrame:PointToObjectSpace(pos)
		local hs = zone.Size * 0.5
		if math.abs(rel.X) <= hs.X and math.abs(rel.Y) <= hs.Y and math.abs(rel.Z) <= hs.Z then
			local period = zone:GetAttribute("Period") or 5
			local duty = zone:GetAttribute("Duty") or 0.4
			local phase = zone:GetAttribute("Phase") or 0
			local active = ((t + phase) % period) < period * duty
			if active then
				local accel = zone:GetAttribute("Accel") or 16
				local wx = zone:GetAttribute("WindX") or 0
				local wz = zone:GetAttribute("WindZ") or 0
				result = result + Vector3.new(wx * accel, 0, wz * accel)
				gust = true
			end
		end
	end

	return result, gust
end

return ZoneEffects
