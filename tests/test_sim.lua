-- Symulacja weekendu FR Racing Rules na atrapie API CSP (luajit tests/test_sim.lua)
local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1 else fail = fail + 1; print('FAIL: ' .. name) end
end

-- proste typy CSP
local V = {}
V.__index = V
function vec2(x, y) return setmetatable({ x = x or 0, y = y or 0 }, V) end
local function vv(b) if type(b) == 'number' then return vec2(b, b) end return b end
V.__add = function(a, b) a, b = vv(a), vv(b) return vec2(a.x + b.x, a.y + b.y) end
V.__sub = function(a, b) a, b = vv(a), vv(b) return vec2(a.x - b.x, a.y - b.y) end
V.__mul = function(a, b) a, b = vv(a), vv(b) return vec2(a.x * b.x, a.y * b.y) end
V.__div = function(a, b) a, b = vv(a), vv(b) return vec2(a.x / b.x, a.y / b.y) end
local WALL = 1000000   -- zegar ścienny (nie zeruje się przy ponownym połączeniu)
FRR_CLOCK = function() return WALL end
function rgbm(r, g, b, m) return { r = r, g = g, b = b, mult = m } end

local DB = {}          -- baza „w chmurze” (przetrwa restart serwera)
local DOWN = false     -- baza niedostępna
local env

local WM = { __index = function(t, k)
  if k == 'tyreWear' then return math.min(1, rawget(t, 'tyreVirtualKM') / 30) end
  if k == 'tyreFlatSpot' then return 0 end
end }
local function wheels(km)
  local w = {}
  for i = 0, 3 do w[i] = setmetatable({ tyreVirtualKM = km or 0 }, WM) end
  return w
end
local NAMES = { [0] = 'S', [1] = 'M', [2] = 'H', [3] = 'W' }
local IDX = { S = 0, M = 1, H = 2, W = 3 }

