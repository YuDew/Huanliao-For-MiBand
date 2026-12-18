-- 环聊清理表盘：只清理环聊自己的用户数据与临时驻留文件。
-- 打开时不自动删除；必须点「清理环聊资源」再点「确认清理」。
-- 不写系统注册/布局文件，不碰系统文件和其他表盘。
local lvgl = require('lvgl')

local VERSION = '1.0.0'
local DATA_DIR = '/data/bandchat'
local LIST_TMP = '/tmp/huanliao-cleaner-list.txt'

-- 已知数据文件（目录枚举失败时的兜底；枚举成功时目录内
-- 全部普通文件都会清，包括这里没列到的旧版本残留）。
local KNOWN_DATA = {
  'app.lua', 'widget.lua', 'widget.txt', 'friends.txt',
  'history.txt', 'session.txt', 'boot.log', 'stage.txt',
  'icon.bin', 'friends.txt.tmp', 'history.txt.tmp',
  'session.txt.tmp',
}
-- /tmp 里的环聊驻留/日志/通道文件（逐个白名单，不扫 /tmp）。
local TMP_FILES = {
  '/tmp/o66-native-ble-lock/owner',
  '/tmp/o66-ble-read.txt',
  '/tmp/o66-native-read.txt',
  '/tmp/o66-ble.log',
  '/tmp/p2b-mw.txt',
  '/tmp/p2b-test.log',
  '/tmp/bttool-adv.log',
  '/tmp/bttool-stop.log',
  '/tmp/bttool-in.txt',
  '/tmp/bttool-stop-in.txt',
  '/tmp/bandchat-widget-read.txt',
  '/tmp/p2b-9d-adapter-probe.txt',
}
local TMP_DIRS = { '/tmp/o66-native-ble-lock' }

