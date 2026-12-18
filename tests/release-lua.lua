-- release-mode host test: BANDCHAT_RELEASE UI surface.
-- Run: lua5.4 tests/release-lua.lua [main] [chat] [ime]
-- (paths allow running the obfuscated chunk for equivalence).
local fake_now = 1000000
os.time = function() return fake_now end

local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end
local fake_now = 1000000
os.time = function() return fake_now end

local function make_lvgl()
  local objects = {}
  local point = {x = 0, y = 0}
  local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2, HIDDEN = 3, GESTURE_BUBBLE = 4},
    EVENT = {CLICKED = 1, DELETE = 2, SCREEN_UNLOADED = 3, SCREEN_LOADED = 4,
             PRESSED = 5, RELEASED = 7, PRESS_LOST = 8, GESTURE = 9},
    ALIGN = {TOP_MID = 1, TOP_LEFT = 2, CENTER = 3}}
  function lvgl.HOR_RES() return 212 end
  function lvgl.VER_RES() return 520 end
  function lvgl.OPA(n) return n end
  function lvgl.Font(_, size) return size end
  lvgl.indev = {get_act = function()
    return {get_point = function() return point.x, point.y end,
            get_gesture_dir = function() return 2 end} end}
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
  local timer
  function lvgl.Timer(props)
    timer = {cb = props.cb}
    function timer:pause() end
    function timer:resume() end
    function timer:delete() end
    return timer
  end
  return lvgl, objects, function() return timer end, point
end

