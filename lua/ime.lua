-- ime.lua: BandChat Chinese/English input, pure Lua 5.4, no deps.
-- M.candidates(pinyin) -> up to 8 single-char candidates,
-- exact syllable first, then prefix syllables fill the rest.
-- M.new() -> state {text, composing, mode='py'|'en'|'num'} with
-- key/space/pick/backspace/toggle/clear/display/cands.
local M = {}

-- syllable=chars, most common char first, <=8 chars each.
local RAW = [[
a=啊阿 ai=爱哎矮哀 an=安按暗案岸 ang=昂 ao=奥熬傲
ba=把吧八爸拔巴 bai=百白摆败拜 ban=半办班般搬板
bang=帮棒绑榜 bao=包报保抱宝饱爆 bei=被北备背杯悲倍
ben=本笨奔 beng=蹦绷 bi=比必笔闭逼避鼻 bian=边变便遍编
biao=表标 bie=别 bin=宾 bing=并病兵冰饼 bo=波播伯博薄
bu=不部步布补 ca=擦 cai=才菜采猜材财 can=参餐残
cang=藏仓 cao=草操槽 ce=测策侧 cen=岑 ceng=层曾
cha=查茶差插察 chai=拆柴 chan=产缠馋
chang=长常场唱厂尝 chao=朝超炒潮吵 che=车彻扯
chen=晨沉陈衬 cheng=成城程承乘称诚 chi=吃迟持池尺赤
chong=冲充虫宠 chou=抽愁丑臭 chu=出初处除楚触
chuan=传船穿串 chuang=床窗创闯 chui=吹垂 chun=春纯唇
ci=次此词辞刺 cong=从聪匆 cou=凑 cu=粗促醋 cuan=窜
cui=催脆翠 cun=存村寸 cuo=错搓 da=大打达答搭
dai=带待代戴袋呆 dan=但单蛋担淡胆 dang=当党挡荡
dao=到道倒刀岛导盗 de=的得地德 deng=等灯登凳瞪
di=地第弟低底递滴敌 dian=点电店典垫 diao=掉调吊钓
die=跌叠爹 ding=定顶订钉盯 diu=丢 dong=东动懂冬洞冻
dou=都斗豆抖逗 du=都读度独毒肚渡堵 duan=段短断端
dui=对队堆兑 dun=顿蹲吨 duo=多躲朵夺 e=额鹅饿恶
ei=诶 en=恩嗯 er=二而耳儿 fa=发法罚乏
fan=反饭烦翻凡犯 fang=放房方防访芳 fei=飞非费肥废肺
fen=分份粉奋愤氛 feng=风封疯丰峰锋 fo=佛 fou=否
fu=父福服付富复副负 ga=嘎 gai=该改盖概
gan=干敢赶感甘杆 gang=刚钢港岗缸 gao=高搞告糕膏
ge=个各哥歌格隔割 gei=给 gen=跟根 geng=更耕耿
gong=工公功共供攻宫 gou=够狗购勾沟 gu=古故顾骨鼓谷姑
gua=挂瓜刮 guai=怪乖拐 guan=关管馆观官惯冠
guang=光广逛 gui=归贵鬼规柜跪 gun=滚棍 guo=过国果锅郭
ha=哈 hai=还海孩害嗨 han=汉韩喊汗寒含旱 hang=行航杭
hao=好号耗浩 he=和何河喝合盒贺 hei=黑嘿 hen=很狠恨痕
heng=横恒哼 hong=红轰宏虹烘 hou=后候厚猴吼
hu=湖互户呼胡虎护糊 hua=话花华划画滑 huai=坏怀槐
huan=欢换还环缓幻 huang=黄慌皇晃谎 hui=会回灰挥悔汇慧
hun=婚混魂昏 huo=活火或货获祸 ji=几机急记极级鸡计
jia=家加假价甲架驾 jian=见间件建简检键肩
jiang=将讲江奖降酱 jiao=叫教交角脚焦饺
jie=接结节姐解借街介 jin=今进近金紧尽斤劲
jing=经静京精景警镜睛 jiong=窘 jiu=就九久酒救旧纠
ju=句局举具距聚剧 juan=卷捐倦 jue=觉决绝掘
jun=军君均俊菌 ka=卡咖 kai=开凯慨 kan=看砍刊堪
kang=康抗扛炕 kao=考靠烤 ke=可科克刻客渴课壳
ken=肯啃恳 keng=坑 kong=空孔控恐 kou=口扣抠
ku=哭苦库裤酷枯 kua=夸跨垮 kuai=快块筷 kuan=宽款
kuang=狂框矿况筐 kun=困昆捆 kuo=扩阔廓 la=拉啦辣蜡
lai=来赖莱 lan=蓝懒烂拦篮兰 lang=浪朗郎狼廊
lao=老劳牢捞姥 le=了乐勒 lei=累类泪雷磊 leng=冷愣棱
li=里力理立李离礼利 lian=连脸练联怜帘
liang=两亮量凉粮梁 liao=了聊料疗辽 lie=列烈猎裂
lin=林临邻淋 ling=零灵领令铃龄 liu=六留流刘柳溜
long=龙隆笼聋拢 lou=楼漏露搂 lu=路陆录露鹿卢炉鲁
luan=乱卵 lun=论轮伦 luo=落罗络螺裸 lv=绿律旅虑滤吕
ma=吗妈马骂麻码 mai=买卖麦埋迈 man=慢满漫蛮馒
mang=忙盲芒茫 mao=毛猫冒帽贸茂 me=么
mei=没美每妹煤梅霉 men=们门闷 meng=梦猛蒙盟萌
mi=米迷密秘蜜谜 mian=面免棉眠缅 miao=秒苗妙庙瞄
mie=灭蔑 min=民敏闽 ming=明名命鸣铭 miu=谬
mo=摸末莫默墨磨魔 mou=某谋牟 mu=木目母亩牧墓幕慕
na=那拿哪纳呐 nai=奶耐乃奈 nan=南难男 nang=囊
nao=脑闹恼挠 ne=呢 nei=内 nen=嫩 neng=能
ni=你尼泥逆拟 nian=年念粘 niang=娘酿 niao=鸟尿 nin=您
ning=宁凝拧 niu=牛扭钮妞 nong=弄农浓脓 nu=怒努奴
nuan=暖 nv=女 o=哦噢 ou=欧偶藕呕 pa=怕爬趴啪
pai=排拍派牌 pan=盘判盼攀叛 pang=旁胖庞乓
pao=跑泡炮抛袍 pei=配陪赔培佩 pen=盆喷
peng=朋碰棚鹏捧蓬 pi=皮批披疲脾屁辟 pian=片偏篇骗
piao=票飘漂瓢 pin=品拼贫频聘 ping=平瓶评萍坪凭
po=破坡婆泼迫 pou=剖 pu=普铺扑蒲谱朴
qi=起气七期奇齐骑妻 qia=恰掐洽 qian=前千钱签浅欠牵
qiang=强墙抢枪腔 qiao=桥瞧敲巧悄 qie=切且茄怯
qin=亲琴勤寝侵 qing=请清青情晴轻庆倾 qiong=穷琼
qiu=求球秋丘邱 qu=去取区趣曲驱屈 quan=全权圈劝泉拳
que=却确缺雀瘸 qun=群裙 ran=然染燃冉 rang=让嚷壤
rao=绕扰饶 re=热惹 ren=人任认忍仁刃 reng=仍扔 ri=日
rong=容荣融绒溶 rou=肉柔揉 ru=如入乳辱儒 ruan=软阮
rui=瑞锐睿 run=润闰 ruo=若弱 sa=洒撒萨 sai=赛塞腮
san=三散伞 sang=桑嗓丧 sao=扫骚嫂梢 se=色塞瑟涩
sen=森 seng=僧 sha=杀沙傻啥纱 shai=晒筛
shan=山善闪扇衫删 shang=上伤商赏尚 shao=少绍烧稍勺
she=社设射舌蛇舍 shen=深神身审伸慎肾
sheng=生声省胜升圣盛绳 shi=是时事十实使始市
shou=手受收首守瘦售兽 shu=书数树输熟属述叔
shua=刷耍 shuai=帅甩衰摔 shuan=拴栓涮 shuang=双爽霜
shui=水睡谁税 shun=顺瞬舜 shuo=说硕朔
si=四死思司似寺丝私 song=送松宋颂耸 sou=搜嗽擞
su=苏素速宿俗诉酥 suan=算酸蒜 sui=岁随碎虽髓
sun=孙损笋 suo=所锁缩索莎 ta=他她它塔踏塌
tai=太台抬态泰胎 tan=谈探弹坦摊贪叹
tang=堂糖躺汤趟唐烫 tao=套讨逃桃淘陶掏 te=特
teng=疼腾藤 ti=提题体替梯踢啼 tian=天田甜填添舔
tiao=条跳调挑 tie=铁贴帖 ting=听停庭挺厅
tong=同通痛统铜桶童 tou=头投偷透 tu=图土吐兔途涂屠
tuan=团 tui=推退腿颓 tun=吞屯臀 tuo=拖脱托妥驼
wa=哇挖娃袜瓦 wai=外歪 wan=万晚玩完碗弯挽
wang=王网望往忘旺汪 wei=为位未喂味围伟威
wen=问文闻温稳吻纹 weng=翁嗡瓮 wo=我窝握卧沃
wu=五无午舞雾物屋误 xi=西喜习洗希系细息
xia=下夏吓虾瞎霞 xian=先线现限鲜县闲显
xiang=想向像香响乡项祥 xiao=小笑校消晓效孝
xie=谢写些鞋血协斜歇 xin=心新信辛欣薪
xing=行星兴醒姓幸形性 xiong=兄熊胸雄凶
xiu=修休秀袖羞绣 xu=需许续虚徐序绪畜
xuan=选宣悬旋玄炫 xue=学雪血靴穴 xun=寻训讯询旬巡
ya=呀牙压雅鸭哑 yan=眼言严演烟盐研延
yang=样阳羊养洋扬痒 yao=要药摇腰咬遥邀姚
ye=也夜页业爷野叶液 yi=一以已意医衣易义
yin=因音银引印隐饮阴 ying=应英影迎赢硬映鹰 yo=哟
yong=用勇永拥泳涌 you=有又右友油游优忧
yu=于语雨鱼玉育遇余 yuan=远原员园愿源圆缘
yue=月越约阅乐悦岳 yun=云运晕允孕韵 za=杂砸咋
zai=在再载灾宰栽 zan=咱赞暂攒 zang=脏藏葬赃
zao=早找造遭燥枣澡 ze=则责泽择 zei=贼 zen=怎
zeng=增赠曾憎 zha=炸扎眨渣闸 zhai=摘宅窄债斋
zhan=站占战展粘斩 zhang=张长章涨掌丈帐
zhao=找照招朝赵罩兆 zhe=这者折遮哲辙
zhen=真针镇阵震珍诊 zheng=正整证政争蒸郑挣
zhi=只知直指纸止至志 zhong=中种重终钟忠肿
zhou=周州洲粥皱宙 zhu=住主注祝猪煮柱竹 zhua=抓爪
zhuai=拽 zhuan=转专砖赚传 zhuang=装庄撞壮妆桩
zhui=追坠缀锥 zhun=准 zhuo=桌捉卓灼 zi=子字自资紫滋姿
zong=总宗综纵踪 zou=走奏揍邹 zu=组足祖租阻族
zuan=钻赚纂 zui=最嘴醉罪 zun=尊遵 zuo=做作左坐座昨
]]

