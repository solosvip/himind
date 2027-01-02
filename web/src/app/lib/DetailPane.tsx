// 详情那一栏（从 App.tsx 拆出来）：左上「关闭」和「铺满窗口阅读」，标题是头像和名字（作者那一行滚上去以后才淡入），
// 右边标星、在浏览器打开原帖、「更多」（废纸篓里的是「放回」「彻底删除」和「更多」，第 15 张工单）；下面是推文详情（tweet-detail 模块），
// 最底下钉着一条：在哪几个分类、为什么收、知识库、复制路径、在访达中显示（item-info 的 InfoBar，界面整理第 03 张），所有来源一样；
// 文章（公众号、Reddit、网页，第 31 张工单）是阅读页（reading 模块），「打开原帖」叫「打开原文」，网页没有作者，标题那里放来源的图标；
// 公众号（公众号这条线第 03 张，来源标着 original）点开是存下来的原版（original-page 模块），那一栏 detail-page-w 宽、不另留边（原版自己带着微信的边）。
// 网页（网页这条线第 03 张，web-detail 模块）点开也先是原版，横跨整个详情；工具栏多一组「原版 | 正文」。
// 图文（小红书、Instagram，第 32 张工单）是图片轮播加正文评论（note-detail 模块），正文是看的一组那么宽（detail-media-w）。
// 视频、文件（第 33 张工单，media-detail 模块）：视频是看的一组那么宽，播放区停在工具栏下面；MD 文件左边有目录（工具栏上多一颗目录按钮）。
// GitHub 项目（GitHub这条线第 04 张，project-detail 模块）和视频一样宽，说明书左边也有目录；工具栏的标题是项目名。
// 自己拖进来的视频、文件没有作者，工具栏不写标题（文件名详情里就有）；「打开原文」换成「用默认程序打开」。
// 从相近的项目点过来的（trail，GitHub这条线第 10 张）最左边多一颗「‹」，退回点过来的那一条。
// 开关、滑进滑出、换一条时的动效是 useDetailMotion 的事，这里只画开着的那一条（motion.shown）。
// 点详情里的头像、名字、分类标签去那一页：从内容里点进去的，工具栏有「‹」（第 13、14 张工单）。
// 选了几条时（第 16 张工单）里面换成叠起来的卡片（picked，Picked.tsx 的 PickedStack），工具栏只有「关闭」和「已选 N 条」。
// 从关键词搜索的结果点开的（marks）：详情里搜到的词全标黄、一打开滚到第一处（search 模块的 useDetailHits，待定第 44 张）。
// 详情里点右键（待定第 48 张）：没选中字的地方出这一条的菜单，图、视频上最前面多看大图、存图、下载视频；选中的字上、链接上照旧是系统的（parts 的 useContextMenu）。
import { useRef, type ReactNode, type RefObject } from 'react';
import type { Item, SemanticMedia, WindowShell } from '../../bridge';
import { shownCategories, type Categories } from '../../categories';
import { Avatar, Capsule, SiteIcon, CapButton, useContextMenu, type MenuAnchor, type MenuEntry } from '../../parts';
import { FileDetail, VideoDetail } from '../../media-detail';
import { NoteDetail } from '../../note-detail';
import { RedditDetail } from '../../reddit-detail';
import { InfoBar, ItemInfo } from '../../item-info';
import { navBack, navGo, originalPage, type Trail } from '../../nav';
import { PhotoFacts } from '../../photo-detail';
import { ProjectDetail } from '../../project-detail';
import { ArticlePage } from '../../original-page';
import { WebDetail, WebViewSwitch } from '../../web-detail';
import { useGrown } from '../../knowledge';
import { useReasons } from '../../reasons';
import { keyOf } from '../../save-to-library';
import { useDetailHits } from '../../search';
import { useKeyText } from '../../shortcuts';
import { originalLabel, sourceById } from '../../sources';
import { TocButton } from '../../toc';
import { TranslateBadge } from '../../translate-flow';
import { TweetDetail } from '../../tweet-detail';
import { detailInfo } from './detailInfo';
import type { Filing } from './useFiling';
import { openGrown } from './openGrown';
import { openOriginal, revealInFinder } from './openOriginal';
import { Pane } from './Pane';
import { dismissCover, drawCover } from './redrawCover';
import { askIntro } from './writeIntro';
import './detailRest.css';
import './seat.css';

