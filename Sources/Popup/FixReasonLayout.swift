import CoreGraphics

enum FixReasonLayout {
    static let maxReason: CGFloat = 300

    static func reasonPaneHeight(content: CGFloat) -> CGFloat {
        min(content, maxReason)
    }
}
