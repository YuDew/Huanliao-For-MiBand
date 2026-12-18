-- ime.lua host test: candidates + input state machine.
-- Run from repo root: lua5.4 tests/ime-lua.lua
local Ime = dofile('lua/ime.lua')
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end
local function has(list, ch)
  for _, c in ipairs(list) do if c == ch then return true end end
  return false
end
local function type_py(st, s) for c in s:gmatch('.') do st:key(c) end end

-- First candidates are the most common char.
check(Ime.candidates('ni')[1] == '你', 'ni -> 你 first')
check(Ime.candidates('hao')[1] == '好', 'hao -> 好 first')
check(Ime.candidates('wo')[1] == '我', 'wo -> 我 first')
check(Ime.candidates('ta')[1] == '他', 'ta -> 他 first')
check(has(Ime.candidates('ta'), '她'), 'ta has 她')
check(Ime.candidates('men')[1] == '们', 'men -> 们 first')
check(Ime.candidates('zai')[1] == '在', 'zai -> 在 first')
check(Ime.candidates('ma')[1] == '吗', 'ma -> 吗 first')
check(has(Ime.candidates('wan'), '晚'), 'wan has 晚 (晚安)')
check(Ime.candidates('xie')[1] == '谢', 'xie -> 谢 first')
check(Ime.candidates('shi')[1] == '是', 'shi -> 是 first')

