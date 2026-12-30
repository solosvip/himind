// 一个来源的列表：一条一条，最近存的在前；后台有新东西不刷新就出现（第 1 段第 05 张工单）。
// 每一行长什么样看来源（sources 的 look）：推文（TweetRow.tsx）、文章和文件（ArticleRow.tsx，界面整理第 05 张）同一副骨架，行是通栏直角的，
// 一条只露四样：谁和什么时候、最要紧的一句、接着的话、图；空着时说的话也照来源的叫法。
// 图文（小红书、Instagram，第 32 张工单）不是一行一行，是几列错开排的卡片墙（long-list 的 CardWall，卡片是 WallCard.tsx）：
// 选中、多选、右键、点开和行一样，↑↓ 按眼睛看到的走（同一列正下方、正上方那张），J K 照旧按时间。
// 拖进来的图片是图片墙（图片页第 01 张）：一行行对齐、左右顶到边，工具栏上能调大小（photoZoom.ts），多了按月分段。
// 视频（抖音、哔哩哔哩、YouTube、本机视频，第 33 张工单）也是卡片墙，只是一排排对齐（同一种卡片，抖音竖着）；GitHub 也是，卡片是 ProjectCard.tsx；
// 全部来源一起搜的结果（mixed，搜索第 08 张）：各来源混在一起，推文照推文那一行，GitHub 的项目照 ProjectRow.tsx，别的照文章那一行，名字后面写明是哪个来源。
// 几千条也只画看得见的几十行（长列表，第 09 张工单第二段）：告诉数据眼下看到哪一条，离这一段的边近了数据自己接着装；
// 换页回来摆回看到的地方。点一行在详情里打开它（第 08 张工单的外壳）。
// 只存了链接、待补全的推文画成一句说明和「打开原帖」（第 24 张，PendingTweet.tsx）。
// 选中的那一条垫灰块（详情开着的那条，关上以后还选着）；键盘上下换着看由外壳管（app 的 useListKeys），列表给它一个 reveal 把那条滚进眼里。
// 多选（第 16 张工单）：选着几条由外壳给（picked），点的时候按着 ⌘、⇧ 告诉外壳（onOpen 的 how），⇧ 点不顺带选上一片字；
// 焦点在详情里时（quiet）灰块淡一档。
// 时间轴是第 09 张工单第四段后半的事。
// 每一行上的按钮（标星、在浏览器打开原帖、「更多」）和右键菜单都交给外壳做（actions、onMenu，第 12 张工单）：右键的是没选中的那条时，
// 菜单开着它外面一圈强调色的框（不变成选中，菜单关掉就没了，和访达、邮件一样）。只列未读、标星的（filter）空着时照这一类说；
// 一个分类里还没有的，空着时说什么由外壳给（empty，第 13 张工单）。作者页最上面的资料卡（header，第 14 张）画在第一条上面、跟着滚，
// 空着时也在（下面接着说这一类没有）；装着的这一段不是从第一条开始时不画（它在最上面，还没滚到）。
import { useEffect, useMemo, useState, type MouseEvent, type ReactNode, type Ref } from 'react';
import type { Filter, Item } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { hitNote } from '../../tweet';
import { sourceById, type Source } from '../../sources';
import { CardWall, LongList, RowWall, type CardWallHandle } from '../../long-list';
import { EmptyState, ListRow } from '../../parts';
import { countText } from '../../shared';
import type { FeedState } from './itemsFeed';
import { estimateArticle, estimateProject, estimateTweet, rowMetrics } from './rowHeight';
import { useWechatLook } from './articleLook';
import { ArticleRow } from './ArticleRow';
import { ProjectCard } from './ProjectCard';
import { ProjectRow } from './ProjectRow';
import { WallCard } from './WallCard';
import { estimateProjectCard, estimateWallCard, wallCardMetrics } from './cardHeight';
import './wallCard.css';
import { photoMonths } from './photoMonths';
import { listenPinch } from './photoPinch';
import { PhotoTile } from './PhotoTile';
import { hoveredPhoto, hoverPhoto, reportSteps, usePhotoZoom } from './photoZoom';
import { PendingTweet } from './PendingTweet';
import type { RowActions } from './RowButtons';
import { TweetRow } from './TweetRow';
import { articleVisible, snippetWanted, tweetVisible } from './snippetWanted';

