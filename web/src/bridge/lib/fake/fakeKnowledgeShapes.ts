// 假外框知识树的几个样子：平时那棵；刚长出来、只有一个和三个主题的（kbtree=one、few）；根多分支多、名字长短中英混着的大树（页面地址带 kbtree=big）；
// 同样的根和分支、三千个主题（kbtree=huge，每个分支再分下级分支）；一根主干分六十处、每处五个，走进去一页三百行（kbtree=long）；
// 平时那棵上有一处直接挂着二十个主题、不分下级分支（kbtree=flat）；十四根主干都没有分支，主题直接挂着（kbtree=bare，在待归类里点「新增主干」长出来的就是这样）；
// kbtree=none 一个主题都没有。题目全是编的日常小事。

/** 一处底下：再分几处，或直接是一串主题（一个字符串照空格分开） */
export type Below = { [name: string]: Below | string | readonly string[] };

/** none 是一个主题都还没有 */
export const FAKE_KINDS = ['usual', 'big', 'huge', 'long', 'flat', 'bare', 'none', 'one', 'few'] as const;
export type FakeKind = (typeof FAKE_KINDS)[number];

const ONE: Below = { 咖啡: { 冲煮: '手冲发酸怎么调' } };
const FEW: Below = { 咖啡: { 冲煮: '手冲发酸怎么调 水温多少合适', 器具: '手磨和电磨怎么选' } };

const USUAL: Below = {
  咖啡: {
    冲煮: {
      手冲: '手冲发酸怎么调 水温多少合适 闷蒸要不要做 粉水比从几开始 注水分几段',
      意式: '浓缩流得太快怎么办 奶泡打不细 压粉用多大力',
      冷萃: '冷萃泡多久 冷萃用多粗的粉',
    },
    豆子: '烘得深浅差在哪 豆子放多久还能喝 养豆要几天 风味怎么记下来',
    器具: '手磨和电磨怎么选 手冲壶要不要控温 滤纸有没有味道 电子秤值不值得买',
  },
  阳台种花: {
    浇水: '叶子发黄，是水多还是水少 多久浇一次水 出门一周怎么办 自来水要不要晒',
    光照: '朝北的阳台能种什么 夏天要不要遮阴 补光灯开多久',
    土和肥: '旧土能不能再用 缓释肥放多少 薄肥到底多薄 什么时候换盆',
    病虫: '蚜虫怎么弄掉 小黑飞从哪来 白粉病要不要剪叶',
    品种: { 月季: '花谢了剪到哪 叶子长黑斑', 多肉: '徒长了还能救吗 冬天断水多久' },
  },
  骑车: {
    保养: '链条多久上一次油 刹车皮磨到哪要换 胎压打多少 变速跳挡怎么调',
    装备: '头盔几年一换 尾灯白天要不要开 手套选长指还是半指',
    路上: '长距离怎么补水 爬坡用什么齿比 膝盖外侧疼 坐垫高度怎么定',
  },
  做饭: {
    灶上: '米饭夹生怎么补救 青菜一炒就出水 煎鱼怎样不破皮 糖色炒到什么时候',
    备料: '肉要不要腌过夜 姜蒜什么时候下 干货泡发要多久',
    保存: '剩菜能放几天 冻肉怎么解冻 香料怎么存',
  },
};

/** 八根主干、三十六个分支 */
const WIDE: Record<string, readonly string[]> = {
  咖啡: ['冲煮', '豆子', '器具', 'Latte Art', '1:15 粉水比'],
  阳台种花: ['浇水', '光照', '土和肥', '病虫', '品种'],
  骑车: ['保养', '装备', '路上', '改装件清单和预算'],
  做饭: ['灶上', '备料', '保存', '烘焙 200 度'],
  Photography: ['Lightroom', '人像 Portrait', 'Street', 'RAW 后期', '50mm 定焦'],
  '旅行 2027': ['机票', '住宿', '签证和保险的办理', 'JR Pass', '打包清单'],
  家里的电子设备和网络: ['NAS', 'Wi-Fi 6 路由器', '打印机', '智能家居联动规则'],
  'DIY 木工': ['工具', '榫卯', '木料', '上漆和打磨的顺序'],
};

const QUESTIONS = ['怎么选', '多久弄一次', '常见的错', '第一次要注意什么', '贵的和便宜的差在哪', '坏了先查哪里', '有没有省事的办法', '哪种更耐用'];

const asked = (branch: string, many: number) =>
  Array.from({ length: many }, (_, i) => `${branch}${QUESTIONS[i % QUESTIONS.length]}${i < QUESTIONS.length ? '' : ` ${i + 1}`}`);

/** 每个分支一两个主题，一共六十个 */
function big(): Below {
  let n = 0;
  return Object.fromEntries(
    Object.entries(WIDE).map(([trunk, branches]) => [trunk, Object.fromEntries(branches.map((name) => [name, asked(name, n++ % 3 === 0 ? 1 : 2)]))]),
  );
}

/** 每个分支分三个下级分支，一共三千个主题 */
function huge(): Below {
  let n = 0;
  const twigs = (branch: string) => Object.fromEntries(['入门', '进阶', '排查'].map((twig) => [`${branch}${twig}`, asked(branch, n++ < 84 ? 28 : 27)]));
  return Object.fromEntries(
    Object.entries(WIDE).map(([trunk, branches]) => [trunk, Object.fromEntries(branches.map((name) => [name, twigs(name)]))]),
  );
}

/** 一处五个，全列出来，不收成「还有几个」 */
function long(): Below {
  const pots = Array.from({ length: 60 }, (_, i) => `第 ${i + 1} 盆`);
  return { 阳台种花: Object.fromEntries(pots.map((pot) => [pot, asked(pot, 5)])) };
}

/** 一处直接挂着的主题比叶子画得下的多 */
const flat = (): Below => ({ ...USUAL, 咖啡: { ...(USUAL.咖啡 as Below), 冲煮: asked('冲煮', 20) } });

/** 主干名字长短中英混着、主题有多有少，最后一根只有一个；最近更新里动到的三个主题也在上面 */
const BARE: Below = {
  咖啡: ['手冲发酸怎么调', '水温多少合适', ...asked('豆子', 15)],
  阳台种花: ['多久浇一次水', ...asked('花盆', 9)],
  骑车: asked('骑车', 9),
  做饭: asked('做饭', 14),
  Photography: asked('镜头', 8),
  旅行: asked('旅行', 4),
  家里的电子设备和网络: asked('路由器', 7),
  木工: asked('木工', 10),
  猫: asked('猫粮', 3),
  看展: asked('看展', 6),
  记账: asked('记账', 5),
  '旅行 2027': asked('签证', 2),
  学琴: asked('学琴', 3),
  露营: asked('帐篷', 1),
};

const SHAPES: Record<FakeKind, () => Below> = {
  usual: () => USUAL, big, huge, long, flat, bare: () => BARE, none: () => ({}), one: () => ONE, few: () => FEW,
};
export const shapeOf = (kind: FakeKind): Below => SHAPES[kind]();
