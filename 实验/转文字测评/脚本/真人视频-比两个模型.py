"""视频转文字第 02 张，真人说话的视频（2026-11-25）：比 Qwen3-ASR 0.6B（4 位）和 1.7B（8 位）。

视频和它的人工字幕放 ../数据/真人/<名字>.mp4、<名字>*.vtt（不进仓库）。标准答案是人工字幕去掉时间轴连起来；人工字幕常删口头禅、
旧片段、歌，英文还翻成了中文，所以总错字率偏高很多，主要看「听错的」（替换）有多少，两个模型对着同一份字幕比，高下看得出。
照 himind 会做的切 30 秒一段；每段最多 400 个字词单位（不限的话，有音乐、尖叫的段落会复读出几万字——第一回就是这样），
各跑「不压复读」「压复读 1.1」两种；0.6B 不告诉语言、1.7B 告诉它中文（照编的视频测出来各自好的那种）。
用法：../.venv/bin/python -I 真人视频-比两个模型.py <名字>   （结果写 ../结果/真人-<名字>-限字数.json）
"""
import difflib
import json
import os
import pathlib
import re
import subprocess
import sys
import time

os.environ["HF_HUB_OFFLINE"] = "1"
ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "脚本"))  # -I 不自动加脚本所在目录
from 跑Qwen3ASR import errors, peak, reset_peak, tokens, wav_of  # noqa: E402
from mlx_audio.stt import load  # noqa: E402
import mlx.core as mx  # noqa: E402

name = sys.argv[1]
mp4 = ROOT / "数据" / "真人" / f"{name}.mp4"
vtt = next((ROOT / "数据" / "真人").glob(f"{name}*.vtt"))


def subtitle_text(path: pathlib.Path) -> tuple[str, list[tuple[float, str]]]:
    cues, start, last = [], None, None
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"(\d+):(\d+):(\d+)\.(\d+) -->", line)
        if m:
            h, mi, s, ms = map(int, m.groups())
            start = h * 3600 + mi * 60 + s + ms / 1000
            continue
        text = re.sub(r"<[^>]+>", "", line).strip()
        if not text or start is None or text == last or line.startswith(("WEBVTT", "Kind:", "Language:")):
            continue
        cues.append((start, text))
        last = text
    return "".join(t for _, t in cues), cues


def diffs(ref: list[str], hyp: list[str], limit: int = 25) -> list[str]:
    out = []
    for op, a1, a2, b1, b2 in difflib.SequenceMatcher(None, ref, hyp, autojunk=False).get_opcodes():
        if op == "equal":
            continue
        ctx = "".join(ref[max(0, a1 - 6):a1])
        out.append(f"…{ctx}［字幕：{''.join(ref[a1:a2]) or '（无）'}｜转出：{''.join(hyp[b1:b2]) or '（无）'}］")
    out.sort(key=len, reverse=True)
    return out[:limit]


answer, cues = subtitle_text(vtt)
ref = tokens(answer)
wav = wav_of(mp4)
seconds = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(wav)],
                               capture_output=True, text=True).stdout)
load_avg = lambda: subprocess.run(["sysctl", "-n", "vm.loadavg"], capture_output=True, text=True).stdout.strip()
report = {"视频": mp4.name, "时长秒": round(seconds, 1), "字幕条数": len(cues), "字幕字数": len(ref), "开始时机器负载": load_avg(), "结果": []}
print(f"{mp4.name}：{seconds / 60:.1f} 分钟，字幕 {len(cues)} 条 {len(ref)} 字；机器负载 {report['开始时机器负载']}")

def collapse(text: str) -> str:
    # 连着重复 4 回以上（1～20 个字一组）、总长超过 30 个字的收成 1 回：himind 兜底用；「哈哈哈哈」这种短的叠字不动
    return re.sub(r"(.{1,20}?)\1{3,}", lambda m: m.group(1) if len(m.group(0)) > 30 else m.group(0), text, flags=re.S)


for model_id, hint in (("mlx-community/Qwen3-ASR-0.6B-4bit", None), ("mlx-community/Qwen3-ASR-1.7B-8bit", "Chinese")):
    t = time.perf_counter()
    model = load(model_id)
    load_s = time.perf_counter() - t
    for penalty in (None, 1.1):
        reset_peak()
        t = time.perf_counter()
        opts = {"chunk_duration": 30.0, "max_tokens": 400, **({"language": hint} if hint else {}), **({"repetition_penalty": penalty} if penalty else {})}
        result = model.generate(str(wav), **opts)
        spent = time.perf_counter() - t
        hyp = tokens(result.text)
        folded = tokens(collapse(result.text))
        segs = result.segments or []
        row = {
            "模型": model_id.split("/")[-1], "告诉它语言": hint, "每段最多": 400, "压复读": penalty, "加载秒": round(load_s, 1),
            "错字率": round(errors(ref, hyp) / len(ref), 4), "收掉复读后错字率": round(errors(ref, folded) / len(ref), 4),
            "转出字数": len(hyp), "收掉复读后字数": len(folded),
            "顶到上限的段数": sum(1 for s in segs if len(tokens(s["text"])) >= 300),
            "转了几秒": round(spent, 1), "一分钟要几秒": round(spent / seconds * 60, 2), "最高显存GB": round(peak(), 2),
            "分段数": len(segs), "机器负载": load_avg(),
            "差得最多的地方": diffs(ref, folded), "转出来的": result.text,
            "分段": [{"开始": round(s["start"], 1), "结束": round(s["end"], 1), "文字": s["text"]} for s in segs],
        }
        report["结果"].append(row)
        print(f"{row['模型']}\t压复读={penalty or '不压'}\t错字率 {row['错字率']:.1%}\t收掉复读后 {row['收掉复读后错字率']:.1%}\t转出 {len(hyp)} 字（收后 {len(folded)}）\t顶上限 {row['顶到上限的段数']} 段\t{spent:.0f} 秒（一分钟 {row['一分钟要几秒']} 秒）\t显存 {row['最高显存GB']} GB\t负载 {row['机器负载']}")
    del model
    mx.clear_cache()

out = ROOT / "结果" / f"真人-{name}-限字数.json"
out.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
print(f"写进 {out}")
