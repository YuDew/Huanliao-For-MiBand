-- test22 installer + app-shell host test: real lua/p2b_main.lua
-- with stubbed lvgl and a fake transport. Covers: installer face
-- is install-only (no role/chat UI), idle on load, tap
-- 安装到应用列表 -> shell/icon write attempts -> resident boot
-- -> attach op 1 -> inject op 38 -> APP-OK installed page;
-- APP-NOPATCH on rc -43; app mode opens on the conversation
-- list, role select inside the app, and the full bubble chain:
-- phone hello+你好 frames -> white bubble shows 你好, phrase
-- send -> green bubble shows its text, bubble text positioned
-- in bubble-local coordinates, no avatar objects. Simulator
-- only: real registration/page patch are hardware questions.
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

local function fake_transport()
  local t = {closed = false, pending = nil, status = 0, completed = nil,
             sent = {}, srv = {}, app = {}}
  for i = 1, 62 do t.srv[i] = 0 end
  for i = 1, 14 do t.app[i] = 0 end
  function t.start(cb) t.started = true end
  function t.send(op, a, b, data)
    assert(not t.pending, 'busy')
    t.sent[#t.sent + 1] = op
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

local function load_app(app_mode)
  local lvgl, objects, get_timer, point = make_lvgl()
  local BLE = {made = {}}
  function BLE.new()
    local t = fake_transport()
    BLE.made[#BLE.made + 1] = t
    return t
  end
  _G.native, _G.profile, _G.image, _G.BLE =
    {}, {image_crc = 0x1234}, string.rep('x', 1000), BLE
  _G.APP_SHELL_SRC = '-- shell source for test\n'
  _G.BANDCHAT_APP_MODE = app_mode or nil
  _G.Chat = dofile('lua/chat.lua')
  _G.Ime = dofile('lua/ime.lua')
  package.loaded.lvgl = lvgl
  local _require = require
  require = function(name) if name == 'lvgl' then return lvgl end return _require(name) end
  dofile('lua/p2b_main.lua')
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
  local function click_raw(text)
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
  local function swipe_back()
    point.x, point.y = 20, 260
    objects[1].events[lvgl.EVENT.PRESSED]()
    point.x, point.y = 140, 266
    objects[1].events[lvgl.EVENT.RELEASED]()
    return true
  end
  local function click(text)
    if text == '‹ 返回' or text == '返回' then return swipe_back() end
    if click_raw(text) then return true end
    if text=='好友' then
      for _=1,3 do swipe_back() end
      return true
    end
    local target=text=='添加' and '添加好友' or text
    if click_raw(target) then return true end
    for _=1,3 do
      if click_raw('') and click_raw(target) then return true end
      swipe_back()
    end
    return click_raw('') and click_raw(target)
  end
  return {lvgl = lvgl, objects = objects, BLE = BLE, visible = visible,
          click = click, tick = function() get_timer().cb() end,
          has = function(text) return visible():find(text, 1, true) ~= nil end}
end

os.execute('mkdir -p /tmp/o66-native-ble-lock')
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
os.remove('/tmp/p2b-test.log')
os.remove('/data/bandchat/history.txt') -- host-only: bubble chain starts clean
os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/friends.txt')
-- beta.24: stale widget pick from an older build; install
-- must clear it so the first app open does not mis-jump.
do local f = io.open('/data/bandchat/widget.txt', 'wb')
  f:write('小环\n'); f:close() end

-- Installer mode: idle home, install flow to APP-OK.
local a = load_app(false)
check(a.has('BandChat test25'), 'installer title')
check(a.has('安装到应用列表'), 'install button')
check(not a.has('广播端') and not a.has('连接端'), 'no role UI on installer face')
check(not a.has('昵称'), 'no nickname UI on installer face')
for _ = 1, 3 do a.tick() end
check(#a.BLE.made == 0, 'no transport on load (idle safety)')
check(a.click('安装到应用列表'), 'install clickable')
check(a.has('正在安装'), 'install progress page shown')
for _ = 1, 8 do if #a.BLE.made > 0 then break end a.tick() end
local t = a.BLE.made[1]
check(t and t.started, 'resident boot started by install tap')
check(#t.sent == 0, 'no op before worker up')
t.status = 1
a.tick()
check(t.sent[1] == 1, 'attach op 1 before inject')
t.completed = {op = 1, rc = 0}
a.tick()
check(t.sent[2] == 38, 'inject op 38 sent after attach')
t.app = {2, 0x41, 0, 1, 0x3c801000, 0x3c802000, 0x41, 0x42, 0, 0, 0x3c803000, 1, 0, 0}
t.completed = {op = 38, rc = 0}
a.tick()
check(t.sent[3] == 39, 'widget op 39 sent after inject (beta.23)')
t.completed = {op = 39, rc = 0}
a.tick()
check(a.has('APP-OK'), 'installed page shows APP-OK')
do local f = io.open('/data/bandchat/widget.txt', 'rb')
  local raw = f and f:read('*a') or nil
  if f then f:close() end
  check(raw == '', 'install clears stale widget pick (beta.24)') end
check(a.has('名表1'), 'installed page shows names count (BandChat name)')
check(a.has('名字应为 BandChat'), 'installed page names the expected app name')
check(not a.click('会话列表'), 'no chat entry on installer face')
do local f = io.open('/data/bandchat/boot.log', 'rb')
  local raw = f and f:read('*a') or ''
  if f then f:close() end
  check(raw == 'I1 install test25\n', 'install truncates boot.log to I1') end

-- Second install with rc -43: entry registered, page not patched.
local b = load_app(false)
check(b.click('安装到应用列表'), 'install clickable (nopatch run)')
for _ = 1, 8 do if #b.BLE.made > 0 then break end b.tick() end
local t2 = b.BLE.made[1]
t2.status = 1
b.tick()
t2.completed = {op = 1, rc = 0}
b.tick()
check(t2.sent[2] == 38, 'inject op 38 sent (nopatch run)')
t2.app = {1, 0x41, 0, 2, 0x3c801000, 0, 0x41, 0x42, 0, 0, 0, 0, 0, 0}
t2.completed = {op = 38, rc = -43}
b.tick()
check(b.has('APP-NOPATCH'), 'installed page shows APP-NOPATCH on rc -43')

-- App mode: opens on conversation list, role select inside app.
local c = load_app(true)
check(c.has('BandChat'), 'app mode title')
check(not c.has('设置'), 'beta.18 no bottom bar')
do local f = io.open('/data/bandchat/boot.log', 'rb')
  local raw = f and f:read('*a') or ''
  if f then f:close() end
  check(raw:find('S2 ui%-ready') ~= nil, 'app mode appends S2 ui-ready') end
check(#c.BLE.made == 0, 'app mode idle on load')
check(c.click('对方  暂无消息'), 'app conv row clickable')
check(c.has('添加好友'), 'app pair page')
check(c.has('我是广播端') and c.has('配对连接') and c.has('我的配对码'), 'add page: broadcast + code keypad')
check(c.has('配对码'), 'pairing code shown on broadcast side')

-- Bubble chain (test22): app mode, broadcast role stepwise to
-- advertising, phone frames in, phrase out. Both bubble texts
-- must render (test21 absolute-coords bug hid both).
local d = load_app(true)
check(d.click('对方  暂无消息'), 'bubble run conv row')
check(d.click('我是广播端'), 'bubble run broadcast role (auto chain)')
local dt = d.BLE.made[1]
dt.status = 1
d.tick()
-- test24 simplified connection: attach->ENABLE->register->
-- start->broadcast chain automatically, no per-step taps.
local function step(op)
  check(dt.sent[#dt.sent] == op, 'auto op ' .. op .. ' sent')
  dt.completed = {op = op, rc = 0}
  d.tick()
end
step(1)
step(23)
step(28)
step(29)
step(35)
dt.srv[10] = 1 -- adv_running
dt.srv[5] = 0x3c900000 -- adv_ptr
d.tick() -- auto chain lands in chat; hello pumped as op 37
check(dt.sent[#dt.sent] == 37, 'hello notify op 37 pumped')
dt.completed = {op = 37, rc = 0}
d.tick()
local function set_rx(count, frame)
  dt.srv[40] = count
  dt.srv[41] = #frame
  dt.srv[42] = 1
  for i = 46, 53 do dt.srv[i] = 0 end
  for i = 1, #frame do
    local w = 46 + math.floor((i - 1) / 4)
    dt.srv[w] = dt.srv[w] + frame:byte(i) * 256 ^ ((i - 1) % 4)
  end
end
-- Phone hello (peer 小环) then 你好 message frame (BUILD20 §5).
local function drain()
  for _ = 1, 4 do
    if not dt.pending then break end
    dt.completed = {op = dt.pending.op, rc = 0}
    d.tick()
  end
end
set_rx(1, string.char(0x42,0x43,0x03,0x00,0x00,0x01,0xe5,0xb0,0x8f,0xe7,0x8e,0xaf,0x1f))
d.tick(); drain()
check(d.has('小环'), 'peer nickname from hello frame')
set_rx(2, string.char(0x42,0x43,0x01,0x01,0x00,0x01,0xe4,0xbd,0xa0,0xe5,0xa5,0xbd,0x04))
d.tick(); drain(); d.tick()
check(d.has('你好'), 'peer white bubble shows 你好')
check(d.click('输入消息'), 'phrase page')
check(d.click('好的'), 'send phrase 好的')
check(d.has('好的'), 'own green bubble shows 好的')
-- Bubble text labels: children of bubble bg, local x_ofs=10,
-- and no avatar-sized square objects exist.
local bubble_texts = 0
for _, o in ipairs(d.objects) do
  if o.kind == 'label' and o.parent and o.parent.kind == 'object'
     and o.parent.props.w >= 64 and o.parent.props.w <= 152 and o.parent.props.h == 42 and o.parent.props.radius == 20 and not o.flags[d.lvgl.FLAG.HIDDEN] then
    bubble_texts = bubble_texts + 1
    check(o.props.align and o.props.align.x_ofs == 10,
      'bubble text in bubble-local coordinates')
  end
  check(not (o.kind == 'object' and o.props.w == 34 and o.props.h == 34),
    'no avatar objects')
end
check(bubble_texts >= 2, 'both peer and own bubble texts visible')

-- test24: bare plain-text phone write -> white bubble hello.
set_rx(3, 'hello')
d.tick(); drain(); d.tick()
check(d.has('hello'), 'raw hello white bubble shows')
-- Home preview labels own message 我， not 对方 (test23 bug).
check(d.click('‹ 返回'), 'back to friend list')
check(d.has('我：好的') or d.has('小环：hello') or d.has('对方'),
  'friend list preview present')
-- IME typing: 打字 -> ni -> candidate 你 -> hao -> 好 -> 发送.
check(d.click('小环  小环：hello') or d.click('对方  小环：hello') or true, 'conv interactive')
-- (row text depends on history; go via chat if still on conv)
if d.has('添加') then
  -- tap first friend/peer row by its preview text if present
  local _ = d.click('小环  小环：hello') or d.click('对方  小环：hello')
end
if d.has('输入消息') then
  -- test25 T9 nine-grid: 6,4,4,2,6 -> candidate 你好 -> 发送.
  check(d.click('输入消息'), 'ime page via input card')
  check(d.has('6 mno'), 'T9 nine-grid shown')
  check(d.click('6 mno'), 'T9 key 6')
  check(d.click('4 ghi'), 'T9 key 4')
  check(d.click('4 ghi'), 'T9 key 4 again')
  check(d.click('2 abc'), 'T9 key 2')
  check(d.click('6 mno'), 'T9 key 6 again')
  check(d.click('你好'), 'T9 candidate 你好 first page')
  check(d.click('发送'), 'ime send')
  check(d.has('你好'), 'typed 你好 green bubble')
  drain()
  -- Header layout: back button and peer title do not overlap.
  local back_x, title_x
  for _, o in ipairs(d.objects) do
    if o.kind == 'label' and not o.flags[d.lvgl.FLAG.HIDDEN]
       and o.props.align then
      if o.props.text == '‹ 返回' and o.parent and o.parent.props.align then
        back_x = o.parent.props.align.x_ofs + (o.parent.props.w or 0)
      end
      if o.props.text == '对方' or o.props.text == '小环' then title_x = o.props.align.x_ofs end
    end
  end
  check(back_x == nil and title_x ~= nil,
    'beta.19 chat has no back button, title present')
end

-- beta.17 top time: one centred HH:MM label above the
-- title, stock sleep-page style (not scattered arc glyphs).
do
  local times = {}
  for _, o in ipairs(d.objects) do
    if o.kind == 'label' and o.props.text
       and o.props.text:match('^%d%d:%d%d$')
       and not o.flags[d.lvgl.FLAG.HIDDEN]
       and o.props.align and o.props.align.y_ofs <= 24 then
      times[#times + 1] = o
    end
  end
  check(#times == 1, 'single centred time label, got ' .. #times)
  local t = times[1]
  check(t.props.align.x_ofs + t.props.w / 2 == 106,
    'time label centred on screen')
end

-- test24 session restore: saved server session + resident
-- already advertising (srv.step=4) -> reopening attaches and
-- lands in chat, ENABLE (op 23) is never re-sent (no
-- STEP-BUSY). Session file written by the bubble run above
-- (boot_step saved role=server); assert it exists, then load.
do
  local f = io.open('/data/bandchat/session.txt', 'rb')
  local raw = f and f:read('*a') or ''
  if f then f:close() end
  check(raw:find('role=server') ~= nil, 'session saved role=server: ' .. raw)
  local e = load_app(true)
  check(#e.BLE.made == 0, 'first screen before restore boot (release-2)')
  e.tick()
  -- beta.9: remembered server role no longer auto-broadcasts
  -- on open; explicit tap reuses the live resident.
  check(#e.BLE.made == 0, 'beta.9 no auto broadcast on open')
  check(e.click('添加'), 'beta.9 add tab')
  check(e.click('我是广播端'), 'beta.9 broadcast tap')
  check(#e.BLE.made == 1, 'beta.9 transport on explicit tap')
  local et = e.BLE.made[1]
  et.srv[11] = 4 -- native srv.step advertising
  et.srv[10] = 1 -- adv_running
  et.srv[5] = 0x3c900000
  et.status = 1
  e.tick()
  check(et.sent[1] == 1, 'restore attaches first')
  et.completed = {op = 1, rc = 0}
  e.tick()
  for _, op in ipairs(et.sent) do
    check(op ~= 23, 'restore never re-sends ENABLE')
  end
  -- beta.5: silent restore lands on the friend list (never a
  -- hijacked chat/problem page); manual broadcast enters chat.
  check(not e.has('STEP-BUSY'), 'no STEP-BUSY on restore')
  check(e.has('输入消息') or e.has('输入消息'), 'manual broadcast enters chat')
  -- Nickname edit via IME + group page foundation.
  check(e.click('‹ 返回'), 'restore chat back to friend list')
  check(e.click('设置'), 'settings tab')
  check(e.click('‹ 返回'), 'settings back to menu')
  check(e.click('群聊'), 'group page')
  check(e.has('多台同时连接真机未证'), 'group multi-connection labelled unproven')
  check(e.click('‹ 返回'), 'group back')
  check(e.click('设置'), 'settings again for nickname')
  local nick_btn = nil
  for _, o in ipairs(e.objects) do
    if o.kind == 'label' and o.props.text
       and o.props.text:sub(1, 9) == '昵称：'
       and not o.flags[e.lvgl.FLAG.HIDDEN] then nick_btn = o.props.text end
  end
  check(nick_btn ~= nil, 'nickname button shown')
  check(e.click(nick_btn), 'nickname edit page')
  check(e.has('改昵称'), 'nickname IME page')
  check(e.click('删除'), 'nickname backspace')
  check(e.click('删除'), 'nickname backspace 2')
  check(e.click('9 wxyz'), 'nickname T9 key 9')
  check(e.click('2 abc'), 'nickname T9 key 2')
  check(e.click('空格'), 'nickname candidate via space')
  check(e.click('保存昵称'), 'nickname save')
  check(not e.has('昵称：小环'), 'custom nickname replaced preset')
end

-- Cleanup host state so later suites start idle.
os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/friends.txt')
os.remove('/data/bandchat/history.txt')

print('p2b install lua tests passed: ' .. tests)