export interface DetailPaneProps {
  shell: WindowShell;
  /** 没开着哪一条时这一栏放什么（报告凭哪几条写的）；打开一条时它淡出去 */
  rest?: ReactNode;
  /** 要画的那一条（关上时滑出去的那几帧还是它）；没有是 null */
  shown: Item | null;
  /** 滑动的那一层（useDetailMotion） */
  pane: RefObject<HTMLElement | null>;
  inner: RefObject<HTMLDivElement | null>;
  open: boolean;
  /** 铺满着窗口 */
  filled: boolean;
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
  /** 去设置的一页（重做封面还没有模型时，照缺什么挑） */
  onSettings(tab: string): void;
  /** 按意思搜的结果里每条命中的那张图、那一秒（搜索第 07 张）：开着的那条有的话，推文详情滚到那里 */
  hits?: ReadonlyMap<number, SemanticMedia>;
  /** 关键词搜索的结果里：搜的词（详情里标黄、滚到第一处）；不在搜索结果里不给 */
  marks?: readonly string[];
  /** marks 是从知识库点过来的一句原话，不是搜的词：只标它自己那一处 */
  quoted?: boolean;
  /** 选了几条：几条、里面画什么（叠起来的卡片）；没有多选是 null */
  picked: { count: number; body: ReactNode } | null;
  /** MD 里的双链指向的那篇：按文件名（不带后缀）在列表装着的文件里找；点了打开它 */
  findFile(name: string): Item | undefined;
  onOpenFile(item: Item): void;
  /** 存到知识库 */
  onKb(item: Item): void;
  /** 点了相近的另一条 */
  onFollow(from: Item, to: Item): void;
  /** 最近一步是从哪条点到哪条的（nav 的 trail） */
  trail: Trail | null;
  /** 在图片墙上点开的一张（图片页第 01 张）：图画在 photo-detail 那一层，这里只有工具栏（写第几张）和最底下那一条；别的来源是 null */
  photo: { title: string } | null;
  /** 这是眼下找到的里面第几个（「6 / 369」），只有 GitHub 的首页给 */
  seat: string | null;
  /** 上一个、下一个 */
  onStep(dir: 'prev' | 'next'): void;
  /** 点了 GitHub 项目的一个标签 */
  onTag(tag: string): void;
}

