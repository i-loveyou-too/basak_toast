--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
local Palette = require(Shared.Config.Palette)
local World = require(Shared.Config.World)
local Prompt = require(script.Parent.WorldPrompt)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local TownDetails = {}

local function box(parent, name, cf, size, color, radius, collide)
	local build = if radius then Shapes.roundedBoxX else Shapes.part
	return build({ parent = parent, name = name, cf = cf, size = size, color = color,
		radius = radius, collide = collide })
end

local function sign(parent, cf, message, width, accent)
	box(parent, "Signpost", cf * CFrame.new(0, 1.2, 0), Vector3.new(0.35, 2.4, 0.35), Palette.WoodDark)
	local face = box(parent, "Wayfinding", cf * CFrame.new(0, 2.9, 0), Vector3.new(width, 1.6, 0.32), accent)
	Shapes.label(face, Enum.NormalId.Front, message, Palette.BrownDeep, { ppu = 32, padding = 0.09 })
	Shapes.label(face, Enum.NormalId.Back, message, Palette.BrownDeep, { ppu = 32, padding = 0.09, name = "BackLabel" })
end

function TownDetails.roadAndBays(parent)
	local roads = Instance.new("Folder")
	roads.Name = "RoutesAndParking"
	roads.Parent = parent
	box(roads, "WestRoad", CFrame.new(4.5, 0.055, 19.5), Vector3.new(373, 0.11, 12), Palette.Road)
	for _, x in { -63, 189 } do
		box(roads, "Junction", CFrame.new(x, 0.058, 38.2), Vector3.new(12, 0.116, 39), Palette.Road)
	end
	for x = -174, 180, 12 do
		if math.abs(x + 63) > 8 and math.abs(x - 189) > 8 then
			box(roads, "Dash", CFrame.new(x, 0.117, 20.5), Vector3.new(5, 0.025, 0.24), Palette.CreamLight, nil, false)
		end
	end
	for _, x in { -48, 60, 145 } do
		for z = 53, 61, 1.5 do
			box(roads, "Crosswalk", CFrame.new(x, 0.115, z), Vector3.new(4.5, 0.025, 0.68), Palette.CreamLight, nil, false)
		end
	end
	for _, bay in World.Bays do
		local b = Instance.new("Model")
		b.Name = bay.id
		b.Parent = roads
		local cf = bay.cf
		local accent = if bay.kind == "Food" then Palette.ButterYellow else Palette.SageGreen
		box(b, "PavedBay", cf * CFrame.new(0, 0.082, 0), Vector3.new(30, 0.164, 12), Palette.CreamShade)
		for _, z in { -5.7, 5.7 } do
			box(b, "PaintedEdge", cf * CFrame.new(0, 0.177, z), Vector3.new(29.5, 0.026, 0.25), accent, nil, false)
		end
		for _, side in { -1, 1 } do
			box(b, "Arrow", cf * CFrame.new(1.1, 0.178, 1.35 * side) * CFrame.Angles(0, 0.59 * side, 0),
				Vector3.new(4.5, 0.028, 0.34), Palette.ToastBrown, nil, false)
		end
		box(b, "ArrowStem", cf * CFrame.new(-2, 0.178, 0), Vector3.new(4.2, 0.028, 0.34), Palette.ToastBrown, nil, false)
		if bay.kind == "Food" then
			box(b, "QueuePavers", cf * CFrame.new(0, 0.057, 9.1), Vector3.new(23, 0.114, 5.6), Palette.Path)
			sign(b, cf * CFrame.new(-14.2, 0, 10.8), if bay.zone == "Park" then "공원 · PARK" else "학교 · SCHOOL", 4.8, accent)
		else
			sign(b, cf * CFrame.new(-14.2, 0, -9.3), "캠핑카 · CAMPER", 5.4, accent)
		end
	end
	sign(roads, CFrame.new(-99, 0, 28), "← 솔바람 캠핑장 · PINE CAMP", 10.5, Palette.SageGreen)
	sign(roads, CFrame.new(-21, 0, 43), "시장 · MARKET  ↑", 6.5, Palette.ButterYellow)
	sign(roads, CFrame.new(83, 0, 47), "새싹 학교 · SCHOOL  →", 8.5, Palette.CreamLight)
end

local function staff(parent, cf, nameKey, messageKey, accent)
	local model = Instance.new("Model")
	model.Name = nameKey:sub(7) .. "Staff"
	model.Parent = parent
	local function ball(name, position, size, color)
		return Shapes.ball({ name = name, cf = cf * CFrame.new(position), size = size, color = color, collide = false, parent = model })
	end
	for _, x in { -0.4, 0.4 } do
		ball("Shoe", Vector3.new(x, 0.25, -0.18), Vector3.new(0.62, 0.48, 0.83), Palette.BrownDeep)
		ball("Leg", Vector3.new(x, 0.7, 0), Vector3.new(0.58, 1.0, 0.58), Palette.ToastBrown)
		ball("Hand", Vector3.new(x * 2.5, 1.48, -0.12), Vector3.one * 0.55, Palette.Skin[2])
		ball("Eye", Vector3.new(x, 3.38, -1.21), Vector3.one * 0.24, Palette.Eye)
	end
	ball("Apron", Vector3.new(0, 1.69, 0), Vector3.new(1.78, 2.0, 1.35), accent)
	local head = ball("Head", Vector3.new(0, 3.38, 0), Vector3.one * 2.6, Palette.Skin[2])
	ball("Hair", Vector3.new(0, 3.88, 0.2), Vector3.new(2.62, 1.86, 2.42), Palette.BrownDeep)
	ball("Cap", Vector3.new(0, 4.46, 0), Vector3.new(2.3, 0.74, 2.3), accent)
	local prompt = Prompt.add(head, "world.talk", nameKey)
	local last = setmetatable({}, { __mode = "k" })
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local now = os.clock()
		if Prompt.near(root, head) and not player:GetAttribute("Driving") and now - (last[player] or -100) >= 2 then
			last[player] = now
			Feedback.notify(player, messageKey, nil, "info")
		end
	end)
