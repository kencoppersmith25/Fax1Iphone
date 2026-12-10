import Foundation
import UIKit
import PDFKit
import Combine
import Vision

class FaxRepository: ObservableObject {
    
    // Inside FaxRepository properties:
    private var activeFaxTask: URLSessionDataTask?
    private var activeFaxWorkItem: DispatchWorkItem?
    private var activeFaxGeneration: UUID?
    
    func cancelActiveFaxSend() {
        activeFaxGeneration = nil
        activeFaxWorkItem?.cancel()
        activeFaxWorkItem = nil
        activeFaxTask?.cancel()
        activeFaxTask = nil
    }
    
    static let shared = FaxRepository()
    
    private let userDefaults = UserDefaults.standard
    private let keyHistory = "fax_history_json"
    private let keyCredits = "fax_credits"
    private let keySenderName = "sender_name"
    private let keySenderPhone = "sender_phone"
    
    static let telnyxApiKey = Secret.telnyxApiKey
    static let telnyxConnectionId = "3100266062692746457"
    static let defaultStartingCredits = 1
    
    @Published var historyList: [FaxHistoryItem] = []
    @Published var availableCredits: Int = 1
    @Published var isLiveApiEnabled: Bool = true
    
    let pricingPlans = [
        FaxCreditPlan(name: "1-Page Pass", price: "$0.49", pageCredits: 1, description: "Send 1 page ($0.49/page, no subscription)"),
        FaxCreditPlan(name: "5-Page Pack", price: "$1.99", pageCredits: 5, description: "Send up to 5 pages ($0.40/page)"),
        FaxCreditPlan(name: "25-Page Value Pack", price: "$7.99", pageCredits: 25, description: "Best Value! Just $0.32/page. Credits never expire.", isPopular: true),
        FaxCreditPlan(name: "200-Page Business Pack", price: "$49.99", pageCredits: 200, description: "Great Bulk Savings! ($0.25/page)")
    ]
    
    init() {
        loadHistory()
        loadCredits()
    }
    
    func loadHistory() {
        if let data = userDefaults.data(forKey: keyHistory),
           let decoded = try? JSONDecoder().decode([FaxHistoryItem].self, from: data) {
            self.historyList = decoded.sorted { $0.timestampMs > $1.timestampMs }
        } else {
            self.historyList = []
        }
    }
    
    func addHistoryItem(_ item: FaxHistoryItem) {
        var current = historyList
        current.insert(item, at: 0)
        self.historyList = current
        if let data = try? JSONEncoder().encode(current) {
            userDefaults.set(data, forKey: keyHistory)
        }
    }
    
    func clearFaxHistory() {
        userDefaults.removeObject(forKey: keyHistory)
        historyList = []
    }
    
    func seedDemoFaxHistory() {
        clearFaxHistory()
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let item1 = FaxHistoryItem(
            recipientFaxNumber: "+1 (800) 555-0199",
            recipientName: "Acme Medical Records",
            pageCount: 2,
            timestampMs: now - 3600000 * 2,
            status: .delivered,
            isCoverPageIncluded: true,
            attachedFileNames: ["📄 Patient Intake Form.pdf (1 page)"],
            isLiveApiSent: true,
            gatewayMessage: "Telnyx PSTN Dispatched (+18005550199)",
            creditsUsed: 1,
            creditsRemainingAfter: 12
        )
        let item2 = FaxHistoryItem(
            recipientFaxNumber: "+1 (800) 555-0142",
            recipientName: "City Legal Services",
            pageCount: 1,
            timestampMs: now - 3600000 * 26,
            status: .delivered,
            isCoverPageIncluded: true,
            attachedFileNames: [],
            isLiveApiSent: true,
            gatewayMessage: "Telnyx PSTN Dispatched (+18005550142)",
            creditsUsed: 1,
            creditsRemainingAfter: 13
        )
        addHistoryItem(item1)
        addHistoryItem(item2)
    }
    
    func loadCredits() {
        if userDefaults.object(forKey: keyCredits) == nil {
            availableCredits = FaxRepository.defaultStartingCredits
            userDefaults.set(availableCredits, forKey: keyCredits)
        } else {
            availableCredits = userDefaults.integer(forKey: keyCredits)
        }
    }
    
    func addCredits(_ count: Int) {
        let before = availableCredits
        availableCredits += count
        userDefaults.set(availableCredits, forKey: keyCredits)
        print("💳 [Credits] +\(count) (was \(before) -> now \(availableCredits))")
    }
    
