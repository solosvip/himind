// 设置页那几条的格式（第 1 段第 21 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseIncoming } from './protocol';
import { createShell, type Transport } from './shell';
import { parseDownloads, parseLibrary, parsePlugin, parseSettings, parseStorage } from './settingsProtocol';

describe('后台回的设置页那几条网页都读得懂', () => {
  test('设置：字段名换成网页的写法；约为原图的几分之几一档一个', () => {
    expect(parseSettings(samples.settings)).toEqual({
      imageQuality: 90,
      imageQualityMin: 70,
      imageQualityMax: 95,
      imageRatios: samples.settings.image_ratios,
      paper: 'mi',
      paperAlpha: { mi: 40, white: 80 },
      mediaDownload: { enabled: true, images: ['x'], videos: [] },
      mediaSources: [
        { id: 'x', images: true, videos: false, online: false },
        { id: 'xhs', images: false, videos: false, online: false },
        { id: 'douyin', images: false, videos: false, online: false },
        { id: 'youtube', images: false, videos: false, online: true },
        { id: 'ins', images: false, videos: false, online: false },
      ],
      advanced: true,
      shortcuts: { find: '', star: 'ctrl+alt+KeyG' },
      exportAsk: true,
      exportFolder: '/Users/me/图片导出',
      wechatLook: 'cards',
      wechatAutoSave: true,
      inboxTweetAutoSave: true,
      xhsAutoSave: true,
      douyinAutoSave: true,
      redditAutoSave: true,
      youtubeAutoSave: true,
      biliAutoSave: true,
      insAutoSave: true,
      webDot: false,
      webDotHidden: ['juejin.cn', 'sspai.com'],
      photoFiling: false,
      automatic: { filing: false, pictures: true, intros: true, prompts: true, check: true, drill: true, web: true },
    });
    // 旧后台没写改过的快捷键：算没改过；写的不是字：读不懂（待定第 40 张）
    expect(parseSettings({ ...samples.settings, shortcuts: undefined })?.shortcuts).toEqual({});
    expect(parseSettings({ ...samples.settings, shortcuts: { star: 1 } })).toBeNull();
    // 旧后台没写露不露「高级」：算藏着；写的不是真假：读不懂（待定第 37 张）
    expect(parseSettings({ ...samples.settings, advanced: undefined })?.advanced).toBe(false);
    expect(parseSettings({ ...samples.settings, advanced: 'yes' })).toBeNull();
  });

  test('导出放哪（下载与导出）：旧后台不写算导出到「下载」、不问；写的不是真假、不是完整路径，整个读不懂', () => {
    expect(parseSettings({ ...samples.settings, export_ask: undefined, export_folder: undefined })).toMatchObject({ exportAsk: false, exportFolder: '' });
    // 防：把一个相对路径当成文件夹交给外框，导到不知道哪去了
    expect(parseSettings({ ...samples.settings, export_folder: '图片导出' })).toBeNull();
    expect(parseSettings({ ...samples.settings, export_folder: 3 })).toBeNull();
    expect(parseSettings({ ...samples.settings, export_ask: 'yes' })).toBeNull();
    // 公众号列表怎么排：旧后台不写算不放封面；只认 rows、cards
    expect(parseSettings({ ...samples.settings, wechat_look: undefined })?.wechatLook).toBe('rows');
    expect(parseSettings({ ...samples.settings, wechat_look: 'grid' })).toBeNull();
    // 公众号自动保存：旧后台不写算关（防：升级前的后台让开关显示成开、插件照它存）；不是真假的读不懂
    expect(parseSettings({ ...samples.settings, wechat_auto_save: undefined })?.wechatAutoSave).toBe(false);
    expect(parseSettings({ ...samples.settings, wechat_auto_save: 'yes' })).toBeNull();
    // 收件箱里的推文（公众号这条线第 17 张）：一样，旧后台不写算关
    expect(parseSettings({ ...samples.settings, inbox_tweet_auto_save: undefined })?.inboxTweetAutoSave).toBe(false);
    expect(parseSettings({ ...samples.settings, inbox_tweet_auto_save: 1 })).toBeNull();
    // 小红书自动保存（小红书这条线第 04 张）：一样，旧后台不写算关
    expect(parseSettings({ ...samples.settings, xhs_auto_save: undefined })?.xhsAutoSave).toBe(false);
    expect(parseSettings({ ...samples.settings, xhs_auto_save: 'on' })).toBeNull();
    // 抖音自动保存（抖音这条线第 04 张）：一样，旧后台不写算关
    expect(parseSettings({ ...samples.settings, douyin_auto_save: undefined })?.douyinAutoSave).toBe(false);
    expect(parseSettings({ ...samples.settings, douyin_auto_save: 1 })).toBeNull();
    // Reddit、YouTube、哔哩哔哩、Instagram 自动保存（各自那条线的第 05、06、10、06 张）：一样，旧后台不写算关
    const unsaid = { reddit_auto_save: undefined, youtube_auto_save: undefined, bili_auto_save: undefined, ins_auto_save: undefined };
    const older = parseSettings({ ...samples.settings, ...unsaid });
    expect(older).toMatchObject({ redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false, insAutoSave: false });
    // 普通网页的小圆钮（网页这条线第 04 张）：旧后台不写算出现着、没关过
    expect(parseSettings({ ...samples.settings, web_dot: undefined, web_dot_hidden: undefined })).toMatchObject({ webDot: true, webDotHidden: [] });
    expect(parseSettings({ ...samples.settings, reddit_auto_save: 'on' })).toBeNull();
    expect(parseSettings({ ...samples.settings, youtube_auto_save: 1 })).toBeNull();
    expect(parseSettings({ ...samples.settings, bili_auto_save: 1 })).toBeNull();
    expect(parseSettings({ ...samples.settings, ins_auto_save: 1 })).toBeNull();
    expect(parseSettings({ ...samples.settings, web_dot: 'off' })).toBeNull();
    expect(parseSettings({ ...samples.settings, photo_filing: undefined })).toMatchObject({ photoFiling: true });
    expect(parseSettings({ ...samples.settings, photo_filing: 1 })).toBeNull();
    // 自动做的几样（待定第 302 张）：旧后台没写的算开着，多出来不认识的不管，写的不是真假读不懂
    expect(parseSettings({ ...samples.settings, automatic: undefined })?.automatic.check).toBe(true);
    const checkOff = parseSettings({ ...samples.settings, automatic: { check: false, later: true } })?.automatic;
    expect(checkOff).toEqual({ filing: true, intros: true, prompts: true, check: false, drill: true, web: true, pictures: true });
    expect(parseSettings({ ...samples.settings, automatic: { check: 'no' } })).toBeNull();
    expect(parseSettings({ ...samples.settings, web_dot_hidden: [1] })).toBeNull();
  });

  test('下载媒体（媒体下载第 01 张）：总开关不是真假、来源不是文字、勾选名单少了哪一样，整个读不懂', () => {
    // 防：开关读成「开着」以为在下，其实后台没在下
    expect(parseSettings({ ...samples.settings, media_download: { enabled: 'yes', images: [], videos: [] } })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_download: { enabled: true, images: [1], videos: [] } })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_download: { enabled: true, images: [] } })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_download: undefined })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_sources: [{ id: 'x', images: true }] })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_sources: [{ id: 'youtube', images: false, videos: false, online: 'yes' }] })).toBeNull();
    expect(parseSettings({ ...samples.settings, media_sources: undefined })).toBeNull();
  });

  test('外观（第 37 张）：纸的名字写法不对、不透明度出了 0～100，整个读不懂', () => {
    // 防：拿一个怪名字去名单里找、把 140% 的纸画出来
    expect(parseSettings({ ...samples.settings, paper: 'Mi' })).toBeNull();
    expect(parseSettings({ ...samples.settings, paper_alpha: { mi: 140 } })).toBeNull();
    expect(parseSettings({ ...samples.settings, paper_alpha: { 米灰: 40 } })).toBeNull();
    expect(parseSettings({ ...samples.settings, paper_alpha: undefined })).toBeNull();
  });

  test('设置写得不对整个算读不懂：质量出了两头、比例少了几档、比例不在 0～1 里', () => {
    // 防：滑块摆在 0 上、拖到半截「约为原图的多少」变成 NaN
    expect(parseSettings({ ...samples.settings, image_quality: 99 })).toBeNull();
    expect(parseSettings({ ...samples.settings, image_ratios: [0.1, 0.2] })).toBeNull();
    // 防：后台又发回和某一档比的倍数（2.72），写成「约为原图的 270%」
    expect(parseSettings({ ...samples.settings, image_ratios: samples.settings.image_ratios.map((r) => r * 10) })).toBeNull();
  });

  test('资料库在哪、空间、下载情况、插件情况', () => {
    expect(parseLibrary(samples.library)).toEqual({ path: '/Users/me/himind资料库' });
    expect(parseStorage(samples.storage)?.parts.map((part) => part.name)).toEqual(['items', 'database', 'cache', 'models', 'runtimes', 'other']);
    expect(parseStorage(samples.storage)?.total).toBe(1922000000);
    expect(parseDownloads(samples.downloads)).toEqual({
      failed: 3,
      reasons: [
        { reason: '无法连接网络', count: 2 },
        { reason: '下载时原网站出错（500）', count: 1 },
      ],
      waiting: 0,
      busy: false,
    });
    expect(parsePlugin(samples.plugin)).toEqual({
      seenAt: new Date('2026-11-10T01:00:00Z'),
      savedAt: new Date('2026-11-10T00:42:00Z'),
      version: '0.4.5',
      bundled: '0.4.6',
      stuck: true,
    });
    // 旧插件不报到、开发时直接跑的后台不说带的是哪一版：都是 null；没说更新不了就是能更新
    expect(parsePlugin({})).toEqual({ seenAt: null, savedAt: null, version: null, bundled: null, stuck: false });
    expect(parsePlugin({ stuck: 'true' })).toBeNull();
    expect(parsePlugin({ seen_at: '昨天' })).toBeNull();
    expect(parsePlugin({ version: 45 })).toBeNull();
    expect(parseStorage({ ...samples.storage, parts: [{ name: '别的', bytes: 1 }] })).toBeNull();
  });

  test('收藏里的媒体各占多少（统计页第 02 张）：四种照顺序；不认识的一种、大小写坏了整个不认（防：统计页「媒体」的大小一半对一半错）', () => {
    expect(parseStorage(samples.storage)?.media).toEqual([
      { name: 'image', bytes: 620000000 },
      { name: 'clip', bytes: 40000000 },
      { name: 'video', bytes: 900000000 },
      { name: 'avatar', bytes: 3000000 },
    ]);
    expect(parseStorage({ ...samples.storage, media: [{ name: 'file', bytes: 1 }] })).toBeNull();
    expect(parseStorage({ ...samples.storage, media: [{ name: 'image', bytes: -1 }] })).toBeNull();
    expect(parseStorage({ ...samples.storage, media: 'image' })).toBeNull();
    // 旧后台不写：算没分开数，已用空间别的照旧（防：窗口先换了新的、后台还是旧的那一会儿，资料库页的已用空间也读不出来）
    expect(parseStorage({ ...samples.storage, media: undefined })).toMatchObject({ media: [], total: 1922000000 });
  });

  test('语义搜索索引单独数、盘还剩多少（统计页第 04 张）：写了就得是个大小；升级前数的、旧后台不写是 null，已用空间别的照旧', () => {
    expect(parseStorage(samples.storage)).toMatchObject({ semanticIndex: 52000000, free: 412000000000 });
    // 升级前记的那一份：没单独数语义索引，盘还剩多少照样现读
    expect(parseStorage(samples.storageCounting)).toMatchObject({ semanticIndex: null, free: 412000000000, total: 1922000000 });
    expect(parseStorage({ ...samples.storage, free: undefined })).toMatchObject({ free: null, semanticIndex: 52000000 });
    expect(parseStorage({ ...samples.storage, semantic_index: -1 })).toBeNull();
    expect(parseStorage({ ...samples.storage, free: '412 GB' })).toBeNull();
  });

  test('空间写着什么时候数的、在不在重数（第 1 段第 46 张）：重数时是上回数的；一回都没数过是空的；时间写坏了不认', () => {
    expect(parseStorage(samples.storage)).toMatchObject({ measuredAt: new Date('2026-11-10T01:00:00Z'), measuring: false });
    expect(parseStorage(samples.storageCounting)).toMatchObject({ measuredAt: new Date('2026-11-10T00:42:00Z'), measuring: true, total: 1922000000 });
    expect(parseStorage(samples.storageFirst)).toEqual({ parts: [], media: [], semanticIndex: null, free: null, total: 0, measuredAt: null, measuring: true });
    // 防：后台没说在不在重数时，当成数完了、不再接着要
    expect(parseStorage({ ...samples.storage, measuring: undefined })).toBeNull();
    expect(parseStorage({ ...samples.storage, measured_at: '上午' })).toBeNull();
  });

  test('菜单栏里点了「设置」、按住 ⌥ 点了「高级设置」', () => {
    expect(parseIncoming(samples.shellToWeb.commandSettings)).toEqual({ type: 'command', name: 'openSettings' });
    expect(parseIncoming(samples.shellToWeb.commandAdvanced)).toEqual({ type: 'command', name: 'openAdvanced' });
  });
});

