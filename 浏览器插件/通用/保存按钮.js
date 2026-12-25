(() => {
  "use strict";

  // 保存按钮长什么样：四种状态的图标、悬停说明、尺寸、两种摆法。不管保存流程，点了只回调 onActivate。
  // 摆法：默认放在推特那样的一排图标里（弹性布局的一项）；inline 是排在一行字里，当这一行的一项（公众号标题下面那一行；
  // 写 "share" 是短文、小绿书正文后面时间那一行，每项下边空得少；上下左右的数照微信那一行的排法定，见 视觉令牌.js，别的网站要用先在那里量过）；
  // tight 是放在一排只有图标高的图标里，圆底上下探出去、不把那一排撑高（小红书笔记底下那一排）。
  // cell 是新版推特（2026-12 起）那一排：每个图标占一个方格、格子挨着不留空，按钮也占一格（large 是详情页主推文的大格）。
  // dark 是黑底网页上的样子（白圆黑箭头）；caption 是像抖音那几项一样带一行字「保存」：below 字在图标下面（视频右边那一列），
  // after 字在图标右边（视频下面那一行），整项都能点（抖音这条线第 01 张）。
  // tonal 是 YouTube 那种灰圆钮（YouTube这条线第 02 张）：箭头圆放在一个有底色的圆里，指上去底色深一点；label 是圆下面那行字（Shorts 写「himind」），
  // 不写就没有字。圆多大、底色、字的样子由平台照旁边那一项现量了写在按钮的 --himind-… 上（YouTube 跟着窗口大小、深浅色换），没写用 视觉令牌.js 的 tonal…。
  // round 是放在一排胶囊里的圆钮（Reddit 帖子下面那一排，Reddit这条线第 01 张）：和那几颗胶囊一样高，不留边距，离旁边那一颗靠那一排自己的间距。
  // row 是哔哩哔哩视频下面那一排（哔哩哔哩这条线第 03 张）：图标右边带「保存」，和旁边几项一样大，指上去、存好了整项变蓝；
  // 贴在那一组的后面浮着、不占排版位置（网页看见那一组变宽会把别的项藏起来）。格子多高多宽、图标多大、字的样子由平台现量了写在
  // --himind-… 上；data-bare 是放不下字时只留图标。
  // cover 是盖在视频封面左上角的白圆（哔哩哔哩这条线第 04 张）：放进封面那一层，平时看不见，鼠标停在封面上、键盘走到时才出现；
  // 正在存、存过、没存上的一直看得见。
  // foot 是哔哩哔哩动态列表每一条底下那一排的第四格（哔哩哔哩这条线第 12 张）：线条图标右边带「保存」，和「转发、评论、点赞」一样大，指上去、存好了变蓝。
  // outline 是 Instagram 的线条图标（Instagram这条线第 05 张）：和赞、书签一样 24、线粗 2，浮在那一排上面、不占位置，在哪由平台现量了写在
  // --himind-left、--himind-top 上，颜色写在 --himind-ink 上；写 "column" 是整屏短视频右边那一列里的一项，占位置。
  // Instagram 的格子用 cover，存好了、没存上的颜色写在 --himind-saved、--himind-failed 上。
  // dot 是普通网页右下角那颗小圆钮（网页这条线第 02 张）：白圆带阴影，自己一颗、不跟着网页的哪一排；悬停说明出在它左边。
  // root 是按钮要放进的那一层（小圆钮自己的 shadow）：样式只放进那一层，不往网页里加。
  // 按钮放进别人组件的 shadow 里时（Reddit 那一排在帖子的 shadow 里），网页的样式表进不去：平台先用 adopt(那个 shadow) 把样式放进去，
  // all()、forId() 也连这些 shadow 里的一起找。
  // 外形沿用旧油猴按钮：黑圆白箭头 → 转圈 → 蓝圆白勾 / 红圆感叹号。
  const T = globalThis.HimindVisualTokens;
  const CLASS = "himind-save-button";
  // 插件加进网页的东西编号、类名都以 himind- 开头：存公众号原版时照这个认出来去掉（平台/公众号/整页.js）
  const STYLE_ID = "himind-save-button-style";
  const STATES = Object.freeze({
    default: "保存到 himind",
    loading: "正在保存",
    saved: "已保存，点按可重新抓取",
    failed: "保存失败，点按重试",
  });
  const CAPTION = "保存";
  let styleInstalled = false;
  // adopt 过的 shadow：按钮可能在这些里面
  const roots = new Set();

  // 选择器故意写得比网页自己的「某某 button」「某某 svg」这类规则更具体，免得被网页样式改掉边距和大小。
  const SELF = `button.${CLASS}[data-himind-id]`;

  function styleText() {
    return `
      ${SELF}{all:unset;box-sizing:border-box;flex:0 0 auto;align-self:center;display:flex;align-items:center;justify-content:center;width:${T.buttonBox};height:${T.buttonBox};margin:0 ${T.buttonOverhang} 0 ${T.buttonGap};padding:0;border:0;border-radius:9999px;background:transparent;cursor:pointer;transition:background-color ${T.hoverDuration};-webkit-tap-highlight-color:transparent}
      ${SELF}[data-size="large"]{width:${T.buttonBoxLarge};height:${T.buttonBoxLarge}}
      ${SELF}[data-place="inline"]{display:inline-flex;vertical-align:middle;margin:${T.inlineButtonRise} 0 ${T.inlineButtonFoot} ${T.inlineButtonLead}}
      ${SELF}[data-place="tight"]{margin-top:${T.tightRowRise};margin-bottom:${T.tightRowRise}}
      ${SELF}[data-place="inline"][data-line="share"]{margin-top:${T.inlineShareRise};margin-bottom:${T.inlineShareFoot}}
      ${SELF}[data-place="cell"]{width:${T.cellBox};height:${T.cellBox};margin:0}
      ${SELF}[data-place="cell"][data-size="large"]{width:${T.cellBoxLarge};height:${T.cellBoxLarge}}
      ${SELF}[data-place="round"]{width:${T.roundBox};height:${T.roundBox};margin:0}
      ${SELF}[data-place="dot"]{width:${T.dotBox};height:${T.dotBox};margin:0;background-color:${T.dotFill};box-shadow:${T.dotShadow};
        transition:box-shadow ${T.dotDuration},transform ${T.dotDuration}}
      ${SELF}:hover:not([data-state="loading"]){background-color:${T.buttonHoverBackground}}
      ${SELF}[data-place="dot"]:hover:not([data-state="loading"]){background-color:${T.dotFill};box-shadow:${T.dotShadowHover}}
      ${SELF}[data-place="dot"]:active{transform:scale(${T.dotPress})}
      ${SELF}:focus-visible{outline:2px solid ${T.buttonFocus};outline-offset:-2px}
      ${SELF}[data-state="loading"]{cursor:progress}
      ${SELF} svg{display:block;flex:none;width:${T.buttonIcon};height:${T.buttonIcon};margin:0;pointer-events:none}
      ${SELF}[data-size="large"] svg{width:${T.buttonIconLarge};height:${T.buttonIconLarge}}
      ${SELF}[data-place="dot"]:focus-visible{outline-offset:2px}
      ${SELF}[data-place="dot"] svg{width:${T.dotIcon};height:${T.dotIcon}}
      ${SELF}[data-place="cell"][data-size="large"] svg{width:${T.cellIconLarge};height:${T.cellIconLarge}}
      ${SELF}[data-state="loading"] svg{animation:himind-save-spin ${T.spinnerDuration} linear infinite}
      ${SELF}[data-caption]{width:auto;height:auto;margin:0;border-radius:0;color:${T.captionText};font:${T.captionFont};transition:opacity ${T.hoverDuration}}
      ${SELF}[data-caption]:hover:not([data-state="loading"]){background-color:transparent;opacity:${T.captionHoverOpacity}}
      ${SELF}[data-caption="below"]{flex-direction:column;width:${T.columnWidth};padding-top:${T.columnTop}}
      ${SELF}[data-caption="below"] svg{width:${T.columnIcon};height:${T.columnIcon};margin-bottom:${T.columnCaptionGap}}
      ${SELF}[data-caption="below"][data-compact]{padding-top:${T.columnCompactTop};font-size:${T.columnCompactCaption}}
      ${SELF}[data-caption="below"][data-compact] svg{width:${T.columnCompactIcon};height:${T.columnCompactIcon};margin-bottom:${T.columnCompactGap}}
      ${SELF}[data-caption="after"]{height:${T.rowHeight};margin-left:${T.rowLead};font-weight:${T.rowCaptionWeight}}
      ${SELF}[data-caption="after"] svg{width:${T.rowIcon};height:${T.rowIcon};margin:calc((${T.rowBox} - ${T.rowIcon}) / 2)}
      ${SELF} .himind-save-caption{display:block;white-space:nowrap;pointer-events:none}
      ${SELF}[data-place="tonal"]{flex-direction:column;justify-content:flex-start;width:auto;height:var(--himind-item-height,auto);
        margin:var(--himind-margin,0 0 0 ${T.tonalLead});border-radius:0}
      ${SELF}[data-place="tonal"]:hover:not([data-state="loading"]){background-color:transparent}
      ${SELF}[data-place="tonal"]:focus-visible{outline:none}
      ${SELF} .himind-save-disc{display:flex;flex:none;align-items:center;justify-content:center;pointer-events:none;
        width:var(--himind-box,${T.tonalBox});height:var(--himind-box,${T.tonalBox});border-radius:9999px;
        background-color:var(--himind-fill,${T.tonalFill});transition:background-color ${T.hoverDuration}}
      ${SELF}[data-place="tonal"]:hover:not([data-state="loading"]) .himind-save-disc{background-color:var(--himind-fill-hover,${T.tonalFillHover})}
      ${SELF}[data-place="tonal"]:focus-visible .himind-save-disc{outline:2px solid ${T.buttonFocus};outline-offset:2px}
      ${SELF}[data-place="tonal"] svg{width:${T.tonalIcon};height:${T.tonalIcon}}
      ${SELF}[data-place="tonal"] .himind-save-caption{margin-top:var(--himind-caption-gap,${T.tonalCaptionGap});
        font:var(--himind-caption-font,${T.tonalCaptionFont});color:var(--himind-caption-color,${T.tonalCaptionText})}
      ${SELF}[data-place="row"]{position:absolute;left:100%;top:var(--himind-top,0);justify-content:flex-start;width:var(--himind-width,${T.lineWidth});
        height:var(--himind-height,${T.lineHeight});margin:0;border-radius:0;color:${T.lineText};font:var(--himind-font,${T.lineFont});
        transition:color ${T.hoverDuration}}
      ${SELF}[data-place="row"]:hover:not([data-state="loading"]),
      ${SELF}[data-place="row"][data-state="saved"]{background-color:transparent;color:${T.lineActive}}
      ${SELF}[data-place="row"]:focus-visible{outline-color:${T.lineActive};outline-offset:2px;border-radius:6px}
      ${SELF}[data-place="row"] svg{width:var(--himind-icon,${T.lineIcon});height:var(--himind-icon,${T.lineIcon});
        margin:0 var(--himind-icon-gap,${T.lineIconGap}) 0 0}
      ${SELF}[data-place="row"][data-bare]{width:var(--himind-icon,${T.lineIcon})}
      ${SELF}[data-place="row"][data-bare] svg{margin:0}
      ${SELF}[data-place="row"][data-bare] .himind-save-caption{display:none}
      ${SELF}[data-place="cover"]{position:absolute;z-index:${T.coverDepth};top:${T.coverInset};left:${T.coverInset};width:${T.coverBox};
        height:${T.coverBox};margin:0;color:${T.coverMark};opacity:0;filter:drop-shadow(${T.coverShadow});transition:opacity ${T.hoverDuration}}
      :hover>${SELF}[data-place="cover"],${SELF}[data-place="cover"]:focus-visible,
      ${SELF}[data-place="cover"]:not([data-state="default"]){opacity:1}
      ${SELF}[data-place="cover"]:hover:not([data-state="loading"]){background-color:transparent}
      ${SELF}[data-place="cover"]:focus-visible{outline-color:${T.lineActive};outline-offset:0}
      ${SELF}[data-place="cover"] svg{width:${T.coverBox};height:${T.coverBox}}
      ${SELF}[data-place="cover"] .himind-save-base{fill:${T.coverFill};transition:fill ${T.hoverDuration}}
      ${SELF}[data-place="cover"]:hover .himind-save-base{fill:${T.coverFillHover}}
      ${SELF}[data-place="card"]{position:absolute;left:0;top:calc(100% + ${T.cardGap});flex-direction:column;justify-content:flex-start;
        width:${T.cardBox};height:${T.cardBox};margin:0;padding-top:${T.cardInset};border-radius:${T.cardRadius};background-color:${T.cardFill};
        color:${T.lineText};transition:color ${T.hoverDuration}}
      ${SELF}[data-place="card"][data-above]{top:auto;bottom:calc(100% + ${T.cardGap})}
      ${SELF}[data-place="card"]:hover:not([data-state="loading"]),
      ${SELF}[data-place="card"][data-state="saved"]{background-color:${T.cardFill};color:${T.lineActive}}
      ${SELF}[data-place="card"]:focus-visible{outline-color:${T.lineActive}}
      ${SELF}[data-place="card"] svg{width:${T.cardIcon};height:${T.cardIcon}}
      ${SELF}[data-place="card"] .himind-save-caption{margin-top:${T.cardCaptionGap};color:${T.cardCaption};
        font-size:${T.cardTextSize};line-height:${T.cardTextLine};transition:color ${T.hoverDuration}}
      ${SELF}[data-place="card"]:hover:not([data-state="loading"]) .himind-save-caption,
      ${SELF}[data-place="card"][data-state="saved"] .himind-save-caption{color:inherit}
      ${SELF}[data-place="foot"]{justify-content:flex-start;width:${T.footWidth};height:${T.footHeight};margin:0;border-radius:0;color:${T.lineText};
        font-size:${T.footTextSize};line-height:1;transition:color ${T.hoverDuration}}
      ${SELF}[data-place="foot"]:hover:not([data-state="loading"]),
      ${SELF}[data-place="foot"][data-state="saved"]{background-color:transparent;color:${T.lineActive}}
      ${SELF}[data-place="foot"]:focus-visible{outline-color:${T.lineActive};outline-offset:-8px;border-radius:14px}
      ${SELF}[data-place="foot"] svg{width:${T.footIcon};height:${T.footIcon};margin-right:${T.footIconGap}}
      ${SELF}[data-place="outline"]{position:absolute;left:var(--himind-left,0);top:var(--himind-top,0);width:${T.insIconSize}px;height:${T.insIconSize}px;
        margin:0;color:var(--himind-ink,${T.insInk});transition:color ${T.hoverDuration}}
      ${SELF}[data-place="outline"][data-line="column"]{position:relative;left:auto;top:auto}
      ${SELF}[data-place="outline"]::before{content:"";position:absolute;inset:${T.insReach};border-radius:9999px}
      ${SELF}[data-place="outline"]:hover:not([data-state="loading"]){background-color:transparent;color:var(--himind-ink-soft,${T.insInkSoft})}
      ${SELF}[data-place="outline"]:focus-visible{outline-color:${T.insSaved};outline-offset:4px}
      ${SELF}[data-place="outline"] svg{width:${T.insIconSize}px;height:${T.insIconSize}px}
      ${SELF}[data-place="outline"][data-fresh] svg{animation:himind-save-pop ${T.insPop}}
      @media (prefers-reduced-motion:reduce){${SELF}[data-place="outline"][data-fresh] svg{animation:none}}
      @keyframes himind-save-pop{from{transform:scale(.6);opacity:.2}}
      @keyframes himind-save-spin{to{transform:rotate(360deg)}}
    `;
  }

  function makeStyle() {
    const style = document.createElement("style");
    style.id = STYLE_ID;
    style.textContent = styleText();
    return style;
  }

  function installStyle() {
    if (styleInstalled) return;
    styleInstalled = true;
    (document.head || document.documentElement).append(makeStyle());
  }

  /** 按钮要放进这个 shadow：把样式放进去一份（放过的不再放；别人重画掉了的再放），以后 all()、forId() 也找这里面的 */
  function adopt(root) {
    roots.add(root);
    if (!root.getElementById(STYLE_ID)) root.append(makeStyle());
  }

  /** 页面上和 adopt 过的 shadow 里合起来找；宿主已经不在页面上的 shadow 不再找 */
  function find(selector) {
    const found = [...document.querySelectorAll(selector)];
    for (const root of roots) {
      if (!root.host?.isConnected) roots.delete(root);
      else found.push(...root.querySelectorAll(selector));
    }
    return found;
  }

  /** 哔哩哔哩的图标：存好了是哔哩哔哩的蓝，没存上是插件的红。row 是视频下面那一排：实心圆和投币一样大（28 的格子里直径 23），平常跟着字色走
   *  （指上去一起变蓝）；cover 是封面上的：白圆深箭头，转圈在白圆里面；card 是动态、专栏页那一列的，foot 是动态列表那一排的：平时、转圈都是细线条 */
  function biliIcon(state, place) {
    const cover = place === "cover";
    const thin = place === "card" || place === "foot";
    const open = `<svg viewBox="${place === "row" ? "-0.174 -0.174 24.348 24.348" : "0 0 24 24"}" aria-hidden="true">`;
    const stroke = (d, width, color = T.badgeMark) =>
      `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
    const disc = (fill) => `<circle cx="12" cy="12" r="10" ${fill}/>`;
    const base = 'class="himind-save-base"';
    if (state === "loading" && cover) {
      return `${open}${disc(base)}<circle cx="12" cy="12" r="6.6" fill="none" stroke="${T.coverSpinnerTrack}" stroke-width="2.2"/>`
        + `${stroke("M12 5.4a6.6 6.6 0 0 1 6.6 6.6", 2.2, "currentColor")}</svg>`;
    }
    if (state === "loading" && thin) {
      return `${open}<circle cx="12" cy="12" r="9.25" fill="none" stroke="${T.lineSpinnerTrack}" stroke-width="1.5"/>`
        + `${stroke("M12 2.75a9.25 9.25 0 0 1 9.25 9.25", 1.5, T.lineSpinnerArc)}</svg>`;
    }
    if (state === "loading") {
      return `${open}<circle cx="12" cy="12" r="8.9" fill="none" stroke="${T.lineSpinnerTrack}" stroke-width="2.2"/>`
        + `<path d="M12 3.1a8.9 8.9 0 0 1 8.9 8.9" fill="none" stroke="${T.lineSpinnerArc}" stroke-width="2.2" stroke-linecap="round"/></svg>`;
    }
    if (state === "saved") return `${open}${disc(`style="fill:var(--himind-saved,${T.lineActive})"`)}${stroke("M8.5 12.2l2.1 2.1 4.9-4.9", 2)}</svg>`;
    if (state === "failed") {
      return `${open}${disc(`style="fill:var(--himind-failed,${T.badgeFailed})"`)}${stroke("M12 7.3v5.6", 2.2)}`
        + `<circle cx="12" cy="16.4" r="1.25" fill="${T.badgeMark}"/></svg>`;
    }
    if (thin) {
      return `${open}<circle cx="12" cy="12" r="9.25" fill="none" stroke="currentColor" stroke-width="1.5"/>`
        + `${stroke("M12 7.95v6.1M8.9 12.95 12 16.05l3.1-3.1", 1.5, "currentColor")}</svg>`;
    }
    const arrow = "M12 7.2v6.1M8.9 12.2 12 15.3l3.1-3.1";
    return `${open}${cover ? disc(base) + stroke(arrow, 1.9, "currentColor") : disc('fill="currentColor"') + stroke(arrow, 1.9)}</svg>`;
  }

  /** Instagram 的线条图标：平时、转圈跟着图标的颜色走，存好了蓝圆白勾，没存上红圆感叹号 */
  function insIcon(state) {
    const open = '<svg viewBox="0 0 24 24" aria-hidden="true">';
    const stroke = (d, width, color = "currentColor") =>
      `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
    const disc = (fill) => `<circle cx="12" cy="12" r="11" fill="${fill}"/>`;
    if (state === "loading") {
      return `${open}<circle cx="12" cy="12" r="10" fill="none" stroke="currentColor" stroke-opacity="${T.insTrack}" stroke-width="2"/>`
        + `${stroke("M12 2a10 10 0 0 1 10 10", 2)}</svg>`;
    }
    if (state === "saved") return `${open}${disc(T.insSaved)}${stroke("M7.9 12.4l2.7 2.7 5.5-5.7", 2.2, T.badgeMark)}</svg>`;
    if (state === "failed") {
      return `${open}${disc(T.insFailed)}${stroke("M12 6.8v6.2", 2.3, T.badgeMark)}<circle cx="12" cy="16.8" r="1.35" fill="${T.badgeMark}"/></svg>`;
    }
    return `${open}<circle cx="12" cy="12" r="10" fill="none" stroke="currentColor" stroke-width="2"/>`
      + `${stroke("M12 7.2v8.8M8.3 12.5 12 16.2l3.7-3.7", 2)}</svg>`;
  }

  /** dark：黑底网页上的样子，默认那一态换成白圆黑箭头、转圈换成白的；存好了、没存上和别处一样 */
  function icon(state, dark = false) {
    const open = '<svg viewBox="0 0 24 24" aria-hidden="true">';
    if (dark && state === "loading") {
      return `${open}<circle cx="12" cy="12" r="9" fill="none" stroke="${T.darkSpinnerTrack}" stroke-width="2.5"/>`
        + `<path d="M12 3a9 9 0 0 1 9 9" fill="none" stroke="${T.darkSpinnerArc}" stroke-width="2.5" stroke-linecap="round"/></svg>`;
    }
    if (dark && state !== "saved" && state !== "failed") {
      return `${open}<circle cx="12" cy="12" r="10" fill="${T.darkBadgeDefault}"/>`
        + `<path d="M12 7.2v6.1M8.9 12.2 12 15.3l3.1-3.1" fill="none" stroke="${T.darkBadgeMark}" stroke-width="1.9"`
        + ' stroke-linecap="round" stroke-linejoin="round"/></svg>';
    }
    if (state === "saved") {
      return `${open}<circle cx="12" cy="12" r="10" fill="${T.badgeSaved}"/><path d="M8.5 12.2l2.1 2.1 4.9-4.9" fill="none" stroke="${T.badgeMark}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
    }
    if (state === "failed") {
      return `${open}<circle cx="12" cy="12" r="10" fill="${T.badgeFailed}"/><path d="M12 7.3v5.6" fill="none" stroke="${T.badgeMark}" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="16.4" r="1.25" fill="${T.badgeMark}"/></svg>`;
    }
    if (state === "loading") {
      return `${open}<circle cx="12" cy="12" r="9" fill="none" stroke="${T.spinnerTrack}" stroke-width="2.5"/><path d="M12 3a9 9 0 0 1 9 9" fill="none" stroke="${T.spinnerArc}" stroke-width="2.5" stroke-linecap="round"/></svg>`;
    }
    return `${open}<circle cx="12" cy="12" r="10" fill="${T.badgeDefault}"/><path d="M12 7.2v6.1M8.9 12.2 12 15.3l3.1-3.1" fill="none" stroke="${T.badgeMark}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  }

  /** 照状态、深浅画里面：灰圆钮的箭头圆放在 .himind-save-disc 里；带字的（抖音的「保存」、Shorts 的 label）字在后面 */
  function render(button) {
    const { place, state, tone } = button.dataset;
    const mark = place === "outline" ? insIcon(state)
      : ["row", "cover", "card", "foot"].includes(place) ? biliIcon(state, place) : icon(state, tone === "dark");
    const words = button.dataset.label ?? (button.dataset.caption ? CAPTION : "");
    const caption = document.createElement("span");
    caption.className = "himind-save-caption";
    caption.textContent = words;
    button.innerHTML = (place === "tonal" ? `<span class="himind-save-disc">${mark}</span>` : mark) + (words ? caption.outerHTML : "");
  }

  function setState(button, state) {
    const next = STATES[state] ? state : "default";
    if (button.dataset.state === next) return;
    // 刚存好、刚没存上的弹一下；一打开就存过的不弹
    button.toggleAttribute("data-fresh", button.dataset.state === "loading" && next !== "default");
    button.dataset.state = next;
    button.setAttribute("aria-label", STATES[next]);
    button.setAttribute("aria-busy", String(next === "loading"));
    button.dataset.himindTip = STATES[next];
    render(button);
    globalThis.HimindTooltip.refresh(button);
  }

  /** 网页换了深浅色（YouTube 能在设置里换）：箭头圆跟着换 */
  function setTone(button, dark) {
    if ((button.dataset.tone === "dark") === dark) return;
    if (dark) button.dataset.tone = "dark";
    else delete button.dataset.tone;
    render(button);
  }

  // 只拦住自己的点击，不让推特把这次点击当成「打开这条推文」；推特自己的按钮不受影响。
  function stop(event) {
    event.stopPropagation();
  }

  function create(id, { large = false, inline = false, tight = false, cell = false, tonal = false, round = false, dot = false, row = false,
    cover = false, card = false, foot = false, outline = false, root = null, label = null, dark = false, caption = null, onActivate }) {
    if (root) adopt(root);
    else installStyle();
    const button = document.createElement("button");
    button.type = "button";
    button.className = CLASS;
    button.dataset.himindId = String(id);
    if (large) button.dataset.size = "large";
    if (inline) button.dataset.place = "inline";
    else if (tight) button.dataset.place = "tight";
    else if (cell) button.dataset.place = "cell";
    else if (tonal) button.dataset.place = "tonal";
    else if (round) button.dataset.place = "round";
    else if (dot) button.dataset.place = "dot";
    else if (row) button.dataset.place = "row";
    else if (cover) button.dataset.place = "cover";
    else if (card) button.dataset.place = "card";
    else if (foot) button.dataset.place = "foot";
    else if (outline) button.dataset.place = "outline";
    if (row || card || foot) button.dataset.label = CAPTION;
    if (dot) {
      button.dataset.himindTipSide = "left";
      // 点它不把网页里正打着的字、选中的字弄没
      button.addEventListener("mousedown", (event) => event.preventDefault());
    }
    if (tonal && label) button.dataset.label = label;
    if (inline === "share") button.dataset.line = "share";
    if (outline === "column") button.dataset.line = "column";
    if (dark) button.dataset.tone = "dark";
    if (caption === "below" || caption === "after") button.dataset.caption = caption;
    button.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      onActivate(button);
    }, true);
    // 中键：按钮在链接里面时（封面上的）也别打开那个链接
    button.addEventListener("auxclick", (event) => {
      event.preventDefault();
      stop(event);
    }, true);
    // 回车、空格只给按钮自己用，别让推特的快捷键接着处理。
    button.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") stop(event);
    });
    globalThis.HimindTooltip.attach(button, root);
    setState(button, "default");
    return button;
  }

  function forId(id) {
    return find(`.${CLASS}[data-himind-id="${CSS.escape(String(id))}"]`);
  }

  function within(root) {
    return root.querySelectorAll(`.${CLASS}`);
  }

  function childOf(parent) {
    return parent.querySelector(`:scope > .${CLASS}`);
  }

  function all() {
    return find(`.${CLASS}`);
  }

  globalThis.HimindSaveButton = Object.freeze({ adopt, all, childOf, create, forId, setState, setTone, within });
})();
