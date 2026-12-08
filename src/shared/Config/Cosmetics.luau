--!nonstrict
local Palette = require(script.Parent.Palette)
local Catalog = { items = {}, order = {} }

local function add(id, slot, ko, en, color, cash)
	Catalog.items[id] = { slot = slot, ko = ko, en = en, color = color, cash = cash }
	table.insert(Catalog.order, id)
end

add("SageTruck", "Truck", "세이지 푸드트럭", "Sage truck", Palette.SageGreen, 5000)
add("BerryTruck", "Truck", "베리 푸드트럭", "Berry truck", Palette.TomatoRed)
add("ButterApron", "Apron", "버터 앞치마", "Butter apron", Palette.ButterYellow, 1200)
add("BerryApron", "Apron", "베리 앞치마", "Berry apron", Palette.TomatoRed)
add("SageUniform", "Uniform", "세이지 직원 유니폼", "Sage staff uniform", Palette.SageGreen, 2500)
add("BerryUniform", "Uniform", "베리 직원 유니폼", "Berry staff uniform", Palette.TomatoRed)
add("SageFurniture", "Furniture", "세이지 가구 테마", "Sage furniture theme", Palette.SageGreen, 4000)
add("BerryFurniture", "Furniture", "베리 가구 테마", "Berry furniture theme", Palette.TomatoRed)
add("ButterWrap", "Wrap", "버터 포장지", "Butter wrapping paper", Palette.ButterYellow, 800)
add("BerryWrap", "Wrap", "베리 포장지", "Berry wrapping paper", Palette.TomatoRed)
add("StaffSlot", nil, "추가 직원 슬롯", "Extra staff slot", nil)

return Catalog