/** 点一行时按着什么：one 直接点，toggle ⌘ 点，range ⇧ 点 */
export type PickHow = 'one' | 'toggle' | 'range';
import './itemList.css';

export interface ItemListProps {
  state: FeedState;
  /** 哪个来源的：每一行长什么样、空着时怎么说 */
  source: Source;
  /** 分类的名字（行上写着在哪个分类） */
  categoriesOf?(ids: readonly number[]): readonly ShownCategory[];
  /** 选中的那一条（详情开着的那条；关上以后还选着，键盘上下挪的也是它） */
  selectedId: number | null;
  /** 多选着的那几条（选着两条以上才有）：它们垫灰块，selectedId 不算 */
  picked?: ReadonlySet<number> | null;
  /** 焦点在别的栏（详情）：选中的灰块淡一档 */
  quiet?: boolean;
  onOpen(item: Item, how: PickHow): void;
  /** 行上的按钮 */
  actions: RowActions;
  /** 右键一行：在鼠标那里开菜单；ring 是没选中的那条（菜单开着时它画一圈框） */
  onMenu(item: Item, at: { x: number; y: number }, ring: HTMLElement | undefined): void;
  /** 只列未读、标星的（空着时照它说） */
  filter?: Filter;
  /** 空着时说的话（看一个分类时由外壳给）；没给照「全部」「未读」「星标」说 */
  empty?: ReactNode;
  /** 第一条上面的一块（作者页的资料卡） */
  header?: ReactNode;
  /** 搜索结果（第 18 张工单）：每一行里标黄的词 */
  marks?: readonly string[];
  /** 一条一条排的：每条最底下另加一行（助手改了它什么、撤销） */
  foot?(item: Item): ReactNode;
  /** 眼下看到哪一条（露在工具栏下面的第一条） */
  onViewing(id: number): void;
  /** 这一栏多宽（侧栏开合变完以后的）：图片墙照它排 */
  width: number;
  /** 记住看到哪用的名字（页面）：换页回来摆回 */
  place: string;
  ref?: Ref<ItemListHandle>;
}

/** reveal(编号)：把这一条滚进眼里（键盘换着看、跳过来的）；卡片墙还给 vertical(编号, 往下 1 / 往上 -1)：同一列正下方、正上方那张 */
export type ItemListHandle = CardWallHandle;

const EMPTY: Record<Filter, (word: string) => { icon: 'unread' | 'star'; title: string; note: string }> = {
  unread: (word) => ({ icon: 'unread', title: `没有未读的${word}`, note: `新保存的${word}为未读，打开后标为已读。` }),
  starred: (word) => ({ icon: 'star', title: `没有星标的${word}`, note: `在${word}上点星形按钮或按 S 标星，已标星的显示在此处。` }),
};
const noneOf = () => [];

