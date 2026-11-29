-- FR Racing Rules – skrypt testowy możliwości CSP (diagnostyka, nie do wyścigów).
-- (c) 2026 Maciej Szczepaniak. All rights reserved.
--
-- Sprawdza, czy skrypt z serwera może: zmieniać zużycie opon, odczytać setup,
-- wykryć zmianę opon, przenieść auto do boksu i łączyć się z siecią.
-- Okno: menu dodatków czatu → „FR Racing Rules – test”.

local report = {}
local events = {}
local function add(k, v) report[#report + 1] = k .. ': ' .. tostring(v) end
local function try(name, fn)
  local ok, res = pcall(fn)
  if ok then return res end
  events[#events + 1] = name .. ' BŁĄD: ' .. tostring(res)
  return nil
end
local function ev(t) events[#events + 1] = string.format('[%.1f s] %s', os.clock(), t) end

local function wheelsText()
  local c = ac.getCar(0)
  local t = {}
  for i = 0, 3 do
    local w = c.wheels[i]
    t[#t + 1] = string.format('%d: zużycie %.4f, virtualKM %.2f', i, w.tyreWear or -1, w.tyreVirtualKM or -1)
  end
  return table.concat(t, ' | ')
end

local function buildReport()
  report = {}
  local c = ac.getCar(0)
  add('CSP', try('wersja', function() return ac.getPatchVersion() .. ' (' .. ac.getPatchVersionCode() .. ')' end))
  add('physics.allowed', try('allowed', function() return physics.allowed() end))
  add('sesja', try('sesja', function() return ac.getSim().raceSessionType end))
  add('mieszanka', try('mieszanka', function() return c.compoundIndex .. ' ' .. tostring(ac.getTyresName(0, -1)) end))
  add('opony', try('opony', wheelsText))
  add('setup do edycji', try('setupEdit', function() return ac.isSetupAvailableToEdit() end))
  add('stan setupu', try('setupState', function() return ac.getCarSetupState() end))
  local sp = try('spinners', function() return ac.getSetupSpinners() end)
  if sp then
    add('liczba pozycji setupu', #sp)
    local names = {}
    for i = 1, math.min(#sp, 60) do names[#names + 1] = sp[i].name .. '=' .. tostring(sp[i].value) end
    add('setup', table.concat(names, ', '))
  end
  local s = try('stringify', function() return ac.stringifyCurrentSetup(false, false) end)
  add('setup jako tekst (znaki)', s and #s or 'brak')
  add('w alei / w boksie', tostring(c.isInPitlane) .. ' / ' .. tostring(c.isInPit))
end

try('onTyresSetChange', function()
  ac.onTyresSetChange(-1, function(car, set, short, long)
    ev(string.format('zmiana opon: auto %d, komplet %d, %s (%s)', car, set, tostring(short), tostring(long)))
  end)
end)
try('onSetupFile', function()
  ac.onSetupFile(function(op, file) ev('setup ' .. tostring(op) .. ': ' .. tostring(file)) end)
end)

local pendingRead = nil

function script.update(dt)
  if pendingRead and os.clock() > pendingRead then
    pendingRead = nil
    ev('po zmianie: ' .. wheelsText())
  end
end

local function toolUI()
  if ui.button('Odśwież raport') then buildReport() end
  ui.sameLine()
  if ui.button('Kopiuj raport') then
    buildReport()
    ac.setClipboardText(table.concat(report, '\n') .. '\n--- zdarzenia ---\n' .. table.concat(events, '\n'))
  end
  ui.separator()
  ui.text('Testy (najlepiej w treningu, w boksie):')
  if ui.button('1. Ustaw zużycie opon: 30 km') then
    try('setTyresVirtualKM', function() physics.setTyresVirtualKM(0, nil, 30) end)
    ev('ustawiono 30 km'); pendingRead = os.clock() + 1
  end
  if ui.button('2. Nowe opony (0 km)') then
    try('setTyresVirtualKM0', function() physics.setTyresVirtualKM(0, nil, 0) end)
    ev('ustawiono 0 km'); pendingRead = os.clock() + 1
  end
  if ui.button('3. Przenieś auto do boksu') then
    try('teleport', function() physics.teleportCarTo(0, ac.SpawnSet.Pits, true) end)
    ev('teleport do boksu wywołany')
  end
  if ui.button('4. Test połączenia z siecią') then
    try('web', function()
      web.get('https://raw.githubusercontent.com/zepansrpl-creator/fr-standing-start/main/LICENSE', function(err, res)
        ev('sieć: ' .. (err and ('błąd ' .. tostring(err)) or ('OK, status ' .. tostring(res.status))))
      end)
    end)
    ev('zapytanie wysłane')
  end
  ui.separator()
  for _, l in ipairs(report) do ui.textWrapped(l) end
  ui.separator()
  ui.text('Zdarzenia:')
  for i = math.max(1, #events - 15), #events do ui.textWrapped(events[i]) end
end

buildReport()
ui.registerOnlineExtra(ui.Icons.Settings, 'FR Racing Rules – test', nil, toolUI, nil,
  ui.OnlineExtraFlags.Tool, ui.WindowFlags.None, vec2(460, 560))