-- Candidate cap and single-char entries.
check(#Ime.candidates('shi') <= 8, 'shi candidates <= 8')
check(#Ime.candidates('y') == 8, 'prefix y fills to cap 8')
for _, c in ipairs(Ime.candidates('yi')) do
  check(#c == 3, 'candidate is one hanzi (3 bytes): ' .. c)
end

-- Prefix matching (no exact syllable, or exact then prefix fill).
check(Ime.candidates('nia')[1] == '年', 'prefix nia -> 年 (nian)')
check(Ime.candidates('zhon')[1] == '中文', 'prefix zhon -> 中文 word first')
check(has(Ime.candidates('zhon'), '中'), 'prefix zhon has 中')
check(has(Ime.candidates('ni'), '年'), 'ni exact then prefix fill has 年')

-- Unknown / empty pinyin.
check(#Ime.candidates('zzz') == 0, 'unknown zzz -> empty')
check(#Ime.candidates('xyz') == 0, 'unknown xyz -> empty')
check(#Ime.candidates('') == 0, 'empty -> empty')

-- py typing + pick commits and clears composing.
do
  local st = Ime.new()
  check(st.mode == 'py' and st.text == '' and st.composing == '', 'new defaults')
  type_py(st, 'ni')
  check(st.composing == 'ni' and st.text == '', 'py composing ni')
  check(st:cands()[1] == '你', 'cands ni first 你')
  check(st:pick(1) == true, 'pick(1) ok')
  check(st.text == '你' and st.composing == '', 'pick commits 你')
  check(st:cands()[1] == '好', 'assoc after 你 -> 好 first')
  type_py(st, 'hao')
  check(st:pick(2) == true and st.text == '你号', 'pick(2) commits 号')
  check(#st:cands() == 0, 'no assoc after 号')
  type_py(st, 'ni')
  check(st:pick(99) == false and st.composing == 'ni', 'pick(99) false, composing kept')
end

-- Space commits first candidate / raw composing / plain space.
do
  local st = Ime.new()
  type_py(st, 'hao')
  check(st:space() == true, 'space ok')
  check(st.text == '好' and st.composing == '', 'space commits 好')
  st:space()
  check(st.text == '好 ', 'space with no composing appends space')
  type_py(st, 'zzz')
  st:space()
  check(st.text == '好 zzz' and st.composing == '', 'space commits raw unknown composing')
end

-- en mode direct input.
do
  local st = Ime.new()
  check(st:toggle() == 'en', 'toggle to en')
  type_py(st, 'hi')
  check(st.text == 'hi' and st.composing == '', 'en direct input')
  st:space()
  st:key('A')
  check(st.text == 'hi A', 'en space + case kept')
  check(st:toggle() == 'py', 'toggle back to py')
end

-- Toggle commits composing as-is.
do
  local st = Ime.new()
  type_py(st, 'ma')
  check(st:toggle() == 'en', 'toggle with composing -> en')
  check(st.text == 'ma' and st.composing == '', 'toggle commits composing raw')
end

-- Backspace: composing letter first, then whole hanzi, then empty.
do
  local st = Ime.new()
  type_py(st, 'nihao')
  check(st:backspace() == true and st.composing == 'niha', 'backspace drops composing letter')
  st:clear()
  type_py(st, 'ni'); st:pick(1)
  type_py(st, 'hao'); st:pick(1)
  check(st.text == '你好', 'setup 你好')
  check(st:backspace() == true and st.text == '你', 'backspace drops whole hanzi 好')
  check(st:backspace() == true and st.text == '', 'backspace drops whole hanzi 你')
  check(st:backspace() == false, 'backspace on empty -> false')
  st:toggle(); type_py(st, 'ab')
  check(st:backspace() == true and st.text == 'a', 'backspace drops ascii in en')
end

-- Display format.
do
  local st = Ime.new()
  check(st:display() == '', 'display empty')
  type_py(st, 'ni'); st:pick(1)
  type_py(st, 'hao'); st:pick(1)
  check(st:display() == '你好', 'display committed only')
  type_py(st, 'ma')
  check(st:display() == '你好[ma]', 'display 你好[ma]')
end

-- Clear, and composing length cap 12.
do
  local st = Ime.new()
  type_py(st, 'ni'); st:pick(1); type_py(st, 'ma')
  st:clear()
  check(st.text == '' and st.composing == '' and st:display() == '', 'clear empties both')
  type_py(st, 'abcdefghijklmnopqrst')
  check(#st.composing == 16, 'composing capped at 16, got ' .. #st.composing)
  check(st:key('x') == true and #st.composing == 16, 'key past cap still true, no growth')
end

-- test25: whole-word candidates, jianpin, fuzzy, T9, paging.
check(Ime.candidates('nihao')[1] == '你好', 'nihao -> 你好 first')
check(Ime.candidates('zhongwen')[1] == '中文', 'zhongwen -> 中文 first')
check(Ime.candidates('nh')[1] == '你好', 'jianpin nh -> 你好 first')
check(Ime.candidates('zw')[1] == '中文', 'jianpin zw -> 中文 first')
check(Ime.candidates('zongwen')[1] == '中文', 'fuzzy zh/z zongwen -> 中文')
check(has(Ime.candidates('xin'), '星期'), 'xin prefix word 星期')
do
  local st = Ime.new()
  type_py(st, 'xin')
  check(has(st:cands(), '行'), 'fuzzy in/ing xin -> 行 in full list')
end
check(Ime.t9_candidates('64426')[1] == '你好', 'T9 64426 -> 你好 first')
check(Ime.t9_candidates('94664936')[1] == '中文', 'T9 zhongwen -> 中文 first')
check(Ime.t9_candidates('64')[1] == '你好', 'T9 jianpin 64 -> 你好 first')
check(#Ime.t9_candidates('') == 0, 'T9 empty -> empty')
check(#Ime.t9_candidates('10') == 0, 'T9 non 2-9 -> empty')
do
  local st = Ime.new()
  type_py(st, '64426')
  check(st:cands()[1] == '你好', 'state T9 composing cands')
  check(st:space() == true and st.text == '你好', 'T9 space commits 你好')
  check(st:cands()[1] == '的', 'assoc after 你好 -> 的')
  check(st:pick(2) == true and st.text == '你好吗', 'assoc pick 吗')
end
do
  local st = Ime.new()
  type_py(st, 'shi')
  local page1, p, pages = st:page_cands(4)
  check(#page1 == 4 and p == 0 and pages > 1, 'candidate paging page 1')
  st:next_page(4)
  local page2 = st:page_cands(4)
  check(page2[1] ~= page1[1], 'candidate paging page 2 differs')
  check(st:pick(5) == true, 'pick from page 2 by global index')
end
check(Ime.assoc('你')[1] == '好', 'assoc 你 -> 好')
check(#Ime.assoc('') == 0, 'assoc empty -> empty')

-- beta.19: 123 number mode commits literal digits.
do
  local st = Ime.new()
  check(st:toggle_num() == 'num', 'toggle_num to num')
  type_py(st, '1209')
  check(st.text == '1209' and st.composing == '', 'num digits literal')
  check(st:backspace() == true and st.text == '120', 'num backspace')
  check(st:toggle_num() == 'py', 'toggle_num back to py')
  st:toggle()
  check(st:toggle_num() == 'num', 'en -> num')
  st:key('7')
  check(st.text == '1207', 'num digit after en')
  check(st:toggle_num() == 'en', 'num returns to en')
  check(st:toggle() == 'py', 'en -> py')
  st:toggle_num(); st:key('x')
  check(st.text == '1207', 'num ignores letters')
end

print('ime-lua: ' .. tests .. ' checks passed')
