(() => {
  "use strict";

  // 窗口底部正中的一条深色提示。同一时间只显示最新一条，新的直接替换旧的（旧油猴脚本的习惯）。
  // 鼠标点得穿它：底部正中常压着推文的操作栏，挡住就点不了下一条（在真推特上试出来的）。
  // 可以带按钮（action：{ label, run }，或几个排成一串，比如 himind 没开时的「打开 himind」（待定 33）、
  // 自动保存存好了的「在 himind 里看」（公众号这条线第 05 张））：只有按钮点得到，鼠标停在按钮上、键盘选中它时提示不消失；
  // 点了提示收起，交给 run。带按钮的至少显示 toastActionLifetime，来得及点。
  // 「正在……」（waiting）不自己消失，等事情有了结果由下一条换掉。
  // 放进哪一层由说话的人给（toast 的 home）：不写的在网页最外层；小圆钮说的放进它自己那一层，网页的样式改不到。不能整页改一次：
  // 平台自己的按钮和小圆钮同在一页时，这个文件只装一份，改到小圆钮那一层，关了小圆钮的人存什么都看不到提示（哔哩哔哩首页，v0.4.782 修）。
  const T = globalThis.HimindVisualTokens;
  const NODE_ID = "himind-toast";
  const STYLE_ID = "himind-toast-style";
  const lifetimes = Object.freeze({
    success: T.toastSuccessLifetime,
    already: T.toastAlreadyLifetime,
    notLoaded: T.toastNotLoadedLifetime,
    failure: T.toastFailureLifetime,
    waiting: null,
  });
  let node = null;
  let dismissTimer = 0;

  // 按钮的悬停、键盘选中要用样式表才写得出（行内样式写不了 :hover、:focus-visible）；选择器带编号，比网页自己的规则具体
  function ensureStyle(home) {
    if ((home || document).getElementById(STYLE_ID)) return;
    const style = document.createElement("style");
    style.id = STYLE_ID;
    const button = `#${NODE_ID} button.himind-toast-action`;
    style.textContent = `
      ${button}{all:unset;box-sizing:border-box;pointer-events:auto;cursor:pointer;margin:${T.toastActionMargin};padding:${T.toastActionPadding};border-radius:${T.toastActionRadius};color:${T.toastActionText};font:${T.toastActionWeight} ${T.toastSize}/${T.toastLine} ${T.font};transition:background-color ${T.hoverDuration}}
      ${button} + button.himind-toast-action{margin-left:${T.toastActionBetween}}
      ${button}:hover{background-color:${T.toastActionHoverBackground}}
      ${button}:focus-visible{outline:${T.toastActionFocus};outline-offset:${T.toastActionFocusOffset}}
    `;
    (home || document.head || document.documentElement).append(style);
  }

  function ensureNode(home) {
    ensureStyle(home);
    const place = home || document.documentElement;
    if (node?.isConnected && node.parentNode === place) return node;
    node?.remove();
    node = document.createElement("div");
    node.id = NODE_ID;
    node.setAttribute("role", "status");
    node.setAttribute("aria-live", "polite");
    node.style.cssText = [
      "position:fixed", "left:50%", `bottom:${T.toastBottom}`, "transform:translateX(-50%)",
      `z-index:${T.overlayDepth}`, "box-sizing:border-box", `max-width:${T.toastMaxWidth}`, "width:max-content",
      `padding:${T.toastPadding}`, `border-radius:${T.toastRadius}`, `background:${T.toastBackground}`,
      `color:${T.toastText}`, `box-shadow:${T.toastShadow}`, `font:400 ${T.toastSize}/${T.toastLine} ${T.font}`,
      "overflow-wrap:anywhere", "opacity:0", "visibility:hidden", "pointer-events:none",
      `transition:opacity ${T.toastLeaveDuration}ms ease, visibility 0s linear ${T.toastLeaveDuration}ms`,
    ].join(";");
    place.append(node);
    return node;
  }

  function dismiss() {
    if (!node) return;
    node.style.opacity = "0";
    node.style.visibility = "hidden";
    node.style.transition = `opacity ${T.toastLeaveDuration}ms ease, visibility 0s linear ${T.toastLeaveDuration}ms`;
  }

  function schedule(lifetime) {
    window.clearTimeout(dismissTimer);
    if (lifetime) dismissTimer = window.setTimeout(dismiss, lifetime);
  }

  function actionButton({ label, run }, lifetime) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "himind-toast-action";
    button.textContent = String(label);
    const hold = () => window.clearTimeout(dismissTimer);
    const release = () => schedule(lifetime);
    button.addEventListener("mouseenter", hold);
    button.addEventListener("mouseleave", release);
    button.addEventListener("focus", hold);
    button.addEventListener("blur", release);
    button.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      dismiss();
      run();
    });
    return button;
  }

  function toast(message, kind = "success", action = null, home = null) {
    const box = ensureNode(home);
    const actions = action ? [].concat(action) : [];
    const base = kind in lifetimes ? lifetimes[kind] : lifetimes.success;
    const lifetime = base && actions.length ? Math.max(base, T.toastActionLifetime) : base;
    box.textContent = String(message || "");
    for (const one of actions) box.append(actionButton(one, lifetime));
    box.dataset.kind = kind;
    box.style.transition = "none";
    box.style.opacity = "1";
    box.style.visibility = "visible";
    schedule(lifetime);
  }

  globalThis.HimindToast = Object.freeze({ toast });
})();
