-- Необязательный скин героини: если в ReplicatedStorage положить модель
-- "PigUnicornModel" (импортированный pig_unicorn.glb), она прикрепляется к персонажу
-- вместо стандартного аватара. Если модели нет — игра работает со стандартным аватаром.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PigSkin = {}

local TARGET_HEIGHT = 5.2 -- рост свиньи в студах (стандартный персонаж ~5)
local VERTICAL_OFFSET = 0.0 -- подстройка по высоте, если нужно
local YAW = math.pi -- модель смотрит в +Z, персонаж Roblox — в -Z

function PigSkin.apply(character, humanoid)
	local template = ReplicatedStorage:FindFirstChild("PigUnicornModel")
	if not template or not template:IsA("Model") then
		return false
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return false
	end

	local ok, err = pcall(function()
		local pig = template:Clone()
		pig.Name = "PigVisual"

		-- Масштабируем под рост персонажа
		local _, size = pig:GetBoundingBox()
		if size.Y > 0.01 then
			local factor = TARGET_HEIGHT / size.Y
			local scaled = pcall(function()
				pig:ScaleTo(factor)
			end)
			if not scaled then
				for _, d in ipairs(pig:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Size = d.Size * factor
					end
				end
			end
		end

		local _, newSize = pig:GetBoundingBox()
		local targetCF = hrp.CFrame
			* CFrame.new(0, -2.5 + newSize.Y * 0.5 + VERTICAL_OFFSET, 0)
			* CFrame.Angles(0, YAW, 0)

		for _, d in ipairs(pig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.Massless = true
			end
		end

		pig.Parent = character
		pig:PivotTo(targetCF)

		-- Привариваем все части модели к HumanoidRootPart
		for _, d in ipairs(pig:GetDescendants()) do
			if d:IsA("BasePart") then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = hrp
				weld.Part1 = d
				weld.Parent = d
			end
		end

		-- Прячем стандартное тело персонажа
		for _, d in ipairs(character:GetDescendants()) do
			if d:IsA("BasePart") and d ~= hrp and not d:IsDescendantOf(pig) then
				d.Transparency = 1
			elseif d:IsA("Decal") then
				d.Transparency = 1
			end
		end
	end)

	if not ok then
		warn("[PigSkin] Не удалось применить модель свиньи: " .. tostring(err))
		return false
	end
	return true
end

return PigSkin
