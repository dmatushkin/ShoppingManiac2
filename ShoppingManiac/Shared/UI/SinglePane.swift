import SwiftUI

/// Keeps a small group of controls together on the roomier side of an active fold.
struct SinglePane<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 27.1, *) {
            GeometryReader { proxy in
                let division = proxy.reservedRegions(kind: .division).first
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(EdgeInsets(avoiding: division?.frame, in: proxy.size))
            }
        } else {
            content()
        }
    }
}

extension EdgeInsets {
    /// Division frames use logical coordinates and already include the system margins.
    init(avoiding division: CGRect?, in size: CGSize) {
        self.init()
        guard let division else { return }
        let overlap = division.intersection(CGRect(origin: .zero, size: size))
        guard !overlap.isEmpty else { return }

        if division.height > division.width {
            if overlap.minX > size.width - overlap.maxX {
                trailing = size.width - overlap.minX
            } else {
                leading = overlap.maxX
            }
        } else if overlap.minY > size.height - overlap.maxY {
            bottom = size.height - overlap.minY
        } else {
            top = overlap.maxY
        }
    }
}
