-- Test9c freeze (P2B-ONBAND-BUILD9C.md): once show_error has displayed
-- an error, the 250 ms timer must stop re-polling the half-made
-- transport and stop re-showing the 'BLE not started' echo, so the
-- original error text (with test9b's [启动]/[轮询] tag) stays on screen
-- indefinitely until the user taps a step button. Self-contained: same
-- stub harness shape as tests/p2b-lua-9b.lua, with fault injection:
-- BLE.fail_start makes start() throw, t.fail_poll makes poll() throw,
-- and the fake poll() models transport.lua:145's
-- check(self.base,'BLE not started').
--   (1) codeless start error stays on screen across 10 ticks: no echo
--       overwrite, no re-log flood, half-made transport untouched.
--   (2) retry via 再测一次 -> 下一步 re-throws the original error.
--   (3) coded start error also freezes (code line shown, raw not rendered).
--   (4) happy-path boot still reaches the steps page and polling resumes.
--   (5) codeless poll error after worker-up also freezes.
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

-- Fake transport with fault injection: BLE.fail_start makes start()
-- throw (the test9 boot stuck), t.fail_poll makes poll() throw.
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
    -- Models transport.lua poll()'s first line:
    -- check(self.base,'BLE not started'). The fake's `started` flag
    -- is the analog of base being set: a start() that threw leaves it
    -- false, so every later tick would throw 'BLE not started' — the
    -- echo that drove the test9 retry loop (P2B-TEST9-BOOT-STUCK.md
    -- §1.4). test9c must never let a tick reach this line while the
    -- problem page is frozen.
    if not t.started then error('BLE not started', 0) end
    if t.fail_poll then error(t.fail_poll, 0) end
    local r = {status = t.status, completed = t.completed, closing = t.closing}
    if t.completed then t.completed = nil; t.pending = nil end
    return r
  end
  function t.peek(offset, count)
    assert(offset == 776 and count == 62, 'peek must read the server block')
    return t.srv
  end
  function t.close() t.closed = true end
  function t.suspend() t.suspended = true end
  function t.resume() t.suspended = false end
  return t
end

local function srv_words(o)
  local w = {}; for i = 1, 62 do w[i] = 0 end
  for k, v in pairs(o) do w[k] = v end
  return w
end

local BLE = {made = {}, fail_start = nil}
function BLE.new(native, profile, image, adapter)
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
local function log_text()
  local f = io.open('/tmp/p2b-test.log', 'rb')
  local s = f and f:read('a') or ''
  if f then f:close() end
  return s
end
local function log_has(needle) return log_text():find(needle, 1, true) ~= nil end
local function log_count(needle)
  local n, s = 0, log_text()
  local i = 1
  while true do
    local j = s:find(needle, i, true)
    if not j then return n end
    n = n + 1; i = j + 1
  end
end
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
local function tick() timer_props.cb() end
local function ticks(n) for _ = 1, n do tick() end end

-- (1) Codeless start error: raw text + [启动] tag, then frozen across
-- 10 ticks. This is the exact test9 on-band symptom (2026-12-11
-- ~02:42 CST) plus the test9b follow-up (2026-12-11 ~12:55 CST):
-- '[启动] BLE not started' as the steady state, original error only
-- visible in a <=250 ms window. test9c must hold the original.
check(has('BandChat'), 'app conv title shown')
check(click_button('对方  暂无消息'), 'conv row clickable')
check(has('添加好友'), 'pair page in app')
check(has('我是广播端'), 'boot button shown')
BLE.fail_start = 'BLE resident code mismatch'
check(click_button('手动分步'), 'boot button clickable (codeless start error)')
check(has('设备未响应'), 'codeless boot error shows 设备未响应')
check(has('[启动]'), 'raw error carries the [启动] stage tag')
check(has('BLE resident code m'), 'raw error chunk 1 shown on the problem page')
check(has('ismatch'), 'raw error chunk 2 shown on the problem page')
check(not has('代码 '), 'no code line for a codeless error')
check(not has('见 /tmp/p2b-test.log'), 'log hint replaced by raw chunk 2')
check(log_has('UI BLE resident code mismatch'), 'UI error line logged')
local t1 = BLE.made[#BLE.made]
ticks(10)
check(has('BLE resident code m') and has('ismatch'), 'original error still on screen after 10 ticks')
check(has('[启动]'), '[启动] tag still on screen after 10 ticks')
check(not has('BLE not started'), 'no BLE-not-started echo after 10 ticks')
check(log_count('UI BLE resident code mismatch') == 1, 'original UI line logged exactly once (no re-log flood)')
check(log_count('UI BLE not started') == 0, 'echo never logged')
check(not t1.closed, 'timer never touched the half-made transport (no close by a tick)')

-- (2) Retry via 再测一次 -> 下一步 re-throws the original error, with
-- no time pressure: the page is frozen, so there is no 250 ms window
-- to beat. A fresh transport must be built (the frozen half-made one
-- is never closed by the timer, so boot_step must not take its
-- 'worker already up' branch).
check(click_button('再测一次'), 'retry button clickable')
check(has('下一步：启动 BLE'), 'back on steps after retry')
local made_before = #BLE.made
check(click_button('下一步：启动 BLE'), 're-boot button clickable (retry)')
check(#BLE.made == made_before + 1, 'retry builds a fresh transport (frozen half-made one not reused)')
check(has('BLE resident code m') and has('ismatch'), 'retry re-throws the original error')
check(not has('BLE not started'), 'retry shows the original, not the echo')
check(log_count('UI BLE resident code mismatch') == 2, 'retry logs the original error once more')
ticks(5)
check(has('BLE resident code m') and has('ismatch'), 'retried error still on screen after 5 ticks')
check(log_count('UI BLE not started') == 0, 'echo never logged after retry either')

-- (3) Coded start error also freezes: code line shown, raw not
-- rendered, echo never appears.
BLE.fail_start = 'BLE owner mismatch [ATTACH-STALE]'
check(click_button('再测一次'), 'retry clickable (coded start error)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (coded start error)')
check(has('设备未响应'), 'coded boot error shows 设备未响应')
check(has('代码 ATTACH-STALE'), 'coded error shows its code')
check(not has('BLE owner mismatch'), 'raw text not shown when a code exists')
ticks(10)
check(has('代码 ATTACH-STALE'), 'coded error still on screen after 10 ticks')
check(not has('BLE not started'), 'no echo after a coded error either')
check(log_count('UI BLE not started') == 0, 'echo never logged after a coded error')
BLE.fail_start = nil

-- (4) Happy-path boot still works afterwards, and polling resumes:
-- worker-up unfreezes, so the next step completes via ticks.
check(click_button('再测一次'), 'retry clickable (happy path)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (happy path)')
local t4 = BLE.made[#BLE.made]
check(t4.started, 'transport started (happy path)')
t4.srv = srv_words{}
t4.status = 1
tick()
check(has('1 启动 BLE ok'), 'step 1 line shown (happy path)')
check(has('下一步：附加 op 1'), 'next step is attach (happy path)')
check(click_button('下一步：附加 op 1'), 'attach step clickable (happy path)')
check(t4.sent[1] == 1, 'op 1 sent (happy path)')
t4.completed = {op = 1, rc = 0}
tick()
check(has('2 附加 rc=0'), 'attach completes via ticks after worker-up (polling resumed)')

-- (5) Codeless poll error after worker-up also freezes: the [轮询]
-- raw text stays, the worker is closed by the tick's error path, and
-- no echo follows.
t4.fail_poll = 'BLE event queue corrupted head=00000000 tail=00000000 state=00000000'
ticks(4) -- release-2 idle poll diet: poll runs at 1 Hz when idle
check(has('设备未响应'), 'codeless poll error shows 设备未响应')
check(has('[轮询]'), 'raw error carries the [轮询] stage tag')
check(has('BLE event queue'), 'poll raw error chunk 1 shown')
check(has('rupted head'), 'poll raw error chunk 2 shown')
check(not has('代码 '), 'no code line for a codeless poll error')
check(t4.closed, 'worker closed after a poll error (update error path)')
check(log_has('UI BLE event queue corrupted'), 'poll UI error line logged')
ticks(5)
check(has('BLE event queue'), 'poll error still on screen after 5 ticks')
check(not has('BLE not started'), 'no echo after a poll error either')
check(log_count('UI BLE not started') == 0, 'echo never logged after a poll error')
t4.fail_poll = nil

print('p2b-lua-9c: ' .. tests .. ' assertions passed')
