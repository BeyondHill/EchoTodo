import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum PlatformLifecycle {
    static var didBecomeActiveNotification: Notification.Name {
        #if os(iOS)
        return UIApplication.didBecomeActiveNotification
        #elseif os(macOS)
        return NSApplication.didBecomeActiveNotification
        #endif
    }
}

enum PlatformClipboard {
    static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        _ = NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

enum PlatformToolbarPlacement {
    static var leading: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarLeading
        #else
        return .navigation
        #endif
    }

    static var trailing: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarTrailing
        #else
        return .automatic
        #endif
    }
}

enum PlatformInputAutocapitalization {
    case never
    case characters
}

extension View {
    @ViewBuilder
    func notebookInlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func notebookHideNavigationBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    @ViewBuilder
    func notebookGroupedList() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self.listStyle(.inset)
        #endif
    }

    @ViewBuilder
    func notebookFormStyle() -> some View {
        #if os(macOS)
        self.formStyle(.grouped)
        #else
        self
        #endif
    }

    @ViewBuilder
    func notebookSheetFrame(
        minWidth: CGFloat = 480,
        idealWidth: CGFloat = 540,
        minHeight: CGFloat = 420,
        idealHeight: CGFloat = 580
    ) -> some View {
        #if os(macOS)
        self.frame(
            minWidth: minWidth,
            idealWidth: idealWidth,
            minHeight: minHeight,
            idealHeight: idealHeight
        )
        #else
        self
        #endif
    }

    @ViewBuilder
    func notebookAutocapitalization(_ mode: PlatformInputAutocapitalization) -> some View {
        #if os(iOS)
        switch mode {
        case .never:
            self.textInputAutocapitalization(.never)
        case .characters:
            self.textInputAutocapitalization(.characters)
        }
        #else
        self
        #endif
    }
}
