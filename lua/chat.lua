-- BandChat chat layer (test20): framing, stop-and-wait ack/retry,
-- reassembly + dedupe, and /data history. Pure Lua, no lvgl/BLE:
-- the caller injects send(frame), now() (250 ms ticks) and a store
-- {read=fn()->string|nil, write=fn(string)->bool}. Host-tested in
-- tests/chat-lua.lua with a lossy fake channel; the on-band send
-- paths are client write (op 8) and server notify (op 37), the
-- receive paths are client notify events and server rx polling.
--
-- Frame (<=20 bytes, fits default ATT MTU 23 payload and the
-- server rx_data 32-byte slot):
--   'B' 'C' type seq frag total payload[<=13] xor
-- type 1 = message fragment, 2 = ack (frag = acked fragment),
-- 3 = hello (payload = nickname, seq 0, frag 0, total 1, acked
-- like a message fragment so the sender learns the peer is live).
-- test24: type 4 = pair request (payload 'CODE|nickname'),
-- type 5 = pair accept (payload = nickname), type 6 = group
-- message fragment (same ack/retry as type 1). Non-frame plain
-- text writes (phone nRF 'hello') are shown as peer messages
-- with state 'raw' instead of being silently dropped.
-- Stop-and-wait per fragment: the server side only retains the
-- LAST write (rx_data) and notifications are sampled, so pacing
-- by ack is what makes loss detectable and recoverable.
local M = {}
M.MAX_PAYLOAD = 13
M.MAX_FRAGS = 8
M.ACK_TIMEOUT = 12 -- ticks (250 ms each) = 3 s
M.MAX_TRIES = 6
M.HISTORY_CAP = 100
M.QUEUE_CAP = 16 -- beta.20: bounded send queue, drop-oldest
M.FRIENDS_CAP = 32
M.PHRASES = {
 '你好', '在吗？', '好的', '收到', '等我一下', '马上到',
 '在哪里？', '吃饭了吗', '晚安', '谢谢', '哈哈哈', '厉害',
 '加油', '没问题', '稍等', '我先走了', '(^_^)', '(T_T)',
 'OK', '666',
}
M.NICKNAMES = { '小环', '蛙蛙', '星星', '月亮', '阿蓝', '小米' }

local function xor_sum(s)
 local x = 0
 for i = 1, #s do x = x ~ s:byte(i) end
 return x
end

