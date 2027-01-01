-- Engenhoca - Texto de combate: as opções do PRÓPRIO jogo para os números de
-- dano / cura (sobre o alvo) e o texto no meio da tela (sobre você), num
-- lugar só, com exemplo. Tudo são opções do jogo (CVars): o jogo guarda.
-- O que é nosso: a fonte dos números (o jogo deixa trocar ao entrar).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local CT = {}
NS.CText = CT
NS.DEFAULTS.ctext = { font = "game" } -- "game" | "thin" | "bold" | "old" | "comic" | "cartoon" | "round" | "block"

local function D() return NS.db.ctext end

------------------------------------------------------------------------
-- Opções do jogo
------------------------------------------------------------------------
local function RawGet(name)
	local fn = (C_CVar and C_CVar.GetCVar) or rawget(_G, "GetCVar")
	if not fn then return nil end
	local ok, v = pcall(fn, name)
	return ok and v or nil
end
-- o nome de verdade: neste cliente quase todas terminam em "_v2"
-- (floatingCombatTextCombatDamage_v2, WorldTextScale_v2...)
local real = {}
local function Real(name)
	local r = real[name]
	if r == nil then
		if RawGet(name) ~= nil then r = name
		elseif RawGet(name .. "_v2") ~= nil then r = name .. "_v2"
		else r = false end
		if r then real[name] = r end -- (não achou: tenta de novo depois)
	end
	return r or nil
end
CT.Real = Real
local function Get(name)
	local r = Real(name)
	return r and RawGet(r) or nil
end
local function Default(name)
	local fn = C_CVar and C_CVar.GetCVarDefault
	local r = Real(name)
	if not (fn and r) then return nil end
	local ok, v = pcall(fn, r)
	return ok and v or nil
end
local function Set(name, v)
	local fn = (C_CVar and C_CVar.SetCVar) or rawget(_G, "SetCVar")
	local r = Real(name)
	if not (fn and r) then return false end
	return (pcall(fn, r, tostring(v)))
end
local function On(name) return Get(name) == "1" end
local function Num(name) return tonumber(Get(name)) end
CT.Get, CT.Set = Get, Set

-- o texto do meio da tela mora num addon do jogo: carrega e avisa da mudança
local function SelfTextChanged()
	if On("enableFloatingCombatText") then
		local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
		if load then pcall(load, "Blizzard_CombatText") end
	end
	local upd = rawget(_G, "CombatText_UpdateDisplayedMessages")
	if upd then pcall(upd) end
end

-- números sobre o alvo: como se mexem (tudo com as opções do jogo)
local DIR, RXY, SPR = "floatingCombatTextCombatDamageDirectionalScale", "WorldTextRandomXY", "WorldTextStartPosRandomness"
local GRAV, RAMP, CRIT = "WorldTextGravity", "WorldTextRampDuration", "WorldTextRampPowCrit"
local MOVE = { DIR, RXY, SPR, GRAV, RAMP, CRIT }
local function Def(n) return tonumber(Default(n)) end
local function AtDefault(n)
	local v, d = Num(n), Def(n)
	return v == nil or d == nil or math.abs(v - d) < 0.001
end
-- o jeito do jogo já é reto? (aí "Retos" não muda nada e nem aparece)
function CT.GameIsStraight()
	return (Def(DIR) or 1) == 0 and (Def(RXY) or 1) == 0 and (Def(SPR) or 1) == 0
end
function CT.MoveMode()
	local all = true
	for _, n in ipairs(MOVE) do if not AtDefault(n) then all = false break end end
	if all then return "game" end
	local g, dg = Num(GRAV), Def(GRAV)
	if g and dg and g > dg + 0.001 then return "modern" end
	local ds, def = Num(DIR), Def(DIR)
	if ds == 0 and (Num(RXY) or 0) == 0 then return "straight" end
	if ds and def and ds > def + 0.01 then return "side" end
	return "game"
end
function CT.SetMove(mode)
	-- começa sempre do jeito do jogo e muda só o que o estilo pede
	for _, n in ipairs(MOVE) do local v = Default(n); if v then Set(n, v) end end
	if mode == "straight" then
		-- sobem retos, do mesmo lugar
		Set(DIR, 0) Set(RXY, 0) Set(SPR, 0)
	elseif mode == "side" then
		-- voam mais para o lado
		Set(DIR, math.max(2, (Def(DIR) or 1) * 2))
	elseif mode == "modern" then
		-- "Moderno": saltam para o lado, caem em arco e o crítico estoura maior
		-- (parte do padrão do jogo e exagera um pouco cada um)
		Set(DIR, math.max(1, (Def(DIR) or 1) * 1.5))
		local g = Def(GRAV) or 0
		Set(GRAV, g > 0 and g * 1.8 or 0.5)
		local r = Def(RAMP) or 0
		if r > 0 then Set(RAMP, r * 0.6) end
		local c = Def(CRIT) or 0
		Set(CRIT, c > 0 and c * 1.6 or 2)
	end
end

------------------------------------------------------------------------
-- A fonte dos números (o jogo lê ao entrar: vale na próxima entrada)
------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\Engenhoca\\Media\\Fonts\\"
local FONTS = {
	thin = "Fonts\\ARIALN.TTF",
	bold = "Fonts\\skurri.ttf",
	old = "Fonts\\MORPHEUS.TTF",
	-- as nossas (Media\Fonts, licenças livres: ver LEIA-ME.txt lá)
	comic = MEDIA .. "Bangers.ttf",
	cartoon = MEDIA .. "LuckiestGuy.ttf",
	round = MEDIA .. "LilitaOne.ttf",
	block = MEDIA .. "Bungee.ttf",
}
CT.FONTS = FONTS
-- troca a letra; se o arquivo não carregar (fonte nova antes de reiniciar o
-- jogo), fica a do jogo
local function SafeFont(fs, path, size, flags)
	local ok = pcall(fs.SetFont, fs, path, size, flags)
	local got = ok and fs:GetFont()
	if not got then pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, flags) end
end
CT.SafeFont = SafeFont
function CT.FontPath(key) return FONTS[key or ""] end
local gameFont -- a fonte do jogo antes da nossa (para o exemplo)
local function ApplyFont()
	gameFont = gameFont or rawget(_G, "DAMAGE_TEXT_FONT") or "Fonts\\FRIZQT__.TTF"
	local path = FONTS[D().font or "game"]
	if path then DAMAGE_TEXT_FONT = path end
end
CT.ApplyFont = ApplyFont
do
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_LOADED")
	f:SetScript("OnEvent", function(self, _, name)
		if name ~= "Engenhoca" or not NS.db then return end
		self:UnregisterEvent("ADDON_LOADED")
		pcall(ApplyFont)
	end)
end

------------------------------------------------------------------------
-- Números animados da Engenhoca: em vez dos números do jogo, desenhamos
-- os nossos (código nosso). Saem do alvo em arco (ou subindo), o crítico
-- estoura grande e encolhe, com o ícone da habilidade e a cor da escola.
-- De onde vêm: o registro de combate (o que é SEU e do seu mascote); se o
-- jogo não deixar ler, o dano que o alvo leva (UNIT_COMBAT).
-- Ligado: os números do jogo sobre o alvo ficam desligados (guardamos como
-- estavam e devolvemos ao voltar para "O jogo").
------------------------------------------------------------------------
NS.DEFAULTS.ctext.anim = false       -- quem desenha: false = o jogo, true = a Engenhoca
NS.DEFAULTS.ctext.animStyle = "arc"  -- "arc" (em arco) | "bounce" (quicam) | "pop" (estouram) | "up" (sobem)
NS.DEFAULTS.ctext.animScale = 1
NS.DEFAULTS.ctext.others = false     -- números dos outros (grupo) no seu alvo: menores e cinza
-- texto sobre você (meio da tela) no estilo Animado: o mesmo motor
NS.DEFAULTS.ctext.selfAnim = false
NS.DEFAULTS.ctext.selfShow = true
NS.DEFAULTS.ctext.selfMiss = true
NS.DEFAULTS.ctext.selfCombat = true
NS.DEFAULTS.ctext.selfDir = 1        -- 1 sobe | 2 desce | 3 em arco
local TARGET_CVARS = {
	dmg = { "floatingCombatTextCombatDamage" },
	heal = { "floatingCombatTextCombatHealing" },
	dot = { "floatingCombatTextCombatLogPeriodicSpells" },
	pet = { "floatingCombatTextPetMeleeDamage", "floatingCombatTextPetSpellDamage" },
}
CT.TARGET_CVARS = TARGET_CVARS
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v) if v ~= nil and not IsSecret(v) then return v end end
function CT.Anim() return NS.db ~= nil and D().anim == true end
-- o que mostrar no modo animado (as mesmas caixinhas, guardadas por nós)
function CT.Shows(k)
	local t = D().show
	if type(t) ~= "table" then t = {}; D().show = t end
	if t[k] == nil then return true end
	return t[k] and true or false
