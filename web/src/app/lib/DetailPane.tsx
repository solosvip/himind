// 详情那一栏（从 App.tsx 拆出来）：左上「关闭」和「铺满窗口阅读」，标题是头像和名字（作者那一行滚上去以后才淡入），
// 右边标星、在浏览器打开原帖、「更多」（废纸篓里的是「放回」「彻底删除」和「更多」，第 15 张工单）；下面是推文详情（tweet-detail 模块），
// 最底下钉着一条：在哪几个分类、为什么收、知识库、复制路径、在访达中显示（item-info 的 InfoBar，界面整理第 03 张），所有来源一样；
// 文章（公众号、Reddit、网页，第 31 张工单）是阅读页（reading 模块），「打开原帖」叫「打开原文」，网页没有作者，标题那里放来源的图标；
// 公众号（公众号这条线第 03 张，来源标着 original）点开是存下来的原版（original-page 模块），那一栏 detail-page-w 宽、不另留边（原版自己带着微信的边）。
// 网页（网页这条线第 03 张，web-detail 模块）点开也先是原版，横跨整个详情；工具栏多一组「原版 | 正文」。
// 图文（小红书、Instagram，第 32 张工单）是图片轮播加正文评论（note-detail 模块），正文是看的一组那么宽（detail-media-w）。
// 视频、文件（第 33 张工单，media-detail 模块）：视频是看的一组那么宽，播放区停在工具栏下面；MD 文件左边有目录（工具栏上多一颗目录按钮）。
// 自己拖进来的视频、文件没有作者，工具栏不写标题（文件名详情里就有）；「打开原文」换成「用默认程序打开」。
// 开关、滑进滑出、换一条时的动效是 useDetailMotion 的事，这里只画开着的那一条（motion.shown）。
// 点详情里的头像、名字、分类标签去那一页：从内容里点进去的，工具栏有「‹」（第 13、14 张工单）。
// 选了几条时（第 16 张工单）里面换成叠起来的卡片（picked，Picked.tsx 的 PickedStack），工具栏只有「关闭」和「已选 N 条」。
// 在知识库那一页（第 34 张工单）开着的是知识库的条目：画 KbEntryPane（KbDetail.tsx）。
// 从关键词搜索的结果点开的（marks）：详情里搜到的词全标黄、一打开滚到第一处（search 模块的 useDetailHits，待定第 44 张）。
// 详情里点右键（待定第 48 张）：没选中字的地方出这一条的菜单，图、视频上最前面多看大图、存图、下载视频；选中的字上、链接上照旧是系统的（detailMenu.ts）。
import { useRef, type ReactNode, type RefObject } from 'react';
import type { Item, KbEntry, SemanticMedia, Shell } from '../../bridge';
import type { Categories } from '../../categories';
import { Avatar, Capsule, SiteIcon, CapButton, type MenuAnchor, type MenuEntry } from '../../parts';
import { FileDetail, VideoDetail } from '../../media-detail';
import { NoteDetail } from '../../note-detail';
import { RedditDetail } from '../../reddit-detail';
import { InfoBar, ItemInfo } from '../../item-info';
import { ArticlePage } from '../../original-page';
import { WebDetail, WebViewSwitch } from '../../web-detail';
import { useHeldBackup } from '../../media-files';
import { useReasons } from '../../reasons';
import { useDetailHits } from '../../search';
import { useKeyText } from '../../shortcuts';
import { originalLabel, sourceById } from '../../sources';
import { TocButton } from '../../toc';
import { TweetDetail } from '../../tweet-detail';
import { isEntry, KbEntryPane, type KbDetailLinks } from './KbDetail';
import { detailInfo } from './detailInfo';
import type { Filing } from './useFiling';
import { useDetailMenu } from './detailMenu';
import type { Layout } from './layout';
import { openOriginal, revealInFinder } from './openOriginal';
import { Pane } from './Pane';

