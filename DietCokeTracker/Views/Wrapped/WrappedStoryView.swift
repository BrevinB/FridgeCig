import SwiftUI
import Combine

/// Full-screen, tap-through story for a `YearWrapped`.
/// Tap right/left to move, hold to pause, swipe down to close.
struct WrappedStoryView: View {
    let wrapped: YearWrapped
    private let slides: [WrappedSlide]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var index = 0
    @State private var progress: Double = 0
    @State private var isHolding = false
    @State private var pressStart: Date?
    @State private var shareImage: UIImage?
    @State private var reportedCompletion = false
    @State private var cardStyle: RecapCardStyle = .midnight
    @State private var showingPaywall = false
    @EnvironmentObject private var purchaseService: PurchaseService

    private let slideDuration: Double = 6.5
    private static let tickInterval: Double = 1.0 / 30
    private let timer = Timer.publish(every: tickInterval, on: .main, in: .common).autoconnect()

    private let autoplay: Bool

    /// - Parameters:
    ///   - startAt: slide to open on (screenshot rig).
    ///   - autoplay: false holds each slide until tapped.
    init(wrapped: YearWrapped, startAt: WrappedSlide? = nil, autoplay: Bool = true) {
        self.wrapped = wrapped
        let slides = WrappedSlide.slides(for: wrapped)
        self.slides = slides
        self.autoplay = autoplay
        _index = State(initialValue: startAt.flatMap { slides.firstIndex(of: $0) } ?? 0)
    }

    private var current: WrappedSlide { slides[index] }

    /// The summary waits for the user; VoiceOver users move at their own pace.
    private var autoAdvances: Bool { autoplay && current != .summary && !voiceOverEnabled }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                current.palette.background
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.45), value: index)

                Group {
                    if current == .summary {
                        summary
                    } else {
                        WrappedSlideView(slide: current, wrapped: wrapped)
                    }
                }
                // New identity per slide so reveal/count-up animations replay.
                .id(current)
                .transition(.opacity)
                .padding(.top, 70)
                .padding(.bottom, 24)
            }
            .contentShape(Rectangle())
            .gesture(storyGesture(width: geo.size.width))
            .overlay(alignment: .top) { header }
        }
        .statusBarHidden()
        .onReceive(timer) { _ in
            guard autoAdvances, !isHolding else { return }
            progress += Self.tickInterval / slideDuration
            if progress >= 1 { advance() }
        }
        .accessibilityAction(named: "Next") { advance() }
        .accessibilityAction(named: "Previous") { goBack() }
        .accessibilityAction(.escape) { dismiss() }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(slides.indices, id: \.self) { i in
                    GeometryReader { bar in
                        Capsule().fill(current.palette.foreground.opacity(0.25))
                            .overlay(alignment: .leading) {
                                Capsule().fill(current.palette.foreground)
                                    .frame(width: bar.size.width * fill(for: i))
                            }
                    }
                    .frame(height: 3)
                }
            }
            .accessibilityHidden(true)

            HStack {
                Text("FridgeCig Wrapped \(String(wrapped.year))")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(current.palette.secondary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(current.palette.foreground)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(current.palette.foreground.opacity(0.15)))
                }
                .accessibilityLabel("Close")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func fill(for i: Int) -> Double {
        if i < index { return 1 }
        if i > index { return 0 }
        return current == .summary ? 1 : min(progress, 1)
    }

    // MARK: Summary

    private var summary: some View {
        VStack(spacing: 22) {
            GeometryReader { geo in
                let scale = min(geo.size.width / WrappedShareCard.size.width,
                                geo.size.height / WrappedShareCard.size.height)
                WrappedShareCard(wrapped: wrapped, style: cardStyle)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.12)))
                    .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                    .scaleEffect(scale)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .wrappedReveal(0)

            RecapStylePicker(style: $cardStyle, isPremium: purchaseService.isPremium) {
                showingPaywall = true
            }
            .padding(.horizontal, 24)
            .wrappedReveal(1)
            .onChange(of: cardStyle) { _, style in
                shareImage = WrappedShareCard.render(wrapped, style: style)
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView(highlight: .recaps)
            }

            HStack(spacing: 12) {
                Button {
                    index = 0
                    progress = 0
                } label: {
                    Label("Replay", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(.white.opacity(0.14)))
                        .foregroundStyle(.white)
                }

                if let image = shareImage {
                    ShareLink(
                        item: Image(uiImage: image),
                        message: Text("My \(String(wrapped.year)) in \(wrapped.drinkName), tracked with FridgeCig."),
                        preview: SharePreview("My \(String(wrapped.year)) FridgeCig Wrapped", image: Image(uiImage: image))
                    ) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Color.dietCokeRed))
                            .foregroundStyle(.white)
                    }
                    .simultaneousGesture(TapGesture().onEnded {
                        TelemetryService.wrappedShared(year: wrapped.year)
                    })
                }
            }
            .padding(.horizontal, 24)
            .wrappedReveal(1)
        }
        .onAppear {
            if shareImage == nil {
                shareImage = WrappedShareCard.render(wrapped)
                #if DEBUG && targetEnvironment(simulator)
                if let data = shareImage?.pngData() {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("wrapped-share.png")
                    try? data.write(to: url)
                    print("FC-RIG: wrapped share image at \(url.path)")
                }
                #endif
            }
            if !reportedCompletion {
                reportedCompletion = true
                TelemetryService.wrappedCompleted(year: wrapped.year, slideCount: slides.count)
                WrappedAvailability.markFinished(wrapped.year)
            }
        }
    }

    // MARK: Navigation

    private func advance() {
        guard index < slides.count - 1 else { return }
        withAnimation(.easeInOut(duration: 0.3)) { index += 1 }
        progress = 0
        HapticManager.lightImpact()
    }

    private func goBack() {
        guard index > 0 else {
            progress = 0
            return
        }
        withAnimation(.easeInOut(duration: 0.3)) { index -= 1 }
        progress = 0
    }

    /// One gesture for tap-to-advance, hold-to-pause, horizontal swipe and swipe-down-to-close.
    /// Child buttons (close, share, replay) still win because they sit above it.
    private func storyGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if pressStart == nil { pressStart = Date() }
                isHolding = true
            }
            .onEnded { value in
                let held = Date().timeIntervalSince(pressStart ?? Date())
                pressStart = nil
                isHolding = false

                let t = value.translation
                if t.height > 120, abs(t.width) < 100 {
                    dismiss()
                } else if abs(t.width) > 60, abs(t.width) > abs(t.height) {
                    t.width < 0 ? advance() : goBack()
                } else if held < 0.3, hypot(t.width, t.height) < 12 {
                    value.location.x < width * 0.3 ? goBack() : advance()
                }
            }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Story") {
    WrappedStoryView(wrapped: WrappedSampleData.make())
}

#Preview("Share card") {
    WrappedShareCard(wrapped: WrappedSampleData.make())
}
#endif
