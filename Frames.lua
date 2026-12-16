-- Engenhoca - Quadros
-- * Cor da classe nos quadros do jogo: fundo do nome e borda (com o anel do
--   retrato) do jogador, do alvo e do foco. Alvo/foco só quando é jogador.
-- * Quadro do topo (placar de PvP, objetivos): fica fixo onde você deixar.
-- Desligar devolve o visual do jogo na hora. Se o Leatrix Plus estiver com o
-- mesmo recurso ligado, fica com ele (os dois brigariam pelo mesmo quadro).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local Frames = {}
NS.Frames = Frames

NS.DEFAULTS.frames = {
	playerName = true, playerBorder = true, targetName = true, targetBorder = true, partyColor = true,
	widget = true, widgetPos = { point = "TOP", rel = "TOP", x = 0, y = -15 },
	-- posição dos quadros (você e o alvo), juntos e simétricos ao centro.
	-- on = false: quem manda é o Modo de Edição do jogo.
	pos = { on = false, dist = 300, y = -200 },
	npSplit = false, -- placas dos monstros: buffs em cima, debuffs embaixo
	npAlign = "right", -- lado das listas: "left" | "center" | "right"
	npTime = true,     -- números do tempo nos ícones
}

local function F() return NS.db.frames end
local function LeaColors() return NS.LeatrixHas("ClassColFrames") end
local function LeaWidget() return NS.LeatrixHas("ManageWidgetTop") end

------------------------------------------------------------------------
-- Cor da classe
------------------------------------------------------------------------
local function ClassColor(unit)
	if not (UnitExists(unit) and UnitIsPlayer(unit)) then return end
	local _, class = UnitClass(unit)
	if not (class and NS.Plain(class)) then return end
	local list = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
	return list and list[class]
end

-- pinta uma textura com a cor (tirando o dourado antes); sem cor, devolve
-- só as que nós pintamos
local tinted = {}
local function Tint(tex, col)
	if not tex then return end
	if col then
		tex:SetDesaturated(true)
		tex:SetVertexColor(col.r, col.g, col.b)
		tinted[tex] = true
	elseif tinted[tex] then
		tex:SetDesaturated(false)
		tex:SetVertexColor(1, 1, 1)
		tinted[tex] = nil
	end
end

local function T(v) return type(v) == "table" and v or nil end

local function PlayerParts()
	local content = PlayerFrame and T(PlayerFrame.PlayerFrameContent)
	return content and T(content.PlayerFrameContentMain), PlayerFrame and T(PlayerFrame.PlayerFrameContainer), content
end

-- fundo do nome do jogador: a mesma arte do alvo, espelhada, do anel do
-- retrato até o fim da barra de vida
local playerName
local function BuildPlayerName(main)
	if playerName then return playerName end
	playerName = main:CreateTexture(nil, "BACKGROUND")
	playerName:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn-Type", true)
	playerName:SetPoint("TOPLEFT", main, "TOPLEFT", 82, -26)
	local hb = PlayerFrame.healthbar or (main.HealthBarsContainer and main.HealthBarsContainer.HealthBar)
	if hb then
		playerName:SetPoint("BOTTOMRIGHT", hb, "TOPRIGHT", 0, 0)
		playerName:SetTexCoord(1, 0.06, 0, 0.68) -- espelhada e sem as sobras da arte
	else
		playerName:SetTexCoord(1, 0, 0, 1)
	end
	return playerName
end
-- (os cliques de cura usam a faixa para pegar também o nome)
function Frames.PlayerNameBand() return playerName end

-- brilho dourado de descanso na cor da classe (o vermelho de combate fica)
local glowTinted
local function RestGlow()
	local main = PlayerParts()
	local st = main and T(main.StatusTexture)
	if not st or not NS.db then return end
	local col = F().playerBorder and not LeaColors() and ClassColor("player")
	local resting = IsResting() and not PlayerFrame.inCombat and not PlayerFrame.onHateList
	if col and resting then
		st:SetDesaturated(true)
		st:SetVertexColor(col.r, col.g, col.b)
		glowTinted = true
	elseif glowTinted then
		st:SetDesaturated(false)
		if not PlayerFrame.inCombat then st:SetVertexColor(1, 0.88, 0.25, 1) end
		glowTinted = nil
	end
end

local function ApplyPlayer()
	if not NS.db then return end
	local f = F()
	local main, container, content = PlayerParts()
	local col = not LeaColors() and ClassColor("player") or nil
	if main and f.playerName and col then BuildPlayerName(main) end
	if playerName then
		local show = f.playerName and col ~= nil and PlayerFrame.state ~= "vehicle"
		playerName:SetShown(show and true or false)
		if col then playerName:SetVertexColor(col.r, col.g, col.b) end
	end
	local border = f.playerBorder and col or nil
	if container then
		Tint(container.FrameTexture, border)
		Tint(container.AlternatePowerFrameTexture, border)
	end
	local ctx = content and T(content.PlayerFrameContentContextual)
	if ctx then Tint(ctx.PlayerPortraitCornerIcon, border) end
	RestGlow()
end

local UNITS = {}       -- quadro -> "target" / "focus"
local nameTinted = {}  -- quadro -> fundo do nome pintado por nós

local function ApplyTarget(frame)
	local unit = frame and UNITS[frame]
	if not unit or not NS.db then return end
	local f = F()
	local content = T(frame.TargetFrameContent)
	local main = content and T(content.TargetFrameContentMain)
	if not main then return end
	local col = not LeaColors() and ClassColor(unit) or nil
	local rep = T(main.ReputationColor)
	if rep then
		if col and f.targetName then
			rep:SetVertexColor(col.r, col.g, col.b)
			nameTinted[frame] = true
		elseif nameTinted[frame] then
			-- devolve a cor do jogo (se for "secreta", o jogo põe na próxima troca)
			local r, g, b = UnitSelectionColor(unit)
			if r and NS.Plain(r) and NS.Plain(g) and NS.Plain(b) then
				rep:SetVertexColor(r, g, b)
				nameTinted[frame] = nil
			end
		end
	end
	local container = T(frame.TargetFrameContainer)
	if container then Tint(container.FrameTexture, f.targetBorder and col or nil) end
end

-- quadros de grupo do próprio jogo (PartyFrame moderno do Forever e clássico)
local partyHooked, partyBarHooked, partyBarTinted = {}, {}, {}
local paintingPartyBar = false

local function PartyBarOf(pf)
	if not pf then return nil end
	local hbc = T(pf.HealthBarContainer)
	if hbc and hbc.HealthBar then return hbc.HealthBar end
	if pf.HealthBar then return pf.HealthBar end
	if pf.healthbar then return pf.healthbar end
	local n = pf.GetName and pf:GetName()
	if type(n) == "string" and n ~= "" then return _G[n .. "HealthBar"] end
end

local function PartyUnitOf(pf)
	if not pf then return nil end
	if type(pf.unit) == "string" and pf.unit ~= "" then return pf.unit end
	if pf.GetUnit then
		local ok, u = pcall(pf.GetUnit, pf)
		if ok and type(u) == "string" and u ~= "" then return u end
	end
	if type(pf.layoutIndex) == "number" then return "party" .. pf.layoutIndex end
	local id = pf.GetID and pf:GetID()
	if type(id) == "number" and id > 0 then return "party" .. id end
end

local function ApplyPartyOne(pf)
	if not (pf and NS.db) then return end
	local unit = PartyUnitOf(pf)
	local on = F().partyColor ~= false and not LeaColors()
	local col = (on and unit) and ClassColor(unit) or nil
	-- borda e anel do retrato
	Tint(pf.Texture, col)
	-- barra de vida (desatura o atlas verde do jogo para a cor da classe ficar fiel)
	local hb = PartyBarOf(pf)
	if hb then
		local tex = hb.GetStatusBarTexture and hb:GetStatusBarTexture()
		if col then
			paintingPartyBar = true
			if tex and tex.SetDesaturated then pcall(tex.SetDesaturated, tex, true) end
			pcall(hb.SetStatusBarColor, hb, col.r, col.g, col.b)
			paintingPartyBar = false
			partyBarTinted[hb] = true
		elseif partyBarTinted[hb] then
			paintingPartyBar = true
			local isAtlas = tex and tex.GetAtlas and tex:GetAtlas() ~= nil
			if tex and tex.SetDesaturated then pcall(tex.SetDesaturated, tex, false) end
			if isAtlas then
				pcall(hb.SetStatusBarColor, hb, 1, 1, 1)
			else
				pcall(hb.SetStatusBarColor, hb, 0, 1, 0)
			end
			paintingPartyBar = false
			partyBarTinted[hb] = nil
		end
		if not partyBarHooked[hb] and hooksecurefunc then
			partyBarHooked[hb] = true
			pcall(hooksecurefunc, hb, "SetStatusBarColor", function()
				if not paintingPartyBar then ApplyPartyOne(pf) end
			end)
		end
	end
	if not partyHooked[pf] and hooksecurefunc then
		partyHooked[pf] = true
		for _, fn in ipairs({ "UpdateMember", "UpdateArt", "UpdateHealthBarVisuals", "UpdateNameText" }) do
			if pf[fn] then pcall(hooksecurefunc, pf, fn, function(self) ApplyPartyOne(self) end) end
		end
	end
end

local function ApplyParty()
	if not NS.db then return end
	local seen = {}
	local function Visit(pf)
		if pf and not seen[pf] then
			seen[pf] = true
			ApplyPartyOne(pf)
		end
	end
	if PartyFrame and PartyFrame.PartyMemberFramePool and PartyFrame.PartyMemberFramePool.EnumerateActive then
		for pf in PartyFrame.PartyMemberFramePool:EnumerateActive() do Visit(pf) end
	end
	for i = 1, 4 do
		if PartyFrame then Visit(PartyFrame["MemberFrame" .. i]) end
		Visit(_G["PartyMemberFrame" .. i])
	end
end

function Frames.ApplyColors()
	ApplyPlayer()
	for frame in pairs(UNITS) do ApplyTarget(frame) end
	ApplyParty()
	-- o contorno das esferas (Modelos e Seus quadros) segue as mesmas opções
	if NS.Orbs and NS.Orbs.Retint then pcall(NS.Orbs.Retint) end
end

local colorHooks
local function HookColors()
	if colorHooks then return end
	colorHooks = true
	if TargetFrame then UNITS[TargetFrame] = "target" end
	if FocusFrame then UNITS[FocusFrame] = "focus" end
	for frame in pairs(UNITS) do
		-- o jogo pinta o fundo do nome aqui (troca de alvo, facção, grupo)
		if frame.CheckFaction then
			hooksecurefunc(frame, "CheckFaction", function(self)
				nameTinted[self] = nil
				ApplyTarget(self)
			end)
		end
		-- e põe a borda de novo aqui (elite, raro...)
		if frame.UpdateHealthBarVisuals then hooksecurefunc(frame, "UpdateHealthBarVisuals", ApplyTarget) end
	end
	if PlayerFrame_ToPlayerArt then hooksecurefunc("PlayerFrame_ToPlayerArt", ApplyPlayer) end
	if PlayerFrame_ToVehicleArt then hooksecurefunc("PlayerFrame_ToVehicleArt", ApplyPlayer) end
	if PlayerFrame_UpdateStatus then hooksecurefunc("PlayerFrame_UpdateStatus", RestGlow) end
	if PartyFrame and PartyFrame.UpdatePartyFrames and hooksecurefunc then
		pcall(hooksecurefunc, PartyFrame, "UpdatePartyFrames", ApplyParty)
	end
end

------------------------------------------------------------------------
-- Quadro do topo (placar de PvP e objetivos)
------------------------------------------------------------------------
local holder, handle, orig, hooked
local active, pinning = false, false

local function Widget() return _G.UIWidgetTopCenterContainerFrame end

local function PlaceHolder()
	local p = F().widgetPos
	holder:ClearAllPoints()
	holder:SetPoint(p.point, UIParent, p.rel, p.x, p.y)
end

local function Pin()
	local w = Widget()
	if not (w and holder) then return end
	pinning = true
	w:SetParent(holder)
	w:ClearAllPoints()
	w:SetPoint("CENTER", holder, "CENTER")
	pinning = false
end

