import Foundation

enum FaxStatus: String, Codable {
    case draft = "DRAFT"
    case sending = "SENDING"
    case delivered = "DELIVERED"
    case failed = "FAILED"
}

struct CoverPageData: Codable {
    var recipientName: String = ""
    var recipientFaxNumber: String = "+1 ("
    var senderName: String = ""
    var senderPhoneNumber: String = ""
    var subject: String = "Fax Transmission"
    var notes: String = "Please find attached document(s)."
    var includeCoverPage: Bool = true
}

struct FaxHistoryItem: Identifiable, Codable {
    var id: String = UUID().uuidString
    var recipientFaxNumber: String
    var recipientName: String = ""
    var pageCount: Int = 1
    var timestampMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    var status: FaxStatus = .delivered
    var isCoverPageIncluded: Bool = true
    var pdfFilePath: String = ""
    var attachedFileNames: [String] = []
    var isLiveApiSent: Bool = false
    var gatewayMessage: String = ""
    var creditsUsed: Int = 1
    var creditsRemainingAfter: Int = -1
}

struct FaxCreditPlan: Identifiable {
    var id = UUID()
    var name: String
    var price: String
    var pageCredits: Int
    var description: String
    var isPopular: Bool = false
}

struct PreviousRecipient: Identifiable, Codable {
    var id: String { recipientFaxNumber }
    var recipientName: String
    var recipientFaxNumber: String
    var lastSentTimestampMs: Int64
}

struct AttachedDocumentItem: Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var pageCount: Int
    var pdfData: Data?
    var textContent: String?
}