import SwiftUI
import SwiftData

/// Figma `.redo-overlay`. Works through a queue of problems:
/// problem only → photo of the attempt → AI grade → reveal solution
/// (or retake if invalid) → "Next problem" (no timer; user decision).
struct RedoFlowView: View {
    let request: RedoRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AccountService.self) private var account
    @Query private var attempts: [Attempt]
    @Query(sort: \Problem.nextDue) private var allProblems: [Problem]

    @State private var index = 0
    @State private var session: RedoSession
    @State private var finish: Finish?
    @State private var goalCelebrated = false
    @State private var source: ImageSource?

    enum Finish: Equatable { case caughtUp, goalMet(moreDue: Int) }

    init(request: RedoRequest) {
        self.request = request
        _session = State(initialValue: Self.makeSession(request.queue[0]))
    }

    private static func makeSession(_ problem: Problem) -> RedoSession {
        RedoSession(problem: problem, makeGrader: { try LaunchOptions.makeGrader() })
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if let finish {
                CompleteView(finish: finish, nextDueText: nextDueText,
                             onDone: { dismiss() }, onKeepGoing: keepGoing)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                VStack(spacing: 0) {
                    header
                    RedoProblemView(session: session)
                        .id(session.problem.persistentModelID)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
            }
        }
        .imageDrop(onImage: useAttemptImage)
        .imageInput($source, onImage: useAttemptImage)
        .sensoryFeedback(trigger: phaseKey) { _, new in
            switch new {
            case "correct": return .success
            case "partial": return .warning
            case "incorrect", "rejected", "failed": return .error
            default: return nil
            }
        }
    }

    // MARK: Header (Figma `.redo-header` + `.redo-progress`)

    private var header: some View {
        VStack(spacing: 6) {
            ZStack {
                Text("Problem \(index + 1) of \(request.queue.count)")
                    .textStyle(.captionStrong)
                    .foregroundStyle(Palette.secondary)
                    .contentTransition(.numericText())
                HStack {
                    CircleIconButton(systemName: "chevron.left", label: "Close",
                                     size: Metrics.closeButton, fill: Palette.surface,
                                     tint: Palette.text) { dismiss() }
                    Spacer()
                }
            }
            .frame(minHeight: 44)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.surface2)
                    Capsule().fill(Palette.accent)
                        .frame(width: proxy.size.width * CGFloat(index + 1) / CGFloat(request.queue.count))
                }
            }
            .frame(height: Metrics.progressBar)
            .animation(.easeInOut(duration: 0.35), value: index)
        }
        .padding(.top, Spacing.s)
        .readableWidth()
    }

    // MARK: Bottom actions (Figma `.redo-actions`)

    private var actionBar: some View {
        VStack(spacing: Spacing.s) {
            switch session.phase {
            case .attempting where session.isTypingAnswer:
                Button("Submit for grading", action: submit)
                    .buttonStyle(.primary)
                    .disabled(!session.hasAttempt)
                Button("Use a photo or upload instead") { withAnimation { session.isTypingAnswer = false } }
                    .textStyle(.captionStrong)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 32)
            case .attempting where session.attemptImage == nil:
                captureButtons(primaryTitle: "Photograph your work")
            case .attempting:
                Button("Submit for grading", action: submit).buttonStyle(.primary)
                retakeMenu
            case .grading:
                Button {} label: {
                    HStack(spacing: Spacing.s) {
                        ProgressView().tint(Palette.onAccent)
                        Text("Grading…")
                    }
                }
                .buttonStyle(.primary)
                .allowsHitTesting(false)
                .accessibilityLabel("Grading")
            case .rejected where session.isTypingAnswer:
                Button("Submit again", action: submit)
                    .buttonStyle(.primary)
                    .disabled(!session.hasAttempt)
            case .rejected:
                captureButtons(primaryTitle: "Retake photo of your work")
            case .failed:
                Button("Retry", action: submit).buttonStyle(.primary)
                if session.attemptImage != nil { retakeMenu }
            case .graded:
                Button(hasNext ? "Next problem" : "Finish", action: advance)
                    .buttonStyle(.primary)
            }
        }
        .readableWidth()
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.s)
        .background(
            LinearGradient(stops: [.init(color: Palette.background.opacity(0), location: 0),
                                   .init(color: Palette.background, location: 0.18)],
                           startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea())
        .animation(.easeOut(duration: 0.2), value: phaseKey)
    }

    @ViewBuilder
    private func captureButtons(primaryTitle: String) -> some View {
        if DocumentScanner.isSupported {
            Button { source = .camera } label: { Label(primaryTitle, systemImage: "camera") }
                .buttonStyle(.primary)
        } else {
            Button { source = .library } label: { Label("Choose photo of your work", systemImage: "photo") }
                .buttonStyle(.primary)
        }
        // Explicit answer types: Text · Photo · Upload
        HStack(spacing: Spacing.xl) {
            Button {
                withAnimation(.reveal) {
                    session.isTypingAnswer = true
                    if case .rejected = session.phase { session.phase = .attempting }
                }
            } label: {
                Label("Text", systemImage: "keyboard")
            }
            Menu {
                ImageSourceMenuItems(source: $source, kind: .photo)
            } label: {
                Label("Photo", systemImage: "camera")
            }
            Menu {
                ImageSourceMenuItems(source: $source, kind: .upload)
            } label: {
                Label("Upload", systemImage: "square.and.arrow.up")
            }
        }
        .textStyle(.captionStrong)
        .foregroundStyle(Palette.accent)
        .frame(minHeight: 32)
    }

    private var retakeMenu: some View {
        Menu {
            Section("Photo") { ImageSourceMenuItems(source: $source, kind: .photo) }
            Section("Upload") { ImageSourceMenuItems(source: $source, kind: .upload) }
        } label: {
            Text("Replace image")
                .textStyle(.captionStrong)
                .foregroundStyle(Palette.accent)
                .frame(minHeight: 32)
        }
    }

    // MARK: Flow

    private func useAttemptImage(_ data: Data) {
        withAnimation(.reveal) {
            session.attemptImage = data
            session.isTypingAnswer = false
            if case .rejected = session.phase { session.phase = .attempting }
            if case .failed = session.phase { session.phase = .attempting }
        }
    }

    private var phaseKey: String {
        switch session.phase {
        case .attempting:
            return session.isTypingAnswer ? "typing" : (session.attemptImage == nil ? "empty" : "ready")
        case .grading: return "grading"
        case .graded(let result): return result.verdict.rawValue
        case .rejected: return "rejected"
        case .failed: return "failed"
        }
    }

    private var nextIndex: Int? {
        request.queue.indices.first { $0 > index && request.queue[$0].isDue() }
    }

    private var hasNext: Bool { nextIndex != nil }

    private func submit() {
        let session = session
        Task {
            await session.submit(context: context)
            NotificationScheduler.reschedule(context: context)
            SyncService.shared.request(context: context, account: account)
        }
    }

    private func advance() {
        let done = DailyGoal.doneToday(attempts)
        if !goalCelebrated, done >= DailyGoal.target, done - 1 < DailyGoal.target, nextIndex != nil {
            // Just reached the daily goal: celebrate, but let the user keep going.
            goalCelebrated = true
            withAnimation(.reveal) { finish = .goalMet(moreDue: remainingDue) }
            return
        }
        moveToNext()
    }

    private func keepGoing() {
        withAnimation(.reveal) { finish = nil }
        moveToNext()
    }

    private func moveToNext() {
        guard let next = nextIndex else {
            withAnimation(.reveal) { finish = .caughtUp }
            return
        }
        withAnimation(.snappy(duration: 0.35)) {
            index = next
            session = Self.makeSession(request.queue[next])
        }
    }

    private var remainingDue: Int {
        request.queue.indices.filter { $0 > index && request.queue[$0].isDue() }.count
    }

    private var nextDueText: String {
        guard let next = allProblems.map(\.nextDue).min() else { return "Add more problems anytime." }
        let calendar = Calendar.current
        if Problem.endOfDay(.now) >= next { return "You still have problems due today." }
        if calendar.isDateInTomorrow(next) { return "Your next redo is tomorrow." }
        return "Your next redo is \(next.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))."
    }
}

