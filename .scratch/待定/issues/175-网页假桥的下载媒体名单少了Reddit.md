# 175 — 网页检查用的假桥，「下载媒体」名单少了 Reddit

Status: 待验收（v0.4.607：只改了假桥和一份检查，用户看不到；合进 main 就算完）
来源：2026-12-17 做 YouTube 第 05 张（设置里列 YouTube 那一行）时看到

## 现象
- `web/src/bridge/lib/fake/fakeSettings.ts` 的 MEDIA_SOURCES 写着「和后台 SettingsAPI.mediaSources 同一份」，但后台从 Reddit 第 03 张起列着 Reddit（图片、视频都能下），
  假桥里没有。网页检查、截图对比里的「下载媒体」因此少一行，和用户真看到的不一样。
- 这一回只照第 05 张加了 YouTube（视频在线放），没顺手补 Reddit（会连带改 mediaDownload.sh 的名单、资料库那一页的截图）。

## 要做的
- 假桥补上 `{ id: 'reddit', images: true, videos: true }`（位置照后台 Source.all 的先后：抖音后面、YouTube 前面）。
- mediaDownload.sh「每个来源一行」那条的名单跟着改；截图要变的页面写资料库那一页。
- 想一想怎么让两边对不上时有检查拦住（比如 Swift 那边把 mediaSources 写进消息样例，网页的假桥照样例取）。

## Comments
- 2026-12-17 跟着 Reddit 详情一起补上（v0.4.607）：假桥列着 Reddit（抖音后面、YouTube 前面），下载媒体的网页检查加一条看 Reddit 那一行图片、视频都能勾、都没勾着。
