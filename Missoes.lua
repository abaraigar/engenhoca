-- Engenhoca - Missões
-- Aba "Missões" (dentro do grupo Mapa), três coisas simples:
--   * ícone de missão na placa do monstro (espadinhas = matar, sacolinha =
--     pegar item, com o progresso "3/8"), nas placas do jogo e nas da Engenhoca;
--   * atalho para a opção do Questie "só as missões da zona atual";
--   * a seta NATIVA do jogo (super tracking): desligada, a missão que você
--     escolher, ou a mais perto sozinha.
-- Mob de missão: o jogo escreve na dica do monstro o título e o objetivo
-- ("3/8 Javali morto"); pelo diário descobrimos se é matar ou pegar item.
-- Mesmo jeito das placas do TioUI (código nosso). Em masmorra/combate a
-- dica pode vir escondida ("secreta"): aí o ícone some (falha quieto).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local Q = {}
NS.Missoes = Q

NS.DEFAULTS.quests = {
	plateIcon = true,  -- ícone de missão nas placas
	iconPos = "left",  -- "left" = à esquerda da barra (onde ficava o do Questie) | "above" = acima do nome
	-- seta: "off" | "pick" (a que você escolher; se nada escolhido, a do foco
	-- do Questie ou a 1ª do diário) | "near" (a mais perto, sozinha).
	-- Padrão "pick": é o jeito do próprio jogo (você manda), só que nunca
	-- fica sem seta quando você tem missão.
	arrow = "pick",
	itemGlow = true, -- item da missão (lista do Questie) brilha quando dá para usar
	useCorpse = true, -- botão para usar o item no corpo do monstro da missão
	progress = true,  -- aviso no alto da tela quando um objetivo sobe ("Item: 4/12")
}

local function D() return NS.db.quests end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v) return v ~= nil and not IsSecret(v) end
local function T(v) return type(v) == "table" and v or nil end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end

------------------------------------------------------------------------
-- Mob de missão
------------------------------------------------------------------------
local QUEST_ICONS = {
	kill  = { "Interface\\Icons\\Ability_DualWield", true },
	use   = { "Interface\\Icons\\INV_Misc_Rune_01", true }, -- (normalmente o ícone do próprio item)
	loot  = { "Interface\\Icons\\INV_Misc_Bag_07", true },
	other = { "Interface\\GossipFrame\\AvailableQuestIcon", false },
}
Q.ICONS = QUEST_ICONS
local objectiveTypes = {} -- nome do objetivo -> tipo no diário ("monster", "item"...)

-- "3/8 Javali morto", "Javali morto: 3/8" ou "Área explorada (45%)"
local function ParseObjective(text)
	if type(text) ~= "string" or IsSecret(text) then return nil end
	if text:find("%%") then
		local name, pct = text:match("^(.-)%s*%(?(%d+)%%%)?$")
		if pct then return name, tonumber(pct), 100 end
		return nil
	end
	local cur, goal, name = text:match("^(%d+)/(%d+)%s+(.+)$")
	if not cur then name, cur, goal = text:match("^(.-):%s*(%d+)/(%d+)$") end
	if cur then return name, tonumber(cur), tonumber(goal) end
	return nil
end

