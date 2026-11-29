-- FR Racing Rules
-- Parc fermé, blokada setupu z kwalifikacji i limit kompletów opon dla serwerów Assetto Corsa (skrypt online CSP).
-- Parc fermé, qualifying setup lock and tyre set limits for Assetto Corsa servers (CSP online script).
--
-- (c) 2026 Maciej Szczepaniak. All rights reserved. Free to use; changing, re-hosting or selling
-- requires the author's written permission. See LICENSE: github.com/zepansrpl-creator/fr-racing-rules
-- Konfiguracja: sekcja [FR_RACING_RULES] w CSP Extra Options serwera (patrz README.md).

local VERSION = '0.2.0'

-------------------------------------------------------------------------------
-- 1. Czysta logika (testowana poza grą)
-------------------------------------------------------------------------------

local L = {}
L.VERSION = VERSION

L.DEFAULTS = {
  LANGUAGE = 'EN',             -- EN albo PL (kierowca może przełączyć u siebie)
  STORE_URL = 'https://frr.zepansrpl.workers.dev', -- adres bazy (wspólna baza autora albo własny Worker)
  STORE_KEY = '',              -- klucz serwera do bazy (od autora albo FRR_KEY własnego Workera)
  EVENT_ID = '',               -- nazwa weekendu, taka sama w treningu, kwalifikacjach i wyścigu
  PARC_FERME = 1,              -- 1: start wyścigu na oponach z kwalifikacji
  SETUP_LOCK = 1,              -- 1: w wyścigu setup z kwalifikacji
  SETUP_FREE = 'FUEL,PRESSURE_*,FRONT_BIAS', -- pozycje setupu, które wolno zmienić
  TYRE_SETS = 0,               -- limit wszystkich kompletów (0 = bez limitu)
  TYRE_SETS_COMPOUNDS = '',    -- limity na mieszanki, np. S:3,M:2,H:2 (puste = bez)
  TYRE_SETS_SCOPE = 'WEEKEND', -- WEEKEND (cały weekend) albo SESSION (każda sesja osobno)
  CHAT_PREFIX = 'FRR>',
}

-- Typy sesji (jak ac.SessionType)
L.SES = { PRACTICE = 1, QUALIFY = 2, RACE = 3 }
L.SES_CODE = { [1] = 'P', [2] = 'Q', [3] = 'R' }

function L.trim(s) return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

