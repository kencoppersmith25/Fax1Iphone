import SwiftUI
import Combine

struct FaxHistoryView: View {
    @ObservedObject var repo = FaxRepository.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading) {
                        Text("📋 Sent Fax Log")
                            .font(.title2)
                            .bold()
                            .foregroundColor(.white)
                        Text("Complete transmission history & delivery receipts")
                            .font(.caption)
                            .foregroundColor(Color(red: 0.05, green: 0.52, blue: 0.24))
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Button(action: {
                            repo.seedDemoFaxHistory()
                        }) {
                            Text("Seed Demo")
                                .font(.caption2)
                                .bold()
                                .foregroundColor(.white)
                        }

                        if !repo.historyList.isEmpty {
                            Button(action: {
                                repo.clearFaxHistory()
                            }) {
                                Text("🗑️ Clear")
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                }

                if repo.historyList.isEmpty {
                    VStack(spacing: 12) {
                        Spacer(minLength: 40)
                        Text("No sent faxes in log yet.")
                            .font(.subheadline)
                            .foregroundColor(.gray)

                        Button(action: {
                            repo.seedDemoFaxHistory()
                        }) {
                            Text("Load Sample History")
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(red: 0.05, green: 0.52, blue: 0.24))
                                .cornerRadius(8)
                        }
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ForEach(repo.historyList) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.recipientName.isEmpty ? "Fax Recipient" : item.recipientName)
                                        .font(.headline)
                                        .bold()
                                        .foregroundColor(.white)

                                    Text("To: \(item.recipientFaxNumber)")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }

                                Spacer()

                                Text(item.status.rawValue)
                                    .font(.caption2)
                                    .bold()
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.green.opacity(0.2))
                                    .cornerRadius(4)
                            }

                            if !item.gatewayMessage.isEmpty {
                                Text("📡 Gateway: \(item.gatewayMessage)")
                                    .font(.caption2)
                                    .fontWeight(.medium)
                                    .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))
                            }

                            Divider().background(Color(red: 0.14, green: 0.21, blue: 0.33))

                            HStack {
                                Text(FaxRepository.formatDate(item.timestampMs))
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                                Spacer()
                                Text("Total: \(item.pageCount) Page\(item.pageCount > 1 ? "s" : "")")
                                    .font(.caption2)
                                    .bold()
                                    .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))
                            }
                        }
                        .padding(12)
                        .background(Color(red: 0.09, green: 0.16, blue: 0.27))
                        .cornerRadius(12)
                    }
                }
            }
            .padding()
        }
    }
}
