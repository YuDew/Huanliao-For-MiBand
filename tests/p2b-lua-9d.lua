-- Test9d root-cause fix (P2B-ONBAND-BUILD9D.md): test9's B'' removal
-- deleted adapter.run/remove/write along with the bttool buttons, but
-- those three are the transport's io channel (lua/transport.lua calls
-- io.run/io.remove/io.write for every NSH `mw` access; the loader
-- needs run/remove/read). transport.start() therefore threw a Lua
-- runtime error ('attempt to call a nil value (field \'remove\')',
-- fresh_install's first io.remove) on every 开始 tap in
-- test9/test9b/test9c; test9c froze it on screen but only the
-- location prefix fit the 48-char window (2026-12-12 photo:
-- '[启动] ...pp/watchface/mar' / 'ket/000000399921//_lua/s').
-- test9d restores the three adapter functions verbatim from test8
-- and strips the 'path:line: ' prefix in show_error (keeping the
-- message tail when it still does not fit).
--   (1) the adapter handed to BLE.new provides run/read/remove/write
--       and each one actually works.
--   (2) the REAL lua/transport.lua boot path, driven with that real
--       adapter, reaches native.run instead of nil-calling: no owner
--       -> '[NO-OWNER]', stale test8-era owner -> '[OWNER-CRC]'.
--       (Before the fix both threw the nil-'remove' runtime error.)
--   (3) a path-prefixed runtime error displays its message, not the
--       path; a long level-0 error keeps the old head display.
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local fake_now = 1000000
local real_time = os.time
os.time = function() return fake_now end

local objects, timer_props, timer_handle = {}, nil, nil
local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2, HIDDEN = 3},
              EVENT = {CLICKED = 1, DELETE = 2, SCREEN_UNLOADED = 3, SCREEN_LOADED = 4,
                       PRESSED = 5, PRESSING = 6, RELEASED = 7, PRESS_LOST = 8},
              ALIGN = {TOP_MID = 1, TOP_LEFT = 2, CENTER = 3}}
