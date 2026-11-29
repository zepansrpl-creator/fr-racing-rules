-- FR Racing Rules
-- Parc fermé, blokada setupu z kwalifikacji i limit kompletów opon dla serwerów Assetto Corsa (skrypt online CSP).
-- Parc fermé, qualifying setup lock and tyre set limits for Assetto Corsa servers (CSP online script).
--
-- (c) 2026 Maciej Szczepaniak. All rights reserved. Free to use; changing, re-hosting or selling
-- requires the author's written permission. See LICENSE: github.com/zepansrpl-creator/fr-racing-rules
-- Konfiguracja: sekcja [FR_RACING_RULES] w CSP Extra Options serwera (patrz README.md).

local VERSION = '0.3.0'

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
  WET_COMPOUNDS = 'W,WET*,RAIN*,INTER*', -- mieszanki deszczowe (nazwy z gry, * = początek nazwy)
  WET_FREE = 1,                -- 1: deszczowe poza limitem, a gdy pada – poza parc fermé i blokadą mieszanki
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
    local inScope = cfg.TYRE_SETS_SCOPE ~= 'SESSION' or s.ses == sesCode
    if inScope and not L.wetFree(s.c, cfg) then out[#out + 1] = s end
  end
  return out
end

-- Mieszanka deszczowa (według WET_COMPOUNDS).
function L.isWet(compound, cfg)
  if not compound then return false end
  return L.isFree(compound, cfg.WET or L.split(cfg.WET_COMPOUNDS or '', ','))
end

-- Deszczowa i zwolniona z limitu.
function L.wetFree(compound, cfg)
  return cfg.WET_FREE == 1 and L.isWet(compound, cfg)
end

-- Czy pada (intensywność deszczu albo mokry tor).
function L.raining(intensity, wetness)
  return (intensity or 0) > 0.02 or (wetness or 0) > 0.1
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
  if L.wetFree(compound, cfg) then return true end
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
    local pa, pb = L.setLeftPct(a), L.setLeftPct(b)
    if pa and pb and pa ~= pb then return pa > pb end
    local ka, kb = L.avgKm(a.ret or a.km), L.avgKm(b.ret or b.km)
    if ka ~= kb then return ka < kb end
    return (a.id or 0) < (b.id or 0)
  end)
  return out
end

function L.avgKm(km)
  if not km then return 0 end
  return ((km[1] or 0) + (km[2] or 0) + (km[3] or 0) + (km[4] or 0)) / 4
end

-- Ile procent opony zostało (zużycie z gry 0 = nowa, 1 = zużyta).
function L.leftPct(wear)
  if type(wear) ~= 'number' then return nil end
  return math.floor((1 - math.max(0, math.min(1, wear))) * 100 + 0.5)
end

-- Procent zostało dla każdego koła kompletu (z powrotu do boksu, inaczej ostatni odczyt); nil bez danych.
function L.setWheelsPct(set)
  local w = set and (set.rw or set.w)
  if not w then return nil end
  local out = {}
  for i = 1, 4 do out[i] = L.leftPct(w[i]) or 100 end
  return out
end

-- Średnio zostało (%), nil bez danych.
function L.setLeftPct(set)
  local p = L.setWheelsPct(set)
  if not p then return nil end
  return math.floor((p[1] + p[2] + p[3] + p[4]) / 4 + 0.5)
end

-- Kolor wartości „zostało”: ok / warn / bad.
function L.pctLevel(p)
  if not p then return 'muted' end
  if p >= 65 then return 'ok' elseif p >= 40 then return 'warn' end
  return 'bad'
end

