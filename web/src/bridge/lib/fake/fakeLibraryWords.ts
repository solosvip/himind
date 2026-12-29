// 假外框知识库条目里的字：全是编的日常小事（冲咖啡、修单车、阳台种菜、做饭）。
const BUILT = [
  // 拆出来的都长在知识树上：没有自己的一页，勾它写另一句（label）
  { id: 'd0000000001', name: '知识点', icon: 'quote', use: 'look', settles: true, onTree: true, label: '长到知识树' },
  // 以前自带的，这份用户改过、留了下来：往后是用户自己的方向（提示词第 09 张）
  { id: 'd0000000002', name: '提示词', icon: 'sparkles', use: 'copy', group: '用途', settles: false, own: true },
  { id: 'd0000000003', name: '写作方法', icon: 'pencil', use: 'read', group: '内容类型', settles: false },
  { id: 'd0000000004', name: '选题', icon: 'lightbulb', use: 'pick', settles: false },
  { id: 'd0000000005', name: '工具', icon: 'toolbox', use: 'open', group: '用途', settles: false },
] as const;
/** 用户自己建的一个查阅方向：照旧有自己的列表和条目页。页面地址写 ?kbown 才有 */
const OWN = { id: 'd0000000006', name: '小窍门', icon: 'list', use: 'look', settles: true, own: true } as const;

export type FakeDirection = (typeof BUILT)[number] | typeof OWN;
export type FakeUse = FakeDirection['use'];
const own = new URLSearchParams(globalThis.location?.search ?? '').has('kbown');
export const DIRECTIONS: readonly FakeDirection[] = own ? [...BUILT, OWN] : BUILT;

/** 别处提到一个方向时带的那几样 */
export const directionRef = (d: FakeDirection) => ({ id: d.id, name: d.name, icon: d.icon, ...('onTree' in d ? { on_tree: true } : {}) });

export const GROUPS: Record<string, readonly string[]> = {
  copy: ['排计划', '出图', '做视频', '改文章'],
  read: ['教程', '清单', '经验复盘'],
  open: ['记录', '查资料', '做图', '自动化'],
};

export const TITLES: Record<FakeUse, readonly string[]> = {
  look: [
    '链条上油看声音，不看公里', '手冲发酸，先磨细一格', '朝北阳台活下来的五样', '水温差一两度，盲喝分不出来', '薄荷要见湿见干',
    '米饭水放多少，看米的新旧', '刹车皮磨到沟没了就换', '番茄开花时要少浇氮肥', '咖啡豆烘好两周内风味最足', '铁锅养锅靠的是油膜不是洗涤剂',
  ],
  copy: [
    '让 AI 排这周先喝哪包', '把菜谱改成两人份', '一只猫坐在窗台上的清晨', '三十秒手冲短片分镜', '阳台俯拍的香草盆栽', '把长文改成五条要点',
    '旧照片翻新成胶片感', '单车保养清单生成器', '雨天厨房的一镜到底', '帮我把食材单排成购物路线',
  ],
  read: ['一张表撑起一篇', '开头先给结论', '只留一个动作', '先写读者最怕的那件事', '用数字代替形容词', '把步骤写成对话'],
  pick: [
    '上班前五分钟，冲得好一杯吗', '阳台只有两小时太阳，种什么能活', '链条异响的三种声音', '一个人的晚饭怎么少洗碗', '豆子开封以后放哪里',
    '第一次换内胎要准备什么', '冰箱里剩半颗白菜能做什么',
  ],
  open: ['冲煮计时小程序', '植物浇水提醒', '单车里程记录器', '菜谱换算尺', '在线抠图板', '字幕时间轴校对器', '色卡提取器', '食材保质期看板'],
};

export const LINES = [
  '把每包的烘焙日期和剩多少贴进去，回一张表。',
  '干地两三百公里一次，淋过雨当天就擦。',
  '开头给结论，中间只放一张表，结尾只留一个动作。',
  '两分半就滴完，剩下的时间都花在找东西上。',
  '边冲边记时间和水量，自动存成一条记录。',
  '一次只动一样，记下哪回好喝。',
  '先试最省事的那一样，不行再换下一样。',
];

export const CLAIMS = [
  '干的路面，骑两三百公里上一次链条油', '链条淋过雨，当天就要擦', '十五克豆子配二百五十克水，两分半到三分钟滴完', '浅烘的豆子，水温到九十二度以上才不酸',
  '手冲发酸，先把豆子磨细一格，别的先别动', '一天晒不到两小时的阳台，薄荷、韭菜照样长', '咖啡渣晒干了混进土里，薄荷长得快', '闷蒸三十到四十秒就够',
  '水温差一两度，盲喝分不出来', '刹车皮的沟磨平了就该换', '米放久了要多加一点水', '番茄开花以后少给氮肥',
];

/** 比说法长的一句原话 */
export const LONG_QUOTE = '以前一觉得酸就又换豆子又调水温，折腾半个月也不知道是哪一样起的作用；后来一次只动一样，先磨细一格，味道很快就稳了';

export const TOPICS = ['手冲发酸怎么调', '水温多少合适', '链条多久上一次油', '朝北的阳台能种什么', '叶子发黄，是水多还是水少', '豆子放多久还能喝'];

export const PROMPTS = [
  '你是我的咖啡管家。下面是我手上的豆子，每包写着名字、哪天烘的、还剩几克。\n\n排一张这周的表：每天喝哪包、用几克。先喝烘好二十天以上的，每天不超过二十克。\n\n豆子：【贴在这里】',
  '一只〔猫的花色〕猫坐在清晨的窗台上，窗外是【天气】的院子。0-4秒：镜头从窗帘缝里推进；4-9秒：猫抬头看鸟；9-15秒：阳光铺到猫身上。胶片质感，安静。',
  '把下面这篇长文改成五条要点，每条不超过二十个字，保留里面的数字和单位。\n\n【长文】',
  'Top-down photo of [herb name] in a terracotta pot on a narrow balcony, soft morning light, shallow depth of field, muted greens.',
  '一镜到底的三十秒手冲短片：从磨豆开始，手、壶、滤纸依次入画，结尾停在杯口的热气上。主角是【豆子名】。',
];

export const AUTHORS = ['每日一杯', 'slowrider', '阳台小记', 'Brew Notes', '厨房慢一点', '周末修车铺'];
