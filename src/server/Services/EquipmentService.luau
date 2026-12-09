--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Equipment = require(Shared.Config.Equipment)
local Channels = require(Shared.Config.OrderChannels)
local Net = require(Shared.Constants.Net)

local EquipmentService = {}

function EquipmentService:Init(S)
	self.S = S
end

function EquipmentService:Start()
	local remote = Net.get("BuyEquipment")
	remote.OnServerEvent:Connect(function(player, id)
		local result = self:buy(player, id)
		if result then
			remote:FireClient(player, result)
		end
	end)
end

function EquipmentService:buy(player, id)
	if type(id) ~= "string" then return end
	local spec = Equipment.Items[id]
	local device = Channels.Devices[id]
	if not spec and not device then return end

	local S = self.S
	local refs = S.PlotService:getTruck(player)
	local data = S.PlayerDataService:get(player)
	if not refs or not data then return end
	if S.CustomerService:isOpen(refs.id) then return "storeOpen" end
	if S.ProgressionService and S.ProgressionService:lockReason(player, id) then return "locked" end
	if device then
		if not refs.isShop then return "shopOnly" end
		local result = S.ShopService:buyDevice(player, refs, data.shop, id)
		S.ShopService:publish(player, refs, data.shop)
		return result
	end
	local owned = refs.isShop and data.shop.equipment or data.unlocks.equipment
	if owned[id] then return "owned" end
	if spec.truckOnly and refs.isShop then return "truckOnly" end
	if spec.requires and not refs.isShop and not owned[spec.requires] then return "needsExpansion" end
	if not S.EconomyService:canAfford(player, spec.price, "equipment") then return "noCash" end
	if id == "Griddle" and not S.CookingService:isGriddleEmpty(refs.id) then return "emptyGriddle" end

	-- 이 구간은 yield하지 않는다. 재요청은 소유 상태를 확인한 뒤 종료한다.
	if not S.EconomyService:spend(player, spec.price, "equipment") then return "noCash" end
	owned[id] = true
	-- 확장 공사: 작업대가 움직이므로 휴식 중 주방에 남은 것을 먼저 정리한다
	if id == "TruckExpansion" then S.CookingService:resetTruck(refs.id) end
	S.CookingService:applyEquipment(refs.id, owned)
	S.PlayerDataService:markDirty(player)
	return "purchased"
end

return EquipmentService
