--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Shop = require(Shared.Config.Shop)
local Channels = require(Shared.Config.OrderChannels)
local Layout = require(Shared.Util.ShopLayout)
local Net = require(Shared.Constants.Net)
local Shapes = require(Shared.Visuals.Shapes)
local Palette = require(Shared.Config.Palette)
local Builder = require(script.Parent.Parent.World.ShopBuilder)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local ShopService = {}

function ShopService:Init(S)
	self.S = S
end

function ShopService:Start()
	Net.get("Ops").OnServerEvent:Connect(function(player, action)
		if action == "cleanAll" then
			if self.S.ProgressionService then self.S.ProgressionService:touch(player) end
			self:cleanAll(player)
		end
	end)
	local remote = Net.get("Shop")
	remote.OnServerEvent:Connect(function(player, action, id, x, z)
		if type(action) ~= "string" then return end
		local refs = self.S.PlotService:getShopPlot(player)
		local data = self.S.PlayerDataService:get(player)
		if not refs or not data then return end
		local now = os.clock()
		if action ~= "view" then
			if now < (refs.nextRequest or 0) then return end
			refs.nextRequest = now + 0.15
		end
		local result = self:manage(player, refs, data.shop, action, id, x, z)
		self:publish(player, refs, data.shop, result, action)
	end)
end

