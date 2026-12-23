// 网页检查用（webOriginal.sh）：框拉成两屏的那一下这一块才有内容，和量到一半图才载完一样。要排在 page-frame.js 前面。
addEventListener('resize', () => {
  const late = document.getElementById('late');
  if (innerHeight > 1500 && !late.firstChild) late.innerHTML = '<p>晚到的一段。</p>';
});