local qtCache -- (Questie: monstros de missão; logo abaixo)
local function RebuildQuestLog()
	wipe(objectiveTypes)
	if qtCache then wipe(qtCache) end
	local QL = C_QuestLog
	if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives) then return end
	local ok, n = pcall(QL.GetNumQuestLogEntries)
	if not ok or type(n) ~= "number" or IsSecret(n) then return end
	local sig = {}
	for i = 1, n do
		local okI, info = pcall(QL.GetInfo, i)
		if okI and type(info) == "table" and Plain(info.questID) and Plain(info.isHeader) and not info.isHeader then
			local okO, objs = pcall(QL.GetQuestObjectives, info.questID)
			if okO and type(objs) == "table" then
				for _, o in ipairs(objs) do
					if type(o.text) == "string" and not IsSecret(o.text) then sig[#sig + 1] = o.text end
					local name = ParseObjective(o.text)
					if name and type(o.type) == "string" and not IsSecret(o.type) then
						objectiveTypes[name] = o.type
					end
				end
			end
		end
	end
	-- o que está escrito nos objetivos: se não mudou, as placas não precisam ser relidas
	sig = table.concat(sig, "|")
	Q.logChanged = sig ~= Q.logSig
	Q.logSig = sig
end
Q.RebuildQuestLog = RebuildQuestLog

local function IsMyName(text)
	local me = UnitName("player")
	if type(me) ~= "string" or IsSecret(me) then return true end
	return text == me or text:sub(1, #me + 1) == me .. " "
end

local function QuestFallback(unit)
	local fn = C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest
	if not fn then return nil end
	local ok, r = pcall(fn, unit)
	if ok and not IsSecret(r) and r == true then return "other", nil end
	return nil
end

-- Plano B: o Questie sabe que monstros fazem parte de missões mesmo quando
-- o jogo não liga (ex.: "mate e use o item no corpo"). Usa a função pública
-- dele (QuestieTooltips.GetTooltip("m_" .. número do monstro)), a mesma que
-- põe as linhas da missão no balão. Guarda a resposta por 3 s por monstro.
qtCache = {}
local function QuestieUnit(unit)
	local okG, guid = pcall(UnitGUID, unit)
	if not okG or type(guid) ~= "string" or IsSecret(guid) then return nil end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	if not (npc and (kind == "Creature" or kind == "Vehicle")) then return nil end
	-- (NPC amigo: o Questie só ajuda com monstro de matar/coletar; num acampamento são
	-- dezenas de NPCs entrando na tela de uma vez)
	if UnitCanAttack then
		local okA, atk = pcall(UnitCanAttack, "player", unit)
		if okA and not IsSecret(atk) and atk == false then return nil end
	end
	local now = GetTime()
	local c = qtCache[npc]
	if c and now - c.at < 3 then return c.q, c.prog, c.item end
	c = { at = now }
	qtCache[npc] = c
	local ld = rawget(_G, "QuestieLoader")
	if not (type(ld) == "table" and ld.ImportModule) then return nil end
	local ok, lines = pcall(function()
		local QT = ld:ImportModule("QuestieTooltips")
		return QT and QT.GetTooltip and QT.GetTooltip("m_" .. npc)
	end)
	if not (ok and type(lines) == "table") then return nil end
	local any, prog, titles = false, nil, {}
	local open, done = 0, 0
	for _, v in pairs(lines) do
		if type(v) == "string" then
			any = true
			-- tira cores e ícones para achar o progresso ("2/3 ...") e o título ("[44] Nome")
			local plain = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
			local cur, goal = plain:match("(%d+)/(%d+)")
			cur, goal = tonumber(cur), tonumber(goal)
			if cur and goal then
				if cur < goal then open = open + 1 else done = done + 1 end
			end
			if cur and goal and cur < goal and not prog then prog = cur .. "/" .. goal end
			local title = plain:match("^%s*%[[^%]]*%]%s*(.-)%s*$")
			if title and title ~= "" then titles[#titles + 1] = title end
		end
	end
	-- (todos os objetivos deste monstro já completos, como "12/12": não é mais de missão)
	if done > 0 and open == 0 then any = false end
	if any then
		c.q, c.prog = "kill", prog
		-- a missão tem item para usar (botão do item na lista do Questie)? "use"
		local item = Q.ItemForTitles and Q.ItemForTitles(titles)
		if item then c.q, c.item = "use", item end
	end
	return c.q, c.prog, c.item
end
Q.QuestieUnit = QuestieUnit
function Q.ResetQuestieUnits() wipe(qtCache) end

-- Devolve tipo ("kill" | "loot" | "other") e progresso ("3/8"), ou nil
local function GetUnitQuest(unit)
	local okP, isPlayer = pcall(UnitIsPlayer, unit)
	if not okP or IsSecret(isPlayer) or isPlayer then return nil end
	local q, prog = Q.GameUnitQuest(unit)
	if q then
		-- o jogo diz "mate"; se o Questie sabe que a missão pede item, mostra o item
		if q == "kill" then
			local q2, _, item = QuestieUnit(unit)
			if q2 == "use" then return q2, prog, item end
		end
		return q, prog
	end
	return QuestieUnit(unit)
end

local function GameUnitQuest(unit)
	local okP, isPlayer = pcall(UnitIsPlayer, unit)
	if not okP or IsSecret(isPlayer) or isPlayer then return nil end
	local GetTip = C_TooltipInfo and C_TooltipInfo.GetUnit
	local LT = Enum and Enum.TooltipDataLineType
	if not (GetTip and LT and LT.QuestObjective) then return QuestFallback(unit) end
	local ok, data = pcall(GetTip, unit)
	if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
	local mine = false
	for i = 2, #data.lines do
		local line = data.lines[i]
		local text = line and line.leftText
		if text == nil then break end
		if IsSecret(text) then return QuestFallback(unit) end
		local kind = line.type
		if IsSecret(kind) then return QuestFallback(unit) end
		if kind == LT.QuestTitle then
			mine = true
		elseif LT.QuestPlayer and kind == LT.QuestPlayer then
			-- em grupo, cada um aparece com os próprios objetivos
			mine = IsMyName(text)
		elseif kind == LT.QuestObjective then
			if mine then
				local name, cur, goal = ParseObjective(text)
				if name and cur and goal and cur < goal then
					local t = objectiveTypes[name]
					local q = (t == "monster" and "kill") or (t == "item" and "loot") or "other"
					if goal == 100 and text:find("%%") then return q, cur .. "%" end
					return q, cur .. "/" .. goal
				end
			end
		else
			mine = false
		end
	end
	return nil
end
Q.GameUnitQuest = GameUnitQuest
Q.GetUnitQuest = GetUnitQuest

------------------------------------------------------------------------
-- Ícone na placa (as do jogo e as da Engenhoca)
------------------------------------------------------------------------
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local icons = setmetatable({}, { __mode = "k" }) -- placa -> nosso ícone
Q.icons = icons

local function NewIcon(plate)
	local q = CreateFrame("Frame", nil, plate)
	q:SetSize(16, 16)
	q:SetFrameLevel((plate.GetFrameLevel and plate:GetFrameLevel() or 1) + 20)
	q.bg = UI.Tex(q, "BACKGROUND", { 0, 0, 0, 1 })
	q.bg:SetAllPoints()
	q.icon = q:CreateTexture(nil, "ARTWORK")
	q.icon:SetPoint("TOPLEFT", 1, -1)
	q.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	q.text = q:CreateFontString(nil, "OVERLAY")
	q.text:SetFont(FONT, 10, "OUTLINE")
	q.text:SetTextColor(1, 0.82, 0)
	q:Hide()
	return q
end

local function Look(q, kind, item)
	local ic = QUEST_ICONS[kind] or QUEST_ICONS.other
	if kind == "use" and type(item) == "table" and item.tex then ic = { item.tex, true } end
	q.icon:SetTexture(ic[1])
	if ic[2] then q.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else q.icon:SetTexCoord(0, 1, 0, 1) end
	q.kind = kind
end

-- Lugar: acima do nome, do lado OPOSTO aos buffs (que ficam acima do nome
-- no lado escolhido na aba Placas). Placa do jogo sem a divisão ligada:
-- os debuffs do jogo ficam acima do nome à esquerda, então vai à direita.
local function Anchor(q, plate)
	local f = NS.db.frames
	local root = rawget(plate, "EngenhocaPlate")
	local ours = T(root) and root:IsShown() and NS.Placas and NS.Placas.On and NS.Placas.On()
	local name, bar, raid
	if ours then
		name, bar, raid = root.name, root.hp, root.raid
	else
		local uf = T(rawget(plate, "UnitFrame"))
		if uf and not (uf.IsForbidden and uf:IsForbidden()) then
			name, bar, raid = T(uf.name), T(uf.HealthBarsContainer), T(uf.RaidTargetFrame)
		end
	end
	-- à esquerda da barra: o ícone e, antes dele, o progresso; com marca de
	-- raide (que também fica à esquerda da barra), vai para o lado dela
	-- tamanho (o mesmo controle da marca de raide, na aba Placas)
	local ik = math.max(0.6, math.min(2.5, tonumber(f.npIconScale) or 1))
	q:SetSize(16 * ik, 16 * ik)
	q.text:SetFont(FONT, math.floor(10 * ik + 0.5), "OUTLINE")
	if D().iconPos ~= "above" and bar then
		q:ClearAllPoints()
		q.text:ClearAllPoints()
		-- a marca de raide sobe para cima da placa quando a Engenhoca arruma a
		-- placa (da Engenhoca, ou do jogo com a divisão ligada); senão ela fica
		-- à esquerda da barra e o ícone vai para o lado dela
		local raidLeft = not (ours or f.npSplit == true)
		local rel = bar
		if raidLeft and raid and raid.IsShown and raid:IsShown() then rel = raid end
		q:SetPoint("RIGHT", rel, "LEFT", -3, 0)
		q.text:SetPoint("RIGHT", q, "LEFT", -2, 0)
		q.side = "bar"
		return
	end
	local buffsAbove = ours or f.npSplit == true
	local side = "right"
	if buffsAbove then side = f.npAlign == "left" and "right" or "left" end
	q:ClearAllPoints()
	q.text:ClearAllPoints()
	if not (name and bar) then
		q:SetPoint("BOTTOM", plate, "TOP", 0, 0)
		q.text:SetPoint("LEFT", q, "RIGHT", 3, 0)
		return
	end
	if side == "left" then
		q:SetPoint("BOTTOMLEFT", name, "TOPLEFT", 0, 3)
		q.text:SetPoint("LEFT", q, "RIGHT", 3, 0)
	else
		-- (pela barra: o nome pode ser curto) acima da altura do nome
		local h = name.GetHeight and name:GetHeight()
		if not (type(h) == "number" and Plain(h) and h > 0 and h < 40) then h = 12 end
		q:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, h + 7)
		q.text:SetPoint("RIGHT", q, "LEFT", -3, 0)
	end
	q.side = side
end

local function PlateFor(unit)
	if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if not (ok and type(plate) == "table") then return nil end
	if plate.IsForbidden and plate:IsForbidden() then return nil end
	return plate
end

local function PlateUnit(plate)
	local u = rawget(plate, "namePlateUnitToken")
	if type(u) == "string" then return u end
	local uf = T(rawget(plate, "UnitFrame"))
	return uf and (uf.displayedUnit or uf.unit) or nil
end

local function UpdatePlate(plate, unit)
	if not NS.db then return end
	local q = icons[plate]
	if not D().plateIcon or not unit then
		if q then q:Hide() end
		return
	end
	local ok, kind, progress, item = pcall(GetUnitQuest, unit)
	if not (ok and kind) then
		if q then q:Hide() end
		return
	end
	if not q then
		q = NewIcon(plate)
		icons[plate] = q
	end
	Look(q, kind, item)
	q.text:SetText(progress or "")
	pcall(Anchor, q, plate)
	q:Show()
end
Q.UpdatePlate = UpdatePlate

function Q.RefreshAll()
	if not NS.db then return end
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	local ok, list = pcall(C_NamePlate.GetNamePlates)
	if not (ok and type(list) == "table") then return end
	local seen = {}
	for _, plate in ipairs(list) do
		if type(plate) == "table" and not (plate.IsForbidden and plate:IsForbidden()) then
			seen[plate] = true
			UpdatePlate(plate, PlateUnit(plate))
		end
	end
	for plate, q in pairs(icons) do
		if not seen[plate] then q:Hide() end
	end
end

-- o diário muda muito de uma vez: espera meio segundo e refaz tudo
local questPending = false
local function RequestAll(force)
	if force then Q.forceRefresh = true end
	if questPending then return end
	questPending = true
	local function Run()
		questPending = false
		Q.logChanged = true
		pcall(RebuildQuestLog)
		-- (o diário avisa muitas vezes sem mudar nada: relê as placas só se os objetivos mudaram)
		if Q.logChanged or Q.forceRefresh then Q.RefreshAll() end
		Q.forceRefresh = nil
	end
	if C_Timer and C_Timer.After then C_Timer.After(0.5, Run) else Run() end
end
Q.RequestAll = RequestAll

------------------------------------------------------------------------
-- Lista do Questie: "só as missões da zona atual" (opção do Questie)
------------------------------------------------------------------------
local function QuestieProfile()
	local q = rawget(_G, "Questie")
	local db = type(q) == "table" and T(q.db)
	return db and T(db.profile) or nil
end

function Q.HasQuestie() return QuestieProfile() ~= nil end

-- O Questie também põe um ícone de missão na placa (opção "nameplateEnabled"
-- dele). Com o nosso ligado, desliga o dele (e guarda como estava); com o
-- nosso desligado, devolve. Repete até o Questie terminar de carregar.
function Q.ApplyQuestieNameplate()
	local p = QuestieProfile()
	if not (p and NS.db) then return false end
	local d = D()
	if d.plateIcon then
		if p.nameplateEnabled ~= false then
			d.questieNameplate = p.nameplateEnabled -- (o que estava, para devolver)
			p.nameplateEnabled = false
			pcall(function()
				local loader = rawget(_G, "QuestieLoader")
				local np = loader and loader:ImportModule("QuestieNameplate")
				if np and np.HideCurrentFrames then np:HideCurrentFrames() end
			end)
		end
	elseif d.questieNameplate ~= nil then
		p.nameplateEnabled = d.questieNameplate
		d.questieNameplate = nil
	end
	return true
end

function Q.ZoneOnly()
	local p = QuestieProfile()
	return p ~= nil and p.trackerShowOnlyCurrentZoneQuests == true
end

function Q.SetZoneOnly(v)
	local p = QuestieProfile()
	if not p then return false end
	p.trackerShowOnlyCurrentZoneQuests = v and true or false
	-- redesenha o rastreador do Questie (API dele; se falhar, vale na próxima atualização)
	pcall(function()
		local loader = rawget(_G, "QuestieLoader")
		local tracker = loader and loader:ImportModule("QuestieTracker")
		if tracker and tracker.Update then tracker:Update() end
	end)
	return true
end

------------------------------------------------------------------------
-- Seta da missão (a do próprio jogo: C_SuperTrack)
------------------------------------------------------------------------
local ourSet = nil       -- última missão que a Engenhoca apontou
local pauseUntil = 0     -- "A mais perto": você escolheu outra na mão
local PAUSE = 60         -- ... então a Engenhoca espera 1 minuto
local NEAR_EVERY = 3     -- confere a mais perto a cada 3 s
local NEAR_GAIN = 0.6    -- só troca se a nova estiver bem mais perto (60% da distância²)

local function ST() return C_SuperTrack end

local function Current()
	local st = ST()
	if not (st and st.GetSuperTrackedQuestID) then return nil end
	local ok, v = pcall(st.GetSuperTrackedQuestID)
	if ok and type(v) == "number" and Plain(v) and v ~= 0 then return v end
	return nil
end
Q.Current = Current

local function SetQuest(id)
	local st = ST()
	if not (st and st.SetSuperTrackedQuestID) then return end
	ourSet = id
	pcall(st.SetSuperTrackedQuestID, id)
end

local function Clear()
	local st = ST()
	if not st then return end
	ourSet = 0
	if st.ClearAllSuperTracked then
		pcall(st.ClearAllSuperTracked)
	elseif st.SetSuperTrackedQuestID then
		pcall(st.SetSuperTrackedQuestID, 0)
	end
end

-- missões do diário: { { id, done }, ... } (sem os títulos de zona)
local function LogQuests()
	local out = {}
	local QL = C_QuestLog
	if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return out end
	local ok, n = pcall(QL.GetNumQuestLogEntries)
	if not ok or type(n) ~= "number" or IsSecret(n) then return out end
	for i = 1, n do
		local okI, info = pcall(QL.GetInfo, i)
		if okI and type(info) == "table" and Plain(info.questID) and Plain(info.isHeader) and not info.isHeader
			and not (Plain(info.isHidden) and info.isHidden) then
			local done = false
			if QL.IsComplete then
				local okC, c = pcall(QL.IsComplete, info.questID)
				done = okC and Plain(c) and c == true
			end
			out[#out + 1] = { id = info.questID, done = done }
		end
	end
	return out
end

local function InLog(id)
	for _, q in ipairs(LogQuests()) do
		if q.id == id then return true end
	end
	return false
end

local function QuestieFocus()
	local q = rawget(_G, "Questie")
	local db = type(q) == "table" and T(q.db)
	local ch = db and T(db.char)
	local f = ch and ch.TrackerFocus
	if type(f) == "number" and InLog(f) then return f end
end

local function FirstOpen()
	for _, q in ipairs(LogQuests()) do
		if not q.done then return q.id end
	end
end

local function Dist(id)
	local fn = C_QuestLog and C_QuestLog.GetDistanceSqToQuest
	if not fn then return nil end
	local ok, d = pcall(fn, id)
	if ok and type(d) == "number" and Plain(d) and d >= 0 then return d end
end

local function Nearest()
	local best, bestD
	for _, q in ipairs(LogQuests()) do
		if not q.done then
			local d = Dist(q.id)
			if d and (not bestD or d < bestD) then best, bestD = q.id, d end
		end
	end
	return best, bestD
end
Q.Nearest = Nearest

-- aplica o modo escolhido (why: "mode" = trocou na aba | "log" = diário
-- mudou | "tick" = conferência da "mais perto")
function Q.ApplyArrow(why)
	if not NS.db then return end
	local mode = D().arrow
	if mode == "off" then
		-- desligou agora: tira a missão que a Engenhoca tinha escolhido. Depois
		-- disso não mexe mais: a missão que VOCÊ escolher fica escolhida.
		if why == "mode" and Current() then Clear() end
	elseif mode == "pick" then
		-- você manda: só preenche quando não tem nenhuma escolhida
		if not Current() and why ~= "tick" then
			local id = QuestieFocus() or FirstOpen()
			if id then SetQuest(id) end
		end
	elseif mode == "near" then
		if why == "mode" then pauseUntil = 0 end
		if GetTime() < pauseUntil or Locked() then return end
		local id, d = Nearest()
		if not id then return end
		local cur = Current()
		if cur == id then return end
		if cur then
			local dc = Dist(cur)
			if dc and d > dc * NEAR_GAIN then return end -- não pula por pouca diferença
		end
		SetQuest(id)
	end
end

-- o jogo (ou você) trocou a seta
local dismissed -- missão cuja seta você escondeu (clique direito)
local function OnSuperTrackChanged()
	dismissed = nil -- escolheu (de novo) uma missão: a seta volta
	local mode = NS.db and D().arrow
	local cur = Current()
	if mode == "near" then
		-- não fomos nós: você escolheu na mão; a Engenhoca espera um pouco
		if cur and cur ~= ourSet then pauseUntil = GetTime() + PAUSE end
	end
end

------------------------------------------------------------------------
-- Seta da Engenhoca (quando a do jogo não aparece)
-- A seta na tela do jogo só existe quando ele sabe "navegar" até a missão
-- (C_Navigation); no Forever, nas missões clássicas, muitas vezes não sabe.
-- Aí a Engenhoca mostra a dele, acima do personagem: aponta para a missão
-- escolhida (onde o próprio jogo marca a missão no mapa) com a distância.
-- Conta: posição sua e da missão no mundo + para onde você está virado.
-- Em masmorra, sem posição ou com valor escondido: some (falha quieta).
------------------------------------------------------------------------
-- a mesma seta da viagem (veio do TioUI): fica verde quando você está de frente
-- lugar da seta pelo centro dela (arrastou com o mouse); vale para as duas setas
-- Minimizada: a mesma seta, pequena, no canto que você escolher (arrastar).
-- Clique na seta: minimiza / volta ao tamanho normal. Vale para as duas setas.
Q.MINI = 26
function Q.ArrowMini() return (NS.db and D().arrowMini == true) and true or false end
-- lugar da minimizada (centro em relação ao centro da tela); de saída, no alto
function Q.MiniPoint()
	local p = NS.db and D().arrowMiniPos
	if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then return NS.ScreenPos(p) end
	return 0, math.floor((UIParent:GetHeight() or 768) / 2 - 70)
end
function Q.SetArrowMini(v)
	D().arrowMini = v and true or nil
	Q.PlaceArrow()
	if NS.Travel and NS.Travel.PlaceArrow then NS.Travel.PlaceArrow() end
end

function Q.SaveArrowFrom(frame, dy)
	local cx, cy = frame:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (cx and ux) then return end
	local pos = NS.StampPos({ x = math.floor(cx - ux + 0.5), y = math.floor(cy + (dy or 0) - uy + 0.5) })
	if Q.ArrowMini() then D().arrowMiniPos = pos else D().arrowPos = pos end
	Q.PlaceArrow()
	if NS.Travel and NS.Travel.PlaceArrow then NS.Travel.PlaceArrow() end
end

function Q.ResetArrow()
	D().arrowPos = nil
	dismissed = nil
	Q.PlaceArrow()
	if NS.Travel and NS.Travel.PlaceArrow then NS.Travel.PlaceArrow() end
end

local ARROW_TEX = "Interface\\AddOns\\Engenhoca\\Media\\NavArrow"
local arrowF
local arrowWhy = "ainda não conferiu"

-- onde a missão está: mapa e x/y (0..1) — o próximo ponto do jogo, ou a
-- marca dela no mapa em que você está
local arrowSource = "?"
local QuestieSpot -- (logo abaixo)
local function QuestSpot(id, map)
	local QL = C_QuestLog
	if not (QL and id) then return nil end
	arrowSource = "do jogo"
	if QL.GetNextWaypoint then
		local ok, m, x, y = pcall(QL.GetNextWaypoint, id)
		if ok and Plain(m) and Plain(x) and Plain(y) and type(m) == "number" and type(x) == "number" then
			return m, x, y
		end
	end
	if map and QL.GetQuestsOnMap then
		local ok, list = pcall(QL.GetQuestsOnMap, map)
		if ok and type(list) == "table" then
			for _, q in ipairs(list) do
				if type(q) == "table" and Plain(q.questID) and q.questID == id and Plain(q.x) and Plain(q.y) then
					return map, q.x, q.y
				end
			end
		end
	end
	-- o jogo não marca: pergunta ao Questie
	local m, x, y, name = QuestieSpot(id)
	if m then
		arrowSource = "do Questie" .. (name and (": " .. tostring(name)) or "")
		return m, x, y
	end
	return nil
end

-- Plano B: o Questie sabe onde ficam os monstros/itens da missão (ou o NPC
-- de entrega, se ela já está completa). Usa as funções dele (sem copiar
-- nada) e guarda a resposta por 2 s, porque a conta dele percorre a lista.
local qsCache = { id = nil, at = 0 }
QuestieSpot = function(id)
	local now = GetTime()
	if qsCache.id == id and now - qsCache.at < 2 then
		return qsCache.map, qsCache.x, qsCache.y, qsCache.name
	end
	qsCache.id, qsCache.at, qsCache.map = id, now, nil
	local ld = rawget(_G, "QuestieLoader")
	if not (type(ld) == "table" and ld.ImportModule) then return nil end
	local ok, m, x, y, name = pcall(function()
		local QDB = ld:ImportModule("QuestieDB")
		local DU = ld:ImportModule("DistanceUtils")
		local ZDB = ld:ImportModule("ZoneDB")
		local quest = QDB and QDB.GetQuest and QDB.GetQuest(id)
		if not (quest and DU and DU.GetNearestSpawnForQuest and ZDB) then return nil end
		local spawn, zone, nm = DU.GetNearestSpawnForQuest(quest)
		if not (type(spawn) == "table" and zone and type(spawn[1]) == "number" and spawn[1] >= 0) then return nil end
		-- objetivo DENTRO de uma masmorra (ex.: os itens de Maraudon): o número é do
		-- mapa de dentro dela. Fora dela, a seta vai para a ENTRADA (antes ia para o
		-- mesmo ponto no mapa da zona: o centro da Desolação em vez de Maraudon)
		if ZDB.IsDungeonZone and ZDB.IsDungeonZone(zone) and ZDB.GetDungeonLocation then
			local inner = ZDB:GetUiMapIdByAreaId(zone)
			local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
			if not (inner and here == inner) then
				local locs = ZDB:GetDungeonLocation(zone)
				local e = type(locs) == "table" and locs[1]
				if type(e) == "table" and type(e[2]) == "number" then
					spawn, zone = { e[2], e[3] }, e[1]
					nm = (nm and (tostring(nm) .. " · ") or "") .. L.Q_DUNGEON_DOOR
				end
			end
		end
		local map = ZDB:GetUiMapIdByAreaId(zone)
		if type(map) ~= "number" then return nil end
		return map, spawn[1] / 100, spawn[2] / 100, nm
	end)
	if ok and m then
		qsCache.map, qsCache.x, qsCache.y, qsCache.name = m, x, y, name
		return m, x, y, name
	end
end
Q.QuestieSpot = QuestieSpot

-- posição no mundo (jardas) de um ponto do mapa
local function World(map, x, y)
	if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
	if not (ok and pos and pos.GetXY) then return nil end
	local okXY, wx, wy = pcall(pos.GetXY, pos)
	if okXY and Plain(wx) and Plain(wy) and type(wx) == "number" then return cont, wx, wy end
end

-- a seta do jogo está aparecendo? (aí a nossa fica quieta)
-- Não basta o jogo ter a "navegação": muitas vezes ele cria, mas deixa a seta
-- invisível (estado Inválido/Desativado). Só conta se o estado for "à vista"
-- ou "atrás de algo" (como o próprio jogo decide a transparência) e se o
-- quadro da seta dele estiver ligado.
local function GameNavState()
	local N = C_Navigation
	if not (N and N.GetFrame) then return "sem navegação" end
	local ok, f = pcall(N.GetFrame)
	if not ok or f == nil or IsSecret(f) then return "sem navegação" end
	local stf = rawget(_G, "SuperTrackedFrame")
	if stf and stf.IsShown and not stf:IsShown() then return "quadro do jogo escondido" end
	if not N.GetTargetState then return "visível" end
	local okS, st = pcall(N.GetTargetState)
	if not okS or not Plain(st) then return "estado escondido" end
	local E = Enum and Enum.NavigationState
	local occl, inr = (E and E.Occluded) or 1, (E and E.InRange) or 2
	if st == occl or st == inr then return "visível" end
	return "invisível (estado " .. tostring(st) .. ")"
end
local function GameArrowOn()
	return GameNavState() == "visível"
end

-- direção (radianos, como o jogo: 0 = norte, cresce para o oeste) e
-- distância até a missão; nil + motivo se não der
local function Bearing()
	local id = Current()
	if not id then return nil, "nenhuma missão escolhida" end
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil, "sem mapa" end
	local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
	if not (okM and Plain(map) and type(map) == "number") then return nil, "sem mapa (masmorra?)" end
	local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not (okP and pos and pos.GetXY) then return nil, "sem a sua posição (masmorra?)" end
	local px, py = pos:GetXY()
	if not (Plain(px) and type(px) == "number") then return nil, "sua posição escondida" end
	local qm, qx, qy = QuestSpot(id, map)
	if not qm then return nil, "nem o jogo nem o Questie sabem onde fica esta missão" end
	local c1, ax, ay = World(map, px, py)
	local c2, bx, by = World(qm, qx, qy)
	if not (ax and bx) then return nil, "sem posição no mundo" end
	local okF, facing = pcall(GetPlayerFacing)
	if not (okF and Plain(facing) and type(facing) == "number") then return nil, "o jogo esconde para onde você olha" end
	-- longe (portal, voo, barco): o mesmo plano do Shift+clique; a seta aponta
	-- para o próximo passo e o texto embaixo diz qual é
	if NS.Travel and NS.Travel.QuestGuide then
		local title
		if C_QuestLog and C_QuestLog.GetTitleForQuestID then
			local okT, t = pcall(C_QuestLog.GetTitleForQuestID, id)
			if okT and Plain(t) and type(t) == "string" then title = t end
		end
		local okG, gd = pcall(NS.Travel.QuestGuide, c1, ax, ay, c2, bx, by, title)
		if okG and type(gd) == "table" then
			if gd.flying then return false, gd.text end
			local angle = (math.atan2 or math.atan)(gd.y - ay, gd.x - ax)
			return angle - facing, gd.dist, gd.text, gd.eta
		end
	end
	if c1 ~= c2 then return nil, "missão em outro continente (sem caminho conhecido: pegue o barco/voo uma vez)" end
	-- no mundo: X cresce para o norte e Y para o oeste
	local dist = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	-- pela estrada (quando tem): aponta para o próximo ponto dela
	local tx, ty = bx, by
	if NS.Travel and NS.Travel.RoadNext then
		local ok, nx, ny = pcall(NS.Travel.RoadNext, c1, ax, ay, bx, by)
		if ok and nx then tx, ty = nx, ny end
	end
	local eta
	if NS.Travel and NS.Travel.WalkLeft then
		local ok, v = pcall(NS.Travel.WalkLeft, c1, ax, ay, bx, by)
		if ok and type(v) == "number" then eta = v end
	end
	local dn, dw = tx - ax, ty - ay
	local angle = (math.atan2 or math.atan)(dw, dn)
	return angle - facing, dist, nil, eta
end
Q.Bearing = Bearing

-- lugar da seta: centro em relação ao centro da tela (modo de edição)
local ARROW_POS = { x = 0, y = 170 }
function Q.PlaceArrow()
	if not arrowF then return end
	local mini = Q.ArrowMini()
	local x, y
	if mini then
		x, y = Q.MiniPoint()
	else
		local p = NS.db and D().arrowPos
		if not (type(p) == "table" and type(p.x) == "number" and type(p.y) == "number") then p = ARROW_POS end
		x, y = NS.ScreenPos(p)
	end
	local sz = mini and Q.MINI or 56
	arrowF:SetSize(sz, sz)
	if arrowF.dist then
		arrowF.dist:SetFont("Fonts\\FRIZQT__.TTF", mini and 10 or 14, "OUTLINE")
		arrowF.step:SetShown(not mini)
	end
	arrowF:ClearAllPoints()
	arrowF:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function ArrowFrame()
	if arrowF then return arrowF end
	arrowF = CreateFrame("Frame", "EngenhocaQuestArrow", UIParent)
	arrowF:SetSize(56, 56)
	arrowF:SetFrameStrata("MEDIUM")
	arrowF.tex = arrowF:CreateTexture(nil, "ARTWORK")
	arrowF.tex:SetTexture(ARROW_TEX)
	arrowF.tex:SetAllPoints()
	arrowF.dist = arrowF:CreateFontString(nil, "OVERLAY")
	arrowF.dist:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
	arrowF.dist:SetTextColor(1, 0.86, 0.45)
	arrowF.dist:SetPoint("TOP", arrowF, "BOTTOM", 0, -2)
	-- o passo (portal, voo, barco) quando o caminho não é só andar
	arrowF.step = arrowF:CreateFontString(nil, "OVERLAY")
	arrowF.step:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE")
	arrowF.step:SetPoint("TOP", arrowF.dist, "BOTTOM", 0, -3)
	arrowF.step:SetWidth(320)
	arrowF.step:SetTextColor(0.92, 0.9, 0.85)
	Q.PlaceArrow()
	-- solta: arrastar move; clique minimiza; clique direito esconde (volta ao escolher a missão de novo)
	arrowF:EnableMouse(true)
	arrowF:SetMovable(true)
	arrowF:SetClampedToScreen(true)
	arrowF:RegisterForDrag("LeftButton")
	arrowF:SetScript("OnMouseDown", function(self) self.moved = false end)
	arrowF:SetScript("OnDragStart", function(self)
		self.moved = true
		self:StartMoving()
	end)
	arrowF:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		Q.SaveArrowFrom(self)
	end)
	arrowF:SetScript("OnMouseUp", function(self, btn)
		if btn == "LeftButton" then
			if self.moved then return end -- (foi arrastar, não clique)
			GameTooltip:Hide()
			Q.SetArrowMini(not Q.ArrowMini())
			return
		end
		if btn ~= "RightButton" then return end
		dismissed = Current()
		self:Hide()
		GameTooltip:Hide()
		NS.Print(L.QS_ARROW_HIDDEN)
	end)
	arrowF:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.SEC_QS_ARROW, 1, 0.82, 0.2)
		GameTooltip:AddLine(Q.ArrowMini() and L.ARROW_MINI_UNDO or L.ARROW_MINI_DO, 0.8, 0.8, 0.8, true)
		GameTooltip:AddLine(L.QS_ARROW_TT, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	arrowF:SetScript("OnLeave", function() GameTooltip:Hide() end)
	arrowF:Hide()
	local acc, bacc = 0, 99
	local bCur, bAngle, bFlying, bDist, bStep, bEta
	arrowF:SetScript("OnShow", function() acc, bacc = 99, 99 end)
	arrowF:SetScript("OnUpdate", function(self, e)
		acc = acc + e
		bacc = bacc + e
		if acc < 0.066 then return end
		acc = 0
		local cur = Current()
		local moving = false
		if GetUnitSpeed then
			local okS, spd = pcall(GetUnitSpeed, "player")
			if okS and Plain(spd) and type(spd) == "number" and spd > 0 then moving = true end
		end
		local needBear = bCur ~= cur or bacc >= (moving and 0.25 or 0.6)
		if needBear then
			bacc, bCur = 0, cur
			local rot, dist, step, eta = Bearing()
			bDist, bStep, bEta = dist, step, eta
			if rot == false then
				bFlying, bAngle = true, nil
				arrowWhy = "em voo"
				self.tex:SetAlpha(0)
				self.dist:SetText(dist or "")
				self.step:SetText("")
				return
			end
			bFlying = false
			if not rot then
				bAngle = nil
				arrowWhy = dist
				self.tex:SetAlpha(0)
				self.dist:SetText("")
				self.step:SetText("")
				return
			end
			local okF, facing = pcall(GetPlayerFacing)
			bAngle = (okF and Plain(facing) and type(facing) == "number") and (rot + facing) or nil
			self.step:SetText(step or "")
			arrowWhy = step and ("mostrando a seta da Engenhoca: " .. step) or "mostrando a seta da Engenhoca"
			self.tex:SetAlpha(1)
			local txt = L.TR_ARROW_DIST:format(tostring(math.floor(dist + 0.5)))
			if eta and NS.Travel and NS.Travel.Clock then txt = txt .. "  |cffc8c0a8~" .. NS.Travel.Clock(eta) .. "|r" end
			self.dist:SetText(txt)
		end
		if bFlying or not bAngle then return end
		local okF, facing = pcall(GetPlayerFacing)
		if not (okF and Plain(facing) and type(facing) == "number") then return end
		local rot = bAngle - facing
		pcall(self.tex.SetRotation, self.tex, rot)
		local a = math.abs(((rot + math.pi) % (2 * math.pi)) - math.pi)
		if a < 0.25 then self.tex:SetVertexColor(0.55, 1, 0.45) else self.tex:SetVertexColor(1, 1, 1) end
	end)
	return arrowF
end

Q.ArrowFrame = function() return ArrowFrame() end
if NS.Movers then
	NS.Movers.Register({
		key = "arrow", name = L.MV_ARROW, order = 70,
		active = function() return D().arrow ~= "off" end,
		frame = function() return ArrowFrame() end,
		set = function(x, y)
			D().arrowPos = NS.StampPos({ x = x, y = y })
			Q.PlaceArrow()
			if NS.Travel and NS.Travel.PlaceArrow then NS.Travel.PlaceArrow() end
		end,
		reset = function()
			D().arrowPos = nil
			Q.PlaceArrow()
			if NS.Travel and NS.Travel.PlaceArrow then NS.Travel.PlaceArrow() end
		end,
	})
end

-- liga a nossa seta só quando há missão escolhida e a do jogo não aparece
function Q.UpdateOwnArrow()
	if not NS.db then return end
	-- com um caminho em andamento (Shift+clique no mapa), quem guia é a seta dele
	local traveling = NS.Travel and NS.Travel.Active and NS.Travel:Active()
	local cur = Current()
	local want = D().arrow ~= "off" and cur ~= nil and cur ~= dismissed and not GameArrowOn() and not traveling
	if want then
		ArrowFrame():Show()
	else
		if arrowF then arrowF:Hide() end
		arrowWhy = (cur ~= nil and cur == dismissed) and "escondida (clique direito); volta ao escolher a missão de novo" or traveling and "guiando um caminho (Shift+clique no mapa)" or GameArrowOn() and "a seta do jogo está aparecendo" or (D().arrow == "off" and "seta desligada" or "nenhuma missão escolhida")
	end
end
local arrowTick = CreateFrame("Frame")
local arrowAcc = 0
arrowTick:SetScript("OnUpdate", function(_, e)
	arrowAcc = arrowAcc + e
	if arrowAcc < 1.0 then return end
	arrowAcc = 0
	Q.UpdateOwnArrow()
end)

------------------------------------------------------------------------
-- Item da missão na lista do Questie: maior e brilhando quando dá para
-- usar. Os botões são do Questie (Questie_ItemButton1, 2...): a Engenhoca
-- só muda o tamanho (fora de combate: são botões seguros) e acende o
-- brilho do próprio jogo. "Dá para usar" = pronto (sem recarga) e o seu
-- alvo está ao alcance do item; se o item não usa alvo, você está perto do
-- objetivo da missão (lugar que o Questie conhece).
------------------------------------------------------------------------
local ITEM_BIG = 1.3 -- só enquanto dá para usar
local ITEM_NEAR = 80 -- jardas do objetivo

local function ItemButtons()
	local out = {}
	for i = 1, 60 do
		local b = rawget(_G, "Questie_ItemButton" .. i)
		if not b then break end
		out[#out + 1] = b
	end
	return out
end

local function ItemSize(b, big)
	if Locked() then return end
	local p, rel, rp, x, y = b:GetPoint(1)
	if p == "TOPLEFT" then
		-- o Questie acabou de pôr (tamanho e lugar dele): guarda
		local w = b:GetWidth()
		if b.tioK and b.tioK ~= 1 and b.tioBase and math.abs(w - b.tioBase * b.tioK) < 0.5 then w = b.tioBase end
		b.tioBase, b.tioAt, b.tioK = w, { rel, rp, x, y }, nil
	end
	if not (b.tioBase and b.tioAt and b.tioBase > 0) then return end
	local k = big and ITEM_BIG or 1
	if b.tioK == k then return end
	b.tioK = k
	local s = b.tioBase * k
	local a = b.tioAt
	b:ClearAllPoints()
	if k == 1 then
		b:SetPoint("TOPLEFT", a[1], a[2], a[3], a[4])
	else
		-- cresce para a esquerda e para baixo (o topo e o lado direito ficam
		-- no lugar: não cobre o nome da zona nem o texto da missão)
		b:SetPoint("TOPRIGHT", a[1], a[2], (a[3] or 0) + b.tioBase, a[4] or 0)
	end
	b:SetSize(s, s)
	for _, ch in ipairs({ b:GetChildren() }) do
		if ch.GetObjectType and ch:GetObjectType() == "Cooldown" then ch:SetSize(s - 4, s - 4) end
	end
end

-- brilho: o do jogo (o mesmo dos procs); sem ele, um nosso parecido
local function ItemGlow(b, on)
	if b.tioGlow == on then return end
	b.tioGlow = on
	local native = false
	if on then
		if ActionButton_ShowOverlayGlow then native = pcall(ActionButton_ShowOverlayGlow, b) end
	elseif ActionButton_HideOverlayGlow then
		native = pcall(ActionButton_HideOverlayGlow, b)
	end
	if native then return end
	if not b.tioGlowTex then
		local t = b:CreateTexture(nil, "OVERLAY")
		t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		t:SetBlendMode("ADD")
		t:SetVertexColor(1, 0.85, 0.3)
		t:SetPoint("TOPLEFT", -14, 14)
		t:SetPoint("BOTTOMRIGHT", 14, -14)
		local ag = t.CreateAnimationGroup and t:CreateAnimationGroup()
		if ag then
			ag:SetLooping("BOUNCE")
			local an = ag:CreateAnimation("Alpha")
			an:SetFromAlpha(1)
			an:SetToAlpha(0.35)
			an:SetDuration(0.5)
			t.ag = ag
		end
		b.tioGlowTex = t
	end
	local t = b.tioGlowTex
	t:SetShown(on)
	if t.ag then if on then t.ag:Play() else t.ag:Stop() end end
end

local function ItemReady(id)
	local fn = (C_Container and C_Container.GetItemCooldown) or rawget(_G, "GetItemCooldown")
	if fn then
		local ok, _, dur = pcall(fn, id)
		if ok and Plain(dur) and type(dur) == "number" and dur > 1.5 then return false end
	end
	local usable = (C_Item and C_Item.IsUsableItem) or rawget(_G, "IsUsableItem")
	if usable then
		local ok, u = pcall(usable, id)
		if ok and Plain(u) and u == false then return false end
	end
	return true
end

local function PlayerWorld()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
	local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
	if not (okM and Plain(map) and type(map) == "number") then return nil end
	local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not (okP and pos and pos.GetXY) then return nil end
	local px, py = pos:GetXY()
	if not (Plain(px) and type(px) == "number") then return nil end
	return World(map, px, py)
end

local function CanUseNow(b)
	local id = b.itemId
	if not id or not ItemReady(id) then return false end
	-- o item é de usar em alguém (tem alcance)? o jogo diz
	local targeted
	local hr = (C_Item and C_Item.ItemHasRange) or rawget(_G, "ItemHasRange")
	if hr then
		local ok, v = pcall(hr, id)
		if ok and Plain(v) then targeted = (v == true or v == 1) end
	end
	if UnitExists and UnitExists("target") then
		-- o alvo é um monstro DESTA missão, no estado certo (vivo/morto)?
		local q, _, item = QuestieUnit("target")
		local mine = q == "use" and item and item.id == id
		if mine then
			local okD, dead = pcall(UnitIsDead, "target")
			local how = Q.UseMode and Q.UseMode(b.questID) or "both"
			if okD and Plain(dead) then
				if dead and how == "live" then mine = false end
				if not dead and how == "corpse" then mine = false end
			end
		end
		if mine then
			-- e está ao alcance do item?
			local fn = (C_Item and C_Item.IsItemInRange) or rawget(_G, "IsItemInRange")
			if fn then
				local ok, r = pcall(fn, id, "target")
				if ok and Plain(r) and r == false then return false end
			end
			return true
		end
		if targeted ~= false then return false end
	end
	-- de usar em alguém: só com o alvo certo (acima)
	if targeted ~= false then return false end
	-- item sem alvo (usa no lugar): perto do objetivo da missão
	local q = b.questID
	if not q then return false end
	local qm, qx, qy = QuestieSpot(q)
	if not qm then return false end
	local c1, ax, ay = PlayerWorld()
	local c2, bx, by = World(qm, qx, qy)
	if not (c1 and c2 and c1 == c2) then return false end
	return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) <= ITEM_NEAR
end

function Q.UpdateItems()
	if not NS.db then return end
	local d = D()
	for _, b in ipairs(ItemButtons()) do
		local shown = b.IsVisible and b:IsVisible() and b.itemId ~= nil
		if shown then
			local can = d.itemGlow and CanUseNow(b) or false
			-- (o "cresce" saiu a pedido: só volta ao tamanho do Questie quem ainda estiver maior)
			if b.tioK and b.tioK ~= 1 then pcall(ItemSize, b, false) end
			ItemGlow(b, d.itemGlow and can or false)
		elseif b.tioGlow then
			ItemGlow(b, false)
		end
	end
end
-- item da missão pelo título (o botão do item na lista do Questie sabe a missão)
function Q.ItemForTitles(titles)
	if not (titles and #titles > 0 and C_QuestLog and C_QuestLog.GetTitleForQuestID) then return nil end
	for _, b in ipairs(ItemButtons()) do
		local id, qid = b.itemId, b.questID
		if id and qid then
			local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
			if ok and Plain(t) then
				for _, want in ipairs(titles) do
					if t == want then
						local tex = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
							or (GetItemIcon and GetItemIcon(id)) or "Interface\\Icons\\INV_Misc_Rune_01"
						return { id = id, tex = tex, quest = qid }
					end
				end
			end
		end
	end
end

------------------------------------------------------------------------
-- Usar o item no corpo: o alvo é um monstro MORTO de missão "mate e use
-- o item" -> botão grande com o item (clicou, usou no alvo). Botão seguro:
-- o jogo só deixa mostrar/esconder fora de combate (se morreu na luta,
-- aparece quando a luta acaba).
------------------------------------------------------------------------
local useBtn
local usedGUID, pendingGUID = {}, nil
local USE_POS = { x = 0, y = -150 }

local function PlaceUse()
	if not useBtn or Locked() then return end
	local p = NS.db and D().usePos
	if not (type(p) == "table" and type(p.x) == "number" and type(p.y) == "number") then p = USE_POS end
	useBtn:ClearAllPoints()
	useBtn:SetPoint("CENTER", UIParent, "CENTER", NS.ScreenPos(p))
end

local function UseButton()
	if useBtn then return useBtn end
	-- o porta-botão some sozinho em combate (o jogo cuida: "[combat] hide"):
	-- assim o botão nunca fica parado na tela durante a luta
	local holder = CreateFrame("Frame", "EngenhocaUseItemHolder", UIParent, "SecureHandlerStateTemplate")
	holder:SetAllPoints(UIParent)
	if RegisterStateDriver then pcall(RegisterStateDriver, holder, "visibility", "[combat] hide; show") end
	local b = CreateFrame("Button", "EngenhocaUseItem", holder, "SecureActionButtonTemplate")
	b:SetSize(52, 52)
	b:SetFrameStrata("HIGH")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "item")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local glow = b:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(1, 0.85, 0.3)
	glow:SetSize(96, 96)
	glow:SetPoint("CENTER")
	local ag = glow.CreateAnimationGroup and glow:CreateAnimationGroup()
	if ag then
		ag:SetLooping("BOUNCE")
		local an = ag:CreateAnimation("Alpha")
		an:SetFromAlpha(1)
		an:SetToAlpha(0.35)
		an:SetDuration(0.5)
		ag:Play()
	end
	b.text = b:CreateFontString(nil, "OVERLAY")
	b.text:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
	b.text:SetTextColor(1, 0.86, 0.45)
	b.text:SetPoint("TOP", b, "BOTTOM", 0, -4)
	b.text:SetText(L.QS_USE_CORPSE)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	hl:SetAllPoints()
	b:SetScript("PostClick", function(self) pendingGUID = { guid = self.guid, at = GetTime(), qid = self.qid } end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.itemId and GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, self.itemId) end
		GameTooltip:AddLine(L.QS_USE_CORPSE_TT, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:Hide()
	useBtn = b
	PlaceUse()
	return b
end
Q.UseButton = function() return UseButton() end

-- Usar o item no CORPO (mate e use) ou no monstro VIVO (use e mate)?
-- Pelo texto da missão: fala de corpo/cadáver/restos/morto = no corpo. Sem
-- texto: os dois. E o próprio jogo ensina: usou no vivo e ele respondeu
-- "O alvo está vivo" -> essa missão é no corpo (fica guardado).
local CORPSE_WORDS = { "cadáver", "cadaver", "corpo", "carcaça", "carcaca", "restos", "corpse", "remains", "carcass" }
-- palavras inteiras ("morto", mas não "mortos-vivos"; "dead", mas não "undead")
local CORPSE_PATTERNS = { "%f[%a]mort[oa]s?%f[^%a%-]", "%f[%a]dead%f[^%a%-]", "%f[%a]slain%f[%A]" }
local useMode = {}
local function QuestText(qid)
	local out = ""
	-- o Questie tem o texto dos objetivos de cada missão
	local ld = rawget(_G, "QuestieLoader")
	if type(ld) == "table" and ld.ImportModule then
		pcall(function()
			local quest = ld:ImportModule("QuestieDB").GetQuest(qid)
			local d = quest and (quest.Description or quest.objectivesText)
			if type(d) == "table" then out = table.concat(d, " ") elseif type(d) == "string" then out = d end
		end)
	end
	-- e o diário do jogo (descrição e objetivos) desta missão
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID and GetQuestLogQuestText then
		local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
		if ok and Plain(idx) and type(idx) == "number" then
			local okT, desc, obj = pcall(GetQuestLogQuestText, idx)
			if okT then
				if type(desc) == "string" and not IsSecret(desc) then out = out .. " " .. desc end
				if type(obj) == "string" and not IsSecret(obj) then out = out .. " " .. obj end
			end
		end
	end
	return out
end
local function UseMode(qid)
	if not qid then return "both" end
	local learned = NS.db and D().useLearn
	if type(learned) == "table" and learned[qid] then return learned[qid] end
	if useMode[qid] then return useMode[qid] end
	-- (só A-Z: o lower() comum pode estragar letras acentuadas)
	local t = QuestText(qid):gsub("[A-Z]", string.lower)
	if t:match("^%s*$") then return "both" end
	local mode = "live"
	for _, w in ipairs(CORPSE_WORDS) do
		if t:find(w, 1, true) then mode = "corpse" break end
	end
	for _, pat in ipairs(CORPSE_PATTERNS) do
		if mode == "live" and t:find(pat) then mode = "corpse" end
	end
	useMode[qid] = mode
	return mode
end
Q.UseMode = UseMode
function Q.ResetUseModes() wipe(useMode) end

-- o jogo recusou o item: aprende se a missão é no corpo ou no vivo
local function Learn(qid, mode)
	if not (NS.db and qid) then return end
	local d = D()
	if type(d.useLearn) ~= "table" then d.useLearn = {} end
	d.useLearn[qid] = mode
	useMode[qid] = nil
end
Q.Learn = Learn

-- o que mostrar: item, o monstro (GUID) e "corpse"/"live", ou nil
local function WantUse()
	if not D().useCorpse then return nil end
	if not (UnitExists and UnitExists("target")) then return nil end
	local okG, guid = pcall(UnitGUID, "target")
	if not okG or not Plain(guid) or usedGUID[guid] then return nil end
	local q, prog, item = QuestieUnit("target")
	if not (q == "use" and item and prog) then return nil end
	local okD, dead = pcall(UnitIsDead, "target")
	if not okD or not Plain(dead) then return nil end
	local mode = UseMode(item.quest)
	if dead and (mode == "corpse" or mode == "both") then return item, guid, "corpse" end
	if not dead and (mode == "live" or mode == "both") then return item, guid, "live" end
end

function Q.UpdateUse()
	if not NS.db or Locked() then return end
	local item, guid, how = WantUse()
	if not item then
		if useBtn then useBtn:Hide() end
		return
	end
	local b = UseButton()
	b.text:SetText(how == "live" and L.QS_USE_LIVE or L.QS_USE_CORPSE)
	if b.itemId ~= item.id then
		b:SetAttribute("item", "item:" .. item.id)
		b.icon:SetTexture(item.tex)
		b.itemId = item.id
	end
	b.guid = guid
	b.qid = item.quest
	-- longe do corpo: mais apagado (o jogo diz o alcance do item)
	local fn = (C_Item and C_Item.IsItemInRange) or rawget(_G, "IsItemInRange")
	local alpha = 1
	if fn then
		local ok, r = pcall(fn, item.id, "target")
		if ok and Plain(r) and r == false then alpha = 0.5 end
	end
	b:SetAlpha(alpha)
	b:Show()
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "UI_ERROR_MESSAGE" }) do pcall(ev.RegisterEvent, ev, e) end
	pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	ev:SetScript("OnEvent", function(_, event, _, msg)
		if event == "UI_ERROR_MESSAGE" then
			if type(msg) ~= "string" or IsSecret(msg) then return end
			local alive = rawget(_G, "SPELL_FAILED_TARGET_NOT_DEAD")   -- "O alvo está vivo"
			local dead = rawget(_G, "SPELL_FAILED_TARGETS_DEAD")       -- "Seu alvo está morto"
			local p = pendingGUID
			local fromBtn = p and p.qid and GetTime() - p.at < 3
			if type(alive) == "string" and msg == alive then
				-- usou no vivo (pelo nosso botão ou pelo do Questie) -> é no corpo
				local qid = fromBtn and p.qid
				if not qid then
					local q, _, item = QuestieUnit("target")
					qid = q == "use" and item and item.quest
				end
				if not qid then return end
				Learn(qid, "corpse")
			elseif type(dead) == "string" and msg == dead and fromBtn then
				-- só pelo nosso botão (atacar um corpo dá o mesmo erro)
				Learn(p.qid, "live")
			else
				return
			end
			pendingGUID = nil
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			-- usou o item depois de clicar: esse corpo já foi
			local p = pendingGUID
			if p and p.guid and GetTime() - p.at < 8 then usedGUID[p.guid] = true end
			pendingGUID = nil
			if Q.ResetQuestieUnits then Q.ResetQuestieUnits() end
		end
		pcall(Q.UpdateUse)
	end)
end

if NS.Movers then
	NS.Movers.Register({
		key = "useitem", name = L.MV_USEITEM, order = 72,
		active = function() return D().useCorpse end,
		frame = function() return UseButton() end,
		set = function(x, y)
			D().usePos = NS.StampPos({ x = x, y = y })
			PlaceUse()
		end,
		reset = function()
			D().usePos = nil
			PlaceUse()
		end,
	})
end

local itemTick = CreateFrame("Frame")
local itemAcc = 0
itemTick:SetScript("OnUpdate", function(_, e)
	itemAcc = itemAcc + e
	if itemAcc < 0.75 then return end
	itemAcc = 0
	if rawget(_G, "Questie_ItemButton1") then
		pcall(Q.UpdateItems)
		pcall(Q.UpdateUse)
	end
end)

-- /engenhoca seta: o que o jogo entrega para a seta
local function ArrowReport()
	NS.Print(L.DIAG_ARROW)
	local id = Current()
	print("   modo: " .. tostring(D().arrow) .. "   |   missão escolhida: " .. tostring(id))
	print("   seta do jogo: " .. GameNavState())
	local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
	print("   mapa: " .. tostring(okM and map))
	if id and okM and map then
		local m, x, y = QuestSpot(id, map)
		print(("   lugar da missão: mapa %s  x %s  y %s  (%s)"):format(tostring(m), tostring(x), tostring(y), arrowSource))
	end
	local okF, facing = pcall(GetPlayerFacing)
	print("   para onde você olha: " .. tostring(okF and (IsSecret(facing) and "(secreto)" or facing)))
	local rot, dist, step = Bearing()
	print("   seta da Engenhoca: " .. (rot and ("girar %.2f, %d m"):format(rot, dist) or tostring(dist)) .. (step and ("  |  passo: " .. step) or ""))
	print("   agora: " .. arrowWhy)
end
NS.Slash = NS.Slash or {}
NS.Slash.seta = ArrowReport
NS.Slash.arrow = ArrowReport

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "RAID_TARGET_UPDATE",
	"UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
	"SUPER_TRACKING_CHANGED", "PLAYER_ENTERING_WORLD" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
	if not NS.db then return end
	if event == "NAME_PLATE_UNIT_ADDED" then
		-- (chegando num acampamento entram dezenas de placas no mesmo instante: cada uma lê
		-- a dica do NPC; agora vão para uma fila, 3 por quadro, sem engasgar)
		if type(unit) ~= "string" or IsSecret(unit) then return end
		Q.plateQ[#Q.plateQ + 1] = unit
		Q.plateRun:Show()
	elseif event == "NAME_PLATE_UNIT_REMOVED" then
		local plate = PlateFor(unit)
		local q = plate and icons[plate]
		if q then q:Hide() end
	elseif event == "SUPER_TRACKING_CHANGED" then
		OnSuperTrackChanged()
	elseif event == "UNIT_QUEST_LOG_CHANGED" then
		if unit == "player" then RequestAll() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		RequestAll(true)
		Q.ApplyArrow("log")
	else
		-- QUEST_LOG_UPDATE / ACCEPTED / REMOVED / TURNED_IN
		RequestAll()
		Q.ApplyArrow("log")
	end
end)

-- a fila das placas novas (ver NAME_PLATE_UNIT_ADDED)
Q.plateQ = {}
Q.plateRun = CreateFrame("Frame")
Q.plateRun:Hide()
Q.plateRun:SetScript("OnUpdate", function(self)
	local qd = Q.plateQ
	for _ = 1, 3 do
		local unit = table.remove(qd, 1)
		if not unit then self:Hide() return end
		local plate = PlateFor(unit)
		-- (a placa pode já ter saído ou mudado de dono: confere de novo)
		local pu = plate and PlateUnit(plate)
		if plate and (pu == nil or pu == unit) then
			UpdatePlate(plate, unit)
			-- a placa da Engenhoca pode nascer logo depois do aviso: ajeita o lugar
			local q = icons[plate]
			if q and q:IsShown() then pcall(Anchor, q, plate) end
		end
	end
	if #qd == 0 then self:Hide() end
end)

-- "A mais perto": confere de tempos em tempos
local tick = CreateFrame("Frame")
local acc = 0
tick:SetScript("OnUpdate", function(_, e)
	acc = acc + e
	if acc < NEAR_EVERY then return end
	acc = 0
	if NS.db and D().arrow == "near" then Q.ApplyArrow("tick") end
end)

-- mudou o tipo/lado das placas: o ícone muda de lugar junto
if NS.Placas and NS.Placas.Apply then hooksecurefunc(NS.Placas, "Apply", function() Q.RefreshAll() end) end
local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	if NS.Frames and NS.Frames.ApplyPlates then
		hooksecurefunc(NS.Frames, "ApplyPlates", function() Q.RefreshAll() end)
	end
	RequestAll(true)
	-- o Questie termina de carregar depois: tenta algumas vezes
	local tries = 0
	local function Try()
		tries = tries + 1
		if not Q.ApplyQuestieNameplate() and tries < 10 and C_Timer and C_Timer.After then C_Timer.After(3, Try) end
	end
	Try()
end

------------------------------------------------------------------------
-- Página Missões (grupo Mapa)
------------------------------------------------------------------------
NS.AddGroup({ key = "map", order = 60, title = L.GROUP_MAP, sub = L.GROUP_MAP_SUB,
	icon = "Interface\\Icons\\INV_Misc_Map_01" })

-- Exemplo 1: placa de monstro com o ícone trocando (matar / pegar item)
local function PlatePreview(card)
	local p = UI.Preview(card)
	local name = UI.Label(p, L.QS_PV_MOB, "GameFontHighlightSmall", C.white)
	name:SetPoint("TOPLEFT", 58, -52) -- (espaço para o ícone e o "3/8" à esquerda da barra)
	local bar = CreateFrame("Frame", nil, p)
	bar:SetSize(122, 10)
	bar:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
	UI.Box(bar, { 0, 0, 0, 1 }, { 0.75, 0.10, 0.10, 1 })
	local q = NewIcon(p)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 5
		local on = D().plateIcon
		q:SetShown(on)
		q:ClearAllPoints()
		q.text:ClearAllPoints()
		if D().iconPos == "above" then
			q:SetPoint("BOTTOMLEFT", name, "TOPLEFT", 0, 3)
			q.text:SetPoint("LEFT", q, "RIGHT", 3, 0)
		else
			q:SetPoint("RIGHT", bar, "LEFT", -3, 0)
			q.text:SetPoint("RIGHT", q, "LEFT", -2, 0)
		end
		if t < 2.5 then
			Look(q, "kill")
			q.text:SetText("3/8")
			info:SetText(on and L.QS_PV_KILL or L.QS_PV_OFF)
		else
			Look(q, "loot")
			q.text:SetText("1/5")
			info:SetText(on and L.QS_PV_LOOT or L.QS_PV_OFF)
		end
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.quests = PlatePreview -- (o guia mostra o mesmo exemplo)

-- Exemplo 2: o rastreador com missões da zona e de outra zona
local function ListPreview(card)
	local p = UI.Preview(card)
	local lines = {}
	local rows = {
		{ L.QS_PV_HERE, C.gold, false }, { L.QS_PV_Q1, C.text, false }, { L.QS_PV_Q2, C.text, false },
		{ L.QS_PV_THERE, C.gold, true }, { L.QS_PV_Q3, C.text, true },
	}
	for i, r in ipairs(rows) do
		local l = UI.Label(p, r[1], "GameFontHighlightSmall", r[2])
		l:SetPoint("TOPLEFT", 12, -20 - (i - 1) * 14)
		l.other = r[3]
		lines[i] = l
	end
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	-- o item da 1ª missão: maior e brilhando (como vai ficar na lista)
	local item = p:CreateTexture(nil, "ARTWORK")
	item:SetTexture("Interface\\Icons\\INV_Wand_07")
	item:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local glow = p:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(1, 0.85, 0.3)
	glow:SetPoint("CENTER", item, "CENTER")
	local pt = 0
	p:SetScript("OnUpdate", function(_, e)
		pt = pt + e
		-- "chega perto" em parte do tempo, no exemplo: brilha e cresce
		local can = (pt % 4) < 2.4
		local s = 14
		item:SetSize(s, s)
		item:ClearAllPoints()
		item:SetPoint("TOPRIGHT", p, "TOPRIGHT", -17, -34)
		glow:SetSize(s * 1.9, s * 1.9)
		local on = D().itemGlow and can
		glow:SetShown(on)
		glow:SetAlpha(0.55 + 0.45 * math.abs(math.sin(pt * 4)))
	end)
	UI.track[#UI.track + 1] = {
		Update = function()
			local only = Q.ZoneOnly()
			for _, l in ipairs(lines) do l:SetShown(not (only and l.other)) end
			info:SetText(not Q.HasQuestie() and L.QS_NO_QUESTIE or (only and L.QS_PV_ONLY or L.QS_PV_ALL))
		end,
	}
end

-- Exemplo 3: você andando entre duas missões e a seta apontando
local function ArrowPreview(card)
	local p = UI.Preview(card)
	local function Mark(x, label)
		local m = p:CreateTexture(nil, "ARTWORK")
		m:SetTexture(QUEST_ICONS.other[1])
		m:SetSize(18, 18)
		m:SetPoint("CENTER", p, "TOPLEFT", x, -56)
		local l = UI.Label(p, label, "GameFontHighlightSmall", C.muted)
		l:SetPoint("TOP", m, "BOTTOM", 0, -1)
		return x
	end
	local ax, bx = Mark(32, "A"), Mark(NS.PREV_W - 32, "B")
	local me = p:CreateTexture(nil, "ARTWORK")
	me:SetTexture(NS.FLAT)
	me:SetVertexColor(0.3, 0.8, 1)
	me:SetSize(8, 8)
	local arrow = p:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture(ARROW_TEX)
	arrow:SetSize(30, 30)
	local dist = UI.Label(p, "", "GameFontHighlightSmall", C.gold)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 8
		-- você vai de perto do A até perto do B e volta
		local k = t < 4 and t / 4 or (8 - t) / 4
		local x = 50 + k * (NS.PREV_W - 100)
		local y = -112
		me:ClearAllPoints()
		me:SetPoint("CENTER", p, "TOPLEFT", x, y)
		local mode = D().arrow
		local target = ax
		if mode == "near" and math.abs(bx - x) < math.abs(ax - x) then target = bx end
		arrow:SetShown(mode ~= "off")
		dist:SetShown(mode ~= "off")
		if mode ~= "off" then
			local dx, dy = target - x, (-56) - y
			arrow:ClearAllPoints()
			arrow:SetPoint("CENTER", p, "TOPLEFT", x, y + 18)
			local atan2 = math.atan2 or math.atan -- (Lua 5.1 do jogo tem atan2)
			pcall(arrow.SetRotation, arrow, atan2(dy, dx) - math.pi / 2)
			dist:ClearAllPoints()
			dist:SetPoint("TOP", me, "BOTTOM", 0, -3)
			dist:SetText(math.floor(math.sqrt(dx * dx + dy * dy) / 2) .. " m")
		end
		info:SetText(mode == "off" and L.QS_PV_NOARROW or (mode == "near" and L.QS_PV_NEAR or L.QS_PV_PICK))
	end)
