--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
local Palette = require(Shared.Config.Palette)
local CamperBuilder = {}

function CamperBuilder.build(origin, parent)
	local model = Instance.new("Model")
	model.Name = "PineCampCamper"
	local function piece(name, size, position, color, radius, collide)
		local build = if radius then Shapes.roundedBoxX else Shapes.part
		return build({ name = name, size = size, cf = origin * CFrame.new(position), color = color,
			radius = radius, collide = collide, parent = model })
	end
	piece("Floor", Vector3.new(19, 0.55, 7.8), Vector3.new(0, 1.2, 0), Palette.Wood, 0.25)
	piece("Roof", Vector3.new(19.3, 0.9, 8), Vector3.new(0, 7.7, 0), Palette.SageGreen, 0.43)
	piece("BackWall", Vector3.new(18.7, 6.5, 0.35), Vector3.new(0, 4.3, -3.75), Palette.MilkCream, 0.17)
	for _, x in { -9.2, 9.2 } do
		piece("EndBumper", Vector3.new(0.7, 0.72, 7.7), Vector3.new(x, 1.65, 0), Palette.SageGreen, 0.3)
		piece("EndWindow", Vector3.new(0.32, 5.15, 7.5), Vector3.new(x, 4.65, 0), Palette.Glass, 0.15)
	end
	for _, panel in { { -5.7, 7.0 }, { 6.1, 6.2 } } do
		piece("SidePanel", Vector3.new(panel[2], 6.1, 0.35), Vector3.new(panel[1], 4.25, 3.75), Palette.MilkCream, 0.17)
		piece("SageStripe", Vector3.new(panel[2], 1.1, 0.1), Vector3.new(panel[1], 2.25, 3.95), Palette.SageGreen, nil, false)
		piece("SideWindow", Vector3.new(panel[2] - 1.3, 2.0, 0.12), Vector3.new(panel[1], 5.3, 3.97), Palette.Glass, nil, false)
	end
	piece("EntryStep", Vector3.new(3.4, 0.6, 1.5), Vector3.new(0.35, 0.65, 4.25), Palette.Wood, 0.25)
	for _, x in { -6.1, 6.5 } do
		for _, z in { -3.72, 3.72 } do
			Shapes.cylinderZ({ name = "Tire", length = 0.95, diameter = 2.25, cf = origin * CFrame.new(x, 1.125, z), color = Palette.Tire, parent = model })
			Shapes.cylinderZ({ name = "Hub", length = 1, diameter = 1.0, cf = origin * CFrame.new(x, 1.125, z), color = Palette.CreamLight, parent = model })
		end
	end

	piece("BedBase", Vector3.new(4.6, 1.0, 5.6), Vector3.new(-6.5, 1.95, -0.4), Palette.Wood, 0.4)
	piece("Blanket", Vector3.new(3.7, 0.42, 5.35), Vector3.new(-6.1, 2.64, -0.4), Palette.ButterYellow, 0.2)
	piece("Pillow", Vector3.new(1.15, 0.5, 2.8), Vector3.new(-8, 2.7, -0.4), Palette.CreamLight, 0.24)
	piece("Storage", Vector3.new(2.4, 2.6, 1.5), Vector3.new(3.1, 2.77, -2.9), Palette.SageGreen, 0.45)
	piece("TableLeg", Vector3.new(0.35, 1.6, 0.35), Vector3.new(-1.1, 2.23, -2.6), Palette.WoodDark)
	piece("Table", Vector3.new(2.4, 0.34, 1.55), Vector3.new(-1.1, 3.2, -2.6), Palette.Wood, 0.16)
	piece("Rug", Vector3.new(4.2, 0.08, 2.3), Vector3.new(0.35, 1.5, 1.25), Palette.TomatoRed, nil, false)
	for _, x in { -3.2, -0.6 } do
		piece("Curtain", Vector3.new(0.65, 2.15, 0.2), Vector3.new(x, 5.8, -3.5), Palette.ButterYellow, nil, false)
	end
	local lamp = piece("Lamp", Vector3.new(1.2, 0.32, 1.1), Vector3.new(0, 7.15, 0), Palette.CreamLight, nil, false)
	local light = Instance.new("PointLight")
	light.Color = Palette.ButterYellow
	light.Range = 12
	light.Brightness = 0.9
	light.Parent = lamp
	model.WorldPivot = origin
	model.Parent = parent
	return model
end

return CamperBuilder
