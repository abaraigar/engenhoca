-- Engenhoca - Rotação
-- Você monta a ordem (prioridade) das suas habilidades e a Engenhoca mostra,
-- numa fila na tela, a próxima a apertar (grande, à esquerda) e as seguintes
-- (menores, à direita). Quando você usa a da vez, a fila anda da direita
-- para a esquerda (animação feita pela placa de vídeo).
-- É separada das Recargas e dos Procs e DoTs (esses enfeitam os botões das
-- suas barras); aqui nada nos seus botões muda.
-- Leve: só faz conta enquanto a fila está na tela (de ~0,12 em 0,12 s);
-- escondida (fora de combate, sem alvo, desligada) não gasta nada.
-- Valores secretos do Forever: tudo que vem do jogo passa por pcall e só é
-- usado se não vier escondido. Recarga escondida em combate: a Engenhoca
-- conta sozinha a partir dos seus lançamentos (UNIT_SPELLCAST_SUCCEEDED).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local R = {}
NS.Rotation = R

NS.DEFAULTS.rot = {
	enabled = true,    -- sem nenhuma habilidade na rotação a fila não aparece
	when = "combat",   -- "combat" = em combate | "target" = com alvo inimigo | "always"
	noRes = "dim",     -- sem mana/fúria/energia: "dim" = mostra apagada | "skip" = pula
	noRange = "red",   -- longe do alvo: "red" = mostra avermelhada | "skip" = pula
	ahead = 3,         -- quantas próximas depois da da vez (2..4)
	next = "on",       -- as próximas: "on" = acesas | "dim" = apagadas | "hide" = só a da vez
	size = 48,         -- tamanho do ícone da vez
	x = 0, y = -120,   -- centro da fila em relação ao centro da tela
	lists = {},        -- [personagem#árvore] = { { id = spellID, cond = "always" }, ... }
}

local function D() return NS.db.rot end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v) return v ~= nil and not IsSecret(v) end
local function CDm() return NS.Cooldowns end