    func consumeCredits(_ count: Int = 1) {
        let before = availableCredits
        availableCredits = max(0, availableCredits - count)
        userDefaults.set(availableCredits, forKey: keyCredits)
        print("💳 [Credits] -\(count) (was \(before) -> now \(availableCredits))")
    }

    func resetCreditsToZero() {
        availableCredits = 0
        userDefaults.set(0, forKey: keyCredits)
    }

    func restorePurchases() -> Int {
        if availableCredits < 10 {
            addCredits(15)
        }
        return availableCredits
    }

    func getSavedSenderName() -> String {
        let name = userDefaults.string(forKey: keySenderName) ?? ""
        return name.isEmpty ? "Ken Coppersmith" : name
    }

    func getSavedSenderPhone() -> String {
        let phone = userDefaults.string(forKey: keySenderPhone) ?? ""
        return phone.isEmpty ? "+1 (314) 378-6981" : phone
    }

    func saveSenderInfo(name: String, phone: String) {
        userDefaults.set(name, forKey: keySenderName)
        userDefaults.set(phone, forKey: keySenderPhone)
    }

    func getPreviousRecipients() -> [PreviousRecipient] {
        var list: [PreviousRecipient] = []
        var seen = Set<String>()
        for item in historyList {
            let num = item.recipientFaxNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = num.filter { $0.isNumber }
            if !num.isEmpty && num != "+1 (" && digits.count >= 10 && !seen.contains(num) {
                seen.insert(num)
                let name = item.recipientName.isEmpty ? "Contact" : item.recipientName
                list.append(PreviousRecipient(recipientName: name, recipientFaxNumber: num, lastSentTimestampMs: item.timestampMs))
            }
        }
        return list
    }

    func recognizeTextAndCreatePdf(from image: UIImage, completion: @escaping (String, Data?) -> Void) {
        guard let cgImage = image.cgImage else {
            completion("", nil)
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest { request, error in
                guard error == nil,
                      let observations = request.results as? [VNRecognizedTextObservation] else {
                    DispatchQueue.main.async {
                        completion("", nil)
                    }
                    return
                }

                let recognizedText = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")

                let pdfData = self.createTextPagePdf(text: recognizedText)
                DispatchQueue.main.async {
                    completion(recognizedText, pdfData)
                }
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
        }
    }

    func createTextPagePdf(text: String) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)