function Frames.ApplyWidget()
	local w = Widget()
	if not (w and NS.db) then return end
	if F().widget and not LeaWidget() then
		if not holder then
			holder = CreateFrame("Frame", nil, UIParent)
			holder:SetSize(10, 58)
			holder:SetMovable(true)
			if holder.SetDontSavePosition then holder:SetDontSavePosition(true) end
		end
		if not orig then
			orig = { parent = w:GetParent(), points = {} }
			for i = 1, w:GetNumPoints() do orig.points[i] = { w:GetPoint(i) } end
		end
		active = true
		PlaceHolder()
		Pin()
		if not hooked then
			hooked = true
			-- o jogo reposiciona o quadro sozinho; põe de volta no nosso lugar
			hooksecurefunc(w, "SetPoint", function(_, _, rel)
				if active and not pinning and rel ~= holder then Pin() end
			end)
		end
	elseif active then
		active = false
		pinning = true
		w:SetParent(orig.parent)
		w:ClearAllPoints()
		for _, p in ipairs(orig.points) do w:SetPoint(unpack(p)) end
		pinning = false
		if handle then handle:Hide() end
	end
end

local function BuildHandle()
	if handle then return handle end
	handle = CreateFrame("Frame", nil, UIParent)
	handle:SetSize(240, 58)
	handle:SetPoint("CENTER", holder, "CENTER")
	handle:SetFrameStrata("DIALOG")
	handle:EnableMouse(true)
	UI.Box(handle, C.gold, { 0.25, 0.75, 0.30, 0.45 })
	local label = UI.Label(handle, L.W_LABEL, "GameFontNormal", C.white)
	label:SetPoint("CENTER")
	handle:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then holder:StartMoving() end
	end)
	handle:SetScript("OnMouseUp", function()
		holder:StopMovingOrSizing()
		local point, _, rel, x, y = holder:GetPoint(1)
		local p = F().widgetPos
		p.point, p.rel, p.x, p.y = point, rel, x, y
		PlaceHolder()
	end)
	handle:Hide()
	return handle
end

function Frames.Moving()
	return handle ~= nil and handle:IsShown()
end

function Frames.ToggleMover()
	if not active then return false end
	BuildHandle()
	handle:SetShown(not handle:IsShown())
	return handle:IsShown()
end

function Frames.ResetWidget()
	local d = NS.DEFAULTS.frames.widgetPos
	local p = F().widgetPos
	p.point, p.rel, p.x, p.y = d.point, d.rel, d.x, d.y
	if active then PlaceHolder() end
end

------------------------------------------------------------------------
-- Posição dos quadros: você e o alvo juntos, iguais dos dois lados do
-- centro da tela. "dist" = do centro até a borda de dentro de cada quadro
-- (o lado das barras); "y" = altura do meio deles em relação ao centro.
-- Desligado, quem manda é o Modo de Edição do jogo (o padrão).
------------------------------------------------------------------------
local posPending = false

-- canto de dentro e meio de um quadro, em medidas da tela
local function UIRect(f)
	if not (f and f.GetLeft) then return nil end
	local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
	if not (l and r and b and t) then return nil end
	local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	return l * k, r * k, (b + t) / 2 * k
end

-- onde os quadros estão agora (para os controles começarem daí)
function Frames.CurrentPos()
	local ux, uy = UIParent:GetCenter()
	local _, pr, py = UIRect(PlayerFrame)
	local tl, _, ty = UIRect(TargetFrame)
	if not (ux and pr) then return 300, -200 end
	local dist = ux - pr
	if tl then dist = (dist + (tl - ux)) / 2 end
	local y = (py or uy) - uy
	return math.floor(dist / 5 + 0.5) * 5, math.floor(y / 5 + 0.5) * 5
end

-- onde o foco está em relação ao alvo (meio a meio). Sem como medir (quadro
-- escondido), fica ao lado direito do alvo.
function Frames.FocusOffset()
	local tl, tr, ty = UIRect(TargetFrame)
	local fl, fr, fy = UIRect(FocusFrame)
	if not (tl and fl) then return 250, 0 end
	return math.floor(((fl + fr) / 2 - (tl + tr) / 2) + 0.5), math.floor((fy - ty) + 0.5)
end

function Frames.PlacePos()
	local p = F().pos
	if not p.on then return end
	if InCombatLockdown and InCombatLockdown() then
		posPending = true
		return
	end
	posPending = false
	-- (ajuste ligado antes desta versão: mede o foco agora, antes de mover)
	if p.fx == nil then p.fx, p.fy = Frames.FocusOffset() end
	local list = { { PlayerFrame, "RIGHT", -1 }, { TargetFrame, "LEFT", 1 } }
	for _, e in ipairs(list) do
		local f = e[1]
		if f then
			-- (as medidas do ponto são na escala do próprio quadro)
			local s = f:GetScale() or 1
			pcall(function()
				f:ClearAllPoints()
				f:SetPoint(e[2], UIParent, "CENTER", e[3] * (tonumber(p.dist) or 0) / s, (tonumber(p.y) or 0) / s)
			end)
		end
	end
	-- o foco acompanha o alvo, do mesmo jeito que estava em relação a ele
	if FocusFrame and TargetFrame then
		local s = FocusFrame:GetScale() or 1
		pcall(function()
			FocusFrame:ClearAllPoints()
			FocusFrame:SetPoint("CENTER", TargetFrame, "CENTER", (tonumber(p.fx) or 250) / s, (tonumber(p.fy) or 0) / s)
		end)
	end
end

-- volta ao lugar do Modo de Edição do jogo
function Frames.ResetPos()
	F().pos.on = false
	if InCombatLockdown and InCombatLockdown() then
		posPending = true
		return
	end
	posPending = false
	for _, f in ipairs({ PlayerFrame, TargetFrame, FocusFrame }) do
		if f and f.ApplySystemAnchor then pcall(f.ApplySystemAnchor, f) end
	end
end

-- o Modo de Edição reposiciona os quadros (ao entrar no jogo, ao sair do
-- editor): com o ajuste ligado, o nosso lugar vale por cima
local posHooked = false
local function HookPos()
	if posHooked then return end
	posHooked = true
	for _, f in ipairs({ PlayerFrame, TargetFrame, FocusFrame }) do
		if f and f.ApplySystemAnchor then
			hooksecurefunc(f, "ApplySystemAnchor", function() Frames.PlacePos() end)
		end
	end
end

------------------------------------------------------------------------
-- Placas dos monstros: buffs em cima, debuffs embaixo
-- As listas de buffs e de debuffs são as do próprio jogo (conteúdo, tempo,
-- borda). O jogo põe os debuffs acima do nome e os buffs ao lado da barra;
-- a Engenhoca só muda o LUGAR delas, logo depois que o jogo arruma a placa
-- (UpdateAnchors): buffs acima do nome, debuffs abaixo da barra de
-- lançamento (lugar fixo: não pula quando o monstro começa a lançar).
-- As placas não são quadros protegidos: vale em combate também.
------------------------------------------------------------------------
local NP_CVARS = { "nameplateEnemyNpcAuraDisplay", "nameplateEnemyPlayerAuraDisplay" }
local npHooked = setmetatable({}, { __mode = "k" }) -- placas que já escutamos
local TimeOn -- (definido mais abaixo)

-- deixa ligadas as opções do jogo "buffs" e "debuffs" nas placas inimigas
local function NativeAuraBits()
	if not (C_CVar and C_CVar.SetCVarBitfield) then return end
	local buffs = Enum and Enum.NamePlateEnemyNpcAuraDisplay and Enum.NamePlateEnemyNpcAuraDisplay.Buffs or 1
	local debuffs = Enum and Enum.NamePlateEnemyNpcAuraDisplay and Enum.NamePlateEnemyNpcAuraDisplay.Debuffs or 2
	for _, cv in ipairs(NP_CVARS) do
		for _, bit in ipairs({ buffs, debuffs }) do
			local ok, on = pcall(C_CVar.GetCVarBitfield, cv, bit)
			if ok and on == false then pcall(C_CVar.SetCVarBitfield, cv, bit, true) end
		end
	end
end

local npLast = "nenhuma placa arrumada ainda" -- para o /engenhoca placas
local raidMoved = setmetatable({}, { __mode = "k" }) -- marcas de raide que mudamos de lugar

-- Números do tempo: o jogo põe a aura no ícone e decide (só até 1 min);
-- logo depois a Engenhoca aplica a escolha (mostrar sempre / esconder).
local function UsingTioPlates()
	return NS.Placas and NS.Placas.On and NS.Placas.On() or false
end

local function TimeAfter(item)
	if not (NS.db and F().npSplit) or UsingTioPlates() then return end
	local cd = T(item.Cooldown)
	if cd and cd.SetHideCountdownNumbers then pcall(cd.SetHideCountdownNumbers, cd, F().npTime == false) end
end
local timeHooked = setmetatable({}, { __mode = "k" })
local mixinHooked = false
local function HookItem(item)
	if timeHooked[item] or not item.SetAura then return end
	timeHooked[item] = true
	hooksecurefunc(item, "SetAura", TimeAfter)
end
-- (ícones criados daqui para frente já nascem escutando)
local function HookTimeMixin()
	if mixinHooked or not (_G.NamePlateAuraItemMixin and NamePlateAuraItemMixin.SetAura) then return end
	mixinHooked = true
	hooksecurefunc(NamePlateAuraItemMixin, "SetAura", TimeAfter)
end
-- os ícones que já existem nesta placa
TimeOn = function(uf)
	HookTimeMixin()
	local a = T(uf.AurasFrame)
	for _, key in ipairs({ "BuffListFrame", "DebuffListFrame" }) do
		local list = a and T(a[key])
		if list and list.GetChildren then
			for _, item in ipairs({ list:GetChildren() }) do
				if T(item) and item.SetAura then
					if not mixinHooked then HookItem(item) end
					TimeAfter(item)
				end
			end
		end
	end
end
local function Arrange(uf)
	if not (NS.db and F().npSplit) or UsingTioPlates() then return end
	local a = T(uf.AurasFrame)
	local buffs, debuffs = a and T(a.BuffListFrame), a and T(a.DebuffListFrame)
	local name, cast = T(uf.name), T(uf.CastBarsContainer)
	if not (buffs and debuffs and name and cast) then
		npLast = ("faltam peças: auras=%s buffs=%s debuffs=%s nome=%s cast=%s"):format(tostring(a ~= nil),
			tostring(buffs ~= nil), tostring(debuffs ~= nil), tostring(name ~= nil), tostring(cast ~= nil))
		return
	end
	local bar = T(uf.HealthBarsContainer)
	local align = F().npAlign or "right"
	local ok, err = pcall(function()
		buffs:ClearAllPoints()
		debuffs:ClearAllPoints()
		if align == "left" or not bar then
			buffs:SetPoint("BOTTOMLEFT", name, "TOPLEFT", 0, 2)
			debuffs:SetPoint("TOPLEFT", cast, "BOTTOMLEFT", 0, -2)
		else
			-- meio/direita: pela barra (o nome pode ser curto), acima da altura do nome
			local h = name:GetHeight()
			if not (type(h) == "number" and NS.Plain(h) and h > 0 and h < 40) then h = 12 end
			local center = align == "center"
			buffs:SetPoint(center and "BOTTOM" or "BOTTOMRIGHT", bar, center and "TOP" or "TOPRIGHT", 0, h + 4)
			debuffs:SetPoint(center and "TOP" or "TOPRIGHT", cast, center and "BOTTOM" or "BOTTOMRIGHT", 0, -2)
		end
	end)
	TimeOn(uf)
	npLast = ok and "arrumou (buffs em cima, debuffs embaixo)" or ("o jogo não deixou mudar: " .. tostring(err))
	-- marca de raide: tamanho e lugar (em cima quando o ícone de missão está
	-- à esquerda da barra)
	local raid = T(uf.RaidTargetFrame)
	if raid and bar then
		local ik = math.max(0.6, math.min(2.5, tonumber(F().npIconScale) or 1))
		pcall(raid.SetScale, raid, ik)
		local top = NS.Placas and NS.Placas.RaidOnTop and NS.Placas.RaidOnTop()
		pcall(function()
			local h = name:GetHeight()
			if not (type(h) == "number" and NS.Plain(h) and h > 0 and h < 40) then h = 12 end
			if top then
				raid:ClearAllPoints()
				raid:SetPoint("BOTTOM", bar, "TOP", 0, (h + 8) / ik)
				raidMoved[raid] = true
			elseif raidMoved[raid] then
				raid:ClearAllPoints()
				raid:SetPoint("RIGHT", bar, "LEFT", 0, 0)
				raidMoved[raid] = nil
			end
		end)
	end
end
Frames.ArrangePlate = Arrange

