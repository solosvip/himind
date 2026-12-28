// 假后台里存着的文字提示词（提示词第 04 张）：题目、那句说明、字全是编的。网址带 ?texts=几条 才有，比这里多的照着一轮轮往下排。
// 各种都来一条：带几处要填的、JSON 的、英文的、带加粗星号和列表的、过一万字的、没有那句说明的、写明了模型的、题目长得要折行的。
import { categoryOf, slotsIn, theirs, type WirePrompt } from './promptSamples';

interface Sample {
  title: string;
  category: string;
  /** 它做什么；空着的是没写 */
  line?: string;
  text: string;
  model?: string;
  seen: number;
}

const PACKING = `{
  "task": "pack for a trip",
  "city": "[CITY]",
  "days": "[DAYS]",
  "rules": {
    "weather_first": true,
    "one_bag_only": true,
    "max_items": 28
  },
  "groups": ["clothes", "papers", "medicine", "chargers", "a small gift for the host"],
  "output": {
    "format": "checklist",
    "each_item": { "name": "string", "why": "one short sentence", "can_buy_there": "boolean" }
  },
  "never": ["brand names", "things that need a reservation"]
}`;

const RULES = `陪我写一座小镇的一百年，从 1901 年写到 2000 年，每年一件事，写成一本编年史。

先记住这几条，从头守到尾：
1. 小镇叫[镇名]，在一条河的转弯处，全镇不超过三千人，没有出过大人物。
2. 每一年只写一件事，三到五句话。大事从远处传来，写它落到镇上变成了什么样子。
3. 人会老、会死、会搬走。前面写过的人，后面再出现时年纪要对得上；拿不准就先问我，别自己编圆。
4. 不写「历史的车轮」「时代的洪流」这种话。写门、灯、秤、船、药瓶、饭桌。
5. 每写完十年停下来，列一张表：谁还在、多大了、住哪条街、手上有什么没了结的事。

下面是每一年的提纲，照着往下写，提纲里的字不要原样抄进正文。`;
const TOWN = [
  '河水比往年涨得早，渡口的石阶淹掉三级，摆渡的人把船拴在茶馆的柱子上，过河的人得先从茶馆里穿过去',
  '从县城来了一个修钟的，说镇上的钟慢了四分钟，修好以后又没有人愿意照着新的时间开门',
  '杂货铺头一回进了玻璃灯罩，一共十二只，路上碎了五只，剩下的七只挂在哪七户人家，要写清楚',
  '学堂只剩九个学生，先生还是照旧敲钟上课，天一冷就把课搬到染坊里去，那儿有热水',
  '河对岸修路，炸石头的声音传过来，养蜂的人家搬了两回，最后搬进了祠堂后面的空院子',
  '镇上选人管水闸，两家人争了一个冬天，结果定下来的是第三家那个不爱说话的女儿',
  '来了一个照相的，在桥头摆了三天，全镇的人都照了，可是底片在回去的路上进了水',
  '粮价涨了又跌，磨坊把欠账一笔笔写在墙上，到年底请人来把墙重新刷白，没有解释为什么',
  '邮差换了人，新来的不认识路，有一封信在镇上转了二十天，最后送到了一个早就搬走的人手里',
  '夏天的一场大风把戏台的顶掀掉一半，那年秋天的戏照样唱，看戏的人自己带着伞',
];
const HOME = [
  '东街第三家的大女儿十六岁，会算账，不肯嫁人；她父亲把算盘锁进柜子，她就用豆子在桌上算',
  '摆渡人的小儿子不会水，这件事全家瞒着他母亲，只有茶馆的伙计知道，伙计答应不说',
  '药铺的老先生开始忘事，抓药时让孙女在旁边念方子，念错了一味，后来谁也没有再提起',
  '染坊的两兄弟分了家，中间砌了一堵墙，墙上留着一个洞，刚好够递过去一碗饭',
  '寡妇家的院子里长出一棵没人种过的梨树，头三年不结果，第四年结了一个，她摆在窗台上',
  '教书先生收到弟弟从南边寄来的一双皮鞋，小了一码，他每年过年穿一次，走到桥头再走回来',
  '水闸旁边那家添了双胞胎，长得一模一样，只有祖母分得清，祖母说是听脚步声',
  '磨坊主的侄子从外面回来，带着一口箱子，说里面是书；箱子一直没有打开，也没有人问',
  '接生婆把全镇人的生辰记在一个本子上，本子最后几页空着，她说那是留给还没来的人的',
];
const HINT = [
  '收尾停在一件东西上，不要停在一句感想上，也不要替后面的年份打招呼',
  '这一年只许有一个人开口说话，说一句，别人的反应写在动作里',
  '从早上写到天黑，中间跳过去的地方空一行，不要用「后来」两个字接上',
  '用一个孩子的眼睛看，他看不懂的地方就照他看见的写，不替他解释',
  '写一个从镇外来、当天就走的人，他把镇上的一样东西认错了，没有人纠正他',
  '这一年什么也没有发生，把「什么也没有发生」写得让人想接着往下读',
  '提到前面某一年的事，但是要记错一点点，记错的地方让细心的人看得出来',
];
/** 一百年一年一段，一共一万两千来字 */
const TOWN_YEARS = [
  RULES,
  ...Array.from({ length: 100 }, (_, n) => `${1901 + n} 年\n镇上：${TOWN[n % TOWN.length]}。\n人家：${HOME[n % HOME.length]}。\n写法：${HINT[n % HINT.length]}。`),
  '写完 2000 年，回头把一百年里只出现过一次的人列出来，挑一个，问我想不想让他再回来一次。',
].join('\n\n');

