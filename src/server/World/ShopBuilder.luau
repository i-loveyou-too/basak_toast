--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Channels = require(Shared.Config.OrderChannels)
local ChannelVisual = require(script.Parent.ChannelVisual)
local Shop = require(Shared.Config.Shop)
local Palette = require(Shared.Config.Palette)
local Shapes = require(Shared.Visuals.Shapes)
local TruckBuilder = require(script.Parent.TruckBuilder)

local Appearance = require(Shared.Visuals.CosmeticVisuals)

local Builder = {}
local FLOOR = 1.4

local function folder(parent, name)
	local result = Instance.new("Folder")
	result.Name = name
	result.Parent = parent
	return result
end

function Builder.build(id, origin, parent)
	local refs = TruckBuilder.build(id, origin, parent, true)
	refs.isShop = true
	refs.exitCFrame = refs.local_(-4, FLOOR + 3, -1.55) * CFrame.Angles(0, math.pi / 2, 0)
	local cookSpot = Shapes.part({ name = "CookSpot", size = Vector3.one,
		cf = refs.local_(0, FLOOR + 1.7, -1.55), color = Palette.SageGreen, alpha = 1,
		collide = false, query = false, parent = refs.model })
	refs.enterPrompt.Parent = cookSpot
	refs.enterPrompt.MaxActivationDistance = 5
	refs.kitchenEntrance = cookSpot
	refs.furniture = folder(refs.model, "Furniture")
	refs.decor = folder(refs.model, "ShopShell")
	refs.furnitureModels = {}
	local shelf = Shapes.part({
		name = "ServicePickup", size = Vector3.new(3.5, 0.55, 1.15), cf = refs.local_(-6, 3.8, 5.05),
		color = Palette.SageGreen, parent = refs.model,
	})
	shelf:SetAttribute("Interact", "ShopPickup")
	shelf:SetAttribute("TruckId", id)
	Shapes.label(shelf, Enum.NormalId.Top, "PICKUP", Palette.BrownDeep, { ppu = 60 })
	refs.pickup = shelf
	local delivery = Shapes.part({ name = "DeliveryPickup", size = Vector3.new(2.5, 0.42, 1.15),
		cf = refs.local_(-9.25, 3.8, 5.05), color = Palette.ButterYellow, parent = refs.model })
	Shapes.label(delivery, Enum.NormalId.Top, "TOAST DASH", Palette.BrownDeep, { ppu = 60 })
	delivery.Transparency, delivery.CanCollide, delivery.CanQuery = 1, false, false
	delivery:FindFirstChildOfClass("SurfaceGui").Enabled = false
	refs.deliveryPickup = delivery
	return refs
end

function Builder.cell(refs, x, z)
	local worldX, worldZ = Shop.position(x, z)
	return refs.local_(worldX, FLOOR, worldZ)
end

