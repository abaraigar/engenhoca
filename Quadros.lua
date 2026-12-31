-- Engenhoca - Estilo dos quadros (você e o alvo)
-- Os quadros do jogo (você e o alvo) podem dar lugar a um estilo da Engenhoca:
--   Esferas         : esfera de vida e esfera de recurso soltas (cada uma onde você quiser)
--                     e o alvo numa esfera, com o recurso dele numa esferinha ao lado
--   Esfera dividida : uma esfera sua (vida | recurso) e uma do alvo
--   Pulso           : barras do jeito de sempre, mas vivas: rastro do dano que desce
--                     devagar, pulso vermelho com pouca vida, brilho em combate, faixa de
--                     "executar" no alvo (abaixo de 20%), ameaça e retrato
-- Nos três: barra de lançamento animada embaixo (faísca, brilho correndo, piscada no fim;
-- no alvo, laranja = dá para interromper, cinza = não dá). A sua fica no lugar da outra.
-- Cada peça anda no "Mover peças na tela". Leve: animações na GPU (AnimationGroup),
-- eventos só de "player"/"target", nada rodando parado (OnUpdate só num lançamento de
-- tempo aberto ou no rastro descendo). Valores secretos: as barras recebem o valor do
-- jogo direto; textos e avisos pelas curvas do jogo.
-- Com um Modelo de interface (HUD) ligado, ele manda (já desenha os seus quadros).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local UF = {}
NS.UF = UF

NS.DEFAULTS.uf = {
	style = "game",  -- "game" (os do jogo) | "orbs" | "split" | "pulse"
	scale = 100,     -- 60..160 %
	text = "both",   -- "both" | "pct" | "num" | "off"
	anim = true,     -- líquido girando, brilho correndo, faísca, pulso em combate
	alert = true,    -- pouca vida (você) e faixa de executar (alvo)
	cast = true,     -- barras de lançamento nos quadros (a sua fica no lugar da outra)
	castStyle = "bar", -- "bar" (embaixo do quadro) | "ring" (meia volta da esfera) | "center" (a sua barra grande no meio
	                   -- da tela, como sem estilo, e a do alvo em cima dela)
	auras = "game",  -- seus buffs/debuffs: "game" (lá em cima, os do jogo) | "frame" (no seu quadro)
	holes = "hide",  -- com um Modelo ligado, as barras de você/alvo dele: "hide" | "keep" | "auras" (efeitos no lugar); na Esfera dividida, fora do "keep", entra o globo de XP
	pos = {},        -- [estilo] = { [peça] = { x, y } }  (centro, a partir do centro da tela)
	psize = {},      -- [estilo] = { [peça] = { main = %, sub = % } } (sub = a esferinha do recurso)
	lowAt = 0.35,    -- "Pouca vida": abaixo de quanto da sua vida a sua peça pulsa (0.20 | 0.35 | 0.50; "alert" = false: não avisa)
	buffMax = 12,    -- quantos buffs aparecem no quadro (os seus e os do alvo): 8 | 12 | 20 | 40 (todos)
	auraSize = 100,  -- tamanho dos buffs/debuffs nos quadros (%): 80 | 100 | 125 | 150
	auraTopMe = "buff", -- o que fica em cima da sua esfera ("buff" | "debuff"); o outro vai para a esquerda
	auraTopTg = "buff", -- idem no alvo (e no foco); o outro vai para a direita
	nameMe = false,  -- seu nome e nível em cima da sua esfera (como o do alvo); só nas esferas
	namePulse = true, -- seu nome e nível no seu quadro do Gibi (na borda de cima)
	aggro = "flash", -- um monstro veio em você: a borda da sua peça fica vermelha. "flash" (pisca e apaga) |
	                 -- "keep" (pisca e fica fraquinha enquanto ele estiver em você) | "off"
}

local MEDIA = "Interface\\AddOns\\Engenhoca\\Media\\Orbs\\"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local T_INTERP = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local T_EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local T_ELAPSED = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
local T_REMAIN = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
local ColorFromBool = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
local STYLES = { "game", "orbs", "split", "pulse" }
local LOW_HP, EXECUTE = 0.35, 0.20

local function D() return NS.db.uf end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Plain(v) return type(v) == "number" and not IsSecret(v) end
local function Has(v) return IsSecret(v) or (v ~= nil and v ~= false) end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end
local function K() return NS.Orbs and NS.Orbs.Kit end
local function HudOn()
	local O = NS.Orbs
	return O and O.IsOn and O.IsOn() or false
end

-- o estilo que vale agora ("game" = os quadros do jogo)
local function Style()
	if not NS.db then return "game" end
	local s = D().style
	if s ~= "orbs" and s ~= "split" and s ~= "pulse" then return "game" end
	if not K() then return "game" end
	return s
end
UF.Style = Style
-- onde fica o lançamento (o antigo "Barra de lançamento nos quadros" desligado = no meio)
local function CastMode(S)
	local d = D()
	if d.cast == false or d.castStyle == "center" then return "center" end
	if d.castStyle == "ring" and (not S or S.ringMe) then return "ring" end
	return "bar"
end
function UF.OwnsPlayerCast() return NS.db ~= nil and Style() ~= "game" and CastMode() ~= "center" end

------------------------------------------------------------------------
-- Peças comuns
------------------------------------------------------------------------
local function Pulse(frame, lo, hi, dur)
	if not frame.CreateAnimationGroup then return nil end
	local ag = frame:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local a = ag:CreateAnimation("Alpha")
	a:SetFromAlpha(lo)
	a:SetToAlpha(hi)
	a:SetDuration(dur)
	if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
	return ag
end
local function Play(ag, on)
	if not ag then return end
	if on then
		if not ag:IsPlaying() then ag:Play() end
	else
		ag:Stop()
	end
end

-- brilho em volta de um quadro retangular (bordas em camadas, cada vez mais fracas)
local function Glow(owner, col)
	local g = CreateFrame("Frame", nil, owner)
	g:SetAllPoints()
	g:SetFrameLevel(math.max(0, owner:GetFrameLevel() - 1))
	g.parts = {}
	for i, a in ipairs({ 0.95, 0.6, 0.36, 0.2, 0.09 }) do
		for _, t in ipairs(UI.Border(g, { col[1], col[2], col[3], a }, i, "BACKGROUND")) do g.parts[#g.parts + 1] = t end
	end
	g.Color = function(r, gg, b)
		for i, t in ipairs(g.parts) do
			local a = ({ 0.95, 0.6, 0.36, 0.2, 0.09 })[math.floor((i - 1) / 4) + 1]
			t:SetVertexColor(r, gg, b, a)
		end
	end
	return g
end

-- auréola em volta de uma esfera (discos cada vez maiores e mais fracos)
local function Halo(owner, size, col)
	local f = CreateFrame("Frame", nil, owner)
	f:SetPoint("CENTER")
	f:SetSize(size, size)
	f:SetFrameLevel(owner:GetFrameLevel())
	-- (o pulso anima o de fora; o aceso / apagado fica no de dentro)
	f.core = CreateFrame("Frame", nil, f)
	f.core:SetAllPoints()
	f.core:SetAlpha(0)
	f.discs = {}
	for i, a in ipairs({ 0.42, 0.26, 0.14, 0.06 }) do
		local t = f.core:CreateTexture(nil, "BACKGROUND")
		t:SetTexture(MEDIA .. "orb_mask")
		t:SetBlendMode("ADD")
		t:SetVertexColor(col[1], col[2], col[3], a)
		t:SetPoint("CENTER")
		t.k = 0.98 + i * 0.07
		f.discs[i] = t
	end
	f.Size = function(s)
		f:SetSize(s, s)
		for _, t in ipairs(f.discs) do t:SetSize(s * t.k, s * t.k) end
	end
	f.Size(size)
	return f
end

-- curva "abaixo de x": 1 abaixo, 0 acima (o jogo avalia, até com o valor secreto).
-- Pontos em degrau que dão certo em linha reta ou em escada; e a curva é conferida
-- (Evaluate com número comum) antes de valer: se não bater, o aviso fica apagado.
local curves = {}
local function StepCurve(limit)
	local c = curves[limit]
	if c ~= nil then return c or nil end
	curves[limit] = false
	if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
	local ok, cv = pcall(C_CurveUtil.CreateCurve)
	if not (ok and cv) then return nil end
	local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
	if step and cv.SetType then pcall(cv.SetType, cv, step) end
	-- (0% = morto: apagado)
	for _, pt in ipairs({ { 0, 0 }, { 0.001, 1 }, { limit, 1 }, { limit + 0.002, 0 }, { 1, 0 } }) do
		if not pcall(cv.AddPoint, cv, pt[1], pt[2]) then
			if not (CreateVector2D and pcall(cv.AddPoint, cv, CreateVector2D(pt[1], pt[2]))) then return nil end
		end
	end
	if cv.Evaluate then
		local okA, full = pcall(cv.Evaluate, cv, 1)
		local okB, low = pcall(cv.Evaluate, cv, limit * 0.5)
		if not (okA and okB and Plain(full) and Plain(low) and full < 0.05 and low > 0.95) then return nil end
	end
	curves[limit] = cv
	return cv
end
-- liga a textura (alpha 1) quando a vida está abaixo do limite; 0 quando não dá para saber
local function GateLow(tex, unit, limit, okH, cur, okM, max)
	if not tex then return end
	tex:SetAlpha(0) -- (apagado por padrão: se o jogo ignorar o valor abaixo, não acende à toa)
	if not (NS.db and D().alert ~= false) then return end
	-- morto ou fantasma: não pulsa
	local okD, dead = pcall(UnitIsDeadOrGhost, unit)
	if okD and not IsSecret(dead) and dead then return end
	if okH and okM and Plain(cur) and Plain(max) then
		tex:SetAlpha((max > 0 and cur > 0 and cur / max < limit) and 1 or 0)
		return
	end
	local cv = StepCurve(limit)
	if not (cv and UnitHealthPercent) then return end
	local ok, v = pcall(UnitHealthPercent, unit, true, cv)
	if not ok or type(v) ~= "number" then return end
	if Plain(v) then
		tex:SetAlpha(v > 0.5 and 1 or 0)
	elseif not pcall(tex.SetAlpha, tex, v) then
		tex:SetAlpha(0)
	end
end

-- rastro do dano: a barra clara de trás segura um instante e desce devagar
local function TrailTick(self, e)
	if self.hold > 0 then
		self.hold = self.hold - e
		return
	end
	local v = self.v - e * self.speed
	if v <= self.goal then
		v = self.goal
		self:SetScript("OnUpdate", nil)
	end
	self.v = v
	self:SetValue(v)
end
local function SetBar(bar, trail, cur, max, instant)
	pcall(bar.SetMinMaxValues, bar, 0, max)
	pcall(bar.SetValue, bar, cur)
	if not trail then return end
	pcall(trail.SetMinMaxValues, trail, 0, max)
	trail.tok = (trail.tok or 0) + 1 -- (cancela a descida que ainda ia acontecer)
	if Plain(cur) and Plain(max) then
		if not instant and Plain(trail.v) and cur < trail.v then
			trail.goal, trail.hold, trail.speed = cur, 0.35, math.max(1, max * 0.55)
			trail:SetScript("OnUpdate", TrailTick)
		else
			trail.v = cur
			trail:SetValue(cur)
			trail:SetScript("OnUpdate", nil)
		end
		return
	end
	-- valor secreto (alvo, foco): não dá para fazer conta, mas dá para imitar a sua
	-- esfera: o rastro segura enquanto os golpes chegam e só desce 0,35 s depois do
	-- último, com a suavização do jogo (subir não aparece: fica atrás do líquido)
	trail.v = nil
	trail:SetScript("OnUpdate", nil)
	if instant or not (T_EASE and C_Timer and C_Timer.After) then
		pcall(trail.SetValue, trail, cur)
		return
	end
	trail.pend = cur
	local tok = trail.tok
	C_Timer.After(0.35, function()
		if trail.tok ~= tok then return end
		if not pcall(trail.SetValue, trail, trail.pend, T_EASE) then pcall(trail.SetValue, trail, trail.pend) end
	end)
end

local function SafeText(fs, v)
	if not pcall(fs.SetText, fs, v) then fs:SetText("") end
end

------------------------------------------------------------------------
-- Barra de lançamento animada
------------------------------------------------------------------------
local CastEnd
local function CastTick(self, elapsed)
	if self.secretMode then
		-- a barra anda sozinha; aqui só confere se o evento de fim se perdeu
		self.checkIn = (self.checkIn or 0) - (elapsed or 0)
		if self.checkIn <= 0 then
			self.checkIn = 0.25
			local ok1, n1 = pcall(UnitCastingInfo, self.unit)
			local ok2, n2 = pcall(UnitChannelInfo, self.unit)
			if not ((ok1 and Has(n1)) or (ok2 and Has(n2))) then CastEnd(self, nil) end
		end
		return
	end
	local now = GetTime()
	if now >= self.endTime then
		CastEnd(self, "ok")
		return
	end
	self.bar:SetValue(self.isChannel and (self.endTime - now) or (now - self.startTime))
	self.time:SetFormattedText(self.timeFmt or "%.1f", self.endTime - now, self.lagMs or 0)
end

function CastEnd(cb, how)
	cb.casting, cb.secretMode = false, false
	cb:SetScript("OnUpdate", nil)
	Play(cb.shineAG, false)
	cb.spark:Hide()
	if how and cb:IsShown() and cb.fadeAG then
		-- fim: pisca (dourado = saiu, vermelho = falhou / interrompido) e some
		if how == "ok" then
			cb.flash:SetVertexColor(1, 0.86, 0.4, 0.9)
			pcall(cb.bar.SetValue, cb.bar, select(2, cb.bar:GetMinMaxValues()))
		else
			cb.flash:SetVertexColor(1, 0.15, 0.1, 0.9)
			cb.bar:SetStatusBarColor(0.75, 0.12, 0.1)
		end
		cb.fadeAG:Stop()
		cb.fadeAG:Play()
	else
		cb:Hide()
	end
end

-- atraso do servidor (só no seu lançamento, com o tempo à mostra): o pedaço final da
-- barra que chega antes de o servidor responder; dá para apertar a próxima magia ali
local function ShowLag(cb)
	if not cb.lag then return end
	local frac, ms
	if cb.unit == "player" and not cb.isChannel and not cb.secretMode and GetNetStats then
		local ok, _, _, home, world = pcall(GetNetStats)
		local l = ok and ((Plain(world) and world > 0 and world) or (Plain(home) and home > 0 and home)) or nil
		local total = (cb.endTime or 0) - (cb.startTime or 0)
		if l and total > 0 then
			frac, ms = math.min(0.45, l / 1000 / total), math.floor(l + 0.5)
		end
	end
	cb.lagMs = ms
	cb.lag:SetShown(frac ~= nil)
	if cb.lagText then cb.lagText:SetShown(frac ~= nil) end
	if frac then
		cb.PlaceLag(frac)
		if cb.lagText then cb.lagText:SetFormattedText("%d ms", ms) end
	end
	cb.timeFmt = cb.lagFmt and (ms and cb.lagFmt or "%.1f") or nil
end

local function CastStart(cb)
	local unit = cb.unit
	local isChannel = false
	local ok, name, _, tex, s, e, _, _, ni = pcall(UnitCastingInfo, unit)
	if not (ok and Has(name)) then
		ok, name, _, tex, s, e, _, ni = pcall(UnitChannelInfo, unit)
		isChannel = true
		if not (ok and Has(name)) then
			if cb.casting then CastEnd(cb, nil) else cb:Hide() end
			return
		end
	end
	-- (um lançamento novo no meio da piscada do anterior: apaga a piscada, senão o
	-- brilho dourado fica parado em cima)
	if cb.fadeAG then cb.fadeAG:Stop() end
	cb.flash:SetAlpha(0)
	cb:SetAlpha(1)
	cb.casting, cb.isChannel = true, isChannel
	if cb.icon then
		local icon = tex
		if not IsSecret(icon) and not icon then icon = QUESTION end
		if not pcall(cb.icon.SetTexture, cb.icon, icon) then cb.icon:SetTexture(QUESTION) end
	end
	SafeText(cb.text, name)
	if IsSecret(s) or IsSecret(e) then
		local dur
		if cb.bar.SetTimerDuration and UnitCastingDuration and UnitChannelDuration then
			local okD, d = pcall(isChannel and UnitChannelDuration or UnitCastingDuration, unit)
			if okD then dur = d end
		end
		if not dur then
			cb.casting = false
			cb:Hide()
			return
		end
		cb.secretMode, cb.checkIn = true, 0.25
		pcall(cb.bar.SetTimerDuration, cb.bar, dur, T_INTERP, isChannel and T_REMAIN or T_ELAPSED)
		cb.time:SetText("")
	else
		if cb.bar.ClearTimerDuration then pcall(cb.bar.ClearTimerDuration, cb.bar) end
		cb.secretMode = false
		cb.startTime, cb.endTime = (tonumber(s) or 0) / 1000, (tonumber(e) or 0) / 1000
		cb.bar:SetMinMaxValues(0, math.max(0.1, cb.endTime - cb.startTime))
	end
	-- cor: a sua dourada (canalizar = verde); a do alvo laranja = dá para interromper, cinza = não dá
	if unit == "player" then
		if isChannel then cb.bar:SetStatusBarColor(0.32, 0.82, 0.38) else cb.bar:SetStatusBarColor(0.98, 0.74, 0.22) end
	elseif IsSecret(ni) then
		if not (ColorFromBool and pcall(function()
			cb.bar:SetStatusBarColor(ColorFromBool(ni, 0.55, 1.00), ColorFromBool(ni, 0.55, 0.58), ColorFromBool(ni, 0.58, 0.12))
		end)) then
			cb.bar:SetStatusBarColor(1.00, 0.58, 0.12)
		end
	elseif ni == true then
		cb.bar:SetStatusBarColor(0.55, 0.55, 0.58)
	else
		cb.bar:SetStatusBarColor(1.00, 0.58, 0.12)
	end
	ShowLag(cb)
	local anim = D().anim ~= false
	cb.spark:SetShown(anim)
	Play(cb.shineAG, anim)
	cb:Show()
	cb:SetScript("OnUpdate", CastTick)
	CastTick(cb, 0)
end

local function BuildCast(parent, unit, w, h, comic)
	local cb = CreateFrame("Frame", nil, parent)
	cb:SetSize(w, h)
	cb.unit = unit
	local bg = cb:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.03, 0.025, 0.02, 0.88)
	if comic then
		-- gibi: contorno grosso de tinta e sombra deslocada
		local sd = cb:CreateTexture(nil, "BACKGROUND", nil, -8)
		sd:SetTexture(FLAT)
		sd:SetVertexColor(0, 0, 0, 0.7)
		sd:SetPoint("TOPLEFT", 4, -4)
		sd:SetPoint("BOTTOMRIGHT", 4, -4)
		for i = 0, 1 do UI.Border(cb, { 0.06, 0.05, 0.04, 1 }, i, "BORDER") end
	else
		UI.Border(cb, { 0, 0, 0, 0.95 }, 0, "BORDER")
		UI.Border(cb, { 0.55, 0.45, 0.2, 0.7 }, 1, "BORDER")
	end
	cb.icon = cb:CreateTexture(nil, "ARTWORK")
	cb.icon:SetSize(h + 2, h + 2)
	cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if unit == "player" then
		cb.icon:SetPoint("RIGHT", cb, "LEFT", -4, 0)
	else
		cb.icon:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	end
	local bar = CreateFrame("StatusBar", nil, cb)
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", -1, 1)
	bar:SetStatusBarTexture(comic and FLAT or (MEDIA .. "hud_bar"))
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	cb.bar = bar
	local fill = bar:GetStatusBarTexture()
	-- brilho correndo por dentro da parte cheia
	local clip = CreateFrame("Frame", nil, bar)
	clip:SetClipsChildren(true)
	clip:SetPoint("TOPLEFT", bar, "TOPLEFT")
	if fill then clip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT") else clip:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT") end
	local sh = clip:CreateTexture(nil, "OVERLAY")
	UI.Gradient(sh, "HORIZONTAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.38 })
	sh:SetBlendMode("ADD")
	sh:SetSize(math.floor(w * 0.22), h)
	sh:SetPoint("RIGHT", bar, "LEFT", 0, 0)
	if sh.CreateAnimationGroup then
		local ag = sh:CreateAnimationGroup()
		ag:SetLooping("REPEAT")
		local t = ag:CreateAnimation("Translation")
		t:SetOffset(w + math.floor(w * 0.22), 0)
		t:SetDuration(1.15)
		cb.shineAG = ag
	end
	-- faísca na ponta
	local tf = CreateFrame("Frame", nil, bar)
	tf:SetAllPoints()
	tf:SetFrameLevel(bar:GetFrameLevel() + 3)
	cb.spark = tf:CreateTexture(nil, "OVERLAY")
	cb.spark:SetTexture(SPARK)
	cb.spark:SetBlendMode("ADD")
	cb.spark:SetSize(16, h * 2.4)
	if fill then cb.spark:SetPoint("CENTER", fill, "RIGHT", 0, 0) else cb.spark:SetPoint("CENTER", bar, "LEFT") end
	cb.text = tf:CreateFontString(nil, "OVERLAY")
	local cfont = comic and "Interface\\AddOns\\Engenhoca\\Media\\Fonts\\Bangers.ttf" or FONT
	if comic then
		UF.ComicFont(cb.text, cfont, math.max(8, math.floor(h * 0.85)), "OUTLINE")
	else
		cb.text:SetFont(cfont, math.max(8, math.floor(h * 0.72)), "OUTLINE")
	end
	cb.text:SetPoint("LEFT", 4, 0)
	cb.text:SetPoint("RIGHT", -34, 0)
	cb.text:SetJustifyH("LEFT")
	cb.text:SetWordWrap(false)
	cb.time = tf:CreateFontString(nil, "OVERLAY")
	cb.time:SetFont(FONT, math.max(8, math.floor(h * 0.68)), "OUTLINE")
	cb.time:SetPoint("RIGHT", -4, 0)
	cb.time:SetTextColor(1, 0.92, 0.75)
	-- atraso do servidor: o fim da barra em vermelho, e os ms embaixo dele
	if unit == "player" then
		cb.lag = tf:CreateTexture(nil, "OVERLAY", nil, -1)
		cb.lag:SetTexture(FLAT)
		cb.lag:SetVertexColor(1, 0.12, 0.08, 0.5)
		cb.lag:SetPoint("TOPRIGHT", bar, "TOPRIGHT")
		cb.lag:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
		cb.lag:Hide()
		cb.lagText = tf:CreateFontString(nil, "OVERLAY")
		cb.lagText:SetFont(FONT, 8, "OUTLINE")
		cb.lagText:SetTextColor(1, 0.5, 0.42)
		cb.lagText:SetPoint("TOPRIGHT", cb, "BOTTOMRIGHT", 0, -2)
		cb.lagText:Hide()
		cb.PlaceLag = function(frac)
			cb.lag:SetWidth(math.max(1, (bar:GetWidth() or w) * frac))
		end
	end
	-- piscada do fim + sumir
	cb.flash = tf:CreateTexture(nil, "OVERLAY", nil, 2)
	cb.flash:SetTexture(FLAT)
	cb.flash:SetBlendMode("ADD")
	cb.flash:SetAllPoints(bar)
	cb.flash:SetAlpha(0)
	if cb.CreateAnimationGroup then
		local ag = cb:CreateAnimationGroup()
		local a1 = ag:CreateAnimation("Alpha")
		a1:SetTarget(cb.flash)
		a1:SetFromAlpha(0.85)
		a1:SetToAlpha(0)
		a1:SetDuration(0.3)
		local a2 = ag:CreateAnimation("Alpha")
		a2:SetFromAlpha(1)
		a2:SetToAlpha(0)
		a2:SetStartDelay(0.12)
		a2:SetDuration(0.3)
		ag:SetScript("OnFinished", function()
			cb.flash:SetAlpha(0)
			if not cb.casting then cb:Hide() end
			cb:SetAlpha(1)
		end)
		cb.fadeAG = ag
	end
	cb:Hide()
	return cb
end

-- lançamento em meia volta da esfera: meio anel que enche de baixo para cima
-- (canalizar: esvazia). É uma barra de verdade (vertical, com a textura do meio anel),
-- então anda sozinha até com o tempo escondido, igual à barra de baixo.
-- side: o lado do meio anel, "left" | "right" (Esferas: para fora; Esfera dividida:
-- para dentro, virado para a outra esfera). center: nome e tempo centrados embaixo
-- (sem esferinha do recurso no caminho)
local function BuildCastRing(btn, unit, size, side, center)
	local tex = MEDIA .. (side == "right" and "cast_half_r" or "cast_half_l")
	local w = math.floor(size / 2)
	local cb = CreateFrame("Frame", nil, btn)
	cb:SetSize(w, size)
	cb:SetPoint(side == "right" and "LEFT" or "RIGHT", btn, "CENTER", 0, 0)
	cb.unit = unit
	-- trilho: escuro, com a sombra um pouco maior por trás (dá volume)
	local shade = cb:CreateTexture(nil, "BACKGROUND", nil, -1)
	shade:SetTexture(tex)
	shade:SetPoint("TOPLEFT", -1, 1)
	shade:SetPoint("BOTTOMRIGHT", 1, -1)
	shade:SetVertexColor(0, 0, 0, 0.45)
	local track = cb:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(tex)
	track:SetAllPoints()
	track:SetVertexColor(0.06, 0.05, 0.04, 0.8)
	local bar = CreateFrame("StatusBar", nil, cb)
	bar:SetAllPoints()
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture(tex)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	cb.bar = bar
	local fill = bar:GetStatusBarTexture()
	local tf = CreateFrame("Frame", nil, cb)
	tf:SetAllPoints()
	tf:SetFrameLevel(bar:GetFrameLevel() + 3)
	-- faísca na ponta: uma linha clara cortada no formato do anel, presa ao topo da parte
	-- cheia, então só acende o pedaço do anel onde o lançamento está
	local sp = CreateFrame("Frame", nil, tf)
	sp:SetSize(w, 12)
	if fill then sp:SetPoint("CENTER", fill, "TOP", 0, 0) else sp:SetPoint("CENTER", bar, "BOTTOM") end
	local mask = sp:CreateMaskTexture()
	mask:SetTexture(tex, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(cb)
	local halo = sp:CreateTexture(nil, "OVERLAY")
	halo:SetTexture(FLAT)
	halo:SetBlendMode("ADD")
	halo:SetVertexColor(1, 0.85, 0.45, 0.45)
	halo:SetPoint("LEFT"); halo:SetPoint("RIGHT"); halo:SetHeight(10)
	if halo.AddMaskTexture then pcall(halo.AddMaskTexture, halo, mask) end
	local core = sp:CreateTexture(nil, "OVERLAY", nil, 1)
	core:SetTexture(FLAT)
	core:SetBlendMode("ADD")
	core:SetVertexColor(1, 0.97, 0.85, 1)
	core:SetPoint("LEFT"); core:SetPoint("RIGHT"); core:SetHeight(3)
	if core.AddMaskTexture then pcall(core.AddMaskTexture, core, mask) end
	sp:Hide()
	cb.spark = sp
	-- atraso do servidor (só o seu): a ponta de cima do anel em vermelho
	if unit == "player" then
		cb.lag = tf:CreateTexture(nil, "OVERLAY", nil, -1)
		cb.lag:SetTexture(tex)
		cb.lag:SetVertexColor(1, 0.12, 0.08, 0.6)
		cb.lag:SetPoint("TOPLEFT", cb, "TOPLEFT")
		cb.lag:SetPoint("TOPRIGHT", cb, "TOPRIGHT")
		cb.lag:Hide()
		cb.PlaceLag = function(frac)
			cb.lag:SetHeight(math.max(1, size * frac))
			cb.lag:SetTexCoord(0, 1, 0, frac)
		end
		cb.lagFmt = "%.1f  |cffff7a6a%d ms|r"
	end
	-- nome e tempo embaixo da esfera (nas Esferas, fugindo da esferinha do recurso)
	cb.text = tf:CreateFontString(nil, "OVERLAY")
	cb.text:SetFont(FONT, 10, "OUTLINE")
	cb.text:SetTextColor(1, 0.92, 0.75)
	cb.text:SetWidth(150)
	cb.text:SetWordWrap(false)
	cb.time = tf:CreateFontString(nil, "OVERLAY")
	cb.time:SetFont(FONT, 9, "OUTLINE")
	cb.time:SetTextColor(0.85, 0.80, 0.68)
	local pad = math.floor((size - btn:GetWidth()) / 2) + 3
	local anchor = center and "TOP" or (side == "right" and "TOPLEFT" or "TOPRIGHT")
	local dx = center and 0 or (side == "right" and -24 or 24)
	cb.text:SetPoint(anchor, btn, "BOTTOM", dx, -pad)
	cb.text:SetJustifyH(center and "CENTER" or (side == "right" and "LEFT" or "RIGHT"))
	cb.time:SetPoint(anchor, cb.text, (anchor:gsub("TOP", "BOTTOM")), 0, -1)
	cb.icon = tf:CreateTexture(nil, "OVERLAY")
	cb.icon:Hide()
	-- piscada do fim (o meio anel inteiro) + sumir
	cb.flash = tf:CreateTexture(nil, "OVERLAY", nil, 2)
	cb.flash:SetTexture(tex)
	cb.flash:SetBlendMode("ADD")
	cb.flash:SetAllPoints(cb)
	cb.flash:SetAlpha(0)
	if cb.CreateAnimationGroup then
		local ag = cb:CreateAnimationGroup()
		local a1 = ag:CreateAnimation("Alpha")
		a1:SetTarget(cb.flash)
		a1:SetFromAlpha(0.9)
		a1:SetToAlpha(0)
		a1:SetDuration(0.3)
		local a2 = ag:CreateAnimation("Alpha")
		a2:SetFromAlpha(1)
		a2:SetToAlpha(0)
		a2:SetStartDelay(0.12)
		a2:SetDuration(0.3)
		ag:SetScript("OnFinished", function()
			cb.flash:SetAlpha(0)
			if not cb.casting then cb:Hide() end
			cb:SetAlpha(1)
		end)
		cb.fadeAG = ag
	end
	cb:Hide()
	return cb
end

------------------------------------------------------------------------
-- Botão de unidade (clique = alvo, direito = menu) com a arte dentro
------------------------------------------------------------------------
local root
local function UnitButton(name, unit, w, h)
	local b = CreateFrame("Button", name, root, "SecureUnitButtonTemplate")
	b:SetSize(w, h)
	b:SetAttribute("unit", unit)
	b:SetAttribute("*type1", "target")
	b:SetAttribute("*type2", "togglemenu")
	b:RegisterForClicks("AnyUp")
	b.unit = unit
	b:SetScript("OnEnter", function(self)
		if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) else GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
		pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b.art = CreateFrame("Frame", nil, b)
	b.art:SetAllPoints()
	-- "pulinho" ao trocar de alvo (só a arte, nunca o botão seguro)
	if b.art.CreateAnimationGroup then
		local ag = b.art:CreateAnimationGroup()
		local s1 = ag:CreateAnimation("Scale")
		if s1.SetScaleFrom then s1:SetScaleFrom(0.92, 0.92) s1:SetScaleTo(1, 1) else s1:SetScale(1.08, 1.08) end
		s1:SetDuration(0.16)
		if s1.SetSmoothing then s1:SetSmoothing("OUT") end
		local a1 = ag:CreateAnimation("Alpha")
		a1:SetFromAlpha(0.4)
		a1:SetToAlpha(1)
		a1:SetDuration(0.16)
		b.popAG = ag
	end
	return b
end
-- o miolo recebe os seus cliques de "Cliques e Macros" (curar etc.); a borda da
-- esfera / a foto continuam: esquerdo seleciona, direito abre o menu do jogo
local function ClickArea(b, frac, region)
	if not region then
		region = CreateFrame("Frame", nil, b)
		local sz = math.floor(math.min(b:GetWidth(), b:GetHeight()) * frac + 0.5)
		region:SetSize(sz, sz)
		region:SetPoint("CENTER")
	end
	b.clickRegion = region
	if NS.Clicks and NS.Clicks.AddUnitFrame then NS.Clicks.AddUnitFrame(b) end
end

-- nome do alvo com o nível na cor da dificuldade (e "+" para elite)
local function PaintName(fs, unit)
	local okN, name = pcall(UnitName, unit)
	-- (no Forever o nome vem em duas partes, "Tio" e "Ed": junta as duas)
	local okF, full = pcall(NS.FullName, unit)
	if okF and type(full) == "string" and full ~= "" then okN, name = true, full end
	local okL, lvl = pcall(UnitLevel, unit)
	local lv = ""
	local col = "|cffffd100"
	if okL and Plain(lvl) then
		lv = lvl > 0 and tostring(lvl) or "??"
		if lvl > 0 and GetCreatureDifficultyColor then
			local ok, c = pcall(GetCreatureDifficultyColor, lvl)
			if ok and type(c) == "table" and c.r then col = string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5)) end
		end
		local okC, cls = pcall(UnitClassification, unit)
		if okC and type(cls) == "string" and not IsSecret(cls) then
			if cls == "elite" or cls == "rareelite" or cls == "worldboss" then lv = lv .. "+" end
		end
	end
	if okN and Has(name) then
		if lv ~= "" then
			if not pcall(fs.SetFormattedText, fs, "%s%s|r  %s", col, lv, name) then SafeText(fs, name) end
		else
			SafeText(fs, name)
		end
	else
		fs:SetText(lv)
	end
