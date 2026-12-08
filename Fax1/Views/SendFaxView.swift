import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Contacts
import ContactsUI
import PDFKit

struct AttachedFaxItem: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let pageCount: Int
    let pdfData: Data
    let previewImage: UIImage?
}

struct SendFaxView: View {
    @ObservedObject var repo = FaxRepository.shared

    @State private var recipientFaxNumber: String = ""
    @State private var recipientName: String = ""
    @State private var attachedItems: [AttachedFaxItem] = []
    @State private var attachmentStatusNote: String = "No files attached yet — choose an option below"
    @State private var ocrExtractedText: String = ""
    @State private var includeCoverPage: Bool = true
    @State private var isSending: Bool = false
    @State private var isRunningOcr: Bool = false
    @State private var telnyxResponseDialogText: String? = nil
    @State private var lastFailedSendParams: (sendPages: Int, fileNames: [String], msg: String)? = nil
    @State private var showHistorySheet: Bool = false
    @State private var showContactsPicker: Bool = false
    @State private var previewItem: AttachedFaxItem? = nil
    
    // Picker & OCR review states
    @State private var showCameraPicker: Bool = false
    @State private var showPhotoPicker: Bool = false
    @State private var showOcrFileImporter: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var pendingOcrReview: PendingOcrReview? = nil
    @State private var deliverySuccessMessage: String? = nil
    @State private var isGatewayAccepted: Bool = false
    @State private var pendingSuccessHistoryItem: FaxHistoryItem? = nil
    @State private var coverSubject = ""
    @State private var coverNotes = ""
    
  
    var coverData: CoverPageData
    var onSendSuccess: (FaxHistoryItem) -> Void
    
    private var hasValidRecipientNumber: Bool {
        recipientFaxNumber.filter { $0.isNumber }.count >= 10
    }
    
    private var attachmentPageCount: Int {
        attachedItems.reduce(0) { $0 + $1.pageCount }
    }
    
    var totalPages: Int {
        let basePages = attachmentPageCount
        let total = basePages + (includeCoverPage ? 1 : 0)
        return max(1, total)
    }
    
    private enum SendFaxField: Hashable {
        case recipientName
        case phoneNumber
    }

    @FocusState private var activeFaxField: SendFaxField?
    
    private let cardBackground = Color(red: 0.06, green: 0.10, blue: 0.18)
    private let fieldBackground = Color(red: 0.18, green: 0.28, blue: 0.44)
    private let buttonBackground = Color(red: 0.13, green: 0.22, blue: 0.36)
    private let accentTeal = Color(red: 0.39, green: 1.0, blue: 0.85)
    
