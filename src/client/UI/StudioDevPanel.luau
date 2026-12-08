--!nonstrict
local RunService = game:GetService("RunService")

local Panel = {}

function Panel.enabled()
	return RunService:IsStudio() and not game:GetAttribute("LiveServer")
end

Panel.actions = {
	{ "cash", 1000000 },
	{ "cash", 10000000 },
	{ "unlock" },
	{ "buyShop" },
	{ "expandShop" },
	{ "unlockCosmetics" },
	{ "unlockStaffSlot" },
	{ "mockRobux" },
	{ "resetCosmetics" },
	{ "reset" },
}

return Panel
