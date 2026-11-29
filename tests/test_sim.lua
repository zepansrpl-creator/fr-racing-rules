-- Symulacja weekendu FR Racing Rules na atrapie API CSP (luajit tests/test_sim.lua)
local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1 else fail = fail + 1; print('FAIL: ' .. name) end
end

-- proste typy CSP
function vec2(x, y) return { x = x or 0, y = y or 0 } end
function rgbm(r, g, b, m) return { r = r, g = g, b = b, mult = m } end

local DB = {}          -- baza „w chmurze” (przetrwa restart serwera)
local DOWN = false     -- baza niedostępna
local env

local function wheels(km)
  local w = {}
  for i = 0, 3 do w[i] = { tyreVirtualKM = km or 0 } end
  return w
end

local function setup(sessionType, serverCfg, setupValues, compound)
  env = {
    sim = { raceSessionType = sessionType, currentSessionIndex = sessionType, time = 0, isAdmin = false,
      timeToSessionStart = sessionType == 3 and 30000 or 0, currentSessionTime = sessionType == 3 and -30000 or 1000,
      windowWidth = 1920, windowHeight = 1080 },
    car = { wheels = wheels(0), isInPit = true, isInPitlane = true, speedKmh = 0, compoundIndex = 0 },
    compound = compound or 'S',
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
    getTyresName = function() return env.compound end,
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
    Icons = {}, OnlineExtraFlags = { Tool = 2 }, WindowFlags = { None = 0 },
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

---------------------------------------------------------------- S6: limit kompletów
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS = 2 })
frames(70)
drive(5); toBox()
newTyres()            -- 2. komplet (ostatni)
drive(2); toBox()
newTyres()            -- 3. komplet: ponad limit
check('S6: komunikat o limicie', drawnHas('LIMIT KOMPLETÓW OPON'))
env.car.speedKmh = 10; local b0 = env.brakes; frames(5)
check('S6: nie wyjedzie na nowym komplecie', env.brakes > b0)
env.car.speedKmh = 0
openWindow('FR Racing Rules')
check('S6: okno pokazuje komplety', drawnHas('#1 S') and drawnHas('#2 S'))
env.buttons = { ['Załóż##1'] = true }; openWindow('FR Racing Rules'); env.buttons = {}
frames(5)
check('S6: założony używany komplet (5 km)', math.abs(env.car.wheels[0].tyreVirtualKM - 5) < 0.01)
check('S6: limit już nie blokuje', not drawnHas('LIMIT KOMPLETÓW OPON'))
frames(60)
check('S6: dalej tylko 2 komplety', #L.jsonDecode(dbRec()).sets == 2)

---------------------------------------------------------------- S7: limit na mieszankę i zakres sesji
for k in pairs(DB) do DB[k] = nil end
setup(1, { TYRE_SETS_COMPOUNDS = 'S:1', TYRE_SETS_SCOPE = 'SESSION' })
frames(70); drive(3); toBox(); newTyres()
check('S7: limit miękkich osiągnięty w treningu', drawnHas('LIMIT KOMPLETÓW OPON S'))
setup(2, { TYRE_SETS_COMPOUNDS = 'S:1', TYRE_SETS_SCOPE = 'SESSION' }) -- restart na kwalifikacje
frames(70)
check('S7: w kwalifikacjach nowa pula (zakres sesji)', not drawnHas('LIMIT KOMPLETÓW OPON'))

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

print(string.format('symulacja: pass=%d fail=%d', pass, fail))
os.exit(fail == 0 and 0 or 1)