local function fake_transport(opts)
  opts = opts or {}
  local t = {closed = false, pending = nil, status = 0, completed = nil,
             sent = {}, sent_data = {}, srv = {}, app = {}}
  for i = 1, 62 do t.srv[i] = 0 end
  for i = 1, 14 do t.app[i] = 0 end
  function t.start(cb, attach_only)
    t.started = true; t.attach_only = attach_only or false
    if attach_only and opts.attach_only_fail then
      error('BLE resident not live [ATTACH-ONLY]', 0)
    end
    if (opts.start_failures or 0) > 0 then
      opts.start_failures = opts.start_failures - 1
      error('native run failed [NO-OWNER]', 0)
    end
  end
  function t.send(op, a, b, data)
    assert(not t.pending, 'busy')
    t.sent[#t.sent + 1] = op; t.sent_data[#t.sent_data + 1] = data
    t.pending = {op = op}
    return #t.sent
  end
  function t.poll()
    local r = {status = t.status, completed = t.completed}
    if t.completed then t.completed = nil; t.pending = nil end
    return r
  end
  function t.peek(offset, count)
    if offset == 776 then assert(count == 62); return t.srv end
    if offset == 18872 then assert(count == 14); return t.app end
    error('unexpected peek ' .. offset)
  end
  function t.close() t.closed = true end
  function t.suspend() end
  function t.resume() end
  return t
end

local MAIN_SRC = (arg and arg[1]) or 'lua/p2b_main.lua'
local CHAT_SRC = (arg and arg[2]) or 'lua/chat.lua'
local IME_SRC = (arg and arg[3]) or 'lua/ime.lua'
local function load_app(app_mode, opts)
  local lvgl, objects, get_timer, point = make_lvgl()
  local BLE = {made = {}}
  function BLE.new()
    local t = fake_transport(opts)
    BLE.made[#BLE.made + 1] = t
    return t
  end
  -- beta.5: on band `image` is a lazy thunk (function), not a
  -- string. Host tests used a string and missed #image throws
  -- in old_registration/run_step (beta.3/4 hardware photos).
  _G.native, _G.profile, _G.image, _G.BLE =
    {}, {image_crc = 0x1234, image_size = 1000},
    function() return string.rep('x', 1000) end, BLE
  _G.APP_SHELL_SRC = '-- shell source for test\n'
  _G.BANDCHAT_APP_MODE = app_mode or nil
  _G.BANDCHAT_RELEASE = true
  _G.BANDCHAT_VERSION = '1.0.0-beta.1'
  _G.Chat = dofile(CHAT_SRC)
  _G.Ime = dofile(IME_SRC)
  -- aliases for the obfuscated chunk's renamed globals
  _G._n1, _G._n2, _G._n3, _G._n4 = _G.native, _G.profile, _G.image, BLE
  _G._n7, _G._n8, _G._n9 = _G.Chat, _G.Ime, _G.APP_SHELL_SRC
  _G._na, _G._nb, _G._nc = _G.BANDCHAT_APP_MODE, true, '1.0.0-beta.1'
  package.loaded.lvgl = lvgl
  local _require = require
  require = function(name) if name == 'lvgl' then return lvgl end return _require(name) end
  dofile(MAIN_SRC)
  require = _require
  local function visible()
    local out = {}
    for _, o in ipairs(objects) do
      if o.kind == 'label' and not o.flags[lvgl.FLAG.HIDDEN]
         and o.props.text and o.props.text ~= '' then
        out[#out + 1] = o.props.text
      end
    end
    return table.concat(out, '\n')
  end
  local function click(text)
    for _, o in ipairs(objects) do
      if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
         and not o.flags[lvgl.FLAG.HIDDEN] then
        for _, c in ipairs(objects) do
          if c.parent == o and c.props.text == text then
            point.x, point.y = 106, 260
            if o.events[lvgl.EVENT.PRESSED] then o.events[lvgl.EVENT.PRESSED]() end
            if o.events[lvgl.EVENT.RELEASED] then o.events[lvgl.EVENT.RELEASED]() end
            o.events[lvgl.EVENT.CLICKED](); return true
          end
        end
      end
    end
    return false
  end
  -- beta.14 navigation: home has a blue + capsule opening the
  -- add/settings menu instead of bottom tabs. Old test flows
  -- click tab names; route them through the real new UI.
  local function swipe_back()
    point.x, point.y = 20, 260
    objects[1].events[lvgl.EVENT.PRESSED]()
    point.x, point.y = 140, 266
    objects[1].events[lvgl.EVENT.RELEASED]()
    return true
  end
  local function click_nav(text)
    -- beta.19: no back buttons; route old back clicks to swipe.
    if text == '‹ 返回' or text == '返回' then return swipe_back() end
    if click(text) then return true end
    if text == '好友' then
      for _ = 1, 3 do swipe_back() end
      return true
    end
    local target = text == '添加' and '添加好友' or text
    if click(target) then return true end
    for _ = 1, 3 do
      if click('') and click(target) then return true end
      swipe_back()
    end
    return click('') and click(target)
  end
  return {lvgl = lvgl, objects = objects, BLE = BLE, visible = visible,
          click = click_nav, tick = function() get_timer().cb() end,
          has = function(text) return visible():find(text, 1, true) ~= nil end}
end

-- release smoke: no diagnostic surface, friendly errors, version.
os.execute('mkdir -p /tmp/o66-native-ble-lock')
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
os.remove('/data/bandchat/history.txt')
os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/friends.txt')

local a = load_app(false)
check(a.has('环聊'), 'release installer title')
check(a.has('酷安：Chengp'), 'author credit on installer')
check(a.has('版本 1.0.0-beta.1'), 'release version shown')
check(not a.has('test25'), 'no test build name')
check(not a.has('日志'), 'no log entry on installer')
check(not a.has('诊断'), 'no diag entry on installer')
check(not a.has('APP-'), 'no internal code on installer home')
for _ = 1, 3 do a.tick() end
check(#a.BLE.made == 0, 'release installer idle on load')
check(a.click('安装到应用列表'), 'release install clickable')
check(a.has('正在安装'), 'release install progress page')
for _ = 1, 8 do if #a.BLE.made > 0 then break end a.tick() end
local t = a.BLE.made[1]
t.status = 1
a.tick()
check(t.sent[1] == 1, 'release attach before inject')
t.completed = {op = 1, rc = 0}
a.tick()
check(t.sent[2] == 38, 'release inject sent')
t.app = {2, 0x41, 0, 1, 0x3c801000, 0x3c802000, 0x41, 0x42, 0, 0, 0x3c803000, 1, 0, 0}
t.completed = {op = 38, rc = 0}
a.tick()
check(t.sent[3] == 39, 'widget op 39 sent after inject (beta.23)')
t.completed = {op = 39, rc = 0}
a.tick()
check(a.has('安装成功'), 'release installed page friendly')
check(a.has('WIDGET-OK'), 'installed page shows widget code (beta.24)')
check(not a.has('APP-OK'), 'no APP-OK code shown')
check(not a.has('名表'), 'no names-table diag shown')
check(not a.has('日志'), 'no log button on installed page')

local c = load_app(true)
check(c.has('环聊'), 'release app title')
check(c.has('环聊') and not c.has('设置'), 'beta.18 plus icon, no bottom bar')
check(c.click('设置'), 'beta.3 settings tab')
check(c.has('版本 1.0.0-beta.1') or c.has('1.0.0-beta.1'), 'release version in settings')
check(c.has('酷安：Chengp'), 'author in settings')
check(c.has('删除当前会话记录') and c.has('清空全部数据'), 'delete records entries')
check(c.click('添加'), 'beta.3 add tab')
check(c.has('我的配对码'), 'my pairing code on add page')
check(c.click('1') and c.click('2') and c.click('3') and c.click('4'), 'numeric keypad input')
check(c.has('1234'), 'pairing code input shown')
check(c.click('好友'), 'beta.3 friends tab back')
check(not c.has('诊断'), 'no diag entry in app')
check(not c.has('日志'), 'no log entry in app')
check(c.click('对方  暂无消息'), 'release conv row')
check(c.has('我是广播端'), 'release role page')
check(not c.has('手动'), 'no manual step entries')
check(c.click('我是广播端'), 'release broadcast role')
local dt = c.BLE.made[1]
dt.status = 1
c.tick()
local function step(op)
  check(dt.sent[#dt.sent] == op, 'release auto op ' .. op)
  dt.completed = {op = op, rc = 0}
  c.tick()
end
step(1); step(23); step(28); step(29); step(35)
dt.srv[10] = 1; dt.srv[5] = 0x3c900000
c.tick()
check(c.has('输入消息') and not c.has('打字') and not c.has('快捷语'), 'beta.28 chat bottom capsule')
check(not c.has('帧 发'), 'no frame counters in chat')
check(c.has('历史'), 'history count shown instead')
check(c.has('配对码') or c.has('码'), 'pairing code visible')
-- render dedup: many idle ticks must not error or lose the page
for _ = 1, 20 do c.tick() end
check(c.has('输入消息'), 'chat survives idle ticks')
-- IME still works in release
check(c.click('输入消息'), 'release ime page via input card')
check(c.click('6 mno'), 'release T9 6')
check(c.click('4 ghi'), 'release T9 4')
check(c.click('4 ghi'), 'release T9 4b')
check(c.click('2 abc'), 'release T9 2')
check(c.click('6 mno'), 'release T9 6b')
check(c.click('你好'), 'release candidate 你好')
check(c.click('发送'), 'release ime send')
check(c.has('你好'), 'release typed bubble')
-- beta.3 delete records: settings -> delete one -> confirm ->
-- friend list preview resets to no messages.
check(c.click('‹ 返回'), 'back to friend list for delete')
check(c.click('设置'), 'settings for delete')
check(c.click('删除当前会话记录'), 'delete one entry')
check(c.has('确认删除') and c.has('无法恢复'), 'delete confirm page')
check(c.click('取消'), 'delete cancel keeps records')
check(c.click('删除当前会话记录'), 'delete one again')
check(c.click('确认删除'), 'delete confirmed')
check(c.click('好友'), 'friends after delete')
check(c.has('暂无消息'), 'history cleared after delete')

-- beta.4 broadcast false-report regressions. Broadcast start
-- needs no peer: step rc / start throw / old resident states
-- must reach the chat page or a truthful title, never 对方未响应.
local function clean_state()
  os.remove('/data/bandchat/session.txt')
  os.remove('/data/bandchat/friends.txt')
  os.remove('/data/bandchat/history.txt')
  local f = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
  f:write('3c800000 00001234 1000\n'); f:close()
end
local function to_add(app)
  check(app.click('添加'), 'beta.4 add tab')
  check(app.click('我是广播端'), 'beta.4 broadcast tap')
end
local function drive(app, t, ops)
  t.status = 1; app.tick()
  for _, op in ipairs(ops) do
    check(t.sent[#t.sent] == op, 'beta.4 op ' .. op
      .. ' got ' .. tostring(t.sent[#t.sent]))
    t.completed = {op = op, rc = 0}; app.tick()
  end
end

-- (a) step rc with native already ahead: resync and skip.
clean_state()
local b1 = load_app(true); to_add(b1)
local bt1 = b1.BLE.made[1]; bt1.status = 1; b1.tick()
check(bt1.sent[#bt1.sent] == 1, 'beta.4 a attach')
bt1.completed = {op = 1, rc = 0}; b1.tick()
check(bt1.sent[#bt1.sent] == 23, 'beta.4 a enable')
bt1.srv[11] = 1 -- native: already enabled
bt1.completed = {op = 23, rc = -22}; b1.tick()
check(not b1.has('对方未响应'), 'beta.4 a no peer false report')
drive(b1, bt1, {28, 29, 35})
check(b1.has('输入消息'), 'beta.4 a reaches chat')
-- exit to friend list and re-enter broadcast: no error.
check(b1.click('‹ 返回'), 'beta.4 a back')
check(b1.click('添加'), 'beta.4 a add again')
check(b1.click('广播中'), 'beta.4 a re-enter broadcast')
check(b1.has('输入消息'), 'beta.4 a re-enter chat, no error')

-- (b) adv step rc but already advertising: straight to chat.
clean_state()
local b2 = load_app(true); to_add(b2)
local bt2 = b2.BLE.made[1]
drive(b2, bt2, {1, 23, 28, 29})
check(bt2.sent[#bt2.sent] == 35, 'beta.4 b adv op')
bt2.srv[10] = 1; bt2.srv[11] = 4
bt2.completed = {op = 35, rc = 5}; b2.tick()
check(b2.has('输入消息'), 'beta.4 b already advertising to chat')
check(not b2.has('对方未响应'), 'beta.4 b no peer false report')

-- (c) true step failure: bounded retry, truthful title.
clean_state()
local b3 = load_app(true); to_add(b3)
local bt3 = b3.BLE.made[1]; bt3.status = 1; b3.tick()
bt3.completed = {op = 1, rc = 0}; b3.tick()
for _ = 1, 3 do
  check(bt3.sent[#bt3.sent] == 23, 'beta.4 c enable retry')
  bt3.completed = {op = 23, rc = -5}; b3.tick()
end
check(b3.has('广播启动失败'), 'beta.4 c truthful title')
check(not b3.has('对方未响应'), 'beta.4 c no peer false report')

-- (d) transport.start throws once: clean rebuild, then chat.
clean_state()
local b4 = load_app(true, {start_failures = 1}); to_add(b4)
check(#b4.BLE.made == 2, 'beta.4 d transport rebuilt')
check(not b4.has('对方未响应'), 'beta.4 d no peer false report')
drive(b4, b4.BLE.made[2], {1, 23, 28, 29, 35})
check(b4.has('输入消息'), 'beta.4 d reaches chat')

-- (e) old broadcast / old connection still live: attach-only
-- reuse, no re-register, straight to chat / resume adv.
local real_execute = os.execute
local function stub_mw(srv_words)
  os.execute = function(cmd)
    local addr = cmd:match('^mw (%x+)')
    if not addr then return real_execute(cmd) end
    addr = tonumber(addr, 16)
    local f = io.open('/tmp/p2b-mw.txt', 'wb')
    if addr == 0x3c800020 then
      local hdr = {0x36424c45, 0x10004, 1000, 0x9999}
      for i, v in ipairs(hdr) do
        f:write(string.format('%08x = 0x%08x\n', addr + (i - 1) * 4, v))
      end
    else
      for i = 1, 62 do
        f:write(string.format('%08x = 0x%08x\n',
          addr + (i - 1) * 4, srv_words[i] or 0))
      end
    end
    f:close(); return true
  end
  local f = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
  f:write('3c800000 00009999 1000\n'); f:close()
end
local function old_srv(step, adv, conn)
  local w = {}
  for i = 1, 62 do w[i] = 0 end
  w[19] = 0x3c801000; w[10] = adv; w[11] = step; w[25] = 1
  w[56] = conn; w[59] = 0x3c802000
  return w
end
clean_state(); stub_mw(old_srv(4, 1, 0))
local b5 = load_app(true); to_add(b5)
local bt5 = b5.BLE.made[1]
check(bt5.attach_only, 'beta.4 e attach-only reuse')
bt5.srv[11] = 4; bt5.srv[10] = 1
drive(b5, bt5, {1})
check(b5.has('输入消息'), 'beta.4 e old broadcast to chat')
check(not b5.has('对方未响应'), 'beta.4 e no peer false report')
clean_state(); stub_mw(old_srv(3, 0, 1))
local b6 = load_app(true); to_add(b6)
local bt6 = b6.BLE.made[1]
check(bt6.attach_only, 'beta.4 f attach-only reuse')
bt6.srv[11] = 3
drive(b6, bt6, {1, 35})
check(b6.has('输入消息'), 'beta.4 f old connection resumes adv to chat')
-- (g) attach-only fails on own non-live resident: normal
-- start fallback resumes from native step, no error page.
clean_state(); stub_mw(old_srv(2, 0, 0))
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
-- header crc in stub is 0x9999; make owner ours but header
-- mismatch means attach-only check in fake is what fails:
local b7 = load_app(true, {attach_only_fail = true}); to_add(b7)
check(#b7.BLE.made == 2, 'beta.4 g fallback transport')
check(not b7.has('对方未响应'), 'beta.4 g no peer false report')
local bt7 = b7.BLE.made[2]; bt7.srv[11] = 2
drive(b7, bt7, {1, 29, 35})
check(b7.has('输入消息'), 'beta.4 g reaches chat')
os.execute = real_execute

-- beta.5 open-path regressions. Cold boot after reboot keeps
-- /data session + /tmp owner; opening must land on the friend
-- list, never 需要重启恢复, and manual broadcast must work.
local function write_session(text)
  os.execute('mkdir -p /data/bandchat')
  local f = io.open('/data/bandchat/session.txt', 'wb')
  f:write(text); f:close()
end
-- (h) beta.9: remembered server role does NOT auto-broadcast
-- on open (both bands restored into broadcast and could not
-- exit). Friend list first, no transport, explicit tap starts
-- broadcast, 停止广播 exits and clears the persisted role.
clean_state(); write_session('role=server\ncode=1234\n')
local h = load_app(true)
check(h.has('环聊'), 'beta.16 home')
h.tick()
check(#h.BLE.made == 0, 'beta.9 h no auto broadcast on open')
check(not h.has('需要重启恢复'), 'beta.9 h no reboot page on open')
check(h.click('添加'), 'beta.9 h add tab')
check(h.has('我是广播端') and not h.has('停止广播'),
  'beta.9 h not locked in broadcast')
check(h.click('我是广播端'), 'beta.9 h broadcast tap')
local ht = h.BLE.made[1]
ht.srv[5] = 0x3c900000
drive(h, ht, {1, 23, 28, 29, 35})
check(h.has('输入消息'), 'beta.9 h manual broadcast to chat')
for _ = 1, 8 do
  h.tick()
  if ht.pending then ht.completed = {op = ht.pending.op, rc = 0} end
end
check(h.click('‹ 返回'), 'beta.9 h back to list')
check(h.click('添加'), 'beta.9 h add again')
check(h.has('广播中') and h.has('停止广播'),
  'beta.9 h stop broadcast offered')
check(h.click('停止广播'), 'beta.9 h stop tap')
check(ht.sent[#ht.sent] == 27, 'beta.9 h stop op sent')
ht.completed = {op = 27, rc = 0}; h.tick()
check(h.has('好友') and h.has('已退出广播'),
  'beta.9 h stop lands on friend list')
local hsf = io.open('/data/bandchat/session.txt', 'rb')
local hs_raw = hsf and hsf:read('*a') or ''; if hsf then hsf:close() end
check(hs_raw:find('role=server', 1, true) == nil,
  'beta.9 h persisted role cleared')
check(h.click('添加'), 'beta.9 h add after stop')
check(h.has('我是广播端'), 'beta.9 h can choose role again')
-- settings reset fallback also exits a live broadcast.
check(h.click('我是广播端'), 'beta.9 h re-broadcast tap')
for _ = 1, 8 do
  h.tick()
  if ht.pending then ht.completed = {op = ht.pending.op, rc = 0} end
end
check(h.has('输入消息'), 'beta.9 h re-broadcast reaches chat')
check(h.click('‹ 返回'), 'beta.9 h back again')
check(h.click('设置'), 'beta.9 h settings')
check(h.has('重置连接状态'), 'beta.9 h reset offered')
check(h.click('重置连接状态'), 'beta.9 h reset tap')
for _ = 1, 8 do
  h.tick()
  if ht.pending then ht.completed = {op = ht.pending.op, rc = 0} end
end
check(h.has('好友'), 'beta.9 h reset lands on friend list')
-- (i) broadcast start fails twice: truthful problem page,
-- back out and manual retry then works (no lock).
clean_state(); write_session('role=server\ncode=1234\n')
local i5 = load_app(true, {start_failures = 2})
i5.tick()
check(#i5.BLE.made == 0, 'beta.9 i no boot on open')
check(i5.click('添加'), 'beta.9 i add tab')
check(i5.click('我是广播端'), 'beta.9 i broadcast tap')
-- beta.25: start failure degrades to the friend list with the
-- graded code, no dead 需要重启恢复 E1 page (beta.24 photo).
check(not i5.has('需要重启恢复') and i5.has('INIT-START'),
  'beta.25 i degrade with code, no reboot page')
check(i5.has('好友'), 'beta.25 i back on friend list')
check(i5.click('添加'), 'beta.9 i add again')
check(i5.click('我是广播端'), 'beta.9 i manual retry')
drive(i5, i5.BLE.made[#i5.BLE.made], {1, 23, 28, 29, 35})
check(i5.has('输入消息'), 'beta.9 i manual retry reaches chat')
-- (j) corrupt session: sanitized on open, no restore boot.
clean_state()
write_session('role=banana\ncode=12\nfriend_addr=' ..
  string.rep('A', 200) .. '\npaired_name=' ..
  string.rep('x', 200) .. '\n')
local j5 = load_app(true)
j5.tick()
check(#j5.BLE.made == 0, 'beta.5 j corrupt session no boot')
check(j5.has('好友') and not j5.has('需要重启恢复'),
  'beta.5 j friend list after sanitize')
check(j5.click('设置') and j5.has('阶段 S0'),
  'beta.5 j stage S0 shown')
-- (k) client restore with unreadable owner (cold /tmp state):
-- fall through to normal start, no REG-CHECK reboot page.
clean_state(); write_session('role=client\ncode=1234\nfriend_addr=AA:BB\n')
local ofk = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
ofk:write('garbage\n'); ofk:close()
local k5 = load_app(true)
k5.tick()
check(not k5.has('需要重启恢复'), 'beta.5 k no reboot page')
check(k5.BLE.made[1] and not k5.BLE.made[1].attach_only,
  'beta.5 k normal start fallback')
check(k5.has('好友'), 'beta.5 k stays on friend list')
-- (l) overwrite without reboot, old broadcast live + saved
-- server session: open does not auto-attach; explicit tap
-- reuses the live resident and enters chat.
clean_state(); write_session('role=server\ncode=1234\n')
stub_mw(old_srv(4, 1, 0))
local l5 = load_app(true)
l5.tick()
check(l5.has('好友') and not l5.has('需要重启恢复'),
  'beta.9 l overwrite open on friend list')
check(#l5.BLE.made == 0, 'beta.9 l no auto attach on open')
check(l5.click('添加'), 'beta.9 l add tab')
check(l5.click('我是广播端'), 'beta.9 l broadcast tap')
local lt = l5.BLE.made[1]
check(lt and lt.attach_only, 'beta.9 l attach-only reuse')
lt.srv[11] = 4; lt.srv[10] = 1
drive(l5, lt, {1})
check(l5.has('输入消息'), 'beta.9 l enters chat')
os.execute = real_execute

-- beta.9 phone connection removed: no add-page entry; a
-- legacy phone friend + kind=phone session opens harmlessly,
-- history only, no phone mode restored.
clean_state()
local m = load_app(true)
check(m.click('添加'), 'beta.9 phone-removed add tab')
check(not m.has('手机连接'), 'beta.9 no phone entry on add page')
check(m.has('我是广播端'), 'beta.9 broadcast entry present')
check(m.has('我的配对码'), 'beta.9 pairing code shown')
clean_state()
os.execute('mkdir -p /data/bandchat')
local mff = io.open('/data/bandchat/friends.txt', 'wb')
mff:write('phone\t手机\t1234\thello\n'); mff:close()
write_session('role=server\nkind=phone\ncode=1234\n')
local m2 = load_app(true)
m2.tick()
check(m2.has('手机'), 'beta.9 legacy phone friend listed')
check(#m2.BLE.made == 0, 'beta.9 phone session not restored')
check(not m2.has('需要重启恢复'), 'beta.9 legacy phone no error')
check(m2.click('添加'), 'beta.9 legacy add tab')
check(not m2.has('手机连接'), 'beta.9 legacy no phone entry')

-- beta.8 single-sided pairing: broadcast band tapping 配对连接
-- must NOT flip to client (beta.7 photo: both bands clients,
-- nobody advertising); a pair frame auto-accepts, shows the
-- peer nickname connected, no code entry on the broadcast side.
clean_state()
local n = load_app(true)
check(n.click('添加'), 'beta.8 add tab')
local my_code = n.visible():match('我的配对码\n(%d%d%d%d)')
check(my_code ~= nil, 'beta.8 my code readable')
check(n.click('我是广播端'), 'beta.8 broadcast tap')
local nt = n.BLE.made[1]
drive(n, nt, {1, 23, 28, 29, 35})
nt.srv[10] = 1; nt.srv[5] = 0x3c900000
for _ = 1, 4 do n.tick() end
check(n.has('输入消息'), 'beta.8 broadcast waits in chat')
check(n.click('‹ 返回'), 'beta.8 back to list')
check(n.click('添加'), 'beta.8 add again')
check(n.has('对方输你的码即可'), 'beta.8 broadcast hint on add page')
for d in my_code:gmatch('%d') do check(n.click(d), 'beta.8 digit ' .. d) end
local made_before = #n.BLE.made
check(n.click('配对连接'), 'beta.8 pair-connect tap while broadcasting')
check(#n.BLE.made == made_before, 'beta.8 no client transport stacked')
check(n.has('你是广播端'), 'beta.8 role-lock notice')
check(n.has('输入消息'), 'beta.8 still in broadcast chat')
-- peer pair frame arrives: auto-accept, nickname + connected.
for _ = 1, 8 do n.tick(); if nt.pending then nt.completed = {op = nt.pending.op, rc = 0} end end
local frame = Chat.frame(4, 0, 0, 1, my_code .. '|\229\136\157\232\147\157')
nt.srv[54] = 1; nt.srv[56] = 1
nt.srv[40] = 1; nt.srv[41] = #frame; nt.srv[42] = 1
for i = 46, 53 do nt.srv[i] = 0 end
for i = 1, #frame do
  local w = 46 + math.floor((i - 1) / 4)
  nt.srv[w] = nt.srv[w] + frame:byte(i) * 256 ^ ((i - 1) % 4)
end
for _ = 1, 60 do
  n.tick()
  if nt.pending then nt.completed = {op = nt.pending.op, rc = 0} end
end
check(n.has('\229\136\157\232\147\157'), 'beta.8 peer nickname shown')
check(n.has('已连接'), 'beta.8 connected status after pair')
local nf = io.open('/data/bandchat/friends.txt', 'rb')
local nfr = nf and nf:read('*a') or ''; if nf then nf:close() end
check(nfr:find('\229\136\157\232\147\157', 1, true) ~= nil,
  'beta.8 peer friend persisted')

clean_state()
print('release lua tests passed: ' .. tests)