export function ItemList({
  state, source, categoriesOf = noneOf, selectedId, picked, quiet = false, onOpen, actions, onMenu,
  filter, empty, header, marks, foot, onViewing, width, place, ref,
}: ItemListProps) {
  const mixed = source.look === 'mixed';
  const gallery = source.look === 'gallery';
  // 本机的图文（拖进来的图片）是图片墙：只有图、一行行对齐
  const photos = gallery && source.local === true;
  const video = source.look === 'video';
  const project = source.look === 'project';
  // 公众号可以选列表里不放封面（articleLook.ts，设置「外观」里选）；一起搜的结果里照放
  const noCovers = useWechatLook() === 'rows' && source.id === 'wechat';
  const listClass = `item-list ${WALLS[source.look] ?? 'post-list'}`;
  const now = useMinute();
  const { zoom } = usePhotoZoom();
  useEffect(() => (photos ? () => reportSteps(null) : undefined), [photos]);
  const months = useMemo(() => (photos ? monthsOf(state, now) : undefined), [photos, state.items, state.start, state.total, now.getFullYear()]);
  if (state.items.length === 0) {
    const said =
      state.status === 'ready' && filter ? (
        <EmptyState {...EMPTY[filter](source.word)} />
      ) : state.status === 'ready' && empty ? (
        empty
      ) : state.status === 'ready' ? (
        <EmptyState icon={source.icon} title={`尚无${source.word}`} note={source.how} />
      ) : state.status === 'failed' ? (
        <EmptyState icon="alert" title="无法载入列表" note={state.message} />
      ) : state.status === 'loading' && state.message ? (
        // 按意思搜第一次要加载模型（搜索第 05 张）：「正在准备语义搜索」
        <EmptyState icon="search" title={state.message} />
      ) : null;
    return header ? (
      <div className={listClass}>
        {header}
        {said}
      </div>
    ) : (
      said
    );
  }
  /** 一行（一张卡片）上和选中、点开、右键有关的那些：行和卡片一样 */
  const rowProps = (item: Item, index: number) => {
    const on = picked ? picked.has(item.id) : item.id === selectedId;
    return {
      'data-item-id': item.id,
      'aria-posinset': state.start + index + 1,
      'aria-setsize': state.counted ? state.total : -1,
      selected: on && (quiet ? ('quiet' as const) : true),
      onMouseDown: (event: MouseEvent) => {
        // ⇧ 点是连选：浏览器本来会从上次点的地方到这里选上一片字
        if (event.shiftKey) event.preventDefault();
      },
      onClick: (event: MouseEvent) => onOpen(item, event.metaKey ? 'toggle' : event.shiftKey ? 'range' : 'one'),
      onContextMenu: (event: MouseEvent<HTMLElement>) => {
        event.preventDefault();
        onMenu(item, { x: event.clientX, y: event.clientY }, on ? undefined : event.currentTarget);
      },
    };
  };
  const onView = (index: number) => {
    const item = state.items[index];
    if (item) onViewing(item.id);
  };
  if (photos)
    return (
      <RowWall
        ref={ref}
        className={listClass}
        label={`${source.name} 收藏`}
        header={state.start === 0 ? header : undefined}
        onArea={listenPinch}
        rows={state.items}
        rowKey={itemKey}
        sizeOf={photoSize}
        width={width}
        zoom={zoom}
        keep={() => hoveredPhoto() ?? selectedId}
        onSteps={reportSteps}
        sections={months}
        place={place}
        fromStart={state.start === 0}
        onView={onView}
        renderTile={(item, index, { style, key, box }) => (
          <ListRow
            className="note-card photo-tile"
            data-card-key={key}
            style={style}
            onPointerEnter={() => hoverPhoto(item.id)}
            onPointerLeave={() => hoverPhoto(null)}
            {...rowProps(item, index)}
          >
            <PhotoTile item={item} box={box} now={now} actions={actions} marks={marks} />
          </ListRow>
        )}
      />
    );
  if (gallery || video || project)
    return (
      <CardWall
        ref={ref}
        className={listClass}
        data={{ 'data-tall': source.tall ? '' : undefined }}
        aligned={video || project}
        label={`${source.name} 收藏`}
        header={state.start === 0 ? header : undefined}
        rows={state.items}
        rowKey={itemKey}
        estimate={(item, colW) => (project ? estimateProjectCard(item, colW, wallCardMetrics()) : estimateWallCard(item, colW, wallCardMetrics(), source))}
        place={place}
        fromStart={state.start === 0}
        onView={onView}
        keep={selectedId ?? undefined}
        renderCard={(item, index, spot) => (
          <ListRow className={video ? 'note-card video-card' : 'note-card'} data-card-key={spot.key} style={spot.style} {...rowProps(item, index)}>
            {project ? (
              <ProjectCard {...{ item, now, actions, marks }} category={categoriesOf(item.categories)[0]} width={spot.style.width as number} />
            ) : (
              <WallCard item={item} source={source} now={now} actions={actions} marks={marks} />
            )}
          </ListRow>
        )}
      />
    );
  return (
    <LongList
      ref={ref}
      className={listClass}
      label={`${source.name} 收藏`}
      header={state.start === 0 ? header : undefined}
      rows={state.items}
      rowKey={itemKey}
      estimate={(item, width) => {
        const note = hitNote(state.hits?.get(item.id)), m = rowMetrics(), more = foot ? m.foot : 0;
        if (lookOf(item, source) === 'project') return more + estimateProject(item, width, m, note, snippetWanted(item, marks, articleVisible(item)));
        return more + (isTweet(item, source)
          ? estimateTweet(item, width, m, note, snippetWanted(item, marks, tweetVisible(item)))
          : estimateArticle(item, width, m, !noCovers, note, snippetWanted(item, marks, articleVisible(item))));
      }}
      place={place}
      fromStart={state.start === 0}
      onView={onView}
      renderRow={(item, index) => {
        const shared = { item, now, actions, marks, categories: categoriesOf(item.categories), hit: state.hits?.get(item.id) };
        const own = mixed ? sourceById(item.source) : source;
        const look = lookOf(item, source);
        return (
          <ListRow className="item-row" flush data-row={ROWS[look ?? ''] ?? (item.file ? 'file' : 'article')} {...rowProps(item, index)}>
            {own && look === 'project' ? (
              <ProjectRow {...shared} source={own} />
            ) : look !== 'tweet' ? (
              <ArticleRow {...shared} source={own} covers={!noCovers} mixed={mixed} />
            ) : item.needsCompletion ? (
              <PendingTweet item={item} now={now} />
            ) : (
              <TweetRow {...shared} from={mixed ? own : undefined} />
            )}
            {foot && <div className="item-row-foot" onClick={(event) => event.stopPropagation()}>{foot(item)}</div>}
          </ListRow>
        );
      }}
    />
  );
}

