import Foundation

@MainActor extension Controller {
    func toggleSkip() {
        guard !demo, recording, !locked else {
            feedback.display("当前未记录", success: false)
            return
        }
        if !skipNext { poll() }
        skipNext.toggle()
        feedback.display(skipNext ? "将跳过下一次复制" : "已取消跳过")
    }

    func consumeSkip() -> Bool {
        guard skipNext else { return false }
        skipNext = false
        feedback.display("已跳过本次复制")
        return true
    }

}