function Builder.resize(refs, level)
	refs.decor:ClearAllChildren()
	local parent, L = refs.decor, refs.local_
	local entryX, entryZ = Shop.entry(level)
	local entry = Builder.cell(refs, entryX, entryZ)
	refs.entryCell = { entryX, entryZ }
	refs.arrivalCFrame = entry * CFrame.new(0, 3, 0)
	refs.walkIn = entry * CFrame.new(0, 0, 4)
	refs.walkOut = refs.walkIn
	local _, endCenter = Shop.position(entryX, entryZ)
	local front = endCenter + 1.5
	local back = -4.8
	local depth = front - back
	local mid = (front + back) / 2
	local function part(name, w, h, d, x, y, z, color, alpha)
		return Shapes.part({ name = name, size = Vector3.new(w, h, d), cf = L(x, y, z),
			color = color, alpha = alpha, parent = parent })
	end
	part("Floor", 21.4, 0.3, depth, 0, FLOOR - 0.15, mid, Palette.Wood)
	part("KitchenBack", 21, 8.8, 0.4, 0, 5.8, back, Palette.CreamLight)
	part("KitchenSide", 0.4, 8.8, depth, 10.7, 5.8, mid, Palette.CreamLight)
	for _, range in { { back, -1.45 }, { 1.45, front } } do
		part("SideWall", 0.4, 8.8, range[2] - range[1], -10.7, 5.8, (range[1] + range[2]) / 2, Palette.CreamLight)
	end
	part("StaffHeader", 0.4, 2.8, 2.9, -10.7, 8.8, 0, Palette.CreamLight)
	-- Leave a continuous aisle on the left between the cooktop and the hall.
	part("ServiceCounter", 18.15, 2.55, 0.55, 1.325, 2.675, 4.6, Palette.CreamShade)
	part("ServiceSide", 1.45, 6.25, 0.4, -7.025, 7.075, 4.5, Palette.CreamLight)
	part("ServiceSide", 4.4, 6.25, 0.4, 8.5, 7.075, 4.5, Palette.CreamLight)
	-- Match the curved curb-height floor with walkable front steps.
	for step = 1, 3 do
		part("EntranceStep", 4.2, FLOOR * step / 4, 0.8, 0, FLOOR * step / 8,
			front + (3.5 - step) * 0.8, Palette.Wood)
	end
	for _, x in { -6.4, 6.4 } do
		part("StorefrontBase", 8.6, 1.2, 0.4, x, 2, front, Palette.SageGreen)
		part("StorefrontGlass", 8.6, 5.3, 0.4, x, 5.25, front, Palette.Glass, 0.45)
	end
	part("StorefrontHeader", 21.4, 2.3, 0.45, 0, 9.05, front, Palette.CreamLight)
	Shapes.roundedSlab({ name = "Roof", size = Vector3.new(22.1, 0.55, depth + 0.8), radius = 0.55,
		cf = L(0, 10.45, mid), color = Palette.ButterYellow, parent = parent })
	local sign = part("EntranceSign", 8.2, 1.45, 0.28, 0, 9.2, front + 0.24, Palette.CreamLight)
	local _, entranceLabel = Shapes.label(sign, Enum.NormalId.Back, "BASAK TOAST", Palette.ToastBrown, { ppu = 48 })
	refs.entranceLabel = entranceLabel
	for i = 1, 6 do
		part("Awning", 1.5, 0.2, 2.1, (i - 3.5) * 1.5, 8.05, front + 0.8,
			i % 2 == 0 and Palette.CreamLight or Palette.ButterYellow)
	end
	for i = 1, 3 do
		local x = i + 3
		refs.queue[i] = Builder.cell(refs, x, 1)
		for row = 1, 2 do
			Shapes.cylinderY({ name = row == 1 and "QueueMark" or "WaitingMark", height = 0.025, diameter = 1.1,
				cf = Builder.cell(refs, x, row) * CFrame.new(0, 0.02, 0), color = row == 1 and Palette.ButterYellow or Palette.SageGreen,
				collide = false, query = false, parent = parent })
		end
	end
end

function Builder.setOwned(refs, owned)
	refs.entranceLabel.Text = owned and "BASAK TOAST" or "빈 상가 · FOR SALE"
end

