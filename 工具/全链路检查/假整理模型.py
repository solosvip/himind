# 全链路检查用的假模型，「存到知识库」交给助手以后那几问（知识库第 42 张，假AI服务.py 用它）：说怎么看、照他说的写一页、回原文里抄原话。
# 只认讲浅烘豆子的那一条（编的）。写错了退回、先问一句、补进旧页这些，后台检查里的 app/Tests/AgentTests/Support/KeepModel.swift 管；这里只要顺着走完。
import json

VIEW = "讲浅烘豆子要用多热的水[1]，是他自己试出来的。\n\n> 写成一页\n> 深烘的也要这么烫吗"
PAGE = "# 浅烘豆子用多热的水\n\n水要烫，低了又酸又涩。\n\n## 烧水\n\n- 水温：烧到 95 度以上再冲[1]\n- 怎么知道到了：拿温度计量[补]"
PROOF = json.dumps({
    "行": [{"号": 1, "类": "做法", "出处": [{"条": 1, "原话": "浅烘豆子要用 95 度以上的水", "全": True, "谁": "", "意思": ""}]}], "换掉": [], "放在": "", "图": [],
}, ensure_ascii=False)


def answer(question):
    """这一问该怎么答；不是整理的问话回 None。接着聊的那一问里也带着头一问的话，所以后面的先认"""
    for opening, reply in (("这一页要存进去了。", PROOF), ("先看他这句回的是什么。", PAGE), ("你读完，跟他说说：", VIEW)):
        if opening in question:
            return reply
    return None
