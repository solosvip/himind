(() => {
  "use strict";

  // 右键小圆钮出来的小菜单（网页这条线第 04 张）：只有一项「在『某网站』上不再显示」。装在小圆钮自己那一层里，出在它左边、上下对齐。
  // 点一项、点别处、按 Esc、滚动、切走，都收起。
  const T = globalThis.HimindVisualTokens;
  const CSS_TEXT = `
    .menu{all:initial;position:fixed;box-sizing:border-box;padding:${T.menuPadding};border-radius:${T.menuRadius};
      background:${T.dotFill};box-shadow:${T.menuShadow}}
    .menu button{all:unset;box-sizing:border-box;display:block;height:${T.menuItemHeight};padding:0 ${T.menuItemPadding};border-radius:${T.menuItemRadius};
      max-width:${T.menuMaxWidth};overflow:hidden;text-overflow:ellipsis;white-space:nowrap;cursor:default;
      font:${T.menuFont};line-height:${T.menuItemHeight};color:${T.menuText}}
    .menu button:hover,.menu button:focus-visible{background:${T.menuHover}}
  `;
  let open = null;

  function close() {
    if (!open) return;
    const { menu, back, off } = open;
    open = null;
    off.abort();
    menu.remove();
    if (back?.isConnected) back.focus({ preventScroll: true });
  }

  /** root 是小圆钮那一层，anchor 是小圆钮；byKey 是用键盘叫出来的，收起时焦点还给小圆钮 */
  function show({ root, anchor, label, run, byKey = false }) {
    close();
    if (!root.getElementById("himind-menu-style")) {
      const style = document.createElement("style");
      style.id = "himind-menu-style";
      style.textContent = CSS_TEXT;
      root.append(style);
    }
    const menu = document.createElement("div");
    menu.className = "menu";
    menu.setAttribute("role", "menu");
    const item = document.createElement("button");
    item.type = "button";
    item.setAttribute("role", "menuitem");
    item.textContent = label;
    menu.append(item);
    root.append(menu);
    const box = anchor.getBoundingClientRect();
    menu.style.left = `${Math.round(box.left - T.menuGap - menu.offsetWidth)}px`;
    menu.style.top = `${Math.round(box.top + (box.height - menu.offsetHeight) / 2)}px`;

    const off = new AbortController();
    const listen = { signal: off.signal, capture: true };
    open = { menu, back: byKey ? anchor : null, off };
    item.addEventListener("click", (event) => {
      event.stopPropagation();
      open.back = null;
      close();
      run();
    }, listen);
    // 网页那边看到的都是 himind-dot 这个标签，点在菜单里还是外面要看事件在自己这一层里的路
    root.addEventListener("pointerdown", (event) => menu.contains(event.target) || close(), listen);
    window.addEventListener("pointerdown", (event) => event.target === root.host || close(), listen);
    window.addEventListener("scroll", close, { ...listen, passive: true });
    window.addEventListener("resize", close, listen);
    window.addEventListener("blur", close, listen);
    window.addEventListener("keydown", (event) => {
      if (event.key === "Tab") return close();
      if (event.key !== "Escape") return;
      event.preventDefault();
      event.stopImmediatePropagation();
      close();
    }, listen);
    if (byKey) item.focus({ preventScroll: true });
  }

  globalThis.HimindDotMenu = Object.freeze({ close, show });
})();
