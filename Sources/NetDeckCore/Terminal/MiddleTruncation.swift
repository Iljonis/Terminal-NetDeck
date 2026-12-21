extension String {
    /// Como `.truncationMode(.middle)` del Mac, para Windows (WinUI sólo corta por el final): principio y final con «…»
    /// en medio, lo más largo que quepa según `fits`.
    public func truncatedMiddle(fits: (String) -> Bool) -> String {
        if fits(self) { return self }
        var low = 1, high = count - 1, best = "…"
        while low <= high {
            let keep = (low + high) / 2
            let candidate = String(prefix((keep + 1) / 2)) + "…" + String(suffix(keep / 2))
            if fits(candidate) { best = candidate; low = keep + 1 } else { high = keep - 1 }
        }
        return best
    }
}
