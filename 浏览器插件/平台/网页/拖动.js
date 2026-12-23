(() => {
  "use strict";

  // 按住小圆钮上下拖（网页这条线第 04 张）。挪过 SLOP 才算拖，不到的照旧是点一下；拖完松手那一下的点击拦掉，不会存进去。
  // 只管手势：拖到哪、记不记由叫的地方定。bottom 都是离窗口底多远（px）。
  const SLOP = 4;

  /** handle 是装小圆钮的那一格；now() 回现在离底多远；move(bottom) 跟手挪；done(bottom) 松手，cancel() 半路断了（来电、切窗口）放回去 */
  function attach(handle, { now, move, done, cancel }) {
    let press = null;
    let swallow = false;

    handle.addEventListener("pointerdown", (event) => {
      swallow = false;
      if (event.button !== 0 || !event.isPrimary) return;
      press = { id: event.pointerId, y: event.clientY, from: now(), moved: false };
    }, true);

    // 听整个窗口的：快甩的时候鼠标会先离开小圆钮。抓住（setPointerCapture）等真拖起来才做，不然点一下也归它
    window.addEventListener("pointermove", (event) => {
      if (event.pointerId !== press?.id) return;
      const by = event.clientY - press.y;
      if (!press.moved) {
        if (Math.abs(by) < SLOP) return;
        press.moved = true;
        handle.setPointerCapture(event.pointerId);
        handle.toggleAttribute("data-dragging", true);
      }
      event.stopPropagation();
      move(press.from - by);
    }, true);

    function end(event, finish) {
      if (event.pointerId !== press?.id) return;
      const { moved, from, y } = press;
      press = null;
      if (!moved) return;
      swallow = true;
      handle.toggleAttribute("data-dragging", false);
      finish(from - (event.clientY - y));
    }
    window.addEventListener("pointerup", (event) => end(event, done), true);
    window.addEventListener("pointercancel", (event) => end(event, cancel), true);

    // 装在外面一格、先于按钮自己听到
    handle.addEventListener("click", (event) => {
      if (!swallow) return;
      swallow = false;
      event.preventDefault();
      event.stopPropagation();
    }, true);
  }

  globalThis.HimindDotDrag = Object.freeze({ attach });
})();