function L.split(s, sep)
  local out = {}
  for part in (tostring(s or '') .. sep):gmatch('(.-)' .. sep) do
    part = L.trim(part)
    if part ~= '' then out[#out + 1] = part end
  end
  return out
end

-- Czy pozycja setupu jest wolna (wzorce z * na końcu, bez rozróżniania wielkości liter).
function L.isFree(name, patterns)
  name = tostring(name):upper()
  for _, p in ipairs(patterns) do
    p = p:upper()
    if p:sub(-1) == '*' then
      if name:sub(1, #p - 1) == p:sub(1, -2) then return true end
    elseif name == p then
      return true
    end
  end
  return false
end

-- Różnice setupu: lista nazw zablokowanych pozycji, które różnią się od wzorca z kwalifikacji.
function L.setupDiff(ref, cur, patterns)
  local diff = {}
  if not ref or not cur then return diff end
  for name, v in pairs(ref) do
    if not L.isFree(name, patterns) and cur[name] ~= nil and cur[name] ~= v then diff[#diff + 1] = name end
  end
  table.sort(diff)
  return diff
end

-- Limity mieszanek z tekstu „S:3,M:2”.
function L.parseCompoundLimits(s)
  local out = {}
  for _, part in ipairs(L.split(s, ',')) do
    local k, v = part:match('^([^:]+):%s*(%d+)$')
    if k then out[L.trim(k):upper()] = tonumber(v) end
  end
  return out
end

-- Komplety liczone do limitu (zakres WEEKEND albo SESSION = tylko ta sama sesja).
function L.countedSets(sets, cfg, sesCode)
  local out = {}
  for _, s in ipairs(sets or {}) do
    if cfg.TYRE_SETS_SCOPE ~= 'SESSION' or s.ses == sesCode then out[#out + 1] = s end
  end
  return out
end

-- Ile nowych kompletów zostało: łącznie (nil = bez limitu) i dla mieszanki (nil = bez limitu).
function L.setsLeft(sets, cfg, sesCode, compound)
  local counted = L.countedSets(sets, cfg, sesCode)
  local total = nil
  if cfg.TYRE_SETS > 0 then total = cfg.TYRE_SETS - #counted end
  local limits = L.parseCompoundLimits(cfg.TYRE_SETS_COMPOUNDS)
  local per = nil
  local lim = compound and limits[tostring(compound):upper()]
  if lim then
    local n = 0
    for _, s in ipairs(counted) do if tostring(s.c):upper() == tostring(compound):upper() then n = n + 1 end end
    per = lim - n
  end
  return total, per
end

-- Czy wolno założyć nowy komplet tej mieszanki.
function L.newSetAllowed(sets, cfg, sesCode, compound)
  local total, per = L.setsLeft(sets, cfg, sesCode, compound)
  if total and total <= 0 then return false end
  if per and per <= 0 then return false end
  return true
end

-- Nowe opony: przebieg którejś opony spadł wyraźnie (wymiana w boksie).
function L.tyresReset(prevKm, curKm)
  if not prevKm or not curKm then return false end
  for i = 1, 4 do
    if (prevKm[i] or 0) - (curKm[i] or 0) > 0.3 and (curKm[i] or 0) < 0.2 then return true end
  end
  return false
end

-- Lepsze okrążenie w kwalifikacjach?
function L.isBetterLap(best, lapMs, valid)
  if not valid or not lapMs or lapMs <= 0 then return false end
  return not best or not best.ms or lapMs < best.ms
end

-- Stan opon do parc fermé: komplet z najlepszym okrążeniem, przebieg z powrotu do boksu
-- (jeśli kierowca nie wrócił do boksu, przebieg aktualny).
function L.parcFermeSet(record)
  if not record or not record.best or not record.best.set then return nil end
  for _, s in ipairs(record.sets or {}) do
    if s.id == record.best.set then
      return { c = s.c, km = s.ret or s.km, id = s.id }
    end
  end
  return nil
end

-- Używane komplety danej mieszanki (do wyboru po wyczerpaniu limitu), od najmniej zużytego.
function L.usedSetsFor(sets, compound, excludeId)
  local out = {}
  for _, s in ipairs(sets or {}) do
    if tostring(s.c):upper() == tostring(compound):upper() and s.id ~= excludeId then out[#out + 1] = s end
  end
  table.sort(out, function(a, b)
    local ka, kb = 0, 0
    for i = 1, 4 do ka = ka + ((a.ret or a.km)[i] or 0); kb = kb + ((b.ret or b.km)[i] or 0) end
    return ka < kb
  end)
  return out
end

function L.avgKm(km)
  if not km then return 0 end
  return ((km[1] or 0) + (km[2] or 0) + (km[3] or 0) + (km[4] or 0)) / 4
end

-- Minimalny JSON (bez zależności od CSP – testowalny).
local function jsonEscape(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == '\\' then return '\\\\'
    elseif c == '\n' then return '\\n' else return string.format('\\u%04x', c:byte()) end
  end) .. '"'
end

function L.jsonEncode(v)
  local t = type(v)
  if t == 'nil' then return 'null'
  elseif t == 'boolean' then return v and 'true' or 'false'
  elseif t == 'number' then
    if v ~= v or v == math.huge or v == -math.huge then return '0' end
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format('%d', v) end
    return string.format('%.4f', v)
  elseif t == 'string' then return jsonEscape(v)
  elseif t == 'table' then
    if #v > 0 or next(v) == nil then
      local parts = {}
      for i = 1, #v do parts[i] = L.jsonEncode(v[i]) end
      return '[' .. table.concat(parts, ',') .. ']'
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = jsonEscape(k) .. ':' .. L.jsonEncode(v[k]) end
    return '{' .. table.concat(parts, ',') .. '}'
  end
  return 'null'
end

function L.jsonDecode(s)
  local pos = 1
  local function ws() pos = s:find('[^%s]', pos) or #s + 1 end
  local value
  local function str()
    local out = {}
    pos = pos + 1
    while true do
      local c = s:sub(pos, pos)
      if c == '' then error('json: string') end
      if c == '"' then pos = pos + 1 break end
      if c == '\\' then
        local n = s:sub(pos + 1, pos + 1)
        if n == 'u' then
          local code = tonumber(s:sub(pos + 2, pos + 5), 16) or 63
          if code < 128 then out[#out + 1] = string.char(code)
          elseif code < 2048 then
            out[#out + 1] = string.char(192 + math.floor(code / 64), 128 + code % 64)
          else
            out[#out + 1] = string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64)
          end
          pos = pos + 6
        else
          local map = { n = '\n', t = '\t', r = '\r', b = '\b', f = '\f' }
          out[#out + 1] = map[n] or n
          pos = pos + 2
        end
      else
        out[#out + 1] = c
        pos = pos + 1
      end
    end
    return table.concat(out)
  end
  value = function()
    ws()
    local c = s:sub(pos, pos)
    if c == '{' then
      local obj = {}
      pos = pos + 1; ws()
      if s:sub(pos, pos) == '}' then pos = pos + 1 return obj end
      while true do
        ws()
        local k = str()
        ws(); pos = pos + 1 -- :
        obj[k] = value()
        ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == '}' then return obj end
      end
    elseif c == '[' then
      local arr = {}
      pos = pos + 1; ws()
      if s:sub(pos, pos) == ']' then pos = pos + 1 return arr end
      while true do
        arr[#arr + 1] = value()
        ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == ']' then return arr end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == 'true' then pos = pos + 4 return true
    elseif s:sub(pos, pos + 4) == 'false' then pos = pos + 5 return false
    elseif s:sub(pos, pos + 3) == 'null' then pos = pos + 4 return nil
    else
      local num = s:match('^-?%d+%.?%d*[eE]?[-+]?%d*', pos)
      if not num or num == '' then error('json: value at ' .. pos) end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local ok, res = pcall(value)
  if ok then return res end
  return nil
end

-- Bezpieczna nazwa do adresu (litery, cyfry, - _ .).
function L.slug(s)
  s = tostring(s or ''):lower():gsub('[^%w%-_%.]+', '-'):gsub('%-+', '-'):gsub('^%-', ''):gsub('%-$', '')
  if s == '' then s = 'event' end
  return s:sub(1, 80)
end

-- Identyfikator weekendu: z konfiguracji albo nazwa serwera + tor + data.
function L.eventId(cfg, serverName, track, dateStr)
  if L.trim(cfg.EVENT_ID) ~= '' then return L.slug(cfg.EVENT_ID) end
  return L.slug(tostring(serverName) .. '-' .. tostring(track) .. '-' .. tostring(dateStr))
end

-- Czy baza jest skonfigurowana (adres i klucz).
function L.storeConfigured(cfg)
  return cfg.STORE_URL ~= '' and L.trim(cfg.STORE_KEY) ~= ''
end

function L.readConfig(getter)
  local cfg = {}
  for k, v in pairs(L.DEFAULTS) do
    local val = getter and getter(k, v)
    if val == nil then val = v end
    if type(v) == 'number' then val = tonumber(val) or v end
    if type(v) == 'string' then val = tostring(val) end
    cfg[k] = val
  end
  cfg.LANGUAGE = string.upper(cfg.LANGUAGE) == 'PL' and 'PL' or 'EN'
  cfg.TYRE_SETS_SCOPE = string.upper(cfg.TYRE_SETS_SCOPE) == 'SESSION' and 'SESSION' or 'WEEKEND'
  cfg.TYRE_SETS = math.max(0, math.floor(cfg.TYRE_SETS))
  cfg.STORE_URL = L.trim(cfg.STORE_URL):gsub('/+$', '')
  cfg.FREE = L.split(cfg.SETUP_FREE, ',')
  return cfg
end

L.TEXT = {
  PL = {
    setupBad = 'SETUP INNY NIŻ W KWALIFIKACJACH',
    setupBadInfo = 'Próbujesz użyć setupu innego niż w kwalifikacjach. '
      .. 'Jeżeli to zrobisz, będziesz musiał wystartować z pit lane.',
    setupBadList = 'Zmienione: %s',
    setupPit = 'Setup inny niż w kwalifikacjach – start z alei serwisowej',
    chatSetupPit = '%s %s: setup inny niż w kwalifikacjach → start z alei',
    pfApplied = 'Parc fermé: opony z kwalifikacji (%s, %.1f km)',
    pfNone = 'Brak czasu z kwalifikacji – nowe opony',
    pfWrongCompound = 'Parc fermé: załóż mieszankę %s (z kwalifikacji)',
    storeOff = 'Brak klucza bazy (STORE_KEY) – zasady weekendu nie działają',
    storeBadKeyInfo = 'Baza odrzuciła klucz (STORE_KEY) – sprawdź klucz w konfiguracji serwera',
    storeErr = 'Brak połączenia z bazą FR Racing Rules – ponawiam',
    newSet = 'Nowy komplet opon %s · zostało: %s',
    limitReached = 'LIMIT KOMPLETÓW OPON %s – wybierz używany komplet w oknie „FR Racing Rules”',
    limitHold = 'Nie możesz wyjechać na nowym komplecie ponad limit',
    noUsed = 'Brak używanych kompletów %s – zmień mieszankę w boksie',
    chosen = 'Założono używany komplet %s (%.1f km)',
    unlimited = 'bez limitu',
    leftFmt = '%d',
    winTitle = 'FR Racing Rules',
    adminTitle = 'FR Racing Rules – admin',
    event = 'Weekend: %s',
    store = 'Baza: %s',
    storeOk = 'połączono', storeWait = 'łączenie…', storeNone = 'brak klucza', storeFail = 'błąd', storeBadKey = 'zły klucz',
    session = 'Sesja: %s',
    sesNames = { [1] = 'trening', [2] = 'kwalifikacje', [3] = 'wyścig' },
    best = 'Najlepsze okrążenie: %s na %s',
    noBest = 'Brak czasu w kwalifikacjach',
    sets = 'Komplety opon',
    setRow = '#%d %s – %.1f km (%s)',
    fit = 'Załóż',
    fitOnlyBox = 'Używany komplet założysz, stojąc w swoim boksie.',
    current = 'założony',
    left = 'Zostało nowych kompletów: %s',
    setupState = 'Setup: %s',
    setupOk = 'zgodny z kwalifikacjami', setupBadShort = 'inny niż w kwalifikacjach', setupNoRef = 'bez blokady',
    drivers = 'Kierowcy (%d)',
    refresh = 'Odśwież',
    drvRow = '%s – %s, opony %s %.1f km, kompletów: %d',
    lang = 'Język: %s',
  },
  EN = {
    setupBad = 'SETUP DIFFERENT FROM QUALIFYING',
    setupBadInfo = 'You are trying to use a setup different from qualifying. '
      .. 'If you do, you will have to start from the pit lane.',
    setupBadList = 'Changed: %s',
    setupPit = 'Setup different from qualifying – pit lane start',
    chatSetupPit = '%s %s: setup different from qualifying → pit lane start',
    pfApplied = 'Parc fermé: qualifying tyres (%s, %.1f km)',
    pfNone = 'No qualifying time – new tyres',
    pfWrongCompound = 'Parc fermé: fit the %s compound (from qualifying)',
    storeOff = 'No database key (STORE_KEY) – weekend rules are off',
    storeBadKeyInfo = 'The database rejected the key (STORE_KEY) – check the key in the server config',
    storeErr = 'No connection to the FR Racing Rules database – retrying',
    newSet = 'New tyre set %s · left: %s',
    limitReached = 'TYRE SET LIMIT %s – choose a used set in the “FR Racing Rules” window',
    limitHold = 'You cannot go out on a new set over the limit',
    noUsed = 'No used %s sets – change the compound in the pits',
    chosen = 'Used set %s fitted (%.1f km)',
    unlimited = 'unlimited',
    leftFmt = '%d',
    winTitle = 'FR Racing Rules',
    adminTitle = 'FR Racing Rules – admin',
    event = 'Weekend: %s',
    store = 'Database: %s',
    storeOk = 'connected', storeWait = 'connecting…', storeNone = 'no key', storeFail = 'error', storeBadKey = 'wrong key',
    session = 'Session: %s',
    sesNames = { [1] = 'practice', [2] = 'qualifying', [3] = 'race' },
    best = 'Best lap: %s on %s',
    noBest = 'No qualifying time',
    sets = 'Tyre sets',
    setRow = '#%d %s – %.1f km (%s)',
    fit = 'Fit',
    fitOnlyBox = 'You can fit a used set while stopped in your pit box.',
    current = 'fitted',
    left = 'New sets left: %s',
    setupState = 'Setup: %s',
    setupOk = 'same as qualifying', setupBadShort = 'different from qualifying', setupNoRef = 'not locked',
    drivers = 'Drivers (%d)',
    refresh = 'Refresh',
    drvRow = '%s – %s, tyres %s %.1f km, sets: %d',
    lang = 'Language: %s',
  },
}

function L.text(lang, key)
  local t = L.TEXT[lang] or L.TEXT.EN
  local v = t[key]
  if v == nil then v = L.TEXT.EN[key] end
  if v == nil then return key end
  return v
end

function L.formatLap(ms)
  if not ms or ms <= 0 then return '-' end
  return string.format('%d:%06.3f', math.floor(ms / 60000), (ms % 60000) / 1000)
end

-- Tekst „zostało” dla kierowcy.
function L.leftText(lang, total, per)
  local parts = {}
  if total then parts[#parts + 1] = tostring(math.max(0, total)) end
  if per then parts[#parts + 1] = tostring(math.max(0, per)) end
  if #parts == 0 then return L.text(lang, 'unlimited') end
  local m = math.huge
  for _, p in ipairs(parts) do m = math.min(m, tonumber(p)) end
  return tostring(m)
end

-- W testach (poza grą) kończymy tutaj i zwracamy logikę.
if FRR_TEST then return L end

-------------------------------------------------------------------------------
-- 2. Część działająca w grze (CSP)
-------------------------------------------------------------------------------

local sim = ac.getSim()
local myCar = ac.getCar(0)
local cfg = L.readConfig(nil)
local lang = cfg.LANGUAGE
local adminByChat = false

local function T(key, ...)
  local s = L.text(lang, key)
  if select('#', ...) > 0 then return string.format(s, ...) end
  return s
end
local function log(msg) ac.log('[FRR] ' .. msg) end
local function chat(msg) pcall(ac.sendChatMessage, msg) end
local function isAdmin() return sim.isAdmin or adminByChat end
local function gameS() return sim.time / 1000 end

-- Komunikaty na ekranie
local note = { text = nil, untilS = 0, col = rgbm(1, 1, 1, 1) }
local function notify(text, seconds, col)
  note.text, note.untilS, note.col = text, gameS() + (seconds or 5), col or rgbm(1, 1, 1, 1)
  log(text)
end

-- Stan
local rec = nil              -- dane kierowcy z bazy: {name, car, sets={...}, best={set, ms, setup, ses}}
local store = { state = 'none', loadedFor = nil, dirty = false, lastPut = -100, lastTry = -100 }
local sesType, sesCode, sesIndex = 0, '?', -1
local cur = nil              -- aktualny komplet (tabela z rec.sets)
local prevKm = nil
local ignoreResetUntil = 0   -- po naszym ustawieniu opon ignorujemy „wymianę”
local pendingNew = nil       -- nowy komplet ponad limit: kierowca musi wybrać używany
local race = { applied = false, pitStart = false, setupDiff = {}, startHandled = false }
local adminList = { at = -100, items = {}, state = 'none', lastDraw = -100 }

local function mySteam()
  local ok, id = pcall(ac.getUserSteamID)
  if ok and id and id ~= '' then return tostring(id) end
  return L.slug(ac.getDriverName(0) or 'driver')
end

local function eventId()
  local server = ''
  pcall(function() server = ac.getServerName() or '' end)
  local track = ''
  pcall(function() track = ac.getTrackID() or '' end)
  return L.eventId(cfg, server, track, os.date('!%Y-%m-%d'))
end

local function kmNow()
  local w = myCar.wheels
  return { w[0].tyreVirtualKM or 0, w[1].tyreVirtualKM or 0, w[2].tyreVirtualKM or 0, w[3].tyreVirtualKM or 0 }
end

local function compoundNow()
  local ok, name = pcall(ac.getTyresName, 0, -1)
  return ok and name or tostring(myCar.compoundIndex)
end

local function setupNow()
  local ok, list = pcall(ac.getSetupSpinners)
  if not ok or not list then return nil end
  local out = {}
  for _, s in ipairs(list) do out[s.name] = s.value end
  return out
end

local function applyKm(km)
  ignoreResetUntil = gameS() + 2
  for i = 0, 3 do pcall(physics.setTyresVirtualKM, 0, i, km[i + 1] or 0) end
  prevKm = { km[1], km[2], km[3], km[4] }
end

-- Baza danych -------------------------------------------------------------------

local function storeBase()
  return cfg.STORE_URL .. '/v1/' .. eventId()
end

local function headers()
  return { ['Content-Type'] = 'application/json', ['X-FRR-Key'] = cfg.STORE_KEY }
end

local function saveRecord()
  if not L.storeConfigured(cfg) or not rec then return end
  store.lastPut = gameS()
  store.dirty = false
  rec.name = ac.getDriverName(0)
  rec.car = ac.getCarID(0)
  local body = L.jsonEncode(rec)
  web.request('PUT', storeBase() .. '/' .. mySteam(), headers(), body, function(err, res)
    if err or not res or (res.status or 0) >= 300 then
      store.dirty = true
      store.state = (res and res.status == 403) and 'badkey' or 'fail'
      log('zapis nieudany: ' .. tostring(err or (res and res.status)))
    else
      store.state = 'ok'
    end
  end)
end

local function markDirty() store.dirty = true end

local onRecordLoaded -- niżej

local function loadRecord()
  if not L.storeConfigured(cfg) then store.state = 'none' return end
  store.lastTry = gameS()
  store.state = store.state == 'ok' and 'ok' or 'wait'
  local key = eventId() .. '/' .. mySteam() .. '#' .. sesIndex
  web.request('GET', storeBase() .. '/' .. mySteam(), headers(), nil, function(err, res)
    if err or not res then store.state = 'fail' return end
    if res.status == 403 then store.state = 'badkey' return end
    if res.status == 404 then
      rec = rec or { sets = {} }
    elseif res.status and res.status < 300 then
      rec = L.jsonDecode(res.body or '') or { sets = {} }
      rec.sets = rec.sets or {}
    else
      store.state = 'fail'
      return
    end
    store.state = 'ok'
    store.loadedFor = key
    onRecordLoaded()
  end)
end

local function loadAdminList()
  if not L.storeConfigured(cfg) then return end
  adminList.at = gameS()
  adminList.state = 'wait'
  web.request('GET', storeBase(), headers(), nil, function(err, res)
    if err or not res or (res.status or 0) >= 300 then adminList.state = 'fail' return end
    adminList.items = L.jsonDecode(res.body or '') or {}
    adminList.state = 'ok'
  end)
end

-- Komplety opon -------------------------------------------------------------------

local function nextSetId()
  local m = 0
  for _, s in ipairs(rec.sets) do m = math.max(m, s.id or 0) end
  return m + 1
end

local function setsLeftText(compound)
  local total, per = L.setsLeft(rec.sets, cfg, sesCode, compound)
  return L.leftText(lang, total, per)
end

-- Kierowca dostał nowe opony (start sesji albo wymiana w boksie).
local function onNewTyres(km)
  if not rec then return end
  local c = compoundNow()
  if L.newSetAllowed(rec.sets, cfg, sesCode, c) then
    cur = { id = nextSetId(), c = c, km = km, ret = km, ses = sesCode }
    rec.sets[#rec.sets + 1] = cur
    pendingNew = nil
    notify(T('newSet', c, setsLeftText(c)), 6, rgbm(0.6, 1, 0.6, 1))
    markDirty()
  else
    -- ponad limit: na tych oponach nie wyjedzie, musi wybrać używany komplet
    pendingNew = { c = c }
    cur = nil
    notify(T('limitReached', c), 10, rgbm(1, 0.6, 0.2, 1))
  end
end

local function fitUsedSet(set)
  cur = set
  pendingNew = nil
  applyKm(set.ret or set.km)
  notify(T('chosen', set.c, L.avgKm(set.ret or set.km)), 6, rgbm(0.6, 1, 0.6, 1))
  markDirty()
end

local function trackTyres()
  if not rec then return end
  local km = kmNow()
  if gameS() > ignoreResetUntil and L.tyresReset(prevKm, km) and (myCar.isInPit or myCar.isInPitlane) then
    onNewTyres(km)
  end
  prevKm = km
  if cur then
    cur.km = km
    -- komplet z parc fermé: w wyścigu nie nadpisujemy stanu z kwalifikacji
    local frozen = sesType == L.SES.RACE and rec.best and rec.best.set == cur.id
    if myCar.isInPit and myCar.speedKmh < 1 and not frozen then
      local changed = not cur.ret
      if cur.ret then
        for i = 1, 4 do if math.abs((cur.ret[i] or 0) - km[i]) > 0.05 then changed = true end end
      end
      if changed then cur.ret = km; markDirty() end
    end
  end
  -- nowy komplet ponad limit: trzymaj w boksie
  if pendingNew and (myCar.isInPit or myCar.isInPitlane) then
    if myCar.speedKmh > 2 then notify(T('limitHold'), 3, rgbm(1, 0.4, 0.3, 1)) end
    physics.forceUserBrakesFor(0.1, 1)
  end
end

-- Kwalifikacje: najlepsze okrążenie ----------------------------------------------

pcall(ac.onLapCompleted, 0, function(_, lapTime, valid)
  if sesType ~= L.SES.QUALIFY or not rec or not cur then return end
  if L.isBetterLap(rec.best, lapTime, valid) then
    rec.best = { set = cur.id, ms = lapTime, setup = setupNow(), ses = sesCode, c = cur.c }
    markDirty()
    log('najlepsze okrążenie ' .. L.formatLap(lapTime) .. ' na komplecie #' .. cur.id)
  end
end)

-- Wyścig: parc fermé i blokada setupu -----------------------------------------------

local function raceRef()
  if not rec or not rec.best or rec.best.ses ~= 'Q' then return nil end
  return rec.best
end

local function checkSetup()
  race.setupDiff = {}
  if cfg.SETUP_LOCK ~= 1 then return end
  local ref = raceRef()
  if not ref or not ref.setup then return end
  race.setupDiff = L.setupDiff(ref.setup, setupNow(), cfg.FREE)
end

local function applyParcFerme()
  if cfg.PARC_FERME ~= 1 then return end
  local pf = L.parcFermeSet(rec)
  if not pf then
    if not race.applied then notify(T('pfNone'), 6) end
    race.applied = true
    return
  end
  for _, s in ipairs(rec.sets) do if s.id == pf.id then cur = s end end
  applyKm(pf.km)
  if not race.applied then notify(T('pfApplied', pf.c, L.avgKm(pf.km)), 8, rgbm(0.6, 1, 0.6, 1)) end
  race.applied = true
end

local function preStart()
  return (sim.timeToSessionStart and sim.timeToSessionStart > 0) or sim.currentSessionTime < 0
end

local function updateRace()
  if not rec then return end
  checkSetup()
  local pf = cfg.PARC_FERME == 1 and L.parcFermeSet(rec)
  if preStart() then
    -- przed startem: opony z kwalifikacji (ponawiane, bo gra może je zresetować)
    if pf then
      local km = kmNow()
      for i = 1, 4 do
        if math.abs(km[i] - pf.km[i]) > 0.05 then applyParcFerme() break end
      end
    elseif not race.applied then
      applyParcFerme()
    end
  elseif not race.startHandled then
    race.startHandled = true
    -- dołączył (albo dane przyszły) długo po starcie: bez kar, opony z kwalifikacji tylko w boksie
    if sim.currentSessionTime > 15000 then
      if pf and myCar.isInPit and myCar.speedKmh < 1 then applyParcFerme() end
      race.applied = true
      return
    end
    if pf then applyParcFerme() end
    -- start: setup inny niż w kwalifikacjach albo zła mieszanka = start z alei
    local wrongCompound = pf and compoundNow():upper() ~= tostring(pf.c):upper()
    if (#race.setupDiff > 0 or wrongCompound) and not (myCar.isInPit or myCar.isInPitlane) then
      race.pitStart = true
      pcall(physics.teleportCarTo, 0, ac.SpawnSet.Pits, true)
      if pf then applyKm(pf.km) end
      notify(T('setupPit'), 10, rgbm(1, 0.4, 0.3, 1))
      chat(string.format(T('chatSetupPit'), cfg.CHAT_PREFIX, ac.getDriverName(0)))
    end
  end
end

-- Sesje -----------------------------------------------------------------------------

onRecordLoaded = function()
  if sesType == L.SES.RACE then
    race.applied = false
    -- w wyścigu komplet z kwalifikacji nie jest nowy; bez czasu z kwalifikacji
    -- kierowca dostaje nowe opony bez kary (liczone jako komplet, ale bez sprawdzania limitu)
    if not L.parcFermeSet(rec) then
      local c = compoundNow()
      cur = { id = nextSetId(), c = c, km = kmNow(), ret = kmNow(), ses = sesCode }
      rec.sets[#rec.sets + 1] = cur
      markDirty()
    end
    return
  end
  -- trening/kwalifikacje: opony na starcie sesji to nowy komplet
  if not cur and not pendingNew then onNewTyres(kmNow()) end
end

local function resetSession()
  sesType = sim.raceSessionType or 0
  sesCode = L.SES_CODE[sesType] or '?'
  sesIndex = sim.currentSessionIndex or 0
  cur, pendingNew, prevKm = nil, nil, kmNow()
  race = { applied = false, pitStart = false, setupDiff = {}, startHandled = false }
  store.loadedFor = nil
  rec = nil
end

ac.onOnlineWelcome(function(_, config)
  cfg = L.readConfig(function(k, v) return config:get('FR_RACING_RULES', k, v) end)
  lang = cfg.LANGUAGE
  log('v' .. VERSION .. ' loaded, event ' .. eventId())
end)

ac.onSessionStart(function()
  if rec and store.dirty then saveRecord() end
  resetSession()
end)

pcall(ac.onTyresSetChange, 0, function()
  -- zmiana mieszanki w boksie zeruje przebieg – wykrywa to trackTyres(); tu tylko odświeżamy
  prevKm = prevKm or kmNow()
end)

ac.onChatMessage(function(message, senderCarIndex)
  local msg = tostring(message or '')
  if senderCarIndex == -1 and msg:lower():find('you are now admin', 1, true) then
    adminByChat = true
    pcall(ac.checkAdminPrivileges)
  end
  return false
end)
pcall(ac.checkAdminPrivileges)

-- Pętla główna ------------------------------------------------------------------------

function script.update()
  if sim.currentSessionIndex ~= sesIndex then
    if rec and store.dirty then saveRecord() end
    resetSession()
  end
  if not L.storeConfigured(cfg) then store.state = 'none' return end
  if not rec then
    -- ponawianie: co 5 s, a przy złym kluczu co minutę
    if gameS() - store.lastTry > (store.state == 'badkey' and 60 or 5) then loadRecord() end
    return
  end
  if sesType == L.SES.RACE then
    updateRace()
  elseif sesType == L.SES.PRACTICE or sesType == L.SES.QUALIFY then
    trackTyres()
  end
  if sesType == L.SES.RACE and race.applied and not preStart() then trackTyres() end
  -- zapis: najwyżej co 5 s, gdy coś się zmieniło
  if store.dirty and gameS() - store.lastPut > 5 then saveRecord() end
end

-- Ekran ----------------------------------------------------------------------------------

local function drawCentered(text, y, size, col)
  local sz = ui.measureDWriteText(text, size)
  local x = (sim.windowWidth - sz.x) / 2
  ui.drawRectFilled(vec2(x - 14, y - 6), vec2(x + sz.x + 14, y + sz.y + 6), rgbm(0, 0, 0, 0.7), 6)
  ui.dwriteDrawText(text, size, vec2(x, y), col)
end

function script.drawUI()
  local y = sim.windowHeight * 0.18
  if sesType == L.SES.RACE and #race.setupDiff > 0 and not race.pitStart then
    drawCentered(T('setupBad'), y, 26, rgbm(1, 0.35, 0.25, 1))
    drawCentered(T('setupBadInfo'), y + 44, 17, rgbm(1, 1, 1, 1))
    drawCentered(string.format(T('setupBadList'), table.concat(race.setupDiff, ', ')), y + 76, 15, rgbm(1, 0.85, 0.5, 1))
    y = y + 120
  end
  local pf = sesType == L.SES.RACE and cfg.PARC_FERME == 1 and L.parcFermeSet(rec)
  if pf and (myCar.isInPit or preStart()) and compoundNow():upper() ~= tostring(pf.c):upper() then
    drawCentered(T('pfWrongCompound', pf.c), y, 20, rgbm(1, 0.75, 0.3, 1))
    y = y + 44
  end
  if pendingNew then
    drawCentered(T('limitReached', pendingNew.c), y, 20, rgbm(1, 0.6, 0.2, 1))
    y = y + 44
  end
  if note.text and gameS() < note.untilS then drawCentered(note.text, y, 18, note.col) end
end

-- Okno kierowcy --------------------------------------------------------------------------

local function driverUI()
  ui.text(T('event', eventId()))
  local st = ({ ok = T('storeOk'), wait = T('storeWait'), none = T('storeNone'), fail = T('storeFail'),
    badkey = T('storeBadKey') })[store.state]
  ui.text(T('store', st or '?'))
  local names = L.text(lang, 'sesNames')
  ui.text(T('session', names[sesType] or '?'))
  if store.state == 'none' then ui.textWrapped(T('storeOff')) end
  if store.state == 'badkey' then ui.textWrapped(T('storeBadKeyInfo')) end
  if not rec then return end
  if rec.best then ui.text(T('best', L.formatLap(rec.best.ms), tostring(rec.best.c))) else ui.text(T('noBest')) end
  if sesType == L.SES.RACE then
    local ref = raceRef()
    local s = not ref and T('setupNoRef') or (#race.setupDiff == 0 and T('setupOk') or T('setupBadShort'))
    ui.text(T('setupState', s))
  end
  ui.separator()
  ui.text(T('sets'))
  local c = compoundNow()
  ui.text(T('left', setsLeftText(c)))
  local canFit = myCar.isInPit and myCar.speedKmh < 1
  for _, s in ipairs(rec.sets) do
    local km = L.avgKm(s.ret or s.km)
    local mark = (cur and cur.id == s.id) and T('current') or (s.ses or '')
    ui.text(string.format(T('setRow'), s.id, tostring(s.c), km, mark))
    if canFit and (not cur or cur.id ~= s.id) and tostring(s.c):upper() == c:upper() then
      ui.sameLine()
      if ui.button(T('fit') .. '##' .. s.id) then fitUsedSet(s) end
    end
  end
  if not canFit then ui.textWrapped(T('fitOnlyBox')) end
  if pendingNew and #L.usedSetsFor(rec.sets, c) == 0 then ui.textWrapped(T('noUsed', c)) end
  ui.separator()
  if ui.button(T('lang', lang)) then lang = lang == 'PL' and 'EN' or 'PL' end
end

local function adminUI()
  ui.text('v' .. VERSION)
  ui.text(T('event', eventId()))
  -- odświeżanie tylko przy otwarciu okna i na przycisk (każde to zapytanie do bazy)
  local opened = gameS() - adminList.lastDraw > 2
  adminList.lastDraw = gameS()
  if ui.button(T('refresh')) or opened then loadAdminList() end
  ui.text(T('drivers', #adminList.items))
  for _, r in ipairs(adminList.items) do
    local pf = L.parcFermeSet(r)
    ui.textWrapped(string.format(T('drvRow'), tostring(r.name), r.best and L.formatLap(r.best.ms) or '-',
      pf and tostring(pf.c) or '-', pf and L.avgKm(pf.km) or 0, #(r.sets or {})))
  end
end

ui.registerOnlineExtra(ui.Icons.Settings, T('winTitle'), nil, driverUI, nil, ui.OnlineExtraFlags.Tool,
  ui.WindowFlags.None, vec2(420, 520))
ui.registerOnlineExtra(ui.Icons.Settings, T('adminTitle'), function() return isAdmin() end, adminUI, nil,
  ui.OnlineExtraFlags.Tool, ui.WindowFlags.None, vec2(480, 520))

resetSession()
log('v' .. VERSION .. ' start')
