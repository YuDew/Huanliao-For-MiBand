-- Shared-memory client for the persistent native task. No Lua callback escapes.
local M={}
local function check(ok,msg) if not ok then error(msg,0) end end
local function signed(n) return n>=0x80000000 and n-0x100000000 or n end
function M.new(native,profile,image,io)
 -- image may be a lazy thunk (build.py): decode on first use,
 -- not at chunk load, so the first screen is not delayed.
 if type(image)=='function' then image=image() end
 local self={pending=nil,closed=false}
 local path='/tmp/o66-ble-read.txt'
 local lock='/tmp/o66-native-ble-lock'
 local function read(address,count)
  check(math.type(address)=='integer' and address%4==0 and count>=1 and count<=128,'invalid BLE memory read')
  io.remove(path)
  check(io.run(string.format('mw %08x %x > %s',address,count*4,path)),'BLE memory read failed')
  local text=io.read(path);check(type(text)=='string' and #text<=16384,'missing BLE memory response')
  local out={}
  for line in text:gmatch('[^\r\n]+') do
   local a,v=line:match('^%s*([%xxX]+)%s*=%s*0[xX](%x+)%s*$')
   check(a and tonumber(a:gsub('^0[xX]',''),16)==address+#out*4 and v and #v<=8,'invalid BLE memory response')
   out[#out+1]=tonumber(v,16)
  end
  check(#out==count,'short BLE memory response');return out
 end
 local function bytes(address,n)
  local parts={};local words=(n+3)//4
  for i=0,words-1,128 do
   local w=read(address+i*4,math.min(128,words-i))
   for _,v in ipairs(w)do parts[#parts+1]=string.pack('<I4',v)end
  end
  return table.concat(parts):sub(1,n)
 end
 local function write(offset,value)
  check(self.base and ((offset>=56 and offset<=628 and offset%4==0)or offset==648),'invalid BLE write')
  check(io.run(string.format('mw %08x=%08x',self.base+offset,value&0xffffffff)),'BLE memory write failed')
 end
 -- r2: the r1 start sequence could wedge forever, and a restart could not
 -- clear it. Two traps, both rooted in /tmp surviving a restart on this
 -- firmware (proven on-band: one restart did not clear the r1 screen):
 --   * a stale owner record from a previous install (e.g. 3.1.28 r8: 3500 B,
 --     CRC 0xc5a06657) fails the version check, and "restart and retry" can
 --     never remove it, so the version error repeats forever;
 --   * NSH `mkdir` has no -p and fails with EEXIST when the lock dir already
 --     exists, so a dir left behind by a failed native.run (no owner yet)
 --     poisons every later attempt at the mkdir check.
 -- Fix: never trust the restart to clean up. Evict a stale owner and
 -- re-install the resident payload instead of asking for a restart, and
 -- treat an existing lock dir as usable (verified with a probe file).
 local function ensure_lock_dir()
  io.run('mkdir '..lock) -- result ignored: EEXIST means the dir is there
  if io.write(lock..'/.probe','1') then io.remove(lock..'/.probe');return true end
  return false
 end
 local function fresh_install(reason)
  -- reason is the diagnostic code (NO-OWNER / OWNER-CRC / OWNER-PARSE /
  -- ATTACH-STALE) attached to a native.run failure, so the next on-band
  -- report can tell which stale state triggered the reinstall.
  io.remove(lock..'/owner')
  check(ensure_lock_dir(),'BLE 启动记录不完整，请重启手环后重试 [LOCK-MKDIR]')
  local ok,r=native.run(profile,image,#image,io,progress)
  if not ok then error(tostring(r)..' ['..reason..']',0) end
  local saved=string.format('%08x %08x %d\n',r.output,profile.image_crc,#image)
  check(io.write(lock..'/owner',saved),'BLE owner record failed; reboot required [OWNER-WRITE]')
  self.recovered_from=reason
  return saved
 end
 local function resident_state(ptr,crc,size)
  -- true = a live resident is present and intact.
  -- false,'absent' = no live resident (record is stale, e.g. the resident
  -- died with a reboot while /tmp kept the owner file): reinstall once.
  -- false,'pointer'/'code' = the header is valid but the resident copy is
  -- corrupt: REFUSE, never silently reinstall (see
  -- tests/integration-3.1.33.lua "corruption refusal").
  check(ptr%4==0 and ptr-size>profile.heap_start and ptr+18992<profile.heap_end,'BLE owner out of bounds')
  if read(profile.umem_slot,1)[1]~=profile.umem_descriptor then return false,'absent' end
  local header=read(ptr+32,4)
  if not (header[1]==0x36424c45 and header[2]==0x10004 and header[3]==size and header[4]==crc) then return false,'absent' end
  -- Sampled code check (release-2 stability): reading the whole
  -- ~9.8 KB image back through `mw` cost ~20-38 shell spawns on
  -- every app open / install and froze the UI for seconds. The
  -- header already carries magic/version/size/CRC of the image;
  -- verify it plus the state-pointer word and sampled code words
  -- (first, +8, middle, last). A corrupt resident still refuses.
  if read(ptr-size+4,1)[1]~=ptr then return false,'pointer' end
  local mid=(size//8)*4
  for _,off in ipairs({0,8,mid,size-4}) do
   if read(ptr-size+off,1)[1]~=string.unpack('<I4',image,off+1) then
    return false,'code'
   end
  end
  return true
 end
 local function parse_owner(saved)
  local ptr,crc,size=saved:match('^(%x+) (%x+) (%d+)\n$')
  if not ptr then return nil end
  return tonumber(ptr,16),tonumber(crc,16),tonumber(size)
 end
 function self.start(progress,attach_only)
  progress=progress or function()end
  self.recovered_from=nil
  local saved=io.read(lock..'/owner')
  local ptr,crc,size
  if saved then ptr,crc,size=parse_owner(saved) end
  if attach_only then
   -- beta.3 reuse: an older resident is still advertising /
   -- connected (e.g. overwrite install without reboot, or the
   -- app was reopened over a live broadcast). Reinstalling the
   -- payload would stack a duplicate GATT registration whose
   -- events land in the old State (test11), and refusing made
   -- a live session look like 操作未完成 (beta.2 photo). The op
   -- ABI and srv layout are unchanged across these builds, so
   -- attach to the live resident as-is: verify only that its
   -- header is intact and matches the owner record, never
   -- reinstall, never re-register.
   check(ptr and ptr%4==0 and ptr-size>profile.heap_start and ptr+18992<profile.heap_end,'BLE owner out of bounds [ATTACH-ONLY]')
   local header=read(ptr+32,4)
   check(header[1]==0x36424c45 and header[2]==0x10004 and header[3]==size and header[4]==crc,'BLE resident not live [ATTACH-ONLY]')
   self.recovered_from='ATTACH-ONLY'
  elseif not saved then saved=fresh_install('NO-OWNER')
  elseif not ptr or crc~=profile.image_crc or size~=#image
    or ptr%4~=0 or ptr-size<=profile.heap_start
    or ptr+18992>=profile.heap_end then
   -- beta.5 cold boot: /tmp owner record survives reboot and
   -- overwrite installs; a stale/corrupt pointer must be
   -- evicted and rebuilt, not thrown as 需要重启恢复.
   saved=fresh_install(not ptr and 'OWNER-PARSE' or 'OWNER-CRC')
  end
  ptr,crc,size=parse_owner(saved)
  local ok,why=true,nil
  if not attach_only then ok,why=resident_state(ptr,crc,size) end
  if not ok then
   if why=='absent' then
    saved=fresh_install('ATTACH-STALE')
    ptr,crc,size=parse_owner(saved)
    local ok2,why2=resident_state(ptr,crc,size)
    if not ok2 then error((why2=='pointer' and 'BLE resident pointer mismatch' or why2=='code' and 'BLE resident code mismatch' or 'BLE owner mismatch')..' [ATTACH-STALE]',0) end
   elseif why=='pointer' then error('BLE resident pointer mismatch',0)
   else error('BLE resident code mismatch',0) end
  end
  self.base=ptr;self.seq=read(ptr+56,1)[1];self.beat=read(ptr+596,1)[1]
  self.drop_base=read(ptr+620,1)[1]
  local counters=read(ptr+636,2)
  self.notify_cursor=counters[1];self.notify_drop_base=counters[2];self.notify_skipped=0
  self.closed=false
  write(600,1);write(648,0);self.heartbeat()
  return true
 end
 function self.heartbeat()
  self.beat=(self.beat+1)&0xffffffff;write(596,self.beat)
 end
 -- Read words from the shared state (base+offset). Used by the P2b server
 -- test to read the server result block at State+776 without a new op.
 function self.peek(offset,count)
  check(self.base,'BLE not started')
  check(math.type(offset)=='integer' and offset>=0 and offset%4==0 and offset+count*4<=18992,'invalid BLE peek')
  return read(self.base+offset,count)
 end
 function self.suspend()
  if self.base and not self.closed then write(648,1)end
 end
 function self.resume()
  if self.base and not self.closed then self.heartbeat();write(648,0)end
 end
 function self.send(op,a,b,data)
  check(not self.closed and not self.pending,'BLE request busy or closed')
  check(math.type(op)=='integer' and op>=1 and op<=40,'invalid BLE operation')
  a,b,data=a or 0,b or 0,data or ''
  check(a>=0 and a<=65535 and b>=0 and b<=65535 and #data<=514,'invalid BLE arguments')
  local h=read(self.base+56,2);check(h[1]==h[2],'previous BLE request still pending')
  write(64,op);write(68,a);write(72,b);write(76,#data)
  data=data..string.rep('\0',-#data%4)
  for i=1,#data,4 do
   if (i-1)%64==0 then self.heartbeat()end
   write(80+i-1,string.unpack('<I4',data,i))
  end
  self.heartbeat();self.seq=(self.seq+1)&0xffffffff
  write(56,self.seq);self.pending={seq=self.seq,op=op,a=a,b=b};return self.seq
 end
 function self.poll()
  check(self.base,'BLE not started')
  if not self.closed then self.heartbeat()end
  local h=read(self.base+48,4)
  local q=read(self.base+596,12)
  local result={status=h[1],error=signed(h[2]),request=h[3],ack=h[4],closing=q[2],connected=q[3],scanning=q[4],dropped=(q[7]-self.drop_base)&0xffffffff,generation=q[8],events={}}
  if self.pending and h[4]==self.pending.seq then
   result.completed=self.pending;result.completed.rc=signed(q[10]);self.pending=nil
  end
  local head,tail=q[5],q[6]
  check(((head-tail)&0xffffffff)<=16,string.format('BLE event queue corrupted head=%08x tail=%08x state=%08x',head,tail,self.base))
  for _=1,math.min(6,(head-tail)&0xffffffff) do
   self.heartbeat()
   local address=self.base+1024+(tail%16)*544
   local e=read(address,6);check(e[5]<=514,'BLE event length corrupted')
   result.events[#result.events+1]={kind=e[1],status=signed(e[2]),a=e[3],b=e[4],generation=e[6],data=e[5]>0 and bytes(address+24,e[5]) or ''}
   tail=(tail+1)&0xffffffff;write(616,tail)
  end
  -- Sample at most the six newest notifications. The independent control FIFO
  -- above remains lossless until an actual control overflow (still fatal).
  -- Each notification slot is read under a sequence check; never accept torn
  -- payloads or block a callback while Lua is descheduled.
  local available=(q[11]-self.notify_cursor)&0xffffffff
  if available>6 then
   self.notify_skipped=self.notify_skipped+available-6
   self.notify_cursor=(q[11]-6)&0xffffffff;available=6
  end
  for _=1,available do
   self.heartbeat()
   local index=self.notify_cursor
   local address=self.base+10104+(index%16)*548
   local expected=((index+1)*2)&0xffffffff
   local e=read(address,16) -- stamp + header + first 36 bytes, one shell read
   if e[1]~=expected then break end
   local n=e[6];local data=''
   if n<=514 then
    local parts={};for i=8,16 do parts[#parts+1]=string.pack('<I4',e[i])end
    data=table.concat(parts):sub(1,n)
    if n>36 then data=data..bytes(address+64,n-36)end
   end
   if read(address,1)[1]~=expected then break end
   check(e[2]==10 and n<=514,'BLE notification slot corrupted')
   result.events[#result.events+1]={kind=10,status=signed(e[3]),a=e[4],b=e[5],generation=e[7],data=data}
   self.notify_cursor=(index+1)&0xffffffff
  end
  result.notification_skipped=self.notify_skipped+((q[12]-self.notify_drop_base)&0xffffffff)
  return result
 end
 function self.close()
  if self.base then write(600,1);write(648,0)end
  self.closed=true
 end
 return self
end
return M