const SAMPLES: readonly Sample[] = [
  {
    title: '把长信改短', category: '写作', seen: 0,
    line: '把一封啰唆的信改短一半，语气和要办的事都留着。',
    text: `下面是我写给[收信人]的一封信，太长了。帮我改短，改到原来的一半以内。

要留住的：我想让对方做的事、最晚什么时候、我是用什么口气在说话。
可以去掉的：开头的客套、解释过两遍的原因、「如果方便的话」这一类垫话。

先给改好的信，再用一两句话告诉我你删了哪些、为什么。拿不准要不要删的，留着，标出来问我。
信里要是有一句写得特别好，别动它。`,
  },
  {
    title: '外婆也会用的说明', category: '写作', seen: 1,
    line: '把一个手机功能写成步骤，外婆照着就能点，一步只做一件事。',
    text: `我外婆七十八岁，眼睛不太好，用的是[手机型号]。请把「[要教的功能]」写成一张说明，贴在冰箱上。

每一步只做一件事，每一步都写清楚：点哪里、点了以后屏幕会变成什么样。别用「界面」「设置项」「授权」这种词，照她看到的东西说，比如「右上角那个小人头」。

一共不超过八步。最后加一行：要是点错了，怎么回到开头。
字写大一点，一行不超过十二个字。`,
  },
  {
    title: '读书会的十个问题', category: '思考', seen: 2,
    line: '读完一本书，出十个能聊起来的问题：由浅到深，最后一个没有标准答案。',
    text: '我们读书会这个月读的是《[书名]》。给我十个问题，让没读完的人也能开口，读完的人有得争。前三个问看见了什么，中间四个问为什么会这样，后三个问换成你会怎么做。'
      + '每个问题只有一句话，不要一句里问两件事，也不要问「作者想表达什么」。最后一个问题不许有标准答案。',
  },
  {
    title: '只带一个包的清单', category: '其他', seen: 3,
    line: '照天气和天数列出要带的东西，写成清单，说清每样为什么带。',
    text: PACKING,
  },
  {
    title: '更新说明写成人话', category: '编程与设计', seen: 4,
    line: '把一串提交记录写成用户看得懂的更新说明，一条只讲一个变化。',
    text: `You write release notes for [APP NAME]. The people reading them have never seen our code and never will.

I will paste a list of commits. For each change a user could notice, write one line that says what they can do now.
"You can drag a photo straight into a note" is good. "Refactored the media pipeline" is not a release note.

Group the lines under New, Better and Fixed. Skip a group if it is empty. Never write more than eight lines in total; if there are more, merge the small ones.

Leave out anything you are not sure about and list it at the end under a heading called Questions, so I can answer before we publish.

Tone: calm, plain, a little warm. No exclamation marks. No emoji.`,
  },
  {
    title: '小镇一百年', category: '写作', seen: 5,
    line: '陪你把一座小镇的一百年写成编年史，每年一件事，前后对得上。',
    text: TOWN_YEARS,
  },
  {
    title: '录音里的菜谱', category: '其他', seen: 9,
    text: `我录了一段家里人做菜的声音，已经转成了字。请把它整理成一张菜谱。

锅铲声、闲话、「哎火小一点」这种，听得出来是在说做法的，留下来换成步骤；和做菜没关系的删掉。
「放一点」「差不多了」这种话，不要替她换算成克和分钟，照原话写，后面加一个括号，写你猜大概是多少。

最后单独列一栏「她没有说，但是你得知道的」。`,
  },
  {
    title: '同一句，三种译法', category: '翻译与阅读', seen: 12,
    line: '同一段外文给三种译法：照字面、顺着读、念出来好听，各说一句差在哪。',
    text: `把下面这段[语言]译成中文，给我三个版本，不要告诉我哪个最好。

- **照字面**：原文的语序、比喻都留着，读起来别扭也没关系。
- **顺着读**：像一个中国人在说同一件事，该拆的句子拆开。
- **念出来**：我要在人前念它，注意停顿和收尾的字，太拗口的换掉。

三个版本后面，各用一句话说它丢掉了什么。`,
  },
  {
    title: '和十年后的自己吵一架', category: '思考', seen: 15,
    line: '让它扮十年后的你，专挑你这个决定里站不住的地方问。',
    text: '我正打算[要做的决定]。你扮演十年以后的我，已经知道这件事后来怎么样了，但是不许直接告诉我结果。你只能提问，一次一个，专挑我说得最含糊、最快带过去的地方问。'
      + '我要是说「应该没问题」，你就问我凭什么。问满七轮以后停下来，把我前后说法对不上的地方列给我看。',
  },
  {
    title: '一张表里最要紧的三件事', category: '翻译与阅读', seen: 18,
    line: '看一张表，说出最要紧的三件事，每件都写明是哪一行、哪一列。',
    text: `我会贴一张表。先别总结，先告诉我这张表一共几行几列、每一列是什么意思，有没有空着的、看起来填错了的。

然后说三件最要紧的事。每一件写成一句话，后面用括号注明是从哪一行、哪一列看出来的。只说表里有的，不猜原因；想猜的话另起一段，开头写「我猜」。`,
  },
  {
    title: '只用键盘走一遍', category: '编程与设计', seen: 21,
    line: '替你把一个网页从头到尾用键盘走一遍，卡住的地方都记下来。',
    text: `Pretend the mouse is broken. Open [URL] and walk it from top to bottom using only Tab, Shift+Tab, Enter, Space and the arrow keys.

Write down every place where you:
- **lose sight** of where the focus is
- **get trapped** and cannot leave without closing the page
- **reach something** that looks like a button but does nothing
- **skip** something a mouse user could click

For each one give me the element, what a person would feel at that moment, and the smallest change that fixes it. Do not suggest a redesign.`,
  },
  {
    title: '厨房里的月食', category: '其他', seen: 25,
    line: '用一盏灯和两个水果，给孩子讲清楚月食是怎么回事。',
    text: '孩子[几岁]，问我月亮为什么会变红。请写一段我能边说边演的话：厨房关了灯，手里一个橙子、一颗葡萄，桌上一盏台灯。每说一句，后面括号里写我这时候手该怎么动。全程不超过三分钟，不要出现「天体」「轨道」。',
  },
  {
    title: '会议只留三样', category: '写作', seen: 28, model: 'Claude',
    line: '开完会只留三样：定了什么、谁去做、还没想清楚的。',
    text: `下面是一场会的文字记录。只给我三样东西：

一、定了什么。每条一句话，写成「从[日期]起……」这样能照着做的样子。
二、谁去做。名字、要做的事、哪天交。没有人认领的，名字那里写「没人认领」，别替他们分配。
三、还没想清楚的。把争起来的地方写出来，两边各是什么理由，不要写成已经有了结论。

别的都不要，包括「会议在友好的气氛中结束」。`,
  },
  {
    title: '给阳台上的每一盆花各写一张能贴上去的养护卡', category: '其他', seen: 31,
    line: '照品种、朝向和季节，给每盆花写一张贴在盆上的卡片。',
    text: '我家阳台朝[朝向]，一共[几盆]盆花，名字列在下面。给每一盆写一张卡片，贴在盆上，路过的家里人看一眼就知道现在要不要浇水。每张卡片只有三行：土摸起来怎样才浇、几天看一次叶子、什么时候该搬进屋。不认识的品种直接说不认识，让我拍照给你。',
  },
];

/** 第 n 条（从 0 数，越大越旧） */
export function sampleText(n: number, items: readonly { id: number }[], now = Date.now()): WirePrompt {
  const { title, category, line, text, model, seen } = SAMPLES[n % SAMPLES.length]!, round = Math.floor(n / SAMPLES.length);
  return {
    ...theirs(n + 1, items), id: 400_000 - n, kind: 'text', category: categoryOf('text', category),
    title: round ? `${title}（${round + 1}）` : title, line, text, model, references: 0, slots: slotsIn(text), segments: [], media: [],
    saved: new Date(now - (seen + round * 60) * 86_400_000 - n * 60_000).toISOString(), starred: n % 9 === 3,
  };
}

/** 每样各来一条 */
export const TEXTS = SAMPLES.length;
