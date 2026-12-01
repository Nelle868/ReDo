import SwiftUI

/// Sign in / create account. Not in Figma; built from Figma tokens
/// (hero gradient, `.form-group` inputs, `.primary-button`, filter chips).
struct AuthView: View {
    @Environment(AccountService.self) private var account

    @State private var mode: Mode = .signIn
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var error: String?
    @State private var working = false
    @FocusState private var focused: Field?

    private enum Mode { case signIn, signUp }
    private enum Field { case username, email, password }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero.padding(.top, Spacing.xxl)

                switch account.state {
                case .notConfigured:
                    notice(symbol: "wrench.and.screwdriver",
                           title: "Server not set up",
                           message: "Add SUPABASE_URL and SUPABASE_ANON_KEY to Secrets.plist, then rebuild.")
                        .padding(.top, Spacing.xxl)
                case .awaitingConfirmation(let address):
                    confirmation(address)
                default:
                    form
                }
            }
            .readableWidth(520)
            .padding(.bottom, Spacing.xxl)
            #if DEBUG
            Button("Use test profile (example problems)") { account.useTestProfile() }
                .textStyle(.captionStrong)
                .foregroundStyle(Palette.accent)
                .padding(.bottom, Spacing.xxl)
            #endif
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .tint(Palette.accent)
    }

    // MARK: Hero (Figma `.summary-card` styling)

    private var hero: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 22, weight: .bold))
                .frame(width: Metrics.photoIcon, height: Metrics.photoIcon)
                .background(Palette.onAccent.opacity(0.18), in: Circle())
                .padding(.bottom, Spacing.xs)
            Text("ReDo").textStyle(.largeTitle).tracking(-0.9)
            Text("Bring back the problems you missed and redo them cold.")
                .textStyle(.caption)
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.onAccent)
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                Palette.heroGradient
                Circle().fill(Palette.onAccent.opacity(0.09))
                    .frame(width: 130, height: 130).offset(x: 48, y: -70)
            }
            .allowsHitTesting(false)   // decoration; offset circle must not block taps above the card
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        .accentShadow(opacity: 0.24, radius: 15, y: 12)
    }

    // MARK: Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.s) {
                FilterChip(title: "Sign in", isSelected: mode == .signIn) { switchMode(.signIn) }
                FilterChip(title: "Create account", isSelected: mode == .signUp) { switchMode(.signUp) }
            }
            .padding(.top, Spacing.xxl)

            if mode == .signUp {
                labeled("Username") {
                    input(TextField("", text: $username,
                                    prompt: Text("e.g. oski_bear").foregroundStyle(Palette.tertiary))
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focused = .email })
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            labeled("Email") {
                input(TextField("", text: $email,
                                prompt: Text("you@berkeley.edu").foregroundStyle(Palette.tertiary))
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focused = .password })
            }
            labeled("Password", hint: mode == .signUp ? "At least 8 characters" : nil) {
                input(SecureField("", text: $password,
                                  prompt: Text(mode == .signUp ? "Create a password" : "Password")
                                    .foregroundStyle(Palette.tertiary))
                    .textContentType(mode == .signUp ? .newPassword : .password)
                    .focused($focused, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(submit))
            }

            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .textStyle(.caption)
                    .foregroundStyle(Palette.danger)
                    .padding(.top, Spacing.m)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            Button(action: submit) {
                if working {
                    ProgressView().tint(Palette.onAccent)
                } else {
                    Text(mode == .signIn ? "Sign in" : "Create account")
                }
            }
            .buttonStyle(.primary)
            .disabled(working || email.isEmpty || password.isEmpty || (mode == .signUp && username.isEmpty))
            .padding(.top, Spacing.xxl)

            if mode == .signUp {
                Text("Your problems and solutions are stored with your account. Photos count toward a \(AccountService.quotaLabel) limit; text is free. Photos of your redos are deleted as soon as they’re graded.")
                    .textStyle(.small)
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, Spacing.m)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeOut(duration: 0.2), value: mode)
    }

    private func confirmation(_ address: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            notice(symbol: "envelope.badge",
                   title: "Check your email",
                   message: "We sent a confirmation link to \(address). Tap it, then sign in here.")
            Button("Back to sign in") {
                mode = .signIn
                email = address
                password = ""
                account.backToSignIn()
            }
            .buttonStyle(.primary)
            Button("Resend email") {
                Task { try? await account.resendConfirmation(email: address) }
            }
            .textStyle(.captionStrong)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, Spacing.xxl)
    }

    // MARK: Pieces

    private func labeled<Content: View>(_ title: String, hint: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                Text(title).fontWeight(.semibold).foregroundStyle(Palette.text)
                if let hint { Text(hint).foregroundStyle(Palette.tertiary) }
            }
            .textStyle(.caption)
            .padding(.horizontal, Spacing.xxs)
            content()
        }
        .padding(.top, Spacing.xl)
    }

    private func input(_ field: some View) -> some View {
        field
            .textStyle(.body)
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.field)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    private func notice(symbol: String, title: String, message: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: Metrics.photoIconSmall, height: Metrics.photoIconSmall)
                .background(Palette.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).textStyle(.rowTitle).foregroundStyle(Palette.text)
                Text(message).textStyle(.callout).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func switchMode(_ new: Mode) {
        mode = new
        error = nil
    }

    private func submit() {
        guard !working else { return }
        focused = nil
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                if mode == .signIn {
                    try await account.signIn(email: email, password: password)
                } else {
                    try await account.signUp(username: username, email: email, password: password)
                }
                password = ""
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
