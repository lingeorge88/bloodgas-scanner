import SwiftUI

struct ContentView: View {
    @State private var recognizedText = "Scan a document to see the results."
    @State private var selectedTestType = 0
    @State private var isShowingScanner = false
    @State private var isProcessing = false
    @State private var analyzedResults: [BloodGasValue] = []
    @State private var isShowingShareSheet = false

    private let testTypes = ["Arterial", "Venous"]
    private let analyzer = BloodGasAnalyzer()

    // -------- Units + formatting (UI-only) --------
    private let units: [String: String] = [
        "pH": "",
        "pCO2": " mmHg",
        "pO2":  " mmHg",
        "HCO3": " mmol/L",
        "BE":   " mmol/L"
    ]

    private func unit(for name: String) -> String {
        units[name] ?? ""
    }

    private func formattedValue(_ result: BloodGasValue) -> String {
        switch result.name {
        case "pH":
            return String(format: "%.3f", result.value)   // pH like 7.418
        case "BE":
            return String(format: "%.1f", result.value)   // BE usually 1 decimal
        default:
            return String(format: "%.1f", result.value)   // pCO2/pO2/HCO3
        }
    }
    // ----------------------------------------------

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {

                // Test type picker
                Picker("Test Type", selection: $selectedTestType) {
                    ForEach(0..<testTypes.count, id: \.self) { i in
                        Text(testTypes[i]).tag(i)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal)

                // OCR text preview
                GroupBox("OCR Text") {
                    ScrollView {
                        Text(recognizedText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(.top, 4)
                    }
                    .frame(minHeight: 120, maxHeight: 220)
                }
                .padding(.horizontal)

                // Action buttons
                HStack(spacing: 12) {
                    Button {
                        isShowingScanner = true
                        isProcessing = true
                    } label: {
                        Label("Scan", systemImage: "camera.viewfinder")
                    }

                    Button {
                        analyzeNow()
                    } label: {
                        Label("Analyze", systemImage: "waveform.path.ecg")
                    }
                    .disabled(recognizedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Spacer()

                    Button {
                        isShowingShareSheet = true
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .disabled(analyzedResults.isEmpty)
                }
                .padding(.horizontal)

                // Results (units shown in UI; critical highlighted)
                GroupBox("Results") {
                    if analyzedResults.isEmpty {
                        Text("No results yet. Scan and Analyze to extract values.")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        List(analyzedResults, id: \.name) { result in
                            HStack(spacing: 12) {
                                // Colored dot indicator for critical status
                                Circle()
                                    .frame(width: 10, height: 10)
                                    .foregroundColor(result.isCritical ? .red : .green)
                                    .opacity(result.isCritical ? 0.9 : 0.5)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(result.name)
                                        .font(.headline)
                                    Text("\(formattedValue(result))\(unit(for: result.name))")
                                        .font(.subheadline)
                                        .foregroundColor(result.isCritical ? .red : .secondary)
                                }

                                Spacer()

                                if result.isCritical {
                                    Text("Critical")
                                        .font(.caption2)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.red.opacity(0.15))
                                        .foregroundColor(.red)
                                        .cornerRadius(8)
                                }
                            }
                        }
                        .listStyle(.plain)
                        .frame(minHeight: 160, maxHeight: 260)
                    }
                }
                .padding(.horizontal)

                // Progress hint
                if isProcessing {
                    ProgressView("Processing…")
                        .padding(.bottom, 8)
                }

                Spacer(minLength: 10)
            }
            .navigationTitle("Blood Gas Scanner")
            .sheet(isPresented: $isShowingScanner) {
                // IMPORTANT: Pass BOTH bindings to fix the init error
                OCRScanner(recognizedText: $recognizedText, isProcessing: $isProcessing)
            }
            .sheet(isPresented: $isShowingShareSheet) {
                // Export stays the same style (no units added here)
                ShareSheet(activityItems: [generateReport()])
            }
        }
    }

    private func analyzeNow() {
        isProcessing = true
        DispatchQueue.global(qos: .userInitiated).async {
            let testType: BloodGasAnalyzer.TestType = (selectedTestType == 0) ? .arterial : .venous
            let results = analyzer.analyze(text: recognizedText, for: testType)

            DispatchQueue.main.async {
                self.analyzedResults = results
                self.isProcessing = false
            }
        }
    }

    // Export report: unchanged (no units appended)
    private func generateReport() -> String {
        var report = "Blood Gas Report\n"
        report += "Test Type: \(testTypes[selectedTestType])\n\n"
        for result in analyzedResults {
            let valueString: String
            switch result.name {
            case "pH":
                valueString = String(format: "%.3f", result.value)
            case "BE":
                valueString = String(format: "%.1f", result.value)
            default:
                valueString = String(format: "%.1f", result.value)
            }
            report += "\(result.name): \(valueString)\(result.isCritical ? " (Critical)" : "")\n"
        }
        report += "\nRecognized OCR Text:\n\(recognizedText)\n"
        return report
    }
}

// MARK: - ShareSheet (unchanged)
struct ShareSheet: UIViewControllerRepresentable {
    typealias Callback = (_ activityType: UIActivity.ActivityType?, _ completed: Bool, _ returnedItems: [Any]?, _ error: Error?) -> Void

    let activityItems: [Any]
    let applicationActivities: [UIActivity]? = nil
    let excludedActivityTypes: [UIActivity.ActivityType]? = nil
    let callback: Callback? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: applicationActivities
        )
        controller.excludedActivityTypes = excludedActivityTypes
        controller.completionWithItemsHandler = callback
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
        // no-op
    }
}
