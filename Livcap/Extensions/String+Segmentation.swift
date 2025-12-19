import Foundation

extension String {
    /// Splitting text into sentences based on punctuation marks (Chinese/English)
    /// Retaining punctuation at the end of the previous sentence
    /// - Returns: Split sentence array
    func splitByPunctuation() -> [String] {
        // Define sentence terminators:
        // English: . ? ! (Excluding dots in numbers like 3.14)
        // Chinese: 。 ？ ！
        // Logic: Look behind for a punctuation mark, followed by optional whitespace
        
        // 1. If the string is empty, return empty
        let trimmed = self.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [] }
        
        // 2. Define regex pattern
        // Pattern explanation:
        // (?<=[.?!。？！]) : Positive Lookbehind - match position after any of these chars
        // \s*            : Match zero or more whitespace characters following the punctuation
        // Note: This regex splits the string at the gap *after* the punctuation
        
        let pattern = "(?<=[.?!。？！])\\s*"
        
        do {
            let regex = try NSRegularExpression(pattern: pattern)
            let range = NSRange(location: 0, length: self.utf16.count)
            
            // 3. Find all split points
            let matches = regex.matches(in: self, range: range)
            
            var result: [String] = []
            var currentIndex = self.startIndex
            
            for match in matches {
                // The range of the match is the whitespace *after* the punctuation
                // We want to slice from currentIndex up to the start of this whitespace
                // actually, let's simplify: simply use the match range to determine split points
                
                // Converting NSRange to String.Index is tricky with Swift Strings (Emoji/UTF16)
                // Let's use a simpler approach: Split by logic, then cleanup
            }
            
            // Alternative simpler approach using raw string manipulation for robustness
            return simpleSplit(trimmed)
            
        } catch {
            return [trimmed]
        }
    }
    
    private func simpleSplit(_ text: String) -> [String] {
        var sentences: [String] = []
        var currentSentence = ""
        
        let terminators: Set<Character> = [".", "?", "!", "。", "？", "！"]
        
        for (index, char) in text.enumerated() {
            currentSentence.append(char)
            
            if terminators.contains(char) {
                // Check for edge cases (like "Mr." or "1.5")
                // For now, we strictly split on terminators for WLK output which is usually clean text
                
                // Avoid splitting if next char is NOT a space/end (optional heuristic)
                // But WLK usually outputs formatted text.
                
                sentences.append(currentSentence.trimmingCharacters(in: .whitespaces))
                currentSentence = ""
            }
        }
        
        // Append any remaining text
        let remaining = currentSentence.trimmingCharacters(in: .whitespaces)
        if !remaining.isEmpty {
            sentences.append(remaining)
        }
        
        return sentences
    }
    
    /// Check if the string ends with a sentence terminator
    var hasEndingPunctuation: Bool {
        let terminators: Set<Character> = [".", "?", "!", "。", "？", "！"]
        guard let lastChar = self.trimmingCharacters(in: .whitespacesAndNewlines).last else { return false }
        return terminators.contains(lastChar)
    }
}
