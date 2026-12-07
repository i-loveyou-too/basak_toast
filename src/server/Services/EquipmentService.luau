--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Equipment = require(Shared.Config.Equipment)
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
	local spec = type(id) == "string" and Equipment.Items[id]
	if not spec then return end

	local S = self.S
	local refs = S.PlotService:getTruck(player)
	local data = S.PlayerDataService:get(player)
	if not refs or not data then return end
	if S.CustomerService:isOpen(refs.id) then return "storeOpen" end
	local owned = refs.isShop and data.shop.equipment or data.unlocks.equipment
	if owned[id] then return "owned" end
	if S.EconomyService:getCash(player) < spec.price then return "noCash" end
	if id == "Griddle" and not S.CookingService:isGriddleEmpty(refs.id) then return "emptyGriddle" end

	-- 이 구간은 yield하지 않는다. 재요청은 소유 상태를 확인한 뒤 종료한다.
	if not S.EconomyService:spend(player, spec.price, "equipment") then return "noCash" end
	owned[id] = true
	S.CookingService:applyEquipment(refs.id, owned)
	S.PlayerDataService:markDirty(player)
	return "purchased"
end

return EquipmentService