-- desligado: pede ao jogo para arrumar a placa do jeito dele de novo
local function Restore(uf)
	local a0 = T(uf.AurasFrame)
	local deb = a0 and T(a0.DebuffListFrame)
	if deb and uf.HealthBarsContainer then
		-- (o desenho da placa prende os debuffs à esquerda da barra; o resto
		-- o próprio jogo refaz no UpdateAnchors)
		pcall(function()
			deb:ClearAllPoints()
			deb:SetPoint("LEFT", uf.HealthBarsContainer, "LEFT")
		end)
	end
	-- (a marca de raide volta para o lugar e o tamanho do jogo)
	local raid = T(uf.RaidTargetFrame)
	if raid then
		pcall(raid.SetScale, raid, 1)
		if raidMoved[raid] then pcall(raid.ClearAllPoints, raid) raidMoved[raid] = nil end
	end
	if uf.UpdateAnchors then pcall(uf.UpdateAnchors, uf) end
	local a = T(uf.AurasFrame)
	local buffs = a and T(a.BuffListFrame)
	local cls = T(uf.ClassificationFrame)
	if buffs and cls then
		-- (a posição dos buffs vem do desenho da placa, não do UpdateAnchors)
		pcall(function()
			buffs:ClearAllPoints()
			buffs:SetPoint("RIGHT", cls, "LEFT", -5, 0)
		end)
	end
end

local function PlateOf(unit)
	if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
	local ok, np = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if not (ok and type(np) == "table") then return nil end
	if np.IsForbidden and np:IsForbidden() then return nil end
	local uf = T(np.UnitFrame)
	if not uf or (uf.IsForbidden and uf:IsForbidden()) then return nil end
	return uf
end

-- uma placa apareceu: escuta o "arrumar" do jogo e arruma agora
function Frames.PlateAdded(unit)
	if not (NS.db and F().npSplit) or UsingTioPlates() then return end
	local uf = PlateOf(unit)
	if not uf then return end
	if not npHooked[uf] and uf.UpdateAnchors then
		npHooked[uf] = true
		hooksecurefunc(uf, "UpdateAnchors", Arrange)
	end
	Arrange(uf)
end

function Frames.ApplyPlates()
	if not NS.db then return end
	if UsingTioPlates() then return end
	local on = F().npSplit == true
	if on then NativeAuraBits() end
	local plates = C_NamePlate and C_NamePlate.GetNamePlates and select(2, pcall(C_NamePlate.GetNamePlates)) or {}
	if type(plates) ~= "table" then plates = {} end
	for _, np in ipairs(plates) do
		local uf = type(np) == "table" and not (np.IsForbidden and np:IsForbidden()) and T(np.UnitFrame)
		if uf and not (uf.IsForbidden and uf:IsForbidden()) then
			if on then
				if not npHooked[uf] and uf.UpdateAnchors then
					npHooked[uf] = true
					hooksecurefunc(uf, "UpdateAnchors", Arrange)
				end
				Arrange(uf)
			elseif npHooked[uf] then
				Restore(uf)
			end
		end
	end
end

------------------------------------------------------------------------
-- Nível dos itens na ficha do personagem: um número no canto de cada item
-- equipado, na cor da qualidade (camisa e tabardo ficam de fora). O nível
-- é o que o jogo informa (GetDetailedItemLevelInfo: já conta melhorias).
------------------------------------------------------------------------
NS.DEFAULTS.frames.itemLevels = true

local ILVL_SLOTS = {
	"Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
	"Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged",
}
local ilvlTexts = {}
Frames.ItemLevelTexts = ilvlTexts -- (para o teste)

local function ItemLevelOf(link)
	if not link then return nil end
	local fn = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
	if not fn then return nil end
	local ok, lvl = pcall(fn, link)
	if ok and type(lvl) == "number" and NS.Plain(lvl) and lvl > 0 then return lvl end
end

local function QualityColor(q)
	if type(q) ~= "number" then return 1, 1, 1 end
	if C_Item and C_Item.GetItemQualityColor then
		local ok, r, g, b = pcall(C_Item.GetItemQualityColor, q)
		if ok and type(r) == "number" then return r, g, b end
	end
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

local function SlotText(name)
	local t = ilvlTexts[name]
	if t then return t end
	local btn = _G["Character" .. name .. "Slot"]
	if not btn then return nil end
	-- (quadro nosso por cima do botão: o número fica acima do ícone e da borda)
	local over = CreateFrame("Frame", nil, btn)
	over:SetAllPoints()
	over:SetFrameLevel(btn:GetFrameLevel() + 4)
	t = over:CreateFontString(nil, "OVERLAY")
	t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
	t:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 2)
	t:SetJustifyH("RIGHT")
	ilvlTexts[name] = t
	return t
end

-- média dos itens equipados, logo depois de "Xamã Nível 49" no topo da ficha
local avgText
local function UpdateAverage(on)
	local lvlText = _G.CharacterLevelText
	if not lvlText then return end
	if not avgText then
		local parent = lvlText:GetParent() or UIParent
		local holder = CreateFrame("Frame", nil, parent)
		holder:SetAllPoints(lvlText)
		holder:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
		avgText = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		Frames.AverageText = avgText -- (para o teste)
		-- texto curto ("iLvl 43"); a explicação aparece ao passar o mouse
		local hit = CreateFrame("Frame", nil, holder)
		hit:SetAllPoints(avgText)
		hit:EnableMouse(true)
		hit:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:AddLine(L.SHEET_AVG_TITLE, 1, 0.82, 0)
			GameTooltip:AddLine(L.SHEET_AVG_DESC, 1, 1, 1, true)
			local a = avgText.all
			if a and avgText.avg and math.floor(a + 0.5) ~= math.floor(avgText.avg + 0.5) then
				GameTooltip:AddLine(L.SHEET_AVG_ALL:format(math.floor(a + 0.5)), 0.7, 0.7, 0.7, true)
			end
			GameTooltip:Show()
		end)
		hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
		avgText.hit = hit
	end
	local avg, all
	if on and GetAverageItemLevel then
		local ok, a, equipped = pcall(GetAverageItemLevel)
		local v = ok and (equipped or a)
		if type(v) == "number" and NS.Plain(v) and v > 0 then avg = v end
		if ok and type(a) == "number" and NS.Plain(a) then all = a end
	end
	avgText.avg, avgText.all = avg, all
	if not avg then
		avgText:Hide()
		avgText.hit:Hide()
		return
	end
	avgText.hit:Show()
	-- o texto do jogo é centralizado numa caixa de 220: começa depois dele
	local w = lvlText:GetStringWidth()
	if not (type(w) == "number" and NS.Plain(w)) then w = 120 end
	avgText:ClearAllPoints()
	avgText:SetPoint("LEFT", lvlText, "CENTER", w / 2 + 10, 0)
	avgText:SetText(("|cffbbbbbb%s|r %d"):format(L.SHEET_AVG, math.floor(avg + 0.5)))
	avgText:Show()
end

function Frames.UpdateItemLevels()
	if not NS.db then return end
	local on = F().itemLevels ~= false
	UpdateAverage(on)
	for _, name in ipairs(ILVL_SLOTS) do
		local t = SlotText(name)
		if t then
			local lvl
			if on then
				local okS, slot = pcall(GetInventorySlotInfo, name .. "Slot")
				if okS and type(slot) == "number" then
					lvl = ItemLevelOf(GetInventoryItemLink("player", slot))
					if lvl then
						t:SetTextColor(QualityColor(GetInventoryItemQuality("player", slot)))
					end
				end
			end
			t:SetText(lvl and tostring(lvl) or "")
			t:SetShown(lvl ~= nil)
		end
	end
end

-- atualiza ao trocar item, ao abrir a ficha e quando o jogo termina de
-- carregar os dados de um item
local ilvlEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "GET_ITEM_INFO_RECEIVED" }) do
	pcall(ilvlEv.RegisterEvent, ilvlEv, e)
end
local ilvlHooked = false
ilvlEv:SetScript("OnEvent", function(_, event)
	if not NS.db then return end
	if not ilvlHooked and _G.CharacterFrame then
		ilvlHooked = true
		CharacterFrame:HookScript("OnShow", function() Frames.UpdateItemLevels() end)
	end
	-- (os dados de item chegam aos montes: só refaz com a ficha aberta)
	if event == "GET_ITEM_INFO_RECEIVED" and not (_G.CharacterFrame and CharacterFrame:IsShown()) then return end
	Frames.UpdateItemLevels()
end)

------------------------------------------------------------------------
-- Janela de inspeção do jogo: o mesmo da sua ficha (nível de cada item no
-- canto, na cor da qualidade, e a média no alto) e um botão "Atributos":
-- a vida e a mana da pessoa e a soma do que os itens dela dão (o jogo só
-- mostra os atributos completos do SEU personagem).
------------------------------------------------------------------------
NS.DEFAULTS.frames.inspStats = false -- o painel de atributos fica aberto?
local inspTexts, inspAvg, inspPanel, inspBtn = {}, nil, nil, nil
Frames.InspectTexts = inspTexts -- (para o teste)

local function InspectUnit()
	local f = rawget(_G, "InspectFrame")
	return f and f:IsShown() and f.unit or nil
end

local function InspSlotText(name)
	local t = inspTexts[name]
	if t then return t end
	local btn = _G["Inspect" .. name .. "Slot"]
	if not btn then return nil end
	local over = CreateFrame("Frame", nil, btn)
	over:SetAllPoints()
	over:SetFrameLevel(btn:GetFrameLevel() + 4)
	t = over:CreateFontString(nil, "OVERLAY")
	t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
	t:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 2)
	t:SetJustifyH("RIGHT")
	inspTexts[name] = t
	return t
end

