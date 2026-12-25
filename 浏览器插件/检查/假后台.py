#!/usr/bin/env python3
"""只供插件检查和手动试用的本机假 himind 后台，不读取真实资料。"""

from __future__ import annotations

import argparse
import json
import os
import re
import tempfile
import threading
import time
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qsl, urlsplit

MAX_BODY_BYTES = 16 * 1024 * 1024  # 同 通用/协议.js 的 MAX_BODY_BYTES，单元测试核对两边一致。
MAX_PAGE_BYTES = 60 * 1024 * 1024  # 同 通用/协议.js 的 MAX_PAGE_BYTES，单元测试核对两边一致。
VERSION = 2  # 同 通用/协议.js 的 VERSION，单元测试核对两边一致；只收当前这一版，插件发成旧样子就拦下。
# 收哪些平台、各自收藏的种类：推特一条收藏是推文串，公众号一篇文章一条，小红书一篇笔记一条，抖音一条视频或一篇图文作品一条，YouTube 一个视频一条，Instagram 一条帖子一条
KINDS = {"x": {"tweet"}, "wechat": {"article"}, "xhs": {"note"}, "douyin": {"video", "note"}, "youtube": {"video"},
         "bili": {"video", "note"}, "reddit": {"post"}, "web": {"article"}, "github": {"project"}, "ins": {"post"}}
# 公众号文章的编号：公众号编号_消息编号_第几篇（同后台 WechatArticle）
WECHAT_KEY = re.compile(r"^[A-Za-z0-9+/]{2,64}={0,2}_\d{1,20}_\d{1,3}$")
# 哔哩哔哩视频的编号：BV 开头 12 位；图文的：一串数字（同后台 BiliVideo、BiliOpus）
BILI_KEY = re.compile(r"^BV[A-Za-z0-9]{10}$")
BILI_NOTE_KEY = re.compile(r"^\d{5,20}$")
# 小红书笔记的编号：24 位十六进制（同后台 XhsNote）
XHS_KEY = re.compile(r"^[0-9a-f]{24}$")
# 抖音作品的编号：一串数字（同后台 DouyinAweme）
DOUYIN_KEY = re.compile(r"^\d{8,25}$")
# YouTube 视频的编号：11 位字母数字和 - _（同后台 YouTubeVideo）
YOUTUBE_KEY = re.compile(r"^[A-Za-z0-9_-]{11}$")
# Reddit 帖子的编号、用户名：字母数字和 - _（同后台 RedditPost）
REDDIT_WORD = re.compile(r"^[A-Za-z0-9_-]{1,64}$")

# Instagram 帖子的编号：网址里那一段（同后台 InsPost）
INS_KEY = re.compile(r"^[A-Za-z0-9_-]{5,60}$")


def put(path: Path, text: str) -> None:
    """整份写好再换上：检查隔一会儿就来读这些文件，直接写会让它读到半截（2026-12-24 live.json 撞到过）"""
    fresh = path.with_name(f"{path.name}.写着-{threading.get_ident()}")
    fresh.write_text(text)
    os.replace(fresh, path)


class Store:
    def __init__(self, directory: Path, fail_next: int, already_on_save_id: str, delay_ms: int) -> None:
        self.path = directory / "collected.json"
        self.fail_next = fail_next
        self.already_on_save_id = already_on_save_id
        self.delay_ms = delay_ms
        self.items = json.loads(self.path.read_text()) if self.path.exists() else {}
        self.undo: dict[str, str] = {}  # 撤销凭证 → 收藏编号（同 SaveUndo：只撤这一条、用一回）

    def save(self) -> None:
        put(self.path, json.dumps(self.items, ensure_ascii=False, indent=2))


