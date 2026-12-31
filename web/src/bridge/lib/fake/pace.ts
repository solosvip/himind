// 假后台里会自己往下走的活（转文字、下载、翻译、导出、备份……）隔一会儿做下一步，都经这里排（v0.4.675）。
//
// 平时过几百毫秒自己走：小样、npm run dev 里看得到它在动。检查里开的页带着 ?rush（browserCheck.sh 的 ab 加的）：一步不等，马上走到底。
// 所以检查要看中间那一步的，先把那个活停住，看完再放一步：
//
//   __fakeShell.pace.hold('transcribe')     停住：做下一步之前等着
//   __fakeShell.pace.step('transcribe')     放一步，又停住（它还没走到要等的地方也算数，走到了直接过）
//   __fakeShell.pace.release('transcribe')  放开，自己走到底
//
// 为什么不写「这一步摆 1.5 秒」：电脑一忙，检查来晚了，那一步早过去了，白判没过。带着 ?rush，忘了先停住的那条写的时候就红，
// 不会等到哪天机器忙了才冒出来。

import { quickenPolls } from './quickPolls';

/** 有哪些活：平时隔多久走一步（毫秒）、各走哪几步。停住时名字写错当场报错（写错了等于没停，检查又回到碰运气） */
const JOBS = {
  transcribe: [400, '转文字：排着 → 在转 → 转好；接着校对的，再排着校对 → 在校对 → 校对好'],
  translateTranscript: [400, '翻译文字稿：问模型 → 翻好'],
  videoDownload: [400, '另下一档视频：在下 → 下好'],
  youtubeTools: [300, '下视频下载工具：0 → 35% → 70% → 下好'],
  mediaFiles: [600, '单独下载图片、视频：排着 → 下好'],
  translate: [300, '翻译推文、评论：问模型 → 翻好'],
  assistant: [700, '和助手说话：在想 → 在找 → 在读 → 写一半 → 答完；写报告的一步一块，再核对；归类的一步几条'],
  check: [700, '每日检查：开始 → 收藏 → 提示词 → 知识库 → 看完'],
  autoTranslate: [900, '补翻以前的外文：一步一批'],
  export: [300, '导出：一步一条'],
  backfill: [400, '补下以前的图片、视频：一步几个'],
  importTweets: [400, '导入旧推文：一步一批对话'],
  localModel: [300, '下本地模型：一步几成'],
  localQueue: [400, '本地处理：一步一批'],
  localTools: [1_600, '找本机 AI 工具：在找 → 找完'],
  chatgpt: [2_500, '登录 ChatGPT：等着登录 → 登录好'],
  extract: [600, '拆解：排着 → 识别 → 一个方向一步 → 等着归 → 归入知识树 → 等着写 → 写正文 → 拆好'],
  study: [900, '自动读取：一条一条读完'],
  extractPlan: [1_200, '存到知识库：在挑方向 → 挑好'],
  knowledgeFind: [150, '在知识库里找：问 → 回来'],
  knowledgeModel: [1_400, '在知识库里找：等按含义的那个模型起好 → 按含义找好'],
  phone: [400, 'iPhone 收件箱：刚打开、在看 → 看完第一眼'],
  telegram: [400, '连 Telegram 机器人：在连 → 连上'],
  importHiGitHub: [400, '从 HiGitHub 导入：一步一批项目'],
  readmes: [600, '下载说明书：一步一批'],
  intros: [900, '写项目介绍：一步一批（单写一个的一步写好）'],
  rework: [700, '重新整理项目：一步一批'],
  related: [30, '相近的项目：问 → 回来'],
  covers: [300, '换项目封面：转好 → 换上'],
  redraws: [2_500, '重做封面：发出去 → 画好（一次一张）'],
  prompts: [700, '整理提示词：排着 → 在找 → 找完'],
  promptChinese: [900, '外文提示词翻成中文：在问 → 35% → 70% → 翻好'],
  stars: [500, 'GitHub 星标：核对用户名、数星标、看一次、收完剩下的'],
  wechatVideo: [0, '公众号原版里的视频：要地址 → 回来'],
  aiTest: [600, '设置里测一个 AI 模型'],
  aiDraw: [3000, '设置里试画一张图'],
  transcribeTest: [400, '设置里测视频转写的接口'],
  restoreLibrary: [300, '从备份还原整个资料库：一步一段、一个文件'],
  snapshot: [400, '备份：拍快照'],
  upload: [200, '备份：传到一个地方，分九步'],
  password: [400, '备份：一个地方换成新密码'],
  drill: [1_200, '备份：恢复演练'],
  restore: [120, '整理备份：取回一条'],
  erase: [600, '整理备份：从备份删除'],
} as const;

/** 要等一会儿才回的路（「/v1/…」：测试连接、添加备份位置、历史版本……）平时等多久 */
const REPLY_MS = 400;

/** 上面那些活，或者一条要等一会儿才回的路 */
export type Job = keyof typeof JOBS | `/${string}`;

/** 检查手里的那三样（window.__fakeShell.pace） */
export interface FakePace {
  hold(job: Job): void;
  step(job: Job): void;
  release(job: Job): void;
  /** 停住了没有 */
  held(job: Job): boolean;
}

interface Waiting {
  run(): void;
}

export function createPace(rush: boolean) {
  const usual = (job: Job) => (job in JOBS ? JOBS[job as keyof typeof JOBS][0] : REPLY_MS);
  /** 停住了的活：等着做的那几步（先来的在前）、提前放了几步 */
  const held = new Map<Job, { waiting: Waiting[]; ahead: number }>();

  const known = (job: Job) => {
    if (!job.startsWith('/') && !(job in JOBS)) throw new Error(`没有叫「${job}」的活，有：${Object.keys(JOBS).join('、')}`);
  };

  /** 隔一会儿做这个活的下一步；停住了就等放行。回一个取消它的 */
  function later(job: Job, run: () => void): () => void {
    const one: Waiting = { run };
    const timer = setTimeout(() => {
      const gate = held.get(job);
      if (!gate) run();
      else if (gate.ahead > 0) {
        gate.ahead -= 1;
        run();
      } else gate.waiting.push(one);
    }, rush ? 0 : usual(job));
    return () => {
      clearTimeout(timer);
      const gate = held.get(job);
      if (gate) gate.waiting = gate.waiting.filter((each) => each !== one);
    };
  }

  const controls: FakePace = {
    hold(job) {
      known(job);
      if (!held.has(job)) held.set(job, { waiting: [], ahead: 0 });
    },
    step(job) {
      const gate = held.get(job);
      if (!gate) throw new Error(`「${job}」没停住：先 hold，再一步一步放`);
      const next = gate.waiting.shift();
      if (next) next.run();
      else gate.ahead += 1;
    },
    release(job) {
      known(job);
      const waiting = held.get(job)?.waiting ?? [];
      held.delete(job);
      for (const one of waiting) one.run();
    },
    held: (job) => held.has(job),
  };

  return { controls, later, /** 等到能做下一步 */ pause: (job: Job) => new Promise<void>((go) => later(job, go)) };
}

const rush = new URLSearchParams(globalThis.location?.search ?? '').has('rush');
if (rush) quickenPolls(window);
const pace = createPace(rush);
export const { later, pause } = pace;
export const paceControls = pace.controls;
