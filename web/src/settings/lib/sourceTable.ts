// 「收集」页那张总表要算的（界面整理第 07 张）：一个来源一行，存些什么、打开就存归哪个开关管。
// 图片、视频下不下照后台给的名单和 mediaDownload.ts 算；这里只有「打开就存」和那一行的说明。
import type { MediaSource, Settings } from '../../bridge';
import { shownSource, sourceById } from '../../sources';
import { expires, expiryDesc } from './mediaDownload';

/** 打开就存的开关（在资料库的设置里，插件打开网页时来要） */
export type AutoSaveKey = 'wechatAutoSave' | 'xhsAutoSave' | 'douyinAutoSave' | 'redditAutoSave' | 'youtubeAutoSave' | 'biliAutoSave' | 'insAutoSave'
  | 'inboxTweetAutoSave';

interface About {
  /** 存些什么；原地址几天就失效的来源（Instagram）不写，那一行说为什么要下载（expiryDesc） */
  saves?: string;
  /** 哪个开关管它打开就存；没有的（X、网页、小绿书、GitHub）只能点按钮存 */
  auto?: AutoSaveKey;
  /** 开着时要说清的：会存到哪些 */
  when?: string;
}

const ABOUT: Record<string, About> = {
  x: { saves: '推文、推文串、评论、原图' },
  wechat: { saves: '文章的原版和正文', auto: 'wechatAutoSave' },
  wxnote: { saves: '图和文字' },
  xhs: { saves: '图文、视频、显示出来的评论', auto: 'xhsAutoSave' },
  douyin: { saves: '视频、图文、显示出来的评论', auto: 'douyinAutoSave', when: '推荐页里刷到的每一条都会保存' },
  reddit: { saves: '帖子、图和视频、评论', auto: 'redditAutoSave', when: '列表中浏览过的帖子不会保存' },
  youtube: { saves: '标题、简介、章节、字幕，视频在线播放', auto: 'youtubeAutoSave', when: 'Shorts 里刷到的每一条都会保存' },
  bili: { saves: '视频、字幕、动态、专栏、显示出来的评论', auto: 'biliAutoSave', when: '自动连播到的视频也会保存，列表中浏览过的不会' },
  ins: { auto: 'insAutoSave', when: '短视频里刷到的每一条都会保存，首页浏览过的不会' },
  web: { saves: '原版和正文' },
  github: { saves: '封面、简介、说明书' },
};

export const autoKeyOf = (id: string): AutoSaveKey | null => ABOUT[id]?.auto ?? null;

/** 那一行的小字：平时说存些什么；打开就存开着、又有要说清的，改说会存到哪些；
 * 原地址几天就失效的说为什么要下载，图片、视频都勾着又开了打开就存的，下载这头没有要担心的，也只说会存到哪些 */
export function sourceDesc(id: string, settings: Pick<Settings, AutoSaveKey | 'mediaDownload'>): string {
  const about = ABOUT[id];
  if (!about) return '';
  const when = about.auto && settings[about.auto] ? about.when : undefined;
  const { images, videos } = settings.mediaDownload;
  if (expires(id) && !(when && images.includes(id) && videos.includes(id)))
    return [expiryDesc(settings.mediaDownload, id), when].filter(Boolean).join('；');
  return when ?? about.saves ?? '';
}

/** 表里列哪些：什么都还不能存的（后台先列了名字的）不列，和侧栏一样没接上的也不列（preview 是检查里的假外框，全列） */
export const listedSources = (sources: readonly MediaSource[], preview: boolean) =>
  sources.filter(({ id }) => {
    const known = sourceById(id);
    return id in ABOUT && known !== undefined && shownSource(known, preview);
  });