end

------------------------------------------------------------------------
-- Aviso de progresso: quando um objetivo de missão sobe (3/12 -> 4/12),
-- escreve "Campânula de Fungo Magenta: 4/12" no quadro de avisos do jogo
-- (o texto amarelo do alto da tela). Se o próprio jogo já avisou, não repete.
------------------------------------------------------------------------
local progSeen, progReady = {}, false
local lastInfo = { text = nil, at = 0 }

local function Objectives()
	local out = {}
	local QL = C_QuestLog
	if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives) then return out end
	local okN, n = pcall(QL.GetNumQuestLogEntries)
	n = (okN and Plain(n) and type(n) == "number") and n or 0
	for i = 1, n do
		local ok, info = pcall(QL.GetInfo, i)
		if ok and type(info) == "table" and not info.isHeader and Plain(info.questID) and type(info.questID) == "number" then
			local okO, objs = pcall(QL.GetQuestObjectives, info.questID)
			if okO and type(objs) == "table" then
				for j, o in ipairs(objs) do
					if type(o) == "table" and Plain(o.numFulfilled) and Plain(o.numRequired)
						and type(o.numFulfilled) == "number" and type(o.numRequired) == "number" then
						out[info.questID .. ":" .. j] = { n = o.numFulfilled, m = o.numRequired,
							text = (Plain(o.text) and type(o.text) == "string") and o.text or nil }
					end
				end
			end
		end
	end
	return out