-- o que os itens dão, somado (força, intelecto, armadura, poder mágico...)
local STAT_ORDER = { "STR", "AGI", "STA", "INT", "SPI", "ARMOR", "AP", "SP", "HEAL", "CRIT", "HIT", "HASTE",
	"MASTERY", "VERS", "MP5", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKV" }
function Frames.InspectStats(unit)
	local up = NS.Upgrades
	local total = {}
	if not (unit and up and up.StatDiff) then return total end
	for _, name in ipairs(ILVL_SLOTS) do
		local okS, slot = pcall(GetInventorySlotInfo, name .. "Slot")
		local ok, link = pcall(GetInventoryItemLink, unit, okS and slot or 0)
		if ok and type(link) == "string" and NS.Plain(link) then
			for k, v in pairs(up.StatDiff(link, {}) or {}) do
				-- DPS: só o da arma principal (somar 2 armas + a de arremesso não é DPS de nada)
				if k ~= "DPS" or name == "MainHand" then total[k] = (total[k] or 0) + v end
			end
		end
	end
	return total
end

-- o painel, no jeito da aba "Atributos" das Melhorias: faixas por assunto
-- e colunas. "Comparar comigo" põe a sua coluna e a diferença ao lado.
NS.DEFAULTS.frames.inspCompare = false
local PANEL_PAD = 12

local function Num(v)
	v = math.floor(v + 0.5)
	if BreakUpLargeNumbers then
		local ok, t = pcall(BreakUpLargeNumbers, v)
		if ok and type(t) == "string" then return t end
	end
	return tostring(v)
end

-- outro nome da mesma pessoa em que fn(nome) devolve um número liberado
local SAME_TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
function Frames.SameUnitPlain(unit, fn)
	local tokens = {}
	for _, t in ipairs(SAME_TOKENS) do tokens[#tokens + 1] = t end
	for i = 1, 40 do tokens[#tokens + 1] = "raid" .. i end
	for _, t in ipairs(tokens) do
		if t ~= unit then
			local okS, same = pcall(UnitIsUnit, t, unit)
			if okS and same ~= nil and NS.Plain(same) and same == true then
				local ok, v = pcall(fn, t)
				if ok and type(v) == "number" and NS.Plain(v) and v > 0 then return v end
			end
		end
	end
	return nil
end

-- vida e mana (de verdade) + o que os itens dão
local function StatsOf(unit)
	local st = Frames.InspectStats(unit)
	-- o efeito dos atributos dos itens, pela regra da classe da pessoa:
	-- força/agilidade viram poder de ataque, agilidade vira armadura
	local up = NS.Upgrades
	if up and up.Derive then
		local okC, _, cls = pcall(UnitClass, unit)
		cls = okC and NS.Plain(cls) and cls or nil
		local copy = {}
		for k, v in pairs(st) do copy[k] = v end
		pcall(up.Derive, copy, cls)
		for _, k in ipairs({ "AP", "ARMOR" }) do
			if copy[k] and math.abs(copy[k]) >= 0.5 then st[k] = copy[k] end
		end
	end
	-- vida de outra pessoa pode vir "secreta": dá para escrever, não para fazer
	-- conta. A mesma pessoa pode ter outro nome (alvo, grupo1, foco...) em que
	-- o número vem liberado: tenta esses antes.
	local okH, hp = pcall(UnitHealthMax, unit)
	if okH and hp ~= nil and not NS.Plain(hp) then
		local alt = Frames.SameUnitPlain(unit, UnitHealthMax)
		if alt then hp = alt end
	end
	if okH and hp ~= nil then
		if not NS.Plain(hp) then st.HP_secret = hp
		elseif type(hp) == "number" and hp > 0 then st.HP = hp end
	end
	-- mana só de quem usa mana (ladino e guerreiro: sem linha de mana)
	local okP, ptype = pcall(UnitPowerType, unit)
	local usesMana = not (okP and NS.Plain(ptype) and type(ptype) == "number" and ptype ~= 0)
	local okM, mana = pcall(UnitPowerMax, unit, 0)
	if usesMana and okM and mana ~= nil and not NS.Plain(mana) then
		local alt = Frames.SameUnitPlain(unit, function(u) return UnitPowerMax(u, 0) end)
		if alt then mana = alt end
	end
	if usesMana and okM and mana ~= nil then
		if not NS.Plain(mana) then st.MANA_secret = mana
		elseif type(mana) == "number" and mana > 0 then st.MANA = mana end
	end
	return st
end

-- escreve um número que pode ser secreto (o jogo deixa só mostrar)
local function SetSecretNum(fs, v)
	if pcall(function() fs:SetText(BreakUpLargeNumbers(v)) end) then return end
	if pcall(fs.SetText, fs, v) then return end
	fs:SetText("?")
end
Frames.InspectStatsFull = StatsOf

-- o total da SUA ficha (para a dica da linha: os números do painel são só dos itens)
local function Sheet(k)
	local function N(f, ...)
		if not f then return nil end
		local r = { pcall(f, ...) }
		if not r[1] then return nil end
		table.remove(r, 1)
		for _, v in ipairs(r) do if not NS.Plain(v) then return nil end end
		return r
	end
	local STAT = { STR = 1, AGI = 2, STA = 3, INT = 4, SPI = 5 }
	if STAT[k] then local r = N(UnitStat, "player", STAT[k]); return r and r[2] or (r and r[1]) end
	if k == "HP" then local r = N(UnitHealthMax, "player"); return r and r[1] end
	if k == "MANA" then local r = N(UnitPowerMax, "player", 0); return r and r[1] end
	if k == "AP" then
		local r = N(UnitAttackPower, "player")
		return r and ((r[1] or 0) + (r[2] or 0) + (r[3] or 0)) or nil
	end
	if k == "ARMOR" then local r = N(UnitArmor, "player"); return r and (r[2] or r[1]) end
	if k == "SP" then
		local best
		for school = 2, 7 do
			local r = N(rawget(_G, "GetSpellBonusDamage"), school)
			if r and r[1] and (not best or r[1] > best) then best = r[1] end
		end
		return best
	end
	if k == "HEAL" then local r = N(rawget(_G, "GetSpellBonusHealing")); return r and r[1] end
	if k == "DEF" then local r = N(rawget(_G, "UnitDefense"), "player"); return r and ((r[1] or 0) + (r[2] or 0)) or nil end
	return nil
end
Frames.SheetValue = Sheet

local function RowTip(self)
	local k = self.key
	if not k then return end
	local p = inspPanel
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText((k == "DPS" and L.INS_DPS) or L["UP_ST_" .. k] or k, 1, 0.82, 0.2)
	GameTooltip:AddDoubleLine(string.format(L.INS_TIP_THEM, p and p.who or "?"), self.them:GetText() or "", 0.85, 0.85, 0.85, 1, 1, 1)
	if F().inspCompare then
		GameTooltip:AddDoubleLine(L.INS_TIP_ME, self.me:GetText() or "", 0.85, 0.85, 0.85, 1, 1, 1)
	end
	local s = Sheet(k)
	if s then GameTooltip:AddDoubleLine(L.INS_TIP_SHEET, Num(s), 0.85, 0.85, 0.85, 1, 0.82, 0.2) end
	local note = L["INS_TIP_" .. k]
	GameTooltip:AddLine(note ~= ("INS_TIP_" .. k) and note or L.INS_TIP_ITEMS, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function InspRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(18)
	r:EnableMouse(true)
	r:SetScript("OnEnter", RowTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r.name = UI.Label(r, "", "GameFontNormalSmall", C.gold)
	r.name:SetPoint("LEFT", 8, 0)
	r.them = UI.Label(r, "", "GameFontHighlight")
	r.them:SetJustifyH("RIGHT")
	r.them:SetWidth(76)
	r.me = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.me:SetJustifyH("RIGHT")
	r.me:SetWidth(70)
	r.me:SetPoint("RIGHT", -66, 0)
	r.diff = UI.Label(r, "", "GameFontNormalSmall")
	r.diff:SetJustifyH("RIGHT")
	r.diff:SetWidth(58)
	r.diff:SetPoint("RIGHT", -4, 0)
	return r
end

local function InspHead(parent)
	local up = NS.Upgrades
	if up and up.StatHead then return up.StatHead(parent) end
	local h = CreateFrame("Frame", nil, parent)
	h:SetHeight(22)
	h.text = UI.Label(h, "", "GameFontNormal", C.gold)
	h.text:SetPoint("CENTER")
	return h
end

local SECTIONS_FALLBACK = {
	{ "", { "HP", "MANA", "STR", "AGI", "STA", "INT", "SPI", "AP", "SP", "HEAL", "CRIT", "HIT", "HASTE", "MASTERY",
		"VERS", "MP5", "ARMOR", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKV" } },
}

local function PaintInspPanel()
	local p = inspPanel
	local unit = InspectUnit()
	if not (p and unit) then return end
	local compare = F().inspCompare and true or false
	local okN, name = true, NS.FullName and NS.FullName(unit)
	if not name then okN, name = pcall(UnitName, unit) end
	name = (okN and NS.Plain(name) and name) or "?"
	p.title:SetText(string.format(L.INS_TITLE, name))
	p.who = name
	p.cmp.Update()
	p:SetWidth(compare and 330 or 260)
	local them = StatsOf(unit)
	local me = compare and StatsOf("player") or {}
	local up = NS.Upgrades
	local secs = up and up.STAT_SECTIONS or SECTIONS_FALLBACK
	local always = up and up.ALWAYS or {}
	-- colunas: pessoa | você | você tem
	local y = 82
	p.colThem:SetText(name)
	p.colThem:ClearAllPoints()
	p.colThem:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PANEL_PAD - (compare and 140 or 4), -y)
	p.colMe:SetShown(compare)
	p.colDiff:SetShown(compare)
	p.colMe:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PANEL_PAD - 66, -y)
	p.colDiff:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PANEL_PAD - 4, -y)
	y = y + 22
	local ri, hi, any, anySecret = 0, 0, false, false
	for _, sec in ipairs(secs) do
		local keys = {}
		for _, k in ipairs(sec[2]) do
			local a, b = them[k], me[k]
			if (a and (always[k] or math.abs(a) >= 0.5)) or them[k .. "_secret"] ~= nil
				or (compare and b and math.abs(b) >= 0.5) then
				keys[#keys + 1] = k
			end
		end
		if #keys > 0 then
			if sec[1] ~= "" then
				hi = hi + 1
				local h = p.heads[hi]
				if not h then h = InspHead(p); p.heads[hi] = h end
				h:ClearAllPoints()
				h:SetPoint("TOPLEFT", p, "TOPLEFT", PANEL_PAD, -y)
				h:SetPoint("RIGHT", p, "RIGHT", -PANEL_PAD, 0)
				h.text:SetText(sec[1])
				h:Show()
				y = y + 24
			end
			for _, k in ipairs(keys) do
				ri = ri + 1
				any = true
				local r = p.rows[ri]
				if not r then r = InspRow(p); p.rows[ri] = r end
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", p, "TOPLEFT", PANEL_PAD, -y)
				r:SetPoint("RIGHT", p, "RIGHT", -PANEL_PAD, 0)
				r.name:SetText((k == "DPS" and L.INS_DPS) or L["UP_ST_" .. k] or k)
				r.key = k
				local secret = them[k .. "_secret"]
				-- vida e mana que não existem para a pessoa: "—" (não 0)
				local unknown = (k == "HP" or k == "MANA") and them[k] == nil and secret == nil
				local a, b = them[k] or 0, me[k] or 0
				r.them:ClearAllPoints()
				r.them:SetPoint("RIGHT", r, "RIGHT", compare and -140 or -4, 0)
				if secret ~= nil then SetSecretNum(r.them, secret)
				elseif unknown then r.them:SetText("—")
				else r.them:SetText(Num(a)) end
				r.me:SetShown(compare)
				r.diff:SetShown(compare)
				if compare and secret ~= nil then
					-- número secreto: tenta "você − a pessoa" (o resultado também é
					-- secreto: dá para escrever, mas não para escolher a cor)
					r.me:SetText(me[k] and Num(b) or "—")
					r.me:SetTextColor(C.text[1], C.text[2], C.text[3])
					r.diff:SetTextColor(C.text[1], C.text[2], C.text[3])
					local okD, dv = pcall(function() return b - secret end)
					local shown = okD and dv ~= nil and (pcall(function() r.diff:SetText(string.format("(%+d)", dv)) end)
						or pcall(r.diff.SetText, r.diff, dv))
					if not shown then
						r.diff:SetText("—")
						r.diff:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
						anySecret = true
					end
				elseif compare and unknown then
					-- a pessoa não tem (ladino sem mana): só o seu
					r.me:SetText(me[k] and Num(b) or "—")
					r.me:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
					r.diff:SetText("—")
					r.diff:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
				elseif compare then
					local dv = b - a
					local upv, down = dv >= 0.5, dv <= -0.5
					local c = upv and { 0.35, 0.95, 0.35 } or down and { 1, 0.38, 0.38 } or C.muted
					r.me:SetText(Num(b))
					r.me:SetTextColor(c[1], c[2], c[3])
					r.diff:SetText((upv or down) and ("(" .. (upv and "+" or "") .. Num(dv) .. ")") or "=")
					r.diff:SetTextColor(c[1], c[2], c[3])
				end
				r:Show()
				y = y + 18
			end
			y = y + 4
		end
	end
	for i = ri + 1, #p.rows do p.rows[i]:Hide() end
	for i = hi + 1, #p.heads do p.heads[i]:Hide() end
	p.none:SetShown(not any)
	p.none:ClearAllPoints()
	p.none:SetPoint("TOPLEFT", p, "TOPLEFT", PANEL_PAD + 6, -y)
	if not any then y = y + 20 end
	p.foot:ClearAllPoints()
	p.foot:SetPoint("TOPLEFT", p, "TOPLEFT", PANEL_PAD, -y - 4)
	p.foot:SetPoint("RIGHT", p, "RIGHT", -PANEL_PAD, 0)
	p.foot:SetText(compare and (L.INS_FOOT_CMP .. (anySecret and ("\n" .. L.INS_FOOT_VS) or "")) or L.INS_FOOT)
	-- altura: o que foi desenhado + o rodapé inteiro (pode ter 2 a 4 linhas)
	local fh = p.foot:GetStringHeight()
	if not (type(fh) == "number" and NS.Plain(fh) and fh > 0) then fh = 40 end
	p:SetHeight(y + 4 + fh + PANEL_PAD + 6)
	Frames.InspectLines = {} -- (para o teste: "nome=valor[=você]")
	for i = 1, ri do
		local r = p.rows[i]
		Frames.InspectLines[i] = tostring(r.name:GetText()) .. "=" .. tostring(r.them:GetText())
			.. (compare and ("=" .. tostring(r.me:GetText()) .. "=" .. tostring(r.diff:GetText())) or "")
	end
end

-- a aba: embaixo das abas do lado direito da janela de inspeção
local function InspTabs(f)
	local up = NS.Upgrades
	local tabs = (up and up.SideTabs) and up.SideTabs(f) or {}
	table.sort(tabs, function(a, b) return (a:GetTop() or 0) > (b:GetTop() or 0) end)
	return tabs
end

local function PlaceInspPanel()
	local f = rawget(_G, "InspectFrame")
	if not (f and inspPanel) then return end
	local right = f:GetRight() or 0
	local far = right
	for _, t in ipairs(InspTabs(f)) do far = math.max(far, t:GetRight() or far) end
	if inspBtn and inspBtn:GetRight() then far = math.max(far, inspBtn:GetRight()) end
	inspPanel:ClearAllPoints()
	inspPanel:SetPoint("TOPLEFT", f, "TOPRIGHT", math.max(0, far - right) + 6, 0)
end

local function PlaceInspTab()
	local f = rawget(_G, "InspectFrame")
	if not (f and inspBtn) then return end
	local tabs = InspTabs(f)
	inspBtn:ClearAllPoints()
	local last = tabs[#tabs]
	if last then
		local gap = 4
		if #tabs >= 2 then
			local g = (tabs[#tabs - 1]:GetBottom() or 0) - (last:GetTop() or 0)
			if g >= 0 and g < 30 then gap = g end
		end
		local w, h = last:GetWidth(), last:GetHeight()
		if w and w > 10 then inspBtn:SetSize(w, h) end
		inspBtn:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -gap)
		-- copia o desenho da aba do jogo (fundo e moldura), com o nosso ícone
		local up = NS.Upgrades
		if up and up.SkinTab then pcall(up.SkinTab, last, inspBtn) end
		if not inspBtn.skinRef and up and up.ArtBox then
			local ok, art = pcall(up.ArtBox, last)
			inspBtn.plain:ClearAllPoints()
			if ok and art then
				inspBtn.plain:SetPoint("TOPLEFT", inspBtn, "TOPLEFT", art[1], art[2])
				inspBtn.plain:SetPoint("BOTTOMRIGHT", inspBtn, "TOPLEFT", art[3], art[4])
			else
				inspBtn.plain:SetAllPoints()
			end
		end
	else
		inspBtn:SetSize(40, 40)
		inspBtn:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -60)
	end
	PlaceInspPanel()
end
Frames.PlaceInspectTab = PlaceInspTab

local function BuildInspect()
	local f = rawget(_G, "InspectFrame")
	if not f or inspBtn then return end
	-- a aba "Atributos" (como as do jogo, embaixo delas)
	inspBtn = CreateFrame("Button", "EngenhocaInspectTab", f)
	Frames.InspectButton = inspBtn -- (para o teste)
	inspBtn:SetSize(40, 40)
	inspBtn.plain = CreateFrame("Frame", nil, inspBtn)
	inspBtn.plain:SetAllPoints()
	UI.Box(inspBtn.plain, C.gold, { 0, 0, 0, 0.9 })
	inspBtn.icon = inspBtn:CreateTexture(nil, "ARTWORK", nil, 7)
	inspBtn.icon:SetPoint("TOPLEFT", 4, -4)
	inspBtn.icon:SetPoint("BOTTOMRIGHT", -4, 4)
	inspBtn.icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
	inspBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	inspBtn.hl = inspBtn:CreateTexture(nil, "OVERLAY", nil, 6)
	inspBtn.hl:SetAllPoints(inspBtn.icon)
	inspBtn.hl:SetColorTexture(1, 1, 1, 0.15)
	inspBtn.hl:Hide()
	inspBtn.sel = inspBtn:CreateTexture(nil, "OVERLAY", nil, 7)
	inspBtn.sel:SetAllPoints(inspBtn.icon)
	inspBtn.sel:SetColorTexture(1, 0.82, 0.2, 0.18)
	inspBtn.sel:Hide()
	inspBtn:SetScript("OnClick", function()
		F().inspStats = not F().inspStats
		Frames.UpdateInspect()
	end)
	inspBtn:SetScript("OnEnter", function(self)
		self.hl:Show()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.INS_STATS, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.INS_STATS_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	inspBtn:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	-- o painel, à direita (depois das abas)
	local p = CreateFrame("Frame", "EngenhocaInspectStats", f)
	inspPanel = p
	p:SetSize(260, 300)
	p:SetFrameStrata("HIGH")
	p:EnableMouse(true)
	p:SetClampedToScreen(true)
	UI.Box(p, C.line, { 0.05, 0.045, 0.04, 0.97 })
	p.title = UI.Label(p, "", "GameFontNormalLarge", C.gold)
	p.title:SetPoint("TOPLEFT", PANEL_PAD + 2, -PANEL_PAD)
	p.title:SetPoint("RIGHT", p, "RIGHT", -34, 0)
	p.title:SetWordWrap(false)
	p.sub = UI.Label(p, L.INS_FROM_ITEMS, "GameFontHighlightSmall", C.muted)
	p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -3)
	local close = UI.CloseButton(p, 20)
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function() F().inspStats = false; Frames.UpdateInspect() end)
	-- comparar comigo: caixinha na linha das colunas (é nelas que muda)
	local cmp = UI.Check(p, L.INS_CMP, function() return F().inspCompare end, function(v)
		F().inspCompare = v and true or false
		PaintInspPanel()
		PlaceInspPanel()
	end)
	cmp:SetWidth(150)
	cmp:SetPoint("TOPLEFT", PANEL_PAD + 2, -52)
	cmp:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.INS_CMP, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.INS_CMP_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	cmp:HookScript("OnLeave", function() GameTooltip:Hide() end)
	p.cmp = cmp
	p.colThem = UI.Label(p, "", "GameFontDisableSmall", C.muted)
	p.colThem:SetJustifyH("RIGHT")
	p.colThem:SetWidth(76)
	p.colThem:SetWordWrap(false)
	p.colMe = UI.Label(p, L.INS_YOU, "GameFontDisableSmall", C.muted)
	p.colMe:SetJustifyH("RIGHT")
	p.colDiff = UI.Label(p, L.INS_DIFF, "GameFontDisableSmall", C.muted)
	p.colDiff:SetJustifyH("RIGHT")
	p.none = UI.Label(p, L.INS_NONE, "GameFontHighlightSmall", C.muted)
	p.foot = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	p.foot:SetSpacing(2)
	p.rows, p.heads = {}, {}
	p:Hide()
	f:HookScript("OnShow", function()
		-- sempre começa fechado (e sem comparar): abre só pela aba, quando a pessoa quer
		if NS.db then F().inspStats = false; F().inspCompare = false end
		Frames.UpdateInspect()
		PlaceInspTab()
		if C_Timer and C_Timer.After then
			-- as abas do jogo só se arrumam logo depois da janela abrir
			C_Timer.After(0, PlaceInspTab)
			C_Timer.After(0.3, PlaceInspTab)
		end
	end)
	f:HookScript("OnHide", function() if inspPanel then inspPanel:Hide() end end)
	PlaceInspTab()
end

function Frames.UpdateInspect()
	if not NS.db then return end
	BuildInspect()
	local unit = InspectUnit()
	if not unit then return end
	local on = F().itemLevels ~= false
	local sum, n, twoHand, offHas, mainLvl = 0, 0, false, false, nil
	for _, name in ipairs(ILVL_SLOTS) do
		local t = InspSlotText(name)
		local okS, slot = pcall(GetInventorySlotInfo, name .. "Slot")
		local ok, link = pcall(GetInventoryItemLink, unit, okS and slot or 0)
		link = ok and NS.Plain(link) and link or nil
		local lvl = ItemLevelOf(link)
		if t then
			t:SetText((on and lvl) and tostring(lvl) or "")
			t:SetShown(on and lvl ~= nil)
			if lvl then
				local okQ, q = pcall(GetInventoryItemQuality, unit, okS and slot or 0)
				t:SetTextColor(QualityColor(okQ and q or nil))
			end
		end
		if lvl then sum, n = sum + lvl, n + 1 end
		if name == "MainHand" and link then
			mainLvl = lvl
			local inst = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
			local okI, _, _, _, loc = pcall(inst or function() end, link)
			twoHand = okI and loc == "INVTYPE_2HWEAPON"
		end
		if name == "SecondaryHand" and lvl then offHas = true end
	end
	if twoHand and not offHas and mainLvl then sum, n = sum + mainLvl, n + 1 end -- (duas mãos conta duas vezes, como o jogo)
	local avg
	local P = C_PaperDollInfo
	if P and P.GetInspectItemLevel then
		local okA, a = pcall(P.GetInspectItemLevel, unit)
		if okA and type(a) == "number" and NS.Plain(a) and a > 0 then avg = a end
	end
	avg = avg or (n > 0 and sum / n or nil)
	-- a média, depois de "Paladino Nível 60"
	local lvlText = rawget(_G, "InspectLevelText")
	if lvlText then
		if not inspAvg then
			local parent = lvlText:GetParent() or UIParent
			local holder = CreateFrame("Frame", nil, parent)
			holder:SetAllPoints(lvlText)
			holder:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
			inspAvg = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			Frames.InspectAverage = inspAvg -- (para o teste)
		end
		local w = lvlText:GetStringWidth()
		if not (type(w) == "number" and NS.Plain(w)) then w = 120 end
		inspAvg:ClearAllPoints()
		inspAvg:SetPoint("LEFT", lvlText, "CENTER", w / 2 + 10, 0)
		inspAvg:SetText(avg and ("|cffbbbbbb%s|r %d"):format(L.SHEET_AVG, math.floor(avg + 0.5)) or "")
		inspAvg:SetShown(on and avg ~= nil)
	end
	if inspPanel then
		inspPanel:SetShown(F().inspStats and true or false)
		if F().inspStats then
			PaintInspPanel()
			PlaceInspPanel()
		end
	end
	if inspBtn then inspBtn.sel:SetShown(F().inspStats and true or false) end
end

-- a janela de inspeção só existe depois que o jogo carrega o pedaço dela
local inspEv = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "INSPECT_READY", "UNIT_INVENTORY_CHANGED" }) do
	pcall(inspEv.RegisterEvent, inspEv, e)
end
inspEv:SetScript("OnEvent", function(_, event, a)
	if not NS.db then return end
	if event == "ADDON_LOADED" and a ~= "Blizzard_InspectUI" then return end
	if rawget(_G, "InspectFrame") then
		BuildInspect()
		-- (os dados chegam um pouco depois: confere de novo)
		if InspectUnit() then
			Frames.UpdateInspect()
			if C_Timer and C_Timer.After then C_Timer.After(0.5, Frames.UpdateInspect) end
		end
	end
end)

------------------------------------------------------------------------
-- Início e eventos
------------------------------------------------------------------------
function Frames.Apply()
	Frames.ApplyColors()
	Frames.ApplyWidget()
	HookPos()
	Frames.PlacePos()
	Frames.ApplyPlates()
end

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	HookColors()
	Frames.Apply()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
	"PLAYER_REGEN_ENABLED", "NAME_PLATE_UNIT_ADDED", "GROUP_ROSTER_UPDATE", "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" }) do
	pcall(ev.RegisterEvent, ev, e)
end
do
	local function PartyUnitEv(u1, u2)
		local pf = CreateFrame("Frame")
		for _, e in ipairs({ "UNIT_CONNECTION", "UNIT_NAME_UPDATE" }) do
			if not (pf.RegisterUnitEvent and pcall(pf.RegisterUnitEvent, pf, e, u1, u2)) then
				pcall(pf.RegisterEvent, pf, e)
			end
		end
		pf:SetScript("OnEvent", function(_, _, unit)
			if not (NS.db and colorHooks) then return end
			if type(unit) == "string" and not (issecretvalue and issecretvalue(unit)) and unit:find("^party") then pcall(ApplyParty) end
		end)
	end
	PartyUnitEv("party1", "party2")
	PartyUnitEv("party3", "party4")
end
ev:SetScript("OnEvent", function(_, event, unit)
	if not (NS.db and colorHooks) then return end
	if event == "NAME_PLATE_UNIT_ADDED" then
		Frames.PlateAdded(unit)
		return
	end
	if event == "GROUP_ROSTER_UPDATE" or event == "PARTY_MEMBER_ENABLE" or event == "PARTY_MEMBER_DISABLE" then
		ApplyParty()
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		if posPending then
			if F().pos.on then Frames.PlacePos() else Frames.ResetPos() end
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		Frames.Apply()
	elseif event == "PLAYER_UPDATE_RESTING" then
		RestGlow()
	elseif event == "PLAYER_TARGET_CHANGED" then
		if TargetFrame then ApplyTarget(TargetFrame) end
	elseif event == "PLAYER_FOCUS_CHANGED" then
		if FocusFrame then ApplyTarget(FocusFrame) end
	end
end)

-- onde a barra do topo está na tela (0..1, de cima para baixo), para o exemplo
function Frames.WidgetSpot()
	local f = (active and holder) or Widget()
	local x, y
	if f and f.GetCenter then x, y = f:GetCenter() end
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	if not (x and y and w and h and w > 0 and h > 0) then return 0.5, 0.06 end
	local fs, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
	return x * fs / us / w, 1 - y * fs / us / h
end

------------------------------------------------------------------------
-- Exemplos da aba Quadros
------------------------------------------------------------------------
local DEFAULT_RING = { 0.55, 0.50, 0.40 }
local DEFAULT_NAME = { 0.16, 0.15, 0.14 }

-- quadro em miniatura: foto redonda com aro, faixa do nome, vida e mana
local function MiniFrame(p, y, class, name)
	local f = CreateFrame("Frame", nil, p)
	f:SetSize(NS.PREV_W - 20, 44)
	f:SetPoint("TOP", 0, y)
	f.ring = f:CreateTexture(nil, "ARTWORK")
	f.ring:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
	f.ring:SetSize(44, 44)
	f.ring:SetPoint("LEFT", 0, 0)
	f.photo = f:CreateTexture(nil, "ARTWORK", nil, 1)
	f.photo:SetSize(36, 36)
	f.photo:SetPoint("CENTER", f.ring, "CENTER")
	UI.ClassIcon(f.photo, class)
	f.nameBg = UI.Tex(f, "ARTWORK")
	f.nameBg:SetPoint("TOPLEFT", f.ring, "TOPRIGHT", 4, -4)
	f.nameBg:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.nameBg:SetHeight(13)
	f.name = UI.Label(f, name, "GameFontHighlightSmall", C.white)
	f.name:SetPoint("LEFT", f.nameBg, "LEFT", 4, 0)
	local hp = UI.Tex(f, "ARTWORK", { 0.10, 0.75, 0.15 })
	hp:SetPoint("TOPLEFT", f.nameBg, "BOTTOMLEFT", 0, -2)
	hp:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	hp:SetHeight(10)
	f.hp = hp
	local mp = UI.Tex(f, "ARTWORK", { 0.15, 0.35, 0.95 })
	mp:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -2)
	mp:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	mp:SetHeight(6)
	f.Paint = function(col, nameOn, ringOn, hpOn)
		local n = nameOn and col or DEFAULT_NAME
		f.nameBg:SetVertexColor(n[1] * (nameOn and 0.8 or 1), n[2] * (nameOn and 0.8 or 1), n[3] * (nameOn and 0.8 or 1), 1)
		local r = ringOn and col or DEFAULT_RING
		f.ring:SetVertexColor(r[1], r[2], r[3], 1)
		local h = hpOn and col or { 0.10, 0.75, 0.15 }
		f.hp:SetVertexColor(h[1], h[2], h[3], 1)
	end
	return f
