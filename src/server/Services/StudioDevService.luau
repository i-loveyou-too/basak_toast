--!nonstrict
-- Studio 전용 테스트 명령. 서버에서도 Studio 여부를 검증한다.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Menu = require(Shared.Recipes.Menu)
local Equipment = require(Shared.Config.Equipment)
local Shop = require(Shared.Config.Shop)
local Net = require(Shared.Constants.Net)

local StudioDevService = {}
local function isEnabled()
	return RunService:IsStudio() and not game:GetAttribute("LiveServer")
end

function StudioDevService:Init(S)
	self.S = S
end

function StudioDevService:Start()
	if not isEnabled() then return end
	local remote = Net.get("StudioDev")
	remote.OnServerEvent:Connect(function(player, action, value)
		if not isEnabled() or type(action) ~= "string" then return end
		local S = self.S
		local profile = S.PlayerDataService.profiles[player]
		local data = S.PlayerDataService:get(player)
		local refs = S.PlotService:getTruck(player)
		if not profile or not data or not refs then return end
		if action == "cash" then
			if value ~= 1000000 and value ~= 10000000 then return end
			data.cash += value
		elseif action == "unlock" then
			for _, id in Menu.DisplayOrder do data.unlocks.menus[id] = true end
			for _, id in Equipment.Order do
				data.unlocks.equipment[id] = true
				data.shop.equipment[id] = true
			end
			local baseTruck = S.PlotService.assignments[player]
			if baseTruck then
				S.CookingService:applyEquipment(baseTruck.id, data.unlocks.equipment)
				S.CookingService:applyEquipment(baseTruck.shop.id, data.shop.equipment)
			end
		elseif action == "buyShop" then
			local shopRefs = S.PlotService:getShopPlot(player)
			if not shopRefs then return end
			if data.shop.level == 0 then
				data.shop.level = 1
				S.ShopService:restore(shopRefs, data.shop)
				shopRefs.ownerTag.Enabled = true
			end
		elseif action == "expandShop" then
			local shopRefs = S.PlotService:getShopPlot(player)
			if not shopRefs or data.shop.level == 0 then return end
			if data.shop.level < #Shop.Levels then
				data.shop.level += 1
				S.ShopService:restore(shopRefs, data.shop)
			end
		elseif action == "unlockCosmetics" or action == "unlockStaffSlot"
			or action == "mockRobux" or action == "resetCosmetics" then
			if not S.CosmeticService:studioAction(player, action) then return end
		elseif action == "reset" then
			S.CosmeticService:studioAction(player, "resetCosmetics")
			local cosmeticRevision = data.cosmetics.revision
			local defaults = S.PlayerDataService.defaults
			if not defaults then return end
			profile.data = S.PlayerDataService.copy(defaults)
			data = profile.data
			data.cosmetics.revision = cosmeticRevision
			local shopRefs = S.PlotService:getShopPlot(player)
			if shopRefs then S.ShopService:restore(shopRefs, data.shop) end
			S.CookingService:applyEquipment(refs.id, data.unlocks.equipment)
		else
			return
		end
		S.PlayerDataService:markDirty(player)
		remote:FireClient(player, "done", action)
	end)
end

return StudioDevService
