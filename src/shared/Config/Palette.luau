--!nonstrict
-- BASAK TOAST 컬러 팔레트 (docs/ART_BIBLE.md 와 동일하게 유지)
-- 브랜드 기본색: Butter Yellow + Milk Cream

local hex = Color3.fromHex

local Palette = {
	-- 브랜드 5색 (GDD 4장)
	MilkCream = hex("F5EBDD"),
	ButterYellow = hex("F2D17C"),
	TomatoRed = hex("D4785C"),
	SageGreen = hex("A8B99A"),
	ToastBrown = hex("8C6650"),

	-- 보조색: 브랜드 5색에서 명도만 조정한 값
	CreamLight = hex("FBF6EE"),
	CreamShade = hex("E9DCC8"),
	ButterDeep = hex("E6BC5C"),
	BrownDeep = hex("6E4E3D"),
	BrownSoft = hex("B08A72"),

	-- 재질 계열
	Wood = hex("D8B48E"),
	WoodDark = hex("B98E68"),
	Steel = hex("A39E99"),
	SteelDark = hex("5F5A56"),
	GriddleTop = hex("4E4A47"),
	Tire = hex("4F4440"),
	Glass = hex("CFE6E6"),

	-- 환경
	Grass = hex("BCCF9F"),
	GrassDeep = hex("A6BD8C"),
	Path = hex("EADCC4"),
	Road = hex("9C928B"),
	Water = hex("BFDCD6"),
	Leaf = { hex("A8B99A"), hex("97AE88"), hex("B9CB9E"), hex("C9D6A8") },
	Trunk = hex("9C7458"),
	Flower = { hex("F2B8AE"), hex("F2D17C"), hex("FBF6EE"), hex("E7A9A0") },

	-- 손님 NPC
	Skin = { hex("F7DCC6"), hex("EFC8A8"), hex("DDAA85"), hex("BC8A66"), hex("8F6247") },
	Outfit = { hex("F2D17C"), hex("D4785C"), hex("A8B99A"), hex("B7CBD8"), hex("E9B7C0"), hex("F5EBDD") },
	Pants = { hex("6E4E3D"), hex("7A8A9A"), hex("8C6650"), hex("5C5552") },
	Cheek = hex("F0A49A"),
	Eye = hex("3B2E28"),
}

return Palette
