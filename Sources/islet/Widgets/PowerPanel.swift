import SwiftUI

struct PowerPanel: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(PowerAction.allCases) { action in
                RowButton { Panels.shared.close(); action.run() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: action.symbol).font(.system(size: 12, weight: .semibold)).frame(width: 20)
                            .foregroundStyle(action == .shutDown ? Theme.shared.red : Theme.shared.text)
                        Text(action.rawValue).font(Style.font(Style.body)).foregroundStyle(Theme.shared.bright)
                    }
                }
            }
        }
        .padding(8)
        .frame(width: 160)
    }
}
