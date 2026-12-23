extension String {
    /// Como `.truncationMode(.middle)` del Mac, para Windows (WinUI sólo corta por el final): principio y final con «…»
    /// en medio, lo más largo que quepa según `fits`.
    public func truncatedMiddle(fits: (String) -> Bool) -> String {
        truncated(fits) { String(prefix(($0 + 1) / 2)) + "…" + String(suffix($0 / 2)) }
    }

    /// Ídem, `.truncationMode(.head)`: el final, con «…» delante (las rutas).
    public func truncatedHead(fits: (String) -> Bool) -> String { truncated(fits) { "…" + String(suffix($0)) } }

    private func truncated(_ fits: (String) -> Bool, _ keeping: (Int) -> String) -> String {
        if fits(self) { return self }
        var low = 1, high = count - 1, best = "…"
        while low <= high {
            let keep = (low + high) / 2, candidate = keeping(keep)
            if fits(candidate) { best = candidate; low = keep + 1 } else { high = keep - 1 }
        }
        return best
    }
}
