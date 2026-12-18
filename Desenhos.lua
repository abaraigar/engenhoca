-- Engenhoca - Desenhos na tela
-- Desenhos em volta do personagem (como os avisos de proc do jogo) quando um
-- buff seu chega nas cargas da regra (as regras de buff da aba Procs e DoTs).
-- Quem decide quando o desenho aparece é o próprio jogo (o quadro
-- "AuraContainer", ver Cooldowns.lua), então vale em combate, mesmo com os
-- buffs "secretos" do Forever. Os desenhos são arquivos do próprio jogo.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI
local CD = NS.Cooldowns
local N = CD.Native

NS.DEFAULTS.cooldowns.art = {
	enabled = false,
	size = 100,  -- % do tamanho do jogo
	alpha = 85,  -- % de transparência (100 = sólido)
	x = 0, y = 0, -- deslocamento do centro (px) em relação ao meio da tela
}
local ART_DEFAULT = { size = 100, alpha = 85, x = 0, y = 0 }

-- desenhos do jogo (número do arquivo). "sides" = um de cada lado (o da
-- direita espelhado); "top" = um em cima.
local ART = {
	-- Tempestade: o jogo tem um desenho para cada carga (1 a 4) e o completo (5)
	{ key = "storm",  file = 450927, where = "top",   name = L.ART_STORM,
		steps = { 1028136, 1028137, 1028138, 1028139, 450927 } },
	{ key = "fire",   file = 449490, where = "sides", name = L.ART_FIRE },
	{ key = "arcane", file = 449486, where = "sides", name = L.ART_ARCANE },
	{ key = "shadow", file = 449492, where = "sides", name = L.ART_SHADOW },
	{ key = "nature", file = 450929, where = "sides", name = L.ART_NATURE },
	{ key = "fury",   file = 449487, where = "sides", name = L.ART_FURY },
	{ key = "light",  file = 459313, where = "sides", name = L.ART_LIGHT },
	{ key = "arc",    file = 450921, where = "sides", name = L.ART_ARC },
	{ key = "frost",  file = 449489, where = "sides", name = L.ART_FROST },
	{ key = "holy",   file = 469752, where = "top",   name = L.ART_HOLY },
	{ key = "hunt",   file = 450926, where = "top",   name = L.ART_HUNT },
	{ key = "green",  file = 460831, where = "top",   name = L.ART_GREEN },
	{ key = "earth",  file = 467696, where = "top",   name = L.ART_EARTH },
}
for _, a in ipairs(ART) do NS.LocTrack(a, { "name" }) end
CD.ART = ART
-- o desenho de cada classe (o mesmo que o jogo usa nos avisos de proc dela);
-- o mago muda pela especialização. Ladino: não tem um que sirva bem.
local CLASS_ART = {
	SHAMAN = "storm", WARLOCK = "shadow", DRUID = "nature", WARRIOR = "fury",
	PALADIN = "light", PRIEST = "holy", HUNTER = "hunt", MAGE = "arcane",
}
local SPEC_ART = { [62] = "arcane", [63] = "fire", [64] = "frost" }
local LONG, SHORT = 256, 128 -- tamanho do jogo: 256 x 128 (deitado) ou 128 x 256 (em pé)

local ART_KEYS = { "enabled", "size", "alpha", "x", "y" }
local function A() return CD.SpecTable and CD.SpecTable(NS.db.cooldowns.art, ART_KEYS) or NS.db.cooldowns.art end
CD.ArtCfg = A

local function Art(key)
	for i, a in ipairs(ART) do
		if a.key == key then return a, i end
	end
end
CD.Art = Art

-- regras que podem ter desenho: buff em você e "seu, ativo" (o seu efeito
-- no alvo). "Falta no alvo" não: o jogo só avisa quando o efeito EXISTE.
local function BuffRules()
	local out = {}
	for _, r in ipairs(CD.Rules()) do
		if r.kind == nil or r.kind == "present" then out[#out + 1] = r end
	end
	return out
end
CD.ArtRules = BuffRules
local function RuleUnit(r) return r.kind == "present" and "target" or "player" end
CD.ArtUnit = RuleUnit

-- dois desenhos "em cima": o segundo fica acima do primeiro (e assim por diante)
local function TopLift(n, k) return (n - 1) * SHORT * k * 0.6 end
CD.ArtTopLift = TopLift

-- Camadas: uma por carga (até 5). O jogo só sabe dizer "N cargas ou mais",
-- então as camadas se somam: com 3 cargas aparecem a 1, a 2 e a 3.
--   * Tempestade: cada camada é o desenho do jogo daquela carga (por cima);
--   * os outros: o mesmo desenho somando luz, de quase transparente até
--     forte na última carga.
-- A última camada (regra completa) pulsa: lo..hi.
local MAX_LAYERS = 5
local function Layers(r, a)
	local need = math.max(1, math.min(20, tonumber(r.stacks) or 1))
	local n = math.min(need, MAX_LAYERS)
	local out, prev = {}, 0
	for k = 1, n do
		local ly = { k = k, last = k == n }
		ly.min = (n == 1) and need or (need > MAX_LAYERS and math.max(1, math.floor(need * k / n + 0.5)) or k)
		if a.steps then
			ly.file = a.steps[math.max(1, math.min(5, math.floor(k * 5 / n + 0.5)))] or a.file
			ly.blend = "BLEND"
			ly.alpha = n == 1 and 1 or (0.5 + 0.35 * (k - 1) / (n - 1))
			ly.lo, ly.hi = 0.75, 1
		else
			ly.file = a.file
			ly.blend = "ADD"
			-- luz somada até a carga anterior à última: 25% ... 60%
			local c = (n <= 2) and 0.3 or (0.25 + 0.35 * (k - 1) / (n - 2))
			ly.alpha = c - prev
			prev = c
			if n == 1 then ly.lo, ly.hi = 0.65, 1 else ly.lo, ly.hi = 0.4, 0.75 end
		end
		out[k] = ly
	end
	return out
end
CD.ArtLayers = Layers

-- lado -> tamanho, ponto, e se espelha
local function Geometry(side, k)
	if side == "TOP" then return LONG * k, SHORT * k, "BOTTOM", "TOP", false end
	if side == "LEFT" then return SHORT * k, LONG * k, "RIGHT", "LEFT", false end
	return SHORT * k, LONG * k, "LEFT", "RIGHT", true
end

local function Sides(a) return a.where == "top" and { "TOP" } or { "LEFT", "RIGHT" } end

local function Paint(tex, a, flip, file)
	tex:SetTexture(file or a.file)
	if flip then tex:SetTexCoord(1, 0, 0, 1) else tex:SetTexCoord(0, 1, 0, 1) end
end

-- desenho com texturas nossas (exemplo e teste): as camadas que aparecem
-- com "stacks" cargas, a última pulsando. Devolve quantas usou do "pool".
local function DrawLayers(pool, used, parent, a, layers, k, stacks, t, mul, lift)
	for _, side in ipairs(Sides(a)) do
		local w, h, point, rel, flip = Geometry(side, k)
		for _, ly in ipairs(layers) do
			if stacks >= ly.min then
				used = used + 1
				local x = pool[used]
				if not x then
					x = parent:CreateTexture(nil, "ARTWORK")
					pool[used] = x
				end
				x:SetDrawLayer("ARTWORK", ly.k - 1)
				x:ClearAllPoints()
				x:SetSize(w, h)
				x:SetPoint(point, parent, rel, 0, lift or 0)
				Paint(x, a, flip, ly.file)
				x:SetBlendMode(ly.blend)
				local al = ly.alpha
				if ly.last then al = ly.lo + (ly.hi - ly.lo) * (0.5 + 0.5 * math.sin(t * 4.5)) end
				x:SetAlpha(al * (mul or 1))
				x:Show()
			end
		end
	end
	return used
end

------------------------------------------------------------------------
-- Na tela
------------------------------------------------------------------------
local stage
local parts = {}

local function Stage()
	if stage then return stage end
	stage = CreateFrame("Frame", "EngenhocaScreenArt", UIParent)
	stage:SetFrameStrata("BACKGROUND")
	stage:SetPoint("CENTER")
	stage:SetSize(LONG, LONG)
	return stage
end

local function Part(i)
	local p = parts[i]
	if p then return p end
	p = { hold = CreateFrame("Frame", nil, Stage()) }
	p.hold:Hide()
	parts[i] = p
	return p
end

-- liga um pedaço da tela (uma camada de um lado) ao buff da regra.
-- Só fora de combate: o jogo não deixa mexer no quadro dele em luta.
local function Setup(p, r, a, side, k, ly, lift)
	local unit = RuleUnit(r)
	if not p.s then
		p.s = N.New(p.hold, r.aura, ly.min, unit)
		if not p.s then return false end
		p.tex = p.s.bar:CreateTexture(nil, "ARTWORK")
		p.tex:SetAllPoints(p.s.bar)
		local pulse = p.s.bar:CreateAnimationGroup()
		pulse:SetLooping("BOUNCE")
		p.al = pulse:CreateAnimation("Alpha")
		p.al:SetTarget(p.tex)
		p.al:SetDuration(0.7)
		N.Loop(p.s, pulse)
	elseif not N.Set(p.s, r.aura, ly.min, unit) then
		return false
	end
	local w, h, point, rel, flip = Geometry(side, k)
	p.hold:ClearAllPoints()
	p.hold:SetSize(w, h)
	p.hold:SetPoint(point, stage, rel, 0, lift or 0)
	p.hold:SetFrameLevel(stage:GetFrameLevel() + ly.k)
	Paint(p.tex, a, flip, ly.file)
	p.tex:SetBlendMode(ly.blend)
	-- (a animação manda na transparência: camada parada = de/para iguais)
	pcall(p.al.SetFromAlpha, p.al, ly.last and ly.lo or ly.alpha)
	pcall(p.al.SetToAlpha, p.al, ly.last and ly.hi or ly.alpha)
	p.tex:SetAlpha(ly.last and ly.hi or ly.alpha)
	p.hold:Show()
	p.rule, p.art, p.side, p.min = r, a.key, side, ly.min
	return true
end

-- monta os desenhos de todas as regras (em combate, deixa para depois)
function CD.ArtLayout()
	if not NS.db then return end
	local d = A()
	if not d.greenV1 then
		d.greenV1 = true
		for _, r in ipairs(BuffRules()) do
			if r.kind == "present" and r.art == "storm" then r.art = "green" end
		end
	end
	if not d.enabled and not stage then return end
	if N.Locked() then
		N.Pending()
		return
	end
	Stage()
	local k = math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
	stage:SetSize(LONG * k, LONG * k)
	stage:ClearAllPoints()
	stage:SetPoint("CENTER", UIParent, "CENTER", tonumber(d.x) or 0, tonumber(d.y) or 0)
	stage:SetAlpha(math.max(0.3, math.min(1, (tonumber(d.alpha) or 85) / 100)))
	local used = 0
	if d.enabled then
		local tops = 0
		for _, r in ipairs(BuffRules()) do
			local a = r.art and Art(r.art)
			if a then
				local layers = Layers(r, a)
				local lift = 0
				if a.where == "top" then tops = tops + 1; lift = TopLift(tops, k) end
				for _, side in ipairs(Sides(a)) do
					for _, ly in ipairs(layers) do
						used = used + 1
						if not Setup(Part(used), r, a, side, k, ly, lift) then
							parts[used].hold:Hide()
						end
					end
				end
			end
		end
	end
	for i = used + 1, #parts do
		parts[i].hold:Hide()
		parts[i].rule = nil
	end
end

-- peça do modo de edição: o "palco" dos desenhos (o tamanho fica na aba;
-- "Ajustar na tela" continua: ele mostra os desenhos de verdade)
if NS.Movers then
	NS.Movers.Register({
		key = "art", name = L.MV_ART, order = 80,
		active = function() return A().enabled == true end,
		frame = function() return Stage() end,
		get = function()
			local d = A()
			return tonumber(d.x) or 0, tonumber(d.y) or 0
		end,
		set = function(x, y)
			local d = A()
			d.x = math.max(-400, math.min(400, x))
			d.y = math.max(-300, math.min(300, y))
			CD.ArtLayout()
		end,
		reset = function()
			local d = A()
			d.x, d.y = 0, 0
			CD.ArtLayout()
		end,
	})
end

-- quantos pedaços estão ligados ao jogo agora (para o /engenhoca buffs)
function CD.ArtCount()
	local n = 0
	for _, p in ipairs(parts) do
		if p.hold:IsShown() then n = n + 1 end
	end
	return n
end

-- teste: as cargas sobem uma a uma e o desenho vai se formando (cópias
-- nossas: o quadro do jogo só aparece com o buff de verdade).
-- Vale mesmo com a opção desligada: é só para ver como fica.
local STEP = 0.7 -- segundos por carga no teste
local test, testTex = nil, {}
function CD.ArtTest()
	local d = A()
	local list, maxNeed, tops = {}, 1, 0
	local k0 = math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
	for _, r in ipairs(BuffRules()) do
		local a = r.art and Art(r.art)
		if a then
			local lift = 0
			if a.where == "top" then tops = tops + 1; lift = TopLift(tops, k0) end
			list[#list + 1] = { a = a, layers = Layers(r, a), need = math.max(1, tonumber(r.stacks) or 1), lift = lift }
			maxNeed = math.max(maxNeed, math.min(list[#list].need, MAX_LAYERS))
		end
	end
	if #list == 0 then
		NS.Print(L.ART_NOTHING)
		return
	end
	if not test then
		test = CreateFrame("Frame", nil, UIParent)
		-- acima da janela da Engenhoca (que fica no meio da tela, por cima do personagem)
		test:SetFrameStrata("FULLSCREEN_DIALOG")
		test:SetPoint("CENTER")
	end
	local k = math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
	test:SetSize(LONG * k, LONG * k)
	test:ClearAllPoints()
	test:SetPoint("CENTER", UIParent, "CENTER", tonumber(d.x) or 0, tonumber(d.y) or 0)
	test:SetAlpha(math.max(0.3, math.min(1, (tonumber(d.alpha) or 85) / 100)))
	local win = _G.EngenhocaMenu
	if win and win:IsShown() then win:SetAlpha(0.15) end
	local total = maxNeed * STEP + 2.5
	local t = 0
	test:SetScript("OnUpdate", function(_, e)
		t = t + e
		if t >= total then
			test:SetScript("OnUpdate", nil)
			test:Hide()
			if win then win:SetAlpha(1) end
			return
		end
		local used = 0
		for _, x in ipairs(list) do
			-- cargas de mentira: sobem até o mínimo da regra (regra com mais de
			-- 5 cargas sobe de camada em camada)
			local step = math.min(#x.layers, math.floor(t / STEP) + 1)
			local stacks = x.layers[step].min
			used = DrawLayers(testTex, used, test, x.a, x.layers, k, stacks, t, nil, x.lift)
		end
		for i = used + 1, #testTex do testTex[i]:Hide() end
	end)
	test:Show()
end

-- espiada: ao mexer no tamanho/posição, os desenhos completos aparecem
-- por 1,5 s onde vão ficar (por cima da janela, sem apagá-la)
local peek, peekTex, peekUntil = nil, {}, 0
function CD.ArtPeek()
	local d = A()
	if not peek then
		peek = CreateFrame("Frame", nil, UIParent)
		peek:SetFrameStrata("FULLSCREEN_DIALOG")
	end
	local k = math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
	peek:SetSize(LONG * k, LONG * k)
	peek:ClearAllPoints()
	peek:SetPoint("CENTER", UIParent, "CENTER", tonumber(d.x) or 0, tonumber(d.y) or 0)
	peek:SetAlpha(math.max(0.3, math.min(1, (tonumber(d.alpha) or 85) / 100)))
	local used, tops = 0, 0
	for _, r in ipairs(BuffRules()) do
		local a = r.art and Art(r.art)
		if a then
			local layers = Layers(r, a)
			local lift = 0
			if a.where == "top" then tops = tops + 1; lift = TopLift(tops, k) end
			used = DrawLayers(peekTex, used, peek, a, layers, k, layers[#layers].min, 0, nil, lift)
		end
	end
	for i = used + 1, #peekTex do peekTex[i]:Hide() end
	peek:SetShown(used > 0)
	peekUntil = GetTime() + 1.5
	if C_Timer and C_Timer.After then
		C_Timer.After(1.5, function()
			if GetTime() + 0.05 >= peekUntil then peek:Hide() end
		end)
	end
end

-- Ajustar na tela: a janela some e os desenhos de verdade aparecem com um
-- quadrado (o lugar do personagem). Arrasta, roda do mouse = tamanho,
-- botão direito ou Esc = pronto (salva e a janela volta).
local adj, adjTex, adjReopen = nil, {}, false
local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- prende pelo centro (depois de arrastar o jogo prende pelo canto, e aí
-- mudar o tamanho empurraria o desenho para o lado)
local function Recenter(f)
	local cx, cy = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (cx and ux) then return end
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", cx - ux, cy - uy)
end

local function AdjustDone()
	if not adj then return end
	adj:StopMovingOrSizing()
	local cx, cy = adj:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if cx and ux then
		local d = A()
		d.x = Clamp(math.floor((cx - ux) / 10 + 0.5) * 10, -400, 400)
		d.y = Clamp(math.floor((cy - uy) / 10 + 0.5) * 10, -300, 300)
	end
	CD.ArtLayout()
	if adjReopen then
		adjReopen = false
		NS.ToggleMenu("screenart")
	end
	NS.Refresh()
end

function CD.ArtAdjust()
	if InCombatLockdown and InCombatLockdown() then
		NS.Print(L.ART_NOCOMBAT)
		return
	end
	local any = false
	for _, r in ipairs(BuffRules()) do
		if r.art and Art(r.art) then any = true end
	end
	if not any then
		NS.Print(L.ART_NOTHING)
		return
	end
	if not adj then
		adj = CreateFrame("Frame", "EngenhocaArtAdjust", UIParent)
		adj:SetFrameStrata("FULLSCREEN_DIALOG")
		adj:SetMovable(true)
		adj:EnableMouse(true)
		adj:RegisterForDrag("LeftButton")
		if adj.EnableMouseWheel then adj:EnableMouseWheel(true) end
		UI.Box(adj, C.gold, { 0, 0, 0, 0.12 })
		adj.tip = UI.Label(adj, L.ART_ADJ_TIP, "GameFontHighlight", C.gold)
		adj.tip:SetPoint("TOP", adj, "BOTTOM", 0, -12)
		adj:SetScript("OnDragStart", function(self) self:StartMoving() end)
		adj:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			Recenter(self)
		end)
		adj:SetScript("OnMouseWheel", function(self, delta)
			Recenter(self)
			local d = A()
			d.size = Clamp((tonumber(d.size) or 100) + (delta > 0 and 5 or -5), 60, 150)
		end)
		adj:SetScript("OnMouseUp", function(self, button)
			if button == "RightButton" then self:Hide() end
		end)
		adj:SetScript("OnHide", AdjustDone)
		adj:SetScript("OnUpdate", function(self)
			-- o tamanho muda pela roda; o centro fica onde está
			local d = A()
			local k = math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
			self:SetSize(LONG * k, LONG * k)
			self:SetAlpha(1)
			local used, tops = 0, 0
			for _, r in ipairs(BuffRules()) do
				local a = r.art and Art(r.art)
				if a then
					local layers = Layers(r, a)
					local lift = 0
					if a.where == "top" then tops = tops + 1; lift = TopLift(tops, k) end
					used = DrawLayers(adjTex, used, self, a, layers, k, layers[#layers].min, GetTime(),
						math.max(0.3, math.min(1, (tonumber(d.alpha) or 85) / 100)), lift)
				end
			end
			for i = used + 1, #adjTex do adjTex[i]:Hide() end
		end)
		tinsert(UISpecialFrames, "EngenhocaArtAdjust") -- Esc termina
	end
	local d = A()
	adj:ClearAllPoints()
	adj:SetPoint("CENTER", UIParent, "CENTER", tonumber(d.x) or 0, tonumber(d.y) or 0)
	-- a janela sai da frente enquanto ajusta
	local win = _G.EngenhocaMenu
	adjReopen = win ~= nil and win:IsShown()
	if adjReopen then win:Hide() end
	adj:Show()
end

------------------------------------------------------------------------
-- Página
------------------------------------------------------------------------
local ROW_H = 38

-- miniatura do desenho (dois pedaços espelhados ou um deitado)
local function Thumb(parent, w, h)
	local f = CreateFrame("Button", nil, parent)
	f:SetSize(w, h)
	UI.Box(f, C.line, { 0, 0, 0, 1 })
	f.t1 = f:CreateTexture(nil, "ARTWORK")
	f.t2 = f:CreateTexture(nil, "ARTWORK")
	f.t1:SetBlendMode("ADD")
	f.t2:SetBlendMode("ADD")
	f.none = UI.Label(f, L.ART_NONE, "GameFontHighlightSmall", C.dim)
	f.none:SetPoint("CENTER")
	function f:Set(a, scale)
		scale = scale or 1
		local W, H = self:GetWidth() - 4, self:GetHeight() - 4
		self.t1:ClearAllPoints()
		self.t2:ClearAllPoints()
		self.none:SetShown(a == nil)
		if not a then
			self.t1:Hide()
			self.t2:Hide()
			return
		end
		if a.where == "top" then
			local tw = math.min(W, H * 2) * scale
			self.t1:SetSize(tw, tw / 2)
			self.t1:SetPoint("CENTER")
			Paint(self.t1, a, false)
			self.t1:Show()
			self.t2:Hide()
		else
			local th = math.min(H, W) * scale
			self.t1:SetSize(th / 2, th)
			self.t2:SetSize(th / 2, th)
			self.t1:SetPoint("RIGHT", self, "CENTER", 0, 0)
			self.t2:SetPoint("LEFT", self, "CENTER", 0, 0)
			Paint(self.t1, a, false)
			Paint(self.t2, a, true)
			self.t1:Show()
			self.t2:Show()
		end
	end
	return f
end

-- próximo / anterior desenho de uma regra (nil = nenhum)
-- desenho da sua classe (ou da sua especialização). Regra do SEU efeito no
-- alvo ("seu, ativo"): a luz verde, que fica em cima do desenho da classe.
function CD.ClassArt(r)
	if r and r.kind == "present" then return "green" end
	local spec = CD.CurrentSpec and CD.CurrentSpec()
	if spec and SPEC_ART[spec] then return SPEC_ART[spec] end
	local _, class = UnitClass("player")
	return CLASS_ART[class or ""]
end

-- ordem ao trocar: nenhum, o da sua classe, os outros
function CD.ArtOrder(r)
	local first = CD.ClassArt(r)
	local out = {}
	local a = first and Art(first)
	if a then out[1] = a end
	for _, x in ipairs(ART) do
		if x ~= a then out[#out + 1] = x end
	end
	return out
end

local function Cycle(r, step)
	local list = CD.ArtOrder(r)
	local i = 0
	for k, x in ipairs(list) do
		if x.key == r.art then i = k end
	end
	i = i + step
	if i > #list then i = 0 elseif i < 0 then i = #list end
	r.art = i > 0 and list[i].key or nil
	if N.Locked() then NS.Print(L.ART_NOCOMBAT) end
	CD.ArtLayout()
	NS.Refresh()
end

local previewRule -- a regra que o exemplo mostra (a última mexida)

-- Exemplo: o personagem no meio; as cargas sobem e, ao chegar no mínimo,
-- o desenho vai se formando em volta (e pulsa quando completa).
local function ArtPreview(card)
	local p = UI.Preview(card)
	-- o seu personagem em 3D (como no exemplo da aba Personagem), girando devagar
	local area = CreateFrame("Frame", nil, p)
	area:SetPoint("TOPLEFT", 4, -22)
	area:SetPoint("BOTTOMRIGHT", -4, 54)
	local model
	pcall(function()
		model = CreateFrame("PlayerModel", nil, area)
		model:SetAllPoints()
		model:SetFrameLevel(area:GetFrameLevel() + 1)
	end)
	local face -- (sem modelo 3D: o retrato)
	if not model then
		face = area:CreateTexture(nil, "ARTWORK")
		face:SetSize(40, 40)
		face:SetPoint("CENTER")
	end
	-- o desenho fica por cima do personagem, como no jogo
	local stageP = CreateFrame("Frame", nil, area)
	stageP:SetFrameLevel(area:GetFrameLevel() + 5)
	local pool = {}

	local loaded, facing = false, 0
	p:SetScript("OnShow", function() loaded = false end)
	local buff = CreateFrame("Frame", nil, p)
	buff:SetSize(22, 22)
	buff:SetPoint("TOPLEFT", 10, -22)
	buff:SetFrameLevel(area:GetFrameLevel() + 8) -- (por cima do personagem)
	UI.Box(buff, C.line, { 0, 0, 0, 1 })
	buff.icon = buff:CreateTexture(nil, "ARTWORK")
	buff.icon:SetPoint("TOPLEFT", 1, -1)
	buff.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	buff.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	buff.n = buff:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	buff.n:SetPoint("BOTTOMRIGHT", 2, -2)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 38)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		if model then
			if not loaded then
				loaded = true
				pcall(model.SetUnit, model, "player")
			end
			facing = (facing + e * 0.5) % (math.pi * 2)
			pcall(model.SetFacing, model, facing)
		elseif not face.set then
			face.set = true
			if SetPortraitTexture then pcall(SetPortraitTexture, face, "player") end
		end
		local d = A()
		local r = previewRule
		if not r or not r.art then
			r = nil
			for _, x in ipairs(BuffRules()) do
				if x.art then r = x break end
			end
		end
		r = r or BuffRules()[1]
		local a = r and r.art and Art(r.art) -- (sem desenho escolhido: não desenha)
		local need = math.max(1, (r and r.stacks) or 5)
		local period = need + 2.5
		t = (t + e) % period
		local stacks = math.min(need, math.floor(t) + 1)
		buff.icon:SetTexture((r and r.auraIcon) or (CD.ClassExample and (CD.ClassExample())) or "Interface\\Icons\\INV_Misc_QuestionMark")
		buff.n:SetText(need > 1 and tostring(stacks) or "")
		-- O "palco" do exemplo emoldura o boneco (da cabeça aos pés, na largura
		-- do corpo): o desenho de cima fica logo acima da cabeça e os dos lados
		-- ao lado do corpo. O tamanho escolhido muda o desenho; a posição da
		-- tela não entra aqui (o boneco não tem o tamanho do personagem na
		-- tela: quem acerta o lugar é o "Ajustar na tela").
		local ah = area:GetHeight()
		if not (type(ah) == "number" and ah > 40) then ah = 130 end
		local sh = ah * 0.84
		stageP:SetSize(sh * 0.5, sh)
		stageP:ClearAllPoints()
		stageP:SetPoint("CENTER", area, "CENTER", 0, -2)
		local k = (sh / LONG) * math.max(0.6, math.min(1.5, (tonumber(d.size) or 100) / 100))
		local mul = math.max(0.3, math.min(1, (tonumber(d.alpha) or 85) / 100)) * (d.enabled and 1 or 0.35)
		-- o desenho vai se formando a cada carga e pulsa quando completa
		local used = a and DrawLayers(pool, 0, stageP, a, Layers(r, a), k, stacks, GetTime(), mul) or 0
		for i = used + 1, #pool do pool[i]:Hide() end
		if not a then
			info:SetText(L.ART_PICK)
			return
		end
		info:SetText(need > 1 and L.PV_BG_STACKS:format(stacks, need) or L.BG_ACTIVE)
	end)
	UI.PreviewButton(p, L.PV_ART_TEST, CD.ArtTest)
end

NS.AddPage({
	key = "screenart", order = 20.5, title = L.ART_TAB, sub = L.ART_SUB, group = "combat", short = L.ART_SHORT,
	icon = "Interface\\Icons\\Spell_Nature_StormReach", desc = L.ART_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return A().enabled end, function(v)
			A().enabled = v and true or false
			if N.Locked() then NS.Print(L.ART_NOCOMBAT) end
			CD.ArtLayout()
			NS.Refresh()
		end)

		-- desenho de cada regra
		local list = NS.CardAt(body, L.SEC_ART, 0, 236)
		local empty = UI.Label(list, L.ART_EMPTY, "GameFontHighlightSmall", C.muted)
		empty:SetPoint("TOPLEFT", 14, -40)
		empty:SetPoint("RIGHT", list, "RIGHT", NS.PREV_R, 0)
		local rows = {}
		local function Row(i)
			if rows[i] then return rows[i] end
			local r = CreateFrame("Frame", nil, list)
			r:SetHeight(ROW_H - 4)
			r:SetPoint("TOPLEFT", list, "TOPLEFT", 14, -34 - (i - 1) * ROW_H)
			r:SetPoint("TOPRIGHT", list, "TOPRIGHT", NS.PREV_R, -34 - (i - 1) * ROW_H)
			r.buff = CreateFrame("Frame", nil, r)
			r.buff:SetSize(28, 28)
			r.buff:SetPoint("LEFT", 0, 0)
			UI.Box(r.buff, C.line, { 0, 0, 0, 1 })
			r.icon = r.buff:CreateTexture(nil, "ARTWORK")
			r.icon:SetPoint("TOPLEFT", 1, -1)
			r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
			r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			r.name = UI.Label(r, "", "GameFontHighlightSmall")
			r.name:SetPoint("TOPLEFT", 34, -2)
			r.name:SetWordWrap(false)
			r.sub = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
			r.sub:SetPoint("BOTTOMLEFT", 34, 2)
			r.sub:SetWordWrap(false)
			r.next = UI.Button(r, 24, 24, ">")
			r.next:SetPoint("RIGHT", 0, 0)
			r.thumb = Thumb(r, 64, 32)
			r.thumb:SetPoint("RIGHT", r.next, "LEFT", -4, 0)
			r.prev = UI.Button(r, 24, 24, "<")
			r.prev:SetPoint("RIGHT", r.thumb, "LEFT", -4, 0)
			r.artName = UI.Label(r, "", "GameFontHighlightSmall", C.gold)
			r.artName:SetPoint("BOTTOMRIGHT", r.prev, "LEFT", -8, 1)
			r.artName:SetJustifyH("RIGHT")
			r.artSub = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
			r.artSub:SetPoint("TOPRIGHT", r.prev, "LEFT", -8, -2)
			r.artSub:SetJustifyH("RIGHT")
			r.name:SetPoint("RIGHT", r.prev, "LEFT", -150, 0)
			r.sub:SetPoint("RIGHT", r.prev, "LEFT", -150, 0)
			local function Go(step)
				return function()
					if r.rule then
						previewRule = r.rule
						Cycle(r.rule, step)
					end
				end
			end
			r.next:SetScript("OnClick", Go(1))
			r.prev:SetScript("OnClick", Go(-1))
			r.thumb:SetScript("OnClick", Go(1))
			rows[i] = r
			return r
		end
		ArtPreview(list)

		-- tamanho e transparência
		local size = NS.CardAt(body, L.SEC_ART_SIZE, -246, 214)
		-- ao mexer, o desenho aparece na tela por um instante (para ver onde fica)
		local function Slider(label, key, min, max, step, unit, x, y)
			local s = UI.Slider(size, label, min, max, step,
				function() return A()[key] end,
				function(v)
					A()[key] = v
					CD.ArtLayout()
					CD.ArtPeek()
				end,
				function(v) return v .. unit end)
			if x == 0 then
				s:SetPoint("TOPLEFT", 14, y)
				s:SetPoint("RIGHT", size, "CENTER", -12, 0)
			else
				s:SetPoint("TOPLEFT", size, "TOP", 12, y)
				s:SetPoint("RIGHT", size, "RIGHT", -14, 0)
			end
			return s
		end
		Slider(L.ART_SIZE, "size", 60, 150, 10, "%", 0, -36)
		Slider(L.ART_ALPHA, "alpha", 30, 100, 5, "%", 1, -36)
		Slider(L.ART_X, "x", -400, 400, 10, " px", 0, -84)
		Slider(L.ART_Y, "y", -300, 300, 10, " px", 1, -84)
		local hint = UI.Label(size, L.ART_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -134)
		hint:SetPoint("RIGHT", size, "RIGHT", -14, 0)
		local reset = UI.Button(size, 150, 24, L.ART_RESET)
		reset:SetPoint("BOTTOMLEFT", 14, 12)
		reset:SetScript("OnClick", function()
			local d = A()
			for k, v in pairs(ART_DEFAULT) do d[k] = v end
			CD.ArtLayout()
			CD.ArtPeek()
			NS.Refresh()
		end)
		local adjust = UI.Button(size, 150, 24, L.ART_ADJUST, "primary")
		adjust:SetPoint("LEFT", reset, "RIGHT", 8, 0)
		adjust:SetScript("OnClick", function() CD.ArtAdjust() end)
		local note = UI.Label(size, L.ART_NOTE, "GameFontHighlightSmall", C.muted)
		note:SetPoint("LEFT", adjust, "RIGHT", 12, 0)
		note:SetPoint("RIGHT", size, "RIGHT", -14, 0)

		UI.track[#UI.track + 1] = {
			Update = function()
				local rules = BuffRules()
				local n = 0
				for _, r in ipairs(rules) do
					if n >= 5 then break end
					n = n + 1
					local row = Row(n)
					row.rule = r
					row.icon:SetTexture(r.auraIcon or CD.SpellIcon(r.aura) or "Interface\\Icons\\INV_Misc_QuestionMark")
					row.name:SetText(r.auraName or CD.SpellName(r.aura) or ("#" .. tostring(r.aura)))
					row.sub:SetText((r.kind == "present" and L.BG_PRESENT or (r.stacks or 1) > 1 and L.BG_STACKS:format(r.stacks) or L.BG_ACTIVE)
						.. " » " .. CD.SpellNames(r.spells, 2))
					local a = r.art and Art(r.art)
					row.thumb:Set(a)
					-- nome em cima; embaixo "padrão da classe · em cima" (ou só o lugar)
					row.artName:SetText(a and a.name or L.ART_NONE)
					local where = a and (a.where == "top" and L.ART_TOP or L.ART_SIDES) or ""
					row.artSub:SetText(a and (a.key == CD.ClassArt(r) and (L.ART_CLASS .. " · " .. where) or where) or "")
					UI.Paint(row.thumb.edge, a and C.gold or C.line)
					row:Show()
				end
				for i = n + 1, #rows do
					rows[i]:Hide()
					rows[i].rule = nil
				end
				empty:SetShown(n == 0)
			end,
		}
	end,
})

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	CD.ArtLayout()
end

------------------------------------------------------------------------
-- Cortar magias: quando o alvo (ou o foco) inimigo começa a lançar algo,
-- mostra no meio da tela a SUA habilidade que corta (Murro, Chute,
-- Contrafeitiço...). Se o lançamento não pode ser cortado, mostra a que
-- atordoa (Martelo da Justiça, Golpe nos Rins...). Só aparece com a
-- habilidade pronta. Em combate o jogo pode esconder ("secreto") se dá para
-- cortar e se a habilidade está pronta: aí quem mostra/esconde o aviso é o
-- próprio jogo (SetAlphaFromBoolean), sem o addon ler o valor.
------------------------------------------------------------------------
do
local Cut = {}
NS.Cut = Cut
NS.DEFAULTS.cut = {
	on = true,
	mode = "both", -- "cut" (só cortar) | "stun" (só atordoar) | "both"
	where = "enemy", -- "enemy" (em cima do inimigo, na placa dele) | "screen" (lugar fixo, móvel)
	sound = true,      -- (antigo: liga/desliga)
	soundWhen = nil,   -- "ready" (só com a habilidade pronta) | "always" | "off"; nil = vem do antigo
	range = "range",   -- "range" (só com o inimigo ao alcance da sua habilidade) | "always"
	-- cutSpell / stunSpell: a habilidade que você escolheu para cada caso (nil = a primeira que
	-- você conhece; 0 = não avisa nesse caso). "mode" é o antigo (só vale enquanto não escolheu)
}
local CUT_KEYS = { "on", "mode", "where", "sound", "soundWhen", "pos", "cutSpell", "stunSpell", "range" }
local function D() return CD.SpecTable and CD.SpecTable(NS.db.cut, CUT_KEYS) or NS.db.cut end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end

-- habilidades que cortam (vale a primeira que você conhece)
local INTERRUPTS = {
	{ 6552 },        -- Murro (guerreiro)
	{ 72 },          -- Golpe de Escudo (guerreiro)
	{ 1766 },        -- Chute (ladino)
	{ 2139 },        -- Contrafeitiço (mago)
	{ 8042 },        -- Choque Terreno (xamã)
	{ 16979 },       -- Investida Feral (druida, urso)
	{ 15487 },       -- Silêncio (sacerdote, talento)
	{ 19244, pet = true }, -- Trava Feitiço (caçador vil do bruxo)
}
-- habilidades que atordoam / param o lançamento
local STUNS = {
	{ 853 },   -- Martelo da Justiça (paladino)
	{ 20066 }, -- Arrependimento (paladino, talento)
	{ 408 },   -- Golpe nos Rins (ladino)
	{ 1776 },  -- Goivar (ladino)
	{ 12809 }, -- Golpe Concussivo (guerreiro, talento)
	{ 20252 }, -- Interceptar (guerreiro, Postura de Berserker)
	{ 5246 },  -- Brado Intimidador (guerreiro: medo, para o lançamento)
	{ 5211 },  -- Golpe Esmagador (druida, urso)
	{ 19577, pet = true }, -- Intimidação (caçador, talento)
	{ 19503 }, -- Tiro Dispersante (caçador, talento)
	{ 6789 },  -- Espiral da Morte (bruxo)
	{ 8122 },  -- Grito Psíquico (sacerdote: medo, para o lançamento)
	{ 20549 }, -- Pisotear (taurens)
}

local function Known(s)
	local id = s[1]
	if s.pet then
		if IsSpellKnown then
			local ok, v = pcall(IsSpellKnown, id, true)
			if ok and v == true then return true end
		end
		return false
	end
	for _, fn in ipairs({ rawget(_G, "IsPlayerSpell"), rawget(_G, "IsSpellKnown"), C_SpellBook and C_SpellBook.IsSpellKnown }) do
		if fn then
			local ok, v = pcall(fn, id)
			if ok and v == true then return true end
		end
	end
	return false
end

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok and type(n) == "string" then return n end
	end
	return "?"
end
local function SpellIcon(id)
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, t = pcall(C_Spell.GetSpellTexture, id)
		if ok and t then return t end
	end
	if GetSpellTexture then
		local ok, t = pcall(GetSpellTexture, id)
		if ok and t then return t end
	end
	return 134400
end

-- o que a sua classe tem (refeito quando aprende algo / chama o mascote)
-- mine.cuts / mine.stuns: todas as que você conhece; mine.cut / mine.stun: as escolhidas
local mine = { cut = nil, stun = nil, cuts = {}, stuns = {} }
local function Choose(list, want, oldOff)
	if want == 0 then return nil end
	if want == nil and oldOff then return nil end -- (o antigo "só interromper" / "só atordoar")
	if want then
		for _, id in ipairs(list) do if id == want then return id end end
	end
	return list[1]
end
local function Learn()
	mine.cuts, mine.stuns = {}, {}
	for _, s in ipairs(INTERRUPTS) do
		if Known(s) then mine.cuts[#mine.cuts + 1] = s[1] end
	end
	for _, s in ipairs(STUNS) do
		if Known(s) then mine.stuns[#mine.stuns + 1] = s[1] end
	end
	local d = D()
	mine.cut = Choose(mine.cuts, d.cutSpell, d.mode == "stun" and #mine.stuns > 0)
	mine.stun = Choose(mine.stuns, d.stunSpell, d.mode == "cut" and #mine.cuts > 0)
end
Cut.Learn = Learn
function Cut.Mine() return mine.cut, mine.stun end
-- troca a habilidade de um caso ("cut" / "stun"); id 0 = não avisar nesse caso
function Cut.SetSpell(kind, id)
	local d = D()
	-- (fixa os dois como estão agora: o antigo "mode" deixa de valer)
	d.cutSpell, d.stunSpell = mine.cut or 0, mine.stun or 0
	d.mode = nil
	if kind == "cut" then d.cutSpell = id else d.stunSpell = id end
	Learn()
end

-- o que vale agora: os dois, só um ou nada (vem das escolhas)
local function Mode()
	if mine.cut and mine.stun then return "both" end
	if mine.cut then return "cut" end
	if mine.stun then return "stun" end
	return nil
end
Cut.Mode = Mode

-- pronta? (recarga global conta como pronta). Secreto: o jogo decide o alfa.
local function ReadyAlpha(f, id)
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, id)
		if ok and type(info) == "table" then
			if not IsSecret(info.isOnGCD) and info.isOnGCD then f:SetAlpha(1) return end
			if not IsSecret(info.duration) and type(info.duration) == "number" then
				f:SetAlpha(info.duration <= 1.5 and 1 or 0)
				return
			end
		end
	end
	if C_Spell and C_Spell.GetSpellCooldownDuration then
		local ok, dur = pcall(C_Spell.GetSpellCooldownDuration, id)
		if ok and dur then
			local okZ, zero = pcall(dur.IsZero, dur)
			if okZ then
				if IsSecret(zero) then
					if not pcall(f.SetAlphaFromBoolean, f, zero, 1, 0) then f:SetAlpha(1) end
				else
					f:SetAlpha(zero and 1 or 0)
				end
				return
			end
		end
	end
	f:SetAlpha(1)
end

-- mostra quando "não dá para cortar" (ni) for igual a whenTrue
local function KindAlpha(f, ni, whenTrue)
	if IsSecret(ni) then
		if not pcall(f.SetAlphaFromBoolean, f, ni, whenTrue and 1 or 0, whenTrue and 0 or 1) then f:SetAlpha(1) end
	else
		f:SetAlpha(((ni == true) == whenTrue) and 1 or 0)
	end
end

------------------------------------------------------------------------
-- Aviso na tela
------------------------------------------------------------------------
local POS = { x = 0, y = 110 }
local alert
local function Place()
	if not alert then return end
	local p = NS.db and D().pos
	if not (type(p) == "table" and type(p.x) == "number" and type(p.y) == "number") then p = POS end
	alert:ClearAllPoints()
	alert:SetPoint("CENTER", UIParent, "CENTER", p.x, p.y)
end

-- uma linha do aviso: ícone grande + "Corte agora!" + nome da magia inimiga
local function Row(parent, title, color)
	local kind = CreateFrame("Frame", nil, parent)  -- alfa: dá / não dá para cortar
	kind:SetAllPoints()
	local ready = CreateFrame("Frame", nil, kind)    -- alfa: sua habilidade pronta
	ready:SetAllPoints()
	local icon = ready:CreateTexture(nil, "ARTWORK")
	icon:SetSize(52, 52)
	icon:SetPoint("LEFT", 0, 0)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local glow = ready:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(color[1], color[2], color[3])
	glow:SetSize(100, 100)
	glow:SetPoint("CENTER", icon, "CENTER")
	local t = ready:CreateFontString(nil, "OVERLAY")
	t:SetFont("Fonts\\FRIZQT__.TTF", 22, "OUTLINE")
	t:SetTextColor(color[1], color[2], color[3])
	t:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
	t:SetText(title)
	local s = ready:CreateFontString(nil, "OVERLAY")
	s:SetFont("Fonts\\ARIALN.TTF", 15, "OUTLINE")
	s:SetTextColor(0.92, 0.9, 0.85)
	s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -3)
	kind.ready, kind.icon, kind.glow, kind.spell = ready, icon, glow, s
	return kind
end

local function Alert()
	if alert then return alert end
	alert = CreateFrame("Frame", "EngenhocaCutAlert", UIParent)
	alert:SetSize(250, 56)
	alert:SetFrameStrata("HIGH")
	Place()
	alert.cut = Row(alert, L.CUT_NOW, { 1, 0.62, 0.12 })
	alert.stun = Row(alert, L.STUN_NOW, { 0.55, 0.8, 1 })
	alert:Hide()
	local acc, t = 0, 0
	alert:SetScript("OnShow", function(self) self.age = 0 end)
	alert:SetScript("OnUpdate", function(self, e)
		t = t + e
		self.age = (self.age or 0) + e
		-- o brilho pisca forte e o aviso pulsa (cresce e encolhe); ao aparecer, "salta"
		local a = 0.35 + 0.65 * math.abs(math.sin(t * 7))
		self.cut.glow:SetAlpha(a)
		self.stun.glow:SetAlpha(a)
		local k = 1 + 0.10 * math.abs(math.sin(t * 6))
		if self.age < 0.2 then k = 1.6 - 3 * self.age end
		self:SetScale(math.max(0.5, k))
		acc = acc + e
		if acc < 0.1 then return end
		acc = 0
		if self.cutID then ReadyAlpha(self.cut.ready, self.cutID) end
		if self.stunID then ReadyAlpha(self.stun.ready, self.stunID) end
		if NS.Cut.RangePaint then NS.Cut.RangePaint(self) end
	end)
	return alert
end
Cut.Alert = function() return Alert() end

-- quem está lançando: o alvo; se ele não, o foco (só inimigos)
local function CastOf(unit)
	if not (UnitExists and UnitExists(unit)) then return nil end
	local okA, can = pcall(UnitCanAttack, "player", unit)
	if okA and not IsSecret(can) and not can then return nil end
	local ok, name, _, _, _, _, _, _, ni = pcall(UnitCastingInfo, unit)
	if ok and (IsSecret(name) or (name ~= nil and name ~= "")) then return name, ni, unit end
	ok, name, _, _, _, _, _, ni = pcall(UnitChannelInfo, unit)
	if ok and (IsSecret(name) or (name ~= nil and name ~= "")) then return name, ni, unit end
end

Cut.CastOf = CastOf

-- habilidades que SÓ servem para interromper: o brilho de "pronta" delas
-- (aba Recargas) só acende quando o alvo está lançando algo que dá para
-- cortar. (Choque Terreno e Investida Feral ficam de fora: dano e movimento.)
local PURE = { 6552, 72, 1766, 2139, 15487, 19244 }
local pureNames = {}
function Cut.IsPureInterrupt(id)
	if not id then return false end
	if next(pureNames) == nil then
		for _, s in ipairs(PURE) do
			local n = SpellName(s)
			if n ~= "?" then pureNames[n] = true end
		end
	end
	for _, s in ipairs(PURE) do
		if s == id then return true end
	end
	local n = SpellName(id)
	return n ~= "?" and pureNames[n] == true
end

-- onde: em cima do inimigo (presa na placa dele) ou no lugar fixo da tela
local function Anchor(a, unit)
	if D().where ~= "screen" and unit and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
		local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
		if ok and type(plate) == "table" and plate.IsShown and plate:IsShown() then
			a:ClearAllPoints()
			if pcall(a.SetPoint, a, "BOTTOM", plate, "TOP", 0, 22) then return end
		end
	end
	Place()
end
Cut.Anchor = Anchor

-- escolha do som (o antigo era só liga/desliga)
function Cut.SoundWhen()
	local d = D()
	if d.soundWhen then return d.soundWhen end
	return d.sound == false and "off" or "ready"
end
-- Recarga acompanhada pela Engenhoca (em combate o jogo esconde a recarga):
-- quando VOCÊ usa a habilidade, guarda a hora; o tempo de recarga é o da
-- própria habilidade (dado fixo do jogo). Habilidades que dividem a recarga
-- (choques do xamã) contam juntas.
local SHARED = { [8042] = { 8050, 8056 } } -- Choque Terreno <- Choque Flamejante, Choque Gélido
local lastCast = {} -- nome da habilidade -> hora em que você usou
local function NameOf(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" and not IsSecret(n) then return n end
	end
end
local function BaseCooldown(id)
	local fn = (C_Spell and C_Spell.GetSpellBaseCooldown) or rawget(_G, "GetSpellBaseCooldown")
	if not fn then return nil end
	local ok, ms = pcall(fn, id)
	if ok and type(ms) == "number" and not IsSecret(ms) and ms > 0 then return ms / 1000 end
end
do
	local cev = CreateFrame("Frame")
	pcall(cev.RegisterUnitEvent or cev.RegisterEvent, cev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	cev:SetScript("OnEvent", function(_, _, unit, _, spellID)
		if unit ~= "player" or IsSecret(spellID) or type(spellID) ~= "number" then return end
		local n = NameOf(spellID)
		if not n then return end
		local now = GetTime and GetTime() or 0
		lastCast[n] = now
		-- quem divide a recarga com ela
		for main, list in pairs(SHARED) do
			for _, o in ipairs(list) do
				if NameOf(o) == n then
					local mn = NameOf(main)
					if mn then lastCast[mn] = now end
				end
			end
		end
	end)
end
Cut._lastCast = lastCast

-- pronta? true/false; nil se não dá para saber
function Cut.ReadyPlain(id)
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, id)
		if ok and type(info) == "table" then
			if not IsSecret(info.isOnGCD) and info.isOnGCD then return true end
			if not IsSecret(info.duration) and type(info.duration) == "number" then return info.duration <= 1.5 end
		end
	end
	-- o jogo escondeu: pela hora em que você usou e o tempo de recarga dela
	local n, cd = NameOf(id), BaseCooldown(id)
	if not (n and cd) then return nil end
	local last = lastCast[n]
	if not last then return true end
	local now = GetTime and GetTime() or 0
	return now - last >= cd - 0.1
end
-- a sua habilidade alcança quem está lançando? true / false / nil (não dá para saber)
function Cut.InRange(id, unit)
	if not (id and unit) then return nil end
	local R = NS.Rotation
	if unit == "target" and R and R.InRange then
		local ok, v = pcall(R.InRange, id)
		if ok and v ~= nil then return v end
	end
	if not (C_Spell and C_Spell.IsSpellInRange) then return nil end
	local ok, v = pcall(C_Spell.IsSpellInRange, id, unit)
	if ok and v ~= nil and not IsSecret(v) then
		if type(v) == "number" then return v == 1 end
		return v and true or false
	end
	return nil
end
-- "Só no alcance": falso só quando o jogo diz que NENHUMA das suas habilidades
-- do aviso alcança (sem resposta = avisa, é melhor sobrar do que faltar)
function Cut.Reach(a)
	if (D().range or "range") ~= "range" then return true end
	local any, known = false, false
	for _, id in ipairs({ a.cutID or false, a.stunID or false }) do
		if id then
			local r = Cut.InRange(id, a.unit)
			if r == nil then return true end
			known = true
			if r then any = true end
		end
	end
	return any or not known
end
-- some/aparece conforme o alcance; ao entrar no alcance no meio do
-- lançamento, toca o som que ficou guardado
function Cut.RangePaint(a)
	local ok = Cut.Reach(a)
	a:SetAlpha(ok and 1 or 0)
	if ok and a.soundPending then
		a.soundPending = nil
		local now = GetTime and GetTime() or 0
		if now - Cut.lastSound > 1 then
			Cut.lastSound = now
			pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
		end
	end
end
Cut.lastSound = 0

local function Update(started)
	if not NS.db then return end
	local d = D()
	local mode = d.on and Mode()
	local name, ni, unit
	if mode then
		name, ni, unit = CastOf("target")
		if name == nil then name, ni, unit = CastOf("focus") end
	end
	if name == nil then
		if alert then alert.soundPending = nil alert:Hide() end
		return
	end
	local a = Alert()
	a.unit = unit
	a.cutID = (mode == "cut" or mode == "both") and mine.cut or nil
	-- atordoar: nas que não dá para cortar; se a classe não corta, em todas
	a.stunID = (mode == "stun" or mode == "both") and mine.stun or nil
	if a.cutID then
		a.cut:Show()
		a.cut.icon:SetTexture(SpellIcon(a.cutID))
		pcall(a.cut.spell.SetText, a.cut.spell, name)
		KindAlpha(a.cut, ni, false)
		ReadyAlpha(a.cut.ready, a.cutID)
	else
		a.cut:Hide()
	end
	if a.stunID then
		a.stun:Show()
		a.stun.icon:SetTexture(SpellIcon(a.stunID))
		pcall(a.stun.spell.SetText, a.stun.spell, name)
		if mine.cut then KindAlpha(a.stun, ni, true) else a.stun:SetAlpha(1) end
		ReadyAlpha(a.stun.ready, a.stunID)
	else
		a.stun:Hide()
	end
	Anchor(a, unit)
	a:Show()
	local reach = Cut.Reach(a)
	a:SetAlpha(reach and 1 or 0)
	if started then a.soundPending = nil end
	-- som no começo do lançamento (quando dá para saber que vai aparecer algo)
	local sw = Cut.SoundWhen()
	if started and sw ~= "off" then
		local now = GetTime and GetTime() or 0
		local some
		if IsSecret(ni) then
			-- o jogo esconde se dá para cortar: toca se algum aviso pode aparecer
			some = a.cutID ~= nil or a.stunID ~= nil
		else
			some = (ni ~= true and a.cutID ~= nil) or (a.stunID ~= nil and (ni == true or not mine.cut))
		end
		-- "só pronta": não toca se o jogo diz que a habilidade está em recarga
		-- (se ele esconder a recarga, toca: melhor avisar)
		if some and sw == "ready" then
			local id
			if IsSecret(ni) then id = a.cutID or a.stunID
			elseif ni ~= true and a.cutID then id = a.cutID
			else id = a.stunID end
			if id and Cut.ReadyPlain(id) == false then some = false end
		end
		-- longe: guarda o som para quando você chegar ao alcance (no mesmo lançamento)
		if some and not reach then
			a.soundPending = true
		elseif some and now - Cut.lastSound > 1 then
			Cut.lastSound = now
			pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
		end
	end
end
Cut.Update = Update

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_TARGET_CHANGED",
	"PLAYER_FOCUS_CHANGED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP",
	"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
	"UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_SPELLCAST_DELAYED" }) do
	if ev.RegisterUnitEvent then
		pcall(ev.RegisterUnitEvent, ev, e, "target", "focus")
	else
		pcall(ev.RegisterEvent, ev, e)
	end
end
pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, "UNIT_PET", "player")
ev:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" or event == "UNIT_PET" then
		Learn()
		Update(false)
		return
	end
	if unit and unit ~= "target" and unit ~= "focus" then return end
	Update(event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START")
end)

if NS.Movers then
	NS.Movers.Register({
		key = "cut", name = L.MV_CUT, order = 75,
		active = function() return D().on and Mode() ~= nil end,
		frame = function() return Alert() end,
		set = function(x, y)
			D().pos = { x = x, y = y }
			Place()
		end,
		reset = function()
			D().pos = nil
			Place()
		end,
	})
end

------------------------------------------------------------------------
-- Aba "Cortar magias" (grupo Combate)
------------------------------------------------------------------------
-- exemplo animado: a barra do inimigo enche; a 1ª vez dá para cortar
-- (laranja), a 2ª não dá (cinza). O aviso aparece como na tela.
local function CutPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p)
	box:SetSize(NS.PREV_W - 24, 120)
	box:SetPoint("TOP", 0, -24)
	-- aviso (pequeno)
	local icon = box:CreateTexture(nil, "ARTWORK")
	icon:SetSize(30, 30)
	icon:SetPoint("TOPLEFT", 8, -6)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local glow = box:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetSize(56, 56)
	glow:SetPoint("CENTER", icon, "CENTER")
	local title = box:CreateFontString(nil, "OVERLAY")
	title:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
	title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
	local sub = box:CreateFontString(nil, "OVERLAY")
	sub:SetFont("Fonts\\ARIALN.TTF", 11, "OUTLINE")
	sub:SetTextColor(0.92, 0.9, 0.85)
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
	-- o inimigo e a barra dele
	local who = UI.Label(box, L.CUT_EX_ENEMY, "GameFontHighlightSmall", C.muted)
	who:SetPoint("TOPLEFT", 8, -58)
	local bar = CreateFrame("StatusBar", nil, box)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetSize(NS.PREV_W - 40, 12)
	bar:SetPoint("TOPLEFT", 8, -74)
	bar:SetMinMaxValues(0, 1)
	UI.Box(bar, C.line, { 0, 0, 0, 0.6 })
	local bt = bar:CreateFontString(nil, "OVERLAY")
	bt:SetFont("Fonts\\ARIALN.TTF", 10, "OUTLINE")
	bt:SetPoint("CENTER")
	local note = UI.Label(box, "", "GameFontHighlightSmall", C.dim)
	note:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6)
	note:SetPoint("RIGHT", box, "RIGHT", -8, 0)
	local off = UI.PreviewOff(p)
	local t, round = 0, 1
	p:SetScript("OnUpdate", function(_, e)
		local on = D().on and Mode() ~= nil
		off:SetShown(not on)
		t = t + e
		if t > 2.6 then t, round = 0, round % 2 + 1 end
		local cutOK = round == 1 -- 1ª: dá para cortar; 2ª: não dá
		bar:SetValue(math.min(1, t / 2.2))
		if cutOK then
			bar:SetStatusBarColor(1, 0.62, 0.12)
			bt:SetText(L.CUT_EX_SPELL1)
		else
			bar:SetStatusBarColor(0.55, 0.55, 0.58)
			bt:SetText(L.CUT_EX_SPELL2)
		end
		local mode = Mode()
		local id, text, color
		if cutOK and mine.cut and (mode == "cut" or mode == "both") then
			id, text, color = mine.cut, L.CUT_NOW, { 1, 0.62, 0.12 }
		elseif mine.stun and (mode == "stun" or mode == "both") and (not cutOK or not mine.cut) then
			id, text, color = mine.stun, L.STUN_NOW, { 0.55, 0.8, 1 }
		end
		local show = id ~= nil and t < 2.2
		icon:SetShown(show)
		glow:SetShown(show)
		title:SetShown(show)
		sub:SetShown(show)
		if show then
			icon:SetTexture(SpellIcon(id))
			glow:SetVertexColor(color[1], color[2], color[3])
			glow:SetAlpha(0.55 + 0.45 * math.abs(math.sin(t * 5)))
			title:SetText(text)
			title:SetTextColor(color[1], color[2], color[3])
			sub:SetText(cutOK and L.CUT_EX_SPELL1 or L.CUT_EX_SPELL2)
		end
		note:SetText(cutOK and L.CUT_EX_CAN or L.CUT_EX_CANT)
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.cut = CutPreview -- (o guia mostra o mesmo exemplo)

NS.AddPage({
	key = "cut", order = 20.4, title = L.CUT_TAB, sub = L.CUT_SUB, group = "combat", short = L.CUT_SHORT,
	icon = "Interface\\Icons\\Ability_Kick", desc = L.CUT_DESC,
	build = function(body, f)
		Learn()
		NS.HeaderSwitch(f, function() return D().on end, function(v)
			D().on = v and true or false
			Update(false)
			NS.Refresh()
		end)
		local card = NS.CardAt(body, L.SEC_CUT, 0, 234)
		-- uma linha para cada caso, com a habilidade que você escolhe:
		-- "Interromper com" (magias que dá para cortar) e "Atordoar com" (as que não dá)
		local X = 130
		local function SpellRow(y, kind, label, tip)
			local lbl = UI.TipLabel(card, label, tip)
			lbl:SetPoint("TOPLEFT", 14, y - 8)
			local list = kind == "cut" and mine.cuts or mine.stuns
			if #list == 0 then
				local none = UI.Label(card, L.CUT_HAS_NONE, "GameFontHighlight", C.muted)
				none:SetPoint("LEFT", lbl, "LEFT", X - 14, 0)
				return
			end
			local b = UI.Button(card, 220, 24, "", "flat")
			b:SetPoint("TOPLEFT", X, y)
			b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			local function Paint()
				local id = kind == "cut" and mine.cut or mine.stun
				if id then
					b.text:SetText("|T" .. SpellIcon(id) .. ":16|t  " .. SpellName(id))
					b.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
					UI.Paint(b.edge, C.gold)
				else
					b.text:SetText(L.CUT_OFF)
					b.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
					UI.Paint(b.edge, C.line)
				end
			end
			local function Tip(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(label, 1, 0.82, 0.2)
				GameTooltip:AddLine(tip, 0.85, 0.85, 0.85, true)
				if #list > 1 then GameTooltip:AddLine(L.CUT_CYCLE, 0.6, 0.6, 0.6, true) end
				GameTooltip:Show()
			end
			b:SetScript("OnClick", function(self, button)
				-- as que você conhece e, no fim, "Não avisar"
				local opts = {}
				for _, id in ipairs(list) do opts[#opts + 1] = id end
				opts[#opts + 1] = 0
				local cur = (kind == "cut" and mine.cut or mine.stun) or 0
				local k = #opts
				for i, id in ipairs(opts) do if id == cur then k = i end end
				local step = button == "RightButton" and -1 or 1
				Cut.SetSpell(kind, opts[(k - 1 + step) % #opts + 1])
				Update(false)
				NS.Refresh()
				Tip(self)
			end)
			b:SetScript("OnEnter", Tip)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			UI.track[#UI.track + 1] = { Update = Paint }
			Paint()
		end
		local y = -78
		local list = {}
		for _, id in ipairs(mine.cuts) do list[#list + 1] = id end
		for _, id in ipairs(mine.stuns) do list[#list + 1] = id end
		if #list > 0 then
			SpellRow(-34, "cut", L.CUT_WITH, L.CUT_WITH_TT)
			SpellRow(-68, "stun", L.STUN_WITH, L.STUN_WITH_TT)
		else
			local none = UI.Label(card, L.CUT_NONE, "GameFontHighlight", C.muted)
			none:SetPoint("TOPLEFT", 14, -44)
			none:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		end
		if #list > 0 then
			-- som: só com a habilidade pronta, sempre ou sem som
			local sl = UI.TipLabel(card, L.CUT_SOUND, L.CUT_SOUND_TIP)
			sl:SetPoint("TOPLEFT", 14, y - 42)
			UI.Chips(card, X, y - 34, 104, { { "ready", L.CUT_SND_READY }, { "always", L.CUT_SND_ALWAYS }, { "off", L.CUT_SND_OFF } },
				function() return Cut.SoundWhen() end,
				function(v)
					D().soundWhen = v
					NS.Refresh()
				end)
			-- lugar: em cima do inimigo ou fixo na tela (move pelo "Mover peças na tela")
			local wl = UI.TipLabel(card, L.CUT_WHERE, L.CUT_WHERE_TIP)
			wl:SetPoint("TOPLEFT", 14, y - 76)
			UI.Chips(card, X, y - 68, 150, { { "enemy", L.CUT_ON_ENEMY }, { "screen", L.CUT_ON_SCREEN } },
				function() return D().where or "enemy" end,
				function(v)
					D().where = v
					Update(false)
					NS.Refresh()
				end)
			-- alcance: só avisa com o inimigo ao alcance da sua habilidade, ou sempre
			local rl = UI.TipLabel(card, L.CUT_RANGE, L.CUT_RANGE_TIP)
			rl:SetPoint("TOPLEFT", 14, y - 110)
			UI.Chips(card, X, y - 102, 150, { { "range", L.CUT_RANGE_IN }, { "always", L.CUT_RANGE_ALL } },
				function() return D().range or "range" end,
				function(v)
					D().range = v
					Update(false)
					NS.Refresh()
				end)
		end
		CutPreview(card)
	end,
})
end