end

local function ColorOf(class)
	local list = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
	local c = list and list[class]
	return c and { c.r, c.g, c.b } or { 1, 1, 1 }
end

local function ColorsPreview(card)
	local p = UI.Preview(card)
	local _, mine = UnitClass("player")
	mine = mine or "WARRIOR"
	local other = mine == "MAGE" and "WARRIOR" or "MAGE"
	local ally = mine == "PALADIN" and "PRIEST" or "PALADIN"
	local you = UI.Label(p, L.PV_YOU, "GameFontHighlightSmall", C.muted)
	you:SetPoint("TOPRIGHT", -8, -5)
	local me = MiniFrame(p, -22, mine, UnitName("player") or "")
	local tgtLabel = UI.Label(p, L.PV_TARGET, "GameFontHighlightSmall", C.muted)
	tgtLabel:SetPoint("TOPLEFT", 10, -72)
	local tgt = MiniFrame(p, -86, other, L.PV_TARGET_NAME)
	local grpLabel = UI.Label(p, L.PV_PARTY, "GameFontHighlightSmall", C.muted)
	grpLabel:SetPoint("TOPLEFT", 10, -136)
	local grp = MiniFrame(p, -150, ally, L.PV_PARTY)
	UI.track[#UI.track + 1] = {
		Update = function()
			local f = F()
			me.Paint(ColorOf(mine), f.playerName, f.playerBorder)
			tgt.Paint(ColorOf(other), f.targetName, f.targetBorder)
			local pon = f.partyColor ~= false
			grp.Paint(ColorOf(ally), false, pon, pon)
		end,
	}