end

function TownDetails.storefronts(parent)
	for _, entry in {
		{ -38, "world.grocery", "world.groceryTalk", Palette.SageGreen },
		{ -8, "world.bank", "world.bankTalk", Palette.ButterYellow },
		{ 24, "world.garage", "world.garageTalk", Palette.TomatoRed },
	} do
		local x, title, message, color = table.unpack(entry)
		box(parent, "Forecourt", CFrame.new(x, 0.053, 70.5), Vector3.new(19, 0.107, 10), Palette.Path)
		staff(parent, CFrame.new(x + 3.8, 0.11, 71.8), title, message, color)
	end
	for i = 0, 2 do
		local x = -45 + 2.1 * i
		box(parent, "ProduceCrate", CFrame.new(x, 0.7, 72.9), Vector3.new(1.8, 1.35, 1.4), Palette.Wood, 0.24)
		for j = 0, 2 do
			Shapes.ball({ name = "Produce", parent = parent, size = Vector3.one * 0.58,
				cf = CFrame.new(x + (j - 1) * 0.44, 1.49, 72.9), color = if i == 1 then Palette.SageGreen else Palette.TomatoRed, collide = false })
		end
	end
	for _, x in { -13, -3 } do
		box(parent, "BankPillar", CFrame.new(x, 4, 74.1), Vector3.new(0.7, 8, 0.72), Palette.CreamLight, 0.34)
	end
	for y = 1.9, 5.8, 0.65 do
		box(parent, "GarageShutter", CFrame.new(18.4, y, 75.65), Vector3.new(7.2, 0.56, 0.34), Palette.Steel, nil, false)
	end
end

function TownDetails.pondWalk(parent)
	for _, item in { { -47, -2, 5, 18 }, { -32, -13, 27, 4 }, { -18, -3, 4, 16 } } do
		local x, z, w, d = table.unpack(item)
		box(parent, "PondWalk", CFrame.new(x, 0.065, z), Vector3.new(w, 0.13, d), Palette.Path)
	end
	for z = -6, 7, 1.15 do
		box(parent, "BoardwalkSlat", CFrame.new(-44.2, 0.12, z), Vector3.new(3.1, 0.24, 1.1), Palette.Wood, nil, false)
	end
	local picnic = CFrame.new(-32, 0, -18)
	box(parent, "PicnicTable", picnic * CFrame.new(0, 1.9, 0), Vector3.new(4.6, 0.4, 2.15), Palette.Wood, 0.18)
	for _, x in { -1.6, 1.6 } do
		box(parent, "TableLeg", picnic * CFrame.new(x, 0.86, 0), Vector3.new(0.42, 1.72, 1.3), Palette.ToastBrown)
	end
	for _, z in { -1.7, 1.7 } do
		box(parent, "PicnicBench", picnic * CFrame.new(0, 0.92, z), Vector3.new(4.6, 0.35, 0.82), Palette.Wood, 0.16)
	end
end

function TownDetails.restArea(parent, origin)
	for _, x in { -126, -161 } do
		box(parent, "CampFootpath", CFrame.new(x, 0.063, -2.6), Vector3.new(3.5, 0.126, 20.5), Palette.Path)
	end
	sign(parent, origin * CFrame.new(10, 0, 12), "솔바람 쉼터 · PINE BREEZE", 9, Palette.SageGreen)
	for i = -1, 1 do
		local seat = Instance.new("Seat")
		seat.Name = "RestSeat"
		seat.Size = Vector3.new(2.4, 0.44, 1.75)
		seat.Color = Palette.Wood
		seat.Material = Enum.Material.SmoothPlastic
		seat.CFrame = origin * CFrame.new(i * 3.45, 1.05, 7)
		seat.Anchored = true
		seat.CanTouch = false
		seat.Parent = parent
		box(parent, "SeatBase", seat.CFrame * CFrame.new(0, -0.57, 0), Vector3.new(1.8, 0.72, 1.1), Palette.WoodDark, 0.25)
		local prompt = Prompt.add(seat, "world.rest", "world.camping")
		prompt.Triggered:Connect(function(player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and not seat.Occupant
				and not player:GetAttribute("Driving") and not player:GetAttribute("InKitchen")
				and Prompt.near(character:FindFirstChild("HumanoidRootPart"), seat) then
				seat:Sit(humanoid)
			end
		end)
	end
	local flame = Shapes.ball({ name = "Embers", parent = parent, size = Vector3.new(0.73, 1.25, 0.73),
		cf = origin * CFrame.new(0, 1.05, 3), color = Palette.ButterYellow, collide = false, alpha = 1 })
	local light = Instance.new("PointLight")
	light.Color = Palette.ButterYellow
	light.Range = 10
	light.Brightness = 1.2
	light.Enabled = false
	light.Parent = flame
	local prompt = Prompt.add(flame, "world.kindling", "world.campfire")
	local changed = -math.huge
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local now = os.clock()
		if now - changed >= 0.5 and not player:GetAttribute("Driving")
			and Prompt.near(character and character:FindFirstChild("HumanoidRootPart"), flame) then
			changed = now
			light.Enabled = not light.Enabled
			flame.Transparency = if light.Enabled then 0 else 1
		end
	end)
end

return TownDetails