// MARK: - Problem content

private struct RedoProblemView: View {
    @Bindable var session: RedoSession
    @FocusState private var editorFocused: Bool

    var body: some View {
        let problem = session.problem
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Figma `.redo-meta`
                HStack(spacing: 9) {
                    if !problem.displayCourse.isEmpty { TagChip(text: problem.displayCourse) }
                    Text(problem.displayTopic)
                        .textStyle(.captionStrong)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.s)
                    MasteryBadge(problem: problem)
                }
                .padding(.horizontal, Spacing.xxs)
                .padding(.bottom, Spacing.m)

                ContentStack(image: problem.problemImage, text: problem.problemText,
                             cacheKey: problem.cacheKey,
                             label: "\(problem.displayCourse.isEmpty ? "" : problem.displayCourse.uppercased() + " · ")PROBLEM")
                    .accessibilityLabel("Problem")

                if let url = problem.linkURL {
                    Link(destination: url) {
                        Label("Open \(url.host() ?? "link")", systemImage: "arrow.up.right.square")
                            .textStyle(.captionStrong)
                            .foregroundStyle(Palette.accent)
                    }
                    .padding(.top, Spacing.m)
                    .padding(.horizontal, Spacing.xs)
                }

                if !problem.missReason.isEmpty {
                    Label("Last time: \(problem.missReason)", systemImage: "lightbulb")
                        .textStyle(.small)
                        .foregroundStyle(Palette.secondary)
                        .padding(.top, Spacing.m)
                        .padding(.horizontal, Spacing.xs)
                }

