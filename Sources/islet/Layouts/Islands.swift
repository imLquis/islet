import SwiftUI

/// Floating islands along the top
struct IslandsBar: View {
    let bar: Bar
    var body: some View {
        HStack(spacing: 10) {
            WorkspacesWidget(vertical: false)
            Spacer(minLength: 0)
            PanelButton(kind: .volume, bar: bar, vertical: false)
            PanelButton(kind: .clock, bar: bar, vertical: false)
        }
        .padding(.horizontal, 26).padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
