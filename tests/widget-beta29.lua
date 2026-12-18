-- beta.29 widget tile regression test.
-- Hardware beta.28: 环聊 appeared in the system 添加小部件
-- list (registration proven), but adding the tile crashed
-- with widget.lua:12 attempt to call nil 'set_pos'. The tile
-- runs the luavgl binding (set/onevent/flags), not LVGL
-- C-style methods. This fake exposes ONLY luavgl, so any
-- C-style call errors here exactly like on the band; the
-- script must also degrade to WIDGET-E1, never traceback.
-- Run: lua5.4 tests/widget-beta29.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local srcf = io.open('lua/p2b_main.lua', 'rb')
local src = srcf:read('*a'); srcf:close()
local widget_src = src:match('local WIDGET_SRC=%[=%[(.-)%]=%]')
check(widget_src ~= nil, 'widget script extractable')
for _, bad in ipairs({'set_pos', 'add_event_cb',
    'set_style_text_font', ':set_text'}) do
  -- comments may name them; code lines must not call them
  local code = widget_src:gsub('%-%-[^\n]*', '')
  check(not code:find(bad, 1, true),
    'no C-style API in widget code: ' .. bad)
end

os.execute('mkdir -p /data/bandchat')
local function write_file(path, data)
  local f = io.open(path, 'wb'); f:write(data); f:close()
end
local function read_file(path)
  local f = io.open(path, 'rb')
  local raw = f and f:read('*a') or nil
  if f then f:close() end
  return raw
end

local function run_tile(opts)
  opts = opts or {}
  local objects = {}
  local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2},
    EVENT = {CLICKED = 1}, ALIGN = {TOP_LEFT = 2}}
  if not opts.no_res then
    function lvgl.HOR_RES() return 212 end
    function lvgl.VER_RES() return 520 end
  end
  function lvgl.OPA(n) return n end
  function lvgl.Font(_, size)
    if opts.font_fails then error('no font') end
    return size
  end
  local function object(parent, props, kind)
    if opts.object_fails then error('no object') end
    local o = {parent = parent, props = props or {},
               kind = kind, cbs = {}, flags = {}}
    function o:set(v)
      for k, val in pairs(v) do self.props[k] = val end
    end
    function o:clear_flag(f) self.flags[f] = nil end
    function o:add_flag(f) self.flags[f] = true end
    function o:onevent(ev, fn) self.cbs[ev] = fn end
    objects[#objects + 1] = o
    return o
  end
  function lvgl.Object(p, props) return object(p, props, 'object') end
  function lvgl.Label(p, props) return object(p, props, 'label') end
  package.loaded.lvgl = lvgl
  local chunk = assert(load(widget_src, 'widget.lua'))
  local ok, err = pcall(chunk)
  package.loaded.lvgl = nil
  return ok, err, objects
end

local function texts(objects)
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.props.text then
      out[#out + 1] = o.props.text
    end
  end
  return table.concat(out, '\n')
end

-- Two friends: title, hint, cards at grid positions, tap
-- writes the escaped pick and updates the hint via :set.
write_file('/data/bandchat/friends.txt',
  'AA:BB:CC:DD:EE:92\t100%25环\t2154\t你好\n'
  .. 'AA:BB:CC:DD:EE:93\t小环\t2155\t在吗\n')
os.remove('/data/bandchat/widget.txt')
local ok, err, objects = run_tile()
check(ok, 'tile runs under luavgl-only fake: ' .. tostring(err))
local shown = texts(objects)
check(shown:find('环聊好友', 1, true) ~= nil, 'tile title')
check(shown:find('点好友进聊天', 1, true) ~= nil, 'tile hint')
check(shown:find('100%环', 1, true) ~= nil, 'unescaped name shown')
check(shown:find('小环', 1, true) ~= nil, 'second friend shown')
local cards = {}
for _, o in ipairs(objects) do
  if o.kind == 'object' and o.cbs[1] then cards[#cards + 1] = o end
end
check(#cards == 2, 'two clickable friend cards')
check(cards[1].props.align and cards[1].props.align.y_ofs == 124,
  'first card placed by align y=124')
check(cards[2].props.align and cards[2].props.align.y_ofs == 194,
  'second card placed by align y=194')
check(cards[1].flags[2] == true, 'card CLICKABLE flag set')
cards[1].cbs[1]()
check(read_file('/data/bandchat/widget.txt') == '100%25环\n',
  'tap writes escaped pick')
check(texts(objects):find('WIDGET%-L[12]') ~= nil,
  'beta.31: no resident in host test, tap degrades to launch code')

-- No friends: empty hint, no cards, no crash.
write_file('/data/bandchat/friends.txt', '')
ok, err, objects = run_tile()
check(ok, 'empty tile runs: ' .. tostring(err))
check(texts(objects):find('暂无好友', 1, true) ~= nil,
  'empty hint shown')

-- Degraded environments never traceback out of the chunk:
-- missing HOR_RES/VER_RES, Font throwing, Object throwing
-- (fallback page attempt is pcall-guarded too).
write_file('/data/bandchat/friends.txt',
  'AA:BB:CC:DD:EE:93\t小环\t2155\t在吗\n')
ok, err = run_tile({no_res = true})
check(ok, 'no HOR_RES still runs: ' .. tostring(err))
ok, err, objects = run_tile({font_fails = true})
check(ok, 'font failure still runs: ' .. tostring(err))
check(texts(objects):find('小环', 1, true) ~= nil,
  'friend still shown without font')
ok, err = run_tile({object_fails = true})
check(ok, 'object failure swallowed, no traceback: '
  .. tostring(err))

print('widget-beta29: ' .. tests .. ' checks passed')