end
function CT.SetShows(k, v)
	if type(D().show) ~= "table" then D().show = {} end
	D().show[k] = v and true or false
	if CT.SyncEvents then CT.SyncEvents() end
end
function CT.SetAnim(on)
	on = on and true or false
	if on == CT.Anim() then return end
	if on then
		local saved = {}
		for k, list in pairs(TARGET_CVARS) do
			CT.SetShows(k, On(list[1]))
			for _, n in ipairs(list) do
				saved[n] = Get(n)
				Set(n, 0)
			end
		end
		D().animSaved = saved
		D().anim = true
	else
		for n, v in pairs(D().animSaved or {}) do Set(n, v) end
		D().animSaved = nil
		D().anim = false
	end
	if CT.SyncEvents then CT.SyncEvents() end
end

-- texto sobre você: Animado desliga o do jogo (guarda como estava e devolve)
local SELF_CV = "enableFloatingCombatText"
function CT.SelfAnim() return NS.db ~= nil and D().selfAnim == true end
function CT.SetSelfAnim(on)
	on = on and true or false
	if on == CT.SelfAnim() then return end
	if on then
		D().selfSaved = Get(SELF_CV)
		D().selfShow = On(SELF_CV)
		D().selfMiss = On("floatingCombatTextDodgeParryMiss")
		D().selfCombat = On("floatingCombatTextCombatState")
		D().selfDir = Num("floatingCombatTextFloatMode") or 1
		Set(SELF_CV, 0)
		D().selfAnim = true
	else
		if D().selfSaved ~= nil then Set(SELF_CV, D().selfSaved) end
		D().selfSaved = nil
		D().selfAnim = false
	end
	SelfTextChanged()
	if CT.SyncEvents then CT.SyncEvents() end
end

-- cor por escola de magia (física branca, sagrado amarelo, fogo laranja...)
local SCHOOL = {
	[1] = { 1, 1, 1 }, [2] = { 1, 0.9, 0.5 }, [4] = { 1, 0.5, 0.15 }, [8] = { 0.45, 1, 0.35 },
	[16] = { 0.5, 0.85, 1 }, [32] = { 0.7, 0.5, 1 }, [64] = { 1, 0.55, 1 },
}
CT.MISS_COL = { 0.75, 0.45, 1 }
local A = { pool = {}, live = {}, n = 0, src = nil, logHits = 0, ucHits = 0, logSecret = 0 }
CT.A = A
local MAXLIVE = 24
local function FontPath() return FONTS[D().font or "game"] or gameFont or rawget(_G, "DAMAGE_TEXT_FONT") or "Fonts\\FRIZQT__.TTF" end
local driver
local function Num1()
	local f = table.remove(A.pool)
	if f then return f end
	f = CreateFrame("Frame", nil, UIParent)
	f:SetSize(1, 1)
	f:SetFrameStrata("HIGH")
	f.text = f:CreateFontString(nil, "OVERLAY")
	f.text:SetPoint("CENTER")
	f.icon = f:CreateTexture(nil, "OVERLAY")
	f.icon:SetSize(16, 16)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.icon:SetPoint("RIGHT", f.text, "LEFT", -3, 0)
	return f
