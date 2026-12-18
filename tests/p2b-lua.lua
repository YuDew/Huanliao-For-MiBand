-- Exercise the P2b test app (lua/p2b_main.lua, test9 version) with
-- stubbed lvgl and a fake transport. Drives the state machine:
-- load (IDLE: nothing sent) -> log page (transport == nil) -> tap
-- boot -> worker up -> tap each step (attach op 1, ENABLE op 23,
-- register IPC128 op 28, start IPC132 op 29, adv A″ op 33, alive
-- check op 34 twice) -> stop (op 27) -> rerun, and checks the
-- on-screen codes and the log. The safety property under test: face
-- load sends NO op and starts NO transport until the user taps a
-- button (test2 auto-started on load and reboot-looped the band,
-- 2026-12-10).
-- Test9 (CRASH4 §6): B″ is REMOVED — no bttool buttons, no bttool
-- execution (asserted from source below), and
-- the alive check (op 34) is offered after a successful broadcast,
-- tapped twice (~0.5 s and >=3 s after the broadcast tap, measured
-- in 250 ms timer ticks), with elapsed seconds shown and logged.
-- NOTE: the fake transport has no closing flag and no transport.start
-- write(600,1), so it cannot reproduce the test1 -125 bug on its own:
-- that is what tests/p2b-onband.py test_*_without_attach_* covers in
-- Unicorn with the real worker. This file checks the Lua sequence and
-- the diagnostics once attach is (or is not) done.
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

-- Controllable clock: the app uses os.time() for its op deadlines.
local fake_now = 1000000
local real_time = os.time
os.time = function() return fake_now end

local objects, timer_props, timer_handle = {}, nil, nil
local point = {x = 0, y = 0}
local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2, HIDDEN = 3, GESTURE_BUBBLE = 4},
              EVENT = {CLICKED = 1, DELETE = 2, SCREEN_UNLOADED = 3, SCREEN_LOADED = 4,
                       PRESSED = 5, PRESSING = 6, RELEASED = 7, PRESS_LOST = 8},
              ALIGN = {TOP_MID = 1, TOP_LEFT = 2, CENTER = 3}}
function lvgl.HOR_RES() return 212 end
function lvgl.VER_RES() return 520 end
function lvgl.OPA(n) return n end
function lvgl.Font(_, size) return size end
lvgl.indev = {get_act = function()
  return {get_point = function() return point.x, point.y end} end}
-- beta.19: no on-screen back buttons; right-swipe pops one level.
local function swipe_back()
  point.x, point.y = 20, 260
  objects[1].events[lvgl.EVENT.PRESSED]()
  point.x, point.y = 140, 266
  objects[1].events[lvgl.EVENT.RELEASED]()
  return true
end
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

