import SwiftUI

struct ToastOverlay: View {
    @EnvironmentObject private var toast: ToastCenter

    var body: some View {
        ZStack {
            if let message = toast.current {
                HStack(spacing: 8) {
                    Image(systemName: message.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)

                    Text(message.text)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)

                    if let title = message.actionTitle, let action = message.action {
                        Rectangle()
                            .fill(Color.primary.opacity(0.14))
                            .frame(width: 1, height: 14)
                        Button(title) {
                            action()
                            toast.dismiss()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background { background }
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.25), radius: 14, y: 5)
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(message.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: toast.current?.id)
        .allowsHitTesting(toast.current != nil)
    }

    @ViewBuilder
    private var background: some View {
        if #available(macOS 26.0, *) {
            Capsule()
                .fill(Color.clear)
                .glassEffect(.regular, in: Capsule())
        } else {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(Color(nsColor: .windowBackgroundColor).opacity(0.35)))
        }
    }
}
