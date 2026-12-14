-- r3: every loader check must fail with its own distinct [CODE], so the
-- next on-band photo names the failing check. Drives lua/loader-3.1.33.lua
-- with a stub io_adapter: firmware words come from vela_ap.bin, RAM/SCB
-- words from an overrideable map. Stops before the UpVal stage (a stub
-- cannot model a real Lua string's memory layout); the full path is
-- covered by tests/firmware-3.1.33.py::test_lua_firmware_transport_integration.
local ROOT = arg and arg[0] and arg[0]:match('^(.*)/tests/') or '.'
ROOT = '/home/hatch/workspace/MiBandBLE'
local loader = dofile(ROOT .. '/lua/loader-3.1.33.lua')
local profile = dofile(ROOT .. '/dist-3.1.33/profile.lua')
local image = io.open(ROOT .. '/dist-3.1.33/payload.bin', 'rb'):read('*a')
local fw = io.open(ROOT .. '/firmware/vela_ap.bin', 'rb'):read('*a')
local BASE = 0x0c0a0000

local function base_map()
    local m = {
        [0xe000ed90] = 0x800, [0xe000ed94] = 5, [0xe000edc0] = 0x00447722,
        [0x07ffa000] = 1, [0x07ffc000] = 1,
        [0x20093708] = 0x3c336f00, [0x200c9970] = 0x0f,
        [0x3c336f00 + 0x1c] = 0x3c337078, [0x3c336f00 + 0x20] = 0x3cfefff8,
    }
    return m
end

local function make_io(overrides, fprint_bad_addr)
    local files = { ['/etc/build.prop'] = 'ro.build.version=3.1.33\n' }
    local map = base_map()
    for k, v in pairs(overrides or {}) do map[k] = v end
    local function rd(addr)
        if map[addr] ~= nil then return map[addr] end
        local off = addr - BASE
        if off >= 0 and off + 4 <= #fw then
            return string.unpack('<I4', fw, off + 1)
        end
        return 0
    end
    local ioa = {}
    function ioa.run(cmd)
        local addr, n, path = cmd:match('^mw (%x+) (%x+) > (%S+)$')
        if addr then
            addr, n = tonumber(addr, 16), tonumber(n, 16)
            local lines = {}
            for i = 0, n / 4 - 1 do
                local a = addr + i * 4
                local v = rd(a)
                if fprint_bad_addr and a == fprint_bad_addr then v = v ~ 1 end
                lines[#lines + 1] = string.format('  0x%08x = 0x%08x', a, v)
            end
            files[path] = table.concat(lines, '\n') .. '\n'
            return true
        end
        if cmd:match('^mw %x+=%x+$') then return true end
        if cmd:match('^exec 0x%x+$') then return true end
        if cmd:match('^mkdir ') then return true end
        return false
    end
    function ioa.read(path) return files[path] end
    function ioa.remove(path) files[path] = nil end
    function ioa.write(path, data) files[path] = data return true end
    return ioa
end

local passed, failed = 0, 0
local function expect(name, want_code, fn)
    local ok, r = fn()
    local err = ok and '(no error)' or tostring(r)
    local code = err:match('%[([A-Z][A-Z0-9%-]*)%]')
    if not ok and code == want_code then
        passed = passed + 1
    else
        failed = failed + 1
        print(string.format('FAIL %s: want [%s], got ok=%s err=%s', name, want_code, tostring(ok), err))
    end
end
local function run(p, img, ioa)
    return loader.run(p, img, 0x1234, ioa, function() end)
end
local function copy(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end

expect('TARGET', 'TARGET', function()
    local p = copy(profile); p.target_id = 'xiaomi-band-10-3.1.28'
    return run(p, image, make_io())
end)
expect('RES-MISMATCH', 'RES-MISMATCH', function()
    local bad = image:sub(1, 100) .. string.char(image:byte(101) ~ 1) .. image:sub(102)
    return run(profile, bad, make_io())
end)
expect('FW-VERSION', 'FW-VERSION', function()
    local ioa = make_io()
    -- rebuild io with a 3.1.28 build.prop: simplest is to override read
    local orig = ioa.read
    ioa.read = function(path)
        if path == '/etc/build.prop' then return 'ro.build.version=3.1.28\n' end
        return orig(path)
    end
    return run(profile, image, ioa)
end)
expect('FPRINT', 'FPRINT-0C0A1800', function()
    return run(profile, image, make_io(nil, 0x0c0a1800))
end)
expect('MPU-CTRL', 'MPU-CTRL', function() return run(profile, image, make_io({ [0xe000ed94] = 3 })) end)
expect('MAIR0', 'MAIR0', function() return run(profile, image, make_io({ [0xe000edc0] = 0 })) end)
expect('MPU-TYPE', 'MPU-TYPE', function() return run(profile, image, make_io({ [0xe000ed90] = 0x700 })) end)
expect('MPU-OWN', 'MPU-OWN', function() return run(profile, image, make_io({ [0x200c9970] = 0x07 })) end)
expect('CACHE-FFA0', 'CACHE-FFA0', function() return run(profile, image, make_io({ [0x07ffa000] = 0 })) end)
expect('UMEM-DESC', 'UMEM-DESC', function() return run(profile, image, make_io({ [0x20093708] = 0x3c336f01 })) end)
expect('UMEM-BOUNDS', 'UMEM-BOUNDS', function()
    return run(profile, image, make_io({ [0x3c336f00 + 0x1c] = 0x3c337000 }))
end)
-- main.lua show_error extracts the FIRST [CODE]: the loader code must win
-- over transport's [NO-OWNER] trigger suffix.
do
    local err = 'unexpected MPU region ownership [MPU-OWN] [NO-OWNER]'
    local code = err:match('%[([A-Z][A-Z0-9%-]*)%]')
    if code == 'MPU-OWN' then passed = passed + 1
    else failed = failed + 1 print('FAIL code precedence: got ' .. tostring(code)) end
end

print(string.format('LOADER-CODES: %d passed, %d failed', passed, failed))
assert(failed == 0)
