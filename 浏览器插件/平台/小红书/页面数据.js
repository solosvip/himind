(() => {
  "use strict";

  // 小红书笔记的页面数据（小红书这条线第 02 张）：装在页面自己那一层（MAIN），读小红书自己的笔记表
  // （window.__INITIAL_STATE__.note.noteDetailMap，按笔记编号存着笔记和已经加载的评论；点开的那一层、直接打开的笔记页都有）。
  // 插件那一层（笔记数据.js）要的时候当场答：它在 document 上发一个 himind-xhs-ask 事件（detail 是笔记编号），
  // 这里接着发一个 himind-xhs-note 事件（detail 是 JSON 字符串，没有这一篇是 "null"）。同一个页面里的事件是同步派发的，
  // 插件那边发完问话就拿到了，点保存那一刻读到的就是页面上现在有的（评论加载了几条就是几条）。
  // 只读不改、不另外去要。分享凭证（xsecToken）只交这一篇自己的：电脑上打开笔记要带着它，不然小红书说「当前笔记暂时无法浏览」、
  // 让扫码（2026-12-16 用户验收「查看原文」碰到），himind 拼原文链接用它；作者、评论人身上的不交。任何一步出错都答 "null"，绝不影响小红书本身。
  const ASK = "himind-xhs-ask";
  const ANSWER = "himind-xhs-note";

  // 小红书用 Vue：有的值包在一层 ref 里（{ _value, __v_isRef }），取里面那个
  const unref = (value) => (value && typeof value === "object" && value.__v_isRef ? value._value : value);

  function answer(id) {
    const map = unref(unref(window.__INITIAL_STATE__)?.note?.noteDetailMap);
    const entry = map && typeof map === "object" ? unref(map[id]) : null;
    const note = unref(entry?.note);
    if (!note || note.noteId !== id) return "null";
    const comments = unref(unref(entry.comments)?.list);
    // 只留这一篇自己的分享凭证（holder 是笔记本身的那一个）
    const drop = function (key, value) {
      return key === "xsecToken" && this !== note ? undefined : value;
    };
    return JSON.stringify({ note, comments: Array.isArray(comments) ? comments : [] }, drop);
  }

  document.addEventListener(ASK, (event) => {
    let detail = "null";
    try {
      const id = typeof event.detail === "string" ? event.detail : "";
      if (/^[0-9a-f]{24}$/.test(id)) detail = answer(id);
    } catch {
      detail = "null";
    }
    document.dispatchEvent(new CustomEvent(ANSWER, { detail }));
  });
})();
