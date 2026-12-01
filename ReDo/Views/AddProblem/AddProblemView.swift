import SwiftUI
import SwiftData

/// Figma `.add-sheet`. A problem needs a problem and a solution, each as a
/// photo, an upload (PDF, JPG, JPEG, PNG), or text (pasted statement / code). Save stays disabled until both exist.
struct AddProblemView: View {
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AccountService.self) private var account
    @Query(sort: \Problem.dateAdded, order: .reverse) private var existing: [Problem]

    @State private var problemImage: Data?
    @State private var solutionImage: Data?
    @State private var course = ""
    @State private var addingNewCourse = false
    @State private var topic = ""
    @State private var missReason = ""
    @State private var problemText = ""
    @State private var solutionText = ""
    @State private var link = ""
    @State private var problemMode: InputMode = .photo
    @State private var solutionMode: InputMode = .photo
    @State private var problemSource: ImageSource?
    @State private var solutionSource: ImageSource?
    @FocusState private var focused: Field?

    private enum Field { case course, topic, reason, link, problemText, solutionText }
    /// Explicit choices shown above each input: Text · Photo · Upload.
    enum InputMode: CaseIterable {
        case text, photo, upload
        var title: String {
            switch self {
            case .text: return "Text"
            case .photo: return "Photo"
            case .upload: return "Upload"
            }
        }
        var imageKind: ImageKind { self == .upload ? .upload : .photo }
    }

    private var courses: [String] {
        var seen = Set<String>()
        return existing.map(\.displayCourse).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private var newBytes: Int64 { Int64((problemImage?.count ?? 0) + (solutionImage?.count ?? 0)) }
    private var overQuota: Bool {
        LocalStore.photoBytes(existing) + newBytes > AccountService.quotaBytes
    }
    private var canSave: Bool {
        Problem.isComplete(problemImage: problemImage, problemText: problemText,
                           solutionImage: solutionImage, solutionText: solutionText) && !overQuota
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    modePicker(title: "Problem", mode: $problemMode)
                    Group {
                        switch problemMode {
                        case .photo, .upload: problemPhotoArea(kind: problemMode.imageKind)
                        case .text:
                            editor(text: $problemText, placeholder: "Paste or type the problem statement",
                                   code: false, focus: .problemText)
                        }
                    }
                    .padding(.top, Spacing.s)
                    field(title: "Link", optional: true, placeholder: "e.g. leetcode.com/problems/two-sum",
                          text: $link, focus: .link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.top, Spacing.xl)
                    classGroup.padding(.top, Spacing.xl)
                    field(title: "Topic", optional: false, placeholder: "e.g. Sliding window, Eigenvalues",
                          text: $topic, focus: .topic)
                        .padding(.top, Spacing.xl)
                    modePicker(title: "Solution", mode: $solutionMode)
                        .padding(.top, Spacing.xl)
                    Group {
                        switch solutionMode {
                        case .photo, .upload: solutionRow(kind: solutionMode.imageKind)
                        case .text:
                            editor(text: $solutionText, placeholder: "Paste the working solution or code",
                                   code: true, focus: .solutionText)
                        }
                    }
                    .padding(.top, Spacing.s)
                    field(title: "Why I missed it", optional: true, placeholder: "e.g. Missed the empty-input case",
                          text: $missReason, focus: .reason)
                        .padding(.top, Spacing.xl)
                }
                .animation(.easeOut(duration: 0.2), value: problemMode)
                .animation(.easeOut(duration: 0.2), value: solutionMode)
                .padding(.horizontal, Spacing.screen)
                .padding(.top, 10)
                .padding(.bottom, Spacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
            .navigationTitle("Add Problem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(Palette.accent)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .presentationCornerRadius(Radius.hero)
        .interactiveDismissDisabled(problemImage != nil || solutionImage != nil
                                    || !problemText.isEmpty || !solutionText.isEmpty)
        .imageInput($problemSource) { data in withAnimation(.reveal) { problemImage = data } }
        .imageInput($solutionSource) { data in withAnimation(.reveal) { solutionImage = data } }
        .onAppear { if courses.isEmpty { addingNewCourse = true } else { course = courses[0] } }
    }

    // MARK: Problem photo (Figma `.photo-area`)

    @ViewBuilder
    private func problemPhotoArea(kind: ImageKind) -> some View {
        Group { problemImageContent(kind: kind) }
            .imageDrop { data in withAnimation(.reveal) { problemImage = data } }
    }

    @ViewBuilder
    private func problemImageContent(kind: ImageKind) -> some View {
        if let problemImage {
            ImageSourceMenu(source: $problemSource, kind: kind, onRemove: { withAnimation { self.problemImage = nil } }) {
                ZStack(alignment: .bottomTrailing) {
                    PaperImage(data: problemImage, cacheKey: "new-problem", maxHeight: 240)
                    Text("Tap to change")
                        .textStyle(.meta)
                        .foregroundStyle(Palette.onAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Palette.cropLabel, in: RoundedRectangle(cornerRadius: Radius.small))
                        .padding(Spacing.s)
                }
                .padding(Spacing.m)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
            }
            .accessibilityLabel(kind == .photo ? "Problem photo added. Change photo" : "Problem file added. Change file")
        } else {
            VStack(spacing: 0) {
                Image(systemName: kind == .photo ? "camera" : "square.and.arrow.up")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .frame(width: Metrics.photoIcon, height: Metrics.photoIcon)
                    .background(Palette.accentSoft, in: Circle())
                    .padding(.bottom, 10)
                Text(kind == .photo ? "Add problem photo" : "Upload problem")
                    .textStyle(.bodyStrong).foregroundStyle(Palette.text)
                Text(kind == .photo
                     ? (DocumentScanner.isSupported ? "Take a photo or choose one from your library"
                                                    : "Choose a photo from your library")
                     : "Choose a PDF, JPG, JPEG, or PNG from Files, or a screenshot")
                    .textStyle(.small)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.xs)
                ImageSourceButtons(source: $problemSource, kind: kind).padding(.top, 15)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, minHeight: Metrics.photoAreaMinHeight)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
        }
    }

    // MARK: Class chips

    private var classGroup: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            groupLabel("Category", optional: true)
            if !courses.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.s) {
                        ForEach(courses, id: \.self) { item in
                            FilterChip(title: item, isSelected: !addingNewCourse && course == item) {
                                addingNewCourse = false
                                course = item
                                focused = nil
                            }
                        }
                        FilterChip(title: "+ New", isSelected: addingNewCourse) {
                            addingNewCourse = true
                            course = ""
                            focused = .course
                        }
                    }
                    .padding(.horizontal, Spacing.screen)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Spacing.screen)
            }
            if addingNewCourse {
                textField("e.g. LeetCode, CS 189, Interview prep", text: $course, focus: .course)
                    .textInputAutocapitalization(.words)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: addingNewCourse)
    }

    // MARK: Solution photo (Figma `.optional-photo`, required here)

    private func solutionRow(kind: ImageKind) -> some View {
        let noun = kind == .photo ? "photo" : "file"
        let label = HStack(spacing: Spacing.m) {
            Group {
                if let solutionImage,
                   let thumb = ThumbnailCache.shared.image(for: solutionImage, key: "new-solution", maxPixel: 120) {
                    Image(uiImage: thumb).resizable().scaledToFill()
                } else {
                    Image(systemName: kind == .photo ? "photo" : "square.and.arrow.up")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Palette.accent)
                }
            }
            .frame(width: Metrics.photoIconSmall, height: Metrics.photoIconSmall)
            .background(Palette.accentSoft)
            .clipShape(RoundedRectangle(cornerRadius: solutionImage == nil ? Metrics.photoIconSmall / 2 : Radius.small,
                                        style: .continuous))
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(solutionImage == nil ? "Add solution \(noun)" : "Solution image added")
                    .textStyle(.rowTitle)
                    .foregroundStyle(Palette.text)
                Text(solutionImage == nil
                     ? (kind == .photo ? "Hidden until you redo it" : "PDF, JPG, JPEG, or PNG · hidden until you redo it")
                     : "Tap to change")
                    .textStyle(.small)
                    .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: Spacing.s)
            Image(systemName: solutionImage == nil ? "plus" : "checkmark")
                .font(.system(size: 19, weight: solutionImage == nil ? .regular : .semibold))
                .foregroundStyle(solutionImage == nil ? Palette.accent : Palette.success)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: Metrics.solutionRow)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.search, style: .continuous))
        .contentShape(Rectangle())

        return ImageSourceMenu(source: $solutionSource, kind: kind,
                               onRemove: solutionImage == nil ? nil : { withAnimation { solutionImage = nil } }) {
            label
        }
        .imageDrop { data in withAnimation(.reveal) { solutionImage = data } }
    }

    // MARK: Fields (Figma `.form-group`)

    private func groupLabel(_ title: String, optional: Bool) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(title).fontWeight(.semibold).foregroundStyle(Palette.text)
            if optional { Text("Optional").foregroundStyle(Palette.tertiary) }
        }
        .textStyle(.caption)
        .padding(.horizontal, Spacing.xxs)
    }

    private func field(title: String, optional: Bool, placeholder: String,
                       text: Binding<String>, focus: Field) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            groupLabel(title, optional: optional)
            textField(placeholder, text: text, focus: focus)
        }
    }

    private func textField(_ placeholder: String, text: Binding<String>, focus: Field) -> some View {
        TextField(placeholder, text: text, prompt: Text(placeholder).foregroundStyle(Palette.tertiary))
            .textStyle(.body)
            .foregroundStyle(Palette.text)
            .focused($focused, equals: focus)
            .submitLabel(.next)
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.field)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    // MARK: Photo / text switch and editors

    private func modePicker(title: String, mode: Binding<InputMode>) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s) {
                groupLabel(title, optional: false)
                Spacer(minLength: Spacing.s)
                modeChips(mode)
            }
            VStack(alignment: .leading, spacing: Spacing.s) {
                groupLabel(title, optional: false)
                HStack(spacing: Spacing.s) { modeChips(mode) }
            }
        }
    }

    private func modeChips(_ mode: Binding<InputMode>) -> some View {
        ForEach(InputMode.allCases, id: \.self) { option in
            FilterChip(title: option.title, isSelected: mode.wrappedValue == option) {
                mode.wrappedValue = option
                focused = nil
            }
        }
    }

    /// Multi-line editor. `code` = monospaced, no autocorrect/capitalization.
    private func editor(text: Binding<String>, placeholder: String, code: Bool, focus: Field) -> some View {
        ZStack(alignment: .topLeading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .textStyle(.body)
                    .foregroundStyle(Palette.tertiary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .allowsHitTesting(false)
            }
            TextEditor(text: text)
                .font(code ? .system(.callout, design: .monospaced) : .body)
                .foregroundStyle(Palette.text)
                .scrollContentBackground(.hidden)
                .autocorrectionDisabled(code)
                .textInputAutocapitalization(code ? .never : .sentences)
                .focused($focused, equals: focus)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
        }
        .frame(minHeight: 150)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    // MARK: Save (Figma `.sheet-save`)

    private var saveBar: some View {
        VStack(spacing: Spacing.s) {
            if overQuota {
                Label(AccountError.quotaExceeded.localizedDescription, systemImage: "externaldrive.badge.exclamationmark")
                    .textStyle(.small)
                    .foregroundStyle(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Save Problem", action: save)
                .buttonStyle(.primary)
                .disabled(!canSave)
        }
            .padding(.horizontal, Spacing.screen)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.s)
            .background(
                LinearGradient(stops: [.init(color: Palette.background.opacity(0), location: 0),
                                       .init(color: Palette.background, location: 0.22)],
                               startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea())
            .sensoryFeedback(.success, trigger: canSave)
    }

    private func save() {
        guard canSave else { return }
        let problem = Problem(problemImage: problemImage ?? Data(), solutionImage: solutionImage ?? Data(),
                              course: course.trimmingCharacters(in: .whitespacesAndNewlines),
                              topic: topic.trimmingCharacters(in: .whitespacesAndNewlines),
                              missReason: missReason.trimmingCharacters(in: .whitespacesAndNewlines),
                              problemText: problemText.trimmingCharacters(in: .whitespacesAndNewlines),
                              solutionText: TextCleanup.code(solutionText),
                              link: link.trimmingCharacters(in: .whitespacesAndNewlines))
        context.insert(problem)
        try? context.save()
        SyncService.shared.request(context: context, account: account)
        Task {
            await NotificationScheduler.requestPermissionIfNeeded()
            NotificationScheduler.reschedule(context: context)
        }
        onSaved()
        dismiss()
    }
}