end
Q.Objectives = Objectives

-- "4/12 Campânula de Fungo Magenta" -> "Campânula de Fungo Magenta: 4/12"
function Q.ProgressText(o)
	local name = (o.text or ""):gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
	if name == "" then return nil end
	return name .. ": " .. o.n .. "/" .. o.m
end

local function ShowProgress(text, n, m)
	local function Go()
		-- o jogo já mostrou esse número agora há pouco: não repete
		if lastInfo.text and (GetTime() - lastInfo.at) < 1.5 and lastInfo.text:find(n .. "/" .. m, 1, true) then return end
		local f = rawget(_G, "UIErrorsFrame")
		if f and f.AddMessage then pcall(f.AddMessage, f, text, 1, 1, 0, 1) end
		Q.lastProgress = text
	end
	if C_Timer and C_Timer.After then C_Timer.After(0.3, Go) else Go() end
end

function Q.CheckProgress()
	if not (NS.db and D().progress) then progReady = false return end
	local now = Objectives()
	if progReady then
		for k, o in pairs(now) do
			local before = progSeen[k]
			if before and o.n > before.n then
				local text = Q.ProgressText(o)
				if text then ShowProgress(text, o.n, o.m) end
			end
		end
	end
	progSeen, progReady = now, true
end

do
	local pev = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_LOG_UPDATE", "UI_INFO_MESSAGE", "PLAYER_ENTERING_WORLD" }) do pcall(pev.RegisterEvent, pev, e) end
	local pendingCheck = false
	pev:SetScript("OnEvent", function(_, event, a, b)
		if not NS.db then return end
		if event == "UI_INFO_MESSAGE" then
			local msg = b
			if type(msg) ~= "string" then msg = a end
			if type(msg) == "string" and Plain(msg) then lastInfo.text, lastInfo.at = msg, GetTime() end
			return
		end
		if event == "PLAYER_ENTERING_WORLD" then progReady = false end
		-- o diário avisa várias vezes seguidas: confere uma vez só
		if pendingCheck then return end
		pendingCheck = true
		local function Run() pendingCheck = false; pcall(Q.CheckProgress) end
		if C_Timer and C_Timer.After then C_Timer.After(0.2, Run) else Run() end
	end)
