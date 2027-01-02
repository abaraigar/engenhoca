-- Engenhoca - Leilão (etapas 1, 2 e 3)
--   1. Preços: "Atualizar preços" na janela do leilão faz a varredura completa
--      do jogo (ReplicateItems: o jogo deixa uma a cada 15 min) e guarda o menor
--      preço de cada item; as buscas que você faz também atualizam. Na dica do
--      item: preço no leilão e no comerciante.
--   2. Separar a bolsa: cada item vira Guardar, Leiloar ou Vender (com o motivo),
--      mostrado na dica. Você pode fixar a escolha de um item.
--   3. Anunciar: ao lado da janela do leilão, a lista do que é para Leiloar,
--      com o preço sugerido; cada clique em "Anunciar" põe um item no leilão.
-- Só usa as funções do próprio jogo (nada copiado de outros addons).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local AH = {}
NS.Leilao = AH

NS.DEFAULTS.ah = {
	tooltip = true,  -- preço e escolha na dica dos itens
	deMode = "off",  -- desencantar na dica: "off" (não mostrar) | "enchant" (só encantador) | "always" (sempre)
	ratio = 1.5,     -- leiloar quando o leilão (menos a taxa) vale isso x o comerciante
	minCopper = 100, -- e pelo menos isso (1 prata) por unidade
	prices = {},     -- [reino-facção] = { [itemID] = { p = cobre por unidade, t = quando } }
	rules = {},      -- [itemID] = "keep" | "ah" | "sell" (a sua escolha, vale em todo personagem)
	lastScan = {},   -- [reino-facção] = quando foi a última varredura
	gear = {},       -- [reino-facção] = { t, n, items = { ["item:..."] = "preço:nível:qualidade" } } (para as Melhorias)
	hist = {},       -- [reino-facção] = { [chave] = { [dia] = menor preço } } (só os itens da Lista, 30 dias)
}
local SCAN_WAIT = 15 * 60
local AH_CUT = 0.95 -- o leilão fica com 5%

local function D() return NS.db.ah end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end

local function RealmKey()
	local faction = UnitFactionGroup and UnitFactionGroup("player") or "?"
	return (GetRealmName and GetRealmName() or "?") .. "-" .. tostring(faction)
end
local function Prices()
	local d = D()
	d.prices = type(d.prices) == "table" and d.prices or {}
	local k = RealmKey()
	d.prices[k] = type(d.prices[k]) == "table" and d.prices[k] or {}
	return d.prices[k]
end
AH.Prices = Prices

local function Now() return (time and time()) or 0 end

-- Histórico: o menor preço visto em cada dia, só dos itens da Lista das
-- Melhorias (chave = "item:..." da peça do leilão ou "id:123")
local HIST_DAYS = 30
local tzOff
local function TzOff()
	if tzOff == nil then
		local ok, off = pcall(function()
			local now = time()
			return os and os.difftime and os.difftime(now, time(date("!*t", now))) or (now - time(date("!*t", now)))
		end)
		tzOff = ok and tonumber(off) or 0
	end
	return tzOff
end
local function Day(t) return math.floor(((t or Now()) + TzOff()) / 86400) end
AH.Day = Day
function AH.DayLabel(day)
	local ok, s = pcall(date, "%d/%m", day * 86400 - TzOff() + 43200)
	return ok and s or tostring(day)
end
local function HistStore()
	local d = D()
	d.hist = type(d.hist) == "table" and d.hist or {}
	local k = RealmKey()
	d.hist[k] = type(d.hist[k]) == "table" and d.hist[k] or {}
	return d.hist[k]
end
function AH.Hist(key) return key and HistStore()[key] or nil end
function AH.HistClear(key) if key then HistStore()[key] = nil end end

-- limpeza ao entrar (uma vez): preços não vistos há 90 dias e históricos de itens sem
-- preço nos últimos 30 dias saem (antes só cresciam; o arquivo salvo é lido inteiro
-- ao entrar e gravado inteiro ao sair)
function AH.Prune()
	local d = D()
	local now, today = Now(), Day()
	local nP, nH = 0, 0
	for _, store in pairs(type(d.prices) == "table" and d.prices or {}) do
		if type(store) == "table" then
			for id, e in pairs(store) do
				if type(e) ~= "table" or type(e.t) ~= "number" or now - e.t > 90 * 86400 then
					store[id] = nil
					nP = nP + 1
				end
			end
		end
	end
	for _, store in pairs(type(d.hist) == "table" and d.hist or {}) do
		if type(store) == "table" then
			for key, e in pairs(store) do
				local keep = false
				if type(e) == "table" then
					for dd in pairs(e) do
						if type(dd) == "number" and dd >= today - HIST_DAYS then keep = true else e[dd] = nil end
					end
				end
				if not keep then
					store[key] = nil
					nH = nH + 1
				end
			end
		end
	end
	return nP, nH
end
do
	local pf = CreateFrame("Frame")
	pf:RegisterEvent("PLAYER_LOGIN")
	pf:SetScript("OnEvent", function()
		if C_Timer and C_Timer.After then C_Timer.After(20, function() pcall(AH.Prune) end) end
	end)
end

-- Subiu ou desceu: o último dia com preço contra o dia com preço antes dele.
-- Devolve %, agora, antes, dia de agora, dia de antes (nada se mudou < 1%)
function AH.Trend(key)
	local h = AH.Hist(key)
	if type(h) ~= "table" then return nil end
	local d1, d0
	for d in pairs(h) do if type(d) == "number" and (not d1 or d > d1) then d1 = d end end
	if not d1 then return nil end
	for d in pairs(h) do if type(d) == "number" and d < d1 and (not d0 or d > d0) then d0 = d end end
	local now, before = h[d1], d0 and h[d0]
	if not (now and before and before > 0) then return nil end
	local pct = (now - before) / before * 100
	if math.abs(pct) < 1 then return nil end
	return pct, now, before, d1, d0
