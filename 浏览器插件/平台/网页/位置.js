(() => {
  "use strict";

  // 普通网页的小圆钮放多高（网页这条线第 04 张）：平时离底 dotBottom；网站自己右边角上钉着按钮、客服、底栏的，挪到它们上面；
  // 用户拖过的照用户的。这里只算，不碰小圆钮（小圆钮.js 用）。
  const T = globalThis.HimindVisualTokens;
  const BOX = parseInt(T.dotBox, 10);
  const RIGHT = parseInt(T.dotRight, 10);
  /** 离网站自己的东西、离窗口上下边至少这么远 */
  const GAP = T.dotGap;
  /** 上下每隔这么多看一处是谁在那里：网站角上的按钮没有比这更矮的 */
  const STEP = 16;
  /** 占了大半个窗口的是侧栏、弹窗、整页那一层，不是角上的按钮，不让 */
  const TALLEST = 0.6;
  /** 最多让到离底这么高；再往上还是有东西，就留在平时的地方 */
  const HIGHEST = 0.7;

  /** 离底多远。taken 是网站自己的东西各占哪一段（离窗口顶的 top、bottom），从 from 往上找第一处放得下的 */
  function clear({ taken, height, from }) {
    let bottom = from;
    for (const { top, bottom: low } of [...taken].sort((a, b) => b.bottom - a.bottom)) {
      if (low - top > height * TALLEST) continue;
      const mine = { top: height - bottom - BOX, bottom: height - bottom };
      if (low + GAP > mine.top && top - GAP < mine.bottom) bottom = height - top + GAP;
    }
    return bottom + BOX > height * HIGHEST ? from : Math.round(bottom);
  }

  /** 拖到哪、窗口变多矮，都整颗留在窗口里 */
  function within(bottom, height) {
    return Math.round(Math.min(Math.max(bottom, GAP), Math.max(GAP, height - BOX - GAP)));
  }

  /** 小圆钮那一条里，网页钉在屏幕上的东西各占哪一段；own 是小圆钮自己那一层，不算 */
  function taken(own) {
    const pinned = new Set();
    const seen = new Set([own, document.documentElement, document.body]);
    const right = document.documentElement.clientWidth - RIGHT;
    for (let y = STEP / 2; y < innerHeight; y += STEP) {
      for (const x of [right - BOX, right - BOX / 2, right]) {
        for (let one of document.elementsFromPoint(x, y)) {
          for (; one && !seen.has(one); one = one.parentElement) {
            seen.add(one);
            if (["fixed", "sticky"].includes(getComputedStyle(one).position)) pinned.add(one);
          }
        }
      }
    }
    return [...pinned].map((one) => one.getBoundingClientRect()).map(({ top, bottom }) => ({ top, bottom }));
  }

  globalThis.HimindDotPlace = Object.freeze({ clear, taken, within });
})();
