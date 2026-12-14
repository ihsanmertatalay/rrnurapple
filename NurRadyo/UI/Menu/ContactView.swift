import SwiftUI

/// Bize Ulaşın formu (web'deki `.contact-form`).
struct ContactView: View {
    let scroll: ScrollViewProxy
    let onBackToMenu: () -> Void

    @EnvironmentObject private var model: ContactFormModel
    @FocusState private var focus: Field?

    enum Field: Hashable {
        case name, email, phone, message
    }

    var body: some View {
        if model.status == .sent {
            SentView(onBackToMenu: onBackToMenu)
        } else {
            form
        }
    }

    private var form: some View {
        let sending = model.status == .sending
        return VStack(alignment: .leading, spacing: rem(0.85)) {
            ContactField(label: Strings.contactName, optional: true, focused: focus == .name) {
                TextField("", text: $model.name)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .name)
                    .onSubmit { focus = .email }
                    .accessibilityLabel(Strings.contactName)
                    .accessibilityIdentifier("contactName")
            }
            .id(Field.name)

            ContactField(label: Strings.contactEmail, optional: true, focused: focus == .email) {
                TextField("", text: $model.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .email)
                    .onSubmit { focus = .phone }
                    .accessibilityLabel(Strings.contactEmail)
                    .accessibilityIdentifier("contactEmail")
            }
            .id(Field.email)

            ContactField(label: Strings.contactPhone, optional: true, focused: focus == .phone) {
                // Rakam klavyesinde "ileri" tuşu olmadığından rakam + noktalama klavyesi kullanılır
                TextField("", text: $model.phone)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .phone)
                    .onSubmit { focus = .message }
                    .accessibilityLabel(Strings.contactPhone)
                    .accessibilityIdentifier("contactPhone")
            }
            .id(Field.phone)

            VStack(alignment: .trailing, spacing: rem(0.35)) {
                ContactField(label: Strings.contactMessage, optional: false, focused: focus == .message) {
                    TextField("", text: $model.message, axis: .vertical)
                        .lineLimit(5...12)
                        .textInputAutocapitalization(.sentences)
                        .focused($focus, equals: .message)
                        .accessibilityLabel(Strings.contactMessage)
                        .accessibilityIdentifier("contactMessage")
                }
                Text(verbatim: "\(model.message.count)/\(ContactFormModel.Limits.message)")
                    .font(.rem(0.75))
                    .monospacedDigit()
                    .foregroundColor(Color.white.opacity(0.4))
                    .accessibilityHidden(true)
            }
            .id(Field.message)

            if case .error(let message) = model.status {
                Text(message)
                    .font(.rem(0.9))
                    .foregroundColor(Palette.errorText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, rem(0.8))
                    .padding(.vertical, rem(0.6))
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.errorTint.opacity(0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Palette.errorTint.opacity(0.35), lineWidth: 1)
                    )
                    .accessibilityIdentifier("contactError")
            }

            GoldButton(
                title: sending ? Strings.contactSending : Strings.contactSend,
                enabled: !sending,
                identifier: "contactSend"
            ) {
                focus = nil
                model.submit()
            }
        }
        .padding(.vertical, rem(0.25))
        .onChange(of: focus) { field in
            guard let field else { return }
            // Klavye açıldıktan sonra yazılan alan görünür kalsın
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(field, anchor: .center) }
            }
        }
        .onChange(of: model.status) { status in
            if case .error(let message) = status {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
    }
}

private struct ContactField<Input: View>: View {
    let label: String
    let optional: Bool
    let focused: Bool
    @ViewBuilder var input: () -> Input

    var body: some View {
        VStack(alignment: .leading, spacing: rem(0.35)) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(label)
                    .font(.rem(0.9, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.85))
                if optional {
                    Text(Strings.contactOptional)
                        .font(.rem(0.8))
                        .foregroundColor(Color.white.opacity(0.45))
                }
            }
            .accessibilityHidden(true)

            input()
                .font(.system(size: 16))
                .foregroundColor(.white)
                .tint(Palette.gold)
                .padding(.horizontal, rem(0.9))
                .padding(.vertical, rem(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(focused ? 0.1 : 0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(focused ? Palette.gold.opacity(0.6) : Color.white.opacity(0.15), lineWidth: 1)
                )
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

struct GoldButton: View {
    let title: String
    var enabled = true
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.rem(1, weight: .bold))
                .foregroundColor(Palette.ink)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, rem(1))
                .padding(.vertical, rem(0.85))
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Palette.gold.opacity(enabled ? 1 : 0.6))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .disabled(!enabled)
        .accessibilityIdentifier(identifier)
    }
}

private struct SentView: View {
    let onBackToMenu: () -> Void

    var body: some View {
        VStack(spacing: rem(0.5)) {
            Text("✓")
                .font(.rem(1.8))
                .foregroundColor(Palette.ink)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Palette.gold))
                .accessibilityHidden(true)
            Text(Strings.contactSentTitle)
                .font(.rem(1.15, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.top, rem(0.5))
                .accessibilityIdentifier("contactSentTitle")
            Text(Strings.contactSentText)
                .font(.rem(1))
                .foregroundColor(Color.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.bottom, rem(1))
            GoldButton(title: Strings.contactBackToMenu, identifier: "contactBackToMenu", action: onBackToMenu)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, rem(0.5))
        .padding(.vertical, rem(1.5))
    }
}