function Builder.renderFurniture(refs, furniture, clean)
	local hasTablet = refs.plan.devices.DeliveryTablet ~= nil
	refs.deliveryPickup.Transparency = hasTablet and 0 or 1
	refs.deliveryPickup:FindFirstChildOfClass("SurfaceGui").Enabled = hasTablet
	refs.furniture:ClearAllChildren()
	table.clear(refs.furnitureModels)
	for id, item in furniture do
		if item.x == nil then continue end
		local model = Instance.new("Model")
		model.Name = item.kind .. "_" .. id
		local cf = Builder.cell(refs, item.x, item.z) * CFrame.Angles(0, item.rotation * math.pi / 2, 0)
		local function slab(w, h, d, x, y, z, color, radius)
			return Shapes.roundedSlab({ size = Vector3.new(w, h, d), cf = cf * CFrame.new(x, y, z),
				color = color, radius = radius, parent = model })
		end
		local function cylinder(h, d, y, color)
			return Shapes.cylinderY({ height = h, diameter = d, cf = cf * CFrame.new(0, y, 0), color = color, parent = model })
		end
		if Channels.Devices[item.kind] then
			ChannelVisual.device(model, item, cf)
		elseif item.kind == "Table" then
			cylinder(2.45, 0.56, 1.22, Palette.Wood)
			cylinder(0.25, 1.55, 0.13, Palette.WoodDark)
			local top = slab(2.65, 0.24, 2.65, 0, 2.57, 0, Palette.MilkCream, 0.5)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "CleanTable"
			prompt.ActionText = "테이블 정리 · Clean"
			prompt.ObjectText = "BASAK TOAST"
			prompt.MaxActivationDistance = 5
			prompt.RequiresLineOfSight = false
			prompt.Enabled = false
			prompt.Parent = top:FindFirstChildWhichIsA("BasePart")
			prompt.Triggered:Connect(function(player) clean(player, id, prompt.Parent) end)
			refs.furnitureModels[id] = { model = model, prompt = prompt }
		elseif item.kind == "Chair" then
			cylinder(1.15, 0.65, 0.575, Palette.Wood)
			slab(1.8, 0.22, 1.65, 0, 1.19, 0, Palette.SageGreen, 0.35)
			slab(1.75, 1.2, 0.28, 0, 1.87, 0.69, Palette.SageGreen, 0.12)
		elseif item.kind == "Bin" then
			cylinder(2.3, 1.7, 1.15, Palette.SageGreen)
			cylinder(0.2, 1.83, 2.24, Palette.CreamLight)
			cylinder(0.06, 1.3, 2.35, Palette.BrownDeep)
		elseif item.kind == "Light" then
			cylinder(0.18, 1.5, 0.09, Palette.Wood)
			cylinder(4, 0.24, 2, Palette.Wood)
			local lamp = cylinder(0.8, 1.8, 4.1, Palette.ButterYellow)
			local light = Instance.new("PointLight")
			light.Color = Palette.ButterYellow
			light.Range = 12
			light.Parent = lamp
		elseif item.kind == "Plant" then
			cylinder(0.95, 1.35, 0.475, Palette.TomatoRed)
			Shapes.ball({ size = Vector3.new(2, 2.1, 2), cf = cf * CFrame.new(0, 1.65, 0),
				color = Palette.SageGreen, parent = model })
		else
			local color = item.kind == "Counter" and Palette.ButterYellow or Palette.SageGreen
			slab(5.3, 2.5, 2.2, 1.5, 1.25, 0, color, 0.38)
			slab(5.65, 0.23, 2.55, 1.5, 2.6, 0, Palette.MilkCream, 0.4)
			refs.furnitureModels[id] = { model = model, surface = cf * CFrame.new(1.5, 2.8, 0) }
			local sign = Shapes.part({ size = Vector3.new(3.5, 0.65, 0.08), cf = cf * CFrame.new(1.5, 1.8, -1.13),
				color = Palette.CreamLight, collide = false, parent = model })
			Shapes.label(sign, Enum.NormalId.Front, string.upper(item.kind), Palette.BrownDeep, { ppu = 40 })
		end
		refs.furnitureModels[id] = refs.furnitureModels[id] or { model = model }
		if not Channels.Devices[item.kind] then
			local parts = {}
			Shapes.forEachPart(model, function(part)
				if part.Color == Palette.SageGreen or part.Color == Palette.MilkCream
					or part.Color == Palette.ButterYellow or part.Color == Palette.TomatoRed then
					table.insert(parts, part)
				end
			end)
			local theme = { cf = cf, kind = item.kind, parts = parts }
			refs.furnitureModels[id].theme = theme
			if refs.cosmeticFurniture then Appearance.furniture(model, theme, refs.cosmeticFurniture) end
		end
		model.Parent = refs.furniture
	end
end

return Builder