-- test25 word table: syllable-split pinyin = words, most
-- common first. Hand-written chat vocabulary (no external
-- wordlist copied; see P2B-ONBAND-BUILD25.md research notes).
-- Full pinyin (nihao) and initials (nh) are both indexed.
local WORDS_RAW = [[
ni'hao=你好 ni'men=你们 wo'men=我们 ta'men=他们 da'jia=大家
zhong'wen=中文 zhong'guo=中国 han'zi=汉字 pin'yin=拼音 shu'ru=输入
xie'xie=谢谢 zai'jian=再见 zao'shang=早上 wan'shang=晚上 jin'tian=今天
ming'tian=明天 zuo'tian=昨天 xian'zai=现在 shi'jian=时间 dian'hua=电话
shou'ji=手机 shou'huan=手环 peng'you=朋友 lao'shi=老师 xue'sheng=学生
jia'ren=家人 ba'ba=爸爸 ma'ma=妈妈 ge'ge=哥哥 jie'jie=姐姐
di'di=弟弟 mei'mei=妹妹 hai'zi=孩子 nan'ren=男人 nv'ren=女人
hao'de=好的 hao'ba=好吧 ke'yi=可以 mei'you=没有 bu'shi=不是
shi'de=是的 zhi'dao=知道 bu'zhi'dao=不知道 xi'huan=喜欢 xiang'yao=想要
xu'yao=需要 ying'gai=应该 ke'neng=可能 zhen'de=真的 jia'de=假的
hen'hao=很好 bu'hao=不好 tai'hao=太好 bu'cuo=不错 hai'hao=还好
zen'me=怎么 wei'shen'me=为什么 shen'me=什么 na'li=哪里 zhe'li=这里
na'er=那儿 zhe'er=这儿 shui'jiao=睡觉 chi'fan=吃饭 he'shui=喝水
shang'ban=上班 xia'ban=下班 shang'xue=上学 fang'xue=放学 hui'jia=回家
chu'qu=出去 jin'lai=进来 guo'lai=过来 deng'deng=等等 ma'shang=马上
yi'hui=一会 yi'xia=一下 yi'qi=一起 yi'ge=一个 liang'ge=两个
san'ge=三个 duo'shao=多少 ji'ge=几个 di'yi=第一 zui'hou=最后
kai'shi=开始 jie'shu=结束 wen'ti=问题 hui'da=回答 shuo'hua=说话
ting'shuo=听说 kan'dao=看到 ting'dao=听到 xiang'dao=想到 zuo'dao=做到
mei'shi=没事 you'shi=有事 mang'ma=忙吗 lei'le=累了 e'le=饿了
leng'ma=冷吗 re'ma=热吗 gao'xing=高兴 kuai'le=快乐 nan'guo=难过
sheng'qi=生气 dan'xin=担心 fang'xin=放心 xiao'xin=小心 zhu'yi=注意
an'quan=安全 jian'kang=健康 yun'dong=运动 pao'bu=跑步 san'bu=散步
you'yong=游泳 da'qiu=打球 kan'shu=看书 xie'zi=写字 hua'hua=画画
chang'ge=唱歌 tiao'wu=跳舞 kan'dian'ying=看电影 ting'yin'yue=听音乐
wan'you'xi=玩游戏 mai'dong'xi=买东西 chi'dong'xi=吃东西 he'ka'fei=喝咖啡
he'cha=喝茶 chi'mian=吃面 chi'rou=吃肉 chi'cai=吃菜 mai'piao=买票
zuo'che=坐车 kai'che=开车 qi'che=汽车 huo'che=火车 fei'ji=飞机
di'tie=地铁 gong'jiao=公交 lu'shang=路上 dao'le=到了 chu'fa=出发
hui'lai=回来 zou'ba=走吧 lai'ba=来吧 qu'ba=去吧 kan'ba=看吧
hao'kan=好看 hao'ting=好听 hao'chi=好吃 hao'wan=好玩 piao'liang=漂亮
cong'ming=聪明 nu'li=努力 ren'zhen=认真 xi'xin=细心 cu'xin=粗心
jian'dan=简单 fu'za=复杂 rong'yi=容易 kun'nan=困难 zhong'yao=重要
te'bie=特别 fei'chang=非常 shi'fen=十分 xiang'dang=相当 bi'jiao=比较
yue'lai'yue=越来越 cha'bu'duo=差不多 mei'guan'xi=没关系 bu'ke'qi=不客气
dui'bu'qi=对不起 mei'wen'ti=没问题 dang'ran=当然 ken'ding=肯定
yi'ding=一定 bu'yi'ding=不一定 shuo'bu'ding=说不定 gan'kuai=赶快
man'man=慢慢 kuai'dian=快点 man'dian=慢点 zao'dian=早点 wan'dian=晚点
jin'wan=今晚 ming'zao=明早 zhou'mo=周末 zhou'yi=周一 zhou'er=周二
zhou'san=周三 zhou'si=周四 zhou'wu=周五 zhou'liu=周六 zhou'ri=周日
xing'qi=星期 yue'fen=月份 sheng'ri=生日 jie'ri=节日 xin'nian=新年
chun'jie=春节 guo'qing=国庆 zhong'qiu=中秋
]]

