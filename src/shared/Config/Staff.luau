--!nonstrict
local Staff = {}

Staff.HireCost = 4500
Staff.ShiftWage = 650
Staff.Roles = { "Order", "Grill", "Assemble", "Pack", "Serve", "Clean" }
Staff.BaseSlots = { Truck = 2, Shop = { 3, 4, 6 } }
Staff.Names = { "Bori", "Dubu", "Mandu", "Nari", "Hodu", "Haru" }

function Staff.capacity(isShop, level, extraSlots)
	local base = isShop and (Staff.BaseSlots.Shop[level] or 0) or Staff.BaseSlots.Truck
	return base + (extraSlots or 0)
end

function Staff.level(xp)
	return math.min(5, 1 + math.floor((xp or 0) / 6))
end

function Staff.duration(xp)
	return 1.5 - (Staff.level(xp) - 1) * 0.24
end

return Staff
