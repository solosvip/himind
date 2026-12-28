# 全链路检查用的假模型，提示词那两种问话（提示词第 05 张，假AI服务.py 用它）：判断收藏里有没有提示词，把提示词圈出来，照说明书要的格式答。
# 只看这一问给的材料：「提示词：」单独一行，它下面那一行就是要圈的；没有这一行的，判断答「不是」。分类、收藏原因那些题一律答「不是」。内容全是编的。
import json
import re

MARK = "提示词："


def answer(question):
    """不是这两种问话回 None"""
    if question.startswith("<材料>\n") and "\n</材料>\n\n题目：\n" in question:
        return judge(*question.split("\n</材料>\n\n题目：\n", 1))
    if "\n# 原文" in question:
        return pick(question.split("\n# 原文", 1)[1])
    return None


def judge(material, asked):
    """题目一行一道，一道回一项"""
    has = MARK in material.split("\n")
    return json.dumps(["是" if has and "能直接复制" in one else "不是" for one in re.findall(r"^\d+\. .*$", asked, re.M)], ensure_ascii=False)


def pick(text):
    """原文编了号：「12｜这一行的字」。只报第几行的哪几个字，字由 himind 自己抄"""
    rows = re.findall(r"^(\d+)｜(.*)$", text, re.M)
    at = next((n for n, (_, words) in enumerate(rows[:-1]) if words == MARK), None)
    if at is None:
        return json.dumps({"prompts": [], "none": "只讲了思路，没有给出全文"}, ensure_ascii=False)
    number, words = int(rows[at + 1][0]), rows[at + 1][1]
    one = {"kind": "image", "category": "插画", "title": "巷口的纸灯笼", "line": "", "other": [], "model": "", "said": "",
           "parts": [{"from": number, "start": words[:10], "to": number, "end": words[-10:]}],
           "images": [1] if "〔图 1〕" in text else [], "videos": [], "references": [], "refs": 0, "slots": [], "segments": []}
    return json.dumps({"prompts": [one], "none": ""}, ensure_ascii=False)
