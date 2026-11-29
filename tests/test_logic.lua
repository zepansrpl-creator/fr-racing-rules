-- Testy czystej logiki FR Racing Rules (uruchamiane poza grą: luajit tests/test_logic.lua)
FRR_TEST = true
local L = dofile('fr_racing_rules.lua')

local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1 else fail = fail + 1; print('FAIL: ' .. name) end
end

-- konfiguracja
local cfg = L.readConfig(nil)
check('domyślny język EN', cfg.LANGUAGE == 'EN')
check('domyślnie weekend', cfg.TYRE_SETS_SCOPE == 'WEEKEND')
check('domyślne wolne pozycje', #cfg.FREE == 3)
local c2 = L.readConfig(function(k, v)
  if k == 'LANGUAGE' then return 'pl' end
  if k == 'TYRE_SETS' then return '4' end
  if k == 'TYRE_SETS_SCOPE' then return 'session' end
  if k == 'STORE_URL' then return ' https://x.workers.dev/ ' end
  return v
end)
check('język PL', c2.LANGUAGE == 'PL')
check('limit z tekstu', c2.TYRE_SETS == 4)
check('zakres sesja', c2.TYRE_SETS_SCOPE == 'SESSION')
check('adres bez ukośnika i spacji', c2.STORE_URL == 'https://x.workers.dev')
check('nieznany zakres = weekend', L.readConfig(function(k, v) if k == 'TYRE_SETS_SCOPE' then return 'xyz' end return v end).TYRE_SETS_SCOPE == 'WEEKEND')

-- wolne pozycje setupu
local free = L.split('FUEL,PRESSURE_*,FRONT_BIAS', ',')
check('paliwo wolne', L.isFree('FUEL', free))
check('ciśnienie wolne (wzorzec)', L.isFree('PRESSURE_LF', free))
check('balans wolny', L.isFree('front_bias', free))
check('pochylenie zablokowane', not L.isFree('CAMBER_LF', free))
check('mieszanka zablokowana', not L.isFree('COMPOUND', free))

-- porównanie setupu
local ref = { COMPOUND = 1, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -17, FRONT_BIAS = 63, ARB_FRONT = 22 }
local same = { COMPOUND = 1, FUEL = 40, PRESSURE_LF = 28, CAMBER_LF = -17, FRONT_BIAS = 60, ARB_FRONT = 22 }
check('zmiana tylko wolnych = zgodny', #L.setupDiff(ref, same, free) == 0)
local bad = { COMPOUND = 2, FUEL = 25, PRESSURE_LF = 26, CAMBER_LF = -15, FRONT_BIAS = 63, ARB_FRONT = 22 }
local d = L.setupDiff(ref, bad, free)
check('wykryte zmiany mieszanki i pochylenia', #d == 2 and d[1] == 'CAMBER_LF' and d[2] == 'COMPOUND')
check('brak wzorca = brak różnic', #L.setupDiff(nil, bad, free) == 0)
check('brak pozycji w aktualnym nie liczy się', #L.setupDiff({ X = 1 }, {}, free) == 0)

-- limity kompletów
local lim = L.parseCompoundLimits('S:3, m:2 ,H:1,bzdura')
check('limity mieszanek', lim.S == 3 and lim.M == 2 and lim.H == 1)
local sets = {
  { id = 1, c = 'S', ses = 'P', km = { 5, 5, 5, 5 } },
  { id = 2, c = 'S', ses = 'Q', km = { 3, 3, 3, 3 } },
  { id = 3, c = 'M', ses = 'Q', km = { 1, 1, 1, 1 } },
}
local cw = L.readConfig(function(k, v)
  if k == 'TYRE_SETS' then return 3 end
  if k == 'TYRE_SETS_COMPOUNDS' then return 'S:2' end
  return v
end)
local total, per = L.setsLeft(sets, cw, 'Q', 'S')
check('weekend: zostało 0 łącznie', total == 0)
check('weekend: zostało 0 miękkich', per == 0)
check('weekend: nowy komplet niedozwolony', not L.newSetAllowed(sets, cw, 'Q', 'S'))
local cs = L.readConfig(function(k, v)
  if k == 'TYRE_SETS' then return 3 end
  if k == 'TYRE_SETS_SCOPE' then return 'SESSION' end
  return v
end)
total = L.setsLeft(sets, cs, 'Q', 'S')
check('sesja: liczą się tylko kwalifikacje', total == 1)
check('sesja: nowy komplet dozwolony', L.newSetAllowed(sets, cs, 'Q', 'S'))
check('wyścig w zakresie sesji: pełny limit', L.setsLeft(sets, cs, 'R', 'S') == 3)
check('bez limitów zawsze wolno', L.newSetAllowed(sets, cfg, 'Q', 'S'))
local _, perM = L.setsLeft(sets, cw, 'Q', 'M')
check('mieszanka bez limitu = nil', perM == nil)
check('tekst: bez limitu', L.leftText('EN', nil, nil) == 'unlimited')
check('tekst: mniejsza z dwóch', L.leftText('EN', 3, 1) == '1')
check('tekst: nie mniej niż 0', L.leftText('EN', -1, nil) == '0')

-- wymiana opon
check('nowe opony wykryte', L.tyresReset({ 4, 4, 4, 4 }, { 0, 0, 0, 0 }))
check('jazda to nie wymiana', not L.tyresReset({ 4, 4, 4, 4 }, { 4.1, 4.1, 4.1, 4.1 }))
check('mały spadek to nie wymiana', not L.tyresReset({ 0.2, 0.2, 0.2, 0.2 }, { 0, 0, 0, 0 }))
check('brak poprzedniego stanu', not L.tyresReset(nil, { 0, 0, 0, 0 }))

-- najlepsze okrążenie
check('pierwsze ważne okrążenie', L.isBetterLap(nil, 90000, true))
check('nieważne się nie liczy', not L.isBetterLap(nil, 80000, false))
check('wolniejsze się nie liczy', not L.isBetterLap({ ms = 85000 }, 86000, true))
check('szybsze się liczy', L.isBetterLap({ ms = 85000 }, 84000, true))

-- parc fermé: komplet z najlepszym okrążeniem, przebieg z powrotu do boksu
local rec = {
  sets = {
    { id = 1, c = 'S', km = { 9, 9, 9, 9 }, ret = { 8, 8, 8, 8 } },
    { id = 2, c = 'M', km = { 6, 6, 6, 6 }, ret = { 5, 5.5, 5, 5 } },
  },
  best = { set = 2, ms = 84000 },
}
local pf = L.parcFermeSet(rec)
check('parc fermé: komplet najlepszego okrążenia', pf and pf.id == 2 and pf.c == 'M')
check('parc fermé: przebieg z powrotu do boksu', pf and pf.km[2] == 5.5)
rec.sets[2].ret = nil
check('parc fermé: bez powrotu do boksu = aktualny', L.parcFermeSet(rec).km[1] == 6)
check('parc fermé: brak czasu', L.parcFermeSet({ sets = {} }) == nil)
check('parc fermé: brak danych', L.parcFermeSet(nil) == nil)

-- używane komplety
local used = L.usedSetsFor({
  { id = 1, c = 'S', km = { 9, 9, 9, 9 } },
  { id = 2, c = 'S', km = { 2, 2, 2, 2 } },
  { id = 3, c = 'M', km = { 1, 1, 1, 1 } },
  { id = 4, c = 's', km = { 5, 5, 5, 5 }, ret = { 1, 1, 1, 1 } },
}, 'S', 2)
check('używane: tylko ta mieszanka, bez założonego', #used == 2)
check('używane: od najmniej zużytego', used[1].id == 4 and used[2].id == 1)
check('średni przebieg', L.avgKm({ 1, 2, 3, 4 }) == 2.5)

-- JSON
local obj = { name = 'Kamil "K" Wierzbowski', sets = { { id = 1, c = 'S', km = { 1.25, 2, 0, 3.5 } } },
  best = { set = 1, ms = 84123, setup = { CAMBER_LF = -17, FUEL = 25 } }, empty = {}, flag = true }
local js = L.jsonEncode(obj)
local back = L.jsonDecode(js)
check('JSON: nazwa z cudzysłowem', back and back.name == obj.name)
check('JSON: liczby', back and back.sets[1].km[1] == 1.25 and back.sets[1].km[4] == 3.5)
check('JSON: setup', back and back.best.setup.CAMBER_LF == -17)
check('JSON: wartość logiczna', back and back.flag == true)
check('JSON: polskie znaki', L.jsonDecode(L.jsonEncode({ n = 'Łódź żółć' })).n == 'Łódź żółć')
check('JSON: \\u z innego źródła', L.jsonDecode('{"n":"\\u0141\\u00f3d\\u017a"}').n == 'Łódź')
check('JSON: lista rekordów', #L.jsonDecode('[{"a":1},{"a":2}]') == 2)
check('JSON: zepsuty = nil', L.jsonDecode('{"a":') == nil)
check('JSON: pusty obiekt', type(L.jsonDecode('{}')) == 'table')

-- identyfikator weekendu
check('weekend z konfiguracji', L.eventId({ EVENT_ID = 'Liga Copa 106 / R5' }, 'x', 'y', 'z') == 'liga-copa-106-r5')
check('weekend automatyczny', L.eventId({ EVENT_ID = '' }, 'FR Server', 'ks_silverstone', '2026-11-29')
  == 'fr-server-ks_silverstone-2026-11-29')

-- czas okrążenia
check('format czasu', L.formatLap(84123) == '1:24.123')
check('brak czasu', L.formatLap(nil) == '-')

-- teksty w obu językach
local function sameKeys(a, b)
  for k, v in pairs(a) do
    if b[k] == nil or type(b[k]) ~= type(v) then return false end
    if type(v) == 'table' and not sameKeys(v, b[k]) then return false end
  end
  return true
end
check('wszystkie teksty PL mają EN', sameKeys(L.TEXT.PL, L.TEXT.EN))
check('wszystkie teksty EN mają PL', sameKeys(L.TEXT.EN, L.TEXT.PL))
check('wymagany komunikat o setupie (PL)', L.text('PL', 'setupBadInfo'):find('pit lane', 1, true) ~= nil)

print(string.format('logika: pass=%d fail=%d', pass, fail))
os.exit(fail == 0 and 0 or 1)
