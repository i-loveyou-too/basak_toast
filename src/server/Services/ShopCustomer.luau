--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Layout = require(Shared.Util.ShopLayout)
local Palette = require(Shared.Config.Palette)
local Shapes = require(Shared.Visuals.Shapes)
local Anim = require(script.Parent.Parent.Util.Anim)
local Builder = require(script.Parent.Parent.World.ShopBuilder)

local Guest = {}
local SPEED = Cooking.Customer.WalkSpeed

-- Move between the kitchen aisle and the reserved first hall row.
Guest.serviceCell = { 1, 1 }

function Guest.move(refs, customer, x, z, speed)
	local path = Layout.path(refs.plan, customer.cell[1], customer.cell[2], x, z)
	if not path then return false end
	for _, cell in path do
		if not customer.model.Parent then return false end
		Anim.walk(customer.model, Builder.cell(refs, cell[1], cell[2]).Position, speed or SPEED, true)
		customer.cell = cell
	end
	return customer.model.Parent ~= nil
end

function Guest.arrive(refs, customer)
	customer.cell = refs.entryCell
	Anim.walk(customer.model, Builder.cell(refs, customer.cell[1], customer.cell[2]).Position, SPEED, true)
	return customer.model.Parent ~= nil
end

function Guest.enter(refs, customer)
	return Guest.arrive(refs, customer) and Guest.move(refs, customer, customer.spot + 3, 1)
end

function Guest.sit(refs, customer)
	local seat = customer.seat
	local access = refs.plan.access[seat.chair]
	if not Guest.move(refs, customer, access[1], access[2]) then return false end
	local cf = Builder.cell(refs, seat.x, seat.z) * CFrame.new(0, 0.46, 0) * CFrame.Angles(0, seat.rotation * math.pi / 2, 0)
	Anim.pivot(customer.model, cf, 0.45)
	if not customer.model.Parent then return false end
	-- 앉은 캐릭터의 발을 좌석 앞쪽으로 당긴다.
	customer.seated = {}
	for _, part in customer.model:GetChildren() do
		if part.Name == "Foot" or part.Name == "Leg" then
			customer.seated[part] = cf:ToObjectSpace(part.CFrame)
			part.CFrame *= CFrame.new(0, part.Name == "Foot" and -0.32 or -0.06, -0.44)
		end
	end
	return true
end

function Guest.stand(refs, customer)
	if customer.seated then
		local cf = customer.model:GetPivot()
		for part, pose in customer.seated do part.CFrame = cf * pose end
		customer.seated = nil
		local cell = customer.cell
		Anim.walk(customer.model, Builder.cell(refs, cell[1], cell[2]).Position, SPEED, true)
	end
end

function Guest.pickup(refs, customer)
	Guest.stand(refs, customer)
	local stand = refs.plan.pickup
	if stand then
		local access = refs.plan.access[stand]
		return Guest.move(refs, customer, access[1], access[2])
	end
	return Guest.move(refs, customer, 2, 1)
end

function Guest.carry(customer, food, tray)
	local cf = customer.model:GetPivot() * CFrame.new(0, 1.65, -0.85)
	if tray then
		customer.carryTray = Shapes.roundedSlab({ name = "CarryTray", size = Vector3.new(1.25, 0.1, 1.15), radius = 0.2,
			cf = cf, color = Palette.ButterYellow, collide = false, parent = customer.model })
	end
	food:PivotTo(cf * CFrame.new(0, 0.12, 0))
	food.Parent = customer.model
end

function Guest.eat(customer, food)
	local hand
	for _, part in customer.model:GetChildren() do
		if part.Name == "Hand" then hand = part break end
	end
	local base = hand.CFrame
	local cf = customer.model:GetPivot()
	for _ = 1, 4 do
		if not customer.model.Parent then return end
		Anim.tween(hand, 0.35, { CFrame = cf * CFrame.new(0.72, 3.35, -0.9) })
		task.wait(0.6)
		if not customer.model.Parent then return end
		Anim.tween(hand, 0.35, { CFrame = base })
		task.wait(0.6)
	end
	if food.Parent then food:Destroy() end
end

function Guest.exit(refs, customer)
	Guest.stand(refs, customer)
	local entry = refs.entryCell
	if Guest.move(refs, customer, entry[1], entry[2]) then
		Anim.walk(customer.model, refs.walkOut.Position, SPEED, true)
	end
end

return Guest
