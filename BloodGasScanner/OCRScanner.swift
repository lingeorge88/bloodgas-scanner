

import SwiftUI
import VisionKit
import Vision

struct OCRScanner: UIViewControllerRepresentable {
    @Binding var recognizedText: String
    @Binding var isProcessing: Bool
    @Environment(\.presentationMode) var presentationMode

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let documentViewController = VNDocumentCameraViewController()
        documentViewController.delegate = context.coordinator
        return documentViewController
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        var parent: OCRScanner

        init(_ parent: OCRScanner) {
            self.parent = parent
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            parent.isProcessing = true
            let extractedImages = (0..<scan.pageCount).compactMap { i in
                scan.imageOfPage(at: i)
            }
            processImages(images: extractedImages)
        }

        private func processImages(images: [UIImage]) {
            guard let cgImage = images.first?.cgImage else {
                parent.isProcessing = false
                parent.presentationMode.wrappedValue.dismiss()
                return
            }
            let requestHandler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            let recognizeTextRequest = VNRecognizeTextRequest { (request, error) in
                DispatchQueue.main.async {
                    defer {
                        self.parent.isProcessing = false
                        self.parent.presentationMode.wrappedValue.dismiss()
                    }

                    guard let observations = request.results as? [VNRecognizedTextObservation] else {
                        return
                    }
                    let recognizedStrings = observations.compactMap { observation in
                        observation.topCandidates(1).first?.string
                    }
                    self.parent.recognizedText = recognizedStrings.joined(separator: "\n")
                }
            }
            recognizeTextRequest.recognitionLevel = .accurate

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try requestHandler.perform([recognizeTextRequest])
                } catch {
                    print("Failed to perform text recognition request: \(error)")
                    DispatchQueue.main.async {
                        self.parent.isProcessing = false
                        self.parent.presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}