test('网页发给外框的设置页那几条和样例一样：读设置、改设置、重试带正文，在访达中显示只说是哪一样', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.page({ limit: 1 });
  void shell.lookup([1]);
  void shell.counts({ edges: [] });
  void shell.settings.read();
  void shell.settings.change({ imageQuality: 90 });
  void shell.settings.retryDownloads();
  void shell.settings.revealLibrary();
  const web = samples.webToShell;
  expect(sent.slice(4)).toEqual([web.requestSettings, web.saveSettings, web.retryDownloads, web.reveal]);
  // 外观（第 37 张）：选纸、调这一种的不透明度；没改的项不带（编号是发的第几条，不比）
  void shell.settings.change({ paper: 'mi', paperAlpha: { mi: 40 } });
  expect({ ...(sent.at(-1) as object), id: web.savePaper.id }).toEqual(web.savePaper);
  // 下载媒体（媒体下载第 01 张）：总开关和勾着的来源一起写
  void shell.settings.change({ mediaDownload: { enabled: false, images: ['x'], videos: [] } });
  expect({ ...(sent.at(-1) as object), id: web.saveMediaDownload.id }).toEqual(web.saveMediaDownload);
  // 导出放哪（下载与导出）：每次询问和文件夹一起写
  void shell.settings.change({ exportAsk: true, exportFolder: '/Users/someone/导出 收藏' });
  expect({ ...(sent.at(-1) as object), id: web.saveExportPlace.id }).toEqual(web.saveExportPlace);
  // 公众号列表怎么排（2026-12-05）：只写这一项
  void shell.settings.change({ wechatLook: 'cards' });
  expect({ ...(sent.at(-1) as object), id: web.saveWechatLook.id }).toEqual(web.saveWechatLook);
  // 公众号自动保存（公众号这条线第 05 张）：只写这一项
  void shell.settings.change({ wechatAutoSave: true });
  expect({ ...(sent.at(-1) as object), id: web.saveWechatAutoSave.id }).toEqual(web.saveWechatAutoSave);
  // Reddit、YouTube 自动保存（Reddit这条线第 05 张、YouTube这条线第 06 张）：一样只写这一项（防：拨 Reddit 顺带把 YouTube 写成关）
  const body = () => JSON.parse((sent.at(-1) as { body: string }).body) as unknown;
  void shell.settings.change({ redditAutoSave: true });
  expect(body()).toEqual({ reddit_auto_save: true });
  void shell.settings.change({ youtubeAutoSave: false });
  expect(body()).toEqual({ youtube_auto_save: false });
  void shell.settings.change({ biliAutoSave: true });
  expect(body()).toEqual({ bili_auto_save: true });
  void shell.settings.change({ insAutoSave: true });
  expect(body()).toEqual({ ins_auto_save: true });
  void shell.settings.change({ webDot: false });
  expect(body()).toEqual({ web_dot: false });
  void shell.settings.change({ webDotRestore: 'sspai.com' });
  expect(body()).toEqual({ web_dot_restore: 'sspai.com' });
  void shell.settings.change({ photoFiling: false });
  expect(body()).toEqual({ photo_filing: false });
  // 只写要改的那一个：别的窗口刚改过的不会被盖回去
  void shell.settings.change({ automatic: { check: false } });
  expect(body()).toEqual({ automatic: { check: false } });
});