                phaseContent
            }
            .readableWidth()
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: session.attemptText) { _, _ in
            // Editing after a rejection or failure makes it a fresh attempt.
            switch session.phase {
            case .rejected, .failed: session.phase = .attempting
            default: break
            }
        }
    }

    private var canEdit: Bool {
        switch session.phase {
        case .attempting, .rejected, .failed: return true
        default: return false
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch session.phase {
        case .attempting, .grading:
            if session.isTypingAnswer {
                answerEditor
            } else if let image = session.attemptImage {
                attemptPreview(image)
            } else {
                hint("Work it out — on paper, in code, however you like. Then submit it as text, a photo, or an upload to see the solution.")
            }
        case .failed(let message):
            if session.isTypingAnswer { answerEditor }
            if let image = session.attemptImage { attemptPreview(image) }
            NoticeCard(symbol: "wifi.exclamationmark", title: "Couldn't reach the grader",
                       message: message + " Your answer is saved here.", tint: Palette.warning,
                       fill: Palette.warningSoft)
                .padding(.top, Spacing.l)
        case .rejected(let feedback):
            NoticeCard(symbol: "exclamationmark.triangle", title: "Couldn't grade that answer",
                       message: feedback, tint: Palette.warning, fill: Palette.warningSoft)
                .padding(.top, Spacing.xl)
            if session.isTypingAnswer { answerEditor }
            hint("The solution stays hidden until a valid attempt is graded. Fix your answer or try a clearer image.")
        case .graded(let result):
            GradedContent(result: result, session: session)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .textStyle(.caption)
            .foregroundStyle(Palette.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.l)
            .padding(.horizontal, Spacing.m)
    }

    /// Typed answer: monospaced editor (code-friendly), read-only while grading.
    private var answerEditor: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SolutionLabel(title: "Your answer")
            ZStack(alignment: .topLeading) {
                if session.attemptText.isEmpty {
                    Text("Type your solution or code here")
                        .textStyle(.body)
                        .foregroundStyle(Palette.tertiary)
                        .padding(14)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $session.attemptText)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($editorFocused)
                    .disabled(!canEdit)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
            }
            .frame(minHeight: 220)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
            .opacity(canEdit ? 1 : 0.7)
        }
        .padding(.top, Spacing.xxxl)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .onAppear { if canEdit && session.attemptText.isEmpty { editorFocused = true } }
    }

    private func attemptPreview(_ data: Data) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SolutionLabel(title: "Your work")
            PaperImage(data: data, cacheKey: "attempt-\(session.problem.cacheKey)", maxHeight: 320)
                .accessibilityLabel("Photo of your work")
        }
        .padding(.top, Spacing.xxxl)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Result + feedback + updated mastery, then the solution slides up.
private struct GradedContent: View {
    let result: GradeResult
    let session: RedoSession
    @State private var showSolution = false

    var body: some View {
        let problem = session.problem
        VStack(alignment: .leading, spacing: 0) {
            ResultCard(result: result, problem: problem).padding(.top, Spacing.xl)

            if showSolution {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    SolutionLabel(title: "Solution")
                    ContentStack(image: problem.solutionImage, text: problem.solutionText,
                                 cacheKey: "solution-\(problem.cacheKey)", style: .code)
                        .accessibilityLabel("Solution")
                    if session.attemptImage != nil || session.isTypingAnswer {
                        SolutionLabel(title: "Your answer").padding(.top, Spacing.l)
                        ContentStack(image: session.attemptImage ?? Data(),
                                     text: session.isTypingAnswer ? session.attemptText : "",
                                     cacheKey: "attempt-\(problem.cacheKey)", style: .code,
                                     maxImageHeight: 320)
                            .accessibilityLabel("Your answer")
                    }
                }
                .padding(.top, Spacing.xxxl)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            withAnimation(.reveal.delay(0.15)) { showSolution = true }
        }
    }
}

