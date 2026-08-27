import SwiftData
import SwiftUI

struct TAOnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hasStarted = false
    @State private var step = 0
    @State private var identityDescription = ""
    @State private var name = ""
    @State private var relationshipState = ""
    @State private var voice: CuratedVoice?
    @State private var usesCustomIdentity = false
    @State private var usesCustomRelationship = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?

    private let totalSteps = 4

    private enum Field: Hashable {
        case identity
        case name
        case relationship
    }

    var body: some View {
        ZStack {
            TayaScreenBackground()
            if hasStarted {
                questions
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                welcome
                    .transition(.opacity)
            }
        }
        .tint(TayaTheme.accentStrong)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 48)
            TayaBrandMark(size: 88)
            Text("Taya")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(TayaTheme.ink)
                .padding(.top, 28)
            Text("让一个熟悉的声音，\n随时接起你的电话。")
                .font(.title2.weight(.medium))
                .foregroundStyle(TayaTheme.ink)
                .lineSpacing(5)
                .padding(.top, 14)
            Text("用四个简单问题，创建只属于你的固定 TA。你们的记忆和关系会留在这台 iPhone 上。")
                .font(.body)
                .foregroundStyle(TayaTheme.secondaryInk)
                .lineSpacing(4)
                .padding(.top, 18)
                .frame(maxWidth: 420, alignment: .leading)
            Spacer()
            Button("开始设置") {
                animate { hasStarted = true }
            }
            .buttonStyle(TayaPrimaryButtonStyle())
            Text("只需约 1 分钟")
                .font(.caption)
                .foregroundStyle(TayaTheme.secondaryInk)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }

    private var questions: some View {
        VStack(spacing: 0) {
            progressHeader
            ScrollView {
                Group {
                    switch step {
                    case 0: identityQuestion
                    case 1: nameQuestion
                    case 2: relationshipQuestion
                    default: voiceQuestion
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TayaTheme.pagePadding)
                .padding(.top, 24)
                .padding(.bottom, 24)
                .id(step)
                .transition(.opacity)
            }
            .scrollDismissesKeyboard(.interactively)
            bottomControls
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Taya")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(TayaTheme.ink)
                Spacer()
                Text("\(step + 1) / \(totalSteps)")
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .foregroundStyle(TayaTheme.secondaryInk)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(TayaTheme.divider)
                    Capsule()
                        .fill(TayaTheme.accent)
                        .frame(width: proxy.size.width * CGFloat(step + 1) / CGFloat(totalSteps))
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, TayaTheme.pagePadding)
        .padding(.top, 16)
    }

    private var identityQuestion: some View {
        questionContainer(
            title: "TA 是谁？",
            subtitle: "先选择最接近的身份。之后每一通电话，都会从这里继续。"
        ) {
            ForEach(TAOnboardingPresets.identities) { option in
                TayaChoiceCard(
                    systemName: option.systemName,
                    title: option.title,
                    subtitle: option.subtitle,
                    isSelected: !usesCustomIdentity && identityDescription == option.value
                ) {
                    animate {
                        usesCustomIdentity = false
                        identityDescription = option.value
                        errorMessage = nil
                        focusedField = nil
                    }
                }
            }
            customAnswerButton(
                title: "都不是，我自己描述",
                isSelected: usesCustomIdentity
            ) {
                animate {
                    usesCustomIdentity = true
                    identityDescription = ""
                    errorMessage = nil
                    focusedField = .identity
                }
            }
            if usesCustomIdentity {
                customEditor(
                    placeholder: "例如：一个温柔但嘴有点毒的人",
                    text: $identityDescription,
                    field: .identity
                )
            }
        }
    }

    private var nameQuestion: some View {
        questionContainer(
            title: "TA 叫什么？",
            subtitle: "这个名字会出现在联系人、来电和每一段共同记忆里。"
        ) {
            VStack(spacing: 22) {
                AvatarView(
                    initial: DefaultTAAssetGenerator.initial(for: name),
                    backgroundHex: "#708F82",
                    size: 104
                )
                .opacity(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)

                TextField("输入 TA 的名字", text: $name)
                    .font(.title3.weight(.medium))
                    .textInputAutocapitalization(.words)
                    .submitLabel(.continue)
                    .focused($focusedField, equals: .name)
                    .onSubmit(advance)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 58)
                    .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous)
                            .stroke(focusedField == .name ? TayaTheme.accent : TayaTheme.divider, lineWidth: 1.5)
                    }
                    .foregroundStyle(TayaTheme.ink)
                    .accessibilityLabel("TA 的名字")
            }
            .padding(.top, 8)
        }
    }

    private var relationshipQuestion: some View {
        questionContainer(
            title: "你们现在是什么关系？",
            subtitle: "这是关系的起点，不是永久标签。它会随着相处自然变化。"
        ) {
            ForEach(TAOnboardingPresets.relationships) { option in
                TayaChoiceCard(
                    systemName: option.systemName,
                    title: option.title,
                    subtitle: option.subtitle,
                    isSelected: !usesCustomRelationship && relationshipState == option.value
                ) {
                    animate {
                        usesCustomRelationship = false
                        relationshipState = option.value
                        errorMessage = nil
                        focusedField = nil
                    }
                }
            }
            customAnswerButton(
                title: "都不准确，我自己描述",
                isSelected: usesCustomRelationship
            ) {
                animate {
                    usesCustomRelationship = true
                    relationshipState = ""
                    errorMessage = nil
                    focusedField = .relationship
                }
            }
            if usesCustomRelationship {
                customEditor(
                    placeholder: "例如：大学同学，已经很久没联系",
                    text: $relationshipState,
                    field: .relationship
                )
            }
        }
    }

    private var voiceQuestion: some View {
        questionContainer(
            title: "选择 TA 的声音",
            subtitle: "选择更适合你们相处方式的感觉。声音会在真实通话时生效。"
        ) {
            ForEach(CuratedVoice.allCases) { option in
                TayaChoiceCard(
                    systemName: voiceSymbol(for: option),
                    title: option.displayName,
                    subtitle: option.description,
                    isSelected: voice == option
                ) {
                    animate {
                        voice = option
                        errorMessage = nil
                    }
                }
            }
        }
    }

    private func questionContainer<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 9) {
                Text(title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(TayaTheme.ink)
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(TayaTheme.secondaryInk)
                    .lineSpacing(3)
            }
            VStack(spacing: 12) { content() }
        }
    }

    private func customAnswerButton(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: "square.and.pencil")
                Text(title)
                Spacer()
                if isSelected { Image(systemName: "checkmark") }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? TayaTheme.accentStrong : TayaTheme.secondaryInk)
            .frame(minHeight: 48)
            .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
    }

    private func customEditor(
        placeholder: String,
        text: Binding<String>,
        field: Field
    ) -> some View {
        ZStack(alignment: .topLeading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .foregroundStyle(TayaTheme.secondaryInk.opacity(0.7))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 17)
            }
            TextEditor(text: text)
                .scrollContentBackground(.hidden)
                .focused($focusedField, equals: field)
                .frame(minHeight: 112)
                .padding(12)
                .foregroundStyle(TayaTheme.ink)
        }
        .background(TayaTheme.surface, in: RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TayaTheme.controlRadius, style: .continuous)
                .stroke(TayaTheme.accent, lineWidth: 1.5)
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 8) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Button {
                    focusedField = nil
                    errorMessage = nil
                    if step == 0 {
                        animate { hasStarted = false }
                    } else {
                        animate { step -= 1 }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .accessibilityLabel("上一步")
                }
                .buttonStyle(TayaSecondaryButtonStyle())

                Button(step == totalSteps - 1 ? "完成设置" : "继续", action: advance)
                    .buttonStyle(TayaPrimaryButtonStyle())
                    .disabled(!canContinue)
                    .opacity(canContinue ? 1 : 0.42)
            }
        }
        .padding(.horizontal, TayaTheme.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
    }

    private var canContinue: Bool {
        switch step {
        case 0: !identityDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case 1: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case 2: !relationshipState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default: voice != nil
        }
    }

    private func voiceSymbol(for voice: CuratedVoice) -> String {
        switch voice {
        case .maleA: "waveform.path"
        case .femaleA: "waveform"
        case .softA: "waveform.badge.mic"
        }
    }

    private func advance() {
        focusedField = nil
        errorMessage = nil
        guard canContinue else {
            errorMessage = validationMessage
            return
        }
        guard step == totalSteps - 1 else {
            animate { step += 1 }
            if step == 1 { focusedField = .name }
            return
        }
        guard let voice else { return }

        do {
            let repository = SwiftDataTARepository(context: modelContext)
            let service = TAOnboardingService(repository: repository)
            try service.createTA(from: CreateTARequest(
                identityDescription: identityDescription,
                name: name,
                relationshipState: relationshipState,
                voice: voice
            ))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var validationMessage: String {
        switch step {
        case 0: TAOnboardingError.missingIdentity.localizedDescription
        case 1: TAOnboardingError.missingName.localizedDescription
        case 2: TAOnboardingError.missingRelationship.localizedDescription
        default: "选择一种最适合 TA 的声音。"
        }
    }

    private func animate(_ changes: @escaping () -> Void) {
        if reduceMotion {
            changes()
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86), changes)
        }
    }
}
