// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的：把「Mac 上写 import Foundation 就有、Linux 上要另外引」的几样
// 一次引进来，整个模块都看得见，别的文件不用改。替身在 app/Linux/（说法见 LinuxGaps/CoreTypes.swift）。
#if os(Linux)
@_exported import FoundationNetworking
@_exported import FoundationXML
@_exported import LinuxGaps
#endif