    var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("📤 Send Fax")
                            .font(.title2)
                            .bold()
                            .foregroundColor(Color(red: 0.05, green: 0.52, blue: 0.24))
                        Spacer()
                        Text("Economy mobile faxing ($0.49/page)")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)
                    }
                    
                    // 1. Recipient Info Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("1. Recipient Information")
                            .font(.headline)
                            .bold()
                            .foregroundColor(Color(red: 0.05, green: 0.52, blue: 0.24))
                        
                        HStack(spacing: 8) {
                            Button(action: { showContactsPicker = true }) {
                                HStack(spacing: 5) {
                                    Image(systemName: "person.crop.circle.fill")
                                    Text("Contacts")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }
                        if !repo.historyList.isEmpty {
                            Button(action: { showHistorySheet = true }) {
                                HStack(spacing: 5) {
                                    Image(systemName: "clock.arrow.circlepath")
                                    Text("History (\(repo.historyList.count))")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(accentTeal)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(accentTeal.opacity(0.45), lineWidth: 1)
                                )
                            }
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("📞 Recipient Fax Number goes here:")
                            .font(.caption)
                            .bold()
                            .foregroundColor(accentTeal)
                        
                        TextField("Enter fax number, e.g. +1 (800) 555-0199", text: $recipientFaxNumber)
                            .padding(12)
                            .background(fieldBackground)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(accentTeal.opacity(0.65), lineWidth: 1.5)
                            )
                            .foregroundColor(.white)
                            .keyboardType(.phonePad)
                            .focused($activeFaxField, equals: .phoneNumber)
                            .onChange(of: recipientFaxNumber) { newValue in
                                let formatted = FaxRepository.formatUsFaxNumber(newValue)
                                if recipientFaxNumber != formatted {
                                    recipientFaxNumber = formatted
                                }
                                let digitCount = formatted.filter(\.isNumber).count
                                if digitCount >= 10 {
                                    activeFaxField = nil
                                    DispatchQueue.main.async {
                                        UIApplication.shared.sendAction(
                                            #selector(UIResponder.resignFirstResponder),
                                            to: nil,
                                            from: nil,
                                            for: nil
                                        )
                                    }
                                }
                            }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("👤 Recipient Name goes here (optional):")
                                .font(.caption)
                                .bold()
                                .foregroundColor(accentTeal)
                            
                            TextField("Enter recipient name or business", text: $recipientName)
                                .padding(12)
                                .background(fieldBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                                )
                                .foregroundColor(.white)
                                .focused($activeFaxField, equals: .recipientName)
                        }
                    }
                    .padding(14)
                    .background(cardBackground)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                    
                    // 2. Attach Document Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("2. Attach Document")
                                .font(.headline)
                                .bold()
                                .foregroundColor(accentTeal)
                            Spacer()
                            if !attachedItems.isEmpty {
                                HStack(spacing: 10) {
                                    Text("\(attachedItems.count) item\(attachedItems.count == 1 ? "" : "s")")
                                        .font(.caption)
                                        .bold()
                                        .foregroundColor(accentTeal)
                                    
                                    Button(action: {
                                        attachedItems.removeAll()
                                    }) {
                                        Text("Clear All")
                                            .font(.caption2)
                                            .bold()
                                            .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.42))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        
                        if attachedItems.isEmpty {
                            Text(attachmentStatusNote)
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.85))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(fieldBackground.opacity(0.6))
                                .cornerRadius(6)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(attachedItems) { item in
                                    HStack(spacing: 10) {
                                        Button(action: {
                                            previewItem = item
                                        }) {
                                            HStack(spacing: 10) {
                                                if let thumb = item.previewImage {
                                                    Image(uiImage: thumb)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 36, height: 46)
                                                        .clipped()
                                                        .cornerRadius(4)
                                                } else {
                                                    Image(systemName: "doc.richtext")
                                                        .frame(width: 36, height: 46)
                                                        .foregroundColor(accentTeal)
                                                }
                                                
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.title)
                                                        .font(.caption)
                                                        .bold()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                    Text("\(item.pageCount) page\(item.pageCount == 1 ? "" : "s") • Tap to preview")
                                                        .font(.caption2)
                                                        .foregroundColor(accentTeal)
                                                }
                                                Spacer()
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        
                                        Button(action: {
                                            removeAttachment(item)
                                        }) {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                                .foregroundColor(.red.opacity(0.9))
                                                .padding(6)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(8)
                                    .background(fieldBackground.opacity(0.75))
                                    .cornerRadius(8)
                                }
                            }
                        }
                        
                        // Top Row: Camera & Photos
                        HStack(spacing: 10) {
                            Button(action: {
                                activeFaxField = nil
                                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                    showCameraPicker = true
                                } else {
                                    attachmentStatusNote = "📷 Camera not available in Simulator (use Photos or PDF/File)"
                                }
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "camera.fill")
                                    Text("Camera")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }
                            
                            Button(action: {
                                activeFaxField = nil
                                showPhotoPicker = true
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "photo.fill")
                                    Text("Photos")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }
                        }
                        
                        // Bottom Row: PDF/File & OCR (iCloud / Files)
                        HStack(spacing: 10) {
                            Button(action: {
                                activeFaxField = nil
                                showFileImporter = true
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.fill")
                                    Text("PDF/File")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }

                            Button(action: {
                                activeFaxField = nil
                                showOcrFileImporter = true
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "icloud.and.arrow.down")
                                    Text("OCR (iCloud)")
                                }
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(buttonBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }
                        }
                        
                        if isRunningOcr {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("Running OCR on selected file...")
                                    .font(.caption2)
                                    .foregroundColor(.white)
                            }
                        }
                        
                        // Split Action Bar: Green Send Fax Now (Left) + Clear Draft / Cancel Fax (Right)
                        GeometryReader { proxy in
                            let cancelWidth: CGFloat = proxy.size.width * 0.34
                            let sendWidth: CGFloat = max(0, proxy.size.width - cancelWidth - 8)
                            let canSend = hasValidRecipientNumber && !isSending && !isRunningOcr
                            
                            HStack(spacing: 8) {
                                Button(action: sendFax) {
                                    HStack(spacing: 6) {
                                        if isSending {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                        } else {
                                            Image(systemName: "paperplane.fill")
                                        }
                                        Text(isSending ? "Sending..." : "Send Fax Now (\(totalPages) page\(totalPages > 1 ? "s" : ""))")
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
                                    }
                                    .font(.headline)
                                    .bold()
                                    .foregroundColor(canSend ? .white : Color(red: 0.06, green: 0.10, blue: 0.18))
                                    .frame(width: sendWidth, height: 64)
                                    .background(canSend ? Color(red: 0.16, green: 0.80, blue: 0.38) : accentTeal.opacity(0.85))
                                    .cornerRadius(12)
                                }
                                .disabled(!canSend)
                                
                                Button(action: handleCancelFaxTapped) {
                                    HStack(spacing: 4) {
                                        Image(systemName: isSending ? "xmark.circle.fill" : "trash.fill")
                                        Text(isSending ? "Cancel Fax" : "Clear Draft")
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .font(.subheadline)
                                    .bold()
                                    .foregroundColor(.white)
                                    .frame(width: cancelWidth, height: 64)
                                    .background(isSending ? Color.red : buttonBackground)
                                    .cornerRadius(12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                    )
                                }
                            }
                        }
                        
                        .frame(height: 64)
                        
                        Toggle("Include PDF Cover Page", isOn: $includeCoverPage)
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .padding(.top, 4)
                        
                        if includeCoverPage {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Cover Page Subject")
                                    .font(.caption)
                                    .bold()
                                    .foregroundColor(.white)
                                
                                TextField("Enter subject", text: $coverSubject)
                                    .textFieldStyle(.roundedBorder)
                                    .foregroundColor(.black)
                                
                                Text("Cover Page Notes")
                                    .font(.caption)
                                    .bold()
                                    .foregroundColor(.white)
                                
                                TextField("Optional notes or message", text: $coverNotes, axis: .vertical)
                                    .lineLimit(2...4)
                                    .textFieldStyle(.roundedBorder)
                                    .foregroundColor(.black)
                            }
                            .padding(10)
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(8)
                        }
                    }
                    
                    .padding(14)
                    .background(cardBackground)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                    
                    // Balance Row
                    HStack {
                        Text("⚡ Balance: \(repo.availableCredits) Pages")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.92))
                        
                        Spacer()
                        
                        Text("🔴 Live API Mode")
                            .font(.caption)
                            .bold()
                            .foregroundColor(Color(red: 0.05, green: 0.52, blue: 0.24))
                    }
                }
                .padding()
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        activeFaxField = nil
                    }
                }
            }
            .onAppear {
                repo.isLiveApiEnabled = true
                if recipientFaxNumber.isEmpty {
                    recipientFaxNumber = coverData.recipientFaxNumber
                    recipientName = coverData.recipientName
                }
            }
            .photosPicker(
                isPresented: $showPhotoPicker,
                selection: $selectedPhotoItems,
                maxSelectionCount: 20,
                matching: .images
            )
            .onChange(of: selectedPhotoItems) { newItems in
                guard !newItems.isEmpty else { return }
                let itemsToProcess = newItems
                selectedPhotoItems = []
                Task {
                    var newlyAdded: [AttachedFaxItem] = []
                    for (idx, item) in itemsToProcess.enumerated() {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let image = UIImage(data: data) {
                            let pdfData = createImagePagePdf(from: image)
                            let preview = renderPreviewImage(from: pdfData) ?? image
                            newlyAdded.append(
                                AttachedFaxItem(
                                    title: "🖼️ Photo \(attachedItems.count + idx + 1)",
                                    pageCount: 1,
                                    pdfData: pdfData,
                                    previewImage: preview
                                )
                            )
                        }
                    }
                    await MainActor.run {
                        attachedItems.append(contentsOf: newlyAdded)
                    }
                }
            }
            .fileImporter(
                isPresented: $showOcrFileImporter,
                allowedContentTypes: [.image, .pdf],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    Task {
                        await MainActor.run { isRunningOcr = true }
                        let gainedAccess = url.startAccessingSecurityScopedResource()
                        defer {
                            if gainedAccess { url.stopAccessingSecurityScopedResource() }
                        }
                        
                        guard let data = try? Data(contentsOf: url) else {
                            await MainActor.run {
                                isRunningOcr = false
                                attachmentStatusNote = "Could not read \(url.lastPathComponent)."
                            }
                            return
                        }
                        
                        let fileName = url.lastPathComponent
                        if let image = UIImage(data: data) {
                            let originalPdf = createImagePagePdf(from: image)
                            let originalPreview = renderPreviewImage(from: originalPdf) ?? image
                            repo.recognizeTextAndCreatePdf(from: image) { text, pdfData in
                                let finalText = text.isEmpty ? "(No text detected during OCR)" : text
                                let textPdf = pdfData ?? repo.createTextPagePdf(text: finalText)
                                DispatchQueue.main.async {
                                    self.ocrExtractedText = finalText
                                    self.isRunningOcr = false
                                    self.pendingOcrReview = PendingOcrReview(
                                        fileName: fileName,
                                        extractedText: finalText,
                                        textPdfData: textPdf,
                                        originalPdfData: originalPdf,
                                        originalPageCount: 1,
                                        originalPreviewImage: originalPreview
                                    )
                                }
                            }
                        } else if url.pathExtension.lowercased() == "pdf",
                                  let doc = PDFDocument(data: data),
                                  let firstPage = doc.page(at: 0) {
                            let bounds = firstPage.bounds(for: .mediaBox)
                            let pageImage = firstPage.thumbnail(of: bounds.size, for: .mediaBox)
                            let pageCount = max(1, doc.pageCount)
                            let originalPreview = renderPreviewImage(from: data)
                            repo.recognizeTextAndCreatePdf(from: pageImage) { text, pdfData in
                                let finalText = text.isEmpty ? "(No text detected during OCR)" : text
                                let textPdf = pdfData ?? repo.createTextPagePdf(text: finalText)
                                DispatchQueue.main.async {
                                    self.ocrExtractedText = finalText
                                    self.isRunningOcr = false
                                    self.pendingOcrReview = PendingOcrReview(
                                        fileName: fileName,
                                        extractedText: finalText,
                                        textPdfData: textPdf,
                                        originalPdfData: data,
                                        originalPageCount: pageCount,
                                        originalPreviewImage: originalPreview
                                    )
                                }
                            }
                        } else {
                            await MainActor.run {
                                isRunningOcr = false
                                attachmentStatusNote = "Unsupported file type for OCR: \(fileName)"
                            }
                        }
                    }
                case .failure(let error):
                    attachmentStatusNote = "iCloud OCR selection cancelled or failed: \(error.localizedDescription)"
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.pdf, .plainText, .image],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    var newlyAdded: [AttachedFaxItem] = []
                    for url in urls {
                        let gainedAccess = url.startAccessingSecurityScopedResource()
                        defer {
                            if gainedAccess { url.stopAccessingSecurityScopedResource() }
                        }
                        guard let data = try? Data(contentsOf: url) else { continue }
                        
                        let lowerName = url.lastPathComponent.lowercased()
                        if lowerName.hasSuffix(".pdf"), let doc = PDFDocument(data: data) {
                            let pages = max(1, doc.pageCount)
                            newlyAdded.append(
                                AttachedFaxItem(
                                    title: "📄 \(url.lastPathComponent)",
                                    pageCount: pages,
                                    pdfData: data,
                                    previewImage: renderPreviewImage(from: data)
                                )
                            )
                        } else if let image = UIImage(data: data) {
                            let pdfData = createImagePagePdf(from: image)
                            newlyAdded.append(
                                AttachedFaxItem(
                                    title: "🖼️ \(url.lastPathComponent)",
                                    pageCount: 1,
                                    pdfData: pdfData,
                                    previewImage: renderPreviewImage(from: pdfData) ?? image
                                )
                            )
                        } else if let textContent = String(data: data, encoding: .utf8) {
                            let pdfData = repo.createTextPagePdf(text: textContent)
                            newlyAdded.append(
                                AttachedFaxItem(
                                    title: "📃 \(url.lastPathComponent)",
                                    pageCount: 1,
                                    pdfData: pdfData,
                                    previewImage: renderPreviewImage(from: pdfData)
                                )
                            )
                        }
                    }
                    attachedItems.append(contentsOf: newlyAdded)
                case .failure:
                    break
                }
            }
            .sheet(item: $pendingOcrReview) { review in
                OcrSelectionSheet(
                    review: review,
                    onSelectTextOnly: {
                        attachedItems.append(
                            AttachedFaxItem(
                                title: "📝 Text: \(review.fileName)",
                                pageCount: 1,
                                pdfData: review.textPdfData,
                                previewImage: renderPreviewImage(from: review.textPdfData)
                            )
                        )
                        pendingOcrReview = nil
                    },
                    onSelectFileOnly: {
                        attachedItems.append(
                            AttachedFaxItem(
                                title: "📎 File: \(review.fileName)",
                                pageCount: review.originalPageCount,
                                pdfData: review.originalPdfData,
                                previewImage: review.originalPreviewImage
                            )
                        )
                        pendingOcrReview = nil
                    },
                    onSelectBoth: {
                        attachedItems.append(
                            AttachedFaxItem(
                                title: "📝 Text: \(review.fileName)",
                                pageCount: 1,
                                pdfData: review.textPdfData,
                                previewImage: renderPreviewImage(from: review.textPdfData)
                            )
                        )
                        attachedItems.append(
                            AttachedFaxItem(
                                title: "📎 File: \(review.fileName)",
                                pageCount: review.originalPageCount,
                                pdfData: review.originalPdfData,
                                previewImage: review.originalPreviewImage
                            )
                        )
                        pendingOcrReview = nil
                    },
                    onDisregard: {
                        pendingOcrReview = nil
                    }
                )
            }
            .sheet(isPresented: $showCameraPicker) {
                CameraPickerView { image in
                    let pdfData = createImagePagePdf(from: image)
                    attachedItems.append(
                        AttachedFaxItem(
                            title: "📷 Camera Photo \(attachedItems.count + 1)",
                            pageCount: 1,
                            pdfData: pdfData,
                            previewImage: renderPreviewImage(from: pdfData) ?? image
                        )
                    )
                }
            }
            .sheet(item: $previewItem) { item in
                AttachmentPreviewSheet(item: item) {
                    removeAttachment(item)
                    previewItem = nil
                }
            }
            .sheet(isPresented: $showContactsPicker) {
                ContactPickerView { name, phone in
                    if !name.isEmpty {
                        recipientName = name
                    }
                    if !phone.isEmpty {
                        recipientFaxNumber = FaxRepository.formatUsFaxNumber(phone)
                    }
                }
            }

            .sheet(isPresented: $showHistorySheet) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Past Fax Transmissions")
                            .font(.headline)
                            .bold()
                        Spacer()
                        Button("Back to Home") {
                            showHistorySheet = false
                        }
                        .font(.subheadline)
                        .bold()
                        .foregroundColor(Color(red: 0.05, green: 0.52, blue: 0.24))
                    }
                    
                    List(repo.historyList) { item in
                        Button(action: {
                            recipientName = item.recipientName
                            recipientFaxNumber = item.recipientFaxNumber
                            showHistorySheet = false
                        }) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.recipientName.isEmpty ? "Fax Recipient" : item.recipientName)
                                    .font(.body)
                                    .bold()
                                Text(item.recipientFaxNumber)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("\(FaxRepository.formatDateShort(item.timestampMs)) • \(item.pageCount) page\(item.pageCount > 1 ? "s" : "")")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    Button(action: {
                        showHistorySheet = false
                    }) {
                        Label("Back to Home — Send Another Fax", systemImage: "house.fill")
                            .font(.headline)
                            .bold()
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(Color.green)
                            .cornerRadius(12)
                    }
                }
                .padding()
            }

            .sheet(item: Binding<AlertItem?>(
                get: { deliverySuccessMessage.map { AlertItem(message: $0) } },
                set: { _ in deliverySuccessMessage = nil }
            )) { successItem in
                VStack(spacing: 20) {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 88, height: 88)
                        .foregroundColor(.green)
                    
                    Text("Fax Delivered!")
                        .font(.title)
                        .bold()
                    
                    Text(successItem.message)
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                    
                    Spacer()
                    
                    Button(action: {
                        let itemToNotify = pendingSuccessHistoryItem
                        pendingSuccessHistoryItem = nil
                        deliverySuccessMessage = nil
                        if let item = itemToNotify {
                            onSendSuccess(item)
                        }
                    }) {
                        Label("Back to Home", systemImage: "house.fill")
                            .font(.headline)
                            .bold()
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(Color.green)
                            .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                }
                .padding()
            }

            .alert(item: Binding<AlertItem?>(
                get: { telnyxResponseDialogText.map { AlertItem(message: $0) } },
                set: { _ in telnyxResponseDialogText = nil }
            )) { alertItem in
                if isSending {
                    return Alert(
                        title: Text("📡 Fax Sent to Gateway"),
                        message: Text("\(alertItem.message)\n\nDelivery can take up to a minute. You can keep waiting or tap Don't Wait to move on while it finishes in the background."),
                        primaryButton: .default(Text("Don't Wait — Continue")) {
                            continueWithoutWaiting()
                        },
                        secondaryButton: .cancel(Text("Keep Waiting"))
                    )
                } else if lastFailedSendParams != nil {
                    return Alert(
                        title: Text("📡 Delivery Not Confirmed"),
                        message: Text("\(alertItem.message)\n\nNo credits were deducted. You can resend now or use an alternative delivery method."),
                        primaryButton: .default(Text("Resend Fax")) {
                            sendFax()
                        },
                        secondaryButton: .cancel(Text("Close"))
                    )
                } else {
                    return Alert(
                        title: Text("📡 TelNext / Fax Status"),
                        message: Text(alertItem.message),
                        dismissButton: .default(Text("OK"))
                    )
                }
            }
        }
    }
    
    private func continueWithoutWaiting() {
        isSending = false
        isGatewayAccepted = false
        telnyxResponseDialogText = nil
        resetFormToCleanSlate()
        attachmentStatusNote = "Previous fax finishing in background — ready for a new fax"
    }
    
        private func handleCancelFaxTapped() {
            if isSending {
                cancelFaxSend()
            } else {
                resetFormToCleanSlate()
                attachmentStatusNote = "Fax draft cleared — ready for a fresh fax"
            }
        }
        
        private func resetFormToCleanSlate() {
            recipientFaxNumber = ""
            recipientName = ""
            coverSubject = ""
            coverNotes = ""
            attachedItems.removeAll()
            ocrExtractedText = ""
            pendingOcrReview = nil
            lastFailedSendParams = nil
            attachmentStatusNote = "No files attached yet — choose an option below"
        }
        
        private func cancelFaxSend() {
            repo.cancelActiveFaxSend()
            isSending = false
            isGatewayAccepted = false
            telnyxResponseDialogText = "Fax send canceled locally. Check History and Balance before trying again; a fax already accepted by the gateway may still transmit."
        }

        private func removeAttachment(_ item: AttachedFaxItem) {
        attachedItems.removeAll { $0.id == item.id }
    }
    
    private func renderPreviewImage(from pdfData: Data) -> UIImage? {
        guard let doc = PDFDocument(data: pdfData), let page = doc.page(at: 0) else {
            return nil
        }
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        return page.thumbnail(of: size, for: .mediaBox)
    }
    
    private func createImagePagePdf(from image: UIImage) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        
        return renderer.pdfData { context in
            context.beginPage()
            let maxRect = CGRect(x: 36, y: 36, width: 540, height: 720)
            let imageSize = image.size
            guard imageSize.width > 0, imageSize.height > 0 else { return }
            
            let widthRatio = maxRect.width / imageSize.width
            let heightRatio = maxRect.height / imageSize.height
            let scale = min(widthRatio, heightRatio)
            let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
            let drawOrigin = CGPoint(
                x: maxRect.midX - drawSize.width / 2.0,
                y: maxRect.midY - drawSize.height / 2.0
            )
            image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        }
    }
    
    private func sendFax() {
        guard hasValidRecipientNumber else { return }
        isSending = true
        isGatewayAccepted = false
        lastFailedSendParams = nil
        
        let snapshotRecipientNumber = recipientFaxNumber
        let snapshotRecipientName = recipientName.isEmpty ? "Fax Recipient" : recipientName
        let snapshotIncludeCover = includeCoverPage
        let sendPages = totalPages
        let effectiveSenderName = coverData.senderName.isEmpty ? repo.getSavedSenderName() : coverData.senderName
        let effectiveSenderPhone = coverData.senderPhoneNumber.isEmpty ? repo.getSavedSenderPhone() : coverData.senderPhoneNumber
        
        let effectiveSubject = coverSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? coverData.subject
            : coverSubject
        let effectiveNotes = coverNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? coverData.notes
            : coverNotes
        
        let updatedCover = CoverPageData(
            recipientName: recipientName,
            recipientFaxNumber: recipientFaxNumber,
            senderName: effectiveSenderName,
            senderPhoneNumber: effectiveSenderPhone,
            subject: effectiveSubject,
            notes: effectiveNotes,
            includeCoverPage: includeCoverPage
        )
        
        let coverPdfData = includeCoverPage ? repo.createCoverPagePdf(coverData: updatedCover) : nil
        let attachments = attachedItems.map(\.pdfData)
        let finalPdfData = repo.mergePdfs(coverPdfData: coverPdfData, attachmentPdfs: attachments) ?? coverPdfData ?? Data()
        let fileNames = attachedItems.map(\.title)
        let part1SuccessMsg = "Part 1: Reached the TelNext system successfully."
        
        repo.sendLiveTelnyxFaxWithTwoStageStatus(
            toPhone: snapshotRecipientNumber,
            pdfData: finalPdfData,
            onGatewayAccepted: { gatewayMsg in
                guard self.isSending else { return }
                self.isGatewayAccepted = true
                self.telnyxResponseDialogText = "\(gatewayMsg)\nPart 2: Checking delivery to ultimate recipient..."
            },
            completion: { didDeliver, detailMsg in
                // TEMPORARY TEST PAUSE: holds Part 2 completion for 6s so the "Don't Wait" alert stays visible.
                // Remove this DispatchQueue.main.asyncAfter block after testing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) {
                    let wasStillWaitingOnScreen = self.isSending
                    let combinedStatus = "\(part1SuccessMsg)\n\(detailMsg)"
                    
                    if didDeliver {
                        self.repo.consumeCredits(sendPages)
                        self.lastFailedSendParams = nil
                    } else if wasStillWaitingOnScreen {
                        self.lastFailedSendParams = (sendPages: sendPages, fileNames: fileNames, msg: combinedStatus)
                    }
                    
                    let item = FaxHistoryItem(
                        recipientFaxNumber: snapshotRecipientNumber,
                        recipientName: snapshotRecipientName,
                        pageCount: sendPages,
                        timestampMs: Int64(Date().timeIntervalSince1970 * 1000),
                        status: didDeliver ? .delivered : .failed,
                        isCoverPageIncluded: snapshotIncludeCover,
                        attachedFileNames: fileNames,
                        isLiveApiSent: true,
                        gatewayMessage: combinedStatus,
                        creditsUsed: didDeliver ? sendPages : 0,
                        creditsRemainingAfter: self.repo.availableCredits
                    )
                    
                    self.repo.addHistoryItem(item)
                    self.isSending = false
                    self.isGatewayAccepted = false
                    
                    if wasStillWaitingOnScreen {
                        self.telnyxResponseDialogText = nil
                        if didDeliver {
                            self.pendingSuccessHistoryItem = item
                            self.deliverySuccessMessage = combinedStatus
                            self.resetFormToCleanSlate()
                        } else {
                            self.telnyxResponseDialogText = combinedStatus
                        }
                    }
                }
            }
        )
    }

    struct AttachmentPreviewSheet: View {
        let item: AttachedFaxItem
        let onRemove: () -> Void
        
        @Environment(\.dismiss) private var dismiss
        @State private var viewMode: PreviewMode = .visual
        @State private var currentPageIndex: Int = 0
        
        enum PreviewMode: String, CaseIterable {
            case visual = "Page Preview"
            case text = "Text"
        }
        
        private var pdfDocument: PDFDocument? {
            PDFDocument(data: item.pdfData)
        }
        
        private var totalPagesInDoc: Int {
            max(1, pdfDocument?.pageCount ?? item.pageCount)
        }
        
        private var currentPageImage: UIImage? {
            if let doc = pdfDocument, let page = doc.page(at: min(currentPageIndex, max(0, doc.pageCount - 1))) {
                let bounds = page.bounds(for: .mediaBox)
                let scale: CGFloat = 2.0
                let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
                return page.thumbnail(of: size, for: .mediaBox)
            }
            return item.previewImage
        }
        
        private var extractedText: String {
            guard let doc = pdfDocument else {
                return "No text layer available for this attachment."
            }
            var pagesText: [String] = []
            for index in 0..<doc.pageCount {
                if let page = doc.page(at: index) {
                    let pageStr = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !pageStr.isEmpty {
                        pagesText.append("— Page \(index + 1) —\n\(pageStr)")
                    }
                }
            }
            if pagesText.isEmpty {
                return "No selectable text found in this document (for example, a scanned or image-only page). Switch to Page Preview to inspect it visually."
            }
            return pagesText.joined(separator: "\n\n")
        }
        
        var body: some View {
            NavigationView {
                VStack(spacing: 12) {
                    Picker("View Mode", selection: $viewMode) {
                        ForEach(PreviewMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    if viewMode == .visual {
                        if totalPagesInDoc > 1 {
                            HStack {
                                Button(action: {
                                    currentPageIndex = max(0, currentPageIndex - 1)
                                }) {
                                    Image(systemName: "chevron.left")
                                }
                                .disabled(currentPageIndex == 0)
                                
                                Spacer()
                                Text("Page \(currentPageIndex + 1) of \(totalPagesInDoc)")
                                    .font(.caption)
                                    .bold()
                                Spacer()
                                
                                Button(action: {
                                    currentPageIndex = min(totalPagesInDoc - 1, currentPageIndex + 1)
                                }) {
                                    Image(systemName: "chevron.right")
                                }
                                .disabled(currentPageIndex >= totalPagesInDoc - 1)
                            }
                            .padding(.horizontal)
                        }
                        
                        ScrollView {
                            VStack(spacing: 16) {
                                if let image = currentPageImage {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxWidth: .infinity)
                                        .cornerRadius(8)
                                        .shadow(radius: 4)
                                } else {
                                    Text("Preview unavailable for this attachment (\(item.pageCount) page\(item.pageCount == 1 ? "" : "s")).")
                                        .foregroundColor(.secondary)
                                        .padding()
                                }
                            }
                            .padding()
                        }
                    } else {
                        ScrollView {
                            Text(extractedText)
                                .font(.system(.body, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .textSelection(.enabled)
                        }
                    }
                }
                .navigationTitle(item.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Remove", role: .destructive) {
                            onRemove()
                        }
                    }
                }
            }
        }
    }
    
    struct ContactPickerView: UIViewControllerRepresentable {
        var onContactSelected: (String, String) -> Void
        @Environment(\.dismiss) private var dismiss
        
        func makeUIViewController(context: Context) -> CNContactPickerViewController {
            let picker = CNContactPickerViewController()
            picker.delegate = context.coordinator
            return picker
        }
        
        func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}
        
        func makeCoordinator() -> Coordinator {
            Coordinator(self)
        }
        
        final class Coordinator: NSObject, CNContactPickerDelegate {
            let parent: ContactPickerView
            init(_ parent: ContactPickerView) { self.parent = parent }
            
            func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
                let fullName = [contact.givenName, contact.familyName]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                let displayName = fullName.isEmpty ? contact.organizationName : fullName
                
                let phone = contact.phoneNumbers.first?.value.stringValue ?? ""
                parent.onContactSelected(displayName, phone)
                parent.dismiss()
            }
            
            func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
                parent.dismiss()
            }
        }
    }
    
    struct CameraPickerView: UIViewControllerRepresentable {
        var onImagePicked: (UIImage) -> Void
        @Environment(\.dismiss) private var dismiss
        
        func makeUIViewController(context: Context) -> UIImagePickerController {
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.delegate = context.coordinator
            return picker
        }
        
        func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
        
        func makeCoordinator() -> Coordinator {
            Coordinator(self)
        }
        
        final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
            let parent: CameraPickerView
            init(_ parent: CameraPickerView) { self.parent = parent }
            
            func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
                if let image = info[.originalImage] as? UIImage {
                    parent.onImagePicked(image)
                }
                parent.dismiss()
            }
            
            func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
                parent.dismiss()
            }
        }
    }
    
    struct AlertItem: Identifiable {
        var id = UUID()
        var message: String
    }
    
    struct PendingOcrReview: Identifiable {
        let id = UUID()
        let fileName: String
        let extractedText: String
        let textPdfData: Data
        let originalPdfData: Data
        let originalPageCount: Int
        let originalPreviewImage: UIImage?
    }
    
    struct OcrSelectionSheet: View {
        let review: PendingOcrReview
        let onSelectTextOnly: () -> Void
        let onSelectFileOnly: () -> Void
        let onSelectBoth: () -> Void
        let onDisregard: () -> Void
        
        var body: some View {
            NavigationView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Here's the text.")
                        .font(.headline)
                        .bold()
                    
                    ScrollView {
                        Text(review.extractedText)
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 240)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                    
                    Text("Here are your choices:")
                        .font(.subheadline)
                        .bold()
                    
                    VStack(spacing: 10) {
                        Button(action: onSelectTextOnly) {
                            Text("1. Select the text only as an attachment")
                                .font(.subheadline)
                                .bold()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.blue.opacity(0.15))
                                .cornerRadius(8)
                        }
                        
                        Button(action: onSelectFileOnly) {
                            Text("2. Select the file only as an attachment")
                                .font(.subheadline)
                                .bold()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.blue.opacity(0.15))
                                .cornerRadius(8)
                        }
                        
                        Button(action: onSelectBoth) {
                            Text("3. Select both")
                                .font(.subheadline)
                                .bold()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.blue.opacity(0.15))
                                .cornerRadius(8)
                        }
                        
                        Button(role: .destructive, action: onDisregard) {
                            Text("4. Disregard, do not attach it")
                                .font(.subheadline)
                                .bold()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.red.opacity(0.15))
                                .cornerRadius(8)
                        }
                    }
                }
                .padding()
                .navigationTitle(review.fileName)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
