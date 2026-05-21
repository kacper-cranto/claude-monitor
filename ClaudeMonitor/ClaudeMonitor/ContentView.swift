import SwiftUI

struct ContentView: View {
    @State private var store = UsageStore.shared
    @State private var isShowingAuth = false

    var body: some View {
        NavigationStack {
            MainView(
                store: store,
                onRequestAuth: { isShowingAuth = true }
            )
            .navigationTitle("Claude Monitor")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        NavigationLink {
                            SettingsView()
                        } label: {
                            Label("Settings", systemImage: "gear")
                        }

                        if store.hasCookies {
                            Divider()
                            Button(role: .destructive) {
                                store.signOut()
                            } label: {
                                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $isShowingAuth) {
                AuthSheet(
                    onComplete: { cookies in
                        isShowingAuth = false
                        store.handleAuthSuccess(cookies: cookies)
                    },
                    onCancel: {
                        isShowingAuth = false
                    }
                )
            }
        }
    }
}

#Preview {
    ContentView()
}
