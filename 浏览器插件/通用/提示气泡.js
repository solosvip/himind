(() => {
  "use strict";

  // 窗口底部正中的一条深色提示。同一时间只显示最新一条，新的直接替换旧的（旧油猴脚本的习惯）。
  // 鼠标点得穿它：底部正中常压着推文的操作栏，挡住就点不了下一条（在真推特上试出来的）。
  // 可以带按钮（action：{ label, run }，或几个排成一串，比如 himind 没开时的「打开 himind」（待定 33）、
  // 自动保存存好了的「在 himind 里看」（公众号这条线第 05 张））：只有按钮点得到，鼠标停在按钮上、键盘选中它时提示不消失；
  // 点了提示收起，交给 run。带按钮的至少显示 toastActionLifetime，来得及点。
  // 「正在……」（waiting）不自己消失，等事情有了结果由下一条换掉。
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
  // 提示条放进哪一层：默认网页最外层；普通网页放进小圆钮自己的那一层（mountIn），网页的样式改不到它
  let home = null;
  let dismissTimer = 0;

  // 按钮的悬停、键盘选中要用样式表才写得出（行内样式写不了 :hover、:focus-visible）；选择器带编号，比网页自己的规则具体
  function ensureStyle() {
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

  function ensureNode() {
    ensureStyle();
    if (node?.isConnected) return node;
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
    (home || document.documentElement).append(node);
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

  function toast(message, kind = "success", action = null) {
    const box = ensureNode();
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

  function mountIn(root) {
    home = root;
  }

  globalThis.HimindToast = Object.freeze({ mountIn, toast });
})();
