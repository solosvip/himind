/* 全链路检查用的一个式子（跑检查.sh 读进 $ratios_ok，在真窗口里算）：窗口里看得见的、高按比例定的块（CSS 的 aspect-ratio），
   高都得正好是宽除以比例，差不到 1 点；都对是 true，不对的印出是哪块、多宽多高。
   2026-12-09 公众号大图卡片：苹果的内核里，卡片左右留着白、封面又写了「宽度占满」时，封面框的高照卡片连留白的宽算，图下面多出一截浅灰；
   网页检查用的浏览器没这个毛病，只有真窗口看得出。
   2026-12-22 又一种：图的原始比例和要摆的不一样（长图裁成方形、公众号封面），框没写 min-height: 0，里面的图把框撑回原图的高 */
(() => {
  const bad = [...document.querySelectorAll('*')].filter((one) => {
    const ratio = getComputedStyle(one).aspectRatio;
    if (!/^[\d.]/.test(ratio) || one.getClientRects().length === 0) return false;
    const [w, h = 1] = ratio.split('/').map(Number);
    return Math.abs(one.clientHeight - (one.clientWidth * h) / w) >= 1;
  });
  return bad.length === 0 || bad.map((one) => `${one.className} ${one.clientWidth}x${one.clientHeight}`).join('；');
})()