end
NS.Previews = NS.Previews or {}
NS.Previews.colors = ColorsPreview -- (o guia mostra o mesmo exemplo)

-- a sua tela em miniatura com a barra do topo no lugar dela
local function WidgetPreview(card)
	local p = UI.Preview(card)
	local scr = CreateFrame("Frame", nil, p)
	local sw = NS.PREV_W - 60
	local sh = math.floor(sw * 9 / 16)
	scr:SetSize(sw, sh)
	scr:SetPoint("TOP", 0, -20)
	UI.Box(scr, C.dim, { 0.10, 0.12, 0.10, 1 })
	local cap = UI.Label(scr, L.PV_SCREEN, "GameFontHighlightSmall", C.dim)
	cap:SetPoint("BOTTOMRIGHT", -4, 3)
	local bar = CreateFrame("Frame", nil, scr)
	bar:SetSize(34, 7)
	UI.Box(bar, C.gold, { 0.25, 0.75, 0.30, 0.8 })
	local t = 1
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		if t < 0.1 then return end
		t = 0
		local nx, ny = Frames.WidgetSpot()
		bar:ClearAllPoints()
		bar:SetPoint("CENTER", scr, "TOPLEFT", math.max(17, math.min(sw - 17, nx * sw)), -math.max(4, math.min(sh - 4, ny * sh)))
		bar:SetAlpha(F().widget and 1 or 0.35)
	end)
end

-- Exemplo: a tela em miniatura com o centro marcado e os dois quadros
-- (foto + barras), aproximando/afastando e subindo/descendo juntos.
local function PosPreview(card)
	local p = UI.Preview(card)
	local scr = CreateFrame("Frame", nil, p)
	local sw = NS.PREV_W - 88 -- (cabe no cartão baixo)
	local sh = math.floor(sw * 9 / 16)
	scr:SetSize(sw, sh)
	scr:SetPoint("TOP", 0, -18)
	UI.Box(scr, C.dim, { 0.10, 0.12, 0.10, 1 })
	local mid = UI.Tex(scr, "ARTWORK", { 1, 1, 1, 0.15 })
	mid:SetWidth(1)
	mid:SetPoint("TOP", 0, -2)
	mid:SetPoint("BOTTOM", 0, 2)
	local function Mini(left)
		local f = CreateFrame("Frame", nil, scr)
		f.bar = CreateFrame("Frame", nil, f)
		UI.Box(f.bar, C.line, { 0.2, 0.6, 0.25, 1 })
		f.face = CreateFrame("Frame", nil, f)
		UI.Box(f.face, C.gold, { 0.35, 0.3, 0.25, 1 })
		f.left = left
		return f
	end
	local me, tgt, foc = Mini(true), Mini(false), Mini(false)
	local t = 1
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		if t < 0.1 then return end
		t = 0
		local pos = F().pos
		local dist, y = pos.dist, pos.y
		if not pos.on then dist, y = Frames.CurrentPos() end
		local W = UIParent:GetWidth() or 1366
		local H = UIParent:GetHeight() or 768
		local k = sw / W
		local bw, bh, fs = math.max(10, 160 * k), math.max(4, 22 * k), math.max(7, 46 * k)
		for _, f in ipairs({ me, tgt }) do
			local sign = f.left and -1 or 1
			local edge = sw / 2 + sign * dist * k
			local cy = sh / 2 - (y * sh / H)
			cy = math.max(fs / 2 + 2, math.min(sh - fs / 2 - 2, cy))
			f.bar:SetSize(bw, bh)
			f.face:SetSize(fs, fs)
			f.bar:ClearAllPoints()
			f.face:ClearAllPoints()
			if f.left then
				f.bar:SetPoint("RIGHT", scr, "TOPLEFT", edge, -cy)
				f.face:SetPoint("RIGHT", f.bar, "LEFT", 1, 0)
			else
				f.bar:SetPoint("LEFT", scr, "TOPLEFT", edge, -cy)
				f.face:SetPoint("LEFT", f.bar, "RIGHT", -1, 0)
			end
		end
		-- foco: menor, no mesmo lugar em relação ao alvo
		local fx, fy = pos.fx, pos.fy
		if not pos.on or fx == nil then fx, fy = Frames.FocusOffset() end
		foc.bar:SetSize(bw * 0.7, bh * 0.8)
		foc.face:SetSize(fs * 0.7, fs * 0.7)
		foc.bar:ClearAllPoints()
		foc.face:ClearAllPoints()
		local tw = bw + fs -- largura do alvo no desenho
		local fw = (bw + fs) * 0.7
		local tcx = sw / 2 + dist * k + tw / 2
		local fcx = math.min(sw - 2, tcx + fx * k + fw / 2) - fw
		local fcy = math.max(fs / 2, math.min(sh - fs / 2, sh / 2 - (y * sh / H) - fy * sh / H))
		foc.bar:SetPoint("LEFT", scr, "TOPLEFT", fcx, -fcy)
		foc.face:SetPoint("LEFT", foc.bar, "RIGHT", -1, 0)
	end)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOP", scr, "BOTTOM", 0, -6)
	info:SetWidth(NS.PREV_W - 12)
	UI.track[#UI.track + 1] = {
		Update = function() info:SetText(F().pos.on and L.UP_OURS or L.UP_NATIVE) end,
	}
end

------------------------------------------------------------------------
-- Aba Quadros
------------------------------------------------------------------------
local function Opt(key)
	return function() return NS.db.frames[key] end,
		function(v)
			NS.db.frames[key] = v and true or false
			Frames.Apply()
			NS.Refresh()
		end
end

------------------------------------------------------------------------
-- Aba Placas (dentro de Quadros): exemplo de uma placa de monstro com os
-- buffs subindo para cima do nome e os debuffs descendo para baixo
------------------------------------------------------------------------
local function NpScale()
	local v = C_CVar and C_CVar.GetCVar and tonumber(C_CVar.GetCVar("nameplateAuraScale"))
	return v or 1
end

local function CountdownOff()
	return C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("countdownForCooldowns") == "0"
end

-- modo das placas: "game" (o jogo, sem mexer) | "split" (as do jogo,
-- arrumadas) | "tio" (as da Engenhoca). Guarda nos campos de sempre.
local function NpMode()
	if not F().npSplit then return "game" end
	return F().npKind == "tio" and "tio" or "split"
end

-- muda qualquer opção da aba: placas do jogo e as da Engenhoca se refazem
local function PlatesChanged()
	if NS.Placas then NS.Placas.Apply() end
	Frames.ApplyPlates()
	if NS.Missoes and NS.Missoes.RefreshAll then NS.Missoes.RefreshAll() end
	NS.Refresh()
end

local function SetNpMode(m)
	F().npSplit = m ~= "game"
	F().npKind = m == "tio" and "tio" or "game"
	PlatesChanged()
end

-- o visual volta ao padrão (a escolha da placa fica)
local NP_LOOK = { "npAlign", "npTime", "npIconScale", "npWidth", "npHeight", "npBuffs", "npHpText", "npHpPos" }
local function ResetPlatesLook()
	local def = NS.DEFAULTS.frames
	for _, k in ipairs(NP_LOOK) do F()[k] = def[k] end
	if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "nameplateAuraScale", "1") end
	PlatesChanged()
end

