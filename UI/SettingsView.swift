import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gearshape") }

            ActionsSettingsTab()
                .tabItem { Label("Actions", systemImage: "list.bullet.rectangle") }

            AdvancedSettingsTab()
                .tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
        }
        .frame(minWidth: 640, idealWidth: 700, minHeight: 500, idealHeight: 540)
    }
}
