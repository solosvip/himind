// 原版里公众号自己的视频（公众号这条线第 20 张）：框里那一段（frame.ts）认出它们、量出在哪，点了说是哪段。只给 frame.ts 用（它单独打包）。
// 微信把每段视频包在 id 是 js_mpvedio_wrapper_<编号> 的一层里，编号是 wxv_ 加一串数字；外面套着插件记了宽度的小部件（[data-himind-width]），
// 播放器盖住整个小部件。小部件里套小部件的，量最外面那个（整块播放器那么大）。
// 编号的写法和外面认的（bridge 的 isWechatVideoId）一样；不引用那边，免得把整个 bridge 带进框里，两边由 pageMessages.test.ts 对着读写。
const WRAPPER = '[id^="js_mpvedio_wrapper_"]';
const PREFIX = 'js_mpvedio_wrapper_';
const VIDEO_ID = /^wxv_\d{1,60}$/;

type Box = { left: number; top: number; width: number; height: number };

const videoOf = (wrapper: Element) => {
  const video = wrapper.id.slice(PREFIX.length);
  return VIDEO_ID.test(video) ? video : null;
};

/** 这一层往外最外面的那个小部件 */
function outermost(element: Element, widget: string): Element | null {
  let found = element.closest(widget);
  while (found?.parentElement?.closest(widget)) found = found.parentElement.closest(widget);
  return found;
}

/** 点到的地方在哪段视频里（小部件里有公众号自己的视频）；不是视频是 null */
export function frameVideoAt(target: Element, widget: string): string | null {
  const outer = outermost(target, widget);
  const wrapper = outer?.matches(WRAPPER) ? outer : outer?.querySelector(WRAPPER);
  return wrapper ? videoOf(wrapper) : null;
}

/** 每段视频在框里哪一块（照页面算，框不滚）；藏着的、量不出大小的不算，同一段只算一次 */
export function frameVideoBoxes(widget: string): { video: string; box: Box }[] {
  const seen = new Set<string>();
  const found: { video: string; box: Box }[] = [];
  for (const wrapper of document.querySelectorAll(WRAPPER)) {
    const video = videoOf(wrapper);
    const outer = outermost(wrapper, widget);
    if (!video || !outer || seen.has(video)) continue;
    const { left, top, width, height } = outer.getBoundingClientRect();
    if (width === 0 || height === 0) continue;
    seen.add(video);
    found.push({ video, box: { left: left + window.scrollX, top: top + window.scrollY, width, height } });
  }
  return found;
}
