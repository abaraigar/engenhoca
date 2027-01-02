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
	fish = true,      -- painel de pesca ao equipar a vara
	fishSpace = true, -- Espaço lança e puxa a boia (parado, fora de combate)
	fishMute = true,  -- som do ambiente e música mudos enquanto pesca
	fishLure = true,  -- sugere a melhor isca (da bolsa ou para comprar)
	-- fishPos = { x, y } (painel de pesca arrastado); fishPrev[personagem] = { mh, oh }
	sel = 0,        -- profissão escolhida na aba (linha de habilidade)
	target = {},    -- [personagem] = { [linha] = até onde }
	exclude = {},   -- [personagem] = { [linha] = { [receita] = true } }
	known = {},     -- [personagem] = { [receita] = true } (visto na janela da profissão)
	trainer = {},   -- [linha] = { [receita] = { nível, custo }, _max = maior nível visto }
	gold = {},      -- [personagem] = { [linha] = true | false } ("Ganhar ouro"; sem nada = no nível máximo)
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

-- o número do NPC com quem você está falando
function PR.NpcId()
	local g = UnitGUID and UnitGUID("npc")
	if not Plain(g) or type(g) ~= "string" then return nil end
	return tonumber((select(6, strsplit("-", g))))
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

-- degraus que NÃO são no instrutor: { [profissão] = { [teto] = de onde vem } }
-- ids = quem (Aliança, Horda: a seta escolhe o da sua facção)
-- Primeiros Socorros: Especialista é um livro (Deneb Walker nas Terras Altas de
-- Arathi / Balai Lok'Wein no Pântano Vadeoso); Artesão é a missão Triagem
-- (Doutor Gustaf VanHowzen em Theramore / Doutor Gregory Victor em Martelo Raivoso),
-- pede 225 e nível 35 (guias do Forever: Wowhead, Method)
-- Culinária: Especialista é um livro (Shandrina em Vale Gris / Wulan em Desolação);
-- Artesão é a missão do Funesto Marrão em Geringontzan (as duas facções), pede 225
-- e nível 35 (wow-professions.com/forever; NPCs, missão e itens: wowhead.com/forever)
-- items = o que a missão pede: { item, quantos }
PR.RANK_SRC = {
	[185] = {
		[150] = { kind = "book", item = 16072, ids = { 3955, 12033 }, need = 125 },
		[225] = { kind = "quest", quest = { 6610 }, title = "PROF_Q_CLAMLETTE", ids = { 8125 }, need = 225, lvl = 35,
			items = { { 12207, 12 }, { 7974, 10 }, { 8932, 20 } } },
	},
	[129] = {
		[150] = { kind = "book", item = 16084, ids = { 2805, 13476 }, need = 125 },
		[225] = { kind = "quest", quest = { 6624, 6622 }, ids = { 12939, 12920 }, need = 225, lvl = 35 },
	},
}

-- o nome do degrau que vem de missão/livro ("Missão: Triagem")
function PR.GateSrcName(src)
	if src.kind == "quest" then
		for _, q in ipairs(src.quest) do
			local f = C_QuestLog and C_QuestLog.GetTitleForQuestID
			local ok, t = false, nil
			if f then ok, t = pcall(f, q) end
			if ok and type(t) == "string" and t ~= "" then return string.format(L.PROF_GATE_QUEST, t) end
		end
		return string.format(L.PROF_GATE_QUEST, L[src.title or "PROF_Q_TRIAGE"])
	end
	return PR.ItemName(src.item)
end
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

-- a dica do próprio item (atributos, nível, o que faz) ao lado da dica da conta
function PR.ItemTip(id)
	if type(id) ~= "number" or id <= 0 then return end
	PR.ItemName(id) -- (ainda não carregado: pede, e a dica se refaz quando chegar)
	local t = PR.itip
	if not t then
		t = CreateFrame("GameTooltip", "EngenhocaItemTip", UIParent, "GameTooltipTemplate")
		PR.itip = t
	end
	t:SetOwner(UIParent, "ANCHOR_NONE")
	if not (t.SetItemByID and pcall(t.SetItemByID, t, id)) then t:Hide() return end
	t:Show()
	-- à direita da conta; sem espaço, à esquerda (em cima da linha, sem tapar a do mouse)
	local right, screen = GameTooltip:GetRight(), UIParent:GetRight()
	local k = (GameTooltip:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	t:ClearAllPoints()
	if right and screen and right * k + math.max(220, t:GetWidth() or 0) * k + 6 > screen then
		t:SetPoint("BOTTOMRIGHT", GameTooltip, "BOTTOMLEFT", -2, 0)
	else
		t:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 2, 0)
	end
end
function PR.HideTip()
	GameTooltip:Hide()
	if PR.itip then PR.itip:Hide() end
end
-- a lista mudou com o mouse parado numa linha (rolou, chegou um nome): refaz a dica
function PR.Retip(rows)
	for _, r in ipairs(rows) do
		if GameTooltip:IsShown() and GameTooltip:IsOwned(r) then
			PR.HideTip()
			if r:IsShown() and r.e then r:GetScript("OnEnter")(r) end
			return
		end
	end
end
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

------------------------------------------------------------------------
-- Comerciantes anotados: ao abrir um comerciante, a Engenhoca anota o que ele
-- vende, o preço e o estoque (o jogo diz se é sem fim ou quantos restam). Os
-- dados do Questie estão incompletos no Forever (Pó Explosivo Granuloso: só
-- comerciantes longe, e Ventobravo tem 4). Ficam em EngenhocaDB.vendors, da conta
-- toda (fora das opções: "restaurar padrão" não apaga). Junto vem a base que
-- acompanha a Engenhoca (PD.vendorSeed), juntada das anotações dos jogadores.
-- vendors[npc] = { n = nome, m = mapa, x, y (0-1), f = facção dele (nil = neutro),
--   t = quando, i = { [item] = { preço por unidade, estoque: -1 sem fim | o maior visto } } }
------------------------------------------------------------------------
function PR.VendorDB()
	local db = rawget(_G, "EngenhocaDB")
	if type(db) ~= "table" then return {} end
	db.vendors = type(db.vendors) == "table" and db.vendors or {}
	return db.vendors
end
function PR.VendorRec(npc)
	local v = PR.VendorDB()[npc]
	if type(v) == "table" then return v end
	return PR.SeedRec(npc)
end
-- da base: "item:preço[:estoque] ..." vira a tabela i na primeira vez que precisa
function PR.SeedRec(npc)
	local v = type(PD.vendorSeed) == "table" and PD.vendorSeed[npc]
	if type(v) ~= "table" then return nil end
	if not v.i then
		v.i = {}
		for id, p, st in (v[1] or ""):gmatch("(%d+):(%d+):?(%d*)") do
			v.i[tonumber(id)] = { tonumber(p), tonumber(st) or -1 }
		end
		v[1] = nil
	end
	return v
end
-- [item] = { npc, ... } de todos os anotados (refeito quando anota)
function PR.VendorIndex()
	if PR.vendorIdx then return PR.vendorIdx end
	local idx, seen = {}, {}
	local function Add(npc, v)
		if type(npc) ~= "number" or seen[npc] or type(v) ~= "table" or type(v.i) ~= "table" then return end
		seen[npc] = true
		for item in pairs(v.i) do
			local l = idx[item] or {}
			idx[item] = l
			l[#l + 1] = npc
		end
	end
	for npc, v in pairs(PR.VendorDB()) do Add(npc, v) end
	if type(PD.vendorSeed) == "table" then
		for npc in pairs(PD.vendorSeed) do Add(npc, PR.SeedRec(npc)) end
	end
	PR.vendorIdx = idx
	return idx
end
-- Comerciantes da Feira de Negraluna: só uma semana por mês, com poucas unidades. Não
-- contam como comerciante (nem no preço, nem na seta): a Lhara "vende" Couro Encantado a
-- 20 de prata, e a seta levava a um lugar vazio. Aparecem à parte na dica, com a data.
PR.FAIRE = { [14846] = true, [14844] = true, [14845] = true, [14847] = true, [14860] = true, [14828] = true }
PR.FAIRE_SPOT = { [0] = { map = 1412, x = 0.37, y = 0.38 }, [1] = { map = 1429, x = 0.42, y = 0.70 } }
-- de evento, e o evento não está acontecendo? (o Questie sabe dos outros: Véu de Inverno...)
function PR.EventVendor(npc)
	if PR.FAIRE[npc] then return true end
	local QC = Mod("QuestieCorrections")
	local bl = QC and QC.questNPCBlacklist
	return type(bl) == "table" and bl[npc] == true
end
-- a feira de agora ou a próxima: { open, map, x, y, d, m (começa ou termina) }. Abre na segunda
-- depois do primeiro fim de semana inteiro do mês, às 4h, por 7 dias; mês ímpar na Floresta
-- de Elwynn, mês par em Mulgore (a mesma regra que o Questie usa no Forever)
function PR.Faire(now)
	if not now and C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
		local ok, c = pcall(C_DateAndTime.GetCurrentCalendarTime)
		if ok and type(c) == "table" and type(c.monthDay) == "number" and type(c.weekday) == "number" then now = c end
	end
	if not now then
		if not date then return nil end
		local t = date("*t")
		now = { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour }
	end
	-- (dia da semana do dia 1, com domingo = 1)
	local function Start(first) return ({ 9, 8, 7, 6, 5, 4, 10 })[first] end
	local first = (now.weekday - now.monthDay) % 7 + 1
	local st, day, h = Start(first), now.monthDay, now.hour or 12
	local function Out(open, d, m, fair)
		local p = PR.FAIRE_SPOT[fair % 2]
		return { open = open, d = d, m = m, map = p.map, x = p.x, y = p.y }
	end
	if day < st or day == st and h < 4 then return Out(false, st, now.month, now.month) end
	if day < st + 7 or day == st + 7 and h < 4 then return Out(true, st + 7, now.month, now.month) end
	local days = ({ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[now.month]
	if now.month == 2 and now.year % 4 == 0 then days = 29 end
	local nm = now.month % 12 + 1
	return Out(false, Start((first - 1 + days) % 7 + 1), nm, nm)
end
-- quem vende este item na feira: o nome, ou nil
function PR.FaireSeller(id)
	local s = PR.Sources(id)
	local npc = s and s.faire
	if not npc then return nil end
	local rec = PR.VendorRec(npc)
	if rec and rec.n then return rec.n end
	local QDB = Mod("QuestieDB")
	if QDB and QDB.QueryNPCSingle then
		local ok, n = pcall(QDB.QueryNPCSingle, npc, "name")
		if ok and type(n) == "string" then return n end
	end
	return "?"
end
function PR.FaireText(f)
	return (string.format(f.open and L.PROF_FAIRE_OPEN or L.PROF_FAIRE_NEXT, NS.Map and NS.Map.ZoneName and NS.Map.ZoneName(f.map) or "?")
		:gsub("{d}", string.format("%02d", f.d)):gsub("{m}", string.format("%02d", f.m)))
end
-- os anotados que vendem o item e atendem a sua facção
function PR.LearnedVendors(id)
	local out = {}
	local mine = UnitFactionGroup and UnitFactionGroup("player")
	for _, npc in ipairs(PR.VendorIndex()[id] or {}) do
		local v = PR.VendorRec(npc)
		if v and (not v.f or v.f == mine) and type(v.i[id]) == "table" and not PR.EventVendor(npc) then out[#out + 1] = npc end
	end
	return out
end
-- O comerciante já foi aberto no Forever e NÃO tinha o item (o Questie às vezes erra: a Edna
-- "vendia" Fio Rúnico)? "no" = não vende; "out" = pode só estar esgotado (estoque limitado
-- some da lista quando acaba, e armas/armaduras/receitas o filtro da janela esconde);
-- nil = vende, ou ninguém abriu ainda
function PR.VendorLacks(npc, id)
	local rec = PR.VendorRec(npc)
	if not rec or type(rec.i) ~= "table" or rec.i[id] then return nil end
	if rec.part then return "out" end
	local getI = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if getI then
		local ok, _, _, _, _, _, class = pcall(getI, id)
		if ok and (class == 2 or class == 4 or class == 9) then return "out" end
	end
	-- (sem fim em outro comerciante = nunca esgota: se não está na lista, não vende)
	for _, n in ipairs(PR.VendorIndex()[id] or {}) do
		local o = PR.VendorRec(n)
		local e = o and type(o.i) == "table" and o.i[id]
		if type(e) == "table" and (tonumber(e[2]) or -1) < 0 then return "no" end
	end
	return "out"
end
-- o menor preço anotado (com desconto de reputação, se tiver)
function PR.VendorPrice(id)
	local best
	for _, npc in ipairs(PR.LearnedVendors(id)) do
		local p = tonumber(PR.VendorRec(npc).i[id][1])
		if p and p > 0 and (not best or p < best) then best = p end
	end
	return best
end
-- estoque limitado em TODOS os que vendem (anotados; um do Questie ainda não visitado
-- pode ser sem fim, então aí não dá para dizer)
function PR.VendorLimited(id)
	local s = PR.Sources(id)
	if not (s and #s.vendors > 0) then return false end
	for _, npc in ipairs(s.vendors) do
		local v = PR.VendorRec(npc)
		local e = v and v.i[id]
		-- (já aberto e sem o item: esgotado)
		if not PR.VendorLacks(npc, id) and (type(e) ~= "table" or (tonumber(e[2]) or -1) < 0) then return false end
	end
	return true
end
-- os lugares dos anotados (para a seta): { id, map, x, y, name }
function PR.VendorSpots(id)
	local out = {}
	for _, npc in ipairs(PR.LearnedVendors(id)) do
		local v = PR.VendorRec(npc)
		if type(v.m) == "number" and type(v.x) == "number" and type(v.y) == "number" then
			out[#out + 1] = { id = npc, map = v.m, x = v.x, y = v.y, name = v.n }
		end
	end
	return out
end

-- anota o comerciante aberto agora
function PR.ReadMerchant()
	if not (GetMerchantNumItems and GetMerchantItemID and UnitGUID) then return end
	local okG, guid = pcall(UnitGUID, "npc")
	if not okG or not Plain(guid) or type(guid) ~= "string" then return end
	local kind, npcS = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	local npc = tonumber(npcS)
	if kind ~= "Creature" or not npc then return end
	local okN, n = pcall(GetMerchantNumItems)
	n = okN and Plain(n) and tonumber(n) or 0
	if n <= 0 then return end
	local db = PR.VendorDB()
	local prev = type(db[npc]) == "table" and db[npc] or nil
	local items, got, part = {}, 0, nil
	for i = 1, n do
		local okI, id = pcall(GetMerchantItemID, i)
		local price, qty, avail, ext
		if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
			local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
			if ok and type(info) == "table" then
				price, qty, avail, ext = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
			end
		end
		if price == nil and GetMerchantItemInfo then
			local ok, _, _, p, q, a, _, _, e = pcall(GetMerchantItemInfo, i)
			if ok then price, qty, avail, ext = p, q, a, e end
		end
		-- (algum item não deu para ler: a lista não serve de prova de que ele não vende algo)
		if not (okI and Plain(id) and type(id) == "number" and Plain(price) and type(price) == "number") then part = true end
		-- (só o que se compra com dinheiro; ficha/medalha/honra fica de fora)
		if okI and Plain(id) and type(id) == "number" and Plain(price) and type(price) == "number" and price > 0
			and not (Plain(ext) and ext) then
			qty = (Plain(qty) and type(qty) == "number" and qty > 0) and qty or 1
			avail = Plain(avail) and tonumber(avail) or -1
			local stock = -1
			if avail >= 0 then
				-- (o comerciante repõe aos poucos: fica o maior estoque já visto)
				stock = avail * qty
				local old = prev and type(prev.i) == "table" and prev.i[id]
				if type(old) == "table" and (tonumber(old[2]) or -1) > stock then stock = old[2] end
			end
			items[id] = { math.floor(price / qty + 0.5), stock }
			got = got + 1
		end
	end
	if got == 0 then return end
	local rec = { i = items, t = time and time() or 0, part = part }
	local okU, name = pcall(UnitName, "npc")
	rec.n = (okU and Plain(name) and type(name) == "string") and name or (prev and prev.n) or nil
	local okF, fac = pcall(UnitFactionGroup, "npc")
	if okF and Plain(fac) and (fac == "Alliance" or fac == "Horde") then rec.f = fac end
	local map
	if C_Map and C_Map.GetBestMapForUnit then
		local okM, m = pcall(C_Map.GetBestMapForUnit, "player")
		if okM and Plain(m) and type(m) == "number" then map = m end
	end
	if map and C_Map.GetPlayerMapPosition then
		local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
		if okP and pos and pos.GetXY then
			local okX, x, y = pcall(pos.GetXY, pos)
			if okX and Plain(x) and Plain(y) and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
				rec.m, rec.x, rec.y = map, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000
			end
		end
	end
	if not rec.m and prev then rec.m, rec.x, rec.y = prev.m, prev.x, prev.y end
	db[npc] = rec
	PR.vendorIdx = nil
	if PR.Invalidate then PR.Invalidate() end
	if PR.WipeWhere then PR.WipeWhere() end
end
-- { vendors = { npc... }, wrong = quantos do Questie não vendem, drop = bool, quest = bool }
-- ou nil (sem Questie)
function PR.Sources(id)
	local c = srcCache[id]
	if c ~= nil then return c or nil end
	local QDB = Mod("QuestieDB")
	local q = QDB and QDB.QueryItemSingle
	local learned = PR.LearnedVendors(id)
	if not q and #learned == 0 and not PR.VendorIndex()[id] then srcCache[id] = false return nil end
	local function Get(k)
		if not q then return nil end
		local ok, v = pcall(q, id, k)
		if ok then return v end
	end
	local function Has(v) return type(v) == "table" and next(v) ~= nil end
	local v = Get("vendors")
	-- (só vendedores da sua facção)
	local list, faire, wrong = {}, nil, 0
	for _, npc in ipairs(type(v) == "table" and v or {}) do
		local friendly = true
		if PR.FAIRE[npc] then faire = npc end
		if QDB.QueryNPCSingle and QDB.IsFriendlyToPlayer then
			local okF, fac = pcall(QDB.QueryNPCSingle, npc, "friendlyToFaction")
			if okF then
				local okI, yes = pcall(QDB.IsFriendlyToPlayer, fac)
				if okI then friendly = yes and true or false end
			end
		end
		if friendly and not PR.EventVendor(npc) then
			if PR.VendorLacks(npc, id) == "no" then wrong = wrong + 1 else list[#list + 1] = npc end
		end
	end
	for _, npc in ipairs(PR.VendorIndex()[id] or {}) do if PR.FAIRE[npc] then faire = npc end end
	-- os que você (ou a base da Engenhoca) já viu vendendo isso, no próprio Forever
	local has = {}
	for _, npc in ipairs(list) do has[npc] = true end
	for _, npc in ipairs(learned) do
		if not has[npc] then list[#list + 1] = npc; has[npc] = true end
	end
	local out = { vendors = list, faire = faire, wrong = wrong }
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
	-- ("Ganhar ouro": o preço de mercado, porque um anúncio solto e barato não dá para
	-- comprar os materiais de verdade)
	if PR.useMarket and AH and AH.Market then
		local ok, m = pcall(AH.Market, id)
		if ok and type(m) == "number" and m > 0 then return m end
	end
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
	-- (preço anotado no comerciante do Forever, senão o dos dados; estoque limitado em
	-- todos os que vendem: com preço no leilão, fica o leilão, que dá para comprar muitos)
	local vp = PR.VendorPrice(id) or (it and it[1] > 0 and it[1]) or nil
	if vp and PR.VendorSells(id) and (not best or (best >= vp * VENDOR_PREF and not PR.VendorLimited(id))) then
		best, how = vp, "vendor"
	end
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

-- Receitas de instrutor ESPECIAL do Forever (não é o instrutor da profissão):
-- as Poções Descoloridas de Cura são da Odd Child (Vila da Lua, Cerro Oeste) para a
-- Aliança e do Boticário Renferrel (Sepulcro, Floresta de Pinhaprata) para a Horda
-- (warcraft.wiki.gg, "Forever alchemy recipes": Special trainer). [receita] = { nível, instrutor }
PR.SPECIAL = {
	[1244645] = { 85, "disc" },  -- Lesser
	[1244646] = { 135, "disc" }, -- (a do meio: Discolored Healing Potion)
	[1244647] = { 175, "disc" }, -- Greater
	[1244648] = { 230, "disc" }, -- Superior
	[1231583] = { 250, "disc" }, -- Major (também tem pergaminho)
}
PR.SPECIAL_NPC = {
	disc = {
		Alliance = { id = 249713, map = 1436, x = 0.411, y = 0.791, name = "Odd Child" },
		Horde = { id = 1937, map = 1421, x = 0.43, y = 0.41, name = "Apothecary Renferrel" },
	},
}
-- o instrutor especial desta receita para a sua facção: { id, map, x, y, name }
function PR.SpecialSpot(r)
	local sp = r and PR.SPECIAL[r.s]
	local set = sp and PR.SPECIAL_NPC[sp[2]]
	local fac = UnitFactionGroup and UnitFactionGroup("player")
	local s = set and fac and set[fac]
	if not s then return nil end
	local name = s.name
	local QDB = Mod("QuestieDB")
	if QDB and QDB.QueryNPCSingle then
		local ok, n = pcall(QDB.QueryNPCSingle, s.id, "name")
		if ok and type(n) == "string" and n ~= "" then name = n end
	end
	return { id = s.id, map = s.map, x = s.x, y = s.y, name = name }
end

-- Instrutores de MESTRE (os que ensinam o grau Artesão): só atendem com perícia
-- 200 (e nível 35); antes disso só falam ("não dou aula para bebês"), sem lista.
-- Confirmado no jogo com o Drakk (Couraria); guias do WoW Forever (method.gg,
-- chaosboost.com): Artesão pede 200. Ferraria: Brikk (Vila Booty Bay); Engenharia:
-- Buzzek (Tanaris); Alquimia: Rogvar (Pântano das Mágoas), Kylanna (Feralas);
-- Encantamento: Annora (Uldaman); Alfaiataria: Daryl Stack (Contraforte), Timothy
-- Worthington (Pântano Vadeoso); Couraria: Drakk (Ninho da Águia), Hahrana (Feralas).
PR.TRAINER_MIN = {
	[2836] = 200, [8736] = 200, [1386] = 200, [7948] = 200, [11073] = 200,
	[2399] = 200, [11052] = 200, [11097] = 200, [11098] = 200,
}
-- Instrutores de ESPECIALIZAÇÃO: só atendem quem escolheu aquela especialização
-- (o feitiço que ela dá). Ferraria: Armeiro (armaduras) e Armífice (armas);
-- Engenharia: Gnômica e Goblin; Couraria: Dracônica, Elemental e Tribal.
-- (nomes e títulos: wowhead.com/classic)
PR.SPEC_SPELL = {
	[5164] = 9788, [7230] = 9788, [11177] = 9788,                 -- Armeiro
	[7231] = 9787, [7232] = 9787, [11146] = 9787, [11178] = 9787, -- Armífice
	[7406] = 20219, [7944] = 20219,                               -- Engenharia Gnômica
	[8126] = 20222, [8738] = 20222,                               -- Engenharia Goblin
	[7866] = 10656, [7867] = 10656,                               -- Dracônica
	[7868] = 10658, [7869] = 10658,                               -- Elemental
	[7870] = 10660, [7871] = 10660,                               -- Tribal
}

local friendCache = {}
local function FriendlyNpc(id)
	if friendCache[id] ~= nil then return friendCache[id] end
	local QDB = Mod("QuestieDB")
	local friendly = true
	if QDB and QDB.QueryNPCSingle and QDB.IsFriendlyToPlayer then
		local okF, fac = pcall(QDB.QueryNPCSingle, id, "friendlyToFaction")
		if okF then
			local okI, v = pcall(QDB.IsFriendlyToPlayer, fac)
			friendly = not okI or v and true or false
		end
		friendCache[id] = friendly
	end
	return friendly
end

-- sua perícia numa profissão (lida no máximo uma vez por segundo)
local mineAt, mineNow = -10, nil
local function RankNow(line)
	local now = GetTime and GetTime() or 0
	if not mineNow or now - mineAt > 1 then mineNow, mineAt = PR.Mine(), now end
	local m = mineNow[line]
	return m and m.rank or 0
end

-- a partir de que perícia este instrutor atende: o mínimo fixo acima e, se ele já
-- recusou (anotado), o próximo degrau depois da perícia de quando recusou
-- (200, 225, 250...). Devolve o nível e se veio de uma recusa (estimado).
local function NpcGate(id, ref)
	local g, fromRef = PR.TRAINER_MIN[id] or 0, false
	local v = ref[id]
	if type(v) == "number" then
		local s2 = 200
		while s2 <= v do s2 = s2 + 25 end
		if s2 > g then g, fromRef = s2, true end
	end
	return g, fromRef
end

-- a partir de que perícia algum instrutor do seu lado ensina esta receita
local function TrainerGate(r)
	local ct = PD.train[r.s]
	if not (ct and ct[4]) then return nil end
	local ids = PR.TrainerIds(r.line, r)
	if not ids then return nil end
	local ref = CharTable("refused")
	local best, bestRef
	for _, id in ipairs(ids) do
		if FriendlyNpc(id) then
			local g, fromRef = NpcGate(id, ref)
			if not best or g < best then best, bestRef = g, fromRef end
		end
	end
	if best and best > 0 then return best, bestRef end
	return nil
end

local function HasSpell(id)
	if IsPlayerSpell then
		local ok, v = pcall(IsPlayerSpell, id)
		if ok and v then return true end
	end
	if IsSpellKnown then
		local ok, v = pcall(IsSpellKnown, id)
		if ok and v then return true end
	end
	return false
end

-- dos instrutores da lista, os do seu lado que já atendem você (se nenhum atende
-- ainda, a lista toda): para a seta não levar a quem vai recusar
function PR.OpenIds(ids, line)
	if not ids then return nil end
	local sk = RankNow(line)
	local ref = CharTable("refused")
	local out
	for _, id in ipairs(ids) do
		local spec = PR.SPEC_SPELL[id]
		if FriendlyNpc(id) and NpcGate(id, ref) <= sk and not (spec and not HasSpell(spec)) then
			out = out or {}
			out[#out + 1] = id
		end
	end
	return out or ids
end

-- receita que só o instrutor de especialização ensina: só entra na rota se você
-- tem aquela especialização (ou já sabe outra receita só dele)
local specCache = {}
-- dá para aprender com este pergaminho? O próprio item pode pedir uma especialização
-- (Moldes Sabre-de-gelo: Couraria Tribal) ou reputação com uma facção. Os dois números
-- vêm da tabela de itens do Forever (ver build_profdata.py).
local function RepReached(faction, need)
	local R = C_Reputation
	local ok, v
	if R and R.GetFactionDataByID then
		ok, v = pcall(R.GetFactionDataByID, faction)
		if ok and type(v) == "table" then v = v.reaction end
	elseif rawget(_G, "GetFactionInfoByID") then
		local okF, _, _, standing = pcall(GetFactionInfoByID, faction)
		ok, v = okF, standing
	else
		return true
	end
	if not ok or IsSecret(v) then return true end
	-- (facção que você ainda não conhece: nil. No item 4 = Amistoso; no jogo, 5)
	return type(v) == "number" and v >= need + 1
end
local function ItemOK(item)
	local ri = PD.recipeItems[item]
	if not ri then return true end
	if (ri[6] or 0) > 0 and not HasSpell(ri[6]) then return false end
	if (ri[4] or 0) > 0 and (ri[5] or 0) > 0 and not RepReached(ri[4], ri[5]) then return false end
	return true
end
PR.ItemOK = ItemOK
local function SpecOK(r)
	if Known(r.s) then return true end
	if #r.items > 0 then
		-- (o instrutor do Forever já mostrou que ensina: não precisa do pergaminho)
		local td = TrainerData(r.line)
		if td and type(td[r.s]) == "table" then return true end
		for _, it in ipairs(r.items) do
			if ItemOK(it) then return true end
		end
		return false
	end
	local ct = PD.train[r.s]
	if not (ct and ct[4]) then return true end
	local ids = PR.TrainerIds(r.line, r)
	if not (ids and ids[1] and PR.SPEC_SPELL[ids[1]]) then return true end
	if specCache[ct[4]] ~= nil then return specCache[ct[4]] end
	local ok = false
	for _, id in ipairs(ids) do
		if HasSpell(PR.SPEC_SPELL[id]) then ok = true break end
	end
	if not ok then
		for _, o in ipairs(Recipes(r.line)) do
			local t = PD.train[o.s]
			if t and t[4] == ct[4] and Known(o.s) then ok = true break end
		end
	end
	specCache[ct[4]] = ok
	return ok
end
PR.SpecOK = SpecOK

-- o instrutor recusou: anota a perícia da profissão que ele ensina
function PR.NoteRefusal(id)
	if type(id) ~= "number" then return false end
	for line, info in pairs(PR.Mine()) do
		for _, r in ipairs(Recipes(line)) do
			local ids = PD.train[r.s] and PD.train[r.s][4] and PR.TrainerIds(line, r)
			if ids then
				for _, t in ipairs(ids) do
					if t == id then
						CharTable("refused")[id] = info.rank
						return true
					end
				end
			end
		end
	end
	return false
end

-- nível para aprender (0 = já sabe), e se é estimado
local function LearnLevel(r)
	if Known(r.s) then return 0, false end
	if PR.SPECIAL[r.s] then return PR.SPECIAL[r.s][1], false end
	if r.flags % 4 >= 2 then return 1, false end
	local td = TrainerData(r.line)
	if td and type(td[r.s]) == "table" then return td[r.s][1] or 1, false end
	local ct = PD.train[r.s]
	if ct and r.itemLearn == 0 then
		local lv = math.max(1, ct[1])
		local gate, est = TrainerGate(r)
		if gate and gate > lv then return gate, est end
		return lv, false
	end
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
	if PR.SPECIAL[r.s] then return "trainer", nil, 0 end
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
		if not ItemOK(it) then
			cost = nil -- (pede especialização ou reputação que você não tem)
		elseif Count(it) > 0 then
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
		if r.g > from and r.flags % 2 == 0 and not excl[r.s] and ClassOK(r) and SpecOK(r) then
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
	wipe(specCache)
end

------------------------------------------------------------------------
-- Ganhar ouro: o que dá lucro fazer com a profissão (material comprado agora
-- contra o que o item rende no leilão, já sem os 5%).
-- Cuidados com preço furado:
--   * usa o preço de mercado (15% mais baratos das unidades), não o menor anúncio;
--   * se subiu muito acima do preço de costume (3 dias ou mais), vale o de costume;
--   * com menos de 3 vendedores, preço velho, material sem preço ou lucro bom
--     demais com pouca gente vendendo, vai para "Preço duvidoso", fora da lista.
------------------------------------------------------------------------
PR.GOLD = { SELLERS = 3, OLD = 48 * 3600, SPIKE = 1.5, TOO_GOOD = 5, TOO_GOOD_SELLERS = 5, MIN = 100, MARGIN = 0.05 }

-- Bancadas que nenhuma cidade tem: são itens de acampamento, feitos por jogadores, postos
-- perto de uma fogueira e gastos ao colocar. [lugar que a receita pede] = item
PR.STATION = {
	[2264] = 279945, -- Máquina de Costura
	[2249] = 279941, -- Cavalete de Curtimento
	[2250] = 279943, -- Roca
	[2265] = 279959, -- Tear
	[2261] = 279955, -- Forja Mestre
}

-- ["id:123"] = true: o que as suas profissões fazem e usam (o histórico de preço guarda)
function PR.GoldWatch()
	local now = GetTime and GetTime() or 0
	if PR.goldWatch and now - PR.goldWatchAt < 60 then return PR.goldWatch end
	local set = {}
	for line in pairs(PR.Mine()) do
		-- (a coleta: o preço de costume do que você pega)
		local g = PR.GATHER[PR.GatherKind(line) or ""]
		for _, e in ipairs(g and g.list or {}) do set["id:" .. e[1]] = true end
		if PD.recipes[line] then
			for _, r in ipairs(Recipes(line)) do
				if r.out > 0 then
					set["id:" .. r.out] = true
					for _, rg in ipairs(r.reag) do set["id:" .. rg[1]] = true end
					if PR.STATION[r.focus] then set["id:" .. PR.STATION[r.focus]] = true end
				end
			end
		end
	end
	PR.goldWatch, PR.goldWatchAt = set, now
	return set
end

-- mostrar "Ganhar ouro" nesta profissão? A sua escolha; sem ela, só no nível máximo
function PR.GoldOn(line, skill)
	if not PR.Mine()[line] then return false end
	local v = CharTable("gold")[line]
	if v == nil then return (skill or 0) >= PR.MAX end
	return v and true or false
end
function PR.SetGold(line, v) CharTable("gold")[line] = v and true or false end

-- a conta de uma receita (com PR.useMarket ligado); nil = sem preço ou sem lucro
local function GoldEntry(r, q, always)
	local G = PR.GOLD
	local e = { r = r, mats = {}, cost = 0, sellers = q.s, units = q.q, t = q.t }
	for _, rg in ipairs(r.reag) do
		local p, how, via = UnitPrice(rg[1])
		if how == "guess" then e.why, e.whyItem = "nomat", rg[1] end
		e.mats[#e.mats + 1] = { id = rg[1], q = rg[2], p = p, how = how, via = via }
		e.cost = e.cost + p * rg[2]
	end
	-- a bancada entra inteira no custo (a conta é de UM item feito; fazendo vários seguidos
	-- com a mesma, sobra mais). Sem preço dela, fica de fora e a conta avisa
	local st = PR.STATION[r.focus]
	if st then
		local p, how, via = UnitPrice(st)
		if how == "guess" then e.noStation = st
		else
			e.station = st
			e.mats[#e.mats + 1] = { id = st, q = 1, p = p, how = how, via = via }
			e.cost = e.cost + p
		end
	end
	e.sale = q.m
	if (q.days or 0) >= 3 and q.med and q.m > q.med * G.SPIKE then e.sale, e.spike = q.med, q.m end
	e.profit = e.sale * r.n * 0.95 - e.cost
	if not always and e.profit < math.max(G.MIN, e.cost * G.MARGIN) then return nil end
	-- subindo ou descendo: a venda e o material (só o que se compra no leilão varia)
	local AH = NS.Leilao
	if AH.Change then
		e.salePct, e.saleBase = AH.Change(r.out)
		local was, any = 0, false
		for _, m in ipairs(e.mats) do
			local base
			if m.how == "ah" then m.pct, base = AH.Change(m.id) end
			if base then any = true end
			was = was + (base or m.p) * m.q
		end
		if any and was > 0 then e.costPct = (e.cost - was) / was end
	end
	if e.why then return e end
	if not q.s then e.why = "count"
	elseif ((time and time()) or 0) - q.t > G.OLD then e.why = "old"
	elseif q.s < G.SELLERS then e.why = "few"
	elseif e.sale * r.n > e.cost * G.TOO_GOOD and q.s < G.TOO_GOOD_SELLERS then e.why = "good" end
	return e
end

PR.GoldEntry = GoldEntry

-- { know = {}, learn = {}, doubt = {}, priced = quantos com preço, counted = quantos com contagem }
function PR.GoldList(line)
	local now = GetTime and GetTime() or 0
	PR.goldCache = PR.goldCache or {}
	local c = PR.goldCache[line]
	if c and c.v == (PR.version or 0) and now - c.at < 10 then return c end
	c = { line = line, v = PR.version or 0, at = now, know = {}, learn = {}, doubt = {}, priced = 0, counted = 0 }
	local AH = NS.Leilao
	if not (AH and AH.Quote) then return c end
	local all = {}
	priceCache, PR.useMarket = {}, true
	local ok, err = pcall(function()
		for _, r in ipairs(Recipes(line)) do
			local q = r.out > 0 and #r.reag > 0 and ClassOK(r) and AH.Quote(r.out)
			if q then
				c.priced = c.priced + 1
				if q.s then c.counted = c.counted + 1 end
				all[#all + 1] = GoldEntry(r, q)
			end
		end
	end)
	priceCache, PR.useMarket = nil, nil
	if not ok then c.err = err end
	for _, e in ipairs(all) do
		local r = e.r
		e.known = Known(r.s) or r.flags % 4 >= 2
		e.score = e.profit
		local list = c.know
		if not e.known then
			list = c.learn
			e.lv, e.est = LearnLevel(r)
			if not SpecOK(r) then
				e.how = "blocked"
			else
				local how, item, lcost = HowToGet(r)
				e.how, e.item, e.lcost = how or "drop", item, lcost or 0
			end
			-- (a receita também custa: conta como dividida em 10 vendas; a que não dá
			-- para comprar nem aprender agora vem depois das que dão)
			e.score = e.profit - (e.lcost or 0) / 10
			if e.how == "blocked" or e.how == "drop" then e.later = true end
			if (e.lv or 0) > PR.MAX then list = nil end
		end
		if list then
			if e.why then list = c.doubt end
			list[#list + 1] = e
		end
	end
	for _, list in ipairs({ c.know, c.learn, c.doubt }) do
		table.sort(list, function(a, b)
			if (a.later or false) ~= (b.later or false) then return not a.later end
			if a.score ~= b.score then return a.score > b.score end
			return a.r.s < b.r.s
		end)
	end
	PR.goldCache[line] = c
	return c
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
	local srcs = line and PR.RANK_SRC[line]
	for i, rk in ipairs(RANKS) do
		local src = srcs and srcs[rk.cap]
		if src and to > rk.cap and (cap or 0) <= rk.cap then
			out[#out + 1] = { cap = rk.cap, key = rk.key, need = src.need or rk.need, lvl = src.lvl or rk.lvl,
				est = src.lvl == nil, src = src }
		elseif to > rk.cap and (cap or 0) <= rk.cap then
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
	elseif cap and line and PR.RANK_SRC[line] and PR.RANK_SRC[line][cap] then
		return PR.RANK_SRC[line][cap].ids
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
		local ids, spec = {}, {}
		for id in txt:gmatch("%d+") do
			id = tonumber(id)
			if PR.SPEC_SPELL[id] then spec[#spec + 1] = id else ids[#ids + 1] = id end
		end
		-- (instrutor de especialização só se a receita for só dele)
		if #ids == 0 then ids = spec end
		idsCache[set] = ids
	end
	return idsCache[set]
end

-- leva até o instrutor: o que ensina essa receita/grau (o mais perto; se só tiver
-- em outro continente, a seta leva até lá); sem saber quem, o de profissão mais perto
function PR.GoTrainer(line, r, cap)
	local T = NS.Travel
	local F = T and T.Find
	-- instrutor especial (Poções Descoloridas): direto até ele
	local sp = r and PR.SpecialSpot(r)
	if sp and T and T.Go then
		return T:Go({ map = sp.map, x = sp.x, y = sp.y, label = string.format(L.PROF_TRAINER_OF, PR.Name(line)) .. ": " .. sp.name })
	end
	local ids = PR.OpenIds(PR.TrainerIds(line, r, cap), line)
	if ids and #ids > 0 and F and F.GoIds then
		local src = not r and cap and PR.RANK_SRC[line] and PR.RANK_SRC[line][cap]
		local label = src and PR.GateSrcName(src) or string.format(L.PROF_TRAINER_OF, PR.Name(line))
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
	return GoIds(PR.OpenIds(F.Ids(kind, line), line), string.format(L.PROF_TRAINER_OF, PR.Name(line)))
end
function PR.GoVendor(item)
	local s = PR.Sources(item)
	if not (s and #s.vendors > 0) then NS.Print(L.PROF_NO_VENDOR) return false end
	local T = NS.Travel
	local F = T and T.Find
	local spots = PR.VendorSpots(item)
	local label = PR.ItemName(item)
	local ids = s.vendors
	if F and F.NearestOf then
		-- o Questie já errou neste item: só os confirmados, se tem um neste continente.
		-- Senão, todos menos os que estavam sem ele quando foram abertos.
		if s.wrong > 0 and #spots > 0 and F.NearestOf({}, nil, spots) then
			ids = {}
		else
			local ok = {}
			for _, npc in ipairs(ids) do if not PR.VendorLacks(npc, item) then ok[#ok + 1] = npc end end
			if #ok > 0 and #ok < #ids and F.NearestOf(ok, nil, spots) then ids = ok end
		end
	end
	-- neste continente não tem quem venda: a seta leva até o de outro continente
	-- (o guia de viagem planeja o barco/voo até lá)
	if F and F.NearestOf and T.Go and not F.NearestOf(ids, nil, spots) then
		local spot = spots[1] or PR.TrainerSpot(s.vendors)
		if spot and spot.map then
			return T:Go({ map = spot.map, x = spot.x, y = spot.y, label = (label or "?") .. ": " .. (spot.name or "?") })
		end
	end
	if #spots > 0 and F and F.GoIds then return F.GoIds(ids, label, nil, spots) end
	return GoIds(ids, label)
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
		-- (o instrutor especial não conta: ensina poucas receitas até nível alto, e o
		-- "até onde ele ensina" faria as do instrutor normal parecerem não ser de instrutor)
		if m.f.req > mx and not PR.SPECIAL[m.r.s] then mx = m.f.req end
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
function PR.WipeWhere() wipe(whereCache) end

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
	if w.vendor then
		local here = NS.Map and NS.Map.ContinentOf and C_Map and C_Map.GetBestMapForUnit
			and NS.Map.ContinentOf(C_Map.GetBestMapForUnit("player"))
		local all, late = {}, {}
		for _, npc in ipairs(PR.Sources(id).vendors) do
			local rec = PR.VendorRec(npc)
			table.insert(rec and rec.i[id] and all or late, npc)
		end
		for _, npc in ipairs(late) do all[#all + 1] = npc end
		for i, npc in ipairs(all) do
			if i > 30 then break end
			-- (anotado no Forever: nome, mapa e estoque de verdade; senão, o do Questie)
			local rec = PR.VendorRec(npc)
			local e = rec and type(rec.i[id]) == "table" and rec.i[id] or nil
			local name, zmap
			if rec then name, zmap = rec.n, rec.m end
			if (not name or not zmap) and QDB and QDB.QueryNPCSingle then
				if not name then
					local okN, n = pcall(QDB.QueryNPCSingle, npc, "name")
					name = okN and type(n) == "string" and n or nil
				end
				if not zmap then
					local c1 = {}
					SpawnZones({ npc }, false, c1, 1)
					zmap = SortedZones(c1)[1]
				end
			end
			w.vendors[#w.vendors + 1] = { id = npc, name = name or "?", map = zmap,
				stock = e and tonumber(e[2]) or nil, seen = e and 1 or PR.VendorLacks(npc, id) and -1 or 0,
				near = (here and zmap and NS.Map.ContinentOf(zmap) == here) and 1 or 0 }
		end
		table.sort(w.vendors, function(a, b)
			if a.near ~= b.near then return a.near > b.near end
			if a.seen ~= b.seen then return a.seen > b.seen end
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
		local vp = PR.VendorPrice(id) or (it and (it[1] or 0) > 0 and it[1]) or nil
		if vp then tt:AddLine(string.format(L.PROF_W_VENDOR_EACH, Money(vp)), 0.9, 0.9, 0.9) end
		if PR.VendorLimited(id) then tt:AddLine(L.PROF_W_LIMITED_TT, 1, 0.6, 0.25, true) end
		if #w.vendors > 0 then
			tt:AddLine(" ")
			tt:AddLine(L.PROF_W_VENDORS, 1, 0.82, 0)
			for i = 1, math.min(5, #w.vendors) do
				local v = w.vendors[i]
				-- (estoque: só de quem já foi aberto no Forever; os outros, só o Questie diz)
				local st = ""
				if v.stock then
					st = v.stock < 0 and (" · |cff6fd36a" .. L.PROF_W_STOCK_INF .. "|r")
						or (" · |cffff9a40" .. string.format(L.PROF_W_STOCK_LIM, v.stock) .. "|r")
				elseif v.seen < 0 then st = " · |cffff9a40" .. L.PROF_W_SOLDOUT .. "|r"
				else st = " · |cff808080" .. L.PROF_W_UNSEEN .. "|r" end
				tt:AddDoubleLine("  " .. v.name, (v.map and ZName(v.map) or "") .. st, 1, 1, 1, 0.6, 0.6, 0.6)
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
	-- também na Feira de Negraluna (não conta no preço)
	local who = PR.FaireSeller(id)
	local f = who and PR.Faire()
	if f then
		tt:AddLine(" ")
		tt:AddLine(string.format(L.PROF_FAIRE, who), 1, 0.82, 0, true)
		tt:AddLine(PR.FaireText(f), f.open and 0.45 or 0.7, f.open and 0.85 or 0.7, f.open and 0.45 or 0.7, true)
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
	local who = w.kind == "none" and PR.FaireSeller(id)
	local f = who and PR.Faire()
	if f then
		if f.open and T and T.Go then return T:Go({ map = f.map, x = f.x, y = f.y, label = (name or "?") .. ": " .. who }) end
		NS.Print(string.format(L.PROF_FAIRE_GO, name or "?", who) .. " " .. PR.FaireText(f))
		return false
	end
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
------------------------------------------------------------------------
-- Coleta no nível máximo: não há mais o que subir, então mostra o que dá ouro.
-- Esfolar: as zonas onde cada bicho rende mais (tudo o que ele dá x preço do
-- leilão). Ervas e minérios: os que valem mais.
------------------------------------------------------------------------
function PR.GatherMaxed(kind)
	local M = NS.Map
	local S = kind ~= "fish" and M and M.GatherSkill and M.GatherSkill(kind)
	return S and S >= PR.MAX and S or nil
end

-- quanto você recebe por um: preço de mercado sem os 5% (o de costume, se hoje está em
-- pico). nil = sem preço, ou quase ninguém vendendo (preço que não dá para confiar)
function PR.GatherPrice(id)
	local AH = NS.Leilao
	local q = AH and AH.Quote and AH.Quote(id)
	if not q or (q.s and q.s < PR.GOLD.SELLERS) then return nil end
	local m = q.m
	if (q.days or 0) >= 3 and q.med and m > q.med * PR.GOLD.SPIKE then m = q.med end
	return m * 0.95, q.t
end

local SKIN = { NEAR = 0.8, ELITE = 1.5, MIN = 10, MINELITE = 3, SHOW = 4, CACHE = 60 }
PR.SKIN = SKIN
-- D.skinMobs -> { { id, lo, hi, rank, items = { { item, quantidade } } } }
function PR.SkinMobs()
	if PR.skinMobs then return PR.skinMobs end
	local out = {}
	for line in (PD.skinMobs or ""):gmatch("[^\r\n]+") do
		local id, lo, hi, rank, rest = line:match("^(%d+) (%d+) (%d+) (%d+) (.+)$")
		if id then
			local m = { id = tonumber(id), lo = tonumber(lo), hi = tonumber(hi), rank = tonumber(rank), items = {} }
			for it, q in rest:gmatch("(%d+):([%d%.]+)") do m.items[#m.items + 1] = { tonumber(it), tonumber(q) } end
			out[#out + 1] = m
		end
	end
	PR.skinMobs = out
	return out
end

-- onde o bicho vive, nome e nível (Questie: os do Forever); false = sem Questie
function PR.SkinMobInfo(m)
	if m.zones then return true end
	local QDB = Mod("QuestieDB")
	local q = QDB and QDB.QueryNPCSingle
	if not q then return false end
	local function Get(k)
		local ok, v = pcall(q, m.id, k)
		return ok and v or nil
	end
	local name = Get("name")
	if type(name) ~= "string" then return false end
	m.name = name
	m.lo, m.hi = tonumber(Get("minLevel")) or m.lo, tonumber(Get("maxLevel")) or m.hi
	m.rank = tonumber(Get("rank")) or m.rank
	local zones = {}
	local friend = false
	if QDB.IsFriendlyToPlayer then
		local ok, v = pcall(QDB.IsFriendlyToPlayer, Get("friendlyToFaction"))
		friend = ok and v and true or false
	end
	if not friend then SpawnZones({ m.id }, false, zones, 1) end
	m.zones = zones
	return true
end

-- { list = as zonas para mostrar, zones = [mapa] = zona, t = quando os preços foram vistos }
-- zona = { map, v = ouro médio por bicho, n = quantos no mapa, elite, icon = item, mobs = { { m, v, n } } }
function PR.SkinGold()
	local S = PR.GatherMaxed("skin")
	if not S then return nil end
	local now = GetTime and GetTime() or 0
	local c = PR.skinGold
	local _, t = PR.GatherPrice(8170)
	if c and c.S == S and c.t == t and now - c.at < SKIN.CACHE then return c end
	c = { S = S, t = t, at = now, list = {}, zones = {}, asked = 0 }
	local okL, lv = pcall(UnitLevel, "player")
	local top = math.min(math.floor(S / 5), (okL and tonumber(lv) or 60) + 2)
	local price, normal, elite = {}, {}, {}
	for _, m in ipairs(PR.SkinMobs()) do
		local v = 0
		for _, e in ipairs(m.items) do
			if price[e[1]] == nil then price[e[1]] = PR.GatherPrice(e[1]) or 0 end
			v = v + price[e[1]] * e[2]
		end
		if v > 0 and m.hi <= top then table.insert(m.rank == 0 and normal or elite, { m = m, v = v }) end
	end
	c.price = price
	local function ByValue(a, b) if a.v ~= b.v then return a.v > b.v end return a.m.id < b.m.id end
	table.sort(normal, ByValue)
	table.sort(elite, ByValue)
	-- do que vale mais para o que vale menos; para quando já há zonas de sobra (cada
	-- bicho novo é uma consulta ao Questie, uma vez só)
	local function Collect(list, isElite, min, want, floor)
		local zones, good, last = {}, 0, nil
		for _, e in ipairs(list) do
			if e.v < floor or (good >= want and e.v < last * SKIN.NEAR) then break end
			c.asked = c.asked + 1
			if PR.SkinMobInfo(e.m) and e.m.hi <= top and (e.m.rank ~= 0) == isElite and e.m.rank < 2 then
				for map, n in pairs(e.m.zones) do
					local z = zones[map]
					if not z and n >= 3 then
						z = { map = map, best = e.v, n = 0, sum = 0, mobs = {}, elite = isElite }
						zones[map] = z
					end
					if z and e.v >= z.best * SKIN.NEAR then
						z.mobs[#z.mobs + 1] = { m = e.m, v = e.v, n = n }
						z.sum = z.sum + e.v * n
						local was = z.n
						z.n = was + n
						if was < min and z.n >= min then
							good = good + 1
							if good <= want then last = e.v end
						end
					end
				end
			end
		end
		local out = {}
		for _, z in pairs(zones) do
			if z.n >= min then
				z.v = z.sum / z.n
				out[#out + 1] = z
			end
		end
		table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.map < b.map end)
		return out
	end
	local a = Collect(normal, false, SKIN.MIN, SKIN.SHOW, 0)
	-- elite só se valer bem mais que os comuns (são poucos, duros e disputados)
	local b = Collect(elite, true, SKIN.MINELITE, 1, a[1] and a[1].v * SKIN.ELITE or 0)
	for i, z in ipairs(a) do
		c.zones[z.map] = z
		if i <= SKIN.SHOW then c.list[#c.list + 1] = z end
	end
	local shown = false
	for _, z in ipairs(b) do
		if not c.zones[z.map] then
			c.zones[z.map] = z
			if not shown then c.list[#c.list + 1], shown = z, true end
		end
	end
	-- a cara da zona: o que ela tem de especial (se pesa na conta), senão o que mais vale
	for _, z in pairs(c.zones) do
		table.sort(z.mobs, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.m.id < y.m.id end)
		local per = {}
		for _, e in ipairs(z.mobs) do
			for _, it in ipairs(e.m.items) do per[it[1]] = (per[it[1]] or 0) + it[2] * e.n / z.n end
		end
		z.items = {}
		for id, q in pairs(per) do z.items[#z.items + 1] = { id = id, q = q, v = q * (price[id] or 0) } end
		table.sort(z.items, function(x, y) if x.v ~= y.v then return x.v > y.v end return x.id < y.id end)
		z.icon = z.items[1].id
		for _, it in ipairs(z.items) do
			if it.id ~= 8170 and it.id ~= 4304 and it.v >= z.v * 0.25 then z.icon = it.id break end
		end
	end
	PR.skinGold = c
	return c
end
function PR.SkinZone(map)
	local c = PR.SkinGold()
	return c and c.zones[map] or nil
end

-- ouro redondo (a conta é uma média: cobre não diz nada)
function PR.AboutMoney(v) return PR.MoneyShort(v >= 100 and math.floor(v / 100 + 0.5) * 100 or v) end

-- "66 bichos · Urso Tal"
function PR.SkinSub(z)
	local s = string.format(L.GATHER_MOBS, z.n) .. " · " .. z.mobs[1].m.name
	return z.elite and ("|cffffd100" .. L.GATHER_ELITE .. "|r · " .. s) or s
end

-- os pontos dos bichos no mapa da zona (0..1)
function PR.SkinSpots(map)
	local z = PR.SkinZone(map)
	if not z then return {} end
	if z.spots then return z.spots end
	local out = {}
	local QDB = Mod("QuestieDB")
	local q = QDB and QDB.QueryNPCSingle
	for _, e in ipairs(q and z.mobs or {}) do
		local ok, spawns = pcall(q, e.m.id, "spawns")
		for zone, pts in pairs(ok and type(spawns) == "table" and spawns or {}) do
			if type(zone) == "number" and type(pts) == "table" and ZoneMapOf(zone) == map then
				for _, pt in ipairs(pts) do
					if #out < 150 and type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number" and pt[1] >= 0 then
						out[#out + 1] = { pt[1] / 100, pt[2] / 100 }
					end
				end
			end
		end
	end
	z.spots = out
	return out
end

-- a seta: até onde há mais bichos juntos (serve também vindo do outro continente)
function PR.SkinGo(map)
	local T, M = NS.Travel, NS.Map
	if not (T and T.Go) then return end
	local pts, best, most = PR.SkinSpots(map), nil, -1
	for _, a in ipairs(pts) do
		local n = 0
		for _, b in ipairs(pts) do
			local dx, dy = a[1] - b[1], a[2] - b[2]
			if dx * dx + dy * dy < 0.0049 then n = n + 1 end
		end
		if n > most then best, most = a, n end
	end
	local z = PR.SkinZone(map)
	local name = M and M.ZoneName and M.ZoneName(map) or tostring(map)
	pcall(T.Go, T, { map = map, x = best and best[1] or 0.5, y = best and best[2] or 0.5,
		label = z and (name .. ": " .. z.mobs[1].m.name) or name })
end

function PR.SkinTip(tt, map)
	local z = PR.SkinZone(map)
	local M = NS.Map
	tt:AddLine(M and M.ZoneName and M.ZoneName(map) or tostring(map), 1, 0.82, 0)
	if not z then return end
	tt:AddLine(L.GATHER_TEN, 0.75, 0.75, 0.75, true)
	for _, it in ipairs(z.items) do
		local n = math.floor(it.q * 10 + 0.5)
		if n >= 1 then
			tt:AddDoubleLine(n .. " " .. PR.ItemName(it.id), it.v > 0 and PR.AboutMoney(it.v * 10) or L.GATHER_NOPRICE, 1, 1, 1, 1, 1, 1)
		end
	end
	tt:AddDoubleLine(L.GATHER_TOTAL, PR.AboutMoney(z.v * 10), 0.45, 0.85, 0.45, 0.45, 0.85, 0.45)
	tt:AddLine(" ")
	for i, e in ipairs(z.mobs) do
		if i > 5 then break end
		local lv = e.m.lo ~= e.m.hi and (e.m.lo .. "-" .. e.m.hi) or tostring(e.m.hi)
		tt:AddDoubleLine(e.m.name .. " (" .. lv .. ")", "x" .. e.n, 1, 1, 1, 0.7, 0.7, 0.7)
	end
	if z.elite then tt:AddLine(L.GATHER_ELITE_TT, 1, 0.6, 0.4, true) end
	tt:AddLine(" ")
	tt:AddLine(L.GATHER_SRC, 0.6, 0.6, 0.6, true)
end

-- ervas e minérios (e couros, sem o Questie): os que valem mais. { { id, v } }, quando
function PR.GatherItems(kind)
	local g = PR.GATHER[kind]
	local out, seen = {}, nil
	for _, e in ipairs(g and g.list or {}) do
		local v, t = PR.GatherPrice(e[1])
		if v and #PR.Where(e[1]).zones > 0 then out[#out + 1] = { id = e[1], v = v, t = t } end
	end
	table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.id < b.id end)
	for i = #out, 6, -1 do out[i] = nil end
	if out[1] then seen = out[1].t end
	return out, seen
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

-- pergaminho da receita: o preço (com de onde) e o clique, como um material
function PR.ScrollCostText(st)
	local id = st.item
	if not id or Count(id) > 0 or (st.lcost or 0) <= 0 then return "" end
	local p = AHPrice(id)
	local src = (p and p <= st.lcost) and L.PROF_SRC_ah or L.PROF_SRC_vendor
	return src .. "  " .. Money(st.lcost)
end
function PR.ScrollClick(id)
	local ahf = rawget(_G, "AuctionHouseFrame")
	if ahf and ahf:IsShown() then return PR.SearchAH(PR.ItemName(id)) end
	if PR.BagCount(id) > 0 then return end
	if Count(id) > 0 then NS.Print(L.PROF_SCROLL_BANK) return end
	if PR.VendorSells(id) then return PR.GoVendor(id) end
	NS.Print(L.PROF_SCROLL_AH)
end
function PR.ScrollTip(tt, id)
	tt:AddLine(PR.ItemName(id), 1, 0.82, 0)
	PR.WhereTip(tt, id)
	tt:AddLine(" ")
	tt:AddLine(L.PROF_SCROLL_CLICK, 0.6, 0.6, 0.6, true)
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
	local sp = PR.SpecialSpot(st.r)
	if sp then return string.format(L.PROF_LEARN_TRAINER_AT, sp.name, ZName(sp.map), lv) .. cost, "trainer" end
	local ids = PR.OpenIds(PR.TrainerIds(st.r.line, st.r), st.r.line)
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

-- dinheiro curto: sem cobre acima de 1 de ouro, sem prata acima de 100
function PR.MoneyShort(c)
	c = math.floor((c or 0) + 0.5)
	if c >= 1000000 then c = math.floor(c / 10000 + 0.5) * 10000
	elseif c >= 10000 then c = math.floor(c / 100 + 0.5) * 100 end
	return Money(c)
end

-- como conseguir uma receita que você não tem: texto e o que o botão faz
-- (texto, "trainer" | "vendor" | "scroll" | "drop" | nil, o pergaminho)
function PR.GoldHow(e)
	local r = e.r
	if e.how == "trainer" then
		return PR.LearnText({ r = r, how = "trainer", lv = e.lv, est = e.est, lcost = e.lcost }), "trainer"
	end
	if e.how == "item" then
		local txt = PR.LearnText({ r = r, how = "item", item = e.item, lv = e.lv, lcost = e.lcost })
		return txt, (PR.VendorSells(e.item) and Count(e.item) == 0) and "vendor" or "scroll", e.item
	end
	if e.how == "blocked" then
		local it = r.items[1]
		local ri = it and PD.recipeItems[it]
		local spec = ri and (ri[6] or 0) > 0 and not HasSpell(ri[6]) and ri[6]
		if not it then
			local ids = PR.TrainerIds(r.line, r)
			spec = ids and ids[1] and PR.SPEC_SPELL[ids[1]]
		end
		if spec then return string.format(L.GOLD_NEED_SPEC, PR.SpellName(spec)), nil, it end
		if ri and (ri[4] or 0) > 0 then
			local name
			local R = C_Reputation
			if R and R.GetFactionDataByID then
				local ok, v = pcall(R.GetFactionDataByID, ri[4])
				name = ok and type(v) == "table" and v.name or nil
			elseif rawget(_G, "GetFactionInfoByID") then
				local ok, n = pcall(GetFactionInfoByID, ri[4])
				name = ok and n or nil
			end
			local stand = rawget(_G, "FACTION_STANDING_LABEL" .. ((ri[5] or 0) + 1)) or "?"
			if type(name) ~= "string" or IsSecret(name) then return string.format(L.GOLD_NEED_REP0, stand), "vendor", it end
			return string.format(L.GOLD_NEED_REP, stand, name), "vendor", it
		end
		return L.GOLD_NO_WAY, nil, it
	end
	-- só cai de monstro ou missão: o que o Questie souber
	local it = r.items[1]
	if not it then return L.GOLD_NO_WAY, nil end
	return PR.ItemName(it) .. ": " .. PR.WhereText(it), "drop", it
end
function PR.GoldGo(e)
	local _, act, it = PR.GoldHow(e)
	if act == "trainer" then return PR.GoTrainer(e.r.line, e.r) end
	if act == "vendor" then return PR.GoVendor(it) end
	if act == "scroll" then return PR.ScrollClick(it) end
	if act == "drop" then return PR.WhereGo(it) end
end
-- por que o preço é duvidoso
function PR.GoldWhy(e)
	if e.why == "nomat" then return string.format(L.GOLD_WHY_nomat, PR.ItemName(e.whyItem)) end
	if e.why == "few" or e.why == "good" then return string.format(L["GOLD_WHY_" .. e.why], e.sellers or 0) end
	return e.why and L["GOLD_WHY_" .. e.why] or nil
end
-- a bancada de acampamento que a receita pede: o aviso (nil = não pede)
function PR.GoldStation(e)
	local id = e.station or e.noStation
	if not id then return nil end
	return string.format(e.station and L.GOLD_STATION or L.GOLD_STATION_NOPRICE, PR.ItemName(id)), id
end
-- sem lista: por quê (nil = tem lista)
function PR.GoldEmpty(g)
	if g.priced == 0 then return L.GOLD_NOSCAN end
	if g.counted == 0 then return L.GOLD_NOCOUNT end
	if #g.know == 0 and #g.learn == 0 then return L.GOLD_NONE end
end

-- a parte de baixo da página (opções): igual na rota e em "Ganhar ouro"
function PR.ViewTail(v, y)
	y = y + 16
	if v.optMini then
		v.optMini:ClearAllPoints(); v.optMini:SetPoint("TOPLEFT", 0, -y)
		v.optHelp:ClearAllPoints(); v.optHelp:SetPoint("TOPLEFT", 330, -y)
		y = y + 30
		if v.optFish then
			v.optFish:ClearAllPoints(); v.optFish:SetPoint("TOPLEFT", 0, -y)
			y = y + 44
		end
	end
	v.endMark:ClearAllPoints()
	v.endMark:SetPoint("TOPLEFT", 0, -(y + 10))
	v.height = y + 10
	if v.after then v.after(v) end
end

-- "Ganhar ouro" na janela: o que você já sabe fazer, o que vale aprender e, fechado
-- embaixo, o que tem preço duvidoso. Clique abre a conta.
function PR.GoldView(v, line, y)
	local body, VW = v.body, v.W
	v.warn:Hide(); v.unex:Hide()
	v.shopTitle:SetText("")
	for _, l in ipairs(v.shop) do l:Hide() end
	local g = PR.GoldList(line)
	v.sum:SetText(string.format(L.GOLD_TITLE, PR.Name(line)))
	v.sum:ClearAllPoints(); v.sum:SetPoint("TOPLEFT", 0, -y)
	y = y + 22
	v.money:SetText(PR.GoldEmpty(g) or L.GOLD_NOTE)
	v.money:ClearAllPoints(); v.money:SetPoint("TOPLEFT", 0, -y)
	v.money:SetWidth(VW); v.money:Show()
	y = y + (v.money:GetStringHeight() or 12) + 4
	local AH = NS.Leilao
	local last = AH and AH.LastScan and AH.LastScan()
	v.sub:SetText(last and string.format(L.PROF_PRICES_AH, AH.Ago and AH.Ago(last) or "?") or "")
	v.sub:ClearAllPoints(); v.sub:SetPoint("TOPLEFT", 0, -y)
	y = y + 26
	v.open = v.open or {}
	local ri = 0
	local function Row()
		ri = ri + 1
		local r = v.rows[ri]
		if not r then r = NewRow(body); v.rows[ri] = r end
		if v.dets[ri] then v.dets[ri]:Hide() end
		r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetWidth(VW); r:Show()
		r.bg:SetColorTexture(1, 1, 1, 0)
		r.icon:SetTexture(nil); r.icon:SetDesaturated(false)
		r.mark:SetText(""); r.name:SetText(""); r.range:SetText(""); r.count:SetText(""); r.cost:SetText("")
		r:SetScript("OnClick", nil); r:SetScript("OnEnter", nil); r:SetScript("OnLeave", nil)
		y = y + ROW_H
		return r
	end
	local function Detail(e, idx)
		local det = v.dets[idx]
		if not det then det = DetailBox(body); v.dets[idx] = det end
		det:ClearAllPoints(); det:SetPoint("TOPLEFT", 0, -y); det:SetWidth(VW); det:Show()
		for _, l in ipairs(det.lines) do l:Hide() end
		for _, b in ipairs(det.buttons) do b:Hide() end
		local dy, li = 6, 0
		local function Line(icon, text, right, click, tip)
			li = li + 1
			local l = DLine(det, li)
			l:ClearAllPoints()
			l:SetPoint("TOPLEFT", 44, -dy); l:SetPoint("RIGHT", det, "RIGHT", -12, 0)
			l.icon:SetTexture(icon); l.text:SetText(text); l.right:SetText(right or "")
			l:SetScript("OnClick", click)
			l:SetScript("OnEnter", nil); l:SetScript("OnLeave", nil)
			if tip then Tip(l, tip) end
			l:Show()
			dy = dy + 18
		end
		local why = PR.GoldWhy(e)
		if why then Line("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew", "|cffff9a40" .. why .. "|r") end
		local act
		if not e.known then
			local txt, a, it = PR.GoldHow(e)
			act = a
			Line(it and PR.ItemIcon(it) or "Interface\\Icons\\INV_Misc_Book_09", txt, nil,
				it and function() PR.ScrollClick(it) end or nil, it and function(tt) PR.ScrollTip(tt, it) end or nil)
			if (e.lcost or 0) > 0 then
				Line("Interface\\Icons\\INV_Misc_Coin_01", string.format(L.GOLD_RECIPE, math.max(1, math.ceil(e.lcost / e.profit))),
					PR.MoneyShort(e.lcost))
			end
		end
		-- a conta: material, venda, lucro
		for _, m in ipairs(e.mats) do
			local id = m.id
			local src = L["PROF_SRC_" .. m.how] or ""
			if m.how == "make" and m.via then src = string.format(L.PROF_SRC_make, PR.RecipeName(m.via)) end
			local have = Count(id)
			Line(PR.ItemIcon(id), string.format("%s  |cff%s%d/%d|r", PR.ItemName(id), have >= m.q and "6fd36a" or "ff7a5a", have, m.q),
				src .. "  " .. PR.MoneyShort(m.p * m.q), function() PR.WhereGo(id) end, function(tt)
					tt:AddLine(PR.ItemName(id), 1, 0.82, 0)
					PR.WhereTip(tt, id)
					tt:AddLine(" ")
					tt:AddLine(L.PROF_W_CLICK, 0.6, 0.6, 0.6, true)
				end)
		end
		local out = e.r.out
		Line(PR.ItemIcon(out), string.format(e.spike and L.GOLD_SALE_USUAL or L.GOLD_SALE, e.r.n),
			PR.MoneyShort(e.sale * e.r.n * 0.95), function()
				local ahf = rawget(_G, "AuctionHouseFrame")
				if ahf and ahf:IsShown() then PR.SearchAH(PR.ItemName(out)) end
			end, function(tt)
				tt:AddLine(PR.ItemName(out), 1, 0.82, 0)
				tt:AddLine(L.GOLD_SALE_TT, 1, 1, 1, true)
				if e.spike then tt:AddLine(string.format(L.GOLD_SPIKE_TT, Money(e.spike), Money(e.sale)), 1, 0.62, 0.2, true) end
			end)
		-- falta a receita: quanto sai do bolso para começar, e o que sobra na primeira venda
		if not e.known and (e.lcost or 0) > 0 then
			local left = math.floor(e.profit - e.lcost + 0.5)
			Line("Interface\\Icons\\INV_Misc_Coin_02", L.GOLD_START, PR.MoneyShort(e.cost + e.lcost))
			Line("Interface\\Icons\\INV_Misc_Coin_01", left >= 0 and L.GOLD_FIRST or L.GOLD_FIRST_NEG,
				(left >= 0 and "|cff6fd36a+|r" or "|cffff7a5a-|r") .. PR.MoneyShort(math.abs(left)))
		end
		if e.r.flags % 2 == 1 then Line("Interface\\Icons\\INV_Misc_PocketWatch_01", L.GOLD_COOLDOWN) end
		local tools = ToolsText(e.r)
		if tools then Line("Interface\\Icons\\Trade_BlackSmithing", tools) end
		local stTxt, stId = PR.GoldStation(e)
		if stTxt then
			Line(PR.ItemIcon(stId), "|cffffd100" .. stTxt .. "|r", nil, function() PR.WhereGo(stId) end, function(tt)
				tt:AddLine(PR.ItemName(stId), 1, 0.82, 0)
				tt:AddLine(L.GOLD_STATION_TT, 1, 1, 1, true)
			end)
		end
		if act then
			local b = DButton(det, 1, 190, act == "trainer" and L.PROF_GO_TRAINER or act == "vendor" and L.PROF_GO_VENDOR
				or act == "drop" and L.GOLD_GO_DROP or L.GOLD_GO_SCROLL)
			b:ClearAllPoints(); b:SetPoint("TOPLEFT", 44, -(dy + 4))
			b:SetScript("OnClick", function() PR.GoldGo(e) end)
			dy = dy + 28
		end
		det:SetHeight(dy + 6)
		y = y + dy + 8
	end
	local function List(title, list, max)
		if #list == 0 then return end
		local h = Row()
		h.icon:SetTexture(nil)
		h.name:SetText(title); h.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		h.range:SetText(L.GOLD_C_COST); h.count:SetText(L.GOLD_C_SELLERS); h.cost:SetText(L.GOLD_C_PROFIT)
		for i = 1, math.min(#list, max) do
			local e = list[i]
			local r = Row()
			local idx = ri
			local key = "g" .. e.r.s
			r.icon:SetTexture(PR.RecipeIcon(e.r))
			r.icon:SetDesaturated(e.later or false)
			r.name:SetText(PR.RecipeName(e.r) .. (e.r.n > 1 and (" x" .. e.r.n) or ""))
			local col = e.later and C.muted or C.text
			r.name:SetTextColor(col[1], col[2], col[3])
			r.range:SetText(PR.MoneyShort(e.cost))
			r.count:SetText(e.sellers and tostring(e.sellers) or "?")
			r.cost:SetText((e.why and "|cffff9a40" or "|cff6fd36a") .. "+|r" .. PR.MoneyShort(e.profit))
			r:SetScript("OnClick", function() v.open[key] = not v.open[key]; PR.Refresh() end)
			Tip(r, function(tt)
				tt:AddLine(PR.RecipeName(e.r), 1, 0.82, 0)
				tt:AddLine(string.format(L.GOLD_ROW_TT, PR.MoneyShort(e.cost), PR.MoneyShort(e.sale * e.r.n * 0.95), PR.MoneyShort(e.profit)), 1, 1, 1, true)
				if not e.known then tt:AddLine((PR.GoldHow(e)), 0.6, 0.8, 1, true) end
				local w = PR.GoldWhy(e)
				if w then tt:AddLine(w, 1, 0.62, 0.2, true) end
			end)
			if v.open[key] then
				r.bg:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
				Detail(e, idx)
			end
		end
		y = y + 10
	end
	List(L.GOLD_KNOW, g.know, 15)
	List(L.GOLD_LEARN, g.learn, 15)
	-- duvidosos: fechado (só abre se você quiser ver)
	if #g.doubt > 0 and g.counted > 0 then
		local r = Row()
		r.mark:SetText(v.doubt and "-" or "+")
		r.mark:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		r.name:SetText(string.format(L.GOLD_DOUBT, #g.doubt))
		r.name:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		r:SetScript("OnClick", function() v.doubt = not v.doubt; PR.Refresh() end)
		Tip(r, function(tt)
			tt:AddLine(string.format(L.GOLD_DOUBT, #g.doubt), 1, 0.82, 0)
			tt:AddLine(L.GOLD_DOUBT_TT, 1, 1, 1, true)
		end)
		if v.doubt then List("", g.doubt, 20) end
	end
	for i = ri + 1, #v.rows do v.rows[i]:Hide() end
	for i = ri + 1, #v.dets do if v.dets[i] then v.dets[i]:Hide() end end
	return PR.ViewTail(v, y)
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
	-- até onde (ou "Ganhar ouro": o que dá lucro fazer)
	local mk = mine[line]
	local gold = PR.GoldOn(line, mk and mk.rank)
	if not v.goldBtn then
		v.goldBtn = UI.Button(body, 110, 26, L.GOLD_BTN, "flat")
		Tip(v.goldBtn, function(tt)
			tt:AddLine(L.GOLD_BTN, 1, 0.82, 0)
			tt:AddLine(L.GOLD_BTN_TT, 1, 1, 1, true)
		end)
	end
	v.goldBtn:SetShown(mk ~= nil)
	v.goldBtn:ClearAllPoints()
	v.goldBtn:SetPoint("TOPLEFT", 40 + 4 * 58 + 8, -y)
	UI.Paint(v.goldBtn.edge, gold and C.gold or C.line)
	if gold then v.goldBtn.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(v.goldBtn.fill, C.panel) end
	do
		local col = gold and C.gold or C.muted
		v.goldBtn.text:SetTextColor(col[1], col[2], col[3])
	end
	v.goldBtn:SetScript("OnClick", function() PR.SetGold(line, true); PR.Refresh() end)
	v.toLbl:ClearAllPoints()
	v.toLbl:SetPoint("TOPLEFT", 0, -(y + 6))
	for i, val in ipairs({ 75, 150, 225, 300 }) do
		local b = v.tos[i]
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 40 + (i - 1) * 58, -y)
		local sel = PR.Target(line) == val and not gold
		UI.Paint(b.edge, sel and C.gold or C.line)
		if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local col = sel and C.gold or C.muted
		b.text:SetTextColor(col[1], col[2], col[3])
		b:SetScript("OnClick", function() PR.SetGold(line, false); PR.SetTarget(line, val) end)
	end
	if v.winBtn then
		v.winBtn:ClearAllPoints()
		v.winBtn:SetPoint("TOPRIGHT", body, "TOPLEFT", W, -y)
		v.winBtn:SetScript("OnClick", function() PR.OpenRoute(line) end)
	end
	y = y + 36
	if gold then return PR.GoldView(v, line, y) end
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
			r.icon:SetTexture(g.src and g.src.kind == "quest" and "Interface\\GossipFrame\\AvailableQuestIcon" or "Interface\\Icons\\INV_Misc_Book_11")
			local gName = g.src and string.format(L.PROF_GATE_SRC, PR.GateSrcName(g.src), g.cap) or string.format(L.PROF_GATE, L[g.key], g.cap)
			r.name:SetText(gName)
			r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			r.range:SetText(string.format(g.est and L.PROF_GATE_REQ_EST or L.PROF_GATE_REQ, g.need, g.lvl))
			r.cost:SetText(L.PROF_GO)
			r:SetScript("OnClick", function() PR.GoTrainer(line, nil, g.cap) end)
			Tip(r, function(tt)
				tt:AddLine(gName, 1, 0.82, 0)
				local gids = PR.OpenIds(PR.TrainerIds(line, nil, g.cap), line)
				local gs = gids and PR.TrainerSpot(gids)
				if gs then tt:AddLine(string.format(g.src and L.PROF_GATE_WHO_SRC or L.PROF_GATE_WHO, gs.name, ZName(gs.map)), 0.45, 0.85, 0.45, true) end
				tt:AddLine(string.format(g.src and L["PROF_GATE_TT_" .. g.src.kind] or L.PROF_GATE_TT, g.need, g.lvl), 1, 1, 1, true)
				if g.est then tt:AddLine(L.PROF_GATE_EST_TT, 1, 0.62, 0.2, true) end
				-- (o que a missão pede: tem / precisa)
				if g.src and g.src.items then
					tt:AddLine(L.PROF_MINI_MATS, 1, 0.82, 0)
					for _, it in ipairs(g.src.items) do
						local have = Count(it[1])
						local c = have >= it[2] and C.on or C.enemy
						tt:AddDoubleLine(PR.ItemName(it[1]), have .. "/" .. it[2], 1, 1, 1, c[1], c[2], c[3])
					end
				end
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
				-- onde aprender: primeiro, porque é o primeiro passo (e, sendo por pergaminho,
				-- a primeira compra: com o preço e o clique de procurar, como os materiais)
				do
					li = li + 1
					local l = DLine(det, li)
					l:ClearAllPoints()
					l:SetPoint("TOPLEFT", 44, -dy)
					l:SetPoint("RIGHT", det, "RIGHT", -12, 0)
					local txt, kind = LearnText(st)
					l.icon:SetTexture(kind == "item" and PR.ItemIcon(st.item) or "Interface\\Icons\\INV_Misc_Book_09")
					l.text:SetText(txt)
					l.right:SetText("")
					l:SetScript("OnClick", nil)
					l:SetScript("OnEnter", nil)
					l:SetScript("OnLeave", nil)
					if kind == "item" and st.item then
						local id = st.item
						l.right:SetText(PR.ScrollCostText(st))
						l:SetScript("OnClick", function() PR.ScrollClick(id) end)
						Tip(l, function(tt) PR.ScrollTip(tt, id) end)
					end
					l:Show()
					dy = dy + 22
				end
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
	return PR.ViewTail(v, y)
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
		page.optFish = UI.Check(body, L.FISH_O_SHOW, function() return D().fish ~= false end, function(v)
			D().fish = v and true or false
			if PR.Fish then PR.Fish.Sync() end
		end, L.FISH_O_SHOW_D)
		page.optFish:SetWidth(640)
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
	win:SetToplevel(true)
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
	-- (mesma camada da janela da profissão, que ele acompanha: a bolsa e o banco
	-- ficam por cima dele inteiros, sem misturar os pedaços)
	mini:SetFrameStrata("MEDIUM")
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
				keys[#keys + 1] = r.key or ("z:" .. r.map)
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
	local rows, gold, seen = {}, nil, nil
	if M and M.GatherRows then
		local ok, r, _, g, t = pcall(M.GatherRows, kind, all)
		if ok and type(r) == "table" then rows, gold, seen = r, g, t end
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
	-- (no máximo não há o que subir: o botão diz o que a lista é)
	local maxed = (rank or 0) >= PR.MAX
	mini.chNow.text:SetText(maxed and (kind == "fish" and L.GATHER_FISH or L.GOLD_BTN) or L.MAP_G_NOW)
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
		elseif d.kind == "skin" then
			l:SetScript("OnClick", function()
				if M and M.ShowOnMap then M.ShowOnMap({ d.key }, d.map) end
			end)
			l.go:SetScript("OnClick", function() PR.SkinGo(d.map) end)
			l.go:Show()
			Tip(l, function(tt)
				PR.SkinTip(tt, d.map)
				tt:AddLine(L.GATHER_CLICK, 0.6, 0.6, 0.6, true)
			end)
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
	elseif #rows > MINI_GMAX then note = string.format(L.PROF_MINI_GMORE, #rows - MINI_GMAX)
	elseif gold then
		local AH = NS.Leilao
		note = string.format(gold == "skin" and L.GATHER_NOTE_SKIN or L.GATHER_NOTE_ITEM, seen and AH and AH.Ago and AH.Ago(seen) or "?")
	elseif maxed and kind ~= "fish" and not all then note = L.GOLD_NOSCAN end
	mini.note:SetShown(note ~= nil)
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

-- guia pequeno no nível máximo: os 3 melhores que você já sabe fazer e os 2 que
-- mais vale aprender (clique: a conta inteira na janela; setinha: leva até a receita)
function PR.GoldMini(line)
	local g = PR.GoldList(line)
	mini.icon:Hide(); mini.name:Hide(); mini.left:Hide()
	mini.barBg:Hide(); mini.bar:Hide(); mini.div2:Hide(); mini.next:SetText("")
	local y, li = 34, 0
	mini.matsLbl:ClearAllPoints(); mini.matsLbl:SetPoint("TOPLEFT", 12, -y)
	mini.matsLbl:SetText(L.GOLD_MINI); mini.matsLbl:Show()
	y = y + 18
	local empty = PR.GoldEmpty(g)
	if empty then
		mini.learn:SetText(empty)
		mini.learn:ClearAllPoints(); mini.learn:SetPoint("TOPLEFT", 12, -y); mini.learn:Show()
		y = y + (mini.learn:GetStringHeight() or 14) + 8
	else
		local function Add(list, max)
			for i = 1, math.min(#list, max) do
				local e = list[i]
				li = li + 1
				local l = MiniLine(li)
				l.icon:SetTexture(PR.RecipeIcon(e.r))
				l.text:SetText(PR.RecipeName(e.r) .. (e.r.n > 1 and (" x" .. e.r.n) or ""))
				l.count:SetText("+" .. PR.MoneyShort(e.profit))
				l.count:SetTextColor(C.on[1], C.on[2], C.on[3])
				l.cost:SetText(string.format(L.GOLD_MINI_COST, PR.MoneyShort(e.cost)))
				l.src:SetText(e.known and L.GOLD_MINI_KNOW or ("|cffffd100" .. L.GOLD_MINI_LEARN .. "|r"))
				l:SetScript("OnClick", function()
					PR.SetGold(line, true)
					PR.OpenRoute(line)
					route.open["g" .. e.r.s] = true
					PR.Refresh()
				end)
				Tip(l, function(tt)
					tt:AddLine(PR.RecipeName(e.r), 1, 0.82, 0)
					tt:AddLine(string.format(L.GOLD_ROW_TT, PR.MoneyShort(e.cost), PR.MoneyShort(e.sale * e.r.n * 0.95), PR.MoneyShort(e.profit)), 1, 1, 1, true)
					if not e.known then tt:AddLine((PR.GoldHow(e)), 0.6, 0.8, 1, true) end
					tt:AddLine(L.GOLD_MINI_CLICK, 0.6, 0.6, 0.6, true)
				end)
				local _, act = nil, nil
				if not e.known then _, act = PR.GoldHow(e) end
				l.go:SetShown(act ~= nil)
				l.go:SetScript("OnClick", function() PR.GoldGo(e) end)
				l:ClearAllPoints(); l:SetPoint("TOPLEFT", 12, -y); l:Show()
				y = y + 32
			end
		end
		Add(g.know, 3)
		Add(g.learn, 5 - li > 2 and 2 or 5 - li)
		y = y + 6
	end
	mini.open.text:SetText(L.GOLD_MINI_OPEN)
	mini.open:ClearAllPoints(); mini.open:SetPoint("TOPLEFT", 12, -y)
	mini:SetHeight(y + 30)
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
	mini.open.text:SetText(L.PROF_OPEN_GUIDE)
	pcall(mini.SetFrameLevel, mini, (pf:GetFrameLevel() or 1) + 20)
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
	-- no teto (a barra do jogo parou, ex.: 225/225): o próximo passo é o degrau
	-- (instrutor, ou a missão/livro), não mais uma receita que não sobe
	local mm = PR.Mine()[line]
	if mm and (mm.max or 0) > 0 and skill >= mm.max and mm.max < PR.Target(line) then
		for _, g in ipairs(PR.RankGates(skill, PR.Target(line), mm.max, line)) do
			if g.cap == mm.max then
				local src = g.src
				mini.icon:SetTexture(src and src.kind == "quest" and "Interface\\GossipFrame\\AvailableQuestIcon" or "Interface\\Icons\\INV_Misc_Book_11")
				mini.name:SetText(src and PR.GateSrcName(src) or string.format(L.PROF_MINI_TRAIN, L[g.key]))
				mini.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
				mini.left:SetText(string.format(L.PROF_MINI_GATE_LEFT, g.cap, g.lvl))
				mini.barBg:Hide(); mini.bar:Hide(); mini.matsLbl:Hide(); mini.div2:Hide(); mini.next:SetText("")
				mini.go.text:SetText(src and (src.kind == "quest" and L.PROF_GO_QUEST or L.PROF_GO_VENDOR) or L.PROF_GO_TRAINER)
				mini.go:SetScript("OnClick", function() PR.GoTrainer(line, nil, g.cap) end)
				mini.go:ClearAllPoints(); mini.go:SetPoint("TOPLEFT", 12, -76)
				mini.go:Show()
				local gy = 106
				-- a missão pede itens: tem / precisa e onde achar, como os materiais
				if src and src.items then
					mini.matsLbl:ClearAllPoints(); mini.matsLbl:SetPoint("TOPLEFT", 12, -gy)
					mini.matsLbl:SetText(L.PROF_MINI_MATS); mini.matsLbl:Show()
					gy = gy + 16
					for i, it in ipairs(src.items) do
						local l = MiniLine(i)
						local id, need, have, bags = it[1], it[2], Count(it[1]), PR.BagCount(it[1])
						local ok = have >= need
						local inBank = ok and bags < need
						local c = inBank and C.gold or (ok and C.on or C.enemy)
						l.icon:SetTexture(PR.ItemIcon(id))
						l.text:SetText(PR.ItemName(id))
						l.count:SetText(string.format("%d/%d", have, need))
						l.count:SetTextColor(c[1], c[2], c[3])
						l.src:SetText(inBank and ("|cffffd100" .. string.format(L.PROF_IN_BANK, have - bags) .. "|r")
							or ok and ("|cff6fd36a" .. L.PROF_SHOP_OK .. "|r") or PR.WhereText(id))
						l.cost:SetText("")
						ItemLine(l, id, PR.ItemName(id))
						l:ClearAllPoints()
						l:SetPoint("TOPLEFT", 12, -gy)
						l:Show()
						gy = gy + 32
					end
					gy = gy + 4
				end
				mini.open:ClearAllPoints(); mini.open:SetPoint("TOPLEFT", 12, -gy)
				mini:SetHeight(gy + 30)
				mini:Show()
				return
			end
		end
	end
	if not st and skill >= PR.MAX then return PR.GoldMini(line) end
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
	-- o pergaminho (ainda não sabe e não está na bolsa): o 1º da lista, com o preço
	-- e o clique de procurar no leilão, como os materiais
	local mi = 0
	if not Known(r.s) and st.how == "item" and st.item and PR.BagCount(st.item) == 0 then
		mi = 1
		local l = MiniLine(1)
		local id = st.item
		local inBank = Count(id) > 0
		l.icon:SetTexture(PR.ItemIcon(id))
		l.text:SetText(PR.ItemName(id))
		local c = inBank and C.gold or C.enemy
		l.count:SetText(inBank and "1/1" or "0/1")
		l.count:SetTextColor(c[1], c[2], c[3])
		if inBank then
			mini.bankMats = true
			l.src:SetText("|cffffd100" .. L.PROF_BANK_SCROLL .. "|r")
			l.cost:SetText("")
		else
			l.src:SetText(PR.VendorSells(id) and PR.WhereText(id) or L.PROF_SCROLL_SRC)
			l.cost:SetText(PR.ScrollCostText(st))
			missing = missing + (st.lcost or 0)
		end
		ItemLine(l, id, PR.ItemName(id))
		l:SetScript("OnClick", function() PR.ScrollClick(id) end)
		l.go:SetScript("OnClick", function() PR.ScrollClick(id) end)
		Tip(l, function(tt) PR.ScrollTip(tt, id) end)
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", 12, -y)
		l:Show()
		y = y + 32
	end
	for i, rg in ipairs(r.reag) do
		local l = MiniLine(i + mi)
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
		if mi == 1 then txt = string.format(L.PROF_MINI_SCROLL_LEARN, st.lv or 1) end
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
-- ou "gold" (o que você escolheu fazer em Ganhar ouro; no nível máximo é o único que serve)
local function AHScope()
	local s = D().ahScope
	if PR.OnlyGold() then return "gold" end
	-- (ahPick: escolheu algo no [+]. Profissão sem nada escolhido continua na lista da rota,
	-- a não ser que você tenha clicado em "Para lucrar" agora)
	if D().ahPick and (ah.goldAsk or PR.PlanCount(ah.sel) > 0) then return "gold" end
	return s == "step" and s or "all"
end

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
	if scope == "gold" then return PR.PlanShop(sel) end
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
	return PR.ShopSort(out)
end
function PR.ShopSort(out)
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
			local q = math.ceil(u.q - 0.001)
			tt:AddDoubleLine(left, u.a and string.format(L.PROF_AH_USE_N, q, u.a, u.b) or tostring(q), 1, 1, 1, 0.6, 0.6, 0.6)
		end
		if #e.uses > 8 then tt:AddLine(string.format(L.PROF_AH_USES_MORE, #e.uses - 8), 0.6, 0.6, 0.6) end
	end
	if e.short then
		tt:AddLine(" ")
		tt:AddLine(string.format(L.PLAN_SHORT_TT, e.short, e.buy), 1, 0.62, 0.2, true)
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
		if self.e.plan then PR.PlanTip(GameTooltip, self.e) else UsesTip(GameTooltip, self.e) end
		GameTooltip:Show()
		if self.e.plan then PR.ItemTip(self.e.r.out) end
	end)
	r:SetScript("OnLeave", PR.HideTip)
	-- comerciante mais barato: a seta leva até ele; o resto procura no leilão
	r:SetScript("OnClick", function(self)
		local e = self.e
		if not e then return end
		if e.plan then PR.SearchAH(PR.ItemName(e.r.out)) return end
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

function PR.PaintAHBar(p, n, fit, maxOff)
	-- barrinha de rolagem (arrastar, clicar na trilha ou a roda do mouse)
	local sb = p.sb
	sb:SetShown(maxOff > 0)
	local trackH = fit * AH_ROW
	sb:SetHeight(trackH)
	sb.maxOff, sb.fit, sb.trackH = maxOff, fit, trackH
	if maxOff > 0 then
		local th = math.max(20, math.floor(trackH * fit / n))
		local ty = math.floor((trackH - th) * ah.off / maxOff + 0.5)
		sb.thumb:SetHeight(th)
		sb.thumb:ClearAllPoints()
		sb.thumb:SetPoint("TOP", sb, "TOP", 0, -ty)
		sb.thumbY, sb.thumbH = ty, th
	end
end

------------------------------------------------------------------------
-- A aba no modo "Ganhar ouro": o que dá lucro fazer, com o preço subindo ou
-- descendo (contra o de costume) e os últimos 10 dias em barrinhas
------------------------------------------------------------------------
PR.GOLD_DAYS = 10
-- qual modo vale: a mesma escolha da janela da rota (sem escolher: só no nível
-- máximo); em "Todas", só quando todas já chegaram lá
function PR.AHGold(mine)
	if ah.sel ~= 0 then return PR.GoldOn(ah.sel, mine[ah.sel] and mine[ah.sel].rank) end
	if D().ahGold ~= nil then return D().ahGold and true or false end
	for _, line in ipairs(PR.LINES) do
		if mine[line] and (mine[line].rank or 0) < PR.MAX then return false end
	end
	return true
end
function PR.PaintChip(b, on)
	UI.Paint(b.edge, on and C.gold or C.line)
	if on then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
	local c = on and C.gold or C.text
	b.text:SetTextColor(c[1], c[2], c[3])
end
-- [Compras] [Ganhar ouro] [Meu lucro] no canto direito; devolve a largura
function PR.PaintAHMode(p, mine)
	if not p.modes then
		p.modes = {}
		for i, o in ipairs({ { false, L.GOLD_AH_SHOP, L.GOLD_AH_SHOP_TT }, { true, L.GOLD_BTN, L.GOLD_BTN_TT },
			{ "mine", L.MINE_BTN, L.MINE_BTN_TT } }) do
			local b = UI.Button(p, 80, 24, o[2], "flat")
			b:SetWidth(math.floor((b.text:GetStringWidth() or 60) + 22))
			b.gold = o[1]
			b:SetScript("OnClick", function()
				D().ahMine = o[1] == "mine" or nil
				if o[1] ~= "mine" then
					if ah.sel == 0 then D().ahGold = o[1] else PR.SetGold(ah.sel, o[1]) end
				end
				ah.off = 0
				PR.Refresh()
				PR.PaintAH()
			end)
			Tip(b, function(tt)
				tt:AddLine(o[2], 1, 0.82, 0)
				tt:AddLine(o[3], 1, 1, 1, true)
			end)
			p.modes[i] = b
		end
		p.modes[3]:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -56)
		p.modes[2]:SetPoint("RIGHT", p.modes[3], "LEFT", -4, 0)
		p.modes[1]:SetPoint("RIGHT", p.modes[2], "LEFT", -4, 0)
	end
	local mode = PR.MineOn() and "mine" or PR.AHGold(mine)
	local w = 8
	local n = PR.PlanCount(ah.sel)
	local shop = p.modes[1]
	shop.text:SetText(n > 0 and (L.GOLD_AH_SHOP .. " (" .. n .. ")") or L.GOLD_AH_SHOP)
	shop:SetWidth(math.floor((shop.text:GetStringWidth() or 60) + 22))
	for _, b in ipairs(p.modes) do PR.PaintChip(b, b.gold == mode); w = w + (b:GetWidth() or 90) end
	return w
end

-- "+12%": verde quando é bom para você (venda subindo, material descendo)
function PR.PctText(pct, goodUp)
	if not pct then return "" end
	local n = math.floor(pct * 100 + (pct >= 0 and 0.5 or -0.5))
	if pct < 0 then n = math.ceil(pct * 100 - 0.5) end
	if math.abs(n) < 3 then return "|cff8a8078=|r" end
	return string.format("|cff%s%+d%%|r", (n > 0) == goodUp and "6fd36a" or "ff7a5a", math.max(-999, math.min(999, n)))
end

function PR.GoldTip(tt, e)
	local AH = NS.Leilao
	tt:AddLine(PR.RecipeName(e.r) .. (e.r.n > 1 and (" x" .. e.r.n) or ""), 1, 0.82, 0)
	tt:AddLine(PR.Name(e.r.line), 0.6, 0.6, 0.6)
	if not e.known then tt:AddLine((PR.GoldHow(e)), 0.6, 0.8, 1, true) end
	if (e.lcost or 0) > 0 then
		tt:AddLine(string.format(L.GOLD_PAYS, math.max(1, math.ceil(e.lcost / e.profit))) .. "  (" .. PR.MoneyShort(e.lcost) .. ")", 0.6, 0.8, 1, true)
	end
	tt:AddLine(" ")
	for _, m in ipairs(e.mats) do
		local pct = PR.PctText(m.pct, false)
		tt:AddDoubleLine(m.q .. "x " .. PR.ItemName(m.id), (pct ~= "" and (pct .. "  ") or "") .. PR.MoneyShort(m.p * m.q), 1, 1, 1, 1, 1, 1)
	end
	tt:AddDoubleLine(L.GOLD_C_COST, PR.MoneyShort(e.cost), 1, 0.82, 0, 1, 1, 1)
	tt:AddDoubleLine(string.format(e.spike and L.GOLD_SALE_USUAL or L.GOLD_SALE, e.r.n), PR.MoneyShort(e.sale * e.r.n * 0.95), 1, 0.82, 0, 1, 1, 1)
	tt:AddDoubleLine(L.GOLD_C_PROFIT, PR.MoneyShort(e.profit), 1, 0.82, 0, 0.44, 0.83, 0.42)
	if e.units then
		tt:AddDoubleLine(L.GOLD_C_UNITS, e.sellers and string.format(L.GOLD_UNITS_BY, e.units, e.sellers) or tostring(e.units), 1, 0.82, 0, 1, 1, 1)
	end
	if e.spike then tt:AddLine(string.format(L.GOLD_SPIKE_TT, Money(e.spike), Money(e.sale)), 1, 0.62, 0.2, true) end
	if e.fewSale and D().goldSort == "few" and not e.planned then
		tt:AddLine(string.format(e.fewProfit > 0 and L.GOLD_FEW_SPIKE or L.GOLD_FEW_SPIKE0, Money(math.floor(e.fewSale + 0.5))), 1, 0.62, 0.2, true)
	end
	local stTxt = PR.GoldStation(e)
	if stTxt then
		tt:AddLine(stTxt, 1, 0.82, 0, true)
		tt:AddLine(L.GOLD_STATION_TT, 0.8, 0.8, 0.8, true)
	end
	tt:AddLine(" ")
	-- o preço de venda nos dias vistos (do mais novo para o mais velho)
	local days, first = AH.LastDays(e.r.out, 30)
	local n = 0
	for i = #days, 1, -1 do
		if days[i] and n < 6 then
			if n == 0 then tt:AddLine(L.GOLD_HIST, 1, 0.82, 0) end
			n = n + 1
			tt:AddDoubleLine(i == #days and L.UP_T_TODAY or AH.DayLabel(first + i - 1), Money(days[i]), 0.8, 0.8, 0.8, 1, 1, 1)
		end
	end
	if not e.salePct then tt:AddLine(L.GOLD_NOTREND, 0.6, 0.6, 0.6, true) end
	-- (o seu histórico de verdade: a que preço vendeu e voltou)
	PR.AucTip(tt, PR.ItemName(e.r.out))
	tt:AddLine(e.planned and L.MINE_CLICK or e.known and L.GOLD_AH_CLICK or L.GOLD_AH_CLICK_LEARN, 0.6, 0.6, 0.6, true)
end

function PR.GoldRow(p, i)
	local r = ah.grows[i]
	if r then return r end
	r = CreateFrame("Button", nil, p)
	r:SetHeight(AH_ROW)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.07)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local function Text(x, w)
		local t = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		t:SetPoint("LEFT", x, 0)
		if w then t:SetWidth(w); t:SetWordWrap(false) end
		return t
	end
	r.head = UI.Label(r, "", "GameFontNormalSmall", C.gold)
	r.head:SetPoint("LEFT", 4, -2)
	r.name = Text(28, 174)
	r.cost, r.costPct = Text(206), Text(276)
	r.sale, r.salePct = Text(322), Text(392)
	r.sellers, r.units = Text(520), Text(588)
	r.profit = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.profit:SetPoint("RIGHT", -44, 0)
	-- [+]: vou fazer (soma os materiais na aba Compras); direito tira
	r.add = UI.Button(r, 34, 18, "+", "flat")
	r.add:SetPoint("RIGHT", -4, 0)
	r.add:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.add:SetScript("OnClick", function(self, button)
		local e = r.e
		if e and e.known then PR.PlanAdd(e.r, button == "RightButton" and -1 or 1) end
	end)
	Tip(r.add, function(tt)
		tt:AddLine(L.PLAN_ADD, 1, 0.82, 0)
		tt:AddLine(L.PLAN_ADD_TT, 1, 1, 1, true)
	end)
	r.profit:SetJustifyH("RIGHT")
	-- os últimos dias, uma barrinha por dia (sem leitura no dia: um tracinho apagado)
	r.bars = {}
	for d = 1, PR.GOLD_DAYS do
		local t = r:CreateTexture(nil, "ARTWORK")
		t:SetSize(5, 2)
		t:SetPoint("BOTTOMLEFT", 436 + (d - 1) * 7, 3)
		r.bars[d] = t
	end
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		PR.GoldTip(GameTooltip, self.e)
		GameTooltip:Show()
		PR.ItemTip(self.e.r.out)
	end)
	r:SetScript("OnLeave", PR.HideTip)
	-- clique: procura no leilão (o item, ou a receita que falta); direito: a conta na janela da rota
	r:SetScript("OnClick", function(self, button)
		local e = self.e
		if not e then return end
		if button == "RightButton" then
			PR.SetGold(e.r.line, true)
			PR.OpenRoute(e.r.line)
			if route then route.open = route.open or {}; route.open["g" .. e.r.s] = true end
			PR.Refresh()
		elseif e.known then
			PR.SearchAH(PR.ItemName(e.r.out))
		else
			PR.GoldGo(e)
		end
	end)
	ah.grows[i] = r
	return r
end
function PR.PaintDays(r, id)
	local days = NS.Leilao.LastDays(id, PR.GOLD_DAYS)
	local lo, hi
	for _, v in ipairs(days) do
		if v then lo, hi = math.min(lo or v, v), math.max(hi or v, v) end
	end
	-- (a base fica abaixo do menor: variação pequena aparece pequena)
	lo = (lo or 0) * 0.7
	for d, t in ipairs(r.bars) do
		local v = days[d]
		t:SetShown(id ~= nil)
		t:SetHeight(v and math.max(3, math.floor(16 * (v - lo) / math.max(1, hi - lo) + 0.5)) or 1)
		if not v then t:SetColorTexture(1, 1, 1, 0.12)
		elseif d == #r.bars then t:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
		else t:SetColorTexture(0.62, 0.56, 0.45, 0.9) end
	end
end

-- junta as profissões, na ordem escolhida: "profit" (maior lucro) | "up" (venda em
-- alta) | "mat" (material em queda) | "few" (menos concorrência)
PR.GOLD_SORT = { profit = function(e) return e.score end, up = function(e) return e.salePct end,
	mat = function(e) return e.costPct and -e.costPct end, few = function(e) return PR.FewScore(e) end }
-- "Menos concorrência": o lucro dividido por quantas já estão à venda (e não por quantos
-- vendem: um com 50 atrapalha mais que cinco com 1). Não diz o que vende rápido: isso o jogo
-- não conta. Dois cuidados:
--   * preço bem acima do de costume: conta com o de costume (e.fewSale; sem lucro por ele,
--     vai para o fim);
--   * o seu histórico: o que já voltou desce, o que vendeu sobe (de 0 a 2 vezes; sem nada, 1).
-- (FEW_PAD: com pouquíssimas à venda, uma a mais ou a menos não vira a lista)
PR.FEW_PAD = 3
function PR.FewScore(e)
	e.fewSale, e.fewProfit = nil, nil
	if not e.units then return nil end
	local profit = e.profit
	if e.saleBase and e.sale > e.saleBase * PR.GOLD.SPIKE then
		e.fewSale = e.saleBase
		profit = e.saleBase * e.r.n * 0.95 - e.cost
		e.fewProfit = profit
	end
	profit = profit - (e.lcost or 0) / 10
	if profit <= 0 then return profit end
	local g = PR.Ledger()
	local rec = g and type(g.ah) == "table" and type(g.ah.it) == "table" and g.ah.it[PR.ItemName(e.r.out)]
	local sold, back = rec and rec.s or 0, rec and rec.b or 0
	return profit / (e.units + PR.FEW_PAD) * 2 * (sold + 1) / (sold + back + 2)
end
function PR.GoldRows(lines)
	local rows, info = {}, { doubt = 0, trend = false }
	local val = PR.GOLD_SORT[D().goldSort or "profit"] or PR.GOLD_SORT.profit
	local know, learn = {}, {}
	-- (a nota de cada um uma vez só, e não a cada comparação da ordem)
	local notes, raw = {}, val
	val = function(e)
		local v = notes[e]
		if v == nil then v = raw(e) or false; notes[e] = v end
		return v or nil
	end
	for _, line in ipairs(lines) do
		if line ~= 0 and (ah.sel == 0 or ah.sel == line) then
			local g = PR.GoldList(line)
			for _, e in ipairs(g.know) do know[#know + 1] = e end
			for _, e in ipairs(g.learn) do learn[#learn + 1] = e end
			info.doubt = info.doubt + #g.doubt
			local why = PR.GoldEmpty(g)
			if why and (not info.empty or why ~= L.GOLD_NONE) then info.empty = why end
		end
	end
	for _, x in ipairs({ { L.GOLD_KNOW, know }, { L.GOLD_LEARN, learn } }) do
		table.sort(x[2], function(a, b)
			if (a.later or false) ~= (b.later or false) then return not a.later end
			local va, vb = val(a), val(b)
			if (va ~= nil) ~= (vb ~= nil) then return va ~= nil end
			if va ~= vb then return va > vb end
			if a.score ~= b.score then return a.score > b.score end
			return a.r.s < b.r.s
		end)
		if #x[2] > 0 then rows[#rows + 1] = { head = x[1] } end
		for _, e in ipairs(x[2]) do
			rows[#rows + 1] = e
			if e.salePct or e.costPct then info.trend = true end
		end
	end
	return rows, info
end

function PR.PaintGoldAH(p, lines)
	local rows, info = PR.GoldRows(lines)
	local fit = AHFit(p)
	local maxOff = math.max(0, #rows - fit)
	ah.off = math.max(0, math.min(ah.off, maxOff))
	for i = 1, math.max(fit, #ah.grows) do
		local e = i <= fit and rows[i + ah.off]
		if e then
			local r = PR.GoldRow(p, i)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 12, -(AH_TOP + (i - 1) * AH_ROW))
			r:SetPoint("RIGHT", p, "RIGHT", maxOff > 0 and -24 or -12, 0)
			local head = e.head ~= nil
			r.e = not head and e or nil
			r.head:SetText(e.head or "")
			r.icon:SetShown(not head)
			for _, k in ipairs({ "name", "cost", "costPct", "sale", "salePct", "sellers", "units", "profit" }) do r[k]:SetShown(not head) end
			r.add:SetShown(not head and e.known == true)
			for _, t in ipairs(r.bars) do t:SetShown(not head) end
			r:SetAlpha(e.later and 0.6 or 1)
			if not head then
				r.icon:SetTexture(PR.RecipeIcon(e.r))
				r.name:SetText(PR.RecipeName(e.r) .. (e.r.n > 1 and (" x" .. e.r.n) or ""))
				r.cost:SetText(PR.MoneyShort(e.cost))
				r.costPct:SetText(PR.PctText(e.costPct, false))
				r.sale:SetText(PR.MoneyShort(e.sale * e.r.n))
				-- (nesta ordem, preço bem acima do costume não é boa notícia: laranja)
				local odd = e.fewSale and D().goldSort == "few"
				r.salePct:SetText(odd and ("|cffff9e33" .. PR.PctText(e.salePct, true):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r") or PR.PctText(e.salePct, true))
				r.sellers:SetText(tostring(e.sellers or "?"))
				r.units:SetText(e.units and tostring(e.units) or "|cff8a8078?|r")
				local n = PR.GoldPlan()[e.r.s] or 0
				r.add.text:SetText(n > 0 and ("x" .. n) or "+")
				PR.PaintChip(r.add, n > 0)
				-- (o nome do pergaminho já vem pedido: a dica não mostra "item 276986")
				if e.item then PR.ItemName(e.item) end
				r.profit:SetText("|cff6fd36a+|r" .. PR.MoneyShort(e.profit))
				PR.PaintDays(r, e.r.out)
			end
			r:Show()
		elseif ah.grows[i] then
			ah.grows[i].e = nil
			ah.grows[i]:Hide()
		end
	end
	PR.Retip(ah.grows)
	PR.PaintAHBar(p, #rows, fit, maxOff)
	p.empty:SetText(info.empty or L.GOLD_NONE)
	p.empty:SetShown(#rows == 0)
	for _, b in ipairs(p.sorts) do PR.PaintChip(b, b.key == (D().goldSort or "profit")) end
	p.total:SetText(info.doubt > 0 and string.format(L.GOLD_AH_DOUBT, info.doubt) or "")
	local AH = NS.Leilao
	local last = AH and AH.LastScan and AH.LastScan()
	local sub = last and string.format(L.PROF_PRICES_AH, AH.Ago and AH.Ago(last) or "?") or L.PROF_PRICES_NONE
	if #rows > 0 and not info.trend then sub = sub .. "  ·  " .. L.GOLD_NOTREND_SHORT end
	p.sub:SetText(sub)
end

-- cabeçalho e rodapé do modo "Ganhar ouro"
function PR.BuildGoldAH(p)
	p.goldUI, p.sorts = {}, {}
	for _, c in ipairs({ { 16, L.PROF_AH_C_ITEM }, { 218, L.GOLD_C_COST }, { 334, L.GOLD_AH_C_SALE },
		{ 448, L.GOLD_AH_C_DAYS }, { 532, L.GOLD_C_SELLERS, L.GOLD_C_SELLERS_TT }, { 600, L.GOLD_C_UNITS, L.GOLD_C_UNITS_TT } }) do
		local h = UI.Label(p, c[2], "GameFontNormalSmall", C.muted)
		h:SetPoint("TOPLEFT", c[1], -92)
		p.goldUI[#p.goldUI + 1] = h
		if c[3] then
			local z = CreateFrame("Frame", nil, p)
			z:SetAllPoints(h)
			z:EnableMouse(true)
			Tip(z, function(tt)
				tt:AddLine(c[2], 1, 0.82, 0)
				tt:AddLine(c[3], 1, 1, 1, true)
			end)
			p.goldUI[#p.goldUI + 1] = z
		end
	end
	local h = UI.Label(p, L.GOLD_C_PROFIT, "GameFontNormalSmall", C.muted)
	h:SetPoint("TOPRIGHT", -56, -92)
	p.goldUI[#p.goldUI + 1] = h
	local prev
	for i, o in ipairs({ { "profit", L.GOLD_SORT_PROFIT, L.GOLD_SORT_PROFIT_TT }, { "up", L.GOLD_SORT_UP, L.GOLD_SORT_UP_TT },
		{ "mat", L.GOLD_SORT_MAT, L.GOLD_SORT_MAT_TT }, { "few", L.GOLD_SORT_FEW, L.GOLD_SORT_FEW_TT } }) do
		local b = UI.Button(p, 96, 24, o[2], "flat")
		b:SetWidth(math.floor((b.text:GetStringWidth() or 70) + 24))
		if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("BOTTOMLEFT", 14, 8) end
		b.key = o[1]
		b:SetScript("OnClick", function()
			D().goldSort = o[1]
			ah.off = 0
			PR.PaintAH()
		end)
		Tip(b, function(tt)
			tt:AddLine(o[2], 1, 0.82, 0)
			tt:AddLine(o[3], 1, 1, 1, true)
		end)
		p.sorts[i], p.goldUI[#p.goldUI + 1] = b, b
		prev = b
	end
end

------------------------------------------------------------------------
-- "Meu lucro": o que você fabricou e vendeu de verdade (o "Ganhar ouro" é previsão).
--  * ao fabricar, grava o custo dos materiais naquele momento (preço de mercado, não o que
--    você pagou) e o lucro previsto;
--  * ao pegar no correio o dinheiro de uma venda do leilão, grava quanto veio (sem a taxa
--    e sem o depósito devolvido) e acerta com o que foi fabricado primeiro.
-- Por reino e facção (fabricar num personagem e vender em outro conta). Fica em
-- EngenhocaDB.ledger, fora das opções ("restaurar padrão" não apaga). Nomes de
-- compradores nunca são guardados.
-- ledger[reino] = { since, placed = { [bancada] = quando }, items = { [item] = {
--   l = profissão, n = nome, made, used (usados em outra receita ou guardados), sold,
--   net, cost, pred, predq, guess,
--   b = { { quando, quantos, custo de 1, lucro previsto de 1 | false } },   (em estoque)
--   s = { { quando, quantos, recebeu, custo } } } } }                       (últimas 30)
------------------------------------------------------------------------
PR.LED = { BATCH = 40, SALES = 30, PLACED = 16 * 60 }
function PR.Ledger()
	local db = rawget(_G, "EngenhocaDB")
	if type(db) ~= "table" then return nil end
	db.ledger = type(db.ledger) == "table" and db.ledger or {}
	local k = tostring(GetRealmName and GetRealmName() or "?") .. "-" .. tostring(UnitFactionGroup and UnitFactionGroup("player") or "?")
	local g = type(db.ledger[k]) == "table" and db.ledger[k] or { since = time and time() or 0 }
	db.ledger[k] = g
	g.items = type(g.items) == "table" and g.items or {}
	g.placed = type(g.placed) == "table" and g.placed or {}
	return g
end
function PR.LedgerStock(rec)
	local n, cost = 0, 0
	for _, b in ipairs(rec.b) do n, cost = n + b[2], cost + b[2] * b[3] end
	return n, cost
end
-- tira q do estoque, do mais velho para o mais novo: quantos saíram, o custo, a soma do
-- previsto e quantos tinham previsão
function PR.LedgerTake(rec, q)
	local got, cost, pred, predq = 0, 0, 0, 0
	while q > 0 and rec.b[1] do
		local b = rec.b[1]
		local n = math.min(q, b[2])
		got, cost, q = got + n, cost + n * b[3], q - n
		if b[4] then pred, predq = pred + n * b[4], predq + n end
		b[2] = b[2] - n
		if b[2] <= 0 then table.remove(rec.b, 1) end
	end
	return got, cost, pred, predq
end
-- saiu do estoque sem ser venda: virou material de outra receita, ou você guardou
function PR.LedgerUse(id, q)
	local g = PR.Ledger()
	local rec = g and g.items[id]
	if not rec then return 0 end
	local n = PR.LedgerTake(rec, q)
	rec.used = (rec.used or 0) + n
	if rec.made - rec.used <= 0 and (rec.sold or 0) == 0 then g.items[id] = nil end
	return n
end
-- fabricou uma vez esta receita
function PR.LedgerCraft(r)
	local g = PR.Ledger()
	if not (g and r and r.out > 0 and #r.reag > 0) then return end
	local now = time and time() or 0
	local cost, guess, sale = 0, false, nil
	priceCache, PR.useMarket = {}, true
	pcall(function()
		for _, rg in ipairs(r.reag) do
			local p, how = UnitPrice(rg[1])
			if how == "guess" then guess = true end
			cost = cost + p * rg[2]
		end
		-- a bancada que você colocou agora há pouco: a primeira peça feita nela paga
		local st = PR.STATION[r.focus]
		local at = st and g.placed[st]
		if at then
			g.placed[st] = nil
			if now - at <= PR.LED.PLACED then
				local p, how = UnitPrice(st)
				if how ~= "guess" then cost = cost + p end
			end
		end
		local AH = NS.Leilao
		local q = AH and AH.Quote and AH.Quote(r.out)
		if q then
			sale = q.m
			if (q.days or 0) >= 3 and q.med and q.m > q.med * PR.GOLD.SPIKE then sale = q.med end
		end
	end)
	priceCache, PR.useMarket = nil, nil
	for _, rg in ipairs(r.reag) do PR.LedgerUse(rg[1], rg[2]) end
	local rec = g.items[r.out]
	if not rec then
		rec = { made = 0, used = 0, sold = 0, net = 0, cost = 0, pred = 0, predq = 0, b = {}, s = {} }
		g.items[r.out] = rec
	end
	rec.l, rec.n, rec.made = r.line, PR.ItemName(r.out), rec.made + r.n
	if guess then rec.guess = true end
	local unit = math.floor(cost / r.n + 0.5)
	local pred = sale and math.floor(sale * 0.95 - cost / r.n + 0.5) or false
	local last = rec.b[#rec.b]
	if last and last[3] == unit and last[4] == pred then
		last[1], last[2] = now, last[2] + r.n
	else
		rec.b[#rec.b + 1] = { now, r.n, unit, pred }
		-- (muitos lotes: junta os dois mais velhos pela média)
		if #rec.b > PR.LED.BATCH then
			local a, b = rec.b[1], table.remove(rec.b, 2)
			local n = a[2] + b[2]
			a[3] = (a[3] * a[2] + b[3] * b[2]) / n
			a[4] = a[4] and b[4] and (a[4] * a[2] + b[4] * b[2]) / n or false
			a[1], a[2] = b[1], n
		end
	end
end
-- vendeu no leilão q de um item com este nome e recebeu net (já sem a taxa). Só conta o
-- que foi fabricado: o resto da pilha (comprado, farmado) fica de fora
function PR.LedgerSale(name, q, net)
	local g = PR.Ledger()
	if not (g and type(name) == "string" and name ~= "" and q > 0 and net > 0) then return nil end
	for id, rec in pairs(g.items) do
		if rec.b[1] and (rec.n == name or PR.ItemName(id) == name) then
			local n, cost, pred, predq = PR.LedgerTake(rec, q)
			local part = math.floor(net * n / q + 0.5)
			rec.sold, rec.net, rec.cost = rec.sold + n, rec.net + part, rec.cost + cost
			rec.pred, rec.predq = rec.pred + pred, rec.predq + predq
			rec.s[#rec.s + 1] = { time and time() or 0, n, part, cost }
			if #rec.s > PR.LED.SALES then table.remove(rec.s, 1) end
			return id, n, part, cost
		end
	end
end
-- lucro subindo ou descendo: as 3 últimas vendas contra as de antes (precisa de 4);
-- "up" | "down" | "same" | nil
function PR.LedgerTrend(rec)
	local n = #rec.s
	if n < 4 then return nil end
	local function Avg(a, b)
		local q, pr, net = 0, 0, 0
		for i = a, b do local s = rec.s[i]; q, pr, net = q + s[2], pr + s[3] - s[4], net + s[3] end
		return pr / q, net / q
	end
	local new = Avg(n - 2, n)
	local old, was = Avg(math.max(1, n - 12), n - 3)
	local d = (new - old) / math.max(1, was)
	return d > 0.03 and "up" or d < -0.03 and "down" or "same"
end

------------------------------------------------------------------------
-- Voltou do leilão: por quanto você anunciou cada item e quantas vezes ele voltou
--  * ao anunciar (por aqui, pela janela do jogo ou por outro addon) anota o preço de 1,
--    a quantidade e o depósito;
--  * no correio, a carta de venda fecha o anúncio como vendido e a de devolução como
--    "voltou" (cancelado por você não conta como voltou, mas o depósito se perde igual).
-- Fica junto do Meu lucro: ledger[reino].ah = {
--   open = { [nº do anúncio] = { ch = personagem, id, n = nome, q, r = quantos restam, u = preço
--     de 1, dep = depósito, t = quando, e = quando acaba, c = cancelado } },
--   it = { [nome] = { id, b = voltou, s = vendeu, k = cancelou, dep = depósitos perdidos,
--     p = { { u = preço, b, s, t = último anúncio fechado, v = última venda } } } } }
------------------------------------------------------------------------
PR.AUC = { NEAR = 0.03, PRICES = 8, OLD = 45 * 86400, HOURS = { 2, 8, 24 }, WARN = 2 }
function PR.AucStore()
	local g = PR.Ledger()
	if not g then return nil end
	local a = type(g.ah) == "table" and g.ah or {}
	g.ah = a
	a.open = type(a.open) == "table" and a.open or {}
	a.it = type(a.it) == "table" and a.it or {}
	return a
end
-- o nome do link, com o complemento da peça ("... do Urso")
function PR.LinkName(link)
	if not (Plain(link) and type(link) == "string") then return nil end
	local n = link:match("|h%[(.-)%]|h")
	n = n and n:gsub("|A.-|a", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return n ~= "" and n or nil
end
function PR.LocItem(loc)
	if not (loc and C_Item and C_Item.GetItemID) then return nil end
	local ok, id = pcall(C_Item.GetItemID, loc)
	if not (ok and Plain(id) and type(id) == "number") then return nil end
	local okL, link = pcall(C_Item.GetItemLink, loc)
	return id, okL and PR.LinkName(link) or PR.ItemName(id)
end
-- você mandou anunciar: guarda até o jogo confirmar que o anúncio foi criado
function PR.AucPending(single, loc, dur, q, u)
	local id, name = PR.LocItem(loc)
	q, u, dur = tonumber(q) or 1, tonumber(u), tonumber(dur) or 2
	if not (id and name and u and u > 0 and q > 0) then PR.aucPend = nil return end
	local A, dep = C_AuctionHouse, 0
	local ok, v
	if single then ok, v = pcall(A.CalculateItemDeposit, loc, dur, q) else ok, v = pcall(A.CalculateCommodityDeposit, id, dur, q) end
	if ok and Plain(v) and type(v) == "number" then dep = v end
	PR.aucPend = { single = single, id = id, n = name, q = q, u = u, dep = dep, dur = dur, at = GetTime() }
	-- (o aviso de "várias de uma vez" pode chegar antes)
	local m = PR.aucMulti
	if single and m and m.at == GetTime() then PR.aucPend.multi = m.n end
end
function PR.AucCreated(num)
	local p = PR.aucPend
	if not (p and Plain(num) and type(num) == "number") then return end
	if GetTime() - p.at > 30 then PR.aucPend = nil return end
	local a = PR.AucStore()
	if not a then return end
	-- (várias peças iguais de uma vez: o jogo cria um anúncio para cada uma)
	local q = p.multi and 1 or p.q
	local now = time()
	a.open[num] = { ch = CharKey(), id = p.id, n = p.n, q = q, r = q, u = p.u, dep = math.floor(p.dep * q / p.q + 0.5), t = now,
		e = now + (PR.AUC.HOURS[p.dur] or 24) * 3600 }
	p.left = (p.left or p.multi or 1) - 1
	p.at = GetTime()
	if p.left <= 0 then PR.aucPend = nil end
end
-- a linha deste preço (até 3% de diferença é o mesmo preço)
function PR.AucPrice(rec, u, add)
	local best, gap
	for _, p in ipairs(rec.p) do
		local d = math.abs(p.u - u) / p.u
		if d <= PR.AUC.NEAR and (not gap or d < gap) then best, gap = p, d end
	end
	if not best and add then
		best = { u = u, b = 0, s = 0, t = 0 }
		rec.p[#rec.p + 1] = best
		if #rec.p > PR.AUC.PRICES then
			local old = 1
			for i = 1, #rec.p - 1 do if rec.p[i].t < rec.p[old].t then old = i end end
			table.remove(rec.p, old)
		end
	end
	return best
end
function PR.AucRec(a, o)
	local rec = a.it[o.n]
	if not rec then
		rec = { id = o.id, b = 0, s = 0, k = 0, dep = 0, p = {} }
		a.it[o.n] = rec
	end
	return rec, PR.AucPrice(rec, o.u, true)
end
-- depósito perdido q unidades: soma no item e desconta do Meu lucro (só a parte fabricada)
function PR.AucLost(rec, o, q)
	local lost = math.floor(o.dep * math.min(q, o.q) / o.q + 0.5)
	if lost <= 0 then return end
	rec.dep = rec.dep + lost
	local g = PR.Ledger()
	for id, it in pairs(g.items) do
		if it.b[1] and (it.n == o.n or PR.ItemName(id) == o.n) then
			it.dep = (it.dep or 0) + math.floor(lost * math.min(q, (PR.LedgerStock(it))) / q + 0.5)
			return
		end
	end
end
-- o anúncio que combina melhor com a carta (score menor = melhor; nil = não serve)
function PR.AucFind(a, name, score)
	local best, low, me = nil, nil, CharKey()
	for num, o in pairs(a.open) do
		if o.n == name and o.ch == me then
			local s = score(o)
			if s and (not low or s < low) then best, low = num, s end
		end
	end
	return best, best and a.open[best]
end
-- vendeu q por u cada (u2: a mesma conta por outro caminho, pelo valor da nota)
function PR.AucSold(name, q, u, u2)
	local a = PR.AucStore()
	if not (a and u and u > 0) then return end
	local num, o = PR.AucFind(a, name, function(o)
		local d = math.min(math.abs(o.u - u), math.abs(o.u - (u2 or u)))
		if o.c or d > math.max(1.5, o.u * 0.02) then return nil end
		d = d / o.u
		return d * 100 + (o.r >= q and 0 or 5) + (o.r == q and 0 or 1)
	end)
	if not o then return end
	local rec, p = PR.AucRec(a, o)
	o.r, p.v = o.r - q, time()
	if o.r <= 0 then
		rec.s, p.s, p.t = rec.s + 1, p.s + 1, time()
		a.open[num] = nil
	end
	return num
end
-- voltou pelo correio: how = "expired" | "removed"; at = quando a carta chegou
function PR.AucBack(name, q, how, at)
	local a = PR.AucStore()
	if not a then return end
	if how == "guess" then
		how = PR.AucFind(a, name, function(o) return o.c and o.r == q and 0 or nil end) and "removed"
			or PR.AucFind(a, name, function(o) return not o.c and o.e <= time() + 1800 and 0 or nil end) and "expired"
		if not how then return end
	end
	local num, o = PR.AucFind(a, name, function(o)
		if how == "removed" then return o.c and 0 or 1 + math.abs(o.r - q) end
		if o.c then return nil end
		-- (o anúncio que acabou na hora em que a carta chegou; um que ainda não acabou, só sem outro)
		return math.abs(o.e - at) / 3600 + (o.r == q and 0 or 1) + (o.e > time() + 1800 and 1000 or 0)
	end)
	if not o then return end
	if how == "removed" then
		if not o.c then PR.AucCancel(num) end
		a.open[num] = nil
		return num
	end
	local rec, p = PR.AucRec(a, o)
	-- (vendeu a maior parte da pilha: conta como vendeu)
	if q > o.q / 2 then
		rec.b, p.b = rec.b + 1, p.b + 1
	else
		rec.s, p.s, p.v = rec.s + 1, p.s + 1, p.v or at
	end
	p.t = time()
	PR.AucLost(rec, o, q)
	a.open[num] = nil
	return num
end
-- você cancelou (a carta que chega depois só tira da lista)
function PR.AucCancel(num)
	local a = PR.AucStore()
	local o = a and Plain(num) and a.open[num]
	if not o or o.c then return end
	o.c = true
	local rec = PR.AucRec(a, o)
	rec.k = rec.k + 1
	PR.AucLost(rec, o, o.r)
end
-- carta de devolução: { name, q, how, at, subject } ou nil
function PR.ReadBackMail(i)
	local ok, _, _, _, subject, money, cod, days, items, _, _, _, canReply = pcall(GetInboxHeaderInfo, i)
	if not (ok and Plain(subject) and type(subject) == "string" and Plain(items) and (tonumber(items) or 0) > 0) then return nil end
	if IsSecret(money) or IsSecret(cod) or IsSecret(canReply) or (tonumber(money) or 0) > 0 or (tonumber(cod) or 0) > 0 or canReply then return nil end
	if GetInboxInvoiceInfo then
		local okI, kind = pcall(GetInboxInvoiceInfo, i)
		if okI and kind ~= nil then return nil end -- (comprado por você)
	end
	local how, known
	for key, v in pairs({ AUCTION_EXPIRED_MAIL_SUBJECT = "expired", AUCTION_REMOVED_MAIL_SUBJECT = "removed" }) do
		local fmt = rawget(_G, key)
		local head = type(fmt) == "string" and fmt:match("^(.-)%%s")
		if head and head ~= "" then
			known = true
			if subject:sub(1, #head) == head then how = v end
		end
	end
	-- (sem o texto do jogo para comparar: decide pelos anúncios, no AucBack)
	if not known then how = "guess" end
	if not how then return nil end
	local name, q = nil, 0
	for j = 1, tonumber(rawget(_G, "ATTACHMENTS_MAX_RECEIVE")) or 16 do
		local okA, nm, _, _, n = pcall(GetInboxItem, i, j)
		if okA and Plain(nm) and type(nm) == "string" then
			local okL, link = pcall(GetInboxItemLink, i, j)
			name = name or (okL and PR.LinkName(link)) or nm
			q = q + (Plain(n) and tonumber(n) or 1)
		end
	end
	if not name or q <= 0 then return nil end
	-- a carta fica 30 dias: pelo que falta dá para saber quando chegou
	local now = time()
	days = Plain(days) and tonumber(days)
	local at = days and days > 0 and days <= 30 and now - (30 - days) * 86400 or now
	return { name = name, q = q, how = how, at = at, subject = subject }
end
function PR.OnTakeBack(i)
	if type(i) ~= "number" then return end
	local ok, n, total = pcall(GetInboxNumItems)
	n, total = ok and n or 0, ok and total or 0
	local snap = PR.mailSnap
	local m = PR.ReadBackMail(i) or (snap and snap.n == n and snap.total == (total or n) and snap.back and snap.back[i]) or nil
	if not m then return end
	-- (várias pilhas na mesma carta: conta uma vez)
	local key = table.concat({ "b", i, n, total or n, m.subject }, "|")
	PR.mailDone = PR.mailDone or {}
	if PR.mailDone[key] then return end
	PR.mailDone[key] = true
	if PR.AucBack(m.name, m.q, m.how, m.at) then PR.PaintAH() end
end
-- "Por 95o: voltou 2 de 3 · vendeu por 88o" para o preço u; só para o que já voltou.
-- Segundo valor: true = já voltou 2 vezes ou mais neste preço (ou num menor) e quase não vende
function PR.AucLine(name, u)
	local g = PR.Ledger()
	local rec = g and name and type(g.ah) == "table" and type(g.ah.it) == "table" and g.ah.it[name]
	if not (rec and rec.b > 0 and u and u > 0) then return nil end
	local p = PR.AucPrice(rec, u)
	if p and p.b + p.s == 0 then p = nil end
	if not p then
		-- nunca por este preço: o mais perto que já voltou (de preferência, um menor)
		local gap
		for _, e in ipairs(rec.p) do
			if e.b > 0 then
				local d = e.u <= u and u - e.u or (e.u - u) + 1e12
				if not gap or d < gap then p, gap = e, d end
			end
		end
	end
	if not p then return nil end
	local sold
	for _, e in ipairs(rec.p) do
		if e.v and e ~= p and (not sold or e.v > sold.v) then sold = e end
	end
	local txt = p.b > 0 and string.format(L.AUC_BACK, PR.MoneyShort(p.u), p.b, p.b + p.s) or string.format(L.AUC_SOLD_N, PR.MoneyShort(p.u), p.s, p.b + p.s)
	if sold then txt = txt .. "  ·  " .. string.format(L.AUC_SOLD, PR.MoneyShort(sold.u)) end
	return txt, p.b >= PR.AUC.WARN and p.b > p.s and u >= p.u * (1 - PR.AUC.NEAR)
end
-- o resumo por preço, numa dica
function PR.AucTip(tt, name)
	local g = PR.Ledger()
	local rec = g and name and type(g.ah) == "table" and type(g.ah.it) == "table" and g.ah.it[name]
	if not (rec and (rec.b > 0 or rec.dep > 0)) then return end
	tt:AddLine(" ")
	tt:AddLine(L.AUC_HEAD, 1, 0.82, 0)
	local list = {}
	for _, p in ipairs(rec.p) do if p.b + p.s > 0 then list[#list + 1] = p end end
	table.sort(list, function(a, b) return a.u > b.u end)
	for _, p in ipairs(list) do
		local bad = p.b >= PR.AUC.WARN and p.b > p.s
		tt:AddDoubleLine(PR.MoneyShort(p.u), string.format(L.AUC_ROW, p.b, p.s), 1, 1, 1, bad and 1 or 0.8, bad and 0.62 or 0.8, bad and 0.2 or 0.8)
	end
	if rec.k > 0 then tt:AddDoubleLine(L.AUC_CANCELED, tostring(rec.k), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
	if rec.dep > 0 then tt:AddDoubleLine(L.AUC_DEP, PR.MoneyShort(rec.dep), 0.8, 0.8, 0.8, 1, 0.48, 0.35) end
end
-- a linha embaixo do botão Criar Leilão, na janela do jogo
function PR.AucSellNote(sf)
	PR.aucNotes = PR.aucNotes or {}
	if not sf or PR.aucNotes[sf] then return end
	local f = CreateFrame("Frame", nil, sf)
	PR.aucNotes[sf] = f
	f:SetSize(330, 30)
	f:SetPoint("TOP", sf, "TOP", 0, -12)
	if sf.PostButton then
		f:ClearAllPoints()
		f:SetPoint("TOP", sf.PostButton, "BOTTOM", 0, -8)
	end
	f.text = UI.Label(f, "", "GameFontHighlightSmall", C.text)
	f.text:SetAllPoints()
	f.text:SetJustifyH("CENTER")
	f.text:SetJustifyV("TOP")
	local acc = 1
	f:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.4 then return end
		acc = 0
		local txt, warn
		pcall(function()
			local _, name = PR.LocItem(sf:GetItem())
			if name then txt, warn = PR.AucLine(name, tonumber(sf.PriceInput:GetAmount())) end
		end)
		f.text:SetText(txt or "")
		if warn then f.text:SetTextColor(1, 0.62, 0.2) else f.text:SetTextColor(0.8, 0.8, 0.8) end
	end)
end
function PR.AucStart()
	local a = PR.AucStore()
	if a then
		for num, o in pairs(a.open) do
			if time() - (o.t or 0) > PR.AUC.OLD then a.open[num] = nil end
		end
	end
	local A, f = C_AuctionHouse, rawget(_G, "AuctionHouseFrame")
	if f then
		pcall(PR.AucSellNote, f.ItemSellFrame)
		pcall(PR.AucSellNote, f.CommoditiesSellFrame)
	end
	if PR.aucHook or not (A and hooksecurefunc) then return end
	PR.aucHook = true
	for _, fn in ipairs({ "PostItem", "ConfirmPostItem" }) do
		if A[fn] then
			-- (só com lance, sem preço de compra: não entra)
			hooksecurefunc(A, fn, function(loc, dur, q, _, buyout) pcall(PR.AucPending, true, loc, dur, q, buyout) end)
		end
	end
	for _, fn in ipairs({ "PostCommodity", "ConfirmPostCommodity" }) do
		if A[fn] then
			hooksecurefunc(A, fn, function(loc, dur, q, u) pcall(PR.AucPending, false, loc, dur, q, u) end)
		end
	end
end
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_CANCELED", "AUCTION_MULTISELL_START", "AUCTION_MULTISELL_FAILURE" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event, v)
		if not NS.db then return end
		if event == "AUCTION_HOUSE_SHOW" then pcall(PR.AucStart)
		elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then pcall(PR.AucCreated, v)
		elseif event == "AUCTION_CANCELED" then pcall(PR.AucCancel, v)
		elseif event == "AUCTION_MULTISELL_START" then
			if Plain(v) and type(v) == "number" and v > 1 then
				PR.aucMulti = { n = v, at = GetTime() }
				if PR.aucPend then PR.aucPend.multi = v end
			end
		else PR.aucPend = nil end
	end)
end

-- o correio: cada carta conta uma vez. A carta não tem número: a mesma posição, o mesmo
-- assunto, o mesmo dinheiro e o mesmo total de cartas = a mesma carta (clique repetido
-- enquanto o servidor não responde)
function PR.MailSnap()
	PR.mailSnap = {}
	if not (GetInboxNumItems and GetInboxHeaderInfo) then return end
	local ok, n, total = pcall(GetInboxNumItems)
	if not (ok and type(n) == "number") then return end
	PR.mailSnap.n, PR.mailSnap.total = n, total or n
	PR.mailSnap.back = {}
	for i = 1, n do
		PR.mailSnap[i] = PR.ReadSaleMail(i)
		if not PR.mailSnap[i] then PR.mailSnap.back[i] = PR.ReadBackMail(i) end
	end
end
-- carta de venda do leilão: { name, q, net, subject, money } ou nil
function PR.ReadSaleMail(i)
	local ok, _, _, _, subject, money = pcall(GetInboxHeaderInfo, i)
	if not (ok and Plain(money) and type(money) == "number" and money > 0 and Plain(subject) and type(subject) == "string") then return nil end
	local kind, name, bid, dep, cut, count
	if GetInboxInvoiceInfo then
		local okI, k, nm, _, b, _, d, c, _, _, _, cnt = pcall(GetInboxInvoiceInfo, i)
		if okI and Plain(k) then kind, name, bid, dep, cut, count = k, nm, b, d, c, cnt end
	end
	if kind and kind ~= "seller" then return nil end
	if type(name) ~= "string" or name == "" then
		-- (o jogo ainda não trouxe a nota: pelo assunto, "Leilão bem-sucedido: %s")
		local fmt = rawget(_G, "AUCTION_SOLD_MAIL_SUBJECT")
		if type(fmt) ~= "string" or not fmt:find("%s", 1, true) then return nil end
		local a, b = fmt:match("^(.-)%%s(.*)$")
		if #a + #b == 0 or subject:sub(1, #a) ~= a or (#b > 0 and subject:sub(-#b) ~= b) then return nil end
		name = subject:sub(#a + 1, #subject - #b)
	end
	if type(name) ~= "string" then return nil end
	local base, inName = name:match("^(.-)%s*%((%d+)%)$")
	if base and base ~= "" then name = base end
	count = tonumber(count) or 0
	if count < 1 then count = tonumber(inName) or tonumber(subject:match("%((%d+)%)%s*$")) or 1 end
	local net = money - (tonumber(dep) or 0)
	if type(bid) == "number" and bid > 0 and type(cut) == "number" and bid - cut > 0 and bid - cut <= money then net = bid - cut end
	if net <= 0 then net = money end
	-- o preço de 1, para achar o anúncio: pelo que veio (sem os 5%) e pelo valor da nota
	return { name = name, q = count, net = net, subject = subject, money = money, u = net / 0.95 / count,
		u2 = type(bid) == "number" and bid > 0 and bid / count or nil }
end
function PR.OnTakeMail(i)
	if type(i) ~= "number" then return end
	local ok, n, total = pcall(GetInboxNumItems)
	n, total = ok and n or 0, ok and total or 0
	local snap = PR.mailSnap
	-- (se o jogo já zerou o dinheiro da carta, vale a foto de antes, com a mesma quantidade de cartas)
	local m = PR.ReadSaleMail(i) or (snap and snap.n == n and snap.total == (total or n) and snap[i]) or nil
	if not m then return end
	local key = table.concat({ i, n, total or n, m.money, m.subject }, "|")
	PR.mailDone = PR.mailDone or {}
	if PR.mailDone[key] then return end
	PR.mailDone[key] = true
	local num = PR.AucSold(m.name, m.q, m.u, m.u2)
	if PR.LedgerSale(m.name, m.q, m.net) or num then PR.PaintAH() end
end

-- as bancadas na bolsa: sumiu uma sem janela de venda/correio/banco aberta = foi colocada
function PR.WatchStations()
	local was = PR.stationBag
	local now = {}
	for _, id in pairs(PR.STATION) do now[id] = PR.BagCount(id) end
	PR.stationBag = now
	if not was then return end
	for _, f in ipairs({ "AuctionHouseFrame", "MailFrame", "SendMailFrame", "BankFrame", "MerchantFrame", "TradeFrame", "GuildBankFrame" }) do
		local w = rawget(_G, f)
		if w and w.IsShown and w:IsShown() then return end
	end
	for id, n in pairs(now) do
		if n < (was[id] or 0) then
			local g = PR.Ledger()
			if g then g.placed[id] = time and time() or 0 end
			PR.LedgerUse(id, was[id] - n)
		end
	end
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED",
		"BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	ev:SetScript("OnEvent", function(_, event, unit, _, spell)
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			-- (a lista só existe depois de abrir a janela da profissão: em combate não custa nada)
			local r = PR.craftBy and Plain(unit) and unit == "player" and Plain(spell) and PR.craftBy[spell]
			if r and NS.db then
				pcall(PR.LedgerCraft, r)
				pcall(PR.PlanDone, r)
				pcall(PR.PaintAH)
			end
			return
		end
		if not NS.db then return end
		if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_ENTERING_WORLD" then pcall(PR.WatchStations) return end
		if event == "MAIL_SHOW" or event == "MAIL_CLOSED" then
			PR.mailDone, PR.mailSnap = nil, nil
			if event == "MAIL_SHOW" then
				-- (só na primeira vez; quem abre tudo de uma vez também passa por estas funções)
				if not PR.mailHook and hooksecurefunc then
					PR.mailHook = true
					for _, fn in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
						if type(rawget(_G, fn)) == "function" then
							pcall(hooksecurefunc, fn, function(i) pcall(PR.OnTakeMail, i) end)
						end
					end
					for _, fn in ipairs({ "TakeInboxItem", "AutoLootMailItem" }) do
						if type(rawget(_G, fn)) == "function" then
							pcall(hooksecurefunc, fn, function(i) pcall(PR.OnTakeBack, i) end)
						end
					end
				end
				pcall(PR.MailSnap)
			end
			return
		end
		if event == "MAIL_INBOX_UPDATE" then pcall(PR.MailSnap) return end
		if not PR.craftBy then
			local by, any = {}, false
			for line in pairs(PR.Mine()) do
				if PD.recipes[line] then
					for _, r in ipairs(Recipes(line)) do
						if r.out > 0 and #r.reag > 0 then by[r.s] = r; any = true end
					end
				end
			end
			if any then PR.craftBy = by end
		end
	end)
end

-- A tela: terceiro modo da aba Profissões do leilão
function PR.MineOn() return D().ahMine and true or false end
-- "+8o 40p" verde / "-1o" vermelho
function PR.Signed(c, guess)
	c = math.floor((c or 0) + 0.5)
	return (guess and "~" or "") .. (c >= 0 and "|cff6fd36a+|r" or "|cffff7a5a-|r") .. PR.MoneyShort(math.abs(c))
end
function PR.LedgerRows()
	local rows, sum = {}, { profit = 0, sold = 0, stock = 0 }
	local g = PR.Ledger()
	if not g then return rows, sum end
	sum.since = g.since
	for id, rec in pairs(g.items) do
		if type(id) == "number" and (ah.sel == 0 or rec.l == ah.sel) then
			local n, cost = PR.LedgerStock(rec)
			local e = { id = id, rec = rec, left = n, stock = cost, made = rec.made - (rec.used or 0), sold = rec.sold, total = rec.net - rec.cost - (rec.dep or 0) }
			local auc = type(g.ah) == "table" and type(g.ah.it) == "table" and (g.ah.it[PR.ItemName(id) or ""] or g.ah.it[rec.n or ""])
			e.back = auc and auc.b or 0
			if rec.sold > 0 then
				e.avg = e.total / rec.sold
				if rec.predq > 0 then e.pred = rec.pred / rec.predq end
			else
				-- (nada vendido ainda: o previsto do que está parado)
				local p, q = 0, 0
				for _, b in ipairs(rec.b) do if b[4] then p, q = p + b[4] * b[2], q + b[2] end end
				if q > 0 then e.pred = p / q end
			end
			sum.profit, sum.sold, sum.stock = sum.profit + e.total, sum.sold + rec.sold, sum.stock + cost
			rows[#rows + 1] = e
		end
	end
	-- o que já vendeu primeiro (mais lucro em cima); depois o que está parado (mais dinheiro em cima)
	table.sort(rows, function(a, b)
		if (a.sold > 0) ~= (b.sold > 0) then return a.sold > 0 end
		local va, vb = a.sold > 0 and a.total or a.stock, b.sold > 0 and b.total or b.stock
		if va ~= vb then return va > vb end
		return a.id < b.id
	end)
	return rows, sum
end
function PR.LedgerTip(tt, e)
	local rec = e.rec
	local AH = NS.Leilao
	tt:AddLine(PR.ItemName(e.id), 1, 0.82, 0)
	if rec.l then tt:AddLine(PR.Name(rec.l), 0.6, 0.6, 0.6) end
	tt:AddLine(" ")
	if e.sold > 0 then
		tt:AddDoubleLine(L.MINE_T_NET, PR.MoneyShort(rec.net / rec.sold), 1, 1, 1, 1, 1, 1)
		tt:AddDoubleLine(L.MINE_T_COST, PR.MoneyShort(rec.cost / rec.sold), 1, 1, 1, 1, 1, 1)
		tt:AddDoubleLine(L.MINE_C_AVG, PR.Signed(e.avg, rec.guess), 1, 0.82, 0, 1, 1, 1)
		tt:AddDoubleLine(string.format(L.MINE_T_TOTAL, e.sold), PR.Signed(e.total, rec.guess), 1, 0.82, 0, 1, 1, 1)
	end
	if e.left > 0 then tt:AddDoubleLine(string.format(L.MINE_T_LEFT, e.left), PR.MoneyShort(e.stock), 0.8, 0.8, 0.8, 1, 1, 1) end
	PR.AucTip(tt, PR.ItemName(e.id) or rec.n)
	if rec.s[1] then
		tt:AddLine(" ")
		tt:AddLine(L.MINE_T_LAST, 1, 0.82, 0)
		for i = #rec.s, math.max(1, #rec.s - 5), -1 do
			local s = rec.s[i]
			tt:AddDoubleLine(AH.DayLabel(AH.Day(s[1])) .. (s[2] > 1 and ("  x" .. s[2]) or "") .. "  " .. PR.MoneyShort(s[3]),
				PR.Signed(s[3] - s[4]), 0.8, 0.8, 0.8, 1, 1, 1)
		end
	end
	tt:AddLine(" ")
	if rec.guess then tt:AddLine(L.MINE_T_GUESS, 1, 0.62, 0.2, true) end
	tt:AddLine(e.left > 0 and L.MINE_CLICK_KEEP or L.MINE_CLICK, 0.6, 0.6, 0.6, true)
end
function PR.LedgerRow(p, i)
	local r = ah.mrows[i]
	if r then return r end
	r = CreateFrame("Button", nil, p)
	r:SetHeight(AH_ROW)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	if i % 2 == 0 then
		local z = r:CreateTexture(nil, "BACKGROUND")
		z:SetAllPoints()
		z:SetColorTexture(1, 1, 1, 0.025)
	end
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.07)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local function Text(x, w)
		local t = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		t:SetPoint("LEFT", x, 0)
		if w then t:SetWidth(w); t:SetWordWrap(false) end
		return t
	end
	r.name = Text(28, 204)
	r.made, r.sold, r.back, r.avg, r.pred, r.trend = Text(236), Text(288), Text(348), Text(412), Text(508), Text(594)
	r.total = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.total:SetPoint("RIGHT", -8, 0)
	r.total:SetJustifyH("RIGHT")
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		PR.LedgerTip(GameTooltip, self.e)
		GameTooltip:Show()
		PR.ItemTip(self.e.id)
	end)
	r:SetScript("OnLeave", PR.HideTip)
	-- clique: procura no leilão; direito: o que está parado é para você, não para vender
	r:SetScript("OnClick", function(self, button)
		local e = self.e
		if not e then return end
		if button == "RightButton" then
			if e.left <= 0 then return end
			local n = PR.LedgerUse(e.id, e.left)
			NS.Print(string.format(L.MINE_KEPT, n, PR.ItemName(e.id)))
			GameTooltip:Hide()
			PR.PaintAH()
		else
			PR.SearchAH(PR.ItemName(e.id))
		end
	end)
	ah.mrows[i] = r
	return r
end
function PR.PaintLedgerAH(p)
	local rows, sum = PR.LedgerRows()
	local fit = AHFit(p)
	local maxOff = math.max(0, #rows - fit)
	ah.off = math.max(0, math.min(ah.off, maxOff))
	for i = 1, math.max(fit, #ah.mrows) do
		local e = i <= fit and rows[i + ah.off]
		if e then
			local r = PR.LedgerRow(p, i)
			r.e = e
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 12, -(AH_TOP + (i - 1) * AH_ROW))
			r:SetPoint("RIGHT", p, "RIGHT", maxOff > 0 and -24 or -12, 0)
			r.icon:SetTexture(PR.ItemIcon(e.id))
			r.name:SetText(PR.ItemName(e.id))
			r.made:SetText(tostring(e.made))
			r.sold:SetText(tostring(e.sold))
			-- (2 ou mais voltas: laranja)
			r.back:SetText(e.back <= 0 and "|cff8a8078-|r" or e.back >= PR.AUC.WARN and ("|cffff9e33" .. e.back .. "|r") or tostring(e.back))
			r.avg:SetText(e.avg and PR.Signed(e.avg, e.rec.guess) or "|cff8a8078-|r")
			r.pred:SetText(e.pred and PR.Signed(e.pred) or "|cff8a8078-|r")
			local t = PR.LedgerTrend(e.rec)
			r.trend:SetText(t == "up" and ("|cff6fd36a" .. L.MINE_UP .. "|r") or t == "down" and ("|cffff7a5a" .. L.MINE_DOWN .. "|r")
				or ("|cff8a8078" .. (t and L.MINE_SAME or "-") .. "|r"))
			r.total:SetText((e.sold > 0 or (e.rec.dep or 0) > 0) and PR.Signed(e.total, e.rec.guess) or ("|cff8a8078" .. L.MINE_WAIT .. "|r"))
			r:Show()
		elseif ah.mrows[i] then
			ah.mrows[i].e = nil
			ah.mrows[i]:Hide()
		end
	end
	PR.PaintAHBar(p, #rows, fit, maxOff)
	p.mineEmpty:SetShown(#rows == 0)
	p.empty:Hide()
	p.total:SetText(#rows > 0 and (string.format(L.MINE_SUM, PR.Signed(sum.profit), sum.sold)
		.. (sum.stock > 0 and ("  ·  " .. string.format(L.MINE_SUM_LEFT, PR.MoneyShort(sum.stock))) or "")) or "")
	local AH = NS.Leilao
	p.sub:SetText(string.format(L.MINE_SUB, AH.DayLabel(AH.Day(sum.since))))
end
function PR.BuildLedgerAH(p)
	p.mineUI, ah.mrows = {}, {}
	local function Head(x, text, tip, right)
		local b = CreateFrame("Frame", nil, p)
		b:SetHeight(14)
		local h = UI.Label(b, text, "GameFontNormalSmall", C.muted)
		b:SetWidth(math.floor((h:GetStringWidth() or 50) + 4))
		if right then
			b:SetPoint("TOPRIGHT", -20, -91); h:SetPoint("RIGHT")
		else
			b:SetPoint("TOPLEFT", x, -91); h:SetPoint("LEFT")
		end
		if tip then
			b:EnableMouse(true)
			Tip(b, function(tt)
				tt:AddLine(text, 1, 0.82, 0)
				tt:AddLine(tip, 1, 1, 1, true)
			end)
		end
		p.mineUI[#p.mineUI + 1] = b
	end
	Head(16, L.PROF_AH_C_ITEM)
	Head(248, L.MINE_C_MADE, L.MINE_C_MADE_TT)
	Head(300, L.MINE_C_SOLD, L.MINE_C_SOLD_TT)
	Head(360, L.MINE_C_BACK, L.MINE_C_BACK_TT)
	Head(424, L.MINE_C_AVG, L.MINE_C_AVG_TT)
	Head(520, L.MINE_C_PRED, L.MINE_C_PRED_TT)
	Head(606, L.MINE_C_TREND, L.MINE_C_TREND_TT)
	Head(nil, L.MINE_C_TOTAL, L.MINE_C_TOTAL_TT, true)
	p.mineEmpty = UI.Label(p, L.MINE_EMPTY, "GameFontHighlight", C.muted)
	p.mineEmpty:SetPoint("TOP", 0, -170)
	p.mineEmpty:SetWidth(520)
	p.mineEmpty:SetJustifyH("CENTER")
	p.mineEmpty:Hide()
end

------------------------------------------------------------------------
-- Vou fazer: o que você escolheu no [+] de "Ganhar ouro" vira lista de compras.
-- Por personagem: goldPlan[feitiço da receita] = quantas vezes fazer. Fabricou uma vez,
-- baixa uma; zerou, sai da lista.
------------------------------------------------------------------------
function PR.GoldPlan() return CharTable("goldPlan") end
function PR.PlanAdd(r, n)
	local t = PR.GoldPlan()
	local was = t[r.s] or 0
	local v = math.max(0, math.min(99, was + n))
	t[r.s] = v > 0 and v or nil
	-- (escolheu agora: a aba Compras já abre nesta lista)
	if n > 0 and was == 0 then D().ahPick = true end
	PR.PaintAH()
end
function PR.PlanDone(r)
	local t = PR.GoldPlan()
	if t[r.s] then t[r.s] = t[r.s] > 1 and t[r.s] - 1 or nil end
end
-- só serve a lista do "Vou fazer"? (todas as profissões à vista já no nível máximo)
function PR.OnlyGold()
	local mine, any = PR.Mine(), false
	for _, line in ipairs(PR.LINES) do
		if mine[line] and (ah.sel == 0 or ah.sel == line) then
			any = true
			if (mine[line].rank or 0) < PR.MAX then return false end
		end
	end
	return any
end
-- as receitas escolhidas: { { r, n, line } }
function PR.PlanPicks(sel)
	local t, out = PR.GoldPlan(), {}
	if not next(t) then return out end
	local mine = PR.Mine()
	for _, line in ipairs(PR.LINES) do
		if mine[line] and (sel == 0 or sel == line) then
			for _, r in ipairs(Recipes(line)) do
				if t[r.s] then out[#out + 1] = { plan = true, r = r, n = t[r.s], line = line } end
			end
		end
	end
	return out
end
function PR.PlanCount(sel)
	local n = 0
	for _, e in ipairs(PR.PlanPicks(sel)) do n = n + e.n end
	return n
end
-- materiais de uma receita. O que você mesmo faz (couro curado, barra): usa o que já tem
-- pronto e só o resto vira material
function PR.PlanMats(add, used, id, qty, depth)
	local _, how, via = UnitPrice(id)
	if how == "make" and via and depth < 3 then
		local take = math.min(qty, math.max(0, Count(id) - (used[id] or 0)))
		if take > 0 then
			used[id] = (used[id] or 0) + take
			add(id, take)
		end
		if qty - take > 0 then
			for _, rg in ipairs(via.reag) do PR.PlanMats(add, used, rg[1], (qty - take) * rg[2] / via.n, depth + 1) end
		end
		return
	end
	add(id, qty)
end
-- a lista de compras (mesmo formato da rota) e { picks, spend, profit, unknown }
function PR.PlanShop(sel)
	local picks = PR.PlanPicks(sel)
	local info = { picks = picks, spend = 0, profit = 0 }
	local out, by, used, station = {}, {}, {}, {}
	if #picks == 0 then return out, info end
	local AH = NS.Leilao
	local cache, market = priceCache, PR.useMarket
	priceCache, PR.useMarket = {}, true
	local ok = pcall(function()
		for _, e in ipairs(picks) do
			local function Add(id, q)
				local s = by[id]
				if not s then
					local pr, how = UnitPrice(id)
					s = { id = id, need = 0, have = Count(id), price = pr, how = how, lines = { e.line }, uses = {} }
					by[id], out[#out + 1] = s, s
				end
				s.need = s.need + q
				if s.lines[#s.lines] ~= e.line then s.lines[#s.lines + 1] = e.line end
				local u = s.uses[#s.uses]
				if u and u.r == e.r then u.q = u.q + q else s.uses[#s.uses + 1] = { line = e.line, r = e.r, q = q } end
			end
			for _, rg in ipairs(e.r.reag) do PR.PlanMats(Add, used, rg[1], rg[2] * e.n, 0) end
			-- (a bancada: uma só serve para todos os da mesma ida)
			local st = PR.STATION[e.r.focus]
			local first = st and not station[st]
			if first then
				station[st] = true
				PR.PlanMats(Add, used, st, 1, 0)
			end
			local q = AH and AH.Quote and AH.Quote(e.r.out)
			if q then
				local g = PR.GoldEntry(e.r, q, true)
				g.known, g.planned = true, true
				local stp = 0
				for _, m in ipairs(g.mats) do if g.station and m.id == g.station then stp = m.p * m.q end end
				e.g = g
				e.profit = (g.profit + stp) * e.n - (first and stp or 0)
				e.guess = g.why == "nomat" or g.noStation ~= nil
				info.profit = info.profit + e.profit
				info.guess = info.guess or e.guess
			else
				info.guess = true -- (sem preço de venda: a soma fica incompleta)
			end
		end
		for _, s in ipairs(out) do
			s.need = math.ceil(s.need - 0.001)
			s.buy = math.max(0, s.need - s.have)
			info.spend = info.spend + s.buy * s.price
			table.sort(s.uses, function(a, b) return a.q > b.q end)
			local q = s.how == "ah" and s.buy > 0 and AH.Quote(s.id)
			if q and q.q and q.q < s.buy then s.short = q.q end
		end
	end)
	priceCache, PR.useMarket = cache, market
	if not ok then
		-- (uma conta falhou: não deixa linha pela metade)
		for _, s in ipairs(out) do s.need = math.ceil(s.need); s.buy = s.buy or math.max(0, s.need - s.have) end
	end
	table.sort(picks, function(a, b)
		local pa, pb = a.profit or -1e12, b.profit or -1e12
		if pa ~= pb then return pa > pb end
		return a.r.s < b.r.s
	end)
	return PR.ShopSort(out), info
end
function PR.PlanTip(tt, e)
	if e.g then PR.GoldTip(tt, e.g) return end
	tt:AddLine(PR.RecipeName(e.r), 1, 0.82, 0)
	tt:AddLine(L.PLAN_NOPRICE_TT, 1, 1, 1, true)
end
-- linha "Vou fazer" na aba Compras: nome, lucro de cada, [-] 2 [+] e o lucro do total
function PR.PlanRow(r, e)
	if not r.minus then
		r.head = UI.Label(r, "", "GameFontNormalSmall", C.gold)
		r.head:SetPoint("LEFT", 4, -2)
		local function Step(x, text, n)
			local b = UI.Button(r, 20, 18, text, "flat")
			b:SetPoint("LEFT", x, 0)
			b:SetScript("OnClick", function() if r.e and r.e.plan then PR.PlanAdd(r.e.r, n) end end)
			return b
		end
		r.minus, r.plus = Step(408, "-", -1), Step(462, "+", 1)
		r.count = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		r.count:SetPoint("CENTER", r, "LEFT", 445, 0)
		r.clear = UI.Button(r, 70, 18, L.PLAN_CLEAR, "flat")
		r.clear:SetWidth(math.floor((r.clear.text:GetStringWidth() or 50) + 20))
		r.clear:SetPoint("RIGHT", -4, 0)
		r.clear:SetScript("OnClick", function()
			for _, x in ipairs(PR.PlanPicks(ah.sel)) do PR.GoldPlan()[x.r.s] = nil end
			ah.off = 0
			PR.PaintAH()
		end)
	end
	local plan, head = e.plan == true, e.head ~= nil
	r.head:SetText(e.head or "")
	r.clear:SetShown(e.clear == true)
	r.minus:SetShown(plan); r.plus:SetShown(plan); r.count:SetShown(plan)
	r.icon:SetShown(not head)
	for _, k in ipairs({ "need", "have", "buy", "unit" }) do r[k]:SetShown(not plan and not head) end
	for _, k in ipairs({ "name", "uses", "total" }) do r[k]:SetShown(not head) end
	if not plan then return end
	r.icon:SetTexture(PR.RecipeIcon(e.r))
	r.name:SetText(PR.RecipeName(e.r) .. (e.r.n > 1 and (" x" .. e.r.n) or ""))
	r.uses:SetText(e.profit and string.format(L.PLAN_EACH, PR.Signed(e.profit / e.n, e.guess)) or L.PLAN_NOPRICE)
	r.count:SetText(tostring(e.n))
	r.total:SetText(e.profit and PR.Signed(e.profit, e.guess) or "|cff8a8078?|r")
	r:SetAlpha(1)
	r.cur:Hide()
end

function PR.PaintAH()
	local p = ah.panel
	if not (p and p:IsVisible()) then return end
	local mine = PR.Mine()
	local lines = { 0 }
	for _, line in ipairs(PR.LINES) do if mine[line] then lines[#lines + 1] = line end end
	if ah.sel ~= 0 and not mine[ah.sel] then ah.sel = 0 end
	-- escolha da profissão (à direita: Compras / Ganhar ouro). Se não couber, as que não
	-- estão escolhidas ficam só com o desenho e o nível (o nome vai para a dica)
	local modeW = PR.PaintAHMode(p, mine)
	local room = ((p:GetWidth() or 0) > 200 and p:GetWidth() or 790) - 16 - modeW - 24
	local full = 0
	for i, line in ipairs(lines) do
		local b = AHChip(p, i)
		b.text:SetText(line == 0 and L.PROF_AH_ALL or string.format("%s  %d", PR.Name(line), mine[line].rank))
		full = full + math.floor((b.text:GetStringWidth() or 60) + 36) + 6
	end
	local x = 16
	for i, line in ipairs(lines) do
		local b = AHChip(p, i)
		if line == 0 then
			b.ic:SetTexture("Interface\\Icons\\INV_Misc_Note_05")
			b.text:SetText(L.PROF_AH_ALL)
		else
			b.ic:SetTexture(ICONS[line])
			b.text:SetText((full > room and ah.sel ~= line) and tostring(mine[line].rank)
				or string.format("%s  %d", PR.Name(line), mine[line].rank))
		end
		Tip(b, function(tt) tt:AddLine(line == 0 and L.PROF_AH_ALL or PR.Name(line), 1, 0.82, 0) end)
		local w = math.floor((b.text:GetStringWidth() or 60) + 36)
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", x, -56)
		local on = ah.sel == line
		UI.Paint(b.edge, on and C.gold or C.line)
		if on then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local c = on and C.gold or C.text
		b.text:SetTextColor(c[1], c[2], c[3])
		b:SetScript("OnClick", function() ah.sel = line; ah.off = 0; ah.goldAsk = nil; PR.PaintAH() end)
		b:Show()
		x = x + w + 6
	end
	for i = #lines + 1, #ah.chips do ah.chips[i]:Hide() end
	local my = PR.MineOn()
	local gold = not my and PR.AHGold(mine)
	for _, w in ipairs(p.shopUI) do w:SetShown(not gold and not my) end
	for _, w in ipairs(p.goldUI) do w:SetShown(gold) end
	for _, w in ipairs(p.mineUI) do w:SetShown(my) end
	if my then
		p.title:SetText(L.MINE_BTN)
		p.pick:Hide()
		for _, r in ipairs(ah.rows) do r.e = nil; r:Hide() end
		for _, r in ipairs(ah.grows) do r.e = nil; r:Hide() end
		PR.PaintLedgerAH(p)
		PR.PaintBuyBar()
		return
	end
	p.mineEmpty:Hide()
	p.pick:Hide()
	for _, r in ipairs(ah.mrows) do r.e = nil; r:Hide() end
	p.title:SetText(gold and L.GOLD_BTN or L.PROF_AH_TITLE)
	if gold then
		for _, r in ipairs(ah.rows) do r.e = nil; r:Hide() end
		PR.PaintGoldAH(p, lines)
		PR.PaintBuyBar()
		return
	end
	for _, r in ipairs(ah.grows) do r.e = nil; r:Hide() end
	-- linhas
	local scope = AHScope()
	local rows, plan = PR.ShopRows(ah.sel, scope)
	ah.list = rows
	-- "Vou fazer": as escolhas em cima, os materiais embaixo
	local view = rows
	if plan and #plan.picks > 0 then
		view = { { head = L.PLAN_HEAD, clear = true } }
		for _, e in ipairs(plan.picks) do view[#view + 1] = e end
		view[#view + 1] = { head = L.PLAN_MATS }
		for _, e in ipairs(rows) do view[#view + 1] = e end
	end
	ah.lead = #view - #rows
	-- o que se compra aqui (leilão) e o que é de comerciante, separados
	local total, venTotal = 0, 0
	for _, e in ipairs(rows) do
		if e.how == "vendor" then venTotal = venTotal + e.buy * e.price else total = total + e.buy * e.price end
	end
	local fit = AHFit(p)
	local maxOff = math.max(0, #view - fit)
	ah.off = math.max(0, math.min(ah.off, maxOff))
	local right = maxOff > 0 and -24 or -12
	for i = 1, math.max(fit, #ah.rows) do
		local e = i <= fit and view[i + ah.off]
		if e then
			local r = AHRow(p, i)
			r.e = not e.head and e or nil
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 12, -(AH_TOP + (i - 1) * AH_ROW))
			r:SetPoint("RIGHT", p, "RIGHT", right, 0)
			PR.PlanRow(r, e)
			if e.head then r:SetAlpha(1); r.cur:Hide() end
			if not e.head and not e.plan then
			r.icon:SetTexture(PR.ItemIcon(e.id))
			local name = PR.ItemName(e.id)
			r.name:SetText(e.recipe and (name .. "  |cff9a8f7a(" .. L.PROF_AH_RECIPE .. ")|r") or name)
			-- (não há tanto à venda: avisa no lugar da receita, que continua na dica)
			r.uses:SetText(e.short and ("|cffff9e33" .. string.format(L.PLAN_SHORT, e.short) .. "|r") or PR.UsesText(e))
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
			end
			r:Show()
		elseif ah.rows[i] then
			ah.rows[i].e = nil
			ah.rows[i]:Hide()
		end
	end
	PR.Retip(ah.rows)
	PR.PaintAHBar(p, #view, fit, maxOff)
	p.empty:SetText(plan and L.PLAN_EMPTY or L.PROF_AH_EMPTY)
	p.empty:SetShown(#view == 0)
	p.pick:SetShown(plan ~= nil and #view == 0)
	p.total:SetText(plan and (#view > 0 and string.format(L.PLAN_SUM, PR.MoneyShort(plan.spend), PR.Signed(plan.profit, plan.guess)) or "")
		or venTotal >= 1 and string.format(L.PROF_AH_TOTAL_SPLIT, Money(total), Money(venTotal))
		or string.format(L.PROF_AH_TOTAL, Money(total)))
	local AH = NS.Leilao
	local last = AH and AH.LastScan and AH.LastScan()
	local sub = last and string.format(L.PROF_PRICES_AH, AH.Ago and AH.Ago(last) or "?") or L.PROF_PRICES_NONE
	if maxOff > 0 then sub = sub .. "  ·  " .. string.format(L.PROF_AH_MORE, ah.off + 1, math.min(#view, ah.off + fit), #view) end
	p.sub:SetText(sub)
	-- rodapé: escolha marcada; "Procurar o próximo" só com algo para procurar no leilão
	local only = PR.OnlyGold()
	p.next:SetShown(#view > 0 or not plan)
	for _, b in ipairs(p.scope) do
		local on = b.key == scope
		b:SetShown(not only)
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
			local at = i + (ah.lead or 0) -- (as linhas de "Vou fazer" vêm antes)
			if at <= ah.off or at > ah.off + fit then ah.off = math.max(0, at - 1) end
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
	ah.panel, ah.chips, ah.rows, ah.grows = p, {}, {}, {}
	p.shopUI = {}
	PR.BuildGoldAH(p)
	PR.BuildLedgerAH(p)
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
		p.shopUI[#p.shopUI + 1] = h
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
	p.empty:SetWidth(560)
	p.empty:SetJustifyH("CENTER")
	-- nada escolhido ainda: leva à lista onde se escolhe
	p.pick = UI.Button(p, 190, 26, L.PLAN_PICK, "primary")
	p.pick:SetWidth(math.floor((p.pick.text:GetStringWidth() or 150) + 40))
	p.pick:SetPoint("TOP", p.empty, "BOTTOM", 0, -16)
	p.pick:SetScript("OnClick", function()
		D().ahMine = nil
		if ah.sel == 0 then D().ahGold = true else PR.SetGold(ah.sel, true) end
		ah.off = 0
		PR.Refresh()
		PR.PaintAH()
	end)
	p.pick:Hide()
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
	for i, o in ipairs({ { "step", L.PROF_AH_SCOPE_STEP, L.PROF_AH_SCOPE_STEP_TT }, { "all", L.PROF_AH_SCOPE_ALL, L.PROF_AH_SCOPE_ALL_TT },
		{ "gold", L.PLAN_SCOPE, L.PLAN_SCOPE_TT } }) do
		local b = UI.Button(p, 96, 24, o[2], "flat")
		b:SetWidth(math.floor((b.text:GetStringWidth() or 70) + 24))
		b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 12 or 4, 0)
		b.key = o[1]
		b:SetScript("OnClick", function()
			ah.goldAsk = o[1] == "gold"
			D().ahPick = ah.goldAsk or nil
			if not ah.goldAsk then D().ahScope = o[1] end
			ah.off = 0
			PR.PaintAH()
		end)
		Tip(b, function(tt)
			tt:AddLine(o[2], 1, 0.82, 0)
			tt:AddLine(o[3], 1, 1, 1, true)
		end)
		p.scope[i] = b
		p.shopUI[#p.shopUI + 1] = b
		prev = b
	end
	p.shopUI[#p.shopUI + 1] = p.next
	p.shopUI[#p.shopUI + 1] = p.th
	return p
end


function PR.AttachAH()
	local AH = NS.Leilao
	if ah.holder or not (AH and AH.AddTab and rawget(_G, "AuctionHouseFrame")) then return end
	local mine = PR.Mine()
	local any = false
	for _, line in ipairs(PR.LINES) do if mine[line] then any = true end end
	if not any then return end
	ah.holder = AH.AddTab("Profissoes", L.PROF_AH_TAB, L.PROF_AH_TAB, function(h)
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
			if skill >= g.need and not g.src then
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
		"GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_CLOSED", "GOSSIP_SHOW" }) do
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
			-- (abriu a lista: se ele tinha recusado antes, agora aceita)
			local id = PR.NpcId()
			local ref = id and CharTable("refused")
			if ref and ref[id] then ref[id] = nil; Soon(true) end
			if not readingTrainer then pcall(PR.OnTrainer) end
			return
		end
		-- instrutor que só fala e não mostra nada (não atende com a sua perícia)
		if event == "GOSSIP_SHOW" then
			local G = C_GossipInfo
			local okO, opts = pcall(function() return G and G.GetOptions and G.GetOptions() end)
			if okO and type(opts) == "table" and #opts == 0 then
				local okR, hit = pcall(PR.NoteRefusal, PR.NpcId())
				if okR and hit then Soon(true) end
			end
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
			local function Go() pcall(PR.ReadMerchant); pcall(PR.OnMerchant) end
			if C_Timer and C_Timer.After then C_Timer.After(0.3, Go) else Go() end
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

------------------------------------------------------------------------
-- Pesca: um painel pequeno que aparece quando você equipa a vara.
--  * Isca: a melhor que você tem na bolsa (clique põe na vara); sem nenhuma,
--    a melhor que dá para comprar e quem vende mais perto (clique: a seta leva).
--  * Espaço: enquanto você está parado com a vara, lança; com a boia na água,
--    puxa (a tecla "interagir" do jogo). Andando ou em combate, volta a pular.
--  * Som: do primeiro lançamento até parar de pescar, o som do ambiente e a
--    música ficam mudos (o "tchibum" da boia aparece); depois voltam como eram.
--  * Voltar: equipa de novo a arma (e a da outra mão) de antes da vara. Entrou
--    em combate com a vara: o botão pisca para não esquecer.
-- Tudo só fora de combate (atalho, som e botões seguros não mudam em luta).
-- Ideias estudadas no Mastercraft e em addons de pesca do Forever; código próprio.
------------------------------------------------------------------------
do
	local FI = {}
	PR.Fish = FI
	-- iscas: { item, bônus, perícia mínima } (as do Classic e seguintes)
	FI.LURES = {
		{ 6529, 25, 0 }, { 6530, 50, 50 }, { 6811, 50, 50 }, { 6532, 75, 100 }, { 7307, 75, 100 }, { 6533, 100, 100 },
		{ 34861, 100, 100 }, { 46006, 100, 100 }, { 62673, 100, 100 }, { 68049, 150, 100 },
	}
	local W = 270

	local function O() return NS.db and D() or {} end
	local function Locked() return InCombatLockdown and InCombatLockdown() or false end

	-- sua perícia em pesca e o nome do feitiço de pescar
	function FI.Skill()
		if not GetProfessions then return nil end
		local ok, _, _, _, fishing = pcall(GetProfessions)
		if not (ok and fishing) then return nil end
		local okI, name, _, rank, maxRank = pcall(GetProfessionInfo, fishing)
		if not okI then return nil end
		return rank, maxRank, name
	end

	local function IsPole(id)
		if type(id) ~= "number" then return false end
		local fn = C_Item and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
		if not fn then return false end
		local ok, _, _, _, _, _, cls, sub = pcall(fn, id)
		return ok and cls == 2 and sub == 20
	end
	local function Slot(s)
		local ok, id = pcall(GetInventoryItemID, "player", s)
		return ok and Plain(id) and id or nil
	end
	function FI.HasPole() return IsPole(Slot(16)) end

	-- a isca que está na vara (encantamento temporário da mão principal): segundos que faltam
	local function LureLeft()
		if not GetWeaponEnchantInfo then return nil end
		local ok, has, ms = pcall(GetWeaponEnchantInfo)
		if ok and has and Plain(ms) and type(ms) == "number" then return ms / 1000 end
	end
	-- a sua perícia já usa? (na bolsa, o jogo diz; senão, pela perícia mínima)
	local function Usable(e, owned)
		local rank = FI.Skill() or 0
		if rank < (e[3] or 0) then return false end
		if not owned then return true end
		local fn = C_Item and C_Item.IsUsableItem or rawget(_G, "IsUsableItem")
		if not fn then return true end
		local ok, u = pcall(fn, e[1])
		return not ok or u and true or false
	end
	-- a melhor isca da bolsa que a sua perícia já usa
	function FI.BestOwned()
		local best
		for _, e in ipairs(FI.LURES) do
			if PR.BagCount(e[1]) > 0 and Usable(e, true) and (not best or e[2] > best[2]) then best = e end
		end
		return best
	end
	-- sem isca na bolsa: a melhor que dá para comprar, e quem vende mais perto
	function FI.BestToBuy()
		local T = NS.Travel
		local F = T and T.Find
		if not (F and F.NearestOf) then return nil end
		local best
		for _, e in ipairs(FI.LURES) do
			if PR.VendorSells(e[1]) and Usable(e, false) and (not best or e[2] > best.bonus) then
				local s = PR.Sources(e[1])
				local ok, map, x, y, name, d = pcall(F.NearestOf, s.vendors, nil, PR.VendorSpots(e[1]))
				if ok and map then best = { id = e[1], bonus = e[2], map = map, name = name, d = d } end
			end
		end
		return best
	end

	------------------------------------------------------------------
	-- O painel
	------------------------------------------------------------------
	local p
	local function Pos()
		local q = O().fishPos
		if type(q) == "table" and type(q.x) == "number" and type(q.y) == "number" then return q.x, q.y end
		return -430, -60
	end
	function FI.Place()
		if not p or Locked() then return end
		local x, y = Pos()
		p:ClearAllPoints()
		p:SetPoint("CENTER", UIParent, "CENTER", x, y)
	end

	local function Row(parent, h)
		local r = CreateFrame("Frame", nil, parent)
		r:SetSize(W - 16, h)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(h - 6, h - 6)
		r.icon:SetPoint("LEFT", 0, 0)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.t1 = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		r.t1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
		r.t1:SetPoint("RIGHT", r, "RIGHT", 0, 0)
		r.t1:SetJustifyH("LEFT")
		r.t1:SetWordWrap(false)
		r.t2 = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
		r.t2:SetPoint("TOPLEFT", r.t1, "BOTTOMLEFT", 0, -2)
		r.t2:SetPoint("RIGHT", r, "RIGHT", 0, 0)
		r.t2:SetJustifyH("LEFT")
		r.t2:SetWordWrap(false)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.07)
		return r
	end
	-- botão seguro por cima de uma linha (macro: funciona mesmo em combate)
	local function SecureOver(row, name)
		local b = CreateFrame("Button", name, row, "SecureActionButtonTemplate")
		b:SetAllPoints(row)
		-- (o jogo, com "agir ao apertar" ligado, ignora o clique de botão que só
		-- escuta o soltar: escuta os dois, como os outros botões da Engenhoca que
		-- funcionam, e age só no soltar)
		b:RegisterForClicks("AnyUp", "AnyDown")
		b:SetAttribute("useOnKeyDown", false)
		b:SetAttribute("type", "macro")
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.08)
		return b
	end

	local function Build()
		if p then return p end
		p = CreateFrame("Frame", "EngenhocaFishPanel", UIParent)
		p:SetSize(W, 150)
		p:SetFrameStrata("MEDIUM")
		p:SetClampedToScreen(true)
		UI.Box(p, C.line, { 0.035, 0.03, 0.025, 0.92 })
		p:Hide()
		-- arrasta por qualquer parte que não é botão (fora de combate: os botões
		-- seguros dentro dele não deixam mover em luta)
		p:SetMovable(true)
		p:EnableMouse(true)
		p:RegisterForDrag("LeftButton")
		p:SetScript("OnDragStart", function(self) if not Locked() then self:StartMoving() end end)
		p:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
			local x, y = self:GetCenter()
			local ux, uy = UIParent:GetCenter()
			if x and ux then O().fishPos = { x = math.floor(x - ux + 0.5), y = math.floor(y - uy + 0.5) } end
		end)
		p.title = UI.Label(p, L.FISH_TITLE, "GameFontNormal", C.gold)
		p.title:SetPoint("TOPLEFT", 10, -8)
		p.skill = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
		p.skill:SetPoint("LEFT", p.title, "RIGHT", 8, 0)
		-- engrenagem: as opções da pesca ali mesmo
		local gear = CreateFrame("Button", nil, p)
		gear:SetSize(16, 16)
		gear:SetPoint("TOPRIGHT", -8, -7)
		gear.tex = gear:CreateTexture(nil, "ARTWORK")
		gear.tex:SetAllPoints()
		gear.tex:SetTexture("Interface\\Buttons\\UI-OptionsButton")
		gear:SetScript("OnClick", function() FI.ToggleOptions() end)
		gear:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(L.FISH_OPTS, 1, 0.82, 0)
			GameTooltip:Show()
		end)
		gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
		p.gear = gear
		-- isca: na bolsa (clique põe) ou para comprar (clique: a seta leva)
		p.lure = Row(p, 34)
		p.lure:SetPoint("TOPLEFT", 8, -28)
		p.lureUse = SecureOver(p.lure, "EngenhocaFishLure")
		p.lureUse:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if FI.lureId and GameTooltip.SetItemByID then GameTooltip:SetItemByID(FI.lureId) end
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L.FISH_LURE_TT, 0.6, 0.8, 1, true)
			GameTooltip:Show()
		end)
		p.lureUse:SetScript("OnLeave", function() GameTooltip:Hide() end)
		p.lureBuy = CreateFrame("Button", nil, p.lure)
		p.lureBuy:SetAllPoints(p.lure)
		p.lureBuy:SetScript("OnClick", function() if FI.buy then PR.GoVendor(FI.buy.id) end end)
		p.lureBuy:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if FI.buy then
				GameTooltip:AddLine(PR.ItemName(FI.buy.id), 1, 0.82, 0)
				PR.WhereTip(GameTooltip, FI.buy.id)
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine(L.FISH_BUY_TT, 0.6, 0.8, 1, true)
			end
			GameTooltip:Show()
		end)
		p.lureBuy:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- espaço
		p.space = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
		p.space:SetPoint("TOPLEFT", 10, -68)
		p.space:SetPoint("RIGHT", p, "RIGHT", -10, 0)
		p.space:SetJustifyH("LEFT")
		-- peixes desta pescaria
		p.catch = UI.Label(p, "", "GameFontHighlightSmall", C.text)
		p.catch:SetJustifyH("LEFT")
		p.catch:SetWordWrap(false)
		-- voltar a arma
		p.back = Row(p, 34)
		p.back:SetPoint("TOPLEFT", 8, -90)
		p.backBtn = SecureOver(p.back, "EngenhocaFishBack")
		p.backBtn:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(L.FISH_BACK_T, 1, 0.82, 0)
			GameTooltip:AddLine(L.FISH_BACK_TT, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		p.backBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- pisca o "voltar" (entrou em combate com a vara)
		p.flash = p.back:CreateTexture(nil, "OVERLAY")
		p.flash:SetAllPoints()
		p.flash:SetColorTexture(1, 0.25, 0.15, 0.35)
		p.flash:Hide()
		local ag = p.flash:CreateAnimationGroup()
		ag:SetLooping("BOUNCE")
		local a = ag:CreateAnimation("Alpha")
		a:SetFromAlpha(1); a:SetToAlpha(0.15); a:SetDuration(0.45)
		p.flashAG = ag
		-- botão que o Espaço aperta (escondido): lançar
		local cast = CreateFrame("Button", "EngenhocaFishCast", UIParent, "SecureActionButtonTemplate")
		cast:SetAttribute("type", "spell")
		cast:RegisterForClicks("AnyUp", "AnyDown")
		cast:Hide()
		cast:SetScript("PostClick", function() FI.castAt = GetTime() end)
		FI.cast = cast
		FI.Place()
		return p
	end

	------------------------------------------------------------------
	-- Opções (na engrenagem do painel)
	------------------------------------------------------------------
	local opts
	function FI.ToggleOptions()
		if not opts then
			opts = CreateFrame("Frame", nil, p)
			opts:SetFrameStrata("DIALOG")
			UI.Box(opts, C.line, { 0.05, 0.045, 0.04, 0.97 })
			opts:SetPoint("TOPLEFT", p, "TOPRIGHT", 4, 0)
			local list = {
				{ "fishSpace", L.FISH_O_SPACE, L.FISH_O_SPACE_D },
				{ "fishMute", L.FISH_O_MUTE, L.FISH_O_MUTE_D },
				{ "fishLure", L.FISH_O_LURE, L.FISH_O_LURE_D },
				{ "fish", L.FISH_O_SHOW, L.FISH_O_SHOW_D },
			}
			local y = 10
			for _, e in ipairs(list) do
				local k = e[1]
				local c = UI.Check(opts, e[2], function() return O()[k] ~= false end, function(v)
					O()[k] = v and true or false
					FI.Sync()
				end, e[3])
				c:SetWidth(300)
				c:SetPoint("TOPLEFT", 10, -y)
				c.Update()
				y = y + 44
			end
			opts:SetSize(322, y + 4)
			opts:Hide()
		end
		opts:SetShown(not opts:IsShown())
	end

	------------------------------------------------------------------
	-- Espaço e som
	------------------------------------------------------------------
	local bound -- "cast" | "reel" | nil
	local saved -- CVars de antes (também no salvo, para voltar mesmo se o jogo fechar)
	local function SetBind(kind)
		if bound == kind or Locked() or not p then return end
		ClearOverrideBindings(p)
		bound = nil
		if kind == "cast" and FI.spell then
			SetOverrideBindingClick(p, true, "SPACE", "EngenhocaFishCast")
			bound = kind
		elseif kind == "reel" then
			SetOverrideBinding(p, true, "SPACE", "INTERACTTARGET")
			bound = kind
		end
	end
	local function CV(k)
		local ok, v = pcall(GetCVar, k)
		return ok and v or nil
	end
	local function SetCV(k, v) if v ~= nil then pcall(SetCVar, k, v) end end
	-- o jogo só acha a boia com a tecla "interagir" se o alvo suave de interação estiver ligado
	local function SaveCVars()
		if saved then return end
		saved = { int = CV("SoftTargetInteract") }
		O().fishSaved = saved
		if tonumber(saved.int or 0) ~= 3 then SetCV("SoftTargetInteract", "3") end
	end
	local function Mute()
		if not saved or saved.amb or O().fishMute == false then return end
		saved.amb, saved.mus = CV("Sound_EnableAmbience"), CV("Sound_EnableMusic")
		SetCV("Sound_EnableAmbience", "0")
		SetCV("Sound_EnableMusic", "0")
	end
	local function Restore()
		local s = saved or O().fishSaved
		if type(s) ~= "table" then return end
		SetCV("SoftTargetInteract", s.int)
		SetCV("Sound_EnableAmbience", s.amb)
		SetCV("Sound_EnableMusic", s.mus)
		saved = nil
		O().fishSaved = nil
	end
	FI.Restore = Restore

	------------------------------------------------------------------
	-- Estado
	------------------------------------------------------------------
	local moving, channel = false, false
	local function Prev() return CharTable("fishPrev") end

	-- a arma de antes da vara (anota quando a vara entra no lugar dela)
	local lastNonPole
	local function SnapGear()
		local mh, oh = Slot(16), Slot(17)
		if IsPole(mh) then
			if lastNonPole and lastNonPole.mh then
				local pv = Prev()
				pv.mh, pv.oh = lastNonPole.mh, lastNonPole.oh
			end
		elseif mh then
			lastNonPole = { mh = mh, oh = oh }
		end
	end

	local function BackMacro()
		local pv = Prev()
		if not pv.mh then return nil end
		local m = "/equipslot 16 item:" .. pv.mh
		if pv.oh then m = m .. "\n/equipslot 17 item:" .. pv.oh end
		return m
	end

	local function SpaceText()
		if O().fishSpace == false then
			p.space:SetText(L.FISH_SPACE_OFF); p.space:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		elseif Locked() then
			p.space:SetText(L.FISH_SPACE_COMBAT); p.space:SetTextColor(C.warn[1], C.warn[2], C.warn[3])
		elseif moving then
			p.space:SetText(L.FISH_SPACE_MOVE); p.space:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		else
			p.space:SetText(channel and L.FISH_SPACE_REEL or L.FISH_SPACE_CAST)
			p.space:SetTextColor(C.on[1], C.on[2], C.on[3])
		end
	end

	------------------------------------------------------------------
	-- Pescaria: conta o que você pesca e, ao guardar a vara, quanto rendeu
	------------------------------------------------------------------
	local GAP = 15 * 60 -- parado mais que isso: a pescaria acabou
	function FI.Money(c)
		local AH = NS.Leilao
		if AH and AH.Money then return AH.Money(math.floor(c or 0)) end
		return GetCoinTextureString and GetCoinTextureString(math.floor(c or 0)) or tostring(c)
	end
	-- valor de um peixe: o leilão quando a Engenhoca já viu o preço; senão, o vendedor
	local function UnitValue(id)
		local AH = NS.Leilao
		local m = AH and AH.Market and AH.Market(id)
		if type(m) == "number" and m > 0 then return m, true end
		local fn = C_Item and C_Item.GetItemInfo or rawget(_G, "GetItemInfo")
		if fn then
			local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(fn, id)
			if ok and Plain(sell) and type(sell) == "number" then return sell, false end
		end
		return 0, false
	end
	-- a pescaria (salva: sobrevive ao /reload). start=true começa uma se não há
	function FI.Session(start)
		local st = CharTable("fishSess")
		local now = time()
		if st.start and st.last and now - st.last > GAP and start then
			FI.EndSession(true)
			st = CharTable("fishSess")
		end
		if not st.start then
			if not start then return nil end
			st.start, st.last, st.n, st.items = now, now, 0, {}
		end
		return st
	end
	-- valor total e minutos (do primeiro lançamento até agora, ou até o último
	-- peixe se ficou parado muito tempo)
	function FI.Totals(st)
		local value, ah = 0, true
		for id, n in pairs(st.items or {}) do
			local v, isAH = UnitValue(tonumber(id))
			value = value + v * n
			if v > 0 and not isAH then ah = false end
		end
		local now = time()
		local stop = (now - (st.last or now) > GAP) and st.last or now
		local secs = math.max(60, stop - (st.start or stop))
		return value, math.floor(secs / 60 + 0.5), secs, ah
	end
	-- fim da pescaria: o resumo no chat
	function FI.EndSession(quiet)
		local d = D()
		local st = type(d.fishSess) == "table" and d.fishSess[CharKey()]
		if type(st) ~= "table" or not st.start then return end
		if (st.n or 0) > 0 then
			-- (quiet: uma pescaria velha fechada ao começar outra; o cartão cobriria
			-- o painel aberto, então só uma linha no chat)
			local ok = not quiet and pcall(FI.ShowSummary, st)
			if not ok then
				-- (o cartão falhou: pelo menos o resumo no chat)
				local value, mins = FI.Totals(st)
				NS.Print(string.format(L.FISH_DONE, st.n, mins, FI.Money(value)))
			end
		end
		d.fishSess[CharKey()] = nil
	end

	-- o cartão do fim da pescaria: no lugar do painel, some sozinho em 1 min
	-- (parado com o mouse em cima, espera)
	local sum
	local SUM_ROWS, SUM_LIFE = 6, 60
	local function SummaryFrame()
		if sum then return sum end
		sum = CreateFrame("Frame", "EngenhocaFishSummary", UIParent)
		sum:SetSize(W, 120)
		sum:SetFrameStrata("MEDIUM")
		sum:SetClampedToScreen(true)
		UI.Box(sum, C.line, { 0.035, 0.03, 0.025, 0.95 })
		sum:Hide()
		sum:SetMovable(true)
		sum:EnableMouse(true)
		sum:RegisterForDrag("LeftButton")
		sum:SetScript("OnDragStart", function(self) self:StartMoving() end)
		sum:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
		sum.title = UI.Label(sum, L.FISH_SUM_T, "GameFontNormal", C.gold)
		sum.title:SetPoint("TOPLEFT", 10, -8)
		local close = UI.CloseButton(sum, 16)
		close:SetPoint("TOPRIGHT", -8, -7)
		close:SetScript("OnClick", function() sum:Hide() end)
		-- os três números: peixes · minutos · valor
		sum.stat = {}
		local cols = { { 10, 70 }, { 80, 70 }, { 150, W - 160 } }
		for i, c in ipairs(cols) do
			local v = UI.Label(sum, "", "GameFontHighlightLarge", C.text)
			v:SetPoint("TOPLEFT", c[1], -32)
			v:SetWidth(c[2])
			v:SetJustifyH("CENTER")
			v:SetWordWrap(false)
			local k = UI.Label(sum, "", "GameFontHighlightSmall", C.muted)
			k:SetPoint("TOP", v, "BOTTOM", 0, -3)
			sum.stat[i] = { v = v, k = k }
		end
		sum.hour = UI.Label(sum, "", "GameFontHighlightSmall", C.on)
		sum.hour:SetPoint("TOPLEFT", 10, -76)
		sum.hour:SetPoint("RIGHT", sum, "RIGHT", -10, 0)
		sum.hour:SetJustifyH("CENTER")
		sum.rows = {}
		for i = 1, SUM_ROWS do
			local r = CreateFrame("Frame", nil, sum)
			r:SetSize(W - 20, 20)
			r.icon = r:CreateTexture(nil, "ARTWORK")
			r.icon:SetSize(18, 18)
			r.icon:SetPoint("LEFT", 0, 0)
			r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			r.qty = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
			r.qty:SetPoint("RIGHT", r, "RIGHT", 0, 0)
			r.qty:SetJustifyH("RIGHT")
			r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
			r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
			r.name:SetPoint("RIGHT", r.qty, "LEFT", -8, 0)
			r.name:SetJustifyH("LEFT")
			r.name:SetWordWrap(false)
			sum.rows[i] = r
		end
		sum.more = UI.Label(sum, "", "GameFontHighlightSmall", C.muted)
		sum.foot = UI.Label(sum, "", "GameFontHighlightSmall", C.muted)
		sum.foot:SetJustifyH("LEFT")
		sum:SetScript("OnUpdate", function(self, el)
			if self:IsMouseOver() then self.left = SUM_LIFE; self:SetAlpha(1) return end
			self.left = (self.left or SUM_LIFE) - el
			if self.left <= 0 then self:Hide()
			elseif self.left < 3 then self:SetAlpha(self.left / 3) end
		end)
		return sum
	end

	function FI.ShowSummary(st)
		local f = SummaryFrame()
		local value, mins, secs, ah = FI.Totals(st)
		f.stat[1].v:SetText(tostring(st.n or 0)); f.stat[1].k:SetText(L.FISH_SUM_N)
		f.stat[2].v:SetText(tostring(mins)); f.stat[2].k:SetText(L.FISH_SUM_MIN)
		f.stat[3].v:SetText(FI.Money(value)); f.stat[3].k:SetText(L.FISH_SUM_VAL)
		local y = 76
		if secs >= 5 * 60 then
			f.hour:SetText(string.format(L.FISH_SUM_H, FI.Money(value * 3600 / secs)))
			f.hour:Show()
			y = y + 18
		else
			f.hour:Hide()
		end
		y = y + 4
		-- o que veio, do que mais vale para o que menos vale
		local list = {}
		for id, n in pairs(st.items or {}) do
			id = tonumber(id)
			if id then list[#list + 1] = { id = id, n = n, v = (UnitValue(id)) * n } end
		end
		table.sort(list, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.n > b.n end)
		for i, r in ipairs(f.rows) do
			local e = list[i]
			if e then
				r:ClearAllPoints(); r:SetPoint("TOPLEFT", 10, -y)
				r.icon:SetTexture(PR.ItemIcon(e.id))
				r.name:SetText(PR.ItemName(e.id))
				r.qty:SetText(e.v > 0 and ("x" .. e.n .. "   " .. FI.Money(e.v)) or ("x" .. e.n))
				r:Show()
				y = y + 22
			else
				r:Hide()
			end
		end
		if #list > SUM_ROWS then
			f.more:ClearAllPoints(); f.more:SetPoint("TOPLEFT", 34, -y)
			f.more:SetText(string.format(L.FISH_SUM_MORE, #list - SUM_ROWS))
			f.more:Show()
			y = y + 16
		else
			f.more:Hide()
		end
		f.foot:ClearAllPoints(); f.foot:SetPoint("TOPLEFT", 10, -(y + 4)); f.foot:SetPoint("RIGHT", f, "RIGHT", -10, 0)
		f.foot:SetText(ah and L.FISH_SUM_AH or L.FISH_SUM_VEND)
		f:SetHeight(y + 4 + 22)
		-- no lugar do painel da pesca (o mesmo topo)
		f:ClearAllPoints()
		local px, top = nil, p and p:GetTop()
		if top then px = p:GetCenter() end
		if px and top then
			f:SetPoint("TOP", UIParent, "BOTTOMLEFT", px, top)
		else
			local x, py = Pos()
			f:SetPoint("CENTER", UIParent, "CENTER", x, py)
		end
		f.left = SUM_LIFE
		f:SetAlpha(1)
		f:Show()
	end
	function FI.HideSummary() if sum then sum:Hide() end end
	-- o saque que acabou de abrir é da pesca? anota cada item
	local lootDone = false
	local function CountLoot()
		if lootDone then return end
		local fishing = false
		if IsFishingLoot then
			local ok, v = pcall(IsFishingLoot)
			fishing = ok and v == true
		end
		-- (sem essa função no jogo: o saque veio com a boia na água ou logo depois de puxar)
		if not fishing and (FI.chan or (FI.reelAt and GetTime() - FI.reelAt < 3)) then fishing = true end
		if not fishing then return end
		lootDone = true
		local st = FI.Session(true)
		local okN, n = pcall(GetNumLootItems)
		for slot = 1, (okN and Plain(n) and n or 0) do
			local okL, link = pcall(GetLootSlotLink, slot)
			local id = okL and Plain(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
			if id then
				local okI, _, _, qty = pcall(GetLootSlotInfo, slot)
				qty = okI and Plain(qty) and tonumber(qty) or 1
				st.items[id] = (st.items[id] or 0) + qty
				st.n = (st.n or 0) + qty
			end
		end
		st.last = time()
	end
	FI.CountLoot = CountLoot
	function FI.LootClosed() lootDone = false end

	function FI.Paint()
		if not p then return end
		local rank, maxRank = FI.Skill()
		p.skill:SetText(rank and (maxRank and (rank .. " / " .. maxRank) or tostring(rank)) or "")
		-- (em combate os botões seguros não mudam, nem de lugar nem de visível: só o texto)
		if Locked() then SpaceText() return end
		-- isca
		local y = 28
		local showLure = O().fishLure ~= false
		local left = LureLeft()
		local own = showLure and FI.BestOwned() or nil
		FI.lureId, FI.buy = nil, nil
		p.lureUse:Hide(); p.lureBuy:Hide()
		if showLure and left and left > 0 then
			p.lure.icon:SetTexture(own and PR.ItemIcon(own[1]) or "Interface\\Icons\\INV_Misc_Orb_03")
			p.lure.t1:SetText("|cff6fd36a" .. L.FISH_LURE_ON .. "|r")
			p.lure.t2:SetText(string.format(L.FISH_LURE_LEFT, math.ceil(left / 60)))
			p.lure:Show()
			y = y + 40
		elseif own then
			FI.lureId = own[1]
			p.lure.icon:SetTexture(PR.ItemIcon(own[1]))
			p.lure.t1:SetText(string.format(L.FISH_LURE_HAVE, PR.ItemName(own[1]), own[2]))
			p.lure.t2:SetText(L.FISH_LURE_CLICK)
			p.lureUse:SetAttribute("macrotext", "/use item:" .. own[1] .. "\n/use 16")
			p.lureUse:Show()
			p.lure:Show()
			y = y + 40
		elseif showLure then
			FI.buy = FI.buyCache
			if FI.buy then
				p.lure.icon:SetTexture(PR.ItemIcon(FI.buy.id))
				p.lure.t1:SetText(string.format(L.FISH_LURE_BUY, PR.ItemName(FI.buy.id), FI.buy.bonus))
				local where = (FI.buy.name or "?") .. (FI.buy.map and (" · " .. ZName(FI.buy.map)) or "")
				if FI.buy.d then where = where .. string.format(" · ~%d m", math.floor(FI.buy.d + 0.5)) end
				p.lure.t2:SetText(where)
				p.lureBuy:Show()
			else
				p.lure.icon:SetTexture("Interface\\Icons\\INV_Misc_Orb_03")
				p.lure.t1:SetText(L.FISH_LURE_NONE)
				p.lure.t2:SetText("")
			end
			p.lure:Show()
			y = y + 40
		else
			p.lure:Hide()
		end
		-- espaço
		p.space:ClearAllPoints(); p.space:SetPoint("TOPLEFT", 10, -y); p.space:SetPoint("RIGHT", p, "RIGHT", -10, 0)
		SpaceText()
		y = y + 20
		-- peixes desta pescaria: quantos, quanto valem, há quanto tempo
		-- (aparece já no primeiro lançamento, mesmo com zero)
		local ss = FI.Session(false)
		if ss then
			p.catch:ClearAllPoints(); p.catch:SetPoint("TOPLEFT", 10, -y); p.catch:SetPoint("RIGHT", p, "RIGHT", -10, 0)
			local value, mins = FI.Totals(ss)
			if (ss.n or 0) > 0 then
				p.catch:SetText(string.format(L.FISH_CATCH, ss.n, FI.Money(value), mins))
			else
				p.catch:SetText(string.format(L.FISH_CATCH0, mins))
			end
			p.catch:Show()
			y = y + 18
		else
			p.catch:Hide()
		end
		-- voltar a arma
		local pv = Prev()
		if pv.mh then
			p.back:ClearAllPoints(); p.back:SetPoint("TOPLEFT", 8, -y)
			p.back.icon:SetTexture(PR.ItemIcon(pv.mh))
			p.back.t1:SetText(string.format(L.FISH_BACK, PR.ItemName(pv.mh)))
			p.back.t2:SetText(pv.oh and string.format(L.FISH_BACK_OH, PR.ItemName(pv.oh)) or L.FISH_BACK_SUB)
			local m = BackMacro()
			if m then p.backBtn:SetAttribute("macrotext", m) end
			p.back:Show()
			y = y + 40
		else
			p.back:Hide()
		end
		p:SetHeight(y + 4)
	end

	-- liga/desliga tudo conforme a vara, o movimento e o combate
	local pending = false
	function FI.Sync()
		if not NS.db then return end
		if Locked() then pending = true; if p and p:IsShown() then FI.Paint() end return end
		pending = false
		local on = FI.HasPole() and O().fish ~= false
		if on then
			Build()
			local _, _, name = FI.Skill()
			FI.spell = name
			if name then FI.cast:SetAttribute("spell", name) end
			if not p:IsShown() then
				FI.HideSummary()
				FI.buyCache = (O().fishLure ~= false and not FI.BestOwned()) and FI.BestToBuy() or nil
				p:Show()
			end
			if O().fishSpace ~= false then
				SaveCVars()
				SetBind(moving and nil or (channel and "reel" or "cast"))
			else
				SetBind(nil)
			end
			FI.Paint()
		else
			if p then
				SetBind(nil)
				if opts then opts:Hide() end
				p.flashAG:Stop(); p.flash:Hide()
				-- (guardou a vara: o resumo da pescaria)
				if p:IsShown() then FI.EndSession() end
				p:Hide()
			end
			Restore()
		end
	end

	local function IsFishCast(unit, spellID)
		if unit ~= "player" then return false end
		if Plain(spellID) and FI.spellID and spellID == FI.spellID then return true end
		-- (o Espaço acabou de lançar: é a pesca, seja qual for o nome do feitiço no Forever)
		if FI.castAt and GetTime() - FI.castAt < 1.5 then
			if Plain(spellID) then FI.spellID = spellID end
			return true
		end
		if not FI.spell or not Plain(spellID) then return false end
		local n
		if C_Spell and C_Spell.GetSpellName then
			local ok, v = pcall(C_Spell.GetSpellName, spellID)
			n = ok and v or nil
		elseif GetSpellInfo then
			local ok, v = pcall(GetSpellInfo, spellID)
			n = ok and v or nil
		end
		return Plain(n) and n == FI.spell
	end

	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_STARTED_MOVING",
		"PLAYER_STOPPED_MOVING", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_INVENTORY_CHANGED",
		"BAG_UPDATE_DELAYED", "PLAYER_LOGOUT", "ZONE_CHANGED_NEW_AREA", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_CHANNEL_START", "player")
	pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_CHANNEL_STOP", "player")
	local gearSoon = false
	ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
		if not NS.db then return end
		if event == "PLAYER_LOGIN" then
			-- (o jogo fechou no meio da pesca: o som e o "interagir" voltam ao que eram)
			Restore()
			lastNonPole = nil
			SnapGear()
			return FI.Sync()
		end
		if event == "PLAYER_LOGOUT" then
			if bound and p and not Locked() then ClearOverrideBindings(p) end
			return Restore()
		end
		if event == "PLAYER_EQUIPMENT_CHANGED" then
			if a1 ~= 16 and a1 ~= 17 then return end
			-- (trocar para a vara mexe nas duas mãos: espera as duas trocas)
			if gearSoon then return end
			gearSoon = true
			C_Timer.After(0.15, function()
				gearSoon = false
				SnapGear()
				FI.Sync()
			end)
			return
		end
		if not (p and p:IsShown()) then return end
		if event == "LOOT_READY" or event == "LOOT_OPENED" then
			CountLoot()
			return FI.Paint()
		elseif event == "LOOT_CLOSED" then
			FI.LootClosed()
			return
		end
		if event == "UNIT_SPELLCAST_CHANNEL_START" then
			local fish = IsFishCast(a1, a3)
			-- (para contar: qualquer canalização sua com a vara na mão é pescar, mesmo
			-- se o nome do feitiço no Forever não bater com o da profissão)
			if a1 == "player" and (fish or FI.HasPole()) then
				FI.chan = true
				FI.Session(true).last = time()
				if not fish then FI.Paint() end
			end
			if fish then
				channel = true
				Mute()
				if O().fishSpace ~= false then SetBind("reel") end
				FI.Paint()
			end
		elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
			if FI.chan then
				FI.chan = false
				FI.reelAt = GetTime()
			end
			if channel then
				channel = false
				if O().fishSpace ~= false and not moving then SetBind("cast") end
				FI.Paint()
			end
		elseif event == "PLAYER_STARTED_MOVING" then
			moving = true
			-- (andando: o Espaço pula de novo; o som volta, porque você parou de pescar)
			SetBind(nil)
			if saved and saved.amb then
				SetCV("Sound_EnableAmbience", saved.amb); SetCV("Sound_EnableMusic", saved.mus)
				saved.amb, saved.mus = nil, nil
			end
			FI.Paint()
		elseif event == "PLAYER_STOPPED_MOVING" then
			moving = false
			FI.Sync()
		elseif event == "PLAYER_REGEN_DISABLED" then
			-- (este evento vem um instante antes do bloqueio de combate: ainda dá para
			-- tirar o atalho, e em combate o Espaço volta a pular)
			if bound then pcall(ClearOverrideBindings, p); bound = nil end
			if FI.HasPole() and p.back:IsShown() then p.flash:Show(); p.flashAG:Play() end
			FI.Paint()
		elseif event == "PLAYER_REGEN_ENABLED" then
			p.flashAG:Stop(); p.flash:Hide()
			FI.Sync()
		elseif event == "ZONE_CHANGED_NEW_AREA" then
			FI.buyCache = (O().fishLure ~= false and not FI.BestOwned()) and FI.BestToBuy() or nil
			FI.Paint()
		else
			FI.Paint()
		end
	end)
	-- (saiu de combate com algo pendente: aplica)
	local ev2 = CreateFrame("Frame")
	ev2:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev2:SetScript("OnEvent", function() if pending then FI.Sync() end end)

	-- arrastar no modo de edição da Engenhoca
	if NS.Movers then
		NS.Movers.Register({
			key = "fish", name = L.MV_FISH, order = 72,
			active = function() return O().fish ~= false end,
			frame = function() return Build() end,
			set = function(x, y)
				O().fishPos = { x = x, y = y }
				FI.Place()
			end,
			reset = function()
				O().fishPos = nil
				FI.Place()
			end,
		})
	end
end
