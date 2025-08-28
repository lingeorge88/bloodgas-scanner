import Foundation

struct BloodGasValue {
    let name: String
    let value: Double
    let isCritical: Bool
}

class BloodGasAnalyzer {
    enum TestType {
        case arterial
        case venous
    }

    private let criticalRanges: [TestType: [String: (min: Double, max: Double)]] = [
        .arterial: [
            "pH": (7.35, 7.45),
            "pCO2": (35, 45),
            "pO2": (80, 100),
            "HCO3": (22, 26),
            "BE": (-2, 2)
        ],
        .venous: [
            "pH": (7.31, 7.41),
            "pCO2": (40, 50),
            "pO2": (30, 50),
            "HCO3": (22, 26),
            "BE": (-2, 2)
        ]
    ]

    func analyze(text: String, for testType: TestType) -> [BloodGasValue] {
        let rawLines = text.components(separatedBy: .newlines)

        // Anchor on "Blood gas values"
        let anchorIndex: Int? = {
            for (i, line) in rawLines.enumerated() {
                let l = line.lowercased().replacingOccurrences(of: " ", with: "")
                if l.contains("bloodgasvalues") { return i }
            }
            return nil
        }()

        // Regex for numbers
        let numberRegex = try! NSRegularExpression(
            pattern: #"(?<![A-Za-z0-9/+-])[-+]?\d{1,4}(?:\.\d{1,4})?(?![A-Za-z0-9/])"#
        )

        func shouldSkip(_ line: String) -> Bool {
            let lc = line.lowercased()
            if lc.contains("°c") { return true }
            if lc.contains("%")  { return true }
            if line.contains("/") { return true }
            return false
        }

        // Extract first N numbers after start, with filters
        func firstNumbers(after start: Int?, want count: Int) -> [Double] {
            let begin = (start ?? -1) + 1
            var vals: [Double] = []
            guard begin < rawLines.count else { return vals }

            outer: for i in begin..<rawLines.count {
                let line = rawLines[i]
                if shouldSkip(line) { continue }

                let ns = line as NSString
                let full = NSRange(location: 0, length: ns.length)
                let matches = numberRegex.matches(in: line, range: full)

                for m in matches {
                    if let r = Range(m.range, in: line) {
                        let token = String(line[r])

                        // --- NEW FILTERS ---
                        // Skip if inside parentheses or quotes
                        if line.contains("(\(token)") || line.contains("\"\(token)") { continue }
                        // Parse as Double
                        if let v = Double(token) {
                            // Extra check for pH: prefer 3+ decimals (to avoid 7.3 from cCa line)
                            if vals.count == 0 { // first slot = pH
                                let decimals = token.split(separator: ".").last?.count ?? 0
                                if decimals < 3 { continue }
                            }
                            vals.append(v)
                            if vals.count == count { break outer }
                        }
                    }
                }
            }
            return vals
        }

        let orderedLabels = ["pH", "pCO2", "pO2", "HCO3", "BE"]
        var numbers = firstNumbers(after: anchorIndex, want: orderedLabels.count)

        if numbers.count < orderedLabels.count {
            numbers = firstNumbers(after: nil, want: orderedLabels.count)
        }

        let plausible: [String: ClosedRange<Double>] = [
            "pH":   6.5...8.0,
            "pCO2": 5.0...150.0,
            "pO2":  5.0...800.0,
            "HCO3": 5.0...45.0,
            "BE":  -40.0...40.0
        ]

        var out: [BloodGasValue] = []
        for (i, label) in orderedLabels.enumerated() {
            guard i < numbers.count else { break }
            let v = numbers[i]
            if let rng = plausible[label], !rng.contains(v) { continue }
            out.append(BloodGasValue(name: label, value: v,
                isCritical: isValueCritical(name: label, value: v, for: testType)))
        }
        return out
    }





    private func extractValue(for pattern: String, in text: String) -> Double? {
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range) {
                if let valueRange = Range(match.range(at: 1), in: text) {
                    return Double(text[valueRange])
                }
            }
        } catch {
            print("Error creating regex: \(error.localizedDescription)")
        }
        return nil
    }

    private func isValueCritical(name: String, value: Double, for testType: TestType) -> Bool {
        guard let ranges = criticalRanges[testType], let range = ranges[name] else {
            return false
        }
        return value < range.min || value > range.max
    }
}
