import SwiftUI

struct ToastMessage: Identifiable {
    let id = UUID()
    let text: String
    let icon: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
}

final class ToastCenter: ObservableObject {
    @Published var current: ToastMessage?
    private var dismissWork: DispatchWorkItem?

    func show(
        _ text: String,
        icon: String = "checkmark.circle.fill",
        actionTitle: String? = nil,
        duration: TimeInterval = 2.6,
        action: (() -> Void)? = nil
    ) {
        dismissWork?.cancel()
        current = ToastMessage(text: text, icon: icon, actionTitle: actionTitle, action: action)
        let work = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.2)) {
                    self?.current = nil
                }
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func dismiss() {
        dismissWork?.cancel()
        current = nil
    }
}