private struct ResultCard: View {
    let result: GradeResult
    let problem: Problem

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                Group {
                    switch result.verdict {
                    case .correct: Image(systemName: "checkmark").font(.system(size: 15, weight: .bold))
                    case .partial: Text("½").font(.system(size: 17, weight: .heavy))
                    default: Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    }
                }
                .frame(width: 30, height: 30)
                .background(style.fill, in: Circle())
                Text(style.title).textStyle(.cardTitle)
                Spacer(minLength: Spacing.s)
                MasteryBadge(problem: problem)
            }
            .foregroundStyle(style.tint)
            Text(result.feedback)
                .textStyle(.callout)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("Next redo \(nextText)")
                .textStyle(.small)
                .foregroundStyle(Palette.secondary)
        }
        .padding(Spacing.l)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.paper, style: .continuous)
            .strokeBorder(style.fill, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }

    private var style: (title: String, tint: Color, fill: Color) {
        switch result.verdict {
        case .correct: return ("Correct", Palette.success, Palette.successSoft)
        case .partial: return ("Partial", Palette.warning, Palette.warningSoft)
        default: return ("Incorrect", Palette.danger, Palette.dangerSoft)
        }
    }

    private var nextText: String {
        let calendar = Calendar.current
        if calendar.isDateInTomorrow(problem.nextDue) { return "tomorrow" }
        return "in \(problem.intervalDays) days · \(problem.nextDue.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

/// Figma `.solution-label`: uppercase accent label with a hairline.
private struct SolutionLabel: View {
    let title: String
    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(title.uppercased())
                .textStyle(.smallStrong)
                .fontWeight(.bold)
                .tracking(0.8)
                .foregroundStyle(Palette.accent)
            Rectangle().fill(Palette.accentSoft).frame(height: Metrics.hairline)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

private struct NoticeCard: View {
    let symbol: String
    let title: String
    let message: String
    let tint: Color
    let fill: Color

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(fill, in: Circle())
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).textStyle(.rowTitle).foregroundStyle(Palette.text)
                Text(message)
                    .textStyle(.callout)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Complete state (Figma `.complete-state`)

private struct CompleteView: View {
    let finish: RedoFlowView.Finish
    let nextDueText: String
    let onDone: () -> Void
    let onKeepGoing: () -> Void
    @State private var popped = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                CircleIconButton(systemName: "xmark", label: "Close", size: Metrics.closeButton,
                                 fill: Palette.surface, tint: Palette.text, action: onDone)
            }
            .padding(.top, Spacing.s)

            Spacer()
            ZStack {
                Image(systemName: "checkmark")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: Metrics.completeRing, height: Metrics.completeRing)
                    .background(Palette.accent, in: Circle())
                    .accentShadow(opacity: 0.25, radius: 17, y: 14)
                dot.offset(x: -72, y: -22)
                dot.offset(x: 78, y: -8).animation(.spring(duration: 0.5, bounce: 0.6).delay(0.1), value: popped)
                dot.offset(x: -38, y: 64).animation(.spring(duration: 0.5, bounce: 0.6).delay(0.17), value: popped)
            }
            .allowsHitTesting(false)
            .padding(.bottom, Spacing.xxxl)

            Text(title)
                .textStyle(.completeTitle)
                .tracking(-0.6)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
            Text(message)
                .textStyle(.body)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.top, 9)
            Spacer()

            VStack(spacing: Spacing.s) {
                if case .goalMet = finish {
                    Button("Keep going", action: onKeepGoing).buttonStyle(.secondary)
                }
                Button("Done", action: onDone).buttonStyle(.primary)
            }
            .padding(.bottom, Spacing.s)
        }
        .readableWidth(560)
        .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.6)) { popped = true } }
    }

    private var dot: some View {
        Circle().fill(Palette.accent).frame(width: 7, height: 7)
            .scaleEffect(popped ? 1 : 0)
            .accessibilityHidden(true)
    }

    private var title: String {
        switch finish {
        case .caughtUp: return "All caught up 🎉"
        case .goalMet: return "Daily goal done 🎉"
        }
    }

    private var message: String {
        switch finish {
        case .caughtUp:
            return "That’s everything for now.\n\(nextDueText)"
        case .goalMet(let more):
            return "You did \(DailyGoal.target) redos today.\n\(more) more \(more == 1 ? "is" : "are") due if you want to keep going."
        }
    }
}