export interface DetailPaneProps {
  shell: Shell;
  /** 要画的那一条（关上时滑出去的那几帧还是它；知识库那一页是条目）；没有是 null */
  shown: Item | KbEntry | null;
  kb: KbDetailLinks;
  /** 滑动的那一层（useDetailMotion） */
  pane: RefObject<HTMLElement | null>;
  inner: RefObject<HTMLDivElement | null>;
  open: boolean;
  mode: Layout['mode'];
  canFull: boolean;
  categories: Categories;
  onClose(): void;
  onToggleFull(): void;
  onStar(item: Item): void;
  /** 放进、移出分类，AI 放的确认、「可能是」的放进和不是 */
  filing: Filing;
  /** 复制路径给 AI */
  onCopy(item: Item): void;
  /** 这一条的菜单：「更多」从按钮出，右键从点的地方出；extra 是右键点在图、视频上多的几项，放最前面 */
  onMenu(item: Item, at: MenuAnchor, extra?: readonly MenuEntry[]): void;
  /** 废纸篓里的：放回、彻底删除（先确认） */
  onRestore(item: Item): void;
  onPurge(item: Item): void;
  /** 点了详情里的一个分类：去这一条所在来源的这个分类（全部来源一起搜时不是列表那个来源，搜索第 08 张） */
  onCategory(id: number, item: Item): void;
  onAuthor(item: Item): void;
  /** 去设置 › AI 功能，给翻译、转写选模型（还没选时，第 23 张） */
  onPickModel(): void;
  /** 按意思搜的结果里每条命中的那张图、那一秒（搜索第 07 张）：开着的那条有的话，推文详情滚到那里 */
  hits?: ReadonlyMap<number, SemanticMedia>;
  /** 关键词搜索的结果里：搜的词（详情里标黄、滚到第一处）；不在搜索结果里不给 */
  marks?: readonly string[];
  /** 选了几条：几条、里面画什么（叠起来的卡片）；没有多选是 null */
  picked: { count: number; body: ReactNode } | null;
  /** MD 里的双链指向的那篇：按文件名（不带后缀）在列表装着的文件里找；点了打开它 */
  findFile(name: string): Item | undefined;
  onOpenFile(item: Item): void;
  /** 进知识库、进过的去看条目（第 34 张）；知识库藏着时不给，工具栏没有那一颗、推文详情没有「知识库」「处理」两行 */
  onKb?(item: Item): void;
  onRetry(item: Item): void;
}

