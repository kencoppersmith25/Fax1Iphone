import SwiftUI
import Combine

struct FaxPricingView: View {
    @ObservedObject var repo = FaxRepository.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var purchasedPlanName: String? = nil
    @State private var purchasedCreditsCount: Int = 0
    @State private var showPurchaseConfirmation: Bool = false
    
    private let pageBackground = Color(red: 0.04, green: 0.08, blue: 0.15)
    private let bannerBackground = Color(red: 0.09, green: 0.17, blue: 0.30)
    private let cardBackground = Color(red: 0.08, green: 0.15, blue: 0.26)
    private let popularCardBackground = Color(red: 0.11, green: 0.22, blue: 0.48)
    private let secondaryButtonBackground = Color(red: 0.17, green: 0.27, blue: 0.43)
    private let accentMint = Color(red: 0.25, green: 0.95, blue: 0.78)
    private let readableSubtext = Color(red: 0.82, green: 0.88, blue: 0.96)
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // High-contrast top banner
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("💰 Ultra Inexpensive Fax Passes")
                            .font(.title2)
                            .bold()
                            .foregroundColor(.white)
                        Spacer()
                    }
                    
                    Text("Why pay $5/week on other apps? Fax1 is up to 90% cheaper!")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(accentMint)
                    
                    Text("⚡ Current Balance: \(repo.availableCredits) Page\(repo.availableCredits == 1 ? "" : "s")")
                        .font(.caption)
                        .bold()
                        .foregroundColor(.white)
                        .padding(.top, 2)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(bannerBackground)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(accentMint.opacity(0.6), lineWidth: 1.2)
                )
                
                ForEach(repo.pricingPlans) { plan in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(plan.name)
                                        .font(.headline)
                                        .bold()
                                        .foregroundColor(.white)
                                    
                                    if plan.isPopular {
                                        Text("BEST VALUE")
                                            .font(.caption2)
                                            .bold()
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(accentMint)
                                            .cornerRadius(4)
                                    }
                                }
                                
                                Text(plan.description)
                                    .font(.caption)
                                    .foregroundColor(readableSubtext)
                            }
                            
                            Spacer()
                            
                            Text(plan.price)
                                .font(.title3)
                                .bold()
                                .foregroundColor(accentMint)
                        }
                        
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(accentMint)
                            Text("\(plan.pageCredits) Fax Page Credits Included")
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                        }
                        
                        Button(action: {
                            selectPlan(plan)
                        }) {
                            Text("Get \(plan.name) (\(plan.price))")
                                .font(.subheadline)
                                .bold()
                                .foregroundColor(plan.isPopular ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(plan.isPopular ? accentMint : secondaryButtonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(plan.isPopular ? accentMint : Color.white.opacity(0.25), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(plan.isPopular ? popularCardBackground : cardBackground)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(plan.isPopular ? accentMint : Color.white.opacity(0.18), lineWidth: plan.isPopular ? 1.5 : 1)
                    )
                }
            }
            .padding()
        }
        .background(pageBackground.ignoresSafeArea())
        .alert("Credits Added", isPresented: $showPurchaseConfirmation) {
            Button("OK") {
                NotificationCenter.default.post(name: .creditsPurchased, object: nil)
                dismiss()
            }
        } message: {
            Text("Added \(purchasedCreditsCount) page credits from \(purchasedPlanName ?? "your selected pass"). Your new balance is \(repo.availableCredits) pages.")
        }
    }
    
    private func selectPlan(_ plan: FaxCreditPlan) {
        repo.addCredits(plan.pageCredits)
        purchasedPlanName = plan.name
        purchasedCreditsCount = plan.pageCredits
        showPurchaseConfirmation = true
    }
}