-- 文件系统适配层：真机用 io/os；宿主测试注入假文件系统，
-- 保证测试绝不删宿主真实路径。
local FS = _G.HUANLIAO_CLEANER_FS or {
  exists = function(path)
    local f = io.open(path, 'rb')
    if f then f:close(); return true end
    return false
  end,
  remove = function(path) return os.remove(path) end,
  list_data = function()
    -- NSH ls 枚举目录，输出重定向到临时文件再读回。
    local ok = os.execute('ls ' .. DATA_DIR .. ' > ' .. LIST_TMP)
    if not (ok == true or ok == 0) then
      os.remove(LIST_TMP)
      return nil
    end
    local f = io.open(LIST_TMP, 'rb')
    if not f then return nil end
    local raw = f:read('*a') or ''
    f:close()
    os.remove(LIST_TMP)
    local names = {}
    for token in raw:gmatch('%S+') do
      local name = token:match('([^/]+)$')
      if name and name ~= '.' and name ~= '..'
        and name:match('^[%w%._%-]+$') then
        names[#names + 1] = name
      end
    end
    return names
  end,
}

local function clean()
  local removed, failed = 0, 0
  local seen = {}
  local function try_remove(path, existed)
    if seen[path] then return end
    seen[path] = true
    if not existed and not FS.exists(path) then return end
    local ok = FS.remove(path)
    if ok or not FS.exists(path) then
      removed = removed + 1
    else
      failed = failed + 1
    end
  end

  -- /data/bandchat 内全部文件：枚举到的 + 已知兜底名单。
  local listed = FS.list_data()
  local listed_set = {}
  if listed then
    for _, name in ipairs(listed) do
      listed_set[name] = true
      try_remove(DATA_DIR .. '/' .. name, true)
    end
  end
  for _, name in ipairs(KNOWN_DATA) do
    if not listed_set[name] then
      try_remove(DATA_DIR .. '/' .. name, false)
    end
  end
  -- 目录本身：文件清完后尝试移除（非空会失败并计入失败数，
  -- 提醒用户重启后再清一次）。
  try_remove(DATA_DIR, listed ~= nil)

  for _, path in ipairs(TMP_FILES) do try_remove(path, false) end
  for _, path in ipairs(TMP_DIRS) do try_remove(path, false) end
  return removed, failed
end

-- 界面：固定网格，面板先建、文字后建，按钮子标签不可点，
-- 避免子对象吞点击（beta.16/21 真机教训）。
local width, height = lvgl.HOR_RES(), lvgl.VER_RES()
local DS = {
  bg = 0x000000, card = 0x2b2f4a, input = 0x1a1d33,
  accent = 0x0b84ff, danger = 0x8e2f3c, text = 0xffffff,
  muted = 0x9aa3c7,
}
local root = lvgl.Object(nil, {
  w = width, h = height, bg_color = DS.bg,
  bg_opa = lvgl.OPA(100), border_width = 0, pad_all = 0,
})
root:clear_flag(lvgl.FLAG.SCROLLABLE)

local font_cache = {}
local function font(size, weight)
  local key = size .. (weight or '')
  if not font_cache[key] then
    local f = nil
    if weight then
      local ok, v = pcall(lvgl.Font, 'MiSans-' .. weight, size)
      if ok and v then f = v end
    end
    if not f then f = lvgl.Font('MiSans-Regular', size) end
    font_cache[key] = f
  end
  return font_cache[key]
end

local function no_click(o)
  if lvgl.FLAG.CLICKABLE then o:clear_flag(lvgl.FLAG.CLICKABLE) end
  return o
end

local panel = no_click(lvgl.Object(root, {
  w = width - 32, h = 196, bg_color = DS.input,
  bg_opa = lvgl.OPA(100), border_width = 0, pad_all = 0, radius = 24,
}))
panel:clear_flag(lvgl.FLAG.SCROLLABLE)

local labels = {}
for i = 1, 7 do
  labels[i] = no_click(lvgl.Label(root, {
    text = '', w = width - 24, h = 30, text_color = DS.text,
  }))
end

local buttons = {}
for i = 1, 2 do
  local b = lvgl.Object(root, {
    w = 128, h = 64, bg_opa = lvgl.OPA(100),
    border_width = 0, pad_all = 0, radius = 32,
  })
  b:clear_flag(lvgl.FLAG.SCROLLABLE)
  b:add_flag(lvgl.FLAG.CLICKABLE)
  local t = no_click(lvgl.Label(b, {
    text = '', text_color = DS.text, align = lvgl.ALIGN.CENTER,
  }))
  buttons[i] = { object = b, text = t, action = nil }
  local item = buttons[i]
  b:onevent(lvgl.EVENT.CLICKED, function()
    if item.action then item.action() end
  end)
end

local function place(obj, x, y, w, h)
  obj:set({ w = w, h = h,
    align = { type = lvgl.ALIGN.TOP_LEFT, x_ofs = x, y_ofs = y } })
  obj:clear_flag(lvgl.FLAG.HIDDEN)
end

local function text(i, value, y, size, color, weight)
  local o = labels[i]
  place(o, 12, y, width - 24, 34)
  o:set({ text = value, text_font = font(size, weight),
    text_color = color or DS.text, text_align = 2 })
end

local function button(i, value, x, y, w, h, color, action)
  local b = buttons[i]
  b.action = action
  place(b.object, x, y, w, h)
  b.object:set({ radius = math.floor(h / 2), bg_color = color })
  b.text:set({ text = value, w = w, h = 28,
    text_font = font(19, 'Demibold'), text_align = 2,
    text_color = DS.text,
    align = { type = lvgl.ALIGN.TOP_LEFT, x_ofs = 0,
      y_ofs = math.floor((h - 28) / 2) } })
end

local function hide_all()
  panel:add_flag(lvgl.FLAG.HIDDEN)
  for _, o in ipairs(labels) do o:add_flag(lvgl.FLAG.HIDDEN) end
  for _, b in ipairs(buttons) do
    b.action = nil
    b.object:add_flag(lvgl.FLAG.HIDDEN)
  end
end

local render_idle, render_confirm, render_done

render_idle = function()
  hide_all()
  text(1, '环聊清理', 44, 28, DS.text, 'Demibold')
  text(2, '清理环聊全部资源', 84, 14, DS.muted)
  place(panel, 16, 118, width - 32, 196)
  text(3, '好友与聊天记录', 138, 17)
  text(4, '小组件与会话数据', 172, 17)
  text(5, '日志与临时驻留文件', 206, 17)
  text(6, '不删系统文件', 240, 15, DS.muted)
  text(7, '版本 ' .. VERSION, 272, 13, DS.muted)
  button(1, '清理环聊资源', 26, 424, 160, 64, DS.accent,
    render_confirm)
end

render_confirm = function()
  hide_all()
  text(1, '确认清理？', 44, 28, DS.text, 'Demibold')
  text(2, '删除后不可恢复', 84, 14, DS.muted)
  place(panel, 16, 118, width - 32, 168)
  text(3, '好友、历史、昵称', 140, 17)
  text(4, '小组件与会话', 174, 17)
  text(5, '全部将被删除', 208, 17)
  text(6, '清理后请重启手环', 242, 15, DS.muted)
  button(1, '确认清理', 26, 322, 160, 60, DS.danger, function()
    local removed, failed = clean()
    render_done(removed, failed)
  end)
  button(2, '取消', 42, 406, 128, 60, DS.card, render_idle)
end

render_done = function(removed, failed)
  hide_all()
  if failed == 0 then
    text(1, '清理完成', 44, 28, DS.text, 'Demibold')
    text(2, '请重启手环', 84, 14, DS.muted)
  else
    text(1, '部分未清理', 44, 28, DS.text, 'Demibold')
    text(2, '重启后再清一次', 84, 14, DS.muted)
  end
  place(panel, 16, 118, width - 32, 168)
  text(3, '已清理 ' .. removed .. ' 项', 150, 20, DS.text, 'Demibold')
  text(4, '未清理 ' .. failed .. ' 项', 190, 17,
    failed == 0 and DS.muted or DS.text)
  text(5, '之后装环聊 beta.34', 230, 15, DS.muted)
  button(1, failed == 0 and '完成' or '再次清理',
    42, 424, 128, 64, DS.accent,
    failed == 0 and render_idle or render_confirm)
end

render_idle()

-- 宿主测试入口（真机忽略返回值）。
return { clean = clean, render_idle = render_idle }
