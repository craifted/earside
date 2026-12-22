import Foundation
// Converts traditional Chinese to simplified, one line at a time (stdin -> stdout).
// Used by build_dictionary.py. Keeps 著 where it means "notable" (著名, 显著, 著作), which
// the system transform would wrongly turn into 着.
let transform = StringTransform("Hant-Hans")
let keep = try! NSRegularExpression(pattern: "(?<=[显顯卓土])著|著(?=[名作称稱述])")
while let line = readLine(strippingNewline: true) {
    var out = line.applyingTransform(transform, reverse: false) ?? line
    let ns = line as NSString
    let protected = keep.matches(in: line, range: NSRange(location: 0, length: ns.length)).map(\.range.location)
    if !protected.isEmpty, out.count == line.count {
        var chars = Array(out)
        let original = Array(line)
        for loc in protected {
            let index = (line as NSString).substring(to: loc).count
            if index < chars.count { chars[index] = original[index] }
        }
        out = String(chars)
    }
    print(out)
}