end
-- a setinha: aponta para onde o preço foi; verde quando é bom para você
-- (goodUp: vendendo, subir é bom; comprando, descer é bom)
function AH.TrendArrow(tex, key, goodUp)
	local pct = key and AH.Trend(key)
	if not pct then tex:Hide() return nil end
	local up = pct > 0
	tex:SetTexture(up and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
	pcall(tex.SetDesaturated, tex, true)
	if up == (goodUp and true or false) then tex:SetVertexColor(0.30, 1, 0.30) else tex:SetVertexColor(1, 0.30, 0.25) end
	tex:Show()
	return pct
end
-- a linha da dica: "12/12: 4p · hoje: 5p (+25%)"
function AH.TrendLine(key)
	local pct, now, before, d1, d0 = AH.Trend(key)
	if not pct then return nil end
	local s = string.format("%+.0f%%", pct)
	return string.format(L.AH_TREND, AH.DayLabel(d0), AH.Money(before), d1 == Day() and L.UP_T_TODAY or AH.DayLabel(d1), AH.Money(now), s), pct
end
-- guarda um preço visto (t = quando; padrão agora) se o item está na Lista
function AH.HistSee(key, price, t)
	if not key or type(price) ~= "number" or IsSecret(price) or price <= 0 then return end
	local up = NS.Upgrades
	local w = up and up.HuntWatch and up.HuntWatch()
	-- só os itens da Lista e os que você tem (bolsas + banco)
	local own = NS.Lucro and NS.Lucro.Owned and NS.Lucro.Owned()
	-- (e o que as suas profissões fazem e usam: preço de costume, subindo / descendo)
	local made = NS.Prof and NS.Prof.GoldWatch and NS.Prof.GoldWatch()
	if not ((w and w[key]) or (own and own[key]) or (made and made[key])) then return end
	local h = HistStore()
	local day = Day(t)
	local e = type(h[key]) == "table" and h[key] or {}
	h[key] = e
	price = math.floor(price + 0.5)
	if not e[day] or price < e[day] then e[day] = price end
	for dd in pairs(e) do if dd < day - HIST_DAYS then e[dd] = nil end end
	-- preço de agora (não o histórico): o aviso do alvo
	if (t == nil or Day(t) == Day()) and w and w[key] and up.OnWatchedPrice then pcall(up.OnWatchedPrice, key, price) end
end

-- dinheiro: "12p 40c" com as moedas do jogo
-- dinheiro com as moedas desenhadas (a função do jogo; no Forever só existe
-- a nova, C_CurrencyInfo; sem nenhuma, as imagens das moedas do jogo)
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
local function Money(c)
	c = math.floor((tonumber(c) or 0) + 0.5)
	local fns = { rawget(_G, "GetCoinTextureString"), C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString }
	for i = 1, 2 do
		local fn = fns[i]
		if type(fn) == "function" then
			local ok, s = pcall(fn, c)
			if ok and type(s) == "string" and s ~= "" then return s end
		end
	end
	local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. COIN:format("Gold") end
	if s > 0 then out[#out + 1] = s .. COIN:format("Silver") end
	if cc > 0 or #out == 0 then out[#out + 1] = cc .. COIN:format("Copper") end
	return table.concat(out, " ")
end
AH.Money = Money

local function Ago(t)
	local s = math.max(0, Now() - (tonumber(t) or 0))
	if s < 3600 then return string.format(L.AH_MIN, math.max(1, math.floor(s / 60))) end
	if s < 86400 then return string.format(L.AH_HOURS, math.floor(s / 3600)) end
	return string.format(L.AH_DAYS, math.floor(s / 86400))
end
AH.Ago = Ago

-- Preço de mercado: o preço onde se juntam os primeiros 15% das unidades à
-- venda (do mais barato para o mais caro). Um anúncio solto e barato (1 de
-- 154) não decide o valor de tudo. rows = { {preço por unidade, quantidade} }
local MARKET_SHARE = 0.15
local function MarketOf(rows, total)
	if type(rows) ~= "table" or #rows == 0 then return nil end
	table.sort(rows, function(a, b) return a[1] < b[1] end)
	local sum = 0
	for _, r in ipairs(rows) do sum = sum + r[2] end
	total = math.max(tonumber(total) or 0, sum)
	local need = math.max(1, total * MARKET_SHARE)
	local acc = 0
	for _, r in ipairs(rows) do
		acc = acc + r[2]
		if acc >= need then return r[1] end
	end
	return nil -- (a lista que veio não chega nos 15%: não dá para saber)
end
AH.MarketOf = MarketOf

-- Quantos vendem (aproximado): donos diferentes, se o jogo disser todos; senão
-- preços diferentes (uma pessoa só costuma pôr vários anúncios no mesmo preço).
-- Serve para desconfiar de preço que uma ou duas pessoas inventaram. Só a
-- contagem é guardada, nunca os nomes. rows = { { preço, quantidade, dono } }
local function SellersOf(rows)
	if type(rows) ~= "table" or #rows == 0 then return nil end
	local owners, prices, no, np, all = {}, {}, 0, 0, true
	for _, r in ipairs(rows) do
		local o = r[3]
		if type(o) == "string" and not IsSecret(o) and o ~= "" then
			if not owners[o] then owners[o] = true; no = no + 1 end
		else
			all = false
		end
		local k = math.floor(r[1] + 0.5)
		if not prices[k] then prices[k] = true; np = np + 1 end
	end
	return math.min(99, all and no or np)
end
AH.SellersOf = SellersOf
-- quantas unidades à venda (o total que o jogo diz, ou a soma do que veio)
local function UnitsOf(rows, total)
	local sum = 0
	for _, r in ipairs(type(rows) == "table" and rows or {}) do sum = sum + (r[2] or 1) end
	total = type(total) == "number" and not IsSecret(total) and total or 0
	sum = math.max(sum, total)
	return sum > 0 and sum or nil
end
AH.UnitsOf = UnitsOf

-- guarda um preço visto: p = o menor anúncio, m = o de mercado (quando a
-- leitura viu os anúncios; a rápida só vê o menor e mantém o m de até 1 dia)
local function SeePrice(itemID, unit, store, market, sellers, units)
	if type(itemID) ~= "number" or type(unit) ~= "number" or IsSecret(unit) or unit <= 0 then return end
	local s = store or Prices()
	local old = s[itemID]
	local m, mt = market, Now()
	if not m and type(old) == "table" and old.m and (Now() - (old.mt or old.t or 0)) < 86400 then
		m, mt = old.m, old.mt or old.t
	end
	if m and m < unit then m = nil end -- (o menor subiu acima dele: vale o menor)
	m = m and math.floor(m + 0.5) or nil
	local p = math.floor(unit + 0.5)
	if m == p then m = nil end
	-- quantos vendem: a leitura rápida não conta; vale a contagem de até 2 dias
	local n, nt = sellers, Now()
	if not n and type(old) == "table" and old.s and (Now() - (old.st or 0)) < 2 * 86400 then n, nt = old.s, old.st end
	-- (quantas à venda: toda leitura conta, até a rápida; sem ela, a de até 2 dias)
	local q, qt = units, Now()
	if not q and type(old) == "table" and old.q and (Now() - (old.qt or 0)) < 2 * 86400 then q, qt = old.q, old.qt end
	s[itemID] = { p = p, m = m, mt = m and mt or nil, t = Now(), s = n, st = n and nt or nil, q = q, qt = q and qt or nil }
	AH.HistSee("id:" .. itemID, m or p)
end
AH.SeePrice = SeePrice

function AH.Price(itemID)
	local e = itemID and Prices()[itemID]
	if type(e) == "table" then return e.p, e.t end
end
-- para VENDER: o preço de mercado (sem ele, o menor). Devolve mercado, quando, menor
function AH.Market(itemID)
	local e = itemID and Prices()[itemID]
	if type(e) == "table" then return e.m or e.p, e.t, e.p end
end
-- tudo o que se sabe do preço de um item: mercado (m), menor (p), quando (t), quantos
-- vendem (s; nil = nunca contou) e o preço de costume (med: o do meio dos dias vistos,
-- sem contar hoje; days = quantos dias)
function AH.Quote(itemID)
	local e = itemID and Prices()[itemID]
	if type(e) ~= "table" or type(e.p) ~= "number" then return nil end
	local q = { m = e.m or e.p, p = e.p, t = e.t or 0, s = e.s, q = e.q }
	local h, ds, today = AH.Hist("id:" .. itemID), {}, Day()
	for d, v in pairs(type(h) == "table" and h or {}) do
		if type(d) == "number" and type(v) == "number" and d < today then ds[#ds + 1] = v end
	end
	table.sort(ds)
	q.days = #ds
	if #ds > 0 then q.med = ds[math.floor((#ds + 1) / 2)] end
	return q
end
-- subindo ou descendo: o preço de agora contra o de costume (o do meio dos últimos 7
-- dias vistos, em até 14 dias, sem contar o dia da leitura). Devolve a diferença
-- (0.12 = +12%), o de costume e quantos dias. nil = sem dia anterior, ou preço velho
function AH.Change(itemID)
	local e = itemID and Prices()[itemID]
	if type(e) ~= "table" or type(e.p) ~= "number" or Now() - (e.t or 0) > 2 * 86400 then return nil end
	local h, day, ds = AH.Hist("id:" .. itemID), Day(e.t), {}
	if type(h) ~= "table" then return nil end
	for d = day - 1, day - 14, -1 do
		if type(h[d]) == "number" and h[d] > 0 then ds[#ds + 1] = h[d] end
		if #ds >= 7 then break end
	end
	if #ds == 0 then return nil end
	table.sort(ds)
	local base = #ds % 2 == 1 and ds[(#ds + 1) / 2] or (ds[#ds / 2] + ds[#ds / 2 + 1]) / 2
	return ((e.m or e.p) - base) / base, base, #ds
end
-- os últimos n dias, do mais velho para hoje: { preço ou false, ... }, e o dia do primeiro
function AH.LastDays(itemID, n)
	local h, today, out = AH.Hist("id:" .. itemID), Day(), {}
	for i = 1, n do
		local v = type(h) == "table" and h[today - n + i]
		out[i] = type(v) == "number" and v or false
	end
	return out, today - n + 1
end
-- alguém vendia esse item (qualquer variante) na leitura da última hora?
function AH.SeenRecently(itemID)
	local _, t = AH.Price(itemID)
	return t ~= nil and Now() - t < 3600
end


------------------------------------------------------------------------
-- Equipamento à venda (para as Melhorias): o link inteiro de cada peça,
-- porque "Manoplas do Gorila" e "Manoplas do Macaco" são o mesmo item com
-- atributos diferentes; guarda o menor preço de cada uma
------------------------------------------------------------------------
local NOT_GEAR = { [""] = true, INVTYPE_BAG = true, INVTYPE_TABARD = true, INVTYPE_BODY = true,
	INVTYPE_AMMO = true, INVTYPE_QUIVER = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_NON_EQUIP = true }

-- 1.63.1: a leitura rápida da 1.62 criou peças "item:ID::::::N" com o
-- número errado no lugar do sufixo (no Forever o "...da Cura" vem como
-- bônus no fim do link); um link de verdade nunca tem só isso: limpa uma vez
local function CleanQuickKeys(g)
	local n = 0
	for k in pairs(g.items) do
		if type(k) == "string" and k:match("^item:%d+::::::%-?%d+$") then
			g.items[k] = nil
			n = n + 1
		end
	end
	return n
end
local function GearStore()
	local d = D()
	d.gear = type(d.gear) == "table" and d.gear or {}
	local k = RealmKey()
	d.gear[k] = type(d.gear[k]) == "table" and d.gear[k] or {}
	local g = d.gear[k]
	if type(g.items) ~= "table" then g.items = {} end
	if not g.fixQ then
		g.fixQ = 1
		CleanQuickKeys(g)
	end
	return g
end
AH.CleanQuickKeys = CleanQuickKeys
AH.GearStore = GearStore

-- "item:123:...": sem o número único do anúncio, o nível e a spec de quem viu
local function GearKey(link)
	if type(link) ~= "string" or IsSecret(link) then return nil end
	local str = link:match("|H(item:[^|]+)|h") or link:match("^(item:[%-%d:]+)$")
	if not str then return nil end
	local f = {}
	for v in (str .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
	if not tonumber(f[2]) then return nil end
	f[9], f[10], f[11] = "", "", ""
	local out = table.concat(f, ":")
	return (out:gsub(":+$", ""))
end
AH.GearKey = GearKey

local locCache = {}
local function EquipLoc(itemID)
	local c = locCache[itemID]
	if c == nil then
		c = false
		local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
		if fn then
			local ok, _, _, _, loc = pcall(fn, itemID)
			if ok and type(loc) == "string" and not NOT_GEAR[loc] then c = loc end
		end
		locCache[itemID] = c
	end
	return c
end
AH.EquipLoc = EquipLoc

function AH.GearPrice(key)
	local v = key and GearStore().items[key]
	return type(v) == "string" and tonumber(v:match("^(%d+)")) or nil
end
function AH.GearInfo()
	local g = GearStore()
	return tonumber(g.n) or 0, tonumber(g.t)
end

------------------------------------------------------------------------
-- 1. Varredura completa do leilão
------------------------------------------------------------------------
local scan = { want = false, busy = false }
AH.scan = scan

-- quando foi a última varredura completa deste reino (ou nil)
function AH.LastScan()
	local t = NS.db and D().lastScan
	return type(t) == "table" and tonumber(t[RealmKey()]) or nil
end

function AH.ScanWait()
	local last = tonumber(D().lastScan and D().lastScan[RealmKey()])
	if not last then return 0 end -- (nunca varreu)
	return math.max(0, SCAN_WAIT - (Now() - last))
end

function AH.StartScan()
	if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then return false, "noapi" end
	if scan.busy or scan.want then return false, "busy" end
	if AH.ScanWait() > 0 then return false, "wait" end
	scan.want = true
	scan.at = GetTime and GetTime() or 0
	scan.read, scan.total = 0, 0
	scan.wn, scan.wat = nil, nil
	local ok = pcall(C_AuctionHouse.ReplicateItems)
	if not ok then
		scan.want = false
		return false, "fail"
	end
	if AH.Watch then AH.Watch() end
	if AH.Tick then AH.Tick() end
	D().lastScan = type(D().lastScan) == "table" and D().lastScan or {}
	D().lastScan[RealmKey()] = Now()
	NS.Print(L.AH_SCAN_START)
	return true
end

-- lê os resultados aos pedaços (muitos itens: sem travar o jogo)
local reader = CreateFrame("Frame")
reader:Hide()
-- source "other": a varredura foi de outro addon (a gente só leu)
function AH.ReadReplicate(perFrame, source)
	if not (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems) then return end
	local okN, n = pcall(C_AuctionHouse.GetNumReplicateItems)
	if not okN or type(n) ~= "number" or n <= 0 then return end
	scan.busy, scan.want = true, false
	scan.read, scan.total = 0, n
	if AH.Tick then AH.Tick() end
	scan.lastN, scan.readAt = n, GetTime and GetTime() or 0
	local i, mins, gear, retry, lots = 0, {}, {}, {}, {}
	local fin, fi, finP, got = nil, 1, nil, 0 -- (o fim: os preços, aos pedaços)
	local function Gear(idx, itemID, unit, level, quality)
		local okL, link = pcall(C_AuctionHouse.GetReplicateItemLink, idx)
		local key = okL and GearKey(link)
		if not key then
			retry[#retry + 1] = { idx, itemID, unit, level, quality }
			return
		end
		local old = gear[key]
		if not old or unit < old[1] then gear[key] = { unit, level, quality } end
	end
	local function SaveGear()
		local items, got = {}, 0
		for k, v in pairs(gear) do
			items[k] = string.format("%d:%d:%d", math.floor(v[1] + 0.5), tonumber(v[2]) or 0, tonumber(v[3]) or 0)
			got = got + 1
		end
		-- uma leitura sem nenhuma peça não apaga a anterior
		if got > 0 then
			local g = GearStore()
			local oldN = tonumber(g.n) or 0
			local recent = tonumber(g.t) and (Now() - g.t) < 2 * 86400
			if recent and oldN > 0 and got < oldN * 0.5 then
				-- o jogo não mandou tudo desta vez: junta com a anterior
				for k, v in pairs(items) do g.items[k] = v end
				local c = 0
				for _ in pairs(g.items) do c = c + 1 end
				g.n = c
				NS.Print(string.format(L.AH_GEAR_PARTIAL, got, c))
			else
				g.items, g.n, g.t = items, got, Now()
				NS.Print(string.format(L.AH_GEAR_DONE, got))
			end
			-- histórico dos itens da Lista e das peças que você tem
			local up = NS.Upgrades
			local w = up and up.HuntWatch and up.HuntWatch()
			local own = NS.Lucro and NS.Lucro.Owned and NS.Lucro.Owned()
			for _, set in ipairs({ w or {}, own or {} }) do
				for k in pairs(set) do
					local p = items[k] and tonumber(tostring(items[k]):match("^(%d+)"))
					if p then AH.HistSee(k, p) end
				end
			end
		end
		if NS.Upgrades and NS.Upgrades.AHChanged then NS.Upgrades.AHChanged() end
		if AH.UpdateButton then AH.UpdateButton() end
	end
	-- peças que o jogo ainda não tinha carregado: pede e tenta de novo
	-- enquanto continuarem chegando (até uns 40 s); as que não chegarem
	-- ficam pelo número do item (sem o sufixo), para o preço não se perder
	local tries, lastLeft, stuck = 0, math.huge, 0
	local function Leftovers()
		local have = {}
		for k in pairs(gear) do
			local id = tonumber(k:match("^item:(%d+)"))
			if id then have[id] = true end
		end
		for _, r in ipairs(retry) do
			if not have[r[2]] then
				local key = "item:" .. r[2]
				local old = gear[key]
				if not old or r[3] < old[1] then gear[key] = { r[3], r[4], r[5] } end
			end
		end
		retry = {}
	end
	local asked = {} -- (cada item é pedido ao jogo uma vez só nesta varredura)
	local function Retry()
		if #retry == 0 then SaveGear() return end
		tries = tries + 1
		local okN2, n2 = pcall(C_AuctionHouse.GetNumReplicateItems)
		if not okN2 or n2 ~= n then Leftovers() SaveGear() return end
		local list = retry
		retry = {}
		for _, r in ipairs(list) do Gear(r[1], r[2], r[3], r[4], r[5]) end
		if #retry == 0 then SaveGear() return end
		if #retry < lastLeft then stuck = 0 else stuck = stuck + 1 end
		lastLeft = #retry
		if tries >= 8 or stuck >= 2 then Leftovers() SaveGear() return end
		local nAsk = 0
		for _, r in ipairs(retry) do
			if nAsk >= 200 then break end
			if not asked[r[2]] and C_Item and C_Item.RequestLoadItemDataByID then
				asked[r[2]] = true
				nAsk = nAsk + 1
				pcall(C_Item.RequestLoadItemDataByID, r[2])
			end
		end
		if C_Timer and C_Timer.After then C_Timer.After(2, Retry) else SaveGear() end
	end
	reader:SetScript("OnUpdate", function(self)
		-- (600 por quadro: um pouco mais devagar, mas o jogo não engasga)
		local stop = math.min(n, i + (perFrame or 600))
		while i < stop do
			local ok, _, _, count, quality, _, level, _, _, _, buyout, _, _, _, owner, _, _, itemID =
				pcall(C_AuctionHouse.GetReplicateItemInfo, i)
			if ok and type(itemID) == "number" and type(buyout) == "number" and not IsSecret(buyout) and buyout > 0 then
				local cnt = math.max(1, tonumber(count) or 1)
				local unit = buyout / cnt
				if not mins[itemID] or unit < mins[itemID] then mins[itemID] = unit end
				-- (cada anúncio: para o preço de mercado)
				local lt = lots[itemID]
				if not lt then lt = {} lots[itemID] = lt end
				lt[#lt + 1] = { unit, cnt, owner }
				if cnt == 1 and type(quality) == "number" and quality >= 2 and EquipLoc(itemID) then
					Gear(i, itemID, unit, type(level) == "number" and level or 0, quality)
				end
			end
			i = i + 1
		end
		scan.read = i
		if i >= n then
			-- o fim: guarda os preços 500 itens por quadro (antes eram 10-20 mil de uma
			-- vez, num quadro só: o jogo congelava um tempo em PC mais fraco)
			if not fin then
				fin, fi, finP = {}, 1, Prices()
				for id in pairs(mins) do fin[#fin + 1] = id end
				return
			end
			local last = math.min(#fin, fi + 499)
			for k = fi, last do
				local id = fin[k]
				SeePrice(id, mins[id], finP, MarketOf(lots[id]), SellersOf(lots[id]), UnitsOf(lots[id]))
				lots[id] = nil
				got = got + 1
			end
			fi = last + 1
			if fi <= #fin then return end
			fin, finP = nil, nil
			self:SetScript("OnUpdate", nil)
			self:Hide()
			lots = nil
			scan.busy = false
			NS.Print(string.format(source == "other" and L.AH_SCAN_OTHER or L.AH_SCAN_DONE, got))
			if AH.Changed then AH.Changed() end
			if AH.UpdateButton then AH.UpdateButton() end
			-- preços novos: a rota das profissões (e a lista de compras) refaz
			if NS.Prof and NS.Prof.Invalidate then
				pcall(NS.Prof.Invalidate)
				if NS.Prof.PaintAH then pcall(NS.Prof.PaintAH) end
			end
			if NS.Refresh then NS.Refresh() end
			Retry()
		end
	end)
	reader:Show()
end

-- a varredura de outro addon (Auctionator, ...) também serve: o jogo avisa
-- todo mundo; espera os avisos pararem (vêm muitos seguidos) e lê
local other = CreateFrame("Frame")
other:Hide()
local oacc = 0
other:SetScript("OnUpdate", function(self, e)
	oacc = oacc + e
	if oacc < 3 then return end
	self:Hide()
	AH.ReadOther(true)
end)
function AH.OtherSoon()
	oacc = 0
	other:Show()
end
-- fresh: veio de uma varredura que acabou de acontecer (conta os 15 min)
function AH.ReadOther(fresh)
	if scan.want or scan.busy or not (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems) then return false end
	local okN, n = pcall(C_AuctionHouse.GetNumReplicateItems)
	if not okN or type(n) ~= "number" or n <= 0 or n == scan.lastN then return false end
	local now = GetTime and GetTime() or 0
	if scan.readAt and now - scan.readAt < 10 then return false end
	if fresh then
		D().lastScan = type(D().lastScan) == "table" and D().lastScan or {}
		D().lastScan[RealmKey()] = Now()
	end
	AH.ReadReplicate(nil, "other")
	return true
end

-- Vigia da varredura: o jogo avisa (REPLICATE_ITEM_LIST_UPDATE) quando os
-- dados chegam, mas se o aviso não vier a Engenhoca confere sozinha a cada
-- meio segundo; sem resposta em 90 s, desiste e avisa (não fica travada).
local SCAN_TIMEOUT = 90
local watcher = CreateFrame("Frame")
watcher:Hide()
local wacc = 0
watcher:SetScript("OnUpdate", function(self, e)
	wacc = wacc + e
	if wacc < 0.5 then return end
	wacc = 0
	if not scan.want then
		self:Hide()
		return
	end
	local okN, n = pcall(C_AuctionHouse.GetNumReplicateItems)
	local now = GetTime and GetTime() or 0
	-- o jogo manda os anúncios aos poucos: só lê quando a conta parar de
	-- crescer por 2 s (antes lia o 1º pedaço: "o jogo mandou só 612 peças")
	if okN and type(n) == "number" and n > 0 then
		if n ~= scan.wn then
			scan.wn, scan.wat = n, now
		elseif now - (scan.wat or now) >= 2 then
			self:Hide()
			AH.ReadReplicate()
			return
		end
	end
	if now - (scan.at or now) > SCAN_TIMEOUT then
		scan.want = false
		self:Hide()
		NS.Print(L.AH_SCAN_TIMEOUT)
		if AH.UpdateButton then AH.UpdateButton() end
	end
end)
function AH.Watch()
	wacc = 0
	watcher:Show()
end
AH.SCAN_TIMEOUT = SCAN_TIMEOUT
AH.watcher = watcher

-- buscas que você faz no leilão também guardam o preço
-- SELL.fresh[itemID] = { at, low = menor preço de agora, mine = o menor é seu,
-- none = ninguém vendendo }: vale por 5 min (usado para anunciar)
local SELL = { fresh = {}, pend = {}, tries = {} }
AH.SELL = SELL
local function Fresh(itemID, low, mine)
	if type(itemID) ~= "number" then return end
	SELL.pend[itemID], SELL.tries[itemID] = nil, nil
	local ok = type(low) == "number" and not IsSecret(low) and low > 0
	SELL.fresh[itemID] = { at = GetTime and GetTime() or 0, low = ok and math.floor(low + 0.5) or nil,
		mine = ok and mine == true or nil, none = not ok or nil }
	if AH.SellDirty then AH.SellDirty() end
end
local function FromCommodity(itemID)
	local A = C_AuctionHouse
	local fn = A and A.GetCommoditySearchResultInfo
	if not fn or type(itemID) ~= "number" then return end
	local okN, n = pcall(A.GetNumCommoditySearchResults or function() return 1 end, itemID)
	local ok, r = pcall(fn, itemID, 1)
	if ok and type(r) == "table" then
		-- todos os anúncios que vieram: o preço de mercado
		local rows = {}
		for i = 1, (okN and tonumber(n) or 0) do
			local okR, x = pcall(fn, itemID, i)
			if okR and type(x) == "table" and type(x.unitPrice) == "number" and not IsSecret(x.unitPrice) then
				rows[#rows + 1] = { x.unitPrice, tonumber(x.quantity) or 1 }
			end
		end
		local okT, total = pcall(A.GetCommoditySearchResultsQuantity or function() return nil end, itemID)
		SeePrice(itemID, r.unitPrice, nil, MarketOf(rows, okT and total or nil), SellersOf(rows),
			UnitsOf(rows, okT and total or nil))
		Fresh(itemID, r.unitPrice, r.containsOwnerItem == true and not IsSecret(r.containsOwnerItem))
	elseif okN and n == 0 then
		Fresh(itemID, nil)
	end
end
local function FromItemKey(itemKey)
	local A = C_AuctionHouse
	local fn = A and A.GetItemSearchResultInfo
	if not (fn and type(itemKey) == "table") then return end
	local okN, n = pcall(A.GetNumItemSearchResults or function() return 1 end, itemKey)
	local ok, r = pcall(fn, itemKey, 1)
	if ok and type(r) == "table" and type(r.buyoutAmount) == "number" then
		local unit = r.buyoutAmount / math.max(1, tonumber(r.quantity) or 1)
		local rows = {}
		for i = 1, (okN and tonumber(n) or 0) do
			local okR, x = pcall(fn, itemKey, i)
			if okR and type(x) == "table" and type(x.buyoutAmount) == "number" and not IsSecret(x.buyoutAmount) then
				local q = math.max(1, tonumber(x.quantity) or 1)
				rows[#rows + 1] = { x.buyoutAmount / q, q }
			end
		end
		local okT, total = pcall(A.GetItemSearchResultsQuantity or function() return nil end, itemKey)
		SeePrice(itemKey.itemID, unit, nil, MarketOf(rows, okT and total or nil), SellersOf(rows),
			UnitsOf(rows, okT and total or nil))
		Fresh(itemKey.itemID, unit, r.containsOwnerItem == true and not IsSecret(r.containsOwnerItem))
	elseif okN and n == 0 then
		Fresh(itemKey.itemID, nil)
	end
end

-- O que você vê no leilão corrige o preço das peças das Melhorias (a
-- varredura completa é uma foto: depois dela peças vendem e chegam outras).
--   lista da busca (um por item): o menor preço de cada um
--   anúncios de um item: o preço exato de cada peça; com a lista inteira,
--   a peça que não está mais lá foi vendida e sai
-- id e "variante" da peça: o sufixo (campo 8) ou, no Forever, o 1º bônus
-- do fim do link ("...:1:12735" = "da Cura")
local function KeyParts(k)
	local f = {}
	for v in (tostring(k) .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
	local suf = f[8] or ""
	if suf == "0" then suf = "" end
	if suf == "" and (tonumber(f[14]) or 0) >= 1 and tonumber(f[15]) then suf = f[15] end
	return tonumber(f[2]), suf
end
AH.KeyParts = KeyParts
local function SuffixStr(itemKey)
	local s = tonumber(itemKey.itemSuffix) or 0
	return s ~= 0 and tostring(s) or ""
end
-- { [itemID] = { key, ... } } só dos itens pedidos
local function KeysOf(items, want)
	local out = {}
	for k in pairs(items) do
		-- (o número do item vem logo depois de "item:": confere antes de desmontar a chave
		-- inteira; são milhares de chaves a cada página do leilão)
		local pre = tonumber(tostring(k):match("^[^:]*:(%d+)"))
		local id, suf
		if pre and want[pre] then id, suf = KeyParts(k) end
		if id and want[id] then
			out[id] = out[id] or {}
			table.insert(out[id], { k = k, suf = suf })
		end
	end
	return out
end
local function SetGearPrice(items, k, price)
	local v = items[k]
	if not v then return false end
	local rest = tostring(v):match("^%d+(:.*)$") or ""
	local nv = tostring(math.floor(price + 0.5)) .. rest
	AH.HistSee(k, price) -- visto agora (mesmo que igual)
	if nv == v then return false end
	items[k] = nv
	return true
end
local function GearTouched()
	if NS.Upgrades and NS.Upgrades.AHChanged then NS.Upgrades.AHChanged() end
end
function AH.GearFromBrowse()
	local A = C_AuctionHouse
	if not (A and A.GetBrowseResults) then return end
	local ok, list = pcall(A.GetBrowseResults)
	if not ok or type(list) ~= "table" then return end
	local g = GearStore()
	if type(g.items) ~= "table" then return end
	local want, rows = {}, {}
	for _, r in ipairs(list) do
		local key, p = r.itemKey, r.minPrice
		if type(key) == "table" and type(key.itemID) == "number" and type(p) == "number" and not IsSecret(p) and p > 0 then
			want[key.itemID] = true
			rows[#rows + 1] = { id = key.itemID, suf = SuffixStr(key), p = p }
		end
	end
	if #rows == 0 then return end
	local byId, changed = KeysOf(g.items, want), false
	for _, r in ipairs(rows) do
		for _, e in ipairs(byId[r.id] or {}) do
			if e.suf == r.suf then changed = SetGearPrice(g.items, e.k, r.p) or changed end
		end
	end
	if changed then GearTouched() end
end
function AH.GearFromItemSearch(itemKey)
	local A = C_AuctionHouse
	if type(itemKey) ~= "table" or type(itemKey.itemID) ~= "number" then return end
	if not (A and A.GetItemSearchResultInfo and A.GetNumItemSearchResults) then return end
	local g = GearStore()
	if type(g.items) ~= "table" then return end
	local okN, n = pcall(A.GetNumItemSearchResults, itemKey)
	if not okN or type(n) ~= "number" then return end
	local seen = {}
	for i = 1, n do
		local ok, r = pcall(A.GetItemSearchResultInfo, itemKey, i)
		local p = ok and type(r) == "table" and r.buyoutAmount
		if type(p) == "number" and not IsSecret(p) and p > 0 and (tonumber(r.quantity) or 1) == 1 then
			local key = GearKey(r.itemLink)
			if key and (not seen[key] or p < seen[key]) then seen[key] = p end
		end
	end
	local changed = false
	for key, p in pairs(seen) do changed = SetGearPrice(g.items, key, p) or changed end
	local okF, full = pcall(A.HasFullItemSearchResults or function() return false end, itemKey)
	full = okF and full == true
	if full then
		local suf = SuffixStr(itemKey)
		local byId = KeysOf(g.items, { [itemKey.itemID] = true })
		for _, e in ipairs(byId[itemKey.itemID] or {}) do
			if e.suf == suf and not seen[e.k] then
				g.items[e.k] = nil
				changed = true
			end
		end
	end
	if changed then GearTouched() end
	return seen, full
end

-- Leitura rápida (a qualquer hora, sem os 15 min): busca vazia no leilão,
-- página por página. Traz o menor preço de cada item (e de cada variante,
-- "...da Cura"), não cada anúncio. Só atualiza preços: não tira peças.
local quick = { busy = false }
AH.quick = quick
local QUICK_TIMEOUT = 20
local function Ready()
	local A = C_AuctionHouse
	if not (A and A.IsThrottledMessageSystemReady) then return true end
	local ok, r = pcall(A.IsThrottledMessageSystemReady)
	return not ok or r ~= false
end
local function BrowseList()
	local ok, list = pcall(C_AuctionHouse.GetBrowseResults)
	return ok and type(list) == "table" and list or {}
end
function AH.QuickBusy() return quick.busy end
local function QuickFinish(full)
	quick.busy, quick.wait = false, nil
	if quick.frame then quick.frame:Hide() end
	local list = BrowseList()
	if #list == 0 then full = false end
	local mins, suf, units = {}, {}, {}
	for _, r in ipairs(list) do
		local key, p = r.itemKey, r.minPrice
		if type(key) == "table" and type(key.itemID) == "number" and (tonumber(key.battlePetSpeciesID) or 0) == 0
			and type(p) == "number" and not IsSecret(p) and p > 0 and r.totalQuantity ~= 0 then
			local id = key.itemID
			if not mins[id] or p < mins[id] then mins[id] = p end
			local tq = r.totalQuantity
			if type(tq) == "number" and not IsSecret(tq) then units[id] = (units[id] or 0) + tq end
			if EquipLoc(id) then
				local sf = SuffixStr(key)
				suf[id] = suf[id] or {}
				if not suf[id][sf] or p < suf[id][sf] then suf[id][sf] = p end
			end
		end
	end
	local got = 0
	local P = Prices()
	for id, p in pairs(mins) do
		SeePrice(id, p, P, nil, nil, units[id])
		got = got + 1
	end
	-- peças já conhecidas: preço novo só quando a variante bate certinho.
	-- A rápida NÃO tira peça nenhuma: ela não sabe ao certo qual variante
	-- ("...da Cura") cada resultado é; quem tira a vendida é a completa.
	local g = GearStore()
	local have, diag = {}, {}
	for k in pairs(g.items) do
		local id, sf = KeyParts(k)
		if id then
			have[id] = have[id] or {}
			have[id][sf] = true
			local p = suf[id] and suf[id][sf]
			if p then
				SetGearPrice(g.items, k, p)
			elseif suf[id] and sf ~= "" and #diag < 15 then
				diag[#diag + 1] = k
			end
		end
	end
	-- (para conferir depois como o jogo manda as variantes)
	if #diag > 0 then
		local out = {}
		for _, k in ipairs(diag) do
			local id = KeyParts(k)
			local parts = {}
			for sf, p in pairs(suf[id] or {}) do parts[#parts + 1] = (sf == "" and "-" or sf) .. "=" .. p end
			out[#out + 1] = k .. " | " .. table.concat(parts, " ")
		end
		D().diagQuick = out
	end
	-- peça nova sem variante: entra pelo número do item (com variante não
	-- dá para montar o link certo: fica para a leitura completa)
	local info = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	local pend = {}
	local function Add(id, sf, p)
		local ok, _, _, q, _, minLv = pcall(info, id)
		if not ok or q == nil then return false end
		if (tonumber(q) or 0) >= 2 then
			g.items["item:" .. id] = string.format("%d:%d:%d", math.floor(p + 0.5), tonumber(minLv) or 0, tonumber(q) or 0)
		end
		return true
	end
	for id, ss in pairs(suf) do
		for sf, p in pairs(ss) do
			if info and sf == "" and not have[id] and not Add(id, sf, p) then
				pend[#pend + 1] = { id, sf, p }
				if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
			end
		end
	end
	local function Count()
		local c = 0
		for _ in pairs(g.items) do c = c + 1 end
		g.n = c
		return c
	end
	local pieces = Count()
	if #pend > 0 and C_Timer and C_Timer.After then
		-- as que o jogo ainda não tinha carregado: mais uma chance
		C_Timer.After(3, function()
			for _, x in ipairs(pend) do Add(x[1], x[2], x[3]) end
			Count()
			GearTouched()
		end)
	end
	NS.Print(string.format(full and L.AH_QUICK_DONE or L.AH_QUICK_PART, got, pieces))
	GearTouched()
	if NS.Prof and NS.Prof.Invalidate then pcall(NS.Prof.Invalidate) end
	if AH.Changed then AH.Changed() end
	if AH.UpdateButton then AH.UpdateButton() end
	if NS.Refresh then NS.Refresh() end
end
local function QuickTick()
	if not quick.busy then return end
	local A = C_AuctionHouse
	local now = GetTime and GetTime() or 0
	if quick.wait then
		if now - (quick.at or now) > QUICK_TIMEOUT then QuickFinish(false) end -- o jogo parou de responder
		return
	end
	if not Ready() then return end
	if quick.sent then
		local ok, full = pcall(A.HasFullBrowseResults)
		if ok and full then QuickFinish(true) return end
	end
	quick.wait, quick.at = true, now
	local ok
	if not quick.sent then
		quick.sent = true
		ok = pcall(A.SendBrowseQuery, { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
	else
		ok = pcall(A.RequestMoreBrowseResults)
	end
	if not ok then QuickFinish(false) end
end
local function QuickEvent(_, event, added)
	if not quick.busy then return end
	if event == "AUCTION_HOUSE_CLOSED" then QuickFinish(false) return end
	quick.wait = nil
	-- página nova: soma só o que chegou (a lista inteira pode ser grande)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and type(added) == "table" then
		quick.n = (quick.n or 0) + #added
	else
		quick.n = #BrowseList()
	end
end
function AH.QuickScan()
	local A = C_AuctionHouse
	if not (A and A.SendBrowseQuery and A.GetBrowseResults and A.HasFullBrowseResults and A.RequestMoreBrowseResults) then
		return false, "noapi"
	end
	if quick.busy or scan.busy or scan.want then return false, "busy" end
	if not quick.frame then
		local f = CreateFrame("Frame")
		for _, ev in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_CLOSED" }) do
			pcall(f.RegisterEvent, f, ev)
		end
		f:SetScript("OnEvent", QuickEvent)
		local acc = 0
		f:SetScript("OnUpdate", function(_, el)
			acc = acc + el
			if acc < 0.2 then return end
			acc = 0
			QuickTick()
		end)
		quick.frame = f
	end
	quick.busy, quick.sent, quick.wait, quick.n = true, false, nil, 0
	quick.frame:Show()
	if AH.Tick then AH.Tick() end
	NS.Print(L.AH_QUICK_START)
	return true
end
function AH.QuickStop()
	if quick.busy then QuickFinish(false) end
end

------------------------------------------------------------------------
-- 2. Separar a bolsa: Guardar / Leiloar / Vender
------------------------------------------------------------------------
-- materiais (classe 7 do jogo) que cada profissão de FAZER usa
-- (5 tecido, 6 couro, 7 metal e pedra, 8 carne, 9 erva, 10 elemental,
-- 12 encantamento, 1 peças, 2 explosivos, 3 dispositivos)
-- reagentes de cada classe (itens do jogo: números fixos)
local CLASS_REAGENTS = {
	SHAMAN = { 17030, 17057, 17058 },                 -- Ankh, Óleo de Peixe, Escama de Peixe Brilhante
	MAGE = { 17031, 17032, 17056, 17020 },            -- runas de Teletransporte e de Portal, Pena Leve, Pó Arcano
	PRIEST = { 17028, 17029, 17056 },                 -- Vela Sagrada, Vela Consagrada, Pena Leve
	PALADIN = { 17033, 21177 },                       -- Símbolo da Divindade, Símbolo dos Reis
	DRUID = { 17034, 17035, 17036, 17037, 17038, 17021, 17026 }, -- sementes (Renascimento), Frutos/Raiz (Dom da Natureza)
	WARLOCK = { 6265, 5565, 16583 },                  -- Fragmento de Alma, Pedra Infernal, Estatueta Demoníaca
	ROGUE = { 5140, 5530, 2928, 2930, 5173, 3371, 3372, 8925, 8923, 8924 }, -- pós e ingredientes de veneno
}
local reagentOf = {}
for cls, list in pairs(CLASS_REAGENTS) do
	for _, id in ipairs(list) do
		reagentOf[id] = reagentOf[id] or {}
		reagentOf[id][cls] = true
	end
end
AH.CLASS_REAGENTS = CLASS_REAGENTS

-- reagente da sua classe? true (sua) / false (de outra classe) / nil (não é reagente de classe)
function AH.ClassReagent(itemID)
	local r = reagentOf[itemID]
	if not r then return nil end
	local _, cls = UnitClass("player")
	return r[cls or ""] == true
end

local USES = {
	[5] = { 197, 129 }, [6] = { 165 }, [7] = { 164, 202 }, [8] = { 185 }, [9] = { 171 },
	[10] = { 164, 165, 197, 202, 171, 333 }, [12] = { 333 }, [1] = { 202 }, [2] = { 202 }, [3] = { 202 },
}
AH.USES = USES

local profCache, profAt = nil, 0
-- as suas profissões (números das linhas de habilidade: 197 Alfaiataria...)
function AH.MyProfessions()
	local now = GetTime and GetTime() or 0
	if profCache and now - profAt < 30 then return profCache end
	local out = {}
	if GetProfessions and GetProfessionInfo then
		local list = { pcall(GetProfessions) }
		if list[1] then
			for i = 2, #list do
				local idx = list[i]
				if idx then
					local ok, pname, _, _, _, _, _, line = pcall(GetProfessionInfo, idx)
					if ok and type(line) == "number" then
						out[line] = (type(pname) == "string" and not IsSecret(pname) and pname ~= "") and pname or true
					end
				end
			end
		end
	end
	if next(out) == nil then
		local ld = rawget(_G, "QuestieLoader")
		if type(ld) == "table" and ld.ImportModule then
			local okM, P = pcall(ld.ImportModule, ld, "QuestieProfessions")
			if okM and P and P.GetPlayerProfessions then
				local ok, list = pcall(P.GetPlayerProfessions, P)
				if ok and type(list) == "table" then
					for k in pairs(list) do if type(k) == "number" then out[k] = true end end
				end
			end
		end
	end
	profCache, profAt = out, now
	return out
end
local setCache, setAt = nil, 0
local knownCache, matsCache = {}, nil
function AH.ResetCaches() profCache, setCache, knownCache, matsCache = nil, nil, {}, nil end

-- O que cada profissão sua ainda usa para SUBIR de nível. O jogo só diz isso
-- com a janela da profissão aberta: a Engenhoca lê cada receita (cor e
-- materiais) e guarda. Receita cinza (já não sobe) não conta.
local LEVELS = { optimal = true, medium = true, easy = true, difficult = true }
AH.LEVELS = LEVELS
local function CharKey()
	local n = UnitName and UnitName("player") or "?"
	local r = GetRealmName and GetRealmName() or "?"
	return tostring(n) .. "-" .. tostring(r)
end
local function ProfStore(create)
	local d = D()
	if type(d.profs) ~= "table" then
		if not create then return nil end
		d.profs = {}
	end
	local k = CharKey()
	if type(d.profs[k]) ~= "table" then
		if not create then return nil end
		d.profs[k] = {}
	end
	return d.profs[k]
end
local function LinkID(link)
	if type(link) ~= "string" or IsSecret(link) then return nil end
	return tonumber(link:match("item:(%d+)"))
end
-- cor da receita na janela nova de profissões (0 laranja, 1 amarela, 2 verde, 3 cinza)
local REL = { [0] = "optimal", [1] = "medium", [2] = "easy", [3] = "trivial" }
local function Store(prof)
	local store = ProfStore(true)
	local p = type(store[prof]) == "table" and store[prof] or { recipes = {} }
	if type(p.recipes) ~= "table" then p.recipes = {} end
	store[prof] = p
	return p
end

-- janela de profissão do jogo novo (a do Forever): C_TradeSkillUI
local function ReadModern()
	local T = C_TradeSkillUI
	if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetBaseProfessionInfo) then return false end
	-- janela de outra pessoa (link) ou da guilda: não é sua
	for _, fn in ipairs({ T.IsTradeSkillLinked, T.IsTradeSkillGuild, T.IsNPCCrafting }) do
		if fn then
			local ok, v = pcall(fn)
			if ok and v == true then return true end
		end
	end
	local okB, base = pcall(T.GetBaseProfessionInfo)
	local prof = okB and type(base) == "table" and base.professionName
	if type(prof) ~= "string" or IsSecret(prof) or prof == "" then return true end
	local okI, ids = pcall(T.GetAllRecipeIDs)
	if not okI or type(ids) ~= "table" or #ids == 0 then return true end
	-- logo depois de trocar de profissão a lista pode ainda ser a anterior
	if T.GetProfessionInfoByRecipeID then
		local okP, pi = pcall(T.GetProfessionInfoByRecipeID, ids[1])
		if okP and type(pi) == "table" then
			local a, b = pi.professionName, pi.parentProfessionName
			local known = (type(a) == "string" and a ~= "") or (type(b) == "string" and b ~= "")
			local match = (a == prof) or (b == prof)
				or (type(a) == "string" and a:find(prof, 1, true) ~= nil)
			if known and not match then return true end
		end
	end
	local p = Store(prof)
	local E = Enum and Enum.TradeskillRelativeDifficulty
	for _, id in ipairs(ids) do
		local ok, info = pcall(T.GetRecipeInfo, id)
		if ok and type(info) == "table" and info.learned == true and type(info.name) == "string" and not IsSecret(info.name) then
			local d = info.relativeDifficulty
			local typ = REL[d]
			if E and d ~= nil then
				if d == E.Optimal then typ = "optimal" elseif d == E.Medium then typ = "medium"
				elseif d == E.Easy then typ = "easy" elseif d == E.Trivial then typ = "trivial" end
			end
			local r = {}
			if T.GetRecipeSchematic then
				local okS, sc = pcall(T.GetRecipeSchematic, id, false)
				for _, slot in ipairs(okS and type(sc) == "table" and type(sc.reagentSlotSchematics) == "table" and sc.reagentSlotSchematics or {}) do
					local rg = type(slot) == "table" and type(slot.reagents) == "table" and slot.reagents[1]
					if type(rg) == "table" and type(rg.itemID) == "number" then r[#r + 1] = rg.itemID end
				end
			end
			p.recipes[info.name] = { t = typ or "optimal", r = r }
		end
	end
	matsCache = nil
	if AH.Changed then AH.Changed() end
	return true
end
AH.ReadModern = ReadModern

-- lê a lista aberta. kind: "trade" (quase todas) ou "craft" (Encantamento)
function AH.ReadProfession(kind)
	local craft = kind == "craft"
	if not craft and ReadModern() then return end
	local lineFn = rawget(_G, craft and "GetCraftDisplaySkillLine" or "GetTradeSkillLine")
	local numFn = rawget(_G, craft and "GetNumCrafts" or "GetNumTradeSkills")
	local infoFn = rawget(_G, craft and "GetCraftInfo" or "GetTradeSkillInfo")
	local nrFn = rawget(_G, craft and "GetCraftNumReagents" or "GetTradeSkillNumReagents")
	local rlFn = rawget(_G, craft and "GetCraftReagentItemLink" or "GetTradeSkillReagentItemLink")
	if not (lineFn and numFn and infoFn and nrFn and rlFn) then return end
	local okL, prof = pcall(lineFn)
	if not okL or type(prof) ~= "string" or IsSecret(prof) or prof == "" or prof == "UNKNOWN" then return end
	local okN, n = pcall(numFn)
	n = okN and tonumber(n) or 0
	if n <= 0 then return end
	local p = Store(prof)
	for i = 1, n do
		local ok, name, a2, a3 = pcall(infoFn, i)
		local typ = craft and a3 or a2
		if ok and type(name) == "string" and not IsSecret(name) and type(typ) == "string" and not IsSecret(typ)
			and typ ~= "header" and typ ~= "subheader" then
			local r = {}
			local okR, nr = pcall(nrFn, i)
			for j = 1, (okR and tonumber(nr) or 0) do
				local okI, link = pcall(rlFn, i, j)
				local id = okI and LinkID(link)
				if id then r[#r + 1] = id end
			end
			p.recipes[name] = { t = typ, r = r }
		end
	end
	matsCache = nil
	if AH.Changed then AH.Changed() end
end
-- useful: material de receita que ainda sobe; all: material de qualquer
-- receita sua; has: profissões cuja janela você já abriu
function AH.ProfMats()
	if matsCache then return matsCache end
	local useful, all, has = {}, {}, {}
	for prof, p in pairs(ProfStore(false) or {}) do
		has[prof] = true
		for _, rec in pairs(type(p) == "table" and type(p.recipes) == "table" and p.recipes or {}) do
			local up = type(rec) == "table" and LEVELS[rec.t]
			for _, id in ipairs(type(rec) == "table" and type(rec.r) == "table" and rec.r or {}) do
				all[id] = true
				if up then useful[id] = true end
			end
		end
	end
	matsCache = { useful = useful, all = all, has = has }
	return matsCache
end

-- receitas (classe 9 do jogo): tipo da receita -> profissão que aprende
local RECIPE_LINE = { [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185, [6] = 171, [7] = 129,
	[8] = 333, [9] = 356, [10] = 755, [11] = 773 }
AH.RECIPE_LINE = RECIPE_LINE
-- você já aprendeu esta receita? (a dica do jogo diz "Já aprendido")
function AH.RecipeKnown(itemID)
	if knownCache[itemID] ~= nil then return knownCache[itemID] end
	local known = false
	local TI = C_TooltipInfo
	local mark = rawget(_G, "ITEM_SPELL_KNOWN")
	if TI and TI.GetItemByID and type(mark) == "string" then
		local ok, data = pcall(TI.GetItemByID, itemID)
		for _, line in ipairs(ok and type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
			local t = type(line) == "table" and line.leftText
			if type(t) == "string" and not IsSecret(t) and t == mark then known = true break end
		end
	end
	knownCache[itemID] = known
	return known
end
-- itens dos seus conjuntos de equipamento (nunca vende nem leiloa)
local function InSets(itemID)
	local now = GetTime and GetTime() or 0
	if not setCache or now - setAt > 10 then
		setCache, setAt = {}, now
		local ES = C_EquipmentSet
		if ES and ES.GetEquipmentSetIDs and ES.GetItemIDs then
			local ok, ids = pcall(ES.GetEquipmentSetIDs)
			for _, sid in ipairs(ok and ids or {}) do
				local ok2, items = pcall(ES.GetItemIDs, sid)
				for _, iid in pairs(ok2 and items or {}) do
					if type(iid) == "number" then setCache[iid] = true end
				end
			end
		end
	end
	return setCache[itemID] == true
end

-- Itens das missões que estão no seu diário AGORA: os que os objetivos pedem e
-- os que a missão te deu (pelo Questie, se houver) + os nomes que aparecem nos
-- textos dos objetivos (pelo próprio jogo). Item de missão fora disso = de
-- missão que você não tem (já entregou, abandonou ou ainda nem pegou).
local questCache, questAt = nil, 0
local function LogQuestIDs()
	local out = {}
	local QL = C_QuestLog
	if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
		local ok, n = pcall(QL.GetNumQuestLogEntries)
		for i = 1, (ok and tonumber(n) or 0) do
			local okI, info = pcall(QL.GetInfo, i)
			if okI and type(info) == "table" and not info.isHeader and type(info.questID) == "number" then
				out[#out + 1] = info.questID
			end
		end
	elseif GetNumQuestLogEntries and GetQuestLogTitle then
		local ok, n = pcall(GetNumQuestLogEntries)
		for i = 1, (ok and tonumber(n) or 0) do
			local okT, _, _, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
			if okT and not isHeader and type(qid) == "number" then out[#out + 1] = qid end
		end
	end
	return out
end

function AH.ActiveQuestItems()
	local now = GetTime and GetTime() or 0
	if questCache and now - questAt < 5 then return questCache end
	local ids, texts = {}, {}
	local QDB
	local ld = rawget(_G, "QuestieLoader")
	if type(ld) == "table" and ld.ImportModule then
		local ok, m = pcall(ld.ImportModule, ld, "QuestieDB")
		if ok then QDB = m end
	end
	for _, qid in ipairs(LogQuestIDs()) do
		if QDB and QDB.GetQuest then
			local ok, q = pcall(QDB.GetQuest, qid)
			if ok and type(q) == "table" then
				for _, o in ipairs(type(q.ObjectiveData) == "table" and q.ObjectiveData or {}) do
					if type(o) == "table" and o.Type == "item" and type(o.Id) == "number" then ids[o.Id] = true end
				end
				if type(q.sourceItemId) == "number" then ids[q.sourceItemId] = true end
				for _, it in pairs(type(q.requiredSourceItems) == "table" and q.requiredSourceItems or {}) do
					if type(it) == "number" then ids[it] = true end
				end
			end
		end
		if C_QuestLog and C_QuestLog.GetQuestObjectives then
			local ok, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
			for _, o in ipairs(ok and type(objs) == "table" and objs or {}) do
				if type(o) == "table" and type(o.text) == "string" and not IsSecret(o.text) then texts[#texts + 1] = o.text end
			end
		end
	end
	questCache, questAt = { ids = ids, texts = texts }, now
	return questCache
end
function AH.ResetQuests() questCache = nil end

local function ItemName(itemID)
	local fn = (C_Item and C_Item.GetItemNameByID) or nil
	if fn then
		local ok, n = pcall(fn, itemID)
		if ok and type(n) == "string" then return n end
	end
	local gi = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if gi then
		local ok, n = pcall(gi, itemID)
		if ok and type(n) == "string" then return n end
	end
end

-- este item serve para uma missão que você tem agora?
function AH.ForActiveQuest(itemID)
	local a = AH.ActiveQuestItems()
	if a.ids[itemID] then return true end
	local name = ItemName(itemID)
	if name and #name > 2 then
		for _, t in ipairs(a.texts) do
			if t:find(name, 1, true) then return true end
		end
	end
	return false
end

local function ItemInfo(itemID)
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return nil end
	local ok, name, _, quality, itemLevel, _, _, _, _, equipLoc, _, sellPrice, classID, subClassID, bindType = pcall(fn, itemID)
	if not ok or not name then return nil end
	local ilvl = tonumber(itemLevel) or 0
	if ilvl <= 0 and C_Item and C_Item.GetDetailedItemLevelInfo then
		local okL, det = pcall(C_Item.GetDetailedItemLevelInfo, itemID)
		if okL and type(det) == "number" and not IsSecret(det) then ilvl = det end
	end
	return { quality = quality, ilvl = ilvl, loc = equipLoc, sell = tonumber(sellPrice) or 0, class = classID, sub = subClassID, bind = bindType }
end
AH.ItemInfo = ItemInfo

------------------------------------------------------------------------
-- Desencantar (Classic / WoW Forever): o que cai de cada equipamento
-- verde/azul/épico por nível de item e quanto vale no leilão.
------------------------------------------------------------------------
do
	local SKIP_LOC = { [""] = true, INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true }
	-- Verde (quality 2): { maxIlvl, dustID, dMin, dMax, essID, eMin, eMax, shardID }
	-- Armadura: 75% pó / 20% essência / 5% estilhaço (5-15: 80% / 20%)
	-- Arma:     20% pó / 75% essência / 5% estilhaço (5-15: 20% / 80%)
	local DE_GREEN = {
		{ 15, 10940, 1, 2, 10938, 1, 2, nil },
		{ 20, 10940, 2, 3, 10939, 1, 2, 10978 },
		{ 25, 10940, 4, 6, 10998, 1, 2, 10978 },
		{ 30, 11083, 1, 2, 11082, 1, 2, 11084 },
		{ 35, 11083, 2, 5, 11134, 1, 2, 11138 },
		{ 40, 11137, 1, 2, 11135, 1, 2, 11139 },
		{ 45, 11137, 2, 5, 11174, 1, 2, 11177 },
		{ 50, 11176, 1, 2, 11175, 1, 2, 11178 },
		{ 55, 11176, 2, 5, 16202, 1, 2, 14343 },
		{ 60, 16204, 1, 2, 16203, 1, 2, 14344 },
		{ 99, 16204, 2, 5, 16203, 2, 3, 14344 },
	}
	-- Azul (quality 3): 100% estilhaço (1x)
	local DE_BLUE = {
		{ 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 },
		{ 45, 11177 }, { 50, 11178 }, { 55, 14343 }, { 99, 14344 },
	}
	-- Épico (quality 4): estilhaços ou Cristal do Nexus
	local DE_EPIC = {
		{ 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 },
		{ 60, 20725, 1, 1 }, { 99, 20725, 1, 2 },
	}
	local MAT_IDS = {
		10940, 11083, 11137, 11176, 16204,
		10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203,
		10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725,
	}
	local preloaded = false
	local function PreloadMats()
		if preloaded or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
		preloaded = true
		for _, id in ipairs(MAT_IDS) do pcall(C_Item.RequestLoadItemDataByID, id) end
	end
	local function MatName(id)
		if C_Item and C_Item.GetItemNameByID then
			local ok, n = pcall(C_Item.GetItemNameByID, id)
			if ok and type(n) == "string" and not IsSecret(n) and n ~= "" then return n end
		end
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return "#" .. tostring(id)
	end
	local function KnowsDisenchant()
		if C_SpellBook and C_SpellBook.IsSpellKnown then
			local ok, v = pcall(C_SpellBook.IsSpellKnown, 13262)
			if ok and v == true then return true end
		end
		if IsSpellKnown then
			local ok, v = pcall(IsSpellKnown, 13262)
			if ok and v == true then return true end
		end
		return false
	end
	function AH.ShowDisenchant()
		local m = NS.db and D().deMode or "off"
		if m == "always" then return true end
		if m == "enchant" then return AH.MyProfessions()[333] ~= nil or KnowsDisenchant() end
		return false
	end
	function AH.DisenchantInfo(itemID, it)
		it = it or ItemInfo(itemID)
		if not it then return nil end
		if it.class ~= 2 and it.class ~= 4 then return nil end
		if SKIP_LOC[it.loc or ""] then return nil end
		local q, lv = it.quality, it.ilvl or 0
		if q ~= 2 and q ~= 3 and q ~= 4 then return nil end
		PreloadMats()
		local drops = {}
		if q == 2 then
			if lv < 5 then return nil end
			local row
			for _, r in ipairs(DE_GREEN) do
				if lv <= r[1] then row = r break end
			end
			if not row then return nil end
			local wep = (it.class == 2)
			local hasShard = row[8] ~= nil
			local pDust = wep and 20 or (hasShard and 75 or 80)
			local pEss = wep and (hasShard and 75 or 80) or 20
			if wep then
				drops[#drops + 1] = { id = row[5], pct = pEss, min = row[6], max = row[7] }
				drops[#drops + 1] = { id = row[2], pct = pDust, min = row[3], max = row[4] }
			else
				drops[#drops + 1] = { id = row[2], pct = pDust, min = row[3], max = row[4] }
				drops[#drops + 1] = { id = row[5], pct = pEss, min = row[6], max = row[7] }
			end
			if hasShard then drops[#drops + 1] = { id = row[8], pct = 5, min = 1, max = 1 } end
		elseif q == 3 then
			if lv < 11 then return nil end
			for _, r in ipairs(DE_BLUE) do
				if lv <= r[1] then
					drops[1] = { id = r[2], pct = 100, min = 1, max = 1 }
					break
				end
			end
		elseif q == 4 then
			if lv < 40 then return nil end
			for _, r in ipairs(DE_EPIC) do
				if lv <= r[1] then
					drops[1] = { id = r[2], pct = 100, min = r[3], max = r[4] }
					break
				end
			end
		end
		if #drops == 0 then return nil end
		local ev, priced = 0, 0
		for _, dr in ipairs(drops) do
			local p = AH.Market(dr.id)
			dr.price = p
			dr.name = MatName(dr.id)
			if p and p > 0 then
				ev = ev + (dr.pct / 100) * ((dr.min + dr.max) / 2) * p
				priced = priced + 1
			end
		end
		return { drops = drops, ev = priced > 0 and math.floor(ev + 0.5) or nil }
	end
end

-- ferramentas de profissão (números fixos do jogo): faca de esfolar, picareta,
-- martelo de ferreiro, chave inglesa, pederneira, varas de pescar, bastões de
-- encantamento, pedra filosofal
local PROF_TOOLS = {
	[7005] = true, [12709] = true, [19901] = true, -- facas de esfolar
	[2901] = true, [20723] = true,                 -- picaretas
	[5956] = true,                                 -- martelo de ferreiro
	[6219] = true,                                 -- chave inglesa (engenharia)
	[4471] = true,                                 -- pederneira e isqueiro
	[6256] = true, [6365] = true, [6366] = true, [6367] = true, [12225] = true, [19022] = true, [19970] = true, -- varas de pescar
	[6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, -- bastões de encantamento
	[9149] = true,                                 -- pedra filosofal
}
-- chaves de masmorra, sintonias e itens permanentes de missão (nunca descartar)
local KEEP_QUEST_ITEMS = {
	[17191] = true, -- Cetro de Celebras (portal de Maraudon)
	[9240] = true,  -- Malho de Zul'Farrak
	[16309] = true, -- Amuleto Chama-dragão (Onyxia)
	[12344] = true, -- Selo da Ascensão (UBRS)
	[17333] = true, [22754] = true, -- Quintessência de Água / Eterna (Núcleo Derretido)
	[12382] = true, [13704] = true, [11000] = true, [18249] = true, [7146] = true, -- Chaves (Strath, Scholo, BRD, DM, SM)
	[6893] = true, [5396] = true, [18266] = true, [18268] = true,                  -- Outras chaves de masmorra
	[13544] = true, [22057] = true, [21986] = true, [12846] = true,                -- Essência Espectral, Braseiro, Estandarte, Aurora Argêntea
}
local function ItemHasUse(itemID)
	local fn = (C_Item and C_Item.GetItemSpell) or rawget(_G, "GetItemSpell")
	if not fn then return false end
	local ok, sp = pcall(fn, itemID)
	return ok and sp ~= nil and not IsSecret(sp) and sp ~= ""
end
-- item restrito a outra(s) classe(s) pela linha "Classes: ..." da dica (ex.: pergaminho de Mago)
do
	local cache = {}
	local pat, myNames
	local function Init()
		if pat == nil then
			local fmt = rawget(_G, "ITEM_CLASSES_ALLOWED")
			if type(fmt) == "string" and fmt:find("%%s") then
				pat = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
			else
				pat = false
			end
		end
		if not myNames then
			myNames = {}
			local loc, cls = UnitClass("player")
			if type(loc) == "string" and loc ~= "" then myNames[loc:lower()] = true end
			if cls then
				local m = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
				local f = rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE")
				if type(m) == "table" and type(m[cls]) == "string" then myNames[m[cls]:lower()] = true end
				if type(f) == "table" and type(f[cls]) == "string" then myNames[f[cls]:lower()] = true end
			end
		end
	end
	function AH.OtherClassOnly(itemID)
		if type(itemID) ~= "number" then return false end
		if cache[itemID] ~= nil then return cache[itemID] end
		Init()
		local TI = C_TooltipInfo
		if not (pat and TI and TI.GetItemByID) then return false end
		local ok, data = pcall(TI.GetItemByID, itemID)
		if not (ok and type(data) == "table" and type(data.lines) == "table") then return false end
		local res = false
		for _, line in ipairs(data.lines) do
			local t = type(line) == "table" and line.leftText
			if type(t) == "string" and not IsSecret(t) then
				local list = t:match(pat)
				if list then
					local mine = false
					for part in list:gmatch("[^,]+") do
						local clean = part:gsub("^%s+", ""):gsub("%s+$", ""):lower()
						if myNames[clean] then mine = true break end
					end
					res = not mine
					break
				end
			end
		end
		cache[itemID] = res
		return res
	end
end
AH.PROF_TOOLS = PROF_TOOLS

-- Guardar / Leiloar / Vender, com o motivo. bound = se está ligado a você
-- (nil = não sei: usa o tipo do item). Devolve: "keep"|"ah"|"sell", motivo,
-- preço no leilão (por unidade, se houver)
function AH.Classify(itemID, bound)
	if type(itemID) ~= "number" then return nil end
	local d = D()
	local rule = type(d.rules) == "table" and d.rules[itemID]
	local price = AH.Market(itemID) -- (vender: o preço de mercado)
	if rule == "keep" or rule == "ah" or rule == "sell" or rule == "discard" then return rule, L.AH_WHY_RULE, price end
	-- ferramenta de profissão: sempre guarda
	if PROF_TOOLS[itemID] then return "keep", L.AH_WHY_TOOL, price end
	-- material ou receita da rota das suas profissões (guia de Profissões)
	local PRf = NS.Prof
	if PRf and PRf.Needs then
		local ok, needs = pcall(PRf.Needs)
		local e = ok and type(needs) == "table" and needs[itemID]
		if e then
			local names = {}
			for _, ln in ipairs(e.lines) do names[#names + 1] = PRf.Name(ln) end
			if e.via then
				return "keep", string.format(L.AH_WHY_ROUTE_VIA, PRf.ItemName(e.via), table.concat(names, ", "), e.need), price
			end
			return "keep", string.format(L.AH_WHY_ROUTE, table.concat(names, ", "), e.need), price
		end
	end
	local it = ItemInfo(itemID)
	if not it then return nil end
	local active = AH.ForActiveQuest(itemID)
	-- pedido por uma missão que você tem agora (até tecido para entregar)
	if active then return "keep", L.AH_WHY_QUEST, price end
	if it.quality == 0 then return "sell", L.AH_WHY_GRAY, price end
	-- item de missão que não é de nenhuma missão sua: nunca descarta itens especiais
	-- (verde/azul/épico, chaves/amuletos permanentes ou itens vinculados com "Usar:")
	if it.class == 12 or it.bind == 4 then
		if (it.quality and it.quality >= 2) or KEEP_QUEST_ITEMS[itemID] or (it.bind == 1 and ItemHasUse(itemID)) then
			return "keep", L.AH_WHY_USEFUL, price
		end
		if it.sell > 0 then return "sell", L.AH_WHY_QUEST_OLD, price end
		return "discard", L.AH_WHY_QUEST_OLD, price
	end
	if InSets(itemID) then return "keep", L.AH_WHY_SET, price end
	-- tabardo (o de guilda nem dá para leiloar: mostra a guilda de quem veste): guarda
	if it.loc == "INVTYPE_TABARD" then return "keep", L.AH_WHY_TABARD, price end
	-- receita da sua profissão que você ainda não aprendeu: guarda
	if it.class == 9 and RECIPE_LINE[it.sub] and AH.MyProfessions()[RECIPE_LINE[it.sub]]
		and not AH.RecipeKnown(itemID) then
		return "keep", L.AH_WHY_RECIPE, price
	end
	-- material de profissão: guarda se alguma profissão sua usa; se nenhuma usa,
	-- sai (leiloa se valer, senão vende). Se o jogo não disse as suas profissões,
	-- não arrisca: segue a regra normal.
	-- material de uma receita sua que ainda sobe a profissão: guarda
	local pm = AH.ProfMats()
	if pm.useful[itemID] then return "keep", L.AH_WHY_PROF_LEVEL, price end
	local unusedMat, onlyGray = false, false
	if it.class == 7 then
		local mine = AH.MyProfessions()
		for _, line in ipairs(USES[it.sub] or {}) do
			local nm = mine[line]
			-- profissão cuja janela você ainda não abriu: vale o tipo do material
			if nm and not (type(nm) == "string" and pm.has[nm]) then return "keep", L.AH_WHY_PROF, price end
		end
		onlyGray = pm.all[itemID] == true
		unusedMat = onlyGray or (USES[it.sub] ~= nil and next(mine) ~= nil)
	end
	local otherClass = (it.class == 0) and AH.OtherClassOnly(itemID) or false
	if it.class == 0 and not otherClass then return "keep", L.AH_WHY_CONSUMABLE, price end
	-- reagente de classe: guarda só o da SUA classe
	local cr = AH.ClassReagent(itemID)
	if cr == true then return "keep", L.AH_WHY_CLASS, price end
	local otherReagent = otherClass or (cr == false) or it.class == 5 or unusedMat
	local whyOut = (onlyGray and L.AH_WHY_PROF_GRAY) or (unusedMat and L.AH_WHY_PROF_NONE) or L.AH_WHY_REAGENT_OTHER
	if it.class == 1 or it.class == 13 or it.class == 11 or it.class == 6 then
		return "keep", L.AH_WHY_USEFUL, price
	end
	-- reagente ou consumível de outra classe: leiloa se valer; senão vende; senão descarta
	if otherReagent then
		local isBound = bound == true or (bound == nil and it.bind == 1)
		if price and not isBound then
			local net = price * AH_CUT
			if net >= (tonumber(d.minCopper) or 100) and net >= it.sell * (tonumber(d.ratio) or 1.5) then
				return "ah", string.format(L.AH_WHY_WORTH, net / math.max(1, it.sell)), price
			end
		end
		if it.sell > 0 then return "sell", whyOut, price end
		return "discard", whyOut, price
	end
	if bound == nil then bound = (it.bind == 1) end
	-- equipamento ligado que já não serve (Melhorias compara com o que você veste)
	local UP = NS.Upgrades
	if bound and (it.class == 2 or it.class == 4) and UP and UP.SpareGear then
		local okS, why = pcall(UP.SpareGear, itemID)
		if okS and why then
			local txt = why == "cant" and L.AH_WHY_CANTUSE or L.AH_WHY_SPARE
			if it.sell > 0 then return "sell", txt, price end
			return "discard", txt, price
		end
	end
	if bound then return "keep", L.AH_WHY_BOUND, price end
	if not price then return "keep", L.AH_WHY_NOPRICE, nil end
	local net = price * AH_CUT
	local ratio = tonumber(d.ratio) or 1.5
	local minC = tonumber(d.minCopper) or 100
	if net >= minC and net >= it.sell * ratio then
		return "ah", string.format(L.AH_WHY_WORTH, net / math.max(1, it.sell)), price
	end
	if it.sell > 0 and net <= it.sell then return "sell", L.AH_WHY_VENDOR_MORE, price end
	return "keep", L.AH_WHY_CLOSE, price
end

------------------------------------------------------------------------
-- Dica dos itens
------------------------------------------------------------------------
local CAT_COLOR = { keep = { 0.45, 0.85, 0.45 }, ah = { 1, 0.82, 0.3 }, sell = { 1, 0.45, 0.35 }, discard = { 0.7, 0.55, 0.95 } }
AH.CAT_COLOR = CAT_COLOR
local function CatName(c)
	return c == "keep" and L.AH_KEEP or c == "ah" and L.AH_AUCTION or c == "discard" and L.AH_DISCARD or L.AH_SELL
end
AH.CatName = CatName

function AH.TooltipLines(itemID, bound)
	local lines = {}
	local price, t, low = AH.Market(itemID)
	local it = ItemInfo(itemID)
	if price then
		local extra = (low and low < price) and (string.format(L.AH_TT_LOW, Money(low)) .. ", ") or ""
		lines[#lines + 1] = { L.AH_TT_PRICE, Money(price) .. " |cff9a8f7a(" .. extra .. Ago(t) .. ")|r" }
	end
	if it and it.sell > 0 then lines[#lines + 1] = { L.AH_TT_VENDOR, Money(it.sell) } end
	local cat, why = AH.Classify(itemID, bound)
	if cat then
		local col = CAT_COLOR[cat]
		lines[#lines + 1] = { "Engenhoca", string.format("|cff%02x%02x%02x%s|r |cff9a8f7a(%s)|r",
			math.floor(col[1] * 255), math.floor(col[2] * 255), math.floor(col[3] * 255), CatName(cat), why or "") }
	end
	if AH.ShowDisenchant and AH.ShowDisenchant() then
		local de = AH.DisenchantInfo(itemID, it)
		if de then
			local right
			if de.ev then
				local isBound = bound == true or (it and it.bind == 1)
				local ahNet = (price and not isBound) and (price * AH_CUT) or 0
				local vend = (it and it.sell) or 0
				local deNet = de.ev * AH_CUT
				local bestAlt = math.max(ahNet, vend)
				local tag = ""
				if bestAlt > 0 then
					if deNet > bestAlt * 1.05 then
						tag = " |cff73d973(" .. L.AH_DE_BETTER .. ")|r"
					elseif ahNet >= vend and ahNet > 0 then
						tag = " |cffffd14d(" .. L.AH_DE_AH_BETTER .. ")|r"
					elseif vend > 0 then
						tag = " |cff9a8f7a(" .. L.AH_DE_VENDOR_BETTER .. ")|r"
					end
				end
				right = "~" .. Money(de.ev) .. tag
			else
				right = "|cff9a8f7a" .. L.AH_DE_NOPRICE .. "|r"
			end
			lines[#lines + 1] = { "|cffb98eff" .. L.AH_DE_TITLE .. "|r", right }
			for _, dr in ipairs(de.drops) do
				local qty = (dr.min == dr.max) and (dr.min .. "x") or (dr.min .. "-" .. dr.max .. "x")
				local left = string.format("  |cff9a8f7a%d%%|r %s %s", dr.pct, qty, dr.name)
				local val = dr.price and (Money(dr.price) .. (dr.max > 1 and ("|cff9a8f7a" .. L.AH_DE_UNIT .. "|r") or "")) or "|cff777777-|r"
				lines[#lines + 1] = { left, val }
			end
		end
	end
	return lines
end

local function AddTo(tt, itemID)
	if not (NS.db and D().tooltip) or type(itemID) ~= "number" then return end
	if tt.tioAH == itemID then return end
	tt.tioAH = itemID
	for _, l in ipairs(AH.TooltipLines(itemID)) do
		tt:AddDoubleLine(l[1], l[2], 0.8, 0.8, 0.8, 1, 1, 1)
	end
	tt:Show()
end

do
	local TDP = rawget(_G, "TooltipDataProcessor")
	if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
			if tt ~= GameTooltip and tt ~= rawget(_G, "ItemRefTooltip") then return end
			pcall(AddTo, tt, data and data.id)
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipSetItem", function(tt)
			local _, link = tt:GetItem()
			local id = link and tonumber(link:match("item:(%d+)"))
			pcall(AddTo, tt, id)
		end)
	end
	if GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipCleared", function(tt) tt.tioAH = nil end)
	end
end


------------------------------------------------------------------------
-- Abas nossas na janela do leilão, junto de Comprar / Vender / Leilões.
-- Com o Auctionator (ou outro addon com a LibAHTab) ficam na mesma fileira
-- das abas dele; sem ele, uma aba própria depois da última do jogo.
------------------------------------------------------------------------
local ahTabs, ahTabOrder, ahHooked = {}, {}, false
local function AHLib() return LibStub and LibStub("LibAHTab-1-0", true) end

function AH.AddTab(id, label, header, onShow, onHide)
	local f = rawget(_G, "AuctionHouseFrame")
	if not f then return nil end
	if ahTabs[id] then return ahTabs[id].holder end
	local holder = CreateFrame("Frame", "Engenhoca" .. id .. "Tab", f)
	holder:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -24)
	holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 28)
	holder:Hide()
	if onShow then holder:SetScript("OnShow", onShow) end
	if onHide then holder:SetScript("OnHide", onHide) end
	local t = { id = id, holder = holder, header = header or label }
	ahTabs[id] = t
	ahTabOrder[#ahTabOrder + 1] = t
	local lib = AHLib()
	local tabID = "Engenhoca_" .. id
	if lib and lib.CreateTab and not (lib.DoesIDExist and lib:DoesIDExist(tabID)) then
		if pcall(lib.CreateTab, lib, tabID, holder, label, header) then
			t.lib, t.tabID = lib, tabID
			return holder
		end
	end
	-- a nossa própria aba: depois da última nossa, ou da última do jogo
	local prev
	for i = #ahTabOrder - 1, 1, -1 do
		if ahTabOrder[i].button then prev = ahTabOrder[i].button break end
	end
	local tabs = type(f.Tabs) == "table" and f.Tabs or {}
	prev = prev or tabs[#tabs]
	local ok, b = pcall(CreateFrame, "Button", "EngenhocaAHTab_" .. id, f, "AuctionHouseFrameDisplayModeTabTemplate")
	if not ok or not b then
		b = CreateFrame("Button", "EngenhocaAHTab_" .. id, f, "UIPanelButtonTemplate")
		b:SetSize(100, 24)
	end
	b:SetText(label)
	pcall(PanelTemplates_TabResize, b, 20, nil, 70)
	if prev then b:SetPoint("TOPLEFT", prev, "TOPRIGHT", 3, 0) else b:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 20, 2) end
	pcall(PanelTemplates_DeselectTab, b)
	b:SetScript("OnClick", function() AH.SelectTab(id) end)
	t.button = b
	-- qualquer aba do jogo fecha as nossas
	if not ahHooked and hooksecurefunc then
		ahHooked = true
		hooksecurefunc(f, "SetDisplayMode", function(_, mode)
			if type(mode) == "table" and #mode > 0 then
				for _, x in ipairs(ahTabOrder) do
					if x.button then
						x.holder:Hide()
						pcall(PanelTemplates_DeselectTab, x.button)
					end
				end
			end
		end)
	end
	return holder
end

function AH.SelectTab(id)
	local t = ahTabs[id]
	local f = rawget(_G, "AuctionHouseFrame")
	if not (t and f) then return false end
	if t.lib then return (pcall(t.lib.SetSelected, t.lib, t.tabID)) end
	pcall(f.SetDisplayMode, f, {})
	for _, x in ipairs(type(f.Tabs) == "table" and f.Tabs or {}) do pcall(PanelTemplates_DeselectTab, x) end
	for _, x in ipairs(ahTabOrder) do
		if x.button then
			pcall(PanelTemplates_DeselectTab, x.button)
			if x ~= t then x.holder:Hide() end
		end
	end
	pcall(PanelTemplates_SelectTab, t.button)
	if f.SetTitle then pcall(f.SetTitle, f, t.header) end
	t.holder:Show()
	return true
end
function AH.TabHolder(id) return ahTabs[id] and ahTabs[id].holder end

------------------------------------------------------------------------
-- Botão "Atualizar preços" (mora no alto da aba Melhorias do leilão)
------------------------------------------------------------------------
local btn
function AH.UpdateButton()
	if not btn then return end
	local n = 0
	for _ in pairs(Prices()) do n = n + 1 end
	btn.bar:SetShown(scan.busy or scan.want or quick.busy)
	if scan.busy then
		local pct = (scan.total or 0) > 0 and math.floor((scan.read or 0) / scan.total * 100) or 0
		btn:SetText(string.format(L.AH_SCAN_READING, pct))
		btn.bar:SetMinMaxValues(0, 1)
		btn.bar:SetValue(pct / 100)
		btn.bar:SetStatusBarColor(0.3, 0.85, 0.35)
		btn:Disable()
	elseif scan.want then
		local secs = math.floor((GetTime and GetTime() or 0) - (scan.at or 0))
		-- já chegando: mostra quantos anúncios vieram até agora
		if (scan.wn or 0) > 0 then
			btn:SetText(string.format(L.AH_SCAN_RECV, scan.wn))
		else
			btn:SetText(string.format(L.AH_SCAN_WAITING, math.max(0, secs)))
		end
		btn.bar:SetMinMaxValues(0, SCAN_TIMEOUT)
		btn.bar:SetValue(math.min(SCAN_TIMEOUT, secs))
		btn.bar:SetStatusBarColor(1, 0.82, 0.3)
		btn:Disable()
	elseif quick.busy then
		-- leitura rápida: página por página (clique: para)
		btn:SetText(string.format(L.AH_QUICK_READING, quick.n or 0))
		btn.bar:SetMinMaxValues(0, 1)
		btn.bar:SetValue(math.min(0.95, (quick.n or 0) / math.max(1, n)))
		btn.bar:SetStatusBarColor(0.40, 0.62, 0.95)
		btn:Enable()
	else
		btn:SetText(L.AH_SCAN_BTN)
		btn:Enable()
	end
	local gn = AH.GearInfo()
	btn.info:SetText(n > 0 and (gn > 0 and string.format(L.AH_SCAN_INFO2, n, gn) or string.format(L.AH_SCAN_INFO, n)) or L.AH_SCAN_NONE)
end

-- enquanto lê (esperando o jogo, lendo tudo ou a leitura rápida), o botão se
-- atualiza sozinho: segundos, % e barrinha andando (antes ficava parado no 0)
local ticker = CreateFrame("Frame")
ticker:Hide()
local tacc = 0
ticker:SetScript("OnUpdate", function(self, e)
	tacc = tacc + (e or 0)
	if tacc < 0.25 then return end
	tacc = 0
	AH.UpdateButton()
	if not (scan.want or scan.busy or quick.busy) then self:Hide() end
end)
function AH.Tick()
	tacc = 0
	ticker:Show()
end
AH.ticker = ticker

-- procura um item na aba Comprar (escreve o nome entre aspas: busca exata)
function AH.Search(name)
	local f = rawget(_G, "AuctionHouseFrame")
	if type(name) ~= "string" or name == "" then return false end
	if not (f and f:IsShown()) then NS.Print(L.UP_AH_OPEN) return false end
	local bar = f.SearchBar
	local box = bar and bar.SearchBox
	if not (box and bar.StartSearch and bar:IsVisible()) then NS.Print(L.AH_SEARCH_TAB) return false end
	box:SetText('"' .. name .. '"')
	local ok = pcall(bar.StartSearch, bar)
	return ok
end

local function BuildButton()
	local f = rawget(_G, "AuctionHouseFrame")
	if btn or not f then return end
	-- mora dentro da aba Melhorias do leilão (a aba é quem mostra e posiciona)
	btn = CreateFrame("Button", "EngenhocaAHScan", f, "UIPanelButtonTemplate")
	btn:SetSize(170, 22)
	btn:Hide()
	btn.info = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	btn.info:SetPoint("RIGHT", btn, "LEFT", -8, 0)
	-- barrinha do andamento (esperando o leilão / lendo)
	btn.bar = CreateFrame("StatusBar", nil, btn)
	btn.bar:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 2, -2)
	btn.bar:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", -2, -2)
	btn.bar:SetHeight(5)
	btn.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	btn.bar.bg = btn.bar:CreateTexture(nil, "BACKGROUND")
	btn.bar.bg:SetAllPoints()
	btn.bar.bg:SetColorTexture(0, 0, 0, 0.6)
	btn.bar:Hide()
	btn:SetScript("OnClick", function()
		if quick.busy then
			AH.QuickStop()
		else
			-- a completa (cada anúncio) quando o jogo deixa; senão a rápida
			local ok, why = false, nil
			if AH.ScanWait() <= 0 then ok, why = AH.StartScan() end
			if not ok and why ~= "busy" then ok, why = AH.QuickScan() end
			if not ok and why == "noapi" then NS.Print(L.AH_NOAPI) end
		end
		AH.UpdateButton()
	end)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self:GetText() or L.AH_SCAN_BTN, 1, 0.82, 0.2)
		local wait = AH.ScanWait()
		if quick.busy then
			GameTooltip:AddLine(L.AH_QUICK_STOP, 0.9, 0.9, 0.9)
		elseif wait > 0 then
			GameTooltip:AddLine(L.AH_QUICK_TT, 0.9, 0.9, 0.9)
			GameTooltip:AddLine(string.format(L.AH_SCAN_NEXT, math.ceil(wait / 60)), 0.6, 0.6, 0.6)
		else
			GameTooltip:AddLine(L.AH_SCAN_TT, 0.9, 0.9, 0.9)
		end
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local acc = 0
	btn:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < ((scan.busy or scan.want or quick.busy) and 0.2 or 1) then return end
		acc = 0
		AH.UpdateButton()
	end)
end

AH.BuildButton = BuildButton
function AH.ScanButton()
	BuildButton()
	return btn
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "REPLICATE_ITEM_LIST_UPDATE", "COMMODITY_SEARCH_RESULTS_UPDATED",
		"ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
		"AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "SKILL_LINES_CHANGED", "EQUIPMENT_SETS_CHANGED", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED",
		"QUEST_REMOVED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
		"CRAFT_SHOW", "CRAFT_UPDATE" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event, a)
		if not NS.db then return end
		if event == "AUCTION_HOUSE_SHOW" then
			BuildButton()
			AH.UpdateButton()
			if NS.Upgrades and NS.Upgrades.AttachAH then pcall(NS.Upgrades.AttachAH) end
			if AH.SellOnShow then AH.SellOnShow() end
			-- o jogo ainda guarda uma varredura recente (sua ou de outro addon)
			if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(AH.ReadOther, false) end) end
		elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
			if scan.want and not scan.busy then
				-- chegou mais um pedaço: o vigia lê quando parar de chegar
				scan.wat = GetTime and GetTime() or 0
				if AH.Watch then AH.Watch() end
			elseif not scan.busy then
				AH.OtherSoon()
			end
		elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
			FromCommodity(a)
		elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
			if event == "ITEM_SEARCH_RESULTS_UPDATED" then FromItemKey(a) end
			pcall(AH.GearFromItemSearch, a)
		elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
			-- (a leitura rápida cuida das próprias páginas)
			if not quick.busy then pcall(AH.GearFromBrowse) end
		elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE"
			or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
			-- espera a lista assentar (o jogo manda vários avisos seguidos)
			local kind = (event == "CRAFT_SHOW" or event == "CRAFT_UPDATE") and "craft" or "trade"
			AH.profPend = AH.profPend or {}
			if not AH.profPend[kind] then
				AH.profPend[kind] = true
				local function Go() AH.profPend[kind] = nil; pcall(AH.ReadProfession, kind) end
				if C_Timer and C_Timer.After then C_Timer.After(0.3, Go) else Go() end
			end
		elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
			AH.ResetQuests()
		else
			AH.ResetCaches()
			if event == "NEW_RECIPE_LEARNED" and AH.Changed then AH.Changed() end
		end
	end)
end

------------------------------------------------------------------------
-- Aba Leilão
------------------------------------------------------------------------
-- itens das suas bolsas (para o exemplo e a lista)
function AH.BagItems(max)
	local out = {}
	local CC = C_Container
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return out end
	local seen = {}
	for bag = 0, 4 do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		for slot = 1, (okN and n or 0) do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and info.itemID and not seen[info.itemID] then
				seen[info.itemID] = true
				out[#out + 1] = { id = info.itemID, icon = info.iconFileID, bound = info.isBound, count = info.stackCount }
				if max and #out >= max then return out end
			end
		end
	end
	return out
end

-- exemplo da dica dos itens (com prévia ao vivo do Desencantar)
local function TooltipPreview(card)
	local p = UI.Preview(card)
	local off = UI.PreviewOff(p)
	local tip = CreateFrame("Frame", nil, p)
	tip:SetPoint("TOPLEFT", 8, -22)
	tip:SetPoint("TOPRIGHT", -8, -22)
	tip:SetHeight(68)
	UI.Box(tip, { 0.3, 0.3, 0.3, 1 }, { 0.05, 0.05, 0.08, 0.95 })
	local name = UI.Label(tip, L.AH_PV_ITEM, "GameFontNormalSmall", { 0.12, 1, 0 })
	name:SetPoint("TOPLEFT", 6, -6)
	local base = {}
	for i = 1, 3 do
		local a = UI.Label(tip, "", "GameFontHighlightSmall", C.muted)
		a:SetPoint("TOPLEFT", 6, -8 - i * 14)
		local b = UI.Label(tip, "", "GameFontHighlightSmall")
		b:SetPoint("TOPRIGHT", -6, -8 - i * 14)
		base[i] = { a, b }
	end
	base[1][1]:SetText(L.AH_TT_PRICE); base[1][2]:SetText(Money(18000))
	base[2][1]:SetText(L.AH_TT_VENDOR); base[2][2]:SetText(Money(4500))
	base[3][1]:SetText("Engenhoca"); base[3][2]:SetText("|cffffd14d" .. L.AH_AUCTION .. "|r")

	local deWrap = CreateFrame("Frame", nil, tip)
	deWrap:SetPoint("TOPLEFT", 0, -64)
	deWrap:SetPoint("TOPRIGHT", 0, -64)
	deWrap:SetHeight(66)
	local sep = UI.Tex(deWrap, "ARTWORK", { 0.35, 0.28, 0.45, 0.65 })
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", 6, 0)
	sep:SetPoint("TOPRIGHT", -6, 0)
	local deRows = {}
	for i = 1, 4 do
		local y = -5 - (i - 1) * 14
		local a = UI.Label(deWrap, "", "GameFontHighlightSmall", i == 1 and { 0.73, 0.56, 1 } or C.muted)
		a:SetPoint("TOPLEFT", i == 1 and 6 or 10, y)
		local b = UI.Label(deWrap, "", "GameFontHighlightSmall", C.text)
		b:SetPoint("TOPRIGHT", -6, y)
		deRows[i] = { a, b }
	end
	deRows[1][1]:SetText(L.AH_DE_TITLE)
	deRows[1][2]:SetText("|cff73d973~" .. Money(28500) .. "|r")
	deRows[2][1]:SetText(L.AH_DE_PV_M1); deRows[2][2]:SetText(Money(30000) .. L.AH_DE_UNIT)
	deRows[3][1]:SetText(L.AH_DE_PV_M2); deRows[3][2]:SetText(Money(12000) .. L.AH_DE_UNIT)
	deRows[4][1]:SetText(L.AH_DE_PV_M3); deRows[4][2]:SetText(Money(35000))

	local note = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	note:SetPoint("BOTTOMLEFT", 8, 8)
	note:SetPoint("BOTTOMRIGHT", -8, 8)
	note:SetJustifyH("CENTER")

	local function Update()
		local on = D().tooltip ~= false
		off:SetShown(not on)
		local m = D().deMode or "off"
		local showDE = m ~= "off"
		tip:SetHeight(showDE and 130 or 68)
		deWrap:SetShown(showDE)
		if m == "off" then
			note:SetText(L.AH_DE_PV_OFF)
			note:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		elseif m == "enchant" then
			local isEnch = AH.ShowDisenchant()
			deWrap:SetAlpha(isEnch and 1 or 0.45)
			note:SetText(isEnch and L.AH_DE_PV_ENCH_ON or L.AH_DE_PV_ENCH_OFF)
			if isEnch then note:SetTextColor(0.45, 0.85, 0.45) else note:SetTextColor(1, 0.72, 0.32) end
		else
			deWrap:SetAlpha(1)
			note:SetText(L.AH_DE_PV_ALWAYS)
			note:SetTextColor(0.45, 0.85, 0.45)
		end
	end
	UI.track[#UI.track + 1] = { Update = Update }
end

-- exemplo: uma dica de item desenhada, e itens das SUAS bolsas com a cor da escolha
local function AHPreview(card, bagsOnly)
	local p = UI.Preview(card)
	if not bagsOnly then
		local tip = CreateFrame("Frame", nil, p)
		tip:SetPoint("TOPLEFT", 8, -22)
		tip:SetPoint("TOPRIGHT", -8, -22)
		tip:SetHeight(70)
		UI.Box(tip, { 0.3, 0.3, 0.3, 1 }, { 0.05, 0.05, 0.08, 0.95 })
		local name = UI.Label(tip, L.AH_PV_ITEM, "GameFontNormalSmall", { 0.12, 1, 0 })
		name:SetPoint("TOPLEFT", 6, -6)
		local rows = {}
		for i = 1, 3 do
			local a = UI.Label(tip, "", "GameFontHighlightSmall", C.muted)
			a:SetPoint("TOPLEFT", 6, -8 - i * 14)
			local b = UI.Label(tip, "", "GameFontHighlightSmall")
			b:SetPoint("TOPRIGHT", -6, -8 - i * 14)
			rows[i] = { a, b }
		end
		rows[1][1]:SetText(L.AH_TT_PRICE); rows[1][2]:SetText(Money(1240))
		rows[2][1]:SetText(L.AH_TT_VENDOR); rows[2][2]:SetText(Money(210))
		rows[3][1]:SetText("Engenhoca")
		rows[3][2]:SetText("|cffffd14d" .. L.AH_AUCTION .. "|r")
	end
	local cells = {}
	local maxCells = bagsOnly and 16 or 8
	local sz, step = bagsOnly and 28 or 20, bagsOnly and 34 or 24
	local topY = bagsOnly and -48 or -104
	local cols = 4
	local leftX = bagsOnly and 35 or 10
	for i = 1, maxCells do
		local c = CreateFrame("Frame", nil, p)
		c:SetSize(sz, sz)
		c:SetPoint("TOPLEFT", p, "TOPLEFT", leftX + ((i - 1) % cols) * step, topY - math.floor((i - 1) / cols) * step)
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetAllPoints()
		c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		c.edge = UI.Border(c, { 1, 1, 1, 1 }, 0, "OVERLAY")
		cells[i] = c
	end
	local legend = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	if bagsOnly then
		legend:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 10, 14)
		legend:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 14)
		legend:SetJustifyH("CENTER")
		legend:SetText(string.format("|cff73d973%s|r · |cffffd14d%s|r\n|cffff7359%s|r · |cffb38cf2%s|r", L.AH_KEEP, L.AH_AUCTION, L.AH_SELL, L.AH_DISCARD))
	else
		legend:SetPoint("TOPLEFT", p, "TOPLEFT", 112, -104)
		legend:SetWidth(NS.PREV_W - 120)
		legend:SetJustifyH("LEFT")
		legend:SetText(string.format("|cff73d973%s|r\n|cffffd14d%s|r\n|cffff7359%s|r\n|cffb38cf2%s|r", L.AH_KEEP, L.AH_AUCTION, L.AH_SELL, L.AH_DISCARD))
	end
	local acc = 9
	p:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 2 then return end
		acc = 0
		local items = AH.BagItems(maxCells)
		for i, c in ipairs(cells) do
			local it = items[i]
			c:SetShown(it ~= nil)
			if it then
				c.icon:SetTexture(it.icon)
				local cat = AH.Classify(it.id, it.bound) or "keep"
				local col = CAT_COLOR[cat]
				for _, t in ipairs(c.edge or {}) do t:SetVertexColor(col[1], col[2], col[3], 1) end
			end
		end
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.ah = AHPreview -- (o guia mostra o mesmo exemplo)

local DUR = { { 1, L.AH_DUR_1 }, { 2, L.AH_DUR_2 }, { 3, L.AH_DUR_3 } }
for _, d in ipairs(DUR) do NS.LocTrack(d, { 2 }) end
local DE_MODES = { { "off", L.AH_DE_OFF }, { "enchant", L.AH_DE_ENCH }, { "always", L.AH_DE_ALWAYS } }
for _, d in ipairs(DE_MODES) do NS.LocTrack(d, { 2 }) end
function AH.PostPreview(card)
	local p = UI.Preview(card)
	local rows = {}
	for i = 1, 3 do
		local r = CreateFrame("Frame", nil, p)
		r:SetSize(NS.PREV_W - 16, 30)
		r:SetPoint("TOPLEFT", 8, -22 - (i - 1) * 34)
		UI.Box(r, { 0.2, 0.18, 0.15, 1 }, { 0.08, 0.07, 0.06, 1 })
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(22, 22)
		r.icon:SetPoint("LEFT", 4, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = UI.Label(r, "", "GameFontHighlightSmall")
		r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 1)
		r.name:SetWidth(100)
		r.name:SetWordWrap(false)
		r.price = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
		r.price:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 4, -1)
		local b = UI.Button(r, 52, 18, L.AH_POST, "primary")
		b:SetPoint("RIGHT", -4, 0)
		b.text:SetFontObject("GameFontHighlightSmall")
		rows[i] = r
	end
	local acc = 9
	p:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 2 then return end
		acc = 0
		-- os seus itens para Leiloar; se não houver, itens quaisquer das bolsas
		local list = AH.SellList()
		if #list == 0 then
			for _, it in ipairs(AH.BagItems(3)) do list[#list + 1] = { id = it.id, icon = it.icon, count = it.count or 1 } end
		end
		for i, r in ipairs(rows) do
			local it = list[i]
			r:SetShown(it ~= nil)
			if it then
				r.icon:SetTexture(it.icon or 134400)
				r.name:SetText((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(it.id)) or "?")
				local pr = AH.Suggest(it.id) or (1240 * i)
				r.price:SetText(string.format(L.AH_EACH, Money(pr)))
			end
		end
	end)
end

-- Automação virou grupo: Missões e vendedor + Leilão
-- "Itens": leilão e melhorias (ouro e equipamento; a Automação fica só com o que é automático)
NS.AddGroup({ key = "items", order = 50, title = L.GROUP_ITEMS, sub = L.GROUP_ITEMS_SUB, icon = "Interface\\Icons\\INV_Misc_Coin_02" })
NS.AddPage({
	key = "ah", order = 50.2, title = L.AH_TAB, sub = L.AH_SUB, group = "items", short = L.AH_TAB,
	icon = "Interface\\Icons\\INV_Misc_Coin_02", desc = L.AH_DESC,
	build = function(body)
		-- preços
		local c1 = NS.CardAt(body, L.AH_SEC_PRICES, 0, 214)
		local tt = UI.Check(c1, L.AH_TOOLTIP, function() return D().tooltip end, function(v)
			D().tooltip = v and true or false
			NS.Refresh()
		end, L.AH_TOOLTIP_DESC)
		tt:SetPoint("TOPLEFT", 14, -34)
		tt:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		local deLbl = UI.Label(c1, L.AH_DE_LABEL, "GameFontHighlightSmall", C.muted)
		deLbl:SetPoint("TOPLEFT", 14, -74)
		UI.Chips(c1, 14, -92, 118, DE_MODES, function() return D().deMode or "off" end, function(v)
			D().deMode = v
			NS.Refresh()
		end)
		local bag = UI.Check(c1, L.AH_BAGS, function() return D().bags ~= false end, function(v)
			D().bags = v and true or false
			if AH.Changed then AH.Changed() end
		end, L.AH_BAGS_DESC)
		bag:SetPoint("TOPLEFT", 14, -128)
		bag:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		local status = UI.Label(c1, "", "GameFontHighlightSmall", C.muted)
		status:SetPoint("TOPLEFT", 14, -172)
		status:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		status:SetJustifyH("LEFT")
		TooltipPreview(c1)
		-- separar a bolsa
		local c2 = NS.CardAt(body, L.AH_SEC_BAGS, -224, 300)
		local s = UI.Slider(c2, L.AH_RATIO, 12, 40, 1,
			function() return math.floor((tonumber(D().ratio) or 1.5) * 10 + 0.5) end,
			function(v) D().ratio = v / 10; if AH.Changed then AH.Changed() end end,
			function(v) return string.format(L.AH_RATIO_FMT, v / 10) end)
		s:SetPoint("TOPLEFT", 14, -36)
		s:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
		local how = UI.Label(c2, L.AH_HOW, "GameFontHighlightSmall", C.muted)
		how:SetPoint("TOPLEFT", 14, -84)
		how:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
		how:SetJustifyH("LEFT")
		how:SetSpacing(2)
		-- a sua escolha para um item: arraste aqui
		local drop = CreateFrame("Button", nil, c2)
		drop:SetSize(40, 40)
		drop:SetPoint("TOPLEFT", 14, -172)
		UI.Box(drop, C.gold, { 0, 0, 0, 0.6 })
		drop.icon = drop:CreateTexture(nil, "ARTWORK")
		drop.icon:SetPoint("TOPLEFT", 2, -2)
		drop.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		drop.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local dropTxt = UI.Label(c2, L.AH_DROP, "GameFontHighlightSmall", C.muted)
		dropTxt:SetPoint("TOPLEFT", 14, -152)
		local picked
		local function Take()
			local kind, id = GetCursorInfo()
			if kind == "item" and type(id) == "number" then
				picked = id
				ClearCursor()
				NS.Refresh()
			end
		end
		drop:SetScript("OnReceiveDrag", Take)
		drop:SetScript("OnClick", Take)
		local chips = UI.Chips(c2, 62, -179, 72, { { "keep", L.AH_KEEP }, { "ah", L.AH_AUCTION }, { "sell", L.AH_SELL },
			{ "discard", L.AH_DISCARD }, { "auto", L.AH_AUTO } },
			function() return picked and (D().rules[picked] or "auto") or nil end,
			function(v)
				if not picked then return end
				D().rules[picked] = (v ~= "auto") and v or nil
				if AH.Changed then AH.Changed() end
				NS.Refresh()
			end)
		local ruleTxt = UI.Label(c2, "", "GameFontHighlightSmall", C.muted)
		ruleTxt:SetPoint("TOPLEFT", 14, -222)
		ruleTxt:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
		ruleTxt:SetJustifyH("LEFT")
		UI.track[#UI.track + 1] = {
			Update = function()
				local n = 0
				for _ in pairs(Prices()) do n = n + 1 end
				local last = D().lastScan and D().lastScan[RealmKey()]
				status:SetText(n > 0 and string.format(L.AH_STATUS, n, last and Ago(last) or "?") or L.AH_STATUS_NONE)
				local hasBag = type(rawget(_G, "Baganator")) == "table"
				bag:SetShown(hasBag)
				status:ClearAllPoints()
				status:SetPoint("TOPLEFT", 14, hasBag and -172 or -132)
				status:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
				drop.icon:SetTexture(picked and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(picked)) or 134400) or nil)
				for _, ch in ipairs(chips) do ch:SetShown(picked ~= nil) end
				local cnt = 0
				for _ in pairs(D().rules or {}) do cnt = cnt + 1 end
				if picked then
					local cat, why = AH.Classify(picked)
					ruleTxt:SetText(cat and string.format(L.AH_NOW, CatName(cat), why or "") or "")
				else
					ruleTxt:SetText(cnt > 0 and string.format(L.AH_RULES_COUNT, cnt) or "")
				end
			end,
		}
		AHPreview(c2, true)
		-- anunciar
		local c3 = NS.CardAt(body, L.AH_SEC_POST, -534, 170)
		local pc = UI.Check(c3, L.AH_PANEL, function() return D().panel ~= false end, function(v)
			D().panel = v and true or false
		end, L.AH_PANEL_DESC)
		pc:SetPoint("TOPLEFT", 14, -34)
		pc:SetPoint("RIGHT", c3, "RIGHT", NS.PREV_R, 0)
		local dl = UI.Label(c3, L.AH_DUR, "GameFontHighlightSmall", C.muted)
		dl:SetPoint("TOPLEFT", 14, -96)
		UI.Chips(c3, 14, -114, 74, DUR, function() return tonumber(D().duration) or 2 end, function(v)
			D().duration = v
			NS.Refresh()
		end)
		local dt = UI.Label(c3, L.AH_DUR_TT, "GameFontHighlightSmall", C.dim)
		dt:SetPoint("TOPLEFT", 14, -146)
		dt:SetPoint("RIGHT", c3, "RIGHT", NS.PREV_R, 0)
		dt:SetJustifyH("LEFT")
		AH.PostPreview(c3)
	end,
})

------------------------------------------------------------------------
-- Na bolsa do Baganator: seções "Leiloar", "Vender" e "Descartar" (o resto
-- fica nas seções normais dele) e, embaixo, quanto vale tudo. Só usa as
-- funções públicas do Baganator (Baganator.API); o "cérebro" (AH.Classify)
-- é o mesmo que a dica usa, então uma bolsa própria no futuro usaria o mesmo.
------------------------------------------------------------------------
NS.DEFAULTS.ah.bags = true
local BG = {}
AH.Baganator = BG
local GROUP_ICON = { ah = "Interface\\Icons\\INV_Misc_Coin_02", sell = "Interface\\Icons\\INV_Misc_Coin_06", discard = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" }

function BG.On()
	local B = rawget(_G, "Baganator")
	return NS.db ~= nil and D().bags ~= false and type(B) == "table" and type(B.API) == "table"
end

-- grupo de um item da bolsa (nil = fica nas seções normais)
function BG.GroupFor(location)
	if not BG.On() or type(location) ~= "table" then return nil end
	local CC = C_Container
	if not (CC and CC.GetContainerItemInfo) then return nil end
	local ok, info = pcall(CC.GetContainerItemInfo, location.bagID, location.slotIndex)
	if not (ok and type(info) == "table" and info.itemID) then return nil end
	local cat = AH.Classify(info.itemID, info.isBound)
	if cat == "ah" or cat == "sell" or cat == "discard" then
		return { { name = CatName(cat), iconTexture = GROUP_ICON[cat] } }
	end
end

-- quanto vale o que está para leiloar e para vender
function BG.Totals()
	local ah, vend = 0, 0
	local CC = C_Container
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return 0, 0 end
	for bag = 0, 4 do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		for slot = 1, (okN and n or 0) do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and info.itemID then
				local cat, _, price = AH.Classify(info.itemID, info.isBound)
				local cnt = tonumber(info.stackCount) or 1
				if cat == "ah" and price then
					ah = ah + price * AH_CUT * cnt
				elseif cat == "sell" then
					local it = ItemInfo(info.itemID)
					vend = vend + (it and it.sell or 0) * cnt
				end
			end
		end
	end
	return ah, vend
end

-- quanto vale o banco inteiro (todos os itens negociáveis no leilão -5% e no comerciante)
-- + o recorte dos itens marcados pela Engenhoca para Leiloar / Vender + top 5 mais valiosos
function AH.BankTotals(bagList)
	local ahAll, vendAll, ahMark, vendMark = 0, 0, 0, 0
	local byId = {}
	local CC = C_Container
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return 0, 0, 0, 0, {} end
	local bags = bagList
	if type(bags) ~= "table" or #bags == 0 then
		if NS.Bolsas and NS.Bolsas.BankTabs then
			local ok, list = pcall(NS.Bolsas.BankTabs)
			if ok and type(list) == "table" and #list > 0 then bags = list end
		end
	end
	if type(bags) ~= "table" or #bags == 0 then
		if NS.Lucro and NS.Lucro.BankBags then
			local ok, list = pcall(NS.Lucro.BankBags)
			if ok and type(list) == "table" then bags = list end
		end
	end
	if type(bags) ~= "table" then return 0, 0, 0, 0, {} end
	for _, bag in ipairs(bags) do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		for slot = 1, (okN and n or 0) do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and info.itemID then
				local cnt = tonumber(info.stackCount) or 1
				local it = ItemInfo(info.itemID)
				local isBound = info.isBound == true or (it and it.bind == 1)
				local price = not isBound and AH.Market(info.itemID) or nil
				if price and price > 0 then
					local v = price * AH_CUT * cnt
					ahAll = ahAll + v
					local e = byId[info.itemID]
					if e then
						e.count, e.val = e.count + cnt, e.val + v
					else
						byId[info.itemID] = { id = info.itemID, count = cnt, val = v, unit = price }
					end
				end
				if it and it.sell > 0 then vendAll = vendAll + it.sell * cnt end
				local cat, _, cprice = AH.Classify(info.itemID, info.isBound)
				if cat == "ah" and cprice and not isBound then
					ahMark = ahMark + cprice * AH_CUT * cnt
				elseif cat == "sell" and it and it.sell > 0 then
					vendMark = vendMark + it.sell * cnt
				end
			end
		end
	end
	local top = {}
	for _, e in pairs(byId) do top[#top + 1] = e end
	table.sort(top, function(a, b) return a.val > b.val end)
	while #top > 5 do table.remove(top) end
	return ahAll, vendAll, ahMark, vendMark, top
end

function AH.BankTooltip(owner, ahAll, vendAll, ahMark, vendMark, top)
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:SetText(L.BANK_WORTH_TT, 1, 0.82, 0.2)
	GameTooltip:AddDoubleLine(L.BANK_WORTH_AH, Money(math.floor(ahAll or 0)), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.BANK_WORTH_VEND, Money(math.floor(vendAll or 0)), 0.8, 0.8, 0.8, 1, 1, 1)
	if (ahMark or 0) > 0 or (vendMark or 0) > 0 then
		GameTooltip:AddLine(" ")
		if (ahMark or 0) > 0 then GameTooltip:AddDoubleLine(L.BANK_WORTH_MARK_AH, Money(math.floor(ahMark)), 1, 0.82, 0.3, 1, 1, 1) end
		if (vendMark or 0) > 0 then GameTooltip:AddDoubleLine(L.BANK_WORTH_MARK_VEND, Money(math.floor(vendMark)), 1, 0.45, 0.35, 1, 1, 1) end
	end
	if type(top) == "table" and #top > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.BANK_WORTH_TOP, 0.75, 0.75, 0.75)
		for _, e in ipairs(top) do
			local nm = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(e.id)) or ("#" .. tostring(e.id))
			local lbl = (e.count > 1 and (e.count .. "x ") or "") .. nm
			GameTooltip:AddDoubleLine("  " .. lbl, Money(math.floor(e.val)), 0.9, 0.9, 0.9, 1, 0.9, 0.6)
		end
	end
	GameTooltip:Show()
end

local region, bankRegion
local function UpdateRegion()
	if region then
		if not BG.On() then
			region.text:SetText("")
			region:SetWidth(1)
		else
			local ah, vend = BG.Totals()
			region.text:SetText(string.format(L.AH_BAG_TOTAL, Money(ah), Money(vend)))
			local w = math.ceil((region.text:GetStringWidth() or 100) + 8)
			if region:GetWidth() ~= w then
				region:SetWidth(w)
				pcall(Baganator.API.RequestLayoutUpdate)
			end
		end
	end
	if bankRegion then
		if not BG.On() then
			bankRegion.text:SetText("")
			bankRegion:SetWidth(1)
		else
			local ah, vend = AH.BankTotals()
			bankRegion.text:SetText(string.format(L.BANK_WORTH, Money(ah), Money(vend)))
			local w = math.ceil((bankRegion.text:GetStringWidth() or 100) + 8)
			if bankRegion:GetWidth() ~= w then
				bankRegion:SetWidth(w)
				pcall(Baganator.API.RequestLayoutUpdate)
			end
		end
	end
end
BG.UpdateRegion = UpdateRegion

-- avisa o Baganator que as escolhas mudaram (preços novos, missão, sua escolha...)
local pend = false
function AH.Changed()
	if pend then return end
	pend = true
	local function Go()
		pend = false
		if not BG.On() then return end
		pcall(Baganator.API.RequestItemButtonsRefresh)
		pcall(Baganator.API.RequestLayoutUpdate)
		UpdateRegion()
	end
	if C_Timer and C_Timer.After then C_Timer.After(0.2, Go) else Go() end
end

local registered = false
function BG.Register()
	if registered then return end
	local B = rawget(_G, "Baganator")
	if not (type(B) == "table" and type(B.API) == "table" and B.API.RegisterItemSetSource) then return end
	registered = true
	pcall(B.API.RegisterItemSetSource, "Engenhoca", "engenhoca", function(location)
		local ok, r = pcall(BG.GroupFor, location)
		return ok and r or nil
	end, function()
		if not BG.On() then return {} end
		return { L.AH_AUCTION, L.AH_SELL, L.AH_DISCARD }
	end)
	if B.API.RegisterRegion then
		region = CreateFrame("Frame")
		region:SetSize(120, 20)
		region.text = region:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		region.text:SetPoint("LEFT", 4, 0)
		region:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText("Engenhoca", 1, 0.82, 0.2)
			GameTooltip:AddLine(L.AH_BAG_TOTAL_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		region:SetScript("OnLeave", function() GameTooltip:Hide() end)
		pcall(B.API.RegisterRegion, "Engenhoca", "engenhoca_total", "backpack", "bottom_left", region)
		bankRegion = CreateFrame("Frame")
		bankRegion:SetSize(140, 20)
		bankRegion.text = bankRegion:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		bankRegion.text:SetPoint("LEFT", 4, 0)
		bankRegion:SetScript("OnEnter", function(self)
			local ahAll, vendAll, ahMark, vendMark, top = AH.BankTotals()
			AH.BankTooltip(self, ahAll, vendAll, ahMark, vendMark, top)
		end)
		bankRegion:SetScript("OnLeave", function() GameTooltip:Hide() end)
		pcall(B.API.RegisterRegion, "Engenhoca", "engenhoca_bank_total", "character_bank", "bottom_left", bankRegion)
		UpdateRegion()
	end
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "PLAYER_MONEY", "BANKFRAME_OPENED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event, name)
		if event == "ADDON_LOADED" and name ~= "Baganator" then return end
		if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
			BG.Register()
			return
		end
		if event == "QUEST_LOG_UPDATE" then AH.Changed() return end
		UpdateRegion()
	end)
end

------------------------------------------------------------------------
-- 3. Anunciar: lista "Leiloar" ao lado da janela do leilão
--   Cada item que a Engenhoca separou para Leiloar, com o preço sugerido:
--   o menor de agora menos 1 cobre (se o menor já é seu, o mesmo preço; se
--   ninguém vende, o último preço visto). Ao abrir, confere o preço de agora
--   de cada item (uma busca por vez, no ritmo que o jogo deixa). Cada clique
--   em "Anunciar" põe um item no leilão (o jogo exige um clique por anúncio).
------------------------------------------------------------------------
NS.DEFAULTS.ah.panel = true -- abrir a lista junto com o leilão
NS.DEFAULTS.ah.duration = 2 -- 1 = 2 h, 2 = 8 h, 3 = 24 h (as opções do Vender do Forever)
local FRESH_FOR = 300

local function FreshOf(itemID)
	local f = SELL.fresh[itemID]
	if f and (GetTime and GetTime() or 0) - (f.at or 0) <= FRESH_FOR then return f end
end
AH.FreshOf = FreshOf
function AH.ClearFresh(itemID) SELL.fresh[itemID] = nil end

local function NewLoc(bag, slot)
	local IL = rawget(_G, "ItemLocation")
	if IL and IL.CreateFromBagAndSlot then
		local ok, loc = pcall(IL.CreateFromBagAndSlot, IL, bag, slot)
		if ok then return loc end
	end
end

local function IsCommodity(loc)
	local fn = C_AuctionHouse and C_AuctionHouse.GetItemCommodityStatus
	local E = Enum and Enum.ItemCommodityStatus
	if not (fn and loc and E) then return false end
	local ok, st = pcall(fn, loc)
	return ok and st == E.Commodity
end
AH.IsCommodity = IsCommodity

-- preço sugerido (por unidade) e de onde veio: "fresh" | "mine" | "none" | "old"
function AH.Suggest(itemID)
	local f = FreshOf(itemID)
	local p = AH.Price(itemID)
	if f and f.mine and f.low then return f.low, "mine" end
	if f and f.none then
		if p then return p, "none" end
		return nil
	end
	local low = (f and f.low) or p
	if not low then return nil end
	return math.max(1, low - 1), f and "fresh" or "old"
end

-- o que está para Leiloar nas bolsas, um por item (os mais valiosos primeiro)
function AH.SellList()
	local out, by = {}, {}
	local CC = C_Container
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return out end
	for bag = 0, 4 do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		for slot = 1, (okN and n or 0) do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and info.itemID and not info.isBound
				and AH.Classify(info.itemID, info.isBound) == "ah" then
				local r = by[info.itemID]
				if not r then
					r = { id = info.itemID, icon = info.iconFileID, link = info.hyperlink, count = 0, slots = {} }
					by[info.itemID] = r
					out[#out + 1] = r
				end
				local c = tonumber(info.stackCount) or 1
				r.count = r.count + c
				r.slots[#r.slots + 1] = { bag = bag, slot = slot, count = c }
			end
		end
	end
	for _, r in ipairs(out) do r.value = (AH.Price(r.id) or 0) * r.count end
	table.sort(out, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		return a.id < b.id
	end)
	return out
end

-- confere o preço de agora do próximo item da lista (um por vez)
function AH.NextSearch(list)
	local A = C_AuctionHouse
	if not (A and A.SendSearchQuery) then return end
	if A.IsThrottledMessageSystemReady then
		local ok, ready = pcall(A.IsThrottledMessageSystemReady)
		if ok and ready == false then return end
	end
	local now = GetTime and GetTime() or 0
	for _, r in ipairs(list or {}) do
		local pend = SELL.pend[r.id]
		if not FreshOf(r.id) and (not pend or now - pend > 6) then
			-- duas tentativas sem resposta: fica com o último preço visto
			if (SELL.tries[r.id] or 0) >= 2 then
				SELL.fresh[r.id] = { at = now, failed = true }
			else
				local s = r.slots[1]
				local loc = s and NewLoc(s.bag, s.slot)
				local key
				if loc and A.GetItemKeyFromItem then
					local ok, k = pcall(A.GetItemKeyFromItem, loc)
					if ok and type(k) == "table" then key = k end
				end
				if not key and A.MakeItemKey then
					local ok, k = pcall(A.MakeItemKey, r.id)
					if ok and type(k) == "table" then key = k end
				end
				if key then
					SELL.pend[r.id] = now
					SELL.tries[r.id] = (SELL.tries[r.id] or 0) + 1
					local E = Enum and Enum.AuctionHouseSortOrder
					local sorts = { { sortOrder = E and E.Price or 0, reverseSort = false } }
					pcall(A.SendSearchQuery, key, sorts, true)
				else
					SELL.fresh[r.id] = { at = now, failed = true }
				end
				return r.id
			end
		end
	end
end

-- põe no leilão (chamar só de um clique). Item de pilha que o leilão junta
-- (tecido, erva...): tudo de uma vez; outros: uma pilha por clique.
function AH.Post(r, forced)
	local A = C_AuctionHouse
	if not (A and A.PostItem and A.PostCommodity and r and r.slots and r.slots[1]) then return false end
	local price = forced or AH.Suggest(r.id)
	if not price then return false end
	local s = r.slots[1]
	local loc = NewLoc(s.bag, s.slot)
	if not loc then return false end
	local dur = tonumber(D().duration) or 2
	local ok
	if IsCommodity(loc) then
		local qty = r.count
		if A.GetAvailablePostCount then
			local okC, c = pcall(A.GetAvailablePostCount, loc)
			if okC and type(c) == "number" and c > 0 then qty = math.min(qty, c) end
		end
		SELL.last = { commodity = true, loc = loc, dur = dur, qty = qty, price = price, id = r.id }
		ok = pcall(A.PostCommodity, loc, dur, qty, price)
	else
		local qty = s.count
		SELL.last = { commodity = false, loc = loc, dur = dur, qty = qty, price = price, id = r.id }
		ok = pcall(A.PostItem, loc, dur, qty, nil, price)
	end
	return ok
end

-- quanto o leilão cobra para anunciar (volta se vender)
function AH.Deposit(r)
	local A = C_AuctionHouse
	local s = r and r.slots and r.slots[1]
	if not (A and s) then return nil end
	local dur = tonumber(D().duration) or 2
	local loc = NewLoc(s.bag, s.slot)
	if loc and IsCommodity(loc) and A.CalculateCommodityDeposit then
		local ok, v = pcall(A.CalculateCommodityDeposit, r.id, dur, r.count)
		if ok and type(v) == "number" then return v end
	elseif loc and A.CalculateItemDeposit then
		local ok, v = pcall(A.CalculateItemDeposit, loc, dur, s.count)
		if ok and type(v) == "number" then return v end
	end
end

-- o jogo pede confirmação (preço muito abaixo do normal, por exemplo)
if StaticPopupDialogs then
	StaticPopupDialogs.ENGENHOCA_AH_CONFIRM = {
		text = "%s", button1 = ACCEPT or "OK", button2 = CANCEL or "Cancelar",
		OnAccept = function()
			local l, A = SELL.last, C_AuctionHouse
			if not (l and A) then return end
			if l.commodity and A.ConfirmPostCommodity then
				pcall(A.ConfirmPostCommodity, l.loc, l.dur, l.qty, l.price)
			elseif not l.commodity and A.ConfirmPostItem then
				pcall(A.ConfirmPostItem, l.loc, l.dur, l.qty, nil, l.price)
			end
		end,
		timeout = 0, whileDead = true, hideOnEscape = true,
	}
end

local panel
local ROWS, ROW_H = 9, 42

local function Status(id)
	local _, src = AH.Suggest(id)
	local f = FreshOf(id)
	if not f then return L.AH_ST_CHECKING, C.muted end
	if src == "mine" then return L.AH_ST_MINE, { 0.45, 0.85, 0.45 } end
	if src == "none" then return L.AH_ST_NONE, { 0.45, 0.85, 0.45 } end
	if f.failed then return L.AH_ST_OLD, C.muted end
	return string.format(L.AH_ST_LOW, Money(f.low or 0)), C.muted
end

local function FillRow(row, r)
	row.r = r
	row:SetShown(r ~= nil)
	if not r then return end
	row.icon:SetTexture(r.icon or 134400)
	local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(r.id)) or ("#" .. r.id)
	local info = ItemInfo(r.id)
	local q = info and info.quality
	local col = (q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]) or nil
	row.name:SetText(name)
	if col then row.name:SetTextColor(col.r, col.g, col.b) else row.name:SetTextColor(1, 1, 1) end
	row.count:SetText(r.count > 1 and ("x" .. r.count) or "")
	local price = AH.Suggest(r.id)
	row.price:SetText(price and string.format(L.AH_EACH, Money(price)) or "?")
	local st, c = Status(r.id)
	row.status:SetText(st)
	row.status:SetTextColor(c[1], c[2], c[3])
	row.post:SetEnabled(price ~= nil and FreshOf(r.id) ~= nil)
	row.post:SetAlpha((price ~= nil and FreshOf(r.id) ~= nil) and 1 or 0.45)
end

local function Redraw()
	if not panel then return end
	local list = AH.SellList()
	panel.list = list
	local maxOff = math.max(0, #list - ROWS)
	panel.off = math.min(panel.off or 0, maxOff)
	for i, row in ipairs(panel.rows) do FillRow(row, list[i + panel.off]) end
	panel.count:SetText(#list > 0 and string.format(L.AH_LIST_COUNT, #list) or "")
	panel.empty:SetShown(#list == 0)
	local first = list[1]
	local ready = first and AH.Suggest(first.id) and FreshOf(first.id)
	panel.next:SetEnabled(ready and true or false)
	panel.next:SetAlpha(ready and 1 or 0.45)
	panel.next.text:SetText(first and string.format(L.AH_POST_NEXT, #list) or L.AH_POST_NONE)
	for _, ch in ipairs(panel.chips) do ch.Update() end
	panel.dirty = false
end
AH.SellRedraw = Redraw
function AH.SellDirty() if panel then panel.dirty = true end end

local function PostRow(r)
	if not r then return end
	if AH.Post(r) then
		SELL.fresh[r.id] = nil -- depois de anunciar, confere de novo
		panel.dirty = true
	end
end

local function RowTip(self)
	local r = self.r
	if not r then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local s = r.slots[1]
	if s and GameTooltip.SetBagItem then GameTooltip:SetBagItem(s.bag, s.slot)
	elseif r.link then GameTooltip:SetHyperlink(r.link) end
	GameTooltip:Show()
end

local function PostTip(self)
	local r = self:GetParent().r
	if not r then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(L.AH_POST, 1, 0.82, 0.2)
	local price = AH.Suggest(r.id)
	if price then
		local s = r.slots[1]
		local qty = (s and IsCommodity(NewLoc(s.bag, s.slot))) and r.count or (s and s.count or 1)
		GameTooltip:AddDoubleLine(string.format(L.AH_TT_QTY, qty), Money(price * qty), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.AH_TT_YOU_GET, Money(price * qty * AH_CUT), 0.8, 0.8, 0.8, 1, 1, 1)
		local dep = AH.Deposit(r)
		if dep then GameTooltip:AddDoubleLine(L.AH_TT_DEPOSIT, Money(dep), 0.8, 0.8, 0.8, 1, 1, 1) end
		local PR = NS.Prof
		if PR and PR.AucLine then
			local back, warn = PR.AucLine(PR.LinkName(r.link) or PR.ItemName(r.id), price)
			if back then GameTooltip:AddLine(back, 1, warn and 0.62 or 0.9, warn and 0.2 or 0.8, true) end
		end
	end
	GameTooltip:AddLine(L.AH_POST_TT, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function BuildPanel()
	local f = rawget(_G, "AuctionHouseFrame")
	if panel or not f then return panel end
	panel = CreateFrame("Frame", "EngenhocaAHSell", f)
	panel:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
	panel:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 4, 0)
	panel:SetWidth(310)
	panel:Hide()
	panel:EnableMouse(true)
	UI.Box(panel, C.line, { 0.05, 0.045, 0.04, 0.97 })
	local title = UI.Label(panel, L.AH_LIST_TITLE, "GameFontNormal", C.gold)
	-- à direita do retrato do leilão
	title:SetPoint("TOPLEFT", 72, -12)
	panel.count = UI.Label(panel, "", "GameFontHighlightSmall", C.muted)
	panel.count:SetPoint("LEFT", title, "RIGHT", 8, 0)
	local dl = UI.Label(panel, L.AH_DUR, "GameFontHighlightSmall", C.muted)
	dl:SetPoint("TOPLEFT", 12, -40)
	panel.chips = UI.Chips(panel, 80, -34, 66, DUR, function() return tonumber(D().duration) or 2 end, function(v)
		D().duration = v
		for _, ch in ipairs(panel.chips) do ch.Update() end
	end)
	for _, ch in ipairs(panel.chips) do
		ch:SetHeight(22)
		ch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.AH_DUR, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.AH_DUR_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	panel.rows = {}
	for i = 1, ROWS do
		local row = CreateFrame("Button", nil, panel)
		row:SetHeight(ROW_H - 4)
		row:SetPoint("TOPLEFT", 8, -64 - (i - 1) * ROW_H)
		row:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
		UI.Box(row, { 0.2, 0.18, 0.15, 1 }, { 0.08, 0.07, 0.06, 1 })
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(30, 30)
		row.icon:SetPoint("LEFT", 4, 0)
		row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.name = UI.Label(row, "", "GameFontHighlightSmall")
		row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
		row.name:SetWidth(150)
		row.name:SetWordWrap(false)
		row.count = UI.Label(row, "", "GameFontHighlightSmall", C.muted)
		row.count:SetPoint("LEFT", row.name, "RIGHT", 2, 0)
		row.price = UI.Label(row, "", "GameFontHighlightSmall")
		row.price:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
		row.status = UI.Label(row, "", "GameFontDisableSmall", C.muted)
		row.status:SetPoint("LEFT", row.price, "RIGHT", 6, 0)
		row.status:SetPoint("RIGHT", row, "RIGHT", -78, 0)
		row.status:SetWordWrap(false)
		row.post = UI.Button(row, 66, 22, L.AH_POST, "primary")
		row.post:SetPoint("RIGHT", -6, 0)
		row.post:SetScript("OnClick", function(self) PostRow(self:GetParent().r) end)
		row.post:SetScript("OnEnter", PostTip)
		row.post:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnEnter", RowTip)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		panel.rows[i] = row
	end
	panel.empty = UI.Label(panel, L.AH_LIST_EMPTY, "GameFontHighlightSmall", C.muted)
	panel.empty:SetPoint("TOPLEFT", 14, -72)
	panel.empty:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
	panel.empty:SetJustifyH("LEFT")
	panel.next = UI.Button(panel, 286, 28, "", "primary")
	panel.next:SetPoint("BOTTOM", 0, 12)
	panel.next:SetScript("OnClick", function() PostRow(panel.list and panel.list[1]) end)
	panel.next:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.AH_POST, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.AH_POST_NEXT_TT, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	panel.next:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, d)
		panel.off = math.max(0, (panel.off or 0) - d)
		Redraw()
	end)
	local acc, since = 0, 0
	panel:SetScript("OnUpdate", function(_, e)
		acc, since = acc + e, since + e
		if acc < 0.4 then return end
		acc = 0
		if panel.dirty or since > 3 then
			since = 0
			Redraw()
		end
		AH.NextSearch(panel.list)
	end)
	panel:SetScript("OnShow", function()
		panel.dirty = true
	end)
	return panel
end
AH.BuildPanel = BuildPanel

-- aba "Leiloar" na janela do leilão (a lista mora dentro dela)
function AH.UpdateToggle() end
function AH.SellOnShow()
	local f = rawget(_G, "AuctionHouseFrame")
	if not f then return end
	BuildPanel()
	-- (a aba Leiloar de baixo repetia a visão Leiloar do Patrimônio: desligada; quem quiser liga de novo)
	if D().panelV2 == nil then D().panelV2 = true; D().panel = false end
	if not panel or D().panel == false or AH.TabHolder("Leiloar") then
		if NS.Lucro and NS.Lucro.Attach then pcall(NS.Lucro.Attach) end
		if NS.Prof and NS.Prof.AttachAH then pcall(NS.Prof.AttachAH) end
		return
	end
	-- ordem das abas: Melhorias, Patrimônio, Leiloar (a aba nasce na ordem em que é criada)
	if NS.Lucro and NS.Lucro.Attach then pcall(NS.Lucro.Attach) end
	AH.AddTab("Leiloar", L.AH_LIST_TITLE, L.AH_TAB_TITLE, function(h)
		panel:SetParent(h)
		panel:ClearAllPoints()
		panel:SetAllPoints(h)
		panel:Show()
		panel.dirty = true
	end, function() panel:Hide() end)
	-- a lista de compras das profissões vem depois do Leiloar
	if NS.Prof and NS.Prof.AttachAH then pcall(NS.Prof.AttachAH) end
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_WARNING" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event)
		if not NS.db then return end
		if event == "AUCTION_HOUSE_POST_WARNING" then
			if SELL.last and StaticPopup_Show then StaticPopup_Show("ENGENHOCA_AH_CONFIRM", L.AH_POST_WARN) end
		elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
			local l = SELL.last
			if l then
				local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(l.id)) or ("#" .. l.id)
				NS.Print(string.format(L.AH_POSTED, name, l.qty, Money(l.price)))
				SELL.last = nil
			end
			AH.SellDirty()
		else
			AH.SellDirty()
		end
	end)
end

-- /engenhoca leilao: o que a Engenhoca faria com cada item das bolsas
NS.Slash = NS.Slash or {}
NS.Slash.leilao = function()
	NS.Print(L.AH_TAB .. ":")
	local n = 0
	for _ in pairs(Prices()) do n = n + 1 end
	print(string.format("   preços guardados: %d   |   última varredura: %s", n,
		(D().lastScan and D().lastScan[RealmKey()]) and Ago(D().lastScan[RealmKey()]) or "nunca"))
	-- profissões que a Engenhoca já leu (abrindo a janela de cada uma)
	local mine = AH.MyProfessions()
	local names = {}
	for _, v in pairs(mine) do if type(v) == "string" then names[#names + 1] = v end end
	print("   suas profissões: " .. (#names > 0 and table.concat(names, ", ") or "?"))
	local st = ProfStore(false) or {}
	local any = false
	for prof, pr in pairs(st) do
		local n, up = 0, 0
		for _, rec in pairs(type(pr) == "table" and type(pr.recipes) == "table" and pr.recipes or {}) do
			n = n + 1
			if type(rec) == "table" and LEVELS[rec.t] then up = up + 1 end
		end
		any = true
		print(string.format("   lida: %s (%d receitas, %d ainda sobem)", tostring(prof), n, up))
	end
	if not any then print("   nenhuma profissão lida ainda: abra a janela de cada profissão") end
	for _, it in ipairs(AH.BagItems(40)) do
		local cat, why, price = AH.Classify(it.id, it.bound)
		local nm = ItemInfo(it.id) and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(it.id)) or it.id) or it.id
		print(string.format("   %s: %s (%s)%s", tostring(nm), cat and CatName(cat) or "?", why or "",
			price and ("  " .. Money(price)) or ""))
	end
end
NS.Slash["leilão"] = NS.Slash.leilao
