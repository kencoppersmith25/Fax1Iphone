import SwiftUI

struct CoverPageEditView: View {
    @Binding var coverData: CoverPageData

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading) {
                    Text("📄 Free PDF Cover Page")
                        .font(.title2)
                        .bold()
                        .foregroundColor(.white)
                    Text("Generate a professional cover letter rendered cleanly into PDF format")
                        .font(.caption)
                        .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Recipient Information")
                        .font(.headline)
                        .bold()
                        .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))

                    TextField("To (Recipient Name)", text: $coverData.recipientName)
                        .padding(8)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)

                    TextField("To Fax Number", text: $coverData.recipientFaxNumber)
                        .padding(8)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)
                        .keyboardType(.phonePad)

                    Divider().background(Color.gray)

                    Text("Sender Information")
                        .font(.headline)
                        .bold()
                        .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))

                    TextField("From (Your Name)", text: $coverData.senderName)
                        .padding(8)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)

                    TextField("Your Phone Number", text: $coverData.senderPhoneNumber)
                        .padding(8)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)
                        .keyboardType(.phonePad)

                    Divider().background(Color.gray)

                    Text("Subject & Notes")
                        .font(.headline)
                        .bold()
                        .foregroundColor(Color(red: 0.39, green: 1.0, blue: 0.85))

                    TextField("Subject (e.g. Signed Lease Agreement)", text: $coverData.subject)
                        .padding(8)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)

                    TextEditor(text: $coverData.notes)
                        .frame(height: 100)
                        .padding(4)
                        .background(Color(red: 0.08, green: 0.15, blue: 0.25))
                        .cornerRadius(6)
                        .foregroundColor(.white)

                    Button(action: {
                        // PDF Generated
                    }) {
                        HStack {
                            Image(systemName: "doc.text.fill")
                            Text("Generate & Preview PDF Cover Page")
                        }
                        .font(.subheadline)
                        .bold()
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(10)
                        .background(Color(red: 0.39, green: 1.0, blue: 0.85))
                        .cornerRadius(8)
                    }
                }
                .padding(12)
                .background(Color(red: 0.09, green: 0.16, blue: 0.27))
                .cornerRadius(12)
            }
            .padding()
        }
    }
}