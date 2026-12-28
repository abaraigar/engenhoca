-- Engenhoca - outras línguas no chat (sem internet: tudo com os dados do
-- IdiomasDados.lua)
--   Adivinhar a língua de uma mensagem (inglês / espanhol / português)
--   Sentido palavra por palavra (passar o mouse na etiqueta [EN] / [ES])
--   Palavras que o dicionário ainda não tem: anota só a palavra e quantas
--   vezes apareceu (sem a conversa, sem quem disse) para o dicionário crescer
--   Frases prontas: escolhe uma e ela entra escrita na caixa do chat
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local LG = {}
NS.Lang = LG
local previews = {} -- caixa de digitar -> faixa da prévia (montada mais abaixo)
local LD = NS.LangData or {}

local function Plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

------------------------------------------------------------------------
-- Dados: texto "palavra=sentido;..." vira tabela
------------------------------------------------------------------------
local function Parse(s)
	local t = {}
	for pair in (s or ""):gmatch("[^;\n]+") do
		local k, v = pair:match("^[ \t\r\n]*(.-)[ \t\r\n]*=[ \t\r\n]*(.-)[ \t\r\n]*$")
		if k and k ~= "" and v and v ~= "" then t[k] = v end
	end
	return t
end
local function Set(s)
	local t = {}
	for w in (s or ""):gmatch("[^ \t\r\n]+") do t[w] = true end
	return t
end
local DICT = { en = Parse(LD.EN), es = Parse(LD.ES) }
local MULTI = { en = Parse(LD.EN2), es = Parse(LD.ES2) }
local CONTRACT = Parse(LD.EN_CONTRACT)
for k, v in pairs(CONTRACT) do DICT.en[k] = DICT.en[k] or v end
for k, v in pairs(Parse(LD.EN_FIX)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX)) do MULTI.en[k] = v end
-- ajustes do caderno do chat
for k, v in pairs(Parse(LD.EN_FIX2)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX2)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX)) do MULTI.es[k] = v end
-- (segunda revisão do caderno, 23/12/2026)
for k, v in pairs(Parse(LD.EN_FIX3)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX3)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX3)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX3)) do MULTI.es[k] = v end
-- (terceira revisão do caderno, 26/12/2026)
for k, v in pairs(Parse(LD.EN_FIX4)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX4)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX4)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX4)) do MULTI.es[k] = v end
local GLOSS_ES = Parse(LD.GLOSS_ES)
local GLOSS_EN = Parse(LD.EN_GLOSS)
for k, v in pairs(Parse(LD.EN_GLOSS2)) do GLOSS_EN[k] = v end
for k, v in pairs(Parse(LD.EN_GLOSS3)) do GLOSS_EN[k] = v end
local MARK = { en = Set(LD.MARK_EN), es = Set(LD.MARK_ES), pt = Set(LD.MARK_PT) }
LG.DICT, LG.MARK = DICT, MARK

-- minúsculas (inclusive as letras com acento mais comuns)
local UPPER = { ["Á"] = "á", ["É"] = "é", ["Í"] = "í", ["Ó"] = "ó", ["Ú"] = "ú", ["Ñ"] = "ñ", ["Ã"] = "ã", ["Õ"] = "õ",
	["Â"] = "â", ["Ê"] = "ê", ["Ô"] = "ô", ["Ç"] = "ç", ["À"] = "à", ["Ü"] = "ü" }
local function Lower(s)
	-- só A-Z quando não há acentos (caminho rápido em C)
	if not s:find("[\128-\255]") then return s:lower() end
	s = s:gsub("[A-Z]", string.lower)
	return (s:gsub("\195[\128-\191]", UPPER))
end

-- texto limpo: sem cores, links (fica o nome do item), ícones
local function Clean(msg)
	-- (o WoW Forever também colore por qualidade: "|cnIQ3:")
	return (msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

-- palavras (letras, acentos e apóstrofo), na ordem
local function Words(msg)
	local out = {}
	local text = Clean(msg):gsub("%[.-%]", " ") -- (nome de item entre colchetes não conta)
	-- ¡ ¿ « » do espanhol não são letras (senão "¡tengo" vira palavra desconhecida)
	text = text:gsub("\194[\161\191\171\187]", " ")
	-- emoticons (:D, :P, ;D, :O, :), :() não viram palavra de 1 letra
	text = text:gsub("[:;][DPpOo%(%)/\\]", " ")
	for raw in text:gmatch("[%w\128-\255'%%]+") do
		local w = Lower(raw):gsub("^'+", ""):gsub("'+$", "")
		if w ~= "" then out[#out + 1] = w end
	end
	return out
end
LG.Words = Words

------------------------------------------------------------------------
-- Qual língua? (nil = português, ou sem certeza)
------------------------------------------------------------------------
-- palavras que não dizem a língua (servem em todas)
local NEUTRAL = { ok = 1, okay = 1, gg = 1, lol = 1, xd = 1, k = 1, kk = 1, no = 1, a = 1, o = 1, e = 1, y = 1, de = 1,
	la = 1, si = 1, sim = 1 }
-- sozinhas (uma palavra só) também não: as siglas já têm a explicação de termo
local NEUTRAL1 = { np = 1, ty = 1, thx = 1, brb = 1, afk = 1, omw = 1, idk = 1, gtg = 1 }
function LG.Detect(msg)
	if type(msg) ~= "string" or not Plain(msg) then return nil end
	local words = Words(msg)
	if #words == 0 then return nil end
	-- uma palavra só: só se for claramente de outra língua ("gracias", "hola",
	-- "thanks") e não existir em português; siglas ("ty", "lol") ficam com a explicação de termo
	if #words == 1 then
		local w = words[1]
		if #w < 2 or NEUTRAL[w] or NEUTRAL1[w] or MARK.pt[w] or (LG.IsPTWord and LG.IsPTWord(w)) then return nil end
		local terms = NS.Chat and NS.Chat.TERMS
		if terms and terms[w:upper()] then return nil end
		local es = MARK.es[w] or (DICT.es[w] and not DICT.en[w])
		local en = MARK.en[w] or (DICT.en[w] and not DICT.es[w])
		if es and not en then return "es" end
		if en and not es then return "en" end
		-- dicionário grande (palavra comprida: as curtas se confundem)
		if #w >= 4 and LG.Big then
			local bes, ben = LG.Big("es_pt", w), LG.Big("en_pt", w)
			if bes and not ben then return "es" end
			if ben and not bes then return "en" end
		end
		return nil
	end
	local sc = { en = 0, es = 0, pt = 0 }
	for wi, w in ipairs(words) do
		-- "e" (o espanhol usa "y"; "e" só antes de i/hi) e letras que o espanhol não tem
		if w == "e" and not (words[wi + 1] or ""):find("^h?i") then sc.pt = sc.pt + 1 end
		if not MARK.pt[w] and (w:find("ã", 1, true) or w:find("õ", 1, true) or w:find("ç", 1, true) or w:find("ê", 1, true)
			or w:find("ô", 1, true) or w:find("â", 1, true) or w:find("à", 1, true)) then
			sc.pt = sc.pt + 1
		end
		-- palavra de mais de uma língua ("no", "a"): não conta para nenhuma
		local me, ms, mp = MARK.en[w], MARK.es[w], MARK.pt[w]
		local n = (me and 1 or 0) + (ms and 1 or 0) + (mp and 1 or 0)
		if n == 1 and not NEUTRAL[w] then
			if me then sc.en = sc.en + 1
			elseif ms then sc.es = sc.es + 1
			elseif mp then sc.pt = sc.pt + 1 end
		end
		if not MARK.pt[w] and LG.IsLaugh and LG.IsLaugh(w) then sc.pt = sc.pt + 1 end
		-- palavra comprida que só existe em português ("conversando", "colocou", "entregando")
		if not MARK.pt[w] and #w >= 5 and not DICT.en[w] and not DICT.es[w] and LG.IsPTWord and LG.IsPTWord(w)
			and not (LG.Big and (LG.Big("en_pt", w) or LG.Big("es_pt", w))) then
			sc.pt = sc.pt + 1
		end
		-- palavra do dicionário que NÃO é também português conta meio ponto
		if not MARK.pt[w] then
			if DICT.en[w] and not DICT.es[w] then sc.en = sc.en + 0.5 end
			if DICT.es[w] and not DICT.en[w] then sc.es = sc.es + 0.5 end
			-- dicionário grande: palavra que não é do português ("nueva", "puedes")
			if not DICT.en[w] and not DICT.es[w] and #w >= 4 and LG.Big and not (LG.IsPTWord and LG.IsPTWord(w)) then
				local bes, ben = LG.Big("es_pt", w), LG.Big("en_pt", w)
				if bes and not ben then sc.es = sc.es + 0.5 end
				if ben and not bes then sc.en = sc.en + 0.5 end
			end
		end
	end
	for n = 2, 4 do
		for i = 1, #words - n + 1 do
			local key = table.concat(words, " ", i, i + n - 1)
			if MULTI.en[key] then sc.en = sc.en + 2 end
			if MULTI.es[key] then sc.es = sc.es + 2 end
		end
	end
	local best, second = "en", "es"
	if sc.es > sc.en then best, second = "es", "en" end
	if sc.pt >= sc[best] then return nil end
	if sc[best] < 1.5 or sc[best] < sc[second] + 0.5 or sc[best] < sc.pt + 1 then return nil end
	return best
end

------------------------------------------------------------------------
-- Sentido palavra por palavra
------------------------------------------------------------------------
local function First(g) return (g:match("^([^/]+)") or g) end

-- Dicionário grande (IdiomasGrande.lua, gerado do Wiktionary): só é lido na
-- primeira vez que a tradução precisa dele; o feito à mão vem sempre antes.
-- Direções: pt_en, pt_es (o que você escreve), en_pt, es_pt (o que chega).
local BIG = {}
-- Montado aos pedaços (2.000 palavras por quadro, alguns segundos ao todo): antes eram
-- 77 mil de uma vez, na primeira mensagem do chat, e o jogo travava um instante.
-- Enquanto não fica pronto, vale só o dicionário feito à mão.
local bigJob = {}
local bigDriver = CreateFrame("Frame")
bigDriver:Hide()
bigDriver:SetScript("OnUpdate", function(self)
	local dir, job = next(bigJob)
	if not dir then self:Hide() return end
	local s, pos, t = job.s, job.pos, job.t
	for _ = 1, 2000 do
		local a, b, k, v = s:find("([^;=\n]+)=([^;\n]+)", pos)
		if not a then
			BIG[dir] = t
			bigJob[dir] = nil
			return
		end
		t[k] = v
		pos = b + 1
	end
	job.pos = pos
end)
function LG.PrepBig(dir)
	if BIG[dir] or bigJob[dir] then return end
	local src = NS.LangBig and NS.LangBig[dir]
	if NS.LangBig then NS.LangBig[dir] = nil end -- (o texto vira tabela)
	if type(src) ~= "string" then BIG[dir] = {} return end
	bigJob[dir] = { s = src, pos = 1, t = {} }
	bigDriver:Show()
end
local function Big(dir, key)
	if not key or key == "" then return nil end
	local t = BIG[dir]
	if not t then
		LG.PrepBig(dir)
		return nil
	end
	return t[key]
end
LG.Big = Big

-- a palavra no dicionário (com plural, -ing, -ed... do inglês)
-- plural em português ("ano" -> "anos", "jogador" -> "jogadores"); só a 1ª palavra de "grupo de monstros"
local PLURAL_IRREG = {
	["mão"] = "mãos", ["irmão"] = "irmãos", ["chão"] = "chãos", ["grão"] = "grãos",
	["cristão"] = "cristãos", ["órfão"] = "órfãos", ["cidadão"] = "cidadãos",
	["bênção"] = "bênçãos", ["órgão"] = "órgãos", ["sótão"] = "sótãos",
	["pão"] = "pães", ["cão"] = "cães", ["alemão"] = "alemães", ["capitão"] = "capitães",
	["capelão"] = "capelães", ["mal"] = "males",
}
local function PluralPT(g)
	local f = g:match("^([^/]+)") or g
	local head, tail = f:match("^([^ \t\r\n]+)(.*)$")
	if not head or (tail ~= "" and not tail:find("^ d[aoe]s? ")) then return g end
	local p = PLURAL_IRREG[head]
	if p then return p .. tail end
	if head:find("ão$") then p = head:sub(1, -4) .. "ões"
	elseif head:find("al$") then p = head:sub(1, -3) .. "ais"
	elseif head:find("el$") then p = head:sub(1, -3) .. "éis"
	elseif head:find("ol$") then p = head:sub(1, -3) .. "óis"
	elseif head:find("m$") then p = head:sub(1, -2) .. "ns"
	elseif head:find("[rz]$") then p = head .. "es"
	elseif head:find("s$") then p = head
	else p = head .. "s" end
	return p .. tail
end
LG.PluralPT = PluralPT

local BOTH = {}
-- anúncio de encantamento: número colado no atributo ("16spellpower", "9def", "8%speed")
local STAT_PT = { str = "força", strg = "força", strength = "força", agi = "agilidade", agil = "agilidade",
	agility = "agilidade", sta = "vigor", stam = "vigor", stamina = "vigor", int = "intelecto", intel = "intelecto",
	intellect = "intelecto", spi = "espírito", spirit = "espírito", def = "defesa", defense = "defesa",
	sp = "poder mágico", spellpower = "poder mágico", ap = "poder de ataque", hp = "vida", mp5 = "mana a cada 5 s",
	speed = "velocidade", crit = "crítico", hit = "acerto", armor = "armadura", dmg = "dano", healing = "cura",
	aguante = "vigor", agilidad = "agilidade", fuerza = "força", intelecto = "intelecto", espiritu = "espírito",
	defensa = "defesa", velocidad = "velocidade" }
local function Lookup(lang, w)
	local sn, sk = w:match("^(%d+%%?)(%a+)$")
	if sn and STAT_PT[sk] then return "+" .. sn .. " " .. STAT_PT[sk] end
	if lang == "en" and GLOSS_EN[w] then return GLOSS_EN[w] end
	if lang == "es" and GLOSS_ES[w] then return GLOSS_ES[w] end
	local hand = DICT[lang]
	local d = BOTH[lang]
	if not d then
		d = setmetatable({}, { __index = function(_, k) return hand[k] or Big(lang .. "_pt", k) end })
		BOTH[lang] = d
	end
	if hand[w] then return hand[w] end
	local bw = Big(lang .. "_pt", w)
	if bw then return bw end
	if w:find("(%a)%1") then
		local function Squeeze(x, keep)
			local out, last, run = {}, nil, 0
			for c in x:gmatch(".") do
				if c == last then run = run + 1 else last, run = c, 1 end
				if run <= keep then out[#out + 1] = c end
			end
			return table.concat(out)
		end
		local one, two = Squeeze(w, 1), Squeeze(w, 2)
		for _, t in ipairs({ two, one }) do
			if t ~= w and (hand[t] or Big(lang .. "_pt", t)) then return hand[t] or Big(lang .. "_pt", t) end
		end
	end
	if lang == "en" then
		local n = w:match("^lf(%d+)m$")
		if n then return "procurando +" .. n end
		local tries = {}
		if w:sub(-3) == "ies" then tries[#tries + 1] = w:sub(1, -4) .. "y" end
		if w:sub(-3) == "ied" then tries[#tries + 1] = w:sub(1, -4) .. "y" end
		if w:sub(-2) == "es" then tries[#tries + 1] = w:sub(1, -3) end
		if w:sub(-1) == "s" then tries[#tries + 1] = w:sub(1, -2) end
		if w:sub(-3) == "ing" then
			local base = w:sub(1, -4)
			for _, t in ipairs({ base, base .. "e", base:sub(1, -2) }) do
				local g = d[t]
				if g then
					local f = g:match("^([^/]+)") or g
					-- (verbo em português termina em -r: beber -> bebendo, puxar -> puxando)
					if f:find("^[^ \t\r\n]+r$") then return f:sub(1, -2) .. "ndo" end
					return g
				end
			end
		end
		if w:sub(-2) == "ed" then
			tries[#tries + 1] = w:sub(1, -3)
			tries[#tries + 1] = w:sub(1, -2)
		end
		if w:sub(-2) == "ly" then tries[#tries + 1] = w:sub(1, -3) end
		for n, t in ipairs(tries) do
			local g = d[t]
			if g then
				-- "years" = anos (plural de nome; verbo em -r fica: "sells" = vender)
				local f = g:match("^([^/]+)") or g
				if w:sub(-1) == "s" and not w:find("ss$") and t ~= w:sub(1, -3) .. "" and not f:find("^[^ \t\r\n]+[aei]r$")
					and not f:find("^[^ \t\r\n]+[aei]r ") and not (w:sub(-2) == "ly") then
					return PluralPT(g)
				end
				return g
			end
		end
	else
		if w:sub(-2) == "es" and d[w:sub(1, -3)] then return d[w:sub(1, -3)] end
		if w:sub(-1) == "s" and d[w:sub(1, -2)] then return d[w:sub(1, -2)] end
		-- diminutivo: "monedita" = moedinha, "poquito" = pouquinho
		local stem, g2, pl = w:match("^(..+)it([ao])(s?)$")
		if stem then
			local base = d[stem .. g2]
			if base then
				local f = First(base)
				local root = f:match("^([^ \t\r\n]+)[ao]$")
				if root then return root .. (g2 == "a" and "inha" or "inho") .. pl end
				return f
			end
		end
		-- b e v têm o mesmo som em espanhol: "bagabunda" = vagabunda, "boy" = voy
		local swap = (w:sub(1, 1) == "b" and ("v" .. w:sub(2))) or (w:sub(1, 1) == "v" and ("b" .. w:sub(2))) or nil
		if swap and d[swap] then return d[swap] end
		if w:sub(-5) == "iendo" and #w > 6 then return w:sub(1, -6) .. "endo" end -- bebiendo -> bebendo
		if w:sub(-4) == "ando" and #w > 5 then return w end -- tirando, matando
	end
	return nil
end
LG.Lookup = Lookup

-- Erro de digitação no inglês ("thge", "shoudl", "lvoe", "becaus", "cna"): a palavra que
-- nenhum dicionário conhece vira a palavra conhecida a uma letra de distância. Ordem:
-- duas letras trocadas, uma sobrando, uma faltando; só vale se houver UMA candidata
-- (primeiro no dicionário feito à mão; o grande só para palavra comprida)
local TYPO_ABC = "abcdefghijklmnopqrstuvwxyz"
local typoCache = {}
local function TypoEN(w)
	local c = typoCache[w]
	if c ~= nil then return c or nil end
	local n = #w
	local function Edits(kind)
		local out = {}
		if kind == 1 then
			for k = (n == 3 and 2 or 1), n - 1 do
				local s = w:sub(1, k - 1) .. w:sub(k + 1, k + 1) .. w:sub(k, k) .. w:sub(k + 2)
				if s ~= w then out[#out + 1] = s end
			end
		elseif kind == 2 and n >= 4 then
			for k = 1, n do out[#out + 1] = w:sub(1, k - 1) .. w:sub(k + 1) end
		elseif kind == 3 and n >= 5 then
			for k = 0, n do
				for a = 1, 26 do out[#out + 1] = w:sub(1, k) .. TYPO_ABC:sub(a, a) .. w:sub(k + 1) end
			end
		end
		return out
	end
	local found, many
	for _, useBig in ipairs({ false, true }) do
		if many or (useBig and n < 6) then break end
		for kind = 1, 3 do
			local one
			for _, s in ipairs(Edits(kind)) do
				local ok = (not useBig and (DICT.en[s] or GLOSS_EN[s])) or (useBig and Big("en_pt", s))
				if ok and s ~= one then
					if one then many = true break end
					one = s
				end
			end
			if many then break end
			if one then found = one break end
		end
		if found then break end
	end
	typoCache[w] = found or false
	return found
end
LG.TypoEN = TypoEN

-- Gramática mínima do português na frase montada (inglês):
--   verbo no começo vira ordem/presente ("pull more" = "puxa mais")
--   depois de "anyone/who/he..." o verbo vai para "ele" ("anyone need" = "alguém precisa")
--   "me" depois do verbo vai para antes ("heal me" = "me cura", "can you res me" = "pode me ressuscitar")
--   artigo antes de palavra feminina ("the quest" = "a missão", "my mana" = "minha mana")
local SER, ESTAR, ESTAR_NEXT
local AUX_THAT = { ["do"] = 1, does = 1, did = 1, are = 1, is = 1, was = 1, were = 1, have = 1, has = 1, can = 1, will = 1 }
local NOUN_R = { lugar = 1, mar = 1, bar = 1, altar = 1, par = 1, lar = 1, jantar = 1, colar = 1, militar = 1, familiar = 1,
	healer = 1, healers = 1, particular = 1, popular = 1, similar = 1, celular = 1, solar = 1, pilar = 1, radar = 1, escolar = 1, mulher = 1, colher = 1,
	prazer = 1, quer = 1, poder = nil, dever = nil, talher = 1, ar = 1, elixir = 1, emir = 1, nadir = 1, faquir = 1, zafir = 1 }
local function IsVerb(s)
	if type(s) ~= "string" or s:find("[ \t|]") or NOUN_R[s] then return false end
	return s == "ir" or s:find(".[aei]r$") ~= nil
end
local IRREG = { ter = "tem", ir = "vai", ser = "é", estar = "está", fazer = "faz", querer = "quer", poder = "pode", ver = "vê",
	dar = "dá", vir = "vem", trazer = "traz", dizer = "diz", sair = "sai", cair = "cai", ler = "lê", saber = "sabe" }
local function Third(v)
	if IRREG[v] then return IRREG[v] end
	if v:find("ir$") then return v:sub(1, -3) .. "e" end
	return v:sub(1, -2)
end
LG.Third = Third
local MODAL = { can = 1, could = 1, will = 1, would = 1, should = 1, ["do"] = 1, does = 1, did = 1, may = 1, might = 1,
	must = 1, let = 1, to = 1, shall = 1, gonna = 1, wanna = 1, gotta = 1, ["not"] = 1, dont = 1, ["don't"] = 1, cant = 1,
	["can't"] = 1, wont = 1, ["won't"] = 1, lets = 1, ["let's"] = 1, shouldnt = 1, ["shouldn't"] = 1, wouldnt = 1,
	["wouldn't"] = 1, couldnt = 1, ["couldn't"] = 1 }
-- modais e semi-modais conjugados pelo sujeito (1=ele/você, 2=eu, 3=nós, 4=eles)
local MODAL_CONJ = {
	gonna = { "vai", "vou", "vamos", "vão" },
	will = { "vai", "vou", "vamos", "vão" },
	wanna = { "quer", "quero", "queremos", "querem" },
	gotta = { "tem que", "tenho que", "temos que", "têm que" },
	can = { "pode", "posso", "podemos", "podem" },
	cant = { "não pode", "não posso", "não podemos", "não podem" },
	["can't"] = { "não pode", "não posso", "não podemos", "não podem" },
	wont = { "não vai", "não vou", "não vamos", "não vão" },
	["won't"] = { "não vai", "não vou", "não vamos", "não vão" },
	could = { "poderia", "poderia", "poderíamos", "poderiam" },
	couldnt = { "não poderia", "não poderia", "não poderíamos", "não poderiam" },
	["couldn't"] = { "não poderia", "não poderia", "não poderíamos", "não poderiam" },
	should = { "deveria", "deveria", "deveríamos", "deveriam" },
	shouldnt = { "não deveria", "não deveria", "não deveríamos", "não deveriam" },
	["shouldn't"] = { "não deveria", "não deveria", "não deveríamos", "não deveriam" },
	would = { "iria", "iria", "iríamos", "iriam" },
	wouldnt = { "não iria", "não iria", "não iríamos", "não iriam" },
	["wouldn't"] = { "não iria", "não iria", "não iríamos", "não iriam" },
	must = { "deve", "devo", "devemos", "devem" },
}
local PERS = { i = 2, we = 3, they = 4, he = 1, she = 1, it = 1, you = 1, u = 1, ya = 1, yall = 4, ["y'all"] = 4 }
-- 1 = ele/você, 2 = eu, 3 = nós, 4 = eles
local IRR_P = { ter = { "tem", "tenho", "temos", "têm" }, ir = { "vai", "vou", "vamos", "vão" }, ser = { "é", "sou", "somos", "são" },
	estar = { "está", "estou", "estamos", "estão" }, fazer = { "faz", "faço", "fazemos", "fazem" }, poder = { "pode", "posso", "podemos", "podem" },
	querer = { "quer", "quero", "queremos", "querem" }, dar = { "dá", "dou", "damos", "dão" }, vir = { "vem", "venho", "vimos", "vêm" },
	ver = { "vê", "vejo", "vemos", "veem" }, dizer = { "diz", "digo", "dizemos", "dizem" }, saber = { "sabe", "sei", "sabemos", "sabem" } }
local function ConjPT(f, idx)
	idx = idx or 1
	if IRR_P[f] then return IRR_P[f][idx] end
	local stem, v = f:match("^(.-)([aei])r$")
	if not stem then return f end
	if idx == 2 then return stem .. "o" end
	if idx == 3 then return stem .. v .. "mos" end
	if idx == 4 then return stem .. (v == "a" and "am" or "em") end
	return stem .. (v == "a" and "a" or "e")
end
LG.ConjPT = ConjPT
local function Pick(s, idx)
	local parts = {}
	for x in s:gmatch("[^|]+") do parts[#parts + 1] = x end
	return parts[idx or 1] or parts[1]
end
local ARTICLE_AG
local SUBJ3 = { anyone = 1, someone = 1, somebody = 1, anybody = 1, who = 1, he = 1, she = 1, everyone = 1, everybody = 1,
	nobody = 1, boss = 1, tank = 1, healer = 1 }
local ARTICLE = { the = 1, a = 1, an = 1, my = 1, your = 1, this = 1, that = 1, his = 1, her = 1, our = 1, ur = 1, two = 1,
	these = 1, those = 1 }
local FEM_OF = { o = "a", os = "as", um = "uma", meu = "minha", seu = "sua", este = "esta", esse = "essa", nosso = "nossa",
	dele = "dele", dela = "dela", ["do"] = "da", no = "na", pelo = "pela", ao = "à", num = "numa", dum = "duma",
	meus = "minhas", seus = "suas", teu = "tua", dois = "duas", esses = "essas", estes = "estas", aqueles = "aquelas",
	aquele = "aquela", uns = "umas", nossos = "nossas", algum = "alguma", alguns = "algumas", nenhum = "nenhuma",
	muito = "muita", muitos = "muitas", todo = "toda", todos = "todas", outro = "outra", outros = "outras" }
local AGREE = { last = 1, first = 1, ["next"] = 1, other = 1, another = 1, same = 1, whole = 1, all = 1, every = 1, many = 1,
	some = 1, any = 1, no = 1, much = 1 }
local PLURAL_OF = { o = "os", a = "as", meu = "meus", minha = "minhas", seu = "seus", sua = "suas", esse = "esses", essa = "essas",
	este = "estes", esta = "estas", nosso = "nossos", nossa = "nossas", um = "uns", uma = "umas", aquele = "aqueles", aquela = "aquelas" }
local ARTICLE_ES = { el = 1, un = 1, mi = 1, tu = 1, su = 1, este = 1, ese = 1, del = 1, al = 1, nuestro = 1, mis = 1, tus = 1, sus = 1 }
local MASC_A = { dia = 1, mapa = 1, problema = 1, sistema = 1, tema = 1, clima = 1, idioma = 1, programa = 1, planeta = 1,
	cara = 1, guia = 1, aggro = 1, druida = 1, profeta = 1, pirata = 1, poeta = 1 }
local FEM_W = {}
for w in ("chave missão mão ponte parte sorte morte noite gente fonte torre classe pele rede árvore nave cor dor flor vez voz paz " ..
	"luz raiz cruz nuvem haste ordem prisão opção região reunião legião sessão saída entrada " ..
	"quest dungeon raid bag spec build skill"):gmatch("[^ ]+") do
	FEM_W[w] = 1
	FEM_W[(w:gsub("ão$", "ões"):gsub("([rzl])$", "%1es"):gsub("([^s])$", "%1s"))] = 1
end
local function Feminine(w)
	if MASC_A[w] then return false end
	if FEM_W[w] then return true end
	return (w:find("a$") or w:find("as$") or w:find("ção$") or w:find("ções$") or w:find("dade$") or w:find("gem$")) and true or false
end
ARTICLE_AG = setmetatable({}, { __index = function(_, k) return ARTICLE[k] or AGREE[k] end })
-- "we are" depois do pronome: ser (somos) ou estar (estamos: lugar, estado, pronto...)
SER = { i = "sou", we = "somos", you = "é", they = "são", he = "é", she = "é", it = "é", u = "é", guys = "são" }
ESTAR = { i = "estou", we = "estamos", you = "está", they = "estão", he = "está", she = "está", it = "está", u = "está", guys = "estão" }
ESTAR_NEXT = { here = 1, there = 1, ready = 1, done = 1, ok = 1, okay = 1, fine = 1, good = 1, late = 1, back = 1, dead = 1,
	almost = 1, at = 1, ["in"] = 1, on = 1, busy = 1, afk = 1, oom = 1, full = 1, close = 1, near = 1, lost = 1, tired = 1,
	sick = 1, home = 1, alive = 1, inside = 1, outside = 1, sorry = 1, still = 1, already = 1, so = 1, very = 1, too = 1 }
-- adjetivos do inglês que vão para depois do nome em português
local EN_ADJ = {}
for w in ("new old good bad big small little great nice beautiful strong weak fast slow rare epic legendary blue red " ..
	"green black white golden full empty easy hard cheap expensive cool awesome huge tiny better worse dark bright " ..
	"orange purple yellow pink gray grey brown hidden future invisible nameless"):gmatch("[^ \t\r\n]+") do
	EN_ADJ[w] = 1
end
-- palavras que não são nome de coisa (depois de "this/that": "that is" = "isso é", não "esse é")
local NOT_NOUN = { no = 1, yes = 1, right = 1, is = 1, was = 1, are = 1, will = 1, can = 1, could = 1, should = 1, would = 1, one = 1, too = 1, also = 1,
	["and"] = 1, ["or"] = 1, ["for"] = 1, to = 1, ["in"] = 1, on = 1, at = 1, with = 1, please = 1, pls = 1, plz = 1, so = 1,
	["if"] = 1, but = 1, lol = 1, guy = 1, guys = 1, ok = 1, now = 1, again = 1, ["?"] = 1 }

-- quem faz a ação do verbo na posição i ("we just got" = nós; "we dont need" = nós;
-- "did we miss" = nós, no passado; "dont heal" no começo = ordem)
local SKIP_ADV = { just = 1, still = 1, already = 1, also = 1, never = 1, really = 1, all = 1, finally = 1, both = 1,
	actually = 1, even = 1, only = 1, probably = 1, prolly = 1, now = 1, ["then"] = 1 }
local NEG_PRES = { dont = 1, ["don't"] = 1, doesnt = 1, ["doesn't"] = 1, ["not"] = 1 }
local NEG_PAST = { didnt = 1, ["didn't"] = 1, havent = 1, ["haven't"] = 1, hasnt = 1, ["hasn't"] = 1 }
local function SubjectOf(words, i)
	local j, past, neg = i - 1, false, false
	while j >= 1 and SKIP_ADV[words[j]] do j = j - 1 end
	if j >= 1 and NEG_PAST[words[j]] then past, neg, j = true, true, j - 1
	elseif j >= 1 and NEG_PRES[words[j]] then neg, j = true, j - 1 end
	while j >= 1 and SKIP_ADV[words[j]] do j = j - 1 end
	local w = words[j]
	local idx = w and (PERS[w] or (SUBJ3[w] and 1 or nil))
	-- "the dogs can see" = "os cachorros podem ver"
	if not idx and w and #w > 3 and w:sub(-1) == "s" and not w:find("ss$") and ({ the = 1, my = 1, your = 1, these = 1,
		those = 1, all = 1, our = 1, their = 1 })[words[j - 1] or ""] then idx = 4 end
	if w == "guys" and (words[j - 1] == "u" or words[j - 1] == "you") then idx, j = 4, j - 1 end
	if idx then
		local a = words[j - 1]
		if a and ARTICLE[a] then a = words[j - 2] end
		if a == "did" then past = true
		elseif a and MODAL[a] and a ~= "do" and a ~= "does" then return nil end
		return idx, past
	end
	if neg and j < 1 then return nil, past, true end
	if past then return 2, true end -- "didnt see" sem quem = eu
	return nil
end
-- só "ok / agora / só..." antes: começo da frase (ordem: "kk now just kill" = "ok agora só mata")
local START_SKIP = { ok = 1, okay = 1, kk = 1, k = 1, now = 1, just = 1, so = 1, ["then"] = 1, pls = 1, please = 1, plz = 1,
	lol = 1, hey = 1, yo = 1, yes = 1, yeah = 1, yep = 1, ya = 1, alright = 1, also = 1, guys = 1, mage = 1, hunter = 1, druid = 1,
	tank = 1, healer = 1, priest = 1, pally = 1, rogue = 1, warrior = 1, shaman = 1, shammy = 1, warlock = 1, lock = 1, ["and"] = 1 }
local function AtStart(words, i)
	if i <= 1 then return true end
	for j = i - 1, 1, -1 do if not START_SKIP[words[j]] then return false end end
	return true
end
-- passado do português (1 = ele/você, 2 = eu, 3 = nós, 4 = eles)
local IRR_PAST = { ser = { "foi", "fui", "fomos", "foram" }, ir = { "foi", "fui", "fomos", "foram" },
	ter = { "teve", "tive", "tivemos", "tiveram" }, fazer = { "fez", "fiz", "fizemos", "fizeram" },
	poder = { "pôde", "pude", "pudemos", "puderam" }, ver = { "viu", "vi", "vimos", "viram" }, dar = { "deu", "dei", "demos", "deram" },
	estar = { "esteve", "estive", "estivemos", "estiveram" }, saber = { "soube", "soube", "soubemos", "souberam" },
	querer = { "quis", "quis", "quisemos", "quiseram" }, dizer = { "disse", "disse", "dissemos", "disseram" },
	trazer = { "trouxe", "trouxe", "trouxemos", "trouxeram" }, vir = { "veio", "vim", "viemos", "vieram" } }
local function PastPT(f, idx)
	idx = idx or 1
	if IRR_PAST[f] then return IRR_PAST[f][idx] end
	local stem, v = f:match("^(.-)([aei])r$")
	if not stem then return f end
	if v == "a" then
		if idx == 2 then
			if stem:find("c$") then return stem:sub(1, -2) .. "quei" end
			if stem:find("g$") then return stem .. "uei" end
			if stem:find("ç$") then return stem:sub(1, -3) .. "cei" end
			return stem .. "ei"
		end
		return stem .. ({ "ou", "ei", "amos", "aram" })[idx]
	elseif v == "e" then return stem .. ({ "eu", "i", "emos", "eram" })[idx] end
	return stem .. ({ "iu", "i", "imos", "iram" })[idx]
end
LG.PastPT = PastPT
local TO_DROP = { want = 1, wants = 1, wanted = 1, need = 1, needs = 1, needed = 1, try = 1, tries = 1, tried = 1, like = 1,
	likes = 1, liked = 1, love = 1, forgot = 1, forget = 1, gonna = 1, going = 1, ["start"] = 1, started = 1, decided = 1 }
-- nome em inglês que em português parece verbo ("power" = "poder", não "pode")
local EN_NOUN = { power = 1, powers = 1 }
local PREP = { ["in"] = 1, on = 1, ["for"] = 1, with = 1, to = 1, at = 1, of = 1, from = 1, into = 1, about = 1 }
-- "so" antes de adjetivo = "tão" ("so valuable" = "tão valioso")
local SO_ADJ = { valuable = 1, fat = 1, far = 1, long = 1, close = 1, lost = 1, slow = 1, fast = 1, good = 1, bad = 1, cool = 1,
	easy = 1, strong = 1, weak = 1, cheap = 1, expensive = 1, big = 1, small = 1, lucky = 1, tired = 1, op = 1, ez = 1, annoying = 1,
	funny = 1, stupid = 1, slowly = 1, quick = 1, quickly = 1, close = 1, high = 1, low = 1 }
-- depois de "estar/ser": "lost" = perdido (não "perdeu"), "dead" = morto...
local BE_PREV = { im = 1, ["i'm"] = 1, is = 1, are = 1, am = 1, r = 1, was = 1, were = 1, be = 1, its = 1, ["it's"] = 1,
	["we're"] = 1, ["you're"] = 1, youre = 1, ["they're"] = 1, ["he's"] = 1, ["she's"] = 1, get = 1, guys = 1, still = 1, pretty = 1 }
local ADJ_BE = { lost = "perdido", dead = "morto", stuck = "preso", busy = "ocupado", tired = "cansado", ready = "pronto",
	bugged = "bugado", full = "cheio", good = "bem", done = "pronto", back = "de volta", sure = "certo", late = "atrasado",
	open = "aberto", closed = "fechado" }
-- depois de "ur": função, classe ou jeito de ser = "você é" ("ur healer", "ur so lucky");
-- o resto é coisa sua ("ur egg" = "seu ovo")
local UR_BE = { healer = 1, tank = 1, dps = 1, mage = 1, priest = 1, warrior = 1, rogue = 1, hunter = 1, druid = 1, shaman = 1,
	paladin = 1, pally = 1, warlock = 1, lock = 1, so = 1, too = 1, very = 1, the = 1, a = 1, an = 1, ["not"] = 1, gonna = 1,
	welcome = 1, right = 1, wrong = 1, lucky = 1, crazy = 1, funny = 1, best = 1, insane = 1, op = 1, just = 1, always = 1,
	never = 1, still = 1, already = 1, really = 1, such = 1, like = 1, awesome = 1, amazing = 1, kidding = 1 }
local STATE_NEXT = { here = 1, there = 1, down = 1, up = 1, over = 1, offline = 1, online = 1, bugged = 1, stuck = 1,
	outside = 1, inside = 1, ready = 1, done = 1, dead = 1, back = 1, lost = 1, at = 1, ["in"] = 1, on = 1, busy = 1, afk = 1,
	oom = 1, full = 1, close = 1, near = 1, alive = 1, home = 1, almost = 1, ok = 1, okay = 1, fine = 1, late = 1, behind = 1 }
-- "X quest" = "missão de X" ("necklace quest" = "missão de colar")
local HEAD = { quest = 1, quests = 1, buff = 1, water = 1, enchant = 1, bank = 1, item = 1, items = 1, area = 1, side = 1, spirit = 1,
	money = 1, machine = 1, drops = 1, chain = 1, armor = 1, set = 1, potion = 1, potions = 1, mount = 1, run = 1 }
local NOT_HEAD_N = { the = 1, a = 1, an = 1, ["and"] = 1, ["or"] = 1, but = 1, so = 1, no = 1, ["not"] = 1, all = 1, any = 1,
	some = 1, more = 1, most = 1, every = 1, each = 1, last = 1, first = 1, next = 1, one = 1, other = 1, another = 1, same = 1,
	need = 1, needs = 1, get = 1, got = 1, have = 1, has = 1, share = 1, ["do"] = 1, take = 1, my = 1, your = 1, ur = 1, our = 1,
	their = 1, his = 1, her = 1, this = 1, that = 1, these = 1, those = 1, i = 1, you = 1, u = 1, we = 1, they = 1, he = 1,
	she = 1, it = 1, just = 1, now = 1, ["then"] = 1, here = 1, there = 1, very = 1, really = 1, too = 1, lf = 1, wtb = 1, wts = 1,
	lfg = 1, lfm = 1, free = 1, good = 1, new = 1, easy = 1, ["for"] = 1, ["in"] = 1, on = 1, at = 1, to = 1, of = 1, with = 1,
	from = 1, inv = 1, invite = 1, pls = 1, please = 1, can = 1, will = 1, use = 1, kill = 1, start = 1, finish = 1, ["end"] = 1,
	through = 1, by = 1, over = 1, under = 1, after = 1, before = 1, about = 1, into = 1, near = 1, behind = 1, around = 1,
	without = 1, across = 1, up = 1, down = 1, out = 1, off = 1, is = 1, are = 1, was = 1, were = 1, be = 1, am = 1, r = 1,
	yes = 1, ok = 1, right = 1, also = 1, still = 1, even = 1, every = 1 }
-- "em o" = "no", "de a" = "da"...
local CONTR = { { "em o", "no" }, { "em a", "na" }, { "em os", "nos" }, { "em as", "nas" }, { "de o", "do" }, { "de a", "da" },
	{ "de os", "dos" }, { "de as", "das" }, { "em um", "num" }, { "em uma", "numa" }, { "por o", "pelo" }, { "por a", "pela" },
	{ "por os", "pelos" }, { "por as", "pelas" }, { "em ele", "nele" }, { "em ela", "nela" }, { "de ele", "dele" },
	{ "de ela", "dela" }, { "em eles", "neles" }, { "de eles", "deles" }, { "em esse", "nesse" }, { "em essa", "nessa" },
	{ "em este", "neste" }, { "em esta", "nesta" }, { "em isso", "nisso" }, { "em isto", "nisto" }, { "de esse", "desse" },
	{ "de essa", "dessa" }, { "de este", "deste" }, { "de esta", "desta" }, { "de isso", "disso" }, { "de isto", "disto" },
	{ "em seu", "no seu" }, { "em sua", "na sua" }, { "em seus", "nos seus" }, { "em suas", "nas suas" },
	{ "em meu", "no meu" }, { "em minha", "na minha" }, { "em nosso", "no nosso" }, { "em nossa", "na nossa" },
	{ "a o", "ao" }, { "a os", "aos" }, { "a a", "à" }, { "a as", "às" },
	{ "de esses", "desses" }, { "de essas", "dessas" }, { "em esses", "nesses" }, { "em essas", "nessas" },
	{ "de estes", "destes" }, { "de estas", "destas" },
	{ "de um", "de um" }, { "de algo", "de algo" } }
-- acertos finais (valem também para o que sai da memória e dos moldes):
-- "sair a instância" = "sair da instância"; "dentro a" = "dentro da"; "vou ir" = "vou";
-- "pode ver você" = "pode te ver". Recebe e devolve com espaço nas pontas.
function LG.Tidy(s)
	for _, v in ipairs({ "sair", "saindo", "saí", "dentro", "fora", "perto", "longe" }) do
		s = s:gsub(" " .. v .. " (o) ", " " .. v .. " d%1 "):gsub(" " .. v .. " (a) ", " " .. v .. " d%1 ")
			:gsub(" " .. v .. " (os) ", " " .. v .. " d%1 "):gsub(" " .. v .. " (as) ", " " .. v .. " d%1 ")
	end
	-- "você sai a masmorra" = "sai da"; mas "quando sai o buff" fica
	s = s:gsub(" (%S+) (sai[ua]?) (os?) ", function(p, v, a) if p == "quando" or p == "que" then return nil end return " " .. p .. " " .. v .. " d" .. a .. " " end)
	s = s:gsub(" (%S+) (sai[ua]?) (as?) ", function(p, v, a) if p == "quando" or p == "que" then return nil end return " " .. p .. " " .. v .. " d" .. a .. " " end)
	s = s:gsub(" vou ir ", " vou "):gsub(" vai ir ", " vai "):gsub(" vamos ir ", " vamos "):gsub(" vão ir ", " vão ")
	s = s:gsub(" ver você ", " te ver "):gsub(" ver vocês ", " ver vocês ")
	return s
end
local function Polish(s)
	s = " " .. s .. " "
	for _ = 1, 2 do
		for _, c in ipairs(CONTR) do s = s:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
	end
	-- "nós precisamos" = "precisamos"; "eu estou" = "estou" (o verbo já diz quem é)
	s = s:gsub(" nós (não )", " %1"):gsub(" nós ([^ |]+mos) ", " %1 "):gsub(" não ([^ |]+mos) ", " não %1 ")
	for _, a in ipairs({ "ainda", "já", "só", "também", "nunca", "ainda não", "já não", "só não", "nunca mais" }) do
		s = s:gsub(" nós " .. a .. " ([^ |]+mos) ", " " .. a .. " %1 ")
	end
	s = s:gsub(" eu estou ", " estou "):gsub(" acho que não eu ", " acho que não ")
	s = s:gsub(" de de ", " de "):gsub(" em em ", " em "):gsub(" para para ", " para ")
	s = LG.Tidy(s)
	s = s:gsub(" fazer um pouco de dano ", " dar um pouco de dano "):gsub(" fazer dano ", " dar dano ")
	s = s:gsub(" fazendo dano ", " dando dano "):gsub(" fez dano ", " deu dano ")
	return (s:gsub("^ +", ""):gsub(" +$", ""))
end
LG.Polish = Polish

local DET_PRE = { the = 1, a = 1, an = 1, my = 1, your = 1, ur = 1, his = 1, her = 1, our = 1, their = 1,
	this = 1, that = 1, these = 1, those = 1, some = 1, any = 1, no = 1, one = 1, two = 1, every = 1, each = 1,
	good = 1, bad = 1, nice = 1, great = 1, big = 1, small = 1, last = 1, next = 1, first = 1, rare = 1, epic = 1 }
local VERB_PRE = { to = 1, can = 1, could = 1, will = 1, would = 1, should = 1, must = 1, may = 1, might = 1,
	["do"] = 1, does = 1, did = 1, dont = 1, ["don't"] = 1, didnt = 1, ["didn't"] = 1, cant = 1, ["can't"] = 1,
	wont = 1, ["won't"] = 1, i = 1, you = 1, u = 1, we = 1, they = 1, he = 1, she = 1, pls = 1, please = 1, plz = 1 }
local ADJ_MOD = { very = 1, so = 1, really = 1, too = 1, pretty = 1, super = 1, quite = 1, extremely = 1 }
-- Desambiguação leve por classe gramatical: { v = verbo, n = substantivo, adj = adjetivo }
local POS_SENSE = {
	watch = { v = "assistir", n = "relógio" },
	pull = { v = "puxar", n = "puxada" },
	drop = { v = "dropar", n = "drop" },
	roll = { v = "rolar", n = "rolagem" },
	run = { v = "correr", n = "run" },
	heal = { v = "curar", n = "cura" },
	light = { v = "acender", n = "luz", adj = "leve" },
	back = { n = "costas", v = "voltar" },
	left = { v = "saiu", n = "esquerda", adj = "esquerdo" },
	right = { n = "direita", adj = "certo" },
	mean = { v = "significar", adj = "malvado" },
	mine = { n = "mina" },
	kind = { n = "tipo", adj = "gentil" },
	well = { n = "poço" },
	fly = { v = "voar", n = "mosca" },
	use = { v = "usar", n = "uso" },
	check = { v = "checar", n = "checagem" },
	trade = { v = "trocar", n = "troca" },
	hit = { v = "bater", n = "golpe" },
	save = { v = "salvar", n = "salvamento" },
	miss = { v = "errar", n = "erro" },
	ring = { v = "tocar", n = "anel" },
	cast = { v = "lançar", n = "conjuração" },
	crit = { v = "critar", n = "crítico" },
	wipe = { v = "morrer", n = "wipe" },
	tank = { v = "tankar", n = "tank" },
	help = { v = "ajudar", n = "ajuda" },
	drink = { v = "beber", n = "bebida" },
}
local function ContextSense(words, i, g)
	local w = words[i]
	local entry = POS_SENSE[w]
	if not entry then return g end
	local prev, nx = words[i - 1], words[i + 1]
	if #words == 1 and entry.n and entry.v then return entry.n end
	-- "turn left" / "go right" / "on the left"
	if (w == "left" or w == "right") and (prev == "turn" or prev == "go" or prev == "the" or prev == "to" or prev == "on") then
		return entry.n or g
	end
	if w == "back" and (prev == "im" or prev == "i'm" or prev == "be" or prev == "come" or prev == "go" or prev == "get" or prev == "welcome") then
		return "de volta"
	end
	if w == "mine" and (prev == "the" or prev == "a" or prev == "in" or prev == "to" or prev == "gold" or prev == "iron" or prev == "copper") then
		return entry.n
	end
	if entry.adj and ((prev and ADJ_MOD[prev]) or (nx and not VERB_PRE[nx] and not DET_PRE[nx] and not EN_ADJ[nx] and (prev == "a" or prev == "the" or prev == "is" or prev == "was"))) then
		return entry.adj
	end
	if entry.n and prev and DET_PRE[prev] and not (nx and VERB_PRE[nx]) then
		return entry.n
	end
	if entry.v and (i == 1 or (prev and VERB_PRE[prev])) then
		return entry.v
	end
	return g
end

-- Desambiguação leve para espanhol -> português
local ES_SOLO_BE = { estoy = 1, esta = 1, ["está"] = 1, estas = 1, ["estás"] = 1, voy = 1, va = 1, vamos = 1, van = 1, vine = 1, vino = 1, quedo = 1, ["quedó"] = 1, solo = 1 }
local function ContextSenseES(words, i, g)
	local w = words[i]
	local prev, nx = words[i - 1], words[i + 1]
	if w == "solo" then
		if prev and ES_SOLO_BE[prev] and (not nx or not VERB_PRE[nx]) then return "sozinho" end
		return "só"
	elseif w == "listo" or w == "lista" then
		-- "listo" sozinho no chat é "pronto"; "es/muy listo" = esperto
		if prev == "muy" or prev == "es" or prev == "eres" or prev == "tan" or prev == "mas" then return w == "lista" and "esperta" or "esperto" end
		return w == "lista" and "pronta" or "pronto"
	elseif w == "como" then
		if prev == "yo" then return "como (verbo)" end
		return "como"
	elseif w == "para" then
		if prev == "no" or (not nx) then return "para" end
		return "para"
	elseif w == "luego" then
		return "depois"
	elseif w == "sobre" then
		return "sobre"
	end
	return g
end

-- passado irregular do inglês -> infinitivo em português (conjuga pela pessoa: "they came" = "eles vieram")
local PAST_INF = { came = "vir", went = "ir", ran = "correr", died = "morrer", saw = "ver", gave = "dar", took = "pegar",
	found = "achar", said = "dizer", made = "fazer", brought = "trazer", bought = "comprar", sold = "vender", forgot = "esquecer",
	fell = "cair", won = "ganhar", knew = "saber", thought = "achar", heard = "ouvir", felt = "sentir", sent = "mandar",
	ate = "comer", drank = "beber", left = "sair", got = "pegar", had = "ter", killed = "matar", pulled = "puxar" }
-- particípio depois de "have": "i've seen" = "já vi"
local PP_INF = { seen = "ver", been = "estar", done = "fazer", gone = "ir", got = "pegar", gotten = "pegar", had = "ter",
	made = "fazer", taken = "pegar", given = "dar", beaten = "vencer", beat = "vencer", killed = "matar", finished = "terminar",
	completed = "completar", heard = "ouvir", found = "achar", run = "fazer", ran = "fazer", played = "jogar", tried = "tentar",
	used = "usar", met = "conhecer", lost = "perder", won = "ganhar", died = "morrer", read = "ler", forgot = "esquecer" }
local HAVE_PP = { ive = 2, ["i've"] = 2, weve = 3, ["we've"] = 3, youve = 1, ["you've"] = 1, theyve = 4, ["they've"] = 4,
	have = 0, has = 1 }
-- "im"/"was" + not/advérbio: o advérbio vai antes ("i'm already" = "já estou", "i'm not" = "não estou")
local BE_SWAP = { im = 1, ["i'm"] = 1, was = 1, were = 1, its = 1, ["it's"] = 1, ["we're"] = 1, ["they're"] = 1,
	["you're"] = 1, youre = 1, ["he's"] = 1, ["she's"] = 1, theyre = 1, hes = 1, shes = 1 }
local BE_ADV = { ["not"] = 1, already = 1, still = 1, also = 1, never = 1, always = 1, really = 1, just = 1 }
-- "so/too/very" + isto = "muito" ("im so confused" = "estou muito confuso")
local MUCH_ADJ = { happy = 1, sad = 1, glad = 1, sorry = 1, hard = 1, nice = 1, weird = 1, dumb = 1, sick = 1, hot = 1, cold = 1,
	angry = 1, mad = 1, sure = 1, scary = 1, cute = 1, lame = 1, boring = 1, fun = 1, much = 1, many = 1, tanky = 1, squishy = 1,
	confused = 1, scared = 1, excited = 1, bored = 1, tired = 1, lost = 1, close = 1, lucky = 1 }
-- função/classe depois de "im": "sou" ("im healer" = "sou healer"); o resto, "estou"
local ROLE = { healer = 1, tank = 1, dps = 1, mage = 1, priest = 1, warrior = 1, rogue = 1, hunter = 1, druid = 1, shaman = 1,
	paladin = 1, pally = 1, warlock = 1, lock = 1, new = 1, leader = 1, lead = 1, main = 1, alt = 1, resto = 1, holy = 1,
	feral = 1, prot = 1, ret = 1, arms = 1, fury = 1, combat = 1, horde = 1, alliance = 1, from = 1, brazilian = 1, noob = 1 }

-- devolve: a frase montada, a lista { palavra, sentido }, e as desconhecidas
local function GlossWords(msg, lang)
	local words = Words(msg)
	-- "do not" / "does not" / "did not" = "dont" / "doesnt" / "didnt" (o "não" já sabe conjugar)
	if lang == "en" then
		local m, k = {}, 1
		while k <= #words do
			local w1, w2 = words[k], words[k + 1]
			if w2 == "not" and (w1 == "do" or w1 == "does" or w1 == "did") then
				m[#m + 1] = w1 .. "nt"
				k = k + 2
			else
				m[#m + 1] = w1
				k = k + 1
			end
		end
		words = m
		-- erro de digitação: "thge" = "the", "shoudl" = "should". Só palavra que ninguém conhece:
		-- fica de fora nome próprio (maiúscula no meio da frase), palavra do português ou do
		-- espanhol ("vendo", "por"), forma de verbo e parte de expressão conhecida ("at least")
		local caps = {}
		for pos, raw in Clean(msg):gmatch("()(%u%l+)") do
			if pos > 1 then caps[raw:lower()] = true end
		end
		local function InMulti(k)
			for n = 2, 4 do
				for a = k - n + 1, k do
					if a >= 1 and a + n - 1 <= #words and MULTI.en[table.concat(words, " ", a, a + n - 1)] then return true end
				end
			end
			return false
		end
		for k, w in ipairs(words) do
			if #w >= 3 and w:find("^%l+$") and not caps[w] and not MULTI.en[w] and not Lookup("en", w)
				and not DICT.es[w] and not Big("es_pt", w) and not (LG.IsPTWord and LG.IsPTWord(w))
				and not Big("en_pt", "~p:" .. w) and not Big("en_pt", "~v:" .. w) and not InMulti(k) then
				local fix = TypoEN(w)
				if fix then words[k] = fix end
			end
		end
		-- "ill go" = "i'll go" (antes de verbo); "id be" = "i'd be"
		for k, w in ipairs(words) do
			local nx = words[k + 1]
			if (w == "ill" or w == "id") and nx and (k == 1 or AtStart(words, k)) then
				local f = First(Lookup("en", nx) or "")
				if IsVerb(f) or nx == "be" then words[k] = (w == "ill") and "i'll" or "i'd" end
			end
		end
		-- "i'm not" / "was already": advérbio antes do verbo
		local k = 1
		while k < #words do
			if BE_SWAP[words[k]] and BE_ADV[words[k + 1]] then
				words[k], words[k + 1] = words[k + 1], words[k]
				k = k + 2
			else
				k = k + 1
			end
		end
	end
	local parts, list, unknown = {}, {}, {}
	local srcs, verbs = {}, {}
	local lastSi
	local i = 1
	while i <= #words do
		local w = words[i]
		local hit, used
		for n = 4, 2, -1 do
			if i + n - 1 <= #words then
				local key = table.concat(words, " ", i, i + n - 1)
				if MULTI[lang][key] and not (lang == "en" and key:find("^see you") and not AtStart(words, i)) then
					hit, used = MULTI[lang][key], n break
				end
			end
		end
		if hit then
			-- no começo da frase, expressão que começa com verbo vira ordem ("dont leave the group" = "não sai do grupo")
			local v1, rest = hit:match("^([^ ]+)(.*)$")
			if lang == "en" and v1 and IsVerb(v1) and w ~= "to" and (AtStart(words, i)
				or (NEG_PRES[words[i - 1] or ""] and AtStart(words, i - 1))) then
				hit = Third(v1) .. rest
			end
			parts[#parts + 1] = hit
			-- expressão que termina em verbo ("vou ressuscitar") conta como verbo
			verbs[#parts] = IsVerb(hit:match("([^ \t\r\n]+)$")) or nil
			list[#list + 1] = { table.concat(words, " ", i, i + used - 1), hit }
			i = i + used
		elseif lang == "en" and (w == "do" or w == "does" or w == "did") and words[i + 1]
			and (((PERS[words[i + 1]] or SUBJ3[words[i + 1]]) and words[i + 2])
				or (ARTICLE[words[i + 1]] and words[i + 3])) then
			-- pergunta: "how do we do it" = "como fazemos isso" (o "do" só marca a pergunta)
			i = i + 1
		elseif lang == "en" and w == "to" and (verbs[#parts] or TO_DROP[words[i - 1] or ""]) and words[i + 1]
			and IsVerb(First(Lookup("en", words[i + 1]) or "")) then
			-- "want to see" = "quer ver"; "forgot to get" = "esqueci de pegar"
			if words[i - 1] == "forgot" or words[i - 1] == "forget" then parts[#parts + 1] = "de" end
			i = i + 1
		elseif lang == "en" and (w == "have" or w == "has" or w == "had" or w == "gotta") and words[i + 1] == "to" and words[i + 2]
			and IsVerb(First(Lookup("en", words[i + 2]) or "")) then
			-- "I have to leave" = "tenho que sair"; "had to" = "tive que"
			local si = (SubjectOf(words, i)) or ((i == 1 or AtStart(words, i)) and 2) or 1
			parts[#parts + 1] = ((w == "had") and PastPT("ter", si) or ConjPT("ter", si)) .. " que"
			list[#list + 1] = { w .. " to", parts[#parts] }
			i = i + 2
		elseif lang == "en" and HAVE_PP[w] and words[i + 1] and (PP_INF[words[i + 1]]
			or (words[i + 1]:sub(-2) == "ed" and IsVerb(First(Lookup("en", words[i + 1]:sub(1, -3)) or Lookup("en", words[i + 1]:sub(1, -2)) or ""))))
			and not (w == "have" and not SubjectOf(words, i)) and not (w == "has" and i == 1) then
			-- "i've seen that drop" = "já vi esse drop"; "we have finished" = "já terminamos"
			local p = words[i + 1]
			local si = HAVE_PP[w] ~= 0 and HAVE_PP[w] or (SubjectOf(words, i)) or 1
			if w == "has" then si = 1 end
			local inf = PP_INF[p] or First(Lookup("en", p:sub(1, -3)) or Lookup("en", p:sub(1, -2)) or "")
			parts[#parts + 1] = "já " .. PastPT(inf, si)
			verbs[#parts] = true
			list[#list + 1] = { w .. " " .. p, parts[#parts] }
			i = i + 2
		elseif lang == "en" and tonumber(w) and words[i + 1] == "more" then
			parts[#parts + 1] = "mais " .. w
			i = i + 2
		elseif lang == "en" and w == "me" and verbs[#parts] then
			-- "heal me" = "me cura"; "can you res me" = "pode me ressuscitar"
			parts[#parts] = "me " .. parts[#parts]
			verbs[#parts] = nil
			i = i + 1
		else
			local g, pastVerb
			local nx = words[i + 1]
			-- passado do inglês na pessoa certa ("i bought" = "eu comprei", "we arrived" = "nós chegamos")
			local prevW = words[i - 1]
			local beBefore = prevW and (BE_PREV[prevW] or (ADJ_MOD[prevW] and BE_PREV[words[i - 2] or ""]))
			if lang == "en" and prevW and BE_PREV[prevW] and ADJ_BE[w] then
				g = ADJ_BE[w] -- "im lost" = "estou perdido"
				if prevW == "guys" and g:find("o$") then g = "estão " .. g .. "s" end
			elseif lang == "en" and beBefore and w:sub(-2) == "ed" and #w > 4 and not GLOSS_EN[w] then
				-- "i was not prepared" = "não estava preparado" (particípio vira adjetivo)
				local f = First(Lookup("en", w:sub(1, -3)) or Lookup("en", w:sub(1, -2)) or "")
				local stem, v = f:match("^([^ ]-)([aei])r$")
				if stem then g = stem .. (v == "a" and "ado" or "ido") end
			elseif lang == "en" and (w == "im" or w == "i'm") then
				-- "im healer" = "sou healer"; "im at the door" = "estou na porta"
				local n = i + 1
				while words[n] and (SKIP_ADV[words[n]] or ADJ_MOD[words[n]]) do n = n + 1 end
				local x = words[n]
				g = (x and (ROLE[x] or x == "a" or x == "an" or tonumber(x))) and "sou" or "estou"
			elseif lang == "en" and PAST_INF[w] and not (w == "left" and not SubjectOf(words, i)) then
				local si, past = SubjectOf(words, i)
				if not si and prevW == "and" and lastSi then si = lastSi end
				if si then lastSi = si end
				g, pastVerb = PastPT(PAST_INF[w], si or 1), true
			elseif lang == "en" and w:sub(-3) == "ing" and #w > 4 and prevW and (PERS[prevW] or (prevW == "guys" and PERS[words[i - 2] or ""]))
				and ESTAR[prevW] and not (words[i - 2] and (BE_PREV[words[i - 2]] or MODAL[words[i - 2]])) then
				-- "we coming back" = "estamos voltando"; "you going?" = "você está indo?"
				local gg = Lookup("en", w)
				if gg and First(gg):find("ndo$") then g = ESTAR[prevW] .. " " .. First(gg) end
			elseif lang == "en" and MODAL_CONJ[w] then
				local si = SubjectOf(words, i)
				if si then g = MODAL_CONJ[w][si] end
			elseif lang == "en" then
				local hand = DICT.en[w]
				local past = (not GLOSS_EN[w]) and ((hand and hand:find("|", 1, true) and hand)
					or (not MODAL[w] and not Big("en_pt", "~v:" .. w) and (not hand or (hand:find("/", 1, true) and SubjectOf(words, i))) and Big("en_pt", "~p:" .. w)))
				if past then g, pastVerb = Pick(past, (SubjectOf(words, i)) or PERS[prevW or ""]), true end
			end
			g = g or Lookup(lang, w)
			if lang == "en" and g and not pastVerb then g = ContextSense(words, i, g)
			elseif lang == "es" and g then g = ContextSenseES(words, i, g) end
			if g and g:find("|", 1, true) then g = Pick(g, (SubjectOf(words, i))) end
			if lang == "en" then
				-- "ur healer" = "você é curador"; "get ur water" = "pegue sua água" (antes de coisa = seu)
				if w == "ur" and not (prevW and PREP[prevW]) then
					local n1 = words[i + 1]
					local be = not n1 or UR_BE[n1] or EN_ADJ[n1] or ADJ_BE[n1] or n1:sub(-3) == "ing" or ESTAR_NEXT[n1]
					g = be and "você é" or "seu"
				elseif w == "ur" then
					g = "seu"
				end
				-- "3 bloods left" = "sobrando" (número antes: o que resta)
				if w == "left" and (tonumber(words[i - 1] or "") or tonumber(words[i - 2] or "")) then g = "sobrando" end
				-- "too slow" = "muito lento"
				if w == "too" and words[i + 1] and (EN_ADJ[words[i + 1]] or SO_ADJ[words[i + 1]] or ADJ_BE[words[i + 1]]) then g = "muito" end
				if (w == "guys" or w == "guy") and prevW and (ARTICLE[prevW] or prevW == "those" or prevW == "these") then
					g = (w == "guys") and "caras" or "cara"
				end
				if w == "so" and words[i + 1] and (EN_ADJ[words[i + 1]] or SO_ADJ[words[i + 1]]) then g = "tão" end
				if (w == "so" or w == "very" or w == "too" or w == "really") and words[i + 1]
					and (MUCH_ADJ[words[i + 1]] or (words[i + 1]:sub(-2) == "ed" and BE_PREV[prevW or ""])) then g = "muito" end
				-- "think we needed..." sem "eu" = "acho que"
				if w == "think" and (i == 1 or ({ but = 1, ["and"] = 1, so = 1, ["or"] = 1, shit = 1, damn = 1, also = 1 })[prevW]) then
					g = "acho que"
				end
				-- "its here" / "is down there" / "was offline" = está / estava
				local nx2 = words[i + 1]
				local stateNext = nx2 and (nx2:sub(-3) == "ing" or STATE_NEXT[nx2])
				if stateNext and (w == "its" or w == "it's" or (w == "is" and not (prevW and SER[prevW]))) then g = "está" end
				if stateNext and (w == "was" or w == "were") and not (nx2:sub(-3) == "ing") then
					g = (prevW == "we") and "estávamos" or (w == "were" and "estavam" or "estava")
				end
			end
			if lang == "en" then
				-- "is/are/am + -ing" = está/estão/estou + gerúndio ("the healer is drinking")
				if nx and nx:sub(-3) == "ing" and (w == "is" or w == "are" or w == "am" or w == "r") then
					g = (ESTAR[words[i - 1] or ""]) or (w == "am" and "estou") or ((w == "are" or w == "r") and "estão") or "está"
				end
				-- "i was expecting" = "eu estava esperando"
				if nx and nx:sub(-3) == "ing" and #nx > 4 and (w == "was" or w == "were") then
					local pv0 = words[i - 1] or ""
					g = (pv0 == "we") and "estávamos" or ((w == "were" and pv0 ~= "you" and pv0 ~= "u") and "estavam" or "estava")
				end
				-- "mobs that do" = "monstros que fazem" ("that" antes de verbo = "que")
				-- (só depois de um nome: "the mobs that", "the healer that"; não em "ngl that was")
				local p1, p2 = words[i - 1], words[i - 2]
				local afterNoun = p1 and ((p1:sub(-1) == "s" and #p1 > 3 and not p1:find("ss$")) or (p2 and ARTICLE[p2]))
				if w == "that" and afterNoun and nx and (AUX_THAT[nx] or PERS[nx] or IsVerb(First(Lookup("en", nx) or ""))) then
					g = "que"
				end
				-- "we are" = "nós somos/estamos" (antes saía "nós são")
				local pv = words[i - 1]
				if (w == "are" or w == "is" or w == "am" or w == "r") and pv and SER[pv] and not (nx and nx:sub(-3) == "ing") then
					local est = nx and ESTAR_NEXT[nx]
					g = (est and ESTAR or SER)[pv]
				end
				-- "the" antes de plural = "os"
				if w == "the" and nx and #nx > 3 and nx:sub(-1) == "s" and not nx:find("ss$") then g = "os" end
			elseif lang == "es" then
				-- "esta" sem acento: verbo (está) antes de artigo, lugar, estado ou -ndo
				if w == "esta" and nx and (nx:find("ndo$") or ({ el = 1, la = 1, los = 1, las = 1, un = 1, una = 1, en = 1,
					aqui = 1, alli = 1, ahi = 1, bien = 1, mal = 1, listo = 1, lista = 1, muerto = 1, aca = 1 })[nx]) then g = "está" end
				if w == "esta" and not nx then g = "está" end
			end
			-- pergunta que começa com "xq"/"porque"/"why" = "por que"
			if i == 1 and (w == "xq" or w == "porque" or w == "porq" or w == "pq") and msg:find("%?[ \t\r\n]*$") then g = "por que" end
			if g then
				local f = First(g)
				local verb = pastVerb or false
				if lang == "en" and IsVerb(f) and not EN_NOUN[w] then
					verb = true
					local prev = words[i - 1]
					-- (em "can you share" o verbo fica no infinitivo: "você pode compartilhar")
					local si, spast, imper = SubjectOf(words, i)
					local pres = si and not spast and not DICT.en[w] and Big("en_pt", "~v:" .. w)
					if si then lastSi = si end
					if si and spast then
						f = PastPT(f, si) -- "we didnt get" = "nós não pegamos"
					elseif pres then
						f = Pick(pres, si) -- "we arrive" = "nós chegamos"
					elseif si then
						f = ConjPT(f, si) -- "they alarm" = "eles alarmam"
					elseif imper or i == 1 or AtStart(words, i) or (prev and SUBJ3[prev] and not MODAL[words[i - 2] or ""]) or nx == "please" or nx == "pls" or nx == "plz"
						or (i == #words and verbs[#parts] and not MODAL[prev or ""]) then -- "ress, wait" = "espera"
						f = Third(f) -- ordem: "wait please" = "espera, por favor"
					end
				end
				parts[#parts + 1] = f
				srcs[#parts] = w
				verbs[#parts] = verb or nil
				list[#list + 1] = { w, g }
				-- regência em português: "need X" -> "precisa de X" (quando X não é verbo/to)
				if lang == "en" and (w == "need" or w == "needs" or w == "needed") and nx and nx ~= "to"
					and not MODAL[nx] and not IsVerb(First(Lookup("en", nx) or "")) then
					parts[#parts + 1] = "de"
					srcs[#parts] = "de"
				end
			elseif tonumber(w) or w:find("^%d+[%%smhk]?$") then
				parts[#parts + 1] = w
			else
				parts[#parts + 1] = "|cff9a9a9a" .. w .. "|r"
				if #w > 1 then unknown[#unknown + 1] = w end
			end
			i = i + 1
		end
	end
	-- inglês: chunking de sintagma nominal ([adv?] + adjetivo(s) + nome -> nome + adv? + adjetivo(s) concordando)
	if lang == "en" then
		local j = 1
		while j < #parts do
			local hasMod = ADJ_MOD[srcs[j] or ""] and EN_ADJ[srcs[j + 1] or ""]
			local k = hasMod and (j + 1) or j
			if EN_ADJ[srcs[k] or ""] then
				local endAdj = k
				while endAdj + 1 < #parts and EN_ADJ[srcs[endAdj + 1] or ""] do
					endAdj = endAdj + 1
				end
				local nounIdx = endAdj + 1
				local nounSrc, nounVal = srcs[nounIdx], parts[nounIdx]
				local canSwap = nounSrc and not verbs[nounIdx] and not ARTICLE[nounSrc]
					and not NOT_NOUN[nounSrc] and not EN_ADJ[nounSrc]
					and not nounVal:find("[ \t|]")
				for idx = k, endAdj do
					if parts[idx]:find("|", 1, true) then canSwap = false break end
				end
				if canSwap then
					local fem = Feminine(nounVal)
					local plur = nounVal:find("s$") ~= nil
					local function AgreeAdj(a)
						if fem and a:find("o$") then a = a:sub(1, -2) .. "a" end
						if plur and not a:find("s$") then a = a .. "s" end
						return a
					end
					local newParts, newSrcs = { nounVal }, { nounSrc }
					for idx = k, endAdj do
						local a = AgreeAdj(parts[idx])
						newParts[#newParts + 1] = (hasMod and idx == k) and (parts[j] .. " " .. a) or a
						newSrcs[#newSrcs + 1] = srcs[idx]
					end
					-- substitui o trecho [j .. nounIdx] pelos novos elementos
					local spanOld = nounIdx - j + 1
					local spanNew = #newParts
					if spanNew < spanOld then
						local shift = spanOld - spanNew
						local oldLen = #parts
						for r = 1, shift do
							table.remove(parts, j)
							table.remove(srcs, j)
						end
						for x = j, oldLen - shift do verbs[x] = verbs[x + shift] end
						for x = oldLen - shift + 1, oldLen do verbs[x] = nil end
					end
					for offset = 1, spanNew do
						parts[j + offset - 1] = newParts[offset]
						srcs[j + offset - 1] = newSrcs[offset]
						verbs[j + offset - 1] = nil
					end
					j = j + spanNew
				else
					j = endAdj + 1
				end
			else
				j = j + 1
			end
		end
	end
	-- "their shield" = "o escudo deles"
	if lang == "en" then
		for j = 1, #parts - 1 do
			if srcs[j] == "their" and srcs[j + 1] and not verbs[j + 1] and not parts[j + 1]:find("[ \t|]") then
				parts[j] = Feminine(parts[j + 1]) and "a" or "o"
				parts[j + 1] = parts[j + 1] .. " deles"
			end
		end
	end
	-- nome + nome: "necklace quest" = "missão de colar"
	if lang == "en" then
		local j = 1
		while j < #parts do
			local a, b = srcs[j], srcs[j + 1]
			if a and b and HEAD[b] and not NOT_HEAD_N[a] and not NOT_NOUN[a] and not verbs[j] and not EN_ADJ[a] and not tonumber(a)
				and not (a:find("ing$") and not ARTICLE[srcs[j - 1] or ""])
				and not parts[j]:find("[ \t|]") and not parts[j + 1]:find("|", 1, true) and not IsVerb(parts[j]) then
				parts[j], parts[j + 1] = parts[j + 1], "de " .. parts[j]
				srcs[j], srcs[j + 1] = b, a
				j = j + 2
			else
				j = j + 1
			end
		end
	end
	-- artigo concorda com a palavra seguinte ("the quest" = "a missão", "mi casa" = "minha casa")
	do
		local ART = lang == "en" and ARTICLE_AG or ARTICLE_ES
		for j = 1, #parts - 1 do
			local s = srcs[j]
			local nx = parts[j + 1]
			local nw = ART[s or ""] and not verbs[j + 1] and not nx:find("|", 1, true) and nx:match("^([^ \t\r\n]+)")
			if nw then
				local base = parts[j]
				if s == "this" or s == "that" then
					if not NOT_NOUN[srcs[j + 1] or "?"] and srcs[j + 1] and not ARTICLE[srcs[j + 1]] then
						base = (s == "this") and "este" or "esse"
					end
				end
				if s == "some" then
					local isPlur = (nw:find("[^s]s$") and srcs[j + 1] and srcs[j + 1]:find("s$") and srcs[j + 1] ~= "dps")
					base = isPlur and (Feminine(nw) and "algumas" or "alguns") or "um pouco de"
				end
				if Feminine(nw) and FEM_OF[base] then base = FEM_OF[base] end
				if lang == "en" and AGREE[s] and Feminine(nw) and base:find("o$") and base ~= "não" then base = base:sub(1, -2) .. "a" end
				if lang == "en" and nw:find("[^s]s$") and srcs[j + 1] and srcs[j + 1]:find("s$") and PLURAL_OF[base] then
					base = PLURAL_OF[base] -- "your bags" = "suas bolsas"
				end
				parts[j] = base
			end
		end
	end
	local sentence = table.concat(parts, " ")
	if lang == "en" then sentence = Polish(sentence)
	elseif lang == "es" then
		-- "a as minas" = "às minas", "de a entrada" = "da entrada"
		sentence = " " .. sentence .. " "
		for _, c in ipairs(CONTR) do sentence = sentence:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
		sentence = sentence:gsub("^ +", ""):gsub(" +$", "")
	end
	if msg:find("%?[ \t\r\n]*$") then sentence = sentence .. "?" end
	return sentence, list, unknown
end

LG.GlossWords = GlossWords

------------------------------------------------------------------------
-- Inglês -> português em camadas (da mais confiável para a menos):
--   1) memória de tradução: frases e trechos do chat traduzidos à mão (LD.TM_EN),
--      com número e item como espaço livre ("wtb water #" vale para 45 e 55)
--   2) moldes de frase: "can someone *" = "alguém pode *?" (LD.TPL_EN; o * é
--      traduzido de novo por estas mesmas camadas)
--   3) palavra por palavra (GlossWords), só no que sobrar
-- A frase é dividida em trechos (vírgula, ponto, "?", "!"), e "lol / ok / pls" nas
-- pontas saem antes de procurar, para casar mais vezes.
------------------------------------------------------------------------
-- letras repetidas 3+ vezes viram uma ("plsss" = "pls", "noooo" = "no")
local function Squeeze3(w)
	if not w:find("(%a)%1%1") then return w end
	local out, last, run = {}, nil, 0
	for c in w:gmatch(".") do
		if c == last then run = run + 1 else last, run = c, 1 end
		if run == 1 then out[#out + 1] = c elseif run == 2 then out[#out + 1] = c end
		if run == 3 then out[#out] = nil end
	end
	return table.concat(out)
end
-- palavra com número que não é número ("any1" = anyone, "gr8" = great)
local NUM_WORD = { any1 = "anyone", some1 = "someone", sum1 = "someone", every1 = "everyone", no1 = "noone", gr8 = "great",
	l8r = "later", m8 = "mate", ["2day"] = "today", ["2nite"] = "tonight" }
-- chave da memória: minúsculas, sem pontuação nem apóstrofo, número = #, item = [x]
local function TMKey(text)
	local nums, items, out = {}, {}, {}
	-- ({rt1}, {square}: ícone de marca no texto, sai)
	local t = Clean(text):gsub("{[^}]*}", " "):gsub("%[(.-)%]", function(x) items[#items + 1] = "[" .. x .. "]"; return " zzitem " end)
	t = t:gsub("\194[\161\191\171\187]", " "):gsub("[:;][DPpOo%(%)/\\3]", " "):gsub("<3", " ")
	for raw in t:gmatch("[%w\128-\255'%%]+") do
		local w = Squeeze3(Lower(raw):gsub("'", ""))
		w = NUM_WORD[w] or w
		if w == "zzitem" then w = "[x]"
		elseif w:find("%d") then w = w:gsub("%d+", function(d) nums[#nums + 1] = d; return "#" end) end
		if w ~= "" then out[#out + 1] = w end
	end
	return table.concat(out, " "), nums, items
end
LG.TMKey = TMKey
-- trechos da frase: corta em , . ; ! ? seguidos de espaço (ou no fim) e em " - " / " / "
-- (nome de item entre colchetes não é cortado)
local function Segments(msg)
	local items = {}
	local t = Clean(msg):gsub("%[.-%]", function(x) items[#items + 1] = x; return "\1" .. #items .. "\1" end)
	t = t:gsub("%s+[%-/|]+%s+", ", ")
	local segs = {}
	local pos = 1
	while pos <= #t do
		local a, b, sep = t:find("([,%.;!%?]+)%s", pos)
		if not a then
			local last, lsep = t:sub(pos):match("^(.-)([,%.;!%?]*)%s*$")
			segs[#segs + 1] = { text = last or t:sub(pos), sep = lsep or "" }
			break
		end
		segs[#segs + 1] = { text = t:sub(pos, a - 1), sep = sep }
		pos = b + 1
	end
	local out = {}
	for _, sg in ipairs(segs) do
		local x = sg.text:gsub("\1(%d+)\1", function(n) return items[tonumber(n)] end)
		if x:find("%S") then out[#out + 1] = { text = x, sep = sg.sep } end
	end
	return out
end
LG.Segments = Segments

local TM, TPL, FILL_A, FILL_B
local function LoadTM()
	if TM then return end
	TM = Parse(LD.TM_EN)
	FILL_A = Parse(LD.TM_FILL_START) -- "lol" no começo, "ok"...
	FILL_B = Parse(LD.TM_FILL_END)
	TPL = {}
	for k, v in pairs(Parse(LD.TPL_EN)) do
		local toks = {}
		for w in k:gmatch("%S+") do toks[#toks + 1] = w end
		TPL[#TPL + 1] = { toks = toks, out = v, n = #toks }
	end
	-- (mais palavras fixas primeiro: "can someone help me *" antes de "can someone *";
	-- e o que começa com palavra antes do que começa com *)
	for _, tp in ipairs(TPL) do
		local lit = 0
		for _, w in ipairs(tp.toks) do if w ~= "*" then lit = lit + 1 end end
		tp.lit, tp.star = lit, tp.toks[1] == "*"
	end
	table.sort(TPL, function(a, b)
		if a.lit ~= b.lit then return a.lit > b.lit end
		if a.star ~= b.star then return not a.star end
		return table.concat(a.toks, " ") < table.concat(b.toks, " ")
	end)
end
-- os tokens casam com o molde? devolve as partes que o * pegou
local function MatchTpl(toks, tp)
	local caps = {}
	local function Go(i, j)
		if j > tp.n then return i > #toks end
		local p = tp.toks[j]
		if p == "*" then
			for e = #toks, i, -1 do -- (pega o máximo possível)
				caps[#caps + 1] = table.concat(toks, " ", i, e)
				if Go(e + 1, j + 1) then return true end
				caps[#caps] = nil
			end
			return false
		end
		if toks[i] ~= p then return false end
		return Go(i + 1, j + 1)
	end
	if Go(1, 1) then return caps end
	return nil
end
-- devolve número e item no lugar de # e [x], na ordem
local function Fill(tr, nums, items)
	local ni, ii = 0, 0
	tr = tr:gsub("%[x%]", function() ii = ii + 1; return items[ii] or "" end)
	tr = tr:gsub("#", function() ni = ni + 1; return nums[ni] or "" end)
	return tr
end
-- palavras do molde que pedem coisa (substantivo) logo depois
local NOUN_SLOT = { de = 1, vendo = 1, compro = 1, procurando = 1, tem = 1, tenho = 1, quero = 1, ["ofereço"] = 1,
	vendendo = 1, comprando = 1, por = 1, com = 1 }
local SLOT_FUNC = {}
for w in ("the a an my your ur his her our their this that these those one two some any no all every each more other another " ..
	"for to in on at with from of by me you u him them us it i we they he she someone anyone somebody anybody everyone " ..
	"people ppl"):gmatch("%S+") do SLOT_FUNC[w] = true end
local SENSE_FILL = { so = true, well = true, but = true, ["then"] = true, also = true }
local TrKey -- (definida abaixo: tradução de uma chave já normalizada)
-- uma chave normalizada: memória, depois sem as palavras de enfeite nas pontas, depois molde
function TrKey(key, depth)
	LoadTM()
	if key == "" then return "" end
	local hit = TM[key]
	if hit then return hit end
	local toks = {}
	for w in key:gmatch("%S+") do toks[#toks + 1] = w end
	-- enfeites nas pontas ("lol", "ok", "pls", "guys")
	local a, b = 1, #toks
	local pre, post = {}, {}
	while a < b and FILL_A[toks[a]] do pre[#pre + 1] = FILL_A[toks[a]]; a = a + 1 end
	while b > a and FILL_B[toks[b]] do table.insert(post, 1, FILL_B[toks[b]]); b = b - 1 end
	if a > 1 or b < #toks then
		local core = table.concat(toks, " ", a, b)
		-- "so good" não é "então" + "tá bom": "so", "but", "then"... mudam o sentido de uma palavra solta
		if a == b and SENSE_FILL[toks[1]] and a > 1 then return nil end
		local mid = TM[core] or ((depth or 0) < 2 and TrKey(core, (depth or 0) + 1)) or nil
		if mid then
			local p = table.concat(pre, " ")
			local s2 = table.concat(post, " ")
			return (p ~= "" and (p .. " ") or "") .. mid .. (s2 ~= "" and (" " .. s2) or "")
		end
		return nil
	end
	if (depth or 0) >= 3 then return nil end
	for _, tp in ipairs(TPL) do
		local caps = MatchTpl(toks, tp)
		if caps then
			-- no molde, "~" = pedaço que começa com verbo no infinitivo ("alguém pode ~" =
			-- "alguém pode matar a Onyxia", não "pode mata")
			local marks, slotPrev = {}, {}
			for pw, m in tp.out:gmatch("(%S*)%s*([%*~])") do marks[#marks + 1] = m; slotPrev[#marks] = pw end
			local parts, ok = {}, true
			for ci, c in ipairs(caps) do
				local inf = marks[ci] == "~"
				-- (palavra solta da memória só vale sozinha: "drink" = "bebendo", "good" = "tá bom";
				-- dentro do molde, só nome próprio, número ou item: "Ventobravo", "+# agilidade")
				local one = not c:find(" ")
				local tm = TM[c]
				if tm and one and not (c:find("[#%[]") or tm:find("^%u")) then tm = nil end
				local tr = tm or (not inf and not one and TrKey(c, (depth or 0) + 1)) or nil
				-- palavra solta onde o molde pede coisa ("preciso de *", "vendo *"): o sentido de
				-- substantivo ("drink" = "bebida", não "beber")
				if not tr and one and not inf and POS_SENSE[c] and POS_SENSE[c].n and NOUN_SLOT[slotPrev[ci] or ""] then
					tr = POS_SENSE[c].n
				end
				if not tr then
					-- (o palavra por palavra não conhece "#" nem "[x]": troca por marcas e devolve;
					-- infinitivo: "to " na frente faz o verbo ficar sem conjugar, e o "para" sai)
					local src = c:gsub("#", "9191"):gsub("%[x%]", "zzitem")
					-- onde o molde pede coisa ("procurando *"), "the" na frente faz a 1ª palavra ser
					-- nome ("lf teleport darnassus" = "procurando teletransporte", não "teletransporta")
					local w1 = c:match("^%S+")
					local noun = not inf and not tm and NOUN_SLOT[slotPrev[ci] or ""] and not SLOT_FUNC[w1]
						and not w1:find("^[%d#%[]")
					-- (o molde tem quem faz a ação logo antes do pedaço: "you guys *" = "vocês *";
					-- o pedaço vai junto com ele, para o verbo concordar: "vocês foram", não "foi")
					local subj
					if not inf and not noun then
						local k, n = 0, nil
						for ti, t in ipairs(tp.toks) do
							if t == "*" or t == "~" then k = k + 1; if k == ci then n = ti break end end
						end
						local p1, p2 = n and tp.toks[n - 1], n and tp.toks[n - 2]
						if p1 == "guys" and (p2 == "you" or p2 == "u") then subj = p2 .. " guys"
						elseif p1 and PERS[p1] and p1 ~= "it" then subj = p1 end
					end
					local g
					if subj then
						local full = LG.GlossWords(subj .. " " .. src, "en")
						local head = LG.GlossWords(subj, "en")
						if full and head and head ~= "" and full:sub(1, #head + 1) == head .. " " then g = full:sub(#head + 2) end
					end
					g = g or LG.GlossWords(inf and ("to " .. src) or noun and ("the " .. src) or src, "en")
					if not g or g == "" then ok = false break end
					if inf then g = g:gsub("^para ", ""):gsub("^a ", "") end
					if noun then g = g:gsub("^[oa]s? ", "") end
					tr = g:gsub("|cff9a9a9azzitem|r", "[x]"):gsub("zzitem", "[x]"):gsub("9191", "#")
				end
				parts[ci] = tr
			end
			if ok then
				local ci = 0
				return (tp.out:gsub("[%*~]", function() ci = ci + 1; return parts[ci] or "" end))
			end
		end
	end
	return nil
end
LG.TrKey = TrKey

-- devolve: a frase montada, a lista { palavra, sentido }, e as desconhecidas
function LG.Gloss(msg, lang)
	if lang ~= "en" or not LD.TM_EN then return GlossWords(msg, lang) end
	local segs = Segments(msg)
	if #segs == 0 then return GlossWords(msg, lang) end
	local outs, list, unknown = {}, {}, {}
	local exact = true
	for _, sg in ipairs(segs) do
		local key, nums, items = TMKey(sg.text)
		local tr = key ~= "" and TrKey(key) or nil
		if tr then
			if not TM[key] then exact = false end
			tr = Fill(tr, nums, items)
			list[#list + 1] = { sg.text, tr }
		else
			exact = false
			-- (o palavra por palavra pula o que está entre colchetes: o item volta no lugar)
			local its = {}
			local src = sg.text:gsub("%[(.-)%]", function(x) its[#its + 1] = "[" .. x .. "]"; return " zzitem " end)
			local g, l2, u2 = GlossWords(src, lang)
			local ii = 0
			tr = g:gsub("%?$", ""):gsub("|cff9a9a9azzitem|r", "zzitem"):gsub("zzitem", function() ii = ii + 1; return its[ii] or "" end)
			for _, x in ipairs(l2 or {}) do if x[1] ~= "zzitem" then list[#list + 1] = x end end
			for _, x in ipairs(u2 or {}) do if x ~= "zzitem" then unknown[#unknown + 1] = x end end
		end
		local sep = sg.sep:sub(1, 1)
		if sep == ";" then sep = "," end
		if tr ~= "" then outs[#outs + 1] = tr .. ((sep == "!" or sep == "?" or sep == "," or sep == ".") and sep or "") end
	end
	local sentence = table.concat(outs, " "):gsub("[,%.]$", "")
	-- "em o" = "no", "de a" = "da" (os moldes juntam pedaços)
	sentence = " " .. sentence .. " "
	for _, c in ipairs(CONTR) do sentence = sentence:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
	sentence = LG.Tidy(sentence)
	sentence = sentence:gsub("^ +", ""):gsub(" +$", "")
	if msg:find("%?[ \t\r\n]*$") and not sentence:find("%?$") then sentence = sentence .. "?" end
	-- 4º valor: true = tudo veio da memória (tradução feita à mão)
	return sentence, list, unknown, exact
end

-- Detecção pela memória: frase que o placar de palavras não decide ("BUFF PLSSSS",
-- "wts port") mas que a memória conhece inteira, pedaço por pedaço, é inglês.
-- Não vale se tiver palavra do português ou do espanhol ("vendo portal ventobravo").
local DetectWords = LG.Detect
function LG.Detect(msg)
	local lang = DetectWords(msg)
	if lang or not LD.TM_EN or type(msg) ~= "string" or not Plain(msg) then return lang end
	local words = Words(msg)
	if #words < 2 then return nil end
	for _, w in ipairs(words) do
		if not (DICT.en[w] or MARK.en[w] or GLOSS_EN[w]) then
			if MARK.pt[w] or MARK.es[w] or DICT.es[w] or (LG.IsPTWord and LG.IsPTWord(w)) then return nil end
		end
	end
	LoadTM()
	local segs = Segments(msg)
	if #segs == 0 then return nil end
	for _, sg in ipairs(segs) do
		local key = TMKey(sg.text)
		local hit = TM[key]
		if not hit or hit == key then return nil end
	end
	return "en"
end

------------------------------------------------------------------------
-- Palavras que o dicionário ainda não tem (só a palavra e a contagem)
------------------------------------------------------------------------
local MAX_UNKNOWN = 1500
local unknownCount = {}
function LG.NoteUnknown(lang, words)
	if not (NS.db and NS.db.chat and NS.db.chat.learn) then return end
	local d = NS.db.chat
	d.unknown = type(d.unknown) == "table" and d.unknown or {}
	local t = d.unknown[lang] or {}
	d.unknown[lang] = t
	local n = unknownCount[lang]
	if n == nil then
		n = 0
		for _ in pairs(t) do n = n + 1 end
	end
	for _, w in ipairs(words) do
		if t[w] then t[w] = t[w] + 1
		elseif n < MAX_UNKNOWN and #w <= 20 then t[w] = 1; n = n + 1 end
	end
	unknownCount[lang] = n
end
function LG.UnknownCount()
	local u = NS.db and NS.db.chat and NS.db.chat.unknown
	local n = 0
	for _, t in pairs(type(u) == "table" and u or {}) do for _ in pairs(t) do n = n + 1 end end
	return n
end

------------------------------------------------------------------------
-- Caderno do chat: guarda as mensagens das pessoas (sem o nome de quem
-- escreveu) para estudar como se escreve no servidor e lapidar a tradução.
-- Só no seu computador (arquivo de dados da Engenhoca); as últimas 5000.
-- { d = quando, c = canal, l = língua achada ("en"/"es" ou "?"), m = texto,
--   g = sentido mostrado (outra língua), o = o que foi enviado (Usar) }
------------------------------------------------------------------------
local LOG_MAX = 5000
local logged, loggedN = {}, 0
local KIND = { CHAT_MSG_SAY = "dizer", CHAT_MSG_YELL = "gritar", CHAT_MSG_PARTY = "grupo", CHAT_MSG_PARTY_LEADER = "grupo",
	CHAT_MSG_RAID = "raide", CHAT_MSG_RAID_LEADER = "raide", CHAT_MSG_RAID_WARNING = "raide", CHAT_MSG_INSTANCE_CHAT = "instância",
	CHAT_MSG_INSTANCE_CHAT_LEADER = "instância", CHAT_MSG_GUILD = "guilda", CHAT_MSG_OFFICER = "oficiais",
	CHAT_MSG_WHISPER = "sussurro", CHAT_MSG_WHISPER_INFORM = "eu (sussurro)", CHAT_MSG_BN_WHISPER = "sussurro",
	CHAT_MSG_CHANNEL = "canal" }
local function Log()
	local d = NS.db and NS.db.chat
	if not d then return nil end
	if type(d.log) ~= "table" then d.log = {} end
	return d.log
end
local function Push(e)
	local log = Log()
	if not log then return end
	log[#log + 1] = e
	-- corta em lote (evita deslocar 5000 itens a cada linha de chat na cidade)
	if #log > LOG_MAX + 250 then
		local cut = #log - LOG_MAX
		local fresh = {}
		for i = cut + 1, #log do fresh[i - cut] = log[i] end
		NS.db.chat.log = fresh
	end
end
local detectByID, detectByIDN = {}, 0
local function DetectCached(msg, lineID, reader)
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	local ckey = id and ((reader or "pt") .. ":" .. id) or nil
	if ckey and detectByID[ckey] ~= nil then
		return detectByID[ckey] or nil
	end
	local lang
	if reader == "pt" or not reader then lang = LG.Detect(msg) else lang = LG.DetectPT(msg) end
	if ckey then
		detectByIDN = detectByIDN + 1
		if detectByIDN > 256 then detectByID, detectByIDN = {}, 1 end
		detectByID[ckey] = lang or false
	end
	return lang
end
-- uma mensagem que chegou (o filtro roda uma vez por janela de chat: guarda uma vez)
function LG.Record(event, msg, lineID, isMe, channel)
	local d = NS.db and NS.db.chat
	if not (d and d.notebook) or type(msg) ~= "string" or not Plain(msg) then return end
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	if id then
		if logged[id] then return end
		logged[id] = true
		loggedN = loggedN + 1
		if loggedN > 800 then logged, loggedN = { [id] = true }, 1 end
	end
	local text = Clean(msg)
	if not text:find("%S") then return end
	local kind = KIND[event] or event
	if event == "CHAT_MSG_CHANNEL" and type(channel) == "string" and Plain(channel) then
		kind = (channel:match("^%d+%.[ \t\r\n]*(.-)[ \t\r\n]+%-") or channel:match("^%d+%.[ \t\r\n]*(.+)$") or channel)
	end
	if isMe then kind = "eu (" .. kind .. ")" end
	local lang = DetectCached(text, id, "pt")
	local e = { d = time and time() or 0, c = kind, l = lang or "?", m = text }
	-- não traduz em massa mensagens de canal (Comércio/Geral): só quando é conversa direta ou passar o mouse
	if lang and event ~= "CHAT_MSG_CHANNEL" then
		local ok, sentence = pcall(LG.Gloss, text, lang)
		if ok and sentence then e.g = (sentence:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	end
	Push(e)
end
-- você clicou em "Usar": guarda o que escreveu e o que foi enviado
function LG.RecordSent(original, sent, lang)
	local d = NS.db and NS.db.chat
	if not (d and d.notebook) then return end
	Push({ d = time and time() or 0, c = "eu (Usar)", l = lang or "?", m = Clean(original or ""), o = sent })
end
function LG.LogCount() local log = NS.db and NS.db.chat and NS.db.chat.log; return type(log) == "table" and #log or 0 end
function LG.LogClear() if NS.db and NS.db.chat then NS.db.chat.log = {} end; logged, loggedN = {}, 0 end

------------------------------------------------------------------------
-- Mensagens em outra língua: etiqueta [EN] / [ES] no fim (passar o mouse
-- mostra o sentido). As mensagens ficam só na memória (as últimas 200).
------------------------------------------------------------------------
local store, order = {}, {}
local seq = 0

-- quem lê: jogando em inglês ou espanhol, a ajuda vira "ajuda com
-- português" (a mensagem em português ganha [PT] e o sentido em inglês/espanhol)
function LG.Reader()
	local l = NS.LANG
	if l == "en" or l == "es" then return l end
	return "pt"
end

-- a mensagem é português? (para quem lê em inglês ou espanhol)
-- precisa de pelo menos uma palavra que é só do português ("você", "kkk")
function LG.DetectPT(msg)
	if type(msg) ~= "string" or not Plain(msg) then return nil end
	if LG.Detect(msg) then return nil end -- (é inglês ou espanhol)
	local words = Words(msg)
	if #words == 0 then return nil end
	local function Only(w)
		return MARK.pt[w] and not MARK.en[w] and not MARK.es[w] and not NEUTRAL[w] and not NEUTRAL1[w]
	end
	local function Laugh(w) return LG.IsLaugh and LG.IsLaugh(w) end
	if #words == 1 then
		local w = words[1]
		if Laugh(w) or (Only(w) and #w >= 3) then return "pt" end
		return nil
	end
	local pt, other, hard = 0, 0, false
	for _, w in ipairs(words) do
		if Only(w) or Laugh(w) then
			pt, hard = pt + 1, true
		elseif MARK.en[w] and not MARK.pt[w] or MARK.es[w] and not MARK.pt[w] then
			other = other + 1
		elseif not NEUTRAL[w] and #w >= 3 and LG.IsPTWord and LG.IsPTWord(w) then
			if DICT.en[w] or DICT.es[w] then other = other + 0.5 else pt = pt + 0.5 end
		end
	end
	if hard and pt >= 1.5 and pt >= other + 1 then return "pt" end
	return nil
end

-- o sentido da mensagem para quem lê: inglês/espanhol -> português (palavra
-- por palavra) ou português -> inglês/espanhol (o tradutor do que você escreve)
function LG.Meaning(msg, lang)
	if lang == "pt" then
		local res, pv = LG.Translate(Clean(msg), LG.Reader())
		return pv or res or msg
	end
	return (LG.Gloss(msg, lang))
end

function LG.Tag(msg, lineID)
	if not (NS.db and NS.db.chat and NS.db.chat.gloss) then return nil end
	local reader = LG.Reader()
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	local lang = DetectCached(msg, id, reader)
	if not lang then return nil end
	if not id then seq = seq + 1; id = "s" .. seq end
	if not store[id] then
		store[id] = { m = msg, l = lang }
		order[#order + 1] = id
		if #order > 200 then store[table.remove(order, 1)] = nil end
	end
	return " |cff7fb2ff|Haddon:engenhoca:tr:" .. id .. "|h[" .. lang:upper() .. "]|h|r"
end

local NAMES = { en = "HW_LANG_EN", es = "HW_LANG_ES", pt = "HW_LANG_PT" }
-- a dica colada no mouse (um pouco acima e à direita), feita à mão: o
-- "seguir o mouse" do jogo abriu a dica longe, no alto da tela
function LG.TipAtCursor(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	local ok, x, y = pcall(GetCursorPosition)
	local s = UIParent:GetEffectiveScale() or 1
	if ok and type(x) == "number" and type(y) == "number" and s > 0 then
		GameTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s + 14, y / s + 14)
	else
		GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 34)
	end
	if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
end
function LG.Tip(owner, link)
	local id = type(link) == "string" and link:match("^addon:engenhoca:tr:(.+)$")
	if not id then return false end
	local e = store[tonumber(id) or id]
	if not e then return false end
	-- simples: a frase traduzida e, embaixo, de que língua (palavra que o
	-- dicionário não conhece fica cinza na frase)
	local sentence, unknown, exact
	if e.l == "pt" then
		sentence = LG.Meaning(e.m, e.l)
	else
		sentence, _, unknown, exact = LG.Gloss(e.m, e.l)
		if unknown and not e.noted then
			e.noted = true
			pcall(LG.NoteUnknown, e.l, unknown)
		end
	end
	sentence = sentence:gsub("^%l", string.upper)
	LG.TipAtCursor(owner)
	GameTooltip:SetText(sentence, 1, 1, 1, 1, true)
	GameTooltip:AddLine(string.format(exact and L.LG_TIP_FROM2 or L.LG_TIP_FROM, L[NAMES[e.l]]), 0.5, 0.62, 0.8)
	GameTooltip:Show()
	return true
end
function LG.Store() return store end

------------------------------------------------------------------------
-- Língua do que você escreve: botão na caixa de digitar (Nada · EN · ES · PT)
-- As frases prontas (IdiomasDados) servem de tradução certa quando o texto
-- é uma delas.
------------------------------------------------------------------------

local function PLang() return (NS.db and NS.db.chat and NS.db.chat.phraseLang) or "en" end
LG.PLang = PLang
local LANG_LABEL = { off = "LG_OFF", en = "LG_EN", es = "LG_ES", pt = "LG_PT" }
local LANG_SHORT = { off = "—", en = "EN", es = "ES", pt = "PT" }
function LG.PhraseText(p, lang) return (lang or PLang()) == "es" and p[4] or p[3] end

-- abre a caixa do chat com o texto (no canal que estava: grupo, dizer...)
function LG.Send(text)
	local U = rawget(_G, "ChatFrameUtil")
	if U and U.OpenChat and pcall(U.OpenChat, text) then return true end
	local open = rawget(_G, "ChatFrame_OpenChat")
	if open and pcall(open, text) then return true end
	return false
end

-- o botão da língua dentro da caixa de digitar do chat (abre no "apertar":
-- a caixa some quando perde o foco, e o clique viria tarde)
local buttons = {}
function LG.PaintButtons()
	local on = NS.db and NS.db.chat and NS.db.chat.phrases
	for _, b in ipairs(buttons) do
		local l = PLang()
		b.text:SetText(LANG_SHORT[l] or l:upper())
		local c = l == "off" and C.muted or C.gold
		b.text:SetTextColor(c[1], c[2], c[3])
		b:SetShown(on and true or false)
	end
	for eb in pairs(previews) do pcall(LG.UpdatePreview, eb) end
end
function LG.HookEditBoxes()
	local list = {}
	if type(rawget(_G, "CHAT_FRAMES")) == "table" then
		for _, n in ipairs(CHAT_FRAMES) do list[#list + 1] = _G[n .. "EditBox"] end
	end
	if #list == 0 then list[1] = rawget(_G, "ChatFrame1EditBox") end
	for _, eb in ipairs(list) do
		if eb and not eb.bugPhrases then
			local b = CreateFrame("Button", nil, eb)
			b:SetSize(26, 18)
			b:SetPoint("RIGHT", eb, "RIGHT", -8, 0)
			b:SetFrameLevel((eb:GetFrameLevel() or 1) + 5)
			UI.Box(b, C.dim, { 0.08, 0.07, 0.05, 0.95 })
			b.text = UI.Label(b, "EN", "GameFontNormalSmall", C.gold)
			b.text:SetPoint("CENTER", 0, 0)
			b:SetScript("OnMouseDown", function(self) LG.TogglePicker(self) end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(L.LG_PICK, 1, 0.82, 0.2)
				GameTooltip:AddLine(L.LG_BTN_TT, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			eb.bugPhrases = b
			buttons[#buttons + 1] = b
			LG.HookPreview(eb)
		end
	end
	LG.PaintButtons()
end

------------------------------------------------------------------------
-- Você digita em português: prévia em inglês/espanhol acima da caixa,
-- com "Usar" para trocar o texto. Ordem: frase pronta igual (tradução feita
-- à mão) > expressões > palavra por palavra (desconhecidas ficam em cinza).
------------------------------------------------------------------------
local PT2 = { en = Parse(LD.PT_EN2), es = Parse(LD.PT_ES2) }
local PT1 = { en = Parse(LD.PT_EN), es = Parse(LD.PT_ES) }
local PTACC = { en = Parse(LD.PT_EN_ACC), es = Parse(LD.PT_ES_ACC) }
-- revisão com as frases do caderno (vencem as de cima)
for k, v in pairs(Parse(LD.PT_EN_FIX)) do PT1.en[k] = v end
for k, v in pairs(Parse(LD.PT_EN2_FIX)) do PT2.en[k] = v end
for k, v in pairs(Parse(LD.PT_ES2_FIX)) do PT2.es[k] = v end
for k, v in pairs(Parse(LD.PT_EN_FIX2)) do PT1.en[k] = v end
for k, v in pairs(Parse(LD.PT_EN2_FIX2)) do PT2.en[k] = v end
-- começo de pergunta: "você quer?" = "do you want?"
local PT2Q = Parse(LD.PT_EN2Q)
for k, v in pairs(Parse(LD.PT_EN2Q2)) do PT2Q[k] = v end
-- inglês: depois de "you/we/they/I" o verbo perde o -s ("you wants" -> "you want");
-- no começo da frase (ordem: "compartilha as quests") também
local EN_BASE = {}
for w in ("wants needs knows likes thinks sees plays gets does makes takes pulls kills heals goes comes waits helps uses " ..
	"invites calls says puts leaves gives follows stays runs tanks buffs loots sells buys opens closes sends brings keeps " ..
	"looks attacks summons shares tries"):gmatch("%S+") do
	EN_BASE[w] = w == "does" and "do" or w == "goes" and "go" or w == "tries" and "try" or w:sub(1, -2)
end
local EN_IMPER = { does = "do", shares = "share", gets = "get", takes = "take", makes = "make", pulls = "pull", kills = "kill",
	heals = "heal", goes = "go", comes = "come", waits = "wait", helps = "help", uses = "use", invites = "invite", calls = "call",
	says = "say", puts = "put", leaves = "leave", gives = "give", follows = "follow", stays = "stay", runs = "run",
	buffs = "buff", loots = "loot", sends = "send", brings = "bring", keeps = "keep", looks = "look", attacks = "attack",
	summons = "summon", opens = "open", closes = "close" }
-- sujeito que não é "ele/ela" (para tirar o -s)
local SUBJ_NOT3 = { eu = "i", voce = "you", vc = "you", ce = "you", tu = "you", voces = "you", vcs = "you", nos = "we",
	eles = "they", elas = "they" }
-- objeto depois do verbo: "invocar ele" = "summon him", "convidar eu" = "invite me"
local OBJ_EN = { ele = "him", ela = "her", eu = "me" }
local OBJ_VERB = { mata = 1, puxa = 1, cura = 1, chama = 1, convida = 1, espera = 1, ajuda = 1, deixa = 1, segue = 1,
	invoca = 1, ressuscita = 1, revive = 1, leva = 1, traz = 1, pega = 1, salva = 1, mate = 1, puxe = 1, chame = 1,
	quero = 1, quer = 1, vi = 1, conheco = 1, matei = 1, convidei = 1, chamei = 1, puxei = 1, curei = 1, deixei = 1, peguei = 1 }
-- "vai direto" = "go straight"; nos outros casos "direto" = "o tempo todo"
local GO_PT = { vai = 1, vou = 1, vamos = 1, va = 1, segue = 1, siga = 1, ir = 1, corre = 1, corram = 1, foi = 1, fui = 1, vem = 1 }
local DEACC = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o",
	["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n" }
local function Norm(s)
	if not s:find("[\128-\255]") then return s:lower() end
	s = Lower(s)
	return (s:gsub("\195[\128-\191]", DEACC))
end
-- pontuação só do teclado comum (o "%p" pode pegar bytes das letras com acento)
local PUNCT = "[%!%\"#%$%%&'%(%)%*%+,%-%./:;<=>%?@%[\\%]%^_`{|}~]"
LG.PUNCT = PUNCT
local function Bare(s) return (Norm(s):gsub(PUNCT, ""):gsub("[ \t\r\n]+", " "):gsub("^ ", ""):gsub(" $", "")) end
-- a palavra existe em português? (dicionários à mão e o grande; sem acento)
function LG.IsPTWord(w)
	local n = Norm(w or "")
	if n == "" then return false end
	if PT1.en[n] or PT1.es[n] or PTACC.en[w] or MARK.pt[w] then return true end
	return Big("pt_en", n) ~= nil or (LG.SlangVerb and LG.SlangVerb("en", n) ~= nil)
		or (LG.PluralVerb and LG.PluralVerb("en", n) ~= nil)
end

-- o texto é uma das frases prontas? (sem ligar para acento e pontuação)
local function PhraseFor(text, lang)
	local n = Bare(text)
	if n == "" then return nil end
	for _, p in ipairs(LD.PHRASES or {}) do
		if Bare(p[2]) == n then return lang == "es" and p[4] or p[3] end
	end
	return nil
end

-- risada em português, de qualquer tamanho: kkk, kkkkkkkk, kkkj, rsrs,
-- ksksks, huehue -> "lol" / "jaja"
local LAUGH = { en = "lol", es = "jaja" }
local ACC_UP = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ" }
-- quem é o sujeito (para o verbo do dicionário grande)
local YOU_PT = { voce = 1, vc = 1, ce = 1, tu = 1 }
local SUBJ_PT = { eu = 1, nos = 1, voce = 1, vc = 1, ce = 1, tu = 1, voces = 1, vcs = 1, ele = 1, ela = 1, eles = 1, elas = 1 }
local PRON_OUT = { i = 1, we = 1, you = 1, they = 1, he = 1, she = 1 }
-- verbo inglês que pede "to" antes do próximo ("want to go")
local TO_BEFORE = { want = 1, wants = 1, wanted = 1, need = 1, needs = 1, needed = 1, like = 1, likes = 1, liked = 1, try = 1,
	tries = 1, tried = 1, going = 1, forgot = 1, started = 1, learned = 1, decided = 1, hope = 1, plan = 1, love = 1, hate = 1,
	hard = 1, easy = 1 }
-- "tem" no começo antes destas = "there's" ("tem um boss lá trás")
local THERE_PT = { um = 1, uma = 1, uns = 1, umas = 1, algum = 1, alguma = 1, alguns = 1, algumas = 1, muito = 1, muita = 1,
	muitos = 1, muitas = 1, mais = 1, boss = 1, mob = 1, mobs = 1, gente = 1, ninguem = 1, outro = 1, outra = 1, dois = 1, duas = 1 }
local IR_A = { vamos = 1, voy = 1, vas = 1, va = 1, van = 1, vais = 1, iba = 1, ibas = 1, ibamos = 1 }
-- adjetivos que em inglês vêm antes do nome
local PT_ADJ = {}
for w in ("novo nova novos novas velho velha velhos velhas bom boa bons boas ruim ruins grande grandes pequeno pequena pequenos " ..
	"pequenas bonito bonita bonitos bonitas lindo linda lindos lindas forte fortes fraco fraca fracos fracas rapido rapida lento " ..
	"lenta raro rara raros raras epico epica epicos epicas lendario lendaria azul azuis vermelho vermelha verde verdes preto preta " ..
	"branco branca dourado dourada cheio cheia vazio vazia melhor pior facil dificil barato barata otimo otima incrivel"):gmatch("[^ \t\r\n]+") do
	PT_ADJ[w] = 1
end
local NO_SWAP = {}
for w in ("o a os as um uma uns umas meu minha meus minhas seu sua seus suas teu tua nosso nossa esse essa este esta isso isto " ..
	"muito muita mais menos tao bem e ou mas que de do da dos das no na nos nas em com para pra por ser estar ta fica ficou sou " ..
	"somos sao foi era eh tem ter nao ja so mto mt eu voce vc ele ela nos eles elas gente quem qual mesmo"):gmatch("[^ \t\r\n]+") do
	NO_SWAP[w] = 1
end
function LG.IsLaugh(w)
	w = Norm(w or "")
	if #w < 2 then return false end
	if w:match("^k+j*$") and w:find("kk") then return true end -- kk, kkkkk, kkkj
	if w:match("^[ks]+$") and w:find("ks") and #w >= 4 then return true end -- ksks, ksksks
	if w:match("^r[rs]+$") and w:find("rs") then return true end -- rs, rsrs, rsrsrs
	if w:match("^h[hue]+$") and w:find("hue") then return true end -- huehue, huehuehue
	return false
end

-- Verbos que o dicionário grande não tem
-- 1) "eles/vocês" no passado e no imperfeito ("terminaram", "morreram",
--    "fizeram", "jogavam"): parte da forma "ele" (terminou) e põe no plural
local PAST_PL_IRR = { fizeram = "fez", vieram = "veio", tiveram = "teve", disseram = "disse", puseram = "pos",
	quiseram = "quis", puderam = "pode", trouxeram = "trouxe", deram = "deu", estiveram = "esteve", souberam = "soube",
	houveram = "houve", foram = "foi", viram = "viu" }
local ES_PL_IRR = { hizo = "hicieron", vino = "vinieron", tuvo = "tuvieron", dijo = "dijeron", puso = "pusieron",
	quiso = "quisieron", pudo = "pudieron", trajo = "trajeron", dio = "dieron", estuvo = "estuvieron", supo = "supieron",
	hubo = "hubo", fue = "fueron", vio = "vieron", ["fue a"] = "fueron a" }
local EN_PL = { was = "were", is = "are", has = "have", does = "do" }
local ES_SKIP = { se = 1, me = 1, te = 1, lo = 1, la = 1, le = 1, nos = 1, les = 1, los = 1, las = 1, no = 1 }
local O_ACC, IO_ACC = "\195\179", "i\195\179" -- "ó", "ió"
local function PluralES(w, past)
	if ES_PL_IRR[w] then return ES_PL_IRR[w] end
	if past then
		if w:sub(-#IO_ACC) == IO_ACC then return w:sub(1, -#IO_ACC - 1) .. "ieron" end
		if w:sub(-#O_ACC) == O_ACC then return w:sub(1, -#O_ACC - 1) .. "aron" end
		return nil
	end
	return w .. "n" -- terminaba -> terminaban, terminaría -> terminarían
end
-- direto (a forma "ele" é outra coisa: "partiu" = "bora")
local PL_DIRECT = { partiram = { en = "left", es = "se fueron" }, sairam = { en = "left", es = "salieron" } }
local function PluralVerb(lang, nk)
	if PL_DIRECT[nk] then return PL_DIRECT[nk][lang] end
	local sg, past = PAST_PL_IRR[nk], true
	if not sg then
		local stem = nk:match("^(..+)aram$")
		if stem then sg = stem .. "ou" end
		stem = not sg and nk:match("^(..+)eram$")
		if stem then sg = stem .. "eu" end
		stem = not sg and nk:match("^(..+)iram$")
		if stem then sg = stem .. "iu" end
		if not sg then
			past = false
			stem = nk:match("^(..+)avam$")
			if stem then sg = stem .. "ava" end
			stem = not sg and nk:match("^(..+r)iam$") -- terminariam
			if stem then sg = stem .. "ia" end
			stem = not sg and nk:match("^(..+)iam$") -- comiam
			if stem then sg = stem .. "ia" end
		end
	end
	if not sg then return nil end
	local g = Big("pt_" .. lang, sg)
	if not g then return nil end
	g = First(g)
	if lang == "en" then
		-- (o dicionário às vezes traz "I finished": tira o pronome)
		g = g:gsub("^[Ii] ", ""):gsub("^he ", ""):gsub("^she ", "")
		local w1, rest = g:match("^(%S+)(.*)$")
		if w1 and EN_PL[w1] then g = EN_PL[w1] .. rest end
		return g
	end
	-- espanhol: o verbo é a primeira palavra que não é pronome ("se fue")
	local words = {}
	for w in g:gmatch("%S+") do words[#words + 1] = w end
	for i, w in ipairs(words) do
		if not ES_SKIP[w] then
			local pl = PluralES(w, past)
			if not pl then return nil end
			words[i] = pl
			return table.concat(words, " ")
		end
	end
	return nil
end
LG.PluralVerb = PluralVerb

-- 2) verbos de jogador vindos do inglês: upar, dropar, farmar, tankar...
-- forma do português -> qual forma (inf, eu, ele, nós, eles, passado, -ndo, particípio, imperfeito)
local SLANG = {
	up = { en = { "level up", "levels up", "leveled up", "leveling up" }, es = { "sub", "ir", " de nivel" } },
	drop = { en = { "drop", "drops", "dropped", "dropping" }, es = { "drope", "ear" } },
	farm = { en = { "farm", "farms", "farmed", "farming" }, es = { "farme", "ear" } },
	tank = { en = { "tank", "tanks", "tanked", "tanking" }, es = { "tanque", "ear" } },
	tanc = "tank",
	pull = { en = { "pull", "pulls", "pulled", "pulling" }, es = { "pulle", "ear" } },
	buff = { en = { "buff", "buffs", "buffed", "buffing" }, es = { "bufe", "ear" } },
	nerf = { en = { "nerf", "nerfs", "nerfed", "nerfing" }, es = { "nerfe", "ear" } },
	loot = { en = { "loot", "loots", "looted", "looting" }, es = { "loote", "ear" } },
	kit = { en = { "kite", "kites", "kited", "kiting" }, es = { "kite", "ear" } },
}
-- fim do português -> { forma inglesa (1 base, 2 ele, 3 passado, 4 -ing), forma espanhola }
local SLANG_END = {
	ar = { 1, "inf" }, o = { 1, "yo" }, a = { 2, "el" }, amos = { 1, "nos" }, am = { 1, "ellos" }, ei = { 3, "pret1" },
	ou = { 3, "pret3" }, aram = { 3, "pret3pl" }, ando = { 4, "ger" }, ado = { 3, "part" }, ava = { 3, "imp" },
	avam = { 3, "impl" }, e = { 1, "subj" },
}
local ES_EAR = { tu = "as", inf = "ar", yo = "o", el = "a", nos = "amos", ellos = "an", pret1 = "\195\169", pret3 = "\195\179",
	pret3pl = "aron", ger = "ando", part = "ado", imp = "aba", impl = "aban", subj = "e" }
local ES_IR = { tu = "es", inf = "ir", yo = "o", el = "e", nos = "imos", ellos = "en", pret1 = "\195\173", pret3 = "i\195\179",
	pret3pl = "ieron", ger = "iendo", part = "ido", imp = "\195\173a", impl = "\195\173an", subj = "a" }
local function SlangVerb(lang, nk, prevNorm)
	for stem, d in pairs(SLANG) do
		if nk:sub(1, #stem) == stem then
			local ending = nk:sub(#stem + 1)
			-- "upp", "dropp" (letra dobrada: "droppou")
			if ending:sub(1, 1) == stem:sub(-1) then ending = ending:sub(2) end
			local slot = SLANG_END[ending]
			if type(d) == "string" then d = SLANG[d] end
			if slot then
				if lang == "en" then
					local i = slot[1]
					-- "você upa" = "you level up" (não "levels up")
					if i == 2 and prevNorm and (YOU_PT[prevNorm] or prevNorm == "eu" or prevNorm == "nos") then i = 1 end
					return d.en[i]
				end
				local es = d.es
				local tbl = es[2] == "ir" and ES_IR or ES_EAR
				local form = slot[2]
				-- "você upa" = "tú subes"
				if form == "el" and prevNorm and YOU_PT[prevNorm] then form = "tu" end
				return es[1] .. tbl[form] .. (es[3] or "")
			end
		end
	end
	return nil
end
LG.SlangVerb = SlangVerb

-- devolve: texto para mandar, texto da prévia (desconhecidas em cinza),
local PT_DET_N = { o = 1, a = 1, os = 1, as = 1, um = 1, uma = 1, meu = 1, minha = 1, seu = 1, sua = 1, teu = 1, tua = 1,
	este = 1, esta = 1, esse = 1, essa = 1, aquele = 1, aquela = 1, no = 1, na = 1, ["do"] = 1, da = 1, ao = 1, pro = 1, pra = 1, pelo = 1, pela = 1, cada = 1 }
local PT_WOW_GEAR = {
	bolsa = { en = "bag", es = "bolsa" },
	capa = { en = "cloak", es = "capa" },
	anel = { en = "ring", es = "anillo" },
	cajado = { en = "staff", es = "bastón" },
	varinha = { en = "wand", es = "varita" },
	adaga = { en = "dagger", es = "daga" },
	maca = { en = "mace", es = "maza" },
	escudo = { en = "shield", es = "escudo" },
	peito = { en = "chest", es = "pecho" },
	ombro = { en = "shoulder", es = "hombro" },
	luva = { en = "gloves", es = "guantes" },
	luvas = { en = "gloves", es = "guantes" },
	banco = { en = "bank", es = "banco" },
}
local PT_AUX_NO = { e = 1, eh = 1, esta = 1, ta = 1, estao = 1, tao = 1, estou = 1, to = 1, sou = 1, somos = 1, sao = 1,
	era = 1, estava = 1, foi = 1, foram = 1, vai = 1, vou = 1, vamos = 1, vao = 1, posso = 1, pode = 1, podemos = 1, podem = 1,
	consigo = 1, consegue = 1, conseguimos = 1, conseguem = 1, quer = 1, quero = 1 }
local function ContextSensePT(toks, i, nk, lang, g)
	if PT_WOW_GEAR[nk] then return PT_WOW_GEAR[nk][lang] end
	local pv = toks[i - 1]
	local pn = pv and not pv.link and Norm(pv.core) or nil
	local nx = toks[i + 1]
	local nn = nx and not nx.link and Norm(nx.core) or nil
	if nk == "conta" then
		if pn and PT_DET_N[pn] then return lang == "es" and "cuenta" or "account" end
		if pn and SUBJ_PT[pn] then return lang == "es" and "cuenta" or "counts" end
	elseif nk == "cara" then
		if pn == "muito" or pn == "tao" or pn == "ta" or pn == "esta" or pn == "e" then
			return lang == "es" and "cara" or "expensive"
		elseif pn == "na" or pn == "da" or pn == "minha" or pn == "sua" or pn == "tua" then
			return lang == "es" and "cara" or "face"
		elseif i == 1 or (pn and (pn == "esse" or pn == "aquele" or pn == "o" or pn == "meu")) then
			return lang == "es" and "tío" or "dude"
		end
	elseif nk == "caminho" then
		if pn and PT_DET_N[pn] then return lang == "es" and "camino" or "way" end
		if pn == "eu" then return lang == "es" and "camino" or "walk" end
	elseif nk == "passo" then
		if pn and PT_DET_N[pn] then return lang == "es" and "paso" or "step" end
		if pn == "eu" or pn == "nao" then return lang == "es" and "paso" or "pass" end
	end
	if lang == "en" and nk == "direto" and i > 1 and pn and not GO_PT[pn] and not PT_DET_N[pn] and pn ~= "em" then
		return "all the time"
	end
	-- "terminamos por aqui então?" = "... then?"
	if lang == "en" and nk == "entao" and i > 1 and (i == #toks or toks[i].trail:find("[%?!%.]")) then return "then" end
	-- "deixamos um boss pra trás, não?" = "..., right?"
	local tk = toks[i]
	if lang == "en" and nk == "nao" and i == #toks and i > 1 and tk.trail:find("?", 1, true) and pn
		and not ({ ou = 1, pq = 1, porque = 1, por = 1, que = 1, e = 1, mas = 1, se = 1, ainda = 1, tambem = 1 })[pn] then
		return "right"
	end
	-- "você não puxa" -> "you don't pull" (em inglês, antes de verbo comum)
	if lang == "en" and nk == "nao" and pn and SUBJ_PT[pn] and nn and not PT_AUX_NO[nn] then
		return (pn == "ele" or pn == "ela") and "doesn't" or "don't"
	end
	return g
end

-- quantas palavras conhecidas, se veio de frase pronta
-- nomes que nunca se traduzem no que você escreve: o seu, os do grupo, os da guilda e o
-- da Engenhoca ("Tio Ed" não vira "uncle Ed")
local namesAt, namesList = -100, {}
local function KnownNames()
	local now = GetTime and GetTime() or 0
	if now - namesAt < 30 then return namesList end
	namesAt = now
	local seen, list = {}, {}
	local function Add(n)
		if type(n) ~= "string" or not Plain(n) then return end
		n = n:gsub("%-.*$", "")
		if #n >= 3 and not seen[n:lower()] then seen[n:lower()] = true; list[#list + 1] = n end
	end
	Add("Engenhoca")
	if UnitName then pcall(function() Add((UnitName("player"))) end) end
	if GetNumGroupMembers and UnitName then
		pcall(function()
			local raid = IsInRaid and IsInRaid()
			for k = 1, GetNumGroupMembers() do Add((UnitName((raid and "raid" or "party") .. k))) end
		end)
	end
	if IsInGuild and GetNumGuildMembers and GetGuildRosterInfo then
		pcall(function()
			if not IsInGuild() then return end
			for k = 1, math.min(GetNumGuildMembers() or 0, 500) do Add((GetGuildRosterInfo(k))) end
		end)
	end
	-- (o mais comprido primeiro: "Tio Ed" antes de "Tio")
	table.sort(list, function(a, b) return #a > #b end)
	namesList = list
	return list
end
LG.KnownNames = KnownNames
local function NamePattern(n)
	return "%f[%w\128-\255]" .. n:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%a", function(c)
		return "[" .. c:lower() .. c:upper() .. "]"
	end) .. "%f[^%w\128-\255]"
end

function LG.Translate(text, lang)
	if type(text) ~= "string" or not Plain(text) then return nil end
	local trimmed = text:gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")
	if trimmed == "" or trimmed:sub(1, 1) == "/" then return nil end
	local ph = PhraseFor(trimmed, lang)
	if ph then LG.lastUnknown = {}; return ph, ph, 99, true end
	-- links (itens, missões) ficam como estão
	local links = {}
	local t = trimmed:gsub("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", function(l) links[#links + 1] = l; return " \1" .. #links .. "\1 " end)
	t = t:gsub("|H.-|h.-|h", function(l) links[#links + 1] = l; return " \1" .. #links .. "\1 " end)
	for _, n in ipairs(KnownNames()) do
		t = t:gsub(NamePattern(n), function() links[#links + 1] = n; return " \1" .. #links .. "\1" end)
	end
	local toks = {}
	for tok in t:gmatch("[^ \t\r\n]+") do
		local n, tr = tok:match("^\1(%d+)\1(" .. PUNCT .. "*)$")
		if n then
			toks[#toks + 1] = { link = links[tonumber(n)] .. (tr or "") }
		else
			local lead, core, trail = tok:match("^(" .. PUNCT .. "*)(.-)(" .. PUNCT .. "*)$")
			toks[#toks + 1] = { lead = lead or "", core = core or tok, trail = trail or "" }
		end
	end
	local out, prev, known, unknown = {}, {}, 0, {}
	-- começo de trecho (frase ou depois de vírgula) e se o trecho é pergunta (termina em "?")
	local cStart, qOf = {}, {}
	do
		local startNext = true
		for j = 1, #toks do
			cStart[j] = startNext
			local tr = toks[j].trail or ""
			startNext = tr:find("[,%.!%?;:]") ~= nil
		end
		local cur = false
		for j = #toks, 1, -1 do
			local tr = toks[j].trail or ""
			if tr:find("[%.!%?]") then cur = tr:find("?", 1, true) ~= nil end
			qOf[j] = cur
		end
	end
	local i = 1
	-- "Bicho, ..." / "Mano, ...": chamamento (não é o monstro)
	local voc = LD.VOCATIVE and LD.VOCATIVE[lang]
	local first = toks[1]
	if voc and first and not first.link and first.trail:find(",", 1, true) and voc[Norm(first.core)] then
		local w = first.lead .. voc[Norm(first.core)] .. first.trail
		out[1], prev[1] = w, w
		known, i = 1, 2
	end
	while i <= #toks do
		local tk = toks[i]
		local done = false
		if tk.link then
			out[#out + 1], prev[#prev + 1] = tk.link, tk.link
			i, done = i + 1, true
		else
			-- expressão de n palavras começando em j (pontuação no meio corta)
			local function Match(j, n)
				if j + n - 1 > #toks then return nil end
				local parts = {}
				for k = j, j + n - 1 do
					local x = toks[k]
					if x.link or (k < j + n - 1 and x.trail ~= "") or (k > j and x.lead ~= "") then return nil end
					parts[#parts + 1] = Norm(x.core)
				end
				local key = table.concat(parts, " ")
				if lang == "en" and cStart[j] and qOf[j] and PT2Q[key] then return PT2Q[key] end
				return PT2[lang][key]
			end
			local function Longest(j)
				for n = 5, 2, -1 do if Match(j, n) then return n end end
				return 0
			end
			for n = 5, 2, -1 do
				if not done and i + n - 1 <= #toks then
					local hit = Match(i, n)
					-- não rouba a palavra de uma expressão maior que começa dentro desta
					-- ("por aí | não vale a pena")
					if hit then
						for k = i + 1, i + n - 1 do
							local m = Longest(k)
							if m > n and k + m - 1 > i + n - 1 then hit = nil break end
						end
					end
					if hit then
						-- "precisam trocar a spec" = "need to change spec" (expressão que começa com infinitivo)
						local k0 = Norm(tk.core)
						if lang == "en" and (k0:find("..[aei]r$") or k0 == "ir" or k0 == "ser" or k0 == "ver" or k0 == "dar" or k0 == "ter")
							and #out > 0 and TO_BEFORE[(out[#out]:match("(%a+)%W*$") or ""):lower()] and not hit:find("^to ") then
							hit = "to " .. hit
						end
						local w = tk.lead .. hit .. toks[i + n - 1].trail
						out[#out + 1], prev[#prev + 1] = w, w
						known = known + n
						i, done = i + n, true
					end
				end
			end
		end
		if not done then
			local low = Lower(tk.core)
			local nk = Norm(tk.core)
			local g = PTACC[lang][low] or PT1[lang][nk] or PT2[lang][nk] or (LG.IsLaugh(tk.core) and LAUGH[lang]) or nil
			g = ContextSensePT(toks, i, nk, lang, g)
			-- pergunta começando assim: "consegue fazer?" = "can you make?"
			if lang == "en" and cStart[i] and qOf[i] and PT2Q[nk] then g = PT2Q[nk] end
			-- pedido no começo: "pode puxar" = "you can pull"; "vai lá" = "go there" (não "will")
			if lang == "en" and cStart[i] and not qOf[i] then
				local nx1 = toks[i + 1]
				local nk1 = nx1 and not nx1.link and Norm(nx1.core) or ""
				if nk == "pode" then g = "you can"
				elseif nk == "podem" then g = "you guys can"
				elseif nk == "vai" and not nk1:find("[aei]r$") then g = "go" end
			end
			if lang == "en" and cStart[i] then
				local nx1 = toks[i + 1]
				local nk1 = nx1 and not nx1.link and Norm(nx1.core) or ""
				-- "tá, segue então" = "ok, ..." (o "tá" sozinho é concordar)
				if (nk == "ta" or nk == "taa") and (i == #toks or tk.trail:find("[,%.!]")) then g = "ok" end
				-- "tem um boss lá trás" = "there's a boss"; "tem mana?" continua "do you have"
				if nk == "tem" and THERE_PT[nk1] then g = qOf[i] and "is there" or "there's" end
				-- "brincadeira" sozinha = "just kidding"
				if nk == "brincadeira" and #toks == 1 then g = "just kidding" end
			end
			-- "invocar ele" = "summon him"; "convidar eu" = "invite me"
			if lang == "en" and OBJ_EN[nk] and i > 1 then
				local p1 = toks[i - 1]
				if p1 and not p1.link and p1.trail == "" then
					local k1 = Norm(p1.core)
					if k1:find("..[aei]r$") or OBJ_VERB[k1] then g = OBJ_EN[nk] end
				end
			end
			-- "para entrar" = "to join" (para + verbo no infinitivo)
			local nxt = toks[i + 1]
			if lang == "en" and (nk == "para" or nk == "pra") and tk.trail == "" and nxt and not nxt.link and Norm(nxt.core):find("..[aei]r$") then
				g = "to"
			end
			-- depois de "você/tu": o verbo na pessoa de "tú" (tú tomaste, não "tú tomó")
			if lang == "es" and tk.core ~= "" then
				local pv0 = toks[i - 1]
				local pn0 = pv0 and not pv0.link and Norm(pv0.core) or nil
				if pn0 and YOU_PT[pn0] then
					local tu = PT1.es["~" .. nk]
					if not tu and not ({ agua = 1, amanha = 1, sua = 1, e = 1, da = 1, para = 1, porra = 1 })[nk] then
						tu = Big("pt_es", "~" .. nk)
					end
					if tu then g = tu end
				end
			end
			-- dicionário grande: o que o feito à mão não tem
			if not g and tk.core ~= "" then
				local pv = toks[i - 1]
				local pn = pv and not pv.link and Norm(pv.core) or nil
				-- "você tem" = you have / tú tienes (o verbo é de "você", não de "ele")
				if pn and YOU_PT[pn] then g = Big("pt_" .. lang, "~" .. nk) end
				-- gíria de jogo antes do dicionário ("upa" não é a interjeição)
				g = g or SlangVerb(lang, nk, pn)
				g = g or Big("pt_" .. lang, nk)
				g = g or PluralVerb(lang, nk)
			end
			-- pronome repetido: "nós somos" não vira "we we are"; "2 druidas precisam" não vira
			-- "druids they need" (o sujeito já está antes)
			if g and tk.core ~= "" then
				local pv = toks[i - 1]
				local pn = pv and not pv.link and Norm(pv.core) or nil
				local plural = pn and pv.trail == "" and #out > 0 and out[#out]:find("%as$") and not PT_DET_N[pn]
				if pn and (SUBJ_PT[pn] or (pn == "gente" and i > 2) or (plural and g:find("^they "))) then
					local first, rest = (g:match("^([^/]+)") or g):match("^([^ \t\r\n]+) (.+)$")
					if first and PRON_OUT[first:lower()] then g = rest end
				end
			end
			-- "ficar" + verbo em -ndo = continuar (keep rolling / seguir tirando)
			local nx = toks[i + 1]
			if (nk == "ficar" or nk == "fica" or nk == "ficou" or nk == "ficam" or nk == "fico") and tk.trail == ""
				and nx and not nx.link and Norm(nx.core):find("ndo$") then
				g = lang == "es" and "seguir" or "keep"
			end
			-- "mesmo" no fim da frase/pergunta = "really?" (no meio = "same")
			if nk == "mesmo" and (i == #toks or tk.trail:find("[%?!%.]")) then g = lang == "es" and "de verdad" or "really" end
			-- "sério?" (sozinho, perguntando) = "seriously?" / "¿en serio?"; "ele é sério" = serious / serio
			if nk == "serio" and (i == #toks or tk.trail:find("[%?!]")) then
				local pvk = toks[i - 1] and not toks[i - 1].link and Norm(toks[i - 1].core) or ""
				if not ({ muito = 1, mto = 1, mt = 1, tao = 1, bem = 1, meio = 1, super = 1 })[pvk] then
					g = lang == "es" and "en serio" or "seriously"
				end
			end
			-- pergunta que começa com "pq"/"porque" = "por quê" (why / por qué)
			if i == 1 and (nk == "pq" or nk == "porque") and trimmed:find("%?[ \t\r\n]*$") then g = lang == "es" and "¿por qué" or "why" end
			if g and tk.core ~= "" then
				local gw = g:match("^([^/]+)") or g
				local pt = toks[i - 1]
				local pnk = pt and not pt.link and Norm(pt.core) or nil
				if lang == "en" and not gw:find(" ", 1, true) then
					-- "você quer" = "you want" (não "you wants"); "a gente tem" = "we have"
					local subj = pt and pt.trail == "" and pnk and SUBJ_NOT3[pnk]
					if pnk == "gente" and i > 2 and toks[i - 2] and not toks[i - 2].link and Norm(toks[i - 2].core) == "a" then subj = "we" end
					if subj then
						if gw == "is" then gw = subj == "i" and "am" or "are"
						elseif gw == "was" then gw = subj == "i" and "was" or "were"
						elseif gw == "has" then gw = "have"
						elseif EN_BASE[gw] then gw = EN_BASE[gw] end
					end
					-- pedido no começo da frase: "compartilha as quests" = "share the quests"
					if cStart[i] and not qOf[i] and EN_IMPER[gw] then gw = EN_IMPER[gw] end
				end
				-- "quer fazer" = "wants to do" (verbo + infinitivo)
				if lang == "en" and (nk:find("..[aei]r$") or nk == "ir" or nk == "ser" or nk == "ver" or nk == "dar" or nk == "ter")
					and #out > 0 and TO_BEFORE[(out[#out]:match("(%a+)%W*$") or ""):lower()] then
					gw = "to " .. gw
				end
				-- "vamos jogar" = "vamos a jugar" (ir + infinitivo leva "a" no espanhol)
				if lang == "es" and nk:find("..[aei]r$") and #out > 0 and IR_A[(out[#out]:match("([%a]+)%W*$") or ""):lower()] then
					gw = "a " .. gw
				end
				local swap = lang == "en" and PT_ADJ[nk] and pt and pt.trail == "" and tk.lead == "" and pnk
					and not NO_SWAP[pnk] and not tonumber(pt.core) and #out > 0 and not out[#out]:find("[ \t|]")
					and PT1.en[pnk] ~= nil
				if swap then
					local pw, pp = out[#out], prev[#prev]
					out[#out], prev[#prev] = gw, gw
					out[#out + 1], prev[#prev + 1] = pw .. tk.trail, pp .. tk.trail
				else
					local w = tk.lead .. gw .. tk.trail
					out[#out + 1], prev[#prev + 1] = w, w
				end
				known = known + 1
			else
				local w = tk.lead .. tk.core .. tk.trail
				out[#out + 1] = w
				prev[#prev + 1] = tk.core ~= "" and ("|cff8a8a8a" .. w .. "|r") or w
				if #tk.core > 1 and not tonumber(tk.core) then unknown[#unknown + 1] = Norm(tk.core) end
			end
			i = i + 1
		end
	end
	local res, pv = table.concat(out, " "), table.concat(prev, " ")
	-- pergunta em espanhol abre com "¿" ("vamos jugar o no?" = "¿vamos jugar o no?")
	if lang == "es" then
		local function Open(x)
			return (x:gsub("([^%.!%?]+%?)", function(q)
				if q:find("¿", 1, true) then return q end
				-- "Hola amigo, ¿vamos?": abre depois da última vírgula (chamamento fica fora)
				local before, after = q:match("^(.*,[ \t\r\n]+)(.-)$")
				if before and after ~= "" then return before .. "¿" .. after end
				local lead, body = q:match("^([ \t\r\n]*)(.*)$")
				return lead .. "¿" .. body
			end))
		end
		res, pv = Open(res), Open(pv)
	end
	-- pergunta em espanhol começa com "¿": fecha com "?"
	if lang == "es" and res:find("¿", 1, true) and not res:find("%?") then
		local function Close(x)
			local y, n = x:gsub("(¿[^!%.]-)([!%.])", "%1?%2", 1)
			if n == 0 then y = y .. "?" end
			return y
		end
		res, pv = Close(res), Close(pv)
	end
	-- primeira letra maiúscula
	-- primeira letra maiúscula (também depois do "¿" / "¡" do espanhol)
	local function Cap(x)
		local pre = ""
		for _, mark in ipairs({ "¿", "¡" }) do
			if x:sub(1, #mark) == mark then pre, x = mark, x:sub(#mark + 1) break end
		end
		-- (letra com acento também: "él" = "Él")
		for low, up in pairs(ACC_UP) do
			if x:sub(1, #low) == low then return pre .. up .. x:sub(#low + 1) end
		end
		return pre .. (x:gsub("^([a-z])", function(c) return string.char(c:byte() - 32) end))
	end
	res, pv = Cap(res), Cap(pv)
	-- maiúscula também depois de "?" e "!" (a frase seguinte)
	local function After(x)
		-- (depois do "¿" também: "? ¿vas" = "? ¿Vas")
		x = x:gsub("([%?!][ \t\r\n]+\194\191)([a-z])", function(p, c) return p .. c:upper() end)
		return (x:gsub("([%?!][ \t\r\n]+)([a-z]+)", function(p, w)
			if w == "lol" or w == "jaja" or w == "haha" then return p .. w end -- (risada fica minúscula)
			return p .. string.char(w:byte(1) - 32) .. w:sub(2)
		end))
	end
	res, pv = After(res), After(pv)
	-- "a item" = "an item"
	if lang == "en" then
		local function An(x)
			return (x:gsub("(%f[%a][Aa]) (%a+)", function(a, w2)
				local lw = w2:lower()
				if lw:find("^one") or lw:find("^once") then return nil end
				if lw:find("^[aeio]") or (lw:find("^u") and not lw:find("^u[ns][aeiou]") and not lw:find("^uni") and not lw:find("^ur")) then
					return a .. "n " .. w2
				end
				return nil
			end))
		end
		res, pv = An(res), An(pv)
	end
	LG.lastUnknown = unknown
	return res, pv, known, false
end

LG.PV_COLORS = {
	white = { text = { 1, 1, 1 }, edge = C.dim },
	gold = { text = { 1, 0.85, 0.25 }, edge = C.gold },
	green = { text = { 0.45, 1, 0.55 }, edge = { 0.3, 0.85, 0.4, 1 } },
	cyan = { text = { 0.45, 0.88, 1 }, edge = { 0.3, 0.72, 0.95, 1 } },
}
local function ApplyPreviewStyle(pv)
	local d = NS.db and NS.db.chat or {}
	local fs = math.max(10, math.min(22, tonumber(d.pvFont) or 12))
	local pad = math.max(4, math.min(20, tonumber(d.pvPad) or 6))
	local col = LG.PV_COLORS[d.pvColor] or LG.PV_COLORS.white
	local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	pcall(pv.text.SetFont, pv.text, font, fs, "")
	pcall(pv.lang.SetFont, pv.lang, font, fs, "")
	pv.text:SetTextColor(col.text[1], col.text[2], col.text[3])
	if pv.edge then UI.Paint(pv.edge, col.edge) end
	pv.lang:ClearAllPoints()
	pv.lang:SetPoint("TOPLEFT", 8, -pad)
	local bh = math.max(18, fs + 6)
	local bw = math.max(54, math.floor(fs * 3.8 + 10))
	pv.use:SetSize(bw, bh)
	pv.use:ClearAllPoints()
	pv.use:SetPoint("TOPRIGHT", -4, -math.max(3, pad - 2))
	pcall(pv.use.text.SetFont, pv.use.text, font, math.min(16, fs), "")
	return fs, pad
end
function LG.StylePreviews()
	for eb, pv in pairs(previews) do
		ApplyPreviewStyle(pv)
		if pv:IsShown() then LG.UpdatePreview(eb) end
	end
end

local function PreviewFor(eb)
	if previews[eb] then return previews[eb] end
	local pv = CreateFrame("Frame", nil, UIParent)
	pv:SetHeight(24)
	pv:SetPoint("BOTTOMLEFT", eb, "TOPLEFT", 4, 2)
	pv:SetPoint("BOTTOMRIGHT", eb, "TOPRIGHT", -4, 2)
	pv:SetFrameStrata("DIALOG")
	UI.Box(pv, C.dim, { 0.04, 0.035, 0.03, 0.95 })
	pv.lang = UI.Label(pv, "", "GameFontNormalSmall", C.gold)
	pv.lang:SetPoint("TOPLEFT", 8, -6)
	pv.use = UI.Button(pv, 54, 18, L.LG_USE, "primary")
	pv.use.text:SetFontObject("GameFontHighlightSmall")
	pv.use:SetPoint("TOPRIGHT", -4, -3)
	-- no "apertar": a caixa do chat perde o foco no clique
	pv.use:SetScript("OnMouseDown", function()
		local out = pv.out
		pv:Hide()
		-- (caderno do chat: o que você escreveu e o que foi enviado)
		local okT, typed = pcall(eb.GetText, eb)
		if out then pcall(LG.RecordSent, okT and typed or "", out, PLang()) end
		-- as palavras que ficaram sem tradução (só a palavra) para o dicionário crescer
		if pv.unknown and #pv.unknown > 0 then pcall(LG.NoteUnknown, "pt", pv.unknown) end
		if out then LG.Send(out) end
	end)
	pv.use:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.LG_USE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.LG_USE_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	pv.use:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- frase longa: quebra em até 3 linhas (a faixa cresce para cima)
	pv.text = UI.Label(pv, "", "GameFontHighlightSmall", C.white)
	pv.text:SetPoint("TOPLEFT", pv.lang, "TOPRIGHT", 6, 0)
	pv.text:SetPoint("RIGHT", pv.use, "LEFT", -6, 0)
	pv.text:SetWordWrap(true)
	if pv.text.SetMaxLines then pv.text:SetMaxLines(3) end
	ApplyPreviewStyle(pv)
	pv:Hide()
	previews[eb] = pv
	return pv
end

-- você escreveu em inglês/espanhol: como fica em português (palavra por palavra)
function LG.ToPortuguese(text)
	if type(text) ~= "string" or not Plain(text) or text:sub(1, 1) == "/" then return nil end
	local from = LG.Detect(text)
	if not from then return nil end
	local sentence, list = LG.Gloss(text, from)
	local plain = sentence:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local function Cap(x) return (x:gsub("^([a-z])", function(c) return string.char(c:byte() - 32) end)) end
	return Cap(plain), Cap(sentence), #list
end

function LG.UpdatePreview(eb)
	local pv = PreviewFor(eb)
	local d = NS.db and NS.db.chat
	local lang = PLang()
	if not (d and lang ~= "off" and eb:IsShown()) then pv:Hide() return end
	local ok, text = pcall(eb.GetText, eb)
	local res, view, known, fromPhrase
	if ok and type(text) == "string" then
		if lang == "pt" then res, view, known = LG.ToPortuguese(text)
		elseif LG.Detect(text) == lang then res = nil -- (já escreveu em inglês/espanhol: não traduz de novo)
		else res, view, known, fromPhrase = LG.Translate(text, lang) end
	end
	-- nada conhecido (ou já está na outra língua): sem prévia
	if not res or (known or 0) == 0 or Bare(res) == Bare(text) then pv:Hide() return end
	local fs, pad = ApplyPreviewStyle(pv)
	pv.out = res
	pv.unknown = LG.lastUnknown
	pv.lang:SetText(lang:upper() .. (fromPhrase and " |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t" or "") .. "  ›")
	pv.text:SetText(view)
	local h = pv.text:GetStringHeight()
	if not (type(h) == "number" and h > 0) then h = fs end
	pv:SetHeight(math.max(fs + pad * 2 + 4, math.min(h, fs * 3 + 12) + pad * 2))
	pv:Show()
end

local hookedPv = setmetatable({}, { __mode = "k" })
function LG.HookPreview(eb)
	if not eb or hookedPv[eb] or not eb.HookScript then return end
	hookedPv[eb] = true
	eb:HookScript("OnTextChanged", function(self) pcall(LG.UpdatePreview, self) end)
	local function Later()
		if C_Timer and C_Timer.After then
			C_Timer.After(0.25, function() local pv = previews[eb]; if pv and not eb:HasFocus() then pv:Hide() end end)
		end
	end
	eb:HookScript("OnEditFocusLost", Later)
	eb:HookScript("OnHide", Later)
end

-- a escolha da língua (do botão da caixa): Nada · English · Español · Português
local picker
function LG.SetLang(l)
	if not (NS.db and NS.db.chat) then return end
	NS.db.chat.phraseLang = l
	LG.PaintButtons()
	if NS.Refresh then NS.Refresh() end
end
local function BuildPicker()
	if picker then return picker end
	picker = CreateFrame("Frame", "EngenhocaLangPicker", UIParent)
	picker:SetSize(150, 4 * 24 + 30)
	picker:SetFrameStrata("DIALOG")
	picker:SetClampedToScreen(true)
	picker:EnableMouse(true)
	UI.Box(picker, C.line, { 0.05, 0.045, 0.04, 0.97 })
	UI.Shadow(picker)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EngenhocaLangPicker") end
	local t = UI.Label(picker, L.LG_PICK, "GameFontNormalSmall", C.gold)
	t:SetPoint("TOPLEFT", 10, -8)
	picker.rows = {}
	for i, l in ipairs({ "off", "en", "es", "pt" }) do
		local r = CreateFrame("Button", nil, picker)
		r:SetSize(138, 22)
		r:SetPoint("TOPLEFT", 6, -24 - (i - 1) * 24)
		r.sel = r:CreateTexture(nil, "BACKGROUND")
		r.sel:SetAllPoints()
		r.sel:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.14)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		r.text = UI.Label(r, L[LANG_LABEL[l]], "GameFontHighlight", C.text)
		r.text:SetPoint("LEFT", 8, 0)
		r.key = l
		r:SetScript("OnClick", function() picker:Hide(); LG.SetLang(l) end)
		picker.rows[i] = r
	end
	picker:Hide()
	return picker
end
function LG.TogglePicker(anchor)
	BuildPicker()
	if picker:IsShown() then picker:Hide() return end
	picker:ClearAllPoints()
	if anchor then picker:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6) else picker:SetPoint("CENTER") end
	for _, r in ipairs(picker.rows) do
		local on = r.key == PLang()
		r.sel:SetShown(on)
		local c = on and C.gold or C.text
		r.text:SetTextColor(c[1], c[2], c[3])
	end
	picker:Show()
end