-- Koła z flatspotem (indeksy 1..4), próg 0.05.
function L.flatWheels(set)
  local out = {}
  local fs = set and set.fs
  if not fs then return out end
  for i = 1, 4 do if (fs[i] or 0) > 0.05 then out[#out + 1] = i end end
  return out
end

-- Opcje wyboru kompletu: nowy (gdy wolno) i używane. Gdy compound podany – tylko tej mieszanki.
-- Kolejność: nowy, potem używane od najmniej zużytego.
function L.choices(sets, cfg, sesCode, compound, newCompound)
  local out = {}
  local nc = newCompound or compound
  if nc and L.newSetAllowed(sets, cfg, sesCode, nc) then out[#out + 1] = { kind = 'new', c = nc } end
  local used = {}
  for _, s in ipairs(sets or {}) do
    if not compound or tostring(s.c):upper() == tostring(compound):upper() then used[#used + 1] = s end
  end
  if compound then used = L.usedSetsFor(used, compound) else
    table.sort(used, function(a, b)
      local pa, pb = L.setLeftPct(a) or -1, L.setLeftPct(b) or -1
      if pa ~= pb then return pa > pb end
      return (a.id or 0) < (b.id or 0)
    end)
  end
  for _, s in ipairs(used) do out[#out + 1] = { kind = 'used', id = s.id, c = s.c } end
  return out
end

function L.sameChoice(a, b)
  if not a or not b then return false end
  if a.kind ~= b.kind then return false end
  if a.kind == 'used' then return a.id == b.id end
  return true
end

-- Następna / poprzednia opcja (dir = 1 / -1); bez bieżącej – pierwsza.
function L.cycle(list, current, dir)
  if #list == 0 then return nil end
  local idx = nil
  for i, c in ipairs(list) do if L.sameChoice(c, current) then idx = i end end
  if not idx then return list[1] end
  return list[((idx - 1 + dir) % #list) + 1]
end

-- Domyślny wybór na pitstop: nowy, gdy wolno, inaczej najmniej zużyty używany tej mieszanki.
function L.defaultPlan(sets, cfg, sesCode, compound, excludeId)
  if L.newSetAllowed(sets, cfg, sesCode, compound) then return { kind = 'new', c = compound } end
  local used = L.usedSetsFor(sets, compound, excludeId)
  if used[1] then return { kind = 'used', id = used[1].id, c = used[1].c } end
  return nil
end

-- Komplet, który nie wyjechał na tor (0 km, nie z najlepszego okrążenia) – oddawany do puli przy zmianie.
function L.isFresh(set, best)
  if not set then return false end
  if best and best.set == set.id then return false end
  return L.avgKm(set.km) < 0.05 and L.avgKm(set.ret or set.km) < 0.05
end

-- Ta sama sesja po ponownym połączeniu: ta sama sesja i ten sam moment jej startu (±120 s).
function L.sessionStart(nowEpoch, sesTimeMs) return math.floor(nowEpoch - (sesTimeMs or 0) / 1000) end
function L.sameSession(on, sesCode, startEpoch)
  if not on or on.ses ~= sesCode or not on.st or not startEpoch then return false end
  return math.abs(on.st - startEpoch) <= 120
end

-- Wartość pozycji setupu tak, jak w menu gry.
function L.fmtSpin(sp, v)
  if v == nil then return '-' end
  if sp and sp.items and #sp.items > 0 then
    local it = sp.items[v - (sp.min or 0) + 1]
    if it then return tostring(it) end
  end
  local n = v * ((sp and sp.displayMultiplier) or 1)
  local txt = string.format('%.2f', n):gsub('0+$', ''):gsub('%.$', '')
  if txt == '-0' then txt = '0' end
  local u = sp and sp.units
  if u and u ~= '' then txt = txt .. ' ' .. u end
  return txt
end

-- Wiersze tabeli „masz teraz → ustaw” dla zablokowanych pozycji różnych od kwalifikacji.
function L.setupRows(ref, spinners, patterns)
  local byName, cur = {}, {}
  for _, sp in ipairs(spinners or {}) do byName[sp.name] = sp; cur[sp.name] = sp.value end
  local rows = {}
  for _, name in ipairs(L.setupDiff(ref, cur, patterns)) do
    local sp = byName[name]
    rows[#rows + 1] = { name = name, label = (sp and sp.label and sp.label ~= '') and sp.label or name,
      now = L.fmtSpin(sp, cur[name]), want = L.fmtSpin(sp, ref[name]) }
  end
  return rows
end

-- Stan setupu kierowcy w wyścigu (dla admina): ok / diff / pit / none.
function L.raceSetupState(r)
  local rs = r and r.rs
  if not rs then return 'none' end
  if rs.pit then return 'pit' end
  if (rs.d or 0) > 0 then return 'diff' end
  return 'ok'
end

-- Lista startujących z alei (do skopiowania).
function L.pitStartList(list)
  local out = {}
  for _, r in ipairs(list or {}) do
    if L.raceSetupState(r) == 'pit' then out[#out + 1] = tostring(r.name or '?') end
  end
  table.sort(out)
  return out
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
  cfg.WET = L.split(cfg.WET_COMPOUNDS, ',')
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
    -- 0.3.0
    panelTitle = 'Twoje komplety opon',
    tileNew = 'NOWYCH',
    setN = 'Komplet #%d',
    leftWord = 'zostało',
    fittedMark = '✓ założony',
    otherCompound = 'inna mieszanka',
    flatspot = '● flatspot %s – po ponownym założeniu zniknie',
    panelHint = 'Kliknij „Załóż” albo użyj klawiszy %s i %s. Pasek = ile zostało opony na kole (LP, PP – przód, LT, PT – tył).',
    wheelNames = { 'LP', 'PP', 'LT', 'PT' },
    newOpt = 'NOWY %s',
    usedOpt = '%s #%d',
    forRace = '★ na wyścig',
    forRaceTxt = '(na wyścig)',
    pitChip = 'Na pitstop: %s',
    pitStrip = 'KOMPLET NA NASTĘPNY PITSTOP',
    pitStripHint = 'Zmień klawiszami %s i %s (przed zjazdem do boksu)',
    pitMenuBad = 'Menu pitstopu: %s · wybrany komplet: %s – zmień mieszankę w menu pitstopu',
    autoFitted = 'Limit nowych %s wyczerpany – założono najmniej zużyty komplet #%d (zostało %s). Zmień: %s / %s',
    restored = 'Przywrócono komplet #%d po ponownym połączeniu',
    wetOk = 'Deszcz: opony %s bez parc fermé i bez kary za mieszankę',
    bestLap = 'Najlepsze okrążenie %s – ten setup i komplet #%d idą do wyścigu',
    bestUnsaved = 'Masz niezapisane zmiany w setupie. FR Racing Rules je zapamiętał – zapisz też setup w grze.',
    saveSetup = 'Zapisz setup z kwalifikacji jako plik',
    saveOk = 'Zapisano %s – wczytaj go w menu setupu',
    saveFail = 'Nie udało się zapisać pliku – ustaw wartości z tabeli albo skopiuj setup do schowka',
    copySetup = 'Kopiuj setup do schowka',
    copied = 'Skopiowano setup – wklej go do pliku .ini w folderze setupów',
    colItem = 'Pozycja', colNow = 'Masz teraz', colWant = 'Ustaw',
    moreRows = '… i %d więcej (okno „FR Racing Rules”)',
    restoreTitle = 'Przywróć setup z kwalifikacji',
    look = 'Wygląd',
    plain = 'Zwykłe kolory (potrójne monitory, VR)',
    showPanel = 'Panel kompletów w boksie',
    posX = 'Poziomo', posY = 'Pionowo', scale = 'Wielkość',
    resetLook = 'Domyślne',
    keysInfo = 'Klawisze %s i %s – zmienisz je w ustawieniach sterowania CSP (FR Racing Rules).',
    admSetup = { ok = 'zgodny', diff = 'inny', pit = 'start z alei', none = '-' },
    admRow = '%s · %s · opony %s %s · kompletów: %d · setup: %s',
    admPit = 'Start z alei: %s',
    admCopy = 'Kopiuj listę do schowka',
    admCopied = 'Skopiowano listę',
    noneWord = 'nikt',
    noIni = 'Brak zapisanego setupu z kwalifikacji',
    newSetBtn = 'Nowy komplet %s',
    pctFmt = '%d%%',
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
    -- 0.3.0
    panelTitle = 'Your tyre sets',
    tileNew = 'NEW',
    setN = 'Set #%d',
    leftWord = 'left',
    fittedMark = '✓ fitted',
    otherCompound = 'other compound',
    flatspot = '● flat spot %s – gone after refitting',
    panelHint = 'Click “Fit” or use the %s and %s keys. Bar = tyre left on each wheel (FL, FR – front, RL, RR – rear).',
    wheelNames = { 'FL', 'FR', 'RL', 'RR' },
    newOpt = 'NEW %s',
    usedOpt = '%s #%d',
    forRace = '★ for the race',
    forRaceTxt = '(for the race)',
    pitChip = 'Next pitstop: %s',
    pitStrip = 'SET FOR THE NEXT PITSTOP',
    pitStripHint = 'Change with %s and %s (before entering the pits)',
    pitMenuBad = 'Pit menu: %s · chosen set: %s – change the compound in the pit menu',
    autoFitted = 'No new %s sets left – fitted the least worn set #%d (%s left). Change: %s / %s',
    restored = 'Set #%d restored after reconnecting',
    wetOk = 'Rain: %s tyres without parc fermé and no compound penalty',
    bestLap = 'Best lap %s – this setup and set #%d go to the race',
    bestUnsaved = 'You have unsaved setup changes. FR Racing Rules kept them – save the setup in the game too.',
    saveSetup = 'Save the qualifying setup as a file',
    saveOk = 'Saved %s – load it in the setup menu',
    saveFail = 'Could not save the file – set the values from the table or copy the setup to the clipboard',
    copySetup = 'Copy the setup to the clipboard',
    copied = 'Setup copied – paste it into an .ini file in the setups folder',
    colItem = 'Item', colNow = 'You have', colWant = 'Set to',
    moreRows = '… and %d more (“FR Racing Rules” window)',
    restoreTitle = 'Restore the qualifying setup',
    look = 'Look',
    plain = 'Plain colours (triple screens, VR)',
    showPanel = 'Tyre set panel in the pit box',
    posX = 'Horizontal', posY = 'Vertical', scale = 'Size',
    resetLook = 'Defaults',
    keysInfo = 'Keys %s and %s – change them in CSP control settings (FR Racing Rules).',
    admSetup = { ok = 'same', diff = 'different', pit = 'pit lane start', none = '-' },
    admRow = '%s · %s · tyres %s %s · sets: %d · setup: %s',
    admPit = 'Pit lane start: %s',
    admCopy = 'Copy the list to the clipboard',
    admCopied = 'List copied',
    noneWord = 'nobody',
    noIni = 'No saved qualifying setup',
    newSetBtn = 'New %s set',
    pctFmt = '%d%%',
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
local function epochNow() return (FRR_CLOCK and FRR_CLOCK()) or os.time() end

-- Kolory jak w Pit Wall Crew ---------------------------------------------------------
local function hex(h, a)
  return rgbm(tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255, a or 1)
end
local P = {
  bg = hex('#0c1411', 0.94), card = hex('#13201b'), line = hex('#22362d'), text = hex('#efe9da'),
  muted = hex('#9fb0a6'), dim = hex('#6d8076'), ok = hex('#5fd38d'), warn = hex('#f0b43c'), bad = hex('#ff6b5b'),
  gold = hex('#d9a227'), onGold = hex('#1a1405'), big = hex('#f6d27a'), bar = hex('#20342b'), rowme = hex('#1b2c24'),
  advice = hex('#d9a227', 0.08), adviceLine = hex('#d9a227', 0.3), blue = hex('#5aa9e6'), yellow = hex('#f0c43c'),
}

-- Wygląd (zapamiętywany na komputerze kierowcy) ----------------------------------------
local LOOK_DEFAULT = { plain = (sim.isTripleMode or sim.isVRMode) and true or false, x = 0.5, y = 0.16, scale = 1.0,
  panel = true }
local look
do
  local ok, st = pcall(ac.storage, LOOK_DEFAULT, 'frr_look_')
  if ok and st then look = st else
    look = {}
    for k, v in pairs(LOOK_DEFAULT) do look[k] = v end
  end
end
local function bgA(col)
  if not look.plain then return col end
  return rgbm(col.r, col.g, col.b, 1)
end
local function screen()
  local scale = 1
  pcall(function() scale = ac.getUI().uiScale or 1 end)
  return sim.windowWidth / scale, sim.windowHeight / scale
end

-- Klawisze wyboru kompletu (do zmiany w ustawieniach sterowania CSP) --------------------
local keys = {}
do
  local function btn(id, key)
    local ok, b = pcall(ac.ControlButton, id, { keyboard = { key = key } })
    if not ok or not b then return nil end
    pcall(b.setAlwaysActive, b, true)
    return b
  end
  keys.prev = btn('FR Racing Rules/Previous tyre set', ui.KeyIndex.SquareOpenBracket)
  keys.next = btn('FR Racing Rules/Next tyre set', ui.KeyIndex.SquareCloseBracket)
end
local function keyLabel(b, fallback)
  if b then
    local ok, s = pcall(b.boundTo, b)
    if ok and s and s ~= '' then return s end
  end
  return fallback
end
local function keyPressed(b, fallback)
  if b then
    local ok, v = pcall(b.pressed, b)
    return ok and v == true
  end
  local ok, v = pcall(ui.keyPressed, fallback)
  return ok and v == true
end

-- Komunikaty na ekranie
local note = { text = nil, untilS = 0, col = P.text }
local function notify(text, seconds, col)
  note.text, note.untilS, note.col = text, gameS() + (seconds or 5), col or P.text
  log(text)
end

-- Stan -----------------------------------------------------------------------------------
local rec = nil              -- dane kierowcy z bazy: {name, car, sets={...}, best={...}, on={...}, rs={...}}
local store = { state = 'none', loadedFor = nil, dirty = false, lastPut = -100, lastTry = -100 }
local sesType, sesCode, sesIndex = 0, '?', -1
local cur = nil              -- aktualny komplet (tabela z rec.sets)
local prevKm = nil
local ignoreResetUntil = 0   -- po naszym ustawieniu opon ignorujemy „wymianę”
local pendingNew = nil       -- nowy komplet ponad limit bez używanych: trzymamy w boksie
local plan = nil             -- wybór na następną wymianę opon {kind='new'|'used', id, c}
local planShownUntil = 0
local wasInPitlane = true
local lastSavedAvg = -1
local race = { applied = false, pitStart = false, setupDiff = {}, startHandled = false, info = false }
local adminList = { at = -100, items = {}, state = 'none', lastDraw = -100 }
local msg = { text = nil, ok = true }  -- wynik zapisu setupu / kopiowania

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

local function wheelVals(field)
  local w = myCar.wheels
  return { w[0][field] or 0, w[1][field] or 0, w[2][field] or 0, w[3][field] or 0 }
end
local function kmNow() return wheelVals('tyreVirtualKM') end

local function tyreName(idx)
  local ok, name = pcall(ac.getTyresName, 0, idx)
  if ok and name and name ~= '' then return tostring(name) end
  return nil
end
local function compoundNow() return tyreName(-1) or tostring(myCar.compoundIndex) end
local function sameC(a, b) return tostring(a):upper() == tostring(b):upper() end

local function setupNow()
  local ok, list = pcall(ac.getSetupSpinners)
  if not ok or not list then return nil end
  local out = {}
  for _, s in ipairs(list) do out[s.name] = s.value end
  return out
end
local function spinnersNow()
  local ok, list = pcall(ac.getSetupSpinners)
  return ok and list or {}
end

local function applyKm(km)
  ignoreResetUntil = gameS() + 2
  for i = 0, 3 do pcall(physics.setTyresVirtualKM, 0, i, km[i + 1] or 0) end
  prevKm = { km[1], km[2], km[3], km[4] }
end

local function stoppedInBox() return myCar.isInPit and myCar.speedKmh < 1 end
local function startEpoch() return L.sessionStart(epochNow(), sim.currentSessionTime) end
local function wetNow() return L.raining(sim.rainIntensity, sim.rainWetness) end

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
  if cur then lastSavedAvg = L.avgKm(cur.km) end
  local body = L.jsonEncode(rec)
  web.request('PUT', storeBase() .. '/' .. mySteam(), headers(), body, function(err, res)
    if err or not res or (res.status or 0) >= 300 then
      store.dirty = true
      store.state = (res and res.status == 403) and 'badkey' or 'fail'
      log('save failed: ' .. tostring(err or (res and res.status)))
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

local function findSet(id)
  for _, s in ipairs(rec and rec.sets or {}) do if s.id == id then return s end end
  return nil
end

local function setsLeftText(compound)
  local total, per = L.setsLeft(rec.sets, cfg, sesCode, compound)
  if L.wetFree(compound, cfg) then total, per = nil, nil end
  return L.leftText(lang, total, per)
end

local function pctText(set)
  local p = L.setLeftPct(set)
  if p then return T('pctFmt', p) end
  return string.format('%.1f km', L.avgKm(set.ret or set.km))
end

local function choiceText(ch)
  if not ch then return '-' end
  if ch.kind == 'new' then return T('newOpt', tostring(ch.c)) end
  local s = findSet(ch.id)
  if not s then return '-' end
  return T('usedOpt', tostring(s.c), s.id) .. ' · ' .. pctText(s)
end

-- Komplet aktualny zapisany do bazy (do przywrócenia po ponownym połączeniu).
local function markOn()
  if not rec then return end
  rec.on = { id = cur and cur.id or nil, ses = sesCode, st = startEpoch() }
  markDirty()
end

-- Komplet, który nie wyjechał na tor, wraca do puli.
local function refundIfFresh(old)
  if not old or old == cur or not L.isFresh(old, rec.best) then return end
  for i, s in ipairs(rec.sets) do
    if s == old then table.remove(rec.sets, i) break end
  end
end

local function newSet(c, km, quiet)
  cur = { id = nextSetId(), c = c, ci = myCar.compoundIndex, km = km, ret = km, ses = sesCode }
  rec.sets[#rec.sets + 1] = cur
  pendingNew = nil
  if not quiet then notify(T('newSet', c, setsLeftText(c)), 6, P.ok) end
  markOn()
end

local function fitUsedSet(set, quiet)
  local old = cur
  cur = set
  pendingNew = nil
  applyKm(set.ret or set.km)
  set.km = { (set.ret or set.km)[1], (set.ret or set.km)[2], (set.ret or set.km)[3], (set.ret or set.km)[4] }
  refundIfFresh(old)
  if not quiet then notify(T('chosen', set.c, L.avgKm(set.ret or set.km)), 6, P.ok) end
  -- do wyjazdu z alei: gdy gra znowu da nowe opony, zakładamy ten sam komplet
  plan = { kind = 'used', id = set.id, c = set.c }
  markOn()
end

-- Gra założyła opony (start sesji albo wymiana w boksie): wybór kierowcy, nowy albo najmniej zużyty.
local function onTyreChange(km)
  if not rec then return end
  local c = compoundNow()
  local old = cur
  local p = plan
  plan = nil
  if p and p.kind == 'used' then
    local s = findSet(p.id)
    if s and sameC(s.c, c) then fitUsedSet(s, s == old) return end
  end
  if L.newSetAllowed(rec.sets, cfg, sesCode, c) then
    newSet(c, km)
    refundIfFresh(old)
    return
  end
  local used = L.usedSetsFor(rec.sets, c, nil)
  if old and L.isFresh(old, rec.best) then
    for i = #used, 1, -1 do if used[i] == old then table.remove(used, i) end end
  end
  if used[1] then
    fitUsedSet(used[1], true)
    notify(T('autoFitted', c, used[1].id, pctText(used[1]), keyLabel(keys.prev, '['), keyLabel(keys.next, ']')),
      10, P.warn)
    return
  end
  -- ponad limit i bez używanych tej mieszanki: na tych oponach nie wyjedzie
  refundIfFresh(old)
  pendingNew = { c = c }
  cur = nil
  notify(T('limitReached', c), 10, P.warn)
end

-- Wybór w boksie (kliknięcie albo klawisz): zakładamy od razu.
local function applyChoice(ch)
  if not ch or not rec then return end
  if ch.kind == 'new' then
    if cur and L.isFresh(cur, rec.best) and sameC(cur.c, compoundNow()) then return end
    if not L.newSetAllowed(rec.sets, cfg, sesCode, compoundNow()) then return end
    local old = cur
    local zero = { 0, 0, 0, 0 }
    applyKm(zero)
    newSet(compoundNow(), zero)
    refundIfFresh(old)
    plan = { kind = 'new', c = cur.c }
    return
  end
  local s = findSet(ch.id)
  if not s or s == cur then return end
  fitUsedSet(s)
end

-- Opcje w boksie: nowy (gdy wolno) i używane tej mieszanki; świeży założony liczy się jako „nowy”.
local function boxChoices()
  local list = L.choices(rec.sets, cfg, sesCode, compoundNow())
  local fresh = cur and L.isFresh(cur, rec.best) and cur or nil
  local out = {}
  for _, ch in ipairs(list) do
    if not (fresh and ch.kind == 'used' and ch.id == fresh.id) then out[#out + 1] = ch end
  end
  if fresh and (not out[1] or out[1].kind ~= 'new') then table.insert(out, 1, { kind = 'new', c = fresh.c }) end
  return out, fresh and { kind = 'new' } or (cur and { kind = 'used', id = cur.id }) or nil
end

-- Opcje na pitstop: nowy (mieszanka z menu pitstopu) i używane wszystkich mieszanek poza założonym.
local function pitMenuIndex()
  local ok, list = pcall(ac.getPitstopSpinners)
  if not ok or type(list) ~= 'table' then return nil end
  for _, e in ipairs(list) do
    if e.type == 'compound' then
      local v = e.value
      local pre = sim.currentQuickPitPreset
      if type(e.values) == 'table' and pre and e.values[pre + 1] ~= nil then v = e.values[pre + 1] end
      return v
    end
  end
  return nil
end

local function pitChoices()
  local idx = pitMenuIndex()
  local nc = (idx and tyreName(idx)) or compoundNow()
  local out = {}
  for _, ch in ipairs(L.choices(rec.sets, cfg, sesCode, nil, nc)) do
    if not (cur and ch.kind == 'used' and ch.id == cur.id) then out[#out + 1] = ch end
  end
  return out
end

local function effectivePlan()
  if plan then return plan end
  if not rec then return nil end
  local idx = pitMenuIndex()
  local c = (idx and tyreName(idx)) or compoundNow()
  return L.defaultPlan(rec.sets, cfg, sesCode, c, cur and cur.id)
end

-- Czy mieszanka w menu pitstopu pasuje do wybranego używanego kompletu (nil = nie wiadomo / bez znaczenia).
local function pitMenuMismatch()
  local p = effectivePlan()
  if not p or p.kind ~= 'used' then return nil end
  local s = findSet(p.id)
  local idx = pitMenuIndex()
  if not s or idx == nil then return nil end
  local menuName = tyreName(idx)
  if s.ci ~= nil then
    if s.ci == idx then return nil end
  elseif not menuName or sameC(menuName, s.c) then
    return nil
  end
  return { menu = menuName or tostring(idx), set = s }
end

local function handleKeys()
  if not rec then return end
  local dir = 0
  if keyPressed(keys.next, ui.KeyIndex.SquareCloseBracket) then dir = 1
  elseif keyPressed(keys.prev, ui.KeyIndex.SquareOpenBracket) then dir = -1 end
  if dir == 0 then return end
  if stoppedInBox() then
    local list, curCh = boxChoices()
    applyChoice(L.cycle(list, curCh, dir))
  else
    plan = L.cycle(pitChoices(), effectivePlan(), dir)
  end
  planShownUntil = gameS() + 6
end

local function trackTyres()
  if not rec then return end
  local km = kmNow()
  if L.tyresReset(prevKm, km) and (myCar.isInPit or myCar.isInPitlane) then
    if gameS() > ignoreResetUntil then
      onTyreChange(km)
      -- założony używany komplet: odczyt z gry może się spóźnić o klatkę
      if gameS() <= ignoreResetUntil then km = { prevKm[1], prevKm[2], prevKm[3], prevKm[4] } end
    else
      -- tuż po naszym ustawieniu opon: gra je wyzerowała (albo jeszcze nie przyjęła) – ustaw jeszcze raz
      for i = 0, 3 do pcall(physics.setTyresVirtualKM, 0, i, prevKm[i + 1] or 0) end
      km = { prevKm[1], prevKm[2], prevKm[3], prevKm[4] }
    end
  end
  prevKm = km
  if cur then
    cur.km = km
    cur.w = wheelVals('tyreWear')
    -- komplet z parc fermé: w wyścigu nie nadpisujemy stanu z kwalifikacji
    local frozen = sesType == L.SES.RACE and rec.best and rec.best.set == cur.id
    if stoppedInBox() and not frozen then
      local changed = not cur.ret
      if cur.ret then
        for i = 1, 4 do if math.abs((cur.ret[i] or 0) - km[i]) > 0.05 then changed = true end end
      end
      if changed then
        cur.ret = km
        cur.rw = cur.w
        cur.fs = wheelVals('tyreFlatSpot')
        markDirty()
      end
    end
    -- przebieg do przywrócenia po rozłączeniu: zapis co ok. 1 km
    if math.abs(L.avgKm(km) - lastSavedAvg) > 1 then markDirty() end
  end
  -- wyjazd z alei: wybór z boksu przestaje obowiązywać
  local inLane = myCar.isInPit or myCar.isInPitlane
  if wasInPitlane and not inLane then plan = nil end
  wasInPitlane = inLane
  -- nowy komplet ponad limit: trzymaj w boksie
  if pendingNew and inLane then
    if myCar.speedKmh > 2 then notify(T('limitHold'), 3, P.bad) end
    physics.forceUserBrakesFor(0.1, 1)
  end
end

-- Kwalifikacje: najlepsze okrążenie ----------------------------------------------

local function setupModified()
  local ok, tabs = pcall(ac.getSetupTabs)
  if not ok or type(tabs) ~= 'table' then return false end
  for _, t in ipairs(tabs) do if t.modified then return true end end
  return false
end

pcall(ac.onLapCompleted, 0, function(_, lapTime, valid)
  if sesType ~= L.SES.QUALIFY or not rec or not cur then return end
  if L.isBetterLap(rec.best, lapTime, valid) then
    local okIni, ini = pcall(ac.stringifyCurrentSetup, true, false)
    rec.best = { set = cur.id, ms = lapTime, setup = setupNow(), ses = sesCode, c = cur.c,
      ini = okIni and type(ini) == 'string' and ini or nil }
    markDirty()
    log('best lap ' .. L.formatLap(lapTime) .. ' on set #' .. cur.id)
    if setupModified() then
      notify(T('bestLap', L.formatLap(lapTime), cur.id) .. ' · ' .. T('bestUnsaved'), 10, P.warn)
    else
      notify(T('bestLap', L.formatLap(lapTime), cur.id), 6, P.ok)
    end
  end
end)

-- Setup z kwalifikacji: zapis do pliku i do schowka -----------------------------------

local function saveQualiSetup()
  local ini = rec and rec.best and rec.best.ini
  if not ini then msg = { text = T('noIni'), ok = false } return end
  local ok, path = pcall(function()
    local dir = ac.getFolder(ac.FolderID.UserSetups) .. '/' .. ac.getCarID(0) .. '/' .. ac.getTrackID()
    local p = dir .. '/FRR_' .. L.slug(eventId()) .. '.ini'
    ac.INIConfig.parse(ini, ac.INIFormat.Default):save(p)
    return p
  end)
  local exists = false
  if ok then
    local okE, e = pcall(io.fileExists, path) -- luacheck: ignore 143
    exists = okE and e == true
  end
  if exists then
    msg = { text = T('saveOk', tostring(path):match('[^/\\]+$')), ok = true }
  else
    msg = { text = T('saveFail'), ok = false }
  end
  log('setup save: ' .. tostring(exists))
end

local function copyQualiSetup()
  local ini = rec and rec.best and rec.best.ini
  if not ini then msg = { text = T('noIni'), ok = false } return end
  pcall(ui.setClipboardText, ini)
  msg = { text = T('copied'), ok = true }
end

-- Wyścig: parc fermé i blokada setupu -----------------------------------------------

local function raceRef()
  if not rec or not rec.best or rec.best.ses ~= 'Q' then return nil end
  return rec.best
end

-- Deszcz: kierowca na deszczowych, gdy pada (albo najlepsze okrążenie było na deszczowych).
local function compoundFree()
  if cfg.WET_FREE ~= 1 then return false end
  if wetNow() and L.isWet(compoundNow(), cfg) then return true end
  local pf = L.parcFermeSet(rec)
  return pf ~= nil and L.isWet(pf.c, cfg)
end

-- Komplet parc fermé (nil = bez parc fermé: wyłączone, brak czasu albo deszcz).
local function pfActive()
  if cfg.PARC_FERME ~= 1 or compoundFree() then return nil end
  return L.parcFermeSet(rec)
end

local function checkSetup()
  race.setupDiff = {}
  if cfg.SETUP_LOCK ~= 1 or sim.fixedSetup then return end
  local ref = raceRef()
  if not ref or not ref.setup then return end
  local free = cfg.FREE
  if compoundFree() then
    free = { 'COMPOUND' }
    for _, p in ipairs(cfg.FREE) do free[#free + 1] = p end
  end
  race.setupDiff = L.setupDiff(ref.setup, setupNow(), free)
  race.free = free
  if rec.rs and rec.rs.d ~= #race.setupDiff and not rec.rs.pit then
    rec.rs.d = #race.setupDiff
    markDirty()
  end
end

-- Komplet dla aktualnej mieszanki bez parc fermé (brak czasu z kwalifikacji, deszcz).
local function ensureSet()
  if cur and sameC(cur.c, compoundNow()) then return end
  local old = cur
  newSet(compoundNow(), kmNow(), true)
  refundIfFresh(old)
end

local function applyParcFerme(pf)
  local s = findSet(pf.id)
  if s then
    cur = s
    plan = { kind = 'used', id = s.id, c = s.c }
  end
  applyKm(pf.km)
  if not race.applied then
    notify(T('pfApplied', pf.c, L.avgKm(pf.km)), 8, P.ok)
    markOn()
  end
  race.applied = true
end

local function preStart()
  return (sim.timeToSessionStart and sim.timeToSessionStart > 0) or sim.currentSessionTime < 0
end

local function updateRace()
  if not rec then return end
  checkSetup()
  local pf = pfActive()
  if preStart() then
    if pf then
      -- przed startem: opony z kwalifikacji (ponawiane, bo gra może je zresetować)
      local km = kmNow()
      local differs = not race.applied
      for i = 1, 4 do if math.abs(km[i] - pf.km[i]) > 0.05 then differs = true end end
      if differs then applyParcFerme(pf) end
    else
      ensureSet()
      if not race.info then
        race.info = true
        if compoundFree() then notify(T('wetOk', compoundNow()), 8, P.blue)
        elseif cfg.PARC_FERME == 1 then notify(T('pfNone'), 6) end
      end
      race.applied = true
    end
  elseif not race.startHandled then
    race.startHandled = true
    -- dołączył (albo dane przyszły) długo po starcie: bez kar, opony z kwalifikacji tylko w boksie
    if sim.currentSessionTime > 15000 then
      if pf and stoppedInBox() then applyParcFerme(pf) else ensureSet() end
      race.applied = true
      return
    end
    if pf then applyParcFerme(pf) else ensureSet() end
    race.applied = true
    -- start: setup inny niż w kwalifikacjach albo zła mieszanka = start z alei
    local wrongCompound = pf and not sameC(compoundNow(), pf.c)
    if (#race.setupDiff > 0 or wrongCompound) and not (myCar.isInPit or myCar.isInPitlane) then
      race.pitStart = true
      rec.rs = { d = #race.setupDiff, pit = true }
      markDirty()
      pcall(physics.teleportCarTo, 0, ac.SpawnSet.Pits, true)
      if pf then applyKm(pf.km) end
      notify(T('setupPit'), 10, P.bad)
      chat(string.format(T('chatSetupPit'), cfg.CHAT_PREFIX, ac.getDriverName(0)))
    end
  end
end

-- Sesje -----------------------------------------------------------------------------

-- Ponowne połączenie w tej samej sesji: przywróć założony komplet i jego przebieg.
local function tryRestore()
  local on = rec.on
  if not on or not on.id or not L.sameSession(on, sesCode, startEpoch()) then return false end
  local s = findSet(on.id)
  if not s then return false end
  cur = s
  applyKm(s.km)
  if not (rec.best and rec.best.set == s.id) then s.ret = { s.km[1], s.km[2], s.km[3], s.km[4] } end
  plan = { kind = 'used', id = s.id, c = s.c }
  notify(T('restored', s.id), 6, P.ok)
  return true
end

onRecordLoaded = function()
  if sesType == L.SES.RACE then
    race.applied = false
    if not preStart() and tryRestore() then
      race.applied, race.startHandled, race.info = true, true, true
      race.pitStart = rec.rs and rec.rs.pit or false
      return
    end
    rec.rs = { d = 0 }
    markDirty()
    return
  end
  -- trening/kwalifikacje: po rozłączeniu ten sam komplet, inaczej opony na starcie sesji
  if tryRestore() then return end
  if not cur and not pendingNew then onTyreChange(kmNow()) end
end

local function resetSession()
  sesType = sim.raceSessionType or 0
  sesCode = L.SES_CODE[sesType] or '?'
  sesIndex = sim.currentSessionIndex or 0
  cur, pendingNew, prevKm, plan = nil, nil, kmNow(), nil
  race = { applied = false, pitStart = false, setupDiff = {}, startHandled = false, info = false }
  store.loadedFor = nil
  rec = nil
  lastSavedAvg = -1
  wasInPitlane = true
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
  local m = tostring(message or '')
  if senderCarIndex == -1 and m:lower():find('you are now admin', 1, true) then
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
  if (sesType ~= L.SES.RACE or not preStart()) then handleKeys() end
  -- zapis: najwyżej co 5 s, gdy coś się zmieniło
  if store.dirty and gameS() - store.lastPut > 5 then saveRecord() end
end

-- Ekran ----------------------------------------------------------------------------------

local function colOf(level) return P[level] or P.muted end

local function compoundCol(c)
  if L.isWet(c, cfg) then return P.blue end
  local f = tostring(c):upper():sub(1, 1)
  if f == 'S' then return P.bad elseif f == 'M' then return P.yellow elseif f == 'H' then return P.text end
  return P.muted
end

-- napis wyśrodkowany w punkcie HUD (dy – przesunięcie w dół, przed skalą)
local function banner(text, dy, size, color, bg)
  local w, h = screen()
  local k = look.scale or 1
  size = size * k
  local cx, y = w * look.x, h * look.y + dy * k
  local ts = ui.measureDWriteText(text, size)
  local pad = vec2(18 * k, 8 * k)
  ui.drawRectFilled(vec2(cx - ts.x / 2 - pad.x, y - pad.y), vec2(cx + ts.x / 2 + pad.x, y + ts.y + pad.y),
    bgA(bg or P.bg), 10 * k)
  ui.dwriteDrawText(text, size, vec2(cx - ts.x / 2, y), color or P.text)
  return ts.y + pad.y * 2
end

local function drawSetupWarning(dy)
  local h = banner(T('setupBad'), dy, 24, P.bad)
  dy = dy + h / (look.scale or 1) + 6
  dy = dy + banner(T('setupBadInfo'), dy, 16, P.text) / (look.scale or 1) + 6
  local rows = L.setupRows(raceRef().setup, spinnersNow(), race.free or cfg.FREE)
  for i = 1, math.min(5, #rows) do
    local r = rows[i]
    dy = dy + banner(r.label .. ':  ' .. r.now .. '  →  ' .. r.want, dy, 15, P.big) / (look.scale or 1) + 2
  end
  if #rows > 5 then dy = dy + banner(T('moreRows', #rows - 5), dy, 13, P.muted) / (look.scale or 1) + 2 end
  if #rows == 0 then
    dy = dy + banner(string.format(T('setupBadList'), table.concat(race.setupDiff, ', ')), dy, 14, P.big)
      / (look.scale or 1)
  end
  return dy + 10
end

-- Pasek wyboru na pitstop (wyścig, na torze)
local function drawPitStrip(dy)
  local w, h = screen()
  local k = look.scale or 1
  local list = pitChoices()
  local p = effectivePlan()
  local cx, y = w * look.x, h * look.y + dy * k
  local title = T('pitStrip')
  local ts = ui.measureDWriteText(title, 13 * k)
  ui.dwriteDrawText(title, 13 * k, vec2(cx - ts.x / 2, y), P.muted)
  y = y + ts.y + 6 * k
  local n = math.min(4, #list)
  if n == 0 then return dy + 40 end
  -- pokaż okno 4 opcji wokół wybranej
  local idx = 1
  for i, ch in ipairs(list) do if L.sameChoice(ch, p) then idx = i end end
  local first = math.max(1, math.min(idx - 1, #list - n + 1))
  local cw, ch = 150 * k, 54 * k
  local x0 = cx - (n * cw + (n - 1) * 8 * k) / 2
  for j = 0, n - 1 do
    local opt = list[first + j]
    local sel = L.sameChoice(opt, p)
    local p1 = vec2(x0 + j * (cw + 8 * k), y)
    local p2 = p1 + vec2(cw, ch)
    ui.drawRectFilled(p1, p2, bgA(sel and P.rowme or P.bg), 14 * k)
    ui.drawRect(p1, p2, sel and P.gold or P.line, 14 * k, nil, sel and 2 or 1)
    local s = opt.kind == 'used' and findSet(opt.id) or nil
    local top = opt.kind == 'new' and T('newOpt', tostring(opt.c)) or T('usedOpt', tostring(s and s.c), opt.id)
    ui.dwriteDrawText(top, 15 * k, p1 + vec2(12 * k, 8 * k), compoundCol(opt.c))
    local sub = opt.kind == 'new' and T('pctFmt', 100) or (s and (T('leftWord') .. ' ' .. pctText(s)) or '')
    local pc = opt.kind == 'new' and 100 or (s and L.setLeftPct(s))
    ui.dwriteDrawText(sub, 13 * k, p1 + vec2(12 * k, 30 * k), colOf(L.pctLevel(pc)))
  end
  y = y + ch + 6 * k
  local hint = T('pitStripHint', keyLabel(keys.prev, '['), keyLabel(keys.next, ']'))
  local hs = ui.measureDWriteText(hint, 12 * k)
  ui.dwriteDrawText(hint, 12 * k, vec2(cx - hs.x / 2, y), P.dim)
  return dy + (y - (h * look.y + dy * k)) / k + 24
end

-- Rząd kompletu w panelu
local function drawSetRow(o, width, s, canFit, k, curC)
  local fitted = cur and cur.id == s.id
  local rowH = 66 * k
  if fitted then
    ui.drawRectFilled(o, o + vec2(width, rowH), P.rowme)
    ui.drawRectFilled(o, o + vec2(4 * k, rowH), P.gold)
  end
  local col = compoundCol(s.c)
  local cc = o + vec2(28 * k, rowH / 2)
  ui.drawCircle(cc, 15 * k, col, 24, 3 * k)
  local letter = tostring(s.c):sub(1, 2)
  local ls = ui.measureDWriteText(letter, 15 * k)
  ui.dwriteDrawText(letter, 15 * k, cc - ls / 2, col)
  local x = o.x + 56 * k
  local pc = L.setLeftPct(s)
  local title = T('setN', s.id)
  ui.dwriteDrawText(title, 15 * k, vec2(x, o.y + 8 * k), P.text)
  local tw = ui.measureDWriteText(title, 15 * k).x
  ui.dwriteDrawText(T('leftWord'), 12 * k, vec2(x + tw + 8 * k, o.y + 10 * k), P.muted)
  local lw = ui.measureDWriteText(T('leftWord'), 12 * k).x
  ui.dwriteDrawText(pc and T('pctFmt', pc) or '-', 15 * k, vec2(x + tw + lw + 14 * k, o.y + 8 * k), colOf(L.pctLevel(pc)))
  local names = L.text(lang, 'sesNames')
  local sesName = ({ P = names[1], Q = names[2], R = names[3] })[s.ses] or ''
  local info = string.format('%.1f km · %s', L.avgKm(s.ret or s.km), sesName)
  if cfg.PARC_FERME == 1 and rec.best and rec.best.set == s.id and sesType ~= L.SES.RACE then
    info = T('forRace') .. '   ' .. info
  end
  local inf = ui.measureDWriteText(info, 12 * k)
  local barsRight = o.x + width - 120 * k
  ui.dwriteDrawText(info, 12 * k, vec2(barsRight - inf.x, o.y + 10 * k), P.muted)
  -- paski kół
  local wp = L.setWheelsPct(s)
  local flats = {}
  for _, i in ipairs(L.flatWheels(s)) do flats[i] = true end
  local wn = L.text(lang, 'wheelNames')
  local bw = (barsRight - x - 18 * k) / 4
  for i = 1, 4 do
    local bx = x + (i - 1) * (bw + 6 * k)
    local by = o.y + 32 * k
    ui.dwriteDrawText(wn[i] .. (flats[i] and ' ●' or ''), 10 * k, vec2(bx, by), flats[i] and P.warn or P.dim)
    local p1 = vec2(bx, by + 15 * k)
    ui.drawRectFilled(p1, p1 + vec2(bw, 5 * k), P.bar, 3 * k)
    if wp then ui.drawRectFilled(p1, p1 + vec2(bw * wp[i] / 100, 5 * k), colOf(L.pctLevel(wp[i])), 3 * k) end
  end
  -- przycisk / stan
  local bx = o.x + width - 108 * k
  if fitted then
    ui.dwriteDrawText(T('fittedMark'), 13 * k, vec2(bx + 6 * k, o.y + rowH / 2 - 8 * k), P.ok)
  elseif sameC(s.c, curC) and canFit then
    local p1, sz = vec2(bx, o.y + 12 * k), vec2(100 * k, 42 * k)
    ui.drawRectFilled(p1, p1 + sz, P.gold, 10 * k)
    local fs = ui.measureDWriteText(T('fit'), 14 * k)
    ui.dwriteDrawText(T('fit'), 14 * k, p1 + (sz - fs) / 2, P.onGold)
    ui.setCursor(p1)
    if ui.invisibleButton('frrfit' .. s.id, sz) then applyChoice({ kind = 'used', id = s.id }) end
  elseif not sameC(s.c, curC) then
    ui.dwriteDrawText(T('otherCompound'), 12 * k, vec2(bx + 6 * k, o.y + rowH / 2 - 8 * k), P.dim)
  end
  ui.drawRectFilled(o + vec2(0, rowH - 1), o + vec2(width, rowH), rgbm(1, 1, 1, 0.05))
  local fw = L.flatWheels(s)
  if #fw > 0 and fitted then
    local where = {}
    for _, i in ipairs(fw) do where[#where + 1] = wn[i] end
    return rowH, T('flatspot', table.concat(where, ', '))
  end
  return rowH, nil
end

-- Panel kompletów w boksie (jak na makiecie, w stylu Pit Wall Crew)
local function drawBoxPanel()
  local w = screen()
  local k = look.scale or 1
  local width = 600 * k
  local curC = compoundNow()
  local list = {}
  for _, s in ipairs(rec.sets) do list[#list + 1] = s end
  table.sort(list, function(a, b)
    local sa, sb = sameC(a.c, curC), sameC(b.c, curC)
    if sa ~= sb then return sa end
    return a.id < b.id
  end)
  local rows = math.min(6, #list)
  local limits = L.parseCompoundLimits(cfg.TYRE_SETS_COMPOUNDS)
  local tiles = {}
  local total = L.setsLeft(rec.sets, cfg, sesCode, curC)
  tiles[#tiles + 1] = { label = T('tileNew'), value = total and tostring(math.max(0, total)) or '∞', n = total }
  local names = {}
  for c in pairs(limits) do names[#names + 1] = c end
  table.sort(names)
  for _, c in ipairs(names) do
    local _, per = L.setsLeft(rec.sets, cfg, sesCode, c)
    tiles[#tiles + 1] = { label = c, value = tostring(math.max(0, per or 0)), n = per, c = c }
    if #tiles >= 4 then break end
  end
  local canNew = L.newSetAllowed(rec.sets, cfg, sesCode, curC) and not (cur and L.isFresh(cur, rec.best))
  local height = (60 + 62 + rows * 66 + 74 + 26 + (canNew and 52 or 0)) * k
  local pos = vec2(w - width - 24 * k, 24 * k)
  ui.transparentWindow('frrBoxPanel', pos, vec2(width, height), true, true, function()
    ui.drawRectFilled(vec2(0, 0), vec2(width, height), bgA(P.bg), 18 * k)
    ui.drawRect(vec2(0, 0), vec2(width, height), P.line, 18 * k, nil, 1)
    local pad = 20 * k
    local y = 16 * k
    ui.dwriteDrawText(T('panelTitle'), 22 * k, vec2(pad, y), P.text)
    local pill = 'FR Racing Rules'
    local ps = ui.measureDWriteText(pill, 11 * k)
    local pp = vec2(width - pad - ps.x - 26 * k, y + 4 * k)
    ui.drawRectFilled(pp, pp + vec2(ps.x + 26 * k, ps.y + 8 * k), P.card, 99)
    ui.drawCircleFilled(pp + vec2(11 * k, (ps.y + 8 * k) / 2), 3.5 * k, P.ok, 12)
    ui.dwriteDrawText(pill, 11 * k, pp + vec2(20 * k, 4 * k), P.muted)
    y = y + 44 * k
    -- kafelki „ile nowych zostało”
    local tw = (width - 2 * pad - (#tiles - 1) * 8 * k) / #tiles
    for i, t in ipairs(tiles) do
      local p1 = vec2(pad + (i - 1) * (tw + 8 * k), y)
      ui.drawRectFilled(p1, p1 + vec2(tw, 54 * k), P.card, 14 * k)
      ui.drawRect(p1, p1 + vec2(tw, 54 * k), P.line, 14 * k, nil, 1)
      local ls = ui.measureDWriteText(t.label, 11 * k)
      ui.dwriteDrawText(t.label, 11 * k, p1 + vec2((tw - ls.x) / 2, 6 * k), P.muted)
      local vcol = t.c and compoundCol(t.c) or P.big
      if t.n and t.n <= 0 then vcol = P.bad end
      local vs = ui.measureDWriteText(t.value, 24 * k)
      ui.dwriteDrawText(t.value, 24 * k, p1 + vec2((tw - vs.x) / 2, 22 * k), vcol)
    end
    y = y + 62 * k
    local flatLine = nil
    for i = 1, rows do
      local rh, fl = drawSetRow(vec2(pad, y), width - 2 * pad, list[i], true, k, curC)
      flatLine = flatLine or fl
      y = y + rh
    end
    if canNew then
      local p1, sz = vec2(pad, y + 8 * k), vec2(width - 2 * pad, 40 * k)
      ui.drawRect(p1, p1 + sz, P.gold, 10 * k, nil, 1)
      local t = T('newSetBtn', curC) .. ' · ' .. T('left', setsLeftText(curC))
      local ts = ui.measureDWriteText(t, 14 * k)
      ui.dwriteDrawText(t, 14 * k, p1 + (sz - ts) / 2, P.gold)
      ui.setCursor(p1)
      if ui.invisibleButton('frrnew', sz) then applyChoice({ kind = 'new' }) end
      y = y + 52 * k
    end
    if flatLine then ui.dwriteDrawText(flatLine, 11 * k, vec2(pad, y + 4 * k), P.warn) end
    y = y + 22 * k
    local adv = vec2(pad, y)
    local advH = 52 * k
    ui.drawRectFilled(adv, adv + vec2(width - 2 * pad, advH), P.advice, 12 * k)
    ui.drawRect(adv, adv + vec2(width - 2 * pad, advH), P.adviceLine, 12 * k, nil, 1)
    ui.dwriteDrawTextClipped(T('panelHint', keyLabel(keys.prev, '['), keyLabel(keys.next, ']')), 12 * k,
      adv + vec2(10 * k, 6 * k), adv + vec2(width - 2 * pad - 10 * k, advH - 6 * k), ui.Alignment.Start,
      ui.Alignment.Start, true, P.text)
    local pw = ui.measureDWriteText('powered by FR MODS', 10 * k)
    ui.dwriteDrawText('powered by FR MODS', 10 * k, vec2(width - pad - pw.x, height - 18 * k), P.dim)
  end)
end

function script.drawUI()
  local dy = 0
  local raceSes = sesType == L.SES.RACE
  if raceSes and #race.setupDiff > 0 and not race.pitStart and raceRef() then dy = drawSetupWarning(dy) end
  local pf = raceSes and rec and pfActive()
  if pf and (myCar.isInPit or preStart()) and not sameC(compoundNow(), pf.c) then
    dy = dy + banner(T('pfWrongCompound', pf.c), dy, 18, P.warn) / (look.scale or 1) + 10
  end
  if pendingNew then
    dy = dy + banner(T('limitReached', pendingNew.c), dy, 18, P.warn) / (look.scale or 1) + 10
  end
  if note.text and gameS() < note.untilS then
    dy = dy + banner(note.text, dy, 16, note.col) / (look.scale or 1) + 10
  end
  if rec and raceSes and race.applied and not preStart() and not stoppedInBox() then
    local mm = pitMenuMismatch()
    if mm then
      dy = dy + banner(T('pitMenuBad', mm.menu, T('usedOpt', tostring(mm.set.c), mm.set.id)), dy, 16, P.warn)
        / (look.scale or 1) + 10
    end
    if gameS() < planShownUntil or myCar.isInPitlane or mm then drawPitStrip(dy) end
  end
  if rec and look.panel and stoppedInBox() and (sesType >= 1 and sesType <= 3) and not (raceSes and preStart()) then
    drawBoxPanel()
  end
end

-- Okno kierowcy --------------------------------------------------------------------------

local function wheelsText(s)
  local wp = L.setWheelsPct(s)
  if not wp then return '' end
  return string.format(' (%d/%d/%d/%d)', wp[1], wp[2], wp[3], wp[4])
end

local function driverUI()
  ui.text(T('event', eventId()))
  local st = ({ ok = T('storeOk'), wait = T('storeWait'), none = T('storeNone'), fail = T('storeFail'),
    badkey = T('storeBadKey') })[store.state]
  ui.text(T('store', st or '?'))
  local names = L.text(lang, 'sesNames')
  ui.text(T('session', names[sesType] or '?'))
  if store.state == 'none' then ui.textWrapped(T('storeOff')) end
  if store.state == 'badkey' then ui.textWrapped(T('storeBadKeyInfo')) end
  if rec then
    if rec.best then ui.text(T('best', L.formatLap(rec.best.ms), tostring(rec.best.c))) else ui.text(T('noBest')) end
    if sesType == L.SES.RACE then
      local ref = raceRef()
      local s = not ref and T('setupNoRef') or (#race.setupDiff == 0 and T('setupOk') or T('setupBadShort'))
      ui.text(T('setupState', s))
      if ref and #race.setupDiff > 0 then
        ui.separator()
        ui.text(T('restoreTitle'))
        ui.columns(3, false)
        ui.text(T('colItem')); ui.nextColumn(); ui.text(T('colNow')); ui.nextColumn(); ui.text(T('colWant'))
        ui.nextColumn()
        for _, r in ipairs(L.setupRows(ref.setup, spinnersNow(), race.free or cfg.FREE)) do
          ui.text(r.label); ui.nextColumn(); ui.text(r.now); ui.nextColumn(); ui.text(r.want); ui.nextColumn()
        end
        ui.columns(1)
      end
    end
    if rec.best and rec.best.ses == 'Q' and rec.best.ini then
      if ui.button(T('saveSetup')) then saveQualiSetup() end
      ui.sameLine()
      if ui.button(T('copySetup')) then copyQualiSetup() end
      if msg.text then ui.textWrapped(msg.text) end
    end
    ui.separator()
    ui.text(T('sets'))
    local c = compoundNow()
    ui.text(T('left', setsLeftText(c)))
    local canFit = stoppedInBox()
    for _, s in ipairs(rec.sets) do
      local mark = (cur and cur.id == s.id) and T('current') or (s.ses or '')
      local line = string.format('#%d %s – %s %s%s · %.1f km (%s)', s.id, tostring(s.c), T('leftWord'), pctText(s),
        wheelsText(s), L.avgKm(s.ret or s.km), mark)
      if cfg.PARC_FERME == 1 and rec.best and rec.best.set == s.id and sesType ~= L.SES.RACE then
        line = line .. ' ' .. T('forRaceTxt')
      end
      ui.text(line)
      if canFit and (not cur or cur.id ~= s.id) and sameC(s.c, c) then
        ui.sameLine()
        if ui.button(T('fit') .. '##' .. s.id) then applyChoice({ kind = 'used', id = s.id }) end
      end
    end
    if not canFit then ui.textWrapped(T('fitOnlyBox')) end
    if pendingNew and #L.usedSetsFor(rec.sets, c) == 0 then ui.textWrapped(T('noUsed', c)) end
    if sesType == L.SES.RACE then
      ui.text(T('pitChip', choiceText(effectivePlan())))
      for i, ch in ipairs(pitChoices()) do
        if ui.button(choiceText(ch) .. '##plan' .. i) then plan = ch; planShownUntil = gameS() + 6 end
        if i % 3 ~= 0 then ui.sameLine() end
      end
      ui.newLine()
    end
  end
  ui.separator()
  ui.text(T('keysInfo', keyLabel(keys.prev, '['), keyLabel(keys.next, ']')))
  if keys.prev then pcall(keys.prev.control, keys.prev, vec2(120, 0)) end
  ui.sameLine()
  if keys.next then pcall(keys.next.control, keys.next, vec2(120, 0)) end
  ui.separator()
  ui.text(T('look'))
  if ui.checkbox(T('showPanel'), look.panel) then look.panel = not look.panel end
  if ui.checkbox(T('plain'), look.plain) then look.plain = not look.plain end
  local v = ui.slider('##frrx', look.x * 100, 5, 95, T('posX') .. ': %.0f%%')
  if type(v) == 'number' and v ~= look.x * 100 then look.x = v / 100 end
  v = ui.slider('##frry', look.y * 100, 2, 95, T('posY') .. ': %.0f%%')
  if type(v) == 'number' and v ~= look.y * 100 then look.y = v / 100 end
  v = ui.slider('##frrs', look.scale * 100, 50, 200, T('scale') .. ': %.0f%%')
  if type(v) == 'number' and v ~= look.scale * 100 then look.scale = v / 100 end
  if ui.button(T('resetLook')) then
    look.x, look.y, look.scale = LOOK_DEFAULT.x, LOOK_DEFAULT.y, LOOK_DEFAULT.scale
  end
  ui.sameLine()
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
  local states = L.text(lang, 'admSetup')
  for _, r in ipairs(adminList.items) do
    local pf = L.parcFermeSet(r)
    local pfs = ''
    for _, s in ipairs(pf and r.sets or {}) do
      if s.id == pf.id then
        local p = L.setLeftPct(s)
        pfs = p and T('pctFmt', p) or string.format('%.1f km', L.avgKm(pf.km))
      end
    end
    ui.textWrapped(string.format(T('admRow'), tostring(r.name), r.best and L.formatLap(r.best.ms) or '-',
      pf and tostring(pf.c) or '-', pfs, #(r.sets or {}), states[L.raceSetupState(r)] or '-'))
  end
  local pit = L.pitStartList(adminList.items)
  ui.separator()
  local list = #pit > 0 and table.concat(pit, ', ') or T('noneWord')
  ui.textWrapped(T('admPit', list))
  if ui.button(T('admCopy')) then
    pcall(ui.setClipboardText, string.format(T('admPit'), list))
    msg = { text = T('admCopied'), ok = true }
  end
end

ui.registerOnlineExtra(ui.Icons.Settings, T('winTitle'), nil, driverUI, nil, ui.OnlineExtraFlags.Tool,
  ui.WindowFlags.None, vec2(480, 640))
ui.registerOnlineExtra(ui.Icons.Settings, T('adminTitle'), function() return isAdmin() end, adminUI, nil,
  ui.OnlineExtraFlags.Tool, ui.WindowFlags.None, vec2(520, 520))

resetSession()
log('v' .. VERSION .. ' start')
