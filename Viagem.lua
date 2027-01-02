local _, NS = ...

------------------------------------------------------------------------
-- Viagem (Engenhoca; veio do TioUI, código nosso)
--
-- Planeja e guia ate um ponto do mundo:
--   A) plano de viagem: andar, voar (so os pontos de voo que ESTE
--      personagem ja conhece: a Engenhoca aprende quando voce abre o mapa de
--      voo) e barco ou zepelim (aprendidos sozinhos quando voce usa um);
--   B) caminhos gravados: o trajeto que voce anda em cada trecho a pe e
--      gravado e vira o caminho daquele trecho da proxima vez.
--
-- A escolha e pelo menor tempo. Um trecho a pe sem caminho gravado e uma
-- reta, e a conta dele leva +35% (a reta quase nunca e o caminho de
-- verdade: tem morro, rio, cerca). Entao um caminho gravado ganha da reta
-- se for ate 35% mais comprido que ela; mais que isso, vale a reta.
--
-- Com o Shortest Path Forever ligado (addon gratis), quem guia e ele, pela
-- API publica dele; nada dele e copiado para ca.
--
-- O que e aprendido fica em EngenhocaDB.travel (fora das opcoes do modulo,
-- para "restaurar padrao" nao apagar).
------------------------------------------------------------------------
local T = {}
NS.Travel = T

local STRAIGHT = 1.35   -- reta -> caminho de verdade (estimativa)
local FLY_SPEED = 30    -- jardas por segundo no voo
local FLY_BENT = 1.25   -- a rota do voo nao e reta
local FLY_EXTRA = 20    -- falar com o mestre de voo, decolar, pousar
local FLY_AFK = 0.8     -- na hora de escolher, o tempo voando conta 80%: você não faz nada
                        -- (sem isso a Revocação + caminhada + barco ganhava do voo direto
                        -- Auberdine > Theramore por 1 min; o tempo mostrado segue o de verdade)
local BOAT_WAIT = 90    -- espera media no porto
local ARRIVE = 25       -- chegou ao destino final (jardas)
local ARRIVE_NODE = 30  -- chegou ao mestre de voo ou ao porto
local CRUMB = 8         -- distancia entre os pontos gravados
local PATH_END = 40     -- um caminho gravado serve se termina ate aqui do alvo
local PATH_NEAR = 300   -- e se voce esta ate aqui de algum ponto dele
local MAX_PATHS = 300
local MAX_POINTS = 400

local function L(key) return NS.L["TR_" .. key] end

-- Conta pesada aos poucos: o plano da viagem levava até 90 ms de uma vez (uma travadinha
-- a cada 12 s andando com a seta de missão). Dentro de T.Later as funções pesadas chamam
-- Breath() e, passados T.SLICE ms, o resto fica para o próximo quadro. Fora dele Breath()
-- não faz nada. (Nenhum pcall pode ficar entre o T.Later e um Breath: o Lua não deixa.)
local Breath
do
	local jobs, cur, f = {}, nil, nil
	T.SLICE = 2
	local clock = rawget(_G, "debugprofilestop") or function() return 0 end
	Breath = function()
		if cur and clock() >= cur.stop then coroutine.yield() end
	end
	local function Run()
		local key, j = next(jobs)
		if not key then f:Hide() return end
		j.stop = clock() + T.SLICE
		cur = j
		local ok, a, b = coroutine.resume(j.co)
		cur = nil
		if coroutine.status(j.co) == "dead" then
			-- (pediram outro com o mesmo nome no meio: este já não vale)
			if jobs[key] == j then jobs[key] = nil end
			j.done(ok, a, b)
		end
	end
	T._RunLater = Run
	-- roda fn(...) aos poucos e chama done(deu certo, resultado 1, resultado 2)
	function T.Later(key, done, fn, ...)
		local a, b = ...
		jobs[key] = { co = coroutine.create(function() return fn(a, b) end), done = done }
		if not f then
			f = CreateFrame("Frame")
			f:SetScript("OnUpdate", Run)
		end
		f:Show()
	end
	function T.Busy(key) return jobs[key] ~= nil end
	function T.Cancel(key) jobs[key] = nil end
end

------------------------------------------------------------------------
-- Mapa e mundo
------------------------------------------------------------------------
local function Plain(v, kind)
	if issecretvalue and issecretvalue(v) then return nil end
	if kind and type(v) ~= kind then return nil end
	return v
end

local function XY(pos)
	if not pos then return nil end
	local ok, x, y = pcall(pos.GetXY, pos)
	x, y = Plain(x, "number"), Plain(y, "number")
	if ok and x and y then return x, y end
	return nil
end

local function Dist(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

local function MapInfo(map)
	if not (C_Map and C_Map.GetMapInfo and map) then return nil end
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return ok and type(info) == "table" and info or nil
end

local function ContinentMapOf(map)
	for _ = 1, 10 do
		local info = MapInfo(map)
		if not info then return nil end
		if Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent then return map end
		map = info.parentMapID
		if not map or map == 0 then return nil end
	end
	return nil
end

-- continente do mundo -> mapa daquele continente (aprendido conforme aparece
-- e guardado, para achar a zona de um porto do outro lado do mar)
local contMaps = {}
local function SavedContMaps()
	local root = NS.db
	if type(root) ~= "table" then return nil end
	if type(root.travel) ~= "table" then root.travel = {} end
	if type(root.travel.contMaps) ~= "table" then root.travel.contMaps = {} end
	return root.travel.contMaps
end
local function ContMap(cont)
	local m = contMaps[cont]
	if m then return m end
	local saved = SavedContMaps()
	m = saved and saved[cont]
	if type(m) == "number" then contMaps[cont] = m return m end
	return nil
end
local function RememberContMap(cont, map)
	if contMaps[cont] then return end
	local cm = ContinentMapOf(map)
	if not cm then return end
	contMaps[cont] = cm
	local saved = SavedContMaps()
	if saved then saved[cont] = cm end
end

-- mapa (0-1) -> continente e posicao no mundo (jardas)
local function WorldOf(map, x, y)
	if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
	cont = ok and Plain(cont, "number")
	if not cont then return nil end
	local wx, wy = XY(pos)
	if not wx then return nil end
	RememberContMap(cont, map)
	return cont, wx, wy
end

-- mundo -> posicao (0-1) num mapa do mesmo continente
local function MapPosIn(map, cont, wx, wy)
	if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
	local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(wx, wy), map)
	if not ok then return nil end
	return XY(pos)
end

local function PlayerWorld()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
	local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
	map = ok and Plain(map, "number")
	if not map then return nil end
	local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not ok2 then return nil end
	local x, y = XY(pos)
	if not x then return nil end
	return WorldOf(map, x, y)
end

-- mundo -> a zona onde o ponto esta (para o marcador e para nomes)
local function WorldToMap(cont, wx, wy)
	local cm = ContMap(cont)
	if not cm then return nil end
	local x, y = MapPosIn(cm, cont, wx, wy)
	if not x then return nil end
	if C_Map.GetMapInfoAtPosition then
		local ok, info = pcall(C_Map.GetMapInfoAtPosition, cm, x, y)
		local zone = ok and type(info) == "table" and info.mapID
		if zone and zone ~= cm then
			local zx, zy = MapPosIn(zone, cont, wx, wy)
			if zx and zx >= 0 and zx <= 1 and zy >= 0 and zy <= 1 then return zone, zx, zy end
		end
	end
	return cm, x, y
end

local function ContinentName(cont)
	local info = MapInfo(ContMap(cont))
	return info and info.name or "?"
end

local function PlaceName(cont, wx, wy)
	local map = WorldToMap(cont, wx, wy)
	local info = MapInfo(map)
	return info and info.name or ContinentName(cont)
end

T.Plain, T.WorldOf, T.PlayerWorld, T.MapInfo = Plain, WorldOf, PlayerWorld, MapInfo

------------------------------------------------------------------------
-- Shortest Path Forever (se estiver ligado)
------------------------------------------------------------------------
local function SPF()
	local t = rawget(_G, "ShortestPathForever")
	local api = type(t) == "table" and rawget(t, "API")
	if type(api) ~= "table" or type(api.Navigate) ~= "function" then return nil end
	if api.version ~= 1 and api.version ~= 2 then return nil end -- versao futura: nao arrisca
	return api
end
T.SPF = SPF

------------------------------------------------------------------------
-- O que foi aprendido
------------------------------------------------------------------------
local function DB()
	local root = NS.db
	if type(root) ~= "table" then return nil end
	local t = root.travel
	if type(t) ~= "table" then
		t = {}
		-- o que o TioUI já aprendeu (voos, barcos, caminhos) vem junto, uma vez
		local old = rawget(_G, "TioUIDB")
		old = type(old) == "table" and old.travel
		if type(old) == "table" then
			for k, v in pairs(old) do
				if k ~= "arrowPos" then t[k] = CopyTable and type(v) == "table" and CopyTable(v) or v end
			end
		end
		root.travel = t
	end
	if type(t.taxi) ~= "table" then t.taxi = {} end
	if type(t.boats) ~= "table" then t.boats = {} end
	if type(t.paths) ~= "table" then t.paths = {} end
	return t
end

local function MyTaxi()
	local d = DB()
	if not d then return {} end
	local realm = GetRealmName and GetRealmName() or ""
	local key = tostring(UnitName("player")) .. "-" .. tostring(realm)
	if type(d.taxi[key]) ~= "table" then d.taxi[key] = {} end
	return d.taxi[key]
end

-- tempo de cada voo que você já fez (segundos), por "origem-destino"
local function FlightTimes()
	local d = DB()
	if not d then return {} end
	if type(d.flightTimes) ~= "table" then d.flightTimes = {} end
	return d.flightTimes
end

-- Pontos de voo: o proprio jogo diz quais este personagem conhece quando o
-- mapa de voo abre
local function LearnTaxi()
	if not (C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID) then return end
	local okM, map = pcall(GetTaxiMapID)
	map = okM and Plain(map, "number")
	if not map then return end
	local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, map)
	if not ok or type(nodes) ~= "table" then return end
	local FS = Enum and Enum.FlightPathState or {}
	local unreachable = FS.Unreachable or 2
	local mine = MyTaxi()
	for _, node in ipairs(nodes) do
		local id = type(node) == "table" and Plain(node.nodeID, "number")
		local x, y = XY(node.position)
		if id and x then
			if node.state ~= unreachable then
				local cont, wx, wy = WorldOf(map, x, y)
				if cont then
					mine[id] = { name = Plain(node.name, "string") or "?", c = cont, x = wx, y = wy }
				end
			else
				mine[id] = nil
			end
		end
	end
end

-- Pontos de voo pelo mapa-mundi: NÃO serve no Forever. O mapa diz
-- "descoberto" (isUndiscovered = false) para pontos que o personagem nunca
-- pegou (os de Hyjal, os "zzOLD" desativados, as torres das Terras
-- Pestilentas...), e o "Levar até" mandava voar para onde você não pode.
-- Vale só o mapa de voo (LearnTaxi, ao falar com o mestre de voo). Aqui
-- só se apaga o que tinha vindo do mapa-mundi (src = "map").
local mapLearn = { maps = 0, nodes = 0, known = 0, noField = 0, removed = 0 }
T.mapLearn = mapLearn
local function LearnTaxiFromMaps()
	local d = DB()
	if not d then return 0 end
	local removed = 0
	for _, nodes in pairs(d.taxi) do
		if type(nodes) == "table" then
			for id, n in pairs(nodes) do
				if type(n) == "table" and n.src == "map" then
					nodes[id] = nil
					removed = removed + 1
				end
			end
		end
	end
	mapLearn.removed = mapLearn.removed + removed
	return 0
end
T.LearnTaxiFromMaps = LearnTaxiFromMaps

-- Barcos e zepelins: no transporte voce fica parado (velocidade 0) mas sua
-- posicao anda. O inicio disso e o porto de saida; quando voce desce (ou o
-- transporte para), o porto de chegada.
local function SaveBoat(a, b, secs)
	local d = DB()
	if not d then return end
	for _, e in ipairs(d.boats) do
		local same = e.ac == a.c and e.bc == b.c and Dist(e.ax, e.ay, a.x, a.y) < 120 and Dist(e.bx, e.by, b.x, b.y) < 120
		local back = e.ac == b.c and e.bc == a.c and Dist(e.ax, e.ay, b.x, b.y) < 120 and Dist(e.bx, e.by, a.x, a.y) < 120
		if same or back then
			e.ok = true
			e.secs = math.floor((e.secs * e.n + secs) / (e.n + 1) + 0.5)
			e.n = math.min(e.n + 1, 10)
			return
		end
	end
	d.boats[#d.boats + 1] = { ac = a.c, ax = a.x, ay = a.y, bc = b.c, bx = b.x, by = b.y, secs = math.floor(secs + 0.5), n = 1, ok = true }
	NS.Print(string.format(L("BOAT_LEARNED"), PlaceName(a.c, a.x, a.y), PlaceName(b.c, b.x, b.y)))
end

local function Round(v) return math.floor(v * 10 + 0.5) / 10 end

local function SegDist(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	if len2 == 0 then return Dist(px, py, ax, ay) end
	local t = math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2))
	return Dist(px, py, ax + t * dx, ay + t * dy)
end