        return renderer.pdfData { context in
            context.beginPage()
            let bodyAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13, weight: .regular),
                .foregroundColor: UIColor.black
            ]

            let displayText = text.isEmpty ? "(No text detected during OCR)" : text
            let rect = CGRect(x: 50, y: 50, width: 512, height: 692)
            displayText.draw(in: rect, withAttributes: bodyAttr)
        }
    }

    func createCoverPagePdf(coverData: CoverPageData) -> Data? {
        let pdfMetaData = [
            kCGPDFContextTitle: "Fax Cover Page",
            kCGPDFContextAuthor: coverData.senderName.isEmpty ? "Sender" : coverData.senderName
        ]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]

        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds, format: format)

        let data = renderer.pdfData { (context) in
            context.beginPage()
            let cgContext = context.cgContext

            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 22, weight: .bold),
                .foregroundColor: UIColor(red: 0.04, green: 0.10, blue: 0.18, alpha: 1.0)
            ]
            "FAX TRANSMISSION".draw(at: CGPoint(x: 50, y: 50), withAttributes: titleAttributes)

            cgContext.setStrokeColor(UIColor.gray.cgColor)
            cgContext.setLineWidth(1.5)
            cgContext.move(to: CGPoint(x: 50, y: 80))
            cgContext.addLine(to: CGPoint(x: 562, y: 80))
            cgContext.strokePath()

            var y: CGFloat = 100
            let headerAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .bold),
                .foregroundColor: UIColor(red: 0.0, green: 0.6, blue: 0.5, alpha: 1.0)
            ]
            let bodyAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .regular),
                .foregroundColor: UIColor.black
            ]

            "TO:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            (coverData.recipientName.isEmpty ? "Recipient" : coverData.recipientName).draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 24

            "FAX NUMBER:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            coverData.recipientFaxNumber.draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 34

            "FROM:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            (coverData.senderName.isEmpty ? "Sender" : coverData.senderName).draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 24

            "PHONE:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            (coverData.senderPhoneNumber.isEmpty ? "N/A" : coverData.senderPhoneNumber).draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 34

            "DATE:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            FaxRepository.formatDate(Int64(Date().timeIntervalSince1970 * 1000)).draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 24

            "SUBJECT:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            (coverData.subject.isEmpty ? "Fax Document" : coverData.subject).draw(at: CGPoint(x: 160, y: y), withAttributes: bodyAttr)
            y += 34

            cgContext.setStrokeColor(UIColor.lightGray.cgColor)
            cgContext.setLineWidth(1.0)
            cgContext.move(to: CGPoint(x: 50, y: y))
            cgContext.addLine(to: CGPoint(x: 562, y: y))
            cgContext.strokePath()
            y += 20

            "NOTES / MESSAGE:".draw(at: CGPoint(x: 50, y: y), withAttributes: headerAttr)
            y += 24

            let notesText = coverData.notes.isEmpty ? "Please find attached document." : coverData.notes
            let lines = notesText.components(separatedBy: "\n")
            for line in lines {
                line.draw(at: CGPoint(x: 50, y: y), withAttributes: bodyAttr)
                y += 20
            }

            let footerAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .regular),
                .foregroundColor: UIColor.gray
            ]
            "Generated by Fax1 Mobile".draw(at: CGPoint(x: 50, y: 750), withAttributes: footerAttr)
        }
        return data
    }

    func mergePdfs(coverPdfData: Data?, attachmentPdfs: [Data]) -> Data? {
        let pdfDoc = PDFDocument()
        var pageIndex = 0

        if let coverData = coverPdfData, let coverDoc = PDFDocument(data: coverData) {
            for i in 0..<coverDoc.pageCount {
                if let page = coverDoc.page(at: i) {
                    pdfDoc.insert(page, at: pageIndex)
                    pageIndex += 1
                }
            }
        }

        for pdfData in attachmentPdfs {
            if let doc = PDFDocument(data: pdfData) {
                for i in 0..<doc.pageCount {
                    if let page = doc.page(at: i) {
                        pdfDoc.insert(page, at: pageIndex)
                        pageIndex += 1
                    }
                }
            }
        }

        return pdfDoc.dataRepresentation()
    }

    static func formatUsFaxNumber(_ input: String) -> String {
        var digits = input.filter { $0.isNumber }
        if digits.hasPrefix("1") {
            digits = String(digits.dropFirst())
        }
        if digits.count > 10 {
            digits = String(digits.prefix(10))
        }

        switch digits.count {
        case 0:
            return "+1 ("
        case 1...3:
            return "+1 (\(digits)"
        case 4...6:
            let area = digits.prefix(3)
            let mid = digits.dropFirst(3)
            return "+1 (\(area)) \(mid)"
        default:
            let area = digits.prefix(3)
            let mid = digits.dropFirst(3).prefix(3)
            let end = digits.dropFirst(6)
            return "+1 (\(area)) \(mid)-\(end)"
        }
    }

    static func formatDate(_ timestampMs: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d, yyyy 'at' h:mm a"
        return formatter.string(from: date)
    }

    static func formatDateShort(_ timestampMs: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, h:mm a"
        return formatter.string(from: date)
    }