end

local function ClassRGB(unit)
	local k = K()
	if k and k.ClassColor then
		local r, g, b = k.ClassColor(unit)
		if r then return r, g, b end
	end
	return 0.2, 0.8, 0.3
end

------------------------------------------------------------------------
-- Buffs e debuffs: desenhados pelo quadro de efeitos do próprio jogo
-- (AuraContainer), que vale em combate mesmo com valores secretos.
-- Alvo: buffs em cima, debuffs do lado de fora (à direita). Os seus, com
-- "No quadro": buffs em cima, debuffs à esquerda. Montados fora de combate.
-- A fileira de cima começa do lado do meio da tela e cresce para fora.
------------------------------------------------------------------------
local AU = { buff = { px = 22, n = 12, line = 10 }, debuff = { px = 28, n = 8, line = 4 } }
local function MyAuras() return NS.db ~= nil and D().auras == "frame" end
local function AuraScale()
	local v = tonumber(NS.db and D().auraSize) or 100
	return math.max(0.6, math.min(2, v / 100))
end
local function HoleMode()
	local h = NS.db and D().holes
	return (h == "keep" or h == "auras") and h or "hide"
end
local auraFmt
local function AuraFmt()
	if auraFmt ~= nil then return auraFmt or nil end
	auraFmt = false
	local ok, f = pcall(function()
		local fm = C_StringUtil.CreateNumericRuleFormatter()
		local up = Enum.NumericRuleFormatRounding.Up
		fm:SetBreakpoints({
			{ threshold = 0, step = 1, rounding = up, format = "%d" },
			{ threshold = 90, format = "%dm", components = { { div = 60, step = 1, rounding = up } } },
			{ threshold = 5400, format = "%dh", components = { { div = 3600, step = 1, rounding = up } } },
		})
		return fm
	end)
	if ok and f then auraFmt = f end
	return auraFmt or nil
end
-- o botão nasce com tamanho zero: o tamanho vai aqui (depois o jogo pode travá-lo)
-- cancel: os seus buffs saem com o botão direito, igual aos de cima (o próprio botão do
-- jogo cancela; o addon só diz qual clique)
local function AuraInit(px, harmful, cancel)
	return function(ab)
		pcall(function()
			if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(ab, px, px) else ab:SetSize(px, px) end
			pcall(ab.SetTooltipAnchorPoint, ab, "ANCHOR_BOTTOMRIGHT")
			pcall(ab.SetMouseMotionEnabled, ab, true) -- (dica sim; o clique passa para o quadro)
			if cancel and ab.SetCancelAuraButtons then
				pcall(ab.SetMouseClickEnabled, ab, true)
				pcall(ab.SetCancelAuraButtons, ab, "RightButtonUp")
			end
			local edge = ab:CreateTexture(nil, "BACKGROUND")
			edge:SetPoint("TOPLEFT", -1, 1)
			edge:SetPoint("BOTTOMRIGHT", 1, -1)
			if harmful then edge:SetColorTexture(0.6, 0.07, 0.05, 1) else edge:SetColorTexture(0, 0, 0, 1) end
			local icon = ab:CreateTexture(nil, "ARTWORK")
			icon:SetAllPoints()
			icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			ab:SetIcon(icon)
			local over = CreateFrame("Frame", nil, ab)
			over:SetAllPoints()
			over:SetFrameLevel(ab:GetFrameLevel() + 3)
			local count = over:CreateFontString(nil, "OVERLAY")
			count:SetFont(FONT, math.max(8, math.floor(px * 0.42)), "OUTLINE")
			count:SetPoint("BOTTOMRIGHT", 2, -1)
			pcall(ab.SetApplicationCount, ab, count)
			local tm = over:CreateFontString(nil, "OVERLAY")
			tm:SetFont(FONT, math.max(8, math.floor(px * 0.42)), "OUTLINE")
			tm:SetPoint("CENTER", 0, 0)
			if ab.SetDurationText then
				local fm = AuraFmt()
				if not (fm and pcall(ab.SetDurationText, ab, tm, { textFormatter = fm })) then pcall(ab.SetDurationText, ab, tm) end
			end
		end)
	end
end
local function AuraBox(parent, unit, kind)
	local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
	if load then pcall(load, "Blizzard_AuraContainer") end
	local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
	if not (ok and c) then return nil end
	local a = AU[kind]
	local good = pcall(function()
		local mine = unit == "player" and kind == "buff"
		local opts = { initializeFrame = AuraInit(a.px, kind == "debuff", mine) }
		if _G.AuraContainerSortMethod then opts.sortMethod = _G.AuraContainerSortMethod.Expiration end
		c:AddAuraGroup("main", kind == "debuff" and "HARMFUL" or "HELPFUL", opts)
		pcall(c.SetAuraGroupMaxFrameCount, c, "main", a.n)
		pcall(c.SetAuraGroupLayout, c, "main", { elementWidth = a.px, elementHeight = a.px, elementSpacing = 3, lineSpacing = 3 })
		if c.SetEditModePreviewEnabled then pcall(c.SetEditModePreviewEnabled, c, false) end
		pcall(c.EnableMouse, c, false)
		c:SetFrameLevel(parent:GetFrameLevel() + 20)
		c:SetUnit(unit)
	end)
	if not good then pcall(c.Hide, c) return nil end
	c.kind, c.unit = kind, unit
	return c
end
-- lugar e direção (h "Left"/"Right", v "Up"/"Down"); line = ícones por linha
local function Flow(c, point, rel, relPoint, x, y, h, v, line, scale)
	if not c then return end
	-- (a distância do quadro não muda com o tamanho dos ícones)
	scale = scale or 1
	x, y = x / scale, y / scale
	c.flow = { point, rel, relPoint, x, y, h, v, scale }
	if c.kind == "buff" then
		local n = tonumber(NS.db and D().buffMax) or AU.buff.n
		pcall(c.SetAuraGroupMaxFrameCount, c, "main", math.max(1, math.min(c.cap or 40, n)))
	end
	pcall(function()
		c:SetScale(scale or 1)
		c:ClearAllPoints()
		c:SetPoint(point, rel, relPoint, x, y)
		pcall(c.SetFlowLayoutAnchorPoint, c, point)
		local flow = AnchorUtil and AnchorUtil.FlowDirection
		if flow then pcall(c.SetFlowLayoutGrowthDirection, c, flow[h], flow[v]) end
		pcall(c.SetFlowLayoutMaximumLineSize, c, math.max(1, line) * (AU[c.kind].px + 3))
	end)
end
-- liga / desliga (o "target" muda de dono: desliga, troca e liga de novo)
local function AuraOn(c, on)
	if not c then return end
	pcall(c.SetEnabled, c, false)
	if on then
		pcall(c.SetUnit, c, c.unit)
		pcall(c.SetEnabled, c, true)
	end
	pcall(c.SetShown, c, on and true or false)