-- tira pontos que nao mudam o desenho do caminho (Douglas-Peucker)
local function Simplify(pts, tol)
	local n = #pts / 2
	if n <= 2 then return pts end
	local keep = { [1] = true, [n] = true }
	local stack = { { 1, n } }
	while #stack > 0 do
		local s = table.remove(stack)
		local a, b = s[1], s[2]
		local ax, ay, bx, by = pts[a * 2 - 1], pts[a * 2], pts[b * 2 - 1], pts[b * 2]
		local far, fi = 0, nil
		for i = a + 1, b - 1 do
			local dd = SegDist(pts[i * 2 - 1], pts[i * 2], ax, ay, bx, by)
			if dd > far then far, fi = dd, i end
		end
		if fi and far > tol then
			keep[fi] = true
			stack[#stack + 1] = { a, fi }
			stack[#stack + 1] = { fi, b }
		end
	end
	local out = {}
	for i = 1, n do
		if keep[i] then
			out[#out + 1] = Round(pts[i * 2 - 1])
			out[#out + 1] = Round(pts[i * 2])
		end
	end
	return out
end

local function PathLen(pts, from)
	local len = 0
	for i = (from or 1), #pts - 3, 2 do len = len + Dist(pts[i], pts[i + 1], pts[i + 2], pts[i + 3]) end
	return len
end

local Facing -- (para onde você olha; definida na seção da seta)

-- onde você está num caminho: o trecho mais perto (de "from" em diante), quanto
-- dele já andou (0..1) e a distância até ele
local function OnPath(pts, from, px, py)
	local bestD, bi, bt = math.huge, from, 0
	for i = from, #pts - 3, 2 do
		local ax, ay, bx, by = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
		local dx, dy = bx - ax, by - ay
		local l2 = dx * dx + dy * dy
		local t = 0
		if l2 > 0 then t = math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / l2)) end
		local d = Dist(px, py, ax + t * dx, ay + t * dy)
		if d < bestD then bestD, bi, bt = d, i, t end
	end
	return bi, bt, bestD
end

-- o ponto do caminho "look" jardas À FRENTE de onde você está nele (nunca atrás)
local function AheadPoint(pts, i, t, look)
	if not pts[i + 3] then return pts[#pts - 1], pts[#pts] end
	local ax, ay, bx, by = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
	local seg = Dist(ax, ay, bx, by)
	local cx, cy = ax + (bx - ax) * t, ay + (by - ay) * t
	local left = seg * (1 - t)
	if left >= look and seg > 0 then
		local k = look / seg
		return cx + (bx - ax) * k, cy + (by - ay) * k
	end
	look = look - left
	for j = i + 2, #pts - 3, 2 do
		local s = Dist(pts[j], pts[j + 1], pts[j + 2], pts[j + 3])
		if s >= look and s > 0 then
			local k = look / s
			return pts[j] + (pts[j + 2] - pts[j]) * k, pts[j + 1] + (pts[j + 3] - pts[j + 1]) * k
		end
		look = look - s
	end
	return pts[#pts - 1], pts[#pts]
end
T._OnPath, T._AheadPoint = OnPath, AheadPoint

-- grava o trecho a pe que voce acabou de andar
local function SavePath(c, crumbs, label)
	T.ptFor = nil
	local d = DB()
	if not d or #crumbs < 6 then return end
	local pts = Simplify(crumbs, 5)
	if #pts / 2 > MAX_POINTS then return end
	local len = PathLen(pts)
	if len < 60 then return end
	local n = #pts
	-- o mesmo trecho (começa e termina no mesmo lugar): fica só o mais curto.
	-- Se o gravado já é mais curto (ex.: desta vez você deu a volta fugindo de
	-- monstro), o novo é jogado fora.
	for i = #d.paths, 1, -1 do
		local old = d.paths[i]
		local p = old.p
		local m = #p
		if old.c == c and Dist(p[m - 1], p[m], pts[n - 1], pts[n]) < 30 and Dist(p[1], p[2], pts[1], pts[2]) < 80 then
			if (old.len or PathLen(p)) <= len then return end
			table.remove(d.paths, i)
		end
	end
	d.paths[#d.paths + 1] = { c = c, p = pts, len = math.floor(len), t = time and time() or 0 }
	while #d.paths > MAX_PATHS do table.remove(d.paths, 1) end
	if label then NS.Print(string.format(L("PATH_SAVED"), label)) end
end

function T:ForgetPaths()
	T.ptFor = nil
	local d = DB()
	if not d then return 0 end
	local n = #d.paths
	d.paths = {}
	return n
end

function T:Counts()
	local d = DB()
	local taxi = 0
	for _ in pairs(MyTaxi()) do taxi = taxi + 1 end
	return taxi, d and #d.boats or 0, d and #d.paths or 0
end

------------------------------------------------------------------------
-- Plano (A, usando B nos trechos a pe)
------------------------------------------------------------------------
local function RunSpeed()
	local s = 7
	if GetUnitSpeed then
		local ok, _, run = pcall(GetUnitSpeed, "player")
		run = ok and Plain(run, "number")
		if run and run > s then s = run end
	end
	-- no Forever a montaria vem no 40: conta com ela
	local lv = UnitLevel and UnitLevel("player") or 1
	if type(lv) == "number" and lv >= 40 and s < 11.2 then s = 11.2 end
	return s
end

-- caminhos gravados que passam perto do alvo (no fim ou no meio);
-- ti = o ponto do caminho mais perto do alvo
local function PathsTo(c, x, y, keep)
	local d = DB()
	-- (mestres de voo e portos não mudam de lugar: guarda até gravar outro caminho)
	local all = d and d.paths
	local key = keep and (c .. ":" .. x .. ":" .. y)
	if key then
		if T.ptFor ~= all or T.ptN ~= #all then T.ptFor, T.ptN, T.pt = all, #all, {} end
		if T.pt[key] then return T.pt[key] end
	end
	local out = {}
	for n, p in ipairs(all or {}) do
		if n % 8 == 0 then Breath() end
		local pts = p.p
		if p.c == c and #pts >= 4 then
			local ti, td = nil, PATH_END
			for i = 1, #pts, 2 do
				local dd = Dist(pts[i], pts[i + 1], x, y)
				if dd <= td then ti, td = i, dd end
			end
			if ti then out[#out + 1] = { p = pts, ti = ti } end
		end
	end
	if key and T.ptFor == all and T.ptN == #all then T.pt[key] = out end
	return out
end

-- comprimento entre os pontos i e j do caminho (em qualquer sentido)
local function SubLen(pts, i, j)
	if i > j then i, j = j, i end
	local len = 0
	for k = i, j - 2, 2 do len = len + Dist(pts[k], pts[k + 1], pts[k + 2], pts[k + 3]) end
	return len
end

-- pedaço do caminho de i até j (ao contrário se j vem antes de i)
local function Slice(pts, i, j)
	local out = {}
	local step = (j >= i) and 2 or -2
	for k = i, j, step do out[#out + 1], out[#out + 2] = pts[k], pts[k + 1] end
	return out
end

-- Ilhas: andar de dentro para fora (ou o contrário) é NADAR pelo mar.
-- Elipse no mapa da zona (centro e raios em %, 0-100).
local ISLANDS = {
	{ map = 1438, x = 45, y = 52, rx = 28, ry = 31 },     -- Teldrassil (em cima da árvore, com Darnassus)
	{ map = 1438, x = 55.5, y = 91, rx = 5, ry = 7 },     -- Vila Rut'theran
	{ map = 1444, x = 30.5, y = 44, rx = 4.5, ry = 7 },   -- Plumaluna (Feralas)
}
local SWIM = 4.7          -- jardas por segundo nadando
local SWIM_EXTRA = 30     -- sair e entrar na água, correnteza...
local islandCache
local function Islands()
	if islandCache then return islandCache end
	local list, failed = {}, false
	for i, d in ipairs(ISLANDS) do
		local c, cx, cy = WorldOf(d.map, d.x / 100, d.y / 100)
		local c1, ax, ay = WorldOf(d.map, (d.x + d.rx) / 100, d.y / 100)
		local c2, bx, by = WorldOf(d.map, d.x / 100, (d.y + d.ry) / 100)
		if c and c1 and c2 then
			list[#list + 1] = { id = i, c = c, x = cx, y = cy, ax = ax - cx, ay = ay - cy, bx = bx - cx, by = by - cy }
		else
			failed = true
		end
	end
	if not failed then islandCache = list end
	return list
end
local function IslandOf(c, x, y)
	for _, isl in ipairs(Islands()) do
		if isl.c == c then
			-- coordenadas no sistema dos dois raios da elipse
			local dx, dy = x - isl.x, y - isl.y
			local la, lb = isl.ax * isl.ax + isl.ay * isl.ay, isl.bx * isl.bx + isl.by * isl.by
			if la > 0 and lb > 0 then
				local u = (dx * isl.ax + dy * isl.ay) / la
				local v = (dx * isl.bx + dy * isl.by) / lb
				if u * u + v * v <= 1 then return isl.id end
			end
		end
	end
	return 0
end
T._IslandOf = IslandOf
function T._ResetIslands() islandCache = nil end

-- tempo a pe de a ate b, e o caminho gravado usado (se compensar)
local function WalkCost(a, b, speed)
	if a.c ~= b.c then return nil end
	local best = Dist(a.x, a.y, b.x, b.y) * STRAIGHT
	-- de uma ilha para fora: nadando (mais devagar), não andando
	if IslandOf(a.c, a.x, a.y) ~= IslandOf(b.c, b.x, b.y) then
		best = Dist(a.x, a.y, b.x, b.y) * speed / SWIM + SWIM_EXTRA * speed
	end
	local use
	for _, e in ipairs(b.paths or {}) do
		local pts, ti = e.p, e.ti
		local bi, bd = 1, math.huge
		for i = 1, #pts, 2 do
			local dd = Dist(a.x, a.y, pts[i], pts[i + 1])
			if dd < bd then bi, bd = i, dd end
		end
		if bd <= PATH_NEAR and bi ~= ti then
			local cost = bd * STRAIGHT + SubLen(pts, bi, ti) + Dist(pts[ti], pts[ti + 1], b.x, b.y)
			if cost < best then best, use = cost, { pts, bi, ti } end
		end
	end
	local how = use and { path = Slice(use[1], use[2], use[3]), from = 1 } or nil
	return best / speed, how
end

------------------------------------------------------------------------
-- Travessias fixas do mundo (barcos e zepelins), para o caminho entre
-- continentes funcionar mesmo sem ter pego nenhum ainda. Posicoes
-- aproximadas no mapa da zona (0-100); a que voce pegar de verdade e
-- aprendida com a posicao exata e passa a valer junto.
-- f = faccao que pode usar (nil = todos)
------------------------------------------------------------------------
local KNOWN_CROSSINGS = {
	-- Vila Catraca (Sertao) <-> Angra do Butim (Selva do Espinhaco): todos
	{ a = { 1413, 63.7, 38.6 }, b = { 1434, 25.8, 73.1 }, secs = 70 },
	-- zepelins da Horda: Orgrimmar <-> Cidade Baixa, Orgrimmar <-> Grom'gol, Cidade Baixa <-> Grom'gol
	{ a = { 1411, 50.9, 13.6 }, b = { 1420, 60.7, 58.8 }, secs = 70, f = "Horde" },
	{ a = { 1411, 50.6, 12.5 }, b = { 1434, 31.6, 29.1 }, secs = 70, f = "Horde" },
	{ a = { 1420, 61.9, 59.1 }, b = { 1434, 31.4, 30.1 }, secs = 70, f = "Horde" },
	-- barcos da Alianca: Porto de Menethil <-> Theramore, Menethil <-> Auberdine
	{ a = { 1437, 5.0, 63.4 }, b = { 1445, 71.6, 56.4 }, secs = 70, f = "Alliance" },
	{ a = { 1437, 4.6, 57.0 }, b = { 1439, 32.4, 43.8 }, secs = 70, f = "Alliance" },
	-- portais (ida e volta, sem espera): Darnassus (Jardins do Templo) <-> Vila Rut'theran
	{ a = { 1457, 30.0, 41.0 }, b = { 1438, 55.9, 89.4 }, secs = 3, portal = true,
		an = "PLACE_DARNASSUS", bn = "PLACE_RUTTHERAN" },
}
local knownCache

-- Barcos, zepelins, metrô e portais do mapa da Engenhoca (MapData, tipo
-- "travel"): cada um diz o mapa de destino. Junta o par (A -> B com B -> A);
-- no mesmo mapa (balsa de Plumaluna), as duas pontas do mapa.
local function TravelPlace(e)
	local pt = GetLocale and GetLocale() == "ptBR"
	local name = (pt and e[6]) or e[5]
	if type(name) ~= "string" then return nil end
	local s = name:match(" para (.+)$") or name:match(" to (.+)$") or name
	s = s:gsub(" e depois para .*$", ""):gsub(" and onto .*$", "")
	return s
end
local function MapCrossings()
	local out = {}
	if type(NS.MapData) ~= "table" then return out end
	local groups = {}
	for map, list in pairs(NS.MapData) do
		for _, e in ipairs(list) do
			if e[1] == "travel" and type(e[12]) == "number" then
				local key = map .. ">" .. e[12]
				groups[key] = groups[key] or {}
				table.insert(groups[key], { map = map, e = e })
			end
		end
	end
	local FAC = { A = "Alliance", H = "Horde" }
	local function Add(p, q)
		local en = tostring(p.e[5] or "")
		local portal = en:find("Portal") ~= nil
		local tram = en:find("Tram") ~= nil
		out[#out + 1] = { a = { p.map, p.e[3], p.e[4] }, b = { q.map, q.e[3], q.e[4] },
			secs = portal and 3 or tram and 50 or 70, portal = portal or nil,
			f = FAC[p.e[2]] or FAC[q.e[2]], anText = TravelPlace(q.e), bnText = TravelPlace(p.e) }
	end
	for key, g in pairs(groups) do
		local m, d = key:match("^(%d+)>(%d+)$")
		m, d = tonumber(m), tonumber(d)
		if m == d then
			if #g == 2 then Add(g[1], g[2]) end
		elseif m < d then
			local back = groups[d .. ">" .. m]
			if back and #g == 1 and #back == 1 then Add(g[1], back[1]) end
		end
	end
	return out
end
T._MapCrossings = MapCrossings

local function KnownCrossings()
	if knownCache then return knownCache end
	local list = {}
	local okF, faction = pcall(UnitFactionGroup, "player")
	faction = okF and Plain(faction, "string") or nil
	local failed = false
	local all = {}
	for _, k in ipairs(KNOWN_CROSSINGS) do all[#all + 1] = k end
	for _, k in ipairs(MapCrossings()) do all[#all + 1] = k end
	-- repetida: a que fica herda os nomes dos portos da repetida (as fixas não têm nome)
	local function Dup(e)
		local function Near(c1, x1, y1, c2, x2, y2) return c1 == c2 and Dist(x1, y1, x2, y2) < 120 end
		for _, o in ipairs(list) do
			local same = Near(e.ac, e.ax, e.ay, o.ac, o.ax, o.ay) and Near(e.bc, e.bx, e.by, o.bc, o.bx, o.by)
			local back = Near(e.ac, e.ax, e.ay, o.bc, o.bx, o.by) and Near(e.bc, e.bx, e.by, o.ac, o.ax, o.ay)
			if same or back then
				if same then
					o.an, o.bn = o.an or e.an, o.bn or e.bn
				else
					o.an, o.bn = o.an or e.bn, o.bn or e.an
				end
				return true
			end
		end
	end
	for i, k in ipairs(all) do
		if not k.f or not faction or k.f == faction then
			local ac, ax, ay = WorldOf(k.a[1], k.a[2] / 100, k.a[3] / 100)
			local bc, bx, by = WorldOf(k.b[1], k.b[2] / 100, k.b[3] / 100)
			if ac and bc then
				local e = { ac = ac, ax = ax, ay = ay, bc = bc, bx = bx, by = by, secs = k.secs, known = true,
					portal = k.portal, an = k.anText or (k.an and L(k.an)), bn = k.bnText or (k.bn and L(k.bn)) }
				-- a do mapa repetindo uma fixa: fica a fixa
				if not Dup(e) then list[#list + 1] = e end
			elseif i <= #KNOWN_CROSSINGS then
				failed = true
			end
		end
	end
	-- so guarda quando o jogo respondeu tudo (mapas carregam aos poucos)
	if not failed then knownCache = list end
	return list
end

-- aprendida por voce perto de uma fixa (mesmos dois portos): fica so a aprendida
local function SameCrossing(e, k)
	local function Near(c1, x1, y1, c2, x2, y2) return c1 == c2 and Dist(x1, y1, x2, y2) < 120 end
	return (Near(e.ac, e.ax, e.ay, k.ac, k.ax, k.ay) and Near(e.bc, e.bx, e.by, k.bc, k.bx, k.by))
		or (Near(e.ac, e.ax, e.ay, k.bc, k.bx, k.by) and Near(e.bc, e.bx, e.by, k.ac, k.ax, k.ay))
end
-- os barcos aprendidos que valem. Até a v1.0.73, andar no convés partia a viagem em pedaços
-- no meio do mar e cada pedaço virava um "barco": dos antigos (sem ok) só vale o que
-- repete uma travessia conhecida, de porto a porto
function T._Boats()
	local d = DB()
	local out = {}
	for _, e in ipairs(d and d.boats or {}) do
		local ok = e.ok
		if not ok then
			for _, k in ipairs(KnownCrossings()) do if SameCrossing(e, k) then ok = true break end end
		end
		if ok then out[#out + 1] = e end
	end
	return out
end

------------------------------------------------------------------------
-- Atalhos: Pedra de Regresso, Chamado Astral (xamã), teleportes do mago e do
-- druida. Só entram no plano se você tem, está pronto (recarga) e o jogo
-- deixa usar. "extra" = quanto precisa economizar para valer gastar.
-- Para onde a pedra leva o jogo não diz (só o nome): a Engenhoca aprende
-- quando você marca a pedra no taberneiro ou quando usa uma vez.
------------------------------------------------------------------------
local HEARTH_ITEM = 6948
local TELE_CAST = 20 -- conjurar (10 s) + carregar
local TELES = {
	{ key = "home", item = HEARTH_ITEM, spell = 8690, extra = 120 },
	{ key = "home", spell = 556, extra = 60 },                                       -- Chamado Astral
	{ key = "moonglade", spell = 18960, map = 1450, x = 0.56, y = 0.32, extra = 60 }, -- druida
	{ key = "sw", spell = 3561, map = 1453, x = 0.62, y = 0.72, extra = 30 },       -- mago (centro da cidade
	{ key = "if", spell = 3562, map = 1455, x = 0.52, y = 0.50, extra = 30 },       -- até aprender onde cai)
	{ key = "darn", spell = 3565, map = 1457, x = 0.45, y = 0.55, extra = 30 },
	{ key = "org", spell = 3567, map = 1454, x = 0.48, y = 0.65, extra = 30 },
	{ key = "uc", spell = 3563, map = 1458, x = 0.65, y = 0.40, extra = 30 },
	{ key = "tb", spell = 3566, map = 1456, x = 0.45, y = 0.55, extra = 30 },
}
T.TELES = TELES

local function TeleStore()
	local d = DB()
	if not d then return {} end
	if type(d.tele) ~= "table" then d.tele = {} end
	local realm = GetRealmName and GetRealmName() or ""
	local key = tostring(UnitName("player")) .. "-" .. tostring(realm)
	if type(d.tele[key]) ~= "table" then d.tele[key] = {} end
	return d.tele[key]
end
T._TeleStore = TeleStore

local function BindName()
	local ok, n = pcall(GetBindLocation)
	return ok and Plain(n, "string") or nil
end

local function Now() return GetTime and GetTime() or 0 end

-- segundos até poder usar
local function CooldownOf(start, dur)
	start, dur = Plain(start, "number"), Plain(dur, "number")
	if not (start and dur) or dur <= 1.5 or start <= 0 then return 0 end
	return math.max(0, start + dur - Now())
end
-- nil = não tem / não pode usar; número = segundos de recarga que faltam
local function TeleLeft(t)
	if t.item then
		local cnt = 0
		local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
		if fn then
			local ok, n = pcall(fn, t.item)
			cnt = ok and Plain(n, "number") or 0
		end
		if cnt <= 0 then return nil end
		local cd = (C_Container and C_Container.GetItemCooldown) or rawget(_G, "GetItemCooldown")
		if not cd then return 0 end
		local ok, st, du = pcall(cd, t.item)
		return ok and CooldownOf(st, du) or 0
	end
	local known = false
	for _, fn in ipairs({ rawget(_G, "IsPlayerSpell") or false, rawget(_G, "IsSpellKnown") or false }) do
		if fn then
			local ok, v = pcall(fn, t.spell)
			if ok and v == true then known = true break end
		end
	end
	if not known then return nil end
	-- o jogo diz se dá para usar (ex.: mago sem Runa de Teletransporte)
	local us = (C_Spell and C_Spell.IsSpellUsable) or rawget(_G, "IsUsableSpell")
	if us then
		local ok, v = pcall(us, t.spell)
		if ok and Plain(v, "boolean") == false then return nil end
	end
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, t.spell)
		if ok and type(info) == "table" then return CooldownOf(info.startTime, info.duration) end
	end
	local cd = rawget(_G, "GetSpellCooldown")
	if cd then
		local ok, st, du = pcall(cd, t.spell)
		if ok then return CooldownOf(st, du) end
	end
	return 0
end
T._TeleLeft = TeleLeft

-- para onde leva (o que aprendeu vale mais que o centro da cidade)
local function TeleSpot(t)
	local st = TeleStore()[t.key]
	if type(st) == "table" and st.c then
		-- a pedra foi marcada em outro lugar depois: o aprendido não vale mais
		if t.key == "home" and st.bind and BindName() and st.bind ~= BindName() then return nil end
		return st.c, st.x, st.y
	end
	if t.map then return WorldOf(t.map, t.x, t.y) end
end

local function TeleName(t)
	if t.item then
		local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(t.item)
		return (type(n) == "string" and n ~= "") and n or L("HEARTH")
	end
	local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(t.spell)
	if not n and GetSpellInfo then n = GetSpellInfo(t.spell) end
	return type(n) == "string" and n or "?"
end

-- os atalhos que dá para usar agora (ou logo: até 30 s de recarga)
local function TeleNodes()
	local out = {}
	for _, t in ipairs(TELES) do
		local left = TeleLeft(t)
		if left and left <= 30 then
			local c, x, y = TeleSpot(t)
			if c then
				out[#out + 1] = { kind = "tele", c = c, x = x, y = y, tele = t, wait = left,
					use = TeleName(t), place = t.key == "home" and BindName() or nil }
			end
		end
	end
	return out
end
T._TeleNodes = TeleNodes

-- aprende para onde levou: guarda a posição de quando começou a conjurar
-- e, depois que deu certo, espera você aparecer longe dali
local castFrom, pendingTele
local function TeleFor(spell)
	for _, t in ipairs(TELES) do
		if t.spell == spell then return t end
	end
end
local function SaveHome()
	local pc, px, py = PlayerWorld()
	if pc then TeleStore().home = { c = pc, x = px, y = py, bind = BindName() } end
end
T._SaveHome = SaveHome
local function TeleWatch()
	local p = pendingTele
	if not p then return end
	if Now() - p.at > 90 then pendingTele = nil return end
	local pc, px, py = PlayerWorld()
	if pc and (pc ~= p.c or Dist(px, py, p.x, p.y) > 200) then
		local e = { c = pc, x = px, y = py }
		if p.t.key == "home" then e.bind = BindName() end
		TeleStore()[p.t.key] = e
		pendingTele = nil
	end
end
T._TeleWatch = TeleWatch
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "HEARTHSTONE_BOUND", "CHAT_MSG_SYSTEM" }) do pcall(ev.RegisterEvent, ev, e) end
	pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, "UNIT_SPELLCAST_START", "player")
	pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	ev:SetScript("OnEvent", function(_, event, a, _, c)
		if not NS.db then return end
		if event == "HEARTHSTONE_BOUND" then
			SaveHome() -- marcou no taberneiro: você está do lado dele
		elseif event == "CHAT_MSG_SYSTEM" then
			-- "X agora é o seu lar." (o texto do próprio jogo)
			local fmt = rawget(_G, "ERR_DEATHBIND_SUCCESS_S")
			if type(a) == "string" and not (issecretvalue and issecretvalue(a)) and type(fmt) == "string" then
				local pat = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
				if a:match(pat) then SaveHome() end
			end
		elseif a == "player" then
			local t = TeleFor(c)
			if not t then return end
			if event == "UNIT_SPELLCAST_START" then
				local pc, px, py = PlayerWorld()
				castFrom = pc and { c = pc, x = px, y = py } or nil
			elseif castFrom then
				pendingTele = { t = t, at = Now(), c = castFrom.c, x = castFrom.x, y = castFrom.y }
				castFrom = nil
			end
		end
	end)
	local acc = 0
	ev:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 1 then return end
		acc = 0
		TeleWatch()
	end)
end

-- trecho a pé que a estrada mostrou ser bem mais longo (montanha no meio):
-- origem>destino -> tempo pela estrada
-- em quadrados de 100 jardas: o mestre de voo ao seu lado vale o mesmo que você
local function PairKey(a, b)
	local function F(v) return math.floor(v / 100) end
	return tostring(a.c) .. ":" .. F(a.x) .. "," .. F(a.y) .. ">" .. tostring(b.c) .. ":" .. F(b.x) .. "," .. F(b.y)
end

local function Plan(from, to, pen)
	local speed = RunSpeed()
	from.kind, to.kind = "start", "dest"
	local nodes = { from, to }
	-- atalhos (pedra, Chamado Astral, teleportes): só saindo de onde você está
	local okT, teles = pcall(TeleNodes)
	for _, n in ipairs(okT and teles or {}) do nodes[#nodes + 1] = n end
	for id, n in pairs(MyTaxi()) do
		if type(n) == "table" and n.c then
			nodes[#nodes + 1] = { kind = "taxi", c = n.c, x = n.x, y = n.y, name = n.name, id = id }
		end
	end
	local crossings = T._Boats()
	local learned = #crossings
	for _, k in ipairs(KnownCrossings()) do
		local dup = false
		for i = 1, learned do
			local e = crossings[i]
			if SameCrossing(e, k) then dup = true break end
		end
		if not dup then crossings[#crossings + 1] = k end
	end
	for _, e in ipairs(crossings) do
		local an, bn = e.an, e.bn
		-- aprendida andando nela: os nomes dos portos vêm da conhecida igual
		if not an and not bn then
			for _, k in ipairs(KnownCrossings()) do
				if SameCrossing(e, k) then
					if e.ac == k.ac and Dist(e.ax, e.ay, k.ax, k.ay) < 120 then an, bn = k.an, k.bn
					else an, bn = k.bn, k.an end
					break
				end
			end
		end
		local A = { kind = "dock", c = e.ac, x = e.ax, y = e.ay, secs = e.secs, portal = e.portal, place = an }
		local B = { kind = "dock", c = e.bc, x = e.bx, y = e.by, secs = e.secs, portal = e.portal, place = bn }
		A.pair, B.pair = B, A
		nodes[#nodes + 1] = A
		nodes[#nodes + 1] = B
	end
	for i = 2, #nodes do nodes[i].paths = PathsTo(nodes[i].c, nodes[i].x, nodes[i].y, nodes[i].kind == "taxi" or nodes[i].kind == "dock") end

	-- Dijkstra (poucos nos: dezenas)
	local dist, prev, done = { [1] = 0 }, {}, {}
	while true do
		local u, ud
		for i = 1, #nodes do
			if not done[i] and dist[i] and (not ud or dist[i] < ud) then u, ud = i, dist[i] end
		end
		if not u or u == 2 then break end
		done[u] = true
		local a = nodes[u]
		for v = 2, #nodes do
			if v ~= u and not done[v] then
				Breath()
				local b = nodes[v]
				local cost, how, mode, real
				if a.c == b.c then
					cost, how = WalkCost(a, b, speed)
					mode = "walk"
					-- em linha reta passava por dentro da montanha: vale o tempo pela estrada
					-- montanha no meio (a estrada dá muita volta): vale o tempo pela estrada
					local r = pen and not how and pen.wall and pen.wall(a, b)
					if r and r / speed > cost then cost = r / speed end
					-- até o lugar da pedra/teleporte não se anda: lá só se chega teleportando
					if b.kind == "tele" then cost = nil end
					if a.kind == "taxi" and b.kind == "taxi" then
						local fly = Dist(a.x, a.y, b.x, b.y) * FLY_BENT / FLY_SPEED + FLY_EXTRA
						local learned = FlightTimes()[tostring(a.id) .. "-" .. tostring(b.id)]
						if type(learned) == "number" then fly = learned + FLY_EXTRA end
						local pick = (fly - FLY_EXTRA) * FLY_AFK + FLY_EXTRA
						if pick < cost then cost, how, mode, real = pick, nil, "fly", fly end
					end
				end
				if u == 1 and b.kind == "tele" then
					local rt = TELE_CAST + (b.wait or 0)
					local tc = rt + (b.tele.extra or 0)
					if not cost or tc < cost then cost, how, mode, real = tc, nil, "tele", rt end
				end
				if a.pair == b then
					local boat = (a.portal and 0 or BOAT_WAIT) + (a.secs or 60)
					if not cost or boat < cost then cost, how, mode, real = boat, nil, a.portal and "portal" or "boat", nil end
				end
				if cost and (not dist[v] or ud + cost < dist[v]) then
					dist[v] = ud + cost
					prev[v] = { u = u, mode = mode, how = how, secs = cost, real = real }
				end
			end
		end
	end
	if not dist[2] then return nil end
	local legs = {}
	local v = 2
	while prev[v] do
		local p = prev[v]
		table.insert(legs, 1, { mode = p.mode, from = nodes[p.u], to = nodes[v], how = p.how, secs = p.real or p.secs })
		v = p.u
	end
	-- o total é o tempo de verdade (sem a margem dos atalhos)
	local total = 0
	for _, leg in ipairs(legs) do total = total + (leg.secs or 0) end
	return legs, total
end

------------------------------------------------------------------------
-- Estradas (RoadData.lua): pontos e trechos traçados pela Engenhoca a partir
-- do desenho do mapa de cada zona (posições em % do mapa, como o MapData).
-- O trecho a pé vai pela estrada quando ela existe: sai do ponto mais perto
-- dela, segue os trechos e deixa a estrada no ponto mais perto do destino.
------------------------------------------------------------------------
local ROAD = 0.85        -- na estrada anda melhor que no meio do mato
local ROAD_REACH = 600   -- até aqui (jardas) vale ir até a estrada
local ROAD_LONGER = 2.0  -- aceita estrada até 2x a linha reta (é o padrão)
local ROAD_MIN = 150     -- perto assim do destino, vai direto
local roadGraph = {}     -- continente -> grafo (false = sem estrada)

local function RoadGraph(c)
	local g = roadGraph[c]
	if g ~= nil then return g or nil end
	-- layer: 0 = estradas das zonas; cidade = o número do mapa dela (as ruas da
	-- cidade só se ligam ao resto pelos portões: no mundo, as estradas da zona
	-- em volta podem passar "por cima" dela, como em Altaforja)
	g = { x = {}, y = {}, adj = {}, layer = {}, map = {} }
	local cell = {} -- grade de 20 jardas para juntar pontos iguais (borda de zonas)
	local zoneNodes = {} -- mapa -> lista de nós na camada 0 (para ligar saídas de zona)
	local function Key(x, y) return math.floor(x / 20) .. ":" .. math.floor(y / 20) end
	local function Near(x, y, layer)
		local cx, cy = math.floor(x / 20), math.floor(y / 20)
		for i = -1, 1 do
			for j = -1, 1 do
				for _, k in ipairs(cell[(cx + i) .. ":" .. (cy + j)] or {}) do
					if g.layer[k] == layer and Dist(g.x[k], g.y[k], x, y) < 15 then return k end
				end
			end
		end
	end
	local function AddNode(wx, wy, layer, map)
		local k = Near(wx, wy, layer)
		if not k then
			k = #g.x + 1
			g.x[k], g.y[k], g.adj[k], g.layer[k], g.map[k] = wx, wy, {}, layer, map
			local key = Key(wx, wy)
			cell[key] = cell[key] or {}
			table.insert(cell[key], k)
		end
		if layer == 0 and map then
			zoneNodes[map] = zoneNodes[map] or {}
			table.insert(zoneNodes[map], k)
		end
		return k
	end
	local function Link(a, b)
		if not (a and b and a ~= b) then return end
		for _, ed in ipairs(g.adj[a]) do if ed[1] == b then return end end
		local d = Dist(g.x[a], g.y[a], g.x[b], g.y[b])
		table.insert(g.adj[a], { b, d })
		table.insert(g.adj[b], { a, d })
	end
	local gates = {}
	for map, z in pairs(NS.RoadData or {}) do
		local layer = z.city and map or 0
		local id, n = {}, z.n or {}
		for i = 1, #n - 1, 2 do
			if i % 16 == 1 then Breath() end
			local cc, wx, wy = WorldOf(map, n[i] / 100, n[i + 1] / 100)
			if cc == c then id[(i + 1) / 2] = AddNode(wx, wy, layer, map) end
		end
		local e = z.e or {}
		for i = 1, #e - 1, 2 do
			Link(id[e[i]], id[e[i + 1]])
		end
		for _, gi in ipairs(z.city and z.g or {}) do
			if id[gi] then gates[#gates + 1] = id[gi] end
		end
	end
	-- passagens entre zonas que nenhum dos dois mapas desenha (RoadLinks:
	-- desfiladeiro de Dun Algaz...): liga a ponta de uma estrada à da outra
	for _, l in ipairs(NS.RoadLinks or {}) do
		local c1, x1, y1 = WorldOf(l[1], l[2] / 100, l[3] / 100)
		local c2, x2, y2 = WorldOf(l[4], l[5] / 100, l[6] / 100)
		if c1 == c and c2 == c then Link(Near(x1, y1, 0), Near(x2, y2, 0)) end
	end
	-- passagens recíprocas entre zonas (MapData "exit"): conecta estradas que
	-- param antes da borda do mapa (ex.: Crepúsculo <-> Vento Morto <-> Pântano <-> Barreira)
	local rd = NS.RoadData or {}
	local byPair = {}
	for src, list in pairs(NS.MapData or {}) do
		Breath()
		if type(src) == "number" and not (rd[src] and rd[src].city) then
			for _, it in ipairs(list) do
				local dst = it[1] == "exit" and it[12]
				if type(dst) == "number" and dst ~= src and not (rd[dst] and rd[dst].city) and it[3] and it[4] then
					local cc, wx, wy = WorldOf(src, it[3] / 100, it[4] / 100)
					if cc == c then
						local pk = src .. ">" .. dst
						byPair[pk] = byPair[pk] or {}
						table.insert(byPair[pk], { x = wx, y = wy, src = src, dst = dst })
					end
				end
			end
		end
	end
	local function NearestInZone(map, x, y, maxD)
		local best, bd
		for _, k in ipairs(zoneNodes[map] or {}) do
			local d = Dist(g.x[k], g.y[k], x, y)
			if d <= maxD and (not bd or d < bd) then best, bd = k, d end
		end
		return best
	end
	for _, list in pairs(byPair) do
		Breath()
		for _, e1 in ipairs(list) do
			if e1.src < e1.dst then
				local rev = byPair[e1.dst .. ">" .. e1.src]
				if rev then
					local e2, bd
					for _, cand in ipairs(rev) do
						local d = Dist(e1.x, e1.y, cand.x, cand.y)
						if d <= 800 and (not bd or d < bd) then e2, bd = cand, d end
					end
					if e2 then
						local a = NearestInZone(e1.src, e1.x, e1.y, 700)
						local b = NearestInZone(e1.dst, e2.x, e2.y, 700)
						if a and b then
							local n1 = AddNode(e1.x, e1.y, 0, e1.src)
							local n2 = AddNode(e2.x, e2.y, 0, e1.dst)
							Link(a, n1)
							Link(n1, n2)
							Link(n2, b)
						end
					end
				end
			end
		end
	end
	-- portão da cidade -> o ponto de estrada de fora mais perto (até 150 jardas)
	for _, k in ipairs(gates) do
		Breath()
		local best, bd
		for j = 1, #g.x do
			if g.layer[j] == 0 then
				local d = Dist(g.x[k], g.y[k], g.x[j], g.y[j])
				if d <= 150 and (not bd or d < bd) then best, bd = j, d end
			end
		end
		Link(k, best)
	end
	if #g.x == 0 then
		g = false
	else
		-- pedaço de cada ponto (estradas que se ligam ficam no mesmo)
		g.comp = {}
		local n = 0
		for s0 = 1, #g.x do
			if not g.comp[s0] then
				Breath()
				n = n + 1
				local stack = { s0 }
				g.comp[s0] = n
				while #stack > 0 do
					local u = table.remove(stack)
					for _, ed in ipairs(g.adj[u]) do
						if not g.comp[ed[1]] then
							g.comp[ed[1]] = n
							stack[#stack + 1] = ed[1]
						end
					end
				end
			end
		end
	end
	-- (outro cálculo pode ter terminado o mesmo desenho enquanto este esperava)
	if roadGraph[c] == nil then roadGraph[c] = g else g = roadGraph[c] end
	return g or nil
end

-- ponto da estrada mais perto (em cima de um trecho): distância, as duas
-- pontas do trecho e o ponto
local function Project(g, x, y)
	local best, ba, bb, qx, qy
	for a = 1, #g.x do
		local ax, ay = g.x[a], g.y[a]
		for _, ed in ipairs(g.adj[a]) do
			local b = ed[1]
			if b > a then
				local dx, dy = g.x[b] - ax, g.y[b] - ay
				local l2 = dx * dx + dy * dy
				local t = 0
				if l2 > 0 then t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / l2)) end
				local px, py = ax + t * dx, ay + t * dy
				local d = Dist(x, y, px, py)
				if not best or d < best then best, ba, bb, qx, qy = d, a, b, px, py end
			end
		end
	end
	return best, ba, bb, qx, qy
end

-- o trecho mais perto de cada pedaço da estrada (até "reach" jardas):
-- pedaço -> { d, a, b, qx, qy }
local function ProjectAll(g, x, y, reach, layer)
	local out = {}
	layer = layer or 0
	for a = 1, #g.x do
		if a % 128 == 0 then Breath() end
		local ax, ay = g.x[a], g.y[a]
		for _, ed in ipairs(g.adj[a]) do
			local b = ed[1]
			if b > a and (g.layer[a] or 0) == layer and (g.layer[b] or 0) == layer then
				local dx, dy = g.x[b] - ax, g.y[b] - ay
				local l2 = dx * dx + dy * dy
				local t = 0
				if l2 > 0 then t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / l2)) end
				local px, py = ax + t * dx, ay + t * dy
				local d = Dist(x, y, px, py)
				if d <= reach then
					local k = g.comp[a]
					local o = out[k]
					if not o or d < o.d then out[k] = { d = d, a = a, b = b, qx = px, qy = py } end
				end
			end
		end
	end
	return out
end

-- menor caminho na estrada (Dijkstra com fila de prioridade)
-- t1, t2: para quando os dois já têm a menor distância (sem eles, mede tudo)
local function Dijkstra(g, seeds, t1, t2)
	local dist, prev, heap = {}, {}, {}
	local count, left = 0, t1 and (t1 == t2 and 1 or 2) or -1
	local function push(n, d)
		heap[#heap + 1] = { n, d }
		local i = #heap
		while i > 1 do
			local p = math.floor(i / 2)
			if heap[p][2] <= heap[i][2] then break end
			heap[p], heap[i] = heap[i], heap[p]
			i = p
		end
	end
	local function pop()
		local top = heap[1]
		local last = table.remove(heap)
		if #heap > 0 then
			heap[1] = last
			local i = 1
			while true do
				local l, r, m = i * 2, i * 2 + 1, i
				if heap[l] and heap[l][2] < heap[m][2] then m = l end
				if heap[r] and heap[r][2] < heap[m][2] then m = r end
				if m == i then break end
				heap[m], heap[i] = heap[i], heap[m]
				i = m
			end
		end
		return top
	end
	for _, s in ipairs(seeds) do
		if not dist[s[1]] or s[2] < dist[s[1]] then
			dist[s[1]] = s[2]
			push(s[1], s[2])
		end
	end
	while #heap > 0 do
		local it = pop()
		local u, d = it[1], it[2]
		count = count + 1
		if count % 64 == 0 then Breath() end
		if d <= dist[u] then
			if u == t1 or u == t2 then
				left = left - 1
				if left == 0 then break end
			end
			for _, ed in ipairs(g.adj[u]) do
				local v, nd = ed[1], d + ed[2]
				if not dist[v] or nd < dist[v] then
					dist[v], prev[v] = nd, u
					push(v, nd)
				end
			end
		end
	end
	return dist, prev
end

-- caminho a pé pela estrada de a até b (no mundo, mesmo continente):
-- pontos {x1, y1, x2, y2, ...} e o custo; nil se não compensa ou não tem estrada
-- Cidade (mapa sem estradas, como Altaforja dentro da montanha): no mundo,
-- as estradas da zona em volta passam "por cima" dela. Com você e o destino
-- no mesmo mapa sem estradas, a seta vai direto (nada de "siga a estrada").
local function NoRoadMap(m)
	if type(m) ~= "number" then return nil end
	local rd = NS.RoadData
	if rd and rd[m] then return nil end
	local info = MapInfo(m)
	local CONT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
	if not info or info.mapType == CONT or (info.mapType or 3) < CONT then return nil end
	return m
end
local function SameNoRoadMap(c, ax, ay, bx, by)
	local ma = NoRoadMap((WorldToMap(c, ax, ay)))
	if ma and ma == NoRoadMap((WorldToMap(c, bx, by))) then return true end
	-- você está numa cidade e o destino escolhido é nela mesma
	local pm
	if C_Map and C_Map.GetBestMapForUnit then
		local ok, v = pcall(C_Map.GetBestMapForUnit, "player")
		pm = ok and Plain(v, "number") or nil
	end
	pm = NoRoadMap(pm)
	return pm ~= nil and T._destMap == pm
end
T._SameNoRoadMap = SameNoRoadMap

-- em que camada um ponto está: a cidade (se ela tem ruas traçadas) ou 0
local function CityLayer(m)
	local z = type(m) == "number" and NS.RoadData and NS.RoadData[m]
	return (z and z.city) and m or nil
end
local function LayerAt(c, x, y, hint)
	local m = CityLayer(hint)
	if m then return m end
	return CityLayer((WorldToMap(c, x, y))) or 0
end
T._LayerAt = LayerAt
-- o mapa em que você está (para a ponta que é você)
local function PlayerHint(c, x, y)
	local pc, px, py = PlayerWorld()
	if not (pc == c and px and Dist(px, py, x, y) < 30) then return nil end
	if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
	local ok, v = pcall(C_Map.GetBestMapForUnit, "player")
	return ok and Plain(v, "number") or nil
end
-- o mapa do destino escolhido (para a ponta que é o destino)
local function DestHint(c, x, y)
	if T._destC == c and T._destX and Dist(T._destX, T._destY, x, y) < 30 then return T._destMap end
end
local CITY_MIN, CITY_LONGER = 20, 6
-- zona cercada de montanhas (Monte Hyjal): só se entra e sai pela estrada,
-- então a estrada vale mesmo dando uma volta grande
local WALLED_LONGER = 12
local function Walled(m)
	local z = type(m) == "number" and NS.RoadData and NS.RoadData[m]
	return type(z) == "table" and z.walled == true
end
local function PlayerMap()
	if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
	local ok, v = pcall(C_Map.GetBestMapForUnit, "player")
	return ok and Plain(v, "number") or nil
end
T._Walled = Walled

local function RoadPath(c, ax, ay, bx, by, facing, anyLength)
	local straight = Dist(ax, ay, bx, by)
	local g = RoadGraph(c)
	local la = g and LayerAt(c, ax, ay, PlayerHint(c, ax, ay)) or 0
	local lb = g and LayerAt(c, bx, by, DestHint(c, bx, by)) or 0
	local inCity = la ~= 0 or lb ~= 0
	if straight < (inCity and CITY_MIN or ROAD_MIN) then return nil end
	if not inCity and SameNoRoadMap(c, ax, ay, bx, by) then return nil end
	if not g then return nil end
	local longer = inCity and CITY_LONGER or ROAD_LONGER
	if not inCity and (Walled(T._destMap) or Walled(PlayerMap())) then longer = WALLED_LONGER end
	local A = ProjectAll(g, ax, ay, ROAD_REACH, la)
	local B = ProjectAll(g, bx, by, ROAD_REACH, lb)
	-- um caminho usando o pedaço da estrada em que estão pa (você) e pb (destino)
	local function Route(pa, pb)
		local a1, a2, qax, qay = pa.a, pa.b, pa.qx, pa.qy
		local b1, b2, qbx, qby = pb.a, pb.b, pb.qx, pb.qy
		local pts = { ax, ay, qax, qay }
		local roadLen
		if (a1 == b1 and a2 == b2) or (a1 == b2 and a2 == b1) then
			roadLen = Dist(qax, qay, qbx, qby) -- no mesmo trecho
		else
			-- sai pela ponta a1 ou pela a2 do trecho onde você está: cada uma dá um
			-- caminho; se os dois são quase iguais, fica o que está à sua frente
			local function Via(s0)
				local dist, prev = Dijkstra(g, { { s0, Dist(qax, qay, g.x[s0], g.y[s0]) } }, b1, b2)
				local e1 = dist[b1] and dist[b1] + Dist(g.x[b1], g.y[b1], qbx, qby)
				local e2 = dist[b2] and dist[b2] + Dist(g.x[b2], g.y[b2], qbx, qby)
				if e1 and (not e2 or e1 <= e2) then return e1, b1, prev end
				if e2 then return e2, b2, prev end
			end
			local c1, l1, p1 = Via(a1)
			local c2, l2, p2 = Via(a2)
			local pick = 1
			if not c1 then pick = 2
			elseif c2 and c2 < c1 then pick = 2 end
			if c1 and c2 and math.abs(c1 - c2) <= 0.15 * math.min(c1, c2) and facing then
				-- parecidos: a ponta que fica mais à sua frente
				local fx, fy = math.cos(facing), math.sin(facing)
				local d1 = (g.x[a1] - ax) * fx + (g.y[a1] - ay) * fy
				local d2 = (g.x[a2] - ax) * fx + (g.y[a2] - ay) * fy
				pick = (d2 > d1) and 2 or 1
			end
			local last, prev
			if pick == 1 then roadLen, last, prev = c1, l1, p1 else roadLen, last, prev = c2, l2, p2 end
			if not last then return nil end -- estradas que não se ligam
			local chain = {}
			local n = last
			while n do
				table.insert(chain, 1, n)
				n = prev[n]
			end
			for _, k in ipairs(chain) do pts[#pts + 1], pts[#pts + 2] = g.x[k], g.y[k] end
		end
		pts[#pts + 1], pts[#pts + 2] = qbx, qby
		pts[#pts + 1], pts[#pts + 2] = bx, by
		if not anyLength and PathLen(pts) > straight * longer then return nil end
		return pts, (pa.d + pb.d) * STRAIGHT + roadLen * ROAD
	end
	local bestPts, bestCost
	for k, pa in pairs(A) do
		local pb = B[k]
		if pb then
			local pts, cost = Route(pa, pb)
			if pts and (not bestCost or cost < bestCost) then bestPts, bestCost = pts, cost end
		end
	end
	return bestPts, bestCost, inCity
end
T.RoadPath = RoadPath
function T.ResetRoads() roadGraph = {}; if T._ResetWalls then T._ResetWalls() end end

-- trechos a pé do plano: pela estrada quando der (o caminho gravado por
-- você continua valendo se for mais curto)
local function AddRoads(legs, pen)
	for _, leg in ipairs(legs) do
		if leg.mode == "walk" and leg.from and leg.to and leg.from.c == leg.to.c then
			local face = leg.from.kind == "start" and Facing() or nil
			-- montanha no meio (a reta não serve): vai pela estrada, mesmo dando a volta
			local wall = pen and pen[PairKey(leg.from, leg.to)] and true or nil
			local pts, cost = RoadPath(leg.from.c, leg.from.x, leg.from.y, leg.to.x, leg.to.y, face, wall)
			local mine = leg.how and leg.how.path and PathLen(leg.how.path)
			if pts and not (mine and mine < PathLen(pts)) then
				leg.how = { path = pts, from = 1, road = true }
			end
		end
	end
end
-- A linha reta atravessa montanhas (de Altaforja ao Porto de Menethil a reta
-- dá ~1.100 jardas; pela estrada, passando por Loch Modan, quase 4 mil). Cada
-- trecho a pé escolhido é conferido na estrada: se ela dá mais que o dobro da
-- reta, o trecho passa a custar o tempo pela estrada e o plano é refeito
-- (aí o voo ou outro caminho pode ganhar). O caminho gravado por você vale
-- como está (você andou por ele).
do -- (dentro de do: o arquivo já está no limite de 200 locais)
	-- Montanhas: a reta de Altaforja ao Porto de Menethil dá ~1.100 jardas; a pé,
	-- pela estrada (Loch Modan, Dun Algaz), mais de 8 mil. Todo trecho a pé é
	-- medido também pela estrada: se ela dá mais que ROAD_WALL x a reta, o
	-- trecho custa o tempo pela estrada (aí o voo ou outro caminho ganha).
	-- Uma busca nas estradas por ponto de saída (guardada: mestres de voo e
	-- portos não mudam de lugar), então replanejar fica barato.
	local ROAD_WALL = 1.5
	local REACH_MAX = 6000 -- mais longe que isso a pé não compete: nem confere
	local projCache, reachCache, cacheN = {}, {}, 0
	-- (o seu ponto de partida muda a cada replanejamento: guardar um por um enchia a
	-- memória sem parar com a seta de missão ligada; dele fica só o último)
	local layers = {} -- camada dos pontos fixos (mestres de voo, portos): não muda
	local startK, startP, startR
	function T._ResetWalls() projCache, reachCache, cacheN, layers = {}, {}, 0, {}; startK, startP, startR = nil, nil, nil end
	local function NodeKey(n)
		if n._key then return n._key end
		local at = tostring(n.c) .. ":" .. math.floor(n.x) .. "," .. math.floor(n.y)
		if n._layer == nil then
			local fixed = n.kind == "taxi" or n.kind == "dock"
			n._layer = fixed and layers[at] or nil
			if not n._layer then
				local hint = (n.kind == "start" and PlayerHint(n.c, n.x, n.y)) or (n.kind == "dest" and DestHint(n.c, n.x, n.y)) or nil
				n._layer = LayerAt(n.c, n.x, n.y, hint)
				if fixed then layers[at] = n._layer end
			end
		end
		n._key = at .. ":" .. tostring(n._layer)
		return n._key
	end
	-- o trecho de estrada mais perto em cada pedaço de estrada
	local function Proj(g, n)
		local k = NodeKey(n)
		if n.kind == "start" then
			if startK ~= k then startK, startP, startR = k, nil, nil end
			if startP then return startP end
			-- (a conta pode parar no meio e outro plano trocar o ponto de partida)
			local p = ProjectAll(g, n.x, n.y, ROAD_REACH, n._layer)
			if startK == k then startP = p end
			return p
		end
		local p = projCache[k]
		if p == nil then
			p = ProjectAll(g, n.x, n.y, ROAD_REACH, n._layer)
			projCache[k], cacheN = p, cacheN + 1
		end
		return p
	end
	-- distâncias pela estrada a partir do ponto (uma busca por pedaço)
	local function Reach(g, n)
		local k = NodeKey(n)
		local isStart = n.kind == "start"
		if isStart then
			if startK ~= k then startK, startP, startR = k, nil, nil end
			if startR then return startR end
		end
		local r = not isStart and reachCache[k] or nil
		if r == nil then
			r = {}
			for comp, pa in pairs(Proj(g, n)) do
				local dist = Dijkstra(g, { { pa.a, Dist(pa.qx, pa.qy, g.x[pa.a], g.y[pa.a]) },
					{ pa.b, Dist(pa.qx, pa.qy, g.x[pa.b], g.y[pa.b]) } })
				r[comp] = { pa = pa, dist = dist }
			end
			if isStart then if startK == k then startR = r end else reachCache[k], cacheN = r, cacheN + 1 end
		end
		return r
	end
	-- custo (jardas, como o WalkCost) de a até b pela estrada quando há montanha
	-- no meio; nil quando a reta serve ou não há estrada
	local function RoadWall(a, b)
		if a.c ~= b.c then return nil end
		local straight = Dist(a.x, a.y, b.x, b.y)
		if straight < ROAD_MIN or straight > REACH_MAX then return nil end
		local g = RoadGraph(a.c)
		if not g then return nil end
		-- (os pontos guardados são fixos: mestres de voo, portos, destinos; o seu ponto de
		-- partida, que mudava sempre, não entra. Limite alto: com 120 a memória era apagada
		-- no meio de cada cálculo e a seta recalculava tudo a cada 12 s, engasgando)
		if cacheN > 2000 then T._ResetWalls() end
		local ra = Reach(g, a)
		if next(ra) == nil then return nil end
		local best
		for comp, pb in pairs(Proj(g, b)) do
			local r = ra[comp]
			if r then
				local pa, len = r.pa, nil
				if (pa.a == pb.a and pa.b == pb.b) or (pa.a == pb.b and pa.b == pb.a) then
					len = Dist(pa.qx, pa.qy, pb.qx, pb.qy)
				else
					local e1 = r.dist[pb.a] and r.dist[pb.a] + Dist(g.x[pb.a], g.y[pb.a], pb.qx, pb.qy)
					local e2 = r.dist[pb.b] and r.dist[pb.b] + Dist(g.x[pb.b], g.y[pb.b], pb.qx, pb.qy)
					len = (e1 and e2) and math.min(e1, e2) or e1 or e2
				end
				if len then
					-- uma estrada com pouca volta: a reta serve (não há montanha)
					if pa.d + pb.d + len <= straight * ROAD_WALL then return nil end
					local cost = (pa.d + pb.d) * STRAIGHT + len * ROAD
					if not best or cost < best then best = cost end
				end
			end
		end
		return best
	end
	T._RoadWall = RoadWall
	local planRaw = Plan
	Plan = function(from, to)
		local speed = RunSpeed()
		local memo = {}
		local pen = {}
		pen.wall = function(a, b)
			local k = NodeKey(a) .. ">" .. NodeKey(b)
			if memo[k] == nil then memo[k] = RoadWall(a, b) or false end
			return memo[k] or nil
		end
		local legs, total = planRaw(from, to, pen)
		if legs then
			-- trecho a pé com montanha no meio: a seta vai pela estrada (não pela reta)
			for _, leg in ipairs(legs) do
				local a, b = leg.from, leg.to
				if leg.mode == "walk" and a and b and not leg.how and a.c == b.c then
					local r = pen.wall(a, b)
					if r then pen[PairKey(a, b)] = r / speed end
				end
			end
			AddRoads(legs, pen)
		end
		return legs, total
	end
end

-- seta de missão pela estrada: o próximo ponto a seguir (~50 jardas à frente)
local rn = {}
function T.RoadNext(c, px, py, gx, gy)
	local now = GetTime and GetTime() or 0
	local same = rn.c == c and rn.gx and Dist(rn.gx, rn.gy, gx, gy) < 10
	local pts = same and rn.pts
	-- longe do caminho calculado (saiu dele): calcula de novo, no máximo a cada 3 s
	if same and pts then
		local _, _, near = OnPath(pts, 1, px, py)
		if near > 120 and now - (rn.at or 0) > 3 then same = false end
	end
	if not same then
		rn = { c = c, gx = gx, gy = gy, at = now, i = 1 }
		local cost
		rn.pts, cost, rn.city = RoadPath(c, px, py, gx, gy, Facing())
		pts = rn.pts
	end
	if not pts then return gx, gy end
	if Dist(px, py, gx, gy) < (rn.city and CITY_MIN or ROAD_MIN) then return gx, gy end
	-- onde você está no caminho e o ponto um pouco à frente (nunca para trás);
	-- na cidade bem mais perto, para a seta não apontar por dentro das paredes
	local bi, bt = OnPath(pts, rn.i or 1, px, py)
	rn.i = bi
	return AheadPoint(pts, bi, bt, rn.city and 15 or 45)
end

------------------------------------------------------------------------
-- Guia
------------------------------------------------------------------------
local route -- viagem em andamento
local homeTip -- já avisou que a pedra ainda não foi aprendida
local ride -- barco/zepelim andando com você (início e lugar)
local flight -- voo em andamento: { t = decolou, from, to (ids dos pontos) }
local pendingTaxi -- ponto escolhido no mapa de voo (antes de decolar)
local spfGoal, spfTitle -- ponto que o Shortest Path está guiando (estrada)
local spfMiss -- (quando o guia dele sumiu: espera um pouco antes de apagar a seta)
local arrow  -- seta na tela (criada na primeira viagem)
local frame = CreateFrame("Frame")
local lineFrame
local dashes, used = {}, 0

local function Dur(secs)
	secs = math.max(1, math.floor(secs + 0.5))
	if secs < 60 then return string.format(L("SECS"), secs) end
	return string.format(L("MINS"), math.floor(secs / 60 + 0.5))
end

-- "Theramore, Pântano Vadeoso" -> "Theramore (Pântano Vadeoso)": deixa claro
-- que o segundo nome é a zona, não outro lugar
local function PortName(s)
	if type(s) ~= "string" then return nil end
	local a, b = s:match("^([^,]+),%s*(.+)$")
	if a then return a .. " (" .. b .. ")" end
	return s
end

local function NodeText(n)
	if n.kind == "dest" then return n.label or "?" end
	if n.kind == "tele" then return n.place or PlaceName(n.c, n.x, n.y) end
	if n.kind == "taxi" then return string.format(L("NODE_FM"), n.name or "?") end
	if n.kind == "dock" then
		local where = PortName(n.pair.place) or PlaceName(n.pair.c, n.pair.x, n.pair.y)
		if n.portal then return string.format(L("NODE_PORTAL"), where) end
		-- diz também onde fica o embarque: "para Theramore (Pântano Vadeoso), em Porto de Menethil"
		local here = n.place and n.place:match("^([^,]+)") or PlaceName(n.c, n.x, n.y)
		return string.format(L("NODE_DOCK"), where, here)
	end
	return "?"
end

local function StepText(leg)
	if leg.mode == "tele" then
		return string.format(L("STEP_TELE"), leg.to.use or "?", leg.to.place or PlaceName(leg.to.c, leg.to.x, leg.to.y))
	end
	if leg.mode == "fly" then return string.format(L("STEP_FLY"), leg.to.name or "?") end
	if leg.mode == "boat" then return string.format(L("STEP_BOAT"), PortName(leg.to.place) or PlaceName(leg.to.c, leg.to.x, leg.to.y)) end
	if leg.mode == "portal" then
		return string.format(L("STEP_PORTAL"), PortName(leg.to.place) or PlaceName(leg.to.c, leg.to.x, leg.to.y))
	end
	local key = leg.how and (leg.how.road and "STEP_WALK_ROAD" or "STEP_WALK_PATH") or "STEP_WALK"
	return string.format(L(key), NodeText(leg.to))
end

local function HideDashes()
	for i = 1, #dashes do dashes[i]:Hide() end
	used = 0
end

local function Stop()
	route = nil
	T.Cancel("route")
	HideDashes()
	if arrow then arrow:Hide() end
end

-- próximo ponto para a seta (sem marcador do jogo: só a seta da Engenhoca
-- e a linha tracejada no mapa)
local function Target(c, x, y)
	local g = route.goal
	if g and g.c == c and Dist(g.x, g.y, x, y) < 5 then return end
	route.goal = { c = c, x = x, y = y }
end

-- proximo ponto do caminho gravado, uns 50 jardas a frente
local OFF_PATH = 150 -- longe assim do caminho: você foi por outro lado, refaz
local function PathTarget(leg, px, py)
	local pts = leg.how.path
	local bi, bt, off = OnPath(pts, leg.pi or leg.how.from or 1, px, py)
	leg.pi = bi
	local x, y = AheadPoint(pts, bi, bt, 45)
	return x, y, off
end

local function Guide(px, py)
	local leg = route.legs[route.i]
	if not leg then return end
	if leg.mode == "walk" and leg.how and px then
		local x, y, off = PathTarget(leg, px, py)
		Target(leg.to.c, x, y)
		if off and off > OFF_PATH then route.offPath = true end
	elseif leg.mode == "boat" or leg.mode == "portal" or leg.mode == "tele" then
		Target(leg.from.c, leg.from.x, leg.from.y) -- fica no porto ate embarcar (ou onde está, para usar a pedra)
	else
		Target(leg.to.c, leg.to.x, leg.to.y)
	end
end

local function StartLeg(px, py, silent)
	local leg = route.legs[route.i]
	route.crumbs, route.flying = {}, nil
	if px then route.crumbs = { px, py } end
	if not silent then NS.Print(string.format(L("PLAN_NOW"), route.i, #route.legs, StepText(leg))) end
	Guide(px, py)
end

local function PrintPlan(total)
	NS.Print(string.format(L("PLAN_HEAD"), route.dest.label or "?", Dur(total)))
	for i, leg in ipairs(route.legs) do
		NS.Print(string.format("  %d. %s (%s)", i, StepText(leg), Dur(leg.secs)))
	end
end

-- planeja de novo de onde voce esta (pousou, desceu do barco, usou a pedra)
local function Replan(force, silent)
	local now = GetTime and GetTime() or 0
	if not force and route.nextReplan and now < route.nextReplan then return end
	route.nextReplan = now + 5
	local pc, px, py = PlayerWorld()
	if not pc then return end
	local r = route
	-- (já calculando para este destino: deixa terminar, senão recomeça a cada passo)
	if r.calc and T.Busy("route") then return end
	r.calc = true
	T.Later("route", function(ok, legs, total)
		r.calc = nil
		-- (parou ou escolheu outro destino enquanto calculava)
		if route ~= r or not ok or not legs or #legs == 0 then return end
		route.legs, route.i = legs, 1
		if force then PrintPlan(total) end
		StartLeg(px, py, silent)
	end, Plan, { c = pc, x = px, y = py }, route.dest)
end

local function Arrived()
	NS.Print(L("ROUTE_DONE"))
	Stop()
end

local function NextLeg(px, py)
	route.i = route.i + 1
	if route.i > #route.legs then return Arrived() end
	StartLeg(px, py)
end

local function OnTaxi()
	if not UnitOnTaxi then return false end
	local ok, v = pcall(UnitOnTaxi, "player")
	return ok and v == true
end

local function Step(pc, px, py)
	local leg = route.legs[route.i]
	if not leg then return Stop() end
	if leg.mode == "walk" then
		if not pc then return end
		if pc ~= leg.to.c then return Replan() end
		local cr = route.crumbs
		local n = #cr
		if n >= 2 then
			local moved = Dist(cr[n - 1], cr[n], px, py)
			if moved > 200 then
				-- pulou (pedra de regresso, portal): o trajeto nao vale
				return Replan(true)
			elseif moved >= CRUMB then
				cr[n + 1], cr[n + 2] = px, py
			end
		else
			route.crumbs = { px, py }
		end
		local reach = leg.to.kind == "dest" and ARRIVE or ARRIVE_NODE
		if Dist(px, py, leg.to.x, leg.to.y) <= reach then
			local crumbs = route.crumbs
			crumbs[#crumbs + 1], crumbs[#crumbs + 2] = leg.to.x, leg.to.y
			SavePath(leg.to.c, crumbs, leg.to.kind == "dest" and route.dest.label or nil)
			return NextLeg(px, py)
		end
		Guide(px, py)
		if route and route.offPath then
			route.offPath = nil
			return Replan(false, true) -- foi por outro lado: caminho novo de onde está (calado)
		end
	elseif leg.mode == "fly" then
		if OnTaxi() then
			route.flying = true
		elseif route.flying then
			return Replan(true) -- pousou: segue de onde esta
		elseif pc and pc == leg.to.c and Dist(px, py, leg.to.x, leg.to.y) <= ARRIVE_NODE then
			return NextLeg(px, py)
		end
	elseif leg.mode == "boat" or leg.mode == "portal" then
		if pc and pc == leg.to.c and Dist(px, py, leg.to.x, leg.to.y) <= 250 then
			return Replan(true) -- desceu: segue de onde esta
		end
	elseif leg.mode == "tele" then
		-- usou (apareceu longe de onde estava) ou preferiu andar: refaz de onde está
		if pc and (pc ~= leg.from.c or Dist(px, py, leg.from.x, leg.from.y) > 200) then
			return Replan(true)
		end
	end
end

------------------------------------------------------------------------
-- Guia da missão escolhida: o mesmo plano do Shift+clique (portal, voo,
-- barco) quando só andar não é o melhor. A seta da missão aponta para o
-- próximo passo e mostra o texto dele. Devolve nil quando é só andar (aí
-- a seta segue a estrada como antes).
------------------------------------------------------------------------
-- tempo em texto: "40 s", "3 min 20 s", "12 min"
local function Clock(secs)
	secs = math.max(0, math.floor(secs + 0.5))
	if secs < 60 then return string.format(L("SECS"), secs) end
	local m = math.floor(secs / 60)
	if m >= 10 then return string.format(L("MINS"), math.floor(secs / 60 + 0.5)) end
	return string.format(L("MINS"), m) .. " " .. string.format(L("SECS"), secs % 60)
end
T.Clock = Clock

-- quanto falta para pousar; nil se não dá para saber
local function FlightLeft(px, py)
	if not flight then return nil end
	local now = GetTime and GetTime() or 0
	local known = flight.from and flight.to and FlightTimes()[tostring(flight.from) .. "-" .. tostring(flight.to)]
	if type(known) == "number" then return math.max(0, known - (now - flight.t)) end
	local n = flight.to and MyTaxi()[flight.to]
	if n and px then return Dist(px, py, n.x, n.y) * FLY_BENT / FLY_SPEED end
end

-- quanto falta para descer do barco
local function BoatLeft(leg)
	if not (ride and leg) then return nil end
	local now = GetTime and GetTime() or 0
	return math.max(0, ((leg.from and leg.from.secs) or 60) - (now - ride.t))
end

-- quanto falta (segundos) do passo i até o fim, de onde você está
local function TimeLeft(legs, i, pc, px, py)
	local speed = RunSpeed()
	local total = 0
	for j = i, #legs do
		local leg = legs[j]
		local s = leg.secs or 0
		if j == i and pc then
			if leg.mode == "walk" and pc == leg.to.c then
				local rem
				local pts = leg.how and leg.how.path
				if pts and leg.pi then
					local k = leg.pi + 2
					if k + 1 <= #pts then rem = Dist(px, py, pts[k], pts[k + 1]) + PathLen(pts, k) end
				end
				s = (rem or Dist(px, py, leg.to.x, leg.to.y) * STRAIGHT) / speed
			elseif leg.mode == "fly" and flight then
				s = FlightLeft(px, py) or s
			elseif leg.mode == "boat" and ride then
				s = BoatLeft(leg) or s
			end
		end
		total = total + s
	end
	return total
end
T._TimeLeft = TimeLeft

-- seta da missão só andando: tempo pelo caminho da estrada (ou reto)
function T.WalkLeft(c, px, py, gx, gy)
	local d
	if rn.pts and rn.c == c and rn.gx and Dist(rn.gx, rn.gy, gx, gy) < 10 and rn.i then
		local pts, k = rn.pts, rn.i + 2
		if k + 1 <= #pts then d = Dist(px, py, pts[k], pts[k + 1]) + PathLen(pts, k) end
	end
	d = d or Dist(px, py, gx, gy) * 1.2
	return d / RunSpeed()
end

local qg = {}
local QG_EVERY = 12 -- refaz o plano a cada 12 s (ou logo, se pulou/pousou/trocou o alvo)

function T.QuestGuide(pc, px, py, gc, gx, gy, label)
	if not (pc and gc) then return nil end
	qg.seen = GetTime and GetTime() or 0
	if OnTaxi() then
		qg.flew = true
		-- não sabe para onde vai (ex.: /reload no meio do voo): o ponto de voo
		-- conhecido mais perto da missão
		if flight and not flight.to then
			local best, bd
			for id, n in pairs(MyTaxi()) do
				if type(n) == "table" and n.c == gc then
					local d = Dist(gx, gy, n.x, n.y)
					if not bd or d < bd then best, bd = id, d end
				end
			end
			flight.to, flight.guess = best, true
		end
		local left = FlightLeft(px, py)
		return { flying = true, text = (left and string.format(L("ARROW_LAND"), Clock(left)) or L("ARROW_FLYING")) }
	end
	local now = GetTime and GetTime() or 0
	local cur = qg.legs and qg.legs[qg.i]
	if ride and cur and cur.mode == "boat" then
		local left = BoatLeft(cur)
		return { flying = true, text = (left and string.format(L("ARROW_ASHORE"), Clock(left)) or L("ARROW_BOAT")) }
	end
	local same = qg.gc == gc and qg.pc == pc and Dist(qg.gx, qg.gy, gx, gy) < 150
		and Dist(qg.lx, qg.ly, px, py) < 200 and not qg.flew
	local fresh = same and now - qg.at < QG_EVERY
	-- (passou o tempo, mas você quase não saiu do lugar desde o último cálculo: a rota é a
	-- mesma. Antes recalculava a cada 12 s mesmo parado, e cada cálculo custa um engasgo)
	if same and not fresh and qg.at > 0 and qg.px0 and Dist(qg.px0, qg.py0, px, py) < 40 then
		qg.at = now
		fresh = true
	end
	if not fresh then
		-- calcula aos poucos; enquanto isso segue o plano de antes (se ainda é para o mesmo lugar)
		local j = qg.job
		if not (j and T.Busy("quest") and j.gc == gc and j.pc == pc and Dist(j.gx, j.gy, gx, gy) < 150
			and Dist(j.px, j.py, px, py) < 200) then
			j = { gc = gc, gx = gx, gy = gy, pc = pc, px = px, py = py }
			qg.job = j
			T.Later("quest", function(ok, legs)
				if qg.job ~= j then return end
				local t = GetTime and GetTime() or 0
				qg = { gc = gc, gx = gx, gy = gy, pc = pc, at = t, seen = qg.seen, legs = ok and legs or nil, i = 1,
					px0 = px, py0 = py, lx = qg.lx, ly = qg.ly }
			end, Plan, { c = pc, x = px, y = py }, { c = gc, x = gx, y = gy, label = label })
		end
		if not (qg.legs and same) then
			qg.lx, qg.ly = px, py
			return { flying = true, text = L("ARROW_CALC") }
		end
	end
	qg.lx, qg.ly = px, py
	local legs = qg.legs
	if not legs or #legs == 0 then return nil end
	local leg = legs[qg.i]
	-- chegou ao mestre de voo / porto / portal: mostra o passo seguinte
	if leg and leg.mode == "walk" and leg.to.kind ~= "dest" and legs[qg.i + 1] and pc == leg.to.c
		and Dist(px, py, leg.to.x, leg.to.y) <= ARRIVE_NODE then
		qg.i = qg.i + 1
		leg = legs[qg.i]
	end
	if not leg or (#legs == 1 and leg.mode == "walk") then return nil end
	if leg.mode == "walk" then
		if pc ~= leg.to.c then return nil end
		local tx, ty = leg.to.x, leg.to.y
		if leg.how and leg.how.path then
			local x, y, off = PathTarget(leg, px, py)
			if off and off > OFF_PATH then
				if now - (qg.at or 0) >= 4 then qg.at = 0 end
			else
				tx, ty = x, y
			end
		end
		return { x = tx, y = ty, dist = Dist(px, py, leg.to.x, leg.to.y), text = StepText(leg),
			eta = TimeLeft(legs, qg.i, pc, px, py) }
	end
	-- voo, barco ou portal: vá até onde ele sai
	local from = leg.from
	if pc ~= from.c then return nil end
	return { x = from.x, y = from.y, dist = Dist(px, py, from.x, from.y), text = StepText(leg),
		eta = TimeLeft(legs, qg.i, pc, px, py) }
end

------------------------------------------------------------------------
-- Mapa de voo: marca o ponto para onde o plano manda voar (seta verde
-- balançando em cima dele + "Voe para cá")
------------------------------------------------------------------------
local function WantedTaxi()
	local function From(legs, i)
		if not (legs and i) then return nil end
		local leg = legs[i]
		if leg and leg.mode == "walk" and legs[i + 1] and legs[i + 1].mode == "fly" then leg = legs[i + 1] end
		if leg and leg.mode == "fly" then return leg.to end
	end
	if route then return From(route.legs, route.i) end
	local now = GetTime and GetTime() or 0
	-- só se a seta da missão está guiando agora
	if qg.seen and now - qg.seen < 5 then return From(qg.legs, qg.i) end
end

local function Shown(f)
	if not (f and f.IsVisible) then return false end
	local ok, v = pcall(f.IsVisible, f)
	return ok and v == true
end

local function TaxiButtonFor(node)
	-- mapa de voo clássico (TaxiFrame): botão TaxiButton<n> do ponto
	if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID then
		local okM, map = pcall(GetTaxiMapID)
		local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, okM and map or 0)
		if ok and type(nodes) == "table" then
			for _, n in ipairs(nodes) do
				if type(n) == "table" and Plain(n.nodeID, "number") == node.id then
					local slot = Plain(n.slotIndex, "number")
					local b = slot and rawget(_G, "TaxiButton" .. slot)
					if Shown(b) then return b end
				end
			end
		end
	end
	-- pelo nome
	if NumTaxiNodes and TaxiNodeName then
		local okN, num = pcall(NumTaxiNodes)
		for i = 1, (okN and Plain(num, "number") or 0) do
			local okT, nm = pcall(TaxiNodeName, i)
			if okT and Plain(nm, "string") == node.name then
				local b = rawget(_G, "TaxiButton" .. i)
				if Shown(b) then return b end
			end
		end
	end
	-- mapa de voo novo (FlightMapFrame): pinos
	local fm = rawget(_G, "FlightMapFrame")
	if Shown(fm) and fm.EnumerateAllPins then
		local ok, found = pcall(function()
			for pin in fm:EnumerateAllPins() do
				local d = pin.taxiNodeData
				if type(d) == "table" and (d.nodeID == node.id or d.name == node.name) then return pin end
			end
		end)
		if ok and found then return found end
	end
end

local taxiMark
local function MarkTaxi()
	local node = WantedTaxi()
	local b = node and TaxiButtonFor(node)
	if not b then
		if taxiMark then taxiMark:Hide() end
		return false
	end
	if not taxiMark then
		local m = CreateFrame("Frame", "EngenhocaTaxiMark", UIParent)
		m:SetSize(40, 40)
		m:SetFrameStrata("DIALOG")
		m.glow = m:CreateTexture(nil, "OVERLAY")
		m.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		m.glow:SetBlendMode("ADD")
		m.glow:SetVertexColor(0.55, 1, 0.45)
		m.glow:SetSize(62, 62)
		m.glow:SetPoint("CENTER")
		m.arrow = m:CreateTexture(nil, "OVERLAY")
		m.arrow:SetTexture("Interface\\AddOns\\Engenhoca\\Media\\NavArrow")
		m.arrow:SetSize(30, 30)
		m.arrow:SetVertexColor(0.55, 1, 0.45)
		pcall(m.arrow.SetRotation, m.arrow, math.pi) -- apontando para baixo
		m.text = m:CreateFontString(nil, "OVERLAY")
		m.text:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
		m.text:SetTextColor(0.55, 1, 0.45)
		m.text:SetPoint("BOTTOM", m.arrow, "TOP", 0, 0)
		m.text:SetText(L("TAXI_HERE"))
		local t = 0
		m:SetScript("OnUpdate", function(self, e)
			if not Shown(self.button) then self:Hide() return end
			t = t + e
			self.arrow:ClearAllPoints()
			self.arrow:SetPoint("BOTTOM", self, "TOP", 0, 2 + 5 * math.abs(math.sin(t * 4)))
			self.glow:SetAlpha(0.6 + 0.4 * math.abs(math.sin(t * 3)))
		end)
		taxiMark = m
	end
	taxiMark.button = b
	taxiMark:ClearAllPoints()
	taxiMark:SetPoint("CENTER", b, "CENTER")
	taxiMark:Show()
	return true
end
T._MarkTaxi = MarkTaxi

local function NearestTaxi(pc, px, py, maxd)
	local best, bd
	for id, n in pairs(MyTaxi()) do
		if type(n) == "table" and n.c == pc then
			local d = Dist(px, py, n.x, n.y)
			if d <= maxd and (not bd or d < bd) then best, bd = id, d end
		end
	end
	return best
end

local function WatchFlight(pc, px, py, now)
	local on = OnTaxi()
	if on and not flight then
		flight = { t = now }
		local p = pendingTaxi
		if p and now - p.at < 60 then flight.from, flight.to = p.from, p.to end
		if not flight.from and pc then flight.from = NearestTaxi(pc, px, py, 120) end
		if not flight.to then
			local w = WantedTaxi()
			flight.to = w and w.id
		end
		pendingTaxi = nil
	elseif not on and flight then
		local secs = now - flight.t
		-- pousou: confere onde (o escolhido pode ter mudado) e grava o tempo
		local to = pc and NearestTaxi(pc, px, py, 150) or flight.to
		if flight.from and to and to ~= flight.from and secs > 10 and secs < 1800 then
			FlightTimes()[tostring(flight.from) .. "-" .. tostring(to)] = math.floor(secs + 0.5)
		end
		flight = nil
	end
end
T._WatchFlight = WatchFlight

-- ponto escolhido no mapa de voo: de onde e para onde (para o tempo do voo)
if hooksecurefunc and rawget(_G, "TakeTaxiNode") then
	hooksecurefunc("TakeTaxiNode", function(slot)
		local from, to
		pcall(function()
			local nodes = C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())
			local FS = Enum and Enum.FlightPathState or {}
			local current = FS.Current or 0
			for _, n in ipairs(nodes) do
				if n.slotIndex == slot then to = n.nodeID end
				if n.state == current then from = n.nodeID end
			end
		end)
		pendingTaxi = { at = GetTime and GetTime() or 0, from = Plain(from, "number"), to = Plain(to, "number") }
	end)
end

------------------------------------------------------------------------
-- Linha tracejada no mapa-mundi: o caminho que falta (a pe em dourado,
-- voo em azul)
------------------------------------------------------------------------
local function Canvas()
	local wm = rawget(_G, "WorldMapFrame")
	if not wm then return nil end
	local c
	if wm.GetCanvas then
		local ok, v = pcall(wm.GetCanvas, wm)
		c = ok and v or nil
	end
	c = c or (wm.ScrollContainer and wm.ScrollContainer.Child)
	return wm, c
end

local function NextDash()
	used = used + 1
	local d = dashes[used]
	if not d then
		if lineFrame.CreateLine then
			d = lineFrame:CreateLine(nil, "OVERLAY")
		else
			d = lineFrame:CreateTexture(nil, "OVERLAY")
		end
		dashes[used] = d
	end
	return d
end

local GOLD = { 1, 0.82, 0.2, 0.95 }
local BLUE = { 0.35, 0.75, 1, 0.9 }

local function DrawSeg(mapID, c, w, h, ax, ay, bx, by, color, size)
	local x1, y1 = MapPosIn(mapID, c, ax, ay)
	local x2, y2 = MapPosIn(mapID, c, bx, by)
	if not (x1 and x2) then return end
	local sx, sy, ex, ey = x1 * w, y1 * h, x2 * w, y2 * h
	local dx, dy = ex - sx, ey - sy
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.5 then return end
	local period = size / 70
	local thick = math.max(2, size / 320)
	local n = math.min(300, math.floor(len / period) + 1)
	for i = 0, n - 1 do
		if used >= 1200 then return end
		local t1 = math.min(1, i * period / len)
		local t2 = math.min(1, (i * period + period * 0.6) / len)
		local px1, py1 = sx + dx * t1, sy + dy * t1
		local px2, py2 = sx + dx * t2, sy + dy * t2
		if t2 > t1 and px1 >= 0 and px1 <= w and py1 >= 0 and py1 <= h and px2 >= 0 and px2 <= w and py2 >= 0 and py2 <= h then
			local d = NextDash()
			d:SetColorTexture(color[1], color[2], color[3], color[4])
			if d.SetStartPoint then
				d:SetThickness(thick)
				d:SetStartPoint("TOPLEFT", lineFrame, px1, -py1)
				d:SetEndPoint("TOPLEFT", lineFrame, px2, -py2)
			else
				d:SetSize(thick * 1.6, thick * 1.6)
				d:ClearAllPoints()
				d:SetPoint("CENTER", lineFrame, "TOPLEFT", (px1 + px2) / 2, -(py1 + py2) / 2)
			end
			d:Show()
		end
	end
end

local function DrawLine(pc, px, py)
	HideDashes()
	if not route then return end
	local wm, canvas = Canvas()
	if not (wm and canvas and wm:IsShown()) then return end
	if not lineFrame then
		lineFrame = CreateFrame("Frame", nil, canvas)
		lineFrame:SetAllPoints(canvas)
		lineFrame:SetFrameLevel(canvas:GetFrameLevel() + 300)
	end
	local mapID = wm.GetMapID and wm:GetMapID()
	local w, h = canvas:GetWidth(), canvas:GetHeight()
	if not (mapID and w and h and w > 0 and h > 0) then return end
	local size = math.max(w, h)
	for i = route.i, #route.legs do
		local leg = route.legs[i]
		if leg.mode ~= "boat" and leg.mode ~= "portal" then
			local c = leg.to.c
			local pts
			if i == route.i and pc == c then pts = { px, py } else pts = { leg.from.x, leg.from.y } end
			if leg.mode == "walk" and leg.how then
				local p = leg.how.path
				for k = (i == route.i and leg.pi or leg.how.from), #p, 2 do
					pts[#pts + 1], pts[#pts + 2] = p[k], p[k + 1]
				end
			end
			pts[#pts + 1], pts[#pts + 2] = leg.to.x, leg.to.y
			local color = leg.mode == "fly" and BLUE or GOLD
			for k = 1, #pts - 3, 2 do
				DrawSeg(mapID, c, w, h, pts[k], pts[k + 1], pts[k + 2], pts[k + 3], color, size)
			end
		end
	end
end

------------------------------------------------------------------------
-- Seta na tela: aponta para o proximo ponto do caminho, com a distancia e
-- o passo atual. Arrastar move; botao direito para a viagem.
------------------------------------------------------------------------
local ARROW_TEX = "Interface\\AddOns\\Engenhoca\\Media\\NavArrow"
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
-- Seta 3D: folha 8x8 com 64 desenhos da seta deitada no chao (com luz e
-- sombra), cada um girado 5,6 graus a mais (anti-horario). Em cinza: a cor
-- vem daqui (verde = de frente, amarelo = de lado, vermelho = de costas).
local ARROW3D_TEX = "Interface\\AddOns\\Engenhoca\\Media\\NavArrow3D"
local ARROW3D_N, ARROW3D_COLS = 64, 8

Facing = function()
	if not GetPlayerFacing then return nil end
	local ok, f = pcall(GetPlayerFacing)
	return ok and Plain(f, "number") or nil
end

local function YardsText(d)
	d = math.floor(d + 0.5)
	local s = tostring(d)
	if d >= 1000 then
		s = string.format("%d.%03d", math.floor(d / 1000), d % 1000)
		if not (GetLocale and GetLocale() == "ptBR") then s = s:gsub("%.", ",") end
	end
	return string.format(L("ARROW_DIST"), s)
end

-- minimizada (clique na seta): pequena, no canto que você escolher (Missões guarda)
local function Mini()
	local Q = NS.Missoes
	return Q and Q.ArrowMini and Q.ArrowMini() or false
end
local function ArrowHalf() return Mini() and 13 or 28 end -- (metade da altura do desenho da seta)

-- Seta plana (padrao) ou 3D (opcao "Seta 3D" nas Melhorias)
function T:ArrowStyle()
	if not arrow then return end
	local d = DB()
	local want = d and d.arrow3d
	local tex = arrow.tex
	arrow.is3d, arrow.frameK = false, nil
	tex:SetRotation(0)
	tex:SetTexCoord(0, 1, 0, 1)
	if want then
		-- arquivo novo so existe depois de fechar e abrir o jogo: sem ele, a plana
		local ok3d, res = pcall(tex.SetTexture, tex, ARROW3D_TEX)
		arrow.is3d = ok3d and res ~= false
	end
	local mini = Mini()
	if arrow.is3d then
		tex:SetSize(mini and 36 or 78, mini and 36 or 78)
	else
		tex:SetSize(mini and 26 or 56, mini and 26 or 56)
		tex:SetTexture(ARROW_TEX)
	end
end

-- mesmo lugar da seta de missão (Missões; "Mover peças na tela" muda as duas)
function T.PlaceArrow()
	if not arrow then return end
	local mini = Mini()
	local x, y
	if mini then
		x, y = NS.Missoes.MiniPoint()
	else
		local q = NS.db and NS.db.quests
		local p = q and q.arrowPos
		if not (type(p) == "table" and type(p.x) == "number" and type(p.y) == "number") then p = { x = 0, y = 170 } end
		x, y = NS.ScreenPos(p)
	end
	arrow:SetSize(mini and 130 or 220, mini and 44 or 104)
	if arrow.dist then
		T:ArrowStyle()
		arrow.dist:SetFont("Fonts\\FRIZQT__.TTF", mini and 10 or 14, "OUTLINE")
		arrow.step:SetShown(not mini)
	end
	arrow:ClearAllPoints()
	-- o desenho da seta fica com o centro no ponto; textos embaixo
	arrow:SetPoint("TOP", UIParent, "CENTER", x, y + ArrowHalf())
end

-- "de frente"? entra com menos de 0,22 e só sai com mais de 0,32 (cerca de 13 a 18 graus)
local function Ahead(self, a)
	if self.ahead then self.ahead = a < 0.32 else self.ahead = a < 0.22 end
	return self.ahead
end

-- posição ou guia sumiu por um instante (borda de zona, dentro de prédio, o Shortest
-- Path recalculando): a seta fica como estava por até 1,5 s em vez de apagar e voltar
local GRACE = 1.5

local function CreateArrow()
	if arrow then return arrow end
	arrow = CreateFrame("Button", "EngenhocaTravelArrow", UIParent)
	arrow:SetSize(220, 104)
	-- (camada da tela, não das janelas: bolsa, banco e mapa ficam por cima, inteiros)
	arrow:SetFrameStrata("LOW")
	arrow:SetClampedToScreen(true)
	arrow:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- solta: arrastar move (o mesmo lugar da seta de missão)
	arrow:SetMovable(true)
	arrow:RegisterForDrag("LeftButton")
	arrow:SetScript("OnMouseDown", function(self) self.moved = false end)
	arrow:SetScript("OnDragStart", function(self)
		self.moved = true
		self:StartMoving()
	end)
	arrow:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		-- o ponto guardado é o centro do desenho da seta (no alto do quadro)
		local top = self:GetTop()
		local _, cy = self:GetCenter()
		if NS.Missoes and NS.Missoes.SaveArrowFrom and top and cy then
			NS.Missoes.SaveArrowFrom(self, (top - ArrowHalf()) - cy)
		end
	end)
	arrow.tex = arrow:CreateTexture(nil, "ARTWORK")
	arrow.tex:SetPoint("TOP", 0, 0)
	T:ArrowStyle()
	arrow.dist = arrow:CreateFontString(nil, "OVERLAY")
	arrow.dist:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
	arrow.dist:SetPoint("TOP", arrow.tex, "BOTTOM", 0, -2)
	arrow.dist:SetTextColor(1, 0.86, 0.45)
	arrow.step = arrow:CreateFontString(nil, "OVERLAY")
	arrow.step:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE")
	arrow.step:SetPoint("TOP", arrow.dist, "BOTTOM", 0, -3)
	arrow.step:SetWidth(320)
	arrow.step:SetTextColor(0.92, 0.9, 0.85)
	T.PlaceArrow()
	arrow:SetScript("OnClick", function(self, button)
		-- clique: minimiza / volta ao tamanho normal (arrastar não conta)
		if button == "LeftButton" then
			if self.moved then return end
			GameTooltip:Hide()
			local Q = NS.Missoes
			if Q and Q.SetArrowMini then Q.SetArrowMini(not Mini()) end
			return
		end
		if spfGoal and not route then
			local api = SPF()
			if api and api.Cancel then pcall(api.Cancel, "Engenhoca") end
			spfGoal, spfTitle = nil, nil
		end
		Stop()
		NS.Print(L("ROUTE_STOPPED"))
	end)
	arrow:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(route and route.dest.label or spfTitle or "?", 1, 0.82, 0.2)
		GameTooltip:AddLine(Mini() and NS.L.ARROW_MINI_UNDO or NS.L.ARROW_MINI_DO, 0.8, 0.8, 0.8, true)
		GameTooltip:AddLine(L("ARROW_TT"), 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- gira a cada quadro (o virar da camera e rapido); a posicao vem do relogio
	arrow:SetScript("OnUpdate", function(self)
		local g = (route and route.goal) or spfGoal
		local me = self.me
		if not (g and me and me.c == g.c) then return end
		local f = Facing()
		if not f then
			self.tex:Hide()
			return
		end
		-- mundo do jogo: x = norte, y = oeste; virar 0 = norte, cresce para o oeste
		local rel = atan2(g.y - me.y, g.x - me.x) - f
		local a = math.abs(((rel + math.pi) % (2 * math.pi)) - math.pi)
		if self.is3d then
			-- escolhe o desenho do angulo mais perto
			local k = math.floor((rel % (2 * math.pi)) / (2 * math.pi) * ARROW3D_N + 0.5) % ARROW3D_N
			if k ~= self.frameK then
				self.frameK = k
				local col, row = k % ARROW3D_COLS, math.floor(k / ARROW3D_COLS)
				self.tex:SetTexCoord(col / ARROW3D_COLS, (col + 1) / ARROW3D_COLS, row / ARROW3D_COLS, (row + 1) / ARROW3D_COLS)
			end
			-- verde de frente, amarelo de lado, vermelho de costas (com folga: andando
			-- quase reto para lá, a cor não fica trocando de verde para amarelo)
			if Ahead(self, a) then
				self.tex:SetVertexColor(0.45, 1, 0.35)
			else
				local t = math.min(1, (a - 0.25) / (math.pi - 0.25))
				self.tex:SetVertexColor(1, 0.88 - 0.58 * t, 0.25 - 0.05 * t)
			end
		else
			self.tex:SetRotation(rel)
			if Ahead(self, a) then
				self.tex:SetVertexColor(0.55, 1, 0.45) -- reto para la
			else
				self.tex:SetVertexColor(1, 1, 1)
			end
		end
		self.tex:Show()
	end)
	arrow:Hide()
	return arrow
end

local function UpdateArrow(pc, px, py)
	if not route then return end
	local a = CreateArrow()
	if pc then a.seen = Now() elseif a:IsShown() and a.me and a.seen and Now() - a.seen < GRACE then return end
	local leg = route.legs[route.i]
	local g = route.goal
	a.me = pc and { c = pc, x = px, y = py } or nil
	local step = leg and string.format("%d/%d  %s", route.i, #route.legs, StepText(leg)) or ""
	if leg and leg.mode == "fly" and route.flying then
		a.tex:Hide()
		local left = FlightLeft(px, py)
		a.dist:SetText((left and string.format(L("ARROW_LAND"), Clock(left)) or L("ARROW_FLYING")))
	elseif leg and leg.mode == "boat" and ride then
		a.tex:Hide()
		local left = BoatLeft(leg)
		a.dist:SetText((left and string.format(L("ARROW_ASHORE"), Clock(left)) or L("ARROW_BOAT")))
	elseif not (g and pc) then
		a.tex:Hide()
		a.dist:SetText("")
	elseif pc ~= g.c then
		a.tex:Hide()
		a.dist:SetText(string.format(L("ARROW_OTHER_CONT"), ContinentName(g.c)))
	else
		local dest = route.dest
		local d = Dist(px, py, g.x, g.y)
		local text = YardsText(d)
		if dest.c == pc and (dest.x ~= g.x or dest.y ~= g.y) and not Mini() then
			text = text .. "  |cff9a8f7a(" .. YardsText(Dist(px, py, dest.x, dest.y)) .. " " .. L("ARROW_TOTAL") .. ")|r"
		end
		-- quanto tempo falta até o fim
		if leg and not route.simple and not Mini() then
			text = text .. "  |cffc8c0a8~" .. Clock(TimeLeft(route.legs, route.i, pc, px, py)) .. "|r"
		end
		a.dist:SetText(text)
	end
	a.step:SetText(step)
	a:Show()
end

------------------------------------------------------------------------
-- Relogio: guia, linha e o detector de barco/zepelim (sempre ligado, leve)
------------------------------------------------------------------------
local tick = 0

local function Speed()
	if not GetUnitSpeed then return nil end
	local ok, s = pcall(GetUnitSpeed, "player")
	return ok and Plain(s, "number") or nil
end

local function InInstance()
	if not IsInInstance then return false end
	local ok, v = pcall(IsInInstance)
	return ok and v and true or false
end

-- O barco anda mais depressa que as suas pernas: é isso que separa "andando no convés" de
-- "andando no chão". A viagem só começa depois de você estar no chão (porto) e só acaba com
-- 3 s no chão de novo; a tela de carregamento no meio do mar não parte a viagem em duas.
local wr = { land = 0 }
T._wr = wr
local LAND = 3
local function WatchRide(pc, px, py, now)
	if OnTaxi() or InInstance() or pendingTele then
		ride = nil
		wr.last, wr.land, wr.ground, wr.from = nil, 0, false, nil
		return
	end
	if ride and now - ride.t > 900 then ride = nil end
	if not pc then -- (carregando)
		wr.last, wr.land, wr.from = nil, 0, nil
		if not ride then wr.ground = false end
		return
	end
	local speed = Speed()
	local cur = { c = pc, x = px, y = py, t = now }
	local last = wr.last
	wr.last = cur
	if not (last and speed and last.c == pc) then
		wr.land, wr.from = 0, nil
		if not ride then wr.ground = false end
		return
	end
	local dt = math.max(0.05, now - last.t)
	local v = Dist(px, py, last.x, last.y) / dt
	if v > 60 then -- teleporte, não transporte
		ride = nil
		wr.land, wr.ground, wr.from = 0, false, nil
	elseif v > (speed > 0 and speed * 1.3 + 4 or 2) then
		if wr.ground and not ride then ride = { c = last.c, x = last.x, y = last.y, t = last.t, off = 0 } end
		-- (parar de repente parece transporte por um instante: só vale com 5 s levado)
		if ride then ride.off = ride.off + dt end
		wr.land, wr.ground, wr.from = 0, false, nil
	else
		wr.from = wr.from or last
		wr.land = wr.land + dt
		if wr.land >= LAND then
			if ride then
				local e = wr.from
				if ride.off >= 5 and (e.c ~= ride.c or Dist(e.x, e.y, ride.x, ride.y) > 300) then SaveBoat(ride, e, e.t - ride.t) end
				ride = nil
			end
			wr.ground = true
		end
	end
end
T._WatchRide = WatchRide

frame:SetScript("OnUpdate", function(_, elapsed)
	tick = tick + elapsed
	local step = (route or flight or ride) and 0.25 or 1.0
	if tick < step then return end
	tick = 0
	local now = GetTime and GetTime() or 0
	local pc, px, py = PlayerWorld()
	WatchRide(pc, px, py, now)
	WatchFlight(pc, px, py, now)
	if not route then
		T.FollowSPF(pc, px, py)
		return
	end
	Step(pc, px, py)
	if route then
		DrawLine(pc, px, py)
		UpdateArrow(pc, px, py)
	end
end)

frame:RegisterEvent("TAXIMAP_OPENED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("TAXIMAP_CLOSED")
frame:SetScript("OnEvent", function(_, event)
	if event == "TAXIMAP_CLOSED" then
		if taxiMark then taxiMark:Hide() end
	elseif event == "TAXIMAP_OPENED" then
		pcall(LearnTaxi)
		-- os botões do mapa de voo ficam prontos logo depois do evento
		if C_Timer and C_Timer.After then
			C_Timer.After(0.1, function() pcall(MarkTaxi) end)
			C_Timer.After(0.5, function() pcall(MarkTaxi) end)
		else
			pcall(MarkTaxi)
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		C_Timer.After(5, function() pcall(LearnTaxiFromMaps) end)
	end
end)

------------------------------------------------------------------------
-- Estrada como padrão: com o Shortest Path Forever instalado (addon grátis,
-- GPL; só as funções públicas dele, nada copiado) quem planeja é ele: a pé
-- pelas estradas, voos, barcos. Quem mostra é a NOSSA seta: ela aponta para o
-- ponto que ele está guiando (Guidance), e a seta dele fica escondida. Vale
-- para qualquer viagem dele (a nossa do Shift+clique, a missão em foco...).
------------------------------------------------------------------------
local spfHidden
local function SPFHideArrow(api)
	if spfHidden or not (api and api.SetArrowShown) then return end
	local ok, res = pcall(api.SetArrowShown, "Engenhoca", false)
	spfHidden = ok and res == true
end

function T.FollowSPF(pc, px, py)
	local api = SPF()
	local g
	if api and api.Guidance then
		local ok, v = pcall(api.Guidance)
		if ok and type(v) == "table" and type(v.point) == "table" then g = v end
	end
	if not g then
		if spfGoal then
			spfMiss = spfMiss or Now()
			if Now() - spfMiss < GRACE then return end
			spfGoal, spfTitle, spfMiss = nil, nil, nil
			if arrow then arrow:Hide() end
		end
		return
	end
	spfMiss = nil
	SPFHideArrow(api)
	local pt = g.point
	local c, wx, wy = WorldOf(pt.map, pt.x, pt.y)
	local a = CreateArrow()
	if not c then
		a:Hide()
		return
	end
	if pc then a.seen = Now() elseif a:IsShown() and a.me and a.seen and Now() - a.seen < GRACE then return end
	spfGoal = { c = c, x = wx, y = wy }
	a.me = pc and { c = pc, x = px, y = py } or nil
	-- passo atual e destino, como o Shortest Path escreve
	local step, total = "", nil
	local okJ, j = pcall(api.Journey)
	if okJ and type(j) == "table" then
		local leg = type(j.legs) == "table" and j.legs[1]
		if type(leg) == "table" and type(leg.text) == "string" then step = leg.text end
		local goal = j.goal
		if type(goal) == "table" then
			spfTitle = type(goal.title) == "string" and goal.title or spfTitle
			local gc, gx, gy = WorldOf(goal.map, goal.x, goal.y)
			if gc and gc == pc and (gx ~= wx or gy ~= wy) then total = Dist(px, py, gx, gy) end
		end
	end
	if not pc then
		a.tex:Hide()
		a.dist:SetText("")
	elseif pc ~= c then
		a.tex:Hide()
		a.dist:SetText(string.format(L("ARROW_OTHER_CONT"), ContinentName(c)))
	else
		local text = YardsText(Dist(px, py, wx, wy))
		if total then text = text .. "  |cff9a8f7a(" .. YardsText(total) .. " " .. L("ARROW_TOTAL") .. ")|r" end
		a.dist:SetText(text)
	end
	a.step:SetText(step)
	a:Show()
end

------------------------------------------------------------------------
-- Entrada: dest = { map, x, y, label }; kind para o Shortest Path
------------------------------------------------------------------------
local taxiTip

function T:Go(dest, kind)
	local api = SPF()
	if api then
		local ok, accepted = pcall(api.Navigate, "Engenhoca", dest.map, dest.x, dest.y, dest.label, kind)
		if ok and accepted then
			Stop()
			SPFHideArrow(api)
			NS.Print(string.format(L("ROUTE_SPF"), dest.label or "?"))
			return true
		end
		if InCombatLockdown and InCombatLockdown() then
			NS.Print(L("ROUTE_COMBAT"))
			return false
		end
		-- recusou por outro motivo: segue com o guia da Engenhoca
	end
	local dc, dwx, dwy = WorldOf(dest.map, dest.x, dest.y)
	if not dc then
		NS.Print(L("ROUTE_CANT"))
		return false
	end
	-- clicou de novo no mesmo destino: so lembra (sem repetir o plano no chat)
	if route and not route.simple and route.dest.c == dc and Dist(route.dest.x, route.dest.y, dwx, dwy) < 5 then
		NS.Print(string.format(L("ROUTE_ALREADY"), dest.label or "?"))
		local pc0, px0, py0 = PlayerWorld()
		UpdateArrow(pc0, px0, py0)
		return true
	end
	pcall(LearnTaxiFromMaps)
	T._destMap, T._destC, T._destX, T._destY = dest.map, dc, dwx, dwy
	route = {
		dest = { kind = "dest", c = dc, x = dwx, y = dwy, label = dest.label, map = dest.map, mx = dest.x, my = dest.y },
		legs = {}, i = 1,
	}
	local pc, px, py = PlayerWorld()
	local legs, total
	if pc then legs, total = Plan({ c = pc, x = px, y = py }, route.dest) end
	if not legs or #legs == 0 then
		-- de onde voce esta nao da para planejar (masmorra, outro continente sem
		-- barco aprendido): so marca o destino
		route.legs = { { mode = "walk", from = route.dest, to = route.dest, secs = 0 } }
		route.simple = true -- clicar de novo tenta planejar outra vez
		Target(dc, dwx, dwy)
		UpdateArrow(pc, px, py)
		local far = pc and pc ~= dc
		NS.Print(string.format(L(far and "ROUTE_FAR_UNKNOWN" or "ROUTE_SET_SIMPLE"), dest.label or "?", ContinentName(dc)))
		return true
	end
	route.legs = legs
	PrintPlan(total)
	if not homeTip and not TeleStore().home then
		local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
		local ok, n = pcall(fn or function() return 0 end, HEARTH_ITEM)
		if ok and Plain(n, "number") and n > 0 then
			homeTip = true
			NS.Print(L("TIP_HOME"))
		end
	end
	StartLeg(px, py, true)
	UpdateArrow(pc, px, py)
	local taxi = T:Counts()
	if taxi == 0 and not taxiTip and pc == dc and Dist(px, py, dwx, dwy) > 1500 then
		taxiTip = true
		NS.Print(L("TIP_TAXI"))
	end
	return true
end

function T:Active() return route ~= nil or spfGoal ~= nil end
-- (para os testes)
T._Plan, T._SavePath = Plan, SavePath
function T._ResetKnown() knownCache = nil end
T._KnownCrossings = KnownCrossings
function T:Stop() Stop() end

------------------------------------------------------------------------
-- "Levar até o mais perto": botão redondo na borda do minimapa. Clicou,
-- abre uma lista (vendedor, ferreiro, instrutor da classe, instrutores
-- das suas profissões, estalajadeiro, mestre de voo, banco, correio,
-- leiloeiro...). Escolheu: a seta da Engenhoca leva até o mais perto
-- daquele tipo (com estrada, voo e barco, como nas missões).
-- Os lugares vêm do Questie (só as funções públicas dele, sem copiar
-- nada); sem o Questie, o botão não aparece. Só NPCs amigos da sua facção.
------------------------------------------------------------------------
do
local LL = NS.L
local F = {}
T.Find = F
NS.DEFAULTS.findBtn = true    -- botão "Levar até o mais perto" no minimapa
-- (lugar em volta do minimapa, graus: db.findAngle; sem escolha, fica logo
-- ao lado do ícone da Engenhoca, para os dois não ficarem um em cima do outro)

local TRK = "Interface\\Minimap\\Tracking\\"
-- tipos: chave, texto, ícone, de onde vem a lista
F.KINDS = {
	{ key = "vendor", text = "FIND_VENDOR", icon = TRK .. "Food", lists = { { "all", "Repair" }, { "vendor", "Food" }, { "vendor", "Drink" } } },
	{ key = "repair", text = "FIND_REPAIR", icon = TRK .. "Repair", lists = { { "all", "Repair" } } },
	-- (só aparecem para quem usa: a lista do Questie vem vazia para as outras classes)
	-- (cada um decide se aparece para você e com que nome: F.Extra mais abaixo)
	{ key = "reag", text = "FIND_REAG", icon = TRK .. "Reagents", lists = { { "vendor", "Reagents" } }, extra = "reag" },
	{ key = "poison", text = "FIND_POISON", icon = TRK .. "Poisons", lists = { { "vendor", "Poisons" } }, extra = "poison" },
	{ key = "ammo", text = "FIND_AMMO", icon = TRK .. "Ammunition", lists = { { "vendor", "Ammo" } }, extra = "ammo" },
	{ key = "petfood", text = "FIND_PETFOOD", icon = "Interface\\Icons\\Ability_Hunter_BeastTraining", lists = { { "vendor", "Pet Food" } }, extra = "pet" },
	-- comprar para cada profissão (uma linha com setinha por profissão; o item leva ao vendedor dele)
	{ key = "buy", text = "FIND_BUY", icon = "Interface\\Icons\\INV_Misc_Bag_10", buy = true },
	{ key = "class", text = "FIND_CLASS", icon = TRK .. "Class", lists = { { "char", "Class Trainer" } } },
	{ key = "prof", text = "FIND_PROF", icon = TRK .. "Profession", prof = true },
	{ key = "inn", text = "FIND_INN", icon = TRK .. "Innkeeper", lists = { { "all", "Innkeeper" } } },
	{ key = "flight", text = "FIND_FLIGHT", icon = TRK .. "FlightMaster", lists = { { "all", "Flight Master" } } },
	{ key = "bank", text = "FIND_BANK", icon = TRK .. "Banker", lists = { { "all", "Banker" } } },
	{ key = "mail", text = "FIND_MAIL", icon = TRK .. "Mailbox", lists = { { "char", "Mailbox" } }, object = true },
	{ key = "ah", text = "FIND_AH", icon = TRK .. "Auctioneer", lists = { { "all", "Auctioneer" } } },
	{ key = "transmog", text = "FIND_TRANSMOG", icon = TRK .. "Transmogrifier", lists = { { "all", "Transmogrifier" } } },
	{ key = "stable", text = "FIND_STABLE", icon = TRK .. "StableMaster", lists = { { "char", "Stable Master" } } },
	{ key = "weapon", text = "FIND_WEAPON", icon = "Interface\\Icons\\INV_Sword_04", lists = { { "all", "Weapon Master" } } },
}

local function Mod(name)
	local ld = rawget(_G, "QuestieLoader")
	if not (type(ld) == "table" and ld.ImportModule) then return nil end
	local ok, m = pcall(ld.ImportModule, ld, name)
	return ok and m or nil
end
function F.HasQuestie() return Mod("QuestieDB") ~= nil and Mod("Townsfolk") ~= nil end

-- a lista de NPCs (números) de um tipo
local function Ids(kind, profKey)
	local out = {}
	local TF = Mod("Townsfolk")
	local Q = rawget(_G, "Questie")
	local char = type(Q) == "table" and type(Q.db) == "table" and type(Q.db.char) == "table" and Q.db.char or {}
	local function Add(list)
		if type(list) ~= "table" then return end
		for k, v in pairs(list) do
			local id = type(v) == "number" and v or (v == true and type(k) == "number" and k) or nil
			if id then out[#out + 1] = id end
		end
	end
	if kind.prof then
		Add(TF and type(TF.professionTrainers) == "table" and TF.professionTrainers[profKey])
		return out
	end
	for _, src in ipairs(kind.lists or {}) do
		if src[1] == "all" then
			Add(TF and type(TF.townsfolk) == "table" and TF.townsfolk[src[2]])
		elseif src[1] == "char" then
			Add(type(char.townsfolk) == "table" and char.townsfolk[src[2]])
		elseif src[1] == "vendor" then
			Add(type(char.vendorList) == "table" and char.vendorList[src[2]])
		end
	end
	return out
end
F.Ids = Ids

-- as suas profissões: { { key = número, name = "Mineração" }, ... }
function F.Professions()
	local P = Mod("QuestieProfessions")
	local out = {}
	if P and P.GetPlayerProfessions then
		local ok, list = pcall(P.GetPlayerProfessions, P)
		if ok and type(list) == "table" then
			for key, data in pairs(list) do
				local name = type(data) == "table" and data[1] or nil
				if type(key) == "number" and type(name) == "string" then out[#out + 1] = { key = key, name = name } end
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

local mapOfZone = {}
local function ZoneMap(zone)
	if mapOfZone[zone] ~= nil then return mapOfZone[zone] or nil end
	local ZDB = Mod("ZoneDB")
	local m
	if ZDB and ZDB.GetUiMapIdByAreaId then
		local ok, v = pcall(ZDB.GetUiMapIdByAreaId, ZDB, zone)
		if ok and type(v) == "number" then m = v end
	end
	mapOfZone[zone] = m or false
	return m
end

-- o mais perto de você (mesmo continente): map, x, y (0-1), nome, jardas
function F.Nearest(kind, profKey)
	return F.NearestOf(Ids(kind, profKey), kind.object)
end
-- o mesmo para uma lista de NPCs (ou objetos) qualquer: ex. quem vende uma receita
-- (extra = lugares já conhecidos fora do Questie: { id, map, x, y (0-1), name },
-- ex. os comerciantes que a Engenhoca anotou no próprio Forever)
function F.NearestOf(ids, isObject, extra)
	local QDB = Mod("QuestieDB")
	if not QDB and not extra then return nil end
	local pc, px, py = PlayerWorld()
	if not pc then return nil end
	local cands = {}
	local query = QDB and (isObject and QDB.QueryObjectSingle or QDB.QueryNPCSingle)
	if not query and not extra then return nil end
	for _, e in ipairs(extra or {}) do
		local c, wx, wy = WorldOf(e.map, e.x, e.y)
		if c == pc then
			cands[#cands + 1] = { d = Dist(px, py, wx, wy), id = e.id, map = e.map, x = e.x, y = e.y, wx = wx, wy = wy, name = e.name }
		end
	end
	for _, id in ipairs(query and ids or {}) do
		local friendly = true
		if not isObject and QDB.IsFriendlyToPlayer then
			local okF, fac = pcall(query, id, "friendlyToFaction")
			if okF then
				local okI, v = pcall(QDB.IsFriendlyToPlayer, fac)
				friendly = not okI or v
			end
		end
		local okS, spawns = pcall(query, id, "spawns")
		if friendly and okS and type(spawns) == "table" then
			for zone, list in pairs(spawns) do
				local map = type(zone) == "number" and ZoneMap(zone)
				if map and type(list) == "table" then
					for _, s in ipairs(list) do
						if type(s) == "table" and type(s[1]) == "number" and s[1] >= 0 and type(s[2]) == "number" then
							local c, wx, wy = WorldOf(map, s[1] / 100, s[2] / 100)
							if c == pc then
								cands[#cands + 1] = { d = Dist(px, py, wx, wy), id = id, map = map,
									x = s[1] / 100, y = s[2] / 100, wx = wx, wy = wy }
							end
						end
					end
				end
			end
		end
	end
	if #cands == 0 then return nil end
	-- O mais perto em linha reta pode estar do outro lado da água (uma ilha,
	-- precisa de barco). Dos mais perto em linha reta, fica o de MENOS TEMPO de
	-- viagem de verdade (estrada, voo, barco), calculado como a seta faz.
	table.sort(cands, function(a, b) return a.d < b.d end)
	local best, bestT
	for i = 1, math.min(#cands, F.TRY or 6) do
		local cnd = cands[i]
		local t
		local ok, legs, total = pcall(F.PlanFn or Plan, { c = pc, x = px, y = py },
			{ kind = "dest", c = pc, x = cnd.wx, y = cnd.wy, map = cnd.map, mx = cnd.x, my = cnd.y })
		if ok and legs and #legs > 0 and type(total) == "number" then t = total end
		t = t or (cnd.d / 7) -- (sem plano: a pé, em linha reta)
		if not bestT or t < bestT then best, bestT = cnd, t end
	end
	if best.name then return best.map, best.x, best.y, best.name, best.d end
	local okN, name = false, nil
	if query then okN, name = pcall(query, best.id, "name") end
	return best.map, best.x, best.y, (okN and type(name) == "string") and name or nil, best.d
end

-- leva até o mais perto de uma lista de NPCs (Profissões: instrutor, vendedor)
F.ZoneMap = ZoneMap
function F.GoIds(ids, label, isObject, extra)
	local map, x, y, name = F.NearestOf(ids, isObject, extra)
	if not map then
		NS.Print(string.format(LL.FIND_NONE, label or "?"))
		return false
	end
	local text = name and ((label or "") .. ": " .. name) or label
	return T:Go({ map = map, x = x, y = y, label = text })
end

-- escolheu um tipo: liga a seta até o mais perto
function F.Go(kind, profKey, label)
	-- item para a profissão: o vendedor que vende esse item (do Questie), o mais perto
	if kind and kind.buy then
		local PR = NS.Prof
		return (type(profKey) == "number" and PR and PR.GoVendor and PR.GoVendor(profKey)) or false
	end
	local map, x, y, name, d = F.Nearest(kind, profKey)
	if not map then
		NS.Print(string.format(LL.FIND_NONE, label or "?"))
		return false
	end
	local text = name and (label .. ": " .. name) or label
	return T:Go({ map = map, x = x, y = y, label = text })
end

-- os que dependem da classe / da arma / da rota: aparece? com que nome e ícone?
-- reagente de cada classe (o nome vem do jogo, no seu idioma)
local REAG = { SHAMAN = { 17030 }, MAGE = { 17020, 17031 }, PRIEST = { 17028 }, PALADIN = { 21177 },
	DRUID = { 17034, 17021 }, WARLOCK = { 5565 }, ROGUE = { 5140 } }
F.REAG = REAG
local function ItemName(id)
	local fn = C_Item and C_Item.GetItemNameByID
	local ok, n = false, nil
	if fn then ok, n = pcall(fn, id) end
	if ok and type(n) == "string" and n ~= "" then return n end
	if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end
local function ItemIcon(id)
	local fn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
	if not fn then return nil end
	local ok, ic = pcall(fn, id)
	return ok and ic or nil
end
-- arco, arma de fogo ou besta no espaço de longo alcance (usa munição)
local function UsesAmmo()
	local ok, id = pcall(GetInventoryItemID, "player", 18)
	if not (ok and id) then return false end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return false end
	local okI, _, _, _, _, _, cid, sid = pcall(fn, id)
	return okI and cid == 2 and (sid == 2 or sid == 3 or sid == 18) or false
end
F.UsesAmmo = UsesAmmo
-- "Comprar para Culinária ▸": os itens (com o porquê) no submenu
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
function F.BuyRows(k)
	local PR = NS.Prof
	local rows = {}
	if not (PR and PR.VendorBuys) then return rows end
	local ok, by = pcall(PR.VendorBuys)
	if not (ok and type(by) == "table") then return rows end
	for _, line in ipairs(PR.LINES or {}) do
		local list = by[line]
		if list and #list > 0 then
			local sub = {}
			for _, it in ipairs(list) do
				local why = it.why == "route" and LL.FIND_BUY_ROUTE or it.why == "tool" and LL.FIND_BUY_TOOL
					or (it.spell and SpellName(it.spell)) or LL.FIND_BUY_RECIPE
				sub[#sub + 1] = { kind = k, prof = it.id, icon = ItemIcon(it.id) or k.icon,
					label = (ItemName(it.id) or PR.ItemName(it.id)) .. (why ~= "" and ("  |cff9a8f7a(" .. why .. ")|r") or "") }
			end
			rows[#rows + 1] = { kind = k, label = string.format(LL.FIND_BUY_FOR, PR.Name(line)), icon = sub[1].icon, sub = sub }
		end
	end
	return rows
end

function F.Extra(k)
	local _, class = UnitClass("player")
	if k.extra == "reag" then
		local list = REAG[class]
		if not list then return nil end
		local names = {}
		for _, id in ipairs(list) do
			local n = ItemName(id)
			if n then names[#names + 1] = n end
		end
		local label = #names > 0 and string.format(LL.FIND_REAG_N, table.concat(names, ", ")) or LL.FIND_REAG
		return label, ItemIcon(list[1]) or k.icon
	elseif k.extra == "poison" then
		if class ~= "ROGUE" then return nil end
	elseif k.extra == "pet" then
		if class ~= "HUNTER" then return nil end
	elseif k.extra == "ammo" then
		if not UsesAmmo() then return nil end
	end
	return LL[k.text], k.icon
end
-- as linhas da lista (só o que existe para você)
function F.Rows()
	local rows = {}
	if not F.HasQuestie() then return rows end
	for _, k in ipairs(F.KINDS) do
		if k.prof then
			for _, p in ipairs(F.Professions()) do
				if #Ids(k, p.key) > 0 then
					rows[#rows + 1] = { kind = k, prof = p.key, label = string.format(LL.FIND_PROF, p.name), icon = k.icon }
				end
			end
		elseif k.buy then
			for _, b in ipairs(F.BuyRows(k)) do rows[#rows + 1] = b end
		elseif k.extra then
			local label, icon, item = F.Extra(k)
			if label and (item or #Ids(k) > 0) then
				rows[#rows + 1] = { kind = k, label = label, icon = icon, prof = item }
			end
		elseif #Ids(k) > 0 then
			rows[#rows + 1] = { kind = k, label = LL[k.text], icon = k.icon }
		end
	end
	return rows
end

-- a listinha que abre ao lado do botão. Os instrutores de profissão (duas
-- ou mais) viram uma linha só, "Instrutor de profissão ▸", que abre ao lado
-- a lista das suas profissões.
local menu, sub
local ROW_H = 22

-- linhas do menu: as profissões agrupadas numa linha com submenu
function F.MenuRows()
	local rows, profs = {}, {}
	for _, r in ipairs(F.Rows()) do
		if r.kind.prof then profs[#profs + 1] = r end
	end
	local grouped = false
	for _, r in ipairs(F.Rows()) do
		if r.kind.prof and #profs >= 2 then
			if not grouped then
				grouped = true
				rows[#rows + 1] = { label = LL.FIND_PROF_ALL, icon = r.icon, sub = profs }
			end
		else
			rows[#rows + 1] = r
		end
	end
	return rows
end

local function NewRow(parent, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(ROW_H)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(16, 16)
	b.icon:SetPoint("LEFT", 4, 0)
	b.text = NS.UI.Label(b, "", "GameFontHighlightSmall")
	b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	-- setinha de submenu (a do próprio jogo)
	b.more = b:CreateTexture(nil, "ARTWORK")
	b.more:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	b.more:SetSize(12, 12)
	b.more:SetPoint("RIGHT", -4, 0)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.82, 0.3, 0.15)
	b:SetScript("OnClick", onClick)
	return b
end

-- preenche uma lista (menu ou submenu) e devolve a largura
local function Fill(frame, list, top, onClick)
	frame.rows = frame.rows or {}
	local w = 170
	for i, r in ipairs(list) do
		local b = frame.rows[i] or NewRow(frame, onClick)
		frame.rows[i] = b
		b.row = r
		b.icon:SetTexture(r.icon)
		b.text:SetText(r.label)
		b.more:SetShown(r.sub ~= nil)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 6, top - (i - 1) * ROW_H)
		b:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
		b:Show()
		local tw = b.text.GetStringWidth and b.text:GetStringWidth() or 120
		if type(tw) == "number" then w = math.max(w, tw + 52) end
	end
	for i = #list + 1, #frame.rows do frame.rows[i]:Hide() end
	return w
end

local function HideSub()
	if sub then sub:Hide() end
end

-- abre o submenu das profissões ao lado da linha
local function ShowSub(row)
	if not sub then
		sub = CreateFrame("Frame", "EngenhocaFindSubMenu", UIParent)
		sub:SetFrameStrata("DIALOG")
		sub:SetFrameLevel((menu:GetFrameLevel() or 1) + 5)
		sub:EnableMouse(true)
		NS.UI.Box(sub, NS.C.line, { 0.06, 0.05, 0.04, 0.98 })
	end
	local list = row.row.sub or {}
	sub.label = row.row.label
	local w = Fill(sub, list, -6, function(self)
		menu:Hide()
		F.Go(self.row.kind, self.row.prof, self.row.label)
	end)
	sub:SetSize(w, 12 + #list * ROW_H)
	sub:ClearAllPoints()
	-- para o lado de dentro da tela
	local mx = menu:GetCenter()
	local ux = UIParent:GetCenter()
	if mx and ux and mx > ux then
		sub:SetPoint("TOPRIGHT", row, "TOPLEFT", -8, 6)
	else
		sub:SetPoint("TOPLEFT", row, "TOPRIGHT", 8, 6)
	end
	sub:Show()
end
F.ShowSub = ShowSub

function F.ToggleMenu(anchor)
	if menu and menu:IsShown() then
		menu:Hide()
		return
	end
	if not menu then
		menu = CreateFrame("Frame", "EngenhocaFindMenu", UIParent)
		menu:SetFrameStrata("DIALOG")
		menu:EnableMouse(true)
		NS.UI.Box(menu, NS.C.line, { 0.06, 0.05, 0.04, 0.96 })
		menu.title = NS.UI.Label(menu, LL.FIND_TITLE, "GameFontNormal", NS.C.gold)
		menu.title:SetPoint("TOPLEFT", 10, -8)
		menu:SetScript("OnHide", HideSub)
		tinsert(UISpecialFrames, "EngenhocaFindMenu") -- Esc fecha
	end
	menu.anchor = anchor
	local list = F.MenuRows()
	local w = math.max(190, Fill(menu, list, -26, function(self)
		if self.row.sub then
			ShowSub(self)
			return
		end
		menu:Hide()
		F.Go(self.row.kind, self.row.prof, self.row.label)
	end))
	-- passar o mouse: a linha das profissões abre o submenu; as outras o fecham
	for _, b in ipairs(menu.rows) do
		if not b.tioHover then
			b.tioHover = true
			b:HookScript("OnEnter", function(self)
				if self.row and self.row.sub then ShowSub(self) else HideSub() end
			end)
		end
	end
	HideSub()
	if #list == 0 then
		menu.none = menu.none or NS.UI.Label(menu, LL.FIND_EMPTY, "GameFontHighlightSmall", NS.C.muted)
		menu.none:SetPoint("TOPLEFT", 10, -28)
		menu.none:Show()
	elseif menu.none then
		menu.none:Hide()
	end
	menu:SetSize(w, 34 + math.max(1, #list) * ROW_H)
	menu:ClearAllPoints()
	-- abre para o lado de dentro da tela
	local ax = anchor and anchor:GetCenter()
	local ux = UIParent:GetCenter()
	if ax and ux and ax > ux then
		menu:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 4, 4)
	else
		menu:SetPoint("TOPLEFT", anchor or UIParent, "BOTTOMRIGHT", -4, 4)
	end
	menu:Show()
end

-- nome de item que o jogo ainda não tinha carregado ("item 4291"): quando
-- chega, refaz o menu aberto (e o submenu que estava aberto)
do
	local ev = CreateFrame("Frame")
	local pending
	ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	ev:SetScript("OnEvent", function()
		if pending or not (menu and menu:IsShown()) then return end
		pending = true
		local function Redo()
			pending = nil
			if not (menu and menu:IsShown()) then return end
			local open = sub and sub:IsShown() and sub.label
			menu:Hide()
			F.ToggleMenu(menu.anchor)
			if open then
				for _, b in ipairs(menu.rows or {}) do
					if b:IsShown() and b.row and b.row.sub and b.row.label == open then ShowSub(b) break end
				end
			end
		end
		if C_Timer and C_Timer.After then C_Timer.After(0.2, Redo) else Redo() end
	end)
	F._itemEv = ev -- (para os testes)
end

-- o botão redondo na borda do minimapa
local btn
local function Place()
	if not (btn and Minimap) then return end
	local deg = tonumber(NS.db.findAngle)
	if not deg then
		-- ao lado do ícone da Engenhoca (se ele está no minimapa); senão, embaixo à esquerda
		local at = NS.db.iconAt or "map"
		deg = (at == "map" or at == "both") and ((tonumber(NS.db.mapAngle) or 200) + 20) or 228
	end
	local a = math.rad(deg)
	local r = (Minimap:GetWidth() or 140) / 2 + 8
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function Build()
	if btn or not Minimap then return end
	btn = CreateFrame("Button", "EngenhocaFindButton", Minimap)
	btn:SetSize(31, 31)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:RegisterForDrag("LeftButton")
	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(20, 20)
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", 7, -6)
	if icon.SetMask then pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	btn:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then
			if T:Active() then T:Stop() end
			if menu then menu:Hide() end
			return
		end
		F.ToggleMenu(self)
	end)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(LL.FIND_TITLE, 1, 0.82, 0.2)
		GameTooltip:AddLine(LL.FIND_TIP, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	btn:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local s = Minimap:GetEffectiveScale() or 1
			if mx and cx then
				NS.db.findAngle = math.floor(math.deg((math.atan2 or math.atan)(cy / s - my, cx / s - mx)) + 0.5)
				Place()
			end
		end)
	end)
	btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	Place()
end

function F.Apply()
	if not NS.db then return end
	local want = NS.db.findBtn ~= false and F.HasQuestie()
	if want then
		Build()
		if btn then btn:Show() end
	elseif btn then
		btn:Hide()
		if menu then menu:Hide() end
	end
end
F.Button = function() return btn end

do
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", function()
		-- o Questie monta as listas dele depois de entrar: espera um pouco
		if C_Timer and C_Timer.After then C_Timer.After(3, F.Apply) else F.Apply() end
	end)
end

-- /engenhoca perto: quantos de cada tipo e qual o mais perto
NS.Slash = NS.Slash or {}
NS.Slash.perto = function()
	NS.Print(LL.FIND_TITLE .. ":")
	print("   Questie: " .. tostring(F.HasQuestie()) .. "   botão: " .. tostring(NS.db.findBtn ~= false))
	for _, r in ipairs(F.Rows()) do if not r.sub then
		local _, _, _, name, d = F.Nearest(r.kind, r.prof)
		print(string.format("   %s: %d na lista, mais perto: %s%s", r.label, #Ids(r.kind, r.prof), tostring(name),
			d and string.format(" (%d m)", math.floor(d + 0.5)) or ""))
	end end
end
end

------------------------------------------------------------------------
-- Aba Mapa > Levar até: o botão do minimapa (liga/desliga) e a mesma lista
-- (clicou num tipo, a seta leva até o mais perto)
------------------------------------------------------------------------
do
local LL, UI, C = NS.L, NS.UI, NS.C
local F = T.Find

-- exemplo: o minimapa com o botão, a listinha abrindo e a seta aparecendo
local function FindPreview(card)
	local p = UI.Preview(card)
	local mm = p:CreateTexture(nil, "ARTWORK")
	mm:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
	mm:SetVertexColor(0.16, 0.24, 0.14, 1)
	mm:SetSize(78, 78)
	mm:SetPoint("TOPRIGHT", -16, -26)
	local b = p:CreateTexture(nil, "OVERLAY")
	b:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	b:SetSize(16, 16)
	b:SetPoint("CENTER", mm, "CENTER", -30, -26)
	if b.SetMask then pcall(b.SetMask, b, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	local list = CreateFrame("Frame", nil, p)
	list:SetSize(96, 64)
	list:SetPoint("TOPRIGHT", b, "BOTTOMLEFT", 2, 2)
	UI.Box(list, C.line, { 0.06, 0.05, 0.04, 0.96 })
	local rows = {}
	local demo = { { "Repair", "FIND_REPAIR" }, { "Class", "FIND_CLASS" }, { "Innkeeper", "FIND_INN" }, { "FlightMaster", "FIND_FLIGHT" } }
	for i, d in ipairs(demo) do
		local r = CreateFrame("Frame", nil, list)
		r:SetSize(90, 14)
		r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 15)
		r.hl = r:CreateTexture(nil, "BACKGROUND")
		r.hl:SetAllPoints()
		r.hl:SetColorTexture(1, 0.82, 0.3, 0.25)
		local ic = r:CreateTexture(nil, "ARTWORK")
		ic:SetTexture("Interface\\Minimap\\Tracking\\" .. d[1])
		ic:SetSize(11, 11)
		ic:SetPoint("LEFT", 1, 0)
		local tx = r:CreateFontString(nil, "OVERLAY")
		tx:SetFont("Fonts\\FRIZQT__.TTF", 8, "")
		tx:SetPoint("LEFT", ic, "RIGHT", 3, 0)
		tx:SetText(LL[d[2]])
		rows[i] = r
	end
	local arrow = p:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\AddOns\\Engenhoca\\Media\\NavArrow")
	arrow:SetSize(30, 30)
	arrow:SetPoint("BOTTOM", p, "BOTTOM", 0, 34)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 10)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 6
		local on = NS.db.findBtn ~= false
		b:SetAlpha(on and 1 or 0.25)
		local open = on and t >= 0.8 and t < 3.4
		list:SetShown(open)
		for i, r in ipairs(rows) do r.hl:SetShown(open and t >= 2.2 and i == 1) end
		arrow:SetShown(on and t >= 3.4)
		if arrow.SetRotation then arrow:SetRotation(0.4 * math.sin(t * 2)) end
		info:SetText(not on and LL.OFF or (t >= 3.4 and LL.FIND_PV_GO or LL.FIND_PV_PICK))
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.find = FindPreview -- (o guia mostra o mesmo exemplo)

NS.AddPage({
	key = "find", order = 60.3, title = LL.FIND_TAB, sub = LL.FIND_SUB, group = "map", short = LL.FIND_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Spyglass_03", desc = LL.FIND_DESC,
	build = function(body)
		local card = NS.CardAt(body, LL.FIND_TITLE, 0, 330)
		local chk = UI.Check(card, LL.FIND_BTN, function() return NS.db.findBtn ~= false end, function(v)
			NS.db.findBtn = v and true or false
			F.Apply()
			NS.Refresh()
		end, LL.FIND_BTN_DESC)
		chk:SetPoint("TOPLEFT", 14, -34)
		local hint = UI.Label(card, LL.FIND_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -78)
		hint:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		hint:SetJustifyH("LEFT")
		local empty = UI.Label(card, LL.FIND_NEED_QUESTIE, "GameFontHighlightSmall", C.warn)
		empty:SetPoint("TOPLEFT", 14, -104)
		empty:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		empty:SetJustifyH("LEFT")
		local cells = {}
		local function Cell(i)
			if cells[i] then return cells[i] end
			local c = CreateFrame("Button", nil, card)
			c:SetSize(196, 24)
			UI.Box(c, C.line, { 0, 0, 0, 0.25 })
			c.icon = c:CreateTexture(nil, "ARTWORK")
			c.icon:SetSize(16, 16)
			c.icon:SetPoint("LEFT", 6, 0)
			c.text = UI.Label(c, "", "GameFontHighlightSmall")
			c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
			c.text:SetPoint("RIGHT", -4, 0)
			c.text:SetJustifyH("LEFT")
			c.text:SetWordWrap(false)
			local hl = c:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.82, 0.3, 0.15)
			c:SetScript("OnClick", function(self) F.Go(self.row.kind, self.row.prof, self.row.label) end)
			cells[i] = c
			return c
		end
		UI.track[#UI.track + 1] = {
			Update = function()
				local list = {}
				for _, r in ipairs(F.Rows()) do if not r.sub then list[#list + 1] = r end end
				for i, r in ipairs(list) do
					local c = Cell(i)
					c.row = r
					c.icon:SetTexture(r.icon)
					c.text:SetText(r.label)
					c:ClearAllPoints()
					c:SetPoint("TOPLEFT", card, "TOPLEFT", 14 + ((i - 1) % 2) * 204, -104 - math.floor((i - 1) / 2) * 28)
					c:Show()
				end
				for i = #list + 1, #cells do cells[i]:Hide() end
				empty:SetShown(#list == 0)
				local rows = math.max(1, math.ceil(#list / 2))
				card:SetHeight(math.max(330, 104 + rows * 28 + 14))
			end,
		}
		FindPreview(card)
	end,
})
end

------------------------------------------------------------------------
-- O "X" do Diário de Masmorras (ForeverDungeonJournal) no mapa: clique
-- esquerdo nele = a seta da Engenhoca leva até lá (com estrada, voo e
-- barco). O clique direito continua sendo dele (apaga o X). Só usa o que
-- o marcador dele já mostra (o lugar marcado); nada é copiado.
------------------------------------------------------------------------
do
local LL = NS.L
local FD = {}
T.FDJ = FD
local hooked = setmetatable({}, { __mode = "k" })

local function Canvas()
	local w = rawget(_G, "WorldMapFrame")
	local sc = type(w) == "table" and rawget(w, "ScrollContainer")
	return type(sc) == "table" and rawget(sc, "Child") or nil
end

-- o lugar de um marcador: mapa e x/y (0-1)
function FD.Spot(m)
	local t = type(m) == "table" and rawget(m, "target")
	if type(t) ~= "table" or type(t.mapID) ~= "number" then return nil end
	local x, y = tonumber(t.x), tonumber(t.y)
	if not (x and y) then return nil end
	if x > 1 or y > 1 then x, y = x / 100, y / 100 end
	local label = type(t.label) == "string" and t.label ~= "" and t.label or LL.FDJ_SPOT
	label = label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	return t.mapID, x, y, label
end

local function IsDungeon(m)
	local t = rawget(m, "target")
	return type(t) == "table" and t.markerType == "dungeon"
end

function FD.Go(m)
	local map, x, y, label = FD.Spot(m)
	if not map then return false end
	return T:Go({ map = map, x = x, y = y, label = label }, IsDungeon(m) and "dungeon" or nil)
end

-- o clique do X: Shift+esquerdo = só a seta (caminho até lá), sem o Diário
-- abrir o mapa da masmorra; esquerdo = o que o Diário faz + a seta; direito = do Diário
function FD.Wrap(m)
	if InCombatLockdown and InCombatLockdown() then return end
	local which = (m.GetScript and m:GetScript("PostClick")) and "PostClick" or "OnClick"
	local cur = m:GetScript(which)
	if cur ~= nil and cur == rawget(m, "bugiClick") then return end
	local orig = cur
	local fn = function(self, button, ...)
		if button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() then
			FD.Go(self)
			return
		end
		if orig then orig(self, button, ...) end
		if button == "LeftButton" then FD.Go(self) end
	end
	rawset(m, "bugiClick", fn)
	m:SetScript(which, fn)
end

function FD.Hook(m)
	if type(m) ~= "table" or rawget(m, "_fdjKey") == nil then return end
	FD.Wrap(m) -- (toda vez: se o Diário trocar o clique, embrulha de novo)
	if hooked[m] then return end
	hooked[m] = true
	m:HookScript("OnEnter", function(self)
		if not FD.Spot(self) then return end
		local owned = GameTooltip.IsOwned and GameTooltip:IsOwned(self)
		if not owned then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
		local dg = IsDungeon(self)
		-- o nível da masmorra (do nosso ícone no mesmo lugar)
		if dg and NS.Map and NS.Map.CursorPinLevel then
			local ok, lv, r, g, b = pcall(NS.Map.CursorPinLevel)
			if ok and lv then GameTooltip:AddLine(lv, r, g, b) end
		end
		GameTooltip:AddLine(LL.FDJ_CLICK, 0.45, 1, 0.55, true)
		GameTooltip:AddLine(dg and LL.FDJ_SHIFT_DG or LL.FDJ_SHIFT, 0.45, 1, 0.55, true)
		GameTooltip:Show()
	end)
end

function FD.Scan()
	local c = Canvas()
	if type(c) ~= "table" or type(c.GetChildren) ~= "function" then return end
	for _, ch in ipairs({ c:GetChildren() }) do pcall(FD.Hook, ch) end
end

-- com o mapa aberto, procura marcadores novos duas vezes por segundo
do
	local f = CreateFrame("Frame")
	local acc = 0
	f:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.5 then return end
		acc = 0
		local w = rawget(_G, "WorldMapFrame")
		if w and w.IsShown and w:IsShown() then FD.Scan() end
	end)
end
end