local function setup(sessionType, serverCfg, setupValues, compound)
  WALL = WALL + 1000
  env = {
    sim = { raceSessionType = sessionType, currentSessionIndex = sessionType, time = 0, isAdmin = false,
      timeToSessionStart = sessionType == 3 and 30000 or 0, currentSessionTime = sessionType == 3 and -30000 or 1000,
      windowWidth = 1920, windowHeight = 1080 },
    car = { wheels = wheels(0), isInPit = true, isInPitlane = true, speedKmh = 0, compoundIndex = IDX[compound or 'S'] },
    compound = compound or 'S', keys = {}, tabs = {}, pitMenu = nil,
    setup = setupValues or { COMPOUND = 0, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -17, FRONT_BIAS = 63 },
    chats = {}, teleports = 0, brakes = 0, drawn = {}, extras = {}, buttons = {}, lapCb = nil,
  }
  ac = {
    getSim = function() return env.sim end,
    getCar = function() return env.car end,
    getDriverName = function() return 'Kierowca' end,
    getCarID = function() return 'peugeot_106' end,
    getUserSteamID = function() return '7656' end,
    getServerName = function() return 'FR Server' end,
    getTrackID = function() return 'ks_silverstone' end,
    getTyresName = function(_, idx)
      if idx == nil or idx < 0 then return env.compound end
      return NAMES[idx]
    end,
    getSetupTabs = function() return env.tabs end,
    getPitstopSpinners = function() return env.pitMenu end,
    stringifyCurrentSetup = function() return '[CAMBER_LF]\nVALUE=' .. tostring(env.setup.CAMBER_LF) end,
    ControlButton = function(id)
      return {
        pressed = function() local v = env.keys[id]; env.keys[id] = nil; return v == true end,
        setAlwaysActive = function(b) return b end,
        boundTo = function() return nil end,
        control = function() end,
      }
    end,
    getSetupSpinners = function()
      local list = {}
      for k, v in pairs(env.setup) do list[#list + 1] = { name = k, value = v } end
      return list
    end,
    log = function() end,
    sendChatMessage = function(m) env.chats[#env.chats + 1] = m end,
    onOnlineWelcome = function(cb) env.welcome = cb end,
    onSessionStart = function(cb) env.sessionStart = cb end,
    onChatMessage = function() end,
    onLapCompleted = function(_, cb) env.lapCb = cb end,
    onTyresSetChange = function() end,
    checkAdminPrivileges = function() end,
    SpawnSet = { Pits = 'PIT' },
  }
  physics = {
    setTyresVirtualKM = function(_, wheel, km) env.car.wheels[wheel].tyreVirtualKM = km end,
    teleportCarTo = function() env.teleports = env.teleports + 1; env.car.isInPit = true; env.car.isInPitlane = true end,
    forceUserBrakesFor = function() env.brakes = env.brakes + 1 end,
  }
  web = {
    request = function(method, url, hdr, body, cb)
      if DOWN then cb('offline', nil) return end
      env.requests = (env.requests or 0) + 1
      if hdr['X-FRR-Key'] ~= 'k' then cb(nil, { status = 403, body = '' }) return end
      local key = url:match('/v1/(.+)$')
      if method == 'PUT' then DB[key] = body; cb(nil, { status = 200, body = '' })
      elseif method == 'GET' then
        if not key:find('/') then
          env.lists = (env.lists or 0) + 1
          local list = {}
          for k, v in pairs(DB) do if k:sub(1, #key + 1) == key .. '/' then list[#list + 1] = v end end
          cb(nil, { status = 200, body = '[' .. table.concat(list, ',') .. ']' })
        elseif DB[key] then cb(nil, { status = 200, body = DB[key] })
        else cb(nil, { status = 404, body = '' }) end
      end
    end,
  }
  ui = setmetatable({
    Icons = {}, OnlineExtraFlags = { Tool = 2 }, WindowFlags = { None = 0 }, Alignment = { Start = 0 },
    KeyIndex = { SquareOpenBracket = 219, SquareCloseBracket = 221 },
    transparentWindow = function(id, pos, size, noPad, inputs, content) env.windows = (env.windows or 0) + 1; content() end,
    invisibleButton = function(label) return env.buttons[label] == true end,
    checkbox = function(label) return env.buttons[label] == true end,
    dwriteDrawTextClipped = function(t) env.drawn[#env.drawn + 1] = t end,
    measureDWriteText = function(t, s) return vec2(#t * s * 0.5, s) end,
    dwriteDrawText = function(t) env.drawn[#env.drawn + 1] = t end,
    registerOnlineExtra = function(_, title, _, uiCb) env.extras[#env.extras + 1] = { title = title, ui = uiCb } end,
    button = function(label) return env.buttons[label] == true end,
    text = function(t) env.drawn[#env.drawn + 1] = t end,
    textWrapped = function(t) env.drawn[#env.drawn + 1] = t end,
  }, { __index = function() return function() end end })
  script = {}
  dofile('fr_racing_rules.lua')
  local c = serverCfg or {}
  if c.STORE_URL == nil then c.STORE_URL = 'https://db.example' end
  if c.EVENT_ID == nil then c.EVENT_ID = 'weekend-1' end
  if c.STORE_KEY == nil then c.STORE_KEY = 'k' end
  if c.LANGUAGE == nil then c.LANGUAGE = 'PL' end
  env.welcome('', { get = function(_, section, key, def)
    if section == 'FR_RACING_RULES' and c[key] ~= nil then return c[key] end
    return def
  end })
end

local function frame(ms)
  ms = ms or 100
  WALL = WALL + ms / 1000
  env.sim.time = env.sim.time + ms
  env.sim.currentSessionTime = env.sim.currentSessionTime + ms
  if env.sim.timeToSessionStart > 0 then env.sim.timeToSessionStart = math.max(0, env.sim.timeToSessionStart - ms) end
  script.update(ms / 1000)
  env.drawn = {}
  script.drawUI()
end
local function frames(n, ms) for _ = 1, n do frame(ms) end end
local function drive(km)
  env.car.isInPit, env.car.isInPitlane, env.car.speedKmh = false, false, 120
  for i = 0, 3 do env.car.wheels[i].tyreVirtualKM = env.car.wheels[i].tyreVirtualKM + km end
  frames(5)
end
local function toBox()
  env.car.isInPit, env.car.isInPitlane, env.car.speedKmh = true, true, 0
  frames(5)
end
local function newTyres()
  for i = 0, 3 do env.car.wheels[i].tyreVirtualKM = 0 end
  frames(5)
end
local function drawnHas(s)
  for _, t in ipairs(env.drawn) do if tostring(t):find(s, 1, true) then return true end end
  return false
end
local function dbRec() return env and DB['weekend-1/7656'] end
local function openWindow(title)
  env.drawn = {}
  for _, e in ipairs(env.extras) do if e.title == title then e.ui() end end
end

---------------------------------------------------------------- S1: kwalifikacje
setup(2)
frames(70) -- wczytanie (404) i zapis
check('S1: komplet startowy zapisany', dbRec() ~= nil)
drive(3); env.lapCb(0, 90000, true)
toBox()
newTyres()
drive(2); env.lapCb(0, 88000, true)
drive(1); env.lapCb(0, 87500, false) -- nieważne
toBox()                               -- powrót do boksu: 3 km
drive(4)                              -- dalsza jazda na tym komplecie nie zmienia parc fermé, jeśli nie wróci...
frames(60)
FRR_TEST = true
local L = dofile('fr_racing_rules.lua')
FRR_TEST = nil
local rec1 = L.jsonDecode(dbRec())
check('S1: dwa komplety', rec1 and #rec1.sets == 2)
check('S1: najlepsze okrążenie 1:28.000 na komplecie 2', rec1 and rec1.best.ms == 88000 and rec1.best.set == 2)
check('S1: setup zapisany przy najlepszym okrążeniu', rec1 and rec1.best.setup.CAMBER_LF == -17)
local pf1 = L.parcFermeSet(rec1)
check('S1: parc fermé = przebieg z powrotu do boksu (3 km)', pf1 and math.abs(pf1.km[1] - 3) < 0.01)
check('S1: sesja kwalifikacyjna oznaczona', rec1 and rec1.best.ses == 'Q')
toBox() -- wraca: teraz przebieg 7 km
frames(60)
rec1 = L.jsonDecode(dbRec())
check('S1: kolejny powrót do boksu aktualizuje stan (7 km)', math.abs(L.parcFermeSet(rec1).km[1] - 7) < 0.01)

---------------------------------------------------------------- S2: wyścig, setup zgodny
local quali = dbRec()
setup(3, nil, { COMPOUND = 0, FUEL = 40, PRESSURE_LF = 28, CAMBER_LF = -17, FRONT_BIAS = 60 })
env.car.isInPit, env.car.isInPitlane = false, false -- auto na polu startowym
frames(20)
check('S2: opony z kwalifikacji przed startem', math.abs(env.car.wheels[0].tyreVirtualKM - 7) < 0.01)
check('S2: brak ostrzeżenia o setupie (zmienione tylko wolne)', not drawnHas('SETUP INNY'))
frames(300) -- start
check('S2: bez przeniesienia do alei', env.teleports == 0)
check('S2: opony nadal z kwalifikacji po starcie', math.abs(env.car.wheels[2].tyreVirtualKM - 7) < 0.01)

---------------------------------------------------------------- S3: wyścig, zmienione pochylenie
DB['weekend-1/7656'] = quali
setup(3, nil, { COMPOUND = 0, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -12, FRONT_BIAS = 63 })
env.car.isInPit, env.car.isInPitlane = false, false
frames(20)
check('S3: ostrzeżenie o setupie', drawnHas('SETUP INNY NIŻ W KWALIFIKACJACH'))
check('S3: treść ostrzeżenia', drawnHas('będziesz musiał wystartować z pit lane'))
check('S3: lista zmian', drawnHas('CAMBER_LF'))
env.setup.CAMBER_LF = -17 -- kierowca wraca do setupu z kwalifikacji
frames(5)
check('S3: po poprawie ostrzeżenie znika', not drawnHas('SETUP INNY'))
env.setup.CAMBER_LF = -12 -- i znowu zmienia
frames(300)
check('S3: start z alei', env.teleports == 1)
check('S3: wpis na czacie', #env.chats == 1 and env.chats[1]:find('start z alei', 1, true) ~= nil)
check('S3: opony z kwalifikacji po przeniesieniu', math.abs(env.car.wheels[0].tyreVirtualKM - 7) < 0.01)
newTyres()
check('S3: gra zeruje opony w alei – nadal z kwalifikacji', math.abs(env.car.wheels[0].tyreVirtualKM - 7) < 0.01)

---------------------------------------------------------------- S4: wyścig, zła mieszanka
DB['weekend-1/7656'] = quali
setup(3, nil, { COMPOUND = 0, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -17, FRONT_BIAS = 63 }, 'M')
env.car.isInPit, env.car.isInPitlane = false, false
frames(20)
check('S4: komunikat o mieszance', drawnHas('mieszankę S'))
frames(300)
check('S4: zła mieszanka = start z alei', env.teleports == 1)

---------------------------------------------------------------- S5: kierowca bez kwalifikacji
setup(3, { EVENT_ID = 'inny-weekend' })
env.car.isInPit, env.car.isInPitlane = false, false
frames(320)
check('S5: bez kary', env.teleports == 0)
check('S5: nowe opony', env.car.wheels[0].tyreVirtualKM == 0)

---------------------------------------------------------------- S6: limit kompletów – sam zakłada najmniej zużyty
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS = 2 })
frames(70)
drive(5); toBox()
newTyres()            -- 2. komplet (ostatni)
drive(2); toBox()
newTyres()            -- 3. komplet: ponad limit
check('S6: komunikat o limicie i założonym komplecie', drawnHas('Limit nowych S wyczerpany') and drawnHas('#2'))
check('S6: założony najmniej zużyty (#2, 2 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 2) < 0.01)
env.car.speedKmh = 10; local b0 = env.brakes; frames(5)
check('S6: może wyjechać (używany komplet)', env.brakes == b0)
env.car.speedKmh = 0
openWindow('FR Racing Rules')
check('S6: okno pokazuje komplety', drawnHas('#1 S') and drawnHas('#2 S'))
env.buttons = { ['Załóż##1'] = true }; openWindow('FR Racing Rules'); env.buttons = {}
frames(5)
check('S6: założony używany komplet z okna (5 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 5) < 0.01)
frames(60)
check('S6: dalej tylko 2 komplety', #L.jsonDecode(dbRec()).sets == 2)

---------------------------------------------------------------- S7: limit na mieszankę i zakres sesji
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS_COMPOUNDS = 'S:1', TYRE_SETS_SCOPE = 'SESSION' })
frames(70); drive(3); toBox(); newTyres()
check('S7: limit miękkich osiągnięty w treningu', drawnHas('Limit nowych S wyczerpany'))
setup(2, { TYRE_SETS_COMPOUNDS = 'S:1', TYRE_SETS_SCOPE = 'SESSION' }) -- restart na kwalifikacje
frames(70)
local r7 = L.jsonDecode(dbRec())
check('S7: w kwalifikacjach nowa pula (zakres sesji)', not drawnHas('Limit nowych') and r7.sets[#r7.sets].ses == 'Q'
  and math.abs(env.car.wheels[0].tyreVirtualKM) < 0.01)

---------------------------------------------------------------- S13: limit bez używanych tej mieszanki = trzyma w boksie
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS_COMPOUNDS = 'M:0' })
frames(70); drive(3); toBox()
env.compound = 'M'; env.car.compoundIndex = 1
newTyres()
check('S13: komunikat o limicie', drawnHas('LIMIT KOMPLETÓW OPON M'))
env.car.speedKmh = 10; local b1 = env.brakes; frames(5)
check('S13: nie wyjedzie', env.brakes > b1)
env.car.speedKmh = 0

---------------------------------------------------------------- S8: baza niedostępna
for k in pairs(DB) do DB[k] = nil end
DOWN = true
setup(2)
frames(100)
openWindow('FR Racing Rules')
check('S8: okno pokazuje błąd bazy', drawnHas('Baza: błąd'))
DOWN = false
frames(60)
check('S8: po powrocie bazy dane zapisane', dbRec() ~= nil)

---------------------------------------------------------------- S9: brak klucza bazy / zły klucz
setup(2, { STORE_KEY = '' })
frames(20)
openWindow('FR Racing Rules')
check('S9: informacja o braku klucza', drawnHas('Baza: brak klucza') and drawnHas('STORE_KEY'))
check('S9: bez klucza brak zapytań', (env.requests or 0) == 0)
setup(2, { STORE_KEY = 'zly' })
frames(20)
openWindow('FR Racing Rules')
check('S9: zły klucz rozpoznany', drawnHas('Baza: zły klucz'))
local reqs = env.requests
frames(300) -- 30 s
check('S9: przy złym kluczu bez ciągłych ponowień', env.requests == reqs)
check('S9: domyślny adres bazy autora', (function()
  FRR_TEST = true; local LL = dofile('fr_racing_rules.lua'); FRR_TEST = nil
  return LL.readConfig(nil).STORE_URL == 'https://frr.zepansrpl.workers.dev'
end)())

---------------------------------------------------------------- S12: panel admina odświeża się tylko przy otwarciu
setup(2)
frames(70)
env.lists = 0
for _ = 1, 400 do openWindow('FR Racing Rules – admin'); frame(100) end -- 40 s otwarty
check('S12: jedno zapytanie przy otwarciu', env.lists == 1)
frames(50)                                                                  -- zamknięty 5 s
openWindow('FR Racing Rules – admin')
check('S12: ponowne otwarcie = odświeżenie', env.lists == 2)
env.buttons = { ['Odśwież'] = true }; openWindow('FR Racing Rules – admin'); env.buttons = {}
check('S12: przycisk Odśwież', env.lists == 3)
check('S12: panel pokazuje kierowcę', drawnHas('Kierowca'))

---------------------------------------------------------------- S10: dołączenie w trakcie wyścigu
DB['weekend-1/7656'] = quali
setup(3, nil, { COMPOUND = 0, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -12, FRONT_BIAS = 63 })
env.sim.timeToSessionStart, env.sim.currentSessionTime = 0, 600000 -- 10 min po starcie
env.car.isInPit, env.car.isInPitlane, env.car.speedKmh = false, false, 150
frames(80)
check('S10: późne dołączenie bez przeniesienia do alei', env.teleports == 0 and #env.chats == 0)

---------------------------------------------------------------- S11: zjazd do boksu w wyścigu nie zmienia kwalifikacji
DB['weekend-1/7656'] = quali
setup(3)
env.car.isInPit, env.car.isInPitlane = false, false
frames(320)
drive(5); toBox(); frames(60)
local after = L.jsonDecode(DB['weekend-1/7656'])
check('S11: stan parc fermé z kwalifikacji bez zmian', math.abs(L.parcFermeSet(after).km[1] - 7) < 0.01)
newTyres(); drive(2); toBox(); frames(60)
after = L.jsonDecode(DB['weekend-1/7656'])
check('S11: nowy komplet w wyścigu zapisany', #after.sets == 3 and after.sets[3].ses == 'R')

---------------------------------------------------------------- S14: rozłączenie w kwalifikacjach
for k in pairs(DB) do DB[k] = nil end
setup(2, { TYRE_SETS = 2 })
frames(70); drive(3); toBox(); newTyres(); drive(4); frames(60)
local t14, w14 = env.sim.currentSessionTime, WALL
setup(2, { TYRE_SETS = 2 }); WALL = w14                   -- wraca do tej samej sesji: gra daje nowe opony
env.sim.currentSessionTime = t14
env.car.isInPit, env.car.isInPitlane = true, true
frames(20)
check('S14: przywrócony komplet #2 (4 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 4) < 0.01)
check('S14: komunikat', drawnHas('Przywrócono komplet #2'))
newTyres()                                                 -- gra znowu daje nowe opony w boksie
check('S14: po zerowaniu przez grę nadal #2 (4 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 4) < 0.01)
frames(60)
check('S14: nowy komplet nie policzony', #L.jsonDecode(dbRec()).sets == 2)
setup(2, { TYRE_SETS = 2 })                                -- nowa sesja (inny start): bez przywracania
frames(20)
check('S14: nowa sesja bez przywracania', not drawnHas('Przywrócono'))

---------------------------------------------------------------- S15: rozłączenie w wyścigu po pitstopie
DB['weekend-1/7656'] = quali
setup(3)
env.car.isInPit, env.car.isInPitlane = false, false
frames(320); drive(5); toBox(); newTyres(); drive(3); frames(60)
local t15, w15 = env.sim.currentSessionTime, WALL
setup(3); WALL = w15
env.sim.timeToSessionStart, env.sim.currentSessionTime = 0, t15
env.car.isInPit, env.car.isInPitlane = true, true
frames(20)
check('S15: przywrócony komplet z wyścigu (3 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 3) < 0.01)
check('S15: bez kary po powrocie', env.teleports == 0 and #env.chats == 0)

---------------------------------------------------------------- S16: deszcz
DB['weekend-1/7656'] = quali                               -- kwalifikacje na S
setup(3, nil, { COMPOUND = 3, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -17, FRONT_BIAS = 63 }, 'W')
env.sim.rainIntensity = 0.4
env.car.isInPit, env.car.isInPitlane = false, false
frames(20)
check('S16: pada – bez ostrzeżenia o mieszance i setupie', not drawnHas('mieszankę S') and not drawnHas('SETUP INNY'))
check('S16: pada – deszczowe bez opon z kwalifikacji', env.car.wheels[0].tyreVirtualKM < 0.01)
frames(300)
check('S16: pada – start z pola', env.teleports == 0)
DB['weekend-1/7656'] = quali
setup(3, nil, { COMPOUND = 3, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -17, FRONT_BIAS = 63 }, 'W')
env.car.isInPit, env.car.isInPitlane = false, false
frames(320)
check('S16: sucho na deszczowych = start z alei', env.teleports == 1)
for k in pairs(DB) do DB[k] = nil end
setup(2, { TYRE_SETS = 1 }, nil, 'W')
frames(70); drive(2); toBox(); newTyres(); frames(5)
check('S16: deszczowe poza limitem', not drawnHas('Limit nowych') and env.car.wheels[0].tyreVirtualKM < 0.01)

---------------------------------------------------------------- S17: panel w boksie, klawisze, zwrot nieużytego kompletu
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS = 2 })
frames(70); drive(5); toBox(); frames(60)
setup(2, { TYRE_SETS = 2 })                                -- kwalifikacje: gra daje nowy komplet #2
frames(70)
env.windows = 0; frame()
check('S17: panel w boksie', env.windows == 1 and drawnHas('Twoje komplety opon') and drawnHas('powered by FR MODS'))
check('S17: % zostało w panelu', drawnHas('83%'))
env.buttons = { frrfit1 = true }; frame(); env.buttons = {}
check('S17: kliknięcie w panelu zakłada #1 (5 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 5) < 0.01)
frames(60)
check('S17: nieużyty komplet z początku sesji oddany', #L.jsonDecode(dbRec()).sets == 1)
env.keys['FR Racing Rules/Previous tyre set'] = true; frame()
check('S17: klawisz [ = nowy komplet', env.car.wheels[0].tyreVirtualKM < 0.01)
env.keys['FR Racing Rules/Previous tyre set'] = true; frame()
env.keys['FR Racing Rules/Next tyre set'] = true; frame()
env.keys['FR Racing Rules/Next tyre set'] = true; frame()
frames(60)
check('S17: przeskakiwanie klawiszami nie zużywa kompletów', #L.jsonDecode(dbRec()).sets == 1
  and math.abs(env.car.wheels[0].tyreVirtualKM - 5) < 0.01)
drive(1); env.lapCb(0, 90000, true); toBox()
check('S17: gwiazdka „na wyścig”', drawnHas('★ na wyścig'))
drive(1)
env.windows = 0; frame()
check('S17: na torze bez panelu', env.windows == 0)

---------------------------------------------------------------- S18: wybór kompletu na pitstop w wyścigu
DB['weekend-1/7656'] = (function()
  local r = L.jsonDecode(quali)
  r.sets[#r.sets + 1] = { id = 3, c = 'M', ci = 1, ses = 'P', km = { 2, 2, 2, 2 }, ret = { 2, 2, 2, 2 },
    rw = { 0.07, 0.07, 0.07, 0.07 } }
  return L.jsonEncode(r)
end)()
setup(3, { TYRE_SETS = 3 })
env.car.isInPit, env.car.isInPitlane = false, false
frames(320); drive(4)
env.keys['FR Racing Rules/Next tyre set'] = true; frame()
check('S18: pasek wyboru na pitstop', drawnHas('KOMPLET NA NASTĘPNY PITSTOP'))
env.pitMenu = { { type = 'compound', value = 0, values = { 0 } } }
local guard = 0
while not drawnHas('Menu pitstopu') and guard < 5 do
  env.keys['FR Racing Rules/Next tyre set'] = true; frame(); guard = guard + 1
end
check('S18: ostrzeżenie: w menu pitstopu inna mieszanka niż wybrany M #3', drawnHas('Menu pitstopu: S') and drawnHas('M #3'))
env.pitMenu = { { type = 'compound', value = 1, values = { 1 } } }
frame()
check('S18: po zmianie menu pitstopu ostrzeżenie znika', not drawnHas('Menu pitstopu'))
toBox(); env.compound = 'M'; env.car.compoundIndex = 1; newTyres()
check('S18: na pitstopie założony wybrany M #3 (2 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 2) < 0.01)

---------------------------------------------------------------- S19: setup z kwalifikacji – zapamiętany, tabela, plik, schowek
for k in pairs(DB) do DB[k] = nil end
setup(2)
frames(70); drive(2)
env.tabs = { { name = 'TYRES', modified = true } }
env.lapCb(0, 91000, true); frame()
check('S19: przypomnienie o niezapisanym setupie', drawnHas('niezapisane zmiany'))
toBox(); frames(60)
local r19 = L.jsonDecode(dbRec())
check('S19: setup zapamiętany w bazie', r19.best.ini and r19.best.ini:find('CAMBER_LF', 1, true) ~= nil)
local q19 = dbRec()
DB['weekend-1/7656'] = q19
setup(3, nil, { COMPOUND = 0, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -12, FRONT_BIAS = 63 })
env.car.isInPit, env.car.isInPitlane = false, false
frames(20)
check('S19: na ekranie „masz teraz → ustaw”', drawnHas('CAMBER_LF:  -12  →  -17'))
openWindow('FR Racing Rules')
check('S19: tabela w oknie', drawnHas('Przywróć setup z kwalifikacji') and drawnHas('-12') and drawnHas('-17'))
env.buttons = { ['Zapisz setup z kwalifikacji jako plik'] = true }; openWindow('FR Racing Rules'); env.buttons = {}
openWindow('FR Racing Rules')
check('S19: nieudany zapis pliku – podpowiedź', drawnHas('Nie udało się zapisać pliku'))
env.buttons = { ['Kopiuj setup do schowka'] = true }; openWindow('FR Racing Rules'); env.buttons = {}
openWindow('FR Racing Rules')
check('S19: kopiowanie do schowka', drawnHas('Skopiowano setup'))

---------------------------------------------------------------- S20: panel admina – stan setupu i start z alei
frames(300)
check('S20: start z alei', env.teleports == 1)
frames(60)
env.sim.isAdmin = true
openWindow('FR Racing Rules – admin'); frame(); openWindow('FR Racing Rules – admin')
check('S20: admin widzi start z alei', drawnHas('setup: start z alei') and drawnHas('Start z alei: Kierowca'))

print(string.format('symulacja: pass=%d fail=%d', pass, fail))
os.exit(fail == 0 and 0 or 1)
