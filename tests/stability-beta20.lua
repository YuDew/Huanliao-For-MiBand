-- beta.20 stability stress: corrupt stores, caps, queue bound,
-- burst send/receive, repeated clear/reload. Simulator only.
local Chat = dofile('lua/chat.lua')
local tests = 0
local function check(v, m) assert(v, m); tests = tests + 1 end
local function store(data)
 local s = { data = data }
 return s, { read = function() return s.data end,
  write = function(v) s.data = v; return true end }
end

-- Corrupt / hostile store contents never throw.
for _, raw in ipairs({ '', '\0\1\2', 'meta\t999\t', 'meta\tx\ty',
  string.rep('me\tsending\t1\tx\n', 500),
  string.rep('a', 100000), 'peer\trecv\t3\t%zz%1\n' }) do
 local _, st = store(raw)
 local ok, hist, meta = pcall(Chat.store_load, st)
 check(ok and type(hist) == 'table' and #hist <= Chat.HISTORY_CAP, 'corrupt history capped')
 check(meta.next_seq >= 0 and meta.next_seq < 256, 'seq bounded')
end
local _, bad = store(nil)
bad.read = function() error('io') end
check(#Chat.store_load(bad) == 0, 'read error -> empty history')
check(#Chat.friends_load(bad) == 0, 'read error -> empty friends')
check(next(Chat.session_load(bad)) == nil, 'read error -> empty session')

-- Friends: dedupe + cap + nil fields.
local lines = {}
for i = 1, 100 do lines[#lines + 1] = 'addr' .. i .. '\tname' .. i .. '\t1234\tlast' end
lines[#lines + 1] = lines[1]
local _, fs = store(table.concat(lines, '\n'))
check(#Chat.friends_load(fs) == Chat.FRIENDS_CAP, 'friends capped')
local _, fs2 = store(nil)
check(Chat.friends_save(fs2, { { addr = nil, name = nil } }), 'nil friend fields save')
check(Chat.store_save(fs2, nil, nil), 'nil history save')

-- Burst: 200 sends into a dead channel stay queue/history bounded.
local now = 0
local _, hs = store(nil)
local ep = Chat.new({ send = function() end, now = function() return now end,
 store = hs })
for i = 1, 200 do ep.send_text('msg' .. i) end
check(#ep.queue <= Chat.QUEUE_CAP, 'queue bounded: ' .. #ep.queue)
check(#ep.history <= Chat.HISTORY_CAP, 'history bounded')
for _ = 1, 200 do now = now + 20; ep.tick() end
check(ep.current == nil and #ep.queue == 0, 'queue drains by bounded retry')

-- Burst receive: duplicates + garbage + plain text.
local _, hs2 = store(nil)
local ep2 = Chat.new({ send = function() end, now = function() return now end,
 store = hs2 })
for i = 1, 150 do
 ep2.receive('hello' .. i)
 ep2.receive(nil); ep2.receive(string.rep('x', 500)); ep2.receive(42)
end
check(#ep2.history <= Chat.HISTORY_CAP, 'rx history bounded')

-- Repeated clear/reload cycles.
for _ = 1, 50 do
 ep2.send_text('x'); ep2.clear_history()
 local hist = Chat.store_load(hs2)
 check(#hist == 0, 'clear persists')
end

-- Send channel throwing must not throw out of the endpoint.
local _, hs3 = store(nil)
local ep3 = Chat.new({ send = function() error('ble') end,
 now = function() return now end, store = hs3 })
check(pcall(function() ep3.send_text('hi'); ep3.hello() end), 'throwing send contained')
check(pcall(function() return ep3.receive(Chat.frame(1, 9, 0, 1, 'yo')) end),
 'throwing ack contained')

print('stability-beta20: ' .. tests .. ' checks passed')
