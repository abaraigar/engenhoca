-- Engenhoca - Melhorias (trazido do TioUI, código nosso)
-- Uma aba nova na janela do personagem (embaixo das abas do lado direito)
-- abre, colado à direita, a lista de itens de masmorra e de missão de
-- masmorra que deixam o seu personagem mais forte, para o seu nível.
--
-- De onde vem cada coisa:
--   saque e recompensas: ForeverDungeonJournal (lido com o jogo rodando pela
--     tabela pública dele, ForeverDungeonJournal_NS.DB; sem ele só avisa)
--   atributos do item: o próprio jogo (GetItemInfo / GetItemStats)
--   preço no leilão: a varredura da própria Engenhoca (aba Leilão)
--   entrada da masmorra / quem dá a missão: Questie (funções públicas)
--
-- Pontos: soma dos atributos com pesos por função (Força, Agilidade, tank,
-- dano mágico, cura). Os pesos são uma estimativa, não um "BiS" oficial.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local M = {}
NS.Upgrades = M

NS.DEFAULTS.up = {
	tab = true,      -- aba na janela do personagem
	open = false,    -- a lista estava aberta
	role = "auto",   -- "auto" ou str/agi/tank/caster/healer
	ahead = 2,       -- itens até X níveis acima do seu
	quests = true,   -- recompensas de missão de masmorra
	perSlot = 3,     -- opções por parte do corpo
	minTotal = 5,    -- melhora mínima no personagem todo, em décimos de % (5 = 0,5%)
	badges = false,  -- a % nas peças da janela do personagem (o usuário não gostou: desligada)
	view = "list",   -- "list" (itens), "stats" (como ficariam os atributos) ou "hunt" (lista para pegar)
	huntNotice = true, -- ao entrar na masmorra: o que da lista dá para pegar ali
	dgWin = true,    -- ao entrar na masmorra: janelinha com o que de lá melhora o personagem (com a %)
	questMarks = true, -- recompensa de missão: moeda na que vale mais ouro, seta e % na que mais melhora
	maxPrice = 0,    -- filtro Leilão: preço máximo por peça, em ouro (0 = sem limite)
	rich = false,    -- filtro Leilão: true = maior melhoria (ignora o preço)
	budget = false,  -- filtro Leilão: true = "Gastar até" (a melhor combinação que cabe no valor)
	spend = 0,       -- "Gastar até", em ouro (0 = todo o seu ouro)
	armorMode = "best", -- "best" (só melhor armadura), "step" (+1 abaixo), "all" (até a melhor)
	weapons = "auto", -- "auto" (segue a arma que usa), "2h" (duas mãos), "1h" (uma mão + escudo/secundária)
	itemTip = true,  -- origem e % de melhoria na dica global de itens
	-- Filtro avançado (botão "Filtro"): atributos exigidos (com mínimo/máximo), "qualquer um",
	-- DPS e dano médio mínimos da arma, preço por peça (ouro), só conjunto, mostrar o que não
	-- melhora e a ordem da lista ("gain" melhoria, "price" preço, "stat" soma dos atributos)
	adv = { stats = {}, any = false, dps = 0, avg = 0, pmin = 0, pmax = 0, set = false, notUp = false, allLv = false, noRaid = false, sort = "gain" },
}
local function D() return NS.db.up end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v, kind)
	if IsSecret(v) then return nil end
	if kind and type(v) ~= kind then return nil end
	return v
end

------------------------------------------------------------------------
-- Classe, armadura e armas
------------------------------------------------------------------------
-- melhor tipo de armadura (1 tecido, 2 couro, 3 malha, 4 placa) por nível
local function BestArmor(class, level)
	if class == "WARRIOR" or class == "PALADIN" then return level >= 40 and 4 or 3 end
	if class == "HUNTER" or class == "SHAMAN" then return level >= 40 and 3 or 2 end
	if class == "DEATHKNIGHT" then return 4 end
	if class == "ROGUE" or class == "DRUID" or class == "MONK" or class == "DEMONHUNTER" then return 2 end
	return 1
end
M.BestArmor = BestArmor
local ARMOR_WORD = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4 }

local function Set(...)
	local t = {}
	for i = 1, select("#", ...) do t[select(i, ...)] = true end
	return t
end
-- armas por classe (tipo de arma do jogo): 0 machado 1M, 1 machado 2M, 2 arco,
-- 3 arma de fogo, 4 maça 1M, 5 maça 2M, 6 haste, 7 espada 1M, 8 espada 2M,
-- 10 cajado, 13 punho, 15 adaga, 16 arremesso, 18 besta, 19 varinha
local WEAPONS = {
	WARRIOR = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
	PALADIN = Set(0, 1, 4, 5, 6, 7, 8),
	HUNTER = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
	ROGUE = Set(2, 3, 4, 7, 13, 15, 16, 18),
	PRIEST = Set(4, 10, 15, 19),
	SHAMAN = Set(0, 1, 4, 5, 10, 13, 15),
	MAGE = Set(7, 10, 15, 19),
	WARLOCK = Set(7, 10, 15, 19),
	DRUID = Set(4, 5, 6, 10, 13, 15),
	DEATHKNIGHT = Set(0, 1, 4, 5, 6, 7, 8),
}
local SHIELD = Set("WARRIOR", "PALADIN", "SHAMAN")
local DUAL_WIELD = Set("WARRIOR", "ROGUE", "HUNTER", "DEATHKNIGHT")
function M.ArmorMin(maxA)
	local m = NS.db and D().armorMode or "best"
	if m == "all" then return 1 end
	if m == "step" then return math.max(1, maxA - 1) end
	return maxA
end
function M.ArmorOptions(maxA)
	if maxA <= 1 then return { "best" } end
	if maxA == 2 then return { "best", "all" } end
	return { "best", "step", "all" }
end
function M.ArmorLabel(class, level)
	local maxA = BestArmor(class, level)
	local m = NS.db and D().armorMode or "best"
	local top = L["UP_ARMOR_" .. maxA] or ""
	if m == "all" then
		if maxA == 2 then return string.format(L.UP_ARMOR_PLUS, L.UP_ARMOR_2, L.UP_ARMOR_1) end
		return string.format(L.UP_ARMOR_UPTO, top)
	end
	if m == "step" and maxA > 2 then
		return string.format(L.UP_ARMOR_PLUS, top, L["UP_ARMOR_" .. (maxA - 1)] or "")
	end
	return string.format(L.UP_ARMOR_ONLY, top)
end
-- Armas: "auto" segue a que você usa; "2h" só duas mãos; "1h_sh" uma mão + escudo;
-- "1h_oh" uma mão + item de segurar na mão secundária; "1h_dw" uma arma em cada mão.
-- Nos modos de uma mão, cada mão compara com o que você já tem DAQUELE TIPO (vestido ou na bolsa)
-- ou com nada; o resumo tira da conta a arma de duas mãos / a peça de outro tipo que sai da mão secundária.
local TWO_H = { 1, 5, 6, 8, 10 }      -- machado, maça, espada de 2 mãos, arma de haste, cajado
local ONE_H = { 0, 4, 7, 13, 15 }     -- machado, maça, espada de 1 mão, punho, adaga
local NO_HELD = Set("WARRIOR", "ROGUE", "HUNTER", "DEATHKNIGHT") -- (sem mana: item de segurar não serve)
local OH_LOCS = {
	["1h_sh"] = { INVTYPE_SHIELD = true },
	["1h_oh"] = { INVTYPE_HOLDABLE = true },
	["1h_dw"] = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true },
}
local function AnyOf(set, ids)
	for _, i in ipairs(ids) do if set[i] then return true end end
	return false
end
-- as escolhas que a classe pode usar (com menos de 2 jeitos de verdade o botão nem aparece)
function M.WeaponOptions(class, role)
	local w = WEAPONS[class] or {}
	local has1H = AnyOf(w, ONE_H)
	local o = { "auto" }
	if has1H and AnyOf(w, TWO_H) then o[#o + 1] = "2h" end
	if has1H then
		if SHIELD[class] then o[#o + 1] = "1h_sh" end
		if not NO_HELD[class] then o[#o + 1] = "1h_oh" end
		if M.CanDualWield(class, role) then o[#o + 1] = "1h_dw" end
	end
	return o
end
local function WeaponMode(class, role)
	local m = NS.db and D().weapons or "auto"
	if m == "1h" then m = SHIELD[class] and "1h_sh" or "1h_oh" end -- (versão de teste antiga)
	if m == "auto" or not class then return "auto" end
	for _, k in ipairs(M.WeaponOptions(class, role)) do
		if k == m then return m end
	end
	return "auto"
end
M.WeaponMode = WeaponMode
local WPN_LABEL = { auto = "UP_WPN_AUTO", ["2h"] = "UP_WPN_2H", ["1h_sh"] = "UP_WPN_1H_SH", ["1h_oh"] = "UP_WPN_1H_OH", ["1h_dw"] = "UP_WPN_1H_DW" }
function M.WeaponLabel(class, role)
	return L[WPN_LABEL[WeaponMode(class, role)]] or L.UP_WPN_AUTO
end
function M.CanDualWield(class, role)
	if DUAL_WIELD[class] then return true end
	if class == "SHAMAN" then
		-- (Aperfeiçoamento/Força NÃO garante: no WoW Forever o Xamã pode não ter "Empunhar Duas Armas";
		-- só vale se ele conhece a habilidade ou já está com uma arma na mão secundária)
		if IsSpellKnown and (IsSpellKnown(30798) or IsSpellKnown(674)) then return true end
		if IsPlayerSpell and (IsPlayerSpell(30798) or IsPlayerSpell(674)) then return true end
		if GetInventoryItemLink then
			local ok, oh = pcall(GetInventoryItemLink, "player", 17)
			oh = ok and Plain(oh, "string") or nil
			local inst = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
			if oh and inst then
				local okI, _, _, _, _, _, cid = pcall(inst, oh)
				if okI and cid == 2 then return true end
			end
		end
	end
	return false
end

-- função de cada árvore (na ordem do jogo), quando o nome não diz
local CLASS_ROLES = {
	WARRIOR = { "str", "str", "tank" }, PALADIN = { "healer", "tank", "str" },
	HUNTER = { "agi", "agi", "agi" }, ROGUE = { "agi", "agi", "agi" },
	PRIEST = { "healer", "healer", "caster" }, SHAMAN = { "caster", "str", "healer" },
	MAGE = { "caster", "caster", "caster" }, WARLOCK = { "caster", "caster", "caster" },
	DRUID = { "caster", "agi", "healer" }, DEATHKNIGHT = { "tank", "str", "str" },
}
-- pelo nome da árvore (português e inglês); o primeiro que bater vale
local NAME_ROLES = {
	-- "Combate Elemental" (xamã) antes de "Combat" (ladino)
	{ "Elemental", "caster" },
	{ "Prote", "tank" }, { "Protection", "tank" },
	{ "Restaura", "healer" }, { "Restoration", "healer" }, { "Disciplin", "healer" }, { "Sagrad", "healer" }, { "Holy", "healer" },
	{ "Aperfei", "str" }, { "Enhancement", "str" }, { "Retribu", "str" },
	{ "Armas", "str" }, { "Arms", "str" }, { "Fúria", "str" }, { "Fury", "str" },
	{ "Feral", "agi" }, { "Combat", "agi" }, { "Assassin", "agi" }, { "Subter", "agi" }, { "Subtlety", "agi" },
	{ "Elemental", "caster" }, { "Equil", "caster" }, { "Balance", "caster" },
}
local ROLES = { "str", "agi", "tank", "caster", "healer" }
M.ROLES = ROLES

-- pesos por ponto de atributo
-- DPS da arma: 14 de poder de ataque = 1 de DPS (regra clássica), então 1 de DPS vale 14x o AP
local WPN_DPS = 0.45 * 14
local WEIGHTS = {
	str = { STR = 1.0, AGI = 0.6, AP = 0.45, CRIT = 0.8, HIT = 0.9, HASTE = 0.6, MASTERY = 0.5, VERS = 0.5,
		STA = 0.25, INT = 0.1, ARMOR = 0.005, DPS = WPN_DPS },
	agi = { AGI = 1.0, STR = 0.4, AP = 0.45, CRIT = 0.8, HIT = 0.9, HASTE = 0.6, MASTERY = 0.5, VERS = 0.5,
		STA = 0.25, ARMOR = 0.005, DPS = WPN_DPS },
	tank = { STA = 1.0, ARMOR = 0.04, DEF = 1.0, DODGE = 0.9, PARRY = 0.8, BLOCK = 0.6, BLOCKV = 0.3,
		STR = 0.5, AGI = 0.5, HIT = 0.3, VERS = 0.5, MASTERY = 0.4, DPS = 1.0 },
	caster = { INT = 0.6, SP = 1.0, CRIT = 0.7, HIT = 0.9, HASTE = 0.7, MASTERY = 0.5, VERS = 0.5,
		SPI = 0.2, STA = 0.25, MP5 = 0.8 },
	healer = { INT = 0.8, SP = 0.9, HEAL = 1.0, SPI = 0.55, MP5 = 1.5, CRIT = 0.5, HASTE = 0.6,
		MASTERY = 0.4, VERS = 0.4, STA = 0.25 },
}
-- xamã e paladino corpo a corpo também usam mana e feitiços
local HYBRID = { SHAMAN = true, PALADIN = true }
local HYBRID_STR = { INT = 0.3, SP = 0.3, MP5 = 0.3, SPI = 0.05 }
-- dano de UMA escola ("aumenta o dano causado por feitiços e efeitos de Natureza"): vale o Poder
-- mágico vezes o quanto a classe usa aquela escola (só para dano: bônus de dano não ajuda a cura)
local SCHOOL_SHARE = {
	SHAMAN = { SP_NAT = 1.0, SP_FIRE = 0.35, SP_FROST = 0.25 },
	WARLOCK = { SP_SHADOW = 1.0, SP_FIRE = 0.6 },
	PRIEST = { SP_SHADOW = 1.0, SP_HOLY = 0.4 },
	DRUID = { SP_NAT = 1.0, SP_ARCANE = 0.8 },
	PALADIN = { SP_HOLY = 1.0 },
	DEATHKNIGHT = { SP_FROST = 0.6, SP_SHADOW = 0.6 },
	MAGE = { SP_ARCANE = 0.7, SP_FIRE = 0.7, SP_FROST = 0.7 },
}
-- Mago: pela árvore (1 Arcano, 2 Fogo, 3 Gelo)
local MAGE_TREE = {
	{ SP_ARCANE = 1.0, SP_FIRE = 0.25, SP_FROST = 0.3 },
	{ SP_FIRE = 1.0, SP_ARCANE = 0.25, SP_FROST = 0.2 },
	{ SP_FROST = 1.0, SP_ARCANE = 0.25, SP_FIRE = 0.2 },
}
local function SchoolShare(class)
	if class == "MAGE" and M.MainTree then
		local _, idx = M.MainTree()
		if MAGE_TREE[idx] then return MAGE_TREE[idx] end
	end
	return SCHOOL_SHARE[class]
end
-- arma de longe (DPS_R): o caçador vive dela (e a corpo a corpo vale menos); guerreiro, ladino e
-- tank só puxam com ela; quem lança feitiços usa a varinha
local wCache = {}
local function WeightsFor(class, role)
	local tree = class == "MAGE" and M.MainTree and select(2, M.MainTree()) or ""
	local ck = tostring(class) .. ":" .. tostring(role) .. ":" .. tostring(tree)
	local hit = wCache[ck]
	if hit then return hit[1], hit[2] end
	local w = WEIGHTS[role] or WEIGHTS.str
	local hyb = role == "str" and HYBRID[class]
	local share = role ~= "healer" and SchoolShare(class) or nil
	local t = {}
	for k, v in pairs(w) do t[k] = v end
	if hyb then for k, v in pairs(HYBRID_STR) do t[k] = v end end
	local sp = t.SP or 0
	if share and sp > 0 then
		for code, f in pairs(share) do t[code] = sp * f end
	end
	-- druida em forma de gato/urso: o DPS da arma não entra no golpe
	if class == "DRUID" and t.DPS then t.DPS = 0 end
	if class == "HUNTER" then
		t.DPS_R = WPN_DPS
		if role ~= "tank" then t.DPS = 0.8 end
		t.INT = math.max(t.INT or 0, 0.25) -- (o caçador usa mana)
		t.MP5 = math.max(t.MP5 or 0, 0.2)
	elseif role == "caster" then
		t.DPS_R = 0.6
	elseif role == "healer" then
		t.DPS_R = 0.3
	else
		t.DPS_R = 0.4
	end
	local wk = hyb and (role .. "+h") or role
	wCache[ck] = { t, wk }
	return t, wk
end

-- nome do atributo no jogo (ITEM_MOD_..._SHORT) -> sigla; a ordem importa
local STAT_KEYS = {
	{ "NATURE_DAMAGE_DONE", "SP_NAT" }, { "FIRE_DAMAGE_DONE", "SP_FIRE" }, { "FROST_DAMAGE_DONE", "SP_FROST" },
	{ "SHADOW_DAMAGE_DONE", "SP_SHADOW" }, { "ARCANE_DAMAGE_DONE", "SP_ARCANE" }, { "HOLY_DAMAGE_DONE", "SP_HOLY" },
	{ "STRENGTH", "STR" }, { "AGILITY", "AGI" }, { "STAMINA", "STA" }, { "INTELLECT", "INT" },
	{ "SPIRIT", "SPI" }, { "ATTACK_POWER", "AP" }, { "SPELL_HEALING", "HEAL" }, { "HEALING", "HEAL" },
	{ "SPELL_POWER", "SP" }, { "SPELL_DAMAGE", "SP" }, { "CRIT", "CRIT" }, { "HIT_RATING", "HIT" },
	{ "HIT_", "HIT" }, { "HASTE", "HASTE" }, { "MASTERY", "MASTERY" }, { "VERSATILITY", "VERS" },
	{ "MANA_REGENERATION", "MP5" }, { "POWER_REGEN0", "MP5" }, { "DEFENSE", "DEF" }, { "DODGE", "DODGE" },
	{ "PARRY", "PARRY" }, { "BLOCK_VALUE", "BLOCKV" }, { "BLOCK", "BLOCK" },
	{ "DAMAGE_PER_SECOND", "DPS" }, { "RESISTANCE0_NAME", "ARMOR" },
}
-- bônus só contra um tipo de inimigo ("contra Mortos-vivos") não contam
local CONDITIONAL = { "UNDEAD", "DEMON", "BEAST", "HUMANOID", "ELEMENTAL", "DRAGON", "GIANT", "MECHANICAL" }
local statCache = {}
local function StatCode(key)
	local c = statCache[key]
	if c == nil then
		c = false
		local cond = false
		for _, w in ipairs(CONDITIONAL) do
			if key:find(w, 1, true) then cond = true break end
		end
		-- e pelo nome no jogo ("... contra Humanoides", "... vs. Undead")
		local name = rawget(_G, key)
		if type(name) == "string" then
			local low = name:lower()
			if low:find(" contra ", 1, true) or low:find(" vs", 1, true) or low:find(" versus ", 1, true) then cond = true end
		end
		for _, p in ipairs(cond and {} or STAT_KEYS) do
			if key:find(p[1], 1, true) then c = p[2] break end
		end
		statCache[key] = c
	end
	return c or nil
end
-- Forever: peça de cura também dá dano mágico (⅓ da cura) e o jogo mostra os
-- dois ("+15 de cura / +5 de dano"). Aqui o "dano mágico" (SP) já vale para
-- cura também, então a cura extra da peça é a cura menos esse dano; sem isso a
-- peça de cura contava ⅓ a mais (15 + 5 = 20). Peça antiga com "dano e cura X"
-- nos dois campos fica certa também (X de dano, X de cura).
function M.FixStats(st)
	if type(st) ~= "table" then return st end
	local sp, healKeys = 0, nil
	for k, v in pairs(st) do
		local code = type(k) == "string" and StatCode(k)
		local n = Plain(v, "number")
		if n and code == "SP" then sp = sp + n
		elseif n and code == "HEAL" then healKeys = healKeys or {} healKeys[#healKeys + 1] = k end
	end
	if not healKeys or sp <= 0 then return st end
	local out = {}
	for k, v in pairs(st) do out[k] = v end
	for _, k in ipairs(healKeys) do
		local n = Plain(st[k], "number") or 0
		local cut = math.min(n, sp)
		out[k] = n - cut
		sp = sp - cut
	end
	return out
end

-- onde cada tipo de item vai (anéis e berloques: 2 lugares)
local LOC_SLOTS = {
	INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
	INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
	INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15,
	INVTYPE_WEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_2HWEAPON = 16,
	INVTYPE_SHIELD = 17, INVTYPE_WEAPONOFFHAND = 17, INVTYPE_HOLDABLE = 17,
	INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18,
}
-- (12 e 14: o segundo anel / berloque, comparado com o mais forte dos dois que você usa)
local SLOT_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local EQ_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local function SlotName(slot)
	if slot == 16 and UnitClass then
		local _, cls = UnitClass("player")
		if cls and M.CanDualWield(cls) then return L.UP_MH end
	end
	return L["UP_SLOT_" .. slot]
end
M.SlotName = SlotName

------------------------------------------------------------------------
-- Dungeon Journal (público: ForeverDungeonJournal_NS)
------------------------------------------------------------------------
local function FDJ()
	local ns = rawget(_G, "ForeverDungeonJournal_NS")
	if type(ns) == "table" and type(ns.DB) == "table" then return ns.DB end
end
local function FDJText(kind, key)
	local ns = rawget(_G, "ForeverDungeonJournal_NS")
	local loc = GetLocale and GetLocale()
	local t = type(ns) == "table" and type(ns.ContentLocales) == "table" and ns.ContentLocales[loc]
	t = type(t) == "table" and t[kind]
	local v = type(t) == "table" and t[key]
	if kind == "dungeons" or kind == "quests" then v = type(v) == "table" and v.name or nil end
	return type(v) == "string" and v ~= "" and v or nil
end
-- raides: a lista pública do Forever Dungeon Journal (ns.RAIDS[i].page = nome no DB)
M.raidSet = nil
function M.IsRaid(dname)
	if type(dname) ~= "string" then return false end
	if not M.raidSet then
		local set = {}
		local ns = rawget(_G, "ForeverDungeonJournal_NS")
		local r = type(ns) == "table" and rawget(ns, "RAIDS")
		if type(r) == "table" then
			for _, e in ipairs(r) do
				if type(e) == "table" and type(e.page) == "string" then set[e.page] = true end
			end
		end
		if next(set) == nil then
			set = { ["Barrow Deeps"] = true, ["Hyjal Summit"] = true, ["Onyxia's Lair"] = true }
		end
		M.raidSet = set
	end
	return M.raidSet[dname] == true
end
local function FDJOpenItem(id)
	local ns = rawget(_G, "ForeverDungeonJournal_NS")
	local fn = type(ns) == "table" and rawget(ns, "OpenItemSource")
	if type(fn) ~= "function" or type(id) ~= "number" then return false end
	local ok, opened = pcall(fn, id)
	return ok and opened and true or false
end

------------------------------------------------------------------------
-- Itens
------------------------------------------------------------------------
local pending, pendingCount = {}, 0
-- o que o jogo diz de cada item não muda: lê uma vez só (a lista tem centenas
-- de itens; perguntar de novo a cada conta deixava a aba "travando" ao abrir)
local infoCache = {}
local function ItemInfo(id)
	local hit = infoCache[id]
	if hit then return hit end
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return nil end
	local ok, name, link, quality, ilvl, minLv, _, _, _, loc, icon, sell, classID, subID, bind, _, setID = pcall(fn, id)
	local nid = type(id) == "number" and id or tonumber(tostring(id):match("item:(%d+)"))
	if not ok or type(name) ~= "string" or type(link) ~= "string" then
		if nid and not pending[nid] then
			pending[nid] = true
			pendingCount = pendingCount + 1
			if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, nid) end
		end
		return nil
	end
	local info = { id = nid or tonumber(link:match("item:(%d+)")), name = name, link = link, quality = quality or 1, ilvl = ilvl or 0,
		minLv = minLv or 0, loc = loc or "", icon = icon, classID = classID, subID = subID, bind = bind,
		sell = type(sell) == "number" and sell or 0, setID = Plain(setID, "number") }
	if id ~= nil then infoCache[id] = info end
	return info
end

-- atributos por link (as peças do leilão são milhares: lê uma vez só)
local statsCache = {}
local function StatsOf(link)
	local st = statsCache[link]
	if st then return st end
	local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
	if not fn then return nil end
	local ok, t = pcall(fn, link)
	if not ok or type(t) ~= "table" then return nil end
	t = M.FixStats(t)
	if next(t) ~= nil then statsCache[link] = t end
	return t
end
local IsRangedLink
do
	local RANGED_LOC = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
	local rangedCache = {}
	IsRangedLink = function(link)
		local c = rangedCache[link]
		if c == nil then
			c = false
			local inst = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
			if inst then
				local ok, _, _, _, loc = pcall(inst, link)
				c = ok and RANGED_LOC[loc] or false
			end
			rangedCache[link] = c
		end
		return c
	end
end
local function Score(link, weights)
	if not link then return 0 end
	local stats = StatsOf(link)
	if not stats then return 0 end
	local s = 0
	for key, v in pairs(stats) do
		local code = type(key) == "string" and StatCode(key)
		local n = Plain(v, "number")
		local w = code and weights[code]
		if code == "DPS" and weights.DPS_R and IsRangedLink(link) then w = weights.DPS_R end
		if n and w then s = s + n * w end
	end
	return s
end
M.Score = Score

-- "Classes: Mago": item só de outra classe não serve (lê a dica do jogo uma vez por item)
local classOK = {}
local classPat
local function ClassAllowed(link, id)
	if not (link and id) then return true end
	local c = classOK[id]
	if c ~= nil then return c end
	local TI = C_TooltipInfo
	local fmt = rawget(_G, "ITEM_CLASSES_ALLOWED")
	if not (TI and TI.GetHyperlink and type(fmt) == "string") then return true end
	if not classPat then
		local p = fmt:gsub("%%s", "\0")
		p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		classPat = "^" .. p:gsub("%z", "(.+)") .. "$"
	end
	local ok, data = pcall(TI.GetHyperlink, link)
	if not (ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 0) then return true end
	local me, cls = UnitClass("player")
	local mine = {}
	if type(me) == "string" then mine[me] = true end
	for _, t in ipairs({ rawget(_G, "LOCALIZED_CLASS_NAMES_MALE"), rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE") }) do
		if type(t) == "table" and cls and t[cls] then mine[t[cls]] = true end
	end
	c = true
	for _, ln in ipairs(data.lines) do
		local txt = Plain(ln.leftText, "string")
		if txt then
			txt = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			local list = txt:match(classPat)
			if list then
				c = false
				for part in list:gmatch("[^,]+") do
					local name = part:gsub("^%s+", ""):gsub("%s+$", "")
					if mine[name] then c = true break end
				end
				break
			end
		end
	end
	classOK[id] = c
	return c
end
M.ClassAllowed = ClassAllowed

------------------------------------------------------------------------
-- Filtro avançado: atributos exigidos, arma, conjunto, preço por peça
------------------------------------------------------------------------
local AF = {}
do
	local ADV_STATS = { "STR", "AGI", "STA", "INT", "SPI", "AP", "SP", "HEAL", "CRIT", "HIT", "HASTE", "MP5",
		"DEF", "DODGE", "PARRY", "BLOCK", "BLOCKV", "ARMOR" }
	M.ADV_STATS = ADV_STATS
	-- Totais: somam o que vale a mesma coisa para a sua classe (como os "pseudo" do Path of Exile)
	local ADV_TOTALS = {}
	local totalsIn = false
	local function AddTotals()
		if totalsIn then return end
		local _, cls = UnitClass("player")
		if not cls then return end
		totalsIn = true
		local noMana = cls == "WARRIOR" or cls == "ROGUE" or cls == "DEATHKNIGHT"
		local caster = cls == "MAGE" or cls == "WARLOCK" or cls == "PRIEST"
		local physical = cls == "WARRIOR" or cls == "ROGUE" or cls == "HUNTER" or cls == "DEATHKNIGHT"
		local healer = cls == "PRIEST" or cls == "PALADIN" or cls == "SHAMAN" or cls == "DRUID"
		ADV_TOTALS[#ADV_TOTALS + 1] = "T_HP"
		if not noMana then ADV_TOTALS[#ADV_TOTALS + 1] = "T_MANA" end
		if not caster then ADV_TOTALS[#ADV_TOTALS + 1] = "T_AP" end
		if not physical then ADV_TOTALS[#ADV_TOTALS + 1] = "T_SPELL" end
		if healer then ADV_TOTALS[#ADV_TOTALS + 1] = "T_HEAL" end
	end
	-- atributos + totais, na ordem da tela
	local allCodes
	local function AllCodes()
		if not (allCodes and totalsIn) then
			allCodes = {}
			for _, c in ipairs(ADV_STATS) do allCodes[#allCodes + 1] = c end
			for _, c in ipairs(ADV_TOTALS) do allCodes[#allCodes + 1] = c end
		end
		return allCodes
	end
	-- dano das escolas que a SUA classe usa (xamã: Natureza; bruxo: Sombra e Fogo...):
	-- entram no fim da lista quando o jogo já diz a classe
	local SCHOOLS = { "SP_NAT", "SP_FIRE", "SP_FROST", "SP_SHADOW", "SP_ARCANE", "SP_HOLY" }
	local schoolsIn = false
	local function AddSchools()
		if schoolsIn then return end
		local _, cls = UnitClass("player")
		if not cls then return end
		schoolsIn = true
		local share = SCHOOL_SHARE[cls]
		if not share then return end
		for _, code in ipairs(SCHOOLS) do
			if (share[code] or 0) >= 0.6 then ADV_STATS[#ADV_STATS + 1] = code end
		end
	end
	local function Adv()
		AddSchools()
		AddTotals()
		local d = D()
		local a = type(d.adv) == "table" and d.adv or {}
		d.adv = a
		if type(a.stats) ~= "table" then a.stats = {} end
		a.dps, a.avg = tonumber(a.dps) or 0, tonumber(a.avg) or 0
		a.pmin, a.pmax = tonumber(a.pmin) or 0, tonumber(a.pmax) or 0
		a.sumMin = tonumber(a.sumMin) or 0
		if a.sort ~= "price" and a.sort ~= "stat" then a.sort = "gain" end
		return a
	end
	M.Adv = Adv
	-- quantas condições restringem a lista
	local function AdvCount(a)
		local n = 0
		for _ in pairs(a.stats) do n = n + 1 end
		if a.dps > 0 then n = n + 1 end
		if a.avg > 0 then n = n + 1 end
		if a.pmin > 0 or a.pmax > 0 then n = n + 1 end
		if a.set then n = n + 1 end
		if a.noRaid then n = n + 1 end
		return n
	end
	local function AdvOn(a) return AdvCount(a) > 0 or a.notUp == true or a.allLv == true or a.noRaid == true or a.sort ~= "gain" end
	local function AdvReset()
		local a = Adv()
		wipe(a.stats)
		a.any, a.set, a.notUp, a.allLv, a.noRaid, a.sort = false, false, false, false, false, "gain"
		a.sumOn, a.sumMin = false, 0
		a.dps, a.avg, a.pmin, a.pmax = 0, 0, 0, 0
	end
	-- (o L devolve a própria chave quando falta o texto: nome curto se houver, senão o nome do atributo)
	local function AdvLabel(code)
		local k = "UP_AFS_" .. code
		local v = L[k]
		if v == nil or v == k then v = L["UP_ST_" .. code] end
		return v or code
	end
	local function AdvNum(n)
		n = tonumber(n) or 0
		if n == math.floor(n) then return string.format("%d", n) end
		local s = string.format("%.1f", n)
		if L.DECIMAL == "," then s = s:gsub("%.", ",") end
		return s
	end
	-- o que cada item tem, por sigla (Poder mágico conta também o de uma escola só)
	local totCache = {}
	local function StatTotals(link)
		local t = link and totCache[link]
		if t then return t end
		local st = link and StatsOf(link)
		if not st then return nil end
		t = {}
		local school, sch = 0, {}
		for key, v in pairs(st) do
			local code = type(key) == "string" and StatCode(key)
			local n = Plain(v, "number")
			if code and n then
				if code:find("^SP_") then
					sch[code] = (sch[code] or 0) + n
					school = math.max(school, sch[code])
				else
					t[code] = (t[code] or 0) + n
				end
			end
		end
		-- dano de uma escola = o Poder mágico (vale para todas) + o só daquela escola
		local gen = t.SP or 0
		if school > 0 then t.SP = gen + school end
		for _, code in ipairs(SCHOOLS) do
			local v = gen + (sch[code] or 0)
			if v > 0 then t[code] = v end
		end
		-- totais (as mesmas contas do quadro "Como ficaria")
		local _, cls = UnitClass("player")
		local function Put(code, v) if v and v > 0 then t[code] = v end end
		Put("T_HP", (t.STA or 0) * 10)
		Put("T_MANA", (t.INT or 0) * 15)
		local dd = M.Derive and M.Derive({ AP = t.AP, STR = t.STR, AGI = t.AGI }, cls)
		Put("T_AP", dd and dd.AP or t.AP)
		-- dano mágico: o geral + o de cada escola vezes o quanto a classe usa aquela escola
		local share = cls and SchoolShare(cls)
		local spell = gen
		if share then
			for code, v in pairs(sch) do spell = spell + v * (share[code] or 0) end
		else
			spell = gen + school
		end
		Put("T_SPELL", spell)
		Put("T_HEAL", (t.HEAL or 0) + gen)
		-- "Cura" igual ao tooltip da peça (a cura extra + o dano mágico, que também cura)
		if t.HEAL then t.HEAL = t.HEAL + gen end
		if next(st) ~= nil then totCache[link] = t end
		return t
	end
	local function AdvValue(a, link)
		local t = StatTotals(link)
		if not t then return 0 end
		local v = 0
		for code in pairs(a.stats) do v = v + (t[code] or 0) end
		return v
	end
	-- dano médio da arma ("41 - 77 Dano" na dica do jogo)
	local avgCache, dmgPat = {}, nil
	local function TipLines(link)
		local TI = C_TooltipInfo
		if not (TI and TI.GetHyperlink) then return nil end
		local ok, data = pcall(TI.GetHyperlink, link)
		if ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 0 then return data.lines end
		return nil
	end
	local function TipPattern(fmt, capture)
		local p = fmt:gsub("%%[sd]", "\0")
		p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		return "^" .. p:gsub("%z", capture) .. "$"
	end
	local function AvgDamage(link)
		local v = avgCache[link]
		if v ~= nil then return v or nil end
		local fmt = rawget(_G, "DAMAGE_TEMPLATE")
		if type(fmt) ~= "string" then return nil end
		dmgPat = dmgPat or TipPattern(fmt, "([%%d%%.,]+)")
		local lines = TipLines(link)
		if not lines then return nil end
		v = false
		for _, ln in ipairs(lines) do
			local txt = Plain(ln.leftText, "string")
			local a, b
			if txt then a, b = txt:match(dmgPat) end
			a = a and tonumber((a:gsub(",", ".")))
			b = b and tonumber((b:gsub(",", ".")))
			if a and b then
				v = (a + b) / 2
				break
			end
		end
		avgCache[link] = v
		return v or nil
	end
	-- peça de conjunto: o jogo diz o conjunto (ou a dica mostra "Nome (0/5)")
	local setCache, setPat = {}, nil
	local function IsSetItem(info, link)
		if (info.setID or 0) > 0 then return true end
		local id = info.id
		local c = id and setCache[id]
		if c ~= nil then return c end
		local fmt = rawget(_G, "ITEM_SET_NAME")
		if type(fmt) ~= "string" then return false end
		setPat = setPat or TipPattern(fmt, "(.+)")
		local lines = TipLines(link)
		if not lines then return false end
		c = false
		for _, ln in ipairs(lines) do
			local txt = Plain(ln.leftText, "string")
			if txt and txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match(setPat) then
				c = true
				break
			end
		end
		if id then setCache[id] = c end
		return c
	end
	-- atributos, arma e conjunto (o preço fica na conta, que sabe de onde vem o item)
	local function AdvMatch(a, link, info)
		if next(a.stats) and a.sumOn then
			-- Soma: cada um dentro do mín./máx. dele e a soma de todos pelo menos o valor pedido
			local t = StatTotals(link)
			if not t then return false end
			local sum = 0
			for code, r in pairs(a.stats) do
				local v = t[code] or 0
				local lo = type(r) == "table" and tonumber(r.min) or 0
				local hi = type(r) == "table" and tonumber(r.max) or 0
				if (lo > 0 and v < lo) or (hi > 0 and v > hi) then return false end
				sum = sum + v
			end
			if sum <= 0 or sum < (a.sumMin or 0) then return false end
		elseif next(a.stats) then
			local t = StatTotals(link)
			if not t then return false end
			local hits = 0
			for code, r in pairs(a.stats) do
				local v = t[code] or 0
				local lo = type(r) == "table" and tonumber(r.min) or 0
				local hi = type(r) == "table" and tonumber(r.max) or 0
				if v > 0 and v >= lo and (hi <= 0 or v <= hi) then
					hits = hits + 1
				elseif not a.any then
					return false
				end
			end
			if hits == 0 then return false end
		end
		if info.classID == 2 then
			if a.dps > 0 then
				local t = StatTotals(link)
				if not (t and (t.DPS or 0) >= a.dps) then return false end
			end
			if a.avg > 0 then
				local v = AvgDamage(link)
				if not (v and v >= a.avg) then return false end
			end
		end
		if a.set and not IsSetItem(info, link) then return false end
		return true
	end
	-- texto curto do filtro (rodapé e dica do botão)
	local function AdvSummary(a)
		local AH = NS.Leilao
		local function Money(g) return (AH and AH.Money) and AH.Money(math.floor(g * 10000 + 0.5)) or (AdvNum(g) .. "g") end
		local stats = {}
		for _, code in ipairs(AllCodes()) do
			local r = a.stats[code]
			if r then
				local s = AdvLabel(code)
				local lo = type(r) == "table" and tonumber(r.min) or 0
				local hi = type(r) == "table" and tonumber(r.max) or 0
				if lo > 0 and hi > 0 then s = s .. " " .. AdvNum(lo) .. "-" .. AdvNum(hi)
				elseif lo > 0 then s = s .. " " .. AdvNum(lo) .. "+"
				elseif hi > 0 then s = s .. " " .. string.format(L.UP_ADV_UPTO, AdvNum(hi)) end
				stats[#stats + 1] = s
			end
		end
		local out = {}
		if #stats > 0 and a.sumOn then
			out[#out + 1] = table.concat(stats, " + ") .. ((a.sumMin or 0) > 0 and (" ≥ " .. AdvNum(a.sumMin)) or "")
		elseif #stats > 0 then
			out[#out + 1] = table.concat(stats, a.any and L.UP_ADV_OR or ", ")
		end
		if a.dps > 0 then out[#out + 1] = "DPS " .. AdvNum(a.dps) .. "+" end
		if a.avg > 0 then out[#out + 1] = L.UP_ADV_AVG_S .. " " .. AdvNum(a.avg) .. "+" end
		if a.pmin > 0 and a.pmax > 0 then out[#out + 1] = Money(a.pmin) .. " - " .. Money(a.pmax)
		elseif a.pmax > 0 then out[#out + 1] = string.format(L.UP_ADV_UPTO, Money(a.pmax))
		elseif a.pmin > 0 then out[#out + 1] = Money(a.pmin) .. "+" end
		if a.set then out[#out + 1] = L.UP_ADV_SETW end
		if a.notUp then out[#out + 1] = L.UP_ADV_NOTUP_S end
		if a.allLv then out[#out + 1] = L.UP_ADV_ALLLV_S end
		if a.noRaid then out[#out + 1] = L.UP_ADV_NORAID_S end
		return table.concat(out, " · ")
	end
	local function AdvKey()
		local a = Adv()
		if not AdvOn(a) then return "-" end
		local s = {}
		for _, code in ipairs(AllCodes()) do
			local r = a.stats[code]
			if r then s[#s + 1] = code .. "=" .. tostring(type(r) == "table" and r.min or 0) .. "/" .. tostring(type(r) == "table" and r.max or 0) end
		end
		return table.concat(s, ",") .. "|" .. tostring(a.any) .. "|" .. a.dps .. "|" .. a.avg .. "|" .. a.pmin .. "|" .. a.pmax
			.. "|" .. tostring(a.set) .. "|" .. tostring(a.notUp) .. "|" .. tostring(a.allLv) .. "|" .. tostring(a.noRaid) .. "|" .. a.sort
			.. "|" .. tostring(a.sumOn) .. "|" .. tostring(a.sumMin)
	end
	AF.ADV_STATS = ADV_STATS
	AF.ADV_TOTALS = ADV_TOTALS
	AF.AllCodes = AllCodes
	AF.Adv = Adv
	AF.AdvCount = AdvCount
	AF.AdvOn = AdvOn
	AF.AdvReset = AdvReset
	AF.AdvLabel = AdvLabel
	AF.AdvNum = AdvNum
	AF.StatTotals = StatTotals
	AF.AdvValue = AdvValue
	AF.AvgDamage = AvgDamage
	AF.IsSetItem = IsSetItem
	AF.AdvMatch = AdvMatch
	AF.AdvSummary = AdvSummary
	AF.AdvKey = AdvKey
end

------------------------------------------------------------------------
-- Função (pela árvore de talentos do jogo, ou a escolhida)
------------------------------------------------------------------------
local function RoleOf(class, index, treeName, gameRole)
	if gameRole == "HEALER" then return "healer" end
	if gameRole == "TANK" then return "tank" end
	if type(treeName) == "string" then
		for _, p in ipairs(NAME_ROLES) do
			if treeName:find(p[1], 1, true) then return p[2] end
		end
	end
	local list = CLASS_ROLES[class]
	return (list and list[index or 1]) or (list and list[1]) or "str"
end
M.RoleOf = RoleOf

-- a árvore com mais pontos. O Forever usa o sistema novo (C_Traits) com as
-- três árvores clássicas como "grupos" (mesma leitura do TioUI)
local function Call(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, a = pcall(f, ...)
	if ok then return a end
end
local treeCache
local treeFail = 0 -- quando a leitura falhou (talentos ainda não carregados): tenta de novo depois de 5 s
local treeNames -- os nomes das três árvores, na ordem do jogo (para as listas por função)
local function MainTree()
	if treeCache then return treeCache.name, treeCache.idx end
	-- falhou há pouco: não lê a árvore inteira de novo a cada chamada
	if treeCache == false and GetTime() - treeFail < 5 then return nil end
	treeCache, treeFail = false, GetTime()
	local T = C_Traits
	if type(T) ~= "table" then return nil end
	local S = C_SpecializationInfo
	local cfg
	if S and S.GetCombatConfigIDForSpecGroup then
		local g = Plain(Call(S.GetActiveSpecGroup), "number") or 1
		cfg = Plain(Call(S.GetCombatConfigIDForSpecGroup, g), "number")
	end
	if not cfg and C_ClassTalents then cfg = Plain(Call(C_ClassTalents.GetActiveConfigID), "number") end
	local config = cfg and Call(T.GetConfigInfo, cfg)
	local treeID = type(config) == "table" and type(config.treeIDs) == "table" and Plain(config.treeIDs[1], "number")
	local displays = treeID and Call(T.GetGroupDisplayInfoByTreeID, treeID)
	if type(displays) ~= "table" then return nil end
	local groups, list = {}, {}
	for _, d in ipairs(displays) do
		local gid = type(d) == "table" and Plain(d.groupID, "number")
		if gid then
			local g = { name = Plain(d.displayName, "string"), order = Plain(d.orderIndex, "number") or #list, pts = 0 }
			groups[gid] = g
			list[#list + 1] = g
		end
	end
	for _, nodeID in ipairs(Call(T.GetTreeNodes, treeID) or {}) do
		local info = Call(T.GetNodeInfo, cfg, nodeID)
		if type(info) == "table" and type(info.groupIDs) == "table" then
			local rank = Plain(info.ranksPurchased, "number") or 0
			if rank <= 0 then rank = Plain(info.activeRank, "number") or 0 end
			for _, gid in ipairs(info.groupIDs) do
				local g = groups[gid]
				if g then
					g.pts = g.pts + rank
					break
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.order < b.order end)
	treeNames = {}
	for i, g in ipairs(list) do treeNames[i] = g.name end
	local best, idx
	for i, g in ipairs(list) do
		if g.pts > 0 and (not best or g.pts > best.pts) then best, idx = g, i end
	end
	if not best then return nil end
	treeCache = { name = best.name, idx = idx }
	return best.name, idx
end
M.MainTree = MainTree
function M.ResetTree() treeCache = nil end
-- a árvore foi lida? (false = o jogo ainda não deu os talentos)
function M.TreeKnown()
	local n, i = MainTree()
	return n ~= nil or i ~= nil
end

-- a função pela árvore com mais pontos (sem a escolha do botão): os quadros
-- de grupo "só curando" usam esta
function M.AutoRole()
	local _, class = UnitClass("player")
	local tname, tidx = MainTree()
	if tname or tidx then return RoleOf(class, tidx, tname, nil), tname end
	local idx, name, role
	if GetSpecialization and GetSpecializationInfo then
		local ok, i = pcall(GetSpecialization)
		if ok and type(i) == "number" then
			idx = i
			local ok2, _, n, _, _, r = pcall(GetSpecializationInfo, i)
			if ok2 then name, role = Plain(n, "string"), Plain(r, "string") end
		end
	end
	return RoleOf(class, idx, name, role), name
end

-- função usada, nome da árvore e se é automática
function M.Role()
	local _, class = UnitClass("player")
	local fixed = D().role
	if fixed ~= "auto" and WEIGHTS[fixed] then return fixed, nil, false end
	local tname, tidx = MainTree()
	if tname or tidx then return RoleOf(class, tidx, tname, nil), tname, true end
	local idx, name, role
	if GetSpecialization and GetSpecializationInfo then
		local ok, i = pcall(GetSpecialization)
		if ok and type(i) == "number" then
			idx = i
			local ok2, _, n, _, _, r = pcall(GetSpecializationInfo, i)
			if ok2 then name, role = Plain(n, "string"), Plain(r, "string") end
		end
	end
	return RoleOf(class, idx, name, role), name, true
end

------------------------------------------------------------------------
-- Candidatos (saque dos chefes + recompensas de missão)
------------------------------------------------------------------------
-- "44-54" -> 44, 54 (só um número: a faixa vai 10 acima)
local function LevelRange(s)
	s = tostring(s or "")
	local a, b = s:match("(%d+)%D+(%d+)")
	a, b = tonumber(a), tonumber(b)
	if not a then a = tonumber(s:match("(%d+)")) end
	return a, b or (a and a + 10)
end
M.LevelRange = LevelRange

-- todas as masmorras que você já pode fazer (até "nível + à frente"): as de
-- nível baixo também entram, e a conta de melhoria já descarta o item fraco
local candCache = {}
local function Candidates(class, level, ahead)
	local db = FDJ()
	if not db then return nil end
	ahead = ahead or tonumber(D().ahead) or 2
	local amode = D().armorMode or "best"
	local key = level .. ":" .. ahead .. ":" .. tostring(D().quests) .. ":" .. amode
	if candCache[key] then return candCache[key] end
	local okArmor = {}
	for _, lv in ipairs({ level, level + ahead }) do
		local maxA = BestArmor(class, lv)
		for sid = M.ArmorMin(maxA), maxA do okArmor[sid] = true end
	end
	local list, seen = {}, {}
	local function Add(id, where, quest, dname, dshow, short, boss, dlevel)
		if type(id) ~= "number" or seen[id] then return end
		seen[id] = true
		list[#list + 1] = { id = id, where = where, quest = quest, dname = dname, dshow = dshow, short = short or where,
			boss = boss, dlevel = dlevel }
	end
	for dname, d in pairs(db) do
		if type(dname) == "string" and type(d) == "table" then
			local lo = LevelRange(d.level)
			local fits = not lo or lo <= level + ahead
			if fits then
				local dshow = FDJText("dungeons", dname) or dname
				for _, boss in ipairs(type(d.bosses) == "table" and d.bosses or {}) do
					local bname = tostring(boss.name or "?")
					local bshow = FDJText("bosses", bname) or bname
					for _, it in ipairs(type(boss.loot) == "table" and boss.loot or {}) do
						local text = type(it[3]) == "string" and it[3] or ""
						local quality = tonumber(it[4]) or 2
						local word = text:match(",%s*(%a+)$")
						local armorOK = not ARMOR_WORD[word] or text:find("^Back") or okArmor[ARMOR_WORD[word]]
						if quality >= 2 and armorOK and not text:find("Recipe", 1, true) and not text:find("Quest", 1, true) then
							Add(it[1], string.format(L.UP_FROM_BOSS, dshow, bshow), nil, dname, dshow, nil, bshow, d.level)
						end
					end
				end
				if D().quests then
					for _, q in ipairs(type(d.quests) == "table" and d.quests or {}) do
						for _, it in ipairs(type(q.rewardItems) == "table" and q.rewardItems or {}) do
							if (tonumber(it[3]) or 2) >= 2 then
								local qname = FDJText("quests", q.id) or tostring(q.name or "?")
								Add(it[1], string.format(L.UP_FROM_QUEST, qname, dshow), tonumber(q.id) or true, dname, dshow,
								qname .. " · " .. dshow, qname, d.level)
							end
						end
					end
				end
			end
		end
	end
	candCache[key] = list
	return list
end
local badgeDirty = true
local function ResetCandidates()
	wipe(candCache)
	badgeDirty = true
end
M.ResetCandidates = ResetCandidates

local function CanUse(class, info, level, role, anyArmor)
	local cid, sid, loc = info.classID, info.subID, info.loc
	if cid == 2 then
		local w = WEAPONS[class]
		if not (w and w[sid]) then return false end
		if loc == "INVTYPE_WEAPONOFFHAND" then return M.CanDualWield(class, role) end
		return true
	end
	if cid == 4 then
		if loc == "INVTYPE_CLOAK" or sid == 0 then return true end -- capa, pescoço, anel, berloque, segurar
		if sid == 6 then return SHIELD[class] and true or false end
		if sid >= 1 and sid <= 4 then
			local maxA = BestArmor(class, math.max(level, info.minLv or 0))
			if anyArmor then return sid <= maxA end
			return sid >= M.ArmorMin(maxA) and sid <= maxA
		end
	end
	return false
end
M.CanUse = CanUse

-- peças à venda no leilão (da varredura) que você pode usar
local ahCache = {}
local function AHCandidates(class, level, ahead)
	local AH = NS.Leilao
	local g = AH and AH.GearStore and AH.GearStore()
	if not (g and type(g.items) == "table") then return {} end
	local key = tostring(g.t) .. ":" .. class .. ":" .. level .. ":" .. ahead .. ":" .. tostring(D().armorMode or "best")
	if ahCache.key == key then return ahCache.list end
	local list = {}
	local inst = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	for k, v in pairs(g.items) do
		local pr, lv = tostring(v):match("^(%d+):(%d*)")
		pr, lv = tonumber(pr), tonumber(lv) or 0
		local id = tonumber(tostring(k):match("^item:(%d+)"))
		if id and pr and lv <= level + ahead and lv >= level - 12 and inst then
			local ok, _, _, _, loc, _, cid, sid = pcall(inst, id)
			if ok and LOC_SLOTS[loc] and CanUse(class, { classID = cid, subID = sid, loc = loc, minLv = lv }, level) then
				list[#list + 1] = { id = id, key = k, link = "|cffffffff|H" .. k .. "|h[" .. id .. "]|h|r", price = pr, src = "ah" }
			end
		end
	end
	ahCache.key, ahCache.list = key, list
	return list
end
M.AHCandidates = AHCandidates
function M.AHChanged()
	ahCache = {}
	if M.Dirty then M.Dirty() end
end

-- peças na bolsa que você já pode usar: { [parte] = { {score, link}, ... } }
local function BagGear(class, level, weights)
	local out = {}
	local CC = C_Container
	local nslots = (CC and CC.GetContainerNumSlots) or rawget(_G, "GetContainerNumSlots")
	local getLink = (CC and CC.GetContainerItemLink) or rawget(_G, "GetContainerItemLink")
	if not (nslots and getLink) then return out end
	for bag = 0, 4 do
		local okN, n = pcall(nslots, bag)
		for slot = 1, (okN and Plain(n, "number")) or 0 do
			local okL, link = pcall(getLink, bag, slot)
			link = okL and Plain(link, "string") or nil
			local info = link and ItemInfo(link)
			local part = info and LOC_SLOTS[info.loc]
			if part and info.minLv <= level and CanUse(class, info, level) then
				local sc = Score(link, weights)
				if sc > 0 then
					out[part] = out[part] or {}
					table.insert(out[part], { sc, info.link, info.loc })
				end
			end
		end
	end
	return out
end

local function EquippedLink(slot)
	local ok, l = pcall(GetInventoryItemLink, "player", slot)
	return ok and Plain(l, "string") or nil
end
local function EquippedID(slot)
	local l = EquippedLink(slot)
	return l and tonumber(l:match("item:(%d+)")) or nil
end

-- Peça ligada a você que já não serve (o Patrimônio sugere Vender):
-- "cant" = sua classe não usa; "worse" = pior do que a que você veste em
-- TODAS as funções da sua classe (xamã: dano, corpo a corpo e cura).
-- Sem atributos conhecidos (berloque de "Usar:", peça com variante) não julga.
do
	local cache, sig = {}, nil
	local function WornSig()
		local t = { UnitLevel("player") or 0 }
		for _, s in ipairs(EQ_SLOTS) do t[#t + 1] = EquippedID(s) or 0 end
		return table.concat(t, ",")
	end
	local function Judge(info)
		local _, class = UnitClass("player")
		local level = UnitLevel("player") or 1
		if not class or (info.minLv or 0) > level then return false end
		if not CanUse(class, info, level, nil, true) then return "cant" end
		local roles, seen = {}, {}
		for _, r in ipairs(CLASS_ROLES[class] or { "str" }) do
			if not seen[r] then seen[r] = true; roles[#roles + 1] = r end
		end
		local slot = LOC_SLOTS[info.loc]
		for _, role in ipairs(roles) do
			local w = WeightsFor(class, role)
			local sc = Score(info.link, w)
			if sc <= 0 then return false end
			local worn
			if slot == 11 or slot == 13 then
				worn = math.min(Score(EquippedLink(slot), w), Score(EquippedLink(slot + 1), w))
			elseif info.loc == "INVTYPE_2HWEAPON" then
				worn = Score(EquippedLink(16), w) + Score(EquippedLink(17), w)
			else
				worn = Score(EquippedLink(slot), w)
			end
			if sc > worn then return false end
		end
		return "worse"
	end
	function M.SpareGear(itemID)
		if type(itemID) ~= "number" then return false end
		local info = ItemInfo(itemID)
		if not (info and info.link and LOC_SLOTS[info.loc]) then return false end
		-- (relíquias, totens, ídolos: não julga)
		if not (info.classID == 2 or (info.classID == 4 and (info.subID or 0) <= 6)) then return false end
		local s = WornSig()
		if s ~= sig then wipe(cache); sig = s end
		local c = cache[itemID]
		if c == nil then
			c = Judge(info)
			cache[itemID] = c
		end
		return c
	end
end

-- o cálculo: por parte do corpo, as melhores opções
-- filterOverride: "all" para as etiquetas nas peças (independe do filtro da lista)
-- a melhor combinação que cabe no dinheiro: no máximo uma peça por parte,
-- a soma dos preços não passa do que você tem, o ganho somado é o maior.
-- opts[parte] = { {cost, gain}, ... }; devolve { [parte] = índice escolhido }
local function Knapsack(opts, budget)
	local out = {}
	if not budget or budget <= 0 then return out end
	local unit = math.max(1, math.ceil(budget / 400))
	local W = math.floor(budget / unit)
	local best = {}
	for w = 0, W do best[w] = 0 end
	local steps = {}
	for _, o in ipairs(opts) do
		local nb, ch = {}, {}
		for w = 0, W do
			nb[w], ch[w] = best[w], 0
			for k, it in ipairs(o.list) do
				local c = math.ceil(it.cost / unit)
				if c <= w and best[w - c] + it.gain > nb[w] then
					nb[w], ch[w] = best[w - c] + it.gain, k
				end
			end
		end
		steps[#steps + 1] = { slot = o.slot, ch = ch, list = o.list }
		best = nb
	end
	local w = W
	for i = #steps, 1, -1 do
		local st = steps[i]
		local k = st.ch[w]
		if k > 0 then
			out[st.slot] = k
			w = w - math.ceil(st.list[k].cost / unit)
		end
	end
	return out
end
M.Knapsack = Knapsack

-- A régua: quanto vale o que você já tem em cada parte (vestido e na bolsa).
-- Devolve eq, total (pontos do personagem), Base(parte, lugar) e twoHand.
local function Ruler(class, level, weights)
	local eq = {}
	for _, s in ipairs(EQ_SLOTS) do eq[s] = Score(EquippedLink(s), weights) end
	local mh = EquippedID(16)
	local mhInfo = mh and ItemInfo(mh)
	local twoHand = mhInfo and mhInfo.loc == "INVTYPE_2HWEAPON"
	-- modos de uma mão: cada mão compara só com o que você tem daquele tipo
	local ohSet = OH_LOCS[WeaponMode(class)]
	local oh = ohSet and EquippedID(17)
	local ohInfo = oh and ItemInfo(oh)
	local ohMatch = ohInfo and ohSet and ohSet[ohInfo.loc] or false
	local wx = ohSet and {
		split = twoHand and true or false,                         -- a arma de duas mãos sai
		ohLost = (not ohMatch) and (eq[17] or 0) > 0 or false,     -- a peça de outro tipo sai
	} or nil
	-- o que já é seu: vestido e na bolsa (peça na bolsa melhor que a vestida sobe a régua)
	local bag = BagGear(class, level, weights)
	local function BagBest(slot, no2H, only)
		local best
		for _, b in ipairs(bag[slot] or {}) do
			if not (no2H and b[3] == "INVTYPE_2HWEAPON") and not (only and not only[b[3]])
				and (not best or b[1] > best[1]) then best = b end
		end
		return best
	end
	local function Base(slot, loc)
		if slot >= 11 and slot <= 14 then
			-- anéis e berloques: o 1º compara com o mais fraco dos 2 melhores que você tem;
			-- o 2º (12 / 14) com o mais forte (trocar os dois)
			local a = (slot == 12 or slot == 14) and slot - 1 or slot
			local b = a + 1
			local weak = (eq[a] <= eq[b]) and a or b
			local all = { { eq[a] }, { eq[b] } }
			for _, x in ipairs(bag[a] or {}) do all[#all + 1] = x end
			table.sort(all, function(x, y) return x[1] > y[1] end)
			if slot == a then return all[2][1], weak, all[2][2] or all[1][2] end
			return all[1][1], weak == a and b or a, all[1][2]
		end
		local own = eq[slot]
		if slot == 16 and loc == "INVTYPE_2HWEAPON" then own = eq[16] + eq[17]
		elseif ohSet and slot == 16 then own = twoHand and 0 or eq[16]
		elseif ohSet and slot == 17 then own = ohMatch and eq[17] or 0 end
		local bb = BagBest(slot, ohSet and slot == 16, (ohSet and slot == 17) and ohSet or nil)
		if bb and bb[1] > own then return bb[1], slot, bb[2] end
		return own, slot
	end
	-- a % é quanto o PERSONAGEM melhora (soma dos pontos de tudo que usa)
	local total = 0
	for _, s in ipairs(EQ_SLOTS) do total = total + eq[s] end
	return eq, total, Base, (twoHand and not ohSet) and true or false, wx
end

-- useAdv: aplica o Filtro avançado (só a lista da tela; etiquetas, dicas e trocas ficam sem ele)
function M.Compute(filterOverride, useAdv)
	local _, class = UnitClass("player")
	local level = UnitLevel("player") or 1
	local role, treeName, auto = M.Role()
	local weights, wkey = WeightsFor(class, role)
	local res = { role = role, tree = treeName, auto = auto, level = level, bySlot = {}, none = {} }
	local filter = filterOverride or D().filter or "all"
	local adv = useAdv and AF.Adv() or nil
	if adv and not AF.AdvOn(adv) then adv = nil end
	res.adv = adv ~= nil
	-- quantos níveis acima do seu entram (Filtro › "qualquer nível": todos, para planejar)
	local ahead = tonumber(D().ahead) or 2
	if adv and adv.allLv then ahead = 99 end
	local list = Candidates(class, level, ahead)
	if not list then
		if filter ~= "ah" then res.noFDJ = true return res end
		list = {}
	end
	-- Tudo: também o que só existe no leilão (drop do mundo, profissão), da
	-- última varredura; peça de masmorra continua a de masmorra (com chefe e lugar)
	if filter == "all" then
		local extra = AHCandidates(class, level, ahead)
		if #extra > 0 then
			local ids, merged = {}, {}
			for _, c in ipairs(list) do
				ids[c.id] = true
				merged[#merged + 1] = c
			end
			for _, c in ipairs(extra) do
				if not ids[c.id] then merged[#merged + 1] = c end
			end
			list = merged
			res.withAH = true
		end
	end
	-- filtro Leilão: também as peças vistas na varredura (todas, não só de masmorra)
	if filter == "ah" then
		local AH = NS.Leilao
		res.ahGear, res.ahTime = 0, nil
		if AH and AH.GearInfo then res.ahGear, res.ahTime = AH.GearInfo() end
		local extra = AHCandidates(class, level, ahead)
		if #extra > 0 then
			local ids, merged = {}, {}
			for _, c in ipairs(extra) do ids[c.id] = true end
			for _, c in ipairs(list) do if not ids[c.id] then merged[#merged + 1] = c end end
			for _, c in ipairs(extra) do merged[#merged + 1] = c end
			list = merged
		end
	end
	res.total = #list
	local eqR, total, Base, twoHand, wx = Ruler(class, level, weights)
	res.charScore = total
	local minPts = total * (tonumber(D().minTotal) or 0) / 1000
	local held = {}
	for _, s in ipairs({ 11, 12, 13, 14, 16, 17 }) do
		local id = EquippedID(s)
		if id then held[id] = true end
	end
	local price = NS.Leilao and NS.Leilao.Price
	res.filter = filter
	-- filtro Leilão: preço máximo e "pelo preço" (melhora por ouro gasto)
	local isAH = filter == "ah"
	local byValue = isAH and not D().rich
	-- "Gastar até": o valor digitado (em branco = todo o seu ouro); mais do
	-- que você tem também vale (para planejar: "se eu juntar 200...")
	local budget
	if isAH and D().budget and not D().rich then
		local money = tonumber(GetMoney and GetMoney()) or 0
		local spend = (tonumber(D().spend) or 0) * 10000
		budget = spend > 0 and spend or money
		res.money = money
	end
	res.budget = budget
	-- peça mais cara que o limite total não entra (vira "a partir de")
	local limit = budget
	-- um custo fixo pequeno (cresce com o nível) para a peça de 1 cobre que
	-- quase não melhora não ganhar sempre
	local floorC = math.max(2000, level * level * 15)
	local dw = M.CanDualWield(class, role)
	local wm = WeaponMode(class, role)
	local ohSet = OH_LOCS[wm]
	res.over = {}
	for _, c in ipairs(list) do
		local info = ItemInfo(c.link or c.id)
		local pr = c.price or (info and price and (price(c.id)) or nil)
		-- dá para comprar no leilão: alguém já anunciou (temos preço) ou é "vinculado ao equipar"
		local buy = c.src == "ah" or (info and (pr ~= nil or info.bind == 2)) or false
		local src = c.src or (c.quest and "quest" or "boss")
		local pass = filter == "all" or filter == src or (isAH and buy)
		if info and pass and info.minLv <= level + ahead and not held[c.id] then
			local baseSlot = LOC_SLOTS[info.loc]
			local wOK = true
			if wm == "2h" and (baseSlot == 16 or baseSlot == 17) and info.loc ~= "INVTYPE_2HWEAPON" then wOK = false end
			if ohSet then
				if info.loc == "INVTYPE_2HWEAPON" then wOK = false
				elseif baseSlot == 17 and not ohSet[info.loc] then wOK = false end
			end
			local link = c.link or info.link
			local okUse = baseSlot and wOK and CanUse(class, info, level, role)
			-- "Sem raides": o que cai em raide (e as missões de raide) fica de fora
			if okUse and adv and adv.noRaid and M.IsRaid(c.dname) then okUse = false end
			if okUse and adv then
				-- preço por peça: só para o que se compra (no leilão sem preço conhecido, sai)
				if (adv.pmin > 0 or adv.pmax > 0) and (isAH or src == "ah") then
					local g = pr and pr / 10000
					okUse = g ~= nil and g >= adv.pmin and (adv.pmax <= 0 or g <= adv.pmax)
				end
				okUse = okUse and AF.AdvMatch(adv, link, info)
				if okUse then res.advHits = (res.advHits or 0) + 1 end
			end
			local upAny = false
			if okUse then
				local sc
				local bothHands = info.loc == "INVTYPE_WEAPON" and dw and not twoHand and (wm == "auto" or wm == "1h_dw")
				local trySlots = bothHands and { 16, 17 } or (baseSlot == 11 or baseSlot == 13) and { baseSlot, baseSlot + 1 } or { baseSlot }
				for _, slot in ipairs(trySlots) do
					if not (slot == 17 and twoHand) then
						sc = sc or Score(c.link or info.link, weights)
						local base, vs, bagLink = Base(slot, info.loc)
						local up = sc > 0 and sc > base and sc - base >= minPts
						if up and adv and not upAny and ClassAllowed(link, info.id) then
							upAny = true
							res.advUps = (res.advUps or 0) + 1
						end
						if (up or (adv and adv.notUp)) and ClassAllowed(link, info.id) then
							if limit and pr and pr > limit then
								-- acima do limite: guarda só o mais barato ("a partir de")
								if not res.over[slot] or pr < res.over[slot] then res.over[slot] = pr end
							else
								local s = res.bySlot[slot]
								if not s then
									s = { list = {}, seen = {} }
									res.bySlot[slot] = s
								end
								-- o mesmo item em dois anúncios (no Forever o link traz bônus e aparência: o mesmo
								-- item vem em variantes, às vezes com ícone diferente): com o mesmo nome e quase os
								-- mesmos pontos (até 2%), fica só o mais barato. "do Tigre", "da Águia"... têm outro
								-- nome e ficam separados; variante bem mais forte também fica.
								local dk = tostring(info.id) .. ":" .. tostring(info.name)
								local seen = s.seen[dk]
								local di, old
								for _, i in ipairs(seen or {}) do
									local o = s.list[i]
									if math.abs(sc - o.score) <= 0.02 * math.max(sc, o.score) then di, old = i, o break end
								end
								if old and not (pr and (not old.price or pr < old.price or (pr == old.price and sc > old.score))) then
									-- (já tem um igual mais barato ou do mesmo preço)
								else
								s.list[di or (#s.list + 1)] = {
									info = info, where = c.where or L.UP_FROM_AH, short = c.short or L.UP_FROM_AH,
									quest = c.quest, dname = c.dname, dshow = c.dshow,
									boss = c.boss, dlevel = c.dlevel, slot = slot, ahKey = c.key,
									src = src, buy = buy, vsBag = bagLink,
									score = sc, base = base, vs = vs, empty = EquippedLink(vs) == nil and not bagLink,
									gain = total > 0 and ((sc - base) / total * 100) or nil,
									price = pr,
									value = pr and ((sc - base) / ((pr + floorC) / 10000)) or 0,
									fval = adv and adv.sort == "stat" and AF.AdvValue(adv, link) or nil,
								}
								if not di then
									seen = seen or {}
									seen[#seen + 1] = #s.list
									s.seen[dk] = seen
								end
								end
							end
						end
					end
				end
			end
		end
	end
	res.sumPrice, res.sumN, res.overList = 0, 0, {}
	for _, slot in ipairs(SLOT_ORDER) do
		local s = res.bySlot[slot]
		if s then
			-- a recomendada (leilão, sem "Gastar até"): pelo preço = a que mais melhora pelo ouro;
			-- maior melhoria = a que mais melhora. Só as que têm preço e melhoram de verdade.
			local rec
			if isAH and not budget then
				for _, it in ipairs(s.list) do
					if it.price and it.score > it.base then
						local better = not rec
						if rec then
							local an, bn = it.info.minLv <= level, rec.info.minLv <= level
							if an ~= bn then better = an
							elseif byValue and it.value ~= rec.value then better = it.value > rec.value
							elseif it.score ~= rec.score then better = it.score > rec.score
							else better = it.price < rec.price end
						end
						if better then rec = it end
					end
				end
				if rec then rec.kind = byValue and "value" or "top" end
			end
			-- ordem escolhida no Filtro avançado (preço / soma dos atributos); depois a pontuação
			local sortBy = adv and adv.sort or "gain"
			local function Order(useValue)
				return function(a, b)
					-- só o critério escolhido (o de nível acima tem a etiqueta NÍV.)
					if sortBy == "price" then
						local ap, bp = a.price or math.huge, b.price or math.huge
						if ap ~= bp then return ap < bp end
					elseif sortBy == "stat" then
						local av, bv = a.fval or 0, b.fval or 0
						if av ~= bv then return av > bv end
					elseif useValue and a.value ~= b.value then
						return a.value > b.value
					end
					if a.score ~= b.score then return a.score > b.score end
					if (a.price or 0) ~= (b.price or 0) then return (a.price or 0) < (b.price or 0) end
					return tostring(a.ahKey or a.info.id) < tostring(b.ahKey or b.info.id)
				end
			end
			table.sort(s.list, Order(byValue))
			-- a mesma peça anunciada mais de uma vez (o link do leilão traz
			-- detalhes que não mudam nada): fica só a primeira, a mais barata
			local seen, uniq = {}, {}
			for _, it in ipairs(s.list) do
				local k = tostring(it.info.id) .. ":" .. string.format("%.3f", it.score)
				if not seen[k] then
					seen[k] = true
					uniq[#uniq + 1] = it
				end
			end
			s.list = uniq
			-- com o Filtro avançado ligado (é uma busca), até 10 opções por parte
			local per = tonumber(D().perSlot) or 3
			if adv then per = math.max(per, 10) end
			for i = #s.list, per + 1, -1 do s.list[i] = nil end
			if rec then
				local kept = false
				for _, it in ipairs(s.list) do if it == rec then kept = true break end end
				if not kept then s.list[#s.list] = rec end
			end
			-- na tela: a que mais melhora em cima (ou a ordem do filtro)
			table.sort(s.list, Order(false))
			local top
			for i, it in ipairs(s.list) do
				if it == rec then
					s.def, it.best = i, true
					res.sumPrice, res.sumN = res.sumPrice + it.price, res.sumN + 1
				end
				if it.score > it.base and (not top or it.score > s.list[top].score) then top = i end
			end
			-- a que entra na conta: no leilão a recomendada (sem nenhuma com preço, nenhuma);
			-- fora dele a que mais melhora ("Gastar até" escolhe mais abaixo)
			if not budget then
				if isAH then
					if not rec then s.off = true end
				elseif top then
					s.def = top
				else
					s.off = true
				end
			end
			s.using = EquippedLink(s.list[1].vs)
		elseif res.over[slot] then
			local AH = NS.Leilao
			local money = AH and AH.Money and AH.Money(res.over[slot]) or tostring(res.over[slot])
			res.overList[#res.overList + 1] = string.format(L.UP_FROM_PRICE, SlotName(slot), money)
		elseif not (slot == 17 and wm == "2h") and slot ~= 12 and slot ~= 14 then
			res.none[#res.none + 1] = SlotName(slot)
		end
	end
	if budget then
		local opts = {}
		for _, slot in ipairs(SLOT_ORDER) do
			local s = res.bySlot[slot]
			if s then
				local o = { slot = slot, list = {} }
				for _, it in ipairs(s.list) do
					-- sem preço conhecido não entra na conta
					o.list[#o.list + 1] = { cost = it.price or math.huge, gain = it.price and (it.score - it.base) or -1 }
				end
				opts[#opts + 1] = o
			end
		end
		local chosen = Knapsack(opts, budget)
		for _, slot in ipairs(SLOT_ORDER) do
			local s = res.bySlot[slot]
			if s then
				local k = chosen[slot]
				-- as que não entram na conta ficam apagadas na tela
				for i, o in ipairs(s.list) do o.dim = i ~= k end
				if k then
					local it = s.list[k]
					s.def, it.best, it.fit, it.kind = k, true, true, "fit"
					res.sumPrice, res.sumN = res.sumPrice + it.price, res.sumN + 1
				else
					s.off = true -- não coube: fica fora da conta dos atributos
				end
			end
		end
	end
	-- anel / berloque "Único": o mesmo não entra nas duas vagas (o 2º passa para a próxima opção)
	for _, a in ipairs({ 11, 13 }) do
		local s1, s2 = res.bySlot[a], res.bySlot[a + 1]
		local it1 = s1 and not s1.off and s1.list[s1.def or 1]
		local it2 = s2 and not s2.off and s2.list[s2.def or 1]
		if it1 and it2 and it1.info.id == it2.info.id and M.IsUnique(it2.info.link, it2.info.id) then
			local nxt
			for i, o in ipairs(s2.list) do
				if o.info.id ~= it1.info.id and o.score > o.base and (not (isAH and not budget) or o.price) then nxt = i break end
			end
			if (isAH or budget) and it2.best and it2.price then res.sumPrice, res.sumN = res.sumPrice - it2.price, res.sumN - 1 end
			it2.best, it2.fit = nil, nil
			if budget then it2.dim = true end
			if nxt then
				local o = s2.list[nxt]
				s2.def, o.best = nxt, true
				if budget then o.dim, o.fit, o.kind = false, true, "fit" end
				if (isAH or budget) and o.price then res.sumPrice, res.sumN = res.sumPrice + o.price, res.sumN + 1 end
			else
				s2.off = true
			end
		end
	end
	-- peças fixadas (cadeado): entram na conta da parte delas, em qualquer papel
	local locks = M.LockStore()
	for slot, lk in pairs(locks) do
		-- já vestiu: é sua, o cadeado sai sozinho
		local other = ({ [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17 })[slot]
		local worn = EquippedID(slot) == lk.id or (other and EquippedID(other) == lk.id)
		if worn then
			locks[slot] = nil
		else
			local info = ItemInfo(lk.link) or ItemInfo(lk.id)
			if info then
				local s = res.bySlot[slot]
				if not s then
					s = { list = {}, seen = {} }
					res.bySlot[slot] = s
					for i = #res.none, 1, -1 do if res.none[i] == SlotName(slot) then table.remove(res.none, i) end end
				end
				local prior = not s.off and s.list[s.def or 1] or nil
				local it
				for i, o in ipairs(s.list) do
					if o.info.id == lk.id and (o.ahKey or false) == (lk.key or false) then
						it = table.remove(s.list, i)
						break
					end
				end
				if not it then
					-- (de outro papel: não está nesta lista; faz a conta dela com os pesos de agora)
					local sc = Score(lk.link, weights)
					local base, vs, bagLink = Base(slot, info.loc)
					local AH = NS.Leilao
					local pr = (lk.key and AH and AH.GearPrice and AH.GearPrice(lk.key)) or (price and (price(lk.id))) or nil
					it = {
						info = info, where = lk.where or L.UP_FROM_AH, short = lk.short or lk.where or L.UP_FROM_AH,
						quest = lk.quest, dname = lk.dname, dshow = lk.dshow, boss = lk.boss, dlevel = lk.dlevel,
						slot = slot, ahKey = lk.key, src = lk.src or "ah", buy = lk.src == "ah" or pr ~= nil, vsBag = bagLink,
						score = sc, base = base, vs = vs, empty = EquippedLink(vs) == nil and not bagLink,
						gain = total > 0 and ((sc - base) / total * 100) or nil, price = pr, value = 0,
					}
				end
				it.locked, it.dim = true, false
				table.insert(s.list, 1, it)
				-- o custo do resumo: sai o da escolhida de antes, entra o da fixada
				if isAH or budget then
					if prior and prior ~= it and prior.best and prior.price then
						res.sumPrice, res.sumN = res.sumPrice - prior.price, res.sumN - 1
					end
					if it.price and not (prior == it and it.best) then
						res.sumPrice, res.sumN = res.sumPrice + it.price, res.sumN + 1
					end
				end
				if budget then for _, o in ipairs(s.list) do o.dim = o ~= it end end
				s.def, s.off = 1, nil
				s.using = s.using or EquippedLink(it.vs)
				-- arma de duas mãos fixada: a mão secundária sai da conta
				if slot == 16 and info.loc == "INVTYPE_2HWEAPON" and res.bySlot[17] then res.bySlot[17].off = true end
			end
		end
	end
	-- modos de uma mão com arma de duas mãos vestida: cada mão sozinha compara com 0, mas a troca
	-- de verdade é "esta + a melhor da outra mão" no lugar da duas mãos (it.pair: essa conta em %)
	res.wx, res.eq16, res.eq17 = wx, eqR[16] or 0, eqR[17] or 0
	if wx and wx.split and total > 0 then
		local function Best(sl)
			local b = Base(sl) or 0
			local s = res.bySlot[sl]
			for _, it in ipairs(s and s.list or {}) do
				if it.score > b then b = it.score end
			end
			return b
		end
		local mates = { [16] = Best(17), [17] = Best(16) }
		for sl, mate in pairs(mates) do
			local s = res.bySlot[sl]
			for _, it in ipairs(s and s.list or {}) do
				if it.info.loc ~= "INVTYPE_2HWEAPON" then
					it.two, it.mate = res.eq16, mate
					it.pair = (it.score + mate - res.eq16) / total * 100
				end
			end
		end
	end
	-- mão secundária de outro tipo vestida (ex.: escudo no modo de duas armas): a peça nova
	-- compara com 0, mas o seu escudo sai (it.lost: os pontos dele)
	if wx and wx.ohLost and total > 0 then
		local s = res.bySlot[17]
		for _, it in ipairs(s and s.list or {}) do
			it.lost = res.eq17
			it.pair = (it.score - res.eq17) / total * 100
		end
	end
	-- resumo: pegando a melhor de cada parte, quanto o personagem melhora e
	-- quais atributos sobem mais
	local sum, diff = 0, {}
	local function AddStats(link, sign, slot)
		local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
		if not (link and fn) then return end
		local ok, st = pcall(fn, link)
		if not ok or type(st) ~= "table" then return end
		st = M.FixStats(st)
		for k, v in pairs(st) do
			local n = Plain(v, "number")
			local code = type(k) == "string" and StatCode(k)
			-- (DPS: só o da arma principal; somar a da outra mão ou a de longe não é DPS de nada)
			if code == "DPS" and slot ~= 16 then code = nil end
			-- todos os atributos que mudam (não só os que pesam no seu papel: um tank
			-- que filtra por Intelecto quer ver o Intelecto subir)
			if n and code and L["UP_ST_" .. code] ~= "UP_ST_" .. code then
				local e = diff[code] or { n = 0, key = k }
				e.n = e.n + sign * n
				diff[code] = e
			end
		end
	end
	local pick16 = res.bySlot[16] and not res.bySlot[16].off and res.bySlot[16].list[res.bySlot[16].def or 1]
	local pick2H = pick16 and pick16.info and pick16.info.loc == "INVTYPE_2HWEAPON"
	for _, slot in ipairs(SLOT_ORDER) do
		local s = res.bySlot[slot]
		local it = s and not s.off and s.list[s.def or 1]
		if it and not (slot == 17 and pick2H) then
			sum = sum + (it.gain or 0)
			AddStats(it.info.link, 1, slot)
			AddStats(EquippedLink(it.vs), -1, it.vs)
			if slot == 16 and pick2H then AddStats(EquippedLink(17), -1, 17) end
		end
	end
	-- modos de uma mão: a troca tira a arma de duas mãos (uma vez) e a peça de outro tipo da mão secundária
	if wx and total > 0 then
		local s16, s17 = res.bySlot[16], res.bySlot[17]
		local p16, p17 = s16 and not s16.off, s17 and not s17.off
		-- (só o escudo novo: a duas mãos sai do mesmo jeito)
		if not pick2H then
			if wx.split and p17 and not p16 then AddStats(EquippedLink(16), -1, 16) end
			if wx.split and (p16 or p17) then sum = sum - (eqR[16] or 0) / total * 100 end
		end
		if wx.ohLost and p17 then sum = sum - (eqR[17] or 0) / total * 100 end
	end
	res.sumGain = sum > 0 and sum or nil
	-- "Cura" como no tooltip: o dano mágico também cura (ver M.FixStats)
	if diff.HEAL and diff.SP then diff.HEAL.n = diff.HEAL.n + diff.SP.n end
	local top = {}
	local want = adv and adv.stats or {}
	for code, e in pairs(diff) do
		if math.abs(e.n) >= 1 then top[#top + 1] = { code = code, n = e.n, key = e.key, w = e.n * (weights[code] or 0), f = want[code] ~= nil } end
	end
	-- os do Filtro avançado primeiro; depois o que mais pesa; depois o que mais sobe
	table.sort(top, function(a, b)
		if a.f ~= b.f then return a.f end
		if a.w ~= b.w then return a.w > b.w end
		if a.n ~= b.n then return a.n > b.n end
		return a.code < b.code
	end)
	local parts = {}
	for _, t in ipairs(top) do
		if #parts >= 4 then break end
		if t.w > 0 then parts[#parts + 1] = string.format("+%d %s", math.floor(t.n + 0.5), L["UP_ST_" .. t.code]) end
	end
	res.sumStats = #parts > 0 and table.concat(parts, ", ") or nil
	res.loading = pendingCount
	return res
end

-- "+4,7%" (abaixo de 10% com uma casa); sem nada equipado: "novo"
local function GainText(it)
	if not it.gain then
		-- (Filtro avançado com "mostrar também o que não melhora")
		if it.score and it.base and it.score <= it.base then return "—" end
		return it.empty and L.UP_NEW or L.UP_BETTER
	end
	local g = it.gain
	local a = math.abs(g)
	if g <= 0 and a < 0.05 then return "=" end
	local s
	if a < 9.95 then
		s = string.format("%.1f", a)
		if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	else
		s = string.format("%d", math.floor(a + 0.5))
	end
	return (g < 0 and "-" or "+") .. s .. "%"
end
M.GainText = GainText

------------------------------------------------------------------------
-- Levar até: entrada da masmorra ou quem dá a missão (posições do Questie)
------------------------------------------------------------------------
local function Mod(name)
	local ld = rawget(_G, "QuestieLoader")
	if not (type(ld) == "table" and ld.ImportModule) then return nil end
	local ok, m = pcall(ld.ImportModule, ld, name)
	return ok and type(m) == "table" and m or nil
end
local function HasQuestie() return Mod("ZoneDB") ~= nil and Mod("QuestieDB") ~= nil end
M.HasQuestie = HasQuestie

local function UiMapOf(area)
	local Z = Mod("ZoneDB")
	if not (Z and Z.GetUiMapIdByAreaId) then return nil end
	local ok, id = pcall(Z.GetUiMapIdByAreaId, Z, area)
	return ok and type(id) == "number" and id or nil
end

-- { {área, x%, y%, nome?}, ... } -> o mais perto de você (mesmo continente)
local function Nearest(raw, label)
	local T = NS.Travel
	if not (T and T.WorldOf and T.PlayerWorld) then return nil end
	local pc, px, py = T.PlayerWorld()
	local best, bd
	for _, s in ipairs(raw or {}) do
		local map = type(s) == "table" and UiMapOf(s[1])
		local x, y = tonumber(s[2]), tonumber(s[3])
		if map and x and y and x >= 0 and y >= 0 then
			local c, wx, wy = T.WorldOf(map, x / 100, y / 100)
			local d = (c and pc == c and px) and ((wx - px) ^ 2 + (wy - py) ^ 2) or 1e18
			if not bd or d < bd then
				local text = label
				if text:find("%s", 1, true) then text = string.format(text, s[4] or "?") end
				best, bd = { map = map, x = x / 100, y = y / 100, label = text }, d
			end
		end
	end
	return best
end

-- nomes do Dungeon Journal -> masmorras do Questie
local DUNGEON_ALIAS = {
	["sunken temple"] = "temple of atal'hakkar",
	["upper blackrock spire"] = "blackrock spire",
	["lower blackrock spire"] = "blackrock spire",
}
local function NormName(s) return (tostring(s):lower():gsub("^the ", "")) end
local dungeonIndex
local function DungeonEntrances(dname)
	if not dname then return nil end
	if not dungeonIndex then
		local Z = Mod("ZoneDB")
		if not (Z and Z.GetDungeons) then return nil end
		local ok, all = pcall(Z.GetDungeons, Z)
		if not ok or type(all) ~= "table" then return nil end
		dungeonIndex = {}
		for area, d in pairs(all) do
			if type(area) == "number" and type(d) == "table" and type(d[1]) == "string" and type(d[4]) == "table" and #d[4] > 0 then
				local k = NormName(d[1])
				local cur = dungeonIndex[k]
				if not cur or area < cur.id then dungeonIndex[k] = { id = area, spots = d[4] } end
			end
		end
	end
	local k = NormName(dname)
	local base = k:match("^(.-):")
	for _, kk in ipairs({ k, DUNGEON_ALIAS[k] or false, base or false, base and DUNGEON_ALIAS[base] or false }) do
		local e = kk and dungeonIndex[kk]
		if e then return e.spots end
	end
end

local function QGet(kind, id, field)
	local DB = Mod("QuestieDB")
	local fn = DB and DB["Query" .. kind .. "Single"]
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, id, field)
	return ok and v or nil
end
local function SpawnsOf(kind, id, raw)
	local sp = QGet(kind, id, "spawns")
	local nm = QGet(kind, id, "name")
	nm = type(nm) == "string" and nm or nil
	for area, list in pairs(type(sp) == "table" and sp or {}) do
		for _, c in ipairs(type(list) == "table" and list or {}) do
			if type(c) == "table" then raw[#raw + 1] = { area, c[1], c[2], nm } end
		end
	end
end
local function QuestGiverSpots(qid)
	local by = QGet("Quest", qid, "startedBy")
	if type(by) ~= "table" then return nil end
	local raw = {}
	for _, id in ipairs(type(by[1]) == "table" and by[1] or {}) do SpawnsOf("NPC", id, raw) end
	for _, id in ipairs(type(by[2]) == "table" and by[2] or {}) do SpawnsOf("Object", id, raw) end
	return #raw > 0 and raw or nil
end

-- item da lista -> para onde ir (missão que você ainda não tem: quem dá)
function M.Route(it)
	if not HasQuestie() then NS.Print(L.UP_NO_QUESTIE) return false end
	local T = NS.Travel
	if not (T and T.Go) then return false end
	local qid = type(it.quest) == "number" and it.quest or nil
	if qid then
		local onQuest = false
		if C_QuestLog and C_QuestLog.IsOnQuest then
			local ok, v = pcall(C_QuestLog.IsOnQuest, qid)
			onQuest = ok and v == true
		end
		if not onQuest then
			local dest = Nearest(QuestGiverSpots(qid), L.UP_DEST_GIVER)
			if dest then return T:Go(dest, "pickup") end
		end
	end
	local dshow = it.dshow or it.dname or "?"
	local dest = Nearest(DungeonEntrances(it.dname), string.format(L.UP_DEST_ENTRANCE, dshow))
	if not dest then
		NS.Print(string.format(L.UP_NO_SPOT, dshow))
		return false
	end
	return T:Go(dest, "dungeon")
end

-- (580: o cartão do Filtro avançado cabe dentro da janela, com duas colunas)
local ROW_H, HEAD_H, HUNT_H, PAD, PANEL_W = 40, 26, 32, 10, 580

------------------------------------------------------------------------
-- Lista para pegar (por personagem): as peças escolhidas, por masmorra.
-- Marca sozinha quando o item chega na bolsa ou quando você veste algo
-- melhor naquela parte; o clique na caixinha vale por cima disso.
------------------------------------------------------------------------
-- Uma lista por função (Força, Agilidade, Tank, Dano mágico, Cura): abre
-- na da função de agora; a de outra função só se você pedir (huntView).
local huntView -- a lista de outra função que você está vendo (some ao sair da Lista)
local function CurrentRole() return (M.Role()) end
function M.HuntRole()
	if huntView and D().view == "hunt" then return huntView end
	return CurrentRole()
end
function M.SetHuntView(role) huntView = role end

-- a lista única de antes (1.68 e antes): a função que ela mais parece, pelos
-- atributos dos itens. nil = os itens ainda não carregaram (tenta depois)
local function GuessRole(items)
	local _, class = UnitClass("player")
	local best, bestV
	for _, role in ipairs(ROLES) do
		local w = WeightsFor(class, role)
		local v = 0
		for _, e in ipairs(items) do
			local info = ItemInfo(e.link or e.id)
			if info then v = v + (Score(info.link, w) or 0) end
		end
		if not bestV or v > bestV then best, bestV = role, v end
	end
	if not bestV or bestV <= 0 then return nil end
	return best
end
M.GuessRole = GuessRole

local function HuntStore()
	local d = D()
	if type(d.hunt) ~= "table" then d.hunt = {} end
	local realm = GetRealmName and GetRealmName() or ""
	local key = tostring(UnitName("player")) .. "-" .. tostring(realm)
	if type(d.hunt[key]) ~= "table" then d.hunt[key] = {} end
	local h = d.hunt[key]
	if type(h.items) ~= "table" then h.items = {} end
	if type(h.lists) ~= "table" then
		-- mudança para listas por função: a de antes vai para a função dela
		local role = #h.items == 0 and CurrentRole() or GuessRole(h.items)
		if not role then return h end -- (itens ainda carregando: segue como era)
		h.lists = { [role] = h.items }
		h.itemsRole = role
	end
	-- (quem pôs outra tabela em h.items: fica na função dela)
	if h.itemsRole and h.lists[h.itemsRole] ~= h.items then h.lists[h.itemsRole] = h.items end
	local role = M.HuntRole()
	if type(h.lists[role]) ~= "table" then h.lists[role] = {} end
	h.items, h.itemsRole = h.lists[role], role
	return h
end
M.HuntStore = HuntStore

------------------------------------------------------------------------
-- Peças fixadas (cadeado): por personagem, valem em todos os papéis. A peça
-- fixada entra na conta daquela parte no lugar da escolha automática; sai
-- clicando de novo, com "Soltar fixadas" ou sozinha quando você a veste.
------------------------------------------------------------------------
function M.LockStore()
	local d = D()
	if type(d.locks) ~= "table" then d.locks = {} end
	local realm = GetRealmName and GetRealmName() or ""
	local key = tostring(UnitName("player")) .. "-" .. tostring(realm)
	if type(d.locks[key]) ~= "table" then d.locks[key] = {} end
	return d.locks[key]
end
function M.IsLocked(it)
	local lk = it and it.slot and M.LockStore()[it.slot]
	return lk ~= nil and lk.id == it.info.id and (lk.key or false) == (it.ahKey or false)
end
function M.LockCount()
	local n = 0
	for _ in pairs(M.LockStore()) do n = n + 1 end
	return n
end
function M.LockToggle(it)
	local st = M.LockStore()
	M.pick[it.slot] = nil
	if M.IsLocked(it) then
		st[it.slot] = nil
		return false
	end
	st[it.slot] = { id = it.info.id, key = it.ahKey, link = it.info.link, src = it.src, where = it.where, short = it.short,
		quest = it.quest, dname = it.dname, dshow = it.dshow, dlevel = it.dlevel, boss = it.boss }
	return true
end
function M.UnlockAll()
	local st = M.LockStore()
	for slot in pairs(st) do
		st[slot] = nil
		M.pick[slot] = nil
	end
end
-- "Único" / "Único-Equipado" na dica: só dá para usar um (lê a dica do jogo uma vez por item)
M.uniqueCache = {}
function M.IsUnique(link, id)
	local key = id or link
	local c = key and M.uniqueCache[key]
	if c ~= nil then return c end
	c = false
	local TI = C_TooltipInfo
	local u = rawget(_G, "ITEM_UNIQUE")
	if link and TI and TI.GetHyperlink and type(u) == "string" and u ~= "" then
		local ok, data = pcall(TI.GetHyperlink, link)
		if ok and type(data) == "table" and type(data.lines) == "table" then
			for i = 1, math.min(#data.lines, 6) do
				local t = data.lines[i] and Plain(data.lines[i].leftText, "string")
				if t and t:sub(1, #u) == u then c = true break end
			end
		end
	end
	if key then M.uniqueCache[key] = c end
	return c
end
-- o desenho do cadeado: o do jogo (atlas que existir); sem nenhum, a chave
function M.LockTexture(tex)
	local CT = C_Texture
	for _, a in ipairs({ "communities-icon-lock", "AdventureMapIcon-Lock", "Garr_LockedBuilding" }) do
		local ok, info = pcall(function() return CT and CT.GetAtlasInfo and CT.GetAtlasInfo(a) end)
		if ok and info and pcall(tex.SetAtlas, tex, a) then return end
	end
	tex:SetTexture("Interface\\Icons\\INV_Misc_Key_03")
	tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end
-- as funções que têm lista (com algo), a de agora primeiro
function M.HuntRoles()
	local h = HuntStore()
	local cur = CurrentRole()
	local out = { cur }
	for _, role in ipairs(ROLES) do
		local l = h.lists and h.lists[role]
		if role ~= cur and type(l) == "table" and #l > 0 then out[#out + 1] = role end
	end
	return out
end

local function HuntEntry(it, slot)
	return {
		id = it.info.id, slot = slot or it.slot, name = it.info.name, src = it.src, quest = it.quest,
		dname = it.dname, dshow = it.dshow, dlevel = it.dlevel, boss = it.boss, where = it.where, short = it.short,
		key = it.ahKey, link = it.ahKey and it.info.link or nil, price = it.src == "ah" and it.price or nil,
	}
end

-- chave do histórico de um item da Lista
local function HistKey(e) return e.key or ("id:" .. tostring(e.id)) end
M.HistKey = HistKey
-- { [chave] = item } dos itens da Lista (a Engenhoca guarda o histórico deles)
-- (de todas as listas: o aviso do alvo e o histórico valem para qualquer função)
local watch = { sig = nil, set = {} }
function M.HuntWatch()
	if not NS.db then return {} end
	-- (no mesmo quadro a resposta é a mesma: a varredura do leilão pergunta milhares de vezes)
	local now = GetTime()
	if watch.set and watch.at == now then return watch.set end
	watch.at = now
	local h = HuntStore()
	local lists = h.lists or { h.items }
	local sig = { tostring(h.items) }
	for k, l in pairs(lists) do sig[#sig + 1] = tostring(k) .. "=" .. tostring(l) .. ":" .. #l end
	table.sort(sig)
	sig = table.concat(sig, "|")
	if watch.sig ~= sig then
		watch.sig, watch.set = sig, {}
		for _, l in pairs(lists) do
			for _, e in ipairs(l) do watch.set[HistKey(e)] = e end
		end
	end
	return watch.set
end
-- preço visto agora de um item da Lista: chegou no alvo? avisa (uma vez por preço)
function M.OnWatchedPrice(key, price)
	local e = M.HuntWatch()[key]
	if not (e and e.target and e.target > 0 and price <= e.target) then return end
	if e.alertP == price or e.manual == true then return end
	local okC, n = pcall(GetItemCount, e.id, true)
	if okC and type(n) == "number" and n > 0 then return end
	e.alertP = price
	local AH = NS.Leilao
	local info = ItemInfo(e.link or e.id)
	NS.Print(string.format(L.UP_T_ALERT, info and info.link or e.name or "?", AH.Money(price), AH.Money(e.target)))
end
-- item novo na Lista: o preço da última varredura já entra no histórico (no dia dela)
local function SeedHist(e)
	local AH = NS.Leilao
	if not (AH and AH.HistSee) then return end
	if e.key and AH.GearPrice then
		local _, t = AH.GearInfo()
		local p = AH.GearPrice(e.key)
		if p then AH.HistSee(HistKey(e), p, t) end
	elseif AH.Market then
		local p, t = AH.Market(e.id)
		if p then AH.HistSee(HistKey(e), p, t) end
	end
end

function M.InHunt(id)
	for _, e in ipairs(HuntStore().items) do
		if e.id == id then return true end
	end
	return false
end

-- botão direito num item da lista "Itens": põe / tira
function M.HuntToggle(it)
	local h = HuntStore()
	for i, e in ipairs(h.items) do
		if e.id == it.info.id then
			table.remove(h.items, i)
			return false
		end
	end
	local e = HuntEntry(it)
	h.items[#h.items + 1] = e
	pcall(SeedHist, e)
	return true
end

local function ItemCount(id)
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	if not fn then return 0 end
	local ok, n = pcall(fn, id, true)
	return ok and Plain(n, "number") or 0
end

-- "have" (na bolsa / vestido), "better" (já usa coisa melhor ali) ou nil
local function HuntState(e, weights, eq)
	if ItemCount(e.id) > 0 then return "have" end
	for _, s in ipairs(EQ_SLOTS) do
		if EquippedID(s) == e.id then return "have" end
	end
	local info = ItemInfo(e.link or e.id)
	if not info then return nil end
	local sc = Score(info.link, weights)
	local slot, base = e.slot
	if slot == 11 then base = math.min(eq[11], eq[12])
	elseif slot == 13 then base = math.min(eq[13], eq[14])
	elseif slot == 16 and info.loc == "INVTYPE_2HWEAPON" then base = eq[16] + eq[17]
	else base = eq[slot] end
	if sc > 0 and base and base >= sc then return "better" end
	return nil
end

-- o que muda nos atributos: o item novo menos os que ele substitui
-- ({ [código] = número }; só os que o jogo diz nos itens)
local function StatDiff(newLink, oldLinks)
	local d = {}
	local function Add(link, sign)
		local st = link and StatsOf(link)
		for k, v in pairs(st or {}) do
			local code = type(k) == "string" and StatCode(k)
			local n = Plain(v, "number")
			if code and n then d[code] = (d[code] or 0) + sign * n end
		end
	end
	Add(newLink, 1)
	for _, l in ipairs(oldLinks or {}) do Add(l, -1) end
	for k, v in pairs(d) do if math.abs(v) < 0.05 then d[k] = nil end end
	return d
end
M.StatDiff = StatDiff

-- os que mais mudam primeiro (pelo peso da função; os sem peso contam pouco)
local function TopStats(d, weights, n)
	local t = {}
	for code, v in pairs(d or {}) do
		if math.abs(v) >= 0.5 or code == "DPS" then
			t[#t + 1] = { code = code, v = v, w = math.abs(v) * ((weights and weights[code]) or 0.02) }
		end
	end
	table.sort(t, function(a, b)
		if a.w ~= b.w then return a.w > b.w end
		return a.code < b.code
	end)
	if n and #t > n then for i = #t, n + 1, -1 do t[i] = nil end end
	return t
end
local function StatNum(code, v)
	local s = code == "DPS" and string.format("%.1f", math.abs(v)) or tostring(math.floor(math.abs(v) + 0.5))
	if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	return (v >= 0 and "+" or "-") .. s
end
-- "Int +8  Cura +22  Vig -3" (verde ganha, vermelho perde)
local function StatLine(d, weights, n)
	local parts = {}
	for _, s in ipairs(TopStats(d, weights, n)) do
		local col = s.v >= 0 and "|cff59f259" or "|cffff6a5a"
		parts[#parts + 1] = col .. (L["UP_SS_" .. s.code] or s.code) .. " " .. StatNum(s.code, s.v) .. "|r"
	end
	return table.concat(parts, "  ")
end
M.StatLine = StatLine

-- % e atributos que o item da lista dá contra o que você usa ali. Anel e
-- berloque: o mais fraco dos dois (o 2º da lista na mesma parte pega o
-- outro); duas mãos: as duas mãos juntas
local function Upgrade(x, weights, eq, total, taken)
	local e = x.e
	local info = ItemInfo(e.link or e.id)
	if not info then return end
	local slot = e.slot
	local olds
	if slot == 11 or slot == 12 or slot == 13 or slot == 14 then
		local a = slot <= 12 and 11 or 13
		local pair = { a, a + 1 }
		table.sort(pair, function(p, q) return (eq[p] or 0) < (eq[q] or 0) end)
		local use = (not taken[pair[1]]) and pair[1] or pair[2]
		taken[use] = true
		olds = { use }
	elseif info.loc == "INVTYPE_2HWEAPON" then
		olds = { 16, 17 }
	else
		olds = { slot }
	end
	local base, links = 0, {}
	for _, s in ipairs(olds) do
		base = base + (eq[s] or 0)
		links[#links + 1] = EquippedLink(s)
	end
	local sc = Score(info.link, weights)
	x.vs = olds[1]
	x.gain = (total > 0 and sc > base) and ((sc - base) / total * 100) or nil
	x.diff = StatDiff(info.link, links)
end

-- cada item da lista com o estado de agora
local function HuntEval()
	local h = HuntStore()
	local _, class = UnitClass("player")
	-- "já tem melhor" com os pesos da função DESTA lista
	local weights = WeightsFor(class, h.itemsRole or (M.Role()))
	local eq, total = {}, 0
	for _, s in ipairs(EQ_SLOTS) do
		eq[s] = Score(EquippedLink(s), weights)
		total = total + eq[s]
	end
	local out, taken = {}, {}
	for _, e in ipairs(h.items) do
		local state = HuntState(e, weights, eq)
		local done
		if e.manual ~= nil then done = e.manual else done = state ~= nil end
		local x = { e = e, state = state, done = done, w = weights }
		if not done then pcall(Upgrade, x, weights, eq, total, taken) end
		out[#out + 1] = x
	end
	return out
end
M.HuntEval = HuntEval

-- a Lista no formato da conta da aba Itens: uma peça por parte (as que faltam),
-- para o painel de atributos mostrar "agora › com os itens" com a mesma conta
function M.HuntRes()
	local res = { bySlot = {}, noPick = true }
	for _, x in ipairs(HuntEval()) do
		local e = x.e
		local info = not x.done and e.slot and ItemInfo(e.link or e.id)
		if info then
			local it = { info = info, slot = e.slot, vs = x.vs or e.slot, gain = x.gain, where = e.where, src = e.src }
			local s = res.bySlot[e.slot]
			if not s or (it.gain or 0) > (s.list[1].gain or 0) then res.bySlot[e.slot] = { list = { it }, def = 1 } end
		end
	end
	return res
end

-- caixinha: inverte; se ficar igual ao automático, volta a ser automático
function M.HuntCheck(x)
	local want = not x.done
	if want == (x.state ~= nil) then x.e.manual = nil else x.e.manual = want end
end

-- monta a lista com as peças escolhidas na visão Atributos (o que já estava
-- marcado à mão continua marcado)
function M.BuildHunt(res)
	local _, used = M.Project(res)
	local h = HuntStore()
	local old = {}
	for _, e in ipairs(h.items) do old[e.id] = e end
	local items = {}
	for _, u in ipairs(used) do
		if u.on then
			local e = HuntEntry(u.it, u.slot)
			if old[e.id] then
				e.manual, e.target, e.alertP = old[e.id].manual, old[e.id].target, old[e.id].alertP
			end
			items[#items + 1] = e
		end
	end
	h.items = items
	for _, e in ipairs(items) do pcall(SeedHist, e) end
	return #items
end

local SLOT_POS = {}
for i, s in ipairs(SLOT_ORDER) do SLOT_POS[s] = i end

-- Troca sugerida (só itens da Lista que vêm do leilão, ainda não pegos):
-- na mesma parte, uma peça à venda que melhora pelo menos tanto quanto e
-- custa menos; se a da lista já foi vendida, a que mais melhora sem passar
-- do preço dela. Troca que custa mais não é sugerida (é escolha sua).
local swapRes
local SWAP_SLOT = { [12] = 11, [14] = 13 }
local SWAP_H = 18
local function SwapPool()
	local AH = NS.Leilao
	if not (AH and AH.GearInfo) or (AH.GearInfo()) == 0 then return nil end
	if not swapRes then swapRes = M.Compute("ah") end
	return swapRes
end
local function FindSwap(x, res, inList, used, weights)
	local e = x.e
	if x.done or e.src ~= "ah" or not x.price then return nil end
	local AH = NS.Leilao
	-- vendida: a peça sumiu E o item não apareceu (em variante nenhuma) na última hora
	local gone = e.key ~= nil and AH.GearPrice and AH.GearPrice(e.key) == nil
		and not (AH.SeenRecently and AH.SeenRecently(e.id))
	local info = ItemInfo(e.link or e.id)
	if not info then return nil end
	local mine = Score(info.link, weights)
	local s = res.bySlot[SWAP_SLOT[e.slot] or e.slot]
	local maxLv = math.max(info.minLv or 0, res.level or 0)
	local best, bestK
	for _, it in ipairs(s and s.list or {}) do
		local k = it.ahKey or ("id:" .. tostring(it.info.id))
		if it.price and it.buy and not inList[k] and not used[k] and (it.info.minLv or 0) <= maxLv then
			local ok
			if gone then ok = it.price <= x.price else ok = it.price < x.price and it.score >= mine end
			if ok and (not best or it.score > best.score or (it.score == best.score and it.price < best.price)) then
				best, bestK = it, k
			end
		end
	end
	if not best then return gone and { gone = true } or nil end
	used[bestK] = true
	local total = res.charScore or 0
	return { it = best, gone = gone, gain = total > 0 and (best.score - mine) / total * 100 or 0, save = x.price - best.price }
end
-- "Trocar": a sugerida entra no lugar (o alvo continua)
function M.HuntSwap(x)
	local sw = x and x.swap
	if not (sw and sw.it) then return false end
	local h = HuntStore()
	for i, e in ipairs(h.items) do
		if e == x.e then
			local n = HuntEntry(sw.it, e.slot)
			n.target = e.target
			h.items[i] = n
			pcall(SeedHist, n)
			swapRes = nil
			local a, b = ItemInfo(e.link or e.id), sw.it.info
			NS.Print(string.format(L.UP_SW_DONE, a and a.link or e.name or "?", b.link or b.name or "?"))
			return true
		end
	end
	return false
end

-- linhas da visão Lista: masmorras (do nível mais baixo), Missões no fim
local function HuntLines()
	local groups, order = {}, {}
	local done, total, ahSum, ahN = 0, 0, 0, 0
	local price = NS.Leilao and NS.Leilao.Price
	-- trocas só na lista da função de agora (as contas são dela)
	local hs = HuntStore()
	local pool = (hs.itemsRole == nil or hs.itemsRole == CurrentRole()) and SwapPool() or nil
	local inList, used, weights = {}, {}, nil
	if pool then
		for _, e in ipairs(hs.items) do inList[HistKey(e)] = true end
		local _, class = UnitClass("player")
		weights = WeightsFor(class, (M.Role()))
	end
	local swapN, swapSave = 0, 0
	local all, allW = {}, nil
	for _, x in ipairs(HuntEval()) do
		if x.diff and not x.done then
			allW = x.w
			for k, v in pairs(x.diff) do all[k] = (all[k] or 0) + v end
		end
		local e = x.e
		local quest = e.src == "quest"
		local ah = e.src == "ah"
		local gk = ah and "\2ah" or quest and "\1quest" or tostring(e.dname or "?")
		local g = groups[gk]
		if not g then
			g = { quest = quest or ah, title = ah and L.UP_H_AH_GROUP or quest and L.UP_H_QUESTS or (e.dshow or e.dname or "?"),
				level = not (quest or ah) and e.dlevel or nil, dname = e.dname, dshow = e.dshow, items = {}, done = 0 }
			g.lo = ah and 1000 or quest and 999 or (LevelRange(e.dlevel or "") or 998)
			groups[gk] = g
			order[#order + 1] = g
		end
		if ah then
			local AH = NS.Leilao
			x.price = (AH and AH.GearPrice and AH.GearPrice(e.key)) or e.price
			x.swap = pool and FindSwap(x, pool, inList, used, weights) or nil
			if x.swap and x.swap.it then
				swapN = swapN + 1
				swapSave = swapSave + math.max(0, x.swap.save or 0)
			end
		else
			x.price = price and (price(e.id)) or nil
		end
		g.items[#g.items + 1] = x
		total = total + 1
		if x.done then
			done = done + 1
			g.done = g.done + 1
		elseif x.price then
			ahSum, ahN = ahSum + x.price, ahN + 1
		end
	end
	table.sort(order, function(a, b)
		if a.lo ~= b.lo then return a.lo < b.lo end
		return tostring(a.title) < tostring(b.title)
	end)
	local lines = {}
	-- (com o painel de atributos ao lado, a linha resumida ficaria repetida)
	if next(all) ~= nil and not M.splitOn then lines[1] = { hsum = { d = all, w = allW }, h = 20 } end
	for _, g in ipairs(order) do
		-- o que mais melhora primeiro; o que já pegou no fim; empate: pela parte
		table.sort(g.items, function(a, b)
			if (a.done and true or false) ~= (b.done and true or false) then return not a.done end
			local ga, gb = (not a.done and a.gain) or 0, (not b.done and b.gain) or 0
			if math.abs(ga - gb) > 0.001 then return ga > gb end
			local pa, pb = SLOT_POS[a.e.slot] or 99, SLOT_POS[b.e.slot] or 99
			if pa ~= pb then return pa < pb end
			return a.e.id < b.e.id
		end)
		lines[#lines + 1] = { hhead = g, h = HEAD_H }
		local sepDone = g.done > 0 and g.done < #g.items
		for _, x in ipairs(g.items) do
			-- divisória: o que falta pegar em cima, o que já pegou embaixo
			if sepDone and x.done then
				lines[#lines + 1] = { hdone = g.done, h = 24 }
				sepDone = false
			end
			lines[#lines + 1] = { hitem = x, h = HUNT_H }
			if x.swap then lines[#lines + 1] = { hswap = x, h = SWAP_H } end
		end
	end
	return lines, done, total, ahSum, ahN, swapN, swapSave
end
M.HuntLines = HuntLines

-- ao entrar numa masmorra: o que da lista dá para pegar ali
local function Norm(s)
	s = tostring(s or ""):lower()
	s = s:gsub("^the ", ""):gsub("^o ", ""):gsub("^a ", ""):gsub("[%s%p]", "")
	return s
end
local function SameDungeon(e, name)
	local n = Norm(name)
	if n == "" then return false end
	for _, k in ipairs({ e.dshow, e.dname, DUNGEON_ALIAS[NormName(e.dname or "")] or false }) do
		if k then
			local m = Norm(k)
			if m ~= "" and (m == n or (#m >= 5 and #n >= 5 and (n:find(m, 1, true) or m:find(n, 1, true)))) then return true end
		end
	end
	return false
end
M.SameDungeon = SameDungeon

local lastHere
function M.HuntNotice(quiet)
	local inInst, itype = false, nil
	if IsInInstance then inInst, itype = IsInInstance() end
	if not inInst then lastHere = nil return end
	local name = GetInstanceInfo and (GetInstanceInfo())
	if type(name) ~= "string" or name == lastHere then return end
	lastHere = name
	if quiet or D().huntNotice == false or (itype ~= "party" and itype ~= "raid") then return end
	local parts = {}
	for _, x in ipairs(HuntEval()) do
		local e = x.e
		if not x.done and SameDungeon(e, name) then
			local info = ItemInfo(e.link or e.id)
			local link = info and info.link or e.name or ("item " .. e.id)
			local who = e.boss and (e.src == "quest" and string.format(L.UP_H_QUEST_SHORT, e.boss) or e.boss)
			parts[#parts + 1] = who and (link .. " (" .. who .. ")") or link
		end
	end
	if #parts > 0 then NS.Print(string.format(L.UP_H_HERE, table.concat(parts, ", "))) end
	return #parts
end

------------------------------------------------------------------------
-- A lista, colada à direita da janela do personagem
------------------------------------------------------------------------
local panel, tab
local BODY_TOP, BODY_BOTTOM, MIN_H = 106, 46, 200
local offset, dirty, huntDirty = 0, true, false
local ROLE_CYCLE = { "auto", "str", "agi", "tank", "caster", "healer" }
-- classes que podem tanquear mesmo sem uma árvore de Proteção
local CAN_TANK = { WARRIOR = true, PALADIN = true, DRUID = true, SHAMAN = true }
-- o que o botão de cima oferece: Auto, as especializações da sua classe
-- (duas com a mesma função contam uma vez) e Tank, se a classe tanqueia.
-- Sem as árvores do jogo: as funções de sempre.
function M.RoleOptions()
	local _, class = UnitClass("player")
	if treeNames == nil then MainTree() end
	local out, seen = { "auto" }, {}
	for i, n in ipairs(treeNames or {}) do
		local r = type(n) == "string" and RoleOf(class, i, n, nil)
		if r and not seen[r] then
			seen[r] = true
			out[#out + 1] = r
		end
	end
	if #out == 1 then return ROLE_CYCLE end
	if CAN_TANK[class] and not seen.tank then out[#out + 1] = "tank" end
	return out
end

local function RoleLabel(res)
	local name = M.RoleName and M.RoleName(res.role) or L["UP_ROLE_" .. res.role]
	if res.auto then return string.format(L.UP_ROLE_AUTO, res.tree or name) end
	return name
end

-- etiqueta colorida (MISSÃO, CHEFE, LEILÃO, NÍV. 50)
local TAG = {
	quest = { 0.95, 0.76, 0.20 },
	boss = { 0.80, 0.45, 0.35 },
	ah = { 0.40, 0.82, 0.40 },
	best = { 1.00, 0.82, 0.20 },
	buy = { 0.30, 0.90, 0.35 }, -- ESCOLHIDA ("Gastar até"): fundo cheio
	lv = { 1.00, 0.55, 0.20 },
	hunt = { 0.45, 0.75, 1.00 },
	lock = { 1.00, 0.70, 0.25 },
}
local function NewTag(parent)
	local t = CreateFrame("Frame", nil, parent)
	t:SetSize(40, 13)
	t.bg = t:CreateTexture(nil, "BACKGROUND")
	t.bg:SetAllPoints()
	t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	pcall(function()
		local f, _, fl = t.text:GetFont()
		if f then t.text:SetFont(f, 9, fl) end
	end)
	t.text:SetPoint("CENTER", 0, 0)
	function t:Set(kind, text)
		local c = TAG[kind] or C.muted
		if kind == "buy" then
			-- verde cheio mais escuro com letra branca (letra escura borrava)
			self.bg:SetColorTexture(0.16, 0.52, 0.20, 0.95)
			self.text:SetTextColor(1, 1, 1)
		else
			self.bg:SetColorTexture(c[1], c[2], c[3], 0.22)
			self.text:SetTextColor(c[1], c[2], c[3])
		end
		self.text:SetText(text)
		self:SetWidth(math.max(24, (self.text:GetStringWidth() or 30) + 8))
		self:Show()
	end
	t:Hide()
	return t
end

local function QualityColor(q)
	local ok, r, g, b = pcall(function()
		if C_Item and C_Item.GetItemQualityColor then return C_Item.GetItemQualityColor(q) end
		local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
		if c then return c.r, c.g, c.b end
	end)
	if ok and type(r) == "number" then return r, g, b end
	return 1, 1, 1
end

local function NewRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- fundo: faixa do cabeçalho / brilho ao passar o mouse
	r.band = r:CreateTexture(nil, "BACKGROUND")
	r.band:SetAllPoints()
	r.band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
	r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	r.hover:SetAllPoints()
	r.hover:SetColorTexture(1, 0.85, 0.5, 0.07)
	r.hover:Hide()
	-- "Gastar até": a linha que entra na conta
	r.pickBg = r:CreateTexture(nil, "BACKGROUND", nil, 2)
	r.pickBg:SetAllPoints()
	r.pickBg:SetColorTexture(TAG.buy[1], TAG.buy[2], TAG.buy[3], 0.10)
	r.pickBg:Hide()
	r.pickBar = r:CreateTexture(nil, "BORDER")
	r.pickBar:SetPoint("TOPLEFT")
	r.pickBar:SetPoint("BOTTOMLEFT")
	r.pickBar:SetWidth(2)
	r.pickBar:SetColorTexture(TAG.buy[1], TAG.buy[2], TAG.buy[3], 0.9)
	r.pickBar:Hide()
	r.line = r:CreateTexture(nil, "BORDER")
	r.line:SetPoint("BOTTOMLEFT")
	r.line:SetPoint("BOTTOMRIGHT")
	r.line:SetHeight(1)
	r.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	-- ícone com borda na cor da qualidade
	r.iconBox = CreateFrame("Frame", nil, r)
	r.iconBox:SetSize(34, 34)
	r.iconBox:SetPoint("LEFT", 4, 0)
	r.iconBox.edge = r.iconBox:CreateTexture(nil, "BACKGROUND")
	r.iconBox.edge:SetAllPoints()
	r.icon = r.iconBox:CreateTexture(nil, "ARTWORK")
	r.icon:SetPoint("TOPLEFT", 1, -1)
	r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = UI.Label(r, "", "GameFontNormal")
	r.name:SetWordWrap(false)
	r.gain = UI.Label(r, "", "GameFontNormalLarge", { 0.35, 0.95, 0.35 })
	r.gain:SetJustifyH("RIGHT")
	r.tags = { NewTag(r), NewTag(r), NewTag(r), NewTag(r), NewTag(r) }
	r.where = UI.Label(r, "", "GameFontDisableSmall", C.muted)
	r.where:SetWordWrap(false)
	r.extra = UI.Label(r, "", "GameFontHighlightSmall")
	r.extra:SetJustifyH("RIGHT")
	-- cabeçalho: ícone pequeno do que você usa
	r.useIcon = r:CreateTexture(nil, "ARTWORK")
	r.useIcon:SetSize(16, 16)
	r.useIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- cadeado: fixa a peça nesta parte (vale em todos os papéis)
	r.pin = CreateFrame("Button", nil, r)
	r.pin:SetSize(16, 16)
	r.pin:SetPoint("RIGHT", -4, 0)
	r.pin.tex = r.pin:CreateTexture(nil, "ARTWORK")
	r.pin.tex:SetAllPoints()
	M.LockTexture(r.pin.tex)
	function r.pin:Paint()
		local on = r.item and r.item.locked
		pcall(self.tex.SetDesaturated, self.tex, not on)
		if on then self.tex:SetVertexColor(1, 0.82, 0.3) else self.tex:SetVertexColor(1, 1, 1) end
		self:SetAlpha((on or self:IsMouseOver()) and 1 or 0.35)
	end
	r.pin:SetScript("OnEnter", function(self)
		self:Paint()
		local it = r.item
		if not it then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(it.locked and L.UP_LOCK_ON_T or L.UP_LOCK_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(string.format(it.locked and L.UP_LOCK_ON_TT or L.UP_LOCK_TT, SlotName(it.slot)), 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	r.pin:SetScript("OnLeave", function(self)
		self:Paint()
		GameTooltip:Hide()
	end)
	r.pin:SetScript("OnClick", function(self)
		local it = r.item
		if not it then return end
		M.LockToggle(it)
		M.Dirty()
		M.Paint()
		if self:IsMouseOver() and r.item then self:GetScript("OnEnter")(self) end
	end)
	-- a seta: passar o mouse em CHEFE / MISSÃO / no lugar; clique marca o caminho (Questie)
	r.whereBtn = CreateFrame("Button", nil, r)
	r.whereBtn:SetScript("OnEnter", function(self)
		local it = r.item
		if not it then return end
		r.where:SetTextColor(1, 0.82, 0.3)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(it.where or L.UP_PIN, 1, 0.82, 0.2)
		local k = type(it.quest) == "number" and L.UP_PIN_QUEST or L.UP_PIN_DUNGEON
		GameTooltip:AddLine(string.format(k, it.dshow or it.dname or "?"), 0.9, 0.9, 0.9, true)
		GameTooltip:AddLine(L.UP_PIN_CLICK, 0.4, 1, 0.4, true)
		GameTooltip:Show()
	end)
	r.whereBtn:SetScript("OnLeave", function()
		r.where:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		GameTooltip:Hide()
	end)
	r.whereBtn:SetScript("OnClick", function() if r.item then M.Route(r.item) end end)
	r:SetScript("OnEnter", function(self)
		local it = self.item
		if not it then return end
		self.hover:Show()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, it.info.link)
		GameTooltip:AddLine(" ")
		if it.pair then
			local up = it.pair > 0
			local pct = (GainText({ gain = math.max(math.abs(it.pair), 0.1) }):gsub("^%+", ""))
			local text
			if it.lost then
				text = string.format(up and L.UP_TIP_OHLOST_UP or L.UP_TIP_OHLOST_DOWN, math.floor(it.lost + 0.5),
					math.floor(it.score + 0.5), pct)
			else
				text = string.format(up and L.UP_TIP_SPLIT_UP or L.UP_TIP_SPLIT_DOWN, math.floor(it.two + 0.5),
					math.floor(it.score + 0.5), math.floor(it.mate + 0.5), pct)
			end
			GameTooltip:AddLine(text, up and 0.4 or 1, up and 1 or 0.45, 0.4, true)
		else
			GameTooltip:AddLine(string.format(L.UP_TIP_GAIN, GainText(it), math.floor(it.score + 0.5), math.floor(it.base + 0.5)), 0.4, 1, 0.4, true)
		end
		GameTooltip:AddLine(string.format(L.UP_TIP_FROM, it.where), 1, 0.82, 0.4, true)
		if it.buy then
			local money = it.price and NS.Leilao and NS.Leilao.Money and NS.Leilao.Money(it.price)
			GameTooltip:AddLine(money and string.format(L.UP_TIP_AH, money) or L.UP_TIP_AH_NOPRICE, 0.45, 0.85, 0.45, true)
		end
		if it.best then
			local tip = it.kind == "fit" and L.UP_TIP_FIT or (it.kind == "top" and L.UP_TIP_TOP or L.UP_TIP_BEST)
			GameTooltip:AddLine(tip, 1, 0.82, 0.2, true)
		end
		if it.vsBag then GameTooltip:AddLine(string.format(L.UP_TIP_BAG, it.vsBag), 0.8, 0.8, 0.8, true) end
		local ahOpen = rawget(_G, "AuctionHouseFrame") and AuctionHouseFrame:IsShown()
		GameTooltip:AddLine((it.src == "ah" or (ahOpen and it.buy)) and L.UP_TIP_CLICK_AH or L.UP_TIP_CLICK, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
	end)
	r:SetScript("OnClick", function(self, button)
		local it = self.item
		if not it then return end
		local link = it.info.link
		local ahOpen = rawget(_G, "AuctionHouseFrame") and AuctionHouseFrame:IsShown()
		if button == "RightButton" then
			NS.Print(string.format(M.HuntToggle(it) and L.UP_H_ADDED or L.UP_H_REMOVED, link))
			M.Paint(true)
		elseif (it.src == "ah" or (ahOpen and it.buy)) and not (IsModifiedClick and IsModifiedClick("CHATLINK"))
			and not (IsControlKeyDown and IsControlKeyDown()) then
			M.SearchAH(it.info.name)
		elseif IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
			ChatEdit_InsertLink(link)
		elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
			DressUpItemLink(link)
		elseif not FDJOpenItem(it.info.id) then
			NS.Print(L.UP_NO_SOURCE)
		end
	end)
	return r
end

local function HideItemParts(r)
	r.pickBg:Hide()
	r.pickBar:Hide()
	r:SetAlpha(1)
	r.iconBox:Hide()
	r.pin:Hide()
	r.whereBtn:Hide()
	r.gain:SetText("")
	r.where:SetText("")
	for _, t in ipairs(r.tags) do t:Hide() end
end

local function PaintHeader(r, slot, s)
	r.item = nil
	r:SetHeight(HEAD_H)
	HideItemParts(r)
	r.band:Show()
	r.line:Show()
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", 6, 0)
	r.name:SetFontObject("GameFontNormal")
	r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	r.name:SetText(SlotName(slot))
	-- à direita: o que você usa hoje (ícone + nome)
	r.extra:ClearAllPoints()
	r.extra:SetPoint("RIGHT", -6, 0)
	r.extra:SetWordWrap(false)
	local using = s.using
	local id = using and tonumber(using:match("item:(%d+)"))
	local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
	r.useIcon:ClearAllPoints()
	if icon then
		r.useIcon:SetTexture(icon)
		r.useIcon:SetPoint("RIGHT", r.extra, "LEFT", -4, 0)
		r.useIcon:Show()
	else
		r.useIcon:Hide()
	end
	if s.over then
		-- tudo dessa parte passa do preço máximo: mostra a partir de quanto
		r.useIcon:Hide()
		local AH = NS.Leilao
		r.extra:SetText("|cff9a8f7a" .. string.format(s.gold and L.UP_OVER_ROW_GOLD or L.UP_OVER_ROW, AH and AH.Money and AH.Money(s.over) or tostring(s.over)) .. "|r")
		r.extra:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
		r:Show()
		return
	end
	r.extra:SetText((using and "" or "|cff9a8f7a") .. (using or L.UP_EMPTY))
	r.extra:SetPoint("LEFT", r.name, "RIGHT", icon and 28 or 8, 0)
	r.extra:SetJustifyH("RIGHT")
	r:Show()
end

local function PaintItem(r, it, level)
	r.item = it
	r:SetHeight(ROW_H)
	r.band:Hide()
	r.line:Hide()
	r.useIcon:Hide()
	r.iconBox:Show()
	r.icon:SetTexture(it.info.icon or 134400)
	local qr, qg, qb = QualityColor(it.info.quality)
	r.iconBox.edge:SetColorTexture(qr, qg, qb, 0.9)
	local nav = HasQuestie()
	local right = -24
	r.pin:Show()
	r.pin:Paint()
	-- direita: a melhora em cima; embaixo o preço do leilão
	r.gain:ClearAllPoints()
	r.gain:SetPoint("TOPRIGHT", right, -3)
	if it.pair then
		-- (sai a sua arma de duas mãos: vale a troca inteira, com a melhor da outra mão)
		r.gain:SetText(GainText({ gain = it.pair }))
		if it.pair <= 0 then r.gain:SetTextColor(0.85, 0.45, 0.4) else r.gain:SetTextColor(0.35, 0.95, 0.35) end
	else
		r.gain:SetText(GainText(it))
		if it.score <= it.base then r.gain:SetTextColor(0.85, 0.45, 0.4) else r.gain:SetTextColor(0.35, 0.95, 0.35) end
	end
	r.extra:ClearAllPoints()
	r.extra:SetPoint("BOTTOMRIGHT", right, 5)
	r.extra:SetWordWrap(false)
	r.extra:SetJustifyH("RIGHT")
	local money = it.buy and it.price and NS.Leilao and NS.Leilao.Money and NS.Leilao.Money(it.price)
	r.extra:SetText(money or "")
	r.name:SetFontObject("GameFontNormal")
	r.name:ClearAllPoints()
	r.name:SetPoint("TOPLEFT", r.iconBox, "TOPRIGHT", 7, -1)
	r.name:SetPoint("RIGHT", r.gain, "LEFT", -6, 0)
	r.name:SetText(it.info.link)
	-- embaixo: etiquetas (de onde vem, leilão, nível) e o lugar
	local tags = {}
	local sel = it.sel
	if sel == nil then sel = it.fit == true end
	local dim = it.dimNow
	if dim == nil then dim = it.dim end
	-- a que está na conta fica sempre com a faixa verde; a etiqueta diz por quê:
	-- ESCOLHIDA (você trocou / "Gastar até") ou MELHOR (a recomendada)
	if it.locked then
		-- fixada: entra na conta (se você trocou no quadro ao lado, a outra fica verde)
		tags[#tags + 1] = { "lock", L.UP_TAG_LOCK }
		if not M.pick[it.slot] then sel, dim = true, false end
	elseif sel and (it.fit or it.mine) then
		tags[#tags + 1] = { "buy", L.UP_TAG_BUY }
	elseif (it.best or sel) and not dim then
		tags[#tags + 1] = { "best", L.UP_TAG_BEST }
	end
	r.pickBg:SetShown(sel == true)
	r.pickBar:SetShown(sel == true)
	r:SetAlpha(dim and 0.5 or 1)
	local srcTag
	if it.src ~= "ah" then
		tags[#tags + 1] = it.src == "quest" and { "quest", L.UP_TAG_QUEST } or { "boss", L.UP_TAG_BOSS }
		srcTag = #tags
	end
	if it.buy then tags[#tags + 1] = { "ah", L.UP_TAG_AH } end
	if it.info.minLv > level then tags[#tags + 1] = { "lv", string.format(L.UP_TAG_LV, it.info.minLv) } end
	if M.InHunt(it.info.id) then tags[#tags + 1] = { "hunt", L.UP_TAG_HUNT } end
	local prev
	for i, t in ipairs(r.tags) do
		local d = tags[i]
		t:ClearAllPoints()
		if d then
			t:Set(d[1], d[2])
			if prev then t:SetPoint("LEFT", prev, "RIGHT", 3, 0) else t:SetPoint("BOTTOMLEFT", r.iconBox, "BOTTOMRIGHT", 7, 1) end
			prev = t
		else
			t:Hide()
		end
	end
	r.where:ClearAllPoints()
	r.where:SetPoint("LEFT", prev, "RIGHT", 5, 0)
	r.where:SetPoint("RIGHT", r.extra, "LEFT", -6, 0)
	r.where:SetText(it.short or it.where)
	r.where:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	-- CHEFE / MISSÃO e o nome do lugar: clique marca o caminho na seta
	r.whereBtn:ClearAllPoints()
	if nav and srcTag and r.tags[srcTag] then
		local tg = r.tags[srcTag]
		r.whereBtn:SetPoint("TOPLEFT", tg, "TOPLEFT", -2, 2)
		r.whereBtn:SetPoint("BOTTOMLEFT", tg, "BOTTOMLEFT", -2, -2)
		local w = r.where:GetStringWidth() or 0
		local box = r.where:GetWidth() or 0
		r.whereBtn:SetPoint("RIGHT", r.where, "LEFT", (box > 0 and math.min(w, box) or w) + 2, 0)
		r.whereBtn:Show()
	else
		r.whereBtn:Hide()
	end
	r:Show()
end


------------------------------------------------------------------------
-- Visão "Lista": cabeçalho por masmorra e itens com caixinha
------------------------------------------------------------------------
local function NewHuntRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.band = r:CreateTexture(nil, "BACKGROUND")
	r.band:SetAllPoints()
	r.band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
	r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	r.hover:SetAllPoints()
	r.hover:SetColorTexture(1, 0.85, 0.5, 0.07)
	r.hover:Hide()
	r.line = r:CreateTexture(nil, "BORDER")
	r.line:SetPoint("BOTTOMLEFT")
	r.line:SetPoint("BOTTOMRIGHT")
	r.line:SetHeight(1)
	r.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	-- caixinha
	r.check = CreateFrame("Button", nil, r)
	r.check:SetSize(22, 22)
	r.check:SetPoint("LEFT", 4, 0)
	r.check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	r.check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	r.check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
	r.check.mark = r.check:CreateTexture(nil, "OVERLAY")
	r.check.mark:SetAllPoints()
	r.check.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	r.check:SetScript("OnClick", function()
		if r.x then
			M.HuntCheck(r.x)
			M.Paint(true)
		end
	end)
	r.check:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.UP_H_CHECK, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_H_CHECK_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	r.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- ícone com borda na cor da qualidade
	r.iconBox = CreateFrame("Frame", nil, r)
	r.iconBox:SetSize(26, 26)
	r.iconBox:SetPoint("LEFT", r.check, "RIGHT", 4, 0)
	r.iconBox.edge = r.iconBox:CreateTexture(nil, "BACKGROUND")
	r.iconBox.edge:SetAllPoints()
	r.icon = r.iconBox:CreateTexture(nil, "ARTWORK")
	r.icon:SetPoint("TOPLEFT", 1, -1)
	r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = UI.Label(r, "", "GameFontNormalSmall")
	r.name:SetWordWrap(false)
	r.where = UI.Label(r, "", "GameFontDisableSmall", C.muted)
	r.where:SetWordWrap(false)
	r.right = UI.Label(r, "", "GameFontHighlightSmall")
	r.right:SetJustifyH("RIGHT")
	r.gain = UI.Label(r, "", "GameFontHighlightSmall")
	r.gain:SetJustifyH("RIGHT")
	-- subiu / desceu desde o dia anterior (comprando: descer é bom)
	r.trend = r:CreateTexture(nil, "OVERLAY")
	r.trend:SetSize(12, 12)
	r.trend:SetPoint("RIGHT", r.right, "LEFT", -2, 0)
	r.trend:Hide()
	-- quanto você quer pagar (em ouro; aceita 3,5)
	local tb = CreateFrame("Frame", nil, r)
	tb:SetSize(62, 14)
	UI.Box(tb, C.line, C.inset)
	tb.coin = tb:CreateTexture(nil, "OVERLAY")
	tb.coin:SetSize(10, 10)
	tb.coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	tb.coin:SetPoint("RIGHT", -3, 0)
	local eb = CreateFrame("EditBox", nil, tb)
	eb:SetPoint("TOPLEFT", 4, 0)
	eb:SetPoint("BOTTOMRIGHT", tb.coin, "BOTTOMLEFT", -2, -2)
	eb:SetAutoFocus(false)
	eb:SetFontObject("GameFontHighlightSmall")
	eb:SetJustifyH("RIGHT")
	if eb.SetMaxLetters then eb:SetMaxLetters(7) end
	tb.edit = eb
	tb.hint = UI.Label(tb, L.UP_T_HINT, "GameFontDisableSmall", C.muted)
	tb.hint:SetPoint("RIGHT", tb.coin, "LEFT", -2, 0)
	local function SaveT(self)
		local x = r.x
		if x then
			local v = tonumber((tostring(self:GetText() or ""):gsub(",", ".")))
			x.e.target = (v and v > 0) and math.floor(v * 10000 + 0.5) or nil
			x.e.alertP = nil
			-- já está no alvo? avisa agora
			if x.e.target and x.price then pcall(M.OnWatchedPrice, HistKey(x.e), x.price) end
		end
		self:ClearFocus()
		M.Paint(true)
	end
	eb:SetScript("OnEnterPressed", SaveT)
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() M.Paint(true) end)
	eb:SetScript("OnEditFocusGained", function() tb.hint:Hide() end)
	eb:SetScript("OnEditFocusLost", function(self)
		tb.hint:SetShown((self:GetText() or "") == "")
	end)
	eb:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_T_TITLE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_T_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	eb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	tb:Hide()
	r.target = tb
	-- alfinete: entrada da masmorra (no cabeçalho) ou quem dá a missão
	r.pin = CreateFrame("Button", nil, r)
	r.pin:SetSize(18, 18)
	r.pin:SetPoint("RIGHT", -2, 0)
	local pt = r.pin:CreateTexture(nil, "ARTWORK")
	pt:SetAllPoints()
	local okAtlas = pcall(pt.SetAtlas, pt, "Waypoint-MapPin-ChatIcon")
	if not (okAtlas and pt.GetAtlas and pt:GetAtlas()) then
		pt:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
		pt:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	r.pin:SetAlpha(0.8)
	r.pin:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		local t = r.route
		if not t then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.UP_PIN, 1, 0.82, 0.2)
		local k = type(t.quest) == "number" and L.UP_PIN_QUEST or L.UP_PIN_DUNGEON
		GameTooltip:AddLine(string.format(k, t.dshow or t.dname or "?"), 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	r.pin:SetScript("OnLeave", function(self)
		self:SetAlpha(0.8)
		GameTooltip:Hide()
	end)
	r.pin:SetScript("OnClick", function() if r.route then M.Route(r.route) end end)
	-- troca sugerida (linha de baixo do item)
	r.swapBtn = UI.Button(r, 58, 16, L.UP_SW_BTN)
	r.swapBtn:SetPoint("RIGHT", -6, 0)
	r.swapBtn:SetScript("OnClick", function()
		if r.sw and M.HuntSwap(r.sw) then
			GameTooltip:Hide()
			M.Paint(true)
		end
	end)
	r.swapBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.UP_SW_BTN, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_SW_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	r.swapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r.swapBtn:Hide()
	r:SetScript("OnEnter", function(self)
		-- o resumo "Com tudo da lista": todos os atributos
		if self.sumd then
			self.hover:Show()
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.UP_H_ALL, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.UP_H_ALL_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:AddLine(" ")
			M.StatTipFull(self.sumd.d)
			GameTooltip:Show()
			return
		end
		local sx = self.sw
		if sx and sx.swap and sx.swap.it then
			self.hover:Show()
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetHyperlink, GameTooltip, sx.swap.it.info.link)
			GameTooltip:AddLine(" ")
			local AH = NS.Leilao
			if AH and AH.Money and (sx.swap.save or 0) > 0 then
				GameTooltip:AddLine(string.format(L.UP_SW_SAVE, AH.Money(sx.swap.save)), 0.45, 0.85, 0.45, true)
			end
			GameTooltip:AddLine(L.UP_SW_TT, 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
			return
		end
		local x = self.x
		if not x then return end
		self.hover:Show()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local info = ItemInfo(x.e.link or x.e.id)
		if info then pcall(GameTooltip.SetHyperlink, GameTooltip, info.link) else GameTooltip:SetText(x.e.name or "?") end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(string.format(L.UP_TIP_FROM, x.e.where or "?"), 1, 0.82, 0.4, true)
		if x.price and NS.Leilao and NS.Leilao.Money then
			GameTooltip:AddLine(string.format(L.UP_TIP_AH, NS.Leilao.Money(x.price)), 0.45, 0.85, 0.45, true)
		end
		if x.e.target and NS.Leilao and NS.Leilao.Money then
			GameTooltip:AddLine(string.format(L.UP_T_LINE, NS.Leilao.Money(x.e.target)), 1, 0.82, 0.2, true)
		end
		local tl, pct = NS.Leilao and NS.Leilao.TrendLine and NS.Leilao.TrendLine(HistKey(x.e))
		if tl then
			-- comprando: descer é bom
			if pct < 0 then GameTooltip:AddLine(tl, 0.3, 1, 0.3, true) else GameTooltip:AddLine(tl, 1, 0.4, 0.35, true) end
		end
		if x.done then
			local why = x.e.manual ~= nil and L.UP_H_MANUAL or x.state == "have" and L.UP_H_HAVE_TT or L.UP_H_BETTER_TT
			GameTooltip:AddLine(why, 0.4, 1, 0.4, true)
		elseif x.diff and next(x.diff) then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(x.gain and string.format(L.UP_H_DIFF_GAIN, GainText({ gain = x.gain })) or L.UP_H_DIFF_T, 1, 0.82, 0.2)
			M.StatTipFull(x.diff)
		end
		GameTooltip:AddLine(L.UP_H_TIP_CLICK, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
		-- o gráfico do menor preço por dia, embaixo da dica
		if (x.price or x.e.key or x.e.target) and M.ShowChart then pcall(M.ShowChart, x) end
	end)
	r:SetScript("OnLeave", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
		if M.HideChart then M.HideChart() end
	end)
	r:SetScript("OnClick", function(self, button)
		local x = self.x
		if not x then return end
		local info = ItemInfo(x.e.link or x.e.id)
		local AH = NS.Leilao
		local ahOpen = rawget(_G, "AuctionHouseFrame") and AuctionHouseFrame:IsShown()
		if button ~= "RightButton" and info and AH and AH.Search and (x.e.src == "ah" or (ahOpen and x.price))
			and not (IsModifiedClick and IsModifiedClick("CHATLINK")) and not (IsControlKeyDown and IsControlKeyDown()) then
			M.SearchAH(info.name)
			return
		end
		if button == "RightButton" then
			local h = HuntStore()
			for i, e in ipairs(h.items) do
				if e == x.e then table.remove(h.items, i) break end
			end
			NS.Print(string.format(L.UP_H_REMOVED, info and info.link or x.e.name or "?"))
			GameTooltip:Hide()
			M.Paint(true)
		elseif info and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
			ChatEdit_InsertLink(info.link)
		elseif info and IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
			DressUpItemLink(info.link)
		elseif not FDJOpenItem(x.e.id) then
			NS.Print(L.UP_NO_SOURCE)
		end
	end)
	return r
end

local function PaintHuntHead(r, g, nav)
	r.x, r.route = nil, (not g.quest) and { dname = g.dname, dshow = g.dshow } or nil
	r.sw, r.sumd = nil, nil
	r.gain:SetText("")
	r.swapBtn:Hide()
	r.trend:Hide()
	r:SetHeight(HEAD_H)
	r.target:Hide()
	r.band:Show()
	r.line:Show()
	r.check:Hide()
	r.iconBox:Hide()
	r.where:SetText("")
	r.pin:SetShown(nav and r.route ~= nil)
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", 6, 0)
	r.name:SetFontObject("GameFontNormal")
	r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	r.name:SetText(g.title .. (g.level and ("  |cff9a8f7a(" .. g.level .. ")|r") or ""))
	r.right:ClearAllPoints()
	r.right:SetPoint("RIGHT", r.pin:IsShown() and -24 or -6, 0)
	local all = g.done >= #g.items
	r.right:SetText((all and "|cff59f259" or "|cffd8d0c0") .. string.format(L.UP_H_COUNT, g.done, #g.items) .. "|r")
	r:Show()
end

local function PaintHuntItem(r, x, nav)
	local e = x.e
	r.x = x
	r.sw, r.sumd = nil, nil
	r.swapBtn:Hide()
	r.trend:Hide()
	r.route = (type(e.quest) == "number") and e or nil
	r:SetHeight(HUNT_H)
	r.band:Hide()
	r.line:Hide()
	r.check:Show()
	r.check.mark:SetShown(x.done)
	r.iconBox:Show()
	local info = ItemInfo(e.link or e.id)
	r.icon:SetTexture(info and info.icon or 134400)
	pcall(r.icon.SetDesaturated, r.icon, x.done)
	local qr, qg, qb = QualityColor(info and info.quality or 2)
	r.iconBox.edge:SetColorTexture(qr, qg, qb, x.done and 0.35 or 0.9)
	r.pin:SetShown(nav and r.route ~= nil)
	local right = r.pin:IsShown() and -24 or -6
	r.right:ClearAllPoints()
	r.right:SetPoint("RIGHT", right, 0)
	-- dá para comprar: preço em cima e o seu alvo embaixo (verde = chegou)
	local buyable = not x.done and (x.price ~= nil or e.key ~= nil or e.target ~= nil)
	local tb = r.target
	tb:SetShown(buyable)
	if buyable then
		r.right:SetPoint("RIGHT", right, 6)
		tb:ClearAllPoints()
		tb:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", right, 2)
		if not tb.edit:HasFocus() then
			local t = e.target
			local s = ""
			if t and t > 0 then
				s = string.format("%.2f", t / 10000):gsub("0+$", ""):gsub("%.$", "")
				if L.DECIMAL == "," then s = s:gsub("%.", ",") end
			end
			tb.edit:SetText(s)
			tb.hint:SetShown(s == "")
		end
	end
	if x.done then
		local t = x.e.manual ~= nil and L.UP_H_MARKED or x.state == "have" and L.UP_H_HAVE or L.UP_H_BETTER
		r.right:SetText("|cff59f259" .. t .. "|r")
	else
		local money = x.price and NS.Leilao and NS.Leilao.Money and NS.Leilao.Money(x.price)
		local hit = money and e.target and x.price <= e.target
		if x.swap and x.swap.gone then
			r.right:SetText("|cff8a8070" .. L.UP_SW_SOLD_TAG .. "|r")
		else
			r.right:SetText(money and (hit and ("|cff59f259" .. L.UP_T_HIT .. "|r " .. money) or money) or "")
			if money and NS.Leilao.TrendArrow then NS.Leilao.TrendArrow(r.trend, HistKey(e), false) end
		end
	end
	r.name:SetFontObject("GameFontNormalSmall")
	r.name:ClearAllPoints()
	r.name:SetPoint("TOPLEFT", r.iconBox, "TOPRIGHT", 6, -1)
	-- % de melhoria logo depois do nome (com os pesos da função desta lista)
	r.gain:ClearAllPoints()
	r.gain:SetPoint("TOP", r.iconBox, "TOP", 0, -1) -- (na altura do nome; preso no ícone, não no nome)
	r.gain:SetPoint("RIGHT", r.trend:IsShown() and r.trend or r.right, "LEFT", -6, 0)
	r.gain:SetText((not x.done and x.gain) and ("|cff59f259" .. GainText({ gain = x.gain }) .. "|r") or "")
	r.name:SetPoint("RIGHT", r.gain, "LEFT", -6, 0)
	local text = info and info.link or e.name or ("item " .. e.id)
	if x.done then text = "|cff8a8070" .. (info and info.name or e.name or "?") .. "|r" end
	r.name:SetText(text)
	r.name:SetTextColor(1, 1, 1)
	r.where:ClearAllPoints()
	r.where:SetPoint("BOTTOMLEFT", r.iconBox, "BOTTOMRIGHT", 6, 1)
	r.where:SetPoint("RIGHT", buyable and tb or r.right, "LEFT", -6, 0)
	local whereTxt = e.boss and (e.src == "quest" and string.format(L.UP_H_QUEST_OF, e.boss, e.dshow or "?")
		or string.format(L.UP_H_BOSS_OF, e.boss)) or (e.short or e.where or "")
	-- e o que muda nos atributos (os que mais mudam; todos na dica)
	local st = (not x.done and x.diff) and StatLine(x.diff, x.w, 4) or ""
	r.where:SetText(SlotName(e.slot or 0) .. "  ·  " .. whereTxt .. (st ~= "" and ("  ·  " .. st) or ""))
	r:Show()
end

-- divisória "Já pegos (N)" entre o que falta e o que já tem
local function PaintHuntDone(r, n)
	r.x, r.route, r.sw, r.sumd = nil, nil, nil, nil
	r:SetHeight(24)
	r.trend:Hide()
	r.swapBtn:Hide()
	r.band:Hide()
	r.line:Hide()
	r.check:Hide()
	r.iconBox:Hide()
	r.target:Hide()
	r.pin:Hide()
	r.where:SetText("")
	r.gain:SetText("")
	r.right:SetText("")
	r.name:SetFontObject("GameFontNormalSmall")
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", 8, -2)
	r.name:SetText(string.format(L.UP_H_DONE_SEP, n))
	r.name:SetTextColor(C.on[1], C.on[2], C.on[3])
	if not r.sep then
		r.sep = r:CreateTexture(nil, "BORDER")
		r.sep:SetHeight(1)
		r.sep:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.45)
	end
	r.sep:ClearAllPoints()
	r.sep:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
	r.sep:SetPoint("RIGHT", r, "RIGHT", -6, -2)
	r.sep:Show()
	r:Show()
end

-- linha da troca sugerida, embaixo do item
-- o resumo no alto da lista: o que muda com tudo o que falta pegar
local function PaintHuntSum(r, sum)
	r.x, r.route, r.sw, r.sumd = nil, nil, nil, sum
	r:SetHeight(20)
	r.trend:Hide()
	r.swapBtn:Hide()
	r.band:Hide()
	r.line:Show()
	r.check:Hide()
	r.iconBox:Hide()
	r.target:Hide()
	r.pin:Hide()
	r.where:SetText("")
	r.gain:SetText("")
	r.right:ClearAllPoints()
	r.right:SetPoint("RIGHT", -6, 0)
	r.right:SetText("")
	r.name:SetFontObject("GameFontHighlightSmall")
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", 8, 0)
	r.name:SetPoint("RIGHT", -6, 0)
	r.name:SetText("|cffe8c860" .. L.UP_H_ALL .. "|r  " .. StatLine(sum.d, sum.w, 7))
	r.name:SetTextColor(1, 1, 1)
	r:Show()
end

local function PaintHuntSwap(r, x)
	local sw = x.swap
	r.x, r.route, r.sw, r.sumd = nil, nil, x, nil
	r.gain:SetText("")
	r.trend:Hide()
	r:SetHeight(SWAP_H)
	r.band:Hide()
	r.line:Hide()
	r.check:Hide()
	r.iconBox:Hide()
	r.target:Hide()
	r.pin:Hide()
	r.where:SetText("")
	local it = sw.it
	r.swapBtn:SetShown(it ~= nil)
	r.right:ClearAllPoints()
	if it then r.right:SetPoint("RIGHT", r.swapBtn, "LEFT", -6, 0) else r.right:SetPoint("RIGHT", -6, 0) end
	local AH = NS.Leilao
	r.right:SetText(it and AH and AH.Money and AH.Money(it.price) or "")
	r.name:SetFontObject("GameFontHighlightSmall")
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", 34, 0)
	r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
	local text
	if not it then
		text = "|cff8a8070" .. L.UP_SW_SOLD .. "|r"
	else
		local g = sw.gain or 0
		local pct = ""
		if math.abs(g) >= 0.05 then
			local v = string.format("%.1f", math.abs(g))
			if L.DECIMAL == "," then v = v:gsub("%.", ",") end
			pct = "  " .. (g > 0 and "|cff59f259+" or "|cffff7a6a-") .. v .. "%|r"
		end
		local head = sw.gone and L.UP_SW_GONE or (g >= 0.05 and L.UP_SW_BETTER or L.UP_SW_CHEAP)
		text = "|cffe8c860" .. head .. "|r " .. (it.info.link or it.info.name or "?") .. pct
	end
	r.name:SetText(text)
	r.name:SetTextColor(1, 1, 1)
	r:Show()
end

------------------------------------------------------------------------
-- Gráfico: menor preço por dia (14 dias), com a linha do seu alvo
------------------------------------------------------------------------
local CHART_DAYS, CHART_H = 14, 56
local chart
local function Chart()
	if chart then return chart end
	local f = CreateFrame("Frame", "EngenhocaPriceChart", UIParent)
	f:SetFrameStrata("TOOLTIP")
	f:SetSize(230, CHART_H + 72)
	UI.Box(f, C.line, C.inset)
	f.title = UI.Label(f, "", "GameFontNormalSmall", C.gold)
	f.title:SetPoint("TOPLEFT", 8, -6)
	f.title:SetPoint("RIGHT", -8, 0)
	f.title:SetWordWrap(false)
	f.top = UI.Label(f, "", "GameFontDisableSmall", C.muted)
	f.top:SetPoint("TOPLEFT", 8, -20)
	f.area = CreateFrame("Frame", nil, f)
	f.area:SetPoint("TOPLEFT", 8, -32)
	f.area:SetPoint("TOPRIGHT", -8, -32)
	f.area:SetHeight(CHART_H)
	f.base = f.area:CreateTexture(nil, "ARTWORK")
	f.base:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.9)
	f.base:SetPoint("BOTTOMLEFT")
	f.base:SetPoint("BOTTOMRIGHT")
	f.base:SetHeight(1)
	f.bars = {}
	for i = 1, CHART_DAYS do
		local b = f.area:CreateTexture(nil, "ARTWORK")
		b:SetWidth(10)
		f.bars[i] = b
	end
	f.goal = f.area:CreateTexture(nil, "OVERLAY")
	f.goal:SetHeight(1)
	f.goal:SetPoint("LEFT")
	f.goal:SetPoint("RIGHT")
	f.goal:SetColorTexture(1, 0.82, 0.2, 0.9)
	f.d1 = UI.Label(f, "", "GameFontDisableSmall", C.muted)
	f.d1:SetPoint("TOPLEFT", f.area, "BOTTOMLEFT", 0, -2)
	f.d2 = UI.Label(f, "", "GameFontDisableSmall", C.muted)
	f.d2:SetPoint("TOPRIGHT", f.area, "BOTTOMRIGHT", 0, -2)
	f.foot = UI.Label(f, "", "GameFontHighlightSmall")
	f.foot:SetPoint("BOTTOMLEFT", 8, 6)
	f.foot:SetPoint("RIGHT", -8, 0)
	f.foot:SetWordWrap(false)
	f:Hide()
	chart = f
	return f
end

-- os 14 dias até hoje: { [1..14] = preço ou nil }, menor, maior
function M.ChartData(key)
	local AH = NS.Leilao
	local h = AH and AH.Hist and AH.Hist(key) or {}
	local today = AH.Day()
	local vals, lo, hi = {}, nil, nil
	for i = 1, CHART_DAYS do
		local p = h[today - CHART_DAYS + i]
		vals[i] = p
		if p then
			lo = (not lo or p < lo) and p or lo
			hi = (not hi or p > hi) and p or hi
		end
	end
	return vals, lo, hi, today
end

-- key: chave do histórico; target: o seu alvo (ou nil); label: título
local function DrawChart(key, name, target, label)
	local AH = NS.Leilao
	if not (AH and AH.Hist and GameTooltip:IsShown()) then return end
	local f = Chart()
	local e = { target = target }
	local vals, lo, hi, today = M.ChartData(key)
	f.title:SetText(string.format(label or L.UP_T_CHART, name or "?"))
	local w = math.max(230, GameTooltip:GetWidth() or 230)
	f:SetWidth(w)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, -2)
	local top = math.max(hi or 0, e.target or 0) * 1.15
	local aw = w - 16
	local step = aw / CHART_DAYS
	for i, b in ipairs(f.bars) do
		b:ClearAllPoints()
		b:SetWidth(math.max(3, step - 3))
		b:SetPoint("BOTTOMLEFT", f.area, "BOTTOMLEFT", (i - 1) * step + 1, 1)
		local p = vals[i]
		if p and top > 0 then
			b:SetHeight(math.max(2, p / top * (CHART_H - 2)))
			if e.target and p <= e.target then b:SetColorTexture(0.35, 0.95, 0.35, 0.9)
			else b:SetColorTexture(0.40, 0.62, 0.95, 0.85) end
		else
			b:SetHeight(1) -- dia sem preço visto
			b:SetColorTexture(0.5, 0.5, 0.5, 0.4)
		end
	end
	if e.target and top > 0 then
		f.goal:ClearAllPoints()
		f.goal:SetPoint("LEFT", f.area, "BOTTOMLEFT", 0, 1 + e.target / top * (CHART_H - 2))
		f.goal:SetPoint("RIGHT", f.area, "BOTTOMRIGHT", 0, 1 + e.target / top * (CHART_H - 2))
		f.goal:Show()
	else
		f.goal:Hide()
	end
	f.top:SetText(hi and AH.Money(hi) or "")
	f.d1:SetText(AH.DayLabel(today - CHART_DAYS + 1))
	f.d2:SetText(L.UP_T_TODAY)
	if lo then
		local now = vals[CHART_DAYS]
		f.foot:SetText(string.format(L.UP_T_FOOT, now and AH.Money(now) or "—", AH.Money(lo))
			.. (e.target and ("  ·  " .. string.format(L.UP_T_GOAL, AH.Money(e.target))) or ""))
	else
		f.foot:SetText(L.UP_T_EMPTY)
	end
	f:Show()
end
-- (peça: o menor anúncio dela; item comum: o preço de mercado)
function M.ShowChart(x)
	local e = x.e
	local info = ItemInfo(e.link or e.id)
	DrawChart(HistKey(e), info and info.name or e.name, e.target, e.key and L.UP_T_CHART or L.UP_T_CHART_M)
end
function M.ShowChartFor(key, name, gear)
	DrawChart(key, name, nil, gear and L.UP_T_CHART or L.UP_T_CHART_M)
end
function M.HideChart() if chart then chart:Hide() end end

------------------------------------------------------------------------
-- "Como ficaria": os atributos de agora e com as melhores peças
------------------------------------------------------------------------
-- por parte do corpo: qual opção está na conta (nada = a 1ª; 0 = nenhuma)
local pick = {}
M.pick = pick
-- Poder de ataque por ponto de Força / Agilidade (regra clássica)
local AP_STR = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2, DEATHKNIGHT = 2 }
local AP_AGI = { ROGUE = 1, HUNTER = 1 }
local STAT_SECTIONS = {
	{ L.UP_SEC_GENERAL, { "HP", "MANA" } },
	{ L.UP_SEC_PRIMARY, { "STR", "AGI", "STA", "INT", "SPI" } },
	{ L.UP_SEC_OFFENSE, { "AP", "SP", "SP_NAT", "SP_FIRE", "SP_FROST", "SP_SHADOW", "SP_ARCANE", "SP_HOLY", "HEAL", "CRIT", "HIT", "HASTE", "MASTERY", "VERS", "MP5", "DPS" } },
	{ L.UP_SEC_DEFENSE, { "ARMOR", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKV" } },
}
for _, sec in ipairs(STAT_SECTIONS) do NS.LocTrack(sec, { 1 }) end
local ALWAYS = { HP = true, MANA = true, STR = true, AGI = true, STA = true, INT = true, SPI = true }
M.STAT_SECTIONS, M.ALWAYS = STAT_SECTIONS, ALWAYS

local function Num(v)
	v = math.floor(v + 0.5)
	if BreakUpLargeNumbers then
		local ok, t = pcall(BreakUpLargeNumbers, v)
		if ok and type(t) == "string" then return t end
	end
	local t = tostring(math.abs(v))
	local sep = L.DECIMAL == "," and "." or ","
	t = t:reverse():gsub("(%d%d%d)", "%1" .. sep):reverse():gsub("^%" .. sep, "")
	return (v < 0 and "-" or "") .. t
end

-- valores de agora (os que o jogo diz direto)
local function Current()
	local cur = {}
	local function Try(key, fn)
		local ok, v = pcall(fn)
		if ok and type(v) == "number" and not IsSecret(v) then cur[key] = v end
	end
	Try("HP", function() return UnitHealthMax("player") end)
	Try("MANA", function()
		local m = UnitPowerMax("player", 0)
		return (m and m > 0) and m or nil
	end)
	for i, k in ipairs({ "STR", "AGI", "STA", "INT", "SPI" }) do
		Try(k, function() return select(2, UnitStat("player", i)) end)
	end
	Try("AP", function()
		local b, p, n = UnitAttackPower("player")
		return (b or 0) + (p or 0) + (n or 0)
	end)
	-- Poder mágico = a parte que vale para todas as escolas; a de uma escola só vai na linha dela
	local sch = {}
	for school = 2, 7 do
		local ok, v = pcall(GetSpellBonusDamage, school)
		if ok and type(v) == "number" and not IsSecret(v) then sch[school] = v end
	end
	local base
	for _, v in pairs(sch) do if not base or v < base then base = v end end
	if base then
		cur.SP = base
		for school, code in pairs({ [2] = "SP_HOLY", [3] = "SP_FIRE", [4] = "SP_NAT", [5] = "SP_FROST", [6] = "SP_SHADOW", [7] = "SP_ARCANE" }) do
			if sch[school] then cur[code] = sch[school] - base end
		end
	end
	Try("HEAL", function() return GetSpellBonusHealing() end)
	Try("ARMOR", function() return select(2, UnitArmor("player")) end)
	-- DPS da arma principal (o que a dica dela diz)
	Try("DPS", function()
		local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
		local link = EquippedLink(16)
		local st = fn and link and fn(link)
		if type(st) ~= "table" then return 0 end
		for k, v in pairs(st) do
			if type(k) == "string" and StatCode(k) == "DPS" then return Plain(v, "number") end
		end
		return 0
	end)
	-- DPS dos golpes brancos que o jogo mostra na ficha (média do dano ÷ velocidade)
	Try("MELEE", function()
		local lo, hi = UnitDamage("player")
		local spd = UnitAttackSpeed("player")
		lo, hi, spd = Plain(lo, "number"), Plain(hi, "number"), Plain(spd, "number")
		if lo and hi and spd and spd > 0 then return (lo + hi) / 2 / spd end
	end)
	-- o que o jogo não informa direto (índices, Defesa, mana a cada 5 s...): a soma das peças vestidas
	local GEAR = { CRIT = 1, HIT = 1, HASTE = 1, MASTERY = 1, VERS = 1, MP5 = 1, DEF = 1, DODGE = 1, PARRY = 1, BLOCK = 1, BLOCKV = 1 }
	local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
	local gear = {}
	for _, slot in ipairs(EQ_SLOTS) do
		local link = fn and EquippedLink(slot)
		local ok, st = false, nil
		if link then ok, st = pcall(fn, link) end
		if ok and type(st) == "table" then
			for k, v in pairs(st) do
				local code = type(k) == "string" and StatCode(k)
				local n = Plain(v, "number")
				if code and n and GEAR[code] then gear[code] = (gear[code] or 0) + n end
			end
		end
	end
	for code in pairs(GEAR) do
		if cur[code] == nil then cur[code] = gear[code] or 0 end
	end
	return cur
end

-- (as contas das linhas do quadro numa tabela só: o arquivo já está no limite de locais)
local SK = {}
-- DPS corpo a corpo = (DPS da arma + poder de ataque ÷ 14) × o bônus de dano do personagem.
-- 14 é a regra do Forever (código da ficha do jogo); o bônus (talentos, encantamento da arma...)
-- sai da comparação com o dano que o jogo mostra na ficha. Sem esse número: sem bônus.
function SK.Mult(cur)
	local base = (cur.DPS or 0) + (cur.AP or 0) / 14
	if cur.MELEE and not cur.meleeEst and base > 0 then
		local m = cur.MELEE / base
		if m >= 0.5 and m <= 3 then return m, true end
	end
	return 1, false
end
-- a linha "DPS corpo a corpo": só para quem bate com a arma
function SK.MeleeRole()
	local _, class = UnitClass("player")
	local role = M.Role and M.Role() or "str"
	return class ~= "HUNTER" and role ~= "caster" and role ~= "healer"
end
function SK.AddMelee(d, cur)
	-- o jogo não disse o dano: estima pela regra clássica
	if not cur.MELEE and cur.DPS and cur.DPS > 0 and cur.AP then
		cur.MELEE, cur.meleeEst = cur.DPS + cur.AP / 14, true
	end
	if cur.MELEE and SK.MeleeRole() then
		d.MELEE = SK.Mult(cur) * ((d.DPS or 0) + (d.AP or 0) / 14)
	else
		cur.MELEE = nil
	end
end
-- as linhas de cada seção (Ataque: + "DPS corpo a corpo" logo depois do DPS da arma)
function SK.SecKeys(sec)
	if sec[2][1] ~= "AP" then return sec[2] end
	if not sec.plus then
		sec.plus = {}
		for _, k in ipairs(sec[2]) do sec.plus[#sec.plus + 1] = k end
		sec.plus[#sec.plus + 1] = "MELEE"
	end
	return sec.plus
end
-- quanto precisa mudar para pintar de verde/vermelho (DPS: décimos contam)
function SK.Eps(key) return (key == "DPS" or key == "MELEE") and 0.05 or 0.5 end

-- o número da linha (DPS com uma casa: "43,9")
function SK.NumK(key, v)
	if key ~= "DPS" and key ~= "MELEE" then return Num(v) end
	local s = string.format("%.1f", math.floor(math.abs(v) * 10 + 0.5) / 10)
	if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	return (v < 0 and "-" or "") .. s
end

-- a diferença entre parênteses ("(+12)"; DPS corpo a corpo em %: "(+4,9%)")
function SK.DiffText(key, c, dv)
	if key == "MELEE" and c and c > 0 then return "(" .. GainText({ gain = dv / c * 100 }) .. ")" end
	return "(" .. (dv > 0 and "+" or "") .. SK.NumK(key, dv) .. ")"
end

-- o que vem por consequência (aproximado: regras clássicas)
local function Derive(d, class)
	if not class then class = select(2, UnitClass("player")) end
	local derived = {
		HP = (d.STA or 0) * 10,
		MANA = (d.INT or 0) * 15,
		AP = (d.AP or 0) + (d.STR or 0) * (AP_STR[class] or 1) + (d.AGI or 0) * (AP_AGI[class] or 0),
		HEAL = (d.HEAL or 0) + (d.SP or 0),
		ARMOR = (d.ARMOR or 0) + (d.AGI or 0) * 2,
	}
	for k, v in pairs(derived) do d[k] = v end
	return d
end

M.Derive = Derive

-- o que muda: soma dos atributos das peças novas menos as que saem
function M.Project(res)
	local _, class = UnitClass("player")
	local d, used = {}, {}
	local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
	local function Add(link, sign, slot)
		if not (link and fn) then return end
		local ok, st = pcall(fn, link)
		if not ok or type(st) ~= "table" then return end
		st = M.FixStats(st)
		for k, v in pairs(st) do
			local n = Plain(v, "number")
			local code = type(k) == "string" and StatCode(k)
			if code == "DPS" and slot ~= 16 then code = nil end -- (DPS: só o da arma principal)
			if n and code then d[code] = (d[code] or 0) + sign * n end
		end
	end
	local gain, on16, on17, two16 = 0, false, false, false
	for _, slot in ipairs(SLOT_ORDER) do
		local s = res.bySlot[slot]
		if s and s.list[1] then
			local n = #s.list
			local def = s.off and 0 or math.min(s.def or 1, n)
			local k = (not res.noPick and pick[slot]) or def
			if k > n then
				k = def
				if not res.noPick then pick[slot] = nil end
			end
			local it = k > 0 and s.list[k] or nil
			if slot == 17 and two16 then it = nil end -- (arma de duas mãos na conta: a outra mão fica vazia)
			used[#used + 1] = { slot = slot, k = k, n = n, it = it or s.list[1], on = it ~= nil }
			if it then
				gain = gain + (it.gain or 0)
				Add(it.info.link, 1, slot)
				Add(EquippedLink(it.vs), -1, it.vs)
				-- arma de duas mãos: sai também o que está na outra mão
				if it.info.loc == "INVTYPE_2HWEAPON" then Add(EquippedLink(17), -1, 17) end
				if slot == 16 then on16, two16 = true, it.info.loc == "INVTYPE_2HWEAPON" elseif slot == 17 then on17 = true end
			end
		end
	end
	-- modos de uma mão: sai a sua arma de duas mãos (uma vez) e a peça de outro tipo da mão secundária
	local wx, total = res.wx, res.charScore or 0
	if wx and total > 0 then
		if wx.split and (on16 or on17) and not two16 then
			gain = gain - (res.eq16 or 0) / total * 100
			if not on16 then Add(EquippedLink(16), -1, 16) end
		end
		if wx.ohLost and on17 then gain = gain - (res.eq17 or 0) / total * 100 end
	end
	Derive(d)
	return d, used, gain
end

-- a dica detalhada (as mesmas seções e contas do quadro de atributos):
-- raw = { [código] = diferença } dos itens; mostra agora › com os itens
function M.StatTipFull(raw)
	local d = {}
	for k, v in pairs(raw or {}) do d[k] = v end
	Derive(d)
	local cur = Current()
	SK.AddMelee(d, cur)
	GameTooltip:AddDoubleLine(" ", L.UP_ST_NOW .. "  ›  " .. L.UP_ST_WITH, 1, 1, 1, 0.6, 0.6, 0.6)
	for _, sec in ipairs(STAT_SECTIONS) do
		local shown = {}
		for _, key in ipairs(SK.SecKeys(sec)) do
			local dv = d[key] or 0
			if (ALWAYS[key] and cur[key]) or cur[key] and dv ~= 0 or math.abs(dv) >= 0.5 then
				if not (key == "MANA" and not cur.MANA) then shown[#shown + 1] = key end
			end
		end
		if #shown > 0 then
			GameTooltip:AddLine(sec[1], 1, 0.82, 0.2)
			for _, key in ipairs(shown) do
				local dv = d[key] or 0
				local c = cur[key]
				local up, down = dv >= SK.Eps(key), dv <= -SK.Eps(key)
				local col = up and "|cff59f259" or down and "|cffff6060" or "|cffd8d0c0"
				local delta = (up or down) and ("  " .. col .. SK.DiffText(key, c, dv) .. "|r") or ""
				local right = c and ("|cff9a8f7a" .. SK.NumK(key, c) .. "  ›|r  " .. col .. SK.NumK(key, c + dv) .. "|r" .. delta)
					or (col .. (up and "+" or "") .. SK.NumK(key, dv) .. "|r")
				GameTooltip:AddDoubleLine("   " .. L["UP_ST_" .. key], right, 0.85, 0.85, 0.85, 1, 1, 1)
			end
		end
	end
end

local function StatRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(18)
	r.name = UI.Label(r, "", "GameFontNormalSmall", C.gold)
	r.name:SetPoint("LEFT", 8, 0)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	-- colunas de largura fixa: agora | › | com os itens | (diferença)
	r.diff = UI.Label(r, "", "GameFontNormalSmall")
	r.diff:SetPoint("RIGHT", -4, 0)
	r.diff:SetWidth(58)
	r.diff:SetJustifyH("RIGHT")
	r.new = UI.Label(r, "", "GameFontHighlight")
	r.new:SetPoint("RIGHT", -66, 0)
	r.new:SetWidth(60)
	r.new:SetJustifyH("RIGHT")
	r.arrow = UI.Label(r, "›", "GameFontDisableSmall", C.muted)
	r.arrow:SetPoint("RIGHT", -132, 0)
	r.cur = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.cur:SetPoint("RIGHT", -146, 0)
	r.cur:SetWidth(46)
	r.cur:SetJustifyH("RIGHT")
	-- (o nome acaba antes da coluna "agora": nome comprido corta em vez de ficar por cima)
	r.name:SetPoint("RIGHT", r.cur, "LEFT", -4, 0)
	r:SetScript("OnEnter", function(self)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.name:GetText() or "", 1, 0.82, 0.2)
		GameTooltip:AddLine(self.tip, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:EnableMouse(false)
	return r
end

local function StatHead(parent)
	local h = CreateFrame("Frame", nil, parent)
	h:SetHeight(22)
	h.band = h:CreateTexture(nil, "BACKGROUND")
	h.band:SetAllPoints()
	h.band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
	h.line = h:CreateTexture(nil, "BORDER")
	h.line:SetPoint("BOTTOMLEFT")
	h.line:SetPoint("BOTTOMRIGHT")
	h.line:SetHeight(1)
	h.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	h.text = UI.Label(h, "", "GameFontNormal", C.gold)
	h.text:SetPoint("CENTER")
	return h
end

M.StatHead = StatHead

-- desenha a visão "Como ficaria"; devolve a altura usada
local function PaintStats(res, side)
	local v = panel.stats
	v:Show()
	local d, used, gain = M.Project(res)
	local cur = Current()
	SK.AddMelee(d, cur)
	local y = 0
	-- o resumo de cima passa a ser o das peças escolhidas
	if not side then
		-- (pode ficar negativo: trocar a duas mãos por uma mão + escudo às vezes piora)
		panel.sum:SetText(math.abs(gain) >= 0.05 and string.format(L.UP_SUM_PICK, (gain > 0 and "|cff59f259" or "|cffff6060")
			.. GainText({ gain = gain }) .. "|r") or "")
	end
	-- os itens da conta: clique troca pela próxima opção, botão direito tira/põe
	v.icons = v.icons or {}
	for i, u in ipairs(used) do
		local it = u.it
		local b = v.icons[i]
		if not b then
			b = CreateFrame("Button", nil, v)
			b:SetSize(26, 26)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetAllPoints()
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.off = b:CreateTexture(nil, "OVERLAY")
			b.off:SetAllPoints()
			b.off:SetColorTexture(0, 0, 0, 0.65)
			-- "2/3": qual das opções está na conta
			b.num = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			pcall(function()
				local f = b.num:GetFont()
				if f then b.num:SetFont(f, 9, "OUTLINE") end
			end)
			b.num:SetPoint("BOTTOMRIGHT", 1, -1)
			b.num:SetTextColor(1, 1, 1)
			b.lock = b:CreateTexture(nil, "OVERLAY", nil, 2)
			b.lock:SetSize(11, 11)
			b.lock:SetPoint("TOPLEFT", -2, 2)
			M.LockTexture(b.lock)
			b.lock:SetVertexColor(1, 0.82, 0.3)
			b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			b:SetScript("OnClick", function(self, button)
				local u2 = self.u
				if not u2 or self.hunt then return end
				-- ciclo 1 › 2 › ... › n › fora da conta (0) › 1; esquerdo avança, direito volta
				local nxt
				if button == "RightButton" then
					nxt = u2.k == 0 and u2.n or (u2.k - 1)
				else
					nxt = u2.k == 0 and 1 or (u2.k < u2.n and u2.k + 1 or 0)
				end
				local s2 = M.last and M.last.bySlot and M.last.bySlot[u2.slot]
				local def = (s2 and s2.off) and 0 or (s2 and s2.def) or 1
				pick[u2.slot] = nxt ~= def and nxt or nil
				M.Paint(true)
				if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
			end)
			b:SetScript("OnEnter", function(self)
				local u2 = self.u
				if not u2 then return end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				pcall(GameTooltip.SetHyperlink, GameTooltip, u2.it.info.link)
				GameTooltip:AddLine(" ")
				if self.hunt then
					if u2.it.where then GameTooltip:AddLine(u2.it.where, 1, 0.82, 0.4, true) end
					GameTooltip:Show()
					return
				end
				if u2.on then
					GameTooltip:AddLine(string.format(L.UP_ST_OPT, u2.k, u2.n, SlotName(u2.slot), GainText(u2.it.pair and { gain = u2.it.pair } or u2.it)), 0.4, 1, 0.4, true)
					GameTooltip:AddLine(u2.it.where, 1, 0.82, 0.4, true)
				else
					GameTooltip:AddLine(string.format(L.UP_ST_NONE, SlotName(u2.slot)), 1, 0.5, 0.4, true)
				end
				GameTooltip:AddLine(L.UP_ST_CLICK, 0.6, 0.6, 0.6, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			v.icons[i] = b
		end
		b.u = u
		b.hunt = res.noPick
		b.icon:SetTexture(it.info.icon or 134400)
		pcall(b.icon.SetDesaturated, b.icon, not u.on)
		b.off:SetShown(not u.on)
		b.num:SetText((u.on and u.n > 1) and (u.k .. "/" .. u.n) or "")
		b.lock:SetShown(u.on and it.locked == true)
		local perRow = math.max(1, math.floor((v:GetWidth() or 400) / 29))
		local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", v, "TOPLEFT", 2 + col * 29, -(2 + row * 29))
		b:Show()
	end
	for i = #used + 1, #v.icons do v.icons[i]:Hide() end
	local perRow = math.max(1, math.floor((v:GetWidth() or 400) / 29))
	y = #used > 0 and (math.ceil(#used / perRow) * 29 + 4) or 0
	v.hint = v.hint or UI.Label(v, L.UP_ST_HINT, "GameFontDisableSmall", C.muted)
	v.hint:ClearAllPoints()
	v.hint:SetPoint("TOPLEFT", v, "TOPLEFT", 2, -y)
	-- (na Lista os ícones são só para consulta: sem dica de clique nem cadeados)
	v.hint:SetShown(#used > 0 and not res.noPick)
	local nLock = res.noPick and 0 or M.LockCount()
	if not v.unlock then
		v.unlock = CreateFrame("Button", nil, v)
		v.unlock:SetHeight(14)
		v.unlock.text = UI.Label(v.unlock, "", "GameFontNormalSmall", C.gold)
		v.unlock.text:SetPoint("RIGHT")
		v.unlock.tex = v.unlock:CreateTexture(nil, "ARTWORK")
		v.unlock.tex:SetSize(11, 11)
		v.unlock.tex:SetPoint("RIGHT", v.unlock.text, "LEFT", -3, 0)
		M.LockTexture(v.unlock.tex)
		v.unlock.tex:SetVertexColor(1, 0.82, 0.3)
		v.unlock:SetScript("OnClick", function()
			M.UnlockAll()
			M.Dirty()
			M.Paint()
		end)
		v.unlock:SetScript("OnEnter", function(self)
			self.text:SetTextColor(1, 1, 1)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.UP_LOCK_ALL_T, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.UP_LOCK_ALL_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		v.unlock:SetScript("OnLeave", function(self)
			self.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			GameTooltip:Hide()
		end)
	end
	v.unlock.text:SetText(string.format(L.UP_LOCK_ALL, nLock))
	v.unlock:SetWidth((v.unlock.text:GetStringWidth() or 80) + 16)
	v.unlock:SetShown(nLock > 0)
	-- a dica usa a largura toda e quebra em 2 linhas em vez de cortar
	local vw = v:GetWidth() or 300
	v.hint:SetWidth(math.max(80, vw - 4))
	v.hint:SetJustifyH("LEFT")
	v.hint:SetWordWrap(true)
	if #used > 0 and not res.noPick then y = y + math.max(16, math.ceil(v.hint:GetStringHeight() or 12) + 4) end
	-- "Soltar fixadas" vai à esquerda da linha "agora › com os itens";
	-- se não couber (texto longo, painel estreito), ganha uma linha só dele
	if nLock > 0 then
		v.unlock:ClearAllPoints()
		v.unlock:SetPoint("TOPLEFT", v, "TOPLEFT", -2, -y)
		local free = vw - 146 - (v.colNow and v.colNow:GetStringWidth() or 40) - 10
		if (v.unlock:GetWidth() or 0) > free then y = y + 16 end
	end
	-- colunas: Agora › Com os itens  (diferença)
	v.colNow = v.colNow or UI.Label(v, L.UP_ST_NOW, "GameFontDisableSmall", C.muted)
	v.colNow:ClearAllPoints()
	v.colNow:SetPoint("TOPRIGHT", v, "TOPRIGHT", -146, -y)
	v.colNew = v.colNew or UI.Label(v, L.UP_ST_WITH, "GameFontDisableSmall", C.muted)
	v.colNew:ClearAllPoints()
	v.colNew:SetPoint("TOPRIGHT", v, "TOPRIGHT", -66, -y)
	y = y + 16
	v.heads, v.rows = v.heads or {}, v.rows or {}
	local nh, nr = 0, 0
	for _, sec in ipairs(STAT_SECTIONS) do
		local shown = {}
		for _, key in ipairs(SK.SecKeys(sec)) do
			local dv = d[key] or 0
			if (ALWAYS[key] and cur[key]) or cur[key] and dv ~= 0 or math.abs(dv) >= 0.5 then
				if not (key == "MANA" and not cur.MANA) then shown[#shown + 1] = key end
			end
		end
		if #shown > 0 then
			nh = nh + 1
			local h = v.heads[nh] or StatHead(v)
			v.heads[nh] = h
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -y)
			h:SetPoint("TOPRIGHT", v, "TOPRIGHT", 0, -y)
			h.text:SetText(sec[1])
			h:Show()
			y = y + 24
			for _, key in ipairs(shown) do
				nr = nr + 1
				local r = v.rows[nr] or StatRow(v)
				v.rows[nr] = r
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -y)
				r:SetPoint("TOPRIGHT", v, "TOPRIGHT", 0, -y)
				r.name:SetText(L["UP_ST_" .. key])
				local dv = d[key] or 0
				local c = cur[key]
				r.cur:SetText(c and SK.NumK(key, c) or "—")
				local up = dv >= SK.Eps(key)
				local down = dv <= -SK.Eps(key)
				local col = up and "|cff59f259" or down and "|cffff6060" or "|cffd8d0c0"
				r.new:SetText(c and (col .. SK.NumK(key, c + dv) .. "|r") or (col .. (up and "+" or "") .. SK.NumK(key, dv) .. "|r"))
				r.diff:SetText((up or down) and (col .. SK.DiffText(key, c, dv) .. "|r") or "")
				-- (DPS corpo a corpo: a dica explica a conta)
				if key == "MELEE" then
					local m, measured = SK.Mult(cur)
					local ms = string.format("%.2f", m)
					if L.DECIMAL == "," then ms = ms:gsub("%.", ",") end
					r.tip = string.format(L.UP_ST_MELEE_TT, measured and string.format(L.UP_ST_MELEE_GAME, ms) or L.UP_ST_MELEE_RULE)
				else
					r.tip = nil
				end
				r:EnableMouse(r.tip ~= nil)
				r:Show()
				y = y + 18
			end
			y = y + 4
		end
	end
	for i = nh + 1, #v.heads do v.heads[i]:Hide() end
	for i = nr + 1, #v.rows do v.rows[i]:Hide() end
	v.note = v.note or UI.Label(v, L.UP_ST_NOTE, "GameFontDisableSmall", C.muted)
	v.note:ClearAllPoints()
	v.note:SetPoint("TOPLEFT", v, "TOPLEFT", 2, -y)
	v.note:SetPoint("RIGHT", v, "RIGHT", -2, 0)
	v.note:SetJustifyH("LEFT")
	return y + 30
end

-- layoutOnly: só redesenha (rolar, esticar) com a conta que já tem
-- o "atributos ›" do resumo: list = { { nome, valor }, ... } (nil = some)
-- o que muda a conta (sem nada disso mudar e sem evento novo, a última conta vale)
local function ComputeKey()
	local d = D()
	return table.concat({ panel.embedded and "ah" or "-", tostring(d.filter), tostring(d.role), tostring(d.armorMode), tostring(d.weapons), tostring(d.ahead),
		tostring(d.perSlot), tostring(d.minTotal), tostring(d.rich), tostring(d.budget), tostring(d.spend), tostring(d.quests),
		tostring(UnitLevel and UnitLevel("player")), tostring(d.budget and GetMoney and GetMoney() or ""), tostring((select(2, MainTree()))), AF.AdvKey() }, "|")
end
function M.Paint(layoutOnly)
	if not (panel and panel:IsShown()) then return end
	local res = layoutOnly and M.last or nil
	local key = ComputeKey()
	if not res and not dirty and M.last and M.lastKey == key then res = M.last end
	if not res then
		res = M.Compute(panel.embedded and "ah" or nil, true)
		dirty = false
		M.last, M.lastKey = res, key
	end
	-- a escolha de cada parte (ícones da direita: clique troca) também manda no
	-- destaque da lista da esquerda: a linha escolhida fica verde ("ESCOLHIDA")
	for slot, sl in pairs(res.bySlot or {}) do
		local n = #(sl.list or {})
		if n > 0 then
			local def = sl.off and 0 or math.min(sl.def or 1, n)
			local k = pick[slot] or def
			local mine = pick[slot] ~= nil
			-- no leilão (e com o Filtro avançado, que muda a ordem) a que entra na conta fica marcada
			local markDef = res.filter == "ah" or res.adv
			for i, it in ipairs(sl.list) do
				it.mine = mine and i == k
				it.sel = (mine or it.fit == true or markDef) and k > 0 and i == k
				-- (com o ouro contado, ou depois de você escolher: as outras da parte ficam apagadas)
				if res.budget or mine then it.dimNow = i ~= k else it.dimNow = it.dim end
			end
		end
	end
	local _, class = UnitClass("player")
	local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class or "?"
	panel.sub:SetText(string.format(res.withAH and L.UP_SUB_AH or L.UP_SUB, cname, res.level))
	panel.role.text:SetText(RoleLabel(res))
	panel.role:SetWidth(math.max(60, (panel.role.text:GetStringWidth() or 60) + 16))
	-- na aba do leilão o X do painel fica escondido: a fileira de cima encosta na mesma margem de Itens / Lista
	panel.role:ClearAllPoints()
	if panel.embedded then
		panel.role:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -6)
	else
		panel.role:SetPoint("TOPRIGHT", panel.close, "TOPLEFT", -6, 0)
	end
	if panel.wpn then
		local wm = WeaponMode(class, res.role)
		panel.wpn:SetShown(#M.WeaponOptions(class, res.role) >= 3)
		panel.wpn.text:SetText(M.WeaponLabel(class, res.role))
		panel.wpn:SetWidth(math.max(60, (panel.wpn.text:GetStringWidth() or 60) + 16))
		if panel.wpn.edge then UI.Paint(panel.wpn.edge, wm ~= "auto" and C.gold or C.line) end
		local tc = wm ~= "auto" and C.gold or C.text
		panel.wpn.text:SetTextColor(tc[1], tc[2], tc[3])
		panel.wpn:ClearAllPoints()
		if panel.embedded and panel.views and panel.views[1] then
			-- na aba do leilão o alto já tem "Atualizar preços": fica na linha de Itens / Lista,
			-- com a mesma altura deles e centralizado na linha
			local v = panel.views[1]
			local h = v.GetHeight and v:GetHeight() or 0
			panel.wpn:SetHeight((type(h) == "number" and h > 20) and h or 20)
			panel.wpn:SetPoint("RIGHT", v, "LEFT", -6, 0)
		else
			panel.wpn:SetHeight(20)
			local a = (panel.armor and panel.armor:IsShown()) and panel.armor or panel.role
			panel.wpn:SetPoint("TOPRIGHT", a, "TOPLEFT", -6, 0)
		end
	end
	if panel.armor then
		local maxA = BestArmor(class, res.level)
		if maxA > 1 then
			local am = D().armorMode or "best"
			panel.armor.text:SetText(M.ArmorLabel(class, res.level))
			panel.armor:SetWidth(math.max(60, (panel.armor.text:GetStringWidth() or 60) + 16))
			if panel.armor.edge then UI.Paint(panel.armor.edge, am ~= "best" and C.gold or C.line) end
			local tc = am ~= "best" and C.gold or C.text
			panel.armor.text:SetTextColor(tc[1], tc[2], tc[3])
			panel.armor:Show()
		else
			panel.armor:Hide()
		end
		if panel.embedded then
			local AH = NS.Leilao
			local btn = AH and AH.ScanButton and AH.ScanButton()
			if btn then
				btn:ClearAllPoints()
				btn:SetPoint("TOPRIGHT", panel.armor:IsShown() and panel.armor or panel.role, "TOPLEFT", -10, 2)
			end
		end
	end
	for _, b in ipairs(panel.chips or {}) do b.Update() end
	if res.sumGain then
		panel.sum:SetText(string.format(L.UP_SUM, "|cff59f259" .. GainText({ gain = res.sumGain }) .. "|r"))
	else
		panel.sum:SetText("")
	end
	local view = D().view or "list"
	-- na aba do leilão (larga) a lista e os atributos ficam lado a lado
	local emb = panel.embedded
	-- a antiga aba Atributos virou a gaveta ao lado da janela ("atributos ›")
	if view == "stats" then
		view = "list"
		D().view = "list"
		if not emb then D().side = true end
	end
	-- gaveta: os atributos numa caixa colada à direita da janela (fora do leilão)
	local listy = view == "list" or view == "hunt"
	local side = not emb and D().side == true and listy and not res.noFDJ
	-- aba do leilão: em Itens os atributos ficam sempre ao lado; na Lista só
	-- quando você abre ("atributos ›"), e aí a lista encolhe para a esquerda
	local ahSide = emb and view == "hunt" and D().ahSide == true
	local split = (emb and (view == "list" or ahSide) and not res.noFDJ) or side
	panel.splitOn = split
	M.splitOn = split
	for _, b in ipairs(panel.views or {}) do b.Update() end
	-- só "Itens" e "Lista" (os atributos ficam ao lado)
	panel.views[2]:Hide()
	panel.views[1]:ClearAllPoints()
	panel.views[1]:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 76, -50)
	local hunt = view == "hunt"
	-- Filtro avançado: na linha do resumo, antes do texto (não vale para a Lista)
	if panel.advBtn then
		local a = AF.Adv()
		local n, on = AF.AdvCount(a), AF.AdvOn(a)
		local b = panel.advBtn
		b.text:SetText(n > 0 and string.format(L.UP_ADV_N, n) or L.UP_ADV)
		b:SetWidth(math.max(56, (b.text:GetStringWidth() or 40) + 18))
		UI.Paint(b.edge, on and C.gold or C.line)
		local tc = on and C.gold or C.text
		b.text:SetTextColor(tc[1], tc[2], tc[3])
		local show = not hunt and not res.noFDJ
		b:SetShown(show)
		if show then
			panel.sum:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -2)
		else
			panel.sum:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + 2, -82)
			if M.AdvHide then M.AdvHide() end
		end
	end
	if not hunt then
		huntView = nil
		if panel.huntRole then panel.huntRole:Hide() end
	end
	-- os filtros não valem para a Lista (ela é o que você escolheu) nem na
	-- aba do leilão (lá é sempre o que está à venda)
	for _, b in ipairs(panel.chips or {}) do b:SetShown(not hunt and not emb) end
	panel.build:SetShown((view == "stats" or split) and not hunt and not res.noFDJ)
	-- áreas
	local la, sa = panel.listArea, panel.statsArea
	la:ClearAllPoints()
	sa:ClearAllPoints()
	local dr = panel.drawer
	sa:SetParent(side and dr or panel.body)
	dr:SetShown(side)
	if side then
		-- à direita da janela; se passar da tela (janela já larga ou encostada
		-- no leilão), abre à esquerda
		dr:ClearAllPoints()
		local pr, sr = panel:GetRight(), UIParent and UIParent:GetRight()
		if pr and sr and pr + 304 > sr then
			dr:SetPoint("TOPRIGHT", panel, "TOPLEFT", -4, 0)
			dr:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", -4, 0)
		else
			dr:SetPoint("TOPLEFT", panel, "TOPRIGHT", 4, 0)
			dr:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", 4, 0)
		end
		la:SetAllPoints(panel.body)
		sa:SetPoint("TOPLEFT", dr, "TOPLEFT", 10, -30)
		sa:SetPoint("BOTTOMRIGHT", dr, "BOTTOMRIGHT", -8, 10)
		panel.split:Hide()
	elseif split then
		local w = panel.body:GetWidth() or 700
		if type(w) ~= "number" or w < 300 then w = 700 end
		la:SetPoint("TOPLEFT", panel.body, "TOPLEFT")
		la:SetPoint("BOTTOMLEFT", panel.body, "BOTTOMLEFT")
		la:SetWidth(math.floor(w * 0.56))
		sa:SetPoint("TOPLEFT", la, "TOPRIGHT", 14, 0)
		sa:SetPoint("BOTTOMRIGHT", panel.body, "BOTTOMRIGHT")
		panel.split:ClearAllPoints()
		panel.split:SetPoint("TOPLEFT", la, "TOPRIGHT", 7, 0)
		panel.split:SetPoint("BOTTOMLEFT", la, "BOTTOMRIGHT", 7, 0)
		panel.split:Show()
	else
		la:SetAllPoints(panel.body)
		sa:SetAllPoints(panel.body)
		panel.split:Hide()
	end
	panel.clear:SetShown(hunt and #HuntStore().items > 0)
	panel.bar:SetShown(false)
	panel.foot:SetPoint("RIGHT", panel, "RIGHT", (panel.build:IsShown() or panel.clear:IsShown()) and -PAD - 130 or -PAD - 16, 0)
	-- filtro Leilão: limite de preço e ordem; o resumo vira "10 itens por 36 ouro"
	local ahCtl = (res.filter == "ah") and view == "list" and not res.noFDJ
	panel.spend:SetShown(ahCtl and res.budget ~= nil)
	panel.richBtn:SetShown(ahCtl)
	panel.sum:SetPoint("RIGHT", panel, "RIGHT", ahCtl and (-PAD - 196) or -PAD, 0)
	local more = panel.sumMore
	more:SetShown((emb and view == "hunt" or not emb and listy) and not res.noFDJ)
	more.text:SetText((side or ahSide) and L.UP_SUM_LESS or L.UP_SUM_MORE)
	more:SetWidth(math.max(60, (more.text:GetStringWidth() or 60) + 6))
	more:ClearAllPoints()
	more:SetPoint("TOPRIGHT", panel, "TOPRIGHT", ahCtl and (-PAD - 196) or (-PAD - 2), -80)
	if more:IsShown() then panel.sum:SetPoint("RIGHT", more, "LEFT", -8, 0) end
	if ahCtl then
		local eb = panel.spend.edit
		if not eb:HasFocus() then
			local sp = tonumber(D().spend) or 0
			eb:SetText(sp > 0 and tostring(sp) or "")
			panel.spend.hint:SetShown(sp <= 0)
		end
		panel.richBtn.text:SetText(D().rich and L.UP_RICH_ON or (D().budget and L.UP_BUDGET or L.UP_RICH_OFF))
		local AH = NS.Leilao
		-- o total segue a escolha de cada parte (ícones da direita), não só a conta automática
		local selN, selPrice, anyPick = 0, 0, next(pick) ~= nil
		if anyPick then
			for slot, sl in pairs(res.bySlot or {}) do
				local n = #(sl.list or {})
				local def = sl.off and 0 or math.min(sl.def or 1, n)
				local it = sl.list and sl.list[pick[slot] or def]
				if it and it.buy and it.price then selN, selPrice = selN + 1, selPrice + it.price end
			end
		end
		local sumN = anyPick and selN or (res.sumN or 0)
		local sumPrice = anyPick and selPrice or (res.sumPrice or 0)
		if res.budget then
			panel.sum:SetText(sumN > 0
				-- o total em vermelho: passa do ouro que você tem agora
				and string.format(L.UP_BUDGET_SUM, sumN,
					(res.money and sumPrice > res.money) and ("|cffff6060" .. AH.Money(sumPrice) .. "|r") or AH.Money(sumPrice),
					AH.Money(res.budget))
				or string.format(L.UP_BUDGET_NONE, AH.Money(res.budget)))
		else
			panel.sum:SetText(sumN > 0 and string.format(L.UP_AH_SUM, sumN, AH.Money(sumPrice)) or "")
		end
	end
	-- lado a lado: os atributos (com rolagem própria) à direita da lista
	if split then
		-- na Lista: as peças que faltam pegar
		local h = PaintStats(hunt and M.HuntRes() or res, true)
		local sh = sa:GetHeight() or 300
		if type(sh) ~= "number" or sh <= 0 then sh = 300 end
		local smax = math.max(0, math.floor(h - sh + 0.5))
		panel.soff = math.max(0, math.min(panel.soff or 0, smax))
		local ssb = panel.sscroll
		ssb.maxOff, ssb.trackH = smax, sh
		ssb:SetShown(smax > 0)
		if smax > 0 then
			local th = math.max(24, math.floor(sh * sh / math.max(1, h)))
			local ty = math.floor((sh - th) * panel.soff / smax + 0.5)
			ssb.thumb:SetHeight(th)
			ssb.thumb:ClearAllPoints()
			ssb.thumb:SetPoint("TOPLEFT", ssb, "TOPLEFT", 0, -ty)
			ssb.thumb:SetPoint("TOPRIGHT", ssb, "TOPRIGHT", 0, -ty)
			ssb.thumbH = th
		end
		panel.stats:ClearAllPoints()
		panel.stats:SetPoint("TOPLEFT", sa, "TOPLEFT", 0, panel.soff)
		panel.stats:SetPoint("TOPRIGHT", sa, "TOPRIGHT", smax > 0 and -12 or 0, panel.soff)
		panel.stats:SetHeight(math.max(1, h))
	else
		if panel.sscroll then panel.sscroll:Hide() end
	end
	if view == "stats" and not res.noFDJ then
		-- visão "Como ficaria": esconde a lista
		for _, r in ipairs(panel.rows) do r:Hide() end
		for _, r in ipairs(panel.hrows) do r:Hide() end
		panel.scroll:Hide()
		panel.msg:SetText("")
		local h = PaintStats(res)
		local maxH = tonumber(D().h) or 0
		if maxH <= 0 then maxH = 2000 end
		if not panel.sizing and not panel.embedded then panel:SetHeight(math.max(MIN_H, math.min(maxH, BODY_TOP + BODY_BOTTOM + h))) end
		-- não coube (janela do leilão, ou altura escolhida): rola de 20 em 20
		local bodyH = (panel:GetHeight() or maxH) - BODY_TOP - BODY_BOTTOM
		local maxOff = math.max(0, math.ceil((h - bodyH) / 20))
		offset = math.max(0, math.min(offset, maxOff))
		local sb = panel.scroll
		sb:SetShown(maxOff > 0)
		local fit = math.max(1, math.floor(bodyH / 20))
		sb.maxOff, sb.fit, sb.trackH = maxOff, fit, bodyH
		if maxOff > 0 then
			local th = math.max(24, math.floor(bodyH * bodyH / math.max(1, h)))
			local ty = math.floor((bodyH - th) * offset / maxOff + 0.5)
			sb.thumb:SetHeight(th)
			sb.thumb:ClearAllPoints()
			sb.thumb:SetPoint("TOPLEFT", sb, "TOPLEFT", 0, -ty)
			sb.thumb:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 0, -ty)
			sb.thumbY, sb.thumbH = ty, th
		end
		panel.stats:ClearAllPoints()
		panel.stats:SetPoint("TOPLEFT", panel.statsArea, "TOPLEFT", 0, offset * 20)
		panel.stats:SetPoint("TOPRIGHT", panel.statsArea, "TOPRIGHT", maxOff > 0 and -12 or 0, offset * 20)
		panel.stats:SetHeight(math.max(1, h))
		panel.foot:SetText(string.format(L.UP_FOOT, res.total or 0))
		return
	end
	if panel.stats and not split then panel.stats:Hide() end
	local lines = {}
	panel.slotLine = {}
	local hdone, htotal, ahSum, ahN, swN, swSave = 0, 0, 0, 0, 0, 0
	if hunt then
		lines, hdone, htotal, ahSum, ahN, swN, swSave = HuntLines()
		M.PaintHuntRole()
		if htotal > 0 then
			-- com as abinhas das listas ao lado, o resumo fica curto e para antes delas
			local roles = panel.huntRole and panel.huntRole:IsShown()
			if roles then
				panel.sum:SetPoint("RIGHT", panel.huntRole.label, "LEFT", -10, 0)
				panel.sum:SetWordWrap(false)
			end
			panel.sum:SetText(string.format(roles and L.UP_H_SUM_SHORT or L.UP_H_SUM, hdone, htotal))
			panel.bar:SetShown(true)
			panel.bar:ClearAllPoints()
			if more:IsShown() then
				panel.bar:SetWidth(60)
				panel.bar:SetPoint("RIGHT", more, "LEFT", -10, 0)
			else
				panel.bar:SetWidth(120)
				panel.bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -85)
			end
			local w = panel.bar:GetWidth() or 120
			panel.bar.fill:SetWidth(math.max(1, w * hdone / htotal))
		else
			panel.sum:SetText("")
		end
	else
		for _, slot in ipairs(SLOT_ORDER) do
			local s = res.bySlot[slot]
			if s then
				lines[#lines + 1] = { slot = slot, s = s }
				panel.slotLine[slot] = #lines
				for _, it in ipairs(s.list) do lines[#lines + 1] = { item = it } end
			elseif res.over and res.over[slot] then
				lines[#lines + 1] = { slot = slot, s = { over = res.over[slot], gold = res.budget ~= nil } }
			end
		end
	end
	local function LineH(ln) return ln.h or (ln.item and ROW_H or HEAD_H) end
	-- altura: até o tamanho escolhido (ou o da janela do personagem), mas
	-- encolhe quando a lista é curta (sem espaço vazio embaixo)
	local contentH = 0
	for _, ln in ipairs(lines) do contentH = contentH + LineH(ln) end
	if #lines == 0 then contentH = 60 end
	local maxH = tonumber(D().h) or 0
	if maxH <= 0 then
		local cf = rawget(_G, "CharacterFrame")
		maxH = cf and cf:GetHeight() or 470
		if type(maxH) ~= "number" or maxH < 300 then maxH = 470 end
	end
	local chrome = BODY_TOP + BODY_BOTTOM
	if not panel.sizing and not panel.embedded then panel:SetHeight(math.max(MIN_H, math.min(maxH, chrome + contentH + 4))) end
	local bodyH = (panel:GetHeight() or maxH) - chrome
	-- até onde dá para rolar: as últimas linhas que cabem inteiras
	local fit, acc = 0, 0
	for i = #lines, 1, -1 do
		acc = acc + LineH(lines[i])
		if acc > bodyH then break end
		fit = fit + 1
	end
	local maxOff = math.max(0, #lines - fit)
	offset = math.max(0, math.min(offset, maxOff))
	local sb = panel.scroll
	local scrolls = maxOff > 0
	sb:SetShown(scrolls)
	sb.maxOff, sb.fit, sb.trackH = maxOff, fit, bodyH
	if scrolls then
		-- a barra só MOSTRA onde a lista está (quem manda é o offset)
		local th = math.max(24, math.floor(bodyH * fit / math.max(1, #lines)))
		local ty = math.floor((bodyH - th) * offset / maxOff + 0.5)
		sb.thumb:SetHeight(th)
		sb.thumb:ClearAllPoints()
		sb.thumb:SetPoint("TOPLEFT", sb, "TOPLEFT", 0, -ty)
		sb.thumb:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 0, -ty)
		sb.thumbY, sb.thumbH = ty, th
	end
	local rightPad = scrolls and -12 or 0
	local y, n, nh = 0, 0, 0
	local nav = HasQuestie()
	for i = offset + 1, #lines do
		local ln = lines[i]
		local h = LineH(ln)
		if y + h > bodyH then break end
		local r
		if hunt then
			nh = nh + 1
			r = panel.hrows[nh] or NewHuntRow(panel.body)
			panel.hrows[nh] = r
		else
			n = n + 1
			r = panel.rows[n] or NewRow(panel.body)
			panel.rows[n] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", panel.listArea, "TOPLEFT", 0, -y)
		r:SetPoint("TOPRIGHT", panel.listArea, "TOPRIGHT", rightPad, -y)
		if r.sep then r.sep:Hide() end
		if ln.hdone then PaintHuntDone(r, ln.hdone)
		elseif ln.hhead then PaintHuntHead(r, ln.hhead, nav)
		elseif ln.hitem then PaintHuntItem(r, ln.hitem, nav)
		elseif ln.hswap then PaintHuntSwap(r, ln.hswap)
		elseif ln.hsum then PaintHuntSum(r, ln.hsum)
		elseif ln.item then PaintItem(r, ln.item, res.level)
		else PaintHeader(r, ln.slot, ln.s) end
		y = y + h
	end
	for i = n + 1, #panel.rows do panel.rows[i]:Hide() end
	for i = nh + 1, #panel.hrows do panel.hrows[i]:Hide() end
	panel.lineCount = #lines
	if hunt then
		local other = #lines == 0 and M.OtherListsText() or nil
		panel.msg:SetText(#lines == 0 and (L.UP_H_EMPTY .. (other and ("\n\n" .. other) or "")) or "")
		local money = ahN > 0 and NS.Leilao and NS.Leilao.Money and NS.Leilao.Money(ahSum)
		local foot = money and string.format(L.UP_H_AH, ahN, money) or ""
		if (swN or 0) > 0 then
			foot = foot .. string.format(swN == 1 and L.UP_SW_ONE or L.UP_SW_MANY, swN)
				.. (swSave > 0 and string.format(L.UP_SW_SAVEFOOT, NS.Leilao.Money(swSave)) or "")
		end
		panel.foot:SetText(foot)
		return
	end
	local msg
	if res.noFDJ then
		msg = L.UP_NO_FDJ
	elseif #lines == 0 and res.adv and (res.loading or 0) == 0 then
		msg = L.UP_ADV_EMPTY
	elseif #lines == 0 then
		msg = (res.loading or 0) > 0 and string.format(L.UP_LOADING, res.loading)
			or (res.filter == "ah" and ((res.ahGear or 0) > 0 and L.UP_AH_EMPTY or L.UP_AH_NOSCAN))
			or (res.filter ~= "all" and L.UP_FILTER_EMPTY) or L.UP_NOTHING
	end
	panel.msg:SetText(msg or "")
	local foot = {}
	if (res.loading or 0) > 0 and #lines > 0 then foot[#foot + 1] = string.format(L.UP_LOADING, res.loading) end
	local advTxt = res.adv and AF.AdvSummary(AF.Adv()) or ""
	if advTxt ~= "" then
		foot[#foot + 1] = string.format(L.UP_ADV_FOOT, advTxt)
	elseif #res.none > 0 and #lines > 0 and res.filter == "all" then
		foot[#foot + 1] = string.format(L.UP_NONE, table.concat(res.none, ", "))
	end
	if res.filter == "ah" and (res.ahGear or 0) > 0 then
		local AH = NS.Leilao
		foot[#foot + 1] = string.format(L.UP_AH_FOOT, res.ahGear, AH and AH.Ago and AH.Ago(res.ahTime) or "?")
	elseif not res.noFDJ then
		foot[#foot + 1] = string.format(L.UP_FOOT, res.total or 0)
	end
	panel.foot:SetText(table.concat(foot, "\n"))
end

-- as abas do lado direito da janela do personagem (as do jogo têm nome
-- CharacterFrameTab1, 2...; no Forever ficam em pé, encostadas na borda)
local function SideTabs(cf)
	local right = cf.GetRight and cf:GetRight()
	local out, seen = {}, {}
	if not right then return out end
	local cTop, cBot = cf:GetTop(), cf:GetBottom()
	local function Try(ch)
		if not ch or seen[ch] or ch == tab or ch == panel or ch == cf then return end
		seen[ch] = true
		-- os botões da própria Engenhoca não são abas do jogo: contar com eles
		-- prenderia um no outro (o jogo recusa e os dois somem)
		local nm = ch.GetName and ch:GetName()
		if type(nm) == "string" and nm:find("^Engenhoca") then return end
		if not (ch.IsShown and ch:IsShown() and ch.GetLeft) then return end
		local l, r, t, b = ch:GetLeft(), ch:GetRight(), ch:GetTop(), ch:GetBottom()
		if not (l and r and t and b) then return end
		local w, h = r - l, t - b
		local inside = not (cTop and cBot) or (t <= cTop + 10 and b >= cBot - 10)
		if inside and l >= right - 24 and l <= right + 24 and r > right + 12
			and w >= 20 and w <= 90 and h >= 20 and h <= 110 then
			out[#out + 1] = ch
		end
	end
	for i = 1, 12 do Try(rawget(_G, "CharacterFrameTab" .. i)) end
	local function Scan(parent, depth, maxDepth)
		for _, ch in ipairs({ parent:GetChildren() }) do
			Try(ch)
			if depth < maxDepth and ch ~= tab and ch ~= panel then Scan(ch, depth + 1, maxDepth) end
		end
	end
	pcall(Scan, cf, 0, 2)
	-- abas de outro addon, soltas na tela mas encostadas na janela
	if #out == 0 and UIParent then pcall(Scan, UIParent, 0, 0) end
	return out
end
M.SideTabs = SideTabs

local function PlacePanel()
	local cf = rawget(_G, "CharacterFrame")
	if not (panel and cf) or panel.embedded then return end
	local ahf = rawget(_G, "AuctionHouseFrame")
	if panel.host == "ah" and ahf then
		panel:ClearAllPoints()
		panel:SetPoint("TOPLEFT", ahf, "TOPRIGHT", 6, 0)
		panel:SetWidth(math.max(PANEL_W, tonumber(D().w) or PANEL_W))
		return
	end
	local far = cf:GetRight() or 0
	for _, t in ipairs(SideTabs(cf)) do far = math.max(far, t:GetRight() or far) end
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", cf, "TOPRIGHT", math.max(0, far - (cf:GetRight() or far)) + 8, 0)
	panel:SetWidth(math.max(PANEL_W, tonumber(D().w) or PANEL_W))
end

------------------------------------------------------------------------
-- Filtro avançado: o cartão que abre no botão "Filtro" (por cima da lista)
--   ATRIBUTOS  chips (clique exige); 2+ marcados: Todos / Qualquer um; cada um ganha mín. e máx.
--   ARMA       DPS mín. · Dano médio mín.      LEILÃO  Preço por peça: mín. · máx.
--   OUTROS     só conjunto · mostrar o que não melhora · ordenar
------------------------------------------------------------------------
do
	local f
	local CH, CG, HEAD = 20, 4, 48
	local Layout
	local function Refresh()
		dirty = true
		wipe(pick)
		offset = 0
		if M.Paint then M.Paint() end
		if f and f:IsShown() then Layout() end
	end
	local function Chip(parent, w, text, isOn, onClick)
		local b = UI.Button(parent, w, CH, text, "flat")
		b.text:SetFontObject("GameFontHighlightSmall")
		b:SetScript("OnClick", function()
			onClick()
			Refresh()
		end)
		b.Update = function()
			local on = isOn() and true or false
			UI.Paint(b.edge, on and C.gold or C.line)
			if on then
				b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1)
			else
				UI.Paint(b.fill, C.panel)
			end
			local c = on and C.gold or C.muted
			b.text:SetTextColor(c[1], c[2], c[3])
		end
		return b
	end
	-- caixinha de número: Enter / clicar fora grava; Esc volta
	local function NumBox(parent, w, get, set, decimals)
		local box = CreateFrame("Frame", nil, parent)
		box:SetSize(w, 18)
		UI.Box(box, C.line, C.inset)
		local eb = CreateFrame("EditBox", nil, box)
		eb:SetPoint("TOPLEFT", 4, 0)
		eb:SetPoint("BOTTOMRIGHT", -4, 0)
		eb:SetAutoFocus(false)
		eb:SetFontObject("GameFontHighlightSmall")
		eb:SetJustifyH("CENTER")
		if eb.SetMaxLetters then eb:SetMaxLetters(7) end
		if not decimals and eb.SetNumeric then eb:SetNumeric(true) end
		local function Show()
			local v = tonumber(get()) or 0
			eb:SetText(v > 0 and AF.AdvNum(v) or "")
		end
		box.Update = function() if not eb:HasFocus() then Show() end end
		eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnEscapePressed", function(self)
			Show()
			self:ClearFocus()
		end)
		eb:SetScript("OnEditFocusGained", function() UI.Paint(box.edge, C.gold) end)
		eb:SetScript("OnEditFocusLost", function()
			UI.Paint(box.edge, C.line)
			local n = tonumber(((eb:GetText() or ""):gsub(",", "."))) or 0
			if n < 0 then n = 0 end
			if not decimals then n = math.floor(n) end
			if n ~= (tonumber(get()) or 0) then
				set(n)
				Refresh()
			else
				Show()
			end
		end)
		box:EnableMouse(true)
		box:SetScript("OnMouseDown", function() eb:SetFocus() end)
		box.edit = eb
		return box
	end
	-- uma linha por atributo marcado: Nome ........ mín. [  ]   máx. [  ]
	local function Row(i)
		local r = f.rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, f.c)
		r:SetHeight(20)
		r.name = UI.Label(r, "", "GameFontHighlightSmall", C.gold)
		r.name:SetPoint("LEFT", 4, 0)
		local function Get(k)
			return function()
				local e = AF.Adv().stats[r.code]
				return type(e) == "table" and e[k] or 0
			end
		end
		local function Put(k)
			return function(n)
				local e = AF.Adv().stats[r.code]
				if type(e) == "table" then e[k] = n end
			end
		end
		r.max = NumBox(r, 46, Get("max"), Put("max"))
		r.max:SetPoint("RIGHT", -2, 0)
		r.maxL = UI.Label(r, L.UP_ADV_MAX, "GameFontDisableSmall", C.muted)
		r.maxL:SetPoint("RIGHT", r.max, "LEFT", -4, 0)
		r.min = NumBox(r, 46, Get("min"), Put("min"))
		r.min:SetPoint("RIGHT", r.maxL, "LEFT", -10, 0)
		r.minL = UI.Label(r, L.UP_ADV_MIN, "GameFontDisableSmall", C.muted)
		r.minL:SetPoint("RIGHT", r.min, "LEFT", -4, 0)
		f.rows[i] = r
		return r
	end
	-- rolagem do cartão (roda do mouse ou arrastar a barrinha)
	local function Scroll(v)
		local maxV = f.maxScroll or 0
		v = math.max(0, math.min(maxV, math.floor((tonumber(v) or 0) + 0.5)))
		f.scrollV = v
		f.sf:SetVerticalScroll(v)
		local sb = f.sb
		sb:SetShown(maxV > 0)
		if maxV > 0 then
			local track = sb:GetHeight() or 100
			if type(track) ~= "number" or track <= 0 then track = 100 end
			local th = math.max(20, math.floor(track * f.viewH / math.max(1, f.viewH + maxV)))
			sb.thumbH, sb.range = th, track - th
			sb.thumb:SetHeight(th)
			sb.thumb:ClearAllPoints()
			sb.thumb:SetPoint("TOPLEFT", sb, "TOPLEFT", 0, -math.floor((track - th) * v / maxV + 0.5))
			sb.thumb:SetPoint("RIGHT", sb, "RIGHT", 0, 0)
		end
	end
	-- duas colunas quando cabe (Atributos | Arma, Leilão, Outros, Ordenar);
	-- nunca passa do fundo da janela: o que não couber rola
	Layout = function()
		if not (f and panel) then return end
		local a = AF.Adv()
		local pw = panel:GetWidth() or 500
		if type(pw) ~= "number" or pw <= 0 then pw = 500 end
		-- a largura da janela (no mínimo 560: duas colunas folgadas)
		local W = math.floor(math.min(640, math.max(560, pw - 2 * PAD)))
		f:SetWidth(W)
		local cw = W - 14
		local c = f.c
		c:SetWidth(cw)
		-- quantas peças batem (e quantas melhoram), ao vivo
		local res = M.last
		if AF.AdvOn(a) and res and res.adv then
			f.count:SetText(string.format(L.UP_ADV_COUNT, res.advHits or 0, res.advUps or 0))
			f.count:Show()
			f.sub:Hide()
		else
			f.count:Hide()
			f.sub:Show()
		end
		local two = cw >= 470
		local X1 = 12
		local LW = two and math.floor((cw - 24 - 22) * 0.56) or (cw - 24)
		local X2 = two and (X1 + LW + 22) or X1
		local RW = two and (cw - X2 - 12) or LW
		local function Head(fs, x, y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
			return y - 17
		end
		-- coluna 1: atributos (chips), Todos / Qualquer um, mín. e máx. de cada um
		local y = Head(f.hStats, X1, -2)
		local per = math.max(2, math.floor((LW + CG) / (72 + CG)))
		local CW = math.floor((LW - (per - 1) * CG) / per)
		for i, b in ipairs(f.chips) do
			local col, row = (i - 1) % per, math.floor((i - 1) / per)
			b:SetWidth(CW)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", c, "TOPLEFT", X1 + col * (CW + CG), y - row * (CH + CG))
			b.Update()
		end
		y = y - math.ceil(#f.chips / per) * (CH + CG) - 4
		-- totais (somam o que vale o mesmo para a sua classe)
		f.hTot:SetShown(#f.tchips > 0)
		if #f.tchips > 0 then
			y = Head(f.hTot, X1, y - 2)
			-- nomes mais longos ("Dano mág. total"): menos por linha para não cortar
			local need = 0
			for _, b in ipairs(f.tchips) do need = math.max(need, (b.text:GetStringWidth() or 60) + 14) end
			local perT = math.max(1, math.min(per, math.floor((LW + CG) / (need + CG))))
			local TW = math.floor((LW - (perT - 1) * CG) / perT)
			for i, b in ipairs(f.tchips) do
				local col, row = (i - 1) % perT, math.floor((i - 1) / perT)
				b:SetWidth(TW)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", c, "TOPLEFT", X1 + col * (TW + CG), y - row * (CH + CG))
				b.Update()
			end
			y = y - math.ceil(#f.tchips / perT) * (CH + CG) - 4
		end
		local sel = {}
		for _, code in ipairs(AF.AllCodes()) do
			if a.stats[code] then sel[#sel + 1] = code end
		end
		local both = #sel >= 2
		f.needL:SetShown(both)
		f.needAll:SetShown(both)
		f.needAny:SetShown(both)
		f.needSum:SetShown(both)
		f.sumL:SetShown(both and a.sumOn == true)
		f.sumBox:SetShown(both and a.sumOn == true)
		if both then
			f.needL:ClearAllPoints()
			f.needL:SetPoint("TOPLEFT", c, "TOPLEFT", X1 + 2, y - 4)
			local lw = f.needL:GetStringWidth() or 70
			-- largura do maior texto ("Qualquer um"); se os 3 não cabem ao lado
			-- de "Precisa ter:", descem para a linha de baixo
			local need = 0
			for _, b in ipairs({ f.needAll, f.needAny, f.needSum }) do
				need = math.max(need, (b.text:GetStringWidth() or 60) + 14)
			end
			local x0 = lw + 10
			if 3 * need + 2 * CG > LW - x0 then
				x0 = 0
				y = y - 18
			end
			local bw = math.max(math.floor(need), math.min(96, math.floor((LW - x0 - 2 * CG) / 3)))
			f.needAll:SetWidth(bw)
			f.needAny:SetWidth(bw)
			f.needSum:SetWidth(bw)
			f.needAll:ClearAllPoints()
			f.needAll:SetPoint("TOPLEFT", c, "TOPLEFT", X1 + x0, y)
			f.needAny:ClearAllPoints()
			f.needAny:SetPoint("LEFT", f.needAll, "RIGHT", CG, 0)
			f.needSum:ClearAllPoints()
			f.needSum:SetPoint("LEFT", f.needAny, "RIGHT", CG, 0)
			f.needAll.Update()
			f.needAny.Update()
			f.needSum.Update()
			y = y - (CH + 6)
			if a.sumOn then
				-- Soma: o mínimo da soma (Vigor + Intelecto ≥ 20)
				f.sumL:ClearAllPoints()
				f.sumL:SetPoint("TOPLEFT", c, "TOPLEFT", X1 + x0 + 2, y - 3)
				f.sumBox:ClearAllPoints()
				f.sumBox:SetPoint("LEFT", f.sumL, "RIGHT", 6, 0)
				f.sumBox.Update()
				y = y - 22
			end
		end
		for i, code in ipairs(sel) do
			local r = Row(i)
			r.code = code
			r.name:SetText(AF.AdvLabel(code))
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", c, "TOPLEFT", X1, y)
			r:SetWidth(LW)
			r.min.Update()
			r.max.Update()
			r:Show()
			y = y - 22
		end
		for i = #sel + 1, #f.rows do f.rows[i]:Hide() end
		local yL = y
		-- coluna 2 (ou embaixo, se a janela for estreita)
		local y2 = two and -2 or (yL - 8)
		local BW = 52
		local function Line(label, box, yy)
			label:ClearAllPoints()
			label:SetPoint("TOPLEFT", c, "TOPLEFT", X2 + 4, yy - 3)
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", c, "TOPLEFT", X2 + RW - BW - 2, yy)
			box:SetWidth(BW)
			box.Update()
			return yy - 22
		end
		y2 = Head(f.hWpn, X2, y2)
		y2 = Line(f.dpsL, f.dps, y2)
		y2 = Line(f.avgL, f.avg, y2) - 6
		-- leilão: mín. [   ](o)   máx. [   ](o)
		y2 = Head(f.hAH, X2, y2)
		local minW, maxW = f.pMinL:GetStringWidth() or 24, f.pMaxL:GetStringWidth() or 24
		local pw2 = math.max(38, math.min(70, math.floor((RW - 4 - minW - 5 - 22 - maxW - 5 - 16) / 2)))
		f.pMinL:ClearAllPoints()
		f.pMinL:SetPoint("TOPLEFT", c, "TOPLEFT", X2 + 4, y2 - 3)
		f.pMin:SetWidth(pw2)
		f.pMin:ClearAllPoints()
		f.pMin:SetPoint("LEFT", f.pMinL, "RIGHT", 5, 0)
		f.pMaxL:ClearAllPoints()
		f.pMaxL:SetPoint("LEFT", f.pMin, "RIGHT", 22, 0)
		f.pMax:SetWidth(pw2)
		f.pMax:ClearAllPoints()
		f.pMax:SetPoint("LEFT", f.pMaxL, "RIGHT", 5, 0)
		f.pMin.Update()
		f.pMax.Update()
		y2 = y2 - 28
		-- outros
		y2 = Head(f.hOther, X2, y2)
		for _, ck in ipairs({ f.set, f.notUp, f.allLv, f.noRaid }) do
			ck:ClearAllPoints()
			ck:SetPoint("TOPLEFT", c, "TOPLEFT", X2 + 2, y2)
			ck:SetWidth(RW - 2)
			ck.label:SetWidth(RW - 32)
			local th = ck.label:GetStringHeight() or 12
			if type(th) ~= "number" or th < 10 then th = 12 end
			ck:SetHeight(math.max(22, th + 8))
			ck.Update()
			y2 = y2 - math.max(22, th + 8)
		end
		y2 = y2 - 4
		-- ordenar ("Atributos" só com algum atributo marcado)
		y2 = Head(f.hSort, X2, y2)
		local ns = #sel > 0 and 3 or 2
		local sw = math.floor((RW - (ns - 1) * CG) / ns)
		for i, b in ipairs(f.sorts) do
			local show = i <= ns
			b:SetShown(show)
			if show then
				b:SetWidth(sw)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", c, "TOPLEFT", X2 + (i - 1) * (sw + CG), y2)
				b.Update()
			end
		end
		y2 = y2 - CH - 8
		-- nota: a largura toda, embaixo das duas colunas
		local yb = math.min(yL, y2) - 4
		f.note:ClearAllPoints()
		f.note:SetPoint("TOPLEFT", c, "TOPLEFT", X1, yb)
		f.note:SetWidth(cw - 24)
		local nh = f.note:GetStringHeight() or 24
		if type(nh) ~= "number" or nh < 10 then nh = 24 end
		local contentH = -(yb - nh - 8)
		c:SetHeight(contentH)
		-- até o fundo da tela (não da janela: com a janela baixa o cartão ficava
		-- espremido e cortava no meio das fileiras)
		local top = f.anchor and f.anchor:GetBottom()
		local bottom = UIParent and UIParent:GetBottom() or 0
		local avail = top and (top - 4 - bottom - 12) or 520
		local h = math.floor(math.max(160, math.min(HEAD + contentH + 4, avail)))
		f:SetHeight(h)
		f.viewH = h - HEAD - 4
		f.maxScroll = math.max(0, math.ceil(contentH - f.viewH))
		Scroll(f.scrollV or 0)
	end
	local function Build()
		f = CreateFrame("Frame", nil, panel)
		f:SetFrameStrata("DIALOG")
		f:SetWidth(360)
		f:SetHeight(300)
		f:EnableMouse(true)
		f:SetClampedToScreen(true)
		UI.Box(f, C.gold, { 0.06, 0.05, 0.04, 0.98 })
		UI.Shadow(f)
		f:Hide()
		f.rows = {}
		local title = UI.Label(f, L.UP_ADV_T, "GameFontNormal", C.gold)
		title:SetPoint("TOPLEFT", 12, -10)
		local close = UI.CloseButton(f, 18)
		close:SetPoint("TOPRIGHT", -6, -6)
		close:SetScript("OnClick", function() f:Hide() end)
		local clear = UI.Button(f, 70, 18, L.UP_ADV_CLEAR)
		clear.text:SetFontObject("GameFontHighlightSmall")
		clear:SetPoint("RIGHT", close, "LEFT", -6, 0)
		clear:SetScript("OnClick", function()
			AF.AdvReset()
			f.scrollV = 0
			Refresh()
		end)
		local sub = UI.Label(f, L.UP_ADV_SUB, "GameFontDisableSmall", C.muted)
		sub:SetPoint("TOPLEFT", 12, -29)
		f.sub = sub
		-- com o filtro ligado, a contagem toma o lugar desta linha
		f.count = UI.Label(f, "", "GameFontNormalSmall", C.gold)
		f.count:SetPoint("TOPLEFT", 12, -29)
		local line = f:CreateTexture(nil, "ARTWORK")
		line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.25)
		line:SetHeight(1)
		line:SetPoint("TOPLEFT", 8, -HEAD + 4)
		line:SetPoint("TOPRIGHT", -8, -HEAD + 4)
		-- o conteúdo rola dentro do cartão
		local sf = CreateFrame("ScrollFrame", nil, f)
		sf:SetPoint("TOPLEFT", 0, -HEAD)
		sf:SetPoint("BOTTOMRIGHT", -12, 4)
		local c = CreateFrame("Frame", nil, sf)
		c:SetSize(300, 100)
		sf:SetScrollChild(c)
		f.sf, f.c = sf, c
		local sb = CreateFrame("Frame", nil, f)
		sb:SetWidth(6)
		sb:SetPoint("TOPRIGHT", -5, -HEAD - 2)
		sb:SetPoint("BOTTOMRIGHT", -5, 8)
		local tr = sb:CreateTexture(nil, "BACKGROUND")
		tr:SetAllPoints()
		tr:SetColorTexture(1, 1, 1, 0.05)
		sb.thumb = CreateFrame("Button", nil, sb)
		sb.thumb:SetHeight(30)
		local tt = sb.thumb:CreateTexture(nil, "ARTWORK")
		tt:SetAllPoints()
		tt:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.6)
		sb.thumb:SetScript("OnMouseDown", function(self, button)
			if button ~= "LeftButton" then return end
			local _, cy = GetCursorPosition()
			local scale = sb:GetEffectiveScale() or 1
			self.drag = { y = (cy or 0) / scale, v = f.scrollV or 0 }
			self:SetScript("OnUpdate", function()
				local d = self.drag
				if not d then return end
				if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
					self.drag = nil
					self:SetScript("OnUpdate", nil)
					return
				end
				local _, y = GetCursorPosition()
				local range = sb.range or 1
				if range <= 0 then return end
				Scroll(d.v + (d.y - (y or 0) / scale) / range * (f.maxScroll or 0))
			end)
		end)
		sb.thumb:SetScript("OnMouseUp", function(self)
			self.drag = nil
			self:SetScript("OnUpdate", nil)
		end)
		sb:Hide()
		f.sb = sb
		f:EnableMouseWheel(true)
		f:SetScript("OnMouseWheel", function(_, delta) Scroll((f.scrollV or 0) - delta * 40) end)
		local function Head(text) return UI.Label(c, text, "GameFontNormalSmall", C.gold) end
		f.hStats = Head(L.UP_ADV_STATS)
		f.chips = {}
		AF.Adv() -- (põe o dano das escolas da sua classe no fim da lista)
		for _, code in ipairs(AF.ADV_STATS) do
			local b = Chip(c, 72, AF.AdvLabel(code),
				function() return AF.Adv().stats[code] ~= nil end,
				function()
					local a = AF.Adv()
					if a.stats[code] then a.stats[code] = nil else a.stats[code] = {} end
					if next(a.stats) == nil and a.sort == "stat" then a.sort = "gain" end
				end)
			f.chips[#f.chips + 1] = b
			if code:find("^SP_") then
				b:HookScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_TOP")
					GameTooltip:SetText(L["UP_ST_" .. code], 1, 0.82, 0.2)
					GameTooltip:AddLine(L.UP_ADV_SCHOOL_TT, 0.9, 0.9, 0.9, true)
					GameTooltip:Show()
				end)
				b:HookScript("OnLeave", function() GameTooltip:Hide() end)
			end
		end
		f.hTot = Head(L.UP_ADV_TOTALS)
		f.tchips = {}
		for _, code in ipairs(AF.ADV_TOTALS) do
			local b = Chip(c, 72, AF.AdvLabel(code),
				function() return AF.Adv().stats[code] ~= nil end,
				function()
					local a = AF.Adv()
					if a.stats[code] then a.stats[code] = nil else a.stats[code] = {} end
					if next(a.stats) == nil and a.sort == "stat" then a.sort = "gain" end
				end)
			b:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(AF.AdvLabel(code), 1, 0.82, 0.2)
				GameTooltip:AddLine(L["UP_AFT_" .. code], 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function() GameTooltip:Hide() end)
			f.tchips[#f.tchips + 1] = b
		end
		f.needL = UI.Label(c, L.UP_ADV_NEED, "GameFontHighlightSmall", C.text)
		f.needAll = Chip(c, 92, L.UP_ADV_ALL, function() local a = AF.Adv() return not a.any and not a.sumOn end,
			function() local a = AF.Adv() a.any, a.sumOn = false, false end)
		f.needAny = Chip(c, 92, L.UP_ADV_ANY, function() local a = AF.Adv() return a.any == true and not a.sumOn end,
			function() local a = AF.Adv() a.any, a.sumOn = true, false end)
		f.needSum = Chip(c, 92, L.UP_ADV_SUM, function() return AF.Adv().sumOn == true end,
			function() local a = AF.Adv() a.any, a.sumOn = false, true end)
		for _, b in ipairs({ f.needAll, f.needAny, f.needSum }) do
			local tip = b == f.needAll and L.UP_ADV_ALL_TT or (b == f.needAny and L.UP_ADV_ANY_TT or L.UP_ADV_SUM_TT)
			b:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(self.text:GetText() or "", 1, 0.82, 0.2)
				GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function() GameTooltip:Hide() end)
		end
		f.sumL = UI.Label(c, L.UP_ADV_SUM_MIN, "GameFontHighlightSmall", C.text)
		f.sumBox = NumBox(c, 52, function() return AF.Adv().sumMin end, function(n) AF.Adv().sumMin = n end, true)
		f.hWpn = Head(L.UP_ADV_WEAPON)
		f.dpsL = UI.Label(c, L.UP_ADV_DPS, "GameFontHighlightSmall", C.text)
		f.dps = NumBox(c, 52, function() return AF.Adv().dps end, function(n) AF.Adv().dps = n end, true)
		f.avgL = UI.Label(c, L.UP_ADV_AVG, "GameFontHighlightSmall", C.text)
		f.avg = NumBox(c, 52, function() return AF.Adv().avg end, function(n) AF.Adv().avg = n end, true)
		f.hAH = Head(L.UP_ADV_PRICE)
		f.pMinL = UI.Label(c, L.UP_ADV_MIN, "GameFontDisableSmall", C.muted)
		f.pMin = NumBox(c, 58, function() return AF.Adv().pmin end, function(n) AF.Adv().pmin = n end)
		f.pMaxL = UI.Label(c, L.UP_ADV_MAX, "GameFontDisableSmall", C.muted)
		f.pMax = NumBox(c, 58, function() return AF.Adv().pmax end, function(n) AF.Adv().pmax = n end)
		for _, b in ipairs({ f.pMin, f.pMax }) do
			local coin = b:CreateTexture(nil, "OVERLAY")
			coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
			coin:SetSize(11, 11)
			coin:SetPoint("LEFT", b, "RIGHT", 3, 0)
		end
		f.hOther = Head(L.UP_ADV_OTHER)
		f.set = UI.Check(c, L.UP_ADV_SET, function() return AF.Adv().set end, function(v)
			AF.Adv().set = v and true or false
			Refresh()
		end)
		f.notUp = UI.Check(c, L.UP_ADV_NOTUP, function() return AF.Adv().notUp end, function(v)
			AF.Adv().notUp = v and true or false
			Refresh()
		end)
		f.allLv = UI.Check(c, L.UP_ADV_ALLLV, function() return AF.Adv().allLv end, function(v)
			AF.Adv().allLv = v and true or false
			Refresh()
		end)
		f.allLv:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.UP_ADV_ALLLV, 1, 0.82, 0.2)
			GameTooltip:AddLine(string.format(L.UP_ADV_ALLLV_TT, tonumber(D().ahead) or 2), 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		f.allLv:HookScript("OnLeave", function() GameTooltip:Hide() end)
		f.noRaid = UI.Check(c, L.UP_ADV_NORAID, function() return AF.Adv().noRaid end, function(v)
			AF.Adv().noRaid = v and true or false
			Refresh()
		end)
		f.noRaid:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.UP_ADV_NORAID, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.UP_ADV_NORAID_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		f.noRaid:HookScript("OnLeave", function() GameTooltip:Hide() end)
		-- texto menor, quebra a linha dentro da coluna
		for _, ck in ipairs({ f.set, f.notUp, f.allLv, f.noRaid }) do
			ck.label:SetFontObject("GameFontHighlightSmall")
			ck.label:SetJustifyH("LEFT")
		end
		f.hSort = Head(L.UP_ADV_SORT)
		f.sorts = {}
		for _, o in ipairs({ { "gain", L.UP_ADV_S_GAIN }, { "price", L.UP_ADV_S_PRICE }, { "stat", L.UP_ADV_S_STAT } }) do
			local key = o[1]
			f.sorts[#f.sorts + 1] = Chip(c, 74, o[2], function() return AF.Adv().sort == key end, function() AF.Adv().sort = key end)
		end
		f.note = UI.Label(c, L.UP_ADV_NOTE, "GameFontDisableSmall", C.muted)
		f.note:SetJustifyH("LEFT")
		f.Layout = Layout
	end
	function M.AdvToggle(btn)
		if not panel then return end
		if not f then Build() end
		if f:IsShown() then
			f:Hide()
			return
		end
		f.anchor = btn
		f.scrollV = 0
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -4)
		f:SetFrameLevel((panel:GetFrameLevel() or 1) + 50)
		f:Show()
		Layout()
	end
	function M.AdvHide() if f then f:Hide() end end
	-- a janela mudou de tamanho: o cartão acompanha
	function M.AdvRelayout() if f and f:IsShown() then Layout() end end
	function M.AdvSummaryText() return AF.AdvSummary(AF.Adv()) end
end

local function CreatePanel()
	if panel then return panel end
	local cf = rawget(_G, "CharacterFrame")
	if not cf then return nil end
	panel = CreateFrame("Frame", "EngenhocaUpgrades", cf)
	panel:SetSize(PANEL_W, 470)
	panel:SetFrameStrata("HIGH")
	panel:EnableMouse(true)
	panel:SetClampedToScreen(true)
	panel:Hide()
	UI.Box(panel, C.line, { 0.05, 0.045, 0.04, 0.97 })
	local title = UI.Label(panel, L.UP_TITLE, "GameFontNormalLarge", C.gold)
	title:SetPoint("TOPLEFT", PAD + 2, -PAD)
	panel.title = title
	panel.sub = UI.Label(panel, "", "GameFontHighlightSmall", C.muted)
	panel.sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	local close = UI.CloseButton(panel, 20)
	panel.close = close
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function() M.Toggle(false) end)
	-- função usada nas contas (clique troca: Auto, Força, Agilidade, Tank, Dano mágico, Cura)
	local role = UI.Button(panel, 100, 20, "")
	role:SetPoint("TOPRIGHT", close, "TOPLEFT", -6, 0)
	role.text:SetFontObject("GameFontHighlightSmall")
	role:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	role:SetScript("OnClick", function(_, button)
		-- clique: a próxima; clique direito: a anterior
		local cur = D().role or "auto"
		local nxt = "auto"
		local opts = M.RoleOptions()
		local step = button == "RightButton" and -1 or 1
		for i, k in ipairs(opts) do
			if k == cur then nxt = opts[(i - 1 + step) % #opts + 1] break end
		end
		D().role = nxt
		offset = 0
		badgeDirty = true
		M.Paint()
		if M.DungeonWinSoon then M.DungeonWinSoon(0.1) end
	end)
	role:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_ROLE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_ROLE_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	role:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.role = role
	-- filtro de armadura (padrão: só a melhor da classe; clique inclui mais leves)
	local armor = UI.Button(panel, 80, 20, "")
	armor:SetPoint("TOPRIGHT", role, "TOPLEFT", -6, 0)
	armor.text:SetFontObject("GameFontHighlightSmall")
	armor:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	armor:SetScript("OnClick", function(_, button)
		local _, cls = UnitClass("player")
		local maxA = BestArmor(cls, UnitLevel("player") or 1)
		local opts = M.ArmorOptions(maxA)
		local cur = D().armorMode or "best"
		local nxt = "best"
		local step = button == "RightButton" and -1 or 1
		for i, k in ipairs(opts) do
			if k == cur then nxt = opts[(i - 1 + step) % #opts + 1] break end
		end
		D().armorMode = nxt
		ResetCandidates()
		dirty = true
		offset = 0
		M.Paint()
	end)
	armor:SetScript("OnEnter", function(self)
		local _, cls = UnitClass("player")
		local maxA = BestArmor(cls, UnitLevel("player") or 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_ARMOR_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(string.format(L.UP_ARMOR_TT, L["UP_ARMOR_" .. maxA] or ""), 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	armor:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.armor = armor
	-- armas: automático / duas mãos / uma mão + escudo (ou mão secundária)
	local wpn = UI.Button(panel, 80, 20, "")
	wpn:SetPoint("TOPRIGHT", armor, "TOPLEFT", -6, 0)
	wpn.text:SetFontObject("GameFontHighlightSmall")
	wpn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	wpn:SetScript("OnClick", function(_, button)
		local _, cls = UnitClass("player")
		local rl = M.Role()
		local opts = M.WeaponOptions(cls, rl)
		local cur = WeaponMode(cls, rl)
		local nxt = "auto"
		local step = button == "RightButton" and -1 or 1
		for i, k in ipairs(opts) do
			if k == cur then nxt = opts[(i - 1 + step) % #opts + 1] break end
		end
		D().weapons = nxt
		dirty = true
		offset = 0
		M.Paint()
	end)
	panel.wpn = wpn
	-- filtro: tudo / só de chefe / só de missão / só o que dá para comprar no leilão
	local FILTERS = { { "all", L.UP_F_ALL }, { "boss", L.UP_F_BOSS }, { "quest", L.UP_F_QUEST }, { "ah", L.UP_F_AH } }
	-- visão: a lista de itens ou como ficariam os atributos
	local VIEWS = { { "list", L.UP_V_LIST }, { "stats", L.UP_V_STATS }, { "hunt", L.UP_V_HUNT } }
	panel.views = UI.Chips(panel, 0, -50, 70, VIEWS, function()
		local v = D().view or "list"
		if panel.embedded and v == "stats" then return "list" end
		return v
	end, function(v)
		D().view = v
		offset = 0
		M.Paint(true)
	end)
	for i, b in ipairs(panel.views) do
		b:ClearAllPoints()
		b:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - (#panel.views - i) * 76, -50)
	end
	panel.chips = UI.Chips(panel, PAD, -50, 58, FILTERS, function() return D().filter or "all" end, function(v)
		D().filter = v
		offset = 0
		M.Paint()
	end)
	local line = panel:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", PAD, -100)
	line:SetPoint("TOPRIGHT", -PAD, -100)
	-- resumo: pegando a melhor de cada parte
	panel.sum = UI.Label(panel, "", "GameFontHighlightSmall")
	panel.sum:SetPoint("TOPLEFT", PAD + 2, -82)
	panel.sum:SetPoint("RIGHT", -PAD, 0)
	panel.sum:SetWordWrap(false)
	-- Filtro avançado: botão no começo da linha do resumo (abre o cartão por cima da lista)
	local advBtn = UI.Button(panel, 60, 18, L.UP_ADV)
	advBtn.text:SetFontObject("GameFontHighlightSmall")
	advBtn:SetPoint("TOPLEFT", PAD, -80)
	advBtn:SetScript("OnClick", function(self) M.AdvToggle(self) end)
	advBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_ADV_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_ADV_TT, 0.9, 0.9, 0.9, true)
		local s = M.AdvSummaryText()
		if s ~= "" then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(s, 1, 0.82, 0.4, true)
		end
		GameTooltip:Show()
	end)
	advBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.advBtn = advBtn
	-- "atributos ›": abre/fecha a gaveta com os atributos ao lado da janela (a mesma
	-- conta do painel do leilão; a caixinha antiga somava cru e dava outros números)
	local more = CreateFrame("Button", nil, panel)
	more:SetHeight(16)
	more.text = UI.Label(more, L.UP_SUM_MORE, "GameFontHighlightSmall", C.gold)
	more.text:SetPoint("RIGHT", 0, 0)
	more:SetWidth(math.max(60, (more.text:GetStringWidth() or 60) + 4))
	more:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -80)
	more:SetScript("OnEnter", function(self)
		self.text:SetTextColor(1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_SUM_BOX, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_SUM_MORE_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	more:SetScript("OnLeave", function(self)
		self.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:Hide()
	end)
	more:Hide()
	panel.sumMore = more
	more:SetScript("OnClick", function()
		GameTooltip:Hide()
		-- (na aba do leilão abre dentro da janela; no personagem, a gaveta ao lado)
		if panel.embedded then D().ahSide = not D().ahSide else D().side = not D().side end
		M.Paint(true)
	end)
	-- filtro Leilão: "Gastar até" (só nesse modo) e ordem
	-- [ 10     (moeda) ]  em branco: todo o seu ouro
	local sp = CreateFrame("Frame", nil, panel)
	sp:SetSize(92, 18)
	sp:SetPoint("TOPRIGHT", -PAD - 100, -80)
	UI.Box(sp, C.line, C.inset)
	sp.coin = sp:CreateTexture(nil, "OVERLAY")
	sp.coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	sp.coin:SetSize(12, 12)
	sp.coin:SetPoint("RIGHT", -5, 0)
	local eb = CreateFrame("EditBox", nil, sp)
	eb:SetPoint("TOPLEFT", 6, 0)
	eb:SetPoint("BOTTOMRIGHT", sp.coin, "BOTTOMLEFT", -3, -3)
	eb:SetAutoFocus(false)
	eb:SetFontObject("GameFontHighlightSmall")
	eb:SetJustifyH("RIGHT")
	if eb.SetNumeric then eb:SetNumeric(true) end
	if eb.SetMaxLetters then eb:SetMaxLetters(6) end
	sp.edit = eb
	sp.hint = UI.Label(sp, L.UP_SPEND_ALL, "GameFontHighlightSmall", C.muted)
	sp.hint:SetPoint("RIGHT", sp.coin, "LEFT", -3, 0)
	local function Save(self, keep)
		local n = math.floor(tonumber(self:GetText()) or 0)
		D().spend = n > 0 and n or 0
		if keep then
			if self.HighlightText then self:HighlightText() end
		else
			self:ClearFocus()
		end
		offset = 0
		wipe(pick)
		dirty = true
		M.Paint()
	end
	eb:SetScript("OnEnterPressed", function(self) Save(self, true) end)
	eb:SetScript("OnEditFocusLost", function(self)
		if (math.floor(tonumber(self:GetText()) or 0)) ~= (tonumber(D().spend) or 0) then Save(self) end
	end)
	eb:SetScript("OnEscapePressed", function(self)
		local v = tonumber(D().spend) or 0
		self:SetText(v > 0 and tostring(v) or "")
		self:ClearFocus()
	end)
	eb:SetScript("OnTextChanged", function(self)
		sp.hint:SetShown((self:GetText() or "") == "" and not self:HasFocus())
	end)
	eb:SetScript("OnEditFocusGained", function() sp.hint:Hide() end)
	local function Tip(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_SPEND_T, 1, 0.82, 0.2)
		local AH = NS.Leilao
		local money = tonumber(GetMoney and GetMoney()) or 0
		GameTooltip:AddLine(string.format(L.UP_SPEND_TT, AH and AH.Money and AH.Money(money) or tostring(money)), 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end
	sp:EnableMouse(true)
	sp:SetScript("OnMouseDown", function() eb:SetFocus() end)
	sp:SetScript("OnEnter", Tip)
	sp:SetScript("OnLeave", function() GameTooltip:Hide() end)
	eb:SetScript("OnEnter", function() Tip(sp) end)
	eb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	sp:Hide()
	panel.spend = sp
	panel.richBtn = UI.Button(panel, 92, 18, "")
	panel.richBtn:SetPoint("TOPRIGHT", -PAD, -80)
	panel.richBtn.text:SetFontObject("GameFontHighlightSmall")
	panel.richBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	panel.richBtn:SetScript("OnClick", function(_, button)
		-- Custo-benefício › Maior melhoria › Gastar até › (botão direito: volta)
		local d = D()
		local cur = d.rich and 2 or (d.budget and 3 or 1)
		local nxt = (cur - 1 + (button == "RightButton" and -1 or 1)) % 3 + 1
		d.rich, d.budget = nxt == 2, nxt == 3
		wipe(pick)
		offset = 0
		M.Paint()
	end)
	panel.richBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_RICH_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_RICH_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	panel.richBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.richBtn:Hide()
	-- "Listas: [Força · agora] [Cura · 9]": uma abinha por função com lista
	-- (só aparece se houver mais de uma)
	local hr = CreateFrame("Frame", nil, panel)
	hr:SetSize(10, 18)
	hr.label = UI.Label(hr, L.UP_H_ROLES, "GameFontHighlightSmall", C.muted)
	hr.label:SetPoint("RIGHT", hr, "LEFT", -6, 0)
	hr.chips = {}
	hr:Hide()
	panel.huntRole = hr
	-- barrinha de quanto da lista já foi
	panel.bar = CreateFrame("Frame", nil, panel)
	panel.bar:SetSize(120, 8)
	panel.bar:SetPoint("TOPRIGHT", -PAD - 2, -85)
	local bbg = panel.bar:CreateTexture(nil, "BACKGROUND")
	bbg:SetAllPoints()
	bbg:SetColorTexture(1, 1, 1, 0.08)
	panel.bar.fill = panel.bar:CreateTexture(nil, "ARTWORK")
	panel.bar.fill:SetPoint("TOPLEFT")
	panel.bar.fill:SetPoint("BOTTOMLEFT")
	panel.bar.fill:SetWidth(1)
	panel.bar.fill:SetColorTexture(0.35, 0.95, 0.35, 0.8)
	panel.bar:Hide()
	-- Atributos: guarda as peças escolhidas numa lista
	panel.build = UI.Button(panel, 110, 22, L.UP_H_BUILD, "primary")
	panel.build:SetPoint("BOTTOMRIGHT", -PAD - 14, PAD - 2)
	panel.build:SetScript("OnClick", function()
		local n = M.BuildHunt(M.last or M.Compute())
		if n == 0 then NS.Print(L.UP_H_NONE_PICKED) return end
		NS.Print(string.format(L.UP_H_BUILT, n))
		D().view = "hunt"
		offset = 0
		M.Paint(true)
	end)
	panel.build:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_H_BUILD, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_H_BUILD_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	panel.build:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.build:Hide()

	-- Lista: apagar (pede um segundo clique)
	panel.clear = UI.Button(panel, 110, 22, L.UP_H_CLEAR)
	panel.clear:SetPoint("BOTTOMRIGHT", -PAD - 14, PAD - 2)
	panel.clear:SetScript("OnClick", function(self)
		if not self.armed then
			self.armed = true
			self.text:SetText(L.UP_H_CONFIRM)
			if C_Timer and C_Timer.After then
				C_Timer.After(3, function()
					self.armed = nil
					self.text:SetText(L.UP_H_CLEAR)
				end)
			end
			return
		end
		self.armed = nil
		self.text:SetText(L.UP_H_CLEAR)
		local AH = NS.Leilao
		for _, e in ipairs(HuntStore().items) do
			if AH and AH.HistClear then AH.HistClear(HistKey(e)) end
		end
		HuntStore().items = {}
		offset = 0
		M.Paint(true)
	end)
	panel.clear:Hide()
	panel.body = CreateFrame("Frame", nil, panel)
	panel.body:SetPoint("TOPLEFT", PAD, -BODY_TOP)
	panel.body:SetPoint("BOTTOMRIGHT", -PAD, BODY_BOTTOM)
	-- onde ficam a lista e os atributos (lado a lado na aba do leilão)
	panel.listArea = CreateFrame("Frame", nil, panel.body)
	panel.listArea:SetAllPoints()
	panel.statsArea = CreateFrame("Frame", nil, panel.body)
	panel.statsArea:SetAllPoints()
	if panel.statsArea.SetClipsChildren then panel.statsArea:SetClipsChildren(true) end
	-- gaveta dos atributos: colada à direita da janela, mesma altura
	local dr = CreateFrame("Frame", nil, panel)
	dr:SetPoint("TOPLEFT", panel, "TOPRIGHT", 4, 0)
	dr:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", 4, 0)
	dr:SetWidth(300)
	UI.Box(dr, C.line, { 0.05, 0.045, 0.04, 0.97 })
	dr:EnableMouse(true)
	dr.title = UI.Label(dr, L.UP_H_ALL, "GameFontNormal", C.gold)
	dr.title:SetPoint("TOPLEFT", 12, -9)
	dr.close = UI.CloseButton(dr, 18)
	dr.close:SetPoint("TOPRIGHT", -5, -5)
	dr.close:SetScript("OnClick", function()
		D().side = false
		M.Paint(true)
	end)
	dr:Hide()
	panel.drawer = dr
	-- separador entre os dois lados
	panel.split = panel.body:CreateTexture(nil, "ARTWORK")
	panel.split:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.25)
	panel.split:SetWidth(1)
	panel.split:Hide()
	-- barra de rolagem própria (só aparece quando a lista não cabe). A do jogo
	-- (Slider) brigava com o redesenho enquanto arrastava e corria para o fim.
	local sb = CreateFrame("Frame", nil, panel)
	sb:SetWidth(8)
	sb:SetPoint("TOPRIGHT", panel.listArea, "TOPRIGHT", 0, 0)
	sb:SetPoint("BOTTOMRIGHT", panel.listArea, "BOTTOMRIGHT", 0, 0)
	local track = sb:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetColorTexture(1, 1, 1, 0.05)
	local thumb = CreateFrame("Button", nil, sb)
	thumb:SetHeight(40)
	thumb:SetPoint("TOPLEFT")
	thumb:SetPoint("TOPRIGHT")
	thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
	thumb.tex:SetAllPoints()
	thumb.tex:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.55)
	thumb:SetScript("OnEnter", function(self) self.tex:SetAlpha(1) end)
	thumb:SetScript("OnLeave", function(self) if not self.drag then self.tex:SetAlpha(0.8) end end)
	sb.thumb = thumb
	local function CursorY()
		local _, y = GetCursorPosition()
		local sc = sb.GetEffectiveScale and sb:GetEffectiveScale() or 1
		return (y or 0) / ((type(sc) == "number" and sc > 0) and sc or 1)
	end
	local function SetOffset(v)
		v = math.max(0, math.min(math.floor(v + 0.5), sb.maxOff or 0))
		if v ~= offset then
			offset = v
			M.Paint(true)
		end
	end
	M.SetOffset = SetOffset
	function M.Offset() return offset end
	-- arrastar: conta a partir de onde começou (cursor e offset), nunca do
	-- que a barra mostra, então não tem vai-e-volta
	local function StopDrag()
		thumb.drag = nil
		thumb:SetScript("OnUpdate", nil)
		thumb.tex:SetAlpha(0.8)
	end
	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.drag = { y = CursorY(), off = offset }
		self:SetScript("OnUpdate", function()
			local d = self.drag
			if not d then return end
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then StopDrag() return end
			local range = (sb.trackH or 1) - (sb.thumbH or 0)
			if range <= 0 or (sb.maxOff or 0) <= 0 then return end
			local dy = d.y - CursorY() -- para baixo = positivo
			SetOffset(d.off + dy / range * sb.maxOff)
		end)
	end)
	thumb:SetScript("OnMouseUp", StopDrag)
	-- clicar na trilha: uma página para cima/baixo
	sb:EnableMouse(true)
	sb:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		local top = sb:GetTop()
		if not top then return end
		local y = top - CursorY()
		local page = math.max(1, (sb.fit or 1) - 1)
		if y < (sb.thumbY or 0) then SetOffset(offset - page)
		elseif y > (sb.thumbY or 0) + (sb.thumbH or 0) then SetOffset(offset + page) end
	end)
	sb:EnableMouseWheel(true)
	sb:SetScript("OnMouseWheel", function(_, delta) SetOffset(offset - delta * 2) end)
	sb:Hide()
	panel.scroll = sb
	-- puxador no canto: estica a janela (largura e altura ficam guardadas)
	panel:SetResizable(true)
	if panel.SetResizeBounds then
		panel:SetResizeBounds(PANEL_W, MIN_H, 760, 1000)
	elseif panel.SetMinResize then
		panel:SetMinResize(PANEL_W, MIN_H)
		panel:SetMaxResize(760, 1000)
	end
	local grip = CreateFrame("Button", nil, panel)
	panel.grip = grip
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function()
		panel.sizing = true
		panel:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		panel:StopMovingOrSizing()
		panel.sizing = false
		D().w = math.floor(panel:GetWidth() + 0.5)
		D().h = math.floor(panel:GetHeight() + 0.5)
		PlacePanel()
		M.Paint(true)
	end)
	grip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.UP_GRIP, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_GRIP_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel:SetScript("OnSizeChanged", function()
		if panel.sizing then
			M.Paint(true)
			if M.AdvRelayout then M.AdvRelayout() end
		end
	end)
	panel.body:EnableMouseWheel(true)
	panel.body:SetScript("OnMouseWheel", function(_, delta)
		M.SetOffset(offset - delta * 2)
	end)
	panel.rows = {}
	panel.hrows = {}
	panel.stats = CreateFrame("Frame", nil, panel.statsArea)
	panel.stats:SetPoint("TOPLEFT")
	panel.stats:SetPoint("TOPRIGHT")
	panel.stats:SetHeight(10)
	if panel.body.SetClipsChildren then panel.body:SetClipsChildren(true) end
	-- rolagem dos atributos quando estão ao lado da lista (roda do mouse e barra)
	local ssb = CreateFrame("Frame", nil, panel.statsArea)
	ssb:SetWidth(8)
	ssb:SetPoint("TOPRIGHT")
	ssb:SetPoint("BOTTOMRIGHT")
	local strack = ssb:CreateTexture(nil, "BACKGROUND")
	strack:SetAllPoints()
	strack:SetColorTexture(1, 1, 1, 0.05)
	ssb.thumb = CreateFrame("Button", nil, ssb)
	ssb.thumb:SetPoint("TOPLEFT")
	ssb.thumb:SetPoint("TOPRIGHT")
	ssb.thumb:SetHeight(40)
	local stt = ssb.thumb:CreateTexture(nil, "ARTWORK")
	stt:SetAllPoints()
	stt:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.55)
	ssb.thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local _, cy = GetCursorPosition()
		local sc = ssb:GetEffectiveScale() or 1
		self.drag = { y = (cy or 0) / sc, off = panel.soff or 0 }
		self:SetScript("OnUpdate", function()
			local d = self.drag
			if not d then return end
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
				self.drag = nil
				self:SetScript("OnUpdate", nil)
				return
			end
			local _, y = GetCursorPosition()
			local range = (ssb.trackH or 1) - (ssb.thumbH or 0)
			if range <= 0 or (ssb.maxOff or 0) <= 0 then return end
			local nv = math.max(0, math.min(ssb.maxOff, d.off + (d.y - (y or 0) / sc) / range * ssb.maxOff))
			if math.abs(nv - (panel.soff or 0)) >= 1 then
				panel.soff = math.floor(nv + 0.5)
				M.Paint(true)
			end
		end)
	end)
	ssb.thumb:SetScript("OnMouseUp", function(self)
		self.drag = nil
		self:SetScript("OnUpdate", nil)
	end)
	ssb:Hide()
	panel.sscroll = ssb
	panel.statsArea:EnableMouseWheel(true)
	panel.statsArea:SetScript("OnMouseWheel", function(_, delta)
		-- fora do lado a lado esta área fica por cima da lista: a roda rola a lista
		if not panel.splitOn then
			M.SetOffset(offset - delta * 2)
			return
		end
		panel.soff = math.max(0, math.min(ssb.maxOff or 0, (panel.soff or 0) - delta * 40))
		M.Paint(true)
	end)
	panel.stats:Hide()
	panel.msg = UI.Label(panel.body, "", "GameFontHighlight")
	panel.msg:SetPoint("TOPLEFT", 6, -10)
	panel.msg:SetPoint("RIGHT", -6, 0)
	panel.msg:SetJustifyV("TOP")
	panel.foot = UI.Label(panel, "", "GameFontDisableSmall", C.muted)
	panel.foot:SetPoint("BOTTOMLEFT", PAD + 2, PAD)
	panel.foot:SetPoint("RIGHT", -PAD - 16, 0)
	panel.foot:SetJustifyV("BOTTOM")
	if panel.foot.SetMaxLines then panel.foot:SetMaxLines(2) end
	panel:SetScript("OnShow", function()
		offset = 0
		PlacePanel()
		M.Paint()
	end)
	local acc = 0
	panel:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.7 then return end
		acc = 0
		if dirty then
			M.Paint()
		elseif huntDirty then
			huntDirty = false
			if D().view == "hunt" then M.Paint(true) end
		end
	end)
	panel:HookScript("OnHide", function() if M.AdvHide then M.AdvHide() end end)
	return panel
end
M.CreatePanel = CreatePanel

-- volta a morar na janela do personagem (depois de ficar na aba do leilão)
local function HomePanel()
	if panel and panel.host then
		panel.host, panel.embedded = nil, nil
		local cf = rawget(_G, "CharacterFrame")
		if cf then panel:SetParent(cf) end
		panel:SetFrameStrata("HIGH")
		panel.close:Show()
		panel.grip:Show()
		panel.title:SetPoint("TOPLEFT", PAD + 2, -PAD)
		dirty = true
		PlacePanel()
	end
end

------------------------------------------------------------------------
-- Aba "Melhorias" na janela do leilão, junto de Comprar / Vender /
-- Leilões (com o Auctionator instalado, na mesma fileira das abas dele)
------------------------------------------------------------------------
local ahHolder

-- a lista mora dentro da aba enquanto ela está aberta
local function Embed()
	if not (CreatePanel() and ahHolder) then return end
	panel.host, panel.embedded = "ahtab", true
	panel:SetParent(ahHolder)
	panel:ClearAllPoints()
	panel:SetAllPoints(ahHolder)
	panel.close:Hide()
	panel.grip:Hide()
	-- o retrato do leilão fica no canto: o título vai para a direita dele
	panel.title:SetPoint("TOPLEFT", 72, -PAD)
	dirty = true
	-- "Atualizar preços" vem junto, no alto da aba
	local AH = NS.Leilao
	local btn = AH and AH.ScanButton and AH.ScanButton()
	if btn then
		btn:SetParent(ahHolder)
		btn:SetFrameLevel((panel:GetFrameLevel() or 1) + 10)
		btn:ClearAllPoints()
		btn:SetPoint("TOPRIGHT", (panel.armor and panel.armor:IsShown()) and panel.armor or panel.role, "TOPLEFT", -10, 2)
		btn:Show()
		if AH.UpdateButton then AH.UpdateButton() end
	end
	offset = 0
	if panel:IsShown() then M.Paint() else panel:Show() end
end
local function Unembed()
	if panel and panel.host == "ahtab" then
		panel:Hide()
		HomePanel()
	end
end

function M.AttachAH()
	local AH = NS.Leilao
	if ahHolder or not (AH and AH.AddTab) then return end
	ahHolder = AH.AddTab("Melhorias", L.UP_TITLE, L.UP_AH_TITLE, Embed, Unembed)
end

-- abre a aba (usado pelo /engenhoca e por quem quiser)
function M.ShowAt(where)
	if where ~= "ah" then return M.Toggle(true) end
	M.AttachAH()
	if NS.Leilao and NS.Leilao.SelectTab then NS.Leilao.SelectTab("Melhorias") end
end
function M.LeaveAH()
	if ahHolder then ahHolder:Hide() end
	Unembed()
end

-- clique num item: vai para Comprar e procura (a aba Comprar do jogo
-- precisa estar aberta para a busca)
function M.SearchAH(name)
	local f = rawget(_G, "AuctionHouseFrame")
	if not (f and f:IsShown()) then NS.Print(L.UP_AH_OPEN) return false end
	local bar = f.SearchBar
	if not (bar and bar.IsVisible and bar:IsVisible()) then
		local mode = rawget(_G, "AuctionHouseFrameDisplayMode")
		if mode and mode.Buy then pcall(f.SetDisplayMode, f, mode.Buy) end
	end
	local AH = NS.Leilao
	return AH and AH.Search and AH.Search(name) or false
end

function M.Toggle(show)
	if not CreatePanel() then return end
	if show == nil then show = not panel:IsShown() end
	if show and panel.host then
		panel:Hide()
		HomePanel()
	end
	if show then
		local cf = rawget(_G, "CharacterFrame")
		if cf and not cf:IsShown() and ToggleCharacter then pcall(ToggleCharacter, "PaperDollFrame") end
		PlacePanel()
		panel:Show()
	else
		panel:Hide()
	end
	D().open = show and true or false
	if tab and tab.Mark then tab.Mark() end
end

-- a aba copia o desenho da última aba do jogo (fundo, moldura, brilho;
-- inclusive o que mora em quadros dentro dela) e põe o nosso ícone no
-- lugar do ícone dela
local function Textures(f, depth, out)
	for _, rg in ipairs({ f:GetRegions() }) do
		local kind = rg.GetObjectType and rg:GetObjectType()
		if kind == "MaskTexture" then
			-- máscara (forma branca que só recorta): não é desenho
			out.masks = out.masks or {}
			out.masks[#out.masks + 1] = { rg = rg, depth = depth }
		elseif kind == "Texture" and rg:IsShown() and (rg:GetAlpha() or 1) > 0.05 then
			local layer, sub = rg:GetDrawLayer()
			if layer ~= "HIGHLIGHT" then out[#out + 1] = { rg = rg, depth = depth, layer = layer, sub = sub } end
		end
	end
	if depth < 2 then
		for _, ch in ipairs({ f:GetChildren() }) do
			if ch.IsShown and ch:IsShown() then Textures(ch, depth + 1, out) end
		end
	end
	return out
end
M.Textures = Textures

-- o retângulo do desenho da aba (pode passar do botão), relativo ao botão
local function ArtBox(ref)
	local l, t = ref:GetLeft(), ref:GetTop()
	if not (l and t) then return nil end
	local x1, y1, x2, y2
	for _, c in ipairs(Textures(ref, 0, {})) do
		local rl, rr, rt, rb = c.rg:GetLeft(), c.rg:GetRight(), c.rg:GetTop(), c.rg:GetBottom()
		if rl and rr and rt and rb then
			x1 = math.min(x1 or 1e9, rl - l); x2 = math.max(x2 or -1e9, rr - l)
			y1 = math.max(y1 or -1e9, rt - t); y2 = math.min(y2 or 1e9, rb - t)
		end
	end
	if x1 then return { x1, y1, x2, y2 } end
end

local function Skin(ref, target)
	local tab = target or tab -- (outra aba nossa, como a da inspeção, pode copiar também)
	if not tab or tab.skinRef == ref then return end
	local l, t = ref:GetLeft(), ref:GetTop()
	local w, h = ref:GetWidth(), ref:GetHeight()
	if not (l and t and w and h and w > 0 and h > 0) then return end
	local list = Textures(ref, 0, {})
	-- o ícone: o quadrado maior que não cobre a aba toda (de preferência na camada ARTWORK)
	local icon, best
	for _, c in ipairs(list) do
		local rl, rr, rt, rb = c.rg:GetLeft(), c.rg:GetRight(), c.rg:GetTop(), c.rg:GetBottom()
		if rl and rr and rt and rb then
			local rw, rh = rr - rl, rt - rb
			c.box = { rl - l, rt - t, rr - l, rb - t }
			if math.abs(rw - rh) < 5 and rw >= math.min(w, h) * 0.4 and rw < math.min(w, h) * 0.95 then
				local score = rw * rh * (c.layer == "ARTWORK" and 2 or 1)
				if not best or score > best then icon, best = c, score end
			end
		end
	end
	local copies = {}
	for _, c in ipairs(list) do
		if c.box and c ~= icon then copies[#copies + 1] = c end
	end
	if #copies == 0 then return end
	for _, old in ipairs(tab.skin or {}) do old:Hide() end
	tab.skin = {}
	tab.layers = tab.layers or {}
	local function Holder(depth)
		if depth == 0 then return tab end
		local f = tab.layers[depth]
		if not f then
			f = CreateFrame("Frame", nil, tab)
			f:SetAllPoints()
			f:SetFrameLevel(tab:GetFrameLevel() + depth)
			tab.layers[depth] = f
		end
		return f
	end
	for _, c in ipairs(copies) do
		local tx = Holder(c.depth):CreateTexture(nil, c.layer or "BACKGROUND")
		pcall(tx.SetDrawLayer, tx, c.layer or "BACKGROUND", c.sub or 0)
		local atlas = c.rg.GetAtlas and c.rg:GetAtlas()
		if atlas then
			pcall(tx.SetAtlas, tx, atlas)
		else
			pcall(tx.SetTexture, tx, c.rg:GetTexture())
			pcall(function() tx:SetTexCoord(c.rg:GetTexCoord()) end)
		end
		pcall(function() tx:SetVertexColor(c.rg:GetVertexColor()) end)
		pcall(function() tx:SetBlendMode(c.rg:GetBlendMode()) end)
		pcall(function() tx:SetAlpha(c.rg:GetAlpha()) end)
		tx:SetPoint("TOPLEFT", tab, "TOPLEFT", c.box[1], c.box[2])
		tx:SetPoint("BOTTOMRIGHT", tab, "TOPLEFT", c.box[3], c.box[4])
		tab.skin[#tab.skin + 1] = tx
	end
	tab.plain:Hide()
	-- o nosso ícone onde estava o dela, na mesma camada
	local old = tab.icon
	local ic = Holder(icon and icon.depth or 0):CreateTexture(nil, icon and icon.layer or "ARTWORK")
	pcall(ic.SetDrawLayer, ic, icon and icon.layer or "ARTWORK", icon and icon.sub or 7)
	ic:SetTexture(old:GetTexture())
	ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if icon then
		ic:SetPoint("TOPLEFT", tab, "TOPLEFT", icon.box[1], icon.box[2])
		ic:SetPoint("BOTTOMRIGHT", tab, "TOPLEFT", icon.box[3], icon.box[4])
	else
		local m = math.floor(math.min(w, h) * 0.18)
		ic:SetPoint("TOPLEFT", m, -m)
		ic:SetPoint("BOTTOMRIGHT", -m, m)
	end
	-- a máscara que arredonda o ícone dela recorta o nosso também
	for _, m in ipairs(list.masks or {}) do
		local rl, rt, rr, rb = m.rg:GetLeft(), m.rg:GetTop(), m.rg:GetRight(), m.rg:GetBottom()
		local file = m.rg.GetTexture and m.rg:GetTexture()
		if rl and rt and rr and rb and file and ic.AddMaskTexture then
			pcall(function()
				local mk = Holder(m.depth):CreateMaskTexture()
				mk:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				mk:SetPoint("TOPLEFT", tab, "TOPLEFT", rl - l, rt - t)
				mk:SetPoint("BOTTOMRIGHT", tab, "TOPLEFT", rr - l, rb - t)
				ic:AddMaskTexture(mk)
			end)
		end
	end
	old:Hide()
	tab.icon = ic
	local holder = Holder(icon and icon.depth or 0)
	for _, k in ipairs({ "hl", "sel" }) do
		if holder ~= tab and tab[k].SetParent then pcall(tab[k].SetParent, tab[k], holder) end
		tab[k]:ClearAllPoints()
		tab[k]:SetAllPoints(ic)
	end
	tab.skinRef = ref
	tab.skinned = #copies
end

M.SkinTab = function(ref, target) return Skin(ref, target) end
M.ArtBox = function(ref) return ArtBox(ref) end

-- a aba: embaixo das abas do lado direito da janela do personagem
local function PlaceTab()
	local cf = rawget(_G, "CharacterFrame")
	if not (tab and cf) then return end
	local tabs = SideTabs(cf)
	tab:ClearAllPoints()
	if #tabs > 0 then
		table.sort(tabs, function(a, b) return (a:GetTop() or 0) > (b:GetTop() or 0) end)
		local last = tabs[#tabs]
		local gap = 4
		if #tabs >= 2 then
			local g = (tabs[#tabs - 1]:GetBottom() or 0) - (last:GetTop() or 0)
			if g >= 0 and g < 30 then gap = g end
		end
		local w, h = last:GetWidth(), last:GetHeight()
		if w and w > 10 then tab:SetSize(w, h) end
		tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -gap)
		pcall(Skin, last)
		if not tab.skinRef then
			-- sem cópia: a caixinha no lugar do DESENHO da aba (não do botão)
			local ok, art = pcall(ArtBox, last)
			tab.plain:ClearAllPoints()
			if ok and art then
				tab.plain:SetPoint("TOPLEFT", tab, "TOPLEFT", art[1], art[2])
				tab.plain:SetPoint("BOTTOMRIGHT", tab, "TOPLEFT", art[3], art[4])
			else
				tab.plain:SetAllPoints()
			end
		end
	else
		-- sem abas achadas: canto de baixo à direita (lá não tem nada)
		tab:SetSize(40, 40)
		tab:SetPoint("BOTTOMLEFT", cf, "BOTTOMRIGHT", 0, 24)
	end
	tab.found = #tabs
end
M.PlaceTab = PlaceTab
local function PlaceTabSoon()
	PlaceTab()
	if C_Timer and C_Timer.After then
		-- as abas do jogo às vezes só se arrumam logo depois da janela abrir
		C_Timer.After(0, PlaceTab)
		C_Timer.After(0.3, PlaceTab)
		C_Timer.After(1, function() PlaceTab() if panel and panel:IsShown() then PlacePanel() end end)
	end
end

local function CreateTab()
	local cf = rawget(_G, "CharacterFrame")
	if tab or not cf then return tab end
	tab = CreateFrame("Button", "EngenhocaUpgradesTab", cf)
	tab:SetSize(40, 40)
	-- visual simples, até copiar o das abas do jogo
	tab.plain = CreateFrame("Frame", nil, tab)
	tab.plain:SetAllPoints()
	UI.Box(tab.plain, C.gold, { 0, 0, 0, 0.9 })
	tab.icon = tab:CreateTexture(nil, "ARTWORK", nil, 7)
	tab.icon:SetPoint("TOPLEFT", 4, -4)
	tab.icon:SetPoint("BOTTOMRIGHT", -4, 4)
	tab.icon:SetTexture("Interface\\Icons\\INV_Chest_Chain_05")
	tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- brilho ao passar o mouse (mostrado à mão: o ícone pode ir para um quadro de cima)
	local hl = tab:CreateTexture(nil, "OVERLAY", nil, 6)
	hl:SetAllPoints(tab.icon)
	hl:SetColorTexture(1, 1, 1, 0.15)
	hl:Hide()
	tab.hl = hl
	tab.sel = tab:CreateTexture(nil, "OVERLAY", nil, 7)
	tab.sel:SetAllPoints(tab.icon)
	tab.sel:SetColorTexture(1, 0.82, 0.2, 0.18)
	function tab.Mark() tab.sel:SetShown(panel ~= nil and panel:IsShown()) end
	tab:SetScript("OnClick", function() M.Toggle() end)
	tab:SetScript("OnEnter", function(self)
		tab.hl:Show()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.UP_TITLE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_TAB_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	tab:SetScript("OnLeave", function() tab.hl:Hide() GameTooltip:Hide() end)
	tab:SetScript("OnShow", function() PlaceTab() tab.Mark() end)
	-- a janela abre: aba no lugar (as abas do jogo só têm posição com ela aberta)
	cf:HookScript("OnShow", function()
		if not NS.db then return end
		tab:SetShown(D().tab ~= false)
		PlaceTabSoon()
		badgeDirty = true
		if C_Timer and C_Timer.After then C_Timer.After(0.1, function() pcall(M.UpdateBadges) end) else pcall(M.UpdateBadges) end
		-- (a lista sempre começa fechada: abre só pela aba, quando a pessoa quer)
	end)
	tab:SetShown(D().tab ~= false)
	PlaceTab()
	tab.Mark()
	return tab
end
M.CreateTab = CreateTab
function M.UpdateTab()
	if not tab then CreateTab() end
	if tab then tab:SetShown(D().tab ~= false) end
	if D().tab == false and panel then panel:Hide() end
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_LEVEL_UP",
		"PLAYER_EQUIPMENT_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
		"BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_MONEY",
		"TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event, a, b)
		if not NS.db then return end
		if event == "BAG_UPDATE_DELAYED" then
			-- peça nova na bolsa muda a régua das melhorias e marca a Lista
			huntDirty = true
			dirty = true
			return
		end
		if event == "PLAYER_MONEY" then
			if D().budget then dirty = true end -- a conta do "cabe no meu ouro" muda
			return
		end
		if event == "AUCTION_HOUSE_CLOSED" then M.LeaveAH() return end
		if event == "AUCTION_HOUSE_SHOW" then
			if NS.Leilao and NS.Leilao.BuildButton then pcall(NS.Leilao.BuildButton) end
			pcall(M.AttachAH)
			return
		end
		if event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED"
			or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
			treeCache = nil
			dirty = true
			badgeDirty = true
			-- trocou de especialização dentro da masmorra: a janelinha refaz a conta com a função nova
			if M.DungeonWinSoon then M.DungeonWinSoon() end
			return
		end
		-- (M.Warm sai na hora se já aqueceu)
		if event == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
			C_Timer.After(5, function() pcall(M.Warm) end)
		end
		if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
			-- depois de /reload dentro da masmorra não repete o aviso
			local quiet = event == "PLAYER_ENTERING_WORLD" and b == true
			if C_Timer and C_Timer.After then
				C_Timer.After(3, function()
					pcall(M.HuntNotice, quiet)
					pcall(M.DungeonWin, quiet)
				end)
			else
				pcall(M.HuntNotice, quiet)
				pcall(M.DungeonWin, quiet)
			end
			return
		end
		if event == "PLAYER_LOGIN" then
			-- 1.55.1: as etiquetas de % saíram do padrão (quem já tinha, desliga uma vez)
			-- 1.59.6: a opção saiu da página; fica desligada para todos
			D().badges = false
			CreateTab()
		elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
			if pending[a] then
				pending[a] = nil
				pendingCount = math.max(0, pendingCount - 1)
				dirty = true
				badgeDirty = true
			end
		elseif event == "PLAYER_LEVEL_UP" then
			ResetCandidates()
			dirty = true
		else
			dirty = true
			badgeDirty = true
		end
	end)
end
function M.Dirty() dirty = true; badgeDirty = true; swapRes = nil end

-- Aquecer: depois de entrar no jogo, lê aos poucos (50 itens por quadro) o
-- que o jogo sabe de cada item da lista, para a 1ª abertura da aba não travar
local warm
function M.Warm()
	if warm or not NS.db then return end
	local _, class = UnitClass("player")
	local level = UnitLevel and UnitLevel("player") or 1
	local ok, list = pcall(Candidates, class or "WARRIOR", level)
	if not (ok and type(list) == "table") then return end
	local i = 0
	warm = CreateFrame("Frame")
	warm:SetScript("OnUpdate", function(self)
		for _ = 1, 50 do
			i = i + 1
			local c = list[i]
			if not c then
				self:SetScript("OnUpdate", nil)
				return
			end
			local info = ItemInfo(c.id)
			if info and info.link then StatsOf(info.link) end
		end
	end)
end

-- o nome da lista de uma função: as especializações da sua classe que usam
-- ela ("Restauração"; duas com a mesma função: "Armas / Fúria"); sem as
-- árvores, o nome da função ("Cura")
function M.RoleName(role)
	local _, class = UnitClass("player")
	if treeNames == nil then MainTree() end
	local names = {}
	for i, n in ipairs(treeNames or {}) do
		if type(n) == "string" and n ~= "" and RoleOf(class, i, n, nil) == role then names[#names + 1] = n end
	end
	if #names > 0 then return table.concat(names, " / ") end
	return L["UP_ROLE_" .. tostring(role)] or tostring(role)
end

-- as abinhas das listas por função (na visão Lista, se houver mais de uma)
local function RoleChip(hr, i)
	local b = hr.chips[i]
	if b then return b end
	b = UI.Button(hr, 60, 18, "", "flat")
	b.text:SetFontObject("GameFontHighlightSmall")
	b:SetScript("OnClick", function(self)
		huntView = (self.role ~= CurrentRole()) and self.role or nil
		offset = 0
		M.Paint(true)
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UP_H_ROLE_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.UP_H_ROLE_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	hr.chips[i] = b
	return b
end
function M.PaintHuntRole()
	local hr = panel and panel.huntRole
	if not hr then return end
	local roles = M.HuntRoles()
	local seen = M.HuntRole()
	local cur = CurrentRole()
	local show = #roles > 1 or seen ~= cur
	hr:SetShown(show)
	if not show then return end
	local h = HuntStore()
	local x = 0
	for i, role in ipairs(roles) do
		local b = RoleChip(hr, i)
		b.role = role
		local name = M.RoleName(role)
		local l = h.lists and h.lists[role]
		b.text:SetText(name .. "  ·  " .. (role == cur and L.UP_H_ROLE_NOW or tostring(l and #l or 0)))
		local w = math.max(54, (b.text:GetStringWidth() or 40) + 16)
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("LEFT", hr, "LEFT", x, 0)
		local sel = role == seen
		UI.Paint(b.edge, sel and C.gold or C.line)
		if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
		local c = sel and C.gold or C.muted
		b.text:SetTextColor(c[1], c[2], c[3])
		b:Show()
		x = x + w + 4
	end
	for i = #roles + 1, #hr.chips do hr.chips[i]:Hide() end
	hr:SetWidth(math.max(10, x - 4))
	hr:ClearAllPoints()
	hr:SetPoint("RIGHT", panel.bar, "LEFT", -12, 0)
end
-- lista de agora vazia, mas há a de outra função: diz qual
function M.OtherListsText()
	local h = HuntStore()
	local cur = CurrentRole()
	local parts = {}
	for _, role in ipairs(M.HuntRoles()) do
		local l = h.lists and h.lists[role]
		if role ~= cur and l and #l > 0 then
			local nm = M.RoleName(role)
			parts[#parts + 1] = string.format(L.UP_H_ROLE_HAS, nm, #l, nm)
		end
	end
	return #parts > 0 and table.concat(parts, "\n") or nil
end

------------------------------------------------------------------------
-- A % nas peças da janela do personagem
------------------------------------------------------------------------
local SLOT_FRAMES = {
	[1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot",
	[5] = "CharacterChestSlot", [9] = "CharacterWristSlot", [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot",
	[7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
	[13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
	[17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot",
}
local badges, badgeBest = {}, {}
M.badges, M.badgeBest = badges, badgeBest

-- abre a lista já na parte do corpo (filtro "Tudo")
function M.ShowSlot(slot)
	D().filter = "all"
	M.Toggle(true)
	M.Paint()
	local idx = panel and panel.slotLine and panel.slotLine[slot]
	if idx and M.SetOffset then M.SetOffset(idx - 1) end
end

local function NewBadge(btn, eq)
	local b = CreateFrame("Button", nil, btn)
	b:SetFrameLevel((btn:GetFrameLevel() or 1) + 5)
	b:SetSize(34, 13)
	b:SetPoint("TOP", btn, "TOP", 0, 5)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetColorTexture(0, 0, 0, 0.8)
	b.edge = b:CreateTexture(nil, "BORDER")
	b.edge:SetPoint("BOTTOMLEFT")
	b.edge:SetPoint("BOTTOMRIGHT")
	b.edge:SetHeight(1)
	b.edge:SetColorTexture(0.35, 0.95, 0.35, 0.7)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	pcall(function()
		local f = b.text:GetFont()
		if f then b.text:SetFont(f, 10, "OUTLINE") end
	end)
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetTextColor(0.35, 0.95, 0.35)
	b:SetScript("OnEnter", function(self)
		local d = self.data
		if not d then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(string.format(L.UP_BADGE_HEAD, SlotName(d.slot)), 1, 0.82, 0.2)
		GameTooltip:AddLine(string.format(L.UP_BADGE_LINE, d.it.info.link, GainText(d.it)), 1, 1, 1, true)
		GameTooltip:AddLine(d.it.where, 1, 0.82, 0.4, true)
		GameTooltip:AddLine(L.UP_BADGE_CLICK, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self) if self.data then M.ShowSlot(self.data.slot) end end)
	return b
end

function M.UpdateBadges()
	if not NS.db then return end
	local cf = rawget(_G, "CharacterFrame")
	local on = D().badges ~= false and cf ~= nil and cf:IsShown()
	if on and badgeDirty then
		wipe(badgeBest)
		local ok, res = pcall(M.Compute, "all")
		if ok and res and res.bySlot then
			for slot, s in pairs(res.bySlot) do
				local it = s.list[s.def or 1]
				-- anel/berloque: na peça que sai (a mais fraca)
				if it then badgeBest[it.vs or slot] = { it = it, slot = slot } end
			end
		end
		badgeDirty = false
	end
	for eq, name in pairs(SLOT_FRAMES) do
		local btn = rawget(_G, name)
		local d = on and badgeBest[eq]
		local b = badges[eq]
		if d and btn then
			if not b then
				b = NewBadge(btn, eq)
				badges[eq] = b
			end
			b.data = d
			b.text:SetText(GainText(d.it))
			b:SetWidth(math.max(26, (b.text:GetStringWidth() or 24) + 8))
			b:Show()
		elseif b then
			b:Hide()
		end
	end
end

-- a dica do jogo na peça ganha a linha da melhoria
if hooksecurefunc and GameTooltip then
	pcall(hooksecurefunc, GameTooltip, "SetInventoryItem", function(tt, unit, slot)
		if not NS.db or D().badges == false or unit ~= "player" or IsSecret(slot) then return end
		local d = badgeBest[slot]
		if not d then return end
		tt:AddLine(" ")
		tt:AddLine(string.format(L.UP_BADGE_LINE, d.it.info.link, GainText(d.it)), 0.35, 0.95, 0.35, true)
		tt:AddLine(d.it.where, 1, 0.82, 0.4, true)
		tt:Show()
	end)
end

-- refaz as etiquetas quando algo muda (com a janela do personagem aberta)
do
	local acc = 0
	local drv = CreateFrame("Frame")
	drv:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.7 then return end
		acc = 0
		if badgeDirty then
			local cf = rawget(_G, "CharacterFrame")
			if cf and cf:IsShown() then pcall(M.UpdateBadges) end
		end
	end)
end

------------------------------------------------------------------------
-- Recompensa de missão: moeda na que vale mais ouro; seta e % na que mais
-- melhora (e a % nas outras que também melhoram). Mesma conta das Melhorias.
------------------------------------------------------------------------
-- choices[i] = { link, count } -> { gold = i, up = i, gains = { [i] = % } }
function M.RewardMarks(choices)
	local _, class = UnitClass("player")
	local level = UnitLevel("player") or 1
	local role = M.Role()
	local weights = WeightsFor(class, role)
	local eq, total, Base, twoHand = Ruler(class, level, weights)
	local out = { gains = {}, why = {}, loss = {}, vs = {} }
	-- a peça que você já tem e que vale a régua (para a dica dizer com o que comparou)
	local bagG
	local function Owned(slot, base)
		local pair = (slot == 11 or slot == 13) and { slot, slot + 1 } or { slot }
		for _, s in ipairs(pair) do
			if math.abs((eq[s] or 0) - base) < 0.001 and EquippedLink(s) then return EquippedLink(s), false end
		end
		bagG = bagG or BagGear(class, level, weights)
		for _, x in ipairs(bagG[slot] or {}) do
			if math.abs(x[1] - base) < 0.001 then return x[2], true end
		end
	end
	local bestV, bestG = 0, 0
	local AH = NS.Leilao
	for i, c in pairs(choices) do
		local info = c.link and ItemInfo(c.link)
		if info then
			local count = math.max(1, tonumber(c.count) or 1)
			-- ouro: no vendedor; se não vem presa a você, o leilão pode valer mais
			local v = (info.sell or 0) * count
			if info.bind ~= 1 and AH and AH.Market then
				local p = AH.Market(info.id) -- (vender: o preço de mercado)
				if p and p * count > v then v = p * count end
			end
			if v > bestV then bestV, out.gold = v, i end
			local slot = LOC_SLOTS[info.loc]
			-- (o porquê, para a dica: não serve para você / não é melhor que o que você usa)
			if slot and total > 0 and not CanUse(class, info, level, role) then out.why[i] = "cant" end
			if slot and total > 0 and not (slot == 17 and twoHand) and CanUse(class, info, level, role) then
				local sc = Score(c.link, weights)
				local cmpSlot, base = slot, Base(slot, info.loc)
				if info.loc == "INVTYPE_WEAPON" and M.CanDualWield(class, role) and not twoHand then
					local b17 = Base(17, info.loc)
					if b17 < base then cmpSlot, base = 17, b17 end
				end
				if sc > base then
					local g = (sc - base) / total * 100
					out.gains[i] = g
					if g > bestG then bestG, out.up = g, i end
				else
					out.why[i] = "worse"
					if base > sc then out.loss[i] = (base - sc) / total * 100 end
					local l, inBag = Owned(cmpSlot, base)
					if l then out.vs[i] = { link = l, bag = inBag } end
				end
			end
		end
	end
	return out
end

local function RewardButtons()
	local out = {}
	local f = rawget(_G, "QuestInfoRewardsFrame")
	if f and type(f.RewardButtons) == "table" then
		for _, b in ipairs(f.RewardButtons) do out[#out + 1] = b end
	else
		for i = 1, 10 do
			local b = rawget(_G, "QuestInfoRewardsFrameQuestInfoItem" .. i) or rawget(_G, "QuestInfoItem" .. i)
			if b then out[#out + 1] = b end
		end
	end
	return out
end

local function RewardMark(b)
	local m = b.bugiMark
	if m then return m end
	m = CreateFrame("Frame", nil, b)
	m:SetAllPoints()
	m:SetFrameLevel((b:GetFrameLevel() or 1) + 5)
	local icon = b.Icon or (b.GetName and b:GetName() and rawget(_G, b:GetName() .. "IconTexture")) or b
	m.coin = m:CreateTexture(nil, "OVERLAY")
	m.coin:SetSize(16, 16)
	m.coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	m.coin:SetPoint("TOPLEFT", icon, "TOPLEFT", -5, 5)
	m.up = m:CreateTexture(nil, "OVERLAY")
	m.up:SetSize(16, 16)
	local okA = m.up.SetAtlas and pcall(m.up.SetAtlas, m.up, "bags-greenarrow")
	if not (okA and m.up.GetAtlas and m.up:GetAtlas()) then m.up:SetTexture("Interface\\Buttons\\UI-MicroStream-Green") end
	m.up:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 5, 5)
	-- a % no canto de baixo à direita do botão (embaixo do fim do nome)
	m.pct = m:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	m.pct:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 2)
	m.pct:SetJustifyH("RIGHT")
	m.pct:SetTextColor(0.35, 0.95, 0.35)
	b.bugiMark = m
	return m
end

-- a dica da recompensa (a do jogo) ganha uma linha: quanto melhora ou por que não
local function RewardTip(b)
	local r = b.bugiRew
	if not (r and NS.db and D().questMarks ~= false) then return end
	local tt = GameTooltip
	if not (tt and tt.AddLine) or tt.bugiRewDone then return end
	tt.bugiRewDone = true
	tt:AddLine(" ")
	if r.gain then
		tt:AddLine(string.format(L.UP_RW_GAIN, GainText({ gain = r.gain })), 0.35, 0.95, 0.35, true)
	elseif r.why == "worse" and r.vs then
		tt:AddLine(string.format(r.vs.bag and L.UP_RW_WORSE_BAG or L.UP_RW_WORSE_VS, r.vs.link), 0.75, 0.75, 0.75, true)
	elseif r.why == "worse" then
		tt:AddLine(L.UP_RW_WORSE, 0.75, 0.75, 0.75, true)
	elseif r.why == "cant" then
		tt:AddLine(L.UP_RW_CANT, 0.75, 0.75, 0.75, true)
	end
	if r.gold then tt:AddLine(L.UP_RW_GOLD, 1, 0.82, 0, true) end
	-- para qual função a conta foi feita (escolhida na aba Melhorias ou automática)
	if r.gain or r.why == "worse" then
		tt:AddLine(string.format(r.fixed and L.UP_RW_ROLE_FIX or L.UP_RW_ROLE, r.role), 0.55, 0.55, 0.55, true)
	end
	tt:Show()
end
M.RewardTip = RewardTip
-- o jogo refaz a dica do item (dados que chegam): a linha volta junto
do
	local TDP = rawget(_G, "TooltipDataProcessor")
	if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
			if tt ~= GameTooltip then return end
			local ok, owner = pcall(tt.GetOwner, tt)
			if ok and type(owner) == "table" and owner.bugiRew then pcall(RewardTip, owner) end
		end)
	end
	if GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipCleared", function(tt) tt.bugiRewDone = nil end)
	end
end

------------------------------------------------------------------------
-- Dica global de itens: origem (chefe/masmorra, missão, saque, leilão)
-- e % de melhoria frente ao que está equipado (incluindo MH e OH)
------------------------------------------------------------------------
do
	local fdjIndex
	local srcCache = {}
	local eqSnap

	local function IsChildOf(f, root)
		if not (f and root) then return false end
		local cur, n = f, 0
		while cur and n < 10 do
			if cur == root then return true end
			local ok, p = pcall(cur.GetParent, cur)
			cur = ok and p or nil
			n = n + 1
		end
		return false
	end

	local function FDJIndex()
		if fdjIndex then return fdjIndex end
		local db = FDJ()
		if not db then return nil end
		fdjIndex = {}
		for dname, d in pairs(db) do
			if type(dname) == "string" and type(d) == "table" then
				local dshow = FDJText("dungeons", dname) or dname
				for _, boss in ipairs(type(d.bosses) == "table" and d.bosses or {}) do
					local bname = tostring(boss.name or "?")
					local bshow = FDJText("bosses", bname) or bname
					for _, it in ipairs(type(boss.loot) == "table" and boss.loot or {}) do
						local id = it[1]
						if type(id) == "number" and not fdjIndex[id] then
							fdjIndex[id] = { kind = "boss", dshow = dshow, boss = bshow }
						end
					end
				end
				for _, q in ipairs(type(d.quests) == "table" and d.quests or {}) do
					local qname = FDJText("quests", q.id) or tostring(q.name or "?")
					for _, it in ipairs(type(q.rewardItems) == "table" and q.rewardItems or {}) do
						local id = it[1]
						if type(id) == "number" and not fdjIndex[id] then
							fdjIndex[id] = { kind = "quest", dshow = dshow, quest = qname }
						end
					end
				end
			end
		end
		return fdjIndex
	end

	local function ZoneName(area)
		local map = type(area) == "number" and UiMapOf(area)
		if not (map and C_Map and C_Map.GetMapInfo) then return nil end
		local ok, mi = pcall(C_Map.GetMapInfo, map)
		return ok and type(mi) == "table" and Plain(mi.name, "string") or nil
	end

	local function FirstZone(spawns)
		if type(spawns) ~= "table" then return nil end
		for area in pairs(spawns) do
			local z = ZoneName(area)
			if z and z ~= "" then return z end
		end
	end

	-- Devolve (texto, needQuestie) sem o sufixo de leilão (leilão é conferido na hora)
	local function BaseSource(id, info)
		local hit = srcCache[id]
		if hit ~= nil then
			if hit == false then return nil, false end
			return hit[1], hit[2]
		end
		local idx = FDJIndex()
		local fe = idx and idx[id]
		if fe then
			local txt
			if fe.kind == "boss" then
				txt = string.format(L.UP_SRC_BOSS, fe.dshow, fe.boss)
			else
				txt = string.format(L.UP_SRC_QUEST_D, fe.quest, fe.dshow)
			end
			srcCache[id] = { txt, false }
			return txt, false
		end
		if HasQuestie() then
			local QDB = Mod("QuestieDB")
			local qItem = QDB and QDB.QueryItemSingle
			if type(qItem) == "function" then
				local okQ, qlist = pcall(qItem, id, "questRewards")
				if okQ and type(qlist) == "table" and #qlist > 0 then
					for _, qid in ipairs(qlist) do
						local qname = QGet("Quest", qid, "name")
						if type(qname) == "string" and qname ~= "" then
							local spots = QuestGiverSpots(qid)
							local z = spots and spots[1] and ZoneName(spots[1][1])
							local txt = z and string.format(L.UP_SRC_QUEST_D, qname, z) or string.format(L.UP_SRC_QUEST, qname)
							srcCache[id] = { txt, false }
							return txt, false
						end
					end
				end
				local okN, nlist = pcall(qItem, id, "npcDrops")
				if okN and type(nlist) == "table" and #nlist > 0 then
					if #nlist > 3 then
						srcCache[id] = { L.UP_SRC_WORLD, false }
						return L.UP_SRC_WORLD, false
					end
					local nname = QGet("NPC", nlist[1], "name")
					if type(nname) == "string" and nname ~= "" then
						local z = FirstZone(QGet("NPC", nlist[1], "spawns"))
						local txt = z and string.format(L.UP_SRC_DROP_Z, nname, z) or string.format(L.UP_SRC_DROP, nname)
						srcCache[id] = { txt, false }
						return txt, false
					end
				end
				local okV, vlist = pcall(qItem, id, "vendors")
				if okV and type(vlist) == "table" and #vlist > 0 then
					for _, npc in ipairs(vlist) do
						local friendly = true
						if QDB.QueryNPCSingle and QDB.IsFriendlyToPlayer then
							local okF, fac = pcall(QDB.QueryNPCSingle, npc, "friendlyToFaction")
							if okF then
								local okI, yes = pcall(QDB.IsFriendlyToPlayer, fac)
								if okI then friendly = yes and true or false end
							end
						end
						if friendly then
							local vname = QGet("NPC", npc, "name")
							if type(vname) == "string" and vname ~= "" then
								local z = FirstZone(QGet("NPC", npc, "spawns"))
								local txt = z and string.format(L.UP_SRC_VENDOR_Z, vname, z) or string.format(L.UP_SRC_VENDOR, vname)
								srcCache[id] = { txt, false }
								return txt, false
							end
						end
					end
				end
			end
			srcCache[id] = false
			return nil, false
		end
		-- Sem Questie e não estava no FDJ: só avisa em equipamento vinculado ao apanhar
		if info and LOC_SLOTS[info.loc] and (info.quality or 0) >= 2 and info.bind == 1 then
			return L.UP_SRC_NEED_Q, true
		end
		return nil, false
	end

	local function EqSnap()
		local now = GetTime and GetTime() or 0
		local role = M.Role()
		local level = UnitLevel and UnitLevel("player") or 1
		if eqSnap and eqSnap.role == role and eqSnap.level == level and now - eqSnap.t < 1.5 then
			return eqSnap
		end
		local _, class = UnitClass("player")
		local weights = WeightsFor(class, role)
		local eq, total = {}, 0
		for _, s in ipairs(EQ_SLOTS) do
			local sc = Score(EquippedLink(s), weights)
			eq[s] = sc
			total = total + sc
		end
		local mh = EquippedID(16)
		local mhInfo = mh and ItemInfo(mh)
		eqSnap = {
			t = now, class = class, level = level, role = role, weights = weights,
			roleName = M.RoleName and M.RoleName(role) or L["UP_ROLE_" .. role] or role,
			eq = eq, total = total, twoHand = mhInfo and mhInfo.loc == "INVTYPE_2HWEAPON" or false,
		}
		eqSnap.mode = WeaponMode(class, role)
		eqSnap.ohSet = OH_LOCS[eqSnap.mode]
		local ohId = EquippedID(17)
		local ohI = ohId and ItemInfo(ohId)
		eqSnap.ohMatch = (ohI and eqSnap.ohSet and eqSnap.ohSet[ohI.loc]) and true or false
		return eqSnap
	end

	local function FmtPct(pct)
		if math.abs(pct) < 0.05 then return "|cff9a8f7a" .. L.UP_TT_SAME .. "|r" end
		local a = math.abs(pct)
		local s = a < 9.95 and string.format("%.1f", a) or string.format("%d", math.floor(a + 0.5))
		if L.DECIMAL == "," then s = s:gsub("%.", ",") end
		if pct > 0 then return "|cff59f259+" .. s .. "%|r" end
		return "|cffe66666-" .. s .. "%|r"
	end

	local function ItemTip(tt, data)
		if not (NS.db and D().itemTip ~= false) then return end
		if tt ~= GameTooltip and tt ~= rawget(_G, "ItemRefTooltip") then return end
		local okO, owner = pcall(tt.GetOwner, tt)
		owner = okO and owner or nil
		if owner and type(owner) == "table" and owner.bugiRew then return end
		if owner and panel and IsChildOf(owner, panel) then return end
		local okG, _, link = pcall(tt.GetItem, tt)
		link = (okG and Plain(link, "string")) or (data and Plain(data.hyperlink, "string")) or nil
		local id = (link and tonumber(link:match("item:(%d+)"))) or (data and Plain(data.id, "number")) or nil
		if not id then return end
		local key = link or id
		if tt.engUpTip == key then return end
		tt.engUpTip = key
		local info = ItemInfo(link or id)
		if not (info and LOC_SLOTS[info.loc]) then return end
		local added = false
		-- 1) Origem do item (chefe/masmorra, missão, saque, comerciante, leilão)
		local src, needQ = BaseSource(id, info)
		local AH = NS.Leilao
		local pr = AH and AH.Price and AH.Price(id)
		local canAH = pr ~= nil or info.bind == 2
		if src then
			if not needQ and pr then
				src = src .. " |cff66dd66· " .. L.UP_SRC_AH .. "|r"
			end
			local r, g, b = 1, 0.82, 0.4
			if needQ then r, g, b = 0.6, 0.58, 0.52 end
			tt:AddDoubleLine(L.UP_TT_SRC, src, 0.8, 0.8, 0.8, r, g, b)
			added = true
		elseif canAH then
			tt:AddDoubleLine(L.UP_TT_SRC, L.UP_SRC_AH, 0.8, 0.8, 0.8, 0.45, 0.85, 0.45)
			added = true
		end
		-- 2) % de melhoria referente ao equipado (exceto ao passar o mouse na sua própria ficha)
		local cf = rawget(_G, "CharacterFrame")
		if not (cf and IsChildOf(owner, cf)) then
			local snap = EqSnap()
			if snap.total > 0 and CanUse(snap.class, info, snap.level, snap.role, true) and ClassAllowed(link or info.link, info.id) then
				local sc = Score(link or info.link, snap.weights)
				if sc > 0 or (info.quality or 0) >= 2 then
					local slot = LOC_SLOTS[info.loc]
					local roleTag = " |cff9a8f7a(" .. snap.roleName .. ")|r"
					local e16, e17 = snap.eq[16] or 0, snap.eq[17] or 0
					if snap.ohSet then
						if snap.twoHand then e16 = 0 end
						if not snap.ohMatch then e17 = 0 end
					end
					local dwTip = info.loc == "INVTYPE_WEAPON" and M.CanDualWield(snap.class, snap.role)
						and (snap.mode == "auto" or snap.mode == "1h_dw")
					if dwTip then
						if not snap.twoHand or snap.ohSet then
							local mhPct = (sc - e16) / snap.total * 100
							local ohPct = (sc - e17) / snap.total * 100
							tt:AddDoubleLine(L.UP_MH, FmtPct(mhPct) .. roleTag, 0.8, 0.8, 0.8, 1, 1, 1)
							tt:AddDoubleLine(L.UP_OH, FmtPct(ohPct), 0.8, 0.8, 0.8, 1, 1, 1)
							added = true
						else
							local mhPct = (sc - (snap.eq[16] or 0)) / snap.total * 100
							tt:AddDoubleLine(L.UP_MH, FmtPct(mhPct) .. " |cff9a8f7a(" .. L.UP_TT_VS2H .. " · " .. snap.roleName .. ")|r",
								0.8, 0.8, 0.8, 1, 1, 1)
							added = true
						end
					elseif not (slot == 17 and snap.twoHand and not snap.ohSet) then
						local base
						if slot == 11 or slot == 13 then
							base = math.min(snap.eq[slot] or 0, snap.eq[slot + 1] or 0)
						elseif info.loc == "INVTYPE_2HWEAPON" then
							base = (snap.eq[16] or 0) + (snap.eq[17] or 0)
						elseif snap.ohSet and (slot == 16 or slot == 17) then
							base = slot == 16 and e16 or e17
						else
							base = snap.eq[slot] or 0
						end
						local pct = (sc - base) / snap.total * 100
						tt:AddDoubleLine(L.UP_TT_UP, FmtPct(pct) .. roleTag, 0.8, 0.8, 0.8, 1, 1, 1)
						added = true
					end
				end
			end
		end
		if added then tt:Show() end
	end

	local TDP = rawget(_G, "TooltipDataProcessor")
	if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
			pcall(ItemTip, tt, data)
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipSetItem", function(tt) pcall(ItemTip, tt) end)
		local ir = rawget(_G, "ItemRefTooltip")
		if ir and ir.HookScript then ir:HookScript("OnTooltipSetItem", function(tt) pcall(ItemTip, tt) end) end
	end
	if GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipCleared", function(tt) tt.engUpTip = nil end)
	end
	local ir = rawget(_G, "ItemRefTooltip")
	if ir and ir.HookScript then
		ir:HookScript("OnTooltipCleared", function(tt) tt.engUpTip = nil end)
	end
end

function M.PaintRewards()
	local buttons = RewardButtons()
	for _, b in ipairs(buttons) do
		if b.bugiMark then b.bugiMark:Hide() end
		b.bugiRew = nil
	end
	if not NS.db or D().questMarks == false then return end
	local qf = rawget(_G, "QuestInfoFrame")
	local log = qf and qf.questLog
	local choices, byIdx = {}, {}
	for _, b in ipairs(buttons) do
		local shown = b.IsShown and b:IsShown()
		if shown and b.type == "choice" and (b.objectType == nil or b.objectType == "item") then
			local id = b.GetID and b:GetID()
			local okL, link
			if log then
				okL, link = pcall(GetQuestLogItemLink, "choice", id)
			else
				okL, link = pcall(GetQuestItemLink, "choice", id)
			end
			local count = 1
			if log and GetQuestLogChoiceInfo then
				local okC, _, _, n = pcall(GetQuestLogChoiceInfo, id)
				if okC and type(n) == "number" then count = n end
			elseif GetQuestItemInfo then
				local okC, _, _, n = pcall(GetQuestItemInfo, "choice", id)
				if okC and type(n) == "number" then count = n end
			end
			if okL and type(link) == "string" and not IsSecret(link) then
				choices[#choices + 1] = { link = link, count = count }
				byIdx[#choices] = b
			end
		end
	end
	if #choices < 2 then return end -- uma só: não tem o que escolher
	local r = M.RewardMarks(choices)
	local okR, role, _, auto = pcall(M.Role)
	local okN, rname = pcall(M.RoleName, okR and role or nil)
	rname = okN and rname or ""
	for i, b in pairs(byIdx) do
		local g = r.gains[i]
		b.bugiRew = { gain = g, why = r.why[i], gold = r.gold == i, role = rname, vs = r.vs and r.vs[i], fixed = okR and auto == false }
		if not b.bugiTip and b.HookScript then
			b.bugiTip = true
			pcall(b.HookScript, b, "OnEnter", RewardTip)
		end
		-- só o que melhora ganha a % (verde); o porquê das outras fica na dica
		if r.gold == i or g then
			local m = RewardMark(b)
			m.coin:SetShown(r.gold == i)
			m.up:SetShown(r.up == i)
			m.pct:SetText(g and GainText({ gain = g }) or "")
			m:Show()
		end
	end
end

do
	local function Soon()
		if C_Timer and C_Timer.After then
			C_Timer.After(0.05, function() pcall(M.PaintRewards) end)
		else
			pcall(M.PaintRewards)
		end
	end
	if hooksecurefunc and rawget(_G, "QuestInfo_Display") then pcall(hooksecurefunc, "QuestInfo_Display", Soon) end
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_DETAIL", "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
	-- item ainda não carregado (recompensa nunca vista): refaz quando o jogo manda os dados
	local waiting = false
	ev:SetScript("OnEvent", function(_, e)
		if e ~= "GET_ITEM_INFO_RECEIVED" then return Soon() end
		local f = rawget(_G, "QuestInfoRewardsFrame")
		if waiting or not (f and f.IsVisible and f:IsVisible()) then return end
		waiting = true
		if C_Timer and C_Timer.After then
			C_Timer.After(0.3, function() waiting = false; pcall(M.PaintRewards) end)
		else
			waiting = false; pcall(M.PaintRewards)
		end
	end)
	M.RewardsSoon = Soon
end

------------------------------------------------------------------------
-- Aba da Engenhoca
------------------------------------------------------------------------
-- exemplo: a lista desenhada, com as suas melhorias de verdade (ou com as
-- peças que você usa, se ainda não houver lista)
local function UPPreview(card)
	local p = UI.Preview(card)
	local head = UI.Label(p, L.UP_TITLE, "GameFontNormalSmall", C.gold)
	head:SetPoint("TOPLEFT", 8, -22)
	local rows = {}
	for i = 1, 4 do
		local r = CreateFrame("Frame", nil, p)
		r:SetSize(NS.PREV_W - 16, 30)
		r:SetPoint("TOPLEFT", 8, -38 - (i - 1) * 34)
		UI.Box(r, { 0.2, 0.18, 0.15, 1 }, { 0.08, 0.07, 0.06, 1 })
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(22, 22)
		r.icon:SetPoint("LEFT", 4, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = UI.Label(r, "", "GameFontHighlightSmall")
		r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 1)
		r.name:SetWidth(110)
		r.name:SetWordWrap(false)
		r.where = UI.Label(r, "", "GameFontDisableSmall", C.muted)
		r.where:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 4, -1)
		r.where:SetWidth(110)
		r.where:SetWordWrap(false)
		r.gain = UI.Label(r, "", "GameFontNormalSmall", { 0.35, 0.95, 0.35 })
		r.gain:SetPoint("RIGHT", -6, 0)
		rows[i] = r
	end
	local acc = 9
	p:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 2 then return end
		acc = 0
		local list = {}
		local res = M.last
		if not res and NS.db then
			local ok, r2 = pcall(M.Compute)
			if ok then res = r2 end
		end
		for _, slot in ipairs(SLOT_ORDER) do
			local s = res and res.bySlot and res.bySlot[slot]
			if s and s.list[1] then list[#list + 1] = s.list[s.def or 1] end
		end
		if #list == 0 then
			-- sem lista ainda: as suas peças, com números de exemplo
			for i, slot in ipairs({ 1, 5, 7, 16 }) do
				local id = EquippedID(slot)
				local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
				list[#list + 1] = { example = true, icon = icon or 134400, name = SlotName(slot), gain = ({ 6.4, 3.1, 2.2, 1.5 })[i] }
			end
		end
		for i, r in ipairs(rows) do
			local it = list[i]
			r:SetShown(it ~= nil)
			if it and it.example then
				r.icon:SetTexture(it.icon)
				r.name:SetText(it.name)
				r.where:SetText(L.UP_PV_WHERE)
				r.gain:SetText(GainText({ gain = it.gain }))
			elseif it then
				r.icon:SetTexture(it.info.icon or 134400)
				r.name:SetText(it.info.link)
				r.where:SetText(it.where)
				r.gain:SetText(GainText(it))
			end
		end
	end)
	return p
end
NS.Previews = NS.Previews or {}
NS.Previews.up = UPPreview -- (o guia mostra o mesmo exemplo)

NS.AddPage({
	key = "upgrades", order = 50.3, title = L.UP_TITLE, sub = L.UP_SUB_TAB, group = "items", short = L.UP_TITLE,
	icon = "Interface\\Icons\\INV_Chest_Chain_05", desc = L.UP_DESC,
	build = function(body)
		local card = NS.CardAt(body, L.UP_TITLE, 0, 556)
		local tb = UI.Check(card, L.UP_OPT_TAB, function() return D().tab ~= false end, function(v)
			D().tab = v and true or false
			M.UpdateTab()
			NS.Refresh()
		end, L.UP_OPT_TAB_DESC)
		tb:SetPoint("TOPLEFT", 14, -34)
		tb:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local qs = UI.Check(card, L.UP_OPT_QUESTS, function() return D().quests ~= false end, function(v)
			D().quests = v and true or false
			ResetCandidates()
			dirty = true
			NS.Refresh()
		end)
		qs:SetPoint("TOPLEFT", 14, -78)
		qs:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local hn = UI.Check(card, L.UP_OPT_NOTICE, function() return D().huntNotice ~= false end, function(v)
			D().huntNotice = v and true or false
			NS.Refresh()
		end, L.UP_OPT_NOTICE_DESC)
		hn:SetPoint("TOPLEFT", 14, -112)
		hn:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local dw = UI.Check(card, L.UP_OPT_DGWIN, function() return D().dgWin ~= false end, function(v)
			D().dgWin = v and true or false
			if not v and M.DungeonWinHide then M.DungeonWinHide() end
			NS.Refresh()
		end, L.UP_OPT_DGWIN_DESC)
		dw:SetPoint("TOPLEFT", 14, -156)
		dw:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local qm = UI.Check(card, L.UP_OPT_QMARK, function() return D().questMarks ~= false end, function(v)
			D().questMarks = v and true or false
			pcall(M.PaintRewards)
			NS.Refresh()
		end, L.UP_OPT_QMARK_DESC)
		qm:SetPoint("TOPLEFT", 14, -200)
		qm:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local itip = UI.Check(card, L.UP_OPT_ITEMTIP, function() return D().itemTip ~= false end, function(v)
			D().itemTip = v and true or false
			NS.Refresh()
		end, L.UP_OPT_ITEMTIP_DESC)
		itip:SetPoint("TOPLEFT", 14, -244)
		itip:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local sa = UI.Slider(card, L.UP_OPT_AHEAD, 0, 5, 1, function() return tonumber(D().ahead) or 2 end,
			function(v) D().ahead = v; ResetCandidates(); dirty = true end,
			function(v) return string.format(L.UP_OPT_AHEAD_FMT, v) end)
		sa:SetPoint("TOPLEFT", 14, -300)
		sa:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local sp = UI.Slider(card, L.UP_OPT_PER_SLOT, 1, 5, 1, function() return tonumber(D().perSlot) or 3 end,
			function(v) D().perSlot = v; dirty = true end,
			function(v) return tostring(v) end)
		sp:SetPoint("TOPLEFT", 14, -352)
		sp:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local sm = UI.Slider(card, L.UP_OPT_MIN, 0, 30, 1, function() return tonumber(D().minTotal) or 5 end,
			function(v) D().minTotal = v; dirty = true end,
			function(v)
				local s = string.format("%.1f%%", v / 10)
				if L.DECIMAL == "," then s = s:gsub("%.", ",") end
				return s
			end)
		sm:SetPoint("TOPLEFT", 14, -404)
		sm:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		local how = UI.Label(card, L.UP_HOW, "GameFontHighlightSmall", C.muted)
		how:SetPoint("TOPLEFT", 14, -456)
		how:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		how:SetJustifyH("LEFT")
		local pv = UPPreview(card)
		local open = UI.PreviewButton(pv, L.UP_OPEN, function() M.Toggle(true) end)
		open:SetShown(rawget(_G, "CharacterFrame") ~= nil)
		-- nível dos itens na ficha (antes ficava em Tela e Chat > Personagem)
		if NS.SheetCard then NS.SheetCard(body, -566) end
	end,
})

-- /engenhoca melhorias: abre a lista (e mostra no chat o que achou)
NS.Slash = NS.Slash or {}
NS.Slash.melhorias = function()
	M.Toggle(true)
	-- a aba não achou as abas do jogo: mostra o que passa da borda direita
	local cf = rawget(_G, "CharacterFrame")
	if tab and cf and PlaceTab() == nil and tab.found == 0 and cf.GetRight and cf:GetRight() then
		local right = cf:GetRight()
		print("   abas: nenhuma achada; à direita da janela:")
		local n = 0
		local function Scan(parent, depth)
			for _, ch in ipairs({ parent:GetChildren() }) do
				local l, r, t, b = ch:GetLeft(), ch:GetRight(), ch:GetTop(), ch:GetBottom()
				if l and r and t and b and r > right + 4 and n < 12 and ch ~= tab and ch ~= panel then
					n = n + 1
					print(string.format("   %s %s %dx%d esq %+d", tostring(ch:GetName() or (ch.GetDebugName and ch:GetDebugName()) or "?"),
						tostring(ch:GetObjectType()), math.floor(r - l), math.floor(t - b), math.floor(l - right)))
				end
				if depth < 2 then Scan(ch, depth + 1) end
			end
		end
		pcall(Scan, cf, 0)
	end
	local res = M.Compute()
	NS.Print(string.format(L.UP_CHAT, L.UP_TITLE, RoleLabel(res), res.level))
	if res.noFDJ then print("   " .. L.UP_NO_FDJ) return end
	local n = 0
	for _, slot in ipairs(SLOT_ORDER) do
		local s = res.bySlot[slot]
		for _, it in ipairs(s and s.list or {}) do
			n = n + 1
			print(string.format("   %s: %s %s  (%s)", SlotName(slot), it.info.link, GainText(it), it.where))
		end
	end
	if n == 0 then print("   " .. ((res.loading or 0) > 0 and string.format(L.UP_LOADING, res.loading) or L.UP_NOTHING)) end
end

-- /engenhoca abas: como é a última aba do jogo (para acertar a nossa)
NS.Slash.abas = function()
	local cf = rawget(_G, "CharacterFrame")
	if not (cf and cf:IsShown()) then NS.Print("abra a janela do personagem (C) e digite de novo.") return end
	local tabs = SideTabs(cf)
	NS.Print(string.format("abas achadas: %d; a nossa copiou %s texturas", #tabs, tostring(tab and tab.skinned or 0)))
	table.sort(tabs, function(a, b) return (a:GetTop() or 0) > (b:GetTop() or 0) end)
	local ref = tabs[#tabs]
	if not ref then return end
	local l, t = ref:GetLeft() or 0, ref:GetTop() or 0
	print(string.format("   %s %s %dx%d", tostring(ref:GetName() or ref:GetDebugName() or "?"), ref:GetObjectType(),
		math.floor(ref:GetWidth() + 0.5), math.floor(ref:GetHeight() + 0.5)))
	local function Dump(f, depth)
		for _, rg in ipairs({ f:GetRegions() }) do
			if rg.IsObjectType and rg:IsObjectType("Texture") or (rg.GetObjectType and rg:GetObjectType() == "MaskTexture") then
				local layer = rg.GetDrawLayer and rg:GetDrawLayer() or rg:GetObjectType()
				local tex = (rg.GetAtlas and rg:GetAtlas()) or rg:GetTexture()
				print(string.format("   %s%s %s %s %dx%d em %+d,%+d %s", string.rep("  ", depth), layer or "?",
					rg:IsShown() and "" or "(oculta)", tostring(tex), math.floor((rg:GetWidth() or 0) + 0.5),
					math.floor((rg:GetHeight() or 0) + 0.5), math.floor((rg:GetLeft() or l) - l), math.floor((rg:GetTop() or t) - t),
					tostring(rg:GetName() or "")))
			end
		end
		if depth < 2 then
			for _, ch in ipairs({ f:GetChildren() }) do
				print(string.format("   %s> %s %s %dx%d", string.rep("  ", depth), ch:GetObjectType(), tostring(ch:GetName() or ""),
					math.floor((ch:GetWidth() or 0) + 0.5), math.floor((ch:GetHeight() or 0) + 0.5)))
				Dump(ch, depth + 1)
			end
		end
	end
	pcall(Dump, ref, 0)
end

------------------------------------------------------------------------
-- Janelinha "Melhorias aqui": ao entrar numa masmorra, os itens de lá
-- (chefes e missões) que melhoram o personagem na especialização de agora,
-- com a % (a mesma conta da aba). Só abre se houver alguma melhoria; é uma
-- opção (up.dgWin). Fechar = só volta na próxima masmorra; minimizar = só o
-- título. Arrasta pelo título. Nada roda fora da masmorra.
------------------------------------------------------------------------
do
	local W
	local rows = {}
	local MAXR, ROW_H, WIDTH, HEAD_H = 8, 30, 270, 42
	local tries = 0
	-- (a lista fica só na memória; no arquivo, só a masmorra, fechada e minimizada)
	local cur = {}
	local function St()
		if type(D().dgState) ~= "table" then D().dgState = {} end
		return D().dgState
	end
	-- os itens desta masmorra que melhoram (o melhor de cada, sem repetir), da maior % para a menor
	local function DungeonItems(name)
		local res = M.Compute("all")
		if type(res) ~= "table" or res.noFDJ then return nil end
		local minG = (tonumber(D().minTotal) or 5) / 10
		local best = {}
		for _, s in pairs(res.bySlot or {}) do
			if type(s) == "table" and not s.off then
				for _, it in ipairs(s.list or {}) do
					local id = it.info and it.info.id
					if id and (it.src == "boss" or it.src == "quest") and it.gain and it.gain >= minG and it.gain > 0
						and SameDungeon(it, name) and not (best[id] and best[id].gain >= it.gain) then
						best[id] = it
					end
				end
			end
		end
		local out = {}
		for _, it in pairs(best) do out[#out + 1] = it end
		table.sort(out, function(a, b) return a.gain > b.gain end)
		return out, res
	end
	local function Save()
		local p, _, rp, x, y = W:GetPoint()
		D().dgPos = { p = p, rp = rp, x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
	end
	local function Place()
		W:ClearAllPoints()
		local ps = D().dgPos
		if type(ps) == "table" and ps.p then
			W:SetPoint(ps.p, UIParent, ps.rp or ps.p, ps.x or 0, ps.y or 0)
		else
			-- (padrão: lado direito, abaixo do mapinha)
			W:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -250)
		end
	end
	local function Row(i)
		local r = rows[i]
		if r then return r end
		r = CreateFrame("Button", nil, W.body)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 6, -((i - 1) * ROW_H))
		r:SetPoint("RIGHT", W.body, "RIGHT", -6, 0)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(24, 24)
		r.icon:SetPoint("LEFT", 2, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.gain = UI.Label(r, "", "GameFontHighlight", C.on)
		r.gain:SetPoint("RIGHT", -2, 5)
		r.gain:SetJustifyH("RIGHT")
		r.name = UI.Label(r, "", "GameFontHighlightSmall")
		r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
		r.name:SetPoint("RIGHT", r.gain, "LEFT", -6, 0)
		r.name:SetWordWrap(false)
		r.sub = UI.Label(r, "", "GameFontDisableSmall", C.muted)
		r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, 0)
		r.sub:SetPoint("RIGHT", r, "RIGHT", -2, 0)
		r.sub:SetWordWrap(false)
		r:RegisterForClicks("LeftButtonUp")
		r:SetScript("OnEnter", function(self)
			if not self.link then return end
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
			GameTooltip:AddLine(L.UP_DG_FOOT, 0.6, 0.56, 0.48)
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- Shift: o link no chat · Ctrl: provador (o jeito do jogo)
		r:SetScript("OnClick", function(self)
			if self.link and HandleModifiedItemClick then pcall(HandleModifiedItemClick, self.link) end
		end)
		rows[i] = r
		return r
	end
	local function Build()
		if W then return W end
		W = CreateFrame("Frame", "EngenhocaDungeonUpgrades", UIParent)
		W:SetSize(WIDTH, HEAD_H)
		W:SetFrameStrata("MEDIUM")
		W:SetClampedToScreen(true)
		W:SetMovable(true)
		W:EnableMouse(true)
		W:RegisterForDrag("LeftButton")
		W:SetScript("OnDragStart", function(f) f:StartMoving() end)
		W:SetScript("OnDragStop", function(f) f:StopMovingOrSizing(); Save() end)
		UI.Box(W, C.line, C.bg)
		UI.Shadow(W)
		W.title = UI.Label(W, "", "GameFontNormal", C.gold)
		W.title:SetPoint("TOPLEFT", 10, -8)
		W.title:SetPoint("RIGHT", W, "RIGHT", -50, 0)
		W.title:SetWordWrap(false)
		W.sub = UI.Label(W, "", "GameFontHighlightSmall", C.muted)
		W.sub:SetPoint("TOPLEFT", 10, -24)
		W.sub:SetPoint("RIGHT", W, "RIGHT", -10, 0)
		W.sub:SetWordWrap(false)
		local close = UI.CloseButton(W, 18)
		close:SetPoint("TOPRIGHT", -5, -5)
		close:SetScript("OnClick", function()
			St().closed = true
			W:Hide()
		end)
		close:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.UP_DG_CLOSE_TT, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		close:HookScript("OnLeave", function() GameTooltip:Hide() end)
		-- minimizar / abrir: um traço (minimizar) ou um "+" (abrir), desenhados
		local mini = CreateFrame("Button", nil, W)
		mini:SetSize(18, 18)
		mini:SetPoint("RIGHT", close, "LEFT", -2, 0)
		mini.h = UI.Tex(mini, "ARTWORK", C.muted)
		mini.h:SetSize(9, 2)
		mini.h:SetPoint("CENTER")
		mini.v = UI.Tex(mini, "ARTWORK", C.muted)
		mini.v:SetSize(2, 9)
		mini.v:SetPoint("CENTER")
		mini:SetScript("OnClick", function()
			St().mini = not St().mini
			M.DungeonWinPaint()
		end)
		mini:SetScript("OnEnter", function(self)
			UI.Paint(self.h, C.white); UI.Paint(self.v, C.white)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(St().mini and L.UP_DG_OPEN or L.UP_DG_MINI, 1, 1, 1)
			GameTooltip:Show()
		end)
		mini:SetScript("OnLeave", function(self)
			UI.Paint(self.h, C.muted); UI.Paint(self.v, C.muted)
			GameTooltip:Hide()
		end)
		W.mini = mini
		W.body = CreateFrame("Frame", nil, W)
		W.body:SetPoint("TOPLEFT", 0, -HEAD_H)
		W.body:SetPoint("RIGHT", W, "RIGHT", 0, 0)
		W.foot = UI.Label(W, "", "GameFontDisableSmall", C.muted)
		W.foot:SetPoint("BOTTOMLEFT", 10, 7)
		W.foot:SetPoint("RIGHT", W, "RIGHT", -10, 0)
		W.foot:SetWordWrap(false)
		Place()
		W:Hide()
		return W
	end
	function M.DungeonWinPaint()
		if not W then return end
		local s = St()
		local items = cur.items or {}
		W.title:SetText(string.format(L.UP_DG_TITLE, cur.dshow or s.name or "?"))
		local roleTxt = L["UP_ROLE_" .. tostring(cur.role)] or tostring(cur.role or "")
		if #items == 1 then W.sub:SetText(string.format(L.UP_DG_SUB1, roleTxt))
		else W.sub:SetText(string.format(L.UP_DG_SUB, #items, roleTxt)) end
		W.mini.v:SetShown(s.mini and true or false)
		local n = math.min(#items, MAXR)
		for i, r in ipairs(rows) do if i > n then r:Hide() end end
		if s.mini then
			W.body:Hide()
			W.foot:Hide()
			W:SetHeight(HEAD_H)
			return
		end
		W.body:Show()
		W.body:SetHeight(n * ROW_H)
		for i = 1, n do
			local it, r = items[i], Row(i)
			local info = it.info
			r.link = info.link
			r.icon:SetTexture(info.icon or 134400)
			r.name:SetText(info.name or ("item " .. tostring(info.id)))
			local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality or 1]
			if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(C.text[1], C.text[2], C.text[3]) end
			r.gain:SetText(GainText(it))
			local who = it.boss and (it.src == "quest" and string.format(L.UP_H_QUEST_SHORT, it.boss) or it.boss)
				or (it.src == "quest" and L.UP_TAG_QUEST or L.UP_TAG_BOSS)
			local slotName = SlotName(it.vs or it.slot)
			r.sub:SetText(slotName and (who .. "  ·  " .. string.format(L.UP_DG_SWAP, slotName)) or who)
			r:Show()
		end
		-- rodapé só quando há mais itens; a dica do Shift+clique fica no tooltip
		local more = #items - n
		if more > 0 then
			W.foot:SetText(string.format(L.UP_DG_MORE, more))
			W.foot:Show()
			W:SetHeight(HEAD_H + n * ROW_H + 26)
		else
			W.foot:Hide()
			W:SetHeight(HEAD_H + n * ROW_H + 8)
		end
	end
	function M.DungeonWinHide()
		if W then W:Hide() end
	end
	-- refaz a janelinha daqui a pouco (a troca de especialização chega em vários eventos seguidos,
	-- e os talentos novos só ficam prontos depois): uma conta só, no fim
	local soon = 0
	function M.DungeonWinSoon(delay)
		soon = soon + 1
		local my = soon
		if not (C_Timer and C_Timer.After) then pcall(M.DungeonWin, true) return end
		C_Timer.After(delay or 1.5, function()
			if my == soon then pcall(M.DungeonWin, true) end
		end)
	end
	-- ao entrar (ou mudar de zona): abre se for masmorra e tiver melhoria
	function M.DungeonWin(quiet)
		local inInst, itype = false, nil
		if IsInInstance then inInst, itype = IsInInstance() end
		local name = inInst and GetInstanceInfo and (GetInstanceInfo()) or nil
		local s = St()
		if not inInst or (itype ~= "party" and itype ~= "raid") or type(name) ~= "string" or IsSecret(name) then
			-- saiu: esquece (na próxima entrada abre de novo)
			D().dgState = nil
			cur = {}
			if W then W:Hide() end
			return
		end
		if D().dgWin == false then return end
		local same = s.name == name
		-- /reload ou troca de área dentro da mesma masmorra: fechou = continua fechada
		if same and s.closed then return end
		if not same then
			D().dgState = { name = name, mini = false }
			s = St()
		end
		local items, res = DungeonItems(name)
		-- (o jogo ainda está carregando os itens: tenta de novo daqui a pouco)
		if res and (res.loading or 0) > 0 and tries < 3 and C_Timer and C_Timer.After then
			tries = tries + 1
			C_Timer.After(2, function() pcall(M.DungeonWin, true) end)
		else
			tries = 0
		end
		if not items or #items == 0 then
			if W then W:Hide() end
			return
		end
		cur.items = items
		cur.role = res and res.role
		cur.dshow = items[1].dshow or name
		Build()
		M.DungeonWinPaint()
		W:Show()
	end
end
