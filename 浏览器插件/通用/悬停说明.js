(() => {
  "use strict";

  // 鼠标停在按钮上时出现的一句说明。整页只有一个说明框，挂在网页最外层、固定定位，
  // 所以不会被网页里任何一层裁掉或盖住（v0.3.0 挂在按钮身上，被下一条推文盖住了）。
  // 用法：attach(按钮)，说明文字放在按钮的 data-himind-tip；默认出在按钮下面，data-himind-tip-side="left" 的出在左边；文字变了调 refresh(按钮)。
  const T = globalThis.HimindVisualTokens;
  const NODE_ID = "himind-tooltip";
  let node = null;
  // 哪个按钮的说明框放进哪一层：不写的在网页最外层；小圆钮的放进它自己那一层。照按钮记，不是整页一个：
  // 平台自己的按钮和小圆钮同在一页时，这个文件只装一份，谁的说明都从这里出
  const homes = new WeakMap();
  let owner = null;
  let showTimer = 0;
  let watchTimer = 0;

  function ensureNode() {
    const home = homes.get(owner) || document.documentElement;
    if (node?.isConnected && node.parentNode === home) return node;
    node?.remove();
    node = document.createElement("div");
    node.id = NODE_ID;
    node.setAttribute("role", "tooltip");
    node.style.cssText = [
      "position:fixed", "left:0", "top:0", `z-index:${T.overlayDepth}`, "pointer-events:none",
      "box-sizing:border-box", `max-width:${T.tipMaxWidth}`, `padding:${T.tipPadding}`,
      `border-radius:${T.tipRadius}`, `background:${T.tipBackground}`, `color:${T.tipText}`,
      `font:400 ${T.tipSize}/${T.tipLine} ${T.font}`, "white-space:normal", "overflow-wrap:anywhere",
      "visibility:hidden",
    ].join(";");
    home.append(node);
    return node;
  }

  function place() {
    const tip = ensureNode();
    tip.textContent = owner.dataset.himindTip || "";
    const box = owner.getBoundingClientRect();
    const width = tip.offsetWidth;
    const height = tip.offsetHeight;
    const maxLeft = window.innerWidth - width - T.tipMargin;
    if (owner.dataset.himindTipSide === "left") {
      tip.style.transform = `translate(${Math.round(box.left - T.tipGap - width)}px, ${Math.round(box.top + (box.height - height) / 2)}px)`;
      tip.style.visibility = "visible";
      return;
    }
    const left = Math.max(T.tipMargin, Math.min(box.left + box.width / 2 - width / 2, maxLeft));
    let top = box.bottom + T.tipGap;
    if (top + height > window.innerHeight - T.tipMargin) top = box.top - T.tipGap - height;
    tip.style.transform = `translate(${Math.round(left)}px, ${Math.round(top)}px)`;
    tip.style.visibility = "visible";
  }

  function stillWanted() {
    return owner?.isConnected && (owner.matches(":hover") || owner.matches(":focus-visible"));
  }

  function hide() {
    window.clearTimeout(showTimer);
    window.clearInterval(watchTimer);
    window.removeEventListener("scroll", hide, true);
    owner = null;
    if (node) node.style.visibility = "hidden";
  }

  function show(target) {
    hide();
    owner = target;
    showTimer = window.setTimeout(() => {
      if (!stillWanted()) return hide();
      place();
      window.addEventListener("scroll", hide, { capture: true, passive: true });
      // 推特滚动或重绘时可能把按钮直接拿掉，不会再有「鼠标离开」，这里兜底收起。
      watchTimer = window.setInterval(() => {
        if (!stillWanted()) hide();
      }, 200);
    }, T.tipDelay);
  }

  function attach(target, home = null) {
    if (home) homes.set(target, home);
    target.addEventListener("pointerenter", () => show(target));
    target.addEventListener("pointerleave", hide);
    target.addEventListener("pointerdown", hide);
    target.addEventListener("focus", () => {
      if (target.matches(":focus-visible")) show(target);
    });
    target.addEventListener("blur", hide);
  }

  // 按钮状态变了：说明正开着就换字；鼠标还停在按钮上（比如刚点完），就重新出说明，让人看到结果。
  function refresh(target) {
    if (owner === target && node?.style.visibility === "visible") place();
    else if (owner !== target && target.isConnected && target.matches(":hover")) show(target);
  }

  globalThis.HimindTooltip = Object.freeze({ attach, refresh });
})();
