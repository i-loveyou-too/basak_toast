--!nonstrict
local Cooking = require(script.Parent.Cooking)

local Equipment = {}

Equipment.Order = { "Griddle", "EggMolds", "Assembly" }
Equipment.Items = {
	Griddle = { price = 34000, capacity = 8, starter = 6 },
	EggMolds = { price = 12000, capacity = 3, starter = Cooking.StartEggMolds },
	Assembly = { price = 18000, capacity = 6, starter = 4 },
}

function Equipment.capacity(owned, id: string): number
	local spec = Equipment.Items[id]
	return owned and owned[id] == true and spec.capacity or spec.starter
end

return Equipment
