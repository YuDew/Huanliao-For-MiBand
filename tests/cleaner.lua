-- 环聊清理表盘宿主测试：假 lvgl + 假文件系统，
-- 绝不触碰宿主真实 /data、/tmp 路径。
local checks = 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then error('check failed: ' .. msg, 2) end
end

-- 假文件系统：files[path]=true 表示存在；fail[path]=true 表示删不掉。
local files, fail = {}, {}
local listed = nil
_G.HUANLIAO_CLEANER_FS = {
  exists = function(path) return files[path] == true end,
  remove = function(path)
    if fail[path] then return nil end
    -- 目录非空删不掉（与真机 rmdir 一致）。
    for p in pairs(files) do
      if p:sub(1, #path + 1) == path .. '/' then return nil end
    end
    if files[path] then files[path] = nil; return true end
    return nil
  end,
  list_data = function() return listed end,
}

-- 假 lvgl：记录对象、文字与点击回调，测真实命中路径
-- （按钮子标签不可点、点按钮才触发）。
local objects = {}
local function new_obj(kind)
  local o = { kind = kind, props = {}, flags = {}, events = {} }
  function o:set(p) for k, v in pairs(p) do self.props[k] = v end end
  function o:add_flag(f) self.flags[f] = true end
  function o:clear_flag(f) self.flags[f] = nil end
  function o:onevent(ev, cb) self.events[ev] = cb end
  objects[#objects + 1] = o
  return o
end
package.preload['lvgl'] = function()
  return {
    HOR_RES = function() return 212 end,
    VER_RES = function() return 520 end,
    OPA = function(v) return v end,
    Font = function(name, size) return name .. size end,
    Object = function(_, p) local o = new_obj('object'); o:set(p or {}); return o end,
    Label = function(_, p) local o = new_obj('label'); o:set(p or {}); return o end,
    FLAG = { SCROLLABLE = 'scroll', CLICKABLE = 'click', HIDDEN = 'hidden' },
    EVENT = { CLICKED = 'clicked' },
    ALIGN = { CENTER = 'center', TOP_LEFT = 'tl' },
  }
end

local cleaner = dofile('lua/cleaner.lua')

local function visible_texts()
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and not o.flags.hidden
      and o.props.text and o.props.text ~= '' then
      out[#out + 1] = o.props.text
    end
  end
  return table.concat(out, '|')
end
local function has(s) return visible_texts():find(s, 1, true) ~= nil end
local function click_button(text)
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.props.text == text then
      check(o.flags.click == nil, 'button child label non-clickable: ' .. text)
    end
  end
  -- 找到文字为 text 的按钮对象（其子标签刚被 set 过该文字，
  -- 按钮对象本身在标签之前创建，取最后一个带 clicked 的可见对象
  -- 前先按顺序配对）。
  local last_btn = nil
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events.clicked and not o.flags.hidden then
      last_btn = o
    end
    if o.kind == 'label' and o.props.text == text and last_btn then
      last_btn.events.clicked()
      return true
    end
  end
  return false
end

-- 打开只显示说明，不自动删。
files['/data/bandchat'] = true
files['/data/bandchat/friends.txt'] = true
listed = { 'friends.txt' }
check(has('环聊清理'), 'idle title')
check(has('清理环聊资源'), 'idle big button')
check(files['/data/bandchat/friends.txt'], 'nothing deleted on open')

-- 第一次点击只进确认页，仍不删；取消回主页。
check(click_button('清理环聊资源'), 'tap clean')
check(has('确认清理？'), 'confirm page')
check(files['/data/bandchat/friends.txt'], 'nothing deleted before confirm')
check(click_button('取消'), 'tap cancel')
check(has('环聊清理'), 'back to idle')
check(files['/data/bandchat/friends.txt'], 'cancel deletes nothing')

-- 确认后：枚举到的未知旧文件 + 已知文件 + /tmp 白名单全清，
-- 目录与 lock 目录一并移除；系统路径不在名单内。
files = {
  ['/data/bandchat'] = true,
  ['/data/bandchat/friends.txt'] = true,
  ['/data/bandchat/history.txt'] = true,
  ['/data/bandchat/widget.lua'] = true,
  ['/data/bandchat/old-unknown.dat'] = true,
  ['/tmp/o66-native-ble-lock/owner'] = true,
  ['/tmp/o66-native-ble-lock'] = true,
  ['/tmp/p2b-test.log'] = true,
  ['/tmp/p2b-mw.txt'] = true,
  ['/data/quickapp/apps.json'] = true,
  ['/data/app/home/home.db'] = true,
}
listed = { 'friends.txt', 'history.txt', 'widget.lua', 'old-unknown.dat' }
check(click_button('清理环聊资源'), 'tap clean again')
check(click_button('确认清理'), 'tap confirm')
check(has('清理完成'), 'done page')
check(has('已清理 9 项'), 'removed count 9: ' .. visible_texts())
check(has('未清理 0 项'), 'failed count 0')
for path in pairs(files) do
  check(path == '/data/quickapp/apps.json'
    or path == '/data/app/home/home.db',
    'only system files remain, left: ' .. path)
end

-- 枚举失败时已知名单兜底；删不掉的计失败并提示重启再清。
files = {
  ['/data/bandchat'] = true,
  ['/data/bandchat/session.txt'] = true,
  ['/data/bandchat/boot.log'] = true,
}
fail = { ['/data/bandchat/boot.log'] = true }
listed = nil
local removed, failed = cleaner.clean()
check(removed == 1 and failed == 2,
  'fallback counts removed=1 failed=2, got ' .. removed .. '/' .. failed)
check(files['/data/bandchat/boot.log'], 'failed file remains')

-- 空状态再清：0 项，不报错。
files, fail, listed = {}, {}, nil
removed, failed = cleaner.clean()
check(removed == 0 and failed == 0, 'empty clean is 0/0')

print('cleaner: ' .. checks .. ' checks passed')
