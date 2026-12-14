-- Test9b diagnostics (P2B-TEST9-BOOT-STUCK.md): the problem page must
-- show the raw error text when there is no [CODE], plus a stage tag,
-- and must name a failed log write — all from memory, never from
-- /tmp. Self-contained: same stub harness shape as tests/p2b-lua.lua,
-- but drives codeless boot/poll errors the main file never produces.
--   (1) codeless start error -> raw text + [启动] tag, no code line.
--   (2) coded start error -> code line only (old behaviour kept).
--   (3) io.open failing for the log -> '日志写失败' on the page.
--   (4) codeless poll error -> raw text + [轮询] tag, worker closed.
--   (5) happy-path boot still works afterwards.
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
    -- false, so every later tick throws 'BLE not started' — the echo
    -- that drives the test9 retry loop (P2B-TEST9-BOOT-STUCK.md §1.4).
    if not t.started then error('BLE not started', 0) end
    if t.fail_poll then error(t.fail_poll, 0) end
    local r = {status = t.status, completed = t.completed, closing = t.closing}
    if t.completed then t.completed = nil; t.pending = nil end
    return r
  end
  function t.peek(offset, count)
    assert(offset == 776 and count == 32, 'peek must read the server block')
    return t.srv
  end
  function t.close() t.closed = true end
  function t.suspend() t.suspended = true end
  function t.resume() t.suspended = false end
  return t
end

local function srv_words(o)
  local w = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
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
local function log_has(needle)
  local f = io.open('/tmp/p2b-test.log', 'rb')
  local s = f and f:read('a') or ''
  if f then f:close() end
  return s:find(needle, 1, true) ~= nil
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

-- (1) Codeless start error: raw text + [启动] tag, no code line.
-- This is the exact test9 on-band symptom (2026-12-11 ~02:42 CST):
-- '设备未响应' with no code line and an empty log, retry looping.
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
BLE.fail_start = nil

-- (1b) The steady-state echo (P2B-TEST9-BOOT-STUCK.md §1.4): the next
-- timer tick polls the half-made transport and throws 'BLE not
-- started'; update()'s error path closes it and the problem page now
-- shows the echo. This is the page the user photographs, and it is
-- what makes 再测一次 loop back within one tick.
local t1 = BLE.made[#BLE.made]
tick()
check(has('BLE not started'), 'tick after a start error shows the BLE-not-started echo')
check(has('[启动]'), 'echo keeps the stale [启动] stage tag (boot_stage never cleared)')
check(t1.closed, 'worker closed by the tick error path')
check(log_has('UI BLE not started'), 'echo UI error line logged')

-- Retry path: the half-made transport must be closed before a fresh
-- boot, exactly as update()'s error path does on band.
t1.close()
check(click_button('再测一次'), 'retry button clickable')
check(has('下一步：启动 BLE'), 'back on steps after retry')

-- (2) Coded start error: the code line only, old behaviour kept.
BLE.fail_start = 'BLE owner mismatch [ATTACH-STALE]'
check(click_button('下一步：启动 BLE'), 're-boot button clickable (coded start error)')
check(has('设备未响应'), 'coded boot error shows 设备未响应')
check(has('代码 ATTACH-STALE'), 'coded error shows its code')
check(not has('BLE owner mismatch'), 'raw text not shown when a code exists')
BLE.fail_start = nil

-- (3) Log-open failure is named on the page. A short error fits one
-- line, so line 4 carries the log-failure note instead of the hint.
local t2 = BLE.made[#BLE.made]
t2.close()
local real_open = io.open
io.open = function(path, mode)
  if path == '/tmp/p2b-test.log' then return nil end
  return real_open(path, mode)
end
BLE.fail_start = 'BLE heap mismatch'
check(click_button('再测一次'), 'retry clickable (log-fail test)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (log-fail test)')
check(has('[启动] BLE heap mismatch'), 'short raw error fits line 3 whole')
check(has('日志写失败'), 'failed log write is named on the problem page')
check(not has('见 /tmp/p2b-test.log'), 'misleading log hint hidden when the write failed')
io.open = real_open
BLE.fail_start = nil

-- (4) Codeless poll error: raw text + [轮询] tag, worker closed.
local t3 = BLE.made[#BLE.made]
t3.close()
check(click_button('再测一次'), 'retry clickable (poll-error test)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (poll-error test)')
local t4 = BLE.made[#BLE.made]
check(t4.started, 'transport started (poll-error test)')
t4.fail_poll = 'BLE event queue corrupted head=00000000 tail=00000000 state=00000000'
tick()
check(has('设备未响应'), 'codeless poll error shows 设备未响应')
check(has('[轮询]'), 'raw error carries the [轮询] stage tag')
check(has('BLE event queue'), 'poll raw error chunk 1 shown')
check(has('rupted head'), 'poll raw error chunk 2 shown')
check(not has('代码 '), 'no code line for a codeless poll error')
check(t4.closed, 'worker closed after a poll error (update error path)')
check(log_has('UI BLE event queue corrupted'), 'poll UI error line logged')
t4.fail_poll = nil

-- (5) Happy-path boot still works after all of the above.
check(click_button('再测一次'), 'retry clickable (happy path)')
check(click_button('下一步：启动 BLE'), 're-boot clickable (happy path)')
local t5 = BLE.made[#BLE.made]
check(t5.started, 'transport started (happy path)')
t5.srv = srv_words{}
t5.status = 1
tick()
check(has('1 启动 BLE ok'), 'step 1 line shown (happy path)')
check(has('下一步：附加 op 1'), 'next step is attach (happy path)')

print('p2b-lua-9b: ' .. tests .. ' assertions passed')