export function DetailPane(props: DetailPaneProps) {
  const key = useKeyText();
  const { shown, photo, filled } = props;
  const scroller = useRef<HTMLDivElement>(null);
  // 点过来的不是搜到的：不标搜的词，也不滚过去
  const back = shown && props.trail?.to === shown.id ? props.trail.from.name : null;
  useDetailHits(scroller, shown && !props.picked && !back ? props.marks : undefined, shown?.id, props.quoted);
  const menu = useContextMenu((at, extra) => shown && props.onMenu(shown, at, extra));
  const source = shown ? sourceById(shown.source) : undefined;
  // 图文的详情：小红书、Instagram 整个来源都是；公众号里只有小绿书是（列表那一条带着图文的卡片数据，公众号这条线第 08 张）；
  // 抖音的图文作品也是（视频来源里带着图文卡片数据的那几条，抖音这条线第 06 张）
  const note = source?.look === 'gallery' || !!shown?.note;
  const project = source?.look === 'project';
  /** 分类点了去这一条自己那个来源的分类（全部来源一起搜时也一样，搜索第 08 张） */
  const toCategory = (id: number) => shown && props.onCategory(id, shown);
  const reasons = useReasons(props.shell);
  // 我记的那几样：所有来源照同一份画（detailInfo.ts）
  const onReveal = (item: Item) => revealInFinder(props.shell, item);
  // 这一条拆出了什么、查证以后的总评
  const grown = useGrown(props.shell, shown && keyOf(shown));
  const onVerdict = (item: Item, topic: string | undefined) => navGo(originalPage(keyOf(item)!, topic));
  const onGrown = (item: Item, button: HTMLElement) => openGrown(props.shell, keyOf(item)!, button, () => props.onKb(item));
  const info = shown && detailInfo(shown, { ...props, reasons, grown, openCategory: toCategory, onReveal, onVerdict, onGrown });
  return (
    <section
      ref={props.pane}
      className="pane detail-pane"
      data-kind={photo ? 'photo' : note || project || source?.look === 'video' ? 'media' : source?.original ? 'page' : source?.id === 'web' ? 'web' : undefined}
      aria-hidden={props.open || props.rest ? undefined : true}
    >
      {props.rest && <div className="detail-rest" inert={props.open}>{props.rest}</div>}
      <div ref={props.inner} className="detail-inner">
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
            // 图片墙上换一张：工具栏和底下那一条不重画，只换字
            key={photo ? 'photo' : shown.id}
            scrollerRef={scroller}
            {...menu}
            className="detail-body"
            left={
              <>
                {back && (
                  <Capsule>
                    <CapButton icon="back" label={`返回 ${back}`} shortcut={key('back')} data-act="back" onClick={() => navBack()} />
                  </Capsule>
                )}
                <Capsule>
                  <CapButton icon="close" label="关闭" shortcut={filled ? undefined : 'Esc'} onClick={props.onClose} />
                  {props.canFull && (
                    <CapButton
                      className="cap-full"
                      icon={filled ? 'shrink' : 'expand'}
                      label={photo ? (filled ? '退出铺满' : '铺满窗口') : filled ? '恢复分栏' : '铺满窗口阅读'}
                      shortcut={filled ? 'Esc' : key('toggleFull')}
                      onClick={props.onToggleFull}
                    />
                  )}
                </Capsule>
                {props.seat && (
                  <Capsule className="cap-seat" label="位置">
                    <CapButton icon="up" label="上一个" shortcut={key('prev')} onClick={() => props.onStep('prev')} />
                    <span>{props.seat}</span>
                    <CapButton icon="down" label="下一个" shortcut={key('next')} onClick={() => props.onStep('next')} />
                  </Capsule>
                )}
              </>
            }
            titleAfter={photo ? undefined : '[data-author-head]'}
            title={
              photo ? (
                photo.title
              ) : shown.needsCompletion || source?.local ? undefined : (
                <>
                  {source?.bySite ? (
                    <SiteIcon src={shown.avatar} icon={source.icon} />
                  ) : (
                    <Avatar src={shown.avatar} name={shown.authorName} seed={shown.authorHandle} size="sm" />
                  )}
                  <span className="tb-h-name">{project ? shown.lead : shown.authorName}</span>
                </>
              )
            }
            right={
              shown.trashed ? (
                <Capsule>
                  <CapButton icon="undo" label={shown.archived ? '恢复' : '放回'} data-act="restore" onClick={() => props.onRestore(shown)} />
                  <CapButton icon="trash" label="彻底删除" shortcut={key('trash')} data-act="purge" onClick={() => props.onPurge(shown)} />
                  <CapButton icon="more" label="更多" onClick={(event) => props.onMenu(shown, event.currentTarget)} />
                </Capsule>
              ) : (
                <>
                <TranslateBadge />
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
            foot={shown.needsCompletion ? undefined : <InfoBar {...info} lead={photo && <PhotoFacts item={shown} />} />}
          >
            {photo ? null : source?.look === 'file' ? (
              // 文件自己排那一栏（MD 够宽时左边多一栏目录，正文那一栏还在正中）
              <FileDetail item={shown} shell={props.shell} findFile={props.findFile} onOpenFile={props.onOpenFile} />
            ) : project ? (
              <ProjectDetail
                item={shown}
                shell={props.shell}
                category={info.categories[0]}
                onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                onOpen={() => openOriginal(props.shell, shown)}
                intros={props.shell.intros}
                onTag={props.onTag}
                onIntro={() => askIntro(props.shell, shown, props.onPickModel)}
                covers={props.shell.covers}
                redraws={{ draw: () => drawCover(props.shell, shown, props.onSettings), dismiss: () => dismissCover(props.shell, shown.id) }}
                onPickModel={props.onPickModel}
                categoryOf={(one) => shownCategories(one.categories, props.categories.all ?? [])[0]}
                onRelated={(one) => props.onFollow(shown, one)}
              />
            ) : (
            <div className="detail-col">
              {source?.look === 'video' && !shown.note ? (
                <VideoDetail
                  item={shown}
                  shell={props.shell}
                  source={source}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onSettings={props.onPickModel}
                />
              ) : note ? (
                <NoteDetail
                  item={shown}
                  shell={props.shell}
                  source={source}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onSettings={props.onPickModel}
                  marks={props.marks}
                />
              ) : source?.original ? (
                <ArticlePage
                  item={shown}
                  shell={props.shell}
                  onOpen={() => openOriginal(props.shell, shown)}
                  below={(texts) => (texts.pictureText || texts.videoText) && <ItemInfo {...texts} />}
                  onSettings={props.onPickModel}
                  marks={props.marks}
                  quoted={props.quoted}
                />
              ) : source?.id === 'reddit' ? (
                <RedditDetail
                  item={shown}
                  shell={props.shell}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onPickModel={props.onPickModel}
                  hit={props.hits?.get(shown.id)}
                />
              ) : source?.bySite ? (
                <WebDetail
                  item={shown}
                  shell={props.shell}
                  siteIcon={source.icon}
                  onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                  onOpen={() => openOriginal(props.shell, shown)}
                  onPickModel={props.onPickModel}
                  marks={props.marks}
                  quoted={props.quoted}
                />
              ) : (
              <TweetDetail
                item={shown}
                shell={props.shell}
                onAuthor={shown.authorId ? () => props.onAuthor(shown) : undefined}
                onPickModel={props.onPickModel}
                hit={props.hits?.get(shown.id)}
                marks={props.marks}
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
