--!strict
-- Number and odds text for RNG game UIs.

local Format = {}

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No",
	"Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg" }
Format.SUFFIXES = SUFFIXES

-- Short number text: 999, 1.5K, 25.3K, 120K, 4.75M, 12B, 3T, 1.2Qa ...
-- Three digits, rounded DOWN, so it never shows more than there is (999,999 -> "999K", not "1000K").
function Format.short(value: number): string
	local n = tonumber(value) or 0
	if n ~= n then return "0" end -- NaN
	local sign = if n < 0 then "-" else ""
	n = math.abs(n)
	if n == math.huge then return sign .. "inf" end
	if n < 10 and n % 1 >= 0.1 then return sign .. string.format("%.1f", math.floor(n * 10) / 10) end
	if n < 1000 then return sign .. tostring(math.floor(n)) end
	local tier = math.floor(math.log10(n) / 3)
	if tier > #SUFFIXES then -- past the last suffix: 1.23e66
		return sign .. (string.format("%.2e", n):gsub("e%+?", "e"))
	end
	local v = n / 10 ^ (tier * 3)
	if v >= 1000 then v /= 1000; tier += 1 end -- float edge (log10 just under a power of 10)
	if v < 1 then v *= 1000; tier -= 1 end
	if tier < 1 then return sign .. tostring(math.floor(n)) end
	local decimals = if v < 10 then 2 elseif v < 100 then 1 else 0
	local f = 10 ^ decimals
	v = math.floor(v * f + 1e-9) / f
	local s = string.format("%." .. decimals .. "f", v)
	if decimals > 0 then
		s = s:gsub("0+$", "")
		s = s:gsub("%.$", "")
	end
	return sign .. s .. SUFFIXES[tier]
end

-- 2001711 -> "2,001,711"
function Format.commas(value: number): string
	local s = string.format("%.0f", math.floor(tonumber(value) or 0))
	local k
	repeat
		s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return s
end

-- 2001711 -> "1 in 2,001,711"; math.huge -> "never"
function Format.odds(oneIn: number): string
	if oneIn ~= oneIn or oneIn == math.huge then return "never" end
	return "1 in " .. Format.commas(math.max(1, oneIn))
end

-- 0.0725 -> "7.25%"; small chances keep their first significant digits (0.00004 -> "0.004%")
function Format.percent(chance: number): string
	local p = (tonumber(chance) or 0) * 100
	if p <= 0 then return "0%" end
	if p >= 10 then return (string.format("%.1f", p):gsub("%.0$", "")) .. "%" end
	local decimals = math.max(2, -math.floor(math.log10(p)) + 1)
	local s = string.format("%." .. decimals .. "f", p)
	s = s:gsub("0+$", "")
	s = s:gsub("%.$", "")
	return s .. "%"
end

return Format
