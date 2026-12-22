-- Engenhoca - Profissões: a rota mais barata para subir uma profissão até o
-- nível escolhido, com onde aprender cada receita (instrutor ou vendedor, com
-- a seta até lá), a lista de compras e um guia pequeno junto da janela da
-- profissão ("Fazer 1 / Fazer todos").
--
-- De onde vêm as coisas (nada copiado de outro addon):
--  * receitas, faixas de cor, materiais: tabelas do próprio cliente do Forever
--    (ProfissoesDados.lua, gerado; ver o topo dele)
--  * quem vende cada receita / onde ficam instrutores e vendedores: o banco de
--    dados do Questie, pelas funções públicas dele (se estiver ligado)
--  * preços: a leitura do leilão da Engenhoca; sem ela, o comerciante
--  * o nível em que o INSTRUTOR ensina cada receita não está nas tabelas do
--    jogo: vem junto os números do Classic 1.12 (ProfissoesDados.lua, D.train /
--    D.ranks; ver ferramentas/instrutor_classic.csv) e, quando você abre o
--    instrutor, a Engenhoca anota os do Forever, que passam na frente. Só o que
--    não está em nenhum dos dois é estimado (mostra "~")
--
-- A conta: chance de subir um ponto = 100% até o amarelo; do amarelo ao
-- cinza cai em linha reta: (cinza - nível) / (cinza - amarelo). Custo de um
-- ponto = custo do craft / chance. A rota é a sequência mais barata ponto a
-- ponto (programação dinâmica), com uma "multa" por trocar de receita para não
-- virar uma receita diferente a cada ponto.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI
local PD = NS.ProfData or { recipes = {}, items = {}, recipeItems = {}, toolCats = {}, focus = {} }
PD.train = PD.train or {}
PD.skin = PD.skin or {}
PD.ranks = PD.ranks or {}

local PR = {}
NS.Prof = PR

NS.DEFAULTS.prof = {
	mini = true,    -- guia pequeno junto da janela da profissão
	helpers = true, -- avisos no instrutor e no vendedor
	sel = 0,        -- profissão escolhida na aba (linha de habilidade)
	target = {},    -- [personagem] = { [linha] = até onde }
	exclude = {},   -- [personagem] = { [linha] = { [receita] = true } }
	known = {},     -- [personagem] = { [receita] = true } (visto na janela da profissão)
	trainer = {},   -- [linha] = { [receita] = { nível, custo }, _max = maior nível visto }
	-- miniPos = { x, y } (guia solto)
}
local function D() return NS.db.prof end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v) return v ~= nil and not IsSecret(v) end
local function CharKey()
	return tostring(UnitName("player")) .. "-" .. tostring(GetRealmName and GetRealmName() or "")
end
local function CharTable(key)
	local d = D()
	d[key] = type(d[key]) == "table" and d[key] or {}
	local ck = CharKey()
	d[key][ck] = type(d[key][ck]) == "table" and d[key][ck] or {}
	return d[key][ck]
end