//    private func pollTelnyxFaxDelivery(
//        faxId: String,
//        attempt: Int,
//        maxAttempts: Int,
//        generation: UUID,
//        completion: @escaping (Bool, String) -> Void
//    ) {
//        guard activeFaxGeneration == generation else { return }
//
//        guard let url = URL(string: "https://api.telnyx.com/v2/faxes/\(faxId)") else {
//            DispatchQueue.main.async {
//                guard self.activeFaxGeneration == generation else { return }
//                self.activeFaxTask = nil
//                completion(false, "Part 2: Invalid fax status URL for ID \(faxId).")
//            }
//            return
//        }
//
//        var request = URLRequest(url: url)
//        request.httpMethod = "GET"
//        request.setValue("Bearer \(FaxRepository.telnyxApiKey)", forHTTPHeaderField: "Authorization")
//
//        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
//            guard let self = self else { return }
//
//            if let error = error {
//                if attempt < maxAttempts {
//                    let workItem = DispatchWorkItem { [weak self] in
//                        self?.pollTelnyxFaxDelivery(
//                            faxId: faxId,
//                            attempt: attempt + 1,
//                            maxAttempts: maxAttempts,
//                            generation: generation,
//                            completion: completion
//                        )
//                    }
//                    DispatchQueue.main.async {
//                        guard self.activeFaxGeneration == generation else { return }
//                        self.activeFaxWorkItem = workItem
//                        DispatchQueue.global().asyncAfter(deadline: .now() + 3.0, execute: workItem)
//                    }
//                    return
//                }
//                DispatchQueue.main.async {
//                    guard self.activeFaxGeneration == generation else { return }
//                    self.activeFaxTask = nil
//                    completion(false, "Part 2: Status check error (\(error.localizedDescription)); delivery not confirmed.")
//                }
//                return
//            }
//
//            var statusString = ""
//            var failureReason = ""
//            if let data = data,
//               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
//               let payload = json["data"] as? [String: Any] {
//                statusString = (payload["status"] as? String)?.lowercased() ?? ""
//                failureReason = (payload["failure_reason"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
//            }
//
//            if statusString == "delivered" {
//                DispatchQueue.main.async {
//                    guard self.activeFaxGeneration == generation else { return }
//                    self.activeFaxTask = nil
//                    self.activeFaxWorkItem = nil
//                    completion(true, "Part 2: Reached the ultimate recipient successfully.")
//                }
//                return
//            }
//
//            if statusString == "failed" {
//                let reasonSuffix = failureReason.isEmpty ? "" : " — \(failureReason)"
//                DispatchQueue.main.async {
//                    guard self.activeFaxGeneration == generation else { return }
//                    self.activeFaxTask = nil
//                    self.activeFaxWorkItem = nil
//                    completion(false, "Part 2: Delivery to ultimate recipient failed\(reasonSuffix).")
//                }
//                return
//            }
//
//            if attempt >= maxAttempts {
//                let latest = statusString.isEmpty ? "in_progress" : statusString
//                let reasonSuffix = failureReason.isEmpty ? "" : " (\(failureReason))"
//                DispatchQueue.main.async {
//                    guard self.activeFaxGeneration == generation else { return }
//                    self.activeFaxTask = nil
//                    self.activeFaxWorkItem = nil
//                    completion(false, "Part 2: Timed out waiting for final delivery confirmation (last status: \(latest)\(reasonSuffix)).")
//                }
//                return
//            }
//
//            let workItem = DispatchWorkItem { [weak self] in
//                self?.pollTelnyxFaxDelivery(
//                    faxId: faxId,
//                    attempt: attempt + 1,
//                    maxAttempts: maxAttempts,
//                    generation: generation,
//                    completion: completion
//                )
//            }
//            DispatchQueue.main.async {
//                guard self.activeFaxGeneration == generation else { return }
//                self.activeFaxWorkItem = workItem
//                DispatchQueue.global().asyncAfter(deadline: .now() + 3.0, execute: workItem)
//            }
//        }
//
//        activeFaxTask = task
//        task.resume()
//    }

    func sendLiveTelnyxFaxWithTwoStageStatus(
            toPhone: String,
            pdfData: Data,
            onGatewayAccepted: @escaping (String) -> Void,
            completion: @escaping (Bool, String) -> Void
        ) {
            cancelActiveFaxSend()
            let generation = UUID()
            activeFaxGeneration = generation

            guard isLiveApiEnabled else {
                onGatewayAccepted("Part 1: Reached the TelNext system successfully (Test Mode).")
                completion(true, "Part 2: Reached the ultimate recipient successfully (Test Mode).")
                return
            }

            let urlString = "https://api.telnyx.com/v2/faxes"
            guard let url = URL(string: urlString) else {
                completion(false, "Invalid API URL")
                return
            }

            let cleanDigits = toPhone.filter { $0.isNumber }
            let cleanTo: String
            if cleanDigits.count == 11 && cleanDigits.hasPrefix("1") {
                cleanTo = "+\(cleanDigits)"
            } else if cleanDigits.count >= 10 {
                cleanTo = "+1\(cleanDigits.suffix(10))"
            } else {
                cleanTo = "+1\(cleanDigits)"
            }

            let effectivePdfData = pdfData.isEmpty ? createTextPagePdf(text: "Fax transmission to \(cleanTo)") : pdfData
            let boundary = "Boundary-\(UUID().uuidString)"

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("Bearer \(FaxRepository.telnyxApiKey)", forHTTPHeaderField: "Authorization")
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

            var body = Data()
            let fields: [(String, String)] = [
                ("connection_id", FaxRepository.telnyxConnectionId),
                ("from", "+17072833145"),
                ("to", cleanTo)
            ]

            for (name, value) in fields {
                body.append("--\(boundary)\r\n".data(using: .utf8)!)
                body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
                body.append("\(value)\r\n".data(using: .utf8)!)
            }

            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"contents\"; filename=\"fax.pdf\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: application/pdf\r\n\r\n".data(using: .utf8)!)
            body.append(effectivePdfData)
            body.append("\r\n".data(using: .utf8)!)
            body.append("--\(boundary)--\r\n".data(using: .utf8)!)
            request.httpBody = body

            let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
                guard let self = self, self.activeFaxGeneration == generation else { return }

                if let error = error {
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        completion(false, "Connection error: \(error.localizedDescription)")
                    }
                    return
                }

                guard let httpResp = response as? HTTPURLResponse, (200...299).contains(httpResp.statusCode) else {
                    let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? "Unknown error"
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        completion(false, "Gateway error: \(text)")
                    }
                    return
                }

                var faxId: String? = nil
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let payload = json["data"] as? [String: Any] {
                    faxId = payload["id"] as? String
                }

                DispatchQueue.main.async {
                    guard self.activeFaxGeneration == generation else { return }
                    onGatewayAccepted("Part 1: Reached the TelNext system successfully.")
                }

                guard let id = faxId, !id.isEmpty else {
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        completion(false, "Part 2: Gateway accepted fax (HTTP \(httpResp.statusCode)), but no fax ID was returned to confirm delivery.")
                    }
                    return
                }

                self.pollTelnyxFaxDelivery(faxId: id, attempt: 1, maxAttempts: 35, generation: generation, completion: completion)
            }

            activeFaxTask = task
            task.resume()
        }

        private func pollTelnyxFaxDelivery(
            faxId: String,
            attempt: Int,
            maxAttempts: Int,
            generation: UUID,
            completion: @escaping (Bool, String) -> Void
        ) {
            guard activeFaxGeneration == generation else { return }

            guard let url = URL(string: "https://api.telnyx.com/v2/faxes/\(faxId)") else {
                DispatchQueue.main.async {
                    guard self.activeFaxGeneration == generation else { return }
                    self.activeFaxTask = nil
                    completion(false, "Part 2: Invalid fax status URL for ID \(faxId).")
                }
                return
            }

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(FaxRepository.telnyxApiKey)", forHTTPHeaderField: "Authorization")

            let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
                guard let self = self else { return }

                if let error = error {
                    if attempt < maxAttempts {
                        let workItem = DispatchWorkItem { [weak self] in
                            self?.pollTelnyxFaxDelivery(
                                faxId: faxId,
                                attempt: attempt + 1,
                                maxAttempts: maxAttempts,
                                generation: generation,
                                completion: completion
                            )
                        }
                        DispatchQueue.main.async {
                            guard self.activeFaxGeneration == generation else { return }
                            self.activeFaxWorkItem = workItem
                            DispatchQueue.global().asyncAfter(deadline: .now() + 3.0, execute: workItem)
                        }
                        return
                    }
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        completion(false, "Part 2: Status check error (\(error.localizedDescription)); delivery not confirmed.")
                    }
                    return
                }

                var statusString = ""
                var failureReason = ""
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let payload = json["data"] as? [String: Any] {
                    statusString = (payload["status"] as? String)?.lowercased() ?? ""
                    failureReason = (payload["failure_reason"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                }

                if statusString == "delivered" {
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        self.activeFaxWorkItem = nil
                        completion(true, "Part 2: Reached the ultimate recipient successfully.")
                    }
                    return
                }

                if statusString == "failed" {
                    let reasonSuffix = failureReason.isEmpty ? "" : " — \(failureReason)"
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        self.activeFaxWorkItem = nil
                        completion(false, "Part 2: Delivery to ultimate recipient failed\(reasonSuffix).")
                    }
                    return
                }

                if attempt >= maxAttempts {
                    let latest = statusString.isEmpty ? "in_progress" : statusString
                    let reasonSuffix = failureReason.isEmpty ? "" : " (\(failureReason))"
                    DispatchQueue.main.async {
                        guard self.activeFaxGeneration == generation else { return }
                        self.activeFaxTask = nil
                        self.activeFaxWorkItem = nil
                        completion(false, "Part 2: Timed out waiting for final delivery confirmation (last status: \(latest)\(reasonSuffix)).")
                    }
                    return
                }

                let workItem = DispatchWorkItem { [weak self] in
                    self?.pollTelnyxFaxDelivery(
                        faxId: faxId,
                        attempt: attempt + 1,
                        maxAttempts: maxAttempts,
                        generation: generation,
                        completion: completion
                    )
                }
                DispatchQueue.main.async {
                    guard self.activeFaxGeneration == generation else { return }
                    self.activeFaxWorkItem = workItem
                    DispatchQueue.global().asyncAfter(deadline: .now() + 3.0, execute: workItem)
                }
            }

            activeFaxTask = task
            task.resume()
        }
    }
