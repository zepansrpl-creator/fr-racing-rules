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

-- 0.3.0: deszcz
local cr = L.readConfig(function(k, v) if k == 'TYRE_SETS' then return 1 end return v end)
check('deszczowe rozpoznane', L.isWet('W', cr) and L.isWet('Wet (WET)', cr) and L.isWet('Inter', cr))
check('suche nie są deszczowe', not L.isWet('S', cr) and not L.isWet('M', cr))
local rs = { { id = 1, c = 'S', ses = 'Q', km = { 1, 1, 1, 1 } }, { id = 2, c = 'W', ses = 'Q', km = { 1, 1, 1, 1 } } }
check('deszczowe poza limitem (nowy S niedozwolony)', not L.newSetAllowed(rs, cr, 'Q', 'S'))
check('deszczowe poza limitem (nowy W dozwolony)', L.newSetAllowed(rs, cr, 'Q', 'W'))
check('deszczowe nie liczą się do limitu', L.setsLeft(rs, cr, 'Q', 'S') == 0 and #L.countedSets(rs, cr, 'Q') == 1)
local crOff = L.readConfig(function(k, v) if k == 'TYRE_SETS' then return 1 end if k == 'WET_FREE' then return 0 end return v end)
check('WET_FREE=0: deszczowe w limicie', not L.newSetAllowed({ rs[1] }, crOff, 'Q', 'W'))
check('pada', L.raining(0.3, 0) and L.raining(0, 0.5))
check('sucho', not L.raining(0, 0) and not L.raining(nil, nil))

-- 0.3.0: ile zostało
check('zostało: nowa 100%', L.leftPct(0) == 100)
check('zostało: zużyta 0%', L.leftPct(1) == 0 and L.leftPct(1.4) == 0)
check('zostało: 38%', L.leftPct(0.62) == 38)
local ws = { id = 1, c = 'S', km = { 3, 3, 3, 3 }, w = { 0.5, 0.5, 0.5, 0.5 }, rw = { 0.6, 0.62, 0.66, 0.64 } }
local wp = L.setWheelsPct(ws)
check('zostało na kołach z powrotu do boksu', wp[1] == 40 and wp[2] == 38 and wp[3] == 34)
check('zostało średnio', L.setLeftPct(ws) == 37)
check('bez danych o zużyciu', L.setLeftPct({ km = { 1, 1, 1, 1 } }) == nil)
check('kolory', L.pctLevel(80) == 'ok' and L.pctLevel(50) == 'warn' and L.pctLevel(10) == 'bad' and L.pctLevel(nil) == 'muted')
local fw = L.flatWheels({ fs = { 0, 0.3, 0, 0.01 } })
check('flatspot na PP', #fw == 1 and fw[1] == 2)
check('bez danych o flatspotach', #L.flatWheels({}) == 0)
local usedW = L.usedSetsFor({
  { id = 1, c = 'S', km = { 1, 1, 1, 1 }, rw = { 0.7, 0.7, 0.7, 0.7 } },
  { id = 2, c = 'S', km = { 5, 5, 5, 5 }, rw = { 0.2, 0.2, 0.2, 0.2 } },
}, 'S')
check('używane: od tego, któremu najwięcej zostało', usedW[1].id == 2)

-- 0.3.0: wybór kompletu
local cs2 = L.readConfig(function(k, v) if k == 'TYRE_SETS' then return 4 end return v end)
local pool = {
  { id = 1, c = 'S', ses = 'Q', km = { 4, 4, 4, 4 }, rw = { 0.6, 0.6, 0.6, 0.6 } },
  { id = 2, c = 'S', ses = 'Q', km = { 2, 2, 2, 2 }, rw = { 0.3, 0.3, 0.3, 0.3 } },
  { id = 3, c = 'M', ses = 'Q', km = { 1, 1, 1, 1 }, rw = { 0.1, 0.1, 0.1, 0.1 } },
}
local ch = L.choices(pool, cs2, 'Q', 'S')
check('wybór: nowy + dwa używane S', #ch == 3 and ch[1].kind == 'new' and ch[2].id == 2 and ch[3].id == 1)
local chAll = L.choices(pool, cs2, 'R', nil, 'S')
check('wybór na pitstop: wszystkie mieszanki', #chAll == 4 and chAll[2].id == 3)
pool[4] = { id = 4, c = 'S', ses = 'Q', km = { 0, 0, 0, 0 } }
local ch2 = L.choices(pool, cs2, 'Q', 'S')
check('wybór: po limicie bez nowego', ch2[1].kind == 'used')
check('cykl w przód', L.cycle(ch, ch[1], 1).id == 2)
check('cykl w tył z pierwszego = ostatni', L.cycle(ch, ch[1], -1).id == 1)
check('cykl bez bieżącego = pierwszy', L.cycle(ch, nil, 1).kind == 'new')
check('cykl pustej listy', L.cycle({}, nil, 1) == nil)
check('domyślnie na pitstop: nowy', L.defaultPlan(pool, cfg, 'R', 'S').kind == 'new')
local dp = L.defaultPlan(pool, cs2, 'R', 'S', 4)
check('domyślnie po limicie: najmniej zużyty', dp.kind == 'used' and dp.id == 2)
check('domyślnie: brak używanych', L.defaultPlan({}, L.readConfig(function(k, v)
  if k == 'TYRE_SETS' then return 0 end if k == 'TYRE_SETS_COMPOUNDS' then return 'H:0' end return v end), 'R', 'H') == nil)

-- 0.3.0: ta sama sesja po ponownym połączeniu
local st = L.sessionStart(1000000, 600000)
check('start sesji', st == 999400)
check('ta sama sesja', L.sameSession({ ses = 'Q', st = 999420 }, 'Q', st))
check('inna sesja (start 10 min później)', not L.sameSession({ ses = 'Q', st = 999400 + 600 }, 'Q', st))
check('inny typ sesji', not L.sameSession({ ses = 'P', st = st }, 'Q', st))
check('brak danych', not L.sameSession(nil, 'Q', st))

-- 0.3.0: tabela setupu
local spins = {
  { name = 'CAMBER_LF', label = 'Camber LF', value = -12, displayMultiplier = 0.1, units = '°' },
  { name = 'ARB_FRONT', label = 'Anti-roll bar front', value = 3, min = 0, items = { 'Soft', 'Medium', 'Hard', 'Very hard' } },
  { name = 'FUEL', label = 'Fuel', value = 40, displayMultiplier = 1, units = 'L' },
  { name = 'WING', label = '', value = 5 },
}
local rows = L.setupRows({ CAMBER_LF = -17, ARB_FRONT = 1, FUEL = 25, WING = 4 }, spins, cfg.FREE)
check('tabela: trzy różnice bez paliwa', #rows == 3)
check('tabela: pochylenie po kolei alfabetycznie', rows[1].name == 'ARB_FRONT' and rows[2].name == 'CAMBER_LF')
check('tabela: wartości z listy', rows[1].now == 'Very hard' and rows[1].want == 'Medium')
check('tabela: mnożnik i jednostka', rows[2].now == '-1.2 °' and rows[2].want == '-1.7 °')
check('tabela: brak etykiety = nazwa', rows[3].label == 'WING' and rows[3].want == '4')
check('format: zero', L.fmtSpin({ displayMultiplier = 0.1 }, 0) == '0')

-- 0.3.0: admin
check('admin: stany setupu', L.raceSetupState({ rs = { d = 0 } }) == 'ok' and L.raceSetupState({ rs = { d = 2 } }) == 'diff'
  and L.raceSetupState({ rs = { d = 2, pit = true } }) == 'pit' and L.raceSetupState({}) == 'none')
local pl = L.pitStartList({ { name = 'Zenek', rs = { pit = true } }, { name = 'Adam', rs = { pit = true } },
  { name = 'Ola', rs = { d = 0 } } })
check('admin: lista startu z alei', #pl == 2 and pl[1] == 'Adam')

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