class Handler(BaseHTTPRequestHandler):
    store: Store

    def log_message(self, _format: str, *_args: object) -> None:
        return

    def origin(self) -> str:
        return self.headers.get("Origin", "")

    def allowed_origin(self) -> bool:
        return self.origin().startswith("chrome-extension://")

    def reply(self, status: HTTPStatus, data: dict) -> None:
        encoded = json.dumps(data, ensure_ascii=False).encode()
        self.send_response(status)
        if self.allowed_origin():
            self.send_header("Access-Control-Allow-Origin", self.origin())
            self.send_header("Vary", "Origin")
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)

    def do_OPTIONS(self) -> None:  # noqa: N802
        if not self.allowed_origin():
            self.reply(HTTPStatus.FORBIDDEN, {"status": "rejected", "error": "Chrome extension origin required"})
            return
        self.send_response(HTTPStatus.NO_CONTENT)
        self.send_header("Access-Control-Allow-Origin", self.origin())
        self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Vary", "Origin")
        self.end_headers()

    def payload(self) -> dict | None:
        if not self.allowed_origin():
            self.reply(HTTPStatus.FORBIDDEN, {"status": "rejected", "error": "Chrome extension origin required"})
            return None
        size = int(self.headers.get("Content-Length", "0"))
        if size <= 0 or size > MAX_BODY_BYTES:
            self.reply(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"status": "rejected", "error": "Request body too large"})
            return None
        try:
            return json.loads(self.rfile.read(size))
        except json.JSONDecodeError:
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid JSON"})
            return None

    def do_POST(self) -> None:  # noqa: N802
        if urlsplit(self.path).path == "/v1/page":
            self.page(dict(parse_qsl(urlsplit(self.path).query)))
            return
        if urlsplit(self.path).path == "/v1/live":
            self.live(dict(parse_qsl(urlsplit(self.path).query)))
            return
        data = self.payload()
        if data is None:
            return
        if self.path == "/v1/collect":
            self.collect(data)
        elif self.path == "/v1/collected":
            self.collected(data)
        elif self.path == "/v1/autosave":
            self.auto_save(data)
        elif self.path == "/v1/dot":
            self.web_dot(data)
        elif self.path == "/v1/uncollect":
            self.uncollect(data)
        elif self.path == "/v1/hello":
            self.hello(data)
        else:
            self.reply(HTTPStatus.NOT_FOUND, {"status": "rejected", "error": "Unknown endpoint"})

    def collect(self, data: dict) -> None:
        root = data.get("root") or {}
        root_id = str(root.get("id") or "")
        source = data.get("source")
        if data.get("version") != VERSION or source not in KINDS or data.get("action") not in {"save", "refresh"} or root.get("kind") not in KINDS[source]:
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid collection payload"})
            return
        raw = data.get("raw") or {}
        if source == "x" and (not root_id.isdigit() or not isinstance(raw.get("tweets"), list) or not raw["tweets"]):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing raw tweets"})
            return
        # 和真后台一样（WechatArticle）：普通图文要整页，短文要字，小绿书要图（公众号这条线第 08 张）
        body = {"text": "text", "picture": "pictures"}.get(raw.get("type"), "page")
        if source == "wechat" and (not WECHAT_KEY.match(root_id) or not raw.get("title") or not raw.get(body)):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing article"})
            return
        # 和真后台一样（XhsAdapter）：编号对得上、有图（视频笔记是封面），视频笔记要有视频（第 06 张）
        note = raw.get("note") or {}
        streams = ((note.get("video") or {}).get("media") or {}).get("stream") or {}
        no_video = note.get("type") == "video" and not any(isinstance(group, list) and group for group in streams.values())
        if source == "xhs" and (not XHS_KEY.match(root_id) or note.get("noteId") != root_id or no_video or not note.get("imageList")):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing note"})
            return
        # 和真后台一样（DouyinAdapter）：编号对得上；图文作品（第 06 张）说 note、每张图都有地址，视频说 video、有只带视频编号的那个地址
        aweme = raw.get("aweme") or {}
        images = aweme.get("images") or []
        photos = bool(images) and all(((one or {}).get("url_list") or [None])[0] for one in images)
        no_play = not ((aweme.get("video") or {}).get("play_addr") or {}).get("uri") or bool(images)
        wrong = (not photos) if root.get("kind") == "note" else no_play
        if source == "douyin" and (not DOUYIN_KEY.match(root_id) or aweme.get("aweme_id") != root_id or wrong):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing video or images"})
            return
        # 和真后台一样（YouTubeVideo）：编号对得上，有标题、频道、发布时间
        video = raw.get("video") or {}
        lacking = not video.get("title") or not video.get("channel_id") or not isinstance(video.get("published"), int)
        if source == "youtube" and (not YOUTUBE_KEY.match(root_id) or video.get("id") != root_id or lacking):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing video"})
            return
        # 和真后台一样（RedditPost）：编号对得上，有标题、作者、发帖时间，地址是这一篇的
        post = raw.get("post") or {}
        permalink = str(post.get("permalink") or "").split("/")
        wrong_post = len(permalink) < 5 or permalink[3] != "comments" or permalink[4] != root_id
        lacking = not post.get("title") or not REDDIT_WORD.match(str(post.get("author") or "")) or not isinstance(post.get("created"), int)
        if source == "reddit" and (not REDDIT_WORD.match(root_id) or post.get("id") != root_id or lacking or wrong_post):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing post"})
            return
        # 和真后台一样（InsAdapter）：编号对得上，有作者、发布时间、图
        media = raw.get("media") or {}
        lacking = not (media.get("user") or {}).get("username") or not isinstance(media.get("taken_at"), int) or not media.get("image_versions2")
        if source == "ins" and (not INS_KEY.match(root_id) or media.get("code") != root_id or lacking or media.get("product_type") in ("ad", "story")):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing post"})
            return
        if source == "bili" and not self.right_bili(root, raw):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing video or note"})
            return
        # 和真后台一样（GitHubProject）：编号对得上，有作者和名字
        if source == "github" and (not root_id.isdigit() or raw.get("id") != root_id or not raw.get("owner") or not raw.get("name")):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Missing project"})
            return
        if self.store.delay_ms:
            time.sleep(self.store.delay_ms / 1000)
        if self.store.fail_next:
            self.store.fail_next -= 1
            self.reply(HTTPStatus.SERVICE_UNAVAILABLE, {"status": "rejected", "error": "Fake backend failure"})
            return
        # 只为端到端检查模拟“批查结果刚过期、另一台客户端已经收过”的响应。
        if root_id == self.store.already_on_save_id and data["action"] == "save":
            self.reply(HTTPStatus.OK, {"status": "already_collected"})
            return
        exists = root_id in self.store.items
        trashed = exists and self.store.items[root_id].get("trashed") is True
        if exists and data["action"] == "save" and not trashed:
            self.reply(HTTPStatus.OK, {"status": "already_collected", "item_id": self.item_id(root_id)})
            return
        self.store.items[root_id] = data
        self.store.save()
        status = "restored" if trashed else "updated" if exists else "accepted"
        reply = {"status": status, "item_id": self.item_id(root_id)}
        if status != "updated":  # 同 PluginRoutes：这一回存进来的（新存下、从废纸篓放回）才给撤销凭证
            reply["undo"] = token = f"undo-{len(self.store.undo) + 1}"
            self.store.undo[token] = root_id
        self.reply(HTTPStatus.OK, reply)

    @staticmethod
    def right_bili(root: dict, raw: dict) -> bool:
        """和真后台一样：视频（BiliVideo）编号对得上，有标题、UP 主、发布时间；图文（BiliOpus）编号对得上，有 UP 主、发布时间、正文或标题"""
        key = str(root.get("id") or "")
        if root.get("kind") == "note":
            opus = raw.get("opus") or {}
            parts = {one.get("module_type"): one for one in opus.get("modules") or []}
            author = (parts.get("MODULE_TYPE_AUTHOR") or {}).get("module_author") or {}
            words = "MODULE_TYPE_CONTENT" in parts or "MODULE_TYPE_TITLE" in parts
            return bool(BILI_NOTE_KEY.match(key) and opus.get("id_str") == key and author.get("mid") and author.get("pub_ts") and words)
        video = raw.get("videoData") or {}
        lacking = not video.get("title") or not (video.get("owner") or {}).get("mid") or not isinstance(video.get("pubdate"), int)
        return bool(BILI_KEY.match(key) and video.get("bvid") == key and not lacking)

    def page(self, query: dict) -> None:
        # 同 PagePackRoutes：普通网页的原版，正文是 Chrome 的整页打包，不是 JSON。最近一份原样记在 page.mhtml，地址后面带的都记进 pages.json
        size = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(size) if size <= MAX_PAGE_BYTES else b""
        lacking = "problem" not in query and (b"multipart/related" not in body or not query.get("width") or not query.get("height"))
        if not self.allowed_origin() or size > MAX_PAGE_BYTES or not query.get("item", "").isdigit() or lacking:
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid page"})
            return
        folder = self.store.path.parent
        if body:
            (folder / "page.mhtml").write_bytes(body)
        pages = folder / "pages.json"
        put(pages, json.dumps((json.loads(pages.read_text()) if pages.exists() else []) + [query]))
        self.reply(HTTPStatus.OK, {"status": "ok"})

    def live(self, query: dict) -> None:
        # 同 LivePageRoutes：会动的网页的源代码，拼法见 源代码.js 的 pack。最近一份的目录记在 live.json
        size = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(size) if size <= MAX_PAGE_BYTES else b""
        length = int.from_bytes(body[:4], "big")
        if not self.allowed_origin() or not query.get("item", "").isdigit() or not 0 < length <= len(body) - 4:
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid source"})
            return
        head = json.loads(body[4 : 4 + length])
        if 4 + length + sum(one["size"] for one in head["files"]) != len(body):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Broken source"})
            return
        put(self.store.path.parent / "live.json", json.dumps(head))
        self.reply(HTTPStatus.OK, {"status": "ok"})

    def uncollect(self, data: dict) -> None:
        # 同 PluginRoutes 的 /v1/uncollect：凭证换回这一篇，移进废纸篓（记 trashed）；用过、没有的回 410
        root_id = self.store.undo.pop(str(data.get("undo") or ""), None)
        if data.get("version") != VERSION or data.get("source") not in KINDS or root_id not in self.store.items:
            self.reply(HTTPStatus.GONE, {"status": "rejected", "error": "撤销已过期，请在 himind 中将它移到废纸篓"})
            return
        self.store.items[root_id]["trashed"] = True
        self.store.save()
        self.reply(HTTPStatus.OK, {"status": "ok"})

    def item_id(self, root_id: str) -> int:
        # 这一条在 himind 里的编号（同 PluginRoutes 回的 item_id）：照收下的先后从 1 排
        return list(self.store.items).index(root_id) + 1

    def hello(self, data: dict) -> None:
        # 同 PluginRoutes 的 /v1/hello：插件报到时说的版本、说没说 stuck 记进 hellos.json（检查核对装上就报到、自己更新）。
        # 回的「himind 带的那份」平时就是插件自己这一版（插件不该自己更新）；检查往资料目录里写 offer.txt 时回它写的那一版
        plugin = data.get("plugin")
        if data.get("version") != VERSION or not isinstance(plugin, str) or not plugin:
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid hello"})
            return
        path = self.store.path.parent / "hellos.json"
        hellos = json.loads(path.read_text()) if path.exists() else []
        put(path, json.dumps(hellos + [{"plugin": plugin, "stuck": data.get("stuck") is True}]))
        offer = self.store.path.parent / "offer.txt"
        if not offer.exists():
            self.reply(HTTPStatus.OK, {"status": "ok", "plugin": plugin})
            return
        # 等检查放行（写 release）再回：检查先把页面开好，插件重新加载时页面上的按钮才是旧插件留下的。最多等 50 秒（检查用的插件副本 60 秒算超时）
        release = self.store.path.parent / "release"
        for _ in range(500):
            if release.exists():
                break
            time.sleep(0.1)
        self.reply(HTTPStatus.OK, {"status": "ok", "plugin": offer.read_text().strip()})

    def auto_save(self, data: dict) -> None:
        # 同 himind 设置里的「公众号自动保存」「小红书」「抖音」「Reddit」「YouTube」「哔哩哔哩」「Instagram」「收件箱里的推文」（PluginRoutes 的 /v1/autosave）：
        # 检查往资料目录里写 auto_save.json 拨开关，没写过当关着；推文还照 waiting（收件箱里等着的推文编号）回这一条在不在收件箱里，问过哪几条记进 autosave_asks.json
        path = self.store.path.parent / "auto_save.json"
        switches = json.loads(path.read_text()) if path.exists() else {}
        reply = {"status": "ok", "auto_save": {key: switches.get(key) is True for key in ("wechat", "x", "xhs", "douyin", "reddit", "youtube", "bili", "ins")}}
        if data.get("source") == "x":
            member = str(data.get("member", ""))
            reply["waiting"] = member in switches.get("waiting", [])
            asks = self.store.path.parent / "autosave_asks.json"
            put(asks, json.dumps((json.loads(asks.read_text()) if asks.exists() else []) + [member]))
        self.reply(HTTPStatus.OK, reply)

    def web_dot(self, data: dict) -> None:
        # 同 PluginRoutes 的 /v1/dot：刚关掉的记下，回整个出不出现、关了哪些网站。检查改 web_dot.json 就当在 himind 设置里拨开关、恢复
        path = self.store.path.parent / "web_dot.json"
        kept = json.loads(path.read_text()) if path.exists() else {"on": True, "hidden": []}
        kept["hidden"] = [site for site in data["hide"] if site not in kept["hidden"]] + kept["hidden"]
        put(path, json.dumps(kept))
        self.reply(HTTPStatus.OK, {"status": "ok", **kept})

    def collected(self, data: dict) -> None:
        ids = data.get("ids")
        source = data.get("source")
        if data.get("version") != VERSION or source not in KINDS or not isinstance(ids, list):
            self.reply(HTTPStatus.BAD_REQUEST, {"status": "rejected", "error": "Invalid collected query"})
            return
        # 同 通用/协议.js：是这个平台某条收藏的 root，或在某条收藏的 raw.tweets 里，都算收过。
        members = set()
        for root_id, item in self.store.items.items():
            if item.get("source") != source or item.get("trashed") is True:
                continue
            members.add(root_id)
            members.update(str(tweet.get("rest_id")) for tweet in item["raw"].get("tweets") or [])
        # 问的时候带了这一页的地址（公众号文章页带，PluginRoutes 照它划掉手机发来的名单）：记下来，检查核对带的对不对
        if data.get("page_url"):
            path = self.store.path.parent / "checked_pages.json"
            pages = json.loads(path.read_text()) if path.exists() else []
            put(path, json.dumps(pages + [data["page_url"]], ensure_ascii=False))
        found = [str(i) for i in ids if str(i) in members]
        print("问存没存", source, ids, "存过的", found, flush=True)  # 按钮没变蓝时看这一行：是没问到，还是问到了说没存过
        self.reply(HTTPStatus.OK, {"status": "ok", "collected_ids": found})


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=17861)
    parser.add_argument("--data-dir", type=Path, default=Path(tempfile.gettempdir()) / "himind-plugin-fake")
    parser.add_argument("--fail-next", type=int, default=0)
    parser.add_argument("--delay-ms", type=int, default=0)
    parser.add_argument("--already-on-save-id", default="")
    args = parser.parse_args()
    args.data_dir.mkdir(parents=True, exist_ok=True)
    Handler.store = Store(args.data_dir, args.fail_next, args.already_on_save_id, args.delay_ms)
    ThreadingHTTPServer(("127.0.0.1", args.port), Handler).serve_forever()


if __name__ == "__main__":
    main()