local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local ALERT_TEX = "Interface\\SpellActivationOverlay\\IconAlert"
local BARS = {
	"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
	"MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}

local function SpellName(id)
	if not id then return nil end
	local c = CDm()
	if c and c.SpellName then return c.SpellName(id) end
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" and not IsSecret(n) then return n end
	end
end
local function SpellIcon(id)
	if not id then return nil end
	local ok, t = pcall(function()
		if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
		return GetSpellTexture and GetSpellTexture(id) or nil
	end)
	if ok and Plain(t) then return t end
end
R.SpellName, R.SpellIcon = SpellName, SpellIcon

------------------------------------------------------------------------
-- A lista (por personagem e por árvore de talentos)
------------------------------------------------------------------------
local function ListKey()
	local n = UnitName and UnitName("player")
	local r = GetRealmName and GetRealmName()
	local key = (Plain(n) and n or "?") .. "-" .. (Plain(r) and r or "?")
	local c = CDm()
	if c and c.CurrentSpec then
		local ok, spec, _, pkey = pcall(c.CurrentSpec)
		if ok then
			local tag = pkey or (spec and tostring(spec)) or nil
			if tag then key = key .. "#" .. tag end
		end
	end
	return key
end

local function Steps()
	local d = D()
	if type(d.lists) ~= "table" then d.lists = {} end
	local k = ListKey()
	if type(d.lists[k]) ~= "table" then d.lists[k] = {} end
	local list = d.lists[k]
	-- (limpa passos estragados)
	for i = #list, 1, -1 do
		if type(list[i]) ~= "table" or type(list[i].id) ~= "number" then table.remove(list, i) end
	end
	return list
end
R.Steps = Steps

-- condição de cada passo (quando ele entra na fila)
local CONDS = { "always", "prio", "fill", "tmiss", "smiss", "proc", "cp" }
local COND_KEY = { always = "ROT_C_ALWAYS", prio = "ROT_C_PRIO", fill = "ROT_C_FILL", tmiss = "ROT_C_TMISS", smiss = "ROT_C_SMISS", proc = "ROT_C_PROC", cp = "ROT_C_CP" }
R.COND_KEY = COND_KEY
local function HasCombo()
	local _, class = UnitClass("player")
	return class == "ROGUE" or class == "DRUID"
end
local function CondsForMe()
	local out = {}
	for _, c in ipairs(CONDS) do
		if c ~= "cp" or HasCombo() then out[#out + 1] = c end
	end
	return out
end
R.CondsForMe = CondsForMe

------------------------------------------------------------------------
-- O motor: qual é a próxima (e as seguintes)
------------------------------------------------------------------------
local resolved = {}  -- [id da lista] = id da patente mais alta que você sabe (ou false)
local readyAt = {}   -- [nome] = quando fica pronta (contado por nós, para recarga escondida)
local observed = {}  -- [nome] = recarga vista fora de combate (s)
local dotUntil = {}  -- [nome] = até quando o seu efeito fica no alvo atual (contado por nós)
local dotDur = {}    -- [nome] = duração do efeito vista no alvo (s)
local inList = {}    -- [nome] = condição do passo (para os lançamentos)

local function Knows(id)
	if type(id) ~= "number" then return false end
	local tried = false
	for _, fn in ipairs({ rawget(_G, "IsPlayerSpell"), rawget(_G, "IsSpellKnown"), C_SpellBook and C_SpellBook.IsSpellKnown }) do
		if fn then
			tried = true
			local ok, v = pcall(fn, id)
			if ok and Plain(v) and v == true then return true end
		end
	end
	return not tried
end

-- o seu grimório por nome: [nome] = id (a última patente da lista = a mais alta)
local book
local function Book()
	if book then return book end
	book = {}
	if NS.ForEachBookSpell then
		pcall(NS.ForEachBookSpell, function(n, sid)
			if type(n) == "string" and type(sid) == "number" and not IsSecret(sid) then book[n] = sid end
		end)
	end
	return book
end

-- o botão das suas barras que tem a habilidade (o jogo diz o alcance dele, como no
-- atalho vermelho); [nome] = espaço da barra ou false
local slotOf = {}
local function SlotFor(id, name)
	if not name then return nil end
	local c = slotOf[name]
	if c ~= nil then return c or nil end
	local found
	if C_ActionBar and C_ActionBar.FindSpellActionButtons then
		local ok, slots = pcall(C_ActionBar.FindSpellActionButtons, id)
		if ok and type(slots) == "table" and type(slots[1]) == "number" then found = slots[1] end
	end
	if not found and GetActionInfo then
		-- (outra patente na barra: procura pelo nome)
		for slot = 1, 180 do
			local ok, kind, sid = pcall(GetActionInfo, slot)
			if ok and kind == "spell" and type(sid) == "number" and not IsSecret(sid) and SpellName(sid) == name then
				found = slot
				break
			end
		end
	end
	slotOf[name] = found or false
	return found
end

-- a patente mais alta que você conhece (pelo nome); nil = não sabe.
-- Ordem: o jogo pelo nome; o próprio id; o grimório; as suas barras. (A Investida
-- tem outras magias com o mesmo nome: o "pelo nome" do jogo achava a errada.)
local function Resolve(id)
	local r = resolved[id]
	if r ~= nil then return r or nil end
	local out
	local name = SpellName(id)
	if name and C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, name)
		if ok and type(info) == "table" then
			local sid = info.spellID
			if type(sid) == "number" and not IsSecret(sid) and Knows(sid) then out = sid end
		end
	end
	if not out and name and Knows(id) then out = id end
	if not out and name then out = Book()[name] end
	if not out and name then
		local slot = SlotFor(id, name)
		if slot then
			local ok, kind, sid = pcall(GetActionInfo, slot)
			if ok and kind == "spell" and type(sid) == "number" and not IsSecret(sid) then out = sid end
		end
	end
	resolved[id] = out or false
	return out
end
R.Resolve = Resolve

local function BaseCd(id, name)
	if name and observed[name] then return observed[name] end
	local fn = rawget(_G, "GetSpellBaseCooldown")
	if fn then
		local ok, ms = pcall(fn, id)
		if ok and type(ms) == "number" and not IsSecret(ms) and ms > 0 then return ms / 1000 end
	end
end

-- pronta? true / false / nil (o jogo escondeu e não contamos) + quanto falta
local function CdState(id, name)
	local now = GetTime()
	local ok, info = false, nil
	if C_Spell and C_Spell.GetSpellCooldown then
		ok, info = pcall(C_Spell.GetSpellCooldown, id)
	end
	if ok and type(info) == "table" then
		local on = info.isOnGCD
		if Plain(on) and on == true then return true, 0 end
		local s, d = info.startTime, info.duration
		if type(s) == "number" and type(d) == "number" and not IsSecret(s) and not IsSecret(d) then
			if d <= 1.5 or s <= 0 then return true, 0 end
			if name then observed[name] = d end
			local rem = s + d - now
			if rem <= 0.25 then return true, 0 end
			return false, rem
		end
	elseif GetSpellCooldown then
		local okL, s, d = pcall(GetSpellCooldown, id)
		if okL and type(s) == "number" and type(d) == "number" and not IsSecret(s) and not IsSecret(d) then
			if d <= 1.5 or s <= 0 then return true, 0 end
			local rem = s + d - now
			if rem <= 0.25 then return true, 0 end
			return false, rem
		end
	end
	-- escondido: o nosso relógio (a partir dos seus lançamentos)
	local at = name and readyAt[name]
	if at then
		local rem = at - now
		if rem > 0.25 then return false, rem end
		return true, 0
	end
	return nil
end
R.CdState = CdState

-- true / false (sem segredo) ou nil (escondido / não sabe)
local function Bool(v)
	if v == nil or IsSecret(v) then return nil end
	if v then return true end
	return false
end

-- dá para usar? usable (true/false/nil), faltaRecurso (true/false/nil)
local function Usable(id)
	if C_Spell and C_Spell.IsSpellUsable then
		local ok, u, noRes = pcall(C_Spell.IsSpellUsable, id)
		-- 3º: o "dá para usar" escondido (combate): o jogo mostra/esconde o ícone por ele
		if ok then return Bool(u), Bool(noRes), (IsSecret(u) and u or nil) end
		return nil
	end
	local fn = rawget(_G, "IsUsableSpell")
	if fn then
		local ok, u, noRes = pcall(fn, SpellName(id) or id)
		if ok then return Bool(u), Bool(noRes) end
	end
	return nil
end

-- o seu recurso (mana, energia, fúria...) está abaixo de min %? (nil = não sabe:
-- o jogo escondeu o número em combate; aí o mínimo não vale)
-- (por habilidade: 0 = padrão (segue "Sem recurso"); 1 = só com recurso; 20..80 = só com tanto %)
local MIN_STEPS = { 0, 1, 20, 40, 60, 80 }
local function BelowMin(min)
	min = tonumber(min)
	if not min or min <= 0 then return false end
	local ok1, cur = pcall(UnitPower, "player")
	local ok2, max = pcall(UnitPowerMax, "player")
	if not (ok1 and ok2) or type(cur) ~= "number" or type(max) ~= "number" or IsSecret(cur) or IsSecret(max) or max <= 0 then return nil end
	return cur * 100 / max < min
end
R.BelowMin = BelowMin

-- recarga escondida (combate) e o nosso relógio não sabe: o próprio jogo apaga o
-- ícone enquanto ela estiver em recarga (a recarga global de 1,5 s não conta)
-- recarga escondida (combate) e o nosso relógio não sabe: o próprio jogo apaga o
-- quadrado enquanto falta mais que a recarga global. Pergunta "quanto falta" por uma
-- curva (até 1,6 s = visível; mais = escondido): o jogo calcula mesmo com o tempo
-- secreto. Apaga a camada de dentro (ícone, fundo, recarga e tecla juntos); a de fora
-- fica para o mínimo de recurso. (Antes "congelava" o último estado na recarga global e,
-- lançando sem parar, um quadrado podia ficar invisível com a habilidade pronta)
function R.CdCurve()
	if R.cdCurve ~= nil then return R.cdCurve or nil end
	R.cdCurve = false
	if C_CurveUtil and C_CurveUtil.CreateCurve then
		local ok, c = pcall(function()
			local k = C_CurveUtil.CreateCurve()
			k:AddPoint(0, 1)
			k:AddPoint(1.6, 1)
			k:AddPoint(1.65, 0)
			k:AddPoint(36000, 0)
			return k
		end)
		if ok and c then R.cdCurve = c end
	end
	return R.cdCurve or nil
end
function R.CdGate(s, e)
	local body = s.body or s
	s.cdAlpha = nil
	if not (e and e.cdGate and e.id and C_Spell and C_Spell.GetSpellCooldownDuration) then
		body:SetAlpha(1)
		return nil
	end
	local a
	local okD, dur = pcall(C_Spell.GetSpellCooldownDuration, e.id)
	local curve = R.CdCurve()
	if okD and dur and curve and dur.EvaluateRemainingDuration then
		local okE, v = pcall(dur.EvaluateRemainingDuration, dur, curve)
		if okE and v ~= nil then a = v end
	end
	if a == nil or not pcall(body.SetAlpha, body, a) then
		body:SetAlpha(1)
		return nil
	end
	s.cdAlpha = a
	return a
end

-- quando o jogo esconde o recurso (combate), o addon não lê o número, mas o
-- jogo resolve sozinho: UnitPowerPercent com uma curva "degrau" devolve 0 (abaixo
-- de min %) ou "top" (a partir dele; padrão 1), e isso vira a transparência do ícone.
-- nil = sem como (cliente sem a função)
function R.GateAlpha(min, top)
	min = tonumber(min)
	top = tonumber(top) or 1
	local fn = rawget(_G, "UnitPowerPercent")
	if not (min and min > 1 and fn and C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
	R.gates = R.gates or {}
	local ck = min .. ":" .. top
	local c = R.gates[ck]
	if c == nil then
		local ok, cv = pcall(function()
			local k = C_CurveUtil.CreateCurve()
			k:AddPoint(0, 0)
			k:AddPoint(min / 100 - 0.001, 0)
			k:AddPoint(min / 100, top)
			k:AddPoint(1, top)
			return k
		end)
		c = ok and cv or false
		R.gates[ck] = c
	end
	if not c then return nil end
	local okT, pt = pcall(UnitPowerType, "player")
	if not okT or IsSecret(pt) then pt = nil end
	local ok, v = pcall(fn, "player", pt, false, c)
	if ok and v ~= nil then return v end
	return nil
end

-- habilidades para escolher: as das suas barras e, depois, as do grimório que não
-- estão nelas (fora a aba Geral: atacar, profissões...), na patente mais alta
function R.PickSpells()
	local c = CDm()
	local out, seen = {}, {}
	for _, id in ipairs(c and c.BarSpells and c.BarSpells() or {}) do
		local n = SpellName(id)
		if n and not seen[n] then seen[n] = true; out[#out + 1] = id end
	end
	if NS.ForEachBookSpell then
		local order, best = {}, {}
		pcall(NS.ForEachBookSpell, function(n, sid, tab)
			if type(n) == "string" and type(sid) == "number" and not IsSecret(sid) and tab ~= 1 and not seen[n] then
				if not best[n] then order[#order + 1] = n end
				best[n] = sid
			end
		end)
		for _, n in ipairs(order) do out[#out + 1] = best[n] end
	end
	return out
end

-- a magia de uma macro pelo texto: a do "#showtooltip X" ou a 1ª de /cast, /castsequence, /use
function R.MacroSpellName(body)
	if type(body) ~= "string" then return nil end
	for line in body:gmatch("[^\r\n]+") do
		local low = line:lower()
		local rest = low:match("^%s*#showtooltip%s+(.+)") and line:match("^%s*#[%a]+%s+(.+)")
			or ((low:match("^%s*/cast%s") or low:match("^%s*/castsequence%s") or low:match("^%s*/use%s")) and line:match("^%s*/%a+%s+(.+)"))
		if rest then
			rest = rest:gsub("%b[]", ""):gsub("reset=%S+", "")
			local first = rest:match("^%s*([^,;]+)")
			first = first and first:match("^%s*(.-)%s*$")
			if first and first ~= "" and not first:match("^%d+$") then return first end
		end
	end
	return nil
end
-- as suas macros (gerais e deste personagem) que lançam uma magia que você conhece:
-- { { index, name, icon, spell }, ... }
function R.MacroSpells()
	local out = {}
	if not (GetNumMacros and GetMacroInfo) then return out end
	local ok, nAcc, nChar = pcall(GetNumMacros)
	if not ok or type(nAcc) ~= "number" then return out end
	local maxAcc = tonumber(rawget(_G, "MAX_ACCOUNT_MACROS")) or 120
	local idx = {}
	for i = 1, nAcc do idx[#idx + 1] = i end
	for i = 1, (tonumber(nChar) or 0) do idx[#idx + 1] = maxAcc + i end
	for _, i in ipairs(idx) do
		local okI, name, icon, body = pcall(GetMacroInfo, i)
		if okI and type(name) == "string" and not IsSecret(body) then
			local sid
			local sn = R.MacroSpellName(body)
			if sn and C_Spell and C_Spell.GetSpellInfo then
				local okS, info = pcall(C_Spell.GetSpellInfo, sn)
				if okS and type(info) == "table" and type(info.spellID) == "number" and not IsSecret(info.spellID) then sid = info.spellID end
			end
			if not sid and sn then sid = Book()[sn] end
			if not sid and GetMacroSpell then
				local okM, m = pcall(GetMacroSpell, i)
				if okM and type(m) == "number" and not IsSecret(m) then sid = m end
			end
			if sid and SpellName(sid) then
				out[#out + 1] = { index = i, name = name, icon = (not IsSecret(icon)) and icon or nil, spell = sid }
			end
		end
	end
	return out
end

-- a habilidade alcança o alvo? true / false / nil (sem alvo, sem alcance ou o jogo escondeu)
local function InRange(id)
	if not (UnitExists and UnitExists("target")) then return nil end
	-- 1º o botão da sua barra (o mesmo do atalho vermelho; conta a distância mínima,
	-- como a da Investida); depois a magia
	local slot = IsActionInRange and SlotFor(id, SpellName(id))
	if slot then
		local ok, v = pcall(IsActionInRange, slot)
		if ok and Plain(v) then
			if type(v) == "number" then return v == 1 end
			return v and true or false
		end
	end
	if not (C_Spell and C_Spell.IsSpellInRange) then return nil end
	local ok, v = pcall(C_Spell.IsSpellInRange, id, "target")
	if ok and Plain(v) then
		if type(v) == "number" then return v == 1 end
		return v and true or false
	end
	return nil
end
R.InRange = InRange

local function HostileTarget()
	local ok, v = pcall(function()
		if not (UnitExists and UnitExists("target")) then return false end
		local a = UnitCanAttack and UnitCanAttack("player", "target")
		if IsSecret(a) or not a then return false end
		local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("target")
		if IsSecret(dead) then return true end
		return not dead
	end)
	return ok and v == true
end
R.HostileTarget = HostileTarget

-- o alvo está SEM o seu efeito? (DoT / debuff)
local function TargetMissing(id, name)
	if not HostileTarget() then return false end
	local c = CDm()
	if c and c.TargetHasMine and C_UnitAuras then
		local ok, has = pcall(c.TargetHasMine, name, id)
		if ok and has == true then
			-- aproveita para ver quanto dura (fora de combate o jogo mostra)
			if C_UnitAuras.GetAuraDataBySpellName then
				local okA, dur = pcall(function()
					local a = C_UnitAuras.GetAuraDataBySpellName("target", name, "HARMFUL|PLAYER")
					return a and a.duration
				end)
				if okA and type(dur) == "number" and not IsSecret(dur) and dur >= 3 and dur <= 600 then dotDur[name] = dur end
			end
			return false
		end
		if ok and has == false then return true end
	end
	-- o jogo escondeu os efeitos do alvo: o nosso relógio
	local t = dotUntil[name]
	if t and t > GetTime() then return false end
	return true
end

-- você está com o efeito (selo, buff)?
-- Em combate o WoW Forever esconde alguns buffs seus (Brado de Batalha, selos...):
-- a pergunta volta "não tem" mesmo com o buff. Aí vale o nosso relógio: a hora
-- em que ele acaba (lida fora de combate) ou, quando você o lança na luta, a
-- duração dele (aprendida fora de combate; sem ela, 2 min).
R.selfUntil = {}  -- [nome] = até quando você tem o buff
R.selfDur = {}    -- [nome] = duração do buff (segundos)
local function SelfHas(id, name)
	if not C_UnitAuras then return false end
	local ok, a = pcall(function()
		if C_UnitAuras.GetPlayerAuraBySpellID then
			local x = C_UnitAuras.GetPlayerAuraBySpellID(id)
			if x ~= nil then return x end
		end
		if name and C_UnitAuras.GetAuraDataBySpellName then
			local x = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
			if x ~= nil then return x end
		end
		return false
	end)
	if not ok then a = nil end
	local now = GetTime()
	if a then
		if name and type(a) == "table" then
			local okE, exp, dur = pcall(function() return a.expirationTime, a.duration end)
			if okE and Plain(exp) and type(exp) == "number" and exp > now then R.selfUntil[name] = exp end
			if okE and Plain(dur) and type(dur) == "number" and dur > 0 then R.selfDur[name] = dur end
		end
		return true
	end
	if name and InCombatLockdown and InCombatLockdown() then
		return (R.selfUntil[name] or 0) > now
	end
	if name then R.selfUntil[name] = nil end
	return false
end

-- pontos de combo cheios (5, ou o máximo se for menos). Escondido: conta como cheio.
local function CpFull()
	local cpType = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
	local ok1, cur = pcall(UnitPower, "player", cpType)
	local ok2, max = pcall(UnitPowerMax, "player", cpType)
	if not (ok1 and ok2) or type(cur) ~= "number" or type(max) ~= "number" or IsSecret(cur) or IsSecret(max) then return true end
	if max <= 0 then return false end
	return cur >= math.min(5, max)
end

local function CondOK(cond, id, name)
	if cond == "proc" then
		local c = CDm()
		if not (c and c.NativeProc) then return false end
		local ok, v = pcall(c.NativeProc, id)
		return ok and v == true
	elseif cond == "tmiss" then
		return TargetMissing(id, name)
	elseif cond == "smiss" then
		return not SelfHas(id, name)
	elseif cond == "cp" then
		return CpFull()
	end
	return true
end
R.CondOK = CondOK

-- Subjugar (guerreiro): o jogo só o libera (e só acende) na Postura de Batalha, logo
-- depois de o alvo esquivar. Fora dela, nesses segundos, a fila mostra a Postura de
-- Batalha no lugar dele: você troca e o Subjugar aparece sozinho.
R.OVERPOWER = { 7384, 7887, 11584, 11585 }
R.BATTLE = 2457
R.DODGE_WINDOW = 5
R.dodgeUntil = 0
function R.IsOverpower(name)
	if not name then return false end
	for _, sid in ipairs(R.OVERPOWER) do
		if SpellName(sid) == name then return true end
	end
	return false
end
-- está na postura (forma) desta magia? nil = não sabe
function R.InForm(formId)
	if not (GetNumShapeshiftForms and GetShapeshiftFormInfo) then return nil end
	local want = SpellName(formId)
	local ok, n = pcall(GetNumShapeshiftForms)
	if not (want and ok and type(n) == "number") or IsSecret(n) then return nil end
	for i = 1, n do
		local ok2, _, active, _, sid = pcall(GetShapeshiftFormInfo, i)
		if ok2 and not IsSecret(active) and active then
			if IsSecret(sid) or type(sid) ~= "number" then return nil end
			return SpellName(sid) == want
		end
	end
	return false
end
-- a postura para mostrar no lugar desta habilidade agora (nil = nada a trocar)
function R.Dance(id, name)
	if R.dodgeUntil <= GetTime() or not R.IsOverpower(name) then return nil end
	if R.InForm(R.BATTLE) ~= false then return nil end
	return Resolve(R.BATTLE)
end

-- a fila: até "max" habilidades, na ordem da sua prioridade.
-- Cada uma: { id, noRes = sem recurso (apagada), wait = nenhuma pronta (a que fica primeiro) }
-- "prio" (Prioridade): pronta, passa na frente de todas; faltando pouco (SOON s),
-- já aparece como a próxima, com a recarga correndo no ícone.
local SOON = 2
function R.Pick(steps, max)
	local out, used, wait, soon = {}, {}, nil, nil
	local skipNoRes = D().noRes == "skip"
	local skipFar = D().noRange == "skip"
	local anyReady = false -- alguma de cima já está pronta para usar (o "tapa-buraco" não entra)
	-- Em combate o jogo pode esconder a recarga / o recurso / o "dá para usar": aí a
	-- habilidade fica no lugar e o próprio jogo a mostra ou esconde. Para não sobrar
	-- um quadrado vazio, as seguintes da prioridade ficam EMBAIXO dela, no mesmo
	-- lugar (e.under): a de cima, quando aparece, cobre as de baixo; escondida, a
	-- próxima aparece. Uma "certa" (que o addon sabe que está pronta) fecha a pilha.
	local host
	local function Push(e, certain)
		if host then
			host.under[#host.under + 1] = e
			if certain then host.closed = true end
			if certain or #host.under >= 4 then host = nil end
		else
			out[#out + 1] = e
			if not certain then
				e.under = {}
				host = e
			end
		end
	end
	for pass = 1, 2 do
		for _, st in ipairs(steps) do
			if #out >= max and not host then break end
			local isPrio = st.cond == "prio"
			if (pass == 1) == isPrio then
				local id = Resolve(st.id)
				local name = id and SpellName(id)
				local dance = id and name and not used[name] and R.Dance(id, name)
				if dance then
					if not (st.cond == "fill" and anyReady) and CdState(id, name) ~= false then
						used[name] = true
						Push({ id = dance }, true)
						anyReady = true
					end
				elseif id and name and not used[name] and not (st.cond == "fill" and anyReady) and CondOK(st.cond, id, name) then
					local rdy, rem = CdState(id, name)
					if rdy == false then
						if rem and (not wait or rem < wait.rem) then wait = { id = id, rem = rem } end
						if isPrio and rem and rem <= SOON and (not soon or rem < soon.rem) then
							soon = { id = id, rem = rem, name = name }
						end
					else
						local u, noRes, useGate = Usable(id)
						-- abaixo do recurso mínimo que você escolheu: conta como "sem recurso"
						local below = BelowMin(st.minPct)
						if u ~= false and below == true then u, noRes = false, true end
						-- o jogo escondeu o número: fica no lugar e o jogo a mostra só a partir do mínimo
						local gate = below == nil and (tonumber(st.minPct) or 0) > 1 and tonumber(st.minPct) or nil
						-- com uma regra de recurso na linha ("Só com recurso" / "Só com ≥X%"): sem, ela some
						local strict = (tonumber(st.minPct) or 0) > 0
						if u == false and noRes ~= true then
							-- não dá por outro motivo (forma errada, Executar com o alvo cheio...): pula
						elseif u == false and (skipNoRes or strict) then
							-- sem recurso e você escolheu pular
						elseif skipFar and InRange(id) == false then
							-- longe do alvo e você escolheu pular
						else
							used[name] = true
							-- rdy == nil: o jogo escondeu a recarga e o nosso relógio não sabe
							local certain = not (gate or rdy == nil or useGate ~= nil)
							Push({ id = id, noRes = (u == false), gate = gate, cdGate = (rdy == nil) or nil, useGate = useGate }, certain)
							if u ~= false and certain then anyReady = true end
						end
					end
				end
			end
		end
	end
	if soon and not used[soon.name] and #out > 0 and max > 1 then
		table.insert(out, 2, { id = soon.id })
		if #out > max then out[#out] = nil end
	end
	if #out == 0 and wait then out[1] = { id = wait.id, wait = true } end
	return out
end

-- você lançou algo da rotação: conta a recarga (e o efeito no alvo) por nós
local function OnCast(spellID)
	if type(spellID) ~= "number" or IsSecret(spellID) then return end
	local name = SpellName(spellID)
	local cond = name and inList[name]
	if not cond then return end
	local now = GetTime()
	local cd = BaseCd(spellID, name)
	if cd and cd > 1.5 then readyAt[name] = now + cd end
	if cond == "tmiss" and HostileTarget() then dotUntil[name] = now + (dotDur[name] or 12) end
	if cond == "smiss" then R.selfUntil[name] = now + (R.selfDur[name] or 120) end
end
R.OnCast = OnCast

local function Rebuild()
	wipe(inList)
	if not NS.db then return end
	for _, st in ipairs(Steps()) do
		local n = SpellName(st.id)
		if n then inList[n] = st.cond or "always" end
	end
end
R.Rebuild = Rebuild

------------------------------------------------------------------------
-- Teclas dos botões (o atalho escrito no ícone)
------------------------------------------------------------------------
local keyCache, keyDirty = {}, true
-- o texto de uma macro da barra (para achar a tecla de macros como "/castsequence")
function R.MacroBody(slot, id)
	local idx
	local txt = GetActionText and select(2, pcall(GetActionText, slot))
	if type(txt) == "string" and not IsSecret(txt) and GetMacroIndexByName then
		local ok, i = pcall(GetMacroIndexByName, txt)
		if ok and type(i) == "number" and i > 0 then idx = i end
	end
	idx = idx or (type(id) == "number" and id) or nil
	if not (idx and GetMacroBody) then return nil end
	local ok, body = pcall(GetMacroBody, idx)
	if ok and type(body) == "string" and not IsSecret(body) then return body end
	return nil
end
-- tecla da macro que cita esta magia pelo nome; nil = nenhuma
function R.MacroKey(name)
	if not name then return nil end
	for _, m in ipairs(R.macroKeys or {}) do
		if m.body:find(name, 1, true) then return m.key end
	end
	return nil
end
local function RebuildKeys()
	wipe(keyCache)
	R.macroKeys = {}
	keyDirty = false
	if not GetActionInfo then return end
	for _, prefix in ipairs(BARS) do
		for i = 1, 12 do
			local b = _G[prefix .. i]
			if b then
				pcall(function()
					local slot = b.action
					if type(slot) ~= "number" and b.GetAttribute then slot = tonumber(b:GetAttribute("action")) end
					if type(slot) ~= "number" or IsSecret(slot) then return end
					local kind, sid = GetActionInfo(slot)
					if IsSecret(kind) or IsSecret(sid) then return end
					local hk0 = b.HotKey and b.HotKey:GetText()
					if kind == "macro" and type(hk0) == "string" and not IsSecret(hk0) and hk0 ~= "" and hk0 ~= RANGE_INDICATOR then
						local body = R.MacroBody(slot, sid)
						if body then R.macroKeys[#R.macroKeys + 1] = { body = body, key = hk0 } end
					end
					if kind == "macro" and GetMacroSpell then
						sid = GetMacroSpell(sid)
						kind = "spell"
					end
					if kind ~= "spell" or type(sid) ~= "number" or IsSecret(sid) then return end
					local n = SpellName(sid)
					local hk = b.HotKey and b.HotKey:GetText()
					if n and type(hk) == "string" and not IsSecret(hk) and hk ~= "" and hk ~= RANGE_INDICATOR and not keyCache[n] then
						keyCache[n] = hk
					end
				end)
			end
		end
	end
end
local function KeyFor(id)
	if keyDirty then RebuildKeys() end
	local n = SpellName(id)
	if not n then return "" end
	-- a Postura de Batalha no lugar do Subjugar: vale a tecla da macro que faz a troca
	if id == Resolve(R.BATTLE) or n == SpellName(R.BATTLE) then
		for _, sid in ipairs(R.OVERPOWER) do
			local k = R.MacroKey(SpellName(sid))
			if k and R.MacroKey(n) == k then return k end
		end
	end
	return keyCache[n] or R.MacroKey(n) or ""
end

------------------------------------------------------------------------
-- A fila (o desenho): usada na tela e no exemplo da aba
------------------------------------------------------------------------
local Lane = {}
do
	local function NewSlot(parent)
		local f = CreateFrame("Frame", nil, parent)
		f:SetSize(40, 40)
		f:EnableMouse(false)
		-- duas camadas: a de fora (f) some pelo mínimo de recurso; a de dentro (body), pela
		-- recarga. Cada uma inteira: nunca sobra o fundo preto sem o ícone
		local body = CreateFrame("Frame", nil, f)
		body:SetAllPoints()
		f.body = body
		local edge = body:CreateTexture(nil, "BACKGROUND")
		edge:SetAllPoints()
		edge:SetColorTexture(0, 0, 0, 1)
		f.edgeTex = edge
		f.icon = body:CreateTexture(nil, "ARTWORK")
		f.icon:SetPoint("TOPLEFT", 1, -1)
		f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		-- sem recurso: véu azul (como o botão do jogo sem mana)
		f.res = body:CreateTexture(nil, "OVERLAY")
		f.res:SetAllPoints(f.icon)
		f.res:SetColorTexture(0.10, 0.22, 0.85, 0.50)
		f.res:Hide()
		f.cd = CreateFrame("Cooldown", nil, body, "CooldownFrameTemplate")
		f.cd:SetAllPoints(f.icon)
		pcall(f.cd.SetDrawEdge, f.cd, false)
		pcall(f.cd.SetHideCountdownNumbers, f.cd, true)
		local top = CreateFrame("Frame", nil, body)
		top:SetAllPoints()
		top:SetFrameLevel(f.cd:GetFrameLevel() + 2)
		f.key = top:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		f.key:SetPoint("TOPRIGHT", -2, -3)
		f.key:SetJustifyH("RIGHT")
		-- anda da direita para a esquerda: pula para onde estava a de trás e desliza
		local ag = f:CreateAnimationGroup()
		f.a1 = ag:CreateAnimation("Translation")
		f.a1:SetDuration(0.001)
		f.a1:SetOrder(1)
		f.a2 = ag:CreateAnimation("Translation")
		f.a2:SetDuration(0.22)
		f.a2:SetOrder(2)
		if f.a2.SetSmoothing then f.a2:SetSmoothing("OUT") end
		f.slide = ag
		return f
	end

	-- a que acabou de ser usada sai pela esquerda, sumindo
	local function NewGhost(parent)
		local g = CreateFrame("Frame", nil, parent)
		g:EnableMouse(false)
		g.icon = g:CreateTexture(nil, "ARTWORK")
		g.icon:SetAllPoints()
		g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local ag = g:CreateAnimationGroup()
		g.move = ag:CreateAnimation("Translation")
		g.move:SetDuration(0.25)
		if g.move.SetSmoothing then g.move:SetSmoothing("IN") end
		local fade = ag:CreateAnimation("Alpha")
		fade:SetFromAlpha(0.9)
		fade:SetToAlpha(0)
		fade:SetDuration(0.25)
		ag:SetScript("OnFinished", function() g:Hide() end)
		g.anim = ag
		g:Hide()
		return g
	end

	-- a camada inteira (fundo, ícone, recarga, tecla) num nível, sem se misturar com a vizinha
	function Lane.Level(s, lv)
		s:SetFrameLevel(lv)
		if s.body then s.body:SetFrameLevel(lv + 1) end
		if s.cd then s.cd:SetFrameLevel(lv + 2) end
		local top = s.key and s.key:GetParent()
		if top and top ~= s.body and top.SetFrameLevel then top:SetFrameLevel(lv + 4) end
	end

	function Lane.New(parent, withKeys)
		local o = { slots = {}, shown = {}, pos = {}, keys = withKeys }
		local f = CreateFrame("Frame", nil, parent)
		f:EnableMouse(false)
		o.f = f
		o.track = f:CreateTexture(nil, "BACKGROUND")
		o.track:SetColorTexture(0.02, 0.018, 0.015, 0.55)
		o.line = f:CreateTexture(nil, "BORDER")
		o.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
		o.line:SetHeight(1)
		-- brilho dourado atrás da da vez (pulsando devagar)
		local gf = CreateFrame("Frame", nil, f)
		gf:SetFrameLevel(f:GetFrameLevel() + 1)
		o.glowF = gf
		o.glow = gf:CreateTexture(nil, "ARTWORK")
		o.glow:SetTexture(ALERT_TEX)
		o.glow:SetTexCoord(0.0078125, 0.5078125, 0.27734375, 0.52734375)
		o.glow:SetBlendMode("ADD")
		o.glow:SetVertexColor(1, 0.82, 0.3, 1)
		local pulse = o.glow:CreateAnimationGroup()
		pulse:SetLooping("BOUNCE")
		local pa = pulse:CreateAnimation("Alpha")
		pa:SetFromAlpha(0.45)
		pa:SetToAlpha(1)
		pa:SetDuration(0.8)
		o.pulse = pulse
		for i = 1, 5 do
			local s = NewSlot(f)
			-- bem acima: as habilidades "de baixo" (e.under) ficam no mesmo lugar, mais embaixo
			Lane.Level(s, f:GetFrameLevel() + 60)
			o.slots[i] = s
		end
		o.ghost = NewGhost(f)
		o.ghost:SetFrameLevel(f:GetFrameLevel() + 2)
		f:SetScript("OnShow", function() o.pulse:Play() end)
		f:SetScript("OnHide", function() o.pulse:Stop() end)
		return o
	end

	-- S = tamanho da da vez; n = quantas depois dela (0 = só a da vez); dim = próximas apagadas
	function Lane.Layout(o, S, n, dim)
		S = math.max(20, math.min(96, math.floor(S + 0.5)))
		n = math.max(0, math.min(4, n))
		local s2 = math.floor(S * 0.7 + 0.5)
		local G = math.max(4, math.floor(S * 0.12 + 0.5))
		o.S, o.s2, o.n, o.G, o.dim = S, s2, n, G, dim and true or false
		local W = S + n * (s2 + G)
		o.f:SetSize(W, S)
		for i = 1, n + 1 do
			o.pos[i] = (i == 1) and 0 or (S + G + (i - 2) * (s2 + G))
		end
		o.pos[n + 2] = S + G + n * (s2 + G)
		for i, s in ipairs(o.slots) do
			if i <= n + 1 then
				local sz = (i == 1) and S or s2
				s:SetSize(sz, sz)
				s:ClearAllPoints()
				s:SetPoint("LEFT", o.f, "LEFT", o.pos[i], 0)
				-- de onde ela vem quando a fila anda (o lugar da de trás)
				local dx = o.pos[i + 1] - o.pos[i]
				s.a1:SetOffset(dx, 0)
				s.a2:SetOffset(-dx, 0)
				pcall(s.cd.SetHideCountdownNumbers, s.cd, i ~= 1)
				s.key:SetFontObject(i == 1 and "NumberFontNormal" or "NumberFontNormalSmall")
			else
				s:Hide()
				s.id, s.tex = nil, nil
			end
		end
		o.ghost:SetSize(S, S)
		o.ghost:ClearAllPoints()
		o.ghost:SetPoint("LEFT", o.f, "LEFT", 0, 0)
		o.ghost.move:SetOffset(-math.floor(S * 0.8), 0)
		o.track:ClearAllPoints()
		o.track:SetPoint("LEFT", o.f, "LEFT", S + math.floor(G / 2), 0)
		o.track:SetPoint("RIGHT", o.f, "RIGHT", 0, 0)
		o.track:SetHeight(s2 + 8)
		o.line:ClearAllPoints()
		o.line:SetPoint("TOPLEFT", o.track, "BOTTOMLEFT", 0, 0)
		o.line:SetPoint("TOPRIGHT", o.track, "BOTTOMRIGHT", 0, 0)
		o.track:SetShown(n > 0)
		o.line:SetShown(n > 0)
		o.glow:SetSize(S * 1.55, S * 1.55)
		o.glow:ClearAllPoints()
		o.glow:SetPoint("CENTER", o.slots[1], "CENTER", 0, 0)
		wipe(o.shown)
	end

	local function SetCd(s)
		if not s.id then s.cd:Clear() return end
		local done = false
		if C_Spell and C_Spell.GetSpellCooldownDuration and s.cd.SetCooldownFromDurationObject then
			local ok, dur = pcall(C_Spell.GetSpellCooldownDuration, s.id)
			if ok and dur then done = pcall(s.cd.SetCooldownFromDurationObject, s.cd, dur) end
		end
		if not done and C_Spell and C_Spell.GetSpellCooldown then
			local ok, info = pcall(C_Spell.GetSpellCooldown, s.id)
			if ok and type(info) == "table" and Plain(info.startTime) and Plain(info.duration) then
				pcall(s.cd.SetCooldown, s.cd, info.startTime, info.duration)
			end
		end
	end
	Lane.SetCd = SetCd

	-- list = { { id | tex, noRes, wait }, ... }; animate = a fila andou? desliza
	function Lane.Apply(o, list, animate)
		local n = o.n or 3
		local adv
		if n == 0 then
			-- só a da vez: trocou de habilidade = a fila andou
			adv = animate and o.shown[1] ~= nil and list[1] ~= nil and (list[1].id or list[1].tex) ~= o.shown[1]
		else
			adv = animate and o.shown[2] ~= nil and list[1] ~= nil
				and (list[1].id or list[1].tex) == o.shown[2] and o.shown[1] ~= o.shown[2]
		end
		if adv and o.slots[1]:IsShown() then
			o.ghost.icon:SetTexture(o.slots[1].icon:GetTexture())
			o.ghost:Show()
			o.ghost.anim:Stop()
			o.ghost.anim:Play()
		end
		for i = 1, n + 1 do
			local s, e = o.slots[i], list[i]
			local key = e and (e.id or e.tex) or nil
			if e then
				if s.key2 ~= key then
					s.key2 = key
					s.id = e.id
					s.icon:SetTexture((e.id and SpellIcon(e.id)) or e.tex or QMARK)
					s.key:SetText(o.keys and e.id and KeyFor(e.id) or "")
					SetCd(s)
					if adv then
						s.slide:Stop()
						s.slide:Play()
					end
				end
				s.res:SetShown(e.noRes and true or false)
				-- apagadas: as próximas em cinza, para a da vez chamar a atenção
				local faint = o.dim and i > 1
				s.icon:SetDesaturated((e.wait or faint) and true or false)
				s:SetAlpha((e.wait and 0.6 or 1) * (faint and 0.45 or 1))
				-- recurso mínimo com o número escondido: o jogo apaga o ícone abaixo dele
				Lane.Gate(s, e, faint)
				R.CdGate(s, e)
				s:Show()
				Lane.Under(o, s, e.under, faint, i)
			else
				s:Hide()
				s.key2, s.id = nil, nil
				Lane.Under(o, s, nil, false, i)
			end
			o.shown[i] = key
		end
		o.glow:SetShown(list[1] ~= nil and not list[1].wait)
		-- (a transparência vai no quadro do brilho: a do próprio brilho é a da pulsação)
		local gfr = o.glowF or o.glow
		local e1 = list[1]
		if not e1 or e1.closed then
			-- tem alguém pronto na pilha do 1º lugar: o brilho fica
			gfr:SetAlpha(1)
		else
			local ga = e1.gate and R.GateAlpha(e1.gate)
			if not (ga ~= nil and ga ~= false and pcall(gfr.SetAlpha, gfr, ga)) then
				if not (e1.useGate ~= nil and pcall(gfr.SetAlphaFromBoolean, gfr, e1.useGate, 1, 0)) then
					-- a da vez com a recarga escondida: o brilho some junto com o ícone
					local ca = e1.cdGate and o.slots[1].cdAlpha
					if ca == nil or not pcall(gfr.SetAlpha, gfr, ca) then gfr:SetAlpha(1) end
				end
			end
		end
	end

	-- o mínimo de recurso / o "dá para usar" escondidos: quem mostra ou esconde é o jogo
	function Lane.Gate(s, e, faint)
		local top = faint and 0.45 or 1
		if e.gate then
			local a = R.GateAlpha(e.gate, top)
			if a ~= nil then pcall(s.SetAlpha, s, a) end
		elseif e.useGate ~= nil then
			pcall(s.SetAlphaFromBoolean, s, e.useGate, top, 0)
		end
	end

	-- as de baixo (e.under): no mesmo lugar, cada uma mais embaixo; aparece a
	-- primeira que o jogo deixa visível
	function Lane.Under(o, s, list, faint, i)
		if type(s.uLayers) ~= "table" then s.uLayers = {} end
		local layers = s.uLayers
		local n = list and #list or 0
		for k = 1, math.max(n, #layers) do
			local L2 = layers[k]
			local e = list and list[k]
			if e then
				if not L2 then
					L2 = NewSlot(o.f)
					Lane.Level(L2, s:GetFrameLevel() - 10 * k)
					L2:SetAllPoints(s)
					layers[k] = L2
				end
				pcall(L2.cd.SetHideCountdownNumbers, L2.cd, i ~= 1)
				L2.key:SetFontObject(i == 1 and "NumberFontNormal" or "NumberFontNormalSmall")
				local key = e.id or e.tex
				if L2.key2 ~= key then
					L2.key2 = key
					L2.id = e.id
					L2.icon:SetTexture((e.id and SpellIcon(e.id)) or e.tex or QMARK)
					L2.key:SetText(o.keys and e.id and KeyFor(e.id) or "")
					SetCd(L2)
				end
				L2.res:SetShown(e.noRes and true or false)
				L2.icon:SetDesaturated(faint and true or false)
				L2:SetAlpha(faint and 0.45 or 1)
				Lane.Gate(L2, e, faint)
				R.CdGate(L2, e)
				L2:Show()
			elseif L2 then
				L2:Hide()
				L2.key2, L2.id = nil, nil
			end
		end
	end

	-- longe do alvo: o ícone fica avermelhado (se o jogo disser)
	function Lane.Range(o)
		local has = UnitExists and UnitExists("target")
		for i = 1, (o.n or 3) + 1 do
			local s = o.slots[i]
			if s:IsShown() and s.id then
				local r = has and InRange(s.id) or nil
				if r == false then s.icon:SetVertexColor(1, 0.35, 0.35) else s.icon:SetVertexColor(1, 1, 1) end
			end
			for _, L2 in ipairs(type(s.uLayers) == "table" and s.uLayers or {}) do
				if L2:IsShown() and L2.id then
					local r = has and InRange(L2.id) or nil
					if r == false then L2.icon:SetVertexColor(1, 0.35, 0.35) else L2.icon:SetVertexColor(1, 1, 1) end
				end
			end
		end
	end
end
R.Lane = Lane

------------------------------------------------------------------------
-- A fila na tela
------------------------------------------------------------------------
local lane          -- objeto Lane
local inCombat = false
local testUntil, testList, testStep = 0, nil, 0
local dyn           -- eventos que só valem com a fila na tela
local acc = 0

local function Ahead()
	if D().next == "hide" then return 0 end
	return math.max(2, math.min(4, tonumber(D().ahead) or 3))
end
local function Size() return math.max(28, math.min(96, tonumber(D().size) or 48)) end

local function Place()
	if not lane then return end
	lane.f:ClearAllPoints()
	-- coluna do meio: logo acima do auto-ataque / barra de lançamento, a não
	-- ser que você tenha arrastado a Rotação para outro lugar
	local top = (not D().free) and NS.ColumnTop and NS.ColumnTop()
	if top then
		lane.f:SetPoint("BOTTOM", top, "TOP", 0, 10)
		return
	end
	lane.f:SetPoint("CENTER", UIParent, "CENTER", tonumber(D().x) or 0, tonumber(D().y) or -120)
end
R.Place = Place

local function Layout()
	if not lane then return end
	Lane.Layout(lane, Size(), Ahead(), D().next == "dim")
	Place()
end
R.Layout = Layout

local function WantShown()
	local d = D()
	if GetTime() < testUntil then return true end
	if not d.enabled or #Steps() == 0 then return false end
	if d.when == "always" then return true end
	if d.when == "target" then return HostileTarget() end
	return inCombat
end

local function Tick(_, e)
	acc = acc + (e or 0)
	if acc < 0.12 then return end
	acc = 0
	local now = GetTime()
	if testList then
		if now >= testUntil then
			testList = nil
			R.UpdateShown()
			return
		end
		if now >= testStep then
			testStep = now + 1.3
			local list = {}
			for i = 1, Ahead() + 1 do list[i] = testList[(i - 1) % #testList + 1] end
			Lane.Apply(lane, list, true)
			table.insert(testList, table.remove(testList, 1))
		end
		return
	end
	Lane.Apply(lane, R.Pick(Steps(), Ahead() + 1), true)
	Lane.Range(lane)
end

local function Build()
	if lane then return end
	lane = Lane.New(UIParent, true)
	lane.f:SetFrameStrata("MEDIUM")
	lane.f:Hide()
	lane.f:SetScript("OnUpdate", Tick)
	dyn = CreateFrame("Frame")
	dyn:SetScript("OnEvent", function(_, event)
		if event == "SPELL_UPDATE_COOLDOWN" then
			for i = 1, Ahead() + 1 do
				local s = lane.slots[i]
				if s:IsShown() then Lane.SetCd(s) end
			end
		else
			keyDirty = true
			for _, s in ipairs(lane.slots) do s.key2 = nil end
		end
	end)
	lane.f:HookScript("OnShow", function()
		for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_SLOT_CHANGED", "UPDATE_BINDINGS", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_MACROS" }) do
			pcall(dyn.RegisterEvent, dyn, e)
		end
	end)
	lane.f:HookScript("OnHide", function() dyn:UnregisterAllEvents() end)
	Layout()
end

function R.UpdateShown()
	if not NS.db then return end
	if WantShown() then
		Build()
		if not lane.f:IsShown() then
			Layout()
			acc = 1
			lane.f:Show()
		end
	elseif lane and lane.f:IsShown() then
		lane.f:Hide()
	end
end

-- mudou alguma coisa nas opções ou na lista
function R.Changed()
	Rebuild()
	if lane then Layout() end
	R.UpdateShown()
	-- cresceu (tamanho, quantas)? a barra de destaque abre espaço
	if NS.Movers and NS.Movers.Avoid then NS.Movers.Avoid("rot") end
	if NS.Refresh then NS.Refresh() end
end

-- botão "Testar na tela": a fila anda sozinha por uns segundos
function R.Test()
	local list = {}
	for _, st in ipairs(Steps()) do
		local id = Resolve(st.id) or st.id
		list[#list + 1] = { id = id }
	end
	if #list == 0 then
		local c = CDm()
		for i, id in ipairs(c and c.BarSpells and c.BarSpells() or {}) do
			if i > 6 then break end
			list[#list + 1] = { id = id }
		end
	end
	while #list < Ahead() + 2 do list[#list + 1] = { tex = QMARK } end
	testList, testStep = list, 0
	testUntil = GetTime() + 8
	Build()
	Layout()
	acc = 1
	lane.f:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
	"PLAYER_TARGET_CHANGED", "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
	"ACTIONBAR_SLOT_CHANGED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
if not pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player") then
	pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
end
-- o alvo esquivou (para o Subjugar do guerreiro); só do alvo, para não chamar à toa
if not pcall(ev.RegisterUnitEvent, ev, "UNIT_COMBAT", "target") then pcall(ev.RegisterEvent, ev, "UNIT_COMBAT") end
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
	if not NS.db then return end
	if event == "UNIT_COMBAT" then
		if not (IsSecret(a1) or IsSecret(a2)) and a1 == "target" and a2 == "DODGE" then
			R.dodgeUntil = GetTime() + R.DODGE_WINDOW
		end
		return
	end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if a1 == "player" and D().enabled then OnCast(a3) end
		-- usou o Subjugar: a janela da esquiva acabou
		if a1 == "player" and not IsSecret(a3) and R.IsOverpower(SpellName(a3)) then R.dodgeUntil = 0 end
		return
	end
	if event == "ACTIONBAR_SLOT_CHANGED" then
		-- (mudou algo nas barras: procura de novo onde está cada habilidade)
		wipe(slotOf)
		for k, v in pairs(resolved) do if v == false then resolved[k] = nil end end
		return
	end
	if event == "PLAYER_REGEN_DISABLED" then
		inCombat = true
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
		wipe(readyAt)
	elseif event == "PLAYER_TARGET_CHANGED" then
		wipe(dotUntil)
		R.dodgeUntil = 0
	elseif event == "SPELLS_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
		wipe(resolved)
		wipe(slotOf)
		book = nil
		keyDirty = true
		Rebuild()
	elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
		inCombat = (InCombatLockdown and InCombatLockdown()) or false
		Rebuild()
	end
	R.UpdateShown()
end)

-- peça do "Mover peças na tela"
if NS.Movers then
	NS.Movers.Register({
		key = "rot", name = L.MV_ROT, order = 52, avoid = true,
		active = function() return D().enabled == true end,
		frame = function() return lane and lane.f end,
		size = function()
			local S = Size()
			local n = Ahead()
			local s2 = math.floor(S * 0.7 + 0.5)
			local G = math.max(4, math.floor(S * 0.12 + 0.5))
			return S + n * (s2 + G), S
		end,
		get = function() return tonumber(D().x) or 0, tonumber(D().y) or -120 end,
		set = function(x, y)
			D().x, D().y = x, y
			D().free = true
			Place()
		end,
		reset = function()
			D().x, D().y = 0, -120
			D().free = nil
			Place()
		end,
	})
end

------------------------------------------------------------------------
-- Sugestões por classe e árvore (patente mais alta que você sabe, pelo nome).
-- { ids, condição }; ids = um número ou uma lista (vale o primeiro que você sabe).
-- [0] = qualquer árvore. Feitiços que você não tem ficam de fora sozinhos.
------------------------------------------------------------------------
local PRESETS = {
	SHAMAN = {
		[263] = { { 403, "proc" }, { 17364 }, { 8050, "tmiss" }, { 408507 }, { 8042 }, { 403 } },      -- Aperfeiçoamento
		[262] = { { 8050, "tmiss" }, { 408490 }, { 421 }, { 403 } },                                   -- Elemental
		[0] = { { 8050, "tmiss" }, { 8042 }, { 403 } },
	},
	WARRIOR = {
		[71] = { { 5308 }, { 7384 }, { 12294 }, { 772, "tmiss" }, { 1680 }, { 78 } },                 -- Armas
		[72] = { { 5308 }, { 23881 }, { 1680 }, { 78 } },                                             -- Fúria
		[73] = { { 23922 }, { 6572 }, { 6343, "tmiss" }, { 7386 }, { 78 } },                          -- Proteção
		[0] = { { 5308 }, { 7384 }, { 772, "tmiss" }, { 78 } },
	},
	ROGUE = {
		[0] = { { 5171, "smiss" }, { 1943, "cp" }, { 2098, "cp" }, { 1752 } },
	},
	DRUID = {
		[102] = { { 770, "tmiss" }, { 8921, "tmiss" }, { 5570, "tmiss" }, { 2912 }, { 5176 } },      -- Equilíbrio
		[103] = { { 1822, "tmiss" }, { 22568, "cp" }, { 1082 }, { 6807 } },                         -- Feral
		[0] = { { 8921, "tmiss" }, { 5176 } },
	},
	MAGE = {
		[62] = { { 5143, "proc" }, { 2136 }, { 133 } },                                               -- Arcano
		[63] = { { 11366, "proc" }, { 2136 }, { 133 } },                                              -- Fogo
		[64] = { { 400640, "proc" }, { 116 }, { 2136 } },                                             -- Gelo
		[0] = { { 2136 }, { 133 }, { 116 } },
	},
	HUNTER = {
		[255] = { { 1130, "tmiss" }, { 1978, "tmiss" }, { 1495 }, { 2973 }, { 3044 } },             -- Sobrevivência
		[0] = { { 1130, "tmiss" }, { 1978, "tmiss" }, { 19434 }, { 2643 }, { 3044 } },
	},
	PRIEST = {
		[258] = { { 589, "tmiss" }, { 2944, "tmiss" }, { 8092 }, { 15407 }, { 585 } },               -- Sombra
		[0] = { { 589, "tmiss" }, { 14914 }, { 8092 }, { 585 } },
	},
	WARLOCK = {
		[267] = { { 348, "tmiss" }, { 17962 }, { 686 } },                                            -- Destruição
		[0] = { { 686, "proc" }, { 172, "tmiss" }, { 980, "tmiss" }, { 348, "tmiss" }, { 686 } },
	},
	PALADIN = {
		[70] = { { { 20375, 21084 }, "smiss" }, { 24275 }, { 20271 }, { 407676 }, { 26573 } },        -- Retribuição
		[66] = { { 20925, "smiss" }, { 21084, "smiss" }, { 20271 }, { 26573 } },                     -- Proteção
		[65] = { { 21084, "smiss" }, { 20473 }, { 20271 } },                                          -- Sagrado
		[0] = { { 21084, "smiss" }, { 20271 }, { 26573 } },
	},
}
R.PRESETS = PRESETS

-- a sugestão para você agora (só o que você sabe)
function R.Suggestion()
	local _, class = UnitClass("player")
	local byClass = PRESETS[class or ""]
	if not byClass then return {} end
	local spec
	local c = CDm()
	if c and c.CurrentSpec then
		local ok, s = pcall(c.CurrentSpec)
		if ok then spec = s end
	end
	local preset = (spec and byClass[spec]) or byClass[0] or {}
	local out, seen = {}, {}
	for _, e in ipairs(preset) do
		local ids = type(e[1]) == "table" and e[1] or { e[1] }
		for _, base in ipairs(ids) do
			local id = Resolve(base)
			local key = id and ((SpellName(id) or "") .. ":" .. (e[2] or "always"))
			if id and not seen[key] then
				seen[key] = true
				out[#out + 1] = { id = id, cond = e[2] or "always" }
				break
			end
		end
	end
	return out
end

function R.ApplySuggestion()
	local sug = R.Suggestion()
	if #sug == 0 then
		NS.Print(L.ROT_SUGGEST_NONE)
		return
	end
	local list = Steps()
	wipe(list)
	for _, st in ipairs(sug) do list[#list + 1] = st end
	NS.Print(L.ROT_SUGGEST_OK:format(#sug))
	R.Changed()
end

------------------------------------------------------------------------
-- Aba Rotação (Combate)
------------------------------------------------------------------------
local ICON, GAP, ROW = 34, 6, 32

local function InList(name)
	if not name then return false end
	for _, st in ipairs(Steps()) do
		if SpellName(st.id) == name then return true end
	end
	return false
end

-- exemplo: a fila andando sozinha com as habilidades da sua rotação
local function Preview(card)
	local p = UI.Preview(card)
	local o = Lane.New(p, false)
	o.f:SetPoint("TOP", p, "TOP", 0, -46)
	o.f:Show()
	local now = UI.Label(p, L.ROT_PV_NOW, "GameFontHighlightSmall", C.gold)
	now:SetPoint("TOP", o.slots[1], "BOTTOM", 0, -6)
	local nxt = UI.Label(p, L.ROT_PV_NEXT, "GameFontHighlightSmall", C.muted)
	nxt:SetPoint("TOP", o.slots[3], "BOTTOM", 0, -12)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOP", 0, -126)
	info:SetWidth(NS.PREV_W - 16)
	info:SetJustifyH("CENTER")
	local t, k, mode = 1.5, 0, nil
	p:SetScript("OnUpdate", function(_, e)
		-- segue a opção "Próximas" na hora
		if D().next ~= mode then
			mode = D().next
			Lane.Layout(o, 40, mode == "hide" and 0 or 3, mode == "dim")
			nxt:SetShown(mode ~= "hide")
			t = 1.5
		end
		t = t + e
		if t < 1.5 then return end
		t = 0
		local list = {}
		for _, st in ipairs(Steps()) do list[#list + 1] = { id = Resolve(st.id) or st.id } end
		if #list == 0 then
			info:SetText(L.ROT_PV_EMPTY)
			for i = 1, 4 do list[i] = { tex = QMARK } end
		else
			info:SetText(L.ROT_COUNT:format(#list))
		end
		k = k + 1
		local show = {}
		for i = 1, 4 do
			local e2 = list[(k + i - 2) % #list + 1]
			show[i] = { id = e2.id, tex = e2.tex }
		end
		-- (fila de um só: não tem para onde andar)
		Lane.Apply(o, show, #list > 1)
	end)
	UI.PreviewButton(p, L.ROT_TEST, R.Test)
end

NS.AddPage({
	key = "rotation", order = 20.25, title = L.ROT_TAB, sub = L.ROT_SUB, group = "combat", short = L.ROT_SHORT,
	icon = "Interface\\Icons\\Ability_Rogue_Sprint", desc = L.ROT_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return D().enabled end, function(v)
			D().enabled = v and true or false
			R.Changed()
		end)

		-- como mostrar
		local how = NS.CardAt(body, L.SEC_ROT_HOW, 0, 338)
		local function ChipRow(y, label, w, options, key)
			UI.Label(how, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, y - 8)
			return UI.Chips(how, 104, y, w, options,
				function() return D()[key] end,
				function(v)
					D()[key] = v
					R.Changed()
				end)
		end
		ChipRow(-36, L.ROT_WHEN, 104, { { "combat", L.ROT_W_COMBAT }, { "target", L.ROT_W_TARGET }, { "always", L.ROT_W_ALWAYS } }, "when")
		ChipRow(-68, L.ROT_NORES, 160, { { "dim", L.ROT_NR_DIM }, { "skip", L.ROT_NR_SKIP } }, "noRes")
		ChipRow(-100, L.ROT_NORANGE, 160, { { "red", L.ROT_NG_RED }, { "skip", L.ROT_NR_SKIP } }, "noRange")
		local shows = ChipRow(-132, L.ROT_NEXT, 104, { { "on", L.ROT_NX_ON }, { "dim", L.ROT_NX_DIM }, { "hide", L.ROT_NX_HIDE } }, "next")
		local tips = { L.ROT_NX_ON_D, L.ROT_NX_DIM_D, L.ROT_NX_HIDE_D }
		for i, b in ipairs(shows) do
			b:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(self.text:GetText(), 1, 0.82, 0.2)
				GameTooltip:AddLine(tips[i], 0.8, 0.8, 0.8, true)
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function() GameTooltip:Hide() end)
		end
		-- "só a da vez": quantas próximas não vale nada, fica apagado
		for _, b in ipairs(ChipRow(-164, L.ROT_AHEAD, 44, { { 2, "2" }, { 3, "3" }, { 4, "4" } }, "ahead")) do
			local up = b.Update
			b.Update = function()
				up()
				b:SetAlpha(D().next == "hide" and 0.35 or 1)
			end
		end
		local size = UI.Slider(how, L.ROT_SIZE, 28, 96, 2,
			function() return Size() end,
			function(v)
				D().size = v
				R.Changed()
			end,
			function(v) return v .. " px" end)
		size:SetPoint("TOPLEFT", 14, -200)
		size:SetPoint("RIGHT", how, "RIGHT", NS.PREV_R, 0)
		-- onde na tela (o meio dos controles fica em PREV_R/2 do centro do cartão)
		if NS.Movers and NS.Movers.PosSliders then
			NS.Movers.PosSliders(how, "rot", -248, math.floor(NS.PREV_R / 2), NS.PREV_R)
		end
		local move = UI.Button(how, 150, 24, L.ROT_MOVE)
		move:SetPoint("BOTTOMLEFT", 14, 12)
		move:SetScript("OnClick", function() if NS.Movers and NS.Movers.Start then NS.Movers.Start() end end)
		-- o botão único do próprio jogo (assistente de rotação): a única tecla que escolhe
		-- sozinha em combate; segue a sugestão do jogo, não a sua lista
		local one = UI.Button(how, 170, 24, L.ROT_ONE)
		one:SetPoint("LEFT", move, "RIGHT", 10, 0)
		one:SetScript("OnClick", function() NS.Slash.assist() end)
		one:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.ROT_ONE, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.ROT_ONE_TT, 0.85, 0.85, 0.85, true)
			GameTooltip:Show()
		end)
		one:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- (só aparece se o jogo liberar o assistente: no Forever o servidor pode deixá-lo desligado)
		local function OneShown()
			local AC = rawget(_G, "C_AssistedCombat")
			if type(AC) ~= "table" or not AC.IsAvailable then return false end
			local ok, a = pcall(AC.IsAvailable)
			return ok and a == true
		end
		one:SetShown(OneShown())
		how:HookScript("OnShow", function() one:SetShown(OneShown()) end)
		Preview(how)

		-- a rotação (ordem)
		local lc = NS.CardAt(body, L.SEC_ROT_LIST, -348, 200)
		local hint = UI.Label(lc, L.ROT_LIST_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -34)
		hint:SetPoint("RIGHT", lc, "RIGHT", -14, 0)
		local empty = UI.Label(lc, L.ROT_EMPTY, "GameFontHighlight", C.muted)
		empty:SetPoint("TOPLEFT", 14, -62)
		empty:SetPoint("RIGHT", lc, "RIGHT", -14, 0)
		local rowsF = CreateFrame("Frame", nil, lc)
		rowsF:SetPoint("TOPLEFT", 14, -56)
		rowsF:SetPoint("RIGHT", lc, "RIGHT", -14, 0)
		rowsF:SetHeight(10)
		local rows = {}
		local function Move(i, d)
			local list = Steps()
			local j = i + d
			if j < 1 or j > #list then return end
			list[i], list[j] = list[j], list[i]
			R.Changed()
		end
		local function CondTip(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.ROT_COND_T, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.ROT_COND_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:AddLine(" ")
			for _, c in ipairs(CondsForMe()) do
				local on = self.cond == c
				local col = on and { 1, 0.82, 0.3 } or { 0.85, 0.85, 0.85 }
				GameTooltip:AddLine((on and "> " or "") .. L[COND_KEY[c]], col[1], col[2], col[3])
				GameTooltip:AddLine("   " .. L[COND_KEY[c] .. "_D"], 0.6, 0.6, 0.6, true)
			end
			GameTooltip:Show()
		end
		local function ArrowBtn(parent, tex, tip)
			local b = CreateFrame("Button", nil, parent)
			b:SetSize(22, 22)
			b:SetNormalTexture(tex .. "-Up")
			b:SetPushedTexture(tex .. "-Down")
			b:SetDisabledTexture(tex .. "-Disabled")
			b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(tip, 1, 1, 1)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			return b
		end
		local function Row(i)
			local r = rows[i]
			if r then return r end
			r = CreateFrame("Frame", nil, rowsF)
			r:SetHeight(ROW - 2)
			r.bg = UI.Tex(r, "BACKGROUND", { 1, 1, 1, 0.03 })
			r.bg:SetAllPoints()
			r.num = UI.Label(r, "", "GameFontNormal", C.gold)
			r.num:SetPoint("LEFT", 4, 0)
			r.num:SetWidth(20)
			r.num:SetJustifyH("RIGHT")
			r.iconF = CreateFrame("Frame", nil, r)
			r.iconF:SetSize(24, 24)
			r.iconF:SetPoint("LEFT", 30, 0)
			UI.Box(r.iconF, C.line, { 0, 0, 0, 1 })
			r.icon = r.iconF:CreateTexture(nil, "ARTWORK")
			r.icon:SetPoint("TOPLEFT", 1, -1)
			r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
			r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			r.iconF:EnableMouse(true)
			r.iconF:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if not (r.id and pcall(GameTooltip.SetSpellByID, GameTooltip, r.id)) then GameTooltip:AddLine(SpellName(r.id) or "?") end
				GameTooltip:Show()
			end)
			r.iconF:SetScript("OnLeave", function() GameTooltip:Hide() end)
			r.del = UI.CloseButton(r, 18)
			r.del:SetPoint("RIGHT", -4, 0)
			r.del:SetScript("OnClick", function()
				table.remove(Steps(), r.index)
				R.Changed()
			end)
			r.down = ArrowBtn(r, "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown", L.ROT_DOWN)
			r.down:SetPoint("RIGHT", r.del, "LEFT", -8, 0)
			r.down:SetScript("OnClick", function() Move(r.index, 1) end)
			r.up = ArrowBtn(r, "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp", L.ROT_UP)
			r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0)
			r.up:SetScript("OnClick", function() Move(r.index, -1) end)
			-- recurso mínimo: clique sobe (0, 20, 40, 60, 80 %), botão direito desce
			r.res = UI.Button(r, 100, 22, "", "flat")
			r.res.text:SetFontObject("GameFontHighlightSmall")
			r.res:SetPoint("RIGHT", r.up, "LEFT", -8, 0)
			r.res:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			local function ResTip(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(L.ROT_RES_T, 1, 0.82, 0.2)
				GameTooltip:AddLine(L.ROT_RES_TT, 0.85, 0.85, 0.85, true)
				GameTooltip:AddLine(L.ROT_RES_HID, 0.6, 0.6, 0.6, true)
				GameTooltip:Show()
			end
			r.res:SetScript("OnClick", function(self, button)
				local st = Steps()[r.index]
				if not st then return end
				local cur = 1
				for k, v in ipairs(MIN_STEPS) do if v == (tonumber(st.minPct) or 0) then cur = k end end
				local step = button == "RightButton" and -1 or 1
				local v = MIN_STEPS[(cur - 1 + step) % #MIN_STEPS + 1]
				st.minPct = v > 0 and v or nil
				R.Changed()
				ResTip(self)
			end)
			r.res:SetScript("OnEnter", ResTip)
			r.res:SetScript("OnLeave", function() GameTooltip:Hide() end)
			r.cond = UI.Button(r, 160, 22, "", "flat")
			r.cond.text:SetFontObject("GameFontHighlightSmall")
			r.cond:SetPoint("RIGHT", r.res, "LEFT", -6, 0)
			r.cond:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			r.cond:SetScript("OnClick", function(self, button)
				local st = Steps()[r.index]
				if not st then return end
				local list = CondsForMe()
				local cur = 1
				for k, c in ipairs(list) do if c == (st.cond or "always") then cur = k end end
				local step = button == "RightButton" and -1 or 1
				st.cond = list[(cur - 1 + step) % #list + 1]
				self.cond = st.cond
				R.Changed()
				CondTip(self)
			end)
			r.cond:SetScript("OnEnter", CondTip)
			r.cond:SetScript("OnLeave", function() GameTooltip:Hide() end)
			r.name = UI.Label(r, "", "GameFontHighlight", C.text)
			r.name:SetPoint("LEFT", r.iconF, "RIGHT", 10, 0)
			r.name:SetPoint("RIGHT", r.cond, "LEFT", -10, 0)
			r.name:SetWordWrap(false)
			rows[i] = r
			return r
		end
		local sug = UI.Button(lc, 200, 24, L.ROT_SUGGEST, "primary")
		sug:SetPoint("BOTTOMLEFT", 14, 12)
		sug:SetScript("OnClick", function()
			if #Steps() > 0 then
				NS.Confirm(L.ROT_SUGGEST_ASK, R.ApplySuggestion)
			else
				R.ApplySuggestion()
			end
		end)
		local clear = UI.Button(lc, 110, 24, L.ROT_CLEAR)
		clear:SetPoint("LEFT", sug, "RIGHT", 8, 0)
		clear:SetScript("OnClick", function()
			wipe(Steps())
			R.Changed()
		end)
		local count = UI.Label(lc, "", "GameFontHighlightSmall", C.gold)
		count:SetPoint("LEFT", clear, "RIGHT", 12, 0)

		-- as habilidades das suas barras (clique põe / tira)
		local pick = NS.CardAt(body, L.SEC_ROT_PICK, -446, 200)
		pick:ClearAllPoints()
		pick:SetPoint("TOPLEFT", lc, "BOTTOMLEFT", 0, -10)
		pick:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		local phint = UI.Label(pick, L.ROT_PICK_HINT, "GameFontHighlightSmall", C.muted)
		phint:SetPoint("TOPLEFT", 14, -34)
		phint:SetPoint("RIGHT", pick, "RIGHT", -14, 0)
		local grid = CreateFrame("Frame", nil, pick)
		grid:SetPoint("TOPLEFT", 14, -56)
		grid:SetPoint("BOTTOMRIGHT", -14, 12)
		local pempty = UI.Label(grid, L.CD_EMPTY, "GameFontHighlightSmall", C.muted)
		pempty:SetPoint("TOPLEFT", 0, -4)
		local cells = {}
		local function Cell(i)
			local c = cells[i]
			if c then return c end
			c = CreateFrame("Button", nil, grid)
			c:SetSize(ICON, ICON)
			UI.Box(c, C.line, { 0, 0, 0, 1 })
			c.icon = c:CreateTexture(nil, "ARTWORK")
			c.icon:SetPoint("TOPLEFT", 2, -2)
			c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
			c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			c.check = UI.Tex(c, "OVERLAY", C.gold)
			c.check:SetSize(10, 10)
			c.check:SetPoint("BOTTOMRIGHT", -2, 2)
			c:SetScript("OnClick", function(self)
				local list = Steps()
				local n = SpellName(self.spell)
				if InList(n) then
					for k = #list, 1, -1 do
						if SpellName(list[k].id) == n then table.remove(list, k) end
					end
				else
					list[#list + 1] = { id = self.spell, cond = "always" }
				end
				R.Changed()
			end)
			c:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if self.macro then
					GameTooltip:SetText(self.macro, 1, 0.82, 0.2)
					GameTooltip:AddLine(L.ROT_MACRO_TT:format(SpellName(self.spell) or "?"), 0.85, 0.85, 0.85, true)
				elseif not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell) then
					GameTooltip:AddLine(SpellName(self.spell) or "?")
				end
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", function() GameTooltip:Hide() end)
			cells[i] = c
			return c
		end

		UI.track[#UI.track + 1] = {
			Update = function()
				-- lista
				local list = Steps()
				for i, st in ipairs(list) do
					local r = Row(i)
					r.index, r.id = i, st.id
					local rid = Resolve(st.id)
					r.num:SetText(i .. ".")
					r.icon:SetTexture(SpellIcon(rid or st.id) or QMARK)
					r.icon:SetDesaturated(rid == nil)
					local nm = SpellName(rid or st.id) or "?"
					r.name:SetText(rid and nm or (nm .. "  |cff888888" .. L.ROT_UNKNOWN .. "|r"))
					local cond = st.cond or "always"
					r.cond.cond = cond
					r.cond.text:SetText(L[COND_KEY[cond] or "ROT_C_ALWAYS"])
					local on = cond ~= "always"
					UI.Paint(r.cond.edge, on and C.gold or C.line)
					local tc = on and C.gold or C.text
					r.cond.text:SetTextColor(tc[1], tc[2], tc[3])
					local mp = tonumber(st.minPct) or 0
					r.res.text:SetText(mp > 1 and L.ROT_RES_MIN:format(mp) or (mp == 1 and L.ROT_RES_NEED) or L.ROT_RES_ANY)
					UI.Paint(r.res.edge, mp > 0 and C.gold or C.line)
					local rc = mp > 0 and C.gold or C.muted
					r.res.text:SetTextColor(rc[1], rc[2], rc[3])
					r.up:SetEnabled(i > 1)
					r.down:SetEnabled(i < #list)
					r.bg:SetShown(i % 2 == 1)
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", rowsF, "TOPLEFT", 0, -(i - 1) * ROW)
					r:SetPoint("RIGHT", rowsF, "RIGHT", 0, 0)
					r:Show()
				end
				for i = #list + 1, #rows do rows[i]:Hide() end
				empty:SetShown(#list == 0)
				rowsF:SetHeight(math.max(10, #list * ROW))
				lc:SetHeight(56 + math.max(40, #list * ROW) + 50)
				count:SetText(#list > 0 and L.ROT_COUNT:format(#list) or "")
				-- habilidades das barras
				local spells = R.PickSpells()
				-- e, no fim, as suas macros (ícone da macro; entra na rotação como a magia dela)
				local macs = {}
				for _, m in ipairs(R.MacroSpells()) do
					spells[#spells + 1] = m.spell
					macs[#spells] = m
				end
				local perRow = math.max(1, math.floor(((grid:GetWidth() or 600) + GAP) / (ICON + GAP)))
				for i, id in ipairs(spells) do
					local cell = Cell(i)
					cell.spell = id
					local m = macs[i]
					cell.macro = m and m.name or nil
					local mic = m and m.icon
					if mic == 134400 or mic == "Interface\\Icons\\INV_Misc_QuestionMark" then mic = nil end
					cell.icon:SetTexture(mic or SpellIcon(id) or QMARK)
					local inL = InList(SpellName(id))
					cell.icon:SetDesaturated(not inL)
					cell.icon:SetAlpha(inL and 1 or 0.6)
					UI.Paint(cell.edge, inL and C.gold or C.line)
					cell.check:SetShown(inL)
					cell:ClearAllPoints()
					cell:SetPoint("TOPLEFT", ((i - 1) % perRow) * (ICON + GAP), -math.floor((i - 1) / perRow) * (ICON + GAP))
					cell:Show()
				end
				for i = #spells + 1, #cells do cells[i]:Hide() end
				local nrows = math.max(1, math.ceil(#spells / perRow))
				pick:SetHeight(math.max(110, 56 + nrows * (ICON + GAP) + 12))
				pempty:SetShown(#spells == 0)
			end,
		}
	end,
})

-- /eng assist: o assistente de rotação do próprio jogo ("um botão só"), se o Forever tiver
-- para a sua classe. É o único jeito de uma tecla escolher a habilidade em combate: o jogo
-- não deixa addon nenhum trocar o que um botão faz no meio da luta.
NS.Slash = NS.Slash or {}
-- (a resposta vai para o chat e também aparece no meio da tela, para não passar batido)
local function AssistSay(msg, bad)
	NS.Print(msg)
	local ef = rawget(_G, "UIErrorsFrame")
	if ef and ef.AddMessage then
		pcall(ef.AddMessage, ef, (msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), 1, bad and 0.3 or 0.82, bad and 0.3 or 0.1)
	end
end
NS.Slash.assist = function()
	local AC = rawget(_G, "C_AssistedCombat")
	if type(AC) ~= "table" or not (AC.IsAvailable or AC.GetActionSpell) then
		AssistSay(L.ROT_AS_NONE, true)
		return
	end
	local avail, why = nil, nil
	if AC.IsAvailable then
		local ok, a, w = pcall(AC.IsAvailable)
		if ok then avail, why = a, w end
	end
	local sid
	if AC.GetActionSpell then
		local okS, v = pcall(AC.GetActionSpell)
		if okS and type(v) == "number" and not IsSecret(v) then sid = v end
	end
	local name = sid and SpellName(sid)
	if not name then
		local w = why
		if type(w) ~= "string" or IsSecret(w) or w == "" then w = avail == false and L.ROT_AS_CLASS or "?" end
		-- (o servidor desligou o assistente: chave do mundo, vale para todo mundo)
		if w == "WRONG_WORLD_STATE_EXPRESSION" then AssistSay(L.ROT_AS_SERVER, true) return end
		AssistSay(L.ROT_AS_NO:format(w), true)
		return
	end
	if InCombatLockdown and InCombatLockdown() then
		AssistSay(L.ROT_AS_COMBAT, true)
		return
	end
	if ClearCursor then pcall(ClearCursor) end
	local pick = (C_Spell and C_Spell.PickupSpell) or rawget(_G, "PickupSpell")
	if pick then pcall(pick, sid) end
	-- pegou mesmo? (se o jogo não deixou, ensina a pegar no grimório)
	local held = false
	if GetCursorInfo then
		local okC, kind = pcall(GetCursorInfo)
		held = okC and kind ~= nil
	end
	if held then
		AssistSay(L.ROT_AS_OK:format(name))
	else
		AssistSay(L.ROT_AS_BOOK:format(name, name), true)
	end
end