end

NS.AddPage({
	key = "quests", order = 60.2, title = L.QS_TAB, sub = L.QS_SUB, group = "map", short = L.QS_SHORT,
	icon = "Interface\\GossipFrame\\AvailableQuestIcon", desc = L.QS_DESC,
	build = function(body)
		-- 1) ícone na placa
		-- (a explicação da caixinha ocupa até 2 linhas: "Lugar" vem depois dela)
		local c1 = NS.CardAt(body, L.SEC_QS_PLATE, 0, 168)
		local chk = UI.Check(c1, L.QS_PLATE, function() return D().plateIcon end, function(v)
			D().plateIcon = v and true or false
			Q.ApplyQuestieNameplate()
			if NS.Placas and NS.Placas.Apply then NS.Placas.Apply() end
			if NS.Frames and NS.Frames.ApplyPlates then NS.Frames.ApplyPlates() end
			Q.RefreshAll()
			NS.Refresh()
		end, L.QS_PLATE_DESC)
		chk:SetPoint("TOPLEFT", 14, -36)
		chk:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0) -- (o texto não passa por baixo do exemplo)
		UI.Label(c1, L.QS_POS, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -99)
		UI.Chips(c1, 70, -92, 140, { { "left", L.QS_POS_LEFT }, { "above", L.QS_POS_ABOVE } },
			function() return D().iconPos or "left" end, function(v)
				D().iconPos = v
				-- a marca de raide troca de lado junto
				if NS.Placas and NS.Placas.Apply then NS.Placas.Apply() end
				if NS.Frames and NS.Frames.ApplyPlates then NS.Frames.ApplyPlates() end
				Q.RefreshAll()
				NS.Refresh()
			end)
		local n1 = UI.Label(c1, L.QS_PLATE_NOTE, "GameFontHighlightSmall", C.muted)
		n1:SetPoint("BOTTOMLEFT", 14, 12)
		n1:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		PlatePreview(c1)

		-- 2) lista do Questie
		local c2 = NS.CardAt(body, L.SEC_QS_LIST, -178, 120)
		local zone = UI.Check(c2, L.QS_ZONE, function() return Q.ZoneOnly() end, function(v)
			Q.SetZoneOnly(v)
			NS.Refresh()
		end, L.QS_ZONE_DESC)
		zone:SetPoint("TOPLEFT", 14, -40)
		local n2 = UI.Label(c2, "", "GameFontHighlightSmall", C.warn)
		n2:SetPoint("BOTTOMLEFT", 14, 12)
		n2:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
		UI.track[#UI.track + 1] = {
			Update = function()
				local has = Q.HasQuestie()
				zone:SetAlpha(has and 1 or 0.4)
				zone:EnableMouse(has)
				n2:SetText(has and "" or L.QS_NO_QUESTIE)
			end,
		}
		-- item da missão: brilha quando dá para usar / maior (dicas no mouse)
		local function TipCheck(text, tip, key, x, w)
			local ck = UI.Check(c2, text, function() return D()[key] end, function(v)
				D()[key] = v and true or false
				Q.UpdateItems()
				NS.Refresh()
			end)
			ck:SetPoint("TOPLEFT", x, -84)
			ck:SetWidth(w)
			ck:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(text, 1, 0.82, 0.2)
				GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
				GameTooltip:Show()
			end)
			ck:HookScript("OnLeave", function() GameTooltip:Hide() end)
			return ck
		end
		local itemLbl = UI.TipLabel(c2, L.QS_ITEM, L.QS_ITEM_TT)
		itemLbl:SetPoint("TOPLEFT", 14, -88)
		local glowCk = TipCheck(L.QS_ITEM_GLOW, L.QS_ITEM_GLOW_TT, "itemGlow", 118, 82)
		local useCk = TipCheck(L.QS_ITEM_CORPSE, L.QS_ITEM_CORPSE_TT, "useCorpse", 204, 160)
		UI.track[#UI.track + 1] = {
			Update = function()
				local has = Q.HasQuestie()
				itemLbl:SetShown(has)
				glowCk:SetShown(has)
				useCk:SetShown(has)
			end,
		}
		ListPreview(c2)

		-- 3) seta da missão
		local c3 = NS.CardAt(body, L.SEC_QS_ARROW, -308, 174)
		-- a explicação fica na dica do rótulo (passar o mouse em "Seta:")
		local tipText = L.QS_ARROW_NOTE .. "\n\n" .. L.QS_ARROW_TT
		local lab = UI.TipLabel and UI.TipLabel(c3, L.QS_ARROW, tipText) or UI.Label(c3, L.QS_ARROW, "GameFontHighlightSmall", C.muted)
		lab:SetPoint("TOPLEFT", 14, -44)
		UI.Chips(c3, 70, -36, 104, {
			{ "off", L.QS_ARROW_OFF }, { "pick", L.QS_ARROW_PICK }, { "near", L.QS_ARROW_NEAR },
		}, function() return D().arrow end, function(v)
			D().arrow = v
			Q.ApplyArrow("mode")
			NS.Refresh()
		end)
		local how = UI.Label(c3, "", "GameFontHighlightSmall", C.text)
		how:SetPoint("TOPLEFT", 14, -76)
		how:SetPoint("RIGHT", c3, "RIGHT", NS.PREV_R, 0)
		how:SetSpacing(2)
		local back = UI.Button(c3, 150, 24, L.QS_ARROW_RESET)
		back:SetPoint("BOTTOMLEFT", 14, 12)
		back:SetScript("OnClick", Q.ResetArrow)
		UI.track[#UI.track + 1] = {
			Update = function()
				local m = D().arrow
				how:SetText(m == "off" and L.QS_ARROW_OFF_DESC or (m == "near" and L.QS_ARROW_NEAR_DESC or L.QS_ARROW_PICK_DESC))
			end,
		}
		ArrowPreview(c3)

		-- 4) aviso de progresso
		local c4 = NS.CardAt(body, L.SEC_QS_PROGRESS, -492, 92)
		local pg = UI.Check(c4, L.QS_PROGRESS, function() return D().progress end, function(v)
			D().progress = v and true or false
			NS.Refresh()
		end, L.QS_PROGRESS_DESC)
		pg:SetPoint("TOPLEFT", 14, -36)
		pg:SetPoint("RIGHT", c4, "RIGHT", -14, 0)
	end,
})