-- Dictionaries are parsed lazily on first use (ensure_dict):
-- the app shell loads this module at open, and parsing ~390
-- syllables + the word list there delayed the first screen.
local WORDS, WORD_FULL, WORD_INIT = {}, {}, {}
local DICT, ORDER, SYL_T9 = {}, {}, {}
local dict_ready = false
local t9_encode -- defined with the T9 tables below
local function ensure_dict()
  if dict_ready then return end
  dict_ready = true
for key, word in WORDS_RAW:gmatch("([a-z']+)=([^%s]+)") do
  local full = key:gsub("'", '')
  local init = key:gsub("([a-z])[a-z]*", '%1'):gsub("'", '')
  local w = {full = full, init = init, text = word, rank = #WORDS + 1}
  WORDS[#WORDS + 1] = w
  WORD_FULL[full] = WORD_FULL[full] or {}
  WORD_FULL[full][#WORD_FULL[full] + 1] = w
  WORD_INIT[init] = WORD_INIT[init] or {}
  WORD_INIT[init][#WORD_INIT[init] + 1] = w
end
for py, chars in RAW:gmatch('([a-z]+)=([^%s]+)') do
  if not DICT[py] then ORDER[#ORDER + 1] = py end
  DICT[py] = chars
end
for _, w in ipairs(WORDS) do
  w.t9full = t9_encode(w.full); w.t9init = t9_encode(w.init)
end
for _, py in ipairs(ORDER) do SYL_T9[py] = t9_encode(py) end
end

-- Association: after picking a char/word, likely next chars.
local ASSOC = {
  ['你'] = '好们在是的吗', ['我'] = '们是的想在', ['他'] = '们是的',
  ['她'] = '们是的', ['好'] = '的吗了吃看', ['中'] = '文国午间',
  ['谢'] = '谢', ['早'] = '上好安', ['晚'] = '上安饭', ['今'] = '天晚年',
  ['明'] = '天早年白', ['昨'] = '天晚', ['现'] = '在', ['时'] = '间候',
  ['电'] = '话脑视', ['手'] = '机环表', ['朋'] = '友', ['老'] = '师婆公',
  ['学'] = '生校习', ['家'] = '人里庭', ['孩'] = '子', ['知'] = '道',
  ['喜'] = '欢', ['想'] = '要你', ['需'] = '要', ['可'] = '以能是',
  ['没'] = '有事关系', ['不'] = '是好错客气', ['真'] = '的', ['怎'] = '么样',
  ['什'] = '么', ['哪'] = '里儿', ['这'] = '里个儿', ['睡'] = '觉',
  ['吃'] = '饭了东西', ['喝'] = '水茶咖啡', ['上'] = '班学午', ['下'] = '班午雨',
  ['回'] = '家来去', ['出'] = '去来发', ['进'] = '来去', ['过'] = '来去年',
  ['等'] = '等一下', ['马'] = '上', ['一'] = '个起下会', ['两'] = '个',
  ['多'] = '少', ['开'] = '始车心', ['结'] = '束', ['问'] = '题',
  ['说'] = '话明', ['看'] = '到书电影', ['听'] = '到说音乐', ['累'] = '了',
  ['饿'] = '了', ['高'] = '兴', ['快'] = '乐点', ['难'] = '过受',
  ['生'] = '气日活', ['担'] = '心', ['放'] = '心假', ['小'] = '心时',
  ['注'] = '意', ['安'] = '全静', ['健'] = '康', ['运'] = '动气',
  ['跑'] = '步', ['散'] = '步', ['游'] = '泳', ['写'] = '字',
  ['唱'] = '歌', ['跳'] = '舞', ['玩'] = '游戏', ['买'] = '东西票',
  ['坐'] = '车下', ['汽'] = '车', ['火'] = '车锅', ['飞'] = '机',
  ['地'] = '铁方', ['公'] = '交司', ['路'] = '上', ['到'] = '了家',
  ['走'] = '吧路', ['来'] = '吧了', ['去'] = '吧了', ['漂'] = '亮',
  ['聪'] = '明', ['努'] = '力', ['认'] = '真为', ['简'] = '单',
  ['容'] = '易', ['困'] = '难', ['重'] = '要', ['特'] = '别',
  ['非'] = '常', ['比'] = '较', ['差'] = '不多', ['关'] = '系心',
  ['客'] = '气', ['当'] = '然', ['肯'] = '定', ['赶'] = '快',
  ['慢'] = '慢点', ['周'] = '末一二三四五六日', ['星'] = '期',
  ['生'] = '气日活', ['节'] = '日', ['新'] = '年', ['春'] = '节天',
}

-- Append UTF-8 chars of s to out (deduped via seen), cap n.
local function add_chars(s, out, seen, cap)
  local i = 1
  while i <= #s and #out < cap do
    local b = s:byte(i)
    local n = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    local ch = s:sub(i, i + n - 1)
    if not seen[ch] then seen[ch] = true; out[#out + 1] = ch end
    i = i + n
  end
end

local function add_word(w, out, seen, cap)
  if #out < cap and not seen[w.text] then
    seen[w.text] = true; out[#out + 1] = w.text
  end
end

-- Fuzzy-sound variants of a pinyin string (one swap each):
-- zh/z, ch/c, sh/s, initial n/l, final in/ing, en/eng, an/ang.
local function fuzzy_variants(p)
  local out, seen = {}, {[p] = true}
  local function push(v)
    if v ~= p and not seen[v] then seen[v] = true; out[#out + 1] = v end
  end
  for _, pair in ipairs({{'zh', 'z'}, {'ch', 'c'}, {'sh', 's'}}) do
    local a, b = pair[1], pair[2]
    local i = p:find(a, 1, true)
    if i then push(p:sub(1, i - 1) .. b .. p:sub(i + #a)) end
    -- bare z/c/s not already zh/ch/sh
    for j = 1, #p do
      if p:sub(j, j) == b and p:sub(j + 1, j + 1) ~= 'h' then
        push(p:sub(1, j - 1) .. a .. p:sub(j + 1)); break
      end
    end
  end
  if p:sub(1, 1) == 'n' then push('l' .. p:sub(2))
  elseif p:sub(1, 1) == 'l' then push('n' .. p:sub(2)) end
  for _, pair in ipairs({{'ing', 'in'}, {'eng', 'en'}, {'ang', 'an'}}) do
    if p:sub(-#pair[1]) == pair[1] then push(p:sub(1, -#pair[1] - 1) .. pair[2]) end
    if p:sub(-#pair[2]) == pair[2] and p:sub(-#pair[1]) ~= pair[1] then
      push(p .. 'g')
    end
  end
  return out
end

-- Segment p into syllables (longest-match DP); returns list
-- of syllables or nil. nihao -> {ni, hao}.
local function segment(p)
  local n = #p
  local dp = {[0] = {}}
  for i = 1, n do
    for j = math.max(0, i - 6), i - 1 do
      local syl = p:sub(j + 1, i)
      if dp[j] and DICT[syl] then
        local t = {}
        for _, s in ipairs(dp[j]) do t[#t + 1] = s end
        t[#t + 1] = syl
        dp[i] = t
        break
      end
    end
  end
  if dp[n] and #dp[n] >= 2 then return dp[n] end
  return nil
end

local function first_char(s)
  local b = s:byte(1)
  local n = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
  return s:sub(1, n)
end

-- Full candidate list for a letter pinyin string, cap entries.
-- Order: exact word, exact syllable chars, segmented combos,
-- initials words (jianpin), fuzzy variants, prefix fill.
local function candidates_all(p, cap)
  local out, seen = {}, {}
  if WORD_FULL[p] then
    for _, w in ipairs(WORD_FULL[p]) do add_word(w, out, seen, cap) end
  end
  if DICT[p] then add_chars(DICT[p], out, seen, cap) end
  if #p >= 2 and WORD_INIT[p] then
    for _, w in ipairs(WORD_INIT[p]) do add_word(w, out, seen, cap) end
  end
  if #out < cap then
    for _, w in ipairs(WORDS) do
      if w.full:sub(1, #p) == p and w.full ~= p then
        add_word(w, out, seen, cap)
        if #out >= cap then break end
      end
    end
  end
  if #out < cap then
    for _, py in ipairs(ORDER) do
      if py ~= p and py:sub(1, #p) == p then
        add_chars(DICT[py], out, seen, cap)
        if #out >= cap then break end
      end
    end
  end
  local variants = fuzzy_variants(p)
  if #out < cap then
    for _, v in ipairs(variants) do
      if WORD_FULL[v] then
        for _, w in ipairs(WORD_FULL[v]) do add_word(w, out, seen, cap) end
      end
      if #out >= cap then break end
    end
  end
  local seg = segment(p)
  if seg and #out < cap then
    local head = {}
    add_chars(DICT[seg[1]], head, {}, 4)
    local tail = ''
    for i = 2, #seg do tail = tail .. first_char(DICT[seg[i]]) end
    for _, h in ipairs(head) do
      local combo = h .. tail
      if #out < cap and not seen[combo] then
        seen[combo] = true; out[#out + 1] = combo
      end
    end
  end
  if #out < cap then
    for _, v in ipairs(variants) do
      if DICT[v] then add_chars(DICT[v], out, seen, cap) end
      if #out >= cap then break end
    end
  end
  return out
end

function M.candidates(pinyin)
  ensure_dict()
  if type(pinyin) ~= 'string' then return {} end
  local p = pinyin:lower()
  if p == '' or p:find('[^a-z]') then return {} end
  return candidates_all(p, 8)
end

-- T9: digit sequence -> candidates. Words whose full pinyin
-- or initials encode to the digits come first, then exact
-- syllables, then prefix matches. nihao = 64426, nh = 64.
local T9 = {}
for d, letters in pairs({['2'] = 'abc', ['3'] = 'def', ['4'] = 'ghi',
    ['5'] = 'jkl', ['6'] = 'mno', ['7'] = 'pqrs', ['8'] = 'tuv',
    ['9'] = 'wxyz'}) do
  for c in letters:gmatch('.') do T9[c] = d end
end
t9_encode = function(s)
  return (s:gsub('.', function(c) return T9[c] or c end))
end

function M.t9_candidates(digits, cap)
  ensure_dict()
  cap = cap or 24
  local out, seen = {}, {}
  if type(digits) ~= 'string' or digits == ''
     or digits:find('[^2-9]') then return out end
  for _, w in ipairs(WORDS) do
    if w.t9full == digits then add_word(w, out, seen, cap) end
  end
  if #digits >= 2 then
    for _, w in ipairs(WORDS) do
      if w.t9init == digits then add_word(w, out, seen, cap) end
      if #out >= cap then return out end
    end
  end
  for _, py in ipairs(ORDER) do
    if SYL_T9[py] == digits then add_chars(DICT[py], out, seen, cap) end
    if #out >= cap then return out end
  end
  for _, w in ipairs(WORDS) do
    if w.t9full:sub(1, #digits) == digits and w.t9full ~= digits then
      add_word(w, out, seen, cap)
      if #out >= cap then return out end
    end
  end
  for _, py in ipairs(ORDER) do
    if SYL_T9[py]:sub(1, #digits) == digits and SYL_T9[py] ~= digits then
      add_chars(DICT[py], out, seen, cap)
      if #out >= cap then return out end
    end
  end
  return out
end

-- Association candidates after committing `last` (char/word).
function M.assoc(last)
  local out = {}
  if type(last) ~= 'string' or last == '' then return out end
  -- last UTF-8 char of the committed text
  local i = #last
  while i > 1 do
    local b = last:byte(i)
    if b >= 128 and b < 192 then i = i - 1 else break end
  end
  local s = ASSOC[last:sub(i)]
  if s then add_chars(s, out, {}, 8) end
  return out
end

-- Drop last UTF-8 char (whole hanzi / ascii) from s.
local function drop_last(s)
  local i = #s
  while i > 1 do
    local b = s:byte(i)
    if b >= 128 and b < 192 then i = i - 1 else break end
  end
  return s:sub(1, i - 1)
end

local State = {}
State.__index = State

-- py mode composing may be letters (full pinyin / jianpin)
-- or T9 digits (nine-grid keys); cands() dispatches on that.
function State:key(ch)
  if type(ch) ~= 'string' or ch == '' then return false end
  if self.mode == 'num' then
    -- beta.19: 123 number mode commits digits literally
    -- (nine-grid py/en keys could never enter a digit).
    if ch:find('^[0-9]$') then
      self.text = self.text .. ch
      self.last = ch
      self.en_key = nil
    end
  elseif self.mode == 'py' then
    if #self.composing < 16 then
      self.composing = self.composing .. ch:sub(1, 1):lower()
      self.page = 0
    end
  else
    -- beta.18 nine-grid English: digit keys multi-tap their
    -- letters (2=abc...), same key cycles, a different key
    -- or space commits. Plain letters still append (tests /
    -- hardware keyboards).
    local letters = ({['2']='abc',['3']='def',['4']='ghi',
      ['5']='jkl',['6']='mno',['7']='pqrs',['8']='tuv',
      ['9']='wxyz',['0']=' ',['1']='.,?!'})[ch]
    if letters then
      if self.en_key == ch and self.text ~= '' then
        local cur = self.text:sub(-1)
        local idx = letters:find(cur, 1, true)
        if idx then
          local nxt = letters:sub(idx % #letters + 1, idx % #letters + 1)
          self.text = self.text:sub(1, -2) .. nxt
          self.last = nxt
          return true
        end
      end
      self.en_key = ch
      self.text = self.text .. letters:sub(1, 1)
      self.last = letters:sub(1, 1)
    else
      self.en_key = nil
      self.text = self.text .. ch
      self.last = ch
    end
  end
  return true
end

function State:cands()
  -- beta.18: opening chat/IME must not wait on the
  -- dictionary parse; only a real composing lookup loads it.
  if self.composing == '' then
    if self.mode == 'py' and self.last then return M.assoc(self.last) end
    return {}
  end
  ensure_dict()
  if self.composing:find('^[2-9]+$') then
    return M.t9_candidates(self.composing, 32)
  end
  return candidates_all(self.composing, 32)
end

-- One candidate-bar page (per entries) + paging for the UI.
function State:page_cands(per)
  local all = self:cands()
  local pages = math.max(1, math.ceil(#all / per))
  if self.page >= pages then self.page = pages - 1 end
  local out = {}
  for i = 1, per do
    local c = all[self.page * per + i]
    if c then out[#out + 1] = c end
  end
  return out, self.page, pages
end

function State:next_page(per)
  local pages = math.max(1, math.ceil(#self:cands() / per))
  self.page = (self.page + 1) % pages
  return self.page
end

function State:commit(s)
  self.text = self.text .. s
  self.last = s
  self.composing = ''
  self.page = 0
end

function State:space()
  self.en_key = nil
  if self.mode == 'py' and self.composing ~= '' then
    local c = self:cands()
    self:commit(c[1] or self.composing)
  else
    self.text = self.text .. ' '
    self.last = nil
  end
  return true
end

function State:pick(i)
  local c = self:cands()[i]
  if not c then return false end
  self:commit(c)
  return true
end

function State:backspace()
  if self.composing ~= '' then
    self.composing = self.composing:sub(1, -2)
    self.page = 0
    return true
  elseif self.text ~= '' then
    self.text = drop_last(self.text)
    self.last = self.text ~= '' and self.text or nil
    return true
  end
  return false
end

function State:toggle()
  self.en_key = nil
  if self.composing ~= '' then
    self.text = self.text .. self.composing
    self.composing = ''
  end
  self.page = 0
  self.mode = (self.mode == 'py') and 'en' or 'py'
  return self.mode
end

-- beta.19: 123 key toggles the literal-digit mode, remembering
-- py/en so tapping it again returns where the user was.
function State:toggle_num()
  self.en_key = nil
  if self.composing ~= '' then
    self.text = self.text .. self.composing
    self.composing = ''
  end
  self.page = 0
  if self.mode == 'num' then
    self.mode = self.prev_mode or 'py'
  else
    self.prev_mode = self.mode
    self.mode = 'num'
  end
  return self.mode
end

function State:clear()
  self.text, self.composing, self.last, self.page = '', '', nil, 0
  return true
end

function State:display()
  if self.composing ~= '' then
    return self.text .. '[' .. self.composing .. ']'
  end
  return self.text
end

function M.new()
  return setmetatable(
    { text = '', composing = '', mode = 'py', page = 0, last = nil },
    State)
end

return M