function M.frame(typ, seq, frag, total, payload)
 payload = payload or ''
 assert(#payload <= M.MAX_PAYLOAD, 'payload too long')
 local body = 'BC' .. string.char(typ, seq % 256, frag, total) .. payload
 return body .. string.char(xor_sum(body))
end

-- Returns type, seq, frag, total, payload or nil for non-frames
-- (plain writes like the old 'hello', CCCD values, torn data).
function M.parse(data)
 if type(data) ~= 'string' or #data < 7 or #data > 20 then return nil end
 if data:sub(1, 2) ~= 'BC' then return nil end
 if xor_sum(data:sub(1, #data - 1)) ~= data:byte(#data) then return nil end
 local typ, seq, frag, total = data:byte(3), data:byte(4), data:byte(5), data:byte(6)
 if typ < 1 or typ > 6 then return nil end
 if total < 1 or total > M.MAX_FRAGS or frag >= total then return nil end
 return typ, seq, frag, total, data:sub(7, #data - 1)
end

-- Split text into <=13-byte chunks without splitting a UTF-8
-- codepoint (back off over continuation bytes 0x80..0xBF).
function M.split_text(text, limit)
 limit = limit or M.MAX_PAYLOAD
 local out, i = {}, 1
 while i <= #text do
  local j = math.min(i + limit - 1, #text)
  while j > i and j < #text do
   local b = text:byte(j + 1)
   if b >= 0x80 and b < 0xC0 then j = j - 1 else break end
  end
  out[#out + 1] = text:sub(i, j)
  i = j + 1
 end
 if #out == 0 then out[1] = '' end
 return out
end

local function escape(s)
 return (tostring(s or ''):gsub('[%%\t\n\r]', function(c) return string.format('%%%02X', c:byte()) end))
end
local function unescape(s)
 return (tostring(s or ''):gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end))
end

-- History store: line 1 = meta (next_seq, nickname), then one
-- entry per line: dir \t state \t seq \t escaped-text.
-- dir: 'me' | 'peer'; state: sending|delivered|failed|recv.
function M.store_load(store)
 local hist, meta = {}, { next_seq = 1, nickname = M.NICKNAMES[1] }
 local ok, raw = pcall(function() return store and store.read and store.read() end)
 if not ok or type(raw) ~= 'string' then return hist, meta end
 if #raw > 65536 then raw = raw:sub(1, 65536) end
 local first = true
 for line in (raw .. '\n'):gmatch('([^\n]*)\n') do
  if line ~= '' then
   if first then
    first = false
    local seq, nick = line:match('^meta\t(%d+)\t(.*)$')
    if seq then meta.next_seq = (tonumber(seq) or 1) % 256
     meta.nickname = unescape(nick):sub(1, 64)
     if meta.nickname == '' then meta.nickname = M.NICKNAMES[1] end end
   else
    local dir, state, seq, text = line:match('^(%a+)\t(%a+)\t(%d+)\t(.*)$')
    if dir and (dir == 'me' or dir == 'peer') then
     hist[#hist + 1] = { dir = dir, state = state, seq = (tonumber(seq) or 0) % 256,
      text = unescape(text):sub(1, 512) }
     while #hist > M.HISTORY_CAP do table.remove(hist, 1) end
    end
   end
  end
 end
 return hist, meta
end

function M.store_save(store, hist, meta)
 if not store or not store.write then return false end
 hist = hist or {}; meta = meta or { next_seq = 1, nickname = '' }
 meta.next_seq = (tonumber(meta.next_seq) or 1) % 256
 while #hist > M.HISTORY_CAP do table.remove(hist, 1) end
 local lines = { 'meta\t' .. (meta.next_seq % 256) .. '\t' .. escape(meta.nickname or '') }
 for _, e in ipairs(hist) do
  lines[#lines + 1] = e.dir .. '\t' .. e.state .. '\t' .. (e.seq % 256) .. '\t' .. escape(e.text)
 end
 return store.write(table.concat(lines, '\n') .. '\n')
end

-- test24 plain-text fallback: a write that is not a BC frame but
-- is printable UTF-8/ASCII (phone nRF bare 'hello', a future
-- third-party client) becomes a peer message, state 'raw'.
-- Torn BC frames and binary/control data stay rejected.
function M.plain_text(data)
 if type(data) ~= 'string' or #data < 1 or #data > 32 then return nil end
 if data:sub(1, 2) == 'BC' then return nil end
 local i = 1
 while i <= #data do
  local b = data:byte(i)
  if b < 32 or b == 127 then return nil end
  if b < 128 then i = i + 1
  elseif b >= 194 and b < 224 then
   local b2 = data:byte(i + 1)
   if not b2 or b2 < 128 or b2 >= 192 then return nil end
   i = i + 2
  elseif b >= 224 and b < 240 then
   local b2, b3 = data:byte(i + 1), data:byte(i + 2)
   if not b2 or not b3 or b2 < 128 or b2 >= 192 or b3 < 128 or b3 >= 192 then return nil end
   i = i + 3
  else return nil end
 end
 return data
end

-- Conversation-list preview: own messages are labelled 我，
-- peer messages with the peer nickname (test23 mislabelled own
-- messages as 对方xxx on the home page).
function M.preview(entry, peer_name)
 if not entry then return '暂无消息' end
 local who = entry.dir == 'me' and '我' or (peer_name or '对方')
 return who .. '：' .. entry.text
end

-- Pairing code: 4 digits, shown on the broadcast band, typed on
-- the connect band. Persisted in the session store so the same
-- code keeps working; paired friends never re-enter it.
function M.make_code(seed)
 return string.format('%04d', (math.floor(seed or 0) % 9000) + 1000)
end
function M.valid_code(s)
 return type(s) == 'string' and s:match('^%d%d%d%d$') ~= nil
end

-- Friends store: one line per friend addr \t name \t code \t
-- last-message. Address is the BLE address when known
-- (client role), the peer hex from the server handlers, or
-- 'name:<nickname>' before any address was captured.
function M.friends_load(store)
 local out = {}
 local ok, raw = pcall(function() return store and store.read and store.read() end)
 if not ok or type(raw) ~= 'string' then return out end
 for line in (raw:sub(1, 32768) .. '\n'):gmatch('([^\n]*)\n') do
  local addr, name, code, last = line:match('^([^\t]+)\t([^\t]*)\t([^\t]*)\t(.*)$')
  if addr then
   local f = { addr = unescape(addr):sub(1, 64), name = unescape(name):sub(1, 64),
    code = unescape(code):sub(1, 16), last = unescape(last):sub(1, 256) }
   if (f.addr ~= '' or f.name ~= '') and not M.friend_find(out, f.addr, f.name)
      and #out < M.FRIENDS_CAP then out[#out + 1] = f end
  end
 end
 return out
end
function M.friends_save(store, list)
 if not store or not store.write then return false end
 local lines = {}
 for i, f in ipairs(list or {}) do
  if i > M.FRIENDS_CAP then break end
  lines[#lines + 1] = table.concat({ escape(f.addr or ''), escape(f.name or ''),
   escape(f.code or ''), escape(f.last or '') }, '\t')
 end
 return store.write(table.concat(lines, '\n') .. (#lines > 0 and '\n' or ''))
end
function M.friend_find(list, addr, name)
 for _, f in ipairs(list) do
  if addr and addr ~= '' and f.addr == addr then return f end
 end
 for _, f in ipairs(list) do
  if name and name ~= '' and f.name == name then return f end
 end
 return nil
end
function M.friend_upsert(list, friend)
 local f = M.friend_find(list, friend.addr, friend.name)
 if not f then
  f = { addr = friend.addr or '', name = friend.name or '',
   code = friend.code or '', last = friend.last or '' }
  list[#list + 1] = f
  return f, true
 end
 if friend.addr and friend.addr ~= '' then f.addr = friend.addr end
 if friend.name and friend.name ~= '' then f.name = friend.name end
 if friend.code and friend.code ~= '' then f.code = friend.code end
 if friend.last and friend.last ~= '' then f.last = friend.last end
 return f, false
end

-- Session store: role/code/group survive exit + reboot so
-- reopening the app restores instead of re-asking (test23
-- STEP-BUSY). key=value lines, values escaped.
function M.session_load(store)
 local out = {}
 local ok, raw = pcall(function() return store and store.read and store.read() end)
 if not ok or type(raw) ~= 'string' then return out end
 raw = raw:sub(1, 8192)
 for line in (raw .. '\n'):gmatch('([^\n]*)\n') do
  local k, v = line:match('^([%w_]+)=(.*)$')
  if k then out[k] = unescape(v) end
 end
 return out
end
function M.session_save(store, session)
 if not store or not store.write then return false end
 session = session or {}
 local keys = {}
 for k in pairs(session) do if #keys < 32 then keys[#keys + 1] = k end end
 table.sort(keys)
 local lines = {}
 for _, k in ipairs(keys) do
  if session[k] ~= nil and session[k] ~= '' then
   lines[#lines + 1] = k .. '=' .. escape(tostring(session[k]))
  end
 end
 return store.write(table.concat(lines, '\n') .. (#lines > 0 and '\n' or ''))
end

-- Group relay foundation (test24): the host band forwards a
-- received group message to every other member sender. Pure
-- logic, host-tested; simultaneous multi-connection on real
-- hardware is NOT proven yet (single client session + single
-- server registration today), so the UI labels group mode as
-- such instead of pretending it works end to end.
function M.relay_group(text, senders, except)
 local n = 0
 for name, send in pairs(senders or {}) do
  if name ~= except then send(text); n = n + 1 end
 end
 return n
end

-- Endpoint. opts: send(frame), now()->ticks, store, on_change()
-- (UI refresh), log(msg), on_pair(code,name)->bool (accept a
-- pair request), on_paired(name), on_group(text). History/meta
-- are loaded from the store at construction (file read only; no
-- BLE until the caller wires send/receive and calls
-- hello()/send_text()).
function M.new(opts)
 local ep = { send = opts.send, now = opts.now or function() return 0 end,
  store = opts.store, on_change = opts.on_change or function() end,
  log = opts.log or function() end,
  queue = {}, current = nil, assembly = nil, last_done_seq = nil,
  done_seqs = {}, done_order = {},
  peer_name = nil, paired = false,
  on_pair = opts.on_pair, on_paired = opts.on_paired,
  on_group = opts.on_group, plain = opts.plain or false,
  stats = { tx = 0, rx = 0, ack = 0, retry = 0, dup = 0, raw = 0 } }
 ep.history, ep.meta = M.store_load(opts.store)
 local function save() M.store_save(ep.store, ep.history, ep.meta) end
 local function changed()
  while #ep.history > M.HISTORY_CAP do table.remove(ep.history, 1) end
  local ok = pcall(save); if not ok then ep.log('chat save failed') end
  pcall(ep.on_change)
 end

 local function transmit(msg)
  local ok = pcall(ep.send, M.frame(msg.kind, msg.seq, msg.idx, #msg.frags, msg.frags[msg.idx + 1]))
  if not ok then ep.log('chat send failed') end
  ep.stats.tx = ep.stats.tx + 1
  msg.tries = msg.tries + 1
  msg.deadline = ep.now() + M.ACK_TIMEOUT
 end
 local function pump()
  if ep.current or #ep.queue == 0 then return end
  ep.current = table.remove(ep.queue, 1)
  transmit(ep.current)
 end
 local function enqueue(kind, text, entry, on_done)
  local frags = M.split_text(text)
  if #frags > M.MAX_FRAGS then return nil, '消息太长' end
  local seq = (kind == 3 or kind == 4 or kind == 5) and 0 or ep.meta.next_seq
  if seq ~= 0 then ep.meta.next_seq = (ep.meta.next_seq + 1) % 256 end
  while #ep.queue >= M.QUEUE_CAP do
   local dropped = table.remove(ep.queue, 1)
   if dropped.entry then dropped.entry.state = 'failed' end
   ep.log('chat queue full, dropped oldest')
  end
  ep.queue[#ep.queue + 1] = { kind = kind, seq = seq, frags = frags,
   idx = 0, tries = 0, entry = entry, on_done = on_done }
  pump()
  return seq
 end

 function ep.hello()
  enqueue(3, ep.meta.nickname or '')
 end
 -- Pair request: payload 'CODE|nickname' in one fragment
 -- (nickname clipped to fit). on_done(ok) fires when the peer
 -- acks the frame; actual acceptance arrives as type 5.
 function ep.pair_request(code, on_done)
  if not M.valid_code(code) then return nil, '配对码须为4位数字' end
  local nick = ''
  for ch in (ep.meta.nickname or ''):gmatch('[\1-\127\194-\244][\128-\191]*') do
   if #nick + #ch > 8 then break end
   nick = nick .. ch
  end
  return enqueue(4, code .. '|' .. nick, nil, on_done)
 end
 function ep.send_group(text)
  if not text or text == '' then return nil end
  local entry = { dir = 'me', state = 'sending', seq = ep.meta.next_seq, text = text }
  local seq, err = enqueue(6, text, entry)
  if not seq then return nil, err end
  entry.seq = seq
  ep.history[#ep.history + 1] = entry
  changed()
  return seq
 end
 function ep.send_text(text)
  if not text or text == '' then return nil end
  if ep.plain then
   -- beta.6 phone mode: notify carries bare UTF-8 text (<=20
   -- bytes per notify, UTF-8-safe chunks) so any BLE tool /
   -- future phone client reads it directly. No ack exists on
   -- this path, so the entry is 'sent', not 'delivered'.
   local chunks = M.split_text(text, 20)
   if #chunks > 8 then return nil, '消息太长' end
   for _, chunk in ipairs(chunks) do
    ep.send(chunk); ep.stats.tx = ep.stats.tx + 1
   end
   local entry = { dir = 'me', state = 'sent', seq = 0, text = text }
   ep.history[#ep.history + 1] = entry
   changed()
   return 0
  end
  local entry = { dir = 'me', state = 'sending', seq = ep.meta.next_seq, text = text }
  local seq, err = enqueue(1, text, entry)
  if not seq then return nil, err end
  entry.seq = seq
  ep.history[#ep.history + 1] = entry
  changed()
  return seq
 end
 -- Re-send the newest failed message (UI 重发 button).
 function ep.resend_failed()
  for i = #ep.history, 1, -1 do
   local e = ep.history[i]
   if e.dir == 'me' and e.state == 'failed' then
    e.state = 'sending'
    enqueue(1, e.text, e)
    changed()
    return true
   end
  end
  return false
 end
 -- beta.27: after a reconnect, every failed own message is
 -- re-queued once (same history entry, new seq) so an idle
 -- disconnect does not strand bubbles at 失败/… forever.
 function ep.resend_all_failed()
  local n = 0
  for _, e in ipairs(ep.history) do
   if e.dir == 'me' and e.state == 'failed' then
    e.state = 'sending'; enqueue(1, e.text, e); n = n + 1
   end
  end
  if n > 0 then changed() end
  return n
 end
 function ep.has_failed()
  for _, e in ipairs(ep.history) do
   if e.dir == 'me' and e.state == 'failed' then return true end
  end
  return false
 end
 function ep.set_nickname(name)
  ep.meta.nickname = name
  changed()
 end
 -- Delete records (beta.3 settings): drop every history entry
 -- and any queued/in-flight send, persist immediately. The
 -- caller clears friend-list previews to match. Nickname and
 -- next_seq survive (identity/sequence continuity).
 function ep.clear_history()
  local n = #ep.history
  ep.history = {}
  ep.queue = {}
  ep.current = nil
  ep.assembly = nil
  changed()
  return n
 end

 local function mark_done(typ, seq)
  local key = typ .. ':' .. seq
  if ep.done_seqs[key] then return end
  ep.done_seqs[key] = true
  ep.done_order[#ep.done_order + 1] = key
  while #ep.done_order > 16 do
   ep.done_seqs[table.remove(ep.done_order, 1)] = nil
  end
 end
 function ep.receive(data)
  if type(data) ~= 'string' or #data > 64 then return false end
  local typ, seq, frag, total, payload = M.parse(data)
  if not typ then
   -- test24: bare plain-text write -> peer bubble (state raw),
   -- never silently dropped. Binary/torn frames still rejected.
   local plain = M.plain_text(data)
   if not plain then return false end
   ep.stats.rx = ep.stats.rx + 1
   ep.stats.raw = ep.stats.raw + 1
   ep.history[#ep.history + 1] = { dir = 'peer', state = 'raw', seq = 0, text = plain }
   ep.log('chat raw peer text=' .. plain)
   changed()
   return true
  end
  ep.stats.rx = ep.stats.rx + 1
  if typ == 2 then
   local cur = ep.current
   if cur and seq == cur.seq and frag == cur.idx then
    ep.stats.ack = ep.stats.ack + 1
    cur.idx = cur.idx + 1
    cur.tries = 0
    if cur.idx >= #cur.frags then
     if cur.entry then cur.entry.state = 'delivered' end
     local done = cur.on_done
     ep.current = nil
     changed()
     if done then done(true) end
     pump()
    else
     transmit(cur)
    end
   end
   return true
  end
  -- Message/hello fragment: always ack (even duplicates, the
  -- earlier ack may be the frame that was lost).
  pcall(ep.send, M.frame(2, seq, frag, total, ''))
  -- beta.27: dedupe window, not just the last seq. With the
  -- mailbox poll + ack retries, an older fragment can be
  -- redelivered after a newer message completed; last-seq-only
  -- dedupe then showed a duplicate bubble.
  if (typ == 1 or typ == 6) and ep.done_seqs[typ .. ':' .. seq] then
   ep.stats.dup = ep.stats.dup + 1
   return true
  end
  local a = ep.assembly
  if not a or a.seq ~= seq or a.kind ~= typ or a.total ~= total then
   a = { seq = seq, kind = typ, total = total, parts = {}, got = 0 }
   ep.assembly = a
  end
  if not a.parts[frag] then
   a.parts[frag] = payload
   a.got = a.got + 1
  else
   ep.stats.dup = ep.stats.dup + 1
  end
  if a.got >= total then
   local text = table.concat(a.parts, '', 0, total - 1)
   ep.assembly = nil
   if typ == 3 then
    ep.peer_name = text ~= '' and text or ep.peer_name
    ep.log('chat hello peer=' .. text)
   elseif typ == 4 then
    local code, name = text:match('^(%d%d%d%d)|(.*)$')
    ep.log('chat pair request code=' .. tostring(code) .. ' name=' .. tostring(name))
    if code and ep.on_pair and ep.on_pair(code, name) then
     ep.peer_name = name ~= '' and name or ep.peer_name
     ep.paired = true
     enqueue(5, ep.meta.nickname or '')
    end
   elseif typ == 5 then
    ep.peer_name = text ~= '' and text or ep.peer_name
    local first = not ep.paired
    ep.paired = true
    ep.log('chat paired peer=' .. text)
    -- Accept retries (mailbox redelivery) must not re-fire the
    -- paired transition / yank the UI again.
    if first and ep.on_paired then ep.on_paired(text) end
   elseif typ == 6 then
    ep.last_done_seq = seq; mark_done(typ, seq)
    ep.history[#ep.history + 1] = { dir = 'peer', state = 'group', seq = seq, text = text }
    if ep.on_group then ep.on_group(text) end
   else
    ep.last_done_seq = seq; mark_done(typ, seq)
    ep.history[#ep.history + 1] = { dir = 'peer', state = 'recv', seq = seq, text = text }
   end
   changed()
  end
  return true
 end

 function ep.tick()
  local cur = ep.current
  if cur and ep.now() >= cur.deadline then
   -- beta.12: pair accept (kind 5) rides notify, the fragile
   -- direction on hardware (beta.11: accept never arrived,
   -- peer waited forever). Keep resending it far longer than
   -- a message fragment; a duplicate pair request also
   -- re-queues a fresh accept in receive(). Bounded still.
   local max_tries = cur.kind == 5 and 12 or M.MAX_TRIES
   if cur.tries >= max_tries then
    if cur.entry then cur.entry.state = 'failed' end
    local done = cur.on_done
    ep.log('chat give up seq=' .. cur.seq)
    ep.current = nil
    changed()
    if done then done(false) end
    pump()
   else
    ep.stats.retry = ep.stats.retry + 1
    transmit(cur)
   end
  end
 end
 return ep
end
return M