-- Fake transport: canned poll results and peek words, records sends.
local function fake_transport()
  local t = {closed = false, pending = nil, recovered_from = nil,
             status = 0, completed = nil, srv = nil, sent = {}}
  function t.start(cb) t.started = true end
  function t.send(op, a, b, data)
    assert(not t.pending, 'BLE request busy or closed')
    t.sent[#t.sent + 1] = op
    t.pending = {op = op}
    return #t.sent
  end
  function t.poll()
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

-- 32 server words in Lua peek order: enable, short, builder, ipc68,
-- adv_ptr, cb_event, cb_status, record, handle_base, adv_running, step,
-- elements, pristine, svc, params, adv, opaque, reg_rc, reg_obj,
-- start_rc, reg_slot (test5 Track B adds the last four), heap_opaque,
-- adv_variant (test6 adds the last two), sram_opaque (test7 adds this),
-- started, start_fail_idx, alive_node, alive_head (test9 adds these),
-- alive_srv, alive_last, alive_id, alive_timer (test9e adds these).
local function srv_words(o)
  local w = {}; for i = 1, 62 do w[i] = 0 end
  for k, v in pairs(o) do w[k] = v end
  return w
end
local ENABLED = srv_words{[6] = 10, [7] = 1, [11] = 1}
local REGISTERED = srv_words{[6] = 10, [7] = 1, [11] = 2, [19] = 0x3c800010}
-- Test9: op 29 sets started (word 25) on success; it survives a stop.
local STARTED = srv_words{[6] = 10, [7] = 1, [11] = 3, [19] = 0x3c800010, [25] = 1}
-- Variant A″ (op 33): adv_variant 33 records op 33; the SRAM opaque
-- (word 24) was never prepared in test8, so it stays 0 — the opaque
-- is the constant 0x200900d4, not an allocation. Alive words (27/28)
-- are set by op 34, not by the broadcast.
local ADV = srv_words{[5] = 0x3c805ea0, [6] = 10, [7] = 1, [8] = 0x3c805d10,
                      [9] = 0x100, [10] = 1, [11] = 4, [19] = 0x3c800010,
                      [23] = 35, [25] = 1}
-- Alive present: op 34 rc=1, node/head/srv/last/id/timer recorded
-- (words 27-32). Node and srv are Umem heap pointers (test9e: N is
-- bluetoothd's mm_malloc node, not SRAM); id=2 = another advertiser
-- holds slot 0.
local ADV_ALIVE = srv_words{[5] = 0x3c805ea0, [6] = 10, [7] = 1, [8] = 0x3c805d10,
                      [9] = 0x100, [10] = 1, [11] = 4, [19] = 0x3c800010,
                      [23] = 35, [25] = 1, [27] = 0x3c3d08b8, [28] = 0x3c3d0900,
                      [29] = 0x3c3d0a00, [30] = 0x3c3d08b8, [31] = 2,
                      [32] = 0x3c3d0b00, [33] = 0x300, [37] = 2}
local STOPPED = srv_words{[6] = 10, [7] = 1, [8] = 0x3c805d10,
                          [9] = 0x100, [10] = 0, [11] = 0, [19] = 0x3c800010,
                          [23] = 0, [25] = 1}
local ENABLE_FAIL = srv_words{[1] = 0xffffffff, [11] = 0}

local BLE = {made = {}}
function BLE.new(native, profile, image, adapter)
  local t = fake_transport()
  BLE.made[#BLE.made + 1] = t
  return t
end

-- The app reads native/profile/image/BLE as enclosing locals; expose them.
_G.native, _G.profile, _G.image, _G.BLE = {}, {image_crc = 0x1234}, string.rep('x', 1000), BLE
-- test14 register guard: owner record must name this image.
os.execute('mkdir -p /tmp/o66-native-ble-lock')
local _of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
_of:write('3c800000 00001234 1000\n'); _of:close()
-- lvgl is required by name.
package.loaded.lvgl = lvgl
local _require = require
require = function(name) if name == 'lvgl' then return lvgl end return _require(name) end

os.remove('/tmp/p2b-test.log')
os.remove('/tmp/bttool-adv.log')
os.remove('/tmp/bttool-stop.log')
os.remove('/tmp/bttool-in.txt')
os.remove('/tmp/bttool-stop-in.txt')
_G.Chat = dofile('lua/chat.lua')
_G.BANDCHAT_APP_MODE = true -- test22: all functions in the app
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
-- Geometry checks (test4): every element render() places on the current
-- page must have width > 0. test3's place() treated the 212x520 pill
-- as a circle centred at y=260, so the title (y=86), home buttons
-- (y=372/442) and back button (y=26) got width 0 — invisible and
-- untappable on hardware, while only mid-screen lines showed. The
-- fake lvgl records place()'s set{w=...} in props, so these checks
-- run against the REAL place() through the REAL render().
-- objects[1] is the root; placed labels/buttons have it as parent.
local function placed_widths()
  local out = {}
  for _, o in ipairs(objects) do
    if o.parent == objects[1] and not o.flags[lvgl.FLAG.HIDDEN] then
      out[#out + 1] = o.props.w or 0
    end
  end
  return out
end
local function check_all_widths()
  for _, w in ipairs(placed_widths()) do
    check(w and w > 0, 'placed element width > 0 (w=' .. tostring(w) .. ')')
  end
end
local function button_width(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED] then
      for _, c in ipairs(objects) do
        if c.parent == o and c.props.text == text then return o.props.w end
      end
    end
  end
  return nil
end
local function button_bg(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED] then
      for _, c in ipairs(objects) do
        if c.parent == o and c.props.text == text then return o.props.bg_color end
      end
    end
  end
  return nil
end
local function log_has(needle)
  local f = io.open('/tmp/p2b-test.log', 'rb')
  local s = f and f:read('a') or ''
  if f then f:close() end
  return s:find(needle, 1, true) ~= nil
end
local function label_width(text)
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.parent == objects[1] and o.props.text == text then
      return o.props.w
    end
  end
  return nil
end
local function click_button_raw(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN] then
      -- The button's text label is its child label object.
      for _, c in ipairs(objects) do
        if c.parent == o and c.props.text == text then point.x, point.y = 106, 260
            if o.events[lvgl.EVENT.PRESSED] then o.events[lvgl.EVENT.PRESSED]() end
            if o.events[lvgl.EVENT.RELEASED] then o.events[lvgl.EVENT.RELEASED]() end
            o.events[lvgl.EVENT.CLICKED](); return true end
      end
    end
  end
  return false
end
local function click_button(text)
  if click_button_raw(text) then return true end
  if text=='好友' then
    for _=1,3 do if not swipe_back() then break end end
    return true
  end
  local target=text=='添加' and '添加好友' or text
  if click_button_raw(target) then return true end
  for _=1,3 do
    if click_button_raw('') and click_button_raw(target) then return true end
    if not swipe_back() then break end
  end
  return click_button_raw('') and click_button_raw(target)
end
local function tick() timer_props.cb() end

-- (a) SAFETY: face load is idle. Ticks with no tap start no transport
-- and send no op — the test2 auto-start that reboot-looped the band.
-- beta.14: home + capsule -> menu (添加好友/设置); route old tab clicks.
local function click(text)
  if click_raw(text) then return true end
  if text=='好友' then
    for _=1,3 do if not swipe_back() then break end end
    return true
  end
  local target=text=='添加' and '添加好友' or text
  if click_raw(target) then return true end
  for _=1,3 do
    if click_raw('') and click_raw(target) then return true end
    if not swipe_back() then break end
  end
  return click_raw('') and click_raw(target)
end

check(has('BandChat'), 'app conv title shown')
check(not has('设置'), 'beta.18 no bottom bar')
for _ = 1, 5 do tick() end
check(#BLE.made == 0, 'no transport created on load')
check(not has('安装到应用列表'), 'no installer UI inside app')

-- (a2) GEOMETRY (test4): every placed element on the home page has
-- width > 0, and the title + all three home buttons are full-width.
-- The old place() gave the title (y=86) and both buttons (y=372/442)
-- width 0 — the exact on-band symptom (only mid-screen lines visible).
check_all_widths()
check((label_width('BandChat') or 0) >= 100, 'conv title width >= 100')
check((button_width('诊断') or 0) >= 40, 'diag key width >= 40')
check((button_width('日志') or 0) >= 40, 'log key width >= 40')

-- Help page: back button (y=26) was also width 0 with the old place().
-- The B'' probe freeze warning is on this page: read before tapping B''.
check(click_button('设置'), 'settings tab clickable')
check(click_button('使用说明'), 'help button clickable')
check(has('添加好友：广播端显示配对码'), 'help text shown')
check(has('好友点开直连，免二次配对'), 'help page says friends reconnect without pairing')
check_all_widths()
check(button_width('‹ 返回') == nil, 'beta.19 no back button on help')
check(swipe_back(), 'help swipe back')
check(has('删除当前会话记录'), 'back on settings after help')
check(click_button('好友'), 'friends tab after help')
check(has('对方'), 'back on conv after help')

-- (a3) LOG PAGE with transport == nil (CRASH3 §7.3): the home page's
-- "查看上次日志" button only reads files, so it works on a fresh
-- boot after a reboot, with no worker. Three file states, all
-- distinguished on screen — this is the retrieval path test7 lacked
-- (its boot-time read only wrote to /tmp/p2b-test.log, C1).
check(click_button('日志'), 'log button clickable with transport == nil')
check(has('上次日志'), 'log page title shown')
check(has('<无文件>'), 'log page shows <无文件> when the bttool log is missing')
check(has('广播 type5 opaque 0x200900d4'), 'log page shows the type5 opaque')
check(has('SRAM opaque 0x00000000'), 'log page shows the boot sram opaque (0 before any boot read)')
check_all_widths()
check((button_width('刷新') or 0) >= 100, 'log refresh button width >= 100')
-- A handle line in the log shows just the handle, large and short.
local g = io.open('/tmp/bttool-adv.log', 'wb')
g:write('bttool> Advertising handle:0x200900d4\n'); g:close()
local p = io.open('/tmp/p2b-test.log', 'wb')
p:write('1000000 op99 rc=0 step=9\n1000001 op98 rc=0 step=8\n1000002 op97 rc=0 step=7\n'); p:close()
check(click_button('刷新'), 'log refresh button clickable')
check(has('handle 0x200900d4'), 'log page shows the handle from the bttool log first line')
check(has('op99 rc=0 step=9'), 'log page shows the p2b log tail (first of last 3)')
check(has('op98 rc=0 step=8'), 'log page shows the p2b log tail (second of last 3)')
check(has('op97 rc=0 step=7'), 'log page shows the p2b log tail (third of last 3)')
check_all_widths()
-- Empty file is a different state from missing.
g = io.open('/tmp/bttool-adv.log', 'wb'); g:close()
check(click_button('刷新'), 'log refresh button clickable again')
check(has('<空文件>'), 'log page shows <空文件> for a 0-byte bttool log')
os.remove('/tmp/bttool-adv.log')
check(click_button('刷新'), 'log refresh button clickable a third time')
check(has('<无文件>'), 'log page shows <无文件> again after the file is removed')
check(swipe_back(), 'log swipe back')
check(has('对方'), 'back on conv after log page')

-- Step 1: conv -> role -> broadcast. Transport starts; worker
-- not up yet.
check(click_button('对方  暂无消息'), 'conv row clickable')
check(has('添加好友'), 'pair page in app')
check((button_width('我是广播端') or 0) >= 80, 'boot button width >= 80 (beta.6 half row)')
check(button_width('手机连接') == nil, 'beta.9 phone entry removed')
check(click_button('手动分步'), 'manual steps button clickable (diagnostic path)')
local t = BLE.made[1]
check(t.started, 'transport started after tap')
check(#t.sent == 0, 'no op before worker is up')
check(has('正在启动 BLE'), 'running page while starting')
check_all_widths()

-- Worker up: step 1 completes, steps page offers step 2.
-- test8: a stale /tmp/bttool-adv.log from an earlier (possibly wedged)
-- bttool run is read back at boot AND kept for the home page / log
-- page, so a B'' outcome survives a reboot. Here the log holds a
-- handle line; the boot srv block carries the test7 SRAM opaque
-- (0x2013e988) as it would survive in the resident state.
g = io.open('/tmp/bttool-adv.log', 'wb')
g:write('bttool> Advertising handle:0x200900d4\n'); g:close()
t.srv = srv_words{[24] = 0x2013e988} -- fresh boot: step 0, adv_ptr 0, not running
t.status = 1
tick()
check(has('1 启动 BLE ok'), 'step 1 line shown')
-- §7 item 4: the state at boot is logged, so a post-reboot report
-- shows whether the Umem State survived the reboot.
check(log_has('boot srv step=0 adv_ptr=0x00000000 running=0 reg_obj=0x00000000 heap_opaque=0x00000000 variant=0 sram_opaque=0x2013e988 started=0'),
  'boot state logged (adv_ptr=0 running=0 sram_opaque=0x2013e988 started=0)')
check(log_has('boot bttool-adv-log: bttool> Advertising handle:0x200900d4'),
  'boot-time bttool log read logged (handle line)')
check(has('下一步：附加 op 1'), 'next step is attach')
check_all_widths()
check((button_width('下一步：附加 op 1') or 0) >= 100, 'steps next button width >= 100')
-- Steps back goes to the conv list (test22: no face fallback);
-- tapping the conversation returns to the steps page.
check(swipe_back(), 'steps swipe back one level')
check(click_button('好友'), 'steps swipe to conv')
check(has('对方'), 'back on conv after boot')
check(click_button('对方  暂无消息'), 'conv row clickable after boot')
-- test24: reopening the conversation resumes the session
-- automatically (attach sent without a step tap).
check(t.sent[1] == 1, 'auto-resume sent attach op 1')

-- Step 2: attach (op 1) completes; auto chain sends ENABLE.
check(true, 'attach auto-sent')
check(t.sent[1] == 1, 'op 1 attach sent')
t.completed = {op = 1, rc = 0}
t.srv = srv_words{}
tick()
check(t.sent[2] == 23, 'auto chain sent ENABLE op 23')
t.completed = {op = 23, rc = 0}
t.srv = ENABLED
tick()
check(t.sent[3] == 28, 'auto chain sent register op 28')
t.completed = {op = 28, rc = 0}
t.srv = REGISTERED
tick()
check(t.sent[4] == 29, 'auto chain sent start op 29')
t.completed = {op = 29, rc = 0}
t.srv = STARTED
tick()
check(t.sent[5] == 35, 'auto chain sent broadcast op 35')
check(not has('广播 B″'), 'no B″ button anywhere (abandoned in test9)')
check(not has('检查存活'), 'no alive button before a broadcast')

-- Test9: no bttool execution in the app (CRASH4 §6.4 — B″
-- abandoned). Assert it from the app source. NOTE (test9d): the
-- original form of this check asserted NO os.execute call at all —
-- and test9 satisfied it by deleting adapter.run, the transport's
-- NSH `mw` channel, which broke boot on band. The correct invariant
-- is: exactly ONE os.execute call, inside adapter.run, and no
-- bttool command string anywhere.
do
  local sf = io.open('lua/p2b_main.lua', 'rb')
  local src = sf:read('a'); sf:close()
  local _, n_exec = src:gsub('os%.execute%(', '')
  check(n_exec == 1, 'exactly one os.execute call (adapter.run, the mw channel)')
  check(src:find("function adapter.run(cmd)local r=os.execute(cmd)", 1, true) ~= nil,
        'the one os.execute call is adapter.run')
  check(src:find('bttool < ', 1, true) == nil and src:find('bttool adv start', 1, true) == nil,
        'no bttool command execution in the app')
  check(src:find('广播 B″', 1, true) == nil, 'test9 app contains no B″ button')
  check(src:find("button(1,'检查存活',332,44", 1, true) ~= nil, 'alive button is offered at y=332')
end

-- Step 6: broadcast type5 already sent by the auto chain.
check(t.sent[5] == 35, 'op 35 sent')
t.completed = {op = 35, rc = 0}
t.srv = ADV
tick()
-- Auto chain lands in chat; hello frame pumps as op 37.
check(has('输入消息'), 'auto chain lands in chat')
tick()
check(t.sent[6] == 37, 'hello op 37 pumped in chat')
t.completed = {op = 37, rc = 0}
tick()
check(swipe_back(), 'chat swipe back to friend list')
check(click_button('诊断'), 'diagnostics steps page')
check(has('6 广播 type5 已开'), 'type5 broadcast line shown')
check(has('连接：等待手机'), 'GATT page waits for phone')
check(has('发通知'), 'notify button offered after broadcast')
check(log_has('variant=35'), 'log has variant 35')
check(log_has('started=1'), 'log has started=1 after the IPC 132 start')
check(button_bg('停止广播') ~= 0x252b2d, 'stop enabled while adv type5 runs')
check(has('检查存活'), 'alive button offered after a successful broadcast')
check((button_width('检查存活') or 0) >= 100, 'alive button width >= 100')
check_all_widths()

-- Alive check, first tap (~0.5 s after the broadcast tap): two
-- timer ticks (250 ms each) since the broadcast finished, then tap.
-- The fake transport completes op 34 with rc=1 (present); the srv
-- block carries the node/head the native op recorded.
tick()
tick()
check(click_button('检查存活'), 'alive button clickable (first tap)')
check(t.sent[7] == 34, 'op 34 sent')
t.completed = {op = 34, rc = 1}
t.srv = ADV_ALIVE
tick()
check(has('存活：在链表 1.0秒 id2'), 'first alive line shows present with adv id')
check(log_has('alive found=1 node=0x3c3d08b8 head=0x3c3d0900 last=0x3c3d08b8 srv=0x3c3d0a00 id=2 timer=0x3c3d0b00 evt=768 last_evt=0'), 'log has the first alive line')
check(log_has('op34 rc=1 step=4'), 'log has the op34 line')
check(has('检查存活'), 'alive button still offered after the first check')

-- Alive check, second tap (>=3 s): nine more ticks (2.25 s) after
-- the first tap's completion tick, so 3.0 s after the broadcast.
-- This time the node is gone (rc=0, absent — the silent-drop fate):
-- the single summary line keeps BOTH results visible in the
-- 7-line steps budget.
for _ = 1, 9 do tick() end
-- Drain a possible chat-hello retry op 37 first.
if t.pending then t.completed = {op = t.pending.op, rc = 0}; tick() end
check(click_button('检查存活'), 'alive button clickable (second tap)')
check(t.sent[#t.sent] == 34, 'op 34 sent again')
t.completed = {op = 34, rc = 0}
t.srv = ADV -- node/head cleared in the fake block (absent)
tick()
check(has('存活：1.0秒在 3.8秒不在'), 'second alive tap folds both results into one summary line')
check(log_has('alive found=0'), 'log has the second alive line (absent at 3.0 s)')
check(log_has('op34 rc=0 step=4'), 'log has the op34 absent line')

-- Test10 GATT display: handler-written state appears on the steps
-- page via the idle srv poll, no tap needed. Fake block: connected,
-- one write 'hello' handle 1.
t.srv = srv_words{[5] = 0x3c805ea0, [6] = 10, [7] = 1, [10] = 1, [11] = 4,
  [19] = 0x3c800010, [23] = 35, [25] = 1, [40] = 1, [41] = 5, [42] = 1,
  [44] = 0xd4c3b2a1, [45] = 0xf6e5, [46] = 0x6c6c6568, [47] = 0x6f,
  [54] = 1, [56] = 1, [62] = 1 + 256}
tick()
check(has('连接：已连接 c1 d0'), 'connected state shown')
check(has('写入#1 len5 h1'), 'write count/len/handle shown')
check(has('文本：hello'), 'write text shown')
check(has('hex 68 65 6c 6c 6f'), 'write hex shown')
check(has('读0订1/1通0外0h1其0'), 'test17 counts line shows cccd/foreign/raw handle/other')
check(has('事0 末0 首0000 链000000 装附'), 'test14 broadcast page always shows evt diag line')
check(log_has('gatt write count=1 len=5 handle=1'), 'write logged')
check(log_has('gatt cccd count=1 val=1'), 'cccd subscribe logged')
-- test24: bare 'hello' write is a raw peer message (logged),
-- hello was already sent by the auto chain.
check(log_has('chat raw peer text=hello'), 'raw hello logged as peer message')
check(click_button('发通知'), 'notify button clickable')
check(t.sent[#t.sent] == 36, 'op 36 sent')
t.completed = {op = 36, rc = 0}
t.srv = srv_words{[5] = 0x3c805ea0, [6] = 10, [7] = 1, [10] = 1, [11] = 4,
  [19] = 0x3c800010, [23] = 35, [25] = 1, [40] = 1, [41] = 5, [42] = 1,
  [44] = 0xd4c3b2a1, [45] = 0xf6e5, [46] = 0x6c6c6568, [47] = 0x6f,
  [54] = 1, [56] = 1, [58] = 1, [62] = 1 + 256}
tick()
check(has('通知已发 #1 rc=0'), 'notify sent line shown')

-- Alive failure naming: op 34 rc=-5 (adv_ptr+8 outside the Umem
-- heap) is named ALIVE-NODE, rc=-6 (adv_ptr itself outside) is
-- ALIVE-PTR, rc=-7 (absent + chain broken) is ALIVE-CHAIN, and
-- rc=-22 (not advertising) is named ALIVE-NOADV — none of them a
-- bare call failure.
check(click_button('检查存活'), 'alive button clickable (failure run)')
check(t.sent[#t.sent] == 34, 'op 34 sent for the failure run')
t.completed = {op = 34, rc = -5}
t.srv = srv_words{[5] = 0x3c805ea0, [10] = 1, [11] = 4, [27] = 0x12345678}
tick()
check(has('存活节点异常'), 'alive -5 title names the node problem')
check(has('adv_ptr+8 不在 Umem 堆：0x12345678'), 'alive -5 message shows the node value')
check(has('代码 ALIVE-NODE'), 'alive -5 code is ALIVE-NODE')
check(click_button('再测一次'), 'back to steps from ALIVE-NODE page')
check(click_button('检查存活'), 'alive button clickable (ptr failure run)')
check(t.sent[#t.sent] == 34, 'op 34 sent for the -6 run')
t.completed = {op = 34, rc = -6}
t.srv = srv_words{[5] = 0x200c4000, [10] = 1, [11] = 4}
tick()
check(has('存活指针异常'), 'alive -6 title names the pointer problem')
check(has('代码 ALIVE-PTR'), 'alive -6 code is ALIVE-PTR')
check(click_button('再测一次'), 'back to steps from ALIVE-PTR page')
check(click_button('检查存活'), 'alive button clickable (chain failure run)')
check(t.sent[#t.sent] == 34, 'op 34 sent for the -7 run')
t.completed = {op = 34, rc = -7}
t.srv = srv_words{[5] = 0x3c805ea0, [10] = 1, [11] = 4, [27] = 0x3c3d08b8,
                  [28] = 0x200c3850, [29] = 0x3c3d0a00, [30] = 0x200c3850}
tick()
check(has('存活链已断'), 'alive -7 title names the broken chain')
check(has('代码 ALIVE-CHAIN'), 'alive -7 code is ALIVE-CHAIN')
check(click_button('再测一次'), 'back to steps from ALIVE-CHAIN page')
check(click_button('检查存活'), 'alive button clickable (not-advertising run)')
check(t.sent[#t.sent] == 34, 'op 34 sent for the -22 run')
t.completed = {op = 34, rc = -22}
t.srv = ADV
tick()
check(has('未在广播'), 'alive -22 title says not advertising')
check(has('代码 ALIVE-NOADV'), 'alive -22 code is ALIVE-NOADV')
check(click_button('再测一次'), 'back to steps from ALIVE-NOADV page')

-- §7 backstop: op 27 returning -22 (nothing advertising on the native
-- side) is named IPC68-NONE, not 'IPC68 失败'.
check(click_button('停止广播'), 'stop button clickable after adv type5')
check(t.sent[#t.sent] == 27, 'op 27 sent')
t.completed = {op = 27, rc = -22}
t.srv = ADV
tick()
check(has('没有正在运行的广播'), '-22 stop title says no broadcast')
check(has('重启已清除广播，无需停止'), '-22 stop message explains the reboot cleared it')
check(has('代码 IPC68-NONE'), '-22 stop code is IPC68-NONE')

-- Stop for real: op 27 sent, completes, steps page shows stopped.
-- Test9 (CRASH4 §4.3): the stop keeps started=1 in the srv block,
-- so the re-run below must reach broadcast again with op 29 rc=0.
check(click_button('再测一次'), 'back to steps from IPC68-NONE page')
check(click_button('停止广播'), 'stop button clickable again')
check(t.sent[#t.sent] == 27, 'op 27 sent again')
t.completed = {op = 27, rc = 0}
t.srv = STOPPED
tick()
check(has('已停止广播 IPC68 rc=0'), 'stopped line shown')
check(has('下一步：ENABLE'), 'after stop, next step is ENABLE again')
check(log_has('started=1'), 'log still has started=1 after the stop (idempotent op 29)')
check(not has('检查存活'), 'alive button gone after the stop')

-- Stop -> restart (the §4.3 fix test at Lua level): re-run the
-- shared steps; op 29 completes rc=0 and the broadcast works again.
check(click_button('下一步：ENABLE'), 'ENABLE again after stop')
check(t.sent[#t.sent] == 23, 'op 23 sent again without re-attach')
t.completed = {op = 23, rc = 0}
t.srv = ENABLED
tick()
check(click_button('下一步：注册 IPC128'), 'register again')
check(t.sent[#t.sent] == 28, 'op 28 sent again')
t.completed = {op = 28, rc = 0}
t.srv = REGISTERED
tick()
check(click_button('下一步：启动 IPC132'), 'start again')
check(t.sent[#t.sent] == 29, 'op 29 sent again')
t.completed = {op = 29, rc = 0}
t.srv = STARTED
tick()
check(has('5 启动 rc=0'), 'restart start line shown (op 29 rc=0, not 5)')
check(click_button('下一步：广播 type5'), 'adv type5 again after restart')
check(t.sent[#t.sent] == 35, 'op 35 sent again')
t.completed = {op = 35, rc = 0}
t.srv = ADV
tick()
check(has('6 广播 type5 已开'), 'broadcast works again after stop -> restart')
check(has('检查存活'), 'alive button offered again after the restart broadcast')

-- (b) Wrong order: op 35 returns -22 (native refuses a stage run out
-- of order). Must be named STEP-ORDER, not a call failure.
-- Stop the restart broadcast first, then re-run the shared steps
-- from ENABLE and tap A″ with a -22 completion.
-- test20: a chat hello retry (op 37) may be in flight; complete it.
if t.pending then t.completed = {op = t.pending.op, rc = 0}; tick() end
check(click_button('停止广播'), 'stop the restart broadcast first')
check(t.sent[#t.sent] == 27, 'op 27 sent to stop the restart broadcast')
t.completed = {op = 27, rc = 0}
t.srv = STOPPED
tick()
check(has('下一步：ENABLE'), 'after the second stop, next step is ENABLE again')
check(click_button('下一步：ENABLE'), 'ENABLE for the order run')
check(t.sent[#t.sent] == 23, 'op 23 sent for the order run')
t.completed = {op = 23, rc = 0}
t.srv = ENABLED
tick()
check(click_button('下一步：注册 IPC128'), 'register for the order run')
check(t.sent[#t.sent] == 28, 'op 28 sent for the order run')
t.completed = {op = 28, rc = 0}
t.srv = REGISTERED
tick()
check(click_button('下一步：启动 IPC132'), 'start for the order run')
check(t.sent[#t.sent] == 29, 'op 29 sent for the order run')
t.completed = {op = 29, rc = 0}
t.srv = STARTED
tick()
check(click_button('下一步：广播 type5'), 'adv type5 for the order run')
check(t.sent[#t.sent] == 35, 'op 35 sent for the order run')
t.completed = {op = 35, rc = -22}
t.srv = srv_words{}
tick()
check(has('步骤顺序错误'), 'wrong-order title shown')
check(has('代码 STEP-ORDER'), 'wrong-order code shown')

-- (c) -125 path: a staged op refused by the closing guard must be
-- named <STEP>-CLOSING, never an ENABLE failure.
check(click_button('再测一次'), 'back to steps from problem page')
check(click_button('下一步：广播 type5'), 'adv type5 for the -125 run')
check(t.sent[#t.sent] == 35, 'op 35 sent for the -125 run')
t.completed = {op = 35, rc = -125}
t.srv = srv_words{}
tick()
check(has('服务端未就绪'), '-125 title says not ready, not ENABLE')
check(has('代码 IPC67-B5-CLOSING'), '-125 code is IPC67-B5-CLOSING')
check_all_widths()
check((button_width('再测一次') or 0) >= 100, 'problem retry button width >= 100')

-- Real broadcast failure: op 35 rc=-1, no stage-specific code.
check(click_button('再测一次'), 'back to steps from -125 page')
check(click_button('下一步：广播 type5'), 'adv type5 for the real-failure run')
check(t.sent[#t.sent] == 35, 'op 35 sent for the real-failure run')
t.completed = {op = 35, rc = -1}
t.srv = srv_words{}
tick()
check(has('启动服务端失败'), 'failure title shown')
check(has('广播 type5 失败 rc=-1'), 'failing call named')
check(has('代码 IPC67-B5'), 'diagnostic code shown')

-- Attach-failure path: the worker flips closing back on, so the next
-- server step must re-attach first, and a failing attach is named
-- ATTACH.
t.closing = 1
tick() -- update() clears attached from the poll closing flag
check(click_button('再测一次'), 'back to steps after closing flip')
check(click_button('下一步：广播 type5'), 'adv type5 after closing flip')
check(t.sent[#t.sent] == 1, 'op 1 re-sent after closing flip')
-- test24: attach rc=-16 means a link is already up; the
-- session is reused and the wanted op proceeds (no ATTACH
-- failure page, no STEP-BUSY).
t.completed = {op = 1, rc = -16}
tick()
check(t.sent[#t.sent] == 35, 'attach -16 reuses session, op 35 proceeds')
t.completed = {op = 35, rc = -1}
t.srv = srv_words{}
tick()
check(has('启动服务端失败'), 'op failure after attach reuse shown')

-- Timeout path: re-attach succeeds, then the step op never completes
-- and the deadline passes.
t.closing = nil
check(click_button('再测一次'), 'back to steps from attach-failure page')
check(click_button('下一步：广播 type5'), 'adv type5 for the timeout run')
check(t.sent[#t.sent] == 1, 'op 1 sent again')
t.completed = {op = 1, rc = 0}
tick()
check(t.sent[#t.sent] == 35, 'op 35 sent after re-attach')
fake_now = fake_now + 30
tick()
check(has('广播 type5 超时'), 'timeout title shown')
check(has('代码 IPC67-B5-TIMEOUT'), 'timeout code shown')

-- The log records the staged op results.
local f = io.open('/tmp/p2b-test.log', 'rb')
local logtext = f and f:read('a') or ''
if f then f:close() end
check(logtext:find('op23 rc=0 step=1', 1, true) ~= nil, 'log has the op23 line')
check(logtext:find('op28 rc=0 step=2', 1, true) ~= nil, 'log has the op28 line')
check(logtext:find('op29 rc=0 step=3', 1, true) ~= nil, 'log has the op29 line')
check(logtext:find('op35 rc=0 step=4', 1, true) ~= nil, 'log has the op35 line')
check(logtext:find('op35 rc=-22 step=0', 1, true) ~= nil, 'log has the op35 -22 line')
check(logtext:find('op27 rc=0', 1, true) ~= nil, 'log has the op27 line')
check(logtext:find('op35 rc=-125 step=0', 1, true) ~= nil, 'log has the op35 -125 line')
check(logtext:find('op34 rc=1 step=4', 1, true) ~= nil, 'log has the op34 present line')
check(logtext:find('alive found=1 node=0x3c3d08b8 head=0x3c3d0900 last=0x3c3d08b8 srv=0x3c3d0a00 id=2 timer=0x3c3d0b00 evt=768', 1, true) ~= nil, 'log has the alive present line')
check(logtext:find('alive found=0 node=0x00000000 head=0x00000000 last=0x00000000 srv=0x00000000 id=0 timer=0x00000000 evt=0', 1, true) ~= nil, 'log has the alive absent line')
check(logtext:find('started=1', 1, true) ~= nil, 'log has started=1')

os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/friends.txt')
os.remove('/data/bandchat/history.txt')
os.time = real_time
print('p2b lua tests passed: ' .. tests)

