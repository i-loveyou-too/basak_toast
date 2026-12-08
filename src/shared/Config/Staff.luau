--!nonstrict
local Staff = {}

Staff.HireCost = 4500
Staff.ShiftWage = 650
-- 급여 1회가 보장하는 근무 시간(분). 시간이 지나면 사장님이 자리에 있을 때만 자동으로 다시 지급하고,
-- 오래 자리를 비웠다면 직원이 쉬러 간다(무제한 방치 수익 방지, 감사 F-03).
Staff.ShiftMinutes = 8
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