-- as profissões com rota, na ordem da aba
PR.LINES = { 171, 164, 333, 202, 165, 197, 185, 129 }
local ICONS = {
	[171] = "Interface\\Icons\\Trade_Alchemy",
	[164] = "Interface\\Icons\\Trade_BlackSmithing",
	[333] = "Interface\\Icons\\Trade_Engraving",
	[202] = "Interface\\Icons\\Trade_Engineering",
	[165] = "Interface\\Icons\\Trade_LeatherWorking",
	[197] = "Interface\\Icons\\Trade_Tailoring",
	[185] = "Interface\\Icons\\INV_Misc_Food_15",
	[129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
}
PR.ICONS = ICONS
function PR.Name(line) return L["PROF_N_" .. line] or tostring(line) end

-- degraus: depois deste nível precisa treinar o próximo grau
-- { teto atual, nível de profissão para treinar, nível do personagem, nome }
local RANKS = {
	{ cap = 75, need = 50, lvl = 10, key = "PROF_RANK_2" },
	{ cap = 150, need = 125, lvl = 20, key = "PROF_RANK_3" },
	{ cap = 225, need = 200, lvl = 35, key = "PROF_RANK_4" },
}
PR.RANKS = RANKS
PR.MAX = 300
local EFFORT = 200       -- "o seu tempo" por craft (2 prata): desempata a favor de menos crafts
local VENDOR_PREF = 0.8  -- o leilão só vence o comerciante se custar menos de 80% do preço dele
local SWITCH = 3         -- multa por trocar de receita (x o ponto mais barato ali)
local MIN_CHANCE = 0.02

------------------------------------------------------------------------
-- Dados (lidos na primeira vez que cada profissão é usada)
------------------------------------------------------------------------
local parsed, makers = {}, {}
local function Recipes(line)
	if parsed[line] then return parsed[line] end
	local list = {}
	for _, t in ipairs(PD.recipes[line] or {}) do
		local r = { s = t[1], y = t[2], g = t[3], u = math.max(1, t[4] or 1), itemLearn = t[5] or 0, flags = t[6] or 0,
			out = t[7] or 0, n = math.max(1, t[8] or 1), reag = {}, items = {}, cm = t[11] or 0, rm = t[12] or 0,
			tools = {}, focus = t[14] or 0, line = line }
		for a, b in tostring(t[9] or ""):gmatch("(%d+):(%d+)") do r.reag[#r.reag + 1] = { tonumber(a), tonumber(b) } end
		for a in tostring(t[10] or ""):gmatch("%d+") do r.items[#r.items + 1] = tonumber(a) end
		for k, id in tostring(t[13] or ""):gmatch("([ci])(%d+)") do r.tools[#r.tools + 1] = { k, tonumber(id) } end
		list[#list + 1] = r
		if r.out > 0 then
			makers[r.out] = makers[r.out] or {}
			table.insert(makers[r.out], r)
		end
	end
	parsed[line] = list
	return list
end
PR.Recipes = Recipes
function PR.RecipeBySpell(line, s)
	for _, r in ipairs(Recipes(line)) do if r.s == s then return r end end
end

------------------------------------------------------------------------
-- O jogo: suas profissões, o que você sabe, quanto tem
------------------------------------------------------------------------
-- [linha] = { rank, max, name }
function PR.Mine()
	local out = {}
	if not (GetProfessions and GetProfessionInfo) then return out end
	local ok, a, b, c, d, e, f = pcall(GetProfessions)
	if not ok then return out end
	for _, idx in ipairs({ a or 0, b or 0, c or 0, d or 0, e or 0, f or 0 }) do
		if idx and idx ~= 0 then
			local okI, name, _, rank, max, _, _, line = pcall(GetProfessionInfo, idx)
			if okI and type(line) == "number" and Plain(rank) then
				out[line] = { rank = tonumber(rank) or 0, max = tonumber(max) or 0, name = name }
			end
		end
	end
	return out
end

local function Known(s)
	if IsPlayerSpell then
		local ok, v = pcall(IsPlayerSpell, s)
		if ok and v == true then return true end
	end
	return NS.db ~= nil and CharTable("known")[s] == true
end
PR.Known = Known

local function Count(id)
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	if not fn then return 0 end
	local ok, n = pcall(fn, id, true)
	return (ok and Plain(n) and tonumber(n)) or 0
end
PR.Count = Count
-- só a bolsa (criar não usa o banco)
function PR.BagCount(id)
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	if not fn then return 0 end
	local ok, n = pcall(fn, id, false)
	return (ok and Plain(n) and tonumber(n)) or 0
end

function PR.ItemName(id)
	local fn = (C_Item and C_Item.GetItemNameByID) or nil
	if fn then
		local ok, n = pcall(fn, id)
		if ok and type(n) == "string" and n ~= "" then return n end
	end
	local g = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if g then
		local ok, n = pcall(g, id)
		if ok and type(n) == "string" then return n end
	end
	-- ainda não carregado: pede ao jogo e anota; quando ele avisar (GET_ITEM_INFO_RECEIVED)
	-- a janela é redesenhada uma vez, com o nome certo no lugar de "item 4234"
	if type(id) == "number" and not PR.nameWait[id] then
		PR.nameWait[id] = true
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	end
	return "item " .. tostring(id)
end
PR.nameWait = {}
function PR.ItemIcon(id)
	local fn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
	if fn then
		local ok, t = pcall(fn, id)
		if ok and t then return t end
	end
	return "Interface\\Icons\\INV_Misc_QuestionMark"
end
function PR.SpellName(s)
	local fn = C_Spell and C_Spell.GetSpellName
	if fn then
		local ok, n = pcall(fn, s)
		if ok and type(n) == "string" then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, s)
		if ok and type(n) == "string" then return n end
	end
	return "?"
end
function PR.RecipeName(r) return PR.SpellName(r.s) end
function PR.RecipeIcon(r)
	if r.out and r.out > 0 then return PR.ItemIcon(r.out) end
	local fn = C_Spell and C_Spell.GetSpellTexture
	if fn then
		local ok, t = pcall(fn, r.s)
		if ok and t then return t end
	end
	return ICONS[r.line] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

------------------------------------------------------------------------
-- Questie (só as funções públicas): quem vende o item, se cai de algo
------------------------------------------------------------------------
local function Mod(name)
	local ld = rawget(_G, "QuestieLoader")
	if not (type(ld) == "table" and ld.ImportModule) then return nil end
	local ok, m = pcall(ld.ImportModule, ld, name)
	return ok and m or nil
end
local srcCache = {}
-- { vendors = { npc... }, drop = bool, quest = bool } ou nil (sem Questie)
function PR.Sources(id)
	local c = srcCache[id]
	if c ~= nil then return c or nil end
	local QDB = Mod("QuestieDB")
	local q = QDB and QDB.QueryItemSingle
	if not q then srcCache[id] = false return nil end
	local function Get(k)
		local ok, v = pcall(q, id, k)
		if ok then return v end
	end
	local function Has(v) return type(v) == "table" and next(v) ~= nil end
	local v = Get("vendors")
	-- (só vendedores da sua facção)
	local list = {}
	for _, npc in ipairs(type(v) == "table" and v or {}) do
		local friendly = true
		if QDB.QueryNPCSingle and QDB.IsFriendlyToPlayer then
			local okF, fac = pcall(QDB.QueryNPCSingle, npc, "friendlyToFaction")
			if okF then
				local okI, yes = pcall(QDB.IsFriendlyToPlayer, fac)
				if okI then friendly = yes and true or false end
			end
		end
		if friendly then list[#list + 1] = npc end
	end
	local out = { vendors = list }
	out.drop = Has(Get("npcDrops")) or Has(Get("objectDrops")) or Has(Get("itemDrops"))
	out.quest = Has(Get("questRewards"))
	srcCache[id] = out
	return out
end
function PR.VendorSells(id)
	local s = PR.Sources(id)
	return s ~= nil and #s.vendors > 0
end

------------------------------------------------------------------------
-- Preços
------------------------------------------------------------------------
local function AHPrice(id)
	local AH = NS.Leilao
	if AH and AH.Price then
		local ok, p = pcall(AH.Price, id)
		if ok and type(p) == "number" and p > 0 then return p end
	end
end
local function Info(id) return PD.items[id] end

-- preço de uma unidade: (cobre, de onde: "ah" | "vendor" | "make" | "guess", receita se "make")
local priceCache
local function UnitPrice(id, depth)
	depth = depth or 0
	local key = id .. ":" .. depth
	if priceCache and priceCache[key] then return unpack(priceCache[key]) end
	local best, how, via
	local ah = AHPrice(id)
	if ah then best, how = ah, "ah" end
	local it = Info(id)
	-- vendido por comerciante: vale o preço dele, a não ser que o leilão saia bem mais
	-- barato. O comerciante tem estoque sem fim e preço fixo; o menor anúncio do leilão
	-- costuma ser uma pilha pequena de revendedor (Fio de Seda: 4s50 no leilão, 5s no
	-- comerciante, para 68). O Couro Grosso (12s no comerciante, 4s72 no leilão) segue no leilão.
	if it and it[1] > 0 and PR.VendorSells(id) and (not best or best >= it[1] * VENDOR_PREF) then best, how = it[1], "vendor" end
	-- feito pela própria profissão (barras, tecidos): fazer sai mais barato?
	if depth < 2 then
		for _, r in ipairs(makers[id] or {}) do
			if (Known(r.s) or r.flags % 4 >= 2) and r.flags % 2 == 0 then
				local cost = 0
				for _, rg in ipairs(r.reag) do cost = cost + (UnitPrice(rg[1], depth + 1)) * rg[2] end
				cost = cost / r.n
				if not best or cost < best then best, how, via = cost, "make", r end
			end
		end
	end
	if not best then
		local sell = it and it[2] or 0
		best, how = math.max(sell * 4, 100), "guess"
	end
	if priceCache then priceCache[key] = { best, how, via } end
	return best, how, via
end
PR.UnitPrice = UnitPrice

------------------------------------------------------------------------
-- Quando cada receita dá para aprender, e se dá para conseguir
------------------------------------------------------------------------
local function TrainerData(line)
	local t = NS.db and D().trainer
	return type(t) == "table" and type(t[line]) == "table" and t[line] or nil
end

-- nível para aprender (0 = já sabe), e se é estimado
local function LearnLevel(r)
	if Known(r.s) then return 0, false end
	if r.flags % 4 >= 2 then return 1, false end
	local td = TrainerData(r.line)
	if td and type(td[r.s]) == "table" then return td[r.s][1] or 1, false end
	local ct = PD.train[r.s]
	if ct and r.itemLearn == 0 then return math.max(1, ct[1]), false end
	if r.itemLearn > 0 then return r.itemLearn, false end
	-- (instrutor sem anotação: um pouco antes do amarelo)
	return math.max(1, r.y - 5), true
end
PR.LearnLevel = LearnLevel

-- como conseguir: "known" | "start" | "trainer" | "item" (+ o pergaminho escolhido e o preço)
local function HowToGet(r)
	if Known(r.s) then return "known", nil, 0 end
	if r.flags % 4 >= 2 then return "start", nil, 0 end
	local td = TrainerData(r.line)
	if td and type(td[r.s]) == "table" then return "trainer", nil, td[r.s][2] or 0 end
	-- instrutor pelos números do Classic (a não ser que o instrutor do Forever
	-- já anotado ensine até esse nível e não tenha essa receita)
	local ct = PD.train[r.s]
	if ct and #r.items == 0 and not (td and math.max(1, ct[1]) <= (td._max or 0)) then
		return "trainer", nil, ct[2] or 0
	end
	-- pergaminho: o mais barato que dá para conseguir (seu, comerciante, leilão)
	local bestItem, bestCost
	for _, it in ipairs(r.items) do
		local cost
		if Count(it) > 0 then
			cost = 0
		else
			local ri = PD.recipeItems[it]
			local buy = ri and ri[3] or 0
			if buy > 0 and PR.VendorSells(it) then cost = buy end
			local ah = AHPrice(it)
			if ah and (not cost or ah < cost) then cost = ah end
		end
		if cost and (not bestCost or cost < bestCost) then bestItem, bestCost = it, cost end
	end
	if bestItem then return "item", bestItem, bestCost end
	if #r.items > 0 then return nil end -- (só cai de monstro e ninguém vende)
	-- receita de instrutor que a Engenhoca ainda não viu num instrutor: se o
	-- instrutor anotado já ensina até esse nível e ela não estava na lista, não é de instrutor
	if td and math.max(1, r.y - 5) <= (td._max or 0) then return nil end
	-- (receitas de outras temporadas vêm junto no cliente: números entre 100 mil e 1 milhão)
	if r.s >= 100000 and r.s < 1000000 then return nil end
	return "trainer", nil, 0
end
PR.HowToGet = HowToGet

local function ClassOK(r)
	if (r.cm or 0) == 0 then return true end
	local _, _, cid = UnitClass("player")
	if type(cid) ~= "number" or not bit then return true end
	return bit.band(r.cm, bit.lshift(1, cid - 1)) ~= 0
end

local function Chance(r, s)
	if s < r.y then return 1 end
	if s >= r.g then return 0 end
	return (r.g - s) / (r.g - r.y)
end
PR.Chance = Chance

-- cor no nível s: "orange" | "yellow" | "green" | "gray"
function PR.Color(r, s)
	if s >= r.g then return "gray" end
	if s < r.y then return "orange" end
	if s < (r.y + r.g) / 2 then return "yellow" end
	return "green"
end
PR.COLORS = { orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, gray = { 0.5, 0.5, 0.5 } }

------------------------------------------------------------------------
-- A rota
------------------------------------------------------------------------
local function ExcludeSet(line)
	if not NS.db then return {} end
	local t = CharTable("exclude")
	t[line] = type(t[line]) == "table" and t[line] or {}
	return t[line]
end
PR.ExcludeSet = ExcludeSet

-- custo de um craft: materiais pelo preço cheio - o que o item feito vale no comerciante
-- (devolve também o valor de venda sem o limite, para mostrar o dinheiro que volta).
-- O que você já tem entra pelo preço cheio de propósito: ele vale o que renderia no
-- leilão. Antes uma 2ª passada contava como pago na proporção do que a 1ª rota usaria,
-- e a 2ª rota passava a usar bem mais (462 Couros Pesados tendo 171) quase de graça.
local function CraftCost(r)
	local mats = 0
	for _, rg in ipairs(r.reag) do mats = mats + UnitPrice(rg[1]) * rg[2] end
	local it = r.out > 0 and Info(r.out)
	local sell = it and (it[2] or 0) * r.n or 0
	-- (na escolha da rota a venda não passa de 90% do material: um craft nunca "dá lucro"
	-- e vira a receita escolhida só por isso)
	return mats, math.min(sell, mats * 0.9), sell
end

-- primeiro o que você já tem: enquanto uma receita que você sabe ainda está laranja
-- ou amarela (chance acima de 50%) e os materiais guardados (bolsa + banco) dão,
-- ela vem antes da rota. Assim o que a rota mandou comprar é usado antes de ela
-- trocar de receita (comprou para o Elixir até 75 e, passando de 75, a rota nova
-- mandava comprar outra coisa com os materiais ainda na bolsa)
function PR.OwnedPrefix(line, from, to)
	local excl = ExcludeSet(line)
	local stock, cands = {}, {}
	for _, r in ipairs(Recipes(line)) do
		if r.g > from and #r.reag > 0 and r.flags % 2 == 0 and not excl[r.s] and ClassOK(r)
			and (r.flags % 4 >= 2 or Known(r.s)) then
			local mine = true
			for _, rg in ipairs(r.reag) do
				if stock[rg[1]] == nil then stock[rg[1]] = Count(rg[1]) end
				if stock[rg[1]] < rg[2] then mine = false end
			end
			if mine then cands[#cands + 1] = r end
		end
	end
	if #cands == 0 then return {}, from end
	local seq, s, cur = {}, from, nil
	while s < to do
		local pick, best
		for _, r in ipairs(cands) do
			local ch = Chance(r, s)
			if ch > 0.5 then
				local k = 1 / (ch * r.u)
				local ok = true
				for _, rg in ipairs(r.reag) do
					if stock[rg[1]] < rg[2] * k then ok = false break end
				end
				-- (fica na mesma receita enquanto ela der; senão, a de mais chance)
				local score = ch + ((r == cur) and 1 or 0)
				if ok and (not best or score > best) then pick, best = r, score end
			end
		end
		if not pick then break end
		local k = 1 / (Chance(pick, s) * pick.u)
		for _, rg in ipairs(pick.reag) do stock[rg[1]] = stock[rg[1]] - rg[2] * k end
		seq[#seq + 1] = { r = pick, s = s, k = k }
		cur = pick
		s = s + 1
	end
	local steps = {}
	for _, e in ipairs(seq) do
		local last = steps[#steps]
		if last and last.r == e.r then
			last.b, last.crafts = e.s + 1, last.crafts + e.k
		else
			local mats, resale, sell = CraftCost(e.r)
			steps[#steps + 1] = { r = e.r, a = e.s, b = e.s + 1, crafts = e.k, mats = mats, resale = resale, sell = sell,
				how = (e.r.flags % 4 >= 2) and "start" or "known", lcost = 0, lv = 0, est = false, own = true }
		end
	end
	for _, st in ipairs(steps) do st.n = math.ceil(st.crafts - 0.001) end
	return steps, s
end

-- passos: { r, a, b, crafts, cost, learn, how, learnItem, learnCost, est } ;
-- marcos: { rank = RANKS[i] } ; buraco: { gap = nível }
local function PlanOnce(line, from, to)
	local excl = ExcludeSet(line)
	local cands = {}
	for _, r in ipairs(Recipes(line)) do
		if r.g > from and r.flags % 2 == 0 and not excl[r.s] and ClassOK(r) then
			local lv, est = LearnLevel(r)
			if lv < to then
				local how, item, lcost = HowToGet(r)
				if how then
					local mats, resale, sell = CraftCost(r)
					cands[#cands + 1] = { r = r, lv = lv, est = est, how = how, item = item,
						lcost = (how == "known" or how == "start") and 0 or (lcost or 0),
						mats = mats, resale = resale, sell = sell, cost = math.max(1, mats - resale) + EFFORT }
				end
			end
		end
	end
	local INF = math.huge
	local prev, prevBest, prevBestI = {}, INF, nil
	local back = {}
	local last = from - 1
	local gap
	for s = from, to - 1 do
		local cps, minCp = {}, INF
		for i, c in ipairs(cands) do
			if c.lv <= s then
				local ch = Chance(c.r, s)
				if ch >= MIN_CHANCE then
					local cp = c.cost / (ch * c.r.u)
					cps[i] = cp
					if cp < minCp then minCp = cp end
				end
			end
		end
		if minCp == INF then gap = s break end
		local sw = SWITCH * minCp
		local row, brow = {}, {}
		local nb, nbi = INF, nil
		for i = 1, #cands do
			local cp = cps[i]
			if cp then
				local stay = prev[i] and (prev[i] + cp) or INF
				local enter = ((s == from) and 0 or (prevBest + sw)) + cp + cands[i].lcost
				if stay <= enter then
					row[i], brow[i] = stay, i
				else
					row[i], brow[i] = enter, prevBestI or 0
				end
				if row[i] < nb then nb, nbi = row[i], i end
			end
		end
		back[s] = brow
		prev, prevBest, prevBestI = row, nb, nbi
		last = s
	end
	-- volta do fim para o começo
	local seq = {}
	local i = prevBestI
	for s = last, from, -1 do
		if not i or i == 0 then break end
		seq[s] = i
		i = back[s][i]
	end
	-- agrupa pontos seguidos com a mesma receita
	local steps = {}
	local s = from
	while s <= last do
		local ci = seq[s]
		if not ci then break end
		local c = cands[ci]
		local a, crafts = s, 0
		while s <= last and seq[s] == ci do
			crafts = crafts + 1 / (Chance(c.r, s) * c.r.u)
			s = s + 1
		end
		steps[#steps + 1] = { r = c.r, a = a, b = s, crafts = crafts, n = math.ceil(crafts - 0.001),
			mats = c.mats, resale = c.resale, sell = c.sell, how = c.how, item = c.item, lcost = c.lcost, lv = c.lv, est = c.est }
	end
	return steps, gap
end

-- materiais que a rota usa (com o que a própria profissão faz, desmontado)
local function AddMats(acc, id, qty, depth)
	local _, how, via = UnitPrice(id)
	if how == "make" and via and (depth or 0) < 3 then
		for _, rg in ipairs(via.reag) do AddMats(acc, rg[1], qty * rg[2] / via.n, (depth or 0) + 1) end
		return
	end
	acc[id] = (acc[id] or 0) + qty
end
PR.AddMats = AddMats

local planCache = {}
function PR.Plan(line, from, to)
	from = math.max(1, tonumber(from) or 1)
	to = math.min(PR.MAX, tonumber(to) or PR.MAX)
	local key = table.concat({ line, from, to, PR.version or 0 }, ":")
	if planCache[key] then return planCache[key] end
	priceCache = {}
	Recipes(line)
	local res = { line = line, from = from, to = to, steps = {} }
	if from >= to then planCache[key] = res; priceCache = nil return res end
	-- primeiro o que você já tem (ver PR.OwnedPrefix); o resto numa passada só,
	-- com tudo pelo preço cheio (ver CraftCost)
	local pre, start = PR.OwnedPrefix(line, from, to)
	local steps, gap = {}, nil
	if start < to then steps, gap = PlanOnce(line, start, to) end
	for i = #pre, 1, -1 do table.insert(steps, 1, pre[i]) end
	res.steps, res.gap = steps, gap
	-- totais: custo de cada passo = material - o que volta vendendo as peças ao comerciante
	local learn, buyRecipes, learnCost, back = 0, 0, 0, 0
	for _, st in ipairs(steps) do
		-- (negativo = o passo dá lucro vendendo as peças: aparece em verde, com +)
		st.cost = (st.mats - st.sell) * st.n
		back = back + st.sell * st.n
		learnCost = learnCost + (st.lcost or 0)
		if st.how == "item" then buyRecipes = buyRecipes + 1 end
		if st.how == "trainer" or st.how == "item" then learn = learn + 1 end
	end
	res.learn, res.buyRecipes, res.learnCost, res.back = learn, buyRecipes, learnCost, back
	-- lista de compras
	-- (e para quais passos: "Couro Pesado: Braçadeiras Crepusculares x40")
	local need, uses = {}, {}
	for _, st in ipairs(steps) do
		local one = {}
		for _, rg in ipairs(st.r.reag) do
			-- (o que você já tem entra como está, sem desmontar no que a profissão faz)
			if st.own then one[rg[1]] = (one[rg[1]] or 0) + rg[2] * st.n
			else AddMats(one, rg[1], rg[2] * st.n) end
		end
		for id, q in pairs(one) do
			need[id] = (need[id] or 0) + q
			uses[id] = uses[id] or {}
			table.insert(uses[id], { st = st, q = q })
		end
	end
	local shop = {}
	local buyTotal, haveValue = 0, 0
	for id, q in pairs(need) do
		q = math.ceil(q - 0.001)
		local have = Count(id)
		local p, how = UnitPrice(id)
		local buy = math.max(0, q - have)
		shop[#shop + 1] = { id = id, need = q, have = have, buy = buy, price = p, how = how, uses = uses[id] }
		buyTotal = buyTotal + buy * p
		-- o que você já tem e a rota usa: vale o que renderia no leilão (sem os 5% da taxa)
		haveValue = haveValue + math.min(have, q) * p * (how == "ah" and 0.95 or 1)
	end
	-- dinheiro de verdade: comprar, o que você já tem, aprender e o que volta no comerciante.
	-- Custo = tudo isso junto (negativo = a subida dá lucro vendendo as peças)
	res.buy, res.have = buyTotal, haveValue
	res.total = buyTotal + haveValue + learnCost - back
	table.sort(shop, function(a, b)
		local ca, cb = a.buy * a.price, b.buy * b.price
		if ca ~= cb then return ca > cb end
		return a.id < b.id
	end)
	res.shop = shop
	priceCache = nil
	planCache[key] = res
	return res
end
function PR.Invalidate()
	PR.version = (PR.version or 0) + 1
	wipe(planCache)
	wipe(srcCache)
end

-- a linha atual da rota para um nível: o passo, e quantos crafts faltam nele
function PR.Current(plan, skill)
	for i, st in ipairs(plan.steps) do
		if skill < st.b then
			local left = 0
			for s = math.max(skill, st.a), st.b - 1 do left = left + 1 / (Chance(st.r, s) * st.r.u) end
			return st, i, math.ceil(left - 0.001)
		end
	end
end

-- degraus a treinar entre dois níveis (o seu teto de agora)
-- (o cliente não traz o que cada grau pede: o instrutor do Forever, anotado
-- ao abrir; senão os números do Classic que vêm junto; senão estimado)
function PR.RankGates(from, to, cap, line)
	local out = {}
	local seen = line and type(D().trainer[line]) == "table" and D().trainer[line]._ranks or nil
	local classic = line and PD.ranks[line] or {}
	for i, rk in ipairs(RANKS) do
		if to > rk.cap and (cap or 0) <= rk.cap then
			local s = type(seen) == "table" and seen[rk.cap]
			if type(s) ~= "table" and classic[i] then
				s = { classic[i][1], classic[i][2], classic[i][3] }
			end
			if type(s) == "table" then
				out[#out + 1] = { cap = rk.cap, key = rk.key, need = s[1] or rk.need, lvl = (s[2] and s[2] > 0) and s[2] or rk.lvl,
					cost = s[3], est = false }
			else
				out[#out + 1] = { cap = rk.cap, key = rk.key, need = rk.need, lvl = rk.lvl, est = true }
			end
		end
	end
	return out
end

-- profissão / alvo escolhidos
function PR.Selected()
	local d = D()
	local mine = PR.Mine()
	local sel = d.sel
	if not sel or sel == 0 or not PD.recipes[sel] then
		for _, line in ipairs(PR.LINES) do if mine[line] then sel = line break end end
	end
	return sel or PR.LINES[1], mine
end
function PR.Target(line)
	local t = CharTable("target")[line]
	return tonumber(t) or PR.MAX
end
function PR.SetTarget(line, v) CharTable("target")[line] = v; PR.Refresh() end

-- o plano da profissão a partir do seu nível de agora
function PR.PlanFor(line)
	local mine = PR.Mine()
	local m = mine[line]
	local skill = m and m.rank or 1
	return PR.Plan(line, math.max(1, skill), PR.Target(line)), skill, m
end

------------------------------------------------------------------------
-- Seta até o lugar (instrutor / vendedor): a mesma da Viagem
------------------------------------------------------------------------
local function GoIds(ids, label)
	local T = NS.Travel
	local F = T and T.Find
	if not (F and F.GoIds) then NS.Print(L.PROF_NO_QUESTIE) return false end
	return F.GoIds(ids, label)
end
-- quem ensina (Classic): os instrutores desta receita ou deste grau
local idsCache = {}
function PR.TrainerIds(line, r, cap)
	local set
	if r then
		local t = PD.train[r.s]
		set = t and t[4]
	elseif cap and line then
		for i, rk in ipairs(RANKS) do
			if rk.cap == cap then
				local g = PD.ranks[line] and PD.ranks[line][i]
				set = g and g[4]
			end
		end
	end
	local txt = set and PD.trainerSets and PD.trainerSets[set]
	if not txt then return nil end
	if not idsCache[set] then
		local ids = {}
		for id in txt:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
		idsCache[set] = ids
	end
	return idsCache[set]
end

-- leva até o instrutor: o que ensina essa receita/grau (o mais perto; se só tiver
-- em outro continente, a seta leva até lá); sem saber quem, o de profissão mais perto
function PR.GoTrainer(line, r, cap)
	local T = NS.Travel
	local F = T and T.Find
	local ids = PR.TrainerIds(line, r, cap)
	if ids and #ids > 0 and F and F.GoIds then
		local label = string.format(L.PROF_TRAINER_OF, PR.Name(line))
		if F.NearestOf and F.NearestOf(ids) then return F.GoIds(ids, label) end
		local spot = PR.TrainerSpot(ids)
		if spot and spot.map and T.Go then
			return T:Go({ map = spot.map, x = spot.x, y = spot.y, label = label .. ": " .. spot.name })
		end
	end
	if not (F and F.Ids and F.KINDS) then NS.Print(L.PROF_NO_QUESTIE) return false end
	local kind
	for _, k in ipairs(F.KINDS) do if k.prof then kind = k end end
	if not kind then return false end
	return GoIds(F.Ids(kind, line), string.format(L.PROF_TRAINER_OF, PR.Name(line)))
end
function PR.GoVendor(item)
	local s = PR.Sources(item)
	if not (s and #s.vendors > 0) then NS.Print(L.PROF_NO_VENDOR) return false end
	return GoIds(s.vendors, PR.ItemName(item))
end
function PR.HasQuestie() return Mod("QuestieDB") ~= nil end

------------------------------------------------------------------------
-- Janela da profissão: o que você sabe (para quem não tem IsPlayerSpell)
------------------------------------------------------------------------
local function ReadTradeSkill()
	local T = C_TradeSkillUI
	if not (NS.db and T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return end
	local ok, ids = pcall(T.GetAllRecipeIDs)
	if not (ok and type(ids) == "table") then return end
	local k = CharTable("known")
	local changed = false
	for _, id in ipairs(ids) do
		local okI, info = pcall(T.GetRecipeInfo, id)
		if okI and type(info) == "table" and info.learned and not k[id] then k[id] = true; changed = true end
	end
	if changed then PR.Invalidate() end
end

-- a profissão aberta agora (linha de habilidade); any = também as de coleta
-- (esfolamento, pesca, mineração), que não têm rota de criar
function PR.OpenLine(any)
	local T = C_TradeSkillUI
	if T and T.GetTradeSkillLine then
		local ok, id = pcall(T.GetTradeSkillLine)
		if ok and type(id) == "number" and (PD.recipes[id] or (any and PR.GatherKind(id))) then return id end
	end
	if T and T.GetBaseProfessionInfo then
		local ok, info = pcall(T.GetBaseProfessionInfo)
		if ok and type(info) == "table" then
			local id = info.professionID or info.skillLineID
			if type(id) == "number" and (PD.recipes[id] or (any and PR.GatherKind(id))) then return id end
		end
	end
end

-- linha de coleta -> "herb" | "mine" | "skin" | "fish"
local FISH_LINE = 356
function PR.GatherKind(line)
	if line == FISH_LINE then return "fish" end
	for k, g in pairs(PR.GATHER or {}) do
		if type(g) == "table" and g.line == line then return k end
	end
end

------------------------------------------------------------------------
-- Instrutor: anota o que ele ensina e em que nível (e o preço)
------------------------------------------------------------------------
local readingTrainer = false
function PR.ReadTrainer()
	if readingTrainer or not NS.db then return end
	if not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
	readingTrainer = true
	-- mostra também o que ainda não dá para aprender e o que você já sabe
	local oldU, oldUsed
	if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
		local ok1, u = pcall(GetTrainerServiceTypeFilter, "unavailable")
		local ok2, us = pcall(GetTrainerServiceTypeFilter, "used")
		if ok1 then oldU = (u and u ~= 0) and true or false end
		if ok2 then oldUsed = (us and us ~= 0) and true or false end
		pcall(SetTrainerServiceTypeFilter, "unavailable", 1)
		pcall(SetTrainerServiceTypeFilter, "used", 1)
	end
	local okN, n = pcall(GetNumTrainerServices)
	local found, line = {}, nil
	for i = 1, (okN and tonumber(n) or 0) do
		local okS, name, sub = pcall(GetTrainerServiceInfo, i)
		local itemID
		if GetTrainerServiceItemLink then
			local okL, link = pcall(GetTrainerServiceItemLink, i)
			if okL and type(link) == "string" then itemID = tonumber(link:match("item:(%d+)")) end
		end
		local req = 0
		if GetTrainerServiceSkillReq then
			local okR, _, lv = pcall(GetTrainerServiceSkillReq, i)
			if okR and type(lv) == "number" then req = lv end
		end
		local cost = 0
		if GetTrainerServiceCost then
			local okC, cst = pcall(GetTrainerServiceCost, i)
			if okC and type(cst) == "number" then cost = cst end
		end
		local lvl = 0
		if GetTrainerServiceLevelReq then
			local okV, v = pcall(GetTrainerServiceLevelReq, i)
			if okV and type(v) == "number" then lvl = v end
		end
		if okS and type(name) == "string" then
			found[#found + 1] = { name = name, sub = type(sub) == "string" and sub or nil, item = itemID, req = req, cost = cost, lvl = lvl }
		end
	end
	if oldU ~= nil and SetTrainerServiceTypeFilter then pcall(SetTrainerServiceTypeFilter, "unavailable", oldU and 1 or 0) end
	if oldUsed ~= nil and SetTrainerServiceTypeFilter then pcall(SetTrainerServiceTypeFilter, "used", oldUsed and 1 or 0) end
	-- de qual profissão é: a que tem mais receitas com esses nomes/itens
	local best, bestN, matches = nil, 0, nil
	for _, ln in ipairs(PR.LINES) do
		local byName, byItem = {}, {}
		for _, r in ipairs(Recipes(ln)) do
			byName[PR.SpellName(r.s)] = byName[PR.SpellName(r.s)] or {}
			table.insert(byName[PR.SpellName(r.s)], r)
			if r.out > 0 then byItem[r.out] = byItem[r.out] or {}; table.insert(byItem[r.out], r) end
		end
		local m, cnt = {}, 0
		for _, f in ipairs(found) do
			local list = (f.item and byItem[f.item]) or byName[f.name]
			if list then
				-- (mesmo nome em duas receitas: a que bate o nome também)
				for _, r in ipairs(list) do
					if PR.SpellName(r.s) == f.name or #list == 1 then m[#m + 1] = { r = r, f = f } end
				end
				cnt = cnt + 1
			end
		end
		if cnt > bestN then best, bestN, matches = ln, cnt, m end
	end
	readingTrainer = false
	if not best or bestN < 2 then return nil end
	line = best
	local t = D().trainer
	t[line] = type(t[line]) == "table" and t[line] or {}
	local mx = t[line]._max or 0
	for _, m in ipairs(matches) do
		t[line][m.r.s] = { m.f.req, m.f.cost }
		if m.f.req > mx then mx = m.f.req end
	end
	t[line]._max = mx
	t[line]._t = time and time() or 0
	-- graus (Artífice, Especialista, Artesão): o nome da profissão com o grau embaixo
	local rankOf = {}
	for _, rk in ipairs(RANKS) do rankOf[L[rk.key]] = rk.cap end
	local ranks = type(t[line]._ranks) == "table" and t[line]._ranks or {}
	for _, f in ipairs(found) do
		local cap = (f.sub and rankOf[f.sub]) or rankOf[f.name]
		if cap then ranks[cap] = { f.req, f.lvl, f.cost } end
	end
	if next(ranks) then t[line]._ranks = ranks end
	PR.Invalidate()
	return line, matches
end

------------------------------------------------------------------------
-- Página
------------------------------------------------------------------------
local page = {}
local helper -- (quadrinho do instrutor / vendedor; montado mais abaixo)
local ROW_H = 26
local W = 660

local function Money(c)
	local AH = NS.Leilao
	if AH and AH.Money then return AH.Money(math.floor((c or 0) + 0.5)) end
	return tostring(math.floor(c or 0))
end
PR.Money = Money

local function Tip(f, fn)
	f:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		fn(GameTooltip)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------
-- De onde vem um material: comerciante, esfolar, mineração, herborismo,
-- humanoides (tecido) ou drop de monstro (com a chance, quando o Questie
-- sabe). Couro e tecido não têm lista de monstros: vão pela faixa de nível
-- dos bichos e as zonas dessa faixa (Map.ZonesFor).
------------------------------------------------------------------------
-- [item] = { tipo, nível mín., nível máx., raro no veio }
local TIERS = {
	[2934] = { "skin", 5, 20 }, [2318] = { "skin", 5, 20 }, [783] = { "skin", 5, 20 },
	[2319] = { "skin", 15, 30 }, [4232] = { "skin", 15, 30 },
	[4234] = { "skin", 25, 40 }, [4235] = { "skin", 25, 40 },
	[4304] = { "skin", 35, 50 }, [8169] = { "skin", 35, 50 },
	[8170] = { "skin", 45, 60 }, [8171] = { "skin", 45, 60 },
	[2589] = { "cloth", 5, 20 }, [2592] = { "cloth", 15, 30 }, [4306] = { "cloth", 25, 40 },
	[4338] = { "cloth", 35, 50 }, [14047] = { "cloth", 48, 60 },
	[2770] = { "mine", 1, 25 }, [2835] = { "mine", 1, 25 },
	[2771] = { "mine", 15, 35 }, [2836] = { "mine", 15, 35 }, [2775] = { "mine", 15, 35, true },
	[2772] = { "mine", 30, 45 }, [2838] = { "mine", 30, 45 }, [2776] = { "mine", 30, 45, true },
	[3858] = { "mine", 40, 55 }, [7912] = { "mine", 40, 55 }, [7911] = { "mine", 40, 55, true },
	[10620] = { "mine", 48, 60 }, [12365] = { "mine", 48, 60 }, [11370] = { "mine", 48, 60 },
	-- ervas (faixa de nível das zonas, para quando não há lugar certo)
	[2447] = { "herb", 1, 15 }, [765] = { "herb", 1, 15 }, [2449] = { "herb", 5, 20 }, [785] = { "herb", 10, 25 },
	[2450] = { "herb", 12, 25 }, [3820] = { "herb", 15, 35 }, [2453] = { "herb", 18, 30 }, [3355] = { "herb", 20, 35 },
	[3369] = { "herb", 25, 35 }, [3356] = { "herb", 25, 40 }, [3357] = { "herb", 28, 40 }, [3818] = { "herb", 30, 40 },
	[3821] = { "herb", 32, 45 }, [3358] = { "herb", 35, 45 }, [3819] = { "herb", 35, 45 }, [4625] = { "herb", 40, 50 },
	[8831] = { "herb", 40, 50 }, [8836] = { "herb", 42, 52 }, [8838] = { "herb", 42, 55 }, [8839] = { "herb", 40, 50 },
	[8845] = { "herb", 45, 50 }, [8846] = { "herb", 45, 55 }, [13464] = { "herb", 48, 55 }, [13463] = { "herb", 50, 58 },
	[13465] = { "herb", 50, 60 }, [13466] = { "herb", 53, 60 }, [13467] = { "herb", 55, 60 }, [13468] = { "herb", 55, 60, true },
}
PR.TIERS = TIERS

-- coleta: o que cada profissão pega e a perícia mínima (skillLine do jogo)
PR.GATHER = {
	herb = { line = 182, list = {
		{ 2447, 1 }, { 765, 1 }, { 2449, 15 }, { 785, 50 }, { 2450, 70 }, { 3820, 85 }, { 2453, 100 }, { 3355, 115 },
		{ 3369, 120 }, { 3356, 125 }, { 3357, 150 }, { 3818, 160 }, { 3821, 170 }, { 3358, 185 }, { 3819, 195 },
		{ 4625, 205 }, { 8831, 210 }, { 8836, 220 }, { 8838, 230 }, { 8839, 235 }, { 8845, 245 }, { 8846, 250 },
		{ 13464, 260 }, { 13463, 270 }, { 13465, 280 }, { 13466, 285 }, { 13467, 290 }, { 13468, 300 } } },
	mine = { line = 186, list = {
		{ 2770, 1 }, { 2771, 65 }, { 2775, 75 }, { 2772, 125 }, { 2776, 155 }, { 3858, 175 }, { 7911, 230 },
		{ 11370, 230 }, { 10620, 245 } } },
	skin = { line = 393, list = {} },
}
-- couros e escamas: os do banco do Classic (que bicho dá, e a perícia desses bichos)
for _, id in ipairs(PD.skinOrder or {}) do
	local sk = PD.skin[id]
	if sk then table.insert(PR.GATHER.skin.list, { id, sk[1] }) end
end
if #PR.GATHER.skin.list == 0 then
	PR.GATHER.skin.list = { { 2318, 1 }, { 2319, 80 }, { 4234, 135 }, { 4304, 190 }, { 8170, 240 } }
end
local RARE = 5 -- drop abaixo disso (%) é "raro"
local whereCache = {}

local function ZoneMapOf(zone)
	local T = NS.Travel
	local F = T and T.Find
	return F and F.ZoneMap and F.ZoneMap(zone) or nil
end

-- conta, por mapa, onde uma lista de NPCs/objetos aparece
local function SpawnZones(ids, isObject, count, limit)
	local QDB = Mod("QuestieDB")
	local q = QDB and (isObject and QDB.QueryObjectSingle or QDB.QueryNPCSingle)
	if not q then return end
	for i, id in ipairs(ids) do
		if i > (limit or 60) then break end
		local ok, spawns = pcall(q, id, "spawns")
		if ok and type(spawns) == "table" then
			for zone, list in pairs(spawns) do
				local map = type(zone) == "number" and ZoneMapOf(zone)
				if map and type(list) == "table" then count[map] = (count[map] or 0) + #list end
			end
		end
	end
end

local function SortedZones(count)
	local here = NS.Map and NS.Map.ContinentOf and C_Map and C_Map.GetBestMapForUnit
		and NS.Map.ContinentOf(C_Map.GetBestMapForUnit("player"))
	local list = {}
	for map, n in pairs(count) do
		local same = here and NS.Map.ContinentOf(map) == here
		list[#list + 1] = { map = map, n = n + (same and 100000 or 0) }
	end
	table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.map < b.map end)
	local out = {}
	for i, z in ipairs(list) do out[i] = z.map end
	return out
end

function PR.Where(id)
	local w = whereCache[id]
	if w then return w end
	w = { id = id, zones = {}, set = {}, npcs = {} }
	local QDB = Mod("QuestieDB")
	local function Get(k)
		local q = QDB and QDB.QueryItemSingle
		if not q then return nil end
		local ok, v = pcall(q, id, k)
		return ok and type(v) == "table" and v or nil
	end
	local tier = TIERS[id]
	local it = Info(id)
	local sub = it and it.class == 7 and it.sub
	w.gather = tier and tier[1] or (sub == 9 and "herb") or (sub == 7 and "mine") or (sub == 6 and "skin") or nil
	if tier then w.lo, w.hi, w.rare = tier[2], tier[3], tier[4] end
	w.vendor = PR.VendorSells(id)
	local count = {}
	-- comerciantes (da sua facção): nome e zona, os do seu continente primeiro
	w.vendors = {}
	if w.vendor and QDB and QDB.QueryNPCSingle then
		local here = NS.Map and NS.Map.ContinentOf and C_Map and C_Map.GetBestMapForUnit
			and NS.Map.ContinentOf(C_Map.GetBestMapForUnit("player"))
		for i, npc in ipairs(PR.Sources(id).vendors) do
			if i > 20 then break end
			local okN, name = pcall(QDB.QueryNPCSingle, npc, "name")
			local c1 = {}
			SpawnZones({ npc }, false, c1, 1)
			local zmap = SortedZones(c1)[1]
			w.vendors[#w.vendors + 1] = { id = npc, name = okN and type(name) == "string" and name or "?", map = zmap,
				near = (here and zmap and NS.Map.ContinentOf(zmap) == here) and 1 or 0 }
		end
		table.sort(w.vendors, function(a, b)
			if a.near ~= b.near then return a.near > b.near end
			return a.id < b.id
		end)
	end
	-- veios e ervas: onde os objetos aparecem
	local objs = Get("objectDrops")
	if objs and #objs > 0 and (w.gather == "mine" or w.gather == "herb" or not w.gather) then
		w.objs = objs
		SpawnZones(objs, true, count, 40)
	end
	-- monstros (não para couro e tecido: centenas de bichos, vai pela faixa de nível);
	-- couro com dados de esfolar: os bichos certos, com a chance de cada um
	local npcs = Get("npcDrops")
	local skinRate
	local sk = PD.skin[id]
	if sk and type(sk[2]) == "string" and QDB and QDB.QueryNPCSingle then
		npcs, skinRate = {}, {}
		for ns, ch in sk[2]:gmatch("(%d+):([%d%.]+)") do
			local n = tonumber(ns)
			npcs[#npcs + 1] = n
			skinRate[n] = tonumber(ch)
		end
		w.skinned = true
		w.gather = "skin"
	end
	if npcs and #npcs > 0 and (skinRate or not (w.gather == "skin" or w.gather == "cloth")) then
		local q = QDB.QueryNPCSingle
		for i, npc in ipairs(npcs) do
			if i > 60 then break end
			local okN, name = pcall(q, npc, "name")
			local okL, lo = pcall(q, npc, "minLevel")
			local okH, hi = pcall(q, npc, "maxLevel")
			local rate = skinRate and skinRate[npc]
			if not rate and QDB.GetItemDroprate then
				local okR, r = pcall(QDB.GetItemDroprate, id, npc)
				if okR and type(r) == "table" and type(r[1]) == "number" then rate = r[1] end
			end
			local c1 = {}
			SpawnZones({ npc }, false, c1, 1)
			local zmap = SortedZones(c1)[1]
			for m, n in pairs(c1) do count[m] = (count[m] or 0) + n end
			w.npcs[#w.npcs + 1] = { id = npc, name = okN and name or "?", lo = okL and lo or nil, hi = okH and hi or nil,
				rate = rate, map = zmap }
		end
		table.sort(w.npcs, function(a, b)
			if (a.rate or -1) ~= (b.rate or -1) then return (a.rate or -1) > (b.rate or -1) end
			return a.id < b.id
		end)
		local best = w.npcs[1]
		if best and best.rate and best.rate < RARE then w.rare = best.rate end
	end
	w.zones = SortedZones(count)
	-- sem lugar certo: as zonas da faixa de nível
	if #w.zones == 0 and tier and NS.Map and NS.Map.ZonesFor then
		w.zones = NS.Map.ZonesFor(tier[2], tier[3], 3)
		w.byLevel = true
	end
	for _, m in ipairs(w.zones) do w.set[m] = true end
	if w.vendor then
		w.kind = "vendor"
		if #w.zones == 0 then
			for _, v in ipairs(w.vendors) do
				if v.map and not w.set[v.map] then w.zones[#w.zones + 1] = v.map; w.set[v.map] = true end
			end
		end
	elseif w.gather then w.kind = w.gather
	elseif #w.npcs > 0 then w.kind = "drop"
	else w.kind = "none" end
	whereCache[id] = w
	return w
end

local function ZName(map) return NS.Map and NS.Map.ZoneName and NS.Map.ZoneName(map) or ("#" .. tostring(map)) end

-- um instrutor da lista para mostrar/levar: da sua facção, do seu continente
-- primeiro. { id, name, map, x, y } ou nil (sem Questie)
local spotCache = {}
function PR.TrainerSpot(ids)
	local key = table.concat(ids, " ")
	if spotCache[key] ~= nil then return spotCache[key] or nil end
	local QDB = Mod("QuestieDB")
	local q = QDB and QDB.QueryNPCSingle
	if not q then return nil end
	local here = NS.Map and NS.Map.ContinentOf and C_Map and C_Map.GetBestMapForUnit
		and NS.Map.ContinentOf(C_Map.GetBestMapForUnit("player"))
	local best
	for _, id in ipairs(ids) do
		local friendly = true
		if QDB.IsFriendlyToPlayer then
			local okF, fac = pcall(q, id, "friendlyToFaction")
			if okF then
				local okI, v = pcall(QDB.IsFriendlyToPlayer, fac)
				friendly = not okI or v and true or false
			end
		end
		local okS, spawns = pcall(q, id, "spawns")
		if friendly and okS and type(spawns) == "table" then
			for zone, list in pairs(spawns) do
				local map = type(zone) == "number" and ZoneMapOf(zone)
				local s = type(list) == "table" and list[1]
				if map and type(s) == "table" and type(s[1]) == "number" and s[1] >= 0 then
					local near = (here and NS.Map.ContinentOf(map) == here) and 1 or 0
					if not best or near > best.near or (near == best.near and id < best.id) then
						local okN, name = pcall(q, id, "name")
						best = { id = id, name = okN and type(name) == "string" and name or "?", map = map,
							x = s[1] / 100, y = (s[2] or 0) / 100, near = near }
					end
				end
			end
		end
	end
	spotCache[key] = best or false
	return best
end

-- texto curto (uma linha) e a cor
function PR.WhereText(id)
	local w = PR.Where(id)
	local z = w.zones[1] and ZName(w.zones[1])
	local txt
	if w.kind == "vendor" then
		local v = w.vendors[1]
		txt = L.PROF_W_VENDOR .. ((v and v.map) and (" · " .. ZName(v.map)) or "")
	elseif w.skinned and w.npcs[1] then
		local n = w.npcs[1]
		txt = string.format(L.PROF_W_SKIN_NPC, n.name) .. (n.map and (" · " .. ZName(n.map)) or "")
	elseif w.kind == "skin" or w.kind == "cloth" then
		txt = string.format(L["PROF_W_" .. w.kind], w.lo or 1, w.hi or 60) .. (z and (" · " .. z) or "")
	elseif w.kind == "mine" or w.kind == "herb" then
		txt = L["PROF_W_" .. w.kind] .. (z and (" · " .. z) or "")
	elseif w.kind == "drop" then
		local n = w.npcs[1]
		txt = string.format(L.PROF_W_DROP, n.name) .. (n.map and (" · " .. ZName(n.map)) or "")
	else
		txt = nil
	end
	if w.rare then
		local r = type(w.rare) == "number" and string.format(L.PROF_W_RARE_PCT, w.rare) or L.PROF_W_RARE
		txt = (txt and (txt .. " · ") or "") .. "|cffff9a40" .. r .. "|r"
	end
	local p = AHPrice(id)
	if p and w.kind ~= "vendor" then txt = (txt and (txt .. " · ") or "") .. string.format(L.PROF_W_AH, Money(p)) end
	return txt or L.PROF_W_NONE
end

-- dica com tudo: lugares, monstros e a chance
function PR.WhereTip(tt, id, short)
	local w = PR.Where(id)
	-- curta: só o melhor lugar e o preço
	if short then
		local m = w.zones[1]
		if w.vendor then
			tt:AddLine(L.PROF_W_VENDORS, 0.9, 0.9, 0.9)
		elseif m then
			local lo, hi
			if NS.Map and NS.Map.ZoneInfo then lo, hi = NS.Map.ZoneInfo(m) end
			tt:AddDoubleLine(ZName(m), (lo and hi) and (lo .. "-" .. hi) or "", 1, 1, 1, 0.6, 0.6, 0.6)
		end
		local p = AHPrice(id)
		if p then tt:AddLine(string.format(L.PROF_W_AH_TT, Money(p)), 0.45, 0.85, 0.45) end
		return
	end
	if w.vendor then
		tt:AddLine(L.PROF_W_VENDOR_TT, 0.9, 0.9, 0.9, true)
		-- (o preço do comerciante, para comparar com o do leilão lá embaixo)
		local it = Info(id)
		if it and (it[1] or 0) > 0 then tt:AddLine(string.format(L.PROF_W_VENDOR_EACH, Money(it[1])), 0.9, 0.9, 0.9) end
		if #w.vendors > 0 then
			tt:AddLine(" ")
			tt:AddLine(L.PROF_W_VENDORS, 1, 0.82, 0)
			for i = 1, math.min(4, #w.vendors) do
				local v = w.vendors[i]
				tt:AddDoubleLine("  " .. v.name, v.map and ZName(v.map) or "", 1, 1, 1, 0.6, 0.6, 0.6)
			end
		end
	end
	if w.skinned then
		tt:AddLine(L.PROF_W_SKIN_TT2, 0.9, 0.9, 0.9, true)
	elseif w.kind == "skin" or w.kind == "cloth" then
		tt:AddLine(string.format(L["PROF_W_" .. w.kind .. "_TT"], w.lo or 1, w.hi or 60), 0.9, 0.9, 0.9, true)
	elseif w.kind == "mine" or w.kind == "herb" then
		tt:AddLine(L["PROF_W_" .. w.kind .. "_TT"], 0.9, 0.9, 0.9, true)
	end
	if #w.zones > 0 and w.kind ~= "vendor" then
		tt:AddLine(" ")
		tt:AddLine(w.byLevel and L.PROF_W_ZONES_LV or L.PROF_W_ZONES, 1, 0.82, 0)
		for i = 1, math.min(4, #w.zones) do
			local m = w.zones[i]
			local lo, hi
			if NS.Map and NS.Map.ZoneInfo then lo, hi = NS.Map.ZoneInfo(m) end
			tt:AddDoubleLine("  " .. ZName(m), (lo and hi) and (lo .. "-" .. hi) or "", 1, 1, 1, 0.6, 0.6, 0.6)
		end
	end
	if #w.npcs > 0 and (w.kind == "drop" or w.skinned) then
		tt:AddLine(" ")
		tt:AddLine(w.skinned and L.PROF_W_SKIN_NPCS or L.PROF_W_NPCS, 1, 0.82, 0)
		for i = 1, math.min(4, #w.npcs) do
			local n = w.npcs[i]
			local lv = n.lo and (n.hi and n.hi ~= n.lo and (n.lo .. "-" .. n.hi) or tostring(n.lo)) or ""
			local right = (n.rate and string.format("%.1f%%", n.rate) or "") .. (lv ~= "" and ("  " .. L.PROF_W_LV .. " " .. lv) or "")
			tt:AddDoubleLine("  " .. n.name .. (n.map and (" (" .. ZName(n.map) .. ")") or ""), right, 1, 1, 1, 0.6, 0.6, 0.6)
		end
	end
	local p = AHPrice(id)
	if p then
		tt:AddLine(" ")
		tt:AddLine(string.format(L.PROF_W_AH_TT, Money(p)), 0.45, 0.85, 0.45)
	end
end

-- clique: leilão aberto = procura; senão leva até lá (comerciante, veio/erva
-- ou monstro mais perto); sem lugar certo, abre o mapa na melhor zona
function PR.WhereGo(id)
	local name = PR.ItemName(id)
	local ahf = rawget(_G, "AuctionHouseFrame")
	if ahf and ahf:IsShown() then return PR.SearchAH(name) end
	local w = PR.Where(id)
	local T = NS.Travel
	local F = T and T.Find
	if w.vendor then return PR.GoVendor(id) end
	if F and F.GoIds then
		if w.objs and not w.byLevel and #w.zones > 0 then return F.GoIds(w.objs, name, true) end
		if (w.kind == "drop" or w.skinned) and #w.npcs > 0 then
			local ids = {}
			for _, n in ipairs(w.npcs) do ids[#ids + 1] = n.id end
			return F.GoIds(ids, name)
		end
	end
	if w.zones[1] and C_Map and C_Map.OpenWorldMap and not (InCombatLockdown and InCombatLockdown()) then
		pcall(C_Map.OpenWorldMap, w.zones[1])
		return true
	end
	NS.Print(L.PROF_W_NONE_GO)
	return false
end

-- o que as suas rotas ainda precisam e dá para farmar: não o que você mesmo
-- faz no caminho (a peça de seda vem do tecido) nem o que é de comerciante
local function Farmable()
	local out = {}
	for id, e in pairs(PR.Needs()) do
		if not e.recipe and e.need > Count(id) then
			local _, how = UnitPrice(id)
			local w = PR.Where(id)
			if how ~= "make" and w.kind ~= "vendor" and w.kind ~= "none" and #w.zones > 0 then
				local profs = {}
				for _, ln in ipairs(e.lines) do profs[#profs + 1] = PR.Name(ln) end
				out[#out + 1] = { id = id, name = PR.ItemName(id), how = L["PROF_W_SHORT_" .. w.kind] or "", left = e.need - Count(id),
					profs = table.concat(profs, ", "), w = w, lines = e.lines }
			end
		end
	end
	table.sort(out, function(a, b) if a.left ~= b.left then return a.left > b.left end return a.id < b.id end)
	return out
end

-- o que dá para farmar numa zona
function PR.FarmHere(map)
	local out = {}
	for _, f in ipairs(Farmable()) do
		if f.w.set[map] then out[#out + 1] = f end
	end
	return out
end

-- cada material com as zonas (melhor primeiro) que passam no filtro (ex.: deste continente)
function PR.FarmIn(keep)
	local out = {}
	for _, f in ipairs(Farmable()) do
		local zones = {}
		for _, m in ipairs(f.w.zones) do if keep(m) then zones[#zones + 1] = m end end
		if #zones > 0 then f.zones = zones; out[#out + 1] = f end
	end
	return out
end

-- subir agora: o que falta para o passo de agora de cada profissão (só o que se
-- farma: não o que você mesmo faz nem o que se compra)
function PR.FarmNow()
	local out, mine = {}, PR.Mine()
	for _, line in ipairs(PR.LINES) do
		if mine[line] then
			local ok, plan, skill = pcall(PR.PlanFor, line)
			local st, left
			if ok and type(plan) == "table" then
				local s1, _, l1 = PR.Current(plan, skill)
				st, left = s1, l1
			end
			if st and st.r then
				local items = {}
				for _, rg in ipairs(st.r.reag or {}) do
					local id = rg[1]
					local need = rg[2] * (left or 1) - Count(id)
					if need > 0 then
						local _, how = UnitPrice(id)
						local w = PR.Where(id)
						if how ~= "make" and w.kind ~= "vendor" and w.kind ~= "none" and #w.zones > 0 then
							items[#items + 1] = { id = id, name = PR.ItemName(id), left = need, w = w, lines = { line } }
						end
					end
				end
				out[#out + 1] = { line = line, skill = skill, recipe = PR.RecipeName(st.r), items = items }
			end
		end
	end
	return out
end

-- onde fica um material num mapa de zona (0..1): nós de erva/minério e cardumes
-- (D.pins); senão os bichos/objetos que dão o material (lugares do Questie)
local spotsCache = {}
function PR.Spots(id, map)
	local key = id .. ":" .. map
	if spotsCache[key] then return spotsCache[key] end
	local out = {}
	for _, e in ipairs(PD.pins and PD.pins[map] or {}) do
		if e[2] == id then
			local pts = e[4]
			for i = 1, #pts - 5, 6 do
				out[#out + 1] = { tonumber(pts:sub(i, i + 2)) / 1000, tonumber(pts:sub(i + 3, i + 5)) / 1000 }
			end
		end
	end
	local QDB = Mod("QuestieDB")
	if #out == 0 and QDB then
		local w = PR.Where(id)
		local function Add(q, list)
			for i, oid in ipairs(list or {}) do
				if i > 60 or #out >= 150 then break end
				local ok, spawns = pcall(q, oid, "spawns")
				if ok and type(spawns) == "table" then
					for zone, pts in pairs(spawns) do
						if type(zone) == "number" and type(pts) == "table" and ZoneMapOf(zone) == map then
							for _, pt in ipairs(pts) do
								if #out >= 150 then break end
								if type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number" and pt[1] >= 0 then
									out[#out + 1] = { pt[1] / 100, pt[2] / 100 }
								end
							end
						end
					end
				end
			end
		end
		if w.kind ~= "vendor" then
			if w.objs and QDB.QueryObjectSingle then Add(QDB.QueryObjectSingle, w.objs) end
			if QDB.QueryNPCSingle and #w.npcs > 0 then
				local ids = {}
				for _, n in ipairs(w.npcs) do ids[#ids + 1] = n.id end
				Add(QDB.QueryNPCSingle, ids)
			end
		end
	end
	spotsCache[key] = out
	return out
end
do
	local inv = PR.Invalidate
	PR.Invalidate = function(...)
		wipe(whereCache)
		return inv(...)
	end
end

-- linha: um passo (fechado) ou detalhe
local function NewRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, 0)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.05)
	r.mark = UI.Label(r, "", "GameFontNormal", C.muted)
	r.mark:SetPoint("LEFT", 6, 0)
	r.mark:SetWidth(16)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(20, 20)
	r.icon:SetPoint("LEFT", 24, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.name = UI.Label(r, "", "GameFontHighlight", C.text)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.name:SetWidth(290)
	r.name:SetWordWrap(false)
	r.range = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.range:SetPoint("LEFT", 360, 0)
	r.range:SetWidth(90)
	r.count = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.count:SetPoint("LEFT", 455, 0)
	r.count:SetWidth(70)
	r.cost = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.cost:SetPoint("RIGHT", -8, 0)
	r.cost:SetJustifyH("RIGHT")
	return r
end

local function DetailBox(parent)
	local d = CreateFrame("Frame", nil, parent)
	d.bg = d:CreateTexture(nil, "BACKGROUND")
	d.bg:SetAllPoints()
	d.bg:SetColorTexture(0, 0, 0, 0.25)
	d.lines = {}
	d.buttons = {}
	return d
end

local function DLine(d, i)
	local l = d.lines[i]
	if l then return l end
	l = CreateFrame("Button", nil, d)
	l:SetHeight(18)
	l.icon = l:CreateTexture(nil, "ARTWORK")
	l.icon:SetSize(16, 16)
	l.icon:SetPoint("LEFT", 0, 0)
	l.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	l.text = UI.Label(l, "", "GameFontHighlightSmall", C.text)
	l.text:SetPoint("LEFT", l.icon, "RIGHT", 6, 0)
	l.right = UI.Label(l, "", "GameFontHighlightSmall", C.muted)
	l.right:SetPoint("RIGHT", 0, 0)
	l.right:SetJustifyH("RIGHT")
	d.lines[i] = l
	return l
end

local function DButton(d, i, w, text)
	local b = d.buttons[i]
	if not b then
		b = UI.Button(d, w, 20, text)
		d.buttons[i] = b
	end
	b:SetWidth(w)
	b.text:SetText(text)
	b:SetScript("OnEnter", nil)
	b:SetScript("OnLeave", nil)
	b:Show()
	return b
end

-- texto de "onde aprender" de um passo
local function LearnText(st)
	if st.how == "known" then return L.PROF_KNOWN, nil end
	if st.how == "start" then return L.PROF_START, nil end
	if st.how == "item" then
		local r = PD.recipeItems[st.item]
		local s = PR.Sources(st.item)
		local where
		if PR.BagCount(st.item) > 0 then where = L.PROF_HAVE_SCROLL
		elseif Count(st.item) > 0 then where = L.PROF_BANK_SCROLL
		elseif s and #s.vendors > 0 and r and r[3] > 0 then
			local v = PR.Where(st.item).vendors[1]
			where = (v and v.map) and string.format(L.PROF_VENDOR_AT, ZName(v.map), Money(r[3])) or string.format(L.PROF_VENDOR_PRICE, Money(r[3]))
		else where = L.PROF_AH_SCROLL end
		return string.format(L.PROF_LEARN_ITEM, PR.ItemName(st.item), where, st.lv), "item"
	end
	local lv = (st.est and "~" or "") .. tostring(st.lv)
	local cost = (st.lcost or 0) > 0 and (" · " .. Money(st.lcost)) or ""
	local ids = PR.TrainerIds(st.r.line, st.r)
	local spot = ids and PR.TrainerSpot(ids)
	if spot then
		return string.format(L.PROF_LEARN_TRAINER_AT, spot.name, ZName(spot.map), lv) .. cost, "trainer"
	end
	return string.format(L.PROF_LEARN_TRAINER, lv) .. cost, "trainer"
end
PR.LearnText = LearnText

local function ToolsText(r)
	local parts = {}
	local pt = (GetLocale and GetLocale() or ""):sub(1, 2) == "pt"
	for _, t in ipairs(r.tools) do
		if t[1] == "c" then
			local n = PD.toolCats[t[2]]
			if n then parts[#parts + 1] = pt and n.pt or n.en end
		else
			parts[#parts + 1] = PR.ItemName(t[2])
		end
	end
	local s = #parts > 0 and string.format(L.PROF_TOOLS, table.concat(parts, ", ")) or nil
	if r.focus and r.focus > 0 then
		local f = PD.focus[r.focus]
		local fn = f and (pt and f.pt or f.en)
		if fn then s = (s and (s .. " · ") or "") .. string.format(L.PROF_NEAR, fn) end
	end
	return s
end

local function LayoutView(v)
	local body = v.body
	if not (body and body:IsVisible()) then return end
	local W = v.W
	local line, mine = PR.Selected()
	D().sel = line
	-- chips das profissões (as suas primeiro)
	local order = {}
	for _, ln in ipairs(PR.LINES) do if mine[ln] then order[#order + 1] = ln end end
	for _, ln in ipairs(PR.LINES) do if not mine[ln] then order[#order + 1] = ln end end
	local x, y = 0, 0
	for i, ln in ipairs(order) do
		local b = v.chips[i]
		if not b then
			b = UI.Button(body, 80, 26, "", "flat")
			b.ic = b:CreateTexture(nil, "ARTWORK")
			b.ic:SetSize(18, 18)
			b.ic:SetPoint("LEFT", 6, 0)
			b.text:ClearAllPoints()
			b.text:SetPoint("LEFT", b.ic, "RIGHT", 6, 0)
			v.chips[i] = b
		end
		local m = mine[ln]
		b.text:SetText(m and string.format("%s %d", PR.Name(ln), m.rank) or PR.Name(ln))
		b.ic:SetTexture(ICONS[ln])
		b.ic:SetDesaturated(not m)
		local w = math.floor((b.text:GetStringWidth() or 60) + 40)
		if x + w > W then x, y = 0, y + 32 end
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", x, -y)
		local sel = ln == line
		UI.Paint(b.edge, sel and C.gold or C.line)
		if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local col = sel and C.gold or (m and C.text or C.muted)
		b.text:SetTextColor(col[1], col[2], col[3])
		b:SetScript("OnClick", function() D().sel = ln; PR.Refresh() end)
		b:Show()
		x = x + w + 6
	end
	for i = #order + 1, #v.chips do v.chips[i]:Hide() end
	y = y + 38
	-- até onde
	v.toLbl:ClearAllPoints()
	v.toLbl:SetPoint("TOPLEFT", 0, -(y + 6))
	for i, val in ipairs({ 75, 150, 225, 300 }) do
		local b = v.tos[i]
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 40 + (i - 1) * 58, -y)
		local sel = PR.Target(line) == val
		UI.Paint(b.edge, sel and C.gold or C.line)
		if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local col = sel and C.gold or C.muted
		b.text:SetTextColor(col[1], col[2], col[3])
		b:SetScript("OnClick", function() PR.SetTarget(line, val) end)
	end
	if v.winBtn then
		v.winBtn:ClearAllPoints()
		v.winBtn:SetPoint("TOPRIGHT", body, "TOPLEFT", W, -y)
		v.winBtn:SetScript("OnClick", function() PR.OpenRoute(line) end)
	end
	y = y + 36
	-- resumo
	local plan, skill, m = PR.PlanFor(line)
	local to = PR.Target(line)
	local money
	if skill >= to then
		v.sum:SetText(string.format(L.PROF_DONE_TO, PR.Name(line), to))
	else
		-- custo de verdade (negativo = lucro vendendo as peças) e, embaixo, de onde ele vem
		local t = plan.total or 0
		v.sum:SetText(string.format(t < 0 and L.PROF_SUM_PROFIT or L.PROF_SUM, skill, to, Money(math.abs(t)), #plan.steps))
		-- a conta à vista: comprar + o que já tem + receitas - venda das peças = custo
		local parts = { string.format(L.PROF_M_BUY, Money(plan.buy or 0)) }
		if (plan.have or 0) >= 1 then parts[#parts + 1] = string.format(L.PROF_M_HAVE, Money(plan.have)) end
		if (plan.learnCost or 0) >= 1 then parts[#parts + 1] = string.format(L.PROF_M_LEARN, Money(plan.learnCost)) end
		money = table.concat(parts, "  +  ")
		if (plan.back or 0) >= 1 then money = money .. "  -  " .. string.format(L.PROF_M_BACK, Money(plan.back)) end
	end
	v.sum:ClearAllPoints()
	v.sum:SetPoint("TOPLEFT", 0, -y)
	y = y + 22
	if money then
		v.money:SetText(money)
		v.money:ClearAllPoints()
		v.money:SetPoint("TOPLEFT", 0, -y)
		v.money:SetWidth(W)
		v.money:Show()
		y = y + (v.money:GetStringHeight() or 12) + 4
	else
		v.money:Hide()
	end
	local AH = NS.Leilao
	local last = AH and AH.LastScan and AH.LastScan()
	local priceTxt = last and string.format(L.PROF_PRICES_AH, AH.Ago and AH.Ago(last) or "?") or L.PROF_PRICES_NONE
	if not m then priceTxt = L.PROF_NOT_MINE .. "  ·  " .. priceTxt end
	v.sub:SetText(priceTxt)
	v.sub:ClearAllPoints()
	v.sub:SetPoint("TOPLEFT", 0, -y)
	y = y + 24
	-- aviso: instrutor ainda não visto (níveis estimados)
	local td = TrainerData(line)
	local anyEst = false
	for _, st in ipairs(plan.steps) do if st.est then anyEst = true end end
	if anyEst then
		v.warn:Show()
		v.warn:ClearAllPoints()
		v.warn:SetPoint("TOPLEFT", 0, -y)
		v.warn.text:SetText(string.format(td and L.PROF_TRAINER_MORE or L.PROF_TRAINER_FIRST, PR.Name(line)))
		v.warn.go:SetScript("OnClick", function() PR.GoTrainer(line) end)
		y = y + 52
	else
		v.warn:Hide()
	end
	-- passos (com os degraus a treinar no meio)
	local rows = {}
	local gates = PR.RankGates(skill, to, m and m.max or 0, line)
	if not m then rows[#rows + 1] = { learnProf = true } end
	local gi = 1
	local cur = PR.Current(plan, skill)
	for _, st in ipairs(plan.steps) do
		-- (o degrau vem antes do primeiro passo que passa do teto)
		while gates[gi] and st.b > gates[gi].cap do
			rows[#rows + 1] = { gate = gates[gi] }
			gi = gi + 1
		end
		rows[#rows + 1] = { step = st, cur = st == cur, done = st.b <= skill }
	end
	if plan.gap then rows[#rows + 1] = { gap = plan.gap } end
	v.open = v.open or {}
	local ri = 0
	for _, row in ipairs(rows) do
		ri = ri + 1
		local r = v.rows[ri]
		if not r then r = NewRow(body); v.rows[ri] = r end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetWidth(W)
		r:Show()
		r.bg:SetColorTexture(1, 1, 1, 0)
		r.icon:SetDesaturated(false)
		r.range:SetText(""); r.count:SetText(""); r.cost:SetText("")
		r:SetScript("OnClick", nil)
		r:SetScript("OnEnter", nil); r:SetScript("OnLeave", nil)
		local det = v.dets[ri]
		if det then det:Hide() end
		if row.learnProf then
			r.mark:SetText("!")
			r.mark:SetTextColor(C.warn[1], C.warn[2], C.warn[3])
			r.icon:SetTexture(ICONS[line])
			r.name:SetText(string.format(L.PROF_LEARN_PROF, PR.Name(line)))
			r.name:SetTextColor(C.warn[1], C.warn[2], C.warn[3])
			r.cost:SetText(L.PROF_GO)
			r:SetScript("OnClick", function() PR.GoTrainer(line) end)
			y = y + ROW_H
		elseif row.gate then
			local g = row.gate
			r.mark:SetText("^")
			r.mark:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			r.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_11")
			r.name:SetText(string.format(L.PROF_GATE, L[g.key], g.cap))
			r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			r.range:SetText(string.format(g.est and L.PROF_GATE_REQ_EST or L.PROF_GATE_REQ, g.need, g.lvl))
			r.cost:SetText(L.PROF_GO)
			r:SetScript("OnClick", function() PR.GoTrainer(line, nil, g.cap) end)
			Tip(r, function(tt)
				tt:AddLine(string.format(L.PROF_GATE, L[g.key], g.cap), 1, 0.82, 0)
				local gids = PR.TrainerIds(line, nil, g.cap)
				local gs = gids and PR.TrainerSpot(gids)
				if gs then tt:AddLine(string.format(L.PROF_GATE_WHO, gs.name, ZName(gs.map)), 0.45, 0.85, 0.45, true) end
				tt:AddLine(string.format(L.PROF_GATE_TT, g.need, g.lvl), 1, 1, 1, true)
				if g.est then tt:AddLine(L.PROF_GATE_EST_TT, 1, 0.62, 0.2, true) end
			end)
			y = y + ROW_H
		elseif row.gap then
			r.mark:SetText("?")
			r.mark:SetTextColor(C.enemy[1], C.enemy[2], C.enemy[3])
			r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
			r.name:SetText(string.format(L.PROF_GAP, row.gap))
			r.name:SetTextColor(C.enemy[1], C.enemy[2], C.enemy[3])
			y = y + ROW_H
		else
			local st = row.step
			local rr = st.r
			r.mark:SetText(row.done and "ok" or (row.cur and ">" or ""))
			local mc = row.done and C.on or C.gold
			r.mark:SetTextColor(mc[1], mc[2], mc[3])
			r.icon:SetTexture(PR.RecipeIcon(rr))
			r.icon:SetDesaturated(row.done)
			r.name:SetText(PR.RecipeName(rr))
			local col = PR.COLORS[PR.Color(rr, st.a)]
			if row.done then col = C.muted end
			r.name:SetTextColor(col[1], col[2], col[3])
			r.range:SetText(st.a .. " > " .. st.b)
			r.count:SetText(string.format(L.PROF_TIMES, st.n))
			local sc = st.cost + (st.lcost or 0)
			r.cost:SetText(st.own and ("|cff6fd36a" .. L.PROF_SHOP_OK .. "|r")
				or sc < 0 and ("|cff6fd36a+|r" .. Money(-sc)) or Money(sc))
			if row.cur then r.bg:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10) end
			local key = rr.s
			local isOpen = v.open[key]
			if isOpen == nil then isOpen = row.cur end
			r:SetScript("OnClick", function()
				v.open[key] = not isOpen
				PR.Refresh()
			end)
			Tip(r, function(tt)
				tt:AddLine(PR.RecipeName(rr), 1, 0.82, 0)
				tt:AddLine(string.format(L.PROF_TT_RANGE, rr.y, math.floor((rr.y + rr.g) / 2), rr.g), 1, 1, 1, true)
				if st.own then tt:AddLine(L.PROF_OWN_TT, 0.44, 0.83, 0.42, true) end
				tt:AddLine(L.PROF_TT_CLICK, 0.6, 0.8, 1, true)
			end)
			y = y + ROW_H
			if isOpen then
				if not det then det = DetailBox(body); v.dets[ri] = det end
				det:ClearAllPoints()
				det:SetPoint("TOPLEFT", 0, -y)
				det:SetWidth(W)
				det:Show()
				local dy, li = 6, 0
				for _, l in ipairs(det.lines) do l:Hide() end
				for _, b in ipairs(det.buttons) do b:Hide() end
				-- materiais
				for _, rg in ipairs(rr.reag) do
					li = li + 1
					local l = DLine(det, li)
					l:ClearAllPoints()
					l:SetPoint("TOPLEFT", 44, -dy)
					l:SetPoint("RIGHT", det, "RIGHT", -12, 0)
					local need = rg[2] * st.n
					local have = Count(rg[1])
					l.icon:SetTexture(PR.ItemIcon(rg[1]))
					local ok = have >= need
					l.text:SetText(string.format("%s  |cff%s%d/%d|r", PR.ItemName(rg[1]), ok and "6fd36a" or "ff7a5a", have, need))
					local p, how, via = UnitPrice(rg[1])
					local src = L["PROF_SRC_" .. how] or ""
					if how == "make" and via then src = string.format(L.PROF_SRC_make, PR.RecipeName(via)) end
					l.right:SetText(src .. "  " .. Money(p * math.max(0, need - have)))
					local id = rg[1]
					l:SetScript("OnClick", function() PR.WhereGo(id) end)
					Tip(l, function(tt)
						tt:AddLine(PR.ItemName(id), 1, 0.82, 0)
						PR.WhereTip(tt, id)
						tt:AddLine(" ")
						tt:AddLine(L.PROF_W_CLICK, 0.6, 0.6, 0.6, true)
					end)
					l:Show()
					dy = dy + 18
				end
				-- onde aprender
				li = li + 1
				local l = DLine(det, li)
				l:ClearAllPoints()
				l:SetPoint("TOPLEFT", 44, -(dy + 4))
				l:SetPoint("RIGHT", det, "RIGHT", -12, 0)
				local txt, kind = LearnText(st)
				l.icon:SetTexture(kind == "item" and PR.ItemIcon(st.item) or "Interface\\Icons\\INV_Misc_Book_09")
				l.text:SetText(txt)
				l.right:SetText("")
				l:SetScript("OnClick", nil)
				l:Show()
				dy = dy + 24
				local tools = ToolsText(rr)
				if tools then
					li = li + 1
					local tl = DLine(det, li)
					tl:ClearAllPoints()
					tl:SetPoint("TOPLEFT", 44, -dy)
					tl:SetPoint("RIGHT", det, "RIGHT", -12, 0)
					tl.icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
					tl.text:SetText(tools)
					tl.right:SetText("")
					tl:SetScript("OnClick", nil)
					tl:Show()
					dy = dy + 20
				end
				-- botões
				local bx = 44
				if kind == "trainer" then
					local b = DButton(det, 1, 150, L.PROF_GO_TRAINER)
					b:ClearAllPoints(); b:SetPoint("TOPLEFT", bx, -(dy + 4))
					local sr = st.r
					b:SetScript("OnClick", function() PR.GoTrainer(line, sr) end)
					bx = bx + 156
				elseif kind == "item" and PR.VendorSells(st.item) and Count(st.item) == 0 then
					local b = DButton(det, 1, 150, L.PROF_GO_VENDOR)
					b:ClearAllPoints(); b:SetPoint("TOPLEFT", bx, -(dy + 4))
					local it = st.item
					b:SetScript("OnClick", function() PR.GoVendor(it) end)
					bx = bx + 156
				end
				local xb = DButton(det, 2, 150, L.PROF_EXCLUDE)
				xb:ClearAllPoints(); xb:SetPoint("TOPLEFT", bx, -(dy + 4))
				xb:SetScript("OnClick", function()
					ExcludeSet(line)[rr.s] = true
					PR.Invalidate()
					PR.Refresh()
				end)
				Tip(xb, function(tt)
					tt:AddLine(L.PROF_EXCLUDE, 1, 0.82, 0)
					tt:AddLine(L.PROF_EXCLUDE_TT, 1, 1, 1, true)
				end)
				dy = dy + 32
				det:SetHeight(dy)
				y = y + dy + 2
			end
		end
	end
	for i = ri + 1, #v.rows do v.rows[i]:Hide() end
	for i = ri + 1, #v.dets do v.dets[i]:Hide() end
	-- receitas que você tirou: dá para devolver
	local ex = ExcludeSet(line)
	local nex = 0
	for _ in pairs(ex) do nex = nex + 1 end
	if nex > 0 then
		v.unex:Show()
		v.unex:ClearAllPoints()
		v.unex:SetPoint("TOPLEFT", 0, -(y + 6))
		v.unex.text:SetText(string.format(L.PROF_UNEXCLUDE, nex))
		v.unex:SetScript("OnClick", function() wipe(ExcludeSet(line)); PR.Invalidate(); PR.Refresh() end)
		y = y + 32
	else
		v.unex:Hide()
	end
	-- lista de compras
	y = y + 10
	v.shopTitle:ClearAllPoints()
	v.shopTitle:SetPoint("TOPLEFT", 0, -y)
	local total = 0
	for _, s in ipairs(plan.shop or {}) do total = total + s.buy * s.price end
	v.shopTitle:SetText(string.format(L.PROF_SHOP, to, Money(total)))
	y = y + 22
	local si = 0
	for _, s in ipairs(plan.shop or {}) do
		si = si + 1
		local l = v.shop[si]
		if not l then
			l = CreateFrame("Button", nil, body)
			l:SetHeight(20)
			l.icon = l:CreateTexture(nil, "ARTWORK")
			l.icon:SetSize(16, 16)
			l.icon:SetPoint("LEFT", 6, 0)
			l.text = UI.Label(l, "", "GameFontHighlightSmall", C.text)
			l.text:SetPoint("LEFT", l.icon, "RIGHT", 6, 0)
			l.right = UI.Label(l, "", "GameFontHighlightSmall", C.muted)
			l.right:SetPoint("RIGHT", -8, 0)
			local hl = l:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 1, 1, 0.05)
			v.shop[si] = l
		end
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", 0, -y)
		l:SetWidth(W)
		l.icon:SetTexture(PR.ItemIcon(s.id))
		local done = s.buy <= 0
		l.text:SetText(string.format("%s  |cff%s%d/%d|r", PR.ItemName(s.id), done and "6fd36a" or "ff7a5a", s.have, s.need))
		l.right:SetText(done and L.PROF_SHOP_OK or ((L["PROF_SRC_" .. s.how] or "") .. "  " .. Money(s.buy * s.price)))
		local id = s.id
		l:SetScript("OnClick", function()
			if NS.Leilao and NS.Leilao.Search then NS.Leilao.Search(PR.ItemName(id)) end
		end)
		Tip(l, function(tt)
			tt:AddLine(PR.ItemName(id), 1, 0.82, 0)
			tt:AddLine(L.PROF_SHOP_TT, 1, 1, 1, true)
		end)
		l:Show()
		y = y + 20
	end
	for i = si + 1, #v.shop do v.shop[i]:Hide() end
	-- opções
	y = y + 16
	if v.optMini then
		v.optMini:ClearAllPoints(); v.optMini:SetPoint("TOPLEFT", 0, -y)
		v.optHelp:ClearAllPoints(); v.optHelp:SetPoint("TOPLEFT", 330, -y)
		y = y + 30
	end
	v.endMark:ClearAllPoints()
	v.endMark:SetPoint("TOPLEFT", 0, -(y + 10))
	v.height = y + 10
	if v.after then v.after(v) end
end
function PR.Layout() return LayoutView(page) end
PR.LayoutView = LayoutView

function PR.Refresh()
	if page.body and page.body:IsVisible() then pcall(PR.Layout) end
	if PR.LayoutRoute then pcall(PR.LayoutRoute) end
	if PR.UpdateMini then pcall(PR.UpdateMini) end
end

-- monta os pedaços da rota num corpo (menu ou janela própria)
local function BuildView(v, body)
	v.body = body
	v.chips, v.tos, v.rows, v.dets, v.shop, v.open = {}, {}, {}, {}, {}, {}
	v.toLbl = UI.Label(body, L.PROF_TO, "GameFontNormalSmall", C.muted)
	for i, val in ipairs({ 75, 150, 225, 300 }) do
		v.tos[i] = UI.Button(body, 52, 26, tostring(val), "flat")
	end
	v.sum = UI.Label(body, "", "GameFontNormal", C.gold)
	-- comprar · já tem · aprender · volta no comerciante (quebra linha se a janela for estreita)
	v.money = UI.Label(body, "", "GameFontHighlightSmall", C.text)
	v.money:SetJustifyH("LEFT")
	v.sub = UI.Label(body, "", "GameFontHighlightSmall", C.muted)
	-- aviso do instrutor
	local w = CreateFrame("Frame", nil, body)
	w:SetSize(v.W, 44)
	UI.Box(w, C.warn, { 0.12, 0.07, 0.02, 0.9 })
	w.text = UI.Label(w, "", "GameFontHighlightSmall", C.text)
	w.text:SetPoint("LEFT", 10, 0)
	w.text:SetPoint("RIGHT", w, "RIGHT", -170, 0)
	w.text:SetJustifyH("LEFT")
	w.go = UI.Button(w, 150, 22, L.PROF_GO_TRAINER)
	w.go:SetPoint("RIGHT", -10, 0)
	v.warn = w
	w:Hide()
	local ux = UI.Button(body, 260, 22, "")
	v.unex = ux
	ux:Hide()
	v.shopTitle = UI.Label(body, "", "GameFontNormal", C.gold)
	v.endMark = CreateFrame("Frame", nil, body)
	v.endMark:SetSize(1, 1)
	return v
end

page.W = W
NS.AddPage({
	key = "prof", order = 50.4, title = L.PROF_TAB, sub = L.PROF_SUB, group = "items", short = L.PROF_TAB,
	icon = "Interface\\Icons\\Trade_Alchemy", desc = L.PROF_DESC,
	build = function(body, f)
		BuildView(page, body)
		page.optMini = UI.Check(body, L.PROF_MINI_OPT, function() return D().mini ~= false end, function(v)
			D().mini = v and true or false
			PR.Refresh(); NS.Refresh()
		end)
		page.optHelp = UI.Check(body, L.PROF_HELP_OPT, function() return D().helpers ~= false end, function(v)
			D().helpers = v and true or false
			if not v and helper then helper:Hide() end
			NS.Refresh()
		end)
		-- a mesma rota numa janela à parte (para deixar aberta ao lado)
		page.winBtn = UI.Button(body, 150, 26, L.PROF_WIN_OPEN)
		Tip(page.winBtn, function(tt)
			tt:AddLine(L.PROF_WIN_OPEN, 1, 0.82, 0)
			tt:AddLine(L.PROF_WIN_OPEN_TT, 1, 1, 1, true)
		end)
		body:HookScript("OnShow", function() PR.Refresh() end)
		f:HookScript("OnShow", function() PR.Refresh() end)
		PR.Layout()
	end,
})

------------------------------------------------------------------------
-- Janela da rota: a mesma rota, numa janela que fica aberta ao lado
-- (arrasta pelo topo; Esc fecha; a engrenagem abre a aba no menu)
------------------------------------------------------------------------
local route = { W = 600 }
local ROUTE_W, ROUTE_H = 640, 540

local function RouteWindow()
	if route.win then return route.win end
	local win = CreateFrame("Frame", "EngenhocaProfRoute", UIParent)
	win:SetSize(ROUTE_W, ROUTE_H)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	UI.Box(win, C.line, { 0.035, 0.03, 0.025, 0.96 })
	win:Hide()
	if UISpecialFrames then tinsert(UISpecialFrames, "EngenhocaProfRoute") end
	-- topo: arrasta; ícone · título · engrenagem · fechar
	local head = CreateFrame("Frame", nil, win)
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(30)
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	head:SetScript("OnDragStart", function() win:StartMoving() end)
	head:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		if win.SetUserPlaced then pcall(win.SetUserPlaced, win, false) end
		local x, y = win:GetCenter()
		local ux, uy = UIParent:GetCenter()
		if x and ux then D().routePos = { x = math.floor(x - ux + 0.5), y = math.floor(y - uy + 0.5) } end
	end)
	local band = head:CreateTexture(nil, "ARTWORK")
	band:SetAllPoints()
	band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
	win.icon = head:CreateTexture(nil, "OVERLAY")
	win.icon:SetSize(20, 20)
	win.icon:SetPoint("LEFT", 8, 0)
	win.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	win.title = UI.Label(head, "", "GameFontNormal", C.gold)
	win.title:SetPoint("LEFT", win.icon, "RIGHT", 8, 0)
	local close = UI.CloseButton(head, 16)
	close:SetPoint("RIGHT", -8, 0)
	close:SetScript("OnClick", function() win:Hide() end)
	local gear = CreateFrame("Button", nil, head)
	gear:SetSize(18, 18)
	gear:SetPoint("RIGHT", close, "LEFT", -8, 0)
	gear.tex = gear:CreateTexture(nil, "ARTWORK")
	gear.tex:SetAllPoints()
	gear.tex:SetTexture("Interface\\Buttons\\UI-OptionsButton")
	gear:SetScript("OnClick", function()
		win:Hide()
		NS.ToggleMenu("prof")
	end)
	Tip(gear, function(tt)
		tt:AddLine(L.PROF_WIN_GEAR, 1, 0.82, 0)
		tt:AddLine(L.PROF_WIN_GEAR_TT, 1, 1, 1, true)
	end)
	-- corpo com rolagem (roda do mouse + barrinha)
	local sf = CreateFrame("ScrollFrame", nil, win)
	sf:SetPoint("TOPLEFT", 16, -42)
	sf:SetPoint("BOTTOMRIGHT", -24, 12)
	local body = CreateFrame("Frame", nil, sf)
	body:SetSize(route.W, 100)
	sf:SetScrollChild(body)
	win.sf, win.body = sf, body
	local sb = CreateFrame("Frame", nil, win)
	sb:SetPoint("TOPRIGHT", -8, -42)
	sb:SetPoint("BOTTOMRIGHT", -8, 12)
	sb:SetWidth(6)
	sb.bg = sb:CreateTexture(nil, "BACKGROUND")
	sb.bg:SetAllPoints()
	sb.bg:SetColorTexture(1, 1, 1, 0.06)
	sb.thumb = sb:CreateTexture(nil, "ARTWORK")
	sb.thumb:SetWidth(6)
	sb.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.7)
	win.sb = sb
	local function SetScroll(off)
		local view = sf:GetHeight() or 0
		local maxOff = math.max(0, (route.height or 0) - view)
		off = math.max(0, math.min(off or 0, maxOff))
		route.off = off
		sf:SetVerticalScroll(off)
		sb:SetShown(maxOff > 0)
		if maxOff > 0 then
			local track = sb:GetHeight() or view
			local th = math.max(24, math.floor(track * view / (route.height or 1)))
			local ty = math.floor((track - th) * off / maxOff + 0.5)
			sb.thumb:SetHeight(th)
			sb.thumb:ClearAllPoints()
			sb.thumb:SetPoint("TOP", sb, "TOP", 0, -ty)
			sb.th, sb.ty, sb.maxOff = th, ty, maxOff
		end
	end
	route.SetScroll = SetScroll
	-- a barrinha também se arrasta (e um clique fora do puxador leva até ali);
	-- a área de pegar é mais larga que o traço fino
	sb:EnableMouse(true)
	if sb.SetHitRectInsets then sb:SetHitRectInsets(-6, -6, 0, 0) end
	local function CursorRel()
		local _, cy = GetCursorPosition()
		return (sb:GetTop() or 0) - cy / (sb:GetEffectiveScale() or 1)
	end
	local function DragTo(rel)
		local track, th = sb:GetHeight() or 1, sb.th or 24
		local room = math.max(1, track - th)
		SetScroll((rel - (sb.grab or 0)) / room * (sb.maxOff or 0))
	end
	sb:SetScript("OnMouseDown", function(self, btn)
		if btn ~= "LeftButton" or not self.maxOff then return end
		local rel = CursorRel()
		local ty, th = self.ty or 0, self.th or 24
		-- no puxador: segura onde pegou; fora dele: o puxador centra no clique
		self.grab = (rel >= ty and rel <= ty + th) and (rel - ty) or th / 2
		DragTo(rel)
		self:SetScript("OnUpdate", function() DragTo(CursorRel()) end)
	end)
	sb:SetScript("OnMouseUp", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	sb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
	sb:SetScript("OnEnter", function() sb.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1) end)
	sb:SetScript("OnLeave", function() sb.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.7) end)
	sb:EnableMouseWheel(true)
	sb:SetScript("OnMouseWheel", function(_, d) SetScroll((route.off or 0) - d * 60) end)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(_, d) SetScroll((route.off or 0) - d * 60) end)
	BuildView(route, body)
	route.after = function(v)
		body:SetHeight(math.max(1, v.height or 1))
		SetScroll(route.off or 0)
	end
	win:SetScript("OnShow", function() PR.Refresh() end)
	-- fechou a janela: o guia pequeno volta
	win:SetScript("OnHide", function() if PR.UpdateMini then pcall(PR.UpdateMini) end end)
	route.win = win
	return win
end

local function PlaceRoute(win)
	win:ClearAllPoints()
	-- com a janela da profissão aberta: sempre colada nela, depois das abinhas
	-- (no lugar do guia pequeno), e acompanha se ela mudar de lugar
	local pf
	for _, n in ipairs({ "ProfessionsFrame", "TradeSkillFrame", "CraftFrame" }) do
		local f = rawget(_G, n)
		if f and f:IsShown() then pf = f break end
	end
	local side = pf and PR.SideTabsWidth and PR.SideTabsWidth(pf) or 56
	if pf and pf:GetRight() and pf:GetRight() + side + ROUTE_W + 8 < (UIParent:GetRight() or 0) then
		win:SetPoint("TOPLEFT", pf, "TOPRIGHT", side + 8, 0)
		return
	end
	-- sem ela (aberta pelo menu): onde você deixou da última vez, ou no meio
	local pos = D().routePos
	if type(pos) == "table" and pos.x then
		win:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
	else
		win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	end
end

-- abre a janela da rota já na profissão pedida (a da janela aberta)
function PR.OpenRoute(line)
	if line then D().sel = line end
	local win = RouteWindow()
	if not win:IsShown() then
		PlaceRoute(win)
		route.off = 0
	end
	win:Show()
	PR.Refresh()
	return win
end

function PR.LayoutRoute()
	local win = route.win
	if not (win and win:IsShown()) then return end
	local line = PR.Selected()
	win.icon:SetTexture(ICONS[line])
	win.title:SetText(string.format(L.PROF_WIN_TITLE, PR.Name(line)))
	LayoutView(route)
end

------------------------------------------------------------------------
-- Procurar no leilão (vai para a aba Comprar se precisar)
------------------------------------------------------------------------
function PR.SearchAH(name)
	local M = NS.Upgrades
	if M and M.SearchAH then return M.SearchAH(name) end
	local AH = NS.Leilao
	return AH and AH.Search and AH.Search(name) or false
end

------------------------------------------------------------------------
-- O que as suas profissões ainda vão usar (bolsa, dica do item, Patrimônio):
-- [item] = { need = quantos a rota usa, lines = { profissões }, recipe = é pergaminho }
------------------------------------------------------------------------
local needsCache
function PR.Needs()
	if needsCache then return needsCache end
	needsCache = {}
	if not NS.db then return needsCache end
	local mine = PR.Mine()
	local function Mark(id, n, line, recipe)
		local e = needsCache[id]
		if not e then e = { need = 0, lines = {} }; needsCache[id] = e end
		e.need = e.need + (n or 0)
		if e.lines[#e.lines] ~= line then e.lines[#e.lines + 1] = line end
		if recipe then e.recipe = true end
	end
	for _, line in ipairs(PR.LINES) do
		if mine[line] then
			local ok, plan = pcall(PR.PlanFor, line)
			if ok and type(plan) == "table" then
				for _, s in ipairs(plan.shop or {}) do Mark(s.id, s.need, line) end
				for _, st in ipairs(plan.steps or {}) do
					-- (o que a própria profissão faz no caminho, tipo tecido: também guarda)
					for _, rg in ipairs(st.r.reag) do
						if not needsCache[rg[1]] then Mark(rg[1], rg[2] * st.n, line) end
					end
					if st.how == "item" and st.item then Mark(st.item, 1, line, true) end
				end
			end
		end
	end
	-- um passo antes: o que VIRA um material da rota numa receita que você sabe
	-- (5 Couro Médio = 1 Couro Pesado): também é da rota, não é para vender
	local direct = {}
	for id, e in pairs(needsCache) do direct[id] = e end
	for _, line in ipairs(PR.LINES) do if mine[line] then Recipes(line) end end
	for id, e in pairs(direct) do
		for _, r in ipairs(makers[id] or {}) do
			if mine[r.line] and #r.reag > 0 and Known(r.s) then
				local times = math.ceil((e.need or 0) / math.max(1, r.n or 1))
				for _, rg in ipairs(r.reag) do
					if not needsCache[rg[1]] then
						Mark(rg[1], rg[2] * times, r.line)
						needsCache[rg[1]].via = id
					end
				end
				break
			end
		end
	end
	return needsCache
end
-- o que comprar de vendedor para as suas profissões (e você ainda não tem), por
-- profissão: { [linha] = { { id, why = "route"|"tool"|"recipe", spell } } }
--   rota: material que a rota compra de vendedor e falta
--   ferramenta / receita: o que uma receita que você sabe pede e vem de vendedor
--   (ex.: Fogueira Básica = Lenha Simples + Pederneira e Isqueiro)
function PR.VendorBuys()
	local out = {}
	if not NS.db then return out end
	local mine = PR.Mine()
	local seen = {}
	local function Sold(id)
		local s = PR.Sources(id)
		return s and type(s.vendors) == "table" and #s.vendors > 0
	end
	local function Add(line, id, why, spell)
		if seen[id] then return end
		seen[id] = true
		out[line] = out[line] or {}
		table.insert(out[line], { id = id, why = why, spell = spell })
	end
	for _, line in ipairs(PR.LINES) do
		if mine[line] then
			for _, r in ipairs(Recipes(line)) do
				local tool
				for _, t in ipairs(r.tools) do if t[1] == "i" then tool = t[2] end end
				-- (só as receitas de "ferramenta", tipo fogueira: senão seria a linha de todas)
				if tool and Known(r.s) then
					if Count(tool) == 0 and Sold(tool) then Add(line, tool, "tool", r.s) end
					for _, rg in ipairs(r.reag) do
						if Count(rg[1]) < rg[2] and Sold(rg[1]) then Add(line, rg[1], "recipe", r.s) end
					end
				end
			end
		end
	end
	-- (da rota, só o que é mesmo de comprar: couro, tecido, minério e erva você
	-- coleta, e o que uma receita sua faz você faz, mesmo que algum vendedor venda)
	local function Gathered(id)
		if TIERS[id] then return true end
		local it = Info(id)
		return it ~= nil and it.class == 7 and (it.sub == 5 or it.sub == 6 or it.sub == 7 or it.sub == 9)
	end
	local function Made(id)
		for _, r in ipairs(makers[id] or {}) do if Known(r.s) then return true end end
		return false
	end
	local okN, needs = pcall(PR.Needs)
	for id, e in pairs(okN and needs or {}) do
		if Count(id) < (e.need or 0) and e.lines and e.lines[1] and not Gathered(id) and not Made(id) and Sold(id) then
			Add(e.lines[1], id, "route")
		end
	end
	return out
end

do
	local inv = PR.Invalidate
	PR.Invalidate = function(...)
		needsCache = nil
		return inv(...)
	end
end

------------------------------------------------------------------------
-- Guia pequeno junto da janela da profissão
------------------------------------------------------------------------
local mini
local MINI_W = 310
local function ProfFrame()
	for _, n in ipairs({ "ProfessionsFrame", "TradeSkillFrame", "CraftFrame" }) do
		local f = rawget(_G, n)
		if f and f:IsShown() then return f end
	end
end

local function Divider(parent)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetHeight(1)
	t:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.9)
	return t
end

-- quanto as abinhas do lado direito da janela da profissão passam da borda
-- (as do jogo são filhas dela; sem achar nenhuma, o tamanho de uma abinha)
function PR.SideTabsWidth(pf)
	local right, top, bottom = pf:GetRight(), pf:GetTop(), pf:GetBottom()
	if not (right and top and bottom) then return 56 end
	local s = pf:GetEffectiveScale() or 1
	local out = 0
	for _, c in ipairs({ pf:GetChildren() }) do
		if c:IsShown() and c.GetRight then
			local cr, ct = c:GetRight(), c:GetTop()
			if cr and ct then
				local k = (c:GetEffectiveScale() or s) / s
				cr, ct = cr * k, ct * k
				-- (só o que encosta do lado de fora, na altura da janela)
				if cr > right + 2 and cr < right + 150 and ct <= top + 4 and ct >= bottom then
					out = math.max(out, cr - right)
				end
			end
		end
	end
	if out == 0 then out = 56 end
	return math.floor(out + 0.5)
end

-- fechou no X: some até você abrir a janela da profissão de novo
local miniClosed = false

-- botãozinho "Para subir agora" / "Tudo" (o mesmo do painel do mapa)
local function MiniChip(key, text, x)
	local b = CreateFrame("Button", nil, mini)
	b:SetSize((MINI_W - 30) / 2, 18)
	b:SetPoint("TOPLEFT", x, -32)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.text = UI.Label(b, text, "GameFontHighlightSmall", C.text)
	b.text:SetPoint("CENTER")
	b.Paint = function()
		local sel = ((NS.db.map and NS.db.map.guideMode) or "now") == key
		if sel then b.bg:SetColorTexture(C.gold[1] * 0.25, C.gold[2] * 0.25, C.gold[3] * 0.25, 1)
		else b.bg:SetColorTexture(1, 1, 1, 0.05) end
		local c = sel and C.gold or C.muted
		b.text:SetTextColor(c[1], c[2], c[3])
	end
	b:SetScript("OnClick", function()
		if NS.db.map then NS.db.map.guideMode = key end
		PR.UpdateMini()
		-- (o painel do mapa usa a mesma escolha)
		local M = NS.Map
		if M and M.GuideFill then pcall(M.GuideFill); pcall(M.GuideDraw) end
	end)
	return b
end

local function BuildMini()
	if mini then return mini end
	mini = CreateFrame("Frame", "EngenhocaProfGuide", UIParent)
	mini:SetSize(MINI_W, 200)
	mini:SetFrameStrata("HIGH")
	UI.Box(mini, C.line, { 0.05, 0.045, 0.04, 0.96 })
	mini:Hide()
	-- cabeçalho: Engenhoca · profissão ..... 175 / 225  x
	mini.title = UI.Label(mini, "", "GameFontNormalSmall", C.gold)
	mini.title:SetPoint("TOPLEFT", 12, -9)
	mini.close = UI.CloseButton(mini, 14)
	mini.close:SetPoint("TOPRIGHT", -6, -6)
	mini.close:SetScript("OnClick", function()
		-- (fecha só nesta profissão: trocou de aba, volta)
		miniClosed = PR.OpenLine(true) or true
		mini:Hide()
		GameTooltip:Hide()
	end)
	mini.close:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L.PROF_MINI_CLOSE, 1, 1, 1)
		GameTooltip:AddLine(L.PROF_MINI_CLOSE_TT, 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end)
	mini.close:HookScript("OnLeave", function() GameTooltip:Hide() end)
	mini.skill = UI.Label(mini, "", "GameFontHighlightSmall", C.muted)
	mini.skill:SetPoint("RIGHT", mini.close, "LEFT", -6, 0)
	mini.skill:SetJustifyH("RIGHT")
	-- coleta: para subir agora / tudo
	mini.chNow = MiniChip("now", L.MAP_G_NOW, 12)
	mini.chAll = MiniChip("all", L.MAP_G_ALL, 12 + (MINI_W - 30) / 2 + 6)
	mini.chNow:Hide(); mini.chAll:Hide()
	mini.note = UI.Label(mini, "", "GameFontHighlightSmall", C.muted)
	mini.note:SetWidth(MINI_W - 24)
	mini.note:SetJustifyH("LEFT")
	mini.mapBtn = UI.Button(mini, MINI_W - 24, 20, L.PROF_MINI_GMAP, "flat")
	-- marca no mapa o que está no guia e abre o continente onde fica o primeiro
	mini.mapBtn:SetScript("OnClick", function()
		local M = NS.Map
		if not (M and M.ShowOnMap) then return end
		local keys, open = {}, nil
		for _, r in ipairs(mini.gRows or {}) do
			-- (no máximo o que cabe no guia: marcar a lista inteira enchia o mapa)
			if #keys >= 8 then break end
			if r.kind == "item" then
				keys[#keys + 1] = "i:" .. r.id
				if not open and M.BestZone then
					local ok, z, cont = pcall(M.BestZone, r.id)
					if ok then open = cont or z end
				end
			elseif r.map then
				keys[#keys + 1] = "z:" .. r.map
				if not open then open = M.ContinentOf and M.ContinentOf(r.map) or r.map end
			end
		end
		M.ShowOnMap(keys, open)
	end)
	Tip(mini.mapBtn, function(tt)
		tt:AddLine(L.PROF_MINI_GMAP, 1, 0.82, 0)
		tt:AddLine(L.PROF_MINI_GMAP_TT, 1, 1, 1, true)
	end)
	mini.mapBtn:Hide()
	mini.div1 = Divider(mini)
	mini.div1:SetPoint("TOPLEFT", 8, -26)
	mini.div1:SetPoint("TOPRIGHT", -8, -26)
	-- a receita de agora
	mini.icon = mini:CreateTexture(nil, "ARTWORK")
	mini.icon:SetSize(32, 32)
	mini.icon:SetPoint("TOPLEFT", 12, -34)
	mini.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	mini.name = UI.Label(mini, "", "GameFontNormal", C.text)
	mini.name:SetPoint("TOPLEFT", mini.icon, "TOPRIGHT", 10, -1)
	mini.name:SetPoint("RIGHT", mini, "RIGHT", -12, 0)
	mini.name:SetWordWrap(false)
	mini.left = UI.Label(mini, "", "GameFontHighlightSmall", C.muted)
	mini.left:SetPoint("BOTTOMLEFT", mini.icon, "BOTTOMRIGHT", 10, 1)
	-- quanto do passo já foi (barrinha)
	mini.barBg = mini:CreateTexture(nil, "ARTWORK")
	mini.barBg:SetHeight(4)
	mini.barBg:SetPoint("TOPLEFT", 12, -72)
	mini.barBg:SetPoint("TOPRIGHT", -12, -72)
	mini.barBg:SetColorTexture(1, 1, 1, 0.08)
	mini.bar = mini:CreateTexture(nil, "OVERLAY")
	mini.bar:SetHeight(4)
	mini.bar:SetPoint("TOPLEFT", mini.barBg, "TOPLEFT")
	mini.bar:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.9)
	mini.matsLbl = UI.Label(mini, L.PROF_MINI_MATS, "GameFontNormalSmall", C.muted)
	mini.lines = {}
	mini.learn = UI.Label(mini, "", "GameFontHighlightSmall", C.warn)
	mini.learn:SetWidth(MINI_W - 24)
	mini.learn:SetJustifyH("LEFT")
	mini.go = UI.Button(mini, MINI_W - 24, 22, "", "primary")
	mini.one = UI.Button(mini, (MINI_W - 30) / 2, 22, L.PROF_CRAFT_1, "primary")
	mini.all = UI.Button(mini, (MINI_W - 30) / 2, 22, L.PROF_CRAFT_ALL)
	mini.div2 = Divider(mini)
	mini.next = UI.Label(mini, "", "GameFontHighlightSmall", C.muted)
	mini.next:SetWidth(MINI_W - 24)
	mini.next:SetJustifyH("LEFT")
	mini.next:SetWordWrap(false)
	mini.open = UI.Button(mini, MINI_W - 24, 20, L.PROF_OPEN_GUIDE, "flat")
	mini.open:SetScript("OnClick", function() PR.OpenRoute(PR.OpenLine()) end)
	return mini
end

local function Craft(recipe, n)
	local T = C_TradeSkillUI
	if not (T and T.CraftRecipe) or n < 1 then return end
	pcall(T.CraftRecipe, recipe, n)
end

-- quantas vezes dá para fazer com o que está nas bolsas
local function CanMake(r)
	local n = math.huge
	for _, rg in ipairs(r.reag) do
		local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
		local have = 0
		if fn then local ok, c = pcall(fn, rg[1]); have = ok and tonumber(c) or 0 end
		n = math.min(n, math.floor(have / rg[2]))
	end
	return n == math.huge and 0 or n
end

local function MiniLine(i)
	local l = mini.lines[i]
	if l then return l end
	l = CreateFrame("Button", nil, mini)
	l:SetSize(MINI_W - 24, 30)
	l.icon = l:CreateTexture(nil, "ARTWORK")
	l.icon:SetSize(24, 24)
	l.icon:SetPoint("LEFT", 0, 0)
	l.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	-- setinha à direita: a seta da Engenhoca leva até lá (o clique na linha só mostra no mapa)
	l.go = CreateFrame("Button", nil, l)
	l.go:SetSize(18, 18)
	l.go:SetPoint("RIGHT", -1, 0)
	l.go.tex = l.go:CreateTexture(nil, "ARTWORK")
	l.go.tex:SetAllPoints()
	l.go.tex:SetTexture("Interface\\AddOns\\Engenhoca\\Media\\NavArrow")
	l.go.tex:SetRotation(-math.pi / 2)
	l.go.tex:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	local ghl = l.go:CreateTexture(nil, "HIGHLIGHT")
	ghl:SetAllPoints()
	ghl:SetColorTexture(1, 1, 1, 0.15)
	l.go:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L.PROF_MINI_GO, 1, 1, 1)
		GameTooltip:AddLine(L.PROF_MINI_GO_TT, 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end)
	l.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
	l.count = UI.Label(l, "", "GameFontHighlight", C.text)
	l.count:SetPoint("TOPRIGHT", -24, -2)
	l.count:SetJustifyH("RIGHT")
	l.text = UI.Label(l, "", "GameFontHighlightSmall", C.text)
	l.text:SetPoint("TOPLEFT", l.icon, "TOPRIGHT", 7, -1)
	l.text:SetPoint("RIGHT", l.count, "LEFT", -6, 0)
	l.text:SetWordWrap(false)
	-- quanto custa o que falta (embaixo da contagem): "leilão 42s"; vazio se já tem
	l.cost = UI.Label(l, "", "GameFontDisableSmall", C.muted)
	l.cost:SetPoint("BOTTOMRIGHT", -24, 1)
	l.cost:SetJustifyH("RIGHT")
	-- de onde vem (comerciante, esfolar..., drop raro, leilão)
	l.src = UI.Label(l, "", "GameFontDisableSmall", C.muted)
	l.src:SetPoint("BOTTOMLEFT", l.icon, "BOTTOMRIGHT", 7, 0)
	l.src:SetPoint("RIGHT", l.cost, "LEFT", -6, 0)
	l.src:SetWordWrap(false)
	local hl = l:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	mini.lines[i] = l
	return l
end

-- a aba geral da janela de profissões (a lista de todas): sem guia
local function OnBook(pf)
	local bp = type(pf) == "table" and rawget(pf, "BookPage")
	return type(bp) == "table" and bp.IsShown and bp:IsShown() or false
end
-- trocar de aba não avisa nada: olha a página geral abrir e fechar
local bookHooked
local function HookBook(pf)
	if bookHooked or type(pf) ~= "table" then return end
	local bp = rawget(pf, "BookPage")
	if type(bp) ~= "table" or not bp.HookScript then return end
	bookHooked = true
	bp:HookScript("OnShow", function() pcall(PR.UpdateMini) end)
	bp:HookScript("OnHide", function() pcall(PR.UpdateMini) end)
	pf:HookScript("OnHide", function()
		miniClosed = false
		if mini then mini:Hide() end
	end)
end

-- perícia e teto de uma profissão sua
local function SkillOf(line)
	if not (GetProfessions and GetProfessionInfo) then return nil end
	local ok, a, b, c, d, e = pcall(GetProfessions)
	if not ok then return nil end
	for _, i in ipairs({ a or false, b or false, c or false, d or false, e or false }) do
		if i then
			local okI, _, _, rank, maxRank, _, _, sl = pcall(GetProfessionInfo, i)
			if okI and sl == line then return tonumber(rank), tonumber(maxRank) end
		end
	end
end

-- clique na linha: com o leilão aberto procura lá; senão mostra no mapa
local function ShowItem(id)
	local ahf = rawget(_G, "AuctionHouseFrame")
	if ahf and ahf:IsShown() then return PR.SearchAH(PR.ItemName(id)) end
	local M = NS.Map
	if not (M and M.ShowOnMap) then return PR.WhereGo(id) end
	local z, cont = nil, nil
	if M.BestZone then
		local ok, a, b = pcall(M.BestZone, id)
		if ok then z, cont = a, b end
	end
	M.ShowOnMap({ "i:" .. id }, cont or z)
end
-- pesca: a zona (marca os anzóis de lá) / a seta até o meio dela
local function ShowZone(map)
	local M = NS.Map
	if M and M.ShowOnMap then M.ShowOnMap({ "z:" .. map }, map) end
end
local function GoZone(map)
	local T, M = NS.Travel, NS.Map
	if T and T.Go then
		pcall(T.Go, T, { map = map, x = 0.5, y = 0.5, label = M and M.ZoneName and M.ZoneName(map) or tostring(map) })
	end
end
-- uma linha de material (rota de criar e coleta): clique = no mapa, setinha = seta
local function ItemLine(l, id, name)
	l:SetScript("OnClick", function() ShowItem(id) end)
	l.go:SetScript("OnClick", function() PR.WhereGo(id) end)
	l.go:Show()
	Tip(l, function(tt)
		tt:AddLine(name, 1, 0.82, 0)
		PR.WhereTip(tt, id)
		tt:AddLine(" ")
		tt:AddLine(L.PROF_MINI_ROW_CLICK, 0.6, 0.6, 0.6, true)
	end)
end

-- coleta (esfolamento, pesca, mineração): o que pegar para subir e onde
local MINI_GMAX = 8
local function MiniGather(line, kind)
	local M = NS.Map
	local all = NS.db.map and NS.db.map.guideMode == "all"
	local rows = {}
	if M and M.GatherRows then
		local ok, r = pcall(M.GatherRows, kind, all)
		if ok and type(r) == "table" then rows = r end
	end
	mini.title:SetText(string.format(L.PROF_MINI_TITLE, L["MAP_CO_G_" .. kind] or PR.Name(line)))
	mini.title:SetWidth(MINI_W - 100)
	mini.title:SetWordWrap(false)
	local rank, maxRank = SkillOf(line)
	mini.skill:SetText(rank and (maxRank and string.format("%d / %d", rank, maxRank) or tostring(rank)) or "")
	-- (as peças da rota de criar ficam escondidas)
	mini.icon:Hide(); mini.name:Hide(); mini.left:Hide(); mini.barBg:Hide(); mini.bar:Hide(); mini.matsLbl:Hide()
	mini.div2:Hide(); mini.next:SetText(""); mini.next:Hide()
	mini.learn:Hide(); mini.go:Hide(); mini.one:Hide(); mini.all:Hide()
	mini.chNow:Show(); mini.chAll:Show(); mini.chNow.Paint(); mini.chAll.Paint()
	mini.gRows = rows
	local y = 58
	for i, r in ipairs(rows) do
		if i > MINI_GMAX then break end
		local l = MiniLine(i)
		l.icon:SetTexture(r.icon)
		l.text:SetText(r.text or "")
		l.count:SetText(r.right or "")
		l.count:SetTextColor(C.text[1], C.text[2], C.text[3])
		l.src:SetText(r.sub or "")
		l.cost:SetText("")
		local d = r
		if d.kind == "item" then
			ItemLine(l, d.id, d.text)
		else
			l:SetScript("OnClick", function() ShowZone(d.map) end)
			l.go:SetScript("OnClick", function() GoZone(d.map) end)
			l.go:Show()
			Tip(l, function(tt)
				tt:AddLine(d.text, 1, 0.82, 0)
				tt:AddLine(d.sub or "", 1, 1, 1)
				tt:AddLine(" ")
				tt:AddLine(L.PROF_MINI_ZONE_CLICK, 0.6, 0.6, 0.6, true)
			end)
		end
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", 12, -y)
		l:Show()
		y = y + 32
	end
	local note
	if #rows == 0 then note = kind == "fish" and L.MAP_CO_FISH_NONE or L.MAP_CO_G_NONE
	elseif #rows > MINI_GMAX then note = string.format(L.PROF_MINI_GMORE, #rows - MINI_GMAX) end
	if note then
		mini.note:SetText(note)
		mini.note:ClearAllPoints(); mini.note:SetPoint("TOPLEFT", 12, -(y + 2))
		mini.note:Show()
		y = y + (mini.note:GetStringHeight() or 14) + 8
	end
	y = y + 4
	mini.mapBtn:ClearAllPoints(); mini.mapBtn:SetPoint("TOPLEFT", 12, -y); mini.mapBtn:Show()
	y = y + 26
	-- (mineração também tem a rota de criar: fundir)
	if PD.recipes[line] then
		mini.open:ClearAllPoints(); mini.open:SetPoint("TOPLEFT", 12, -y); mini.open:Show()
		y = y + 26
	else
		mini.open:Hide()
	end
	mini:SetHeight(y + 4)
	mini:Show()
end

function PR.UpdateMini()
	if not NS.db then return end
	local pf = ProfFrame()
	HookBook(pf)
	local line = pf and not OnBook(pf) and PR.OpenLine(true)
	if miniClosed and miniClosed ~= true and miniClosed ~= line then miniClosed = false end
	-- (com a janela da rota aberta o guia pequeno sobra: a janela tem tudo)
	if not (pf and line and D().mini ~= false) or miniClosed or (route.win and route.win:IsShown()) then
		if mini then mini:Hide() end
		return
	end
	BuildMini()
	mini:ClearAllPoints()
	-- à direita, depois das abinhas da janela da profissão; com o Mastercraft
	-- ligado (o guia dele fica ali), embaixo
	local mc = false
	if C_AddOns and C_AddOns.IsAddOnLoaded then
		local ok, v = pcall(C_AddOns.IsAddOnLoaded, "Mastercraft")
		mc = ok and v and true or false
	end
	if mc then
		mini:SetPoint("TOPLEFT", pf, "BOTTOMLEFT", 0, -4)
	else
		mini:SetPoint("TOPLEFT", pf, "TOPRIGHT", PR.SideTabsWidth(pf) + 8, 0)
	end
	for _, l in ipairs(mini.lines) do l:Hide() end
	local gk = PR.GatherKind(line)
	if gk then return MiniGather(line, gk) end
	-- (rota de criar: as peças da coleta ficam escondidas)
	mini.chNow:Hide(); mini.chAll:Hide(); mini.note:Hide(); mini.mapBtn:Hide()
	mini.icon:Show(); mini.name:Show(); mini.left:Show(); mini.next:Show(); mini.open:Show()
	local plan, skill = PR.PlanFor(line)
	local st, idx, left = PR.Current(plan, skill)
	mini.title:SetText(string.format(L.PROF_MINI_TITLE, PR.Name(line)))
	mini.title:SetWidth(MINI_W - 100)
	mini.title:SetWordWrap(false)
	mini.skill:SetText(string.format("%d / %d", skill, PR.Target(line)))
	for _, l in ipairs(mini.lines) do l:Hide() end
	mini.go:Hide(); mini.one:Hide(); mini.all:Hide(); mini.learn:Hide()
	if not st then
		mini.icon:SetTexture(ICONS[line])
		mini.name:SetText(skill >= PR.Target(line) and L.PROF_MINI_DONE or L.PROF_MINI_NONE)
		mini.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		mini.left:SetText(plan.gap and string.format(L.PROF_GAP_SHORT, plan.gap) or "")
		mini.barBg:Hide(); mini.bar:Hide(); mini.matsLbl:Hide(); mini.div2:Hide(); mini.next:SetText("")
		mini.open:ClearAllPoints(); mini.open:SetPoint("TOPLEFT", 12, -76)
		mini:SetHeight(106)
		mini:Show()
		return
	end
	local r = st.r
	mini.icon:SetTexture(PR.RecipeIcon(r))
	mini.name:SetText(PR.RecipeName(r))
	local col = PR.COLORS[PR.Color(r, skill)]
	mini.name:SetTextColor(col[1], col[2], col[3])
	mini.left:SetText(string.format(L.PROF_MINI_LEFT, left, st.b))
	-- barrinha do passo
	mini.barBg:Show(); mini.bar:Show()
	local frac = math.max(0, math.min(1, (skill - st.a) / math.max(1, st.b - st.a)))
	mini.bar:SetWidth(math.max(1, (MINI_W - 24) * frac))
	-- materiais (clique: procura no leilão)
	local y = 84
	mini.matsLbl:ClearAllPoints(); mini.matsLbl:SetPoint("TOPLEFT", 12, -y); mini.matsLbl:Show()
	y = y + 16
	-- o que falta comprar para terminar ESTE passo, pelo preço que a rota usa
	-- (o mais barato entre leilão e comerciante)
	local missing = 0
	mini.bankMats = false
	for i, rg in ipairs(r.reag) do
		local l = MiniLine(i)
		-- (have conta o banco; criar só usa o que está na bolsa: o que está no banco
		-- aparece em amarelo, "N no banco", em vez de "você já tem")
		local need, have, bags = rg[2] * left, Count(rg[1]), PR.BagCount(rg[1])
		l.icon:SetTexture(PR.ItemIcon(rg[1]))
		l.text:SetText(PR.ItemName(rg[1]))
		local ok = have >= need
		local inBank = ok and bags < need
		if inBank then mini.bankMats = true end
		local c = inBank and C.gold or (ok and C.on or C.enemy)
		l.count:SetText(string.format("%d/%d", have, need))
		l.count:SetTextColor(c[1], c[2], c[3])
		local name, id = PR.ItemName(rg[1]), rg[1]
		l.src:SetText(inBank and ("|cffffd100" .. string.format(L.PROF_IN_BANK, have - bags) .. "|r")
			or ok and ("|cff6fd36a" .. L.PROF_SHOP_OK .. "|r") or PR.WhereText(id))
		if ok then
			l.cost:SetText("")
		else
			local p, how = UnitPrice(id)
			local cost = p * (need - have)
			missing = missing + cost
			-- (a etiqueta diz de onde vem o PREÇO: o lugar à esquerda pode ser um comerciante
			-- mais caro que o leilão, como o Couro Grosso a 12s em Elwynn)
			-- (comerciante: a palavra já está à esquerda, junto da zona; aqui só o valor)
			local src = (how == "ah" or how == "guess") and (L["PROF_SRC_" .. how] .. " ") or ""
			l.cost:SetText(src .. Money(cost))
		end
		ItemLine(l, id, name)
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", 12, -y)
		l:Show()
		y = y + 32
	end
	mini.matsLbl:SetText(missing >= 1 and string.format(L.PROF_MINI_MATS_COST, Money(missing)) or L.PROF_MINI_MATS)
	y = y + 8
	-- o que fazer agora
	if not Known(r.s) then
		local txt, kind = LearnText(st)
		mini.learn:SetText(txt)
		mini.learn:ClearAllPoints(); mini.learn:SetPoint("TOPLEFT", 12, -y)
		mini.learn:Show()
		y = y + (mini.learn:GetStringHeight() or 14) + 6
		if kind == "trainer" or (kind == "item" and PR.VendorSells(st.item) and Count(st.item) == 0) then
			mini.go.text:SetText(kind == "trainer" and L.PROF_GO_TRAINER or L.PROF_GO_VENDOR)
			local it, sr = st.item, st.r
			mini.go:SetScript("OnClick", function()
				if kind == "trainer" then PR.GoTrainer(line, sr) else PR.GoVendor(it) end
			end)
			mini.go:ClearAllPoints(); mini.go:SetPoint("TOPLEFT", 12, -y)
			mini.go:Show()
			y = y + 28
		end
	else
		local can = CanMake(r)
		local n = math.min(can, left)
		if can > 0 then
			mini.one:ClearAllPoints(); mini.one:SetPoint("TOPLEFT", 12, -y)
			mini.all:ClearAllPoints(); mini.all:SetPoint("LEFT", mini.one, "RIGHT", 6, 0)
			mini.all.text:SetText(string.format(L.PROF_CRAFT_N, n))
			mini.one:SetScript("OnClick", function() Craft(r.s, 1) end)
			mini.all:SetScript("OnClick", function() Craft(r.s, n) end)
			mini.one:Show(); mini.all:SetShown(n > 1)
			y = y + 28
		else
			-- (tudo coberto, mas parte no banco: diz onde está em vez de "faltam")
			mini.learn:SetText((mini.bankMats and missing < 1) and L.PROF_MINI_BANK or L.PROF_MINI_NOMATS)
			mini.learn:ClearAllPoints(); mini.learn:SetPoint("TOPLEFT", 12, -y)
			mini.learn:Show()
			y = y + (mini.learn:GetStringHeight() or 14) + 8
		end
	end
	-- depois
	local nx = plan.steps[(idx or 0) + 1]
	if nx then
		mini.div2:ClearAllPoints()
		mini.div2:SetPoint("TOPLEFT", 8, -y); mini.div2:SetPoint("TOPRIGHT", -8, -y)
		mini.div2:Show()
		y = y + 6
		mini.next:SetText(string.format(L.PROF_MINI_NEXT, PR.RecipeName(nx.r), nx.a, nx.b))
		mini.next:ClearAllPoints(); mini.next:SetPoint("TOPLEFT", 12, -y)
		y = y + 20
	else
		mini.div2:Hide()
		mini.next:SetText("")
	end
	mini.open:ClearAllPoints(); mini.open:SetPoint("TOPLEFT", 12, -y)
	y = y + 30
	mini:SetHeight(y)
	mini:Show()
end

------------------------------------------------------------------------
-- Aba "Profissões" no leilão: a lista de compras de todas as suas
-- profissões (ou de uma), clique procura na aba Comprar
------------------------------------------------------------------------
local ah = { sel = 0, off = 0 }
local AH_ROW = 22
local AH_TOP, AH_BOTTOM = 110, 40
-- para quanto comprar: "step" (o passo de agora) ou "all" (até o nível escolhido)
local function AHScope() return D().ahScope == "step" and "step" or "all" end

-- o que comprar só para terminar o passo de agora (o resto da rota fica de fora):
-- mesmo formato da lista de compras da rota
local function StepShop(plan, skill)
	local st, _, left = PR.Current(plan, skill)
	if not st then return {}, nil end
	local one = {}
	for _, rg in ipairs(st.r.reag) do AddMats(one, rg[1], rg[2] * left) end
	local shop = {}
	for id, q in pairs(one) do
		q = math.ceil(q - 0.001)
		local have = Count(id)
		local p, how = UnitPrice(id)
		shop[#shop + 1] = { id = id, need = q, have = have, buy = math.max(0, q - have), price = p, how = how,
			uses = { { st = st, q = q } } }
	end
	return shop, st
end

-- uma linha por item; e.uses = para quais receitas da rota (e quanto cada uma usa)
-- scope "step" = só o passo de agora de cada profissão; senão até o nível escolhido
function PR.ShopRows(sel, scope)
	local mine = PR.Mine()
	local by, out = {}, {}
	for _, line in ipairs(PR.LINES) do
		if mine[line] and (sel == 0 or sel == line) then
			local plan, skill = PR.PlanFor(line)
			local list, stepOnly = plan.shop or {}, nil
			if scope == "step" then list, stepOnly = StepShop(plan, skill) end
			for _, s in ipairs(list) do
				local e = by[s.id]
				if not e then
					e = { id = s.id, need = 0, have = s.have, price = s.price, how = s.how, lines = {}, uses = {} }
					by[s.id] = e
					out[#out + 1] = e
				end
				e.need = e.need + s.need
				e.lines[#e.lines + 1] = line
				for _, u in ipairs(s.uses or {}) do
					e.uses[#e.uses + 1] = { line = line, r = u.st.r, q = u.q, a = u.st.a, b = u.st.b }
				end
			end
			-- pergaminhos que só o leilão tem (só este passo: só o dele)
			for _, st in ipairs(scope == "step" and { stepOnly } or plan.steps) do
				if st.how == "item" and st.item and Count(st.item) == 0 and not PR.VendorSells(st.item) and not by[st.item] then
					local e = { id = st.item, need = 1, have = 0, price = st.lcost or 0, how = "ah", lines = { line }, recipe = true,
						uses = { { line = line, r = st.r, q = 1, a = st.a, b = st.b, learn = true } } }
					by[st.item] = e
					out[#out + 1] = e
				end
			end
		end
	end
	for _, e in ipairs(out) do
		e.buy = math.max(0, e.need - e.have)
		-- quem usa mais primeiro
		table.sort(e.uses, function(a, b) if a.q ~= b.q then return a.q > b.q end return a.a < b.a end)
	end
	-- o que falta comprar primeiro; dentro disso o do leilão antes do de comerciante
	-- (que não se compra aqui: vai para o fim, com a sua soma no rodapé); o que você já
	-- tem por último
	table.sort(out, function(a, b)
		local ba, bb = a.buy > 0, b.buy > 0
		if ba ~= bb then return ba end
		local va, vb = a.how == "vendor", b.how == "vendor"
		if ba and va ~= vb then return vb end
		local ca, cb = a.buy * a.price, b.buy * b.price
		if ca ~= cb then return ca > cb end
		return a.id < b.id
	end)
	return out
end

-- "Braçadeiras Crepusculares +2"
function PR.UsesText(e)
	local u = e.uses and e.uses[1]
	if not u then return "" end
	local txt = PR.RecipeName(u.r)
	-- receitas diferentes (a mesma em dois passos conta uma vez)
	local seen, n = {}, 0
	for _, x in ipairs(e.uses) do
		if not seen[x.r] then seen[x.r] = true; n = n + 1 end
	end
	if n > 1 then txt = txt .. "  |cff9a8f7a+" .. (n - 1) .. "|r" end
	return txt
end

local function UsesTip(tt, e)
	tt:AddLine(PR.ItemName(e.id), 1, 0.82, 0)
	local multi = #e.lines > 1 or ah.sel == 0
	if e.recipe then
		local u = e.uses[1]
		tt:AddLine(string.format(L.PROF_AH_TEACHES, PR.RecipeName(u.r), u.a, u.b), 0.9, 0.9, 0.9, true)
	elseif #e.uses > 0 then
		tt:AddLine(L.PROF_AH_USES, 1, 0.82, 0)
		for i = 1, math.min(8, #e.uses) do
			local u = e.uses[i]
			local left = "  " .. (multi and (PR.Name(u.line) .. ": ") or "") .. PR.RecipeName(u.r)
			tt:AddDoubleLine(left, string.format(L.PROF_AH_USE_N, math.ceil(u.q - 0.001), u.a, u.b), 1, 1, 1, 0.6, 0.6, 0.6)
		end
		if #e.uses > 8 then tt:AddLine(string.format(L.PROF_AH_USES_MORE, #e.uses - 8), 0.6, 0.6, 0.6) end
	end
	tt:AddLine(" ")
	PR.WhereTip(tt, e.id)
	tt:AddLine(" ")
	tt:AddLine(L.PROF_AH_HINT, 0.6, 0.6, 0.6, true)
end

local function AHChip(parent, i)
	local b = ah.chips[i]
	if b then return b end
	b = UI.Button(parent, 80, 24, "", "flat")
	b.ic = b:CreateTexture(nil, "ARTWORK")
	b.ic:SetSize(16, 16)
	b.ic:SetPoint("LEFT", 6, 0)
	b.text:ClearAllPoints()
	b.text:SetPoint("LEFT", b.ic, "RIGHT", 5, 0)
	ah.chips[i] = b
	return b
end

local function AHRow(p, i)
	local r = ah.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, p)
	r:SetHeight(AH_ROW)
	if i % 2 == 0 then
		local z = r:CreateTexture(nil, "BACKGROUND")
		z:SetAllPoints()
		z:SetColorTexture(1, 1, 1, 0.025)
	end
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.07)
	-- a linha do item que você está comprando agora
	r.cur = r:CreateTexture(nil, "BORDER")
	r.cur:SetAllPoints()
	r.cur:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.12)
	r.cur:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.name:SetPoint("LEFT", 28, 0)
	r.name:SetWidth(178)
	r.name:SetWordWrap(false)
	r.uses = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.uses:SetPoint("LEFT", 216, 0)
	r.uses:SetWidth(186)
	r.uses:SetWordWrap(false)
	r.need = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.need:SetPoint("LEFT", 410, 0)
	r.have = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.have:SetPoint("LEFT", 465, 0)
	r.buy = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.buy:SetPoint("LEFT", 520, 0)
	r.unit = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.unit:SetPoint("LEFT", 590, 0)
	r.total = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.total:SetPoint("RIGHT", -8, 0)
	r.total:SetJustifyH("RIGHT")
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		UsesTip(GameTooltip, self.e)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- comerciante mais barato: a seta leva até ele; o resto procura no leilão
	r:SetScript("OnClick", function(self)
		local e = self.e
		if not e then return end
		if e.how == "vendor" then PR.GoVendor(e.id) return end
		-- (vira o item atual: "Próximo" continua dele em diante)
		ah.cur, ah.shopping = e.id, true
		ah.visited = ah.visited or {}
		ah.visited[e.id] = true
		PR.SearchAH(PR.ItemName(e.id))
		PR.PaintAH()
		PR.PaintBuyBar()
	end)
	ah.rows[i] = r
	return r
end

-- quantas linhas cabem na altura da aba
local function AHFit(p)
	local h = p:GetHeight() or 0
	local fit = math.floor((h - AH_TOP - AH_BOTTOM) / AH_ROW)
	if fit < 4 then fit = 14 end
	return fit
end

function PR.PaintAH()
	local p = ah.panel
	if not (p and p:IsVisible()) then return end
	local mine = PR.Mine()
	local lines = { 0 }
	for _, line in ipairs(PR.LINES) do if mine[line] then lines[#lines + 1] = line end end
	if ah.sel ~= 0 and not mine[ah.sel] then ah.sel = 0 end
	-- escolha da profissão
	local x = 16
	for i, line in ipairs(lines) do
		local b = AHChip(p, i)
		if line == 0 then
			b.ic:SetTexture("Interface\\Icons\\INV_Misc_Note_05")
			b.text:SetText(L.PROF_AH_ALL)
		else
			b.ic:SetTexture(ICONS[line])
			b.text:SetText(string.format("%s  %d", PR.Name(line), mine[line].rank))
		end
		local w = math.floor((b.text:GetStringWidth() or 60) + 36)
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", x, -56)
		local on = ah.sel == line
		UI.Paint(b.edge, on and C.gold or C.line)
		if on then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local c = on and C.gold or C.text
		b.text:SetTextColor(c[1], c[2], c[3])
		b:SetScript("OnClick", function() ah.sel = line; ah.off = 0; PR.PaintAH() end)
		b:Show()
		x = x + w + 6
	end
	for i = #lines + 1, #ah.chips do ah.chips[i]:Hide() end
	-- linhas
	local scope = AHScope()
	local rows = PR.ShopRows(ah.sel, scope)
	ah.list = rows
	-- o que se compra aqui (leilão) e o que é de comerciante, separados
	local total, venTotal = 0, 0
	for _, e in ipairs(rows) do
		if e.how == "vendor" then venTotal = venTotal + e.buy * e.price else total = total + e.buy * e.price end
	end
	local fit = AHFit(p)
	local maxOff = math.max(0, #rows - fit)
	ah.off = math.max(0, math.min(ah.off, maxOff))
	local right = maxOff > 0 and -24 or -12
	for i = 1, math.max(fit, #ah.rows) do
		local e = i <= fit and rows[i + ah.off]
		if e then
			local r = AHRow(p, i)
			r.e = e
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 12, -(AH_TOP + (i - 1) * AH_ROW))
			r:SetPoint("RIGHT", p, "RIGHT", right, 0)
			r.icon:SetTexture(PR.ItemIcon(e.id))
			local name = PR.ItemName(e.id)
			r.name:SetText(e.recipe and (name .. "  |cff9a8f7a(" .. L.PROF_AH_RECIPE .. ")|r") or name)
			r.uses:SetText(PR.UsesText(e))
			r.need:SetText(tostring(e.need))
			r.have:SetText(tostring(e.have))
			local done = e.buy <= 0
			r.buy:SetText(done and L.PROF_SHOP_OK or tostring(e.buy))
			local bc = done and C.on or C.text
			r.buy:SetTextColor(bc[1], bc[2], bc[3])
			r.unit:SetText(done and "" or (Money(e.price) .. (e.how == "guess" and " ~" or "")
				.. (e.how == "vendor" and " |TInterface\\GossipFrame\\VendorGossipIcon:12:12|t" or "")))
			r.total:SetText(done and "" or Money(e.buy * e.price))
			r:SetAlpha(done and 0.55 or 1)
			-- o item que você está comprando agora (Procurar o próximo / clique)
			r.cur:SetShown(ah.cur == e.id)
			r:Show()
		elseif ah.rows[i] then
			ah.rows[i].e = nil
			ah.rows[i]:Hide()
		end
	end
	-- barrinha de rolagem (arrastar, clicar na trilha ou a roda do mouse)
	local sb = p.sb
	sb:SetShown(maxOff > 0)
	local trackH = fit * AH_ROW
	sb:SetHeight(trackH)
	sb.maxOff, sb.fit, sb.trackH = maxOff, fit, trackH
	if maxOff > 0 then
		local th = math.max(20, math.floor(trackH * fit / #rows))
		local ty = math.floor((trackH - th) * ah.off / maxOff + 0.5)
		sb.thumb:SetHeight(th)
		sb.thumb:ClearAllPoints()
		sb.thumb:SetPoint("TOP", sb, "TOP", 0, -ty)
		sb.thumbY, sb.thumbH = ty, th
	end
	p.empty:SetShown(#rows == 0)
	p.total:SetText(venTotal >= 1 and string.format(L.PROF_AH_TOTAL_SPLIT, Money(total), Money(venTotal))
		or string.format(L.PROF_AH_TOTAL, Money(total)))
	local AH = NS.Leilao
	local last = AH and AH.LastScan and AH.LastScan()
	local sub = last and string.format(L.PROF_PRICES_AH, AH.Ago and AH.Ago(last) or "?") or L.PROF_PRICES_NONE
	if maxOff > 0 then sub = sub .. "  ·  " .. string.format(L.PROF_AH_MORE, ah.off + 1, math.min(#rows, ah.off + fit), #rows) end
	p.sub:SetText(sub)
	-- rodapé: escolha marcada; "Procurar o próximo" só com algo para procurar no leilão
	for _, b in ipairs(p.scope) do
		local on = b.key == scope
		UI.Paint(b.edge, on and C.gold or C.line)
		if on then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local c = on and C.gold or C.text
		b.text:SetTextColor(c[1], c[2], c[3])
	end
	local any = false
	for _, e in ipairs(rows) do if e.buy > 0 and e.how ~= "vendor" then any = true break end end
	p.next:SetEnabled(any)
	p.next:SetAlpha(any and 1 or 0.5)
	PR.PaintBuyBar()
end

-- Comprar em sequência: "Procurar o próximo" procura no leilão o próximo item que falta
-- (pula o de comerciante e o que você já tem). Lembra o que já procurou nesta ida ao
-- leilão, porque a lista muda de ordem quando você compra.
local function BuyCandidates()
	local rows = PR.ShopRows(ah.sel, AHScope())
	ah.list = rows
	local cand = {}
	for _, e in ipairs(rows) do if e.buy > 0 and e.how ~= "vendor" then cand[#cand + 1] = e end end
	return rows, cand
end
function PR.AHNext()
	local rows, cand = BuyCandidates()
	ah.visited = ah.visited or {}
	local pick
	for _, e in ipairs(cand) do
		if not ah.visited[e.id] and e.id ~= ah.cur then pick = e break end
	end
	-- (já passou por todos: começa de novo pelo primeiro que ainda falta)
	if not pick and #cand > 0 then
		wipe(ah.visited)
		for _, e in ipairs(cand) do if e.id ~= ah.cur then pick = e break end end
		pick = pick or cand[1]
	end
	if not pick then
		ah.cur, ah.shopping = nil, false
		PR.PaintAH(); PR.PaintBuyBar()
		return
	end
	ah.cur, ah.shopping = pick.id, true
	ah.visited[pick.id] = true
	-- (a linha dele à vista na lista)
	for i, e in ipairs(rows) do
		if e.id == pick.id then
			local fit = ah.panel and AHFit(ah.panel) or 14
			if i <= ah.off or i > ah.off + fit then ah.off = math.max(0, i - 1) end
			break
		end
	end
	PR.SearchAH(PR.ItemName(pick.id))
	PR.PaintAH()
	PR.PaintBuyBar()
end

-- barrinha em cima do leilão enquanto você compra na aba Comprar (a busca leva para lá):
-- o item de agora, quantos faltam e "Próximo", sem precisar voltar à aba Profissões
local buyBar
local function BuildBuyBar(f)
	local b = CreateFrame("Frame", nil, f)
	b:SetHeight(30)
	b:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -4, 2)
	b:SetFrameStrata("HIGH")
	UI.Box(b, C.line, { 0.05, 0.045, 0.04, 0.95 })
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(20, 20)
	b.icon:SetPoint("LEFT", 6, 0)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.text = UI.Label(b, "", "GameFontHighlightSmall", C.text)
	b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.close = UI.Button(b, 22, 22, "x", "flat")
	b.close:SetPoint("RIGHT", -4, 0)
	b.close:SetScript("OnClick", function()
		ah.shopping = false
		b:Hide()
		PR.PaintAH()
	end)
	b.next = UI.Button(b, 90, 22, L.PROF_AH_BAR_NEXT, "primary")
	b.next:SetPoint("RIGHT", b.close, "LEFT", -4, 0)
	b.next:SetScript("OnClick", function() PR.AHNext() end)
	Tip(b.next, function(tt)
		tt:AddLine(L.PROF_AH_NEXT, 1, 0.82, 0)
		tt:AddLine(L.PROF_AH_NEXT_TT, 1, 1, 1, true)
	end)
	return b
end
function PR.PaintBuyBar()
	local f = rawget(_G, "AuctionHouseFrame")
	local onTab = ah.panel and ah.panel:IsVisible()
	if not (ah.shopping and ah.cur and f and f:IsShown()) or onTab then
		if buyBar then buyBar:Hide() end
		return
	end
	buyBar = buyBar or BuildBuyBar(f)
	local rows, cand = BuyCandidates()
	local cur
	for _, e in ipairs(rows) do if e.id == ah.cur then cur = e break end end
	local name = PR.ItemName(ah.cur)
	local txt
	if #cand == 0 then
		txt = "|cff6fd36a" .. L.PROF_AH_BAR_ALL .. "|r"
	elseif cur and cur.buy > 0 then
		txt = string.format(L.PROF_AH_BAR, name, cur.buy, #cand)
	else
		txt = string.format(L.PROF_AH_BAR_DONE, name, #cand)
	end
	buyBar.icon:SetTexture(PR.ItemIcon(ah.cur))
	buyBar.text:SetText(txt)
	buyBar.next:SetEnabled(#cand > 0)
	buyBar.next:SetAlpha(#cand > 0 and 1 or 0.5)
	buyBar:SetWidth(math.floor((buyBar.text:GetStringWidth() or 200) + 32 + 6 + 90 + 4 + 22 + 10))
	buyBar:Show()
end

local function SetAHOffset(v)
	local sb = ah.panel and ah.panel.sb
	v = math.max(0, math.min(math.floor(v + 0.5), sb and sb.maxOff or 0))
	if v ~= ah.off then
		ah.off = v
		PR.PaintAH()
	end
end
PR.SetAHOffset = SetAHOffset

local function ScrollBar(p)
	local sb = CreateFrame("Frame", nil, p)
	sb:SetPoint("TOPRIGHT", -8, -AH_TOP)
	sb:SetWidth(8)
	sb:SetHeight(100)
	sb.bg = sb:CreateTexture(nil, "BACKGROUND")
	sb.bg:SetAllPoints()
	sb.bg:SetColorTexture(1, 1, 1, 0.06)
	local thumb = CreateFrame("Button", nil, sb)
	thumb:SetWidth(8)
	thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
	thumb.tex:SetAllPoints()
	thumb.tex:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.6)
	thumb:SetScript("OnEnter", function(self) self.tex:SetAlpha(1) end)
	thumb:SetScript("OnLeave", function(self) if not self.drag then self.tex:SetAlpha(0.8) end end)
	sb.thumb = thumb
	local function CursorY()
		local _, y = GetCursorPosition()
		local sc = sb.GetEffectiveScale and sb:GetEffectiveScale() or 1
		return (y or 0) / ((type(sc) == "number" and sc > 0) and sc or 1)
	end
	local function StopDrag()
		thumb.drag = nil
		thumb:SetScript("OnUpdate", nil)
		thumb.tex:SetAlpha(0.8)
	end
	-- arrastar: conta a partir de onde começou (cursor e posição)
	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.drag = { y = CursorY(), off = ah.off or 0 }
		self:SetScript("OnUpdate", function()
			local d = self.drag
			if not d then return end
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then StopDrag() return end
			local range = (sb.trackH or 1) - (sb.thumbH or 0)
			if range <= 0 or (sb.maxOff or 0) <= 0 then return end
			SetAHOffset(d.off + (d.y - CursorY()) / range * sb.maxOff)
		end)
	end)
	thumb:SetScript("OnMouseUp", StopDrag)
	-- clicar na trilha: uma página para cima ou para baixo
	sb:EnableMouse(true)
	sb:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		local top = sb:GetTop()
		if not top then return end
		local y = top - CursorY()
		local page = math.max(1, (sb.fit or 1) - 1)
		if y < (sb.thumbY or 0) then SetAHOffset((ah.off or 0) - page)
		elseif y > (sb.thumbY or 0) + (sb.thumbH or 0) then SetAHOffset((ah.off or 0) + page) end
	end)
	sb:Hide()
	return sb
end

local function BuildAH(holder)
	local p = CreateFrame("Frame", nil, holder)
	p:SetAllPoints(holder)
	ah.panel, ah.chips, ah.rows = p, {}, {}
	p.title = UI.Label(p, L.PROF_AH_TITLE, "GameFontNormalLarge", C.gold)
	p.title:SetPoint("TOPLEFT", 72, -12) -- (à direita do retrato do leilão)
	p.sub = UI.Label(p, "", "GameFontDisableSmall", C.muted)
	p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -3)
	-- colunas
	local COLS = { { 16, L.PROF_AH_C_ITEM }, { 228, L.PROF_AH_C_FOR }, { 422, L.PROF_AH_C_NEED },
		{ 477, L.PROF_AH_C_HAVE }, { 532, L.PROF_AH_C_BUY }, { 602, L.PROF_AH_C_UNIT } }
	for _, c in ipairs(COLS) do
		local h = UI.Label(p, c[2], "GameFontNormalSmall", C.muted)
		h:SetPoint("TOPLEFT", c[1], -92)
	end
	p.th = UI.Label(p, L.PROF_AH_C_TOTAL, "GameFontNormalSmall", C.muted)
	p.th:SetPoint("TOPRIGHT", -20, -92)
	p.th:SetJustifyH("RIGHT")
	local line = Divider(p)
	line:SetPoint("TOPLEFT", 12, -106)
	line:SetPoint("TOPRIGHT", -12, -106)
	p.sb = ScrollBar(p)
	p:EnableMouseWheel(true)
	p:SetScript("OnMouseWheel", function(_, d) SetAHOffset(ah.off - d * 3) end)
	p:SetScript("OnSizeChanged", function() PR.PaintAH() end)
	-- (saiu da aba, por exemplo para a aba Comprar depois de procurar: mostra a barrinha)
	p:SetScript("OnHide", function() PR.PaintBuyBar() end)
	p.empty = UI.Label(p, L.PROF_AH_EMPTY, "GameFontHighlight", C.muted)
	p.empty:SetPoint("TOP", 0, -150)
	p.total = UI.Label(p, "", "GameFontNormal", C.gold)
	p.total:SetPoint("BOTTOMRIGHT", -20, 12)
	p.total:SetJustifyH("RIGHT")
	-- rodapé: comprar em sequência e para quanto comprar (a dica "mouse em cima /
	-- clique" já vem no fim do tooltip de cada item)
	p.next = UI.Button(p, 150, 24, L.PROF_AH_NEXT, "primary")
	p.next:SetPoint("BOTTOMLEFT", 14, 8)
	p.next:SetScript("OnClick", function() PR.AHNext() end)
	Tip(p.next, function(tt)
		tt:AddLine(L.PROF_AH_NEXT, 1, 0.82, 0)
		tt:AddLine(L.PROF_AH_NEXT_TT, 1, 1, 1, true)
	end)
	p.scope = {}
	local prev = p.next
	for i, o in ipairs({ { "step", L.PROF_AH_SCOPE_STEP, L.PROF_AH_SCOPE_STEP_TT }, { "all", L.PROF_AH_SCOPE_ALL, L.PROF_AH_SCOPE_ALL_TT } }) do
		local b = UI.Button(p, 96, 24, o[2], "flat")
		b:SetWidth(math.floor((b.text:GetStringWidth() or 70) + 24))
		b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 12 or 4, 0)
		b.key = o[1]
		b:SetScript("OnClick", function()
			D().ahScope = o[1]
			ah.off = 0
			PR.PaintAH()
		end)
		Tip(b, function(tt)
			tt:AddLine(o[2], 1, 0.82, 0)
			tt:AddLine(o[3], 1, 1, 1, true)
		end)
		p.scope[i] = b
		prev = b
	end
	return p
end


function PR.AttachAH()
	local AH = NS.Leilao
	if ah.holder or not (AH and AH.AddTab and rawget(_G, "AuctionHouseFrame")) then return end
	local mine = PR.Mine()
	local any = false
	for _, line in ipairs(PR.LINES) do if mine[line] then any = true end end
	if not any then return end
	ah.holder = AH.AddTab("Profissoes", L.PROF_AH_TAB, L.PROF_AH_TITLE, function(h)
		if not ah.panel then BuildAH(h) end
		ah.panel:Show()
		-- "Atualizar preços" vem junto, como nas outras abas
		local btn = AH.ScanButton and AH.ScanButton()
		if btn then
			btn:SetParent(h)
			btn:SetFrameLevel((ah.panel:GetFrameLevel() or 1) + 10)
			btn:ClearAllPoints()
			btn:SetPoint("TOPRIGHT", ah.panel, "TOPRIGHT", -14, -14)
			btn:Show()
			if AH.UpdateButton then AH.UpdateButton() end
		end
		PR.PaintAH()
	end, nil)
end

------------------------------------------------------------------------
-- Ajudas no instrutor e no vendedor (um quadrinho ao lado da janela)
------------------------------------------------------------------------
local function Helper()
	if helper then return helper end
	helper = CreateFrame("Frame", "EngenhocaProfHelper", UIParent)
	helper:SetSize(250, 60)
	helper:SetFrameStrata("HIGH")
	UI.Box(helper, C.line, { 0.05, 0.045, 0.04, 0.95 })
	helper.title = UI.Label(helper, "", "GameFontNormalSmall", C.gold)
	helper.title:SetPoint("TOPLEFT", 10, -8)
	helper.text = UI.Label(helper, "", "GameFontHighlightSmall", C.text)
	helper.text:SetPoint("TOPLEFT", 10, -26)
	helper.text:SetWidth(230)
	helper.text:SetJustifyH("LEFT")
	helper:Hide()
	return helper
end
local function ShowHelper(anchor, title, lines)
	if not (anchor and #lines > 0 and D().helpers ~= false) then
		if helper then helper:Hide() end
		return
	end
	local h = Helper()
	h:ClearAllPoints()
	h:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
	h.title:SetText(title)
	h.text:SetText(table.concat(lines, "\n"))
	h:SetHeight(36 + (h.text:GetStringHeight() or 14))
	h:Show()
end
PR.ShowHelper = ShowHelper

-- instrutor: o que da sua rota dá para aprender aqui (lê a lista só ao abrir;
-- mudar o filtro dispara outra atualização do instrutor)
local trainerLine
function PR.OnTrainer(noRead)
	local line = trainerLine
	if not noRead then line = PR.ReadTrainer(); trainerLine = line end
	local frame = rawget(_G, "ClassTrainerFrame")
	if not line then ShowHelper(nil) return end
	local mine = PR.Mine()
	local m = mine[line]
	local lines = {}
	if m then
		local plan, skill = PR.PlanFor(line)
		local td = TrainerData(line) or {}
		for _, st in ipairs(plan.steps) do
			if st.how == "trainer" and not Known(st.r.s) and type(td[st.r.s]) == "table" then
				local req = td[st.r.s][1] or 0
				if req <= skill then
					lines[#lines + 1] = "|cff6fd36a" .. string.format(L.PROF_H_NOW, PR.RecipeName(st.r)) .. "|r"
				else
					lines[#lines + 1] = string.format(L.PROF_H_AT, PR.RecipeName(st.r), req)
				end
			end
		end
		for _, g in ipairs(PR.RankGates(skill, PR.Target(line), m.max, line)) do
			if skill >= g.need then
				table.insert(lines, 1, "|cffffd200" .. string.format(L.PROF_H_RANK, L[g.key]) .. "|r")
				break
			end
		end
	end
	ShowHelper(frame, string.format(L.PROF_H_TITLE, PR.Name(line)), lines)
end

-- vendedor: receitas da sua rota que ele vende
function PR.OnMerchant()
	if not (GetMerchantNumItems and GetMerchantItemID) then return end
	local ok, n = pcall(GetMerchantNumItems)
	local want = {}
	local mine = PR.Mine()
	for _, line in ipairs(PR.LINES) do
		if mine[line] then
			local plan = PR.PlanFor(line)
			for _, st in ipairs(plan.steps) do
				for _, it in ipairs(st.r.items) do want[it] = st end
			end
		end
	end
	local lines = {}
	for i = 1, (ok and tonumber(n) or 0) do
		local okI, id = pcall(GetMerchantItemID, i)
		local st = okI and id and want[id]
		if st and not Known(st.r.s) then
			lines[#lines + 1] = string.format(L.PROF_H_SELLS, PR.ItemName(id), PR.Name(st.r.line), st.a, st.b)
		end
	end
	ShowHelper(rawget(_G, "MerchantFrame"), L.PROF_H_VENDOR, lines)
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
		"TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_TAB", "BAG_UPDATE_DELAYED", "TRAINER_SHOW",
		"TRAINER_UPDATE", "TRAINER_CLOSED", "MERCHANT_SHOW", "MERCHANT_CLOSED", "CHAT_MSG_SKILL", "AUCTION_HOUSE_SHOW",
		"GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_CLOSED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	local soon = false
	local function Soon(invalidate)
		if invalidate then PR.Invalidate() end
		if soon then return end
		soon = true
		local function Go() soon = false; PR.Refresh(); pcall(PR.PaintAH); pcall(PR.PaintBuyBar) end
		if C_Timer and C_Timer.After then C_Timer.After(0.2, Go) else Go() end
	end
	ev:SetScript("OnEvent", function(_, event, a1)
		if not NS.db then return end
		-- (o jogo manda este evento para todo item carregado: só interessa o que a janela
		-- mostrou sem nome; vários juntos viram um redesenho só, sem refazer a rota)
		if event == "GET_ITEM_INFO_RECEIVED" then
			if type(a1) == "number" and PR.nameWait[a1] then
				PR.nameWait[a1] = nil
				Soon(false)
			end
			return
		end
		if event == "TRAINER_SHOW" then
			if not readingTrainer then pcall(PR.OnTrainer) end
			return
		end
		if event == "TRAINER_UPDATE" then
			if not readingTrainer and helper and helper:IsShown() then
				if C_Timer and C_Timer.After then C_Timer.After(0.2, function() pcall(PR.OnTrainer, true) end) end
			end
			return
		end
		if event == "TRAINER_CLOSED" or event == "MERCHANT_CLOSED" then
			if helper then helper:Hide() end
			if event == "TRAINER_CLOSED" then trainerLine = nil end
			return
		end
		-- (fechou o leilão: a compra em sequência acaba; na próxima ida começa do zero)
		if event == "AUCTION_HOUSE_CLOSED" then
			ah.shopping, ah.cur = false, nil
			if ah.visited then wipe(ah.visited) end
			return
		end
		if event == "AUCTION_HOUSE_SHOW" then
			-- (depois das abas Melhorias / Patrimônio / Leiloar)
			if C_Timer and C_Timer.After then C_Timer.After(0.5, function() pcall(PR.AttachAH) end) else pcall(PR.AttachAH) end
			return
		end
		if event == "MERCHANT_SHOW" then
			if C_Timer and C_Timer.After then C_Timer.After(0.3, function() pcall(PR.OnMerchant) end) else pcall(PR.OnMerchant) end
			return
		end
		if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
			pcall(ReadTradeSkill)
			Soon(false)
			-- (a janela do jogo aparece um instante depois do evento)
			if C_Timer and C_Timer.After then C_Timer.After(0.3, function() pcall(PR.UpdateMini) end) end
			return
		end
		if event == "TRADE_SKILL_CLOSE" then
			if mini then mini:Hide() end
			-- (o X do guia vale até fechar a janela da profissão)
			if not ProfFrame() then miniClosed = false end
			return
		end
		if event == "BAG_UPDATE_DELAYED" then
			-- só repinta (as contas de "tem/precisa"); o plano refaz com a mudança do nível
			if (mini and mini:IsShown()) or (page.body and page.body:IsVisible())
				or (route.win and route.win:IsShown()) then Soon(true) end
			return
		end
		-- subiu perícia (arma, defesa: toda hora em combate) ou mudou a lista: só refaz o
		-- plano se o nível de alguma profissão mudou mesmo
		if event == "CHAT_MSG_SKILL" or event == "SKILL_LINES_CHANGED" then
			local sig = {}
			for line, m in pairs(PR.Mine()) do sig[#sig + 1] = line .. "=" .. m.rank .. "/" .. m.max end
			table.sort(sig)
			sig = table.concat(sig, ",")
			if sig == PR.rankSig then return end
			PR.rankSig = sig
		end
		Soon(true)
	end)
end
