--!nonstrict
local ServerStorage = game:GetService("ServerStorage")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Channels = require(Shared.Config.OrderChannels)
local Palette = require(Shared.Config.Palette)
local Shapes = require(Shared.Visuals.Shapes)
local Skin = require(Shared.Visuals.AssetSkin)

local Visual = {}

function Visual.clone(kind, cf)
	local folder = ServerStorage:FindFirstChild("OrderChannelModels")
	local source = folder and folder:FindFirstChild(kind)
	if not source or not source:IsA("Model") or not source:FindFirstChildWhichIsA("BasePart", true) then return end
	local model = source:Clone()
	Shapes.forEachPart(model, function(part)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
	end)
	model:PivotTo(cf)
	return model
end

function Visual.device(model, item, cf)
	local kiosk = item.kind == "Kiosk"
	local active = item.active ~= false
	local shell = Visual.clone(item.kind, cf)
	if shell then
		shell.Parent = model
	else
		local function slab(w, h, d, y, color)
			return Shapes.roundedSlab({ size = Vector3.new(w, h, d), cf = cf * CFrame.new(0, y, 0),
				color = color, radius = 0.23, parent = model })
		end
		slab(2.3, 0.2, 1.8, 0.1, Palette.WoodDark)
		slab(kiosk and 1.2 or 1.65, 2.65, 1.1, 1.36, kiosk and Palette.ButterYellow or Palette.SageGreen)
		slab(2.18, kiosk and 1.65 or 0.34, 1.6, kiosk and 3.25 or 2.68, Palette.CreamLight)
		local size = kiosk and Vector3.new(2.26, 4.03, 1.8) or Vector3.new(2.3, 3.26, 1.62)
		Skin.attach(model, kiosk and "kiosk" or "tablet", cf * CFrame.Angles(0, kiosk and 0 or math.pi, 0),
			size, model:GetChildren())
	end
	local screen = Shapes.part({ name = "Display", size = Vector3.new(1.8, kiosk and 1.12 or 0.72, 0.08),
		cf = cf * CFrame.new(0, kiosk and 3.35 or 3.02, -0.83) * CFrame.Angles(kiosk and 0 or math.rad(-30), 0, 0),
		color = active and Palette.SageGreen or Palette.CreamShade, collide = false, parent = model })
	Shapes.label(screen, Enum.NormalId.Front, active and Channels.Devices[item.kind].label or "OFF",
		Palette.BrownDeep, { ppu = 55 })
	model:SetAttribute("Active", active)
end

return Visual