------------------------------------------------------------------------
-- Placa de mentira: a placa inteira do modo escolhido (nome, vida,
-- lançamento, buffs, debuffs, caveira e ícone de missão), nos lugares e
-- tamanhos escolhidos. Serve ao exemplo (pequena) e ao "Testar na tela"
-- (no tamanho de verdade).
------------------------------------------------------------------------
local MOCK_RAID = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local MOCK_KILL = "Interface\\Icons\\Ability_DualWield"
local function NewPlateMock(parent)
	local m = CreateFrame("Frame", nil, parent)
	m:SetSize(10, 10)
	m.name = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.name:SetWordWrap(false)
	m.bar = CreateFrame("StatusBar", nil, m)
	m.bar:SetStatusBarTexture(NS.FLAT)
	m.bar:SetMinMaxValues(0, 1)
	m.bar:SetValue(0.62)
	m.bar:SetStatusBarColor(0.80, 0.12, 0.10)
	UI.Box(m.bar, { 0, 0, 0, 1 }, { 0.18, 0.03, 0.03, 0.92 })
	m.pct = m.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.cast = CreateFrame("StatusBar", nil, m)
	m.cast:SetStatusBarTexture(NS.FLAT)
	m.cast:SetMinMaxValues(0, 1)
	m.cast:SetValue(0.55)
	m.cast:SetStatusBarColor(1, 0.62, 0.12)
	UI.Box(m.cast, { 0, 0, 0, 1 }, { 0.05, 0.05, 0.06, 0.92 })
	m.castText = m.cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.castText:SetPoint("LEFT", 3, 0)
	m.raid = m:CreateTexture(nil, "OVERLAY")
	m.raid:SetTexture(MOCK_RAID)
	m.raid:SetTexCoord(0.75, 1, 0.25, 0.5) -- caveira
	m.quest = CreateFrame("Frame", nil, m)
	UI.Box(m.quest, { 0, 0, 0, 1 }, { 0, 0, 0, 1 })
	m.quest.icon = m.quest:CreateTexture(nil, "ARTWORK")
	m.quest.icon:SetPoint("TOPLEFT", 1, -1)
	m.quest.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	m.quest.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	m.quest.icon:SetTexture(MOCK_KILL)
	m.quest.text = m.quest:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	m.quest.text:SetText("3/8")
	local function Icon(tex, edge)
		local b = CreateFrame("Frame", nil, m)
		UI.Box(b, edge, { 0, 0, 0, 1 })
		local t = b:CreateTexture(nil, "ARTWORK")
		t:SetPoint("TOPLEFT", 1, -1)
		t:SetPoint("BOTTOMRIGHT", -1, 1)
		t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		t:SetTexture(tex)
		b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		b.num:SetPoint("CENTER")
		return b
	end
	m.buffs = {
		Icon("Interface\\Icons\\Spell_Holy_PowerWordShield", { 0.3, 0.8, 0.3 }),
		Icon("Interface\\Icons\\Ability_Warrior_BattleShout", { 0.3, 0.8, 0.3 }),
		Icon("Interface\\Icons\\Ability_Mount_RidingHorse", { 0.3, 0.8, 0.3 }),
	}
	m.buffs[1].num:SetText("8")
	m.buffs[2].num:SetText("2m")
	m.debuffs = {
		Icon("Interface\\Icons\\Spell_Fire_FlameShock", { 0.9, 0.2, 0.2 }),
		Icon("Interface\\Icons\\Spell_Nature_Cyclone", { 0.9, 0.2, 0.2 }),
		Icon("Interface\\Icons\\Ability_Warrior_Sunder", { 0.9, 0.2, 0.2 }),
	}
	m.debuffs[1].num:SetText("12")
	m.debuffs[2].num:SetText("5")
	m.debuffs[3].num:SetText("21")

	-- desenha tudo do jeito escolhido; k = escala (exemplo pequeno / tela)
	function m:Draw(k)
		local f = F()
		local mode = NpMode()
		local tio = mode == "tio"
		local W = tio and math.max(60, math.min(260, tonumber(f.npWidth) or 140)) or 130
		local H = tio and math.max(6, math.min(30, tonumber(f.npHeight) or 12)) or 10
		W, H = W * k, H * k
		self:SetSize(W, H)
		self.bar:ClearAllPoints()
		self.bar:SetPoint("CENTER", self, "CENTER", 0, 0)
		self.bar:SetSize(W, H)
		-- nome (com o nível na nossa)
		self.name:SetText(tio and ("|cffffd21a42|r " .. L.NP_PV_NAME) or L.NP_PV_NAME)
		self.name:ClearAllPoints()
		self.name:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", 0, 3 * k)
		-- texto da vida (só na nossa)
		local hpMode, hpPos = f.npHpText or "pct", f.npHpPos or "right"
		local txt = hpMode == "pct" and "62%" or hpMode == "value" and "1,6 mil" or hpMode == "both" and "1,6 mil · 62%" or ""
		self.pct:SetText(txt)
		self.pct:SetShown(tio)
		self.pct:ClearAllPoints()
		if hpPos == "above" then
			self.pct:SetPoint("BOTTOMRIGHT", self.bar, "TOPRIGHT", 0, 3 * k)
		elseif hpPos == "center" then
			self.pct:SetPoint("CENTER", self.bar, "CENTER", 0, 0)
		else
			self.pct:SetPoint("RIGHT", self.bar, "RIGHT", -3, 0)
		end
		-- lançamento logo abaixo da vida (o lugar fica reservado)
		local castH = math.max(5, math.floor(H * 0.8))
		self.cast:ClearAllPoints()
		self.cast:SetPoint("TOPLEFT", self.bar, "BOTTOMLEFT", 0, -2 * k)
		self.cast:SetSize(W, castH)
		self.castText:SetText(L.NP_PV_CAST)
		-- auras
		local s = math.floor(14 * k * math.max(0.5, math.min(2.5, NpScale())) + 0.5)
		local align = f.npAlign or "right"
		local function Row(list, n, top)
			local w = n * s + (n - 1) * 2
			for i, b in ipairs(list) do
				b:SetSize(s, s)
				b.num:SetShown(f.npTime ~= false)
				b:ClearAllPoints()
				b:SetShown(i <= n)
				local x = (i - 1) * (s + 2)
				if mode == "game" then
					-- jeito do jogo: debuffs acima do nome, buffs ao lado da barra
					if top then
						b:SetPoint("RIGHT", self.bar, "LEFT", -3 - x, 0)
					else
						b:SetPoint("BOTTOMLEFT", self.name, "TOPLEFT", x, 3 * k)
					end
				else
					local dx = align == "left" and 0 or (align == "center" and (W - w) / 2 or W - w)
					if top then
						b:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", dx + x, 16 * k)
					else
						b:SetPoint("TOPLEFT", self.cast, "BOTTOMLEFT", dx + x, -3 * k)
					end
				end
			end
		end
		local nBuffs = (mode == "game") and 2 or ((tio and f.npBuffs == "all") and 3 or 2)
		Row(self.buffs, nBuffs, true)
		Row(self.debuffs, 3, false)
		-- caveira e ícone de missão (o mesmo tamanho; trocam de lado)
		local ik = math.max(0.6, math.min(2.5, tonumber(f.npIconScale) or 1))
		local q = NS.db.quests or {}
		local questOn = q.plateIcon ~= false
		local questLeft = (q.iconPos or "left") ~= "above"
		self.raid:SetSize(18 * ik * k, 18 * ik * k)
		self.raid:ClearAllPoints()
		local raidTop = questOn and questLeft and mode ~= "game"
		if raidTop then
			self.raid:SetPoint("BOTTOM", self.bar, "TOP", 0, 18 * k)
		else
			self.raid:SetPoint("RIGHT", self.bar, "LEFT", -4 * k - (mode == "game" and (s * 2 + 6) or 0), 0)
		end
		self.quest:SetShown(questOn)
		self.quest:SetSize(15 * ik * k, 15 * ik * k)
		self.quest:ClearAllPoints()
		self.quest.text:ClearAllPoints()
		if questLeft then
			local rel = raidTop and self.bar or self.raid
			self.quest:SetPoint("RIGHT", rel, "LEFT", -3 * k, 0)
			self.quest.text:SetPoint("RIGHT", self.quest, "LEFT", -2, 0)
		else
			self.quest:SetPoint("BOTTOMLEFT", self.name, "TOPLEFT", 0, 3 * k)
			self.quest.text:SetPoint("LEFT", self.quest, "RIGHT", 2, 0)
		end
	end
	return m
end

-- Exemplo (um só, alto, ao lado de tudo): a placa inteira do modo
-- escolhido, ANIMADA: a vida sobe e desce, o lançamento enche e os números
-- das auras contam. Muda junto com cada opção.
local function PlatePreview(card)
	local p = UI.Preview(card)
	local m = NewPlateMock(p)
	m:SetPoint("CENTER", p, "CENTER", 12, 12)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 12)
	info:SetWidth(NS.PREV_W - 16)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		local f = F()
		local mode = NpMode()
		local w = mode == "tio" and math.max(60, math.min(260, tonumber(f.npWidth) or 140)) or 130
		m:Draw(math.min(1, 130 / w))
		-- vida: desce até 30% e volta
		local hp = 0.65 + 0.35 * math.cos(t * 0.8)
		m.bar:SetValue(hp)
		local pct = math.floor(hp * 100 + 0.5) .. "%"
		local value = string.format("%.1f mil", 2.6 * hp):gsub("%.", ",")
		local mo = f.npHpText or "pct"
		m.pct:SetText(mo == "pct" and pct or mo == "value" and value or mo == "both" and (value .. " · " .. pct) or "")
		-- lançamento: enche em 2,5 s, para 1 s
		local c = t % 3.5
		m.cast:SetShown(c < 2.5)
		m.cast:SetValue(math.min(1, c / 2.5))
		-- tempo das auras contando
		if f.npTime ~= false then
			local sec = 12 - math.floor(t % 12)
			m.debuffs[1].num:SetText(tostring(sec))
			m.debuffs[2].num:SetText(tostring(math.max(1, sec - 7)))
			m.buffs[1].num:SetText(tostring(math.max(1, 8 - math.floor(t % 8))))
		end
		info:SetText(mode == "tio" and L.NP_PV_TIO or (mode == "split" and L.NP_PV_ON or L.NP_PV_OFF))
	end)
end

-- rótulo à esquerda com dica ao passar o mouse (a explicação fica aqui,
-- não em texto solto no cartão)
local function TipLabel(parent, text, tip)
	local l = UI.Label(parent, text, "GameFontHighlightSmall", C.muted)
	if tip then
		local hit = CreateFrame("Frame", nil, parent)
		hit:SetAllPoints(l)
		hit:EnableMouse(true)
		hit:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(text, 1, 0.82, 0)
			GameTooltip:AddLine(l.tipText or tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
		l.hit = hit
	end
	return l
end
UI.TipLabel = TipLabel

NS.AddPage({
	key = "plates", order = 10.5, title = L.NP_TAB, sub = L.NP_SUB, group = "frames", short = L.NP_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", desc = L.NP_DESC,
	build = function(body)
		-- Um cartão só, com o exemplo alto à direita. À esquerda, três blocos
		-- com título: Placa -> Auras -> Barra da Engenhoca (este só aparece com
		-- "Da Engenhoca"). As linhas que não valem somem e as de baixo sobem.
		local card = NS.CardAt(body, L.SEC_NP, 0, 464)
		local list = {}
		local function Add(frame, h, shown)
			list[#list + 1] = { f = frame, h = h, shown = shown }
		end
		local function Layout()
			local y = -34
			for _, r in ipairs(list) do
				local on = r.shown == nil or r.shown()
				r.f:SetShown(on)
				if on then
					r.f:ClearAllPoints()
					r.f:SetPoint("TOPLEFT", card, "TOPLEFT", 14, y)
					r.f:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
					y = y - r.h
				end
			end
		end
		local function Section(text)
			local row = CreateFrame("Frame", nil, card)
			row:SetHeight(18)
			local l = UI.Label(row, text, "GameFontNormalSmall", C.gold)
			l:SetPoint("LEFT", 0, 0)
			local line = UI.Tex(row, "ARTWORK", C.line)
			line:SetHeight(1)
			line:SetPoint("LEFT", l, "RIGHT", 8, 0)
			line:SetPoint("RIGHT", row, "RIGHT", 0, 0)
			return row
		end
		local function ChipRow(label, tip, w, options, get, set)
			local row = CreateFrame("Frame", nil, card)
			row:SetHeight(26)
			TipLabel(row, label, tip):SetPoint("LEFT", 0, 0)
			UI.Chips(row, 76, 0, w, options, get, set)
			return row
		end
		local function Opt(key)
			return function() return F()[key] end, function(v)
				F()[key] = v
				PlatesChanged()
			end
		end
		local function Sliders(a, b)
			local row = CreateFrame("Frame", nil, card)
			row:SetHeight(44)
			a:SetParent(row)
			a:SetPoint("TOPLEFT", 0, 0)
			a:SetPoint("RIGHT", row, "CENTER", -10, 0)
			b:SetParent(row)
			b:SetPoint("TOPLEFT", row, "TOP", 10, 0)
			b:SetPoint("RIGHT", row, "RIGHT", 0, 0)
			return row
		end
		local notGame = function() return NpMode() ~= "game" end
		local isTio = function() return NpMode() == "tio" end

		-- Placa
		Add(Section(L.NP_SEC_PLATE), 20)
		Add(ChipRow(L.NP_KIND, L.NP_KIND_TIP, 112,
			{ { "game", L.NP_MODE_GAME }, { "split", L.NP_MODE_SPLIT }, { "tio", L.NP_MODE_TIO } },
			NpMode, SetNpMode), 30)
		local hintRow = CreateFrame("Frame", nil, card)
		hintRow:SetHeight(18)
		local hint = UI.Label(hintRow, "", "GameFontHighlightSmall", C.text)
		hint:SetPoint("LEFT", 0, 0)
		hint:SetPoint("RIGHT", hintRow, "RIGHT", 0, 0)
		hint:SetWordWrap(false)
		Add(hintRow, 26)

		-- Auras
		Add(Section(L.NP_SEC_AURAS), 20)
		local get, set = Opt("npAlign")
		Add(ChipRow(L.NP_ALIGN, L.NP_ALIGN_TIP, 96,
			{ { "left", L.NP_LEFT }, { "center", L.NP_CENTER }, { "right", L.NP_RIGHT } }, get, set), 30, notGame)
		get, set = Opt("npTime")
		Add(ChipRow(L.NP_TIME, L.NP_TIME_TIP, 96, { { true, L.NP_SHOW }, { false, L.NP_HIDE } }, get, set), 30, notGame)
		get, set = Opt("npBuffs")
		Add(ChipRow(L.NP_BUFFS, L.NP_TIO_HINT, 110,
			{ { "important", L.NP_BUFFS_IMP }, { "all", L.NP_BUFFS_ALL } }, get, set), 34, isTio)
		local s1 = UI.Slider(card, L.NP_SIZE, 50, 250, 10,
			function() return math.floor(NpScale() * 100 + 0.5) end,
			function(v)
				if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "nameplateAuraScale", tostring(v / 100)) end
				PlatesChanged()
			end,
			function(v) return v .. "%" end)
		local s2 = UI.Slider(card, L.NP_ISIZE, 60, 250, 10,
			function() return math.floor((tonumber(F().npIconScale) or 1) * 100 + 0.5) end,
			function(v)
				F().npIconScale = v / 100
				PlatesChanged()
			end,
			function(v) return v .. "%" end)
		Add(Sliders(s1, s2), 48)
		-- aviso: os números do tempo dependem de uma opção geral do jogo
		local cdRow = CreateFrame("Frame", nil, card)
		cdRow:SetHeight(26)
		local cdOn = UI.Button(cdRow, 100, 22, L.NP_CD_ON)
		cdOn:SetPoint("RIGHT", 0, 0)
		cdOn:SetScript("OnClick", function()
			if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "countdownForCooldowns", "1") end
			NS.Refresh()
		end)
		local cdNote = UI.Label(cdRow, L.NP_CD_OFF, "GameFontHighlightSmall", C.warn)
		cdNote:SetPoint("LEFT", 0, 0)
		cdNote:SetPoint("RIGHT", cdOn, "LEFT", -8, 0)
		Add(cdRow, 30, function() return notGame() and F().npTime ~= false and CountdownOff() end)

		-- Barra da Engenhoca (só com "Da Engenhoca")
		Add(Section(L.SEC_NP_TIO), 20, isTio)
		local function Dim(label, key, min, max)
			return UI.Slider(card, label, min, max, 2,
				function() return F()[key] end,
				function(v)
					F()[key] = v
					PlatesChanged()
				end,
				function(v) return v .. " px" end)
		end
		Add(Sliders(Dim(L.NP_WIDTH, "npWidth", 60, 260), Dim(L.NP_HEIGHT, "npHeight", 6, 30)), 48, isTio)
		get, set = Opt("npHpText")
		Add(ChipRow(L.NP_HP, nil, 72,
			{ { "pct", L.NP_HP_PCT }, { "value", L.NP_HP_VALUE }, { "both", L.NP_HP_BOTH }, { "none", L.NP_HP_NONE } },
			get, set), 30, isTio)
		get, set = Opt("npHpPos")
		Add(ChipRow(L.NP_HPPOS, nil, 96,
			{ { "right", L.NP_HPPOS_RIGHT }, { "center", L.NP_HPPOS_CENTER }, { "above", L.NP_HPPOS_ABOVE } },
			get, set), 30, isTio)

		-- voltar ao padrão (o visual; a escolha da placa fica)
		local reset = UI.Button(card, 150, 24, L.NP_RESET)
		reset:SetPoint("BOTTOMLEFT", 14, 12)
		reset:SetScript("OnClick", ResetPlatesLook)

		PlatePreview(card)
		UI.track[#UI.track + 1] = {
			Update = function()
				local mode = NpMode()
				hint:SetText(mode == "tio" and L.NP_MODE_TIO_DESC or (mode == "split" and L.NP_MODE_SPLIT_DESC or L.NP_MODE_GAME_DESC))
				Layout()
			end,
		}
	end,
})

