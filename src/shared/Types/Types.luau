--!nonstrict
-- 공용 타입 정의 (문서화 목적). 이동식 매장과 고정 매장이 같은 구조를 공유하도록 설계한다. (GDD 15장)

export type Doneness = "Raw" | "Undercooked" | "Perfect" | "Overcooked" | "Burnt"

export type OrderStatus = "Waiting" | "Accepted" | "Cooking" | "Ready" | "Served" | "Cancelled"

-- 주문 채널: 초기에는 Verbal만 사용. POS/Kiosk/Delivery는 구조만 열어 둔다. (GDD 9장)
export type OrderChannel = "Verbal" | "POS" | "Kiosk" | "Delivery"

export type OrderFulfilment = "DineIn" | "Takeout"

export type Ticket = {
	id: number,
	number: number,
	ownerId: number,
	customerId: number,
	menuId: string,
	quantity: number,
	bread: string,
	extras: { string },
	createdAt: number,
	acceptedAt: number?,
	deadline: number?,
	status: OrderStatus,
	channel: OrderChannel,
	fulfilment: OrderFulfilment,
}

export type CookState = {
	a: number, -- 첫 번째 면이 아래일 때 누적 시간
	b: number, -- 두 번째 면
	down: "a" | "b",
	flips: number,
}

export type Item = {
	id: number,
	kind: string,
	ownerId: number,
	truckId: string,
	model: Model,
	location: "Held" | "Griddle" | "Board" | "Station" | "None",
	cook: CookState?,
	buttered: boolean?,
	shape: number?, -- 계란 모양 품질 (0~1)
	inMold: boolean?,
	slot: any?,
	layers: { { kind: string, quality: number } }?,
	animating: boolean?,
}

-- 매장(이동식/고정 공통) 식별자. Phase 4에서 Store 종류가 늘어나도 같은 키를 쓴다.
export type StoreKind = "FoodTruck" | "FixedStore"

return {}
