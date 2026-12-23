// 网页检查开头印一行：后台浏览器是什么样子（browserCheck.sh 在开几路浏览器之前，拿一个空白页量一次）。
// 本机和 CI 虚拟机比一比，换了机器、检查只在一边没过时，差在哪一眼看出来（云端检查第 02 张：试过的云端 Mac 上几条按帧、按位置量的检查只在那里没过）。
(async () => {
  const gl = document.createElement('canvas').getContext('webgl');
  const info = gl && gl.getExtension('WEBGL_debug_renderer_info');
  const renderer = info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl ? gl.getParameter(gl.RENDERER) : '没有 WebGL';
  const frames = await new Promise((done) => {
    let n = 0;
    const begin = performance.now();
    const step = () => {
      n += 1;
      if (performance.now() - begin < 1000) requestAnimationFrame(step);
      else done(n);
    };
    requestAnimationFrame(step);
  });
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  return `屏幕倍数 ${devicePixelRatio}，语言 ${navigator.language}，时区 ${zone}，一秒画 ${frames} 帧，画图用 ${renderer}，${navigator.hardwareConcurrency} 核`;
})()
