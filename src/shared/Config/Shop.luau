--!nonstrict
local Channels = require(script.Parent.OrderChannels)
local Shop = {}

Shop.Price = 18000
Shop.Levels = {
	{ rows = 5 },
	{ rows = 7, price = 14000 },
	{ rows = 9, price = 24000 },
}
Shop.Columns = 7
Shop.Cell = 3
Shop.Limit = 40
Shop.Order = { "Table", "Chair", "Counter", "Pickup", "Return", "Bin", "Light", "Plant" }
Shop.Items = {
	Table = { price = 1500, mark = "T" },
	Chair = { price = 650, mark = "C" },
	Counter = { price = 1800, mark = "O", long = true },
	Pickup = { price = 1200, mark = "P", long = true },
	Return = { price = 900, mark = "R", long = true },
	Bin = { price = 450, mark = "B" },
	Light = { price = 750, mark = "L" },
	Plant = { price = 550, mark = "D" },
}

for id, spec in Channels.Devices do Shop.Items[id] = spec end

function Shop.position(x, z)
	return (x - 4) * Shop.Cell, 6 + z * Shop.Cell
end

function Shop.entry(level)
	return 4, Shop.Levels[level].rows
end

function Shop.reserved(level, x, z)
	local entryX, entryZ = Shop.entry(level)
	return (x == entryX and z == entryZ) or z == 1 or (z == 2 and x >= 4 and x <= 6)
end

return Shop
