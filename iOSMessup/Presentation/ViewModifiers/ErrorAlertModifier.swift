//
//  ErrorAlertModifier.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import SwiftUI

// MARK: - ErrorAlertModifier

struct ErrorAlertModifier: ViewModifier {
    let title: LocalizedStringKey
    @Binding var error: (any Error)?
    let retry: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: isPresented) {
                if let retry {
                    Button("Try Again", action: retry)
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text(error?.localizedDescription ?? "")
            }
    }

    private var isPresented: Binding<Bool> {
        Binding(get: { error != nil },
                set: { if !$0 { error = nil } })
    }
}

extension View {
    /// Shows an alert titled "Something went wrong" while `error` is non-nil and clears it on dismiss.
    func errorAlert(_ error: Binding<(any Error)?>) -> some View {
        modifier(ErrorAlertModifier(title: "Something went wrong", error: error, retry: nil))
    }

    /// Same, with a screen-specific title (e.g. "Couldn't save expense") and an optional "Try Again" button
    /// that runs `retry` after the alert is dismissed.
    func errorAlert(_ title: LocalizedStringKey,
                    error: Binding<(any Error)?>,
                    retry: (() -> Void)? = nil) -> some View {
        modifier(ErrorAlertModifier(title: title, error: error, retry: retry))
    }
}

// MARK: - Preview

#Preview {
    struct PreviewError: LocalizedError {
        var errorDescription: String? { "The expense could not be saved." }
    }

    return Text("Content")
        .errorAlert("Couldn't save expense", error: .constant(PreviewError()), retry: {})
}