function ShopService:publish(player, refs, data, result, action)
	player:SetAttribute("ShopOwned", data.level > 0)
	Net.get("Shop"):FireClient(player, data.level, data.furniture, #refs.plan.seats, result, action)
end

function ShopService:buyDevice(player, refs, data, id)
	if data.level == 0 then return "notOwned" end
	for _, item in data.furniture do
		if item.kind == id then return "owned" end
	end
	if #data.furniture >= Shop.Limit then return "limit" end
	if not self.S.EconomyService:spend(player, Channels.Devices[id].price, "equipment") then return "noCash" end
	table.insert(data.furniture, { kind = id, rotation = 0, active = true })
	self.S.PlayerDataService:markDirty(player)
	return "purchased"
end

function ShopService:restore(refs, data)
	refs.layout = data.furniture
	refs.seatOwners = {}
	refs.dirty = {}
	refs.nextRequest = nil
	Builder.resize(refs, math.max(1, data.level))
	Builder.setOwned(refs, data.level > 0)
	if data.level > 0 then
		self:render(refs, data.level)
	else
		refs.plan = Layout.plan(1, {})
		Builder.renderFurniture(refs, {})
	end
end

function ShopService:render(refs, level)
	refs.plan = Layout.plan(level, refs.layout)
	Builder.renderFurniture(refs, refs.layout, function(player, id, part) self:clean(player, refs, id, part) end)
end

function ShopService:manage(player, refs, data, action, id, x, z)
	local S = self.S
	if action == "view" then return end
	if action == "select" then
		if id ~= "Truck" and id ~= "Shop" then return end
		if id == "Shop" and data.level == 0 then return "notOwned" end
		local result = S.PlotService:selectVenue(player, id)
		if result == "selected" then
			data.selected = id
			S.PlayerDataService:markDirty(player)
		end
		return result
	end
	if action == "purchase" then
		if data.level > 0 then return "owned" end
		if S.ProgressionService and S.ProgressionService:lockReason(player, "Shop") then return "locked" end
		if not S.EconomyService:spend(player, Shop.Price, "shop") then return "noCash" end
		data.level = 1
		Builder.setOwned(refs, true)
		refs.ownerTag.Enabled = true
	elseif data.level == 0 then
		return "notOwned"
	elseif action == "buy" then
		local spec = type(id) == "string" and Shop.Items[id]
		if not spec or Channels.Devices[id] then return end
		if #data.furniture >= Shop.Limit then return "limit" end
		if not S.EconomyService:spend(player, spec.price, "furniture") then return "noCash" end
		table.insert(data.furniture, { kind = id, rotation = 0 })
	elseif action == "expand" or action == "place" or action == "rotate" or action == "remove" or action == "toggleDevice" then
		if S.CustomerService:isOpen(refs.id) then return "closeFirst" end
		if next(refs.dirty) then return "cleanFirst" end
		if action == "expand" then
			local upgrade = Shop.Levels[data.level + 1]
			if not upgrade then return "maxLevel" end
			if not S.EconomyService:spend(player, upgrade.price, "shop") then return "noCash" end
			data.level += 1
			Builder.resize(refs, data.level)
			Builder.setOwned(refs, true)
		else
			if type(id) ~= "number" or not (id >= 1 and id <= #data.furniture) or id % 1 ~= 0 then return end
			local previous = data.furniture[id]
			local item = table.clone(previous)
			if action == "place" then
				if x == nil or z == nil then return "bounds" end
				item.x, item.z = x, z
			elseif action == "rotate" then
				item.rotation = (item.rotation + 1) % 4
			elseif action == "toggleDevice" then
				if not Channels.Devices[item.kind] or not item.x then return end
				item.active = item.active == false
			else
				item.x, item.z = nil, nil
			end
			data.furniture[id] = item
			local plan, err = Layout.plan(data.level, data.furniture)
			if not plan then
				data.furniture[id] = previous
				return err
			end
		end
		self:render(refs, data.level)
	else
		return
	end
	S.PlayerDataService:markDirty(player)
	return "saved"
end

function ShopService:reserve(refs, customer)
	for _, seat in refs.plan.seats do
		if not refs.seatOwners[seat.chair] and not refs.dirty[seat.tableId] then
			refs.seatOwners[seat.chair] = customer
			return seat
		end
	end
	return nil
end

function ShopService:refreshTable(refs, id)
	local prompt = refs.furnitureModels[id].prompt
	prompt.Enabled = refs.dirty[id] ~= nil
	for _, customer in refs.seatOwners do
		if customer.seat and customer.seat.tableId == id then
			prompt.Enabled = false
			break
		end
	end
	self:publishDirty(refs)
end

-- 주방 밖 운영 패널에 "치울 테이블 n개"를 보여 주기 위한 속성
function ShopService:publishDirty(refs)
	local owner = refs.owner
	if not owner or not owner.SetAttribute then return end
	local count = 0
	for tableId in refs.dirty do
		local ref = refs.furnitureModels[tableId]
		if ref and ref.prompt.Enabled then count += 1 end
	end
	owner:SetAttribute("DirtyTables", count)
end

-- 운영 패널의 [테이블 정리]: 사장님이 직접 걸어가지 않아도 한 테이블씩 시간을 들여 정리한다.
-- (주방 출입을 반복하는 동선을 줄이되, 청소 직원의 가치가 사라지지 않도록 테이블마다 시간이 걸린다)
ShopService.CleanSeconds = 1.6
function ShopService:cleanAll(player)
	local refs = self.S.PlotService:getTruck(player)
	if not refs or not refs.isShop or refs.owner ~= player or refs.opsCleaning then return end
	local queue = {}
	for id in refs.dirty do
		local ref = refs.furnitureModels[id]
		if ref and ref.prompt.Enabled then table.insert(queue, id) end
	end
	if #queue == 0 then return Feedback.notify(player, "ops.nothingToClean", nil, "info") end
	refs.opsCleaning = true
	player:SetAttribute("OpsCleaning", true)
	task.spawn(function()
		local cleaned = 0
		for _, id in queue do
			task.wait(ShopService.CleanSeconds)
			if not player.Parent or self.S.PlotService:getTruck(player) ~= refs then break end
			if self:cleanTable(player, refs, id) then cleaned += 1 end
		end
		refs.opsCleaning = nil
		if player.Parent then
			player:SetAttribute("OpsCleaning", false)
			if cleaned > 0 then Feedback.notify(player, "ops.cleaned", { count = cleaned }, "good") end
		end
	end)
end

function ShopService:releaseSeat(refs, customer)
	local seat = customer.seat
	if seat and refs.seatOwners[seat.chair] == customer then
		refs.seatOwners[seat.chair] = nil
		self:refreshTable(refs, seat.tableId)
	end
end

function ShopService:plate(refs, customer, toast)
	local seat = customer.seat
	local tableItem = refs.layout[seat.tableId]
	local center = Builder.cell(refs, tableItem.x, tableItem.z)
	local side = Vector3.new(seat.x - tableItem.x, 0, seat.z - tableItem.z) * 0.64
	local surface = center * CFrame.new(side.X, 2.73, side.Z) * CFrame.Angles(0, seat.rotation * math.pi / 2, 0)
	local tray = Shapes.roundedSlab({ name = "DiningTray", size = Vector3.new(1.25, 0.09, 1.15), radius = 0.2,
		cf = surface, color = Palette.ButterYellow, collide = false, parent = refs.furnitureModels[seat.tableId].model })
	if toast then
		toast.Name = "Meal"
		toast:PivotTo(surface * CFrame.new(0, 0.1, 0))
		toast.Parent = tray
	end
	local dirty = refs.dirty[seat.tableId] or {}
	table.insert(dirty, tray)
	refs.dirty[seat.tableId] = dirty
	self:refreshTable(refs, seat.tableId)
	return tray
end

function ShopService:clean(player, refs, id, part)
	if refs.owner ~= player or self.S.PlotService:getTruck(player) ~= refs or player:GetAttribute("InKitchen") then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - part.Position).Magnitude > 6 then return end
	return self:cleanTable(player, refs, id)
end

function ShopService:cleanTable(player, refs, id)
	local tableRef = refs.furnitureModels[id]
	if player ~= refs.owner or not refs.dirty[id] or not tableRef or not tableRef.prompt.Enabled then return false end
	local stand = refs.plan.returnStand and refs.furnitureModels[refs.plan.returnStand]
	for index, tray in refs.dirty[id] do
		local leftover = tray:FindFirstChild("Meal")
		if leftover then leftover:Destroy() end
		if stand then
			-- 정리된 트레이는 퇴식대에 잠깐 쌓인 뒤 사라진다.
			tray.Parent = stand.model
			tray:PivotTo(stand.surface * CFrame.new(0, (index - 1) * 0.1, 0))
			task.delay(3, function() tray:Destroy() end)
		else
			tray:Destroy()
		end
	end
	refs.dirty[id] = nil
	self:refreshTable(refs, id)
	Feedback.fx(player, "Place", tableRef.prompt.Parent and tableRef.prompt.Parent.Position)
	return true
end

return ShopService
