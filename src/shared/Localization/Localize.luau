--!nonstrict
-- 문구 조회. locale은 클라이언트에서 LocalizationService.RobloxLocaleId, 서버에서 player.LocaleId

local Strings = require(script.Parent.Strings)

local Localize = {}

function Localize.lang(locale: string?): string
	if locale and string.sub(string.lower(locale), 1, 2) == "ko" then
		return "ko"
	end
	return "en"
end

function Localize.get(locale: string?, key: string, args: { [string]: any }?): string
	local lang = Localize.lang(locale)
	local s = Strings[lang][key] or Strings.ko[key] or key
	if args then
		s = (string.gsub(s, "{(%w+)}", function(name)
			local v = args[name]
			if v == nil then
				return "{" .. name .. "}"
			end
			return tostring(v)
		end))
	end
	return s
end

-- 12500 -> "12,500"
function Localize.money(n: number): string
	local negative = n < 0
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return (negative and "-" or "") .. out
end

function Localize.stars(n: number): string
	n = math.clamp(math.floor(n), 0, 5)
	return string.rep("★", n) .. string.rep("☆", 5 - n)
end

return Localize