end
local function Free(f)
	f:Hide()
	A.pool[#A.pool + 1] = f
end
-- de onde sai: a placa do alvo (se estiver na tela) ou um pouco acima do meio
local function Origin()
	local NP = C_NamePlate
	if NP and NP.GetNamePlateForUnit then
		local ok, plate = pcall(NP.GetNamePlateForUnit, "target")
		if ok and plate and plate.IsVisible and plate:IsVisible() then
			local okC, x, y = pcall(plate.GetCenter, plate)
			if okC and Plain(x) and Plain(y) then
				local s = (plate:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
				return x * s, y * s + 20
			end
		end
	end
	local w, h = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
	return w / 2 + 40, h / 2 + 110
	end
	-- de onde sai a cura num amigo: a placa dele, senão o quadro dele no grupo
	-- (da Engenhoca ou do jogo), senão o lugar de sempre
	local function CenterOf(fr)
		if not (fr and fr.IsVisible and fr:IsVisible()) then return nil end
		local ok, x, y = pcall(fr.GetCenter, fr)
		if not (ok and Plain(x) and Plain(y)) then return nil end
		local s = (fr:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		return x * s, y * s
	end
	local function UnitOf(fr)
		local u = rawget(fr, "unit")
		if not u and fr.GetAttribute then
			local ok, v = pcall(fr.GetAttribute, fr, "unit")
			u = ok and v or nil
		end
		return u
	end
	CT.PARTY_FRAMES = { "EngenhocaPartyButton", "EngenhocaRaidButton", "CompactPartyFrameMember", "CompactRaidFrame" }
	local function OriginFor(unit)
		local NP = C_NamePlate
		if NP and NP.GetNamePlateForUnit then
			local ok, plate = pcall(NP.GetNamePlateForUnit, unit)
			local x, y = CenterOf(ok and plate or nil)
			if x then return x, y + 20 end
		end
		for i = 1, 40 do
			for _, name in ipairs(CT.PARTY_FRAMES) do
				local fr = rawget(_G, name .. i)
				if fr and UnitOf(fr) == unit then
					local x, y = CenterOf(fr)
					if x then return x, y + 10 end
				end
			end
		end
		return Origin()
	end
	CT.OriginFor = OriginFor
-- "mola": começa em a, passa do ponto e balança até assentar em 1
local function Spring(t, a, k, w)
	return 1 + (a - 1) * math.exp(-k * t) * math.cos(w * t)
end
-- texto sobre você: um pouco acima do meio da tela (em cima do personagem)
local function SelfOrigin()
	local w, h = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
	return w / 2, h / 2 + 40
end
local SELF_STYLE = { [1] = "sup", [2] = "sdown", [3] = "sarc" }
CT.SELF_STYLE = SELF_STYLE
local function Pos(n, t)
	local st, d = n.style, n.dir
	local exp = math.exp
	if n.crit then
		-- estoura enorme, balança como mola e treme um pouco; depois sobe devagar
		local sc = 1.5 * Spring(t, 2.1, 7, 16)
		local shake = t < 0.3 and math.sin(t * 90) * 5 * (1 - t / 0.3) or 0
		return d * 14 * t + shake, 28 * t + 12, sc
	end
	-- todos nascem com um "pulo" de tamanho (pequeno -> grande -> normal)
	local pop = Spring(t, 0.35, 9, 20)
	-- sobre você: sobem, descem ou fazem um arco (dano para um lado, cura para o outro)
	if st == "sup" then return n.jx or 0, 70 * t, pop end
	if st == "sdown" then return n.jx or 0, -70 * t, pop end
	if st == "sarc" then return d * 60 * t, 115 * t - 105 * t * t, pop end
	if st == "up" then return d * 6, 90 * t, pop end
	if st == "pop" then
		-- explodem para fora e freiam; nascem bem grandes
		local f = 1 - exp(-6 * t)
		return d * 95 * f, 55 * f + 18 * t, Spring(t, 2.2, 8, 18)
	end
	if st == "bounce" then
		-- saltam e quicam no "chão" cada vez mais baixo, achatando ao bater
		local x = d * 70 * (1 - exp(-2.2 * t))
		local ph = math.abs(math.sin(t * 7.5))
		local h = ph * 85 * exp(-1.6 * t)
		local squash = 1 + 0.25 * math.max(0, 1 - ph * 4) * exp(-2 * t)
		return x, 14 + h, pop * squash
	end
	-- em arco: salto alto para o lado e cai rápido (gravidade)
	return d * 115 * t, 265 * t - 230 * t * t, pop
end
CT.AnimPos = Pos
local function Tick(_, e)
	local now = GetTime and GetTime() or 0
	local base = (tonumber(D().animScale) or 1)
	for i = #A.live, 1, -1 do
		local n = A.live[i]
		local t = now - n.born
		if t >= n.dur then
			table.remove(A.live, i)
			Free(n.f)
		else
			local x, y, sc = Pos(n, t)
			sc = math.max(0.2, sc * base * (n.mag or 1))
			n.f:SetScale(sc)
			n.f:ClearAllPoints()
			-- (a escala muda as coordenadas: divide para o ponto ficar no lugar)
			n.f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (n.x + x) / sc, (n.y + y) / sc)
			-- crítico: pisca branco ao nascer e fica dourado
			if n.crit and n.col then
				if t < 0.1 then n.f.text:SetTextColor(1, 1, 1)
				else n.f.text:SetTextColor(n.col[1], n.col[2], n.col[3]) end
			end
			local fade = n.dur * 0.65
			n.f:SetAlpha(t < fade and 1 or math.max(0, 1 - (t - fade) / (n.dur - fade)))
		end
	end
	if #A.live == 0 and driver then driver:Hide() end
end
-- número com separador (plano) ou como o jogo deixar (secreto)
local function NumText(v)
	if not IsSecret(v) then
		v = math.floor((tonumber(v) or 0) + 0.5)
		if BreakUpLargeNumbers then
			local ok, s = pcall(BreakUpLargeNumbers, v)
			if ok and type(s) == "string" then return s end
		end
		return tostring(v)
	end
	if AbbreviateNumbers then
		local ok, s = pcall(AbbreviateNumbers, v)
		if ok then return s end
	end
	return v
end
-- mostra um número: kind = "dmg" | "heal" | "miss"
-- kind: "dmg" | "heal" | "miss" (sobre o alvo); "hurt" | "heal" | "miss" | "state" com self = true
function CT.Spawn(amount, kind, crit, school, icon, other, self, ox, oy)
	if not NS.db then return end
	local f = Num1()
	local size = crit and 20 or 16
	SafeFont(f.text, FontPath(), size, "THICKOUTLINE")
	local col
	if kind == "state" then col = type(school) == "table" and school or { 1, 1, 1 }
	elseif kind == "hurt" then col = { 1, 0.25, 0.2 }
	elseif kind == "heal" then col = { 0.35, 1, 0.35 }
	-- seu erro no alvo (Errou, Esquiva, Aparo...): roxo, para não sumir no meio do dano
	elseif kind == "miss" then col = self and { 0.75, 0.75, 0.75 } or CT.MISS_COL
	else col = (Plain(school) and SCHOOL[school]) or SCHOOL[1] end
	if crit and kind ~= "heal" and kind ~= "hurt" and kind ~= "state" then col = { 1, 0.85, 0.25 } end
	-- de outro jogador: cinza (não confunde com os seus)
	if other then col = { 0.62, 0.62, 0.62 } end
	f.text:SetTextColor(col[1], col[2], col[3])
	local txt = (kind == "miss" or kind == "state") and amount or NumText(amount)
	local ok = false
	if kind == "heal" and type(txt) == "string" then ok = pcall(f.text.SetText, f.text, "+" .. txt) end
	if kind == "hurt" and type(txt) == "string" then ok = pcall(f.text.SetText, f.text, "-" .. txt) end
	if not ok then pcall(f.text.SetText, f.text, txt) end
	if icon and Plain(icon) then f.icon:SetTexture(icon); f.icon:Show() else f.icon:Hide() end
	local x, y
	if self then x, y = SelfOrigin()
	elseif ox then x, y = ox, oy
	else x, y = Origin() end
	A.n = A.n + 1
	local style = self and (SELF_STYLE[tonumber(D().selfDir) or 1] or "sup") or D().animStyle or "arc"
	-- golpe grande sai maior, golpe pequeno menor (perto da sua média)
	local mag = 1
	local v = Plain(amount)
	if type(v) == "number" and v > 0 and kind ~= "miss" and not other and not self then
		A.avg = A.avg and (A.avg * 0.9 + v * 0.1) or v
		mag = math.max(0.85, math.min(1.4, 0.75 + 0.25 * v / A.avg))
	end
	if other then mag = 0.72 end
	local dir = (A.n % 2 == 0) and -1 or 1
	-- sobre você, em arco: dano para a esquerda, cura e o resto para a direita
	if self then dir = kind == "hurt" and -1 or 1 end
	local n = { f = f, born = GetTime and GetTime() or 0, dur = crit and 1.7 or 1.35, crit = crit and true or false,
		style = style, dir = dir, x = x, y = y + ((A.n % 3) - 1) * 12, col = col, mag = mag,
		jx = self and ((A.n % 3) - 1) * 16 or nil }
	if style == "up" then n.x = x + ((A.n % 3) - 1) * 26 end
	A.live[#A.live + 1] = n
	while #A.live > MAXLIVE do
		local o = table.remove(A.live, 1)
		Free(o.f)
	end
	f:Show()
	if not driver then
		driver = CreateFrame("Frame")
		driver:SetScript("OnUpdate", Tick)
	end
	driver:Show()
	Tick(nil, 0)
end

-- registro de combate: o que é seu (e do mascote)
local playerGUID, petGUID
local SPELLISH = { SPELL_DAMAGE = 1, SPELL_PERIODIC_DAMAGE = 1, RANGE_DAMAGE = 1, DAMAGE_SHIELD = 1, DAMAGE_SPLIT = 1 }
local function SpellIcon(id)
	id = Plain(id)
	if not id then return nil end
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, t = pcall(C_Spell.GetSpellTexture, id)
		if ok then return t end
	end
	if GetSpellTexture then
		local ok, t = pcall(GetSpellTexture, id)
		if ok then return t end
	end
end
function CT.OnLog(...)
	if not CT.Anim() then return end
	local _, sub, _, src = ...
	if IsSecret(sub) or IsSecret(src) then A.logSecret = A.logSecret + 1 return end
	if not playerGUID then playerGUID = UnitGUID and Plain(UnitGUID("player")) or nil end
	local mine, pet = src == playerGUID, petGUID ~= nil and src == petGUID
	-- seus totens e guardiões: o jogo marca a unidade como "sua" (afiliação MINE) e do tipo
	-- guardião / objeto. Antes só contava você e o mascote, e o dano do totem sumia
	if not (mine or pet) and bit and bit.band then
		local fl = Plain(select(6, ...))
		if type(fl) == "number" and bit.band(fl, 0x1) ~= 0 and bit.band(fl, 0x2000 + 0x4000) ~= 0 then mine = true end
	end
	if not (mine or pet) then
		-- de outro jogador no seu alvo: só se escolhido (menor e cinza)
		if D().others and CT.Shows("dmg") then
			local tg = UnitGUID and Plain(UnitGUID("target"))
			local dg = Plain(select(8, ...))
			if tg and dg and dg == tg then
				local t = { ... }
				if sub == "SWING_DAMAGE" then CT.Spawn(t[12], "dmg", Plain(t[18]) == true, t[14], nil, true)
				elseif SPELLISH[sub] then CT.Spawn(t[15], "dmg", Plain(t[21]) == true, t[17], SpellIcon(t[12]), true) end
			end
		end
		return
	end
	if pet and not CT.Shows("pet") then return end
	local t = { ... }
	local periodic = sub == "SPELL_PERIODIC_DAMAGE" or sub == "SPELL_PERIODIC_HEAL"
	if periodic and not CT.Shows("dot") then return end
	A.src = "log"
	A.lastLog = GetTime and GetTime() or 0
	if sub == "SWING_DAMAGE" then
		if not (pet or CT.Shows("dmg")) then return end
		A.logHits = A.logHits + 1
		CT.Spawn(t[12], "dmg", Plain(t[18]) == true, t[14], nil)
	elseif SPELLISH[sub] then
		if not (pet or periodic or CT.Shows("dmg")) then return end
		A.logHits = A.logHits + 1
		CT.Spawn(t[15], "dmg", Plain(t[21]) == true, t[17], SpellIcon(t[12]))
	elseif sub == "SPELL_HEAL" or sub == "SPELL_PERIODIC_HEAL" then
		if not CT.Shows("heal") then return end
		local amt, over = t[15], t[16]
		if Plain(amt) and Plain(over) then
			amt = amt - over
			if amt <= 0 then return end
		end
		local ox, oy
		local dg = Plain(t[8])
		if dg and UnitGUID then
			local grp = IsInRaid and IsInRaid() and "raid" or "party"
			local lim = grp == "raid" and 40 or 4
			for idx = 1, lim do
				local u = grp .. idx
				if Plain(UnitGUID(u)) == dg then ox, oy = OriginFor(u) break end
			end
		end
		A.logHits = A.logHits + 1
		CT.Spawn(amt, "heal", Plain(t[18]) == true, nil, SpellIcon(t[12]), nil, nil, ox, oy)
	elseif sub == "SWING_MISSED" or sub == "SPELL_MISSED" or sub == "RANGE_MISSED" then
		if not CT.Shows("miss") then return end
		local miss = Plain(sub == "SWING_MISSED" and t[12] or t[15])
		local txt = miss and rawget(_G, miss) or rawget(_G, "MISS") or "Miss"
		CT.Spawn(txt, "miss", false, nil, sub ~= "SWING_MISSED" and SpellIcon(t[12]) or nil)
	end
end
-- Sem o registro: o dano que o alvo leva, que não diz de quem foi. Sozinho,
-- é seu. Em grupo, um golpe só é "seu" se bate com um golpe seu (o jogo avisa
-- cada golpe da sua arma: PLAYER_SWING) ou com uma habilidade sua que acabou
-- de sair (UNIT_SPELLCAST_SUCCEEDED; a magia pode levar um tempo voando).
-- Por isso, em grupo, cada número espera um instante antes de aparecer.
-- Os que não batem são dos outros: somem, ou aparecem menores e cinza.
local SWING_WIN, CAST_WIN, WAIT = 0.22, 0.75, 0.25
local HEAL_WIN = 0.8 -- cura chega logo depois de sair (e pode pegar vários: a marca não se gasta)
local TOTEM_DOTS = { [3599] = true, [8190] = true, [1535] = true } -- totens de fogo: não causam dano instantâneo ao soltar
-- curas contínuas (HoTs e totens de cura): janela em segundos em que os ticks em grupo contam como seus
local HOT_IDS = {
	[5394] = 65, [6375] = 65, [6377] = 65, [10462] = 65, [10463] = 65, -- Xamã: Totem de Torrente Curativa
	[61295] = 22, [974] = 60,                                          -- Xamã: Contracorrente, Escudo da Terra
	[139] = 20, [33076] = 30, [47540] = 6,                             -- Sacerdote: Renovar, Prece da Recomposição, Penitência
	[774] = 20, [8936] = 24, [33763] = 14, [740] = 12, [48438] = 12,   -- Druida: Rejuvenescer, Recrescimento, Brotar da Vida, Tranquilidade, Crescimento Silvestre
	[20473] = 6, [53563] = 60,                                         -- Paladino: Choque Sagrado (Vigília da Luz), Sinal de Luz
}
-- danos contínuos e canalizados (DoTs, totens de fogo, AoEs): { duração, escola } para casar em grupo
local DOT_IDS = {
	[8050] = { 18, 4 }, [3599] = { 55, 4 }, [8190] = { 22, 4 }, [1535] = { 6, 4 }, -- Xamã: Choque Flamejante, Totem Calcinante, de Magma, de Nova de Fogo
	[589] = { 24, 32 }, [2944] = { 24, 32 }, [34914] = { 18, 32 }, [15407] = { 6, 32 }, [14914] = { 10, 2 }, [47540] = { 5, 2 }, -- Sacerdote
	[172] = { 20, 32 }, [980] = { 26, 32 }, [603] = { 62, 32 }, [18265] = { 30, 32 }, [30108] = { 18, 32 },
	[689] = { 6, 32 }, [1120] = { 16, 32 }, [348] = { 18, 4 }, [1949] = { 16, 4 }, [5740] = { 10, 4 }, -- Bruxo
	[8921] = { 14, 64 }, [5570] = { 14, 8 }, [16914] = { 12, 8 }, [1822] = { 10, 1 }, [1079] = { 14, 1 }, -- Druida
	[1978] = { 18, 8 }, [13795] = { 18, 4 }, [13813] = { 22, 4 }, [1510] = { 8, 64 }, -- Caçador: Picada, Armadilhas, Saraivada
	[772] = { 22, 1 },                                                      -- Guerreiro: Dilacerar
	[1943] = { 18, 1 }, [703] = { 20, 1 }, [2818] = { 14, 8 },              -- Ladino: Ruptura, Garrote, Veneno Mortal
	[133] = { 10, 4 }, [11366] = { 14, 4 }, [2120] = { 10, 4 }, [44457] = { 14, 4 }, [10] = { 10, 16 }, [5143] = { 6, 64 }, -- Mago
	[26573] = { 10, 2 },                                                    -- Paladino: Consagração
}
local hotByName, dotByName
local function LookupPeriodic(id, tableById, cacheRef)
	id = Plain(id)
	if not id then return nil, cacheRef end
	if tableById[id] then return tableById[id], cacheRef end
	local getName = (C_Spell and C_Spell.GetSpellName) or rawget(_G, "GetSpellInfo")
	if not cacheRef and getName then
		cacheRef = {}
		for sid, val in pairs(tableById) do
			local ok, n = pcall(getName, sid)
			if ok and type(n) == "string" and not IsSecret(n) then cacheRef[n] = val end
		end
	end
	if cacheRef and getName then
		local ok, n = pcall(getName, id)
		if ok and type(n) == "string" and not IsSecret(n) and cacheRef[n] then return cacheRef[n], cacheRef end
	end
	return nil, cacheRef
end
local function HotDuration(id)
	local v
	v, hotByName = LookupPeriodic(id, HOT_IDS, hotByName)
	return v
end
local function DotInfo(id)
	local v
	v, dotByName = LookupPeriodic(id, DOT_IDS, dotByName)
	return v
end
A.marks, A.wait, A.ucMine, A.ucOther, A.hotUntil, A.healActive = {}, {}, 0, 0, 0, 0
A.dotSchool, A.dotAnyUntil, A.lastDotSchool, A.lastDotTick = {}, 0, {}, 0
local function Now() return GetTime and GetTime() or 0 end
local function InGroup() return IsInGroup and IsInGroup() and true or false end
local function AmHealer()
	return UnitGroupRolesAssigned and Plain(UnitGroupRolesAssigned("player")) == "HEALER"
end
function CT.Mark(kind)
	local now = Now()
	A.marks[#A.marks + 1] = { t = now, kind = kind }
	-- (só os recentes)
	while A.marks[1] and now - A.marks[1].t > 3 do table.remove(A.marks, 1) end
end
-- o golpe (ou a cura) da hora h é seu? (o golpe gasta a marca que bateu)
local function TakeMark(h, heal, school)
	for i, m in ipairs(A.marks) do
		local dt = h - m.t
		if heal then
			if m.kind == "heal" and dt >= -SWING_WIN and dt <= HEAL_WIN then return true end
		elseif (m.kind == "swing" and math.abs(dt) <= SWING_WIN) or (m.kind == "cast" and dt >= -SWING_WIN and dt <= CAST_WIN) then
			table.remove(A.marks, i)
			return true
		end
	end
	-- ticks de cura contínua (HoT / totem) ou dano contínuo (DoT / totem de fogo) quando "Dano e cura contínuos" está ligado
	if CT.Shows("dot") then
		if heal then
			if h <= (A.hotUntil or 0) then return true end
			if AmHealer() and h <= (A.healActive or 0) then return true end
		else
			local sc = Plain(school)
			if sc and h <= (A.dotSchool[sc] or 0) and (h - (A.lastDotSchool[sc] or 0)) >= 1.5 then
				A.lastDotSchool[sc] = h
				return true
			end
			-- no Forever a escola vem secreta: limita a 1 tick a cada ~1,8s (senão todo golpe do grupo passava como seu DoT)
			if not sc and h <= (A.dotAnyUntil or 0) and (h - (A.lastDotTick or 0)) >= 1.8 then
				A.lastDotTick = h
				return true
			end
		end
	end
	return false
end
-- sua habilidade saiu: de cura (marca "heal") ou de dano ("cast")
local function IsHelpful(id)
	id = Plain(id)
	if not id then return false end
	local fn = (C_Spell and C_Spell.IsSpellHelpful) or rawget(_G, "IsHelpfulSpell")
	if not fn then return false end
	local ok, v = pcall(fn, id)
	return ok and Plain(v) == true
end
local function IsHarmful(id)
	id = Plain(id)
	if not id then return nil end
	local fn = (C_Spell and C_Spell.IsSpellHarmful) or rawget(_G, "IsHarmfulSpell")
	if not fn then return nil end
	local ok, v = pcall(fn, id)
	if ok then return Plain(v) end
	return nil
end
function CT.OnCast(spellID)
	local now = Now()
	local pid = Plain(spellID)
	local hot = HotDuration(spellID)
	local dot = DotInfo(spellID)
	local help = hot ~= nil or IsHelpful(spellID)
	if hot then A.hotUntil = math.max(A.hotUntil or 0, now + hot) end
	if help then A.healActive = math.max(A.healActive or 0, now + 20) end
	if dot then
		local dur, sc = dot[1], dot[2]
		A.dotSchool[sc] = math.max(A.dotSchool[sc] or 0, now + dur)
		A.dotAnyUntil = math.max(A.dotAnyUntil or 0, now + dur)
	end
	if help then
		CT.Mark("heal")
	elseif not (pid and TOTEM_DOTS[pid]) and (dot ~= nil or IsHarmful(spellID) ~= false) then
		CT.Mark("cast")
	end
end
function CT.Flush()
	local now = Now()
	for i = #A.wait, 1, -1 do
		local w = A.wait[i]
		if now - w.t >= WAIT - 0.01 then
			table.remove(A.wait, i)
			if w.miss then
				-- erro: só se bate com um golpe ou habilidade sua (os dos outros somem)
				if TakeMark(w.t, false) then
					A.missShown = (A.missShown or 0) + 1
					CT.Spawn(w.miss, "miss", false, nil, nil)
				elseif D().others then
					-- de outro jogador: menor e cinza, como os números dele
					CT.Spawn(w.miss, "miss", false, nil, nil, true)
				end
			elseif w.heal then
				if TakeMark(w.t, true) then
					A.ucMine = A.ucMine + 1
					CT.Spawn(w.amount, "heal", w.crit, nil, nil, nil, nil, w.x, w.y)
				else
					A.ucOther = A.ucOther + 1
					if D().others then CT.Spawn(w.amount, "heal", w.crit, nil, nil, true, nil, w.x, w.y) end
				end
			elseif TakeMark(w.t, false, w.school) then
				A.ucMine = A.ucMine + 1
				CT.Spawn(w.amount, "dmg", w.crit, w.school, nil)
			else
				A.ucOther = A.ucOther + 1
				if D().others then CT.Spawn(w.amount, "dmg", w.crit, w.school, nil, true) end
			end
		end
	end
end
-- sobre você: o dano e as curas que você recebe, esquivas e erros (UNIT_COMBAT
-- do "player": é tudo seu, não tem dúvida de quem foi)
local SELF_MISS = { DODGE = 1, PARRY = 1, MISS = 1, BLOCK = 1, RESIST = 1, IMMUNE = 1, ABSORB = 1, DEFLECT = 1, EVADE = 1, REFLECT = 1 }
function CT.OnSelfCombat(action, flag, amount, school)
	if not (CT.SelfAnim() and D().selfShow ~= false) or IsSecret(action) then return end
	local crit = not IsSecret(flag) and flag == "CRITICAL"
	local v = Plain(amount)
	if action == "WOUND" then
		if v == 0 then return end
		CT.Spawn(amount, "hurt", crit, school, nil, nil, true)
	elseif action == "HEAL" then
		if v == 0 then return end
		CT.Spawn(amount, "heal", crit, nil, nil, nil, true)
	elseif SELF_MISS[action] and D().selfMiss ~= false then
		CT.Spawn(rawget(_G, action) or action, "miss", false, nil, nil, nil, true)
	end
end
function CT.OnSelfState(entering)
	if not (CT.SelfAnim() and D().selfShow ~= false and D().selfCombat ~= false) then return end
	local txt = entering and (rawget(_G, "ENTERING_COMBAT") or "+Combat") or (rawget(_G, "LEAVING_COMBAT") or "-Combat")
	CT.Spawn(txt, "state", false, entering and { 1, 0.35, 0.3 } or { 0.5, 1, 0.5 }, nil, nil, true)
end
-- curas nos outros (sem o registro): o membro do grupo que recebeu; é sua se
-- bate com uma habilidade de cura sua que acabou de sair. Sozinho: o alvo.
local function IsMe(unit)
	local ok, v = pcall(UnitIsUnit, unit, "player")
	return ok and Plain(v) == true
end
-- o alvo é de outro jogador (cinza/tap denied, batendo em outro jogador) ou você nem está em combate?
local function TargetIsOthers()
	if UnitIsTapDenied then
		local ok, d = pcall(UnitIsTapDenied, "target")
		if ok and Plain(d) == true then return true end
	end
	if UnitExists and UnitExists("targettarget") and UnitIsPlayer then
		local okP, isp = pcall(UnitIsPlayer, "targettarget")
		if okP and Plain(isp) == true then
			local okM, me = pcall(UnitIsUnit, "targettarget", "player")
			if not (okM and Plain(me) == true) then return true end
		end
	end
	if UnitAffectingCombat then
		local ok, c = pcall(UnitAffectingCombat, "player")
		if ok and Plain(c) == false then return true end
	end
	return false
end
function CT.OnUnitHeal(unit, crit, amount)
	if not CT.Shows("heal") or Plain(amount) == 0 or type(unit) ~= "string" then return end
	local grp = InGroup()
	if grp then
		if not (unit:find("^party%d") or unit:find("^raid%d")) then return end
	elseif unit ~= "target" then
		return
	else
		-- inimigo se curando (ou sendo curado por outro jogador): nunca é cura sua
		if UnitCanAttack then
			local okA, atk = pcall(UnitCanAttack, "player", "target")
			if okA and Plain(atk) == true then return end
		end
	end
	if IsMe(unit) then return end -- (em você: o texto sobre você)
	local x, y = OriginFor(unit)
	A.wait[#A.wait + 1] = { t = Now(), amount = amount, crit = crit, heal = true, x = x, y = y }
	if C_Timer and C_Timer.After then C_Timer.After(WAIT, CT.Flush) else CT.Flush() end
end
function CT.OnUnitCombat(unit, action, flag, amount, school)
	if not CT.Anim() or (A.lastLog and (Now() - A.lastLog) < 2) or IsSecret(action) or IsSecret(unit) then return end
	if action == "HEAL" then
		CT.OnUnitHeal(unit, not IsSecret(flag) and flag == "CRITICAL", amount)
		return
	end
	-- errou / o alvo esquivou, aparou, resistiu... (sem o registro de combate)
	if unit == "target" and SELF_MISS[action] and action ~= "REFLECT" and CT.Shows("miss") then
		local txt = rawget(_G, action) or action
		A.missSeen = (A.missSeen or 0) + 1
		if not InGroup() and not TargetIsOthers() then
			A.missShown = (A.missShown or 0) + 1
			CT.Spawn(txt, "miss", false, nil, nil)
			return
		end
		A.wait[#A.wait + 1] = { t = Now(), miss = txt }
		if C_Timer and C_Timer.After then C_Timer.After(WAIT, CT.Flush) else CT.Flush() end
		return
	end
	if unit ~= "target" or action ~= "WOUND" or not CT.Shows("dmg") then return end
	A.ucHits = A.ucHits + 1
	A.src = A.src or "unit"
	local crit = not IsSecret(flag) and flag == "CRITICAL"
	if not InGroup() and not TargetIsOthers() then
		CT.Spawn(amount, "dmg", crit, school, nil)
		return
	end
	A.wait[#A.wait + 1] = { t = Now(), amount = amount, crit = crit, school = school }
	if C_Timer and C_Timer.After then C_Timer.After(WAIT, CT.Flush) else CT.Flush() end
end
do
	local function DispatchLog() CT.OnLog(CombatLogGetCurrentEventInfo()) end
	local ev = CreateFrame("Frame")
	A.logOk = CombatLogGetCurrentEventInfo ~= nil and (pcall(ev.RegisterEvent, ev, "COMBAT_LOG_EVENT_UNFILTERED"))
	-- UNIT_COMBAT dispara para TODA unidade (cada membro do grupo, cada placa): só escuta
	-- todas quando precisa (números animados com cura, em grupo); senão só você e o alvo;
	-- com os dois estilos "do jogo", nenhuma
	CT.ev = ev
	function CT.SyncEvents()
		local anim, selfA = CT.Anim(), CT.SelfAnim()
		local want = "unit"
		if NS.db then
			if not (anim or selfA) then want = "off"
			elseif anim and CT.Shows("heal") and InGroup() then want = "all" end
		end
		if want == CT.ucMode then return end
		CT.ucMode = want
		pcall(ev.UnregisterEvent, ev, "UNIT_COMBAT")
		if want == "all" then
			pcall(ev.RegisterEvent, ev, "UNIT_COMBAT")
		elseif want == "unit" then
			if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, "UNIT_COMBAT", "target", "player")) then
				pcall(ev.RegisterEvent, ev, "UNIT_COMBAT")
			end
		end
		A.ucOk = want ~= "off"
	end
	CT.SyncEvents()
	pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
	pcall(ev.RegisterEvent, ev, "GROUP_ROSTER_UPDATE")
	-- seus golpes e habilidades (para separar os seus números dos do grupo)
	pcall(ev.RegisterEvent, ev, "PLAYER_SWING")
	pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_DISABLED")
	pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
	if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, "UNIT_PET", "player")) then
		pcall(ev.RegisterEvent, ev, "UNIT_PET")
	end
	if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")) then
		pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
	end
	ev:SetScript("OnEvent", function(_, event, ...)
		if event == "COMBAT_LOG_EVENT_UNFILTERED" then
			if CT.Anim() then pcall(DispatchLog) end
		elseif event == "UNIT_COMBAT" then
			local u = (...)
			-- (para o /engenhoca numeros: os últimos avisos do alvo, como o jogo mandou)
			if not IsSecret(u) and u == "target" then
				local act = select(2, ...)
				A.ucLast = A.ucLast or {}
				table.insert(A.ucLast, 1, IsSecret(act) and "secreto" or tostring(act))
				A.ucLast[9] = nil
			end
			if not IsSecret(u) and u == "player" then pcall(CT.OnSelfCombat, select(2, ...)) end
			if CT.Anim() then pcall(CT.OnUnitCombat, ...) end
		elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
			if event == "PLAYER_REGEN_ENABLED" then
				A.dotAnyUntil, A.lastDotTick = 0, 0
				wipe(A.dotSchool)
				wipe(A.lastDotSchool)
			end
			pcall(CT.OnSelfState, event == "PLAYER_REGEN_DISABLED")
		elseif event == "PLAYER_SWING" then
			if CT.Anim() then CT.Mark("swing") end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			local u = (...)
			if CT.Anim() and not IsSecret(u) and u == "player" then CT.OnCast(select(3, ...)) end
		elseif event == "UNIT_PET" then
			local u = (...)
			if not IsSecret(u) and u == "player" then petGUID = UnitGUID and Plain(UnitGUID("pet")) or nil end
		else
			-- (entrou no mundo / o grupo mudou)
			playerGUID = UnitGUID and Plain(UnitGUID("player")) or nil
			petGUID = UnitGUID and Plain(UnitGUID("pet")) or nil
			A.src, A.lastLog = nil, nil
			CT.SyncEvents()
		end
	end)
end
-- /engenhoca numeros: de onde os números animados estão vindo
NS.Slash = NS.Slash or {}
NS.Slash.numeros = function()
	NS.Print(L.CT_TAB .. ":")
	print(string.format("   animados: %s | registro de combate: %s (%d números, %d secretos) | dano no alvo: %s (%d; seus %d, dos outros %d)",
		tostring(CT.Anim()), tostring(A.logOk), A.logHits, A.logSecret, tostring(A.ucOk), A.ucHits, A.ucMine, A.ucOther))
	print("   últimos avisos do alvo (o mais novo primeiro): " .. (A.ucLast and #A.ucLast > 0 and table.concat(A.ucLast, ", ") or "nenhum")
		.. " | erros: " .. (CT.Shows("miss") and "ligado" or "desligado")
		.. string.format(" (vistos %d, mostrados %d) | em grupo: %s", A.missSeen or 0, A.missShown or 0, tostring(InGroup())))
end

------------------------------------------------------------------------
-- Exemplos
------------------------------------------------------------------------
-- 1: o alvo e os números saindo dele, como estão escolhidos
local function TargetPreview(card)
	local p = UI.Preview(card)
	local name = UI.Label(p, L.CT_PV_MOB, "GameFontHighlightSmall", C.white)
	name:SetPoint("TOP", 0, -112)
	local bar = CreateFrame("Frame", nil, p)
	bar:SetSize(110, 8)
	bar:SetPoint("TOP", name, "BOTTOM", 0, -3)
	UI.Box(bar, { 0, 0, 0, 1 }, { 0.75, 0.10, 0.10, 1 })
	local nums = {}
	for i = 1, 4 do
		local fs = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		fs:Hide()
		nums[i] = fs
	end
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	local kinds = {
		{ cvar = "floatingCombatTextCombatDamage", key = "dmg", text = "1.234", col = { 1, 1, 1 } },
		{ cvar = "floatingCombatTextCombatHealing", key = "heal", text = "+856", col = { 0.3, 1, 0.3 } },
		{ cvar = "floatingCombatTextCombatLogPeriodicSpells", key = "dot", text = "312", col = { 1, 0.9, 0.3 } },
		-- seu erro (no estilo do jogo vem junto com o dano)
		{ cvar = "floatingCombatTextCombatDamage", key = "miss", text = rawget(_G, "DODGE") or "Esquiva", col = CT.MISS_COL },
	}
	local t, side = 0, 1
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		local anim = CT.Anim()
		local scale = anim and (tonumber(D().animScale) or 1) or Num("WorldTextScale") or 1
		local mode = CT.MoveMode()
		local path = FONTS[D().font or "game"] or gameFont or "Fonts\\FRIZQT__.TTF"
		local any = false
		for i, k in ipairs(kinds) do
			local fs = nums[i]
			local on
			if anim then on = CT.Shows(k.key) else on = On(k.cvar) end
			any = any or on
			-- cada um sai num momento (a cada 0,6 s, um ciclo de 0,6 s por número)
			local age = (t - (i - 1) * 0.6) % (#kinds * 0.6)
			fs:SetShown(on and age < 1.2)
			if on then
				SafeFont(fs, path, math.max(8, 15 * scale), anim and "THICKOUTLINE" or "OUTLINE")
				fs:SetText(k.text)
				fs:SetTextColor(k.col[1], k.col[2], k.col[3])
				local dx, dy = 0, age * 55
				if anim then
					-- o mesmo movimento dos números de verdade (o 1º é crítico)
					local x, y, sc = CT.AnimPos({ style = D().animStyle or "arc", dir = (i % 2 == 0) and -1 or 1, crit = i == 1 }, age)
					dx, dy = x * 0.6, y * 0.6 + 10
					SafeFont(fs, path, math.max(8, 15 * scale * sc), "THICKOUTLINE")
					if i == 1 then
						if age < 0.1 then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(1, 0.85, 0.25) end
					end
				elseif mode == "side" then dx = (i % 2 == 0 and -1 or 1) * age * 45
				elseif mode == "modern" then
					-- salta para o lado e cai; o 1º (crítico) estoura maior no começo
					dx = (i % 2 == 0 and -1 or 1) * age * 50
					dy = age * 95 - age * age * 70
					if i == 1 and age < 0.25 then
						pcall(fs.SetFont, fs, path, math.max(8, 15 * scale * (1.7 - age * 2.8)), "OUTLINE")
					end
				elseif mode == "game" and not CT.GameIsStraight() then dx = (i - 2) * 10 end
				fs:ClearAllPoints()
				fs:SetPoint("BOTTOM", p, "TOP", dx, -105 + dy)
				fs:SetAlpha(age < 0.9 and 1 or (1.2 - age) / 0.3)
			end
		end
		info:SetText(any and anim and L["CT_PV_ANIM_" .. (D().animStyle or "arc")] or any and (mode == "straight" and L.CT_PV_STRAIGHT or mode == "side" and L.CT_PV_SIDE
			or mode == "modern" and L.CT_PV_MODERN or L.CT_PV_GAME) or L.CT_PV_NONE)
	end)
end

-- 2: o texto no meio da tela (dano e cura que você recebe)
local function SelfPreview(card)
	local p = UI.Preview(card)
	local me = UI.Label(p, L.CT_PV_YOU, "GameFontHighlightSmall", C.muted)
	me:SetPoint("CENTER", 0, -6)
	local a = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local b = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	a:SetTextColor(1, 0.25, 0.2)
	b:SetTextColor(0.3, 1, 0.3)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	local off = UI.PreviewOff(p)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 2.4
		local anim = CT.SelfAnim()
		local on = anim and D().selfShow ~= false or (not anim and On("enableFloatingCombatText"))
		off:SetShown(not on)
		local mode = anim and (tonumber(D().selfDir) or 1) or Num("floatingCombatTextFloatMode") or 1
		local path = FONTS[D().font or "game"] or gameFont or "Fonts\\FRIZQT__.TTF"
		local scale = anim and (tonumber(D().animScale) or 1) or 1
		for i, fs in ipairs({ a, b }) do
			local age = (t - (i - 1) * 1.2) % 2.4
			fs:SetShown(on and age < 1.6)
			fs:SetText(i == 1 and "-350" or "+120")
			local dx, dy = 0, (mode == 2 and -1 or 1) * age * 30
			if anim then
				-- o mesmo movimento dos de verdade (dano para um lado, cura para o outro)
				local x, y, sc = CT.AnimPos({ style = SELF_STYLE[mode] or "sup", dir = i == 1 and -1 or 1, jx = 0 }, age)
				dx, dy = x * 0.6, y * 0.6
				SafeFont(fs, path, math.max(8, 13 * scale * sc), "THICKOUTLINE")
			else
				if mode == 3 then dx = (i == 1 and -1 or 1) * math.sin(age * 1.6) * 40 end
				SafeFont(fs, gameFont or "Fonts\\FRIZQT__.TTF", 13, "")
			end
			fs:ClearAllPoints()
			fs:SetPoint("CENTER", p, "CENTER", dx, 10 + dy)
			fs:SetAlpha(age < 1.2 and 1 or (1.6 - age) / 0.4)
		end
		local how = mode == 2 and L.CT_PV_DOWN or mode == 3 and L.CT_PV_ARC or L.CT_PV_UP
		info:SetText(anim and (L.CT_WHO_ANIM .. ": " .. how) or how)
	end)
end

------------------------------------------------------------------------
-- A página
------------------------------------------------------------------------
local function CheckCVar(card, text, cvars, desc)
	local list = type(cvars) == "table" and cvars or { cvars }
	return UI.Check(card, text, function() return On(list[1]) end, function(v)
		for _, n in ipairs(list) do Set(n, v and 1 or 0) end
		SelfTextChanged()
		NS.Refresh()
	end, desc)
end

NS.AddPage({
	key = "ctext", order = 20.6, title = L.CT_TAB, sub = L.CT_SUB, group = "combat", short = L.CT_SHORT,
	icon = "Interface\\Icons\\Ability_Warrior_Rampage", desc = L.CT_DESC,
	build = function(body)
		-- 1) números sobre o alvo
		local c1 = NS.CardAt(body, L.CT_SEC_TARGET, 0, 416)
		-- quem desenha: o jogo (as opções dele) ou a Engenhoca (números animados nossos)
		local wl = UI.TipLabel(c1, L.CT_WHO, L.CT_WHO_TT)
		wl:SetPoint("TOPLEFT", 14, -44)
		UI.Chips(c1, 90, -36, 110, { { "game", L.CT_WHO_GAME }, { "anim", L.CT_WHO_ANIM } },
			function() return CT.Anim() and "anim" or "game" end, function(v)
				CT.SetAnim(v == "anim")
				NS.Refresh()
			end)
		local y = -70
		for _, o in ipairs({
			{ L.CT_DMG, "dmg" }, { L.CT_HEAL, "heal" }, { L.CT_DOT, "dot" }, { L.CT_PET, "pet" },
		}) do
			local k, cv = o[2], TARGET_CVARS[o[2]]
			local ck = UI.Check(c1, o[1], function()
				if CT.Anim() then return CT.Shows(k) end
				return On(cv[1])
			end, function(v)
				if CT.Anim() then CT.SetShows(k, v)
				else for _, n in ipairs(cv) do Set(n, v and 1 or 0) end end
				NS.Refresh()
			end)
			ck:SetPoint("TOPLEFT", 14, y)
			ck:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
			y = y - 24
			end
			-- seus erros no alvo (Errou, Esquiva, Aparo...): só no estilo Animado (no do jogo
			-- vêm junto com o dano)
			local miss = UI.Check(c1, L.CT_MISS, function() return CT.Anim() and CT.Shows("miss") end, function(v)
				if not CT.Anim() then return end
				CT.SetShows("miss", v)
				NS.Refresh()
			end)
			miss:SetPoint("TOPLEFT", 14, y)
			miss:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
			y = y - 24
			-- números dos outros (só no estilo Animado; no do jogo só aparecem os seus)
			local oth = UI.Check(c1, L.CT_OTHERS, function() return CT.Anim() and D().others == true end, function(v)
				if not CT.Anim() then return end
				D().others = v and true or false
				NS.Refresh()
			end, L.CT_OTHERS_DESC)
			oth:SetPoint("TOPLEFT", 14, y)
			oth:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
			UI.track[#UI.track + 1] = {
				Update = function()
					local anim = CT.Anim()
					oth:SetAlpha(anim and 1 or 0.45)
					miss:SetAlpha(anim and 1 or 0.45)
					if oth.desc then oth.desc:SetText(anim and L.CT_OTHERS_DESC or L.CT_OTHERS_GAME) end
				end,
			}
			y = y - 40
			local size = UI.Slider(c1, L.CT_SIZE, 0.5, 2.5, 0.1, function()
			if CT.Anim() then return tonumber(D().animScale) or 1 end
			return Num("WorldTextScale") or 1
		end, function(v)
			if CT.Anim() then D().animScale = v else Set("WorldTextScale", v) end
		end, function(v) return (string.format("%.1f", v):gsub("%.", L.DECIMAL or ".")) end)
		size:SetPoint("TOPLEFT", 14, y - 8)
		size:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		y = y - 56
		local ml = UI.TipLabel(c1, L.CT_MOVE, L.CT_MOVE_TT)
		ml:SetPoint("TOPLEFT", 14, y - 8)
		-- (se o jeito do jogo já é reto, "Retos" seria igual a "Do jogo": não aparece)
		local moves = { { "game", L.CT_MOVE_GAME } }
		if not CT.GameIsStraight() then moves[#moves + 1] = { "straight", L.CT_MOVE_STRAIGHT } end
		moves[#moves + 1] = { "side", L.CT_MOVE_SIDE }
		moves[#moves + 1] = { "modern", L.CT_MOVE_MODERN }
		local gameMoves = UI.Chips(c1, 90, y, 80, moves, function() return CT.MoveMode() end, function(v) CT.SetMove(v) NS.Refresh() end)
		-- no modo animado: o nosso movimento
		local animMoves = UI.Chips(c1, 90, y, 80, { { "arc", L.CT_ANIM_ARC }, { "bounce", L.CT_ANIM_BOUNCE }, { "pop", L.CT_ANIM_POP }, { "up", L.CT_ANIM_UP } },
			function() return D().animStyle or "arc" end, function(v) D().animStyle = v NS.Refresh() end)
		UI.track[#UI.track + 1] = {
			Update = function()
				local anim = CT.Anim()
				for _, b in ipairs(gameMoves) do b:SetShown(not anim) end
				for _, b in ipairs(animMoves) do b:SetShown(anim) end
				ml.tipText = anim and L.CT_ANIM_TT or L.CT_MOVE_TT
			end,
		}
		y = y - 34
		local fl = UI.TipLabel(c1, L.CT_FONT, L.CT_FONT_TT)
		fl:SetPoint("TOPLEFT", 14, y - 8)
		-- duas fileiras; cada botão escrito na própria letra (dá para ver antes)
		local function PickFont(v)
			D().font = v
			-- (os animados trocam na hora; os do jogo só ao entrar de novo)
			if not CT.Anim() then NS.Print(L.CT_FONT_LATER) end
			NS.Refresh()
		end
		local function GetFont() return D().font or "game" end
		local fonts1 = UI.Chips(c1, 90, y, 80, { { "game", L.CT_FONT_GAME }, { "thin", L.CT_FONT_THIN }, { "bold", L.CT_FONT_BOLD }, { "old", L.CT_FONT_OLD } },
			GetFont, PickFont)
		local fonts2 = UI.Chips(c1, 90, y - 32, 80, { { "comic", L.CT_FONT_COMIC }, { "cartoon", L.CT_FONT_CARTOON }, { "round", L.CT_FONT_ROUND }, { "block", L.CT_FONT_BLOCK } },
			GetFont, PickFont)
		local keys = { "game", "thin", "bold", "old", "comic", "cartoon", "round", "block" }
		for i, b in ipairs({ fonts1[1], fonts1[2], fonts1[3], fonts1[4], fonts2[1], fonts2[2], fonts2[3], fonts2[4] }) do
			local path = FONTS[keys[i]]
			if path and b.text then SafeFont(b.text, path, keys[i] == "block" and 11 or 13, "") end
		end
		local n1 = UI.Label(c1, L.CT_NOTE, "GameFontHighlightSmall", C.muted)
		n1:SetPoint("BOTTOMLEFT", 14, 12)
		n1:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		TargetPreview(c1)

		-- 2) texto no meio da tela (sobre você)
		local c2 = NS.CardAt(body, L.CT_SEC_SELF, -426, 270)
		-- estilo: o texto do jogo ou o nosso animado (mesmo motor, letra e tamanho de cima)
		local sl = UI.TipLabel(c2, L.CT_WHO, L.CT_SELF_WHO_TT)
		sl:SetPoint("TOPLEFT", 14, -44)
		UI.Chips(c2, 90, -36, 110, { { "game", L.CT_WHO_GAME }, { "anim", L.CT_WHO_ANIM } },
			function() return CT.SelfAnim() and "anim" or "game" end, function(v)
				CT.SetSelfAnim(v == "anim")
				NS.Refresh()
			end)
		-- cada caixinha: no Animado guarda na Engenhoca; no Do jogo, a opção do jogo
		local function SelfCheck(text, cvars, key, desc)
			local list = type(cvars) == "table" and cvars or { cvars }
			return UI.Check(c2, text, function()
				if CT.SelfAnim() then return key and D()[key] ~= false end
				return On(list[1])
			end, function(v)
				if CT.SelfAnim() then
					if key then D()[key] = v and true or false end
				else
					for _, n in ipairs(list) do Set(n, v and 1 or 0) end
					SelfTextChanged()
				end
				NS.Refresh()
			end, desc)
		end
		local on = SelfCheck(L.CT_SELF_ON, SELF_CV, "selfShow", L.CT_SELF_DESC)
		on:SetPoint("TOPLEFT", 14, -70)
		on:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
		y = -118
		local gameOnly = {}
		for _, o in ipairs({
			{ L.CT_SELF_MISS, "floatingCombatTextDodgeParryMiss", "selfMiss" },
			{ L.CT_SELF_COMBAT, "floatingCombatTextCombatState", "selfCombat" },
			{ L.CT_SELF_AURAS, { "floatingCombatTextAuras", "floatingCombatTextAuraFade" } },
			{ L.CT_SELF_HEALERS, "floatingCombatTextFriendlyHealers" },
		}) do
			local ck = SelfCheck(o[1], o[2], o[3])
			ck:SetPoint("TOPLEFT", 14, y)
			ck:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
			-- (efeitos e quem te curou: só o jogo sabe mostrar)
			if not o[3] then gameOnly[#gameOnly + 1] = { ck = ck, text = o[1] } end
			y = y - 24
		end
		UI.track[#UI.track + 1] = {
			Update = function()
				local anim = CT.SelfAnim()
				for _, g in ipairs(gameOnly) do
					g.ck:SetAlpha(anim and 0.45 or 1)
					g.ck.label:SetText(anim and (g.text .. L.CT_ONLY_GAME) or g.text)
				end
			end,
		}
		local dl = UI.TipLabel(c2, L.CT_DIR, L.CT_DIR_TT)
		dl:SetPoint("TOPLEFT", 14, y - 12)
		UI.Chips(c2, 90, y - 4, 80, { { 1, L.CT_DIR_UP }, { 2, L.CT_DIR_DOWN }, { 3, L.CT_DIR_ARC } },
			function()
				if CT.SelfAnim() then return tonumber(D().selfDir) or 1 end
				return Num("floatingCombatTextFloatMode") or 1
			end, function(v)
				if CT.SelfAnim() then D().selfDir = v
				else
					Set("floatingCombatTextFloatMode", v)
					SelfTextChanged()
				end
				NS.Refresh()
			end)
		SelfPreview(c2)
	end,
})
