-- Engenhoca - Histórico das masmorras (gravação). Cada masmorra (party ou
-- raide) vira uma "corrida": quem estava no grupo (classe, nível, função,
-- equipamento e talentos de cada um, vistos por inspeção fora de combate),
-- cada luta (dano, cura, absorção, interrupções, dissipações, dano recebido e
-- mortes de cada um; chefe ou monstros), os saques e as rolagens. Guarda as
-- últimas 100. Os números vêm do medidor do próprio jogo (C_DamageMeter):
-- em combate eles chegam "secretos", então a gravação é feita logo DEPOIS de
-- cada luta, quando o jogo libera os números.
local _, NS = ...
local L = NS.L

local HI = {}
NS.Historico = HI
NS.DEFAULTS.hist = { on = true, inspect = true, runs = {}, records = {} }

local MAX_RUNS = 40 -- (cada masmorra ~70 KB no arquivo salvo, lido inteiro ao entrar)
local SAME_RUN = 30 * 60 -- voltou à mesma masmorra em até 30 min: é a mesma corrida
local function D() return NS.db.hist end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Plain(v, kind)
	if Secret(v) then return nil end
	if kind and type(v) ~= kind then return nil end
	return v
end
local function Now() return (time and time()) or 0 end
local function Short(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end
local function InCombat()
	if InCombatLockdown and InCombatLockdown() then return true end
	if UnitAffectingCombat then
		local ok, v = pcall(UnitAffectingCombat, "player")
		if ok and not Secret(v) and v then return true end
	end
	return false
end
HI.InCombat = InCombat

-- o que se grava de cada pessoa em cada luta (tipos do medidor do jogo)
local METRICS = {
	{ k = "dmg", enum = "DamageDone", fb = 0 }, { k = "heal", enum = "HealingDone", fb = 2 },
	{ k = "absorb", enum = "Absorbs", fb = 4 }, { k = "int", enum = "Interrupts", fb = 5 },
	{ k = "disp", enum = "Dispels", fb = 6 }, { k = "taken", enum = "DamageTaken", fb = 7 },
	{ k = "deaths", enum = "Deaths", fb = 9 },
}
HI.METRICS = METRICS
local function MType(m)
	local E = Enum and Enum.DamageMeterType
	return (E and E[m.enum]) or m.fb
end

function HI.HasMeter() return C_DamageMeter ~= nil and C_DamageMeter.GetAvailableCombatSessions ~= nil end

-- a luta mais nova que o medidor do jogo tem
local function LatestID()
	if not (C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then return nil end
	local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
	if not ok or type(list) ~= "table" then return nil end
	local best
	for _, s in ipairs(list) do
		local id = type(s) == "table" and Plain(s.sessionID, "number")
		if id and (not best or id > best) then best = id end
	end
	return best
end
HI.LatestID = LatestID

------------------------------------------------------------------------
-- A corrida atual
------------------------------------------------------------------------
local run          -- a corrida (entra na lista só com a 1ª luta)
local inside = false
local enc          -- o chefe da luta: { id, name, stop, kill }
local lastSeen     -- a última luta do medidor já gravada

function HI.Runs() return NS.db and D().runs or {} end
function HI.Current() return inside and run or nil end

local function Units()
	local out = { "player" }
	if IsInRaid and IsInRaid() then
		out = {}
		for i = 1, 40 do out[#out + 1] = "raid" .. i end
	else
		for i = 1, 4 do out[#out + 1] = "party" .. i end
	end
	return out
end

local function UnitKey(u)
	if not (UnitExists and UnitExists(u)) then return nil end
	local full = NS.FullName and NS.FullName(u)
	if full then return Short(full) end
	local ok, name = pcall(UnitName, u)
	return ok and Short(Plain(name, "string")) or nil
end

-- De qual personagem é a masmorra: quem gravou (o "você" daquela vez). A
-- lista fica na conta toda; a janela mostra só as do personagem logado.
function HI.MyKey() return UnitKey("player") end
function HI.OwnerOf(r)
	for k, p in pairs(r and r.players or {}) do
		if p.me then return k, p.class end
	end
end
function HI.IsMine(r, me, myClass)
	me = me or UnitKey("player")
	if not me then return true end
	local k, cls = HI.OwnerOf(r)
	if not k then return false end
	if k == me then return true end
	-- (gravada antes com o nome curto, "Tio": vale o 1º nome e a classe)
	if not myClass then
		local ok, _, c = pcall(UnitClass, "player")
		myClass = ok and Plain(c, "string") or nil
	end
	return k == me:match("^(%S+)") and cls ~= nil and cls == myClass
end
local mine = {}
function HI.MyRuns()
	local all = HI.Runs()
	local me = UnitKey("player")
	if not me then return all end
	local key = me .. "|" .. #all .. "|" .. tostring(all[1]) .. "|" .. tostring(all[#all])
	if mine.key ~= key then
		local ok, _, c = pcall(UnitClass, "player")
		local myClass = ok and Plain(c, "string") or nil
		local out = {}
		for _, r in ipairs(all) do
			if HI.IsMine(r, me, myClass) then out[#out + 1] = r end
		end
		mine.key, mine.list = key, out
	end
	return mine.list
end

-- junta as duas metades da mesma pessoa: "Wormy" (com itens, da inspeção)
-- e "Wormy Foot" (com as lutas). Masmorras gravadas antes guardaram assim.
function HI.MergeNames(r)
	local ps = r and r.players
	if type(ps) ~= "table" then return end
	local myFull = NS.FullName and NS.FullName("player")
	-- nome curto -> nomes completos que começam com ele
	local cands = {}
	for k in pairs(ps) do
		local first = type(k) == "string" and k:match("^(%S+)%s")
		if first and ps[first] then
			cands[first] = cands[first] or {}
			table.insert(cands[first], k)
		end
	end
	for first, list in pairs(cands) do
		local b = ps[first]
		local pick
		-- (dois "Tio" no grupo: Tio Ed e Tio Metal. Você = o seu nome completo;
		-- os outros pela classe; ainda em dúvida = não junta)
		if b and b.me and myFull then
			for _, k in ipairs(list) do if k == myFull then pick = k end end
		end
		if b and not pick then
			local same = {}
			for _, k in ipairs(list) do
				local ac = ps[k].class
				if not (b.class and ac) or ac == b.class then same[#same + 1] = k end
			end
			if #same == 1 then pick = same[1] end
		end
		if b and pick then
			local a2 = ps[pick]
			for f, v in pairs(b) do if a2[f] == nil then a2[f] = v end end
			ps[first] = nil
		end
	end
end

-- quem está no grupo agora (classe, nível, função)
local function Roster()
	if not run then return end
	for _, u in ipairs(Units()) do
		local key = UnitKey(u)
		if key then
			local p = run.players[key] or {}
			local _, cls = UnitClass(u)
			p.class = Plain(cls, "string") or p.class
			p.level = Plain(UnitLevel(u), "number") or p.level
			local role = UnitGroupRolesAssigned and Plain(UnitGroupRolesAssigned(u), "string")
			if role and role ~= "NONE" then p.role = role end
			if UnitIsUnit and UnitIsUnit(u, "player") then p.me = true end
			run.players[key] = p
		end
	end
end

------------------------------------------------------------------------
-- Equipamento e talentos (o seu direto; o dos outros por inspeção)
------------------------------------------------------------------------
local GEAR_SLOTS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }
local NO_ILVL = { [4] = true, [19] = true } -- camisa e tabardo: só aparência
local function ItemString(link)
	return type(link) == "string" and not Secret(link) and link:match("|H(item:[^|]+)|h") or nil
end
-- nível médio (sem camisa e tabardo)
local function GearIlvl(gear)
	local fn = C_Item and C_Item.GetDetailedItemLevelInfo
	if not fn then return nil end
	local sum, n = 0, 0
	for slot, s in pairs(gear or {}) do
		if not NO_ILVL[tonumber(slot)] then
			local okL, lv = pcall(fn, s)
			lv = okL and Plain(lv, "number")
			if lv and lv > 0 then sum, n = sum + lv, n + 1 end
		end
	end
	return n > 0 and math.floor(sum / n + 0.5) or nil
end
HI.GearIlvl = GearIlvl
-- os itens de alguém. "missing": peças que a pessoa veste mas que o jogo
-- ainda não carregou (o link vem vazio por um instante) — vale ler de novo
local function ReadGear(unit)
	local gear, missing = {}, 0
	for _, slot in ipairs(GEAR_SLOTS) do
		local ok, link = pcall(GetInventoryItemLink, unit, slot)
		local s = ok and ItemString(link)
		if s then
			gear[slot] = s
		elseif GetInventoryItemID then
			local okI, id = pcall(GetInventoryItemID, unit, slot)
			id = okI and Plain(id, "number")
			if id and id > 0 then
				missing = missing + 1
				if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
			end
		end
	end
	return gear, GearIlvl(gear), missing
end
HI.ReadGear = ReadGear

-- pontos em cada árvore de talentos (o Forever usa as três árvores clássicas
-- como "grupos" do sistema novo de talentos)
local function TreePoints(cfg)
	local T = C_Traits
	if not (T and cfg) then return nil end
	local okC, config = pcall(T.GetConfigInfo, cfg)
	local treeID = okC and type(config) == "table" and type(config.treeIDs) == "table" and Plain(config.treeIDs[1], "number")
	if not treeID then return nil end
	local okD, displays = pcall(T.GetGroupDisplayInfoByTreeID, treeID)
	if not okD or type(displays) ~= "table" then return nil end
	local groups, list = {}, {}
	for _, d in ipairs(displays) do
		local gid = type(d) == "table" and Plain(d.groupID, "number")
		if gid then
			local g = { n = Plain(d.displayName, "string") or "?", o = Plain(d.orderIndex, "number") or #list, p = 0, all = {} }
			groups[gid] = g
			list[#list + 1] = g
		end
	end
	local function SpellOf(info)
		local entryID = type(info.activeEntry) == "table" and Plain(info.activeEntry.entryID, "number")
			or (type(info.entryIDs) == "table" and Plain(info.entryIDs[1], "number"))
		if not entryID then return nil end
		local okE, entry = pcall(T.GetEntryInfo, cfg, entryID)
		local defID = okE and type(entry) == "table" and Plain(entry.definitionID, "number")
		if not defID then return nil end
		local okD2, def = pcall(T.GetDefinitionInfo, defID)
		return okD2 and type(def) == "table" and (Plain(def.spellID, "number") or Plain(def.overriddenSpellID, "number")) or nil
	end
	-- todos os talentos da árvore (escolhidos ou não), com a posição na grade.
	-- O talento pode estar em mais de um grupo: vale o primeiro que é árvore
	-- (antes só olhava o 1º grupo e perdia boa parte dos pontos)
	local xs, ys = {}, {}
	local okN, nodes = pcall(T.GetTreeNodes, treeID)
	for _, nodeID in ipairs(okN and type(nodes) == "table" and nodes or {}) do
		local ok, info = pcall(T.GetNodeInfo, cfg, nodeID)
		if ok and type(info) == "table" and type(info.groupIDs) == "table" and info.isVisible ~= false then
			local g
			for _, gid in ipairs(info.groupIDs) do
				g = groups[gid]
				if g then break end
			end
			if g then
				local rank = Plain(info.ranksPurchased, "number") or 0
				if rank <= 0 then rank = Plain(info.activeRank, "number") or 0 end
				g.p = g.p + rank
				local x, y = Plain(info.posX, "number"), Plain(info.posY, "number")
				g.all[#g.all + 1] = { s = SpellOf(info), r = rank, m = Plain(info.maxRanks, "number") or math.max(rank, 1), x = x, y = y }
				if x and y then xs[#xs + 1], ys[#ys + 1] = x, y end
			end
		end
	end
	-- a "casa" da grade: agrupa posições quase iguais (pequenos desalinhamentos
	-- de poucos pixels na mesma linha/coluna) antes de medir o passo entre casas
	local function Step(values)
		if #values < 2 then return nil end
		table.sort(values)
		local span = values[#values] - values[1]
		if span <= 0.5 then return nil end
		local tol = math.max(0.5, span * 0.03)
		local centers = {}
		local sum, cnt = values[1], 1
		for i = 2, #values do
			if values[i] - (sum / cnt) <= tol then
				sum, cnt = sum + values[i], cnt + 1
			else
				centers[#centers + 1] = sum / cnt
				sum, cnt = values[i], 1
			end
		end
		centers[#centers + 1] = sum / cnt
		local step
		for i = 2, #centers do
			local gap = centers[i] - centers[i - 1]
			if gap > tol and (not step or gap < step) then step = gap end
		end
		return step or span
	end
	local globalStepX, globalStepY = Step(xs) or 1, Step(ys) or 1
	table.sort(list, function(a, b) return a.o < b.o end)
	local out = {}
	for i, g in ipairs(list) do
		local minX, minY
		local gxs, gys = {}, {}
		for _, t in ipairs(g.all) do
			if t.x and t.y then
				minX = math.min(minX or t.x, t.x)
				minY = math.min(minY or t.y, t.y)
				gxs[#gxs + 1], gys[#gys + 1] = t.x, t.y
			end
		end
		local stepX = Step(gxs) or globalStepX
		local stepY = Step(gys) or globalStepY
		local tal, cells = nil, {}
		for _, t in ipairs(g.all) do
			t.row = (t.y and minY) and (math.floor((t.y - minY) / stepY + 0.5) + 1) or 99
			t.col = (t.x and minX) and (math.floor((t.x - minX) / stepX + 0.5) + 1) or 99
		end
		table.sort(g.all, function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end)
		for _, t in ipairs(g.all) do
			if t.r > 0 and t.s then
				tal = tal or {}
				tal[#tal + 1] = { s = t.s, r = t.r, m = t.m }
			end
			-- grade compacta: "linha.coluna.pontos.máximo.magia;..."
			if t.row < 99 and t.col < 99 then
				cells[#cells + 1] = t.row .. "." .. t.col .. "." .. t.r .. "." .. t.m .. "." .. (t.s or 0)
			end
		end
		out[i] = { n = g.n, p = g.p, tal = tal, g = #cells > 0 and table.concat(cells, ";") or nil }
	end
	return #out > 0 and out or nil
end
-- a grade gravada de volta em tabela: { {row, col, r, m, s}, ... }
function HI.GridNodes(tree)
	local s = type(tree) == "table" and tree.g
	if type(s) ~= "string" then return nil end
	local out = {}
	for row, col, r, m, sp in s:gmatch("(%d+)%.(%d+)%.(%d+)%.(%d+)%.(%d+)") do
		local rn, cn = tonumber(row), tonumber(col)
		if not rn or not cn or rn < 1 or rn > 15 or cn < 1 or cn > 8 then return nil end
		out[#out + 1] = { row = rn, col = cn, r = tonumber(r), m = tonumber(m), s = tonumber(sp) ~= 0 and tonumber(sp) or nil }
	end
	return #out > 0 and out or nil
end
-- o desenho das árvores de cada classe (igual para todo mundo da classe):
-- guardado na 1ª vez que alguém dela é lido, serve para mostrar em grade
-- os talentos gravados antes (que só tinham os escolhidos)
function HI.LearnLayout(class, trees)
	if type(class) ~= "string" or type(trees) ~= "table" or #trees == 0 then return end
	local out = {}
	for i, t in ipairs(trees) do
		if not HI.GridNodes(t) then return end
		out[i] = { n = t.n, g = (t.g:gsub("(%d+%.%d+%.)%d+(%.%d+%.%d+)", "%10%2")) }
	end
	local h = NS.db and NS.db.hist
	if not h then return end
	h.layouts = h.layouts or {}
	h.layouts[class] = out
end
function HI.WithLayout(trees, class)
	if type(trees) ~= "table" or #trees == 0 then return trees end
	local allOk = true
	for _, t in ipairs(trees) do
		if not HI.GridNodes(t) then allOk = false break end
	end
	if allOk then return trees end
	local h = NS.db and NS.db.hist
	local lay = class and h and h.layouts and h.layouts[class]
	if type(lay) ~= "table" then return trees end
	for _, base in ipairs(lay) do
		if not HI.GridNodes(base) then return trees end
	end
	local out = {}
	for i, base in ipairs(lay) do
		local src = trees[i]
		for _, t in ipairs(trees) do if t.n == base.n then src = t end end
		local rank = {}
		for _, tl in ipairs(src and src.tal or {}) do if tl.s then rank[tl.s] = tl.r end end
		local g = base.g:gsub("(%d+)%.(%d+)%.%d+%.(%d+)%.(%d+)", function(r, c, m, s)
			return r .. "." .. c .. "." .. (rank[tonumber(s)] or 0) .. "." .. m .. "." .. s
		end)
		out[i] = { n = base.n, p = src and src.p or 0, tal = src and src.tal, g = g }
	end
	return out
end
local function TreeTotal(trees)
	local n = 0
	for _, t in ipairs(type(trees) == "table" and trees or {}) do n = n + (tonumber(t.p) or 0) end
	return n
end
HI.TreeTotal = TreeTotal
local function MyConfig()
	local S = C_SpecializationInfo
	if S and S.GetActiveSpecGroup and S.GetCombatConfigIDForSpecGroup then
		local okG, g = pcall(S.GetActiveSpecGroup)
		local ok, cfg = pcall(S.GetCombatConfigIDForSpecGroup, okG and g or 1)
		if ok and Plain(cfg, "number") then return cfg end
	end
	if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
		local ok, cfg = pcall(C_ClassTalents.GetActiveConfigID)
		if ok and Plain(cfg, "number") then return cfg end
	end
end
HI.TreePoints = TreePoints

local function SelfGear()
	if not run then return end
	local key = UnitKey("player")
	if not key then return end
	local p = run.players[key] or { me = true }
	p.me = true
	p.gear, p.ilvl = ReadGear("player")
	if GetAverageItemLevel then
		local ok, _, eq = pcall(GetAverageItemLevel)
		eq = ok and Plain(eq, "number")
		if eq then p.ilvl = math.floor(eq + 0.5) end
	end
	p.trees = TreePoints(MyConfig()) or p.trees
	local okC, _, myClass = pcall(UnitClass, "player")
	HI.LearnLayout(okC and Plain(myClass, "string") or p.class, p.trees)
	p.seen = Now()
	run.players[key] = p
end

-- inspeção: uma pessoa por vez, fora de combate, sem atrapalhar você
local insp, tried = nil, {}
local function InspectTick()
	if not (run and inside and D().inspect) or InCombat() then return end
	if insp then
		if (GetTime() - insp.at) > 6 then insp = nil end -- o jogo não respondeu
		return
	end
	local frame = rawget(_G, "InspectFrame")
	if frame and frame:IsShown() then return end
	if not (NotifyInspect and CanInspect) then return end
	for _, u in ipairs(Units()) do
		local key = UnitKey(u)
		local p = key and run.players[key]
		-- sem itens, ou com peças que o jogo não tinha carregado: tenta (até 3 vezes)
		local need = p and not p.me and (not p.gear or (p.partial and (p.tries or 0) < 3))
		if need and (Now() - (tried[key] or 0)) > 60 then
			local ok, can = pcall(CanInspect, u)
			if ok and can then
				tried[key] = Now()
				insp = { unit = u, key = key, guid = UnitGUID(u), at = GetTime() }
				pcall(NotifyInspect, u)
				return
			end
		end
	end
end
-- grava o que a inspeção trouxe. Junta com o que já tinha (leituras de
-- antes podem ter pego peças que esta não pegou). Devolve quantas peças
-- o jogo ainda não carregou
local function SaveInspect(unit, key)
	local p = run and run.players[key]
	if not p or p.me then return false, 0 end
	if UnitKey(unit) ~= key then return false, 0 end -- (o grupo mudou de ordem)
	local gear, _, missing = ReadGear(unit)
	if not next(gear) then return false, missing end -- (o jogo ainda não mandou os itens)
	local merged = {}
	for slot, s in pairs(p.gear or {}) do merged[tonumber(slot) or slot] = s end
	for slot, s in pairs(gear) do merged[slot] = s end
	p.gear = merged
	p.ilvl = GearIlvl(merged) or p.ilvl
	p.partial = missing > 0 or nil
	local okR, race, raceFile = pcall(UnitRace, unit)
	if okR then
		p.race = Plain(race, "string") or p.race
		p.raceFile = Plain(raceFile, "string") or p.raceFile
	end
	local okS, sex = pcall(UnitSex, unit)
	p.sex = okS and Plain(sex, "number") or p.sex
	-- talentos: fica com a leitura mais completa
	local INS = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
	local trees = TreePoints(INS or -1)
	if trees and TreeTotal(trees) >= TreeTotal(p.trees) then p.trees = trees end
	HI.LearnLayout(p.class, trees)
	p.seen = Now()
	return true, missing
end
HI.SaveInspect = SaveInspect

-- lê de novo algumas vezes: o jogo manda as peças aos poucos
local function ReadLoop(cur, n)
	if insp ~= cur then return end
	local p = run and run.players[cur.key]
	local _, missing = SaveInspect(cur.unit, cur.key)
	if (n < 2 or (missing or 0) > 0) and n < 5 and C_Timer and C_Timer.After then
		cur.at = GetTime()
		C_Timer.After(1, function() ReadLoop(cur, n + 1) end)
		return
	end
	if p then p.tries = (p.tries or 0) + 1 end
	if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then pcall(ClearInspectPlayer) end
	insp = nil
end

local function OnInspect(guid)
	-- mesmo fora de masmorra: ao inspecionar alguém, aprende o desenho da árvore da classe
	local f0 = rawget(_G, "InspectFrame")
	local u0 = f0 and f0:IsShown() and f0.unit
	if u0 then
		local okC, _, cls = pcall(UnitClass, u0)
		local INS = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
		if okC and Plain(cls, "string") then
			pcall(HI.LearnLayout, Plain(cls, "string"), TreePoints(INS or -1))
		end
	end
	if not run then return end
	-- a inspeção da Engenhoca (uma por vez). Dentro da masmorra o jogo pode
	-- esconder o código do jogador: aí confia na fila em vez de comparar
	if insp then
		local a, b = Plain(guid, "string"), Plain(insp.guid, "string")
		if not (a and b) or a == b then
			if not insp.reading then
				insp.reading = true
				ReadLoop(insp, 1)
			end
			return
		end
	end
	-- a inspeção que VOCÊ abriu (janela do jogo) numa pessoa do grupo: aproveita
	-- (e lê de novo um pouco depois, para as peças que chegam atrasadas)
	local f = rawget(_G, "InspectFrame")
	local u = f and f:IsShown() and f.unit
	if u then
		local key = UnitKey(u)
		if key then
			pcall(SaveInspect, u, key)
			if C_Timer and C_Timer.After then
				C_Timer.After(1.5, function()
					if f:IsShown() and f.unit == u then pcall(SaveInspect, u, key) end
				end)
			end
		end
	end
end
HI.OnInspect = OnInspect

------------------------------------------------------------------------
-- Entrar / sair da masmorra
------------------------------------------------------------------------
local function InstanceNow()
	if not IsInInstance then return nil end
	local inInst, itype = IsInInstance()
	if not inInst or not (itype == "party" or itype == "raid") then return nil end
	local name, _, diffID, diffName, maxPlayers, _, _, instID = GetInstanceInfo()
	return { name = name, diff = diffName, diffID = diffID, size = maxPlayers, iid = instID, kind = itype }
end
-- em combate com um "quadro de chefe" do jogo (boss1): é luta de chefe
function HI.WatchBossUnit()
	if not (run and inside) or not InCombat() then return end
	if enc and not enc.stop then return end
	local okE, ex = pcall(UnitExists, "boss1")
	if not (okE and Plain(ex, "boolean")) then return end
	local okN, name = pcall(UnitName, "boss1")
	enc = { name = okN and Plain(name, "string") or L.HI_BOSS, fromUnit = true }
end

function HI.OnZone()
	if not NS.db then return end
	local inst = InstanceNow()
	if not inst then
		if run and inside then run.stop = Now() end
		inside = false
		return
	end
	inside = true
	local last = D().runs[1]
	local back = last and last.iid == inst.iid and (Now() - (last.last or last.start or 0)) < SAME_RUN
	if run and run.iid == inst.iid and (Now() - (run.last or run.start or 0)) < SAME_RUN then
		-- (a mesma corrida, ainda sem luta ou já gravada)
	elseif back then
		run = last
	else
		run = { start = Now(), name = inst.name, diff = inst.diff, diffID = inst.diffID, size = inst.size,
			iid = inst.iid, kind = inst.kind, players = {}, fights = {}, loot = {}, pending = true }
	end
	run.stop = nil
	Roster()
	SelfGear()
end

-- a corrida entra na lista com a 1ª luta (masmorra sem luta não conta)
local function Keep()
	if not (run and run.pending) then return end
	run.pending = nil
	local runs = D().runs
	table.insert(runs, 1, run)
	for i = #runs, MAX_RUNS + 1, -1 do runs[i] = nil end
	-- habilidades de cada luta: só nas 10 masmorras mais novas (o arquivo não incha)
	for i = 11, #runs do
		for _, f in ipairs(runs[i].fights or {}) do
			for _, p in pairs(f.players or {}) do p.sp = nil end
		end
	end
end

------------------------------------------------------------------------
-- Recordes: os 3 maiores DPS e HPS (seus e do grupo), separados pelo SEU
-- nível na hora (subindo de nível, os recordes antigos não tapam os novos).
-- Valem lutas de chefe ou de pelo menos 30 s (monstro que morre em 4 s
-- daria um DPS que nunca mais se bate). Nos seus, guarda o momento:
-- equipamento, atributos da ficha, talentos e buffs.
------------------------------------------------------------------------
local REC_MIN_DUR = 20
local REC_TOP = 3
HI.REC_MIN_DUR = REC_MIN_DUR
-- dano (DPS), cura (HPS) e tanque (dano aguentado por segundo)
HI.REC_METRICS = { "dps", "hps", "tank" }

local function Recs()
	local d = D()
	if type(d.records) ~= "table" then d.records = {} end
	local r = d.records
	r.me = r.me or {}
	r.group = r.group or {}
	for _, m in ipairs(HI.REC_METRICS) do
		r.me[m] = r.me[m] or {}
		r.group[m] = r.group[m] or {}
	end
	-- os seus recordes eram só por nível (um personagem tapava o outro do
	-- mesmo nível): agora por personagem e nível, "Tio Ed@20"
	if not r.perChar then
		for _, m in ipairs(HI.REC_METRICS) do
			local t, moved = r.me[m], {}
			for k, list in pairs(t) do
				if type(k) == "number" then
					for _, e in ipairs(type(list) == "table" and list or {}) do
						local nk = tostring(e.who or "?") .. "@" .. k
						moved[nk] = moved[nk] or {}
						table.insert(moved[nk], e)
					end
					t[k] = nil
				end
			end
			for k, l in pairs(moved) do t[k] = l end
		end
		r.perChar = true
	end
	return r
end
HI.Records = Recs

-- quem tanqueou a luta: a função marcada no grupo; sem marcação, quem
-- aguentou a maior parte do dano (pelo menos 35% do dano de todos)
local function IsTank(fight, key, role)
	if role then return role == "TANK" end
	local mine, all, best = 0, 0, 0
	for k, q in pairs(fight.players or {}) do
		local t = q.taken or 0
		all = all + t
		if k == key then mine = t end
		if t > best then best = t end
	end
	return mine > 0 and mine == best and all > 0 and mine / all >= 0.35
end
HI.IsTank = IsTank

-- valor por segundo de cada um numa luta (nil = a luta não vale)
local function FightValue(fight, p, m, key, rp)
	local dur = tonumber(fight.dur) or 0
	if dur < 1 or (dur < REC_MIN_DUR and not fight.boss) then return nil end
	local total
	if m == "dps" then total = p.dmg or 0
	elseif m == "hps" then total = (p.heal or 0) + (p.absorb or 0)
	else
		local role = rp and rp.role
		if role == "NONE" then role = nil end
		if not IsTank(fight, key, role) then return nil end
		total = p.taken or 0
	end
	if total <= 0 then return nil end
	return total / dur, total
end
HI.FightValue = FightValue

-- a sua ficha agora (só a sua: a dos outros o jogo não mostra)
local function MyStats()
	local st = {}
	local function Try(key, fn)
		local ok, v = pcall(fn)
		if ok and type(v) == "number" and not Secret(v) then st[key] = v end
	end
	for i, k in ipairs({ "STR", "AGI", "STA", "INT", "SPI" }) do
		Try(k, function() local _, eff = UnitStat("player", i); return eff end)
	end
	Try("HP", function() return UnitHealthMax("player") end)
	Try("MANA", function() return UnitPowerMax("player", 0) end)
	Try("AP", function() local b, p, n = UnitAttackPower("player"); return (b or 0) + (p or 0) + (n or 0) end)
	Try("ARMOR", function() local b, e = UnitArmor("player"); return e or b end)
	Try("SP", function()
		local best
		for s = 2, 7 do local v = GetSpellBonusDamage(s); if v and (not best or v > best) then best = v end end
		return best
	end)
	Try("HEAL", function() return GetSpellBonusHealing() end)
	Try("CRIT", function() return GetCritChance() end)
	Try("SCRIT", function()
		local best
		for s = 2, 7 do local v = GetSpellCritChance(s); if v and (not best or v > best) then best = v end end
		return best
	end)
	return st
end

local function MyBuffs()
	local out = {}
	local U = C_UnitAuras
	for i = 1, 40 do
		local a
		if U and U.GetAuraDataByIndex then
			local ok, d = pcall(U.GetAuraDataByIndex, "player", i, "HELPFUL")
			a = ok and d or nil
		end
		if type(a) ~= "table" then break end
		local name, icon = Plain(a.name, "string"), Plain(a.icon, "number") or Plain(a.icon, "string")
		local id = Plain(a.spellId, "number")
		if name then out[#out + 1] = { n = name, i = icon, id = id } end
		if #out >= 24 then break end
	end
	return out
end

local function MySnap()
	local gear, ilvl = ReadGear("player")
	if GetAverageItemLevel then
		local ok, _, eq = pcall(GetAverageItemLevel)
		eq = ok and Plain(eq, "number")
		if eq then ilvl = math.floor(eq + 0.5) end
	end
	return { gear = gear, ilvl = ilvl, stats = MyStats(), trees = TreePoints(MyConfig()), buffs = MyBuffs() }
end
HI.MySnap = MySnap

local function MyLevel(r)
	for _, p in pairs(r and r.players or {}) do
		if p.me and p.level then return p.level end
	end
	return Plain(UnitLevel and UnitLevel("player"), "number") or 0
end
HI.MyLevel = MyLevel

-- põe na lista se entrar entre os 3; devolve a posição (ou nil)
local function Insert(list, e, onePerPlayer)
	if onePerPlayer then
		for i, o in ipairs(list) do
			if o.who == e.who then
				if o.v >= e.v then return nil end
				table.remove(list, i)
				break
			end
		end
	end
	local pos = #list + 1
	for i, o in ipairs(list) do
		if e.v > o.v then pos = i break end
	end
	if pos > REC_TOP then return nil end
	table.insert(list, pos, e)
	for i = #list, REC_TOP + 1, -1 do list[i] = nil end
	return pos
end

-- confere uma luta; snap = tirar a foto do momento (luta que acabou agora)
function HI.CheckRecords(r, fight, snap)
	local recs = Recs()
	local lvl = MyLevel(r)
	local news = {}
	local mySnap
	for key, p in pairs(fight.players or {}) do
		local rp = r.players and r.players[key] or {}
		for _, m in ipairs(HI.REC_METRICS) do
			local v, total = FightValue(fight, p, m, key, rp)
			if v then
				local e = { v = v, total = total, dur = fight.dur, at = fight.at, run = r.start, dungeon = r.name,
					diff = r.diff, boss = fight.boss, who = key, class = p.class or rp.class, spec = p.spec or rp.spec,
					level = rp.level, my = lvl }
				if rp.me then
					local byLvl, mk = recs.me[m], tostring(key) .. "@" .. lvl
					byLvl[mk] = byLvl[mk] or {}
					local pos = Insert(byLvl[mk], e)
					if pos then
						if snap then mySnap = mySnap or MySnap(); e.snap = mySnap end
						news[#news + 1] = { m = m, pos = pos, e = e }
					end
				end
				local g = recs.group[m]
				g[lvl] = g[lvl] or {}
				local ge = {}
				for k2, v2 in pairs(e) do ge[k2] = v2 end
				if Insert(g[lvl], ge, true) then
					if rp.me then
						if snap then mySnap = mySnap or MySnap(); ge.snap = mySnap end
					elseif rp.gear then
						ge.snap = { gear = rp.gear, ilvl = rp.ilvl, trees = rp.trees }
					end
				end
			end
		end
	end
	return news
end

-- recordes a partir das masmorras já gravadas (sem a foto do momento)
function HI.RebuildRecords()
	local d = D()
	d.records = {}
	local runs = d.runs or {}
	for _, r in ipairs(runs) do pcall(HI.MergeNames, r) end
	for i = #runs, 1, -1 do
		local r = runs[i]
		for _, f in ipairs(r.fights or {}) do pcall(HI.CheckRecords, r, f, false) end
	end
	Recs().ver = 3
end

-- quantas lutas foram gravadas e quantas valem para recorde (para explicar
-- um pódio vazio)
function HI.FightCounts()
	local n, ok = 0, 0
	for _, r in ipairs(D().runs or {}) do
		for _, f in ipairs(r.fights or {}) do
			n = n + 1
			local dur = tonumber(f.dur) or 0
			if dur >= 1 and (dur >= REC_MIN_DUR or f.boss) then ok = ok + 1 end
		end
	end
	return n, ok
end

-- recorde novo: avisa no chat (o seu; 1º, 2º ou 3º)
local function Announce(news)
	for _, n in ipairs(news or {}) do
		local e = n.e
		NS.Print(string.format(L.HI_NEW_REC, n.pos, string.format("%.1f", e.v):gsub("%.", L.DECIMAL or "."),
			n.m == "dps" and "DPS" or "HPS", e.boss or e.dungeon or "?"))
	end
end
HI.Announce = Announce

------------------------------------------------------------------------
-- Depois de cada luta: os números de cada um (já sem segredo)
------------------------------------------------------------------------
-- habilidades de uma pessoa numa luta: "magia:total;magia:total" (as maiores)
local SPELL_KEYS = { dmg = true, heal = true, absorb = true, taken = true }
local SPELL_TOP = 8
local function SpellsOf(id, m, src)
	local fn = C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromID
	if not fn then return nil end
	local guid = Plain(src.sourceGUID, "string")
	if not guid and Plain(src.isLocalPlayer, "boolean") and UnitGUID then guid = Plain(UnitGUID("player"), "string") end
	if not guid then return nil end
	local ok, det = pcall(fn, id, MType(m), guid, Plain(src.sourceCreatureID, "number"))
	if not (ok and type(det) == "table" and type(det.combatSpells) == "table") then return nil end
	local list = {}
	for _, sp in ipairs(det.combatSpells) do
		local sv, sid = Plain(sp.totalAmount, "number"), Plain(sp.spellID, "number")
		if sv and sid and sv > 0 then list[#list + 1] = { sid, sv } end
	end
	if #list == 0 then return nil end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	local parts = {}
	for i = 1, math.min(SPELL_TOP, #list) do parts[i] = list[i][1] .. ":" .. math.floor(list[i][2] + 0.5) end
	return table.concat(parts, ";")
end
HI.SpellsOf = SpellsOf
-- de volta em tabela: { {id, total}, ... }
function HI.SpellList(s)
	local out = {}
	if type(s) ~= "string" then return out end
	for id, v in s:gmatch("(%d+):(%d+)") do out[#out + 1] = { tonumber(id), tonumber(v) } end
	return out
end

local function Snapshot()
	if not (run and inside and D().on) then return true end
	if InCombat() then return false end
	local id = LatestID()
	if not id or id == lastSeen then return false end
	local fight = { at = Now(), players = {} }
	for _, m in ipairs(METRICS) do
		local ok, s = pcall(C_DamageMeter.GetCombatSessionFromID, id, MType(m))
		if ok and type(s) == "table" then
			local dur = s.durationSeconds
			if Secret(dur) then return false end
			if type(dur) == "number" and dur > (fight.dur or 0) then fight.dur = dur end
			for _, src in ipairs(type(s.combatSources) == "table" and s.combatSources or {}) do
				local v, name = src.totalAmount, src.name
				if Secret(v) or Secret(name) then return false end -- o jogo ainda não liberou
				-- duração pelo próprio medidor: total ÷ por segundo
				local aps = Plain(src.amountPerSecond, "number")
				if type(v) == "number" and aps and aps > 0 and v / aps > (fight.durAlt or 0) then fight.durAlt = v / aps end
				local cls = Plain(src.classFilename, "string")
				local key = Short(Plain(name, "string"))
				if key and cls and cls ~= "" then -- (só jogadores)
					local p = fight.players[key] or { class = cls }
					p[m.k] = Plain(v, "number") or 0
					-- as habilidades (como o medidor mostra): as 8 maiores
					if SPELL_KEYS[m.k] and (Plain(v, "number") or 0) > 0 then
						local sp = SpellsOf(id, m, src)
						if sp then
							p.sp = p.sp or {}
							p.sp[m.k] = sp
						end
					end
					local spec = Plain(src.specIconID, "number")
					if spec and spec > 0 then p.spec = spec end
					fight.players[key] = p
				end
			end
		end
	end
	lastSeen = id
	-- duração: a do jogo; senão total ÷ por segundo; senão o tempo do combate
	if not (type(fight.dur) == "number" and fight.dur > 0) then
		fight.dur = fight.durAlt or ((HI.combatEnd and HI.combatStart and HI.combatEnd > HI.combatStart)
			and (HI.combatEnd - HI.combatStart) or nil)
	end
	fight.durAlt = nil
	if not next(fight.players) then return true end
	-- foi chefe?
	if enc and enc.stop and (Now() - enc.stop) < 60 then
		fight.boss, fight.bossID, fight.kill = enc.name, enc.id, enc.kill
		enc = nil
	end
	Keep()
	run.fights[#run.fights + 1] = fight
	run.last = Now()
	pcall(HI.MergeNames, run)
	local okR, news = pcall(HI.CheckRecords, run, fight, true)
	if okR then pcall(Announce, news) end
	if NS.HistWin and NS.HistWin.Changed then pcall(NS.HistWin.Changed) end
	for key, p in pairs(fight.players) do
		local rp = run.players[key] or {}
		rp.class = rp.class or p.class
		rp.spec = p.spec or rp.spec
		run.players[key] = rp
	end
	if NS.Medidor and NS.Medidor.HistChanged then pcall(NS.Medidor.HistChanged) end
	return true
end
HI.Snapshot = Snapshot

-- espera o jogo liberar os números: tenta a cada 2 s, até 10 vezes
local waiter = CreateFrame("Frame")
waiter:Hide()
local wTries, wAcc = 0, 0
waiter:SetScript("OnUpdate", function(self, e)
	wAcc = wAcc + e
	if wAcc < 2 then return end
	wAcc = 0
	wTries = wTries + 1
	local ok, done = pcall(Snapshot)
	if (ok and done) or wTries >= 10 then self:Hide() end
end)
local function WaitSnapshot()
	wTries, wAcc = 0, 1.5
	waiter:Show()
end
HI.WaitSnapshot = WaitSnapshot

------------------------------------------------------------------------
-- Saques e rolagens
------------------------------------------------------------------------
-- frase do jogo ("%s recebe saque: %s.") -> padrão que captura as partes
local function Pattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("%%%d?%$?([sd])", "\1%1")
	p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("\1s", "(.+)"):gsub("\1d", "(%%d+)")
	return "^" .. p .. "$"
end
HI.Pattern = Pattern
local lootPats
local function LootPats()
	if lootPats then return lootPats end
	lootPats = {}
	for _, k in ipairs({ "LOOT_ITEM", "LOOT_ITEM_MULTIPLE", "LOOT_ITEM_PUSHED", "LOOT_ITEM_PUSHED_MULTIPLE" }) do
		local p = Pattern(rawget(_G, k))
		if p then lootPats[#lootPats + 1] = { p = p, self = false } end
	end
	for _, k in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }) do
		local p = Pattern(rawget(_G, k))
		if p then lootPats[#lootPats + 1] = { p = p, self = true } end
	end
	return lootPats
end

local function Quality(link)
	if C_Item and C_Item.GetItemQualityByID then
		local ok, q = pcall(C_Item.GetItemQualityByID, link)
		if ok and Plain(q, "number") then return q end
	end
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if fn then
		local ok, _, _, q = pcall(fn, link)
		if ok then return Plain(q, "number") end
	end
end

-- o chefe mais recente da corrida (para dizer de quem caiu)
local function LastBoss()
	for i = #run.fights, 1, -1 do
		local f = run.fights[i]
		if f.boss and (Now() - (f.at or 0)) < 600 then return f.boss end
	end
end

function HI.OnLoot(msg)
	if not (run and inside and D().on) or type(msg) ~= "string" or Secret(msg) then return end
	for _, pt in ipairs(LootPats()) do
		local a, b, c = msg:match(pt.p)
		if a then
			local link, who
			for _, v in ipairs({ a, b, c }) do
				if type(v) == "string" and v:find("|Hitem:", 1, true) then link = v
				elseif type(v) == "string" and not tonumber(v) then who = v end
			end
			if pt.self then who = UnitKey("player") end
			who = Short(who and who:gsub("|H.-|h(.-)|h", "%1") or who)
			if link and who and (Quality(link) or 0) >= 2 then
				Keep()
				-- já tem a rolagem desse item (há pouco)? junta nela: é o mesmo saque
				for i = #run.loot, 1, -1 do
					local l = run.loot[i]
					if l.item == link and l.rolls and not l.got and (Now() - (l.at or 0)) < 300
						and (not l.who or l.who == who) then
						l.who, l.got = who, true
						return
					end
				end
				run.loot[#run.loot + 1] = { at = Now(), item = link, who = who, boss = LastBoss(), got = true }
			end
			return
		end
	end
end

-- rolagem terminou (histórico de saque do jogo): quem tirou quanto e quem levou
local ROLL_KIND = { [0] = "need", [1] = "need", [2] = "tm", [3] = "greed", [4] = "pass", [5] = "pass" }
function HI.OnRollDrop(encounterID, listID)
	if not (run and inside and D().on) then return end
	local LH = C_LootHistory
	if not (LH and LH.GetSortedInfoForDrop) then return end
	local ok, info = pcall(LH.GetSortedInfoForDrop, encounterID, listID)
	if not ok or type(info) ~= "table" then return end
	local link = Plain(info.itemHyperlink, "string")
	if not link then return end
	local rolls, winner = {}, nil
	for _, r in ipairs(type(info.rollInfos) == "table" and info.rollInfos or {}) do
		local name = Short(Plain(r.playerName, "string"))
		if name then
			local e = { who = name, class = Plain(r.playerClass, "string"), roll = Plain(r.roll, "number"),
				kind = ROLL_KIND[Plain(r.state, "number") or -1], win = r.isWinner == true or nil }
			rolls[#rolls + 1] = e
			if e.win then winner = name end
		end
	end
	if type(info.winner) == "table" and not winner then winner = Short(Plain(info.winner.playerName, "string")) end
	-- o mesmo item que caiu: o jogo avisa a cada um que rola (mesmo número
	-- de saque); senão junta com o "recebeu o saque" já anotado; senão cria
	local drop = tostring(Plain(encounterID, "number") or "?") .. ":" .. tostring(Plain(listID, "number") or "?")
	local entry
	for i = #run.loot, 1, -1 do
		local l = run.loot[i]
		if l.drop == drop and l.item == link then entry = l break end
	end
	if not entry then
		for i = #run.loot, 1, -1 do
			local l = run.loot[i]
			if l.item == link and not l.rolls and not l.drop and (Now() - l.at) < 600 then entry = l break end
		end
	end
	if entry then entry.drop = drop end
	if not entry then
		Keep()
		entry = { at = Now(), item = link, who = winner, boss = LastBoss(), drop = drop }
		run.loot[#run.loot + 1] = entry
	end
	entry.rolls, entry.who = rolls, winner or entry.who
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED",
		"ENCOUNTER_START", "ENCOUNTER_END", "CHAT_MSG_LOOT", "LOOT_HISTORY_UPDATE_DROP", "INSPECT_READY",
		"PLAYER_REGEN_DISABLED", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
		"PLAYER_EQUIPMENT_CHANGED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event, a, b, c, d, e5)
		if not NS.db then return end
		if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
			-- recordes das masmorras gravadas antes desta versão (uma vez)
			if type(D().records) ~= "table" or (tonumber(D().records.ver) or 0) < 3 then pcall(HI.RebuildRecords) end
			if lastSeen == nil then lastSeen = LatestID() or false end -- (lutas de antes não contam)
			-- o desenho das suas árvores (para as masmorras antigas aparecerem em grade)
			if event == "PLAYER_ENTERING_WORLD" then
				pcall(function()
					local _, myClass = UnitClass("player")
					HI.LearnLayout(Plain(myClass, "string"), TreePoints(MyConfig()))
				end)
			end
			HI.OnZone()
		elseif event == "GROUP_ROSTER_UPDATE" then
			Roster()
		elseif event == "PLAYER_REGEN_DISABLED" then
			HI.combatStart = GetTime()
		elseif event == "PLAYER_REGEN_ENABLED" then
			HI.combatEnd = GetTime()
			-- chefe visto pelo quadro de chefe (masmorra sem aviso de "luta de chefe")
			if enc and enc.fromUnit and not enc.stop then
				enc.stop = Now()
				local okD, dead = pcall(UnitIsDead, "boss1")
				enc.kill = okD and Plain(dead, "boolean") or nil
			end
			if run and inside then WaitSnapshot() end
		elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
			pcall(HI.WatchBossUnit)
		elseif event == "ENCOUNTER_START" then
			enc = { id = Plain(a, "number"), name = Plain(b, "string") }
		elseif event == "ENCOUNTER_END" then
			enc = enc or {}
			enc.id = Plain(a, "number") or enc.id
			enc.name = Plain(b, "string") or enc.name
			enc.kill = Plain(e5, "number") == 1
			enc.stop = Now()
		elseif event == "CHAT_MSG_LOOT" then
			pcall(HI.OnLoot, a)
		elseif event == "LOOT_HISTORY_UPDATE_DROP" then
			pcall(HI.OnRollDrop, a, b)
		elseif event == "INSPECT_READY" then
			pcall(OnInspect, a)
		elseif event == "PLAYER_EQUIPMENT_CHANGED" then
			if run and inside and not InCombat() then pcall(SelfGear) end
		end
	end)
	-- a fila de inspeção anda a cada 3 s
	local acc = 0
	ev:SetScript("OnUpdate", function(_, el)
		acc = acc + el
		if acc < 3 then return end
		acc = 0
		if NS.db then
			pcall(InspectTick)
			pcall(HI.WatchBossUnit)
		end
	end)
end
