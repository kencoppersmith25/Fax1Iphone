import SwiftUI

struct ContentView: View {
    @State private var selectedTab: Int = 0
    @State private var coverData = CoverPageData()
    
    private let backgroundBlue = Color(red: 0.04, green: 0.10, blue: 0.18)
    private let barBlue = Color(red: 0.05, green: 0.12, blue: 0.22)
    
    var body: some View {
            ZStack(alignment: .bottom) {
                backgroundBlue
                    .ignoresSafeArea()

                ZStack {
                    SendFaxView(coverData: coverData, onSendSuccess: { _ in
                        selectedTab = 2
                    })
                    .opacity(selectedTab == 0 ? 1 : 0)
                    .zIndex(selectedTab == 0 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 0)
                    .accessibilityHidden(selectedTab != 0)

                    CoverPageEditView(coverData: $coverData)
                        .opacity(selectedTab == 1 ? 1 : 0)
                        .zIndex(selectedTab == 1 ? 1 : 0)
                        .allowsHitTesting(selectedTab == 1)
                        .accessibilityHidden(selectedTab != 1)

                    FaxHistoryView()
                        .opacity(selectedTab == 2 ? 1 : 0)
                        .zIndex(selectedTab == 2 ? 1 : 0)
                        .allowsHitTesting(selectedTab == 2)
                        .accessibilityHidden(selectedTab != 2)

                    FaxPricingView()
                        .opacity(selectedTab != 0 && selectedTab != 1 && selectedTab != 2 ? 1 : 0)
                        .zIndex(selectedTab != 0 && selectedTab != 1 && selectedTab != 2 ? 1 : 0)
                        .allowsHitTesting(selectedTab != 0 && selectedTab != 1 && selectedTab != 2)
                        .accessibilityHidden(selectedTab == 0 || selectedTab == 1 || selectedTab == 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 64)

                bottomTabBar
            }
            .onReceive(NotificationCenter.default.publisher(for: .navigateToBuyCredits)) { _ in
                selectedTab = 3
            }
            .onReceive(NotificationCenter.default.publisher(for: .returnToSendFax)) { _ in
                selectedTab = 0
            }
        }
    

    private var bottomTabBar: some View {
        HStack(spacing: 0) {
            tabButton(index: 0, title: "Send Fax", systemImage: "paperplane.fill")
            tabButton(index: 1, title: "Cover Page", systemImage: "doc.text.fill")
            tabButton(index: 2, title: "Fax Log", systemImage: "clock.arrow.circlepath")
            tabButton(index: 3, title: "Passes", systemImage: "dollarsign.circle.fill")
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(
            barBlue
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(height: 1)
        }
    }

    private func tabButton(index: Int, title: String, systemImage: String) -> some View {
        let isSelected = (selectedTab == index)
        return Button(action: {
            selectedTab = index
        }) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: isSelected ? .bold : .semibold))
                Text(title)
                    .font(.caption2)
                    .fontWeight(isSelected ? .bold : .medium)
                    .lineLimit(1)
            }
            .foregroundColor(.white)
            .opacity(isSelected ? 1.0 : 0.9)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

