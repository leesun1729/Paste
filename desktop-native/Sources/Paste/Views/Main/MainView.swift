import SwiftUI

extension Notification.Name {
    static let focusMainSearch = Notification.Name("paste.focusMainSearch")
    static let blurMainSearch = Notification.Name("paste.blurMainSearch")
    static let openMainSettings = Notification.Name("paste.openMainSettings")
    static let mainEscape = Notification.Name("paste.mainEscape")
    static let hideMainWindow = Notification.Name("paste.hideMainWindow")
    static let popupDidShow = Notification.Name("paste.popupDidShow")
    static let popupDidHide = Notification.Name("paste.popupDidHide")
}

struct MainView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var toast: ToastCenter

    @State private var showSettings = false
    @State private var showDetail = true
    @FocusState private var searchFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let detailVisible = showDetail && !showSettings && geo.size.width >= 960

            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    SidebarView(showSettings: $showSettings)
                        .frame(width: 214)

                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(width: 1)

                    VStack(spacing: 0) {
                        if showSettings {
                            SettingsView(showSettings: $showSettings)
                        } else {
                            MainHeaderView(showDetail: $showDetail, searchFocused: $searchFocused)
                            Rectangle()
                                .fill(Color.primary.opacity(0.07))
                                .frame(height: 1)
                            HStack(spacing: 0) {
                                ClipboardListView(onSelect: selectItem)
                                if detailVisible {
                                    Rectangle()
                                        .fill(Color.primary.opacity(0.07))
                                        .frame(width: 1)
                                    DetailPane()
                                        .frame(width: 292)
                                        .transition(.opacity)
                                }
                            }
                        }
                    }
                }

                ToastOverlay()
            }
        }
        .background(GlassBackdrop(cornerRadius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .glassBorder(cornerRadius: 22)
        .ignoresSafeArea()
        .onAppear { store.fixSelection() }
        .onReceive(NotificationCenter.default.publisher(for: .focusMainSearch)) { _ in
            showSettings = false
            searchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .blurMainSearch)) { _ in
            searchFocused = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .openMainSettings)) { _ in
            searchFocused = false
            showSettings = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mainEscape)) { _ in
            if showSettings {
                showSettings = false
            } else if !store.searchQuery.isEmpty {
                store.searchQuery = ""
                searchFocused = false
            } else {
                NotificationCenter.default.post(name: .hideMainWindow, object: nil)
            }
        }
        .onChange(of: showSettings) { _, isSettings in
            if isSettings { searchFocused = false }
        }
    }

    private func selectItem(_ id: UUID) {
        store.select(id)
        searchFocused = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }
}
