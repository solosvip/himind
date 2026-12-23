// 推特这条线第 24 张：量 Craft 前台时悬停的样子。Craft 的界面读不出可点的元素，只能按坐标把鼠标挪过去。
// 编译：swiftc -O -o <输出>/鼠标 鼠标.swift；用法：<输出>/鼠标 x y（屏幕坐标，单位是点，左上角是原点）
// 只挪鼠标、发一次「鼠标移动」好让悬停效果出来，不点。
import CoreGraphics
import Foundation

let a = CommandLine.arguments
let p = CGPoint(x: Double(a[1])!, y: Double(a[2])!)
CGWarpMouseCursorPosition(p)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
