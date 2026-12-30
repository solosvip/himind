(() => {
  "use strict";

  // 各平台共用的保存流程：点按钮 → 平台打包 → 交给后台转给本机 himind → 按结果变图标、出提示；
  // 按钮出现时批量问 himind 哪些已经存过；一个标签页存好，别的标签页同一条也立刻变蓝勾。
  // 一条收藏可能包含页面上好几条内容（推特：整个对话），所以状态按「收藏」记，不按按钮记。
  // 平台要提供：
  //   source       平台名；
  //   keyOf(编号)   这条内容属于哪条收藏（还不知道就返回它自己）；
  //   prepare(编号, 动作)  返回 { key, memberIds, payload, savedText, updatedText } 就发送（要等的可以返回一个 Promise，等的时候按钮转圈）；
  //                       返回 { problem: "给用户看的话" } 就只提示、不发送；
  //                       还带着 follow(himind 里的编号) 的，这一回收下、更新了以后接着做完它才算好（普通网页的原版，网页这条线第 03 张），
  //                       按钮一直转圈，只出一条提示；它回 null 是做成了，回一句话是没做成（正文已经存下，照样是蓝勾）；
  //   view          可选，手动存好了提示里也带「在 himind 里看」（普通网页，网页这条线第 02 张）；
  //   root          可选，提示条放进哪一层（普通网页的小圆钮：它自己那一层）；不写在网页最外层；
  //   pageUrl()     可选，问「存过没有」时带上的这一页的地址（剥掉登录凭据；公众号用它划掉手机发来的名单）。
// himind 没开（连不上）时，提示条带一个「打开 himind」（待定 33）：点了打开 himind 应用（himind://open），
// 按钮转圈等它起来（最多 30 秒，隔一秒问一回），起来了自动再存一次，不用用户再点；等不到就再说一回、还能再点。
// 自动保存（公众号这条线第 05 张）：平台放好按钮后调 autoSave(按钮)；himind 设置里这个来源开着自动保存，就当场存一次
// （推文只存收件箱里等着的那一条，第 17 张），
// 先提示「正在保存」，存好了（存过的、从废纸篓放回的也是）的提示带「在 himind 里看」，没存上的带「重试」。
// 这一回存进来的（新存下、从废纸篓放回）还带「撤销」（第 06 张）：拿收件时 himind 回的凭证请它把这一篇移进废纸篓，按钮变回没存的样子。
// 开没开问插件后台（它问 himind；himind 没开时照上回记下的）。「在 himind 里看」打开 himind://open?source=…&item=…，
// himind 把窗口拿到前面、打开这一条（item 是收件时 himind 回的这一条的编号，没回就不放这个按钮）。
// 一个标签页里一篇只自动存一次：记在这个标签页的 sessionStorage 里，刷新不再存；换个标签页打开会再存，存过的说「此前已保存」。
  const protocol = globalThis.HimindProtocol;
  const Button = globalThis.HimindSaveButton;
  const CHECK_BATCH_SIZE = 20;
  const CHECK_DELAY_MS = 180;
  // 点「打开 himind」以后等它起来：隔多久问一回、最多等多久（应用冷启动加后台起来，平常几秒）。
  // 按时间算不按回数：后台卡住时一回要等满插件后台的 10 秒才算没连上，按回数会等好几分钟
  const RECONNECT = Object.freeze({ every: 1000, within: 30000 });
  // 问「存过没有」没连上（himind 正在换新版、没开）：隔这么久再问，一共这几回；himind 一直没开时不会一直问（待定 221）
  const RECHECK = Object.freeze([2000, 5000, 15000, 30000, 60000]);
  const OPEN_URL = "himind://open";
  const AUTO_SAVED = "himind-auto-saved:"; // sessionStorage 里的记号：后面接来源和收藏编号
  const TEXT = Object.freeze({
    already: "此前已保存",
    restored: "已从废纸篓放回",
    offline: "无法连接 himind",
    open: "打开 himind",
    opening: "正在打开 himind",
    saving: "正在保存",
    retry: "重试",
    view: "在 himind 里看",
    undo: "撤销",
    undone: "已撤销，移到了 himind 的废纸篓",
    undoOffline: "无法连接 himind，未能撤销",
    stillOffline: "仍无法连接 himind",
    stale: "插件已更新，请刷新页面后重试",
    rejected: "himind 未能保存此内容",
    broken: "插件出错，请刷新页面后重试；如仍无法使用，请联系开发者",
  });

  // 打开 himind 应用：系统把 himind:// 交给它（没开着的先开起来）。Chrome 第一次会问一声要不要打开
  function openHimind(url = OPEN_URL) {
    const link = document.createElement("a");
    link.href = url;
    link.click();
  }

  const pause = (ms) => new Promise((resolve) => window.setTimeout(resolve, ms));

  // 插件更新或重新加载后，旧页面里的这段代码就和插件断开了，chrome.runtime 不再可用。
  function send(message) {
    return new Promise((resolve) => {
      try {
        if (!chrome.runtime?.id) return resolve({ kind: "stale" });
        chrome.runtime.sendMessage(message, (result) => {
          if (chrome.runtime.lastError) resolve({ kind: "connection" });
          else resolve(result || { kind: "connection" });
        });
      } catch {
        resolve({ kind: "stale" });
      }
    });
  }

  function create({ source, keyOf, prepare, pageUrl = null, view: showsView = false, root = null, reconnect = RECONNECT, recheck = RECHECK }) {
    const toast = (message, kind, action) => globalThis.HimindToast.toast(message, kind, action, root);
    const saved = new Set(); // 已存的收藏编号，以及 himind 说存过的内容编号。
    const failed = new Set(); // 收藏编号。
    const inflight = new Set(); // 收藏编号。
    const asked = new Set(); // 这次打开页面后已经问过 himind 的编号。
    const undone = new Map(); // 编号 → 撤销过几回。
    const pendingChecks = new Set();
    let checkTimer = 0;
    let misses = 0; // 接连几回没连上
    let channel = null;
    try {
      channel = new BroadcastChannel(`himind-save:${source}`);
      channel.onmessage = (event) => {
        if (!Array.isArray(event.data?.ids)) return;
        if (event.data.type === "saved") markSaved(event.data.ids.map(String), false);
        if (event.data.type === "unsaved") markUnsaved(event.data.ids.map(String), false);
      };
    } catch {
      channel = null;
    }

    function stateOf(id) {
      const key = keyOf(id);
      if (inflight.has(key)) return "loading";
      if (saved.has(id) || saved.has(key)) return "saved";
      if (failed.has(key)) return "failed";
      return "default";
    }

    // 一页里可能有两个来源的按钮轮着出现（GitHub 的项目主页和它的议题页）：只管自己做的，别把对方存过的画回没存
    const mine = () => [...Button.all()].filter((button) => button.dataset.himindSource === source);

    function paintAll() {
      mine().forEach((button) => Button.setState(button, stateOf(button.dataset.himindId)));
    }

    function markSaved(ids, broadcast) {
      ids.forEach((id) => {
        saved.add(id);
        failed.delete(id);
        pendingChecks.delete(id);
      });
      paintAll();
      if (broadcast) channel?.postMessage({ type: "saved", ids });
    }

    // 撤销了：别的标签页同一篇也变回没存的样子
    function markUnsaved(ids, broadcast) {
      ids.forEach((id) => {
        saved.delete(id);
        undone.set(id, (undone.get(id) || 0) + 1);
      });
      paintAll();
      if (broadcast) channel?.postMessage({ type: "unsaved", ids });
    }

    // auto：自动保存发起的。总是「保存」（已存过的 himind 回「此前已保存」，不当成重新抓取），先说「正在保存」，没存上带「重试」
    async function activate(button, { auto = false } = {}) {
      const id = button.dataset.himindId;
      const early = keyOf(id);
      if (!id || inflight.has(early)) return;
      const action = !auto && stateOf(id) === "saved" ? "refresh" : "save";
      let prepared;
      // 平台要等一会儿才准备好的（YouTube 等播放器把字幕要回来，YouTube这条线第 04 张）：等的时候按钮就转圈、同一条不让再点
      inflight.add(early);
      paintAll();
      try {
        prepared = await prepare(id, action);
      } catch {
        prepared = { problem: TEXT.broken, failure: true };
      } finally {
        inflight.delete(early);
      }
      if (prepared.problem) {
        paintAll();
        toast(prepared.problem, prepared.failure ? "failure" : "notLoaded");
        return;
      }
      const key = String(prepared.key);
      const members = [key, ...(prepared.memberIds || []).map(String)];
      inflight.add(key);
      paintAll();
      if (auto) toast(TEXT.saving, "waiting");
      const result = await send({ type: "himind:collect", payload: prepared.payload });
      const status = result.kind === "ok" ? result.data?.status : null;
      if (result.kind === "ok") askNow();
      const lacking = [protocol.COLLECT_STATUS.accepted, protocol.COLLECT_STATUS.updated].includes(status)
        ? await follow(prepared, result.data?.item_id) : null;
      inflight.delete(key);
      const view = auto || showsView ? viewAction(result.data?.item_id) : null;
      const fresh = auto ? buttons(view, undoAction(result.data?.undo, key, members)) : view;
      if (status === protocol.COLLECT_STATUS.accepted) {
        markSaved(members, true);
        toast(lacking || prepared.savedText, lacking ? "notLoaded" : "success", fresh);
      } else if (status === protocol.COLLECT_STATUS.alreadyCollected) {
        markSaved(members, true);
        toast(TEXT.already, "already", view);
      } else if (status === protocol.COLLECT_STATUS.updated) {
        markSaved(members, true);
        toast(lacking || prepared.updatedText, lacking ? "notLoaded" : "success", view);
      } else if (status === protocol.COLLECT_STATUS.restored) {
        markSaved(members, true);
        toast(TEXT.restored, "success", fresh);
      } else if (result.kind === "stale") {
        paintAll();
        toast(TEXT.stale, "failure");
      } else {
        // 重新抓取失败时，这条在 himind 里仍是存好的，保持蓝勾。
        if (action !== "refresh") failed.add(key);
        paintAll();
        const why = String(result.error || result.data?.error || TEXT.rejected);
        if (result.kind === "connection") offline(button, key, TEXT.offline);
        else if (auto) toast(why, "failure", { label: TEXT.retry, run: () => activate(button, { auto: true }) });
        else toast(why, "failure");
      }
    }

    // 收下以后接着做的（prepared.follow）：做成了、没有这一步的是 null；出错也不耽误正文已经存下
    async function follow(prepared, item) {
      if (!prepared.follow) return null;
      try {
        return await prepared.follow(item);
      } catch {
        return TEXT.broken;
      }
    }

    // 提示上的几个按钮：没有的不放，一个都没有是 null
    function buttons(...list) {
      const kept = list.filter(Boolean);
      return kept.length ? kept : null;
    }

    // 「在 himind 里看」：himind 回了这一条的编号才有
    function viewAction(item) {
      if (!Number.isSafeInteger(item) || item <= 0) return null;
      return { label: TEXT.view, run: () => openHimind(`${OPEN_URL}?source=${encodeURIComponent(source)}&item=${item}`) };
    }

    // 「撤销」：himind 回了凭证才有（这一回存进来的才回）
    function undoAction(token, key, members) {
      if (typeof token !== "string" || !token) return null;
      return { label: TEXT.undo, run: () => undoSave(token, key, members) };
    }

    // 拿凭证请 himind 把这一篇移进废纸篓；撤的时候按钮转圈，撤好了变回没存的样子（再点就是重新存）
    async function undoSave(token, key, members) {
      if (inflight.has(key)) return;
      inflight.add(key);
      paintAll();
      const result = await send({ type: "himind:uncollect", payload: protocol.makeUncollect({ source, undo: token }) });
      inflight.delete(key);
      if (result.kind === "ok") {
        markUnsaved(members, true);
        toast(TEXT.undone, "success");
        return;
      }
      paintAll();
      if (result.kind === "stale") toast(TEXT.stale, "failure");
      else if (result.kind === "connection") toast(TEXT.undoOffline, "failure");
      else toast(String(result.error || TEXT.rejected), "failure");
    }

    function offline(button, key, message) {
      toast(message, "failure", { label: TEXT.open, run: () => openAndRetry(button, key) });
    }

    // 点了「打开 himind」：打开它，按钮转圈等它连得上，连上了把这一条再存一次
    async function openAndRetry(button, key) {
      if (inflight.has(key)) return;
      openHimind();
      inflight.add(key);
      paintAll();
      toast(TEXT.opening, "waiting");
      let online = false;
      const deadline = Date.now() + reconnect.within;
      while (!online && Date.now() < deadline) {
        await pause(reconnect.every);
        const result = await send({ type: "himind:collected", payload: protocol.makeCollectedQuery({ source, ids: [key] }) });
        online = result.kind === "ok";
      }
      inflight.delete(key);
      if (!online) {
        paintAll();
        offline(button, key, TEXT.stillOffline);
        return;
      }
      await activate(button);
    }

    async function flushChecks() {
      checkTimer = 0;
      const ids = [...pendingChecks].slice(0, CHECK_BATCH_SIZE);
      ids.forEach((id) => pendingChecks.delete(id));
      if (!ids.length) return;
      const before = new Map(ids.map((id) => [id, undone.get(id)]));
      const result = await send({
        type: "himind:collected",
        payload: protocol.makeCollectedQuery({ source, ids, pageUrl: pageUrl?.() }),
      });
      if (result.kind === "connection") {
        // 没问到：放回去，过一会儿连同这当中新来的一起问
        ids.forEach((id) => saved.has(id) || pendingChecks.add(id));
        if (!checkTimer && misses < recheck.length) checkTimer = window.setTimeout(flushChecks, recheck[misses]);
        misses += 1;
        return;
      }
      misses = 0;
      if (result.kind === "ok") {
        // 问的时候还存着、回话之前撤销了的：这一句说的是撤销以前，不算
        const found = (result.data?.collected_ids || []).map(String).filter((id) => undone.get(id) === before.get(id));
        if (found.length) markSaved(found, false);
      }
      if (pendingChecks.size) scheduleChecks();
    }

    function scheduleChecks() {
      if (!checkTimer) checkTimer = window.setTimeout(flushChecks, CHECK_DELAY_MS);
    }

    // 又连得上了、用户回到这个标签页：没问到的不等了，马上问
    function askNow() {
      if (!misses) return;
      misses = 0;
      window.clearTimeout(checkTimer);
      checkTimer = 0;
      if (pendingChecks.size) scheduleChecks();
    }

    // 内容本身和它所属的收藏都问一下：收藏存过，对话里后来才加载的评论也算存过。
    function check(id) {
      for (const candidate of new Set([id, keyOf(id)])) {
        if (saved.has(candidate) || asked.has(candidate)) continue;
        asked.add(candidate);
        pendingChecks.add(candidate);
      }
      if (pendingChecks.size) scheduleChecks();
    }

    // himind 晚于网页打开时，回到这个标签页再问一次，已存过的补上蓝勾。
    document.addEventListener("visibilitychange", () => {
      if (document.visibilityState !== "visible") return;
      mine().forEach((button) => {
        if (button.dataset.state !== "default") return;
        const id = button.dataset.himindId;
        asked.delete(id);
        asked.delete(keyOf(id));
        check(id);
      });
      askNow();
    });

    function autoSavedHere(key) {
      try {
        return sessionStorage.getItem(AUTO_SAVED + source + ":" + key) !== null;
      } catch {
        return false; // 网页不让用 sessionStorage：当没存过，最多换个标签页再存一回
      }
    }

    function markAutoSaved(key) {
      try {
        sessionStorage.setItem(AUTO_SAVED + source + ":" + key, "1");
      } catch {
        // 同上
      }
    }

    // 开着自动保存、这个标签页里这一篇还没自动存过，就存一次（不论存没存上都记下，刷新不再存；没存上的点提示里的按钮再来）
    async function autoSave(button) {
      const key = keyOf(button.dataset.himindId);
      if (autoSavedHere(key)) return;
      // member：这个按钮自己那一条的编号（推文要问它在不在收件箱里，手机发来的可能是串里的一条回复）
      const result = await send({ type: "himind:autoSave", payload: { source, member: button.dataset.himindId } });
      if (result?.on !== true || autoSavedHere(key)) return;
      markAutoSaved(key);
      await activate(button, { auto: true });
    }

    function makeButton(id, options = {}) {
      const key = String(id);
      const button = Button.create(key, { ...options, onActivate: activate });
      button.dataset.himindSource = source;
      Button.setState(button, stateOf(key));
      check(key);
      return button;
    }

    // 网页把按钮连同卡片暂时拿下又放回来时（站内返回），按钮可能错过了期间的变化，放回时对一下。
    function sync(button) {
      Button.setState(button, stateOf(button.dataset.himindId));
    }

    // 平台收到新数据后调用：有的按钮这时才知道自己属于哪条收藏，重新上色、补问一次。
    function refresh() {
      mine().forEach((button) => check(button.dataset.himindId));
      paintAll();
    }

    return Object.freeze({ autoSave, makeButton, refresh, sync });
  }

  globalThis.HimindSaveFlow = Object.freeze({ create });
})();
