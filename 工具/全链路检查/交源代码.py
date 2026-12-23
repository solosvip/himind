"""拼一份编的「会动的网页」源代码，写到标准输出（全链路「会动的网页」那段用，拼法见 app/Sources/Agent/LivePage/LivePack.swift）。
用法：交源代码.py <网页的网址> <本机接口的端口> [放不好]
网页里的程序在画布上一帧帧画（试放时窗口放错地方，停的就是画布这种），隔 0.3 秒告诉窗口画到第几帧、自己够得着哪几样：自己存下的（该够得到）、本机接口、himind 自己的界面（都不该够到）。
带「放不好」的：保存时说有九百个字、断了网只剩一句，程序也不动。垫一大块颜色：几乎一片白的，后台怕它开场慢，会多看到第 20 秒
（LiveVerdict 的 waits，LivePageTests 查），这里要查的是只剩一句话的不算会动，7 秒就有结论。"""
import json
import sys

url, port, bad = sys.argv[1], sys.argv[2], len(sys.argv) > 3
page = (
    '<!DOCTYPE html><html><head><meta charset="utf-8"><title>会动的网页</title></head>'
    + ('<body style="margin:0;background:linear-gradient(90deg,#6b8cae 50%,#fff 50%)">' if bad else '<body style="margin:0">') +
    '<p>自己会动的一页</p><canvas id="box" width="600" height="200"></canvas>'
    + ("" if bad else '<script src="https://cdn.example.com/move.js?v=1"></script>') + "</body></html>"
)
move = """
const got = {}, box = document.getElementById("box");
let turns = 0;
const reach = (name, address) => fetch(address, { mode: "no-cors" }).then(() => { got[name] = true; }, () => { got[name] = false; });
reach("own", "%s");
reach("api", "http://127.0.0.1:%s/v1/agent/status");
reach("app", "himind://app/index.html");
const pen = box.getContext("2d");
const draw = () => {
  turns += 1;
  pen.clearRect(0, 0, 600, 200);
  pen.fillRect((turns * 3) %% 500, 40, 100, 120);
  requestAnimationFrame(draw);
};
requestAnimationFrame(draw);
setInterval(() => parent.postMessage({ endToEndLive: turns, got }, "*"), 300);
""" % (url, port)
files = [(url, "text/html", page.encode()), ("https://cdn.example.com/move.js?v=1", "text/javascript", move.encode())]
head = json.dumps({"at": url, "words": 900 if bad else 7, "files": [{"url": at, "type": kind, "size": len(body)} for at, kind, body in files]}).encode()
sys.stdout.buffer.write(len(head).to_bytes(4, "big") + head + b"".join(body for _, _, body in files))