/** 这一条照哪一种画；一起搜的结果里看它自己的来源 */
const lookOf = (item: Item, source: Source) => (source.look === 'mixed' ? sourceById(item.source)?.look : source.look);
const isTweet = (item: Item, source: Source) => lookOf(item, source) === 'tweet';
/** 一行是哪一种（data-row）；没写的是文章、文件 */
const ROWS: Partial<Record<string, string>> = { tweet: 'tweet', project: 'project' };
/** 是一面墙的几种来源，列表那一层叫什么 */
const WALLS: Partial<Record<Source['look'], string>> = { gallery: 'wall-list', video: 'wall-list video-list', project: 'wall-list project-list' };

const itemKey = (item: Item) => item.id;
const photoSize = (item: Item) => ({ w: item.media?.[0]?.width ?? 0, h: item.media?.[0]?.height ?? 0 });

/** 图片墙的按月分段：标题里是哪个月、几张 */
const monthsOf = (state: FeedState, now: Date) =>
  photoMonths(state.items, now, { head: state.start === 0, tail: state.counted && state.start + state.items.length >= state.total })?.map((one) => ({
    ...one,
    head: (
      <>
        {one.text}
        {one.count !== null && <span className="row-wall-count">{countText(one.count, ' ')} 张</span>}
      </>
    ),
  }));

/** 现在几点，每分钟换一次：「刚刚」「3分钟前」跟着走 */
function useMinute(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const timer = setInterval(() => setNow(new Date()), 60_000);
    return () => clearInterval(timer);
  }, []);
  return now;
}
