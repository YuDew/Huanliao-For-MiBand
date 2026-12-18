-- test20 chat layer host test: real lua/chat.lua, two endpoints
-- over a fake lossy channel (drop/duplicate), fake clock/store.
-- Proves framing/ack/retry/dedupe/reassembly/history logic only;
-- BLE send/receive paths still need hardware (single-band phone
-- test + two-band test in P2B-ONBAND-BUILD20.md).
local Chat = dofile('lua/chat.lua')
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

-- Frame round-trip + rejection of non-frames.
local f = Chat.frame(1, 7, 0, 1, 'hello')
local typ, seq, frag, total, payload = Chat.parse(f)
check(typ == 1 and seq == 7 and frag == 0 and total == 1 and payload == 'hello', 'frame round-trip')
check(Chat.parse('hello') == nil, 'plain hello rejected')
check(Chat.parse('BC\1\7\0\1hello\0') == nil, 'bad xor rejected')
check(#Chat.frame(1, 1, 0, 1, string.rep('x', 13)) == 20, 'max frame 20 bytes')

-- UTF-8-safe splitting.
local parts = Chat.split_text('你好世界这是一个测试消息啊')
check(#parts == 4, 'chinese splits into 4 frags, got ' .. #parts)
check(table.concat(parts) == '你好世界这是一个测试消息啊', 'split reassembles')
for _, p in ipairs(parts) do check(#p <= 13, 'frag <= 13 bytes') end

-- Two endpoints, controllable channel.
local function pair(drop)
 local now = 0
 local chan = { drop = drop or {}, queue = {} }
 local stores = { a = { data = nil }, b = { data = nil } }
 local function mkstore(s)
  return { read = function() return s.data end,
           write = function(v) s.data = v; return true end }
 end
 local A, B
 local function sender(dst)
  return function(frame)
   chan.queue[#chan.queue + 1] = { dst = dst, frame = frame }
  end
 end
 A = Chat.new({ send = sender('b'), now = function() return now end, store = mkstore(stores.a) })
 B = Chat.new({ send = sender('a'), now = function() return now end, store = mkstore(stores.b) })
 local function step()
  now = now + 1
  local q = chan.queue; chan.queue = {}
  for _, m in ipairs(q) do
   local key = m.dst .. ':' .. m.frame:byte(3) .. ':' .. m.frame:byte(4) .. ':' .. m.frame:byte(5)
   if chan.drop[key] and chan.drop[key] > 0 then
    chan.drop[key] = chan.drop[key] - 1
   else
    (m.dst == 'a' and A or B).receive(m.frame)
    if chan.dup then (m.dst == 'a' and A or B).receive(m.frame) end
   end
  end
  A.tick(); B.tick()
 end
 local function run(n) for _ = 1, n do step() end end
 return A, B, chan, run, stores
end

-- Basic exchange both directions + hello nickname.
do
 local A, B, _, run = pair()
 A.set_nickname('蛙蛙'); B.set_nickname('小环')
 A.hello(); B.hello(); run(10)
 check(B.peer_name == '蛙蛙', 'B learned A nickname')
 check(A.peer_name == '小环', 'A learned B nickname')
 A.send_text('你好'); run(10)
 check(#B.history == 1 and B.history[1].text == '你好' and B.history[1].dir == 'peer', 'B received 你好')
 check(A.history[1].state == 'delivered', 'A marked delivered')
 B.send_text('收到，马上到'); run(10)
 check(A.history[2].text == '收到，马上到', 'A received reply')
 check(B.history[2].state == 'delivered', 'B marked delivered')
end

-- Multi-fragment message.
do
 local A, B, _, run = pair()
 A.send_text('你好世界这是一个测试消息啊'); run(30)
 check(#B.history == 1 and B.history[1].text == '你好世界这是一个测试消息啊', 'multi-frag reassembled')
 check(A.history[1].state == 'delivered', 'multi-frag delivered')
end

-- Lost fragment + lost ack recover by retry; duplicates deduped.
do
 -- Drop first transmission of frag 0 (A->B msg seq1) and first ack.
 local A, B, chan, run = pair({ ['b:1:1:0'] = 1, ['a:2:1:0'] = 1 })
 chan.dup = true
 A.send_text('在吗？'); run(80)
 check(#B.history == 1 and B.history[1].text == '在吗？', 'lossy channel still delivers once')
 check(A.history[1].state == 'delivered', 'lossy channel acked')
 check(A.stats.retry >= 1, 'retry happened')
end

-- Peer never acks: message fails, resend works when peer returns.
do
 local A, B, chan, run = pair()
 chan.drop['b:1:1:0'] = 99
 A.send_text('晚安'); run(12 * 8)
 check(A.history[1].state == 'failed', 'unacked message failed')
 check(A.has_failed(), 'has_failed true')
 chan.drop['b:1:1:0'] = 0
 check(A.resend_failed(), 'resend queued')
 run(10)
 check(A.history[1].state == 'delivered', 'resent delivered')
 check(#B.history == 1 and B.history[1].text == '晚安', 'peer got resent once')
end

-- History persistence + cap + seq continuity across reload.
do
 local A, B, _, run, stores = pair()
 for i = 1, 105 do A.send_text('msg' .. i); run(4) end
 check(#A.history == 100, 'history capped at 100, got ' .. #A.history)
 check(A.history[100].text == 'msg105', 'newest kept')
 local A2 = Chat.new({ send = function() end, now = function() return 0 end,
  store = { read = function() return stores.a.data end, write = function() return true end } })
 check(#A2.history == 100 and A2.history[100].text == 'msg105', 'history reloads from store')
 check(A2.meta.next_seq == (105 + 1) % 256, 'next_seq persists')
end

-- test24: bare plain-text write shows as peer raw message;
-- binary/torn frames still rejected.
do
 local A, B, _, run = pair()
 check(B.receive('hello') == true, 'raw hello accepted')
 check(#B.history == 1 and B.history[1].text == 'hello'
   and B.history[1].dir == 'peer' and B.history[1].state == 'raw',
   'raw hello in history as peer')
 check(B.stats.raw == 1, 'raw counted')
 check(B.receive('你好') == true and B.history[2].text == '你好', 'raw chinese accepted')
 check(B.receive('BC\1\7\0\1hello\0') == false, 'torn BC frame not shown raw')
 check(B.receive('\1\2\3') == false, 'binary rejected')
 check(B.receive('') == false, 'empty rejected')
 check(#B.history == 2, 'only plain texts recorded')
 -- Preview labels: own is 我， peer is nickname (test23 bug).
 check(Chat.preview({dir='me',text='666'},'对方') == '我：666', 'preview own labelled 我')
 check(Chat.preview({dir='peer',text='你好'},'小环') == '小环：你好', 'preview peer labelled nickname')
 check(Chat.preview(nil,'小环') == '暂无消息', 'preview empty')
end

-- test24: pairing code request/accept + friends/session stores.
do
 local now = 0
 local chan = { queue = {} }
 local stores = { a = { data = nil }, b = { data = nil } }
 local function mkstore(s)
  return { read = function() return s.data end,
           write = function(v) s.data = v; return true end }
 end
 local A, B
 local paired_a, pair_seen = nil, nil
 A = Chat.new({ send = function(f) chan.queue[#chan.queue+1] = {'b', f} end,
   now = function() return now end, store = mkstore(stores.a),
   on_paired = function(name) paired_a = name end })
 B = Chat.new({ send = function(f) chan.queue[#chan.queue+1] = {'a', f} end,
   now = function() return now end, store = mkstore(stores.b),
   on_pair = function(code, name)
     pair_seen = {code, name}
     return code == '1234'
   end })
 A.set_nickname('蛙蛙'); B.set_nickname('小环')
 local function run(n)
  for _ = 1, n do
   now = now + 1
   local q = chan.queue; chan.queue = {}
   for _, m in ipairs(q) do (m[1] == 'a' and A or B).receive(m[2]) end
   A.tick(); B.tick()
  end
 end
 A.pair_request('0000'); run(10)
 check(pair_seen and pair_seen[1] == '0000' and pair_seen[2] == '蛙蛙', 'pair request carries code+nickname')
 check(not B.paired and not A.paired, 'wrong code not paired')
 A.pair_request('1234'); run(10)
 check(B.paired and B.peer_name == '蛙蛙', 'correct code accepted on broadcast side')
 check(A.paired and paired_a == '小环', 'pair accept returns nickname')
 check(Chat.valid_code('1234') and not Chat.valid_code('123')
   and not Chat.valid_code('abcd'), 'code validation')
 check(Chat.make_code(123456) == '6456' or #Chat.make_code(1) == 4, 'make_code 4 digits')
 -- Friends store round-trip + upsert by addr then name.
 local fs = { data = nil }
 local fstore = mkstore(fs)
 local list = {}
 Chat.friend_upsert(list, {addr='AA:BB', name='小环', code='1234', last='你好'})
 Chat.friend_upsert(list, {addr='AA:BB', name='小环', last='收到'})
 check(#list == 1 and list[1].last == '收到' and list[1].code == '1234', 'friend upsert merges')
 Chat.friends_save(fstore, list)
 local loaded = Chat.friends_load(fstore)
 check(#loaded == 1 and loaded[1].addr == 'AA:BB' and loaded[1].name == '小环', 'friends persist')
 -- Session store round-trip.
 local ss = { data = nil }
 Chat.session_save(mkstore(ss), {role='server', code='1234', group='群聊'})
 local sess = Chat.session_load(mkstore(ss))
 check(sess.role == 'server' and sess.code == '1234' and sess.group == '群聊', 'session persists')
end

-- test24: group message frame + host relay logic.
do
 local A, B, _, run = pair()
 local got = nil
 B.on_group = function(text) got = text end
 A.send_group('大家好'); run(10)
 check(#B.history == 1 and B.history[1].state == 'group'
   and B.history[1].text == '大家好', 'group message received')
 check(got == '大家好', 'on_group fired for relay')
 check(A.history[1].state == 'delivered', 'group message acked')
 local sent = {}
 local n = Chat.relay_group('hi', {
   a = function(t) sent[#sent+1] = 'a'..t end,
   b = function(t) sent[#sent+1] = 'b'..t end,
   c = function(t) sent[#sent+1] = 'c'..t end }, 'a')
 check(n == 2 and #sent == 2, 'relay forwards to other members only')
end

-- beta.3 delete records: clear_history empties + persists,
-- nickname survives.
do
 local A, B, _, run = pair()
 A.send_text('你好'); run(10)
 check(#A.history == 1, 'history before clear')
 local n = A.clear_history()
 check(n == 1 and #A.history == 0, 'clear_history empties')
 local hist, meta = Chat.store_load(A.store)
 check(#hist == 0 and meta.nickname ~= '', 'clear persists, nickname kept')
end

-- beta.6 phone plain mode: bare UTF-8 notify chunks, no ack wait.
do
 local sent={}
 local ep=Chat.new({send=function(d)sent[#sent+1]=d end,plain=true})
 ep.send_text('你好手机hello')
 check(#sent>=1 and sent[1]:sub(1,2)~='BC','phone plain notify not BC frame')
 check(table.concat(sent)=='你好手机hello','phone plain chunks reassemble')
 check(ep.history[1].state=='sent','phone entry sent not delivered')
 check(ep.current==nil,'phone plain no ack wait')
 check(ep.receive('hello') and ep.history[2].text=='hello','phone raw receive')
 local frame=Chat.frame(1,7,0,1,'hi')
 check(ep.receive(frame) and ep.history[3].text=='hi','phone protocol frame receive')
end


-- beta.12: pair accept rides the fragile notify direction;
-- it must keep retrying well past a message's 6 tries, and a
-- duplicate pair request re-queues a fresh accept.
do
 local sent = {}
 local now = 0
 local ep = Chat.new({send=function(d) sent[#sent+1]=d end,
  now=function() return now end,
  on_pair=function(code) return code=='1234' end})
 ep.receive(Chat.frame(4,0,0,1,'1234|小环'))
 local accepts = 0
 for _, d in ipairs(sent) do if d:byte(3)==5 then accepts=accepts+1 end end
 check(accepts==1, 'beta.12 accept sent')
 for _=1,20 do now=now+Chat.ACK_TIMEOUT; ep.tick() end
 accepts = 0
 for _, d in ipairs(sent) do if d:byte(3)==5 then accepts=accepts+1 end end
 check(accepts>=10, 'beta.12 accept retries past message limit: '..accepts)
 check(ep.current==nil, 'beta.12 accept retry bounded')
 ep.receive(Chat.frame(4,0,0,1,'1234|小环'))
 local last = sent[#sent]
 check(last and last:byte(3)==5, 'beta.12 duplicate pair re-accepts')
end


-- beta.27: dedupe window (older seq redelivered after a newer
-- one), paired transition fires once, failed resend-all.
do
 local sent={};local now=0;local paired_calls=0
 local ep=Chat.new({send=function(d)sent[#sent+1]=d end,
  now=function()return now end,
  on_paired=function()paired_calls=paired_calls+1 end})
 ep.receive(Chat.frame(1,5,0,1,'one'))
 ep.receive(Chat.frame(1,6,0,1,'two'))
 ep.receive(Chat.frame(1,5,0,1,'one'))
 check(#ep.history==2,'beta.27 older seq redelivery deduped')
 ep.receive(Chat.frame(5,0,0,1,'小环'))
 ep.receive(Chat.frame(5,0,0,1,'小环'))
 check(ep.paired and paired_calls==1,'beta.27 on_paired fires once')
 ep.history[#ep.history+1]={dir='me',state='failed',seq=9,text='again'}
 ep.history[#ep.history+1]={dir='me',state='failed',seq=10,text='twice'}
 check(ep.resend_all_failed()==2,'beta.27 resend all failed queued')
 check(ep.history[#ep.history].state=='sending','beta.27 resent bubble sending')
end

print('chat-lua: ' .. tests .. ' checks passed')
