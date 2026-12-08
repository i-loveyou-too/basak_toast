--!nonstrict
local Channels = {}

Channels.DeviceOrder = { "Kiosk", "DeliveryTablet" }
Channels.Devices = {
	Kiosk = { price = 7500, mark = "K", label = "KIOSK" },
	DeliveryTablet = { price = 5500, mark = "D", label = "TOAST DASH" },
}

Channels.KioskShare = 0.5
Channels.KioskOrderTime = 1.2
Channels.Delivery = {
	FirstDelay = 20,
	SpawnMin = 30,
	SpawnMax = 45,
	MaxOpen = 3,
	AcceptTime = 35,
	FulfilTime = 150,
	FeeRate = 0.15,
}

return Channels