-- grupo "Quadros" no menu lateral: Seus quadros | Placas
NS.AddGroup({ key = "frames", order = 10, title = L.GROUP_FRAMES, sub = L.GROUP_FRAMES_SUB,
	icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" })

NS.AddPage({
	key = "frames", order = 10.2, title = L.FRAMES_TAB, sub = L.FRAMES_SUB, group = "frames", short = L.FRAMES_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", desc = L.FRAMES_DESC,
	build = function(body)
		-- estilo dos quadros (do jogo / esferas / esfera dividida / pulso) em cima; o resto desce
		-- (ele muda de altura: os cartões de baixo vêm encostados nele)
		local uc = NS.UF and NS.UF.BuildCard and NS.UF.BuildCard(body)
		local function Below(card, above)
			if not above then return end
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -10)
			card:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		end
		local cc = NS.CardAt(body, L.SEC_CLASSCOLOR, 0, 236)
		Below(cc, uc)
		local y = -40
		for _, o in ipairs({
			{ "playerName", L.CC_PLAYER, L.CC_PLAYER_DESC },
			{ "playerBorder", L.CC_PLAYER_BORDER, L.CC_PLAYER_BORDER_DESC },
			{ "targetName", L.CC_TARGET, L.CC_TARGET_DESC },
			{ "targetBorder", L.CC_TARGET_BORDER, L.CC_TARGET_BORDER_DESC },
			{ "partyColor", L.CC_PARTY, L.CC_PARTY_DESC },
		}) do
			local get, set = Opt(o[1])
			UI.Check(cc, o[2], get, set, o[3]):SetPoint("TOPLEFT", 14, y)
			y = y - 40
		end
		ColorsPreview(cc)

		local wc = NS.CardAt(body, L.SEC_WIDGET, -246, 122)
		Below(wc, uc and cc)
		local get, set = Opt("widget")
		UI.Check(wc, L.W_ON, get, set, L.W_ON_DESC):SetPoint("TOPLEFT", 14, -40)
		local move = UI.Button(wc, 120, 26, L.W_MOVE)
		move:SetPoint("TOPLEFT", 14, -82)
		move:SetScript("OnClick", function()
			Frames.ToggleMover()
			NS.Refresh()
		end)
		local reset = UI.Button(wc, 150, 26, L.W_RESET)
		reset:SetPoint("LEFT", move, "RIGHT", 10, 0)
		reset:SetScript("OnClick", Frames.ResetWidget)
		WidgetPreview(wc)

		-- (aviso do Leatrix: ao lado dos botões do quadro do topo)
		local note = UI.Label(wc, "", "GameFontHighlightSmall", C.warn)
		note:SetPoint("LEFT", reset, "RIGHT", 12, 0)
		note:SetPoint("RIGHT", wc, "RIGHT", NS.PREV_R, 0)
		note:SetSpacing(2)

		-- posição dos quadros (você e o alvo)
		local pc = NS.CardAt(body, L.SEC_UNITPOS, -378, 126)
		Below(pc, uc and wc)
		local function PosSlider(label, key, min, max, x)
			local s = UI.Slider(pc, label, min, max, 5,
				function()
					local p = F().pos
					if p.on then return p[key] end
					local d, y = Frames.CurrentPos()
					return key == "dist" and d or y
				end,
				function(v)
					local p = F().pos
					if not p.on then
						p.dist, p.y = Frames.CurrentPos()
						p.fx, p.fy = Frames.FocusOffset()
					end
					p.on = true
					p[key] = v
					if InCombatLockdown and InCombatLockdown() then NS.Print(L.UP_NOTE) end
					Frames.PlacePos()
					NS.Refresh()
				end,
				function(v) return v .. " px" end)
			if x == 0 then
				s:SetPoint("TOPLEFT", 14, -36)
				s:SetPoint("RIGHT", pc, "LEFT", 14 + 205, 0)
			else
				s:SetPoint("TOPLEFT", 14 + 225, -36)
				s:SetPoint("RIGHT", pc, "RIGHT", NS.PREV_R, 0)
			end
		end
		PosSlider(L.UP_DIST, "dist", 0, 700, 0)
		PosSlider(L.UP_Y, "y", -380, 380, 1)
		local back = UI.Button(pc, 150, 24, L.UP_RESET)
		back:SetPoint("BOTTOMLEFT", 14, 12)
		back:SetScript("OnClick", function()
			Frames.ResetPos()
			NS.Refresh()
		end)
		local pnote = UI.Label(pc, L.UP_NOTE, "GameFontHighlightSmall", C.muted)
		pnote:SetPoint("LEFT", back, "RIGHT", 12, 0)
		pnote:SetPoint("RIGHT", pc, "RIGHT", NS.PREV_R, 0)
		PosPreview(pc)
		UI.track[#UI.track + 1] = {
			Update = function()
				move.text:SetText(Frames.Moving() and L.W_DONE or L.W_MOVE)
				local list = {}
				if LeaColors() then list[#list + 1] = L.SEC_CLASSCOLOR end
				if LeaWidget() then list[#list + 1] = L.SEC_WIDGET end
				note:SetText(#list > 0 and L.AUTO_LEATRIX:format(table.concat(list, ", ")) or "")
			end,
		}
	end,
})

------------------------------------------------------------------------
-- /engenhoca mapa: o que o próprio jogo sabe do mapa atual (entradas de
-- masmorra, saídas de zona, pontos de voo). Só mostra; não mexe em nada.
------------------------------------------------------------------------
local function MapReport()
	NS.Print(L.DIAG_MAP)
	local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if not id then
		print("   (mapa atual desconhecido)")
		return
	end
	local function Name(mapID)
		local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
		return info and info.name or "?", info and info.parentMapID
	end
	local function Ask(label, fn, mapID)
		if not fn then
			print("   " .. label .. ": função não existe")
			return
		end
		local ok, list = pcall(fn, mapID)
		if not ok then
			print("   " .. label .. ": erro (" .. tostring(list) .. ")")
		elseif type(list) ~= "table" then
			print("   " .. label .. ": " .. tostring(list))
		else
			local names = {}
			for i = 1, math.min(4, #list) do names[i] = tostring(list[i].name) end
			print("   " .. label .. ": " .. #list .. (#names > 0 and ("  (" .. table.concat(names, ", ") .. ")") or ""))
		end
	end
	local function Probe(mapID)
		local name = Name(mapID)
		print("   — " .. name .. " (" .. mapID .. ")")
		Ask("entradas de masmorra", C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap, mapID)
		Ask("saídas / ligações", C_Map.GetMapLinksForMap, mapID)
		Ask("pontos de voo", C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap, mapID)
	end
	Probe(id)
	local _, parent = Name(id)
	if parent and parent > 0 then Probe(parent) end
	local cv = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("showDungeonEntrancesOnMap")
	print("   showDungeonEntrancesOnMap = " .. tostring(cv))
end
NS.Slash = NS.Slash or {}
-- /engenhoca placas: o que a Engenhoca enxerga nas placas dos monstros
local function PlatesReport()
	NS.Print(L.DIAG_NP)
	print("   opção ligada: " .. tostring(F().npSplit == true))
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then
		print("   C_NamePlate.GetNamePlates não existe")
		return
	end
	local ok, plates = pcall(C_NamePlate.GetNamePlates)
	if not ok or type(plates) ~= "table" then
		print("   erro ao pegar as placas: " .. tostring(plates))
		return
	end
	print(("   placas na tela: %d"):format(#plates))
	for i, np in ipairs(plates) do
		if i > 6 then break end
		local line = ("   %d. "):format(i)
		local okF, forb = pcall(function() return np.IsForbidden and np:IsForbidden() end)
		if okF and forb then
			print(line .. "placa PROIBIDA para addons (o jogo não deixa mexer)")
		else
			local uf = T(rawget(np, "UnitFrame"))
			if not uf then
				print(line .. "sem UnitFrame (a placa do jogo tem outro formato)")
			else
				local okU, uforb = pcall(function() return uf.IsForbidden and uf:IsForbidden() end)
				if okU and uforb then
					print(line .. "UnitFrame PROIBIDO para addons")
				else
					local a = T(uf.AurasFrame)
					local b = a and T(a.BuffListFrame)
					local p1 = "?"
					if b then
						local okP, pt, rel, rp = pcall(b.GetPoint, b, 1)
						p1 = okP and (tostring(pt) .. " em " .. tostring(rel and rel.GetDebugName and rel:GetDebugName() or rel) .. " " .. tostring(rp)) or "erro"
					end
					print(line .. ("unidade=%s escutando=%s UpdateAnchors=%s buffs presos: %s"):format(
						tostring(rawget(np, "namePlateUnitToken") or uf.unit), tostring(npHooked[uf] == true),
						tostring(uf.UpdateAnchors ~= nil), p1))
				end
			end
		end
	end
	print("   última tentativa: " .. npLast)
end
NS.Slash.placas = PlatesReport
NS.Slash.plates = PlatesReport

NS.Slash.mapa = MapReport
NS.Slash.map = MapReport