export function DetailPane(props: DetailPaneProps) {
  const key = useKeyText();
  const { mode } = props;
  const entry = props.shown && isEntry(props.shown) ? props.shown : null;
  const shown = entry ? null : (props.shown as Item | null);
  const scroller = useRef<HTMLDivElement>(null);
  useDetailHits(scroller, shown && !props.picked ? props.marks : undefined, shown?.id);
  const menu = useDetailMenu((at, extra) => shown && props.onMenu(shown, at, extra));
  const source = shown ? sourceById(shown.source) : undefined;
  // 图文的详情：小红书、Instagram 整个来源都是；公众号里只有小绿书是（列表那一条带着图文的卡片数据，公众号这条线第 08 张）；
  // 抖音的图文作品也是（视频来源里带着图文卡片数据的那几条，抖音这条线第 06 张）
  const note = source?.look === 'gallery' || !!shown?.note;
  /** 分类点了去这一条自己那个来源的分类（全部来源一起搜时也一样，搜索第 08 张） */
  const toCategory = (id: number) => shown && props.onCategory(id, shown);
  const reasons = useReasons(props.shell);
  const held = useHeldBackup(shown?.id);
  // 我记的那几样：所有来源照同一份画（detailInfo.ts）
  const onReveal = (item: Item) => revealInFinder(props.shell, item);
  const info = shown && detailInfo(shown, { ...props, reasons, kb: props.kb.kb, openCategory: toCategory, onReveal, originalLost: !!held?.original });
  return (
    <section
      ref={props.pane}
      className="pane detail-pane"
      data-kind={entry ? 'kb' : note || source?.look === 'video' ? 'media' : source?.original ? 'page' : source?.id === 'web' ? 'web' : undefined}
      aria-hidden={props.open ? undefined : true}
    >
      <div ref={props.inner} className="detail-inner">
        {entry && <KbEntryPane key={entry.id} {...props.kb} shell={props.shell} shown={entry} mode={mode} canFull={props.canFull} onClose={props.onClose} onToggleFull={props.onToggleFull} />}
        {shown && props.picked && (
          <Pane
            key="picked"
            className="detail-body detail-picked"
            // Esc 这时是退出多选，「关闭」不写它
            left={
              <Capsule>
                <CapButton icon="close" label="关闭" onClick={props.onClose} />
              </Capsule>
            }
            title={`已选 ${props.picked.count} 条`}
          >
            {props.picked.body}
          </Pane>
        )}
        {shown && info && !props.picked && (
          <Pane
            key={shown.id}
            scrollerRef={scroller}
            {...menu}
            className="detail-body"
            left={
              <Capsule>
                <CapButton icon="close" label="关闭" shortcut={mode === 'full' ? undefined : 'Esc'} onClick={props.onClose} />
                {props.canFull && (
                  <CapButton
                    className="cap-full"
                    icon={mode === 'full' ? 'shrink' : 'expand'}
                    label={mode === 'full' ? '恢复分栏' : '铺满窗口阅读'}
                    shortcut={mode === 'full' ? 'Esc' : key('toggleFull')}
                    onClick={props.onToggleFull}
                  />
                )}
              </Capsule>
            }
            titleAfter="[data-author-head]"
            title={
              shown.needsCompletion || source?.local ? undefined : (
                <>
                  {source?.bySite ? (
                    <SiteIcon src={shown.avatar} icon={source.icon} />
                  ) : (
                    <Avatar src={shown.avatar} name={shown.authorName} seed={shown.authorHandle} size="sm" />
                  )}
                  <span className="tb-h-name">{shown.authorName}</span>
                </>
              )
            }
            right={
              shown.trashed ? (
                <Capsule>
                  <CapButton icon="undo" label="放回" data-act="restore" onClick={() => props.onRestore(shown)} />
                  <CapButton icon="trash" label="彻底删除" shortcut={key('trash')} data-act="purge" onClick={() => props.onPurge(shown)} />
                  <CapButton icon="more" label="更多" onClick={(event) => props.onMenu(shown, event.currentTarget)} />
                </Capsule>
              ) : (
                <>
                <WebViewSwitch />
                <Capsule>
                  <TocButton />
                  <CapButton
                    icon={shown.starred ? 'starFill' : 'star'}
                    tone="star"
                    pressed={shown.starred}
                    label={shown.starred ? '取消标星' : '标星'}
                    shortcut={key('star')}
                    data-act="star"
                    onClick={() => props.onStar(shown)}
                  />
                  <CapButton icon="external" label={originalLabel(source)} shortcut={key('original')} onClick={() => openOriginal(props.shell, shown)} />
                  <CapButton icon="more" label="更多" onClick={(event) => props.onMenu(shown, event.currentTarget)} />
                </Capsule>
                </>
              )
            }
            // 只有链接、内容还没存下的（needsCompletion）没有可记的
            foot={shown.needsCompletion ? undefined : <InfoBar {...info.bar} />}
          >
            {source?.look === 'file' ? (
              // 文件自己排那一栏（MD 够宽时左边多一栏目录，正文那一栏还在正中）
              <FileDetail item={shown} shell={props.shell} info={info.rows} findFile={props.findFile} onOpenFile={props.onOpenFile} />
            ) : (
            <div className="detail-col">
              {source?.look === 'video' && !shown.note ? (
                <VideoDetail
                  item={shown}
                  shell={props.shell}
                  source={source}
                  info={info.rows}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onSettings={props.onPickModel}
                />
              ) : note ? (
                <NoteDetail
                  item={shown}
                  shell={props.shell}
                  source={source}
                  info={info.rows}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onSettings={props.onPickModel}
                />
              ) : source?.original ? (
                <ArticlePage
                  item={shown}
                  shell={props.shell}
                  onOpen={() => openOriginal(props.shell, shown)}
                  below={(videoText) => (videoText || info.rows.proc) && <ItemInfo {...info.rows} videoText={videoText} />}
                  onSettings={props.onPickModel}
                  marks={props.marks}
                />
              ) : source?.id === 'reddit' ? (
                <RedditDetail
                  item={shown}
                  shell={props.shell}
                  info={info.rows}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onPickModel={props.onPickModel}
                  hit={props.hits?.get(shown.id)}
                />
              ) : source?.bySite ? (
                <WebDetail
                  item={shown}
                  shell={props.shell}
                  siteIcon={source.icon}
                  info={info.rows}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onOpen={() => openOriginal(props.shell, shown)}
                  onPickModel={props.onPickModel}
                />
              ) : (
              <TweetDetail
                item={shown}
                shell={props.shell}
                onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                onPickModel={props.onPickModel}
                hit={props.hits?.get(shown.id)}
                marks={props.marks}
                info={info.rows}
              />
              )}
            </div>
            )}
          </Pane>
        )}
      </div>
    </section>
  );
}