function lvgl.HOR_RES() return 212 end
function lvgl.VER_RES() return 520 end
function lvgl.OPA(n) return n end
function lvgl.Font(_, size) return size end
local function object(parent, props, kind)
  local o = {parent = parent, props = props, events = {}, flags = {}, kind = kind}
  function o:set(values) for k, v in pairs(values) do self.props[k] = v end end
  function o:clear_flag(flag) self.flags[flag] = nil end
  function o:add_flag(flag) self.flags[flag] = true end
  function o:onevent(event, fn) self.events[event] = fn end
  objects[#objects + 1] = o
  return o
end
function lvgl.Object(parent, props) return object(parent, props, 'object') end
function lvgl.Label(parent, props) return object(parent, props, 'label') end
function lvgl.Timer(props)
  timer_props = props
  timer_handle = {paused = false, deleted = false}
  function timer_handle:pause() self.paused = true end
  function timer_handle:resume() self.paused = false end
  function timer_handle:delete() self.deleted = true end
  return timer_handle
end

-- Fake transport with fault injection (same shape as p2b-lua-9c.lua),
-- but BLE.new also captures the adapter p2b_main hands it — the exact
-- object whose missing fields caused the test9 boot stuck. The 9b/9c
-- harnesses ignored that argument, which is why the deletion of
-- adapter.run/remove/write passed every suite.
local function fake_transport()
  local t = {closed = false, pending = nil, recovered_from = nil,
             status = 0, completed = nil, srv = nil, sent = {}}
  function t.start(cb)
    if BLE.fail_start then error(BLE.fail_start, 0) end
    t.started = true
  end
  function t.send(op, a, b, data)
    assert(not t.pending, 'BLE request busy or closed')
    t.sent[#t.sent + 1] = op
    t.pending = {op = op}
    return #t.sent
  end
  function t.poll()
    if not t.started then error('BLE not started', 0) end
    if t.fail_poll then error(t.fail_poll, 0) end
    local r = {status = t.status, completed = t.completed, closing = t.closing}
    if t.completed then t.completed = nil; t.pending = nil end
    return r
  end
  function t.peek(offset, count)
    assert(offset == 776 and count == 49, 'peek must read the server block')
    return t.srv
  end
  function t.close() t.closed = true end
  function t.suspend() t.suspended = true end
  function t.resume() t.suspended = false end
  return t
end

local BLE = {made = {}, fail_start = nil, adapter = nil}
function BLE.new(native, profile, image, adapter)
  BLE.adapter = adapter
  local t = fake_transport()
  BLE.made[#BLE.made + 1] = t
  return t
end

_G.native, _G.profile, _G.image, _G.BLE = {}, {}, '', BLE
package.loaded.lvgl = lvgl
local _require = require
require = function(name) if name == 'lvgl' then return lvgl end return _require(name) end

os.remove('/tmp/p2b-test.log')
os.remove('/tmp/o66-native-ble-lock/owner') -- test14 preflight isolation
os.remove('/tmp/bttool-adv.log')
_G.Chat = dofile('lua/chat.lua')
_G.BANDCHAT_APP_MODE = true -- test22: roles live in the app
os.remove('/data/bandchat/history.txt') -- host-only clean conv
dofile('lua/p2b_main.lua')
require = _require

local function visible_texts()
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and not o.flags[lvgl.FLAG.HIDDEN] and o.props.text ~= '' then
      out[#out + 1] = o.props.text
    end
  end
  return table.concat(out, '\n')
end
local function has(text) return visible_texts():find(text, 1, true) ~= nil end
local function click_button(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED] then
      for _, c in ipairs(objects) do
        if c.parent == o and c.props.text == text then o.events[lvgl.EVENT.CLICKED](); return true end
      end
    end
  end
  return false
end

-- Boot into the exact on-band error shape (test9c photo, 2026-12-12):
-- short_src-truncated face script path + line + runtime message.
-- BLE.new captures the real adapter before start() throws.
BLE.fail_start = '...pp/watchface/market/000000399921//_lua/script.lua:256: ' ..
                 "attempt to call a nil value (field 'remove')"
check(click_button('对方  暂无消息'), 'conv row clickable')
check(has('我是广播端'), 'boot button shown')
check(click_button('手动分步'), 'boot button clickable (adapter capture)')
local adapter = BLE.adapter
check(type(adapter) == 'table', 'adapter handed to BLE.new')

-- (3) Display: the path-prefixed runtime error shows its message
-- tail, not the path.
check(has('设备未响应'), 'prefixed runtime error shows 设备未响应')
check(has('[启动]'), 'prefixed runtime error carries the [启动] tag')
check(not has('watchface'), 'location prefix not shown')
check(has("value (field 'remove')"), 'message tail shown (nil field named)')
check(has('ttempt to call a ni'), 'message head-of-tail shown')

-- (1) All four io-channel functions exist and work. transport.lua
-- needs run/read/remove/write; loader-3.1.33.lua needs run/read/remove.
for _, name in ipairs({'run', 'read', 'remove', 'write'}) do
  check(type(adapter[name]) == 'function', 'adapter.' .. name .. ' is a function')
end
local probe = '/tmp/p2b-9d-adapter-probe.txt'
os.remove(probe)
check(adapter.write(probe, 'hello-9d') == true, 'adapter.write writes')
check(adapter.read(probe) == 'hello-9d', 'adapter.read reads back')
check(adapter.run('true') == true, 'adapter.run runs a command (exit 0)')
check(adapter.run('false') == false, 'adapter.run reports failure (exit != 0)')
adapter.remove(probe)
check(adapter.read(probe) == nil, 'adapter.remove deletes')

-- (2) Real transport boot path with the real adapter. A fake native
-- whose run() fails stands in for the loader: start() must REACH it
-- (through io.remove + ensure_lock_dir's io.run/io.write/io.remove)
-- and surface its coded failure. Before the fix, both cases threw
-- 'attempt to call a nil value (field \'remove\')' instead.
local RealBLE = dofile('lua/transport.lua')
local fake_native = {run = function(profile, image, input, io_adapter, progress)
  return false, 'fake loader failure'
end}
local fake_profile = {image_crc = 0x5d384ad2, heap_start = 0x3c337078,
                      heap_end = 0x3cfefff8, umem_slot = 0x20093708,
                      umem_descriptor = 0x3c336f00}
local lock = '/tmp/o66-native-ble-lock'
os.execute('rm -rf ' .. lock)

-- (2a) No owner file (fresh install): fresh_install('NO-OWNER').
local t2a = RealBLE.new(fake_native, fake_profile, 'xxxx', adapter)
local ok2a, err2a = pcall(t2a.start)
check(not ok2a, 'start fails when the loader fails (no owner)')
check(err2a == 'fake loader failure [NO-OWNER]',
      'no-owner boot reaches native.run: ' .. tostring(err2a))

-- (2b) Stale test8-era owner (old size/CRC, payload has moved on):
-- fresh_install('OWNER-CRC') — the exact on-band state at test9.
os.execute('mkdir -p ' .. lock)
local f = assert(io.open(lock .. '/owner', 'wb'))
f:write('3c800000 470f0a62 5620\n'); f:close()
local t2b = RealBLE.new(fake_native, fake_profile, 'xxxx', adapter)
local ok2b, err2b = pcall(t2b.start)
check(not ok2b, 'start fails when the loader fails (stale owner)')
check(err2b == 'fake loader failure [OWNER-CRC]',
      'stale-owner boot reaches native.run: ' .. tostring(err2b))
os.execute('rm -rf ' .. lock)

-- (3b) Short runtime error: whole message fits after stripping.
BLE.fail_start = '.../script.lua:9: attempt to index a nil value'
check(click_button('再测一次'), 'retry clickable (short runtime error)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (short runtime error)')
check(has('attempt to index a'), 'short runtime message shown (chunk 1)')
check(has('nil value'), 'short runtime message shown (chunk 2)')
check(not has('script.lua'), 'short prefix not shown')

-- (3c) Long level-0 error keeps the old head display (no prefix to
-- strip, no tail switch): the 9c poll-error shape, as a start error.
BLE.fail_start = 'BLE event queue corrupted head=00000000 tail=00000000 state=00000000'
check(click_button('再测一次'), 'retry clickable (level-0 long error)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (level-0 long error)')
check(has('BLE event queue'), 'level-0 long error head chunk 1 shown')
check(has('rupted head'), 'level-0 long error head chunk 2 shown')
BLE.fail_start = nil

print('p2b-lua-9d: ' .. tests .. ' assertions passed')
