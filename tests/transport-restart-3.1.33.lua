-- Reproduce / verify the r1 "please restart the band" loop on 3.1.33.
--
-- Usage (from the repo root):
--   lua5.4 tests/transport-restart-3.1.33.lua [transport-file] [old|fixed]
--   old   : assert the r1 behaviour (errors persist across a restart).
--   fixed : assert the r2 behaviour (stale state is evicted, start recovers).
--
-- The fixture models the two on-band facts the r1 code gets wrong:
--   * NSH `mkdir` has no -p: it FAILS (EEXIST) when the directory already
--     exists, so a lock dir left behind by an earlier attempt poisons every
--     later attempt.
--   * /tmp survives a restart on this firmware (proven by the user report:
--     one restart did not clear the screen), so a stale
--     /tmp/o66-native-ble-lock/owner record is re-read after every reboot.
-- A simulated restart therefore clears the RAM memory image (the resident
-- task is dead) but keeps files and directories.
--
-- Scenarios:
--   A  stale owner from the previous official install (3.1.28 r8: 3500 B,
--      CRC 0xc5a06657) vs the r1 payload (3672 B, CRC 0x11220ffc).
--      r1: version check fires, restart does not help, same error forever.
--      r2: evict the stale owner and re-install the resident payload.
--   B  lock dir exists but no owner (native.run failed once, e.g. a loader
--      check, leaving the dir behind).
--      r1: mkdir fails forever -> "BLE 启动记录不完整" after every restart.
--      r2: mkdir result is ignored; a probe file proves the dir is usable.
--   C  owner matches (r1 CRC/size) but the resident is dead after reboot.
--      r1: header check fails -> "BLE owner mismatch" (other screen).
--      r2: header mismatch is treated as "resident absent" and the payload
--      is re-installed once. A header-valid but code-corrupt resident is
--      still REFUSED (see tests/integration-3.1.33.lua), never re-installed.
local transport_file = arg[1] or 'lua/transport.lua'
local mode = arg[2] or 'old'
assert(mode == 'old' or mode == 'fixed', 'mode must be old|fixed')
local BLE = dofile(transport_file)
local profile = dofile('dist-3.1.33/profile.lua')
local f = assert(io.open('dist-3.1.33/payload.bin', 'rb'))
local image = f:read('a'); f:close()
assert(#image == 3672 and profile.image_crc == 0x11220ffc, 'unexpected r1 payload')

local checks = 0
local function check(value, message)
  assert(value, message); checks = checks + 1
end

local R8_CRC, R8_SIZE = 0xc5a06657, 3500

local function fixture()
  local code = 0x3c800000
  local base = code + #image
  local memory, files, dirs = {}, {}, { ['/tmp'] = true }
  local native_calls, native_fail_next = 0, false
  local function put_bytes(a, data)
    for i = 1, #data do memory[a + i - 1] = data:byte(i) end
  end
  local function get_bytes(a, n)
    local b = {}
    for i = 0, n - 1 do b[#b + 1] = string.char(memory[a + i] or 0) end
    return table.concat(b)
  end
  local function put(a, v) put_bytes(a, string.pack('<I4', v)) end
  local function word(a) return string.unpack('<I4', get_bytes(a, 4)) end
  local function parent(path) return path:match('^(.+)/[^/]+$') end
  local ioa = {}
  function ioa.read(path) return files[path] end
  function ioa.remove(path) files[path] = nil end
  function ioa.write(path, data)
    if not dirs[parent(path)] then return false end
    files[path] = data; return true
  end
  function ioa.run(cmd)
    local dir = cmd:match('^mkdir (%S+)$')
    if dir then
      if dirs[dir] then return false end -- NSH mkdir: EEXIST, no -p
      dirs[dir] = true; return true
    end
    local address, value = cmd:match('^mw (%x+)=(%x+)$')
    if address then put(tonumber(address, 16), tonumber(value, 16)); return true end
    local address2, n, path = cmd:match('^mw (%x+) (%x+) > (.+)$')
    assert(address2, cmd)
    address2, n = tonumber(address2, 16), tonumber(n, 16)
    local lines = {}
    for offset = 0, n - 1, 4 do
      lines[#lines + 1] = string.format('  0x%08x = 0x%08x', address2 + offset, word(address2 + offset))
    end
    files[path] = table.concat(lines, '\n') .. '\n'
    return true
  end
  -- Fake native loader: writes the resident copy into the heap and returns
  -- its base, exactly what loader.run() hands back on success.
  local native = {}
  function native.run(_, _, _, _, _)
    native_calls = native_calls + 1
    if native_fail_next then native_fail_next = false; return false, 'native payload rc=-1' end
    put_bytes(code, image); put(code + 4, base)
    put(base + 32, 0x36424c45); put(base + 36, 0x10004)
    put(base + 40, #image); put(base + 44, profile.image_crc)
    put(base + 56, 1); put(base + 596, 2); put(base + 620, 0)
    put(base + 636, 0); put(base + 640, 0)
    return true, { output = base }
  end
  local function boot()
    -- A (re)boot: RAM is fresh, the heap descriptor is recreated by the
    -- firmware, but /tmp files and directories survive (the r1 finding).
    memory = {}
    put(profile.umem_slot, profile.umem_descriptor)
  end
  boot()
  local api = {
    files = files, dirs = dirs, base = base, code = code,
    new = function() return BLE.new(native, profile, image, ioa) end,
    restart = boot,
    fail_next_native = function() native_fail_next = true end,
    native_calls = function() return native_calls end,
    owner = function() return files['/tmp/o66-native-ble-lock/owner'] end,
  }
  return api
end

local function start_err(t)
  local ok, err = pcall(function() return t.new().start() end)
  return ok, tostring(err)
end

-- Scenario A: stale r8 owner record.
do
  local t = fixture()
  local old_base = 0x3c810000
  t.dirs['/tmp/o66-native-ble-lock'] = true
  t.files['/tmp/o66-native-ble-lock/owner'] =
    string.format('%08x %08x %d\n', old_base, R8_CRC, R8_SIZE)
  local ok, err = start_err(t)
  if mode == 'old' then
    check(not ok and err:find('驻留版本不同', 1, true),
      'A/r1: stale r8 owner must hit the version error, got: ' .. err)
    t.restart()
    local ok2, err2 = start_err(t)
    check(not ok2 and err2 == err,
      'A/r1: restart must NOT clear the stale-owner loop, got: ' .. err2)
    print('A reproduced (r1): stale r8 owner -> version error, restart does not help')
  else
    check(ok, 'A/r2: stale r8 owner must be evicted and re-installed, got: ' .. err)
    check(t.owner():find('11220ffc', 1, true) and t.owner():find('3672', 1, true),
      'A/r2: owner must be rewritten with the r1 CRC/size')
    local ok2, err2 = start_err(t)
    check(ok2, 'A/r2: second start must attach to the fresh resident, got: ' .. err2)
    print('A fixed (r2): stale r8 owner evicted, resident re-installed, attach works')
  end
end

-- Scenario B: lock dir exists, no owner (native.run failed once before).
do
  local t = fixture()
  t.fail_next_native()
  local ok, err = start_err(t)
  check(not ok and err:find('native payload rc', 1, true),
    'B setup: first start must fail in native.run, got: ' .. tostring(ok) .. ' ' .. err)
  check(t.dirs['/tmp/o66-native-ble-lock'] and not t.owner(),
    'B setup: failed native.run leaves the lock dir with no owner')
  local ok2, err2 = start_err(t)
  if mode == 'old' then
    check(not ok2 and err2:find('启动记录不完整', 1, true),
      'B/r1: second start must fail at mkdir, got: ' .. err2)
    t.restart()
    local ok3, err3 = start_err(t)
    check(not ok3 and err3 == err2,
      'B/r1: restart must NOT clear the mkdir loop, got: ' .. err3)
    print('B reproduced (r1): lock dir without owner -> mkdir error, restart does not help')
  else
    check(ok2, 'B/r2: existing lock dir must not block a retry, got: ' .. err2)
    check(t.owner():find('11220ffc', 1, true),
      'B/r2: retry must install the resident and write the owner')
    print('B fixed (r2): lock dir without owner -> retry installs cleanly')
  end
end

-- Scenario C: matching owner, resident dead after reboot.
do
  local t = fixture()
  local ok, err = start_err(t)
  check(ok, 'C setup: fresh start must succeed, got: ' .. err)
  check(t.owner():find('11220ffc', 1, true), 'C setup: owner must record the r1 CRC')
  t.restart()
  local ok2, err2 = start_err(t)
  if mode == 'old' then
    check(not ok2 and err2:find('BLE owner mismatch', 1, true),
      'C/r1: start after reboot must fail the header check, got: ' .. err2)
    print('C reproduced (r1): matching owner + dead resident -> owner mismatch after reboot')
  else
    check(ok2, 'C/r2: dead resident after reboot must be re-installed, got: ' .. err2)
    print('C fixed (r2): matching owner + dead resident -> re-installed, attach works')
  end
end

print((mode == 'old' and 'REPRODUCTION' or 'FIX VERIFIED') .. ': ' .. checks
  .. ' assertions passed (' .. mode .. ' behaviour confirmed)')