end
-- encantamentos temporários da arma (Língua de Fogo, óleos, pedras...): o quadro de efeitos
-- do jogo não mostra no Forever, então são botões nossos à esquerda dos seus buffs (mão
-- principal mais perto deles). Ícone da arma, tempo e dica da arma; o botão direito tira
-- (botão seguro do jogo, "cancelaura": vale até em combate). Montados e arrumados fora de
-- combate; em combate só acendem / apagam
local ENCH = { rows = {} }
do
	local SLOTS = { 16, 17 }
	local function Left(ms)
		if type(ms) ~= "number" or IsSecret(ms) or ms <= 0 then return "" end
		local sec = math.ceil(ms / 1000)
		if sec < 90 then return tostring(sec) end
		if sec < 5400 then return math.ceil(sec / 60) .. "m" end
		return math.ceil(sec / 3600) .. "h"
	end
	local function Info()
		if not GetWeaponEnchantInfo then return nil end
		local ok, hasMH, mhExp, _, mhID, hasOH, ohExp, _, ohID = pcall(GetWeaponEnchantInfo)
		if not ok then return nil end
		local function On(v) return not IsSecret(v) and (v == true or v == 1) end
		local function Id(v) return (type(v) == "number" and not IsSecret(v)) and v or nil end
		return { [16] = On(hasMH) and (mhExp or 0) or nil, [17] = On(hasOH) and (ohExp or 0) or nil,
			id = { [16] = Id(mhID), [17] = Id(ohID) } }
	end
	-- de qual magia é o encantamento (para o ícone e a dica): 1) o que o addon aprendeu ao
	-- você lançar (Cooldowns.lua: magia -> encantamento); 2) o nome do encantamento na dica
	-- da arma ("Fúria dos Ventos 3 (49 min)") batendo com o nome de uma magia que encanta
	-- arma; 3) uma magia sua com esse nome. Sem nada (venenos, óleos): o ícone da arma
	local IMBUES = { 8017, 8024, 8033, 8232 }
	local cache = {}
	local function SpellName(id)
		if C_Spell and C_Spell.GetSpellName then
			local ok, n = pcall(C_Spell.GetSpellName, id)
			if ok and type(n) == "string" then return n end
		end
		if GetSpellInfo then
			local ok, n = pcall(GetSpellInfo, id)
			if ok and type(n) == "string" then return n end
		end
	end
	local function SpellTex(id)
		if C_Spell and C_Spell.GetSpellTexture then
			local ok, t = pcall(C_Spell.GetSpellTexture, id)
			if ok and t then return t end
		end
		if GetSpellTexture then
			local ok, t = pcall(GetSpellTexture, id)
			if ok and t then return t end
		end
	end
	local function Norm(t) return (t:lower():gsub("%-", " "):gsub("%s+", " ")) end
	local function EnchName(slot)
		if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
		local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
		if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
		for _, ln in ipairs(data.lines) do
			local t, c = ln.leftText, ln.leftColor
			if type(t) == "string" and not IsSecret(t) and type(c) == "table" and type(c.g) == "number" and not IsSecret(c.g)
				and c.g > 0.85 and (c.r or 1) < 0.3 then
				local base = t:match("^(.-)%s*%(%d+[^%(%)]*%)$")
				if base and base ~= "" then return base end
			end
		end
	end
	local function Source(slot, enchID)
		local key = (enchID or 0) .. ":" .. slot
		local c = cache[key]
		if c and (c.spell or c.at > GetTime() - 30) then return c end
		c = { at = GetTime(), name = EnchName(slot) }
		local learned = NS.db and type(NS.db.imbues) == "table" and NS.db.imbues or {}
		if enchID then
			-- (várias magias podem ter sido anotadas com o mesmo encantamento: vale a que
			-- é de encantar arma e, entre elas, a de número maior = a patente mais alta)
			local CDm = NS.Cooldowns
			for sp, e in pairs(learned) do
				if e == enchID and type(sp) == "number" and (not (CDm and CDm.ImbueName) or CDm.ImbueName(sp))
					and (not c.spell or sp > c.spell) then
					c.spell = sp
				end
			end
		end
		if not c.spell and c.name then
			local want = Norm((c.name:gsub("%s*%d+$", "")))
			local cands = {}
			for _, x in ipairs(IMBUES) do cands[#cands + 1] = x end
			for sp in pairs(learned) do cands[#cands + 1] = sp end
			for _, sp in ipairs(cands) do
				local n = type(sp) == "number" and SpellName(sp)
				if n and Norm(n):find(want, 1, true) then c.spell = sp break end
			end
			if not c.spell then c.tex = SpellTex((c.name:gsub("%s*%d+$", ""))) end
		end
		if c.spell then c.tex = SpellTex(c.spell) end
		cache[key] = c
		return c
	end
	-- acende / apaga e o tempo (fora de combate também arruma: só os que existem, colados)
	-- Tirar com o botão direito: o jeito pronto do jogo ("cancelaura" com o lugar da arma)
	-- não funciona no Forever (falta uma lista no código dele). O quadro de buffs do
	-- próprio jogo (canto de cima) tira certo: o nosso botão "aperta" o botão dele deste
	-- encantamento (recurso seguro do jogo). Arrumado fora de combate.
	function ENCH.Proxy(slot)
		local bf = rawget(_G, "BuffFrame")
		local list = bf and bf.auraFrames
		if type(list) ~= "table" then return nil end
		for _, f in ipairs(list) do
			local info = f.buttonInfo
			if type(info) == "table" and info.auraType == "TempEnchant" and info.ID == slot then return f end
		end
		return nil
	end
	function ENCH.SetCancel(b, slot)
		local f = ENCH.Proxy(slot)
		if f == b.proxy then return end
		b.proxy = f
		if f then
			b:SetAttribute("type2", "click")
			b:SetAttribute("clickbutton2", f)
		else
			b:SetAttribute("type2", "cancelaura")
			b:SetAttribute("clickbutton2", nil)
		end
	end
	-- os buffs dos totens (Força da Terra, Fonte de Mana...) saem da fileira de buffs: o
	-- totem já aparece ao lado, com o tempo. São os buffs já vistos cujo nome está no nome
	-- de um totem seu ("Força da Terra" em "Totem de Força da Terra"). Só fora de combate
	-- aprende, fora de combate, qual buff vem de qual totem (o buff cujo nome está no nome
	-- do totem que está no chão: "Força da Terra" em "Totem de Força da Terra")
	function ENCH.LearnTotemBuffs()
		if Locked() or not NS.db or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
		-- (a cada 5 s basta: o que se aprende não muda)
		local now = GetTime()
		if ENCH.learnAt and now < ENCH.learnAt then return end
		ENCH.learnAt = now + 5
		NS.db.totemBuffs = type(NS.db.totemBuffs) == "table" and NS.db.totemBuffs or {}
		local tb = NS.db.totemBuffs
		for slot = 2, 4 do
			local ok, have, tn, _, dur = pcall(GetTotemInfo, slot)
			if ok and have and type(tn) == "string" and not IsSecret(tn) and type(dur) == "number"
				and not IsSecret(dur) and dur > 0 then
				for i = 1, 40 do
					local okA, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
					if not okA or type(a) ~= "table" then break end
					local nm, sid = a.name, a.spellId
					if type(nm) == "string" and not IsSecret(nm) and #nm >= 5 and type(sid) == "number"
						and not IsSecret(sid) and tn:find(nm, 1, true) then
						tb[sid] = slot
					end
				end
			end
		end
	end
	-- no alcance do totem? O quadro de buffs do próprio jogo mostra, por cima do ícone apagado,
	-- o ícone aceso só enquanto você tem o buff dele (em combate o addon não pode saber).
	-- Fogo não põe buff em você: fica sempre aceso. Montado fora de combate
	function ENCH.TotemRange(b, slot)
		local N = NS.Cooldowns and NS.Cooldowns.Native
		if slot == 1 or not (N and N.NewSafe) or Locked() then return end
		local set, ids = {}, {}
		for sid, sl in pairs(NS.db and NS.db.totemBuffs or {}) do
			if sl == slot then set[sid] = true; ids[#ids + 1] = sid end
		end
		if #ids == 0 then b.rangeOn = false return end
		table.sort(ids)
		local key = table.concat(ids, ",")
		if not b.rng then
			local h = CreateFrame("Frame", nil, b)
			h:SetAllPoints()
			h:SetFrameLevel(b:GetFrameLevel() + 1)
			local ns = N.NewSafe(h, "totem:" .. slot, 1, "player", nil, { includeSpellIDs = set })
			if not ns then b.rangeOn = false return end
			local t = ns.bar:CreateTexture(nil, "ARTWORK")
			t:SetAllPoints(ns.bar)
			t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.rng = { s = ns, tex = t, key = key }
		elseif b.rng.key ~= key then
			if N.SetCand(b.rng.s, { includeSpellIDs = set }) then b.rng.key = key end
		end
		b.rangeOn = true
	end
	function ENCH.ExcludeTotemBuffs(row)
		local box = row.buffBox
		local CDm = NS.Cooldowns
		if not (box and row.tot and CDm and CDm.Seen and CDm.TotemNames) or Locked() then return end
		local names = CDm.TotemNames() or {}
		local set, sig = {}, {}
		for _, sv in ipairs(CDm.Seen()) do
			if type(sv.name) == "string" and #sv.name >= 5 and type(sv.id) == "number" then
				for tn in pairs(names) do
					if tn:find(sv.name, 1, true) then
						set[sv.id] = true
						sig[#sig + 1] = sv.id
						break
					end
				end
			end
		end
		for sid in pairs(NS.db and NS.db.totemBuffs or {}) do
			if not set[sid] then set[sid] = true; sig[#sig + 1] = sid end
		end
		table.sort(sig)
		sig = table.concat(sig, ",")
		if sig == row.exclSig then return end
		row.exclSig = sig
		pcall(box.SetAuraGroupCandidateFilters, box, "main", next(set) and { excludeSpellIDs = set } or {})
	end
	function ENCH.Paint(row)
		if not row.on then return end
		local inf = Info() or {}
		local free = not Locked()
		local x = 0
		if free and row.tot then
			pcall(ENCH.LearnTotemBuffs)
			pcall(ENCH.ExcludeTotemBuffs, row)
		end
		for i, slot in ipairs(SLOTS) do
			local b = row.btns[i]
			local exp = inf[slot]
			if exp then
				local src = Source(slot, inf.id and inf.id[slot])
				b.src, b.left = src, exp
				local tex = src.tex
				if not tex then
					local okT, t = pcall(GetInventoryItemTexture, "player", slot)
					tex = okT and t or 134400
				end
				b.icon:SetTexture(tex)
				b.time:SetText(Left(exp))
			end
			b:SetAlpha(exp and 1 or 0)
			if free then
				b:SetShown(exp ~= nil)
				if exp then
					pcall(ENCH.SetCancel, b, slot)
					b:ClearAllPoints()
					if row.fromLeft then b:SetPoint("LEFT", row, "LEFT", x, 0) else b:SetPoint("RIGHT", row, "RIGHT", -x, 0) end
					x = x + row.px + 3
				end
			end
		end
		-- totens (xamã): o buff deles vem sem tempo (dura enquanto você está perto); o tempo
		-- é do totem. Ficam sempre no lugar (o jogo não deixa mostrar botão na luta), na
		-- ordem dos elementos, e só aparecem quando o totem existe
		-- (fora de combate os totens ativos vêm primeiro, colados; os lugares vazios ficam
		-- no fim, reservados para um totem posto durante a luta)
		local order, later = {}, {}
		for slot in ipairs(row.tot or {}) do
			local okA, hv, _, _, du = pcall(GetTotemInfo, slot)
			local active = okA and not IsSecret(hv) and hv and (type(du) ~= "number" or IsSecret(du) or du > 0)
			if active then order[#order + 1] = slot else later[#later + 1] = slot end
		end
		for _, slot in ipairs(later) do order[#order + 1] = slot end
		for _, slot in ipairs(free and order or {}) do
			local b = row.tot[slot]
			if b then
				b:Show()
				b:ClearAllPoints()
				if row.fromLeft then b:SetPoint("LEFT", row, "LEFT", x, 0) else b:SetPoint("RIGHT", row, "RIGHT", -x, 0) end
				x = x + row.px + 3
			end
		end
		for slot, b in ipairs(row.tot or {}) do
			-- (o jogo diz "tem" para todo espaço de totem que existe, mesmo vazio: o totem
			-- de verdade é o que tem duração, como no quadro de totens do próprio jogo)
			local ok, have, _, _, dur, icon = pcall(GetTotemInfo, slot)
			if ok and type(dur) == "number" and not IsSecret(dur) and not IsSecret(have) then
				b:SetAlpha((have and dur > 0) and 1 or 0)
			else
				-- (em combate o jogo esconde a duração, e o "tem" vem sim até para espaço
				-- vazio: pergunta se a duração do totem é zero, e o jogo decide sozinho)
				local okD, d = pcall(GetTotemDuration, slot)
				local okZ, zero = false, nil
				if okD and d then okZ, zero = pcall(d.IsZero, d) end
				if okD and d == nil then
					-- (sem totem o jogo não devolve duração nenhuma: espaço vazio)
					b:SetAlpha(0)
				elseif okZ and zero ~= nil then
					if IsSecret(zero) then
						if not pcall(b.SetAlphaFromBoolean, b, zero, 0, 1) then b:SetAlpha(1) end
					else
						b:SetAlpha(zero and 0 or 1)
					end
				elseif ok and IsSecret(have) then
					if not pcall(b.SetAlphaFromBoolean, b, have, 1, 0) then b:SetAlpha(1) end
				else
					b:SetAlpha((ok and have) and 1 or 0)
				end
			end
			if ok and icon ~= nil then pcall(b.icon.SetTexture, b.icon, icon) end
			if free then
				pcall(ENCH.TotemRange, b, slot)
				-- (a cópia acesa, mostrada pelo jogo no alcance: o ícone do totem de agora)
				if b.rng and ok and icon ~= nil then pcall(b.rng.tex.SetTexture, b.rng.tex, icon) end
			end
			-- fora do alcance = apagado (o aceso vem por cima, pelo quadro do jogo)
			b.icon:SetAlpha(b.rangeOn and 0.35 or 1)
			local okT, tl = pcall(GetTotemTimeLeft, slot)
			if okT and type(tl) == "number" and not IsSecret(tl) then
				b.time:SetText(Left(tl * 1000))
				b.cd:Hide()
			else
				-- (tempo escondido: o relógio do jogo conta sozinho)
				b.time:SetText("")
				local okD, dur = pcall(GetTotemDuration, slot)
				if okD and dur and pcall(b.cd.SetCooldownFromDurationObject, b.cd, dur) then b.cd:Show() else b.cd:Hide() end
			end
		end
	end
	function ENCH.Build(par, px)
		if Locked() then return nil end
		local row = CreateFrame("Frame", nil, par)
		row:SetSize(px * 2 + 3, px)
		row:SetFrameLevel(par:GetFrameLevel() + 20)
		row.px = px
		row.btns = {}
		for i, slot in ipairs(SLOTS) do
			local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
			b:SetSize(px, px)
			b:RegisterForClicks("RightButtonUp", "RightButtonDown")
			b:SetAttribute("type2", "cancelaura")
			b:SetAttribute("target-slot", slot)
			local edge = b:CreateTexture(nil, "BACKGROUND")
			edge:SetPoint("TOPLEFT", -1, 1)
			edge:SetPoint("BOTTOMRIGHT", 1, -1)
			edge:SetColorTexture(0.55, 0.25, 0.85, 1) -- (borda roxa: é da arma, não um buff)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetAllPoints()
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.time = b:CreateFontString(nil, "OVERLAY")
			b.time:SetFont(FONT, math.max(8, math.floor(px * 0.42)), "OUTLINE")
			b.time:SetPoint("CENTER", 0, 0)
			-- a dica: a magia do encantamento (ou o nome dele), o tempo e a arma; sem a dica
			-- do item (ela abria a comparação com o equipado)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
				local src = self.src or {}
				if not (src.spell and pcall(GameTooltip.SetSpellByID, GameTooltip, src.spell)) then
					GameTooltip:SetText(src.name or L.UF_ENCH_T, 0.3, 1, 0.3)
				end
				local okL, link = pcall(GetInventoryItemLink, "player", slot)
				if okL and type(link) == "string" then GameTooltip:AddLine(link, 1, 1, 1) end
				local tl = Left(self.left)
				if tl ~= "" then GameTooltip:AddLine(string.format(L.UF_ENCH_LEFT, tl), 1, 0.82, 0.2) end
				GameTooltip:AddLine(L.UF_ENCH_TIP, 0.6, 0.6, 0.6, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:Hide()
			row.btns[i] = b
		end
		local okC, _, cls = pcall(UnitClass, "player")
		if okC and cls == "SHAMAN" and GetTotemInfo then
			row:SetSize(px * 6 + 15, px)
			row.tot = {}
			for slot = 1, 4 do
				local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
				b:SetSize(px, px)
				b:RegisterForClicks("RightButtonUp", "RightButtonDown")
				-- botão direito: destrói o totem (ação segura do próprio jogo; vale em combate)
				b:SetAttribute("type2", "destroytotem")
				b:SetAttribute("totem-slot", slot)
				local edge = b:CreateTexture(nil, "BACKGROUND")
				edge:SetPoint("TOPLEFT", -1, 1)
				edge:SetPoint("BOTTOMRIGHT", 1, -1)
				edge:SetColorTexture(0.25, 0.6, 0.3, 1) -- (borda verde: é totem)
				b.icon = b:CreateTexture(nil, "ARTWORK")
				b.icon:SetAllPoints()
				b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
				b.cd:SetAllPoints()
				pcall(b.cd.SetDrawSwipe, b.cd, false)
				pcall(b.cd.SetDrawEdge, b.cd, false)
				-- (o relógio do jogo, usado quando o tempo vem escondido: no tamanho dos buffs)
				local fsz = math.max(8, math.floor(px * 0.42))
				local fname = "EngenhocaTotemFont" .. fsz
				local fo = rawget(_G, fname)
				if not fo then
					fo = CreateFont(fname)
					fo:SetFont(FONT, fsz, "OUTLINE")
				end
				pcall(b.cd.SetCountdownFont, b.cd, fname)
				b.cd:Hide()
				local over = CreateFrame("Frame", nil, b)
				over:SetAllPoints()
				-- (acima do ícone aceso que o jogo põe por cima quando você está no alcance)
				over:SetFrameLevel(b:GetFrameLevel() + 12)
				b.cd:SetFrameLevel(b:GetFrameLevel() + 11)
				b.time = over:CreateFontString(nil, "OVERLAY")
				b.time:SetFont(FONT, math.max(8, math.floor(px * 0.42)), "OUTLINE")
				b.time:SetPoint("CENTER", 0, 0)
				b:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
					if not (GameTooltip.SetTotem and pcall(GameTooltip.SetTotem, GameTooltip, slot)) then
						local okI, _, name = pcall(GetTotemInfo, slot)
						GameTooltip:SetText((okI and not IsSecret(name) and name) or L.CB_TOTEM, 0.3, 1, 0.3)
					end
					GameTooltip:AddLine(L.UF_TOTEM_TIP, 0.6, 0.6, 0.6, true)
					GameTooltip:Show()
				end)
				b:SetScript("OnLeave", function() GameTooltip:Hide() end)
				b:SetAlpha(0)
				row.tot[slot] = b
			end
		end
		local acc = 0
		row:SetScript("OnUpdate", function(self, e)
			acc = acc + (e or 0)
			if acc < 1 then return end
			acc = 0
			ENCH.Paint(self)
		end)
		row:Hide()
		ENCH.rows[row] = true
		return row
	end
	-- à esquerda de onde os buffs começam (a mesma âncora, crescendo para o outro lado)
	function ENCH.Place(row, buff, on)
		if not row or Locked() then return end
		local f = buff and buff.flow
		row.buffBox = buff
		row.on = (on and f) and true or false
		if not row.on then row:Hide() return end
		row:SetScale(f[8])
		row:ClearAllPoints()
		row.fromLeft = nil
		if f[1] == "TOPRIGHT" and f[3] == "LEFT" then
			-- buffs ao lado (à esquerda da esfera): a arma fica logo acima da coluna deles
			row:SetPoint("BOTTOMRIGHT", f[2], f[3], f[4], f[5] + 4)
		elseif f[1]:find("RIGHT") then
			-- buffs crescendo para a esquerda: a arma e os totens ficam numa fileira logo em
			-- cima, começando do mesmo lado (lugar fixo: presa ao quadro de buffs do jogo ela
			-- sumia, porque o tamanho dele é secreto para addons). Mão principal mais perto
			-- do meio
			row:SetPoint(f[1], f[2], f[3], f[4], f[5] + row.px + 4)
		else
			local pt = f[1]:gsub("LEFT", "RIGHT")
			row:SetPoint(pt, f[2], f[3], f[4] - 4, f[5])
		end
		row:Show()
		ENCH.Paint(row)
	end
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterUnitEvent, ev, "UNIT_INVENTORY_CHANGED", "player")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	pcall(ev.RegisterEvent, ev, "PLAYER_TOTEM_UPDATE")
	ev:SetScript("OnEvent", function()
		for row in pairs(ENCH.rows) do ENCH.Paint(row) end
	end)
end

-- /engenhoca totens: o que o jogo responde de cada espaço de totem (para achar erros)
NS.Slash = NS.Slash or {}
NS.Slash.totens = function()
	NS.Print("totens (em combate: " .. tostring(Locked()) .. "):")
	local function V(v) return IsSecret(v) and "secreto" or tostring(v) end
	for slot = 1, 4 do
		local ok, have, name, _, dur = pcall(GetTotemInfo, slot)
		local okD, d = pcall(GetTotemDuration, slot)
		local z = "?"
		if okD and d then
			local okZ, zero = pcall(d.IsZero, d)
			z = okZ and V(zero) or "erro"
		elseif okD then z = "sem duração" else z = "erro" end
		print(string.format("   %d: tem=%s nome=%s duração=%s | zerada=%s", slot,
			ok and V(have) or "erro", ok and V(name) or "-", ok and V(dur) or "-", z))
	end
end

local function BuildAuras(S)
	if S.auraBox or Locked() or not S.auras then return end
	S.auraBox = {}
	for side, spec in pairs(S.auras) do
		local unit = (side == "me" and "player") or (side == "fo" and "focus") or "target"
		local par = spec.parent or spec.piece.art
		S.auraBox[side] = { buff = AuraBox(par, unit, "buff"), debuff = AuraBox(par, unit, "debuff") }
		-- (o foco: menos ícones; cap = máximo de cada um)
		for kind, box in pairs(S.auraBox[side]) do
			box.cap = spec.cap and spec.cap[kind] or nil
			if box.cap then pcall(box.SetAuraGroupMaxFrameCount, box, "main", box.cap) end
		end
		if side == "me" then S.auraBox[side].ench = ENCH.Build(par, AU.buff.px) end
	end
end
local function AurasOff(S)
	for _, box in pairs(S and S.auraBox or {}) do
		AuraOn(box.buff, false)
		AuraOn(box.debuff, false)
		ENCH.Place(box.ench, nil, false)
	end
end
-- onde ficam: perto do quadro, ou no espaço do Modelo ("Efeitos no lugar": buffs na
-- linha de cima, debuffs na de baixo, do tamanho que couber)
local function AuraLayout(S)
	local A = S and S.auraBox
	if not A or Locked() then return end
	local holes = HoleMode() == "auras" and NS.Orbs and NS.Orbs.UnitHoles and NS.Orbs.UnitHoles() or nil
	for side, box in pairs(A) do
		local spec = S.auras[side]
		local isMe = side == "me"
		local on = (not isMe) or MyAuras()
		local hole = holes and holes[side]
		if hole then
			local hh, hw = hole:GetHeight(), hole:GetWidth()
			if type(hh) ~= "number" or hh <= 0 then hh = 44 end
			if type(hw) ~= "number" or hw <= 0 then hw = 180 end
			local ratio = (hole:GetEffectiveScale() or 1) / math.max(0.01, spec.piece.art:GetEffectiveScale() or 1)
			local row = math.max(10, math.floor((hh - 3) / 2))
			for _, kind in ipairs({ "buff", "debuff" }) do
				local px = AU[kind].px
				local sc = row * ratio / px
				local line = math.max(1, math.floor(hw * ratio / ((px + 3) * sc)))
				local top = kind == "buff"
				-- começam perto do meio da tela e crescem para fora (você: esquerda; alvo: direita)
				local pt = (top and "TOP" or "BOTTOM") .. (isMe and "RIGHT" or "LEFT")
				Flow(box[kind], pt, hole, pt, 0, 0, isMe and "Left" or "Right", top and "Down" or "Up", line, sc)
			end
		else
			local p = spec.piece
			local ak = AuraScale()
			local by = spec.by
			if isMe then
				-- (ladino / druida: as bolinhas de combo passam um pouco do topo da esfera;
				-- o que fica em cima sobe para não ficar em cima delas)
				if spec.comboLift then
					local okC, _, cls = pcall(UnitClass, "player")
					if okC and (cls == "ROGUE" or cls == "DRUID") then by = by + spec.comboLift end
				end
				-- com o seu nome em cima da esfera, os efeitos sobem por cima dele (como no alvo)
				if spec.nameOpt and D().nameMe then by = by + 16 end
			end
			-- o que fica em cima (o outro vai para o lado de fora: você = esquerda; alvo / foco = direita)
			local topKind = (isMe and D().auraTopMe or D().auraTopTg) == "debuff" and "debuff" or "buff"
			local sideKind = topKind == "buff" and "debuff" or "buff"
			local ln = spec.line
			-- quantos por fileira: em cima cabe a largura da esfera; do lado, poucos
			local topLine = (ln and ln.buff or AU.buff.line) * (topKind == "buff" and 1 or AU.buff.px / AU.debuff.px)
			local sideLine = (ln and ln.debuff or AU.debuff.line) * (sideKind == "debuff" and 1 or AU.debuff.px / AU.buff.px)
			topLine, sideLine = math.max(1, math.floor(topLine)), math.max(1, math.floor(sideLine))
			-- o do lado: perto da borda redonda (com um respiro de 5), começando um pouco acima do meio (no canto do
			-- quadrado ficava solto no ar, longe da esfera); desce pela borda, onde ela é mais larga
			local sh = p.GetHeight and tonumber(p:GetHeight()) or 0
			if not sh or sh <= 0 then sh = 124 end
			local sy = math.floor(sh * 0.25 + 0.5)
			-- a fileira de cima começa do lado do meio da tela e cresce para fora
			-- (a sua para a esquerda, a do alvo para a direita)
			if isMe then
				Flow(box[topKind], "BOTTOMRIGHT", p, "TOPRIGHT", -spec.bx, by, "Left", "Up", topLine, ak)
				Flow(box[sideKind], "TOPRIGHT", p, "LEFT", -5, sy, "Left", "Down", sideLine, ak)
			else
				Flow(box[topKind], "BOTTOMLEFT", p, "TOPLEFT", spec.bx, by, "Right", "Up", topLine, ak)
				Flow(box[sideKind], "TOPLEFT", p, "RIGHT", 5, sy, "Right", "Down", sideLine, ak)
			end
		end
		AuraOn(box.buff, on)
		AuraOn(box.debuff, on)
		if box.ench then ENCH.Place(box.ench, box.buff, on) end
	end
end

------------------------------------------------------------------------
-- Os estilos. Cada um: S.pieces[chave] = botão; S.me / S.tg = listas de
-- "partes" com o que cada uma mostra (hp, trail, pow, textos, avisos...)
------------------------------------------------------------------------
local styles = {}

local function TextMode() return NS.db and D().text or "both" end
local function AnimOn() return not NS.db or D().anim ~= false end

-- câmara do rastro logo atrás do líquido; o resto da esfera sobe junto, na mesma ordem
local function LayerTrail(o, trailCh, mainCh)
	local lv = mainCh.bar:GetFrameLevel()
	for _, c in ipairs({ o:GetChildren() }) do
		if c ~= trailCh.bar and c ~= mainCh.bar and c:GetFrameLevel() > lv then c:SetFrameLevel(c:GetFrameLevel() + 2) end
	end
	trailCh.bar:SetFrameLevel(lv)
	trailCh.clip:Hide()
	mainCh.bar:SetFrameLevel(lv + 1)
	mainCh.clip:SetFrameLevel(lv + 2)
end

-- aviso de aggro: a borda da sua peça acende em vermelho (nítida, na borda; o de pouca
-- vida é o brilho macio pulsando atrás). "f" diz se o monstro está em você (o jogo pode
-- acender por sim/não secreto); "glow" tem a força: pisca 3 vezes ao chegar e depois
-- fica fraquinha ("keep") ou apaga ("flash")
local AGGRO = { RED = { 1, 0.14, 0.08 } }
function AGGRO.Build(S, piece, size, under)
	local R = AGGRO.RED
	local f = CreateFrame("Frame", nil, piece.art)
	-- (abaixo da esferinha do recurso, que fica em cima da borda)
	f:SetFrameLevel(under and math.max(piece.art:GetFrameLevel() + 1, under:GetFrameLevel() - 1) or (piece.art:GetFrameLevel() + 30))
	f:SetAlpha(0)
	local g = CreateFrame("Frame", nil, f)
	g:SetAllPoints()
	if size then
		-- esferas: o anel em vermelho por cima da borda (duas vezes: mais forte)
		f:SetPoint("CENTER", piece, "CENTER")
		f:SetSize(size, size)
		for i = 1, 2 do
			local ring = g:CreateTexture(nil, "OVERLAY", nil, i)
			ring:SetTexture(MEDIA .. "orb_ring")
			ring:SetTexCoord(0.074, 0.926, 0.074, 0.926)
			ring:SetAllPoints()
			pcall(ring.SetDesaturated, ring, true)
			ring:SetBlendMode("ADD")
			ring:SetVertexColor(R[1], R[2], R[3], 1)
		end
	else
		-- gibi: um contorno vermelho por fora da tinta do quadro
		f:SetAllPoints(piece.box or piece)
		for i = 2, 4 do UI.Border(g, { R[1], R[2], R[3], 1 }, i, "OVERLAY") end
	end
	local ag = g:CreateAnimationGroup()
	for i = 1, 3 do
		local a = ag:CreateAnimation("Alpha")
		a:SetFromAlpha(0.15); a:SetToAlpha(1); a:SetDuration(0.14); a:SetOrder(i * 2 - 1)
		local b = ag:CreateAnimation("Alpha")
		b:SetFromAlpha(1); b:SetToAlpha(0.15); b:SetDuration(0.26); b:SetOrder(i * 2)
	end
	f.glow, f.ag = g, ag
	S.aggro = f
end

-- esfera cheia (Diablo), com câmara de rastro atrás do líquido
local function FullOrb(parent, size, bezel, combo, unit)
	local k = K()
	local o = CreateFrame("Frame", nil, parent)
	o:SetPoint("CENTER")
	k.BuildFullOrb(o, { combo = combo })
	o.trailCh = k.BuildLiquidChamber(o, MEDIA .. "orb_mask")
	LayerTrail(o, o.trailCh, o.ch)
	o.trailCh.bar:SetStatusBarColor(1, 0.86, 0.6, 0.9)
	-- (começa vazia: só a vida mexe no rastro; na esferinha do recurso ele ficava
	-- cheio para sempre e aparecia bege por cima do recurso baixo)
	o.trailCh.bar:SetValue(0)
	o.size, o.bezelTex, o.ringUnit = size, bezel, unit
	o.Restyle = function()
		k.StyleFullOrb(o, o.size, o.bezelTex, 0.70, AnimOn(), TextMode())
		k.SizeChamber(o.trailCh, o.inner or math.floor(o.size * 0.70 + 0.5), false)
	end
	o.Restyle()
	return o
end

local function BuildOrbs()
	local k = K()
	local S = { key = "orbs", pieces = {}, me = {}, tg = {} }
	-- sua vida
	local hp = UnitButton("EngenhocaUFOrbHealth", "player", 124, 124)
	ClickArea(hp, 0.62)
	hp.halo = Halo(hp.art, 124, { 1, 0.1, 0.08 })
	hp.haloAG = Pulse(hp.halo, 0.35, 1, 0.45)
	-- (pontos de combo em arco em cima da esfera de vida)
	local oh = FullOrb(hp.art, 124, MEDIA .. "orb_ring", true)
	-- seu recurso: esferinha grudada embaixo à direita (espelho da do alvo), com o número
	local mpW = CreateFrame("Frame", nil, hp.art)
	mpW:SetSize(62, 62)
	mpW:SetPoint("CENTER", hp, "BOTTOMRIGHT", -4, 12)
	mpW:SetFrameLevel(oh:GetFrameLevel() + 10)
	local om = FullOrb(mpW, 62, MEDIA .. "orb_ring", false)
	local meName = hp.art:CreateFontString(nil, "OVERLAY")
	meName:SetFont(FONT, 12, "OUTLINE")
	meName:SetWidth(200)
	meName:SetWordWrap(false)
	S.me[#S.me + 1] = {
		name = meName, nameOpt = { piece = hp, lift = 8 }, -- (opcional; sobe acima das bolinhas de combo)
		hp = oh.bar, trail = oh.trailCh.bar, incMask = MEDIA .. "orb_mask", hpVal = oh.valText, hpPct = oh.pctText,
		tintHp = function(r, g, b) k.TintChamber(oh.ch, r, g, b) end,
		low = hp.halo.core, lowAG = hp.haloAG, orb = oh, orb2 = om,
		comboF = oh.comboF, combos = oh.combos,
		pow = om.bar, powVal = om.valText, powPct = om.pctText, powWrap = mpW,
		tintPow = function(r, g, b) k.TintChamber(om.ch, r, g, b) end,
	}
	S.pieces.hp = hp
	hp.subOrb = mpW
	AGGRO.Build(S, hp, 124, mpW)
	-- sua barra de lançamento: embaixo da esfera (abaixo da esferinha); ou o arco em volta
	S.barMe = BuildCast(hp, "player", 160, 14)
	S.barMe:SetPoint("TOP", hp, "BOTTOM", 0, -26)
	S.ringMe = BuildCastRing(hp, "player", 140, "left")
	S.foot = 42 -- (o que fica embaixo da peça: esferinha e barra de lançamento)
	-- o alvo: esfera, nome em cima, esferinha do recurso ao lado, lançamento embaixo
	local tg = UnitButton("EngenhocaUFOrbTarget", "target", 124, 124)
	ClickArea(tg, 0.62)
	tg.halo = Halo(tg.art, 124, { 1, 0.5, 0.05 })
	tg.haloAG = Pulse(tg.halo, 0.3, 1, 0.35)
	local ot = FullOrb(tg.art, 124, MEDIA .. "orb_ring", false, "target")
	local tp = CreateFrame("Frame", nil, tg.art)
	tp:SetSize(62, 62)
	tp:SetPoint("CENTER", tg, "BOTTOMLEFT", 4, 12)
	tp:SetFrameLevel(ot:GetFrameLevel() + 10)
	local op = FullOrb(tp, 62, MEDIA .. "orb_ring", false, "target")
	local name = tg.art:CreateFontString(nil, "OVERLAY")
	name:SetFont(FONT, 12, "OUTLINE")
	name:SetPoint("BOTTOM", tg, "TOP", 0, 4)
	name:SetWidth(200)
	name:SetWordWrap(false)
	S.tg[#S.tg + 1] = {
		hp = ot.bar, trail = ot.trailCh.bar, incMask = MEDIA .. "orb_mask", hpVal = ot.valText, hpPct = ot.pctText,
		tintHp = function(r, g, b) k.TintChamber(ot.ch, r, g, b) end,
		pow = op.bar, powWrap = tp, tintPow = function(r, g, b) k.TintChamber(op.ch, r, g, b) end,
		name = name, low = tg.halo.core, lowAG = tg.haloAG, exec = true, orb = ot, orb2 = op,
	}
	op.valText:Hide()
	op.pctText:Hide()
	S.pieces.tg = tg
	tg.subOrb = tp
	S.barTg = BuildCast(tg, "target", 160, 14)
	S.barTg:SetPoint("TOP", tg, "BOTTOM", 0, -26) -- (abaixo da esferinha do recurso)
	S.ringTg = BuildCastRing(tg, "target", 140, "right")
	S.castMe, S.castTg = S.barMe, S.barTg
	S.auras = { me = { piece = hp, bx = 0, by = 6, comboLift = 8, nameOpt = true }, tg = { piece = tg, bx = 0, by = 22 } }
	S.Restyle = function()
		oh.Restyle(); om.Restyle(); ot.Restyle(); op.Restyle()
		op.valText:Hide(); op.pctText:Hide()
	end
	S.hpColor = function() return k.RED[1], k.RED[2], k.RED[3] end
	S.tgColor = S.hpColor -- (esfera: vida sempre vermelha, a sua e a do alvo)
	return S
end

-- esfera dividida (vida | recurso), com rastro na metade da vida
local function SplitOrb(parent, size, unit)
	local k = K()
	local o = CreateFrame("Frame", nil, parent)
	o:SetPoint("CENTER")
	k.BuildSplitOrb(o)
	o.trailCh = k.BuildLiquidChamber(o, MEDIA .. "orb_mask_left")
	LayerTrail(o, o.trailCh, o.hpCh)
	o.trailCh.bar:SetStatusBarColor(1, 0.86, 0.6, 0.9)
	o.trailCh.bar:SetValue(0)
	o.size, o.ringUnit = size, unit
	o.Restyle = function()
		k.StyleSplitOrb(o, o.size, AnimOn(), TextMode())
		k.SizeChamber(o.trailCh, math.floor(o.size * 0.70 + 0.5), false)
	end
	o.Restyle()
	return o
end

local function BuildSplit()
	local k = K()
	local S = { key = "split", pieces = {}, me = {}, tg = {} }
	local me = UnitButton("EngenhocaUFSplitMe", "player", 136, 136)
	ClickArea(me, 0.62)
	me.halo = Halo(me.art, 136, { 1, 0.1, 0.08 })
	me.haloAG = Pulse(me.halo, 0.35, 1, 0.45)
	local o = SplitOrb(me.art, 136)
	local meName = me.art:CreateFontString(nil, "OVERLAY")
	meName:SetFont(FONT, 12, "OUTLINE")
	meName:SetWidth(200)
	meName:SetWordWrap(false)
	S.me[#S.me + 1] = {
		name = meName, nameOpt = { piece = me, lift = 16 },
		hp = o.hpCh.bar, trail = o.trailCh.bar, incMask = MEDIA .. "orb_mask_left", hpVal = o.hpVal, hpPct = o.hpPct,
		tintHp = function(r, g, b) k.TintChamber(o.hpCh, r, g, b) end,
		pow = o.powCh.bar, powVal = o.powVal, powPct = o.powPct,
		tintPow = function(r, g, b) k.TintChamber(o.powCh, r, g, b) end,
		comboF = o.comboF, combos = o.combos, low = me.halo.core, lowAG = me.haloAG, orb = o,
	}
	S.pieces.me = me
	AGGRO.Build(S, me, 136)
	S.barMe = BuildCast(me, "player", 170, 14)
	S.barMe:SetPoint("TOP", me, "BOTTOM", 9, -10)
	S.ringMe = BuildCastRing(me, "player", 128, "right", true) -- para dentro (a esfera dividida aparece um pouco menor que o quadro)
	S.foot = 26
	local tg = UnitButton("EngenhocaUFSplitTarget", "target", 136, 136)
	ClickArea(tg, 0.62)
	tg.halo = Halo(tg.art, 136, { 1, 0.5, 0.05 })
	tg.haloAG = Pulse(tg.halo, 0.3, 1, 0.35)
	local ot = SplitOrb(tg.art, 136, "target")
	local name = tg.art:CreateFontString(nil, "OVERLAY")
	name:SetFont(FONT, 12, "OUTLINE")
	name:SetPoint("BOTTOM", tg, "TOP", 0, 4)
	name:SetWidth(200)
	name:SetWordWrap(false)
	S.tg[#S.tg + 1] = {
		hp = ot.hpCh.bar, trail = ot.trailCh.bar, incMask = MEDIA .. "orb_mask_left", hpVal = ot.hpVal, hpPct = ot.hpPct,
		tintHp = function(r, g, b) k.TintChamber(ot.hpCh, r, g, b) end,
		pow = ot.powCh.bar, powVal = ot.powVal, powPct = ot.powPct,
		tintPow = function(r, g, b) k.TintChamber(ot.powCh, r, g, b) end,
		name = name, low = tg.halo.core, lowAG = tg.haloAG, exec = true, orb = ot,
		splitFull = ot, -- (alvo sem recurso: a esfera fica inteira de vida)
	}
	ot.comboF:Hide()
	S.pieces.tg = tg
	S.barTg = BuildCast(tg, "target", 170, 14)
	S.barTg:SetPoint("TOP", tg, "BOTTOM", -9, -10)
	S.ringTg = BuildCastRing(tg, "target", 128, "left", true)
	S.castMe, S.castTg = S.barMe, S.barTg
	S.auras = { me = { piece = me, bx = 0, by = 6, comboLift = 16, nameOpt = true }, tg = { piece = tg, bx = 0, by = 22 } }
	S.Restyle = function() o.Restyle(); ot.Restyle(); ot.comboF:Hide() end
	S.hpColor = function() return k.RED[1], k.RED[2], k.RED[3] end
	S.tgColor = S.hpColor -- (esfera: vida sempre vermelha, a sua e a do alvo)
	return S
end

-- Gibi (estilo "pulse"): quadro de história em quadrinhos — painel escuro (como o fundo
-- das barras), contorno grosso de tinta com filete dourado, sombra deslocada, cores
-- chapadas com luz e sombra, etiqueta torta com a vida,
-- nome em letra de gibi. Vivo: rastro amarelo do dano, pulso com pouca vida, brilho em
-- combate, faixa de executar e ameaça no alvo.
local FONTS_DIR = "Interface\\AddOns\\Engenhoca\\Media\\Fonts\\"
local F_TITLE = FONTS_DIR .. "LuckiestGuy.ttf"
local F_NUM = FONTS_DIR .. "Bangers.ttf"
local INK = { 0.06, 0.05, 0.04, 1 }
local PW, PH, PORT = 252, 62, 60
local BAR_W = PW - (PORT - 10) - 24

local comicTexts = {} -- [texto] = { arquivo, tamanho, contorno } (para UF.FixComic)
local function ComicFont(fs, file, size, flags)
	comicTexts[fs] = { file, size, flags }
	local ok = fs:SetFont(file, size, flags or "THICKOUTLINE")
	-- (se a fonte do gibi não carregar, a letra do jogo: senão o texto some sem aviso)
	if ok == false or not fs:GetFont() then fs:SetFont(FONT, size, "OUTLINE") end
end
UF.ComicFont = ComicFont
-- O jogo lê o arquivo da fonte aos poucos: texto escrito antes de ela chegar fica vazio até
-- alguém escrever de novo. Os números mudam toda hora e voltam sozinhos; o nome é escrito uma
-- vez só e sumia até o /reload. Aqui: pede as fontes já ao carregar o addon...
do
	local pre = CreateFrame("Frame", nil, UIParent)
	pre:SetSize(1, 1)
	pre:SetPoint("BOTTOMLEFT")
	pre:SetAlpha(0)
	for _, file in ipairs({ F_TITLE, F_NUM }) do
		local fs = pre:CreateFontString(nil, "BACKGROUND")
		fs:SetPoint("BOTTOMLEFT")
		if pcall(fs.SetFont, fs, file, 13, "OUTLINE") and fs:GetFont() then fs:SetText("Aa1") end
	end
end
-- ...e refaz a letra (troca pela do jogo e volta, senão ele acha que nada mudou)
function UF.RefreshComicFonts()
	for fs, c in pairs(comicTexts) do
		pcall(fs.SetFont, fs, FONT, c[2], "OUTLINE")
		ComicFont(fs, c[1], c[2], c[3])
	end
end
-- contorno de tinta: "px" linhas pretas, de dentro para fora
local function Ink(f, px, col)
	for i = 0, px - 1 do UI.Border(f, col or INK, i, "BORDER") end
end

-- barra chapada com luz em cima, sombra embaixo e risquinhos a cada 25%
local function ComicBar(parent, w, h)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(w, h)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.18, 0.15, 0.13, 1)
	Ink(f, 2)
	local trail = CreateFrame("StatusBar", nil, f)
	trail:SetPoint("TOPLEFT", 1, -1)
	trail:SetPoint("BOTTOMRIGHT", -1, 1)
	trail:SetStatusBarTexture(FLAT)
	trail:SetStatusBarColor(1, 0.93, 0.3, 1)
	trail:SetMinMaxValues(0, 1)
	trail:SetValue(0)
	local bar = CreateFrame("StatusBar", nil, f)
	bar:SetAllPoints(trail)
	bar:SetFrameLevel(trail:GetFrameLevel() + 1)
	bar:SetStatusBarTexture(FLAT)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local fill = bar:GetStatusBarTexture()
	local hi = bar:CreateTexture(nil, "OVERLAY")
	hi:SetTexture(FLAT)
	hi:SetVertexColor(1, 1, 1, 0.42)
	hi:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, -1)
	if fill then hi:SetPoint("RIGHT", fill, "RIGHT", -1, 0) else hi:SetPoint("RIGHT", bar, "RIGHT") end
	hi:SetHeight(math.max(2, math.floor(h * 0.26)))
	local sh = bar:CreateTexture(nil, "OVERLAY")
	sh:SetTexture(FLAT)
	sh:SetVertexColor(0, 0, 0, 0.3)
	sh:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	if fill then sh:SetPoint("RIGHT", fill, "RIGHT", 0, 0) else sh:SetPoint("RIGHT", bar, "RIGHT") end
	sh:SetHeight(math.max(2, math.floor(h * 0.3)))
	local top = CreateFrame("Frame", nil, f)
	top:SetAllPoints()
	top:SetFrameLevel(bar:GetFrameLevel() + 2)
	for i = 1, 3 do
		local t = top:CreateTexture(nil, "OVERLAY")
		t:SetTexture(FLAT)
		t:SetVertexColor(INK[1], INK[2], INK[3], 0.55)
		t:SetSize(2, math.max(3, math.floor(h * 0.45)))
		t:SetPoint("BOTTOM", f, "BOTTOMLEFT", math.floor(w * i / 4), 1)
	end
	f.bar, f.trail, f.top = bar, trail, top
	return f
end

-- etiqueta torta (amarela com contorno) — o número grande da vida
local function Tag(parent, angle)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(50, 26)
	local function Piece(w, h, col, sub)
		local t = f:CreateTexture(nil, "ARTWORK", nil, sub)
		t:SetTexture(FLAT)
		t:SetSize(w, h)
		t:SetPoint("CENTER")
		t:SetVertexColor(col[1], col[2], col[3], col[4] or 1)
		if t.SetRotation then pcall(t.SetRotation, t, math.rad(angle)) end
		return t
	end
	Piece(52, 26, INK, 0)
	Piece(46, 20, { 1, 0.84, 0.12 }, 1)
	local hl = Piece(46, 5, { 1, 1, 1, 0.45 }, 2)
	hl:ClearAllPoints()
	hl:SetPoint("CENTER", 0, 5)
	f.text = f:CreateFontString(nil, "OVERLAY")
	ComicFont(f.text, F_NUM, 17, "")
	f.text:SetTextColor(INK[1], INK[2], INK[3])
	f.text:SetPoint("CENTER", 0, -1)
	if f.text.SetRotation then pcall(f.text.SetRotation, f.text, math.rad(angle)) end
	return f
end

local function ComicFrame(name, unit, mirror)
	local b = UnitButton(name, unit, PW, PH)
	local a = b.art
	local box = CreateFrame("Frame", nil, a)
	box:SetPoint("TOPLEFT", mirror and 0 or (PORT - 10), -4)
	box:SetPoint("BOTTOMRIGHT", mirror and -(PORT - 10) or 0, 2)
	-- painel escuro com sombra deslocada (o "pop" do gibi)
	local shadow = box:CreateTexture(nil, "BACKGROUND", nil, -8)
	shadow:SetTexture(FLAT)
	shadow:SetVertexColor(0, 0, 0, 0.75)
	shadow:SetPoint("TOPLEFT", 5, -5)
	shadow:SetPoint("BOTTOMRIGHT", 5, -5)
	local paper = box:CreateTexture(nil, "BACKGROUND", nil, 0)
	paper:SetAllPoints()
	UI.Gradient(paper, "VERTICAL", { 0.055, 0.05, 0.045, 0.96 }, { 0.14, 0.12, 0.10, 0.96 })
	Ink(box, 3)
	UI.Border(box, { 0.62, 0.5, 0.24, 0.85 }, 3, "BORDER") -- filete dourado por dentro da tinta
	-- retícula (pontinhos) no canto
	for r = 0, 2 do
		for c = 0, 5 do
			local d = box:CreateTexture(nil, "BACKGROUND", nil, 2)
			d:SetTexture(MEDIA .. "orb_mask")
			local sz = 4 - r
			d:SetSize(sz, sz)
			d:SetVertexColor(1, 0.85, 0.45, 0.13)
			local x = 8 + c * 7 + (r % 2) * 3
			if mirror then
				d:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", x, 5 + r * 6)
			else
				d:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -x, 5 + r * 6)
			end
		end
	end
	b.box = box
	ClickArea(b, nil, box)
	-- brilhos: combate (dourado, respirando) e pouca vida / executar (pulsando)
	b.combat = Glow(box, { 1, 0.8, 0.2 })
	b.combat:SetAlpha(0)
	b.combatAG = Pulse(b.combat, 0.25, 0.9, 1.1)
	local lowWrap = CreateFrame("Frame", nil, box)
	lowWrap:SetAllPoints()
	b.lowG = Glow(lowWrap, unit == "player" and { 1, 0.08, 0.05 } or { 1, 0.5, 0.05 })
	b.lowAG = Pulse(lowWrap, 0.3, 1, unit == "player" and 0.45 or 0.35)
	-- retrato redondo: tinta, anel colorido, retrato
	local pf = CreateFrame("Frame", nil, a)
	pf:SetSize(PORT, PORT)
	pf:SetPoint(mirror and "RIGHT" or "LEFT", a, mirror and "RIGHT" or "LEFT", 0, 0)
	pf:SetFrameLevel(box:GetFrameLevel() + 8)
	local ps = pf:CreateTexture(nil, "BACKGROUND", nil, -2)
	ps:SetTexture(MEDIA .. "orb_mask")
	ps:SetVertexColor(0, 0, 0, 0.75)
	ps:SetSize(PORT, PORT)
	ps:SetPoint("CENTER", 4, -4)
	local ink = pf:CreateTexture(nil, "BACKGROUND", nil, 0)
	ink:SetTexture(MEDIA .. "orb_mask")
	ink:SetVertexColor(INK[1], INK[2], INK[3], 1)
	ink:SetAllPoints()
	local ring = pf:CreateTexture(nil, "BORDER")
	ring:SetTexture(MEDIA .. "orb_mask")
	ring:SetPoint("TOPLEFT", 3, -3)
	ring:SetPoint("BOTTOMRIGHT", -3, 3)
	local inner = pf:CreateTexture(nil, "BORDER", nil, 1)
	inner:SetTexture(MEDIA .. "orb_mask")
	inner:SetVertexColor(INK[1], INK[2], INK[3], 1)
	inner:SetPoint("TOPLEFT", 7, -7)
	inner:SetPoint("BOTTOMRIGHT", -7, 7)
	local port = pf:CreateTexture(nil, "ARTWORK")
	port:SetPoint("TOPLEFT", 8, -8)
	port:SetPoint("BOTTOMRIGHT", -8, 8)
	local mask = pf:CreateMaskTexture()
	mask:SetTexture(MEDIA .. "orb_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(port)
	if port.AddMaskTexture then pcall(port.AddMaskTexture, port, mask) end
	b.ring, b.port, b.pf = ring, port, pf
	-- nome: letra de gibi, branca com contorno, "colada" na borda de cima
	local top = CreateFrame("Frame", nil, a)
	top:SetAllPoints()
	top:SetFrameLevel(pf:GetFrameLevel() + 2)
	local nm = top:CreateFontString(nil, "OVERLAY")
	ComicFont(nm, F_TITLE, 13)
	nm:SetTextColor(1, 1, 1)
	nm:SetWordWrap(false)
	nm:SetWidth(PW - PORT - 70)
	if mirror then
		nm:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -14, -9)
		nm:SetJustifyH("RIGHT")
	else
		nm:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 14, -9)
		nm:SetJustifyH("LEFT")
	end
	b.name = nm
	-- etiqueta torta com o % da vida, saindo do canto
	local tag = Tag(top, mirror and 7 or -7)
	tag:SetPoint("CENTER", box, mirror and "TOPLEFT" or "TOPRIGHT", mirror and 18 or -18, -2)
	b.tag = tag
	-- vida e recurso
	local hp = ComicBar(box, BAR_W, 20)
	hp:SetPoint("TOPLEFT", box, "TOPLEFT", mirror and 10 or 14, -15)
	local val = hp.top:CreateFontString(nil, "OVERLAY")
	ComicFont(val, F_NUM, 12, "OUTLINE")
	val:SetTextColor(1, 1, 1)
	val:SetPoint(mirror and "RIGHT" or "LEFT", hp, mirror and "RIGHT" or "LEFT", mirror and -6 or 6, 0)
	local pw = ComicBar(box, BAR_W - 30, 10)
	pw:SetPoint(mirror and "TOPRIGHT" or "TOPLEFT", hp, mirror and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4)
	local pt = pw.top:CreateFontString(nil, "OVERLAY")
	ComicFont(pt, F_NUM, 9, "OUTLINE")
	pt:SetPoint(mirror and "LEFT" or "RIGHT", pw, mirror and "LEFT" or "RIGHT", mirror and 4 or -4, 0)
	b.hp, b.pw, b.val, b.powText = hp, pw, val, pt
	b.lowG:ClearAllPoints()
	b.lowG:SetAllPoints(box)
	return b
end

local GREEN_HP = { 0.2, 0.82, 0.24 }

local function BuildPulse()
	local S = { key = "pulse", pieces = {}, me = {}, tg = {} }
	local me = ComicFrame("EngenhocaUFPulseMe", "player", false)
	-- pontos de combo: losangos de tinta embaixo do recurso
	local cr = CreateFrame("Frame", nil, me.box)
	cr:SetSize(5 * 12, 10)
	cr:SetPoint("LEFT", me.pw, "RIGHT", 6, 0)
	local dots = {}
	for i = 1, 5 do
		local t = cr:CreateTexture(nil, "ARTWORK")
		t:SetTexture(FLAT)
		t:SetSize(7, 7)
		t:SetPoint("LEFT", (i - 1) * 11, 0)
		if t.SetRotation then pcall(t.SetRotation, t, math.rad(45)) end
		dots[i] = t
	end
	cr:Hide()
	S.me[#S.me + 1] = {
		hp = me.hp.bar, trail = me.hp.trail, hpVal = me.val, hpPct = me.tag.text,
		tintHp = function() me.hp.bar:SetStatusBarColor(GREEN_HP[1], GREEN_HP[2], GREEN_HP[3]) end,
		pow = me.pw.bar, powText = me.powText,
		tintPow = function(r, g, b) me.pw.bar:SetStatusBarColor(r, g, b) end,
		name = me.name, nameP = true, port = me.port, ring = me.ring, low = me.lowG, lowAG = me.lowAG,
		comboF = cr, combos = dots, pips = true,
	}
	S.pieces.me = me
	AGGRO.Build(S, me)
	S.castMe = BuildCast(me, "player", BAR_W + 10, 14, true)
	S.castMe:SetPoint("TOPRIGHT", me, "BOTTOMRIGHT", -2, -10)
	S.foot = 26
	local tg = ComicFrame("EngenhocaUFPulseTarget", "target", true)
	-- faixa de executar (20%): um traço de tinta na vida do alvo
	local mark = tg.hp.top:CreateTexture(nil, "OVERLAY", nil, 3)
	mark:SetTexture(FLAT)
	mark:SetVertexColor(INK[1], INK[2], INK[3], 1)
	mark:SetSize(3, 24)
	mark:SetPoint("CENTER", tg.hp, "LEFT", math.floor(BAR_W * EXECUTE), 0)
	-- ameaça: faixa embaixo do quadro
	local th = tg.box:CreateTexture(nil, "OVERLAY", nil, 4)
	th:SetTexture(FLAT)
	th:SetHeight(4)
	th:SetPoint("TOPLEFT", tg.box, "BOTTOMLEFT", 6, -1)
	th:SetPoint("TOPRIGHT", tg.box, "BOTTOMRIGHT", -6, -1)
	th:Hide()
	-- marcador de raide em cima do retrato
	local raid = tg.pf:CreateTexture(nil, "OVERLAY", nil, 5)
	raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
	raid:SetSize(20, 20)
	raid:SetPoint("CENTER", tg.pf, "TOP", 0, 0)
	raid:Hide()
	S.tg[#S.tg + 1] = {
		hp = tg.hp.bar, trail = tg.hp.trail, hpVal = tg.val, hpPct = tg.tag.text,
		tintHp = function(r, g, b) tg.hp.bar:SetStatusBarColor(r, g, b) end,
		pow = tg.pw.bar, powWrap = tg.pw, powText = tg.powText,
		tintPow = function(r, g, b) tg.pw.bar:SetStatusBarColor(r, g, b) end,
		name = tg.name, port = tg.port, ring = tg.ring, low = tg.lowG, lowAG = tg.lowAG, exec = true,
		threat = th, raid = raid, markLine = mark,
	}
	S.pieces.tg = tg
	S.castTg = BuildCast(tg, "target", BAR_W + 10, 14, true)
	S.castTg:SetPoint("TOPLEFT", tg, "BOTTOMLEFT", 2, -10)
	S.auras = { me = { piece = me, bx = PORT - 6, by = 12 }, tg = { piece = tg, bx = PORT - 6, by = 12 } }
	S.combat = { me.combat, me.combatAG }
	S.Restyle = function()
		local m = TextMode()
		me.tag:SetShown(m == "both" or m == "pct")
		tg.tag:SetShown(m == "both" or m == "pct")
	end
	S.hpColor = function() return GREEN_HP[1], GREEN_HP[2], GREEN_HP[3] end
	return S
end

local BUILD = { orbs = BuildOrbs, split = BuildSplit, pulse = BuildPulse }

-- o foco: o mesmo desenho do alvo (esfera, esfera dividida, gibi), menor (70% por
-- padrão, muda em "Mover peças"), com a barra de lançamento embaixo. Some sem foco
local FOCUS = {}
do
	local function Name(parent, anchor)
		local name = parent:CreateFontString(nil, "OVERLAY")
		name:SetFont(FONT, 12, "OUTLINE")
		name:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
		name:SetWidth(200)
		name:SetWordWrap(false)
		return name
	end
	function FOCUS.orbs(S)
		local k = K()
		local fo = UnitButton("EngenhocaUFOrbFocus", "focus", 124, 124)
		ClickArea(fo, 0.62)
		fo.halo = Halo(fo.art, 124, { 1, 0.5, 0.05 })
		fo.haloAG = Pulse(fo.halo, 0.3, 1, 0.35)
		local of = FullOrb(fo.art, 124, MEDIA .. "orb_ring", false, "focus")
		-- o recurso: esferinha grudada embaixo à esquerda, como a do alvo
		local fp = CreateFrame("Frame", nil, fo.art)
		fp:SetSize(62, 62)
		fp:SetPoint("CENTER", fo, "BOTTOMLEFT", 4, 12)
		fp:SetFrameLevel(of:GetFrameLevel() + 10)
		local op = FullOrb(fp, 62, MEDIA .. "orb_ring", false, "focus")
		op.valText:Hide()
		op.pctText:Hide()
		S.fo = { {
			hp = of.bar, trail = of.trailCh.bar, incMask = MEDIA .. "orb_mask", hpVal = of.valText, hpPct = of.pctText,
			tintHp = function(r, g, b) k.TintChamber(of.ch, r, g, b) end,
			pow = op.bar, powWrap = fp, tintPow = function(r, g, b) k.TintChamber(op.ch, r, g, b) end,
			name = Name(fo.art, fo), low = fo.halo.core, lowAG = fo.haloAG, exec = true, orb = of, orb2 = op,
		} }
		S.pieces.fo = fo
		fo.subOrb = fp
		S.auras.fo = { piece = fo, bx = 0, by = 22, cap = { buff = 8, debuff = 6 }, line = { buff = 6, debuff = 3 } }
		S.castFo = BuildCast(fo, "focus", 160, 14)
		S.castFo:SetPoint("TOP", fo, "BOTTOM", 0, -26) -- (abaixo da esferinha do recurso)
		local r = S.Restyle
		S.Restyle = function()
			r(); of.Restyle(); op.Restyle()
			op.valText:Hide(); op.pctText:Hide()
		end
	end
	function FOCUS.split(S)
		local k = K()
		local fo = UnitButton("EngenhocaUFSplitFocus", "focus", 136, 136)
		ClickArea(fo, 0.62)
		fo.halo = Halo(fo.art, 136, { 1, 0.5, 0.05 })
		fo.haloAG = Pulse(fo.halo, 0.3, 1, 0.35)
		local of = SplitOrb(fo.art, 136, "focus")
		S.fo = { {
			hp = of.hpCh.bar, trail = of.trailCh.bar, incMask = MEDIA .. "orb_mask_left", hpVal = of.hpVal, hpPct = of.hpPct,
			tintHp = function(r, g, b) k.TintChamber(of.hpCh, r, g, b) end,
			pow = of.powCh.bar, powVal = of.powVal, powPct = of.powPct,
			tintPow = function(r, g, b) k.TintChamber(of.powCh, r, g, b) end,
			name = Name(fo.art, fo), low = fo.halo.core, lowAG = fo.haloAG, exec = true, orb = of,
		} }
		of.comboF:Hide()
		S.pieces.fo = fo
		S.auras.fo = { piece = fo, bx = 0, by = 22, cap = { buff = 8, debuff = 6 }, line = { buff = 6, debuff = 3 } }
		S.castFo = BuildCast(fo, "focus", 170, 14)
		S.castFo:SetPoint("TOP", fo, "BOTTOM", 0, -8)
		local r = S.Restyle
		S.Restyle = function() r(); of.Restyle(); of.comboF:Hide() end
	end
	function FOCUS.pulse(S)
		local fo = ComicFrame("EngenhocaUFPulseFocus", "focus", true)
		S.fo = { {
			hp = fo.hp.bar, trail = fo.hp.trail, hpVal = fo.val, hpPct = fo.tag.text,
			tintHp = function(r, g, b) fo.hp.bar:SetStatusBarColor(r, g, b) end,
			pow = fo.pw.bar, powWrap = fo.pw, powText = fo.powText,
			tintPow = function(r, g, b) fo.pw.bar:SetStatusBarColor(r, g, b) end,
			name = fo.name, port = fo.port, ring = fo.ring, low = fo.lowG, lowAG = fo.lowAG, exec = true,
		} }
		S.pieces.fo = fo
		S.auras.fo = { piece = fo, bx = PORT - 6, by = 12, cap = { buff = 8, debuff = 6 }, line = { buff = 6, debuff = 3 } }
		S.castFo = BuildCast(fo, "focus", BAR_W + 10, 14, true)
		S.castFo:SetPoint("TOPLEFT", fo, "BOTTOMLEFT", 2, -10)
		local r = S.Restyle
		S.Restyle = function()
			r()
			local m = TextMode()
			fo.tag:SetShown(m == "both" or m == "pct")
		end
	end
end

-- o seu bicho (caçador, bruxo...): vida verde grudada embaixo à esquerda da sua peça
-- (espelho da esferinha do recurso), acima da sua barra de lançamento, com a carinha
-- dele ao lado. Esquerdo seleciona, direito abre o menu dele, o miolo aceita os seus
-- "Cliques e Macros" (Curar Bicho). Some sozinho sem bicho, até em combate
local PET = { GREEN = { 0.22, 0.78, 0.30 } }
do
	local function Btn(name, piece, w, h)
		local b = CreateFrame("Button", name, piece, "SecureUnitButtonTemplate")
		b:SetSize(w, h)
		b:SetAttribute("unit", "pet")
		b:SetAttribute("*type1", "target")
		b:SetAttribute("*type2", "togglemenu")
		b:RegisterForClicks("AnyUp")
		b.unit = "pet"
		b:SetScript("OnEnter", piece:GetScript("OnEnter"))
		b:SetScript("OnLeave", piece:GetScript("OnLeave"))
		b:SetFrameLevel(piece:GetFrameLevel() + 40)
		b:Hide()
		return b
	end
	local function Face(b, size, point, rel, relPoint, x, y)
		local f = CreateFrame("Frame", nil, b)
		f:SetSize(size, size)
		f:SetPoint(point, rel, relPoint, x, y)
		f:SetFrameLevel(b:GetFrameLevel() + 12)
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetTexture(MEDIA .. "orb_mask")
		bg:SetAllPoints()
		bg:SetVertexColor(0.05, 0.04, 0.05, 1)
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetPoint("TOPLEFT", 2, -2)
		t:SetPoint("BOTTOMRIGHT", -2, 2)
		return t
	end
	-- esferas: a esferinha verde (só a %, pequena)
	local function Orb(S, piece, name, size, x, y)
		local k = K()
		local b = Btn(name, piece, size, size)
		b:SetPoint("CENTER", piece, "BOTTOMLEFT", x, y)
		ClickArea(b, 0.62)
		local o = FullOrb(b, size, MEDIA .. "orb_ring", false, "pet")
		local function Text()
			o.valText:Hide()
			o.pctText:SetFont(FONT, 10, "OUTLINE")
			o.pctText:ClearAllPoints()
			o.pctText:SetPoint("CENTER", 0, 0)
			o.pctText:SetShown(TextMode() ~= "off")
		end
		Text()
		local port = Face(b, 22, "CENTER", b, "LEFT", 2, 8)
		S.pe = { {
			hp = o.bar, trail = o.trailCh.bar, incMask = MEDIA .. "orb_mask", hpText = o.pctText, hpMode = "pct",
			tintHp = function(r, g, bl) k.TintChamber(o.ch, r, g, bl) end,
			port = port,
		} }
		S.pet = b
		local r = S.Restyle
		S.Restyle = function() r(); o.Restyle(); Text() end
	end
	function PET.orbs(S) Orb(S, S.pieces.hp, "EngenhocaUFOrbPet", 50, 4, 10) end
	function PET.split(S) Orb(S, S.pieces.me, "EngenhocaUFSplitPet", 46, 8, 20) end
	-- gibi: barrinha verde com o nome, embaixo do quadro (abaixo da barra de lançamento)
	function PET.pulse(S)
		local me = S.pieces.me
		local b = Btn("EngenhocaUFPulsePet", me, 150, 18)
		b:SetPoint("TOPLEFT", me, "BOTTOMLEFT", PORT - 6, -30)
		ClickArea(b, 0, b)
		local bar = ComicBar(b, 150, 14)
		bar:SetPoint("LEFT", 0, 0)
		local name = bar.top:CreateFontString(nil, "OVERLAY")
		name:SetFont(FONT, 10, "OUTLINE")
		name:SetPoint("LEFT", 5, 0)
		name:SetWidth(100)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(false)
		local pct = bar.top:CreateFontString(nil, "OVERLAY")
		pct:SetFont(FONT, 10, "OUTLINE")
		pct:SetPoint("RIGHT", -4, 0)
		local port = Face(b, 22, "RIGHT", bar, "LEFT", -2, 0)
		S.pe = { {
			hp = bar.bar, trail = bar.trail, hpText = pct, hpMode = "pct",
			tintHp = function(r, g, bl) bar.bar:SetStatusBarColor(r, g, bl) end,
			name = name, port = port,
		} }
		S.pet = b
	end
end

------------------------------------------------------------------------
-- Atualizar
------------------------------------------------------------------------
local SIDE = { player = "me", target = "tg", focus = "fo", pet = "pe" }
local PCT = {
	player = function(c) return UnitHealthPercent("player", true, c) end,
	focus = function(c) return UnitHealthPercent("focus", true, c) end,
	target = function(c) return UnitHealthPercent("target", true, c) end,
	pet = function(c) return UnitHealthPercent("pet", true, c) end,
}
local PPCT = {
	player = function(c) return UnitPowerPercent("player", nil, true, c) end,
	target = function(c) return UnitPowerPercent("target", nil, true, c) end,
	focus = function(c) return UnitPowerPercent("focus", nil, true, c) end,
}

local function Cur()
	local s = Style()
	return s ~= "game" and styles[s] or nil
end

-- cor da vida do foco (como a do alvo: amigo verde, neutro amarelo, inimigo vermelho)
local function FocusColor()
	local okA, atk = pcall(UnitCanAttack, "player", "focus")
	if okA and not IsSecret(atk) and not atk then return 0.22, 0.78, 0.30 end
	local okR, react = pcall(UnitReaction, "focus", "player")
	if okR and not IsSecret(react) and react == 4 then return 0.92, 0.76, 0.18 end
	return 0.84, 0.16, 0.14
end

local function UpdateHealth(unit, instant)
	local S = Cur()
	local list = S and SIDE[unit] and S[SIDE[unit]]
	if not list then return end
	if unit ~= "player" and not (UnitExists and UnitExists(unit)) then return end
	local k = K()
	local okH, cur = pcall(UnitHealth, unit)
	local okM, max = pcall(UnitHealthMax, unit)
	local r, g, b
	if unit == "player" then r, g, b = S.hpColor()
	elseif unit == "pet" then r, g, b = PET.GREEN[1], PET.GREEN[2], PET.GREEN[3]
	elseif unit == "focus" and not S.tgColor then r, g, b = FocusColor()
	else r, g, b = (S.tgColor or k.TargetColor)() end
	local tm = TextMode()
	local pf = UnitHealthPercent and PCT[unit] or nil
	for _, w in ipairs(list) do
		if w.hp then
			if okH and okM then SetBar(w.hp, w.trail, cur, max, instant) end
			if w.tintHp then w.tintHp(r, g, b) end
			-- cura chegando: líquido verde-claro acima da vida (como nos quadros de grupo)
			if NS.Orbs and NS.Orbs.PaintIncoming then pcall(NS.Orbs.PaintIncoming, w.hp, unit, w.incMask) end
			if w.hpVal and w.hpPct then k.FormatDualText(w.hpVal, w.hpPct, tm, okH, cur, okM, max, pf)
			elseif w.hpText then k.FormatSingleText(w.hpText, (w.hpMode and tm ~= "off") and w.hpMode or tm, okH, cur, okM, max, pf) end
			if w.low then
				local at = tonumber(D().lowAt) or LOW_HP
				GateLow(w.low, unit, w.exec and EXECUTE or math.max(0.05, math.min(0.9, at)), okH, cur, okM, max)
			end
		end
	end
end

-- tem recurso de verdade? Mob (não controlado por jogador) com fúria / energia é enfeite
-- (fica sempre em 0): só mana conta. O número escondido pelo jogo: conta que tem.
local function HasPower(unit, ok2, max)
	if unit ~= "player" then
		local okC, ctl = pcall(UnitPlayerControlled, unit)
		if okC and not IsSecret(ctl) and ctl == false then
			local okT, pt = pcall(UnitPowerType, unit)
			if okT and Plain(pt) and pt ~= 0 then return false end
		end
	end
	return ok2 and (IsSecret(max) or (Plain(max) and max > 0)) and true or false
end

local function UpdatePower(unit)
	local S = Cur()
	local list = S and SIDE[unit] and S[SIDE[unit]]
	if not list then return end
	if unit ~= "player" and not (UnitExists and UnitExists(unit)) then return end
	local k = K()
	local ok1, cur = pcall(UnitPower, unit)
	local ok2, max = pcall(UnitPowerMax, unit)
	local r, g, b = k.PowerColor(unit)
	local tm = TextMode()
	local pf = UnitPowerPercent and PPCT[unit] or nil
	for _, w in ipairs(list) do
		if w.pow then
			local has = HasPower(unit, ok2, max)
			if w.powWrap then w.powWrap:SetShown(has) end
			if w.splitFull and k.SplitFull then k.SplitFull(w.splitFull, not has, w.splitFull.trailCh) end
			if ok1 and ok2 then SetBar(w.pow, nil, cur, max) end
			if w.tintPow then w.tintPow(r, g, b) end
			if w.powVal and w.powPct then k.FormatDualText(w.powVal, w.powPct, tm, ok1, cur, ok2, max, pf)
			elseif w.powText then
				-- (no Pulso, o texto do recurso é só o número, pequeno)
				k.FormatSingleText(w.powText, tm == "off" and "off" or "num", ok1, cur, ok2, max, pf)
			end
		end
	end
end

local function UpdateCombos()
	local S = Cur()
	if not S then return end
	local k = K()
	local cpType = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
	local okM, max = pcall(UnitPowerMax, "player", cpType)
	local has = okM and Plain(max) and max > 0 and (not (NS.Orbs and NS.Orbs.UsesCombos) or NS.Orbs.UsesCombos())
	local cur = 0
	if has then
		local okC, v = pcall(UnitPower, "player", cpType)
		cur = (okC and Plain(v)) and v or 0
	end
	for _, w in ipairs(S.me) do
		if w.comboF then
			if w.pips then
				w.comboF:SetShown(has and true or false)
				if has then
					for i, t in ipairs(w.combos) do
						t:SetShown(i <= math.min(5, max))
						if i <= cur then
							if i == math.min(5, max) then t:SetVertexColor(1, 0.36, 0.14, 1) else t:SetVertexColor(1, 0.84, 0.2, 1) end
						else
							t:SetVertexColor(0.2, 0.18, 0.16, 0.8)
						end
					end
				end
			else
				k.PaintCombos(w.comboF, w.combos, cur, has and max or 0)
			end
		end
	end
end

local function UpdateInfo(unit)
	local S = Cur()
	local list = S and SIDE[unit] and S[SIDE[unit]]
	if not list then return end
	local tint = K() and K().TintRing
	for _, w in ipairs(list) do
		if tint and unit ~= "player" then
			if w.orb then tint(w.orb) end
			if w.orb2 then tint(w.orb2) end
		end
		if w.name then
			if w.nameOpt then
				-- o seu nome e nível em cima da esfera (opcional), acima das bolinhas de combo
				local on = D().nameMe == true
				w.name:SetShown(on)
				if on then
					local y = 4
					local okC, _, cls = pcall(UnitClass, "player")
					if okC and (cls == "ROGUE" or cls == "DRUID") then y = y + w.nameOpt.lift end
					w.name:ClearAllPoints()
					w.name:SetPoint("BOTTOM", w.nameOpt.piece, "TOP", 0, y)
					PaintName(w.name, "player")
				end
			elseif w.nameP then
				-- Gibi: o seu nível e nome no quadro (opcional), como no alvo
				local on = D().namePulse ~= false
				w.name:SetShown(on)
				if on then PaintName(w.name, "player") end
			elseif unit == "player" then SafeText(w.name, (NS.FullName and NS.FullName("player")) or UnitName("player") or "") else PaintName(w.name, unit) end
		end
		if w.ring then
			if unit == "player" then
				w.ring:SetVertexColor(ClassRGB("player"))
			else
				-- anel: elite dourado, raro prateado; jogador na cor da classe; resto escuro
				local okC, cls = pcall(UnitClassification, unit)
				local okP, isP = pcall(UnitIsPlayer, unit)
				if okP and not IsSecret(isP) and isP == true then
					w.ring:SetVertexColor(ClassRGB(unit))
				elseif okC and not IsSecret(cls) and (cls == "elite" or cls == "worldboss" or cls == "rareelite") then
					w.ring:SetVertexColor(1, 0.8, 0.25)
				elseif okC and not IsSecret(cls) and cls == "rare" then
					w.ring:SetVertexColor(0.8, 0.82, 0.88)
				else
					w.ring:SetVertexColor(0.32, 0.27, 0.18)
				end
			end
		end
	end
end

local function UpdatePortrait(unit)
	local S = Cur()
	local list = S and SIDE[unit] and S[SIDE[unit]]
	if not (list and SetPortraitTexture) then return end
	for _, w in ipairs(list) do
		if w.port then pcall(SetPortraitTexture, w.port, unit) end
	end
end

local function UpdateThreat()
	local S = Cur()
	if not S then return end
	for _, w in ipairs(S.tg) do
		if w.threat then
			local ok, st = pcall(UnitThreatSituation, "player", "target")
			if ok and Plain(st) and st > 0 and GetThreatStatusColor then
				local r, g, b = GetThreatStatusColor(st)
				w.threat:SetVertexColor(r or 1, g or 0.2, b or 0.1, 1)
				w.threat:Show()
			else
				w.threat:Hide()
			end
		end
	end
end

-- você está com a ameaça de algum monstro (2 = puxando, 3 = segurando)? Sem o número
-- (escondido pelo jogo), vale o "está segurando o SEU alvo?" (sim/não secreto)
function AGGRO.Update(fight)
	local S = Cur()
	local f = S and S.aggro
	if not f then return end
	local mode = D().aggro or "flash"
	if mode == "off" then
		f.ag:Stop()
		f:SetAlpha(0)
		f.on = false
		return
	end
	f.glow:SetAlpha(mode == "keep" and 0.5 or 0)
	local ok, st = pcall(UnitThreatSituation, "player")
	if ok and Plain(st) then
		local on = st >= 2
		f:SetAlpha(on and 1 or 0)
		if on and not f.on then f.ag:Stop(); f.ag:Play() end
		if not on then f.ag:Stop() end
		f.on = on
		return
	end
	if ok and st ~= nil then
		local ok2, tanking = pcall(UnitDetailedThreatSituation, "player", "target")
		if ok2 and tanking ~= nil and f.SetAlphaFromBoolean and pcall(f.SetAlphaFromBoolean, f, tanking, 1, 0) then
			-- (sem saber a resposta, pisca ao começar a luta: só aparece se ele estiver em você)
			if fight then f.ag:Stop(); f.ag:Play() end
			return
		end
	end
	f.ag:Stop()
	f:SetAlpha(0)
	f.on = false
end

local function UpdateRaid()
	local S = Cur()
	if not S then return end
	for _, w in ipairs(S.tg) do
		if w.raid then
			local ok, idx = pcall(GetRaidTargetIndex, "target")
			if ok and Plain(idx) and idx > 0 and SetRaidTargetIconTexture then
				SetRaidTargetIconTexture(w.raid, idx)
				w.raid:Show()
			else
				w.raid:Hide()
			end
		end
	end
end

local function CastShown(S, unit)
	if not S then return nil end
	if unit == "player" then return S.castMe end
	if unit == "focus" then return S.castFo end
	if unit == "pet" then return nil end
	return S.castTg
end

local function UpdateTarget()
	local S = Cur()
	if not S then return end
	if not (UnitExists and UnitExists("target")) then
		local cb = S.castTg
		if cb then
			cb.casting = false
			cb:SetScript("OnUpdate", nil)
			cb:Hide()
		end
		return
	end
	UpdateHealth("target", true)
	UpdatePower("target")
	UpdateInfo("target")
	UpdatePortrait("target")
	UpdateThreat()
	UpdateRaid()
	local cb = CastShown(S, "target")
	if cb then CastStart(cb) end
	local ab = S.auraBox and S.auraBox.tg
	if ab then
		AuraOn(ab.buff, true)
		AuraOn(ab.debuff, true)
	end
	local tg = S.pieces.tg
	if tg and tg.popAG and AnimOn() then
		tg.popAG:Stop()
		tg.popAG:Play()
	end
end

local function UpdateFocus()
	local S = Cur()
	if not (S and S.fo) then return end
	if not (UnitExists and UnitExists("focus")) then
		local cb = S.castFo
		if cb then
			cb.casting = false
			cb:SetScript("OnUpdate", nil)
			cb:Hide()
		end
		return
	end
	UpdateHealth("focus", true)
	UpdatePower("focus")
	UpdateInfo("focus")
	UpdatePortrait("focus")
	local cb = S.castFo
	if cb then CastStart(cb) end
	-- (os efeitos mudam de dono: desliga, troca e liga de novo, como os do alvo)
	local ab = S.auraBox and S.auraBox.fo
	if ab then
		AuraOn(ab.buff, true)
		AuraOn(ab.debuff, true)
	end
	local fo = S.pieces.fo
	if fo and fo.popAG and AnimOn() then
		fo.popAG:Stop()
		fo.popAG:Play()
	end
end

-- o bicho veio, trocou ou mudou: vida, nome e carinha dele
function PET.Update()
	local S = Cur()
	if not (S and S.pe) or not (UnitExists and UnitExists("pet")) then return end
	UpdateHealth("pet", true)
	UpdateInfo("pet")
	UpdatePortrait("pet")
end

-- animações que ficam rodando: líquido (nas esferas), avisos (só pulsam se acesos)
local function Anims(S, on, inC)
	local anim = on and AnimOn()
	if inC == nil then inC = UnitAffectingCombat and UnitAffectingCombat("player") and true or false end
	for _, side in ipairs({ S.me, S.tg, S.fo or {} }) do
		for _, w in ipairs(side) do
			if w.lowAG then Play(w.lowAG, on and D().alert ~= false) end
		end
	end
	if S.combat then
		local cg = S.combat[1]
		cg:SetAlpha((anim and inC) and 1 or 0)
		Play(S.combat[2], anim and inC and true or false)
	end
	if not on then
		for _, cb in ipairs({ S.castMe, S.castTg, S.castFo or false }) do
			if cb then
				cb:SetScript("OnUpdate", nil)
				cb.casting = false
				cb:Hide()
			end
		end
	end
end

-- "No meio": a do alvo em cima da sua barra grande do meio da tela (a do jogo ou a da
-- Engenhoca), maior, para ver a tempo de interromper. Uma só, para todos os estilos
local midCast
local function PlaceMidCast()
	if not midCast then return end
	local a = NS.CastBarFrame and NS.CastBarFrame()
	midCast:ClearAllPoints()
	if a then
		midCast:SetPoint("BOTTOM", a, "TOP", 0, 14)
	else
		midCast:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
	end
end
local function MidCast()
	if not midCast then
		midCast = BuildCast(UIParent, "target", 230, 16)
		midCast:SetFrameStrata("MEDIUM")
	end
	PlaceMidCast()
	return midCast
end
-- qual barra de lançamento vale: embaixo do quadro, a meia volta (só nas esferas) ou
-- no meio da tela (a sua fica com a barra grande); as outras apagam
local function PickCast(S)
	if not S then return end
	if not S.barMe then S.barMe, S.barTg = S.castMe, S.castTg end
	local mode = CastMode(S)
	local me, tg
	if mode == "center" then
		me, tg = nil, MidCast()
	elseif mode == "ring" then
		me, tg = S.ringMe, S.ringTg
	else
		me, tg = S.barMe, S.barTg
	end
	for _, cb in ipairs({ S.barMe, S.barTg, S.ringMe or false, S.ringTg or false, midCast or false }) do
		if cb and cb ~= me and cb ~= tg then
			cb.casting = false
			cb:SetScript("OnUpdate", nil)
			if cb.fadeAG then cb.fadeAG:Stop() end
			cb:Hide()
		end
	end
	S.castMe, S.castTg = me, tg
end

local function RefreshAll()
	local S = Cur()
	if not S then return end
	PickCast(S)
	UpdateHealth("player", true)
	UpdatePower("player")
	UpdateCombos()
	UpdateInfo("player")
	UpdatePortrait("player")
	UpdateTarget()
	UpdateFocus()
	PET.Update()
	AGGRO.Update()
	local cb = CastShown(S, "player")
	if cb then CastStart(cb) end
end

-- Gibi: escreve os nomes de novo depois que a fonte teve tempo de chegar (ver ComicFont)
function UF.FixComic()
	local S = Cur()
	if not (S and S.key == "pulse") then return end
	UF.RefreshComicFonts()
	for _, unit in ipairs({ "player", "target", "focus" }) do
		if unit == "player" or (UnitExists and UnitExists(unit)) then
			for _, w in ipairs(S[SIDE[unit]] or {}) do
				if w.name then w.name:SetText("") end
			end
			UpdateInfo(unit)
		end
	end
end
function UF.FixComicSoon()
	if Style() ~= "pulse" or not (C_Timer and C_Timer.After) then return end
	for _, t in ipairs({ 0.5, 2, 6, 15 }) do C_Timer.After(t, UF.FixComic) end
end

------------------------------------------------------------------------
-- Lugar, mostrar / esconder, os quadros do jogo
------------------------------------------------------------------------
local DEFAULT_POS = {
	orbs = { hp = { -280, -190 }, tg = { 280, -190 }, fo = { 440, -30 } },
	split = { me = { -270, -190 }, tg = { 270, -190 }, fo = { 440, -30 } },
	pulse = { me = { -260, -210 }, tg = { 260, -210 }, fo = { 300, -120 } },
}
local function Pos(st, key)
	local t = NS.db and D().pos
	local p = type(t) == "table" and type(t[st]) == "table" and t[st][key]
	if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then return tonumber(p[1]), tonumber(p[2]) end
	local d = DEFAULT_POS[st] and DEFAULT_POS[st][key] or { 0, -200 }
	return d[1], d[2]
end

local function Scale() return math.max(0.6, math.min(1.6, (tonumber(NS.db and D().scale) or 100) / 100)) end

-- tamanho de cada peça ("Mover peças": painel de tamanho), em %
local function PSize(st, key, part)
	local t = NS.db and D().psize
	local v = type(t) == "table" and type(t[st]) == "table" and type(t[st][key]) == "table" and tonumber(t[st][key][part])
	return v and math.max(60, math.min(180, v)) or (key == "fo" and 70 or 100)
end
local function SetPSize(st, key, part, v)
	if type(D().psize) ~= "table" then D().psize = {} end
	local t = D().psize
	if type(t[st]) ~= "table" then t[st] = {} end
	if type(t[st][key]) ~= "table" then t[st][key] = {} end
	t[st][key][part] = (v ~= (key == "fo" and 70 or 100)) and v or nil
end

-- a peça está no lugar padrão (você não a moveu)?
local function AtDefault(st, key)
	local t = NS.db and D().pos
	return not (type(t) == "table" and type(t[st]) == "table" and type(t[st][key]) == "table")
end

local function Place(S)
	if not (S and root) or Locked() then return end
	local s = root:GetScale() or 1
	-- quadros de grupo em fileira (com 5 fica larga): as peças no lugar padrão sobem
	-- o bastante para não ficar em cima (as que você moveu ficam onde você deixou)
	local okR, rl, rr, rt = false, nil, nil, nil
	if NS.Grupo and NS.Grupo.RowRect then okR, rl, rr, rt = pcall(NS.Grupo.RowRect) end
	for key, b in pairs(S.pieces) do
		-- tamanho da peça (e da esferinha dela, que fica do tamanho dela mesmo)
		local c = PSize(S.key, key, "main") / 100
		b:SetScale(c)
		if b.subOrb then b.subOrb:SetScale(PSize(S.key, key, "sub") / 100 / c) end
		local x, y = Pos(S.key, key)
		if okR and rt and AtDefault(S.key, key) then
			local hw = (b:GetWidth() or 0) * s * c / 2
			local foot = ((b:GetHeight() or 0) / 2 + (S.foot or 0)) * s * c
			if x + hw > rl and x - hw < rr and y - foot < rt + 8 then y = rt + 8 + foot end
		end
		b:ClearAllPoints()
		b:SetPoint("CENTER", UIParent, "CENTER", x / (s * c), y / (s * c))
	end
end

-- os quadros do jogo saem de cena (vão para um pai escondido; os totens ficam)
local hiddenParent
local moved = {}
local KEEP = { "TotemFrame" } -- (o do bicho sai: a Engenhoca desenha a vida dele grudada na sua peça)
local function GameFrames(hide)
	if Locked() then return false end
	hiddenParent = hiddenParent or CreateFrame("Frame")
	hiddenParent:Hide()
	local pf, tf = rawget(_G, "PlayerFrame"), rawget(_G, "TargetFrame")
	if hide then
		if pf and not moved[pf] then
			for _, n in ipairs(KEEP) do
				local f = rawget(_G, n)
				if f and f.GetParent and not moved[f] then
					local p = f:GetParent()
					if p and p ~= UIParent and (p == pf or (p.GetParent and p:GetParent() == pf)) then
						moved[f] = p
						pcall(f.SetParent, f, UIParent)
					end
				end
			end
			moved[pf] = pf:GetParent() or UIParent
			pcall(pf.SetParent, pf, hiddenParent)
		end
		if tf and not moved[tf] then
			moved[tf] = tf:GetParent() or UIParent
			pcall(tf.SetParent, tf, hiddenParent)
		end
		local ff = rawget(_G, "FocusFrame")
		if ff and not moved[ff] then
			moved[ff] = ff:GetParent() or UIParent
			pcall(ff.SetParent, ff, hiddenParent)
		end
	else
		for f, p in pairs(moved) do
			pcall(f.SetParent, f, p)
			moved[f] = nil
		end
	end
	return true
end

-- seus buffs e debuffs do jogo (canto de cima): somem com "No quadro"
local function NativeAuras(hide)
	if Locked() then return end
	hiddenParent = hiddenParent or CreateFrame("Frame")
	hiddenParent:Hide()
	for _, n in ipairs({ "BuffFrame", "DebuffFrame" }) do
		local f = rawget(_G, n)
		if f then
			if hide and not moved[f] then
				moved[f] = f:GetParent() or UIParent
				pcall(f.SetParent, f, hiddenParent)
			elseif not hide and moved[f] then
				pcall(f.SetParent, f, moved[f])
				moved[f] = nil
			end
		end
	end
end
-- as barras de você / alvo do Modelo somem, a não ser em "Manter"
local function MuteHud(st)
	if NS.Orbs and NS.Orbs.MuteUnits then NS.Orbs.MuteUnits(st ~= "game" and HoleMode() ~= "keep") end
end

------------------------------------------------------------------------
-- Globo de XP: no lugar da sua esfera do Modelo Esfera Dividida (fora do "Manter").
-- Roxo; azul com o bônus de descanso, e uma faixa azul-escura até onde o descanso
-- vai. Some no nível máximo.
-- E o estilo "Do jogo": os seus efeitos perto do quadro do jogo.
------------------------------------------------------------------------
local XpGlobe, GameExtras
do
	local xpG
	local XP_PURPLE, XP_BLUE, XP_REST = { 0.58, 0.22, 0.86 }, { 0.16, 0.45, 1 }, { 0.07, 0.17, 0.46 }
	local function Num(n)
		return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
	end
	local function XpNums()
		local okX, xp = pcall(UnitXP, "player")
		local okM, mx = pcall(UnitXPMax, "player")
		if not (okX and okM and Plain(xp) and Plain(mx) and mx > 0) then return nil end
		local rest = 0
		if GetXPExhaustion then
			local ok, r = pcall(GetXPExhaustion)
			if ok and Plain(r) and r > 0 then rest = r end
		end
		return xp, mx, rest
	end
	local function Capped()
		return NS.Orbs and NS.Orbs.AtMaxLevel and NS.Orbs.AtMaxLevel() or false
	end
	-- no nível máximo: a reputação marcada para acompanhar (nil = mostra XP)
	local function Rep()
		if not Capped() then return nil end
		return NS.Orbs.WatchedRep and NS.Orbs.WatchedRep() or nil
	end
	local function Paint()
		if not (xpG and xpG:IsShown()) then return end
		local o = xpG.orb
		local rp = Rep()
		if rp then
			o.bar:SetMinMaxValues(0, rp.max)
			if not (T_EASE and pcall(o.bar.SetValue, o.bar, rp.cur, T_EASE)) then o.bar:SetValue(rp.cur) end
			K().TintChamber(o.ch, rp.r, rp.g, rp.b)
			xpG.rest.bar:Hide()
			o.valText:SetText(rp.label)
			o.pctText:SetText(math.floor(rp.cur / rp.max * 100) .. "%")
			return
		end
		local xp, mx, rest = XpNums()
		if not xp then return end
		o.bar:SetMinMaxValues(0, mx)
		if not (T_EASE and pcall(o.bar.SetValue, o.bar, xp, T_EASE)) then o.bar:SetValue(xp) end
		local c = rest > 0 and XP_BLUE or XP_PURPLE
		K().TintChamber(o.ch, c[1], c[2], c[3])
		-- a faixa azul-escura: até onde o bônus de descanso vai
		local rb = xpG.rest.bar
		rb:SetMinMaxValues(0, mx)
		local top = math.min(mx, xp + rest)
		if not (T_EASE and pcall(rb.SetValue, rb, top, T_EASE)) then rb:SetValue(top) end
		rb:SetShown(rest > 0)
		local okL, lv = pcall(UnitLevel, "player")
		o.valText:SetText(string.format(L.UF_XP_LV, (okL and Plain(lv)) and lv or 0))
		o.pctText:SetText(math.floor(xp / mx * 100) .. "%")
	end
	local function Tip(self)
		local rp = Rep()
		if rp then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(rp.name, rp.r + (1 - rp.r) * 0.35, rp.g + (1 - rp.g) * 0.35, rp.b + (1 - rp.b) * 0.35)
			GameTooltip:AddLine(string.format("%s  ·  %s / %s  (%d%%)", rp.label, Num(rp.cur), Num(rp.max),
				math.floor(rp.cur / rp.max * 100)), 1, 1, 1)
			if rp.cur < rp.max then GameTooltip:AddLine(string.format(L.UF_REP_NEED, Num(rp.max - rp.cur)), 0.85, 0.85, 0.85) end
			GameTooltip:AddLine(L.UF_REP_HOW, 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
			return
		end
		local xp, mx, rest = XpNums()
		if not xp then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.UF_XP_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(string.format("%s / %s  (%d%%)", Num(xp), Num(mx), math.floor(xp / mx * 100)), 1, 1, 1)
		GameTooltip:AddLine(string.format(L.UF_XP_NEED, Num(mx - xp)), 0.85, 0.85, 0.85)
		if rest > 0 then
			GameTooltip:AddLine(string.format(L.UF_XP_REST, Num(rest), math.floor(rest / mx * 100)), 0.45, 0.68, 1, true)
		else
			GameTooltip:AddLine(L.UF_XP_NOREST, 0.75, 0.55, 0.95, true)
		end
		GameTooltip:Show()
	end
	local function Build()
		if xpG then return end
		xpG = CreateFrame("Frame", "EngenhocaXPGlobe", UIParent)
		xpG:SetFrameStrata("LOW")
		xpG:Hide()
		local o = CreateFrame("Frame", nil, xpG)
		o:SetPoint("CENTER")
		K().BuildFullOrb(o, { combo = false })
		xpG.orb = o
		-- câmara de trás (azul-escura) com o XP + descanso; a de XP fica na frente
		local rc = K().BuildLiquidChamber(o, MEDIA .. "orb_mask")
		local lv = o.ch.bar:GetFrameLevel()
		rc.bar:SetFrameLevel(lv)
		o.ch.bar:SetFrameLevel(lv + 1)
		K().TintChamber(rc, XP_REST[1], XP_REST[2], XP_REST[3])
		rc.bar:Hide()
		xpG.rest = rc
		xpG:EnableMouse(true)
		xpG:SetScript("OnEnter", Tip)
		xpG:SetScript("OnLeave", function() GameTooltip:Hide() end)
		xpG:SetScript("OnEvent", function(_, ev)
			if ev == "PLAYER_LEVEL_UP" then XpGlobe() else Paint() end
		end)
	end
	XpGlobe = function()
		-- no nível máximo sem reputação marcada: sem globo, a esfera do Modelo fica
		if NS.Orbs and NS.Orbs.SplitCenterKeep then pcall(NS.Orbs.SplitCenterKeep, Capped() and not Rep()) end
		local hole
		-- só a Esfera dividida dá o lugar (MeHole); com "Manter" a esfera dela não some
		if NS.db and Style() ~= "game" and HoleMode() ~= "keep" and NS.Orbs and NS.Orbs.MeHole and K() then
			local ok, h = pcall(NS.Orbs.MeHole)
			if ok then hole = h end
		end
		if hole and Capped() and not Rep() then hole = nil end
		if NS.Orbs and NS.Orbs.HideSplitXP then pcall(NS.Orbs.HideSplitXP, hole ~= nil) end
		if not hole then
			if xpG then
				xpG:Hide()
				xpG:UnregisterAllEvents()
			end
			return
		end
		Build()
		local ratio = (hole:GetEffectiveScale() or 1) / math.max(0.01, xpG:GetEffectiveScale() or 1)
		local w, h = hole:GetWidth(), hole:GetHeight()
		if type(w) ~= "number" or w <= 0 then w = 100 end
		if type(h) ~= "number" or h <= 0 then h = 100 end
		-- o anel do globo é recortado (ocupa o quadro todo); o da esfera dividida tem
		-- margem: 0.852 deixa os dois do mesmo tamanho na tela
		local sz = math.floor(math.max(44, math.min(w, h) * ratio * 0.852) + 0.5)
		xpG:SetSize(sz, sz)
		xpG:ClearAllPoints()
		xpG:SetPoint("CENTER", hole, "CENTER", 0, 0)
		xpG:SetFrameLevel((hole:GetFrameLevel() or 0) + 5)
		K().StyleFullOrb(xpG.orb, sz, MEDIA .. "orb_ring", 0.70, AnimOn(), "both")
		K().SizeChamber(xpG.rest, xpG.orb.inner or sz, false)
		for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_UPDATE_RESTING" }) do
			pcall(xpG.RegisterEvent, xpG, e)
		end
		xpG:Show()
		Paint()
	end
	-- reputação marcada / desmarcada, subiu de nível: decide de novo (globo ou esfera);
	-- junta os avisos seguidos num só
	do
		local w = CreateFrame("Frame")
		local queued = false
		for _, e in ipairs({ "UPDATE_FACTION", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }) do pcall(w.RegisterEvent, w, e) end
		w:SetScript("OnEvent", function()
			if queued or not NS.db then return end
			if not (C_Timer and C_Timer.After) then XpGlobe() return end
			queued = true
			C_Timer.After(0.3, function()
				queued = false
				if not Locked() then XpGlobe() end
			end)
		end)
	end

	-- "Do jogo": buffs em cima do quadro do jogo (embaixo se não couber), debuffs à
	-- esquerda (ou embaixo, colado na borda da tela)
	local GS, hookedEdit
	local function PF()
		local pf = rawget(_G, "PlayerFrame")
		if pf and not moved[pf] and pf.IsVisible and pf:IsVisible() and pf:GetTop() and pf:GetLeft() then return pf end
	end
	local function Layout(pf)
		local A = GS.auraBox and GS.auraBox.me
		if not A then return false end
		local k = (pf:GetEffectiveScale() or 1) / math.max(0.01, UIParent:GetEffectiveScale() or 1)
		local up = (UIParent:GetHeight() - pf:GetTop() * k) > 60
		local roomL = pf:GetLeft() * k > 150
		if up then
			Flow(A.buff, "BOTTOMLEFT", pf, "TOPLEFT", 0, 4, "Right", "Up", AU.buff.line)
		else
			Flow(A.buff, "TOPLEFT", pf, "BOTTOMLEFT", 0, -4, "Right", "Down", AU.buff.line)
		end
		if roomL then
			Flow(A.debuff, "TOPRIGHT", pf, "TOPLEFT", -6, 0, "Left", "Down", AU.debuff.line)
		else
			Flow(A.debuff, "TOPLEFT", pf, "BOTTOMLEFT", 0, up and -4 or -56, "Right", "Down", AU.debuff.line)
		end
		AuraOn(A.buff, true)
		AuraOn(A.debuff, true)
		ENCH.Place(A.ench, A.buff, true)
		return true
	end
	GameExtras = function()
		if Locked() or not NS.db then return end
		if not hookedEdit and EventRegistry and EventRegistry.RegisterCallback then
			hookedEdit = true
			pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function()
				if Style() == "game" then GameExtras() end
			end, UF)
		end
		if Style() ~= "game" then
			if GS then AurasOff(GS) end
			return
		end
		local pf = MyAuras() and PF() or nil
		local on = false
		if pf then
			if not GS then
				local holder = CreateFrame("Frame", nil, UIParent)
				holder:SetFrameStrata("MEDIUM")
				holder:SetSize(1, 1)
				holder:SetPoint("CENTER")
				GS = { auras = { me = { piece = pf, parent = holder } } }
			end
			BuildAuras(GS)
			on = Layout(pf)
		elseif GS then
			AurasOff(GS)
		end
		NativeAuras(on and true or false)
	end
end

local driver, pending
local UNIT_EVENTS = {
	"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
	"UNIT_LEVEL", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_PORTRAIT_UPDATE", "UNIT_CLASSIFICATION_CHANGED",
	"UNIT_THREAT_SITUATION_UPDATE",
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
	"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
local CAST_GO = {
	UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_DELAYED = true,
	UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_INTERRUPTIBLE = true, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}
local CAST_END = {
	UNIT_SPELLCAST_STOP = "ok", UNIT_SPELLCAST_CHANNEL_STOP = "ok",
	UNIT_SPELLCAST_FAILED = "fail", UNIT_SPELLCAST_INTERRUPTED = "fail",
}

local function OnEvent(_, ev, unit, arg2)
	if ev == "UNIT_HEALTH" or ev == "UNIT_MAXHEALTH" or ev == "UNIT_HEAL_PREDICTION" then
		UpdateHealth(unit, ev == "UNIT_MAXHEALTH")
	elseif ev == "UNIT_POWER_FREQUENT" then
		if unit == "player" and not IsSecret(arg2) and arg2 == "COMBO_POINTS" then UpdateCombos() else UpdatePower(unit) end
	elseif ev == "UNIT_MAXPOWER" or ev == "UNIT_DISPLAYPOWER" then
		UpdatePower(unit)
		if unit == "player" then UpdateCombos() end
	elseif CAST_GO[ev] then
		local cb = CastShown(Cur(), unit)
		if cb then CastStart(cb) end
	elseif CAST_END[ev] then
		local cb = CastShown(Cur(), unit)
		if cb and cb.casting then
			-- ainda lançando? (foi só uma tentativa que falhou no meio)
			local ok1, n1 = pcall(UnitCastingInfo, unit)
			local ok2, n2 = pcall(UnitChannelInfo, unit)
			if (ok1 and Has(n1)) or (ok2 and Has(n2)) then CastStart(cb) else CastEnd(cb, CAST_END[ev]) end
		end
	elseif ev == "PLAYER_DEAD" or ev == "PLAYER_ALIVE" or ev == "PLAYER_UNGHOST" then
		UpdateHealth("player", true)
	elseif ev == "PLAYER_TARGET_CHANGED" then
		UpdateTarget()
	elseif ev == "PLAYER_FOCUS_CHANGED" then
		UpdateFocus()
	elseif ev == "PLAYER_REGEN_DISABLED" or ev == "PLAYER_REGEN_ENABLED" then
		AGGRO.Update(ev == "PLAYER_REGEN_DISABLED")
		local S = Cur()
		if S then Anims(S, true, ev == "PLAYER_REGEN_DISABLED") end
	elseif ev == "RAID_TARGET_UPDATE" then
		UpdateRaid()
	elseif ev == "UNIT_PORTRAIT_UPDATE" then
		UpdatePortrait(unit)
	elseif ev == "UNIT_THREAT_SITUATION_UPDATE" then
		if unit == "player" then AGGRO.Update() end
		UpdateThreat()
	elseif ev == "UNIT_PET" then
		if unit == "player" then PET.Update() end
	elseif ev == "PLAYER_ENTERING_WORLD" then
		RefreshAll()
		UF.FixComicSoon()
	else
		UpdateInfo(unit)
	end
end

local focusDriver
local function Events(on)
	if not driver then
		if not on then return end
		driver = CreateFrame("Frame")
		driver:SetScript("OnEvent", OnEvent)
		-- (o jogo aceita só 2 unidades por quadro: o foco escuta num outro)
		focusDriver = CreateFrame("Frame")
		focusDriver:SetScript("OnEvent", OnEvent)
	end
	driver:UnregisterAllEvents()
	focusDriver:UnregisterAllEvents()
	if not on then return end
	local plain = false
	for _, e in ipairs(UNIT_EVENTS) do
		if not pcall(driver.RegisterUnitEvent, driver, e, "player", "target") then
			plain = true
			pcall(driver.RegisterEvent, driver, e)
		end
		if not plain then pcall(focusDriver.RegisterUnitEvent, focusDriver, e, "focus", "pet") end
	end
	for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "RAID_TARGET_UPDATE", "PLAYER_ENTERING_WORLD",
		"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "UNIT_PET" }) do
		driver:RegisterEvent(e)
	end
end

local function ShowStyle(S, on)
	if not on then AurasOff(S) end
	-- (o do bicho: o jogo mostra / esconde sozinho, até em combate)
	if S.pet then
		if on and RegisterUnitWatch then RegisterUnitWatch(S.pet)
		else
			if UnregisterUnitWatch then UnregisterUnitWatch(S.pet) end
			S.pet:Hide()
		end
	end
	for key, b in pairs(S.pieces) do
		if b.unit ~= "player" then
			if on then
				if RegisterUnitWatch then RegisterUnitWatch(b) else b:Show() end
			else
				if UnregisterUnitWatch then UnregisterUnitWatch(b) end
				b:Hide()
			end
		else
			b:SetShown(on)
		end
	end
	Anims(S, on)
end

local applied = "game"
function UF.Apply()
	if not NS.db then return end
	if Locked() then
		pending = true
		return
	end
	pending = false
	local st = Style()
	if st ~= "game" and not root then
		root = CreateFrame("Frame", "EngenhocaUF", UIParent)
		root:SetAllPoints(UIParent)
		root:SetFrameStrata("LOW")
	end
	for key, S in pairs(styles) do
		if key ~= st then ShowStyle(S, false) end
	end
	if st == "game" then
		if root then root:Hide() end
		Events(false)
		GameFrames(false)
		GameExtras()
	else
		local S = styles[st]
		if not S then
			S = BUILD[st]()
			if FOCUS[st] then FOCUS[st](S) end
			if PET[st] then PET[st](S) end
			styles[st] = S
		end
		root:SetScale(Scale())
		S.Restyle()
		root:Show()
		Place(S)
		ShowStyle(S, true)
		GameFrames(true)
		NativeAuras(MyAuras())
		BuildAuras(S)
		Events(true)
		RefreshAll()
		UF.FixComicSoon()
	end
	applied = st
	-- com um Modelo de interface ligado ele continua; só as peças de você / alvo dele somem
	MuteHud(st)
	if st ~= "game" then
		AuraLayout(styles[st])
		GameExtras() -- (desliga os efeitos do "Do jogo")
	end
	XpGlobe()
	-- a sua barra de lançamento: a do quadro fica no lugar da outra (e volta quando sai)
	if NS.ApplyCastbar then pcall(NS.ApplyCastbar) end
	PlaceMidCast()
end

-- muda só o visual (texto, animação, avisos) sem refazer nada
function UF.Restyle()
	local S = Cur()
	if not S then
		GameExtras()
		return
	end
	if not Locked() and root then
		root:SetScale(Scale())
		Place(S)
		NativeAuras(MyAuras())
		MuteHud(applied)
	end
	S.Restyle()
	Anims(S, true)
	RefreshAll()
	AuraLayout(S)
	XpGlobe()
end

-- os quadros de grupo mudaram (entrou gente, "Mostrar de mentira"): reajusta
function UF.Reflow()
	if not Locked() then Place(Cur()) end
end

function UF.ResetPos()
	if NS.db then D().pos = {} end
	if not Locked() then Place(Cur()) end
end

-- "Mover peças na tela": cada peça do estilo ligado
do
	local M = NS.Movers
	if M and M.Register then
		for _, e in ipairs({
			{ "orbs", "hp", "UF_MV_ME", 41 }, { "orbs", "tg", "UF_MV_TG", 43 },
			{ "split", "me", "UF_MV_ME", 41 }, { "split", "tg", "UF_MV_TG", 43 },
			{ "pulse", "me", "UF_MV_ME", 41 }, { "pulse", "tg", "UF_MV_TG", 43 },
			{ "orbs", "fo", "UF_MV_FO", 44 }, { "split", "fo", "UF_MV_FO", 44 }, { "pulse", "fo", "UF_MV_FO", 44 },
		}) do
			local st, key = e[1], e[2]
			M.Register({
				key = "uf_" .. st .. "_" .. key, name = L[e[3]], order = e[4],
				active = function() return Style() == st end,
				size = function()
					local S = styles[st]
					local b = S and S.pieces[key]
					if not b then return 120, 120 end
					local s = (root and root:GetScale() or 1) * (b:GetScale() or 1)
					return (b:GetWidth() or 120) * s, (b:GetHeight() or 120) * s
				end,
				sizes = function()
					local S = styles[st]
					local b = S and S.pieces[key]
					if not b then return nil end
					local function Part(name, part)
						return {
							name = name,
							get = function() return PSize(st, key, part) end,
							set = function(v)
								SetPSize(st, key, part, v)
								Place(styles[st])
								AuraLayout(styles[st])
							end,
						}
					end
					if b.subOrb then
						return { Part(key ~= "hp" and L.UF_SZ_ORB or L.UF_SZ_HP, "main"), Part(L.UF_SZ_MP, "sub") }
					end
					return { Part(L.UF_SZ_ALL, "main") }
				end,
				get = function() return Pos(st, key) end,
				set = function(x, y)
					local t = D().pos
					if type(t[st]) ~= "table" then t[st] = {} end
					t[st][key] = { math.floor(x + 0.5), math.floor(y + 0.5) }
					Place(styles[st])
				end,
				reset = function()
					local t = D().pos
					if type(t[st]) == "table" then t[st][key] = nil end
					local z = D().psize
					if type(z) == "table" and type(z[st]) == "table" then z[st][key] = nil end
					Place(styles[st])
					AuraLayout(styles[st])
				end,
			})
		end
	end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_REGEN_ENABLED")
boot:SetScript("OnEvent", function(_, ev)
	if ev == "PLAYER_LOGIN" then
		if type(D().pos) ~= "table" then D().pos = {} end
		NS.db.pbar = nil -- (a antiga "Sua barra" saiu: a barra do jogo embaixo de você está aqui no cartão)
		UF.Apply()
		-- um Modelo de interface ligado / desligado: ele manda
		if NS.Orbs and NS.Orbs.Layout and hooksecurefunc then
			hooksecurefunc(NS.Orbs, "Layout", function()
				if Style() ~= applied then
					UF.Apply()
				else
					-- (o Modelo pode ter montado peças novas, ou mudado de lugar)
					MuteHud(applied)
					Place(Cur())
					AuraLayout(Cur())
					XpGlobe()
				end
			end)
		end
	elseif pending then
		UF.Apply()
	end
end)

------------------------------------------------------------------------
-- Opções: cartão "Estilo dos quadros" no topo de "Seus quadros"
------------------------------------------------------------------------
local TILE_W, TILE_H = 132, 92

-- desenho pequeno de cada estilo (no próprio botão)
local function Disc(p, size, x, y, col, file)
	local t = p:CreateTexture(nil, "ARTWORK")
	t:SetTexture(file or (MEDIA .. "orb_mask"))
	t:SetSize(size, size)
	t:SetPoint("CENTER", p, "CENTER", x, y)
	if col then t:SetVertexColor(col[1], col[2], col[3], col[4] or 1) end
	return t
end
local function Bezel(p, size, x, y, file)
	local t = p:CreateTexture(nil, "OVERLAY")
	t:SetTexture(file)
	t:SetSize(size, size)
	t:SetPoint("CENTER", p, "CENTER", x, y)
	return t
end
local function Rect(p, w, h, x, y, col)
	local t = p:CreateTexture(nil, "ARTWORK")
	t:SetTexture(FLAT)
	t:SetSize(w, h)
	t:SetPoint("CENTER", p, "CENTER", x, y)
	t:SetVertexColor(col[1], col[2], col[3], col[4] or 1)
	return t
end
local function DrawTile(p, st)
	local RED, BLUE, GOLD, GREEN = { 0.8, 0.1, 0.1 }, { 0.15, 0.4, 0.95 }, { 0.75, 0.6, 0.3 }, { 0.2, 0.78, 0.24 }
	if st == "game" then
		for _, s in ipairs({ -1, 1 }) do
			Rect(p, 50, 18, s * 30, 6, { 0.12, 0.1, 0.08 })
			Rect(p, 34, 5, s * 30 + s * -5, 9, GREEN)
			Rect(p, 34, 3, s * 30 + s * -5, 3, BLUE)
			Disc(p, 16, s * 52, 6, GOLD)
		end
	elseif st == "orbs" then
		Disc(p, 30, -38, 4, RED); Bezel(p, 42, -38, 4, MEDIA .. "orb_ring")
		Disc(p, 25, -14, -4, BLUE); Bezel(p, 36, -14, -4, MEDIA .. "orb_ring")
		Disc(p, 25, 36, 4, RED); Bezel(p, 36, 36, 4, MEDIA .. "orb_ring")
	elseif st == "split" then
		Disc(p, 34, -30, 4, RED, MEDIA .. "orb_mask_left"); Disc(p, 34, -30, 4, BLUE, MEDIA .. "orb_mask_right")
		Bezel(p, 48, -30, 4, MEDIA .. "orb_split")
		Disc(p, 28, 32, 4, RED, MEDIA .. "orb_mask_left"); Disc(p, 28, 32, 4, BLUE, MEDIA .. "orb_mask_right")
		Bezel(p, 40, 32, 4, MEDIA .. "orb_split")
	else
		-- gibi: painel escuro com contorno grosso e sombra, barra verde, etiqueta amarela
		for _, s in ipairs({ -1, 1 }) do
			local cx = s * 28
			Rect(p, 46, 22, cx + 3, 1, { 0, 0, 0, 0.7 })
			Rect(p, 46, 22, cx, 4, { 0.06, 0.05, 0.04 })
			Rect(p, 44, 20, cx, 4, { 0.62, 0.5, 0.24 })
			Rect(p, 42, 18, cx, 4, { 0.12, 0.105, 0.09 })
			Rect(p, 34, 6, cx, 6, { 0.06, 0.05, 0.04 })
			Rect(p, 32, 4, cx, 6, s < 0 and GREEN or RED)
			Rect(p, 24, 3, cx, 0, BLUE)
			Disc(p, 22, s * 52, 4, { 0.06, 0.05, 0.04 })
			Disc(p, 17, s * 52, 4, s < 0 and { 0.0, 0.44, 0.87 } or GOLD)
			local tg = Rect(p, 14, 8, cx + s * -18, 16, { 1, 0.84, 0.12 })
			if tg.SetRotation then pcall(tg.SetRotation, tg, math.rad(s < 0 and -8 or 8)) end
		end
	end
end

-- cartão "Estilo dos quadros": os 4 estilos; com um da Engenhoca escolhido, os ajustes
-- aparecem embaixo (com "Do jogo" o cartão fica curto: nada apagado sem uso)
function UF.BuildCard(body)
	local card = NS.CardAt(body, L.UF_SEC, 0, 200)
	local tiles = {}
	for i, st in ipairs(STYLES) do
		local b = CreateFrame("Button", nil, card)
		b:SetSize(TILE_W, TILE_H)
		b:SetPoint("TOPLEFT", 14 + (i - 1) * (TILE_W + 10), -38)
		UI.Box(b, C.line, { 0.035, 0.03, 0.025, 1 })
		local art = CreateFrame("Frame", nil, b)
		art:SetPoint("TOPLEFT", 1, -1)
		art:SetPoint("BOTTOMRIGHT", -1, 22)
		DrawTile(art, st)
		b.label = UI.Label(b, L["UF_ST_" .. st:upper()], "GameFontHighlightSmall", C.text)
		b.label:SetPoint("BOTTOM", 0, 6)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetTexture(FLAT)
		hl:SetVertexColor(1, 1, 1, 0.06)
		hl:SetAllPoints(b.fill)
		b:SetScript("OnClick", function()
			D().style = st
			if Locked() then NS.Print(L.UF_LATER) end
			UF.Apply()
			NS.Refresh()
		end)
		b.st = st
		tiles[i] = b
	end
	local desc = UI.Label(card, "", "GameFontHighlightSmall", C.muted)
	desc:SetPoint("TOPLEFT", 16, -38 - TILE_H - 10)
	desc:SetPoint("RIGHT", card, "RIGHT", -16, 0)
	desc:SetSpacing(2)
	-- ajustes: uma área que só aparece com um estilo da Engenhoca
	local ctl = CreateFrame("Frame", nil, card)
	ctl:SetPoint("LEFT", card, "LEFT", 0, 0)
	ctl:SetPoint("RIGHT", card, "RIGHT", 0, 0)
	ctl:SetHeight(118)
	local sep = ctl:CreateTexture(nil, "ARTWORK")
	sep:SetColorTexture(1, 1, 1, 0.06)
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", 14, 0)
	sep:SetPoint("TOPRIGHT", -14, 0)
	-- linha 1: Tamanho | Números
	local size = UI.Slider(ctl, L.UF_SIZE, 60, 160, 5,
		function() return tonumber(D().scale) or 100 end,
		function(v)
			D().scale = v
			UF.Restyle()
		end,
		function(v) return v .. "%" end)
	size:SetPoint("TOPLEFT", 14, -10)
	size:SetWidth(230)
	local tl = UI.Label(ctl, L.UF_TEXT, "GameFontHighlight", C.text)
	tl:SetPoint("TOPLEFT", 280, -24)
	-- no "Do jogo" os números são o "Texto de status" do próprio jogo (uma opção só)
	local CV = { both = "BOTH", pct = "PERCENT", num = "NUMERIC", off = "NONE" }
	local function IsGame()
		local w = D().style
		return w ~= "orbs" and w ~= "split" and w ~= "pulse"
	end
	local function GameText()
		local ok, v = pcall(GetCVar, "statusTextDisplay")
		if ok then for k, x in pairs(CV) do if v == x then return k end end end
		return "off"
	end
	local chips = {}
	local prev = tl
	for _, o in ipairs({ { "both", L.UF_TX_BOTH }, { "pct", "%" }, { "num", L.UF_TX_NUM }, { "off", L.UF_TX_OFF } }) do
		local key = o[1]
		local b = UI.Button(ctl, 10, 20, o[2], "flat")
		b.text:SetFontObject("GameFontHighlightSmall")
		b:SetWidth(math.max(34, math.floor((b.text:GetStringWidth() or 30) + 18)))
		b:SetPoint("LEFT", prev, "RIGHT", prev == tl and 8 or 4, 0)
		b:SetScript("OnClick", function()
			if IsGame() then
				pcall(SetCVar, "statusText", key == "off" and "0" or "1")
				pcall(SetCVar, "statusTextDisplay", CV[key])
			else
				D().text = key
				UF.Restyle()
			end
			NS.Refresh()
		end)
		b.key = key
		chips[#chips + 1] = b
		prev = b
	end
	-- linha 2: as caixas lado a lado (a explicação fica na dica ao passar o mouse)
	local checks = {}
	local x = 14
	for _, o in ipairs({ { "anim", L.UF_ANIM, L.UF_ANIM_D } }) do
		local key = o[1]
		local ck = UI.Check(ctl, o[2], function() return D()[key] ~= false end, function(v)
			D()[key] = v and true or false
			UF.Restyle()
			NS.Refresh()
		end)
		local w = math.floor((ck.label:GetStringWidth() or 120) + 34)
		ck:SetWidth(w)
		ck:SetPoint("TOPLEFT", x, -58)
		checks[#checks + 1] = ck
		ck:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(o[2], 1, 0.82, 0.2)
			GameTooltip:AddLine(o[3], 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		ck:HookScript("OnLeave", function() GameTooltip:Hide() end)
		x = x + w + 22
	end
	-- linhas 3 e 4: escolhas em botões ("Seus efeitos"; "Barras do Modelo" só com um Modelo ligado)
	local rows = {}
	local function ChipRow(label, key, opts, tip)
		local r = CreateFrame("Frame", nil, ctl)
		r:SetSize(10, 22)
		r.label = UI.Label(r, label, "GameFontHighlight", C.text)
		r.label:SetPoint("LEFT", 0, 0)
		r.label:SetWidth(148)
		r.label:SetJustifyH("LEFT")
		r.label:SetWordWrap(false)
		r.chips = {}
		local prevB
		for _, o in ipairs(opts) do
			local val = o[1]
			local b = UI.Button(r, 10, 20, o[2], "flat")
			b.text:SetFontObject("GameFontHighlightSmall")
			b:SetWidth(math.max(60, math.floor((b.text:GetStringWidth() or 50) + 20)))
			if prevB then b:SetPoint("LEFT", prevB, "RIGHT", 4, 0) else b:SetPoint("LEFT", r, "LEFT", 154, 0) end
			b:SetScript("OnClick", function()
				if key == "lowAt" then
					-- "Não avisar" desliga o aviso (e guarda o último %)
					D().alert = val ~= "off"
					if val ~= "off" then D().lowAt = val end
				else
					D()[key] = val
				end
				if key == "aggro" then
					-- (mostra como fica: pisca uma vez agora)
					local S = Cur()
					if S and S.aggro and val ~= "off" then
						S.aggro.on = nil
						S.aggro:SetAlpha(1)
						S.aggro.glow:SetAlpha(val == "keep" and 0.5 or 0)
						S.aggro.ag:Stop(); S.aggro.ag:Play()
						if C_Timer and C_Timer.After then C_Timer.After(1.4, function() AGGRO.Update() end) end
					end
				end
				if key == "castStyle" then
					D().cast = nil -- (o antigo "Barra de lançamento nos quadros" vira esta escolha)
					if NS.ApplyCastbar then pcall(NS.ApplyCastbar) end
				end
				if Locked() then NS.Print(L.UF_LATER) end
				UF.Restyle()
				NS.Refresh()
			end)
			b:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(label, 1, 0.82, 0.2)
				GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function() GameTooltip:Hide() end)
			b.val = val
			r.chips[#r.chips + 1] = b
			prevB = b
		end
		r.Paint = function(cur)
			for _, b in ipairs(r.chips) do
				local sel = cur == b.val
				UI.Paint(b.edge, sel and C.gold or C.line)
				if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
				local tc = sel and C.gold or C.muted
				b.text:SetTextColor(tc[1], tc[2], tc[3])
			end
		end
		rows[#rows + 1] = r
		return r
	end
	local rLow = ChipRow(L.UF_LOW, "lowAt", { { "off", L.UF_LOW_OFF }, { 0.2, "20%" }, { 0.35, "35%" }, { 0.5, "50%" } }, L.UF_LOW_TT)
	local rAgg = ChipRow(L.UF_AGGRO, "aggro", { { "off", L.UF_LOW_OFF }, { "flash", L.UF_AG_FLASH }, { "keep", L.UF_AG_KEEP } }, L.UF_AGGRO_TT)
	local rCast = ChipRow(L.UF_CASTST, "castStyle", { { "bar", L.UF_CS_BAR }, { "center", L.UF_CS_MID }, { "ring", L.UF_CS_RING } }, L.UF_CASTST_TT)
	local rAur = ChipRow(L.UF_AURAS, "auras", { { "game", L.UF_AU_GAME }, { "frame", L.UF_AU_FRAME } }, L.UF_AURAS_TT)
	local rBuf = ChipRow(L.UF_BUFMAX, "buffMax", { { 8, "8" }, { 12, "12" }, { 20, "20" }, { 40, L.UF_BUFMAX_ALL } }, L.UF_BUFMAX_TT)
	local rASz = ChipRow(L.UF_AUSIZE, "auraSize", { { 80, "80%" }, { 100, "100%" }, { 125, "125%" }, { 150, "150%" } }, L.UF_AUSIZE_TT)
	local rTopMe = ChipRow(L.UF_TOPME, "auraTopMe", { { "buff", L.UF_TOP_BUFF }, { "debuff", L.UF_TOP_DEBUFF } }, L.UF_TOPME_TT)
	local rName = ChipRow(L.UF_NAMEME, "nameMe", { { false, L.UF_NM_OFF }, { true, L.UF_NM_ON } }, L.UF_NAMEME_TT)
	local rNameP = ChipRow(L.UF_NAMEME, "namePulse", { { false, L.UF_NM_OFF }, { true, L.UF_NM_FRAME } }, L.UF_NAMEP_TT)
	local rTopTg = ChipRow(L.UF_TOPTG, "auraTopTg", { { "buff", L.UF_TOP_BUFF }, { "debuff", L.UF_TOP_DEBUFF } }, L.UF_TOPTG_TT)
	local rHole = ChipRow(L.UF_HOLES, "holes", { { "hide", L.UF_HO_HIDE }, { "keep", L.UF_HO_KEEP }, { "auras", L.UF_HO_AURAS } }, L.UF_HOLES_TT)
	-- última linha: mover / voltar
	local mv = UI.Button(ctl, 150, 24, L.UF_MOVE)
	mv:SetPoint("TOPLEFT", 14, -150)
	mv:SetScript("OnClick", function()
		if IsGame() then
			-- os quadros do jogo se mexem no Modo de Edição do próprio jogo
			local em = rawget(_G, "EditModeManagerFrame")
			if em and not Locked() then pcall(ShowUIPanel, em) end
		elseif NS.Movers and NS.Movers.Start then
			NS.Movers.Start()
		end
	end)
	local back = UI.Button(ctl, 150, 24, L.UF_BACK)
	back:SetPoint("LEFT", mv, "RIGHT", 10, 0)
	back:SetScript("OnClick", function()
		UF.ResetPos()
		NS.Refresh()
	end)
	UI.track[#UI.track + 1] = {
		Update = function()
			local want = D().style or "game"
			if want ~= "orbs" and want ~= "split" and want ~= "pulse" then want = "game" end
			for _, b in ipairs(tiles) do
				local sel = b.st == want
				UI.Paint(b.edge, sel and C.gold or C.line)
				local c = sel and C.gold or C.text
				b.label:SetTextColor(c[1], c[2], c[3])
			end
			local t = L["UF_ST_" .. want:upper() .. "_D"]
			-- com um Modelo de interface ligado: ele continua, só as suas peças / do alvo trocam
			if want ~= "game" and HudOn() and NS.Orbs.ThemeName then
				t = t .. "\n|cffd8b25a" .. string.format(L.UF_HUD_KEEP, NS.Orbs.ThemeName()) .. "|r"
			end
			if want ~= "game" and Locked() and Style() ~= applied then t = t .. "\n|cffff9933" .. L.UF_LATER .. "|r" end
			desc:SetText(t)
			local dh = desc:GetStringHeight() or 14
			if type(dh) ~= "number" or dh < 10 then dh = 14 end
			-- "Do jogo": só Números (do jogo), Seus efeitos e o Modo de Edição
			local game = want == "game"
			local on = true
			ctl:SetShown(on)
			size:SetShown(not game)
			for _, ck in ipairs(checks) do ck:SetShown(not game) end
			back:SetShown(not game)
			mv.text:SetText(game and L.UF_EDITMODE or L.UF_MOVE)
			tl:ClearAllPoints()
			if game then tl:SetPoint("TOPLEFT", 14, -18) else tl:SetPoint("TOPLEFT", 280, -24) end
			ctl:ClearAllPoints()
			ctl:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -(38 + TILE_H + 10 + dh + 12))
			ctl:SetPoint("RIGHT", card, "RIGHT", 0, 0)
			-- "Barras do Modelo" só quando há um Modelo ligado
			local hud = (not game) and HudOn() and true or false
			-- "Lançamento" em todos os estilos nossos ("Meia volta" só nas esferas)
			local orb = want == "orbs" or want == "split"
			local y = game and -44 or -90
			-- "Pouca vida" (o aviso pulsando): só nos estilos nossos
			rLow:SetShown(not game)
			rLow:ClearAllPoints()
			rLow:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rLow.Paint(D().alert == false and "off" or (tonumber(D().lowAt) or 0.35))
			if not game then y = y - 28 end
			rAgg:SetShown(not game)
			rAgg:ClearAllPoints()
			rAgg:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rAgg.Paint(D().aggro or "flash")
			if not game then y = y - 28 end
			rCast:SetShown(not game)
			rCast:ClearAllPoints()
			rCast:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			for _, b in ipairs(rCast.chips) do
				if b.val == "ring" then b:SetShown(orb) end
			end
			local cm = CastMode()
			rCast.Paint((cm == "ring" and not orb) and "bar" or cm)
			if not game then y = y - 28 end
			-- seu nome e nível: em cima da esfera (esferas) ou no quadro (Gibi)
			local pulse = want == "pulse"
			rName:SetShown(orb)
			rName:ClearAllPoints()
			rName:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rName.Paint(D().nameMe == true)
			rNameP:SetShown(pulse)
			rNameP:ClearAllPoints()
			rNameP:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rNameP.Paint(D().namePulse ~= false)
			if orb or pulse then y = y - 28 end
			rAur:ClearAllPoints()
			rAur:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rAur.Paint(MyAuras() and "frame" or "game")
			y = y - 28
			-- quantos buffs: só quando há buffs nossos na tela
			local bufOn = (not game) or MyAuras()
			rBuf:SetShown(bufOn)
			rBuf:ClearAllPoints()
			rBuf:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rBuf.Paint(tonumber(D().buffMax) or 12)
			if bufOn then y = y - 28 end
			rASz:SetShown(bufOn)
			rASz:ClearAllPoints()
			rASz:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rASz.Paint(tonumber(D().auraSize) or 100)
			if bufOn then y = y - 28 end
			-- o que fica em cima de cada esfera (você só com os seus efeitos no quadro)
			local meOn = (not game) and MyAuras()
			rTopMe:SetShown(meOn)
			rTopMe:ClearAllPoints()
			rTopMe:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rTopMe.Paint(D().auraTopMe == "debuff" and "debuff" or "buff")
			if meOn then y = y - 28 end
			rTopTg:SetShown(not game)
			rTopTg:ClearAllPoints()
			rTopTg:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rTopTg.Paint(D().auraTopTg == "debuff" and "debuff" or "buff")
			if not game then y = y - 28 end
			rHole:SetShown(hud)
			rHole:ClearAllPoints()
			rHole:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, y)
			rHole.Paint(HoleMode())
			if hud then y = y - 28 end
			local yBtn = y - 4
			mv:ClearAllPoints()
			mv:SetPoint("TOPLEFT", ctl, "TOPLEFT", 14, yBtn)
			local ctlH = -yBtn + 34
			ctl:SetHeight(ctlH)
			card:SetHeight(38 + TILE_H + 10 + dh + 14 + (on and (ctlH + 4) or 0))
			local tx = game and GameText() or (D().text or "both")
			for _, b in ipairs(chips) do
				local sel = tx == b.key
				UI.Paint(b.edge, sel and C.gold or C.line)
				if sel then b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1) else UI.Paint(b.fill, C.panel) end
				local tc = sel and C.gold or C.muted
				b.text:SetTextColor(tc[1], tc[2], tc[3])
			end
		end,
	}
	return card
end

-- /eng esferas: o que está animando na sua esfera e na do alvo (para achar diferenças)
NS.Slash = NS.Slash or {}
NS.Slash.esferas = function()
	local S = Cur()
	if not S then NS.Print("Seus quadros: estilo do jogo (sem esferas).") return end
	local function Walk(f, out, depth)
		if not f or depth > 10 then return end
		local function Look(obj)
			if not (obj and obj.GetAnimationGroups) then return end
			for _, ag in ipairs({ obj:GetAnimationGroups() }) do
				local okP, playing = pcall(ag.IsPlaying, ag)
				if okP and playing then
					local shown = obj.IsVisible and obj:IsVisible() and "visível" or "escondido"
					for _, an in ipairs({ ag:GetAnimations() }) do
						local okT, typ = pcall(an.GetObjectType, an)
						local okD, dur = pcall(an.GetDuration, an)
						local key = (okT and typ or "?") .. " " .. (okD and string.format("%.2f", dur) or "?") .. "s " .. shown
						out[key] = (out[key] or 0) + 1
					end
				end
			end
		end
		Look(f)
		if f.GetRegions then for _, r in ipairs({ f:GetRegions() }) do Look(r) end end
		if f.GetChildren then for _, c in ipairs({ f:GetChildren() }) do Walk(c, out, depth + 1) end end
	end
	for _, side in ipairs({ { "você", S.pieces.hp or S.pieces.me }, { "alvo", S.pieces.tg } }) do
		local p = side[2]
		local out = {}
		Walk(p, out, 0)
		local list = {}
		for k, n in pairs(out) do list[#list + 1] = n .. "x " .. k end
		table.sort(list)
		local okS, sc = pcall(function() return p:GetEffectiveScale() end)
		NS.Print(string.format("%s (escala %.2f): %s", side[1], okS and sc or 0, #list > 0 and table.concat(list, ", ") or "nada animando"))
	end
	-- tudo na tela que gira em cima da esfera do alvo (de qualquer addon ou do jogo)
	local tg = S.pieces.tg
	local okR, tl, tb, tw, th = pcall(function()
		local sc = tg:GetEffectiveScale()
		local l, b2, w, h = tg:GetRect()
		return l * sc, b2 * sc, w * sc, h * sc
	end)
	if okR and tl and EnumerateFrames then pcall(function()
		local function Path(f)
			local t = {}
			local x = f
			for _ = 1, 6 do
				if not x then break end
				local n = x.GetName and x:GetName()
				t[#t + 1] = n or (x.GetObjectType and x:GetObjectType()) or "?"
				if n then break end
				x = x.GetParent and x:GetParent()
			end
			return table.concat(t, "<")
		end
		local found, n = {}, 0
		local function Spins(obj)
			if not (obj and obj.GetAnimationGroups) then return nil end
			local okG, groups = pcall(function() return { obj:GetAnimationGroups() } end)
			if not okG then return nil end
			for _, ag in ipairs(groups) do
				local okP, playing = pcall(ag.IsPlaying, ag)
				if okP and playing then
					for _, an in ipairs({ ag:GetAnimations() }) do
						local okT, typ = pcall(an.GetObjectType, an)
						if okT and typ == "Rotation" then
							local okD, dur = pcall(an.GetDuration, an)
							return okD and dur or 0
						end
					end
				end
			end
		end
		local function Check(f)
			local okV, vis = pcall(f.IsVisible, f)
			if okV and vis then
				local okI, inside = pcall(function()
					local sc = f:GetEffectiveScale()
					local l, b2, w, h = f:GetRect()
					if not l then return false end
					l, b2, w, h = l * sc, b2 * sc, w * sc, h * sc
					return l < tl + tw and l + w > tl and b2 < tb + th and b2 + h > tb
				end)
				if okI and inside then
					local regs = { f }
					if f.GetRegions then
						local okRg, rr = pcall(function() return { f:GetRegions() } end)
						if okRg then for _, r in ipairs(rr) do regs[#regs + 1] = r end end
					end
					for _, r in ipairs(regs) do
						local okRV, rv = pcall(r.IsVisible, r)
						local d = okRV and rv and Spins(r)
						if d then
							local key = Path(f) .. " (" .. string.format("%.1f", d) .. "s)"
							if not found[key] then found[key] = true n = n + 1 end
						end
					end
				end
			end
		end
		-- (quadros protegidos do jogo dão erro só de olhar: pula esses)
		local okF, f = pcall(EnumerateFrames)
		local guard = 0
		while okF and f and guard < 200000 do
			guard = guard + 1
			pcall(Check, f)
			okF, f = pcall(EnumerateFrames, f)
		end
		local list = {}
		for k in pairs(found) do list[#list + 1] = k end
		table.sort(list)
		NS.Print("girando em cima do alvo (" .. n .. "): " .. (n > 0 and table.concat(list, ", ") or "nada"))
	end) end
	-- o desenho de dentro da esfera grande: área do redemoinho, cores, rastro e cura
	local function N(v)
		if IsSecret(v) then return "S" end
		if type(v) == "number" then return string.format("%.2f", v) end
		return tostring(v)
	end
	local function Box(f)
		if not f then return "-" end
		local okW, w = pcall(f.GetWidth, f)
		local okH, h = pcall(f.GetHeight, f)
		local vis = f.IsVisible and f:IsVisible() and "v" or "x"
		local okA, a = pcall(f.GetAlpha, f)
		return N(okW and w) .. "x" .. N(okH and h) .. vis .. " a" .. N(okA and a)
	end
	for _, side in ipairs({ { "você", S.me }, { "alvo", S.tg } }) do
		local w = side[2] and side[2][1]
		local o = w and w.orb
		local ch = o and (o.ch or o.hpCh)
		if ch then
			local r, g, b = ch.sw1:GetVertexColor()
			local okV, v = pcall(ch.bar.GetValue, ch.bar)
			local okR, lo, hi = pcall(ch.bar.GetMinMaxValues, ch.bar)
			local tex = ch.bar:GetStatusBarTexture()
			local tr = o.trailCh
			local tv = tr and select(2, pcall(tr.bar.GetValue, tr.bar))
			local inc = ch.bar.engInc
			NS.Print(string.format("%s líquido: valor %s/%s, fundo %s, redemoinho %s (área %s) cor %s %s %s; rastro %s valor %s; cura %s",
				side[1], N(okV and v), N(okR and hi), Box(tex), Box(ch.sw1), Box(ch.clip), N(r), N(g), N(b),
				tr and Box(tr.bar) or "-", N(tv), inc and Box(inc.all) or "-"))
		end
	end
end
