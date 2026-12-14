//
//  KeyboardViewController.swift
//  Keyboard
//
//  Created by ensan on 2020/04/06.
//  Copyright © 2020 ensan. All rights reserved.
//

import AzooKeyUtils
import Combine
import Contacts
import CustardKit
import KanaKanjiConverterModule
import KanaKanjiConverterModuleWithDefaultDictionary
import KeyboardViews
import SwiftUI
import SwiftUtils
import UIKit

final private class KeyboardHostingController<Content: View>: UIHostingController<Content> {
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        .bottom
    }
}

extension UIInputView: @retroactive UIInputViewAudioFeedback {
    open var enableInputClicksWhenVisible: Bool {
        true
    }
}

extension UIKeyboardType: @retroactive CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .URL: return ".URL"
        case .asciiCapable: return ".asciiCapable"
        case .asciiCapableNumberPad: return ".asciiCapableNumberPad"
        case .decimalPad: return ".decimalPad"
        case .default: return ".default"
        case .emailAddress: return ".emailAddress"
        case .namePhonePad: return ".namePhonePad"
        case .numberPad: return ".numberPad"
        case .numbersAndPunctuation: return ".numbersAndPunctuation"
        case .phonePad: return ".phonePad"
        case .twitter: return ".twitter"
        case .webSearch: return ".webSearch"
        @unknown default:
            return "unknown value: \(self.rawValue)"
        }
    }
}

final class KeyboardViewController: UIInputViewController {
    private static var keyboardViewHost: KeyboardHostingController<Keyboard>?
    private static var loadedInstanceCount: Int = 0
    private static let action = KeyboardActionManager()
    private static let variableStates = VariableStates(
        clipboardHistoryManagerConfig: ClipboardHistoryManagerConfig(),
        tabManagerConfig: TabManagerConfig(),
        userDefaults: UserDefaults.standard,
        // Conversion-report prompts are disabled: Positive Finger never uploads input.
        sharedUserDefaults: nil
    )

    @MainActor struct Keyboard: View {
        var theme: AzooKeyTheme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var feedbackID: UUID?
        @State private var feedbackText = PositivePraise.random()
        @State private var storageWarning = false
        @ObservedObject private var keyStates = KeyboardViewController.variableStates
        @AppStorage(KeyboardActionManager.kanaTapSetting, store: KeyboardActionManager.kanaTapDefaults)
        private var kanaTap = false

        @AppStorage("sound_enable_setting", store: KeyboardActionManager.kanaTapDefaults)
        private var typingSound = true
        @AppStorage("enable_key_haptics", store: KeyboardActionManager.kanaTapDefaults)
        private var typingHaptics = true

        private var showsSettings: Bool {
            keyStates.boolStates[VariableStates.BoolStates.positiveFingerSettingsKey] == true
        }

        var body: some View {
            ZStack {
                keyboard
                    .allowsHitTesting(!showsSettings)
                    .accessibilityHidden(showsSettings)
                if showsSettings { typingSettings }
            }
            .ignoresSafeArea()
        }

        private var typingSettings: some View {
            VStack(spacing: 0) {
                HStack {
                    Text("キーボード設定")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("入力に戻る") {
                        keyStates.boolStates[VariableStates.BoolStates.positiveFingerSettingsKey] = false
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("日本語").frame(width: 54, alignment: .leading)
                            layoutButton("フリック", selected: JapaneseKeyboardLayout.value == .flick) {
                                JapaneseKeyboardLayout.value = .flick
                                move(to: .user_japanese)
                            }
                            layoutButton("ローマ字", selected: JapaneseKeyboardLayout.value == .qwerty) {
                                JapaneseKeyboardLayout.value = .qwerty
                                move(to: .user_japanese)
                            }
                        }
                        HStack {
                            Text("英語").frame(width: 54, alignment: .leading)
                            layoutButton("QWERTY", selected: EnglishKeyboardLayout.value == .qwerty) {
                                EnglishKeyboardLayout.value = .qwerty
                                move(to: .user_english)
                            }
                            layoutButton("フリック", selected: EnglishKeyboardLayout.value == .flick) {
                                EnglishKeyboardLayout.value = .flick
                                move(to: .user_english)
                            }
                        }
                        Toggle("かなの連打入力を併用", isOn: $kanaTap)
                        Toggle("タイプ音", isOn: $typingSound)
                        Toggle("キーの振動", isOn: $typingHaptics)
                    }
                    .font(.subheadline)
                    .padding(12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(PopKeyboard.ink)
            .tint(Color(red: 0.45, green: 0.33, blue: 0.85))
            .background(Color(uiColor: .systemBackground))
        }

        private func layoutButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Text(title)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        selected ? Color.purple.opacity(0.18) : Color(uiColor: .secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }

        private func move(to tab: TabData.SystemTab) {
            KeyboardViewController.action.registerAction(.moveTab(.system(tab)), variableStates: keyStates)
        }

        private var keyboard: some View {
            KeyboardView<AzooKeyKeyboardViewExtension>(
                usesPositiveFingerLayout: true,
                emojiDictionaryURL: TextReplacer.defaultEmojiGenreDictionaryURL
            )
                .themeEnvironment(theme)
                .environment(\.keyboardKeyCornerRadius, KeyboardThemeStore.cornerRadius())
                .environment(\.userActionManager, KeyboardViewController.action)
                .environmentObject(KeyboardViewController.variableStates)
                // Feedback floats above the keys without reserving layout height, so the
                // keyboard keeps exactly the height iOS expects (no top/bottom dead space).
                .overlay(alignment: .top) {
                    if storageWarning || feedbackID != nil {
                        HStack(spacing: 6) {
                            Image(systemName: storageWarning ? "exclamationmark.triangle.fill" : "sparkles")
                            Text(storageWarning ? "ポイントを共有できません。フルアクセスを確認してください" : feedbackText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(storageWarning ? Color.orange : PopKeyboard.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(PopKeyboard.ink.opacity(0.08)))
                        .padding(.top, 2)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                    }
                }
            .onReceive(NotificationCenter.default.publisher(for: .positiveStorageAvailable)) { _ in
                storageWarning = false
            }
            .onReceive(NotificationCenter.default.publisher(for: .positiveStorageUnavailable)) { _ in
                storageWarning = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .positiveExpressionDetected)) { _ in
                // A failed shared write emits its own status; do not overwrite it with success.
                feedbackText = PositivePraise.random()
                KeyboardFeedback<AzooKeyKeyboardViewExtension>.tabOrOtherKey()
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    feedbackID = UUID()
                }
            }
            .task(id: feedbackID) {
                guard feedbackID != nil else { return }
                do { try await Task.sleep(nanoseconds: 2_000_000_000) }
                catch { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    feedbackID = nil
                }
            }
            .onDisappear { feedbackID = nil }
        }
    }

    /// Local colour bridge; the keyboard target cannot import the app's `Pop` palette.
    private enum PopKeyboard {
        static let ink = Color(red: 0.15, green: 0.13, blue: 0.23)
    }

    private var keyboardHeightConstraint: NSLayoutConstraint?
    private var hostViewWidthConstraint: NSLayoutConstraint?
    private var hostViewHeightConstraint: NSLayoutConstraint?
    private var hostViewBottomConstraint: NSLayoutConstraint?
    private var cancellables = Set<AnyCancellable>()
    private var lastKnownContainerSize: CGSize = .zero
    private var lastJudgmentDocumentID: UUID?

    // 現在のデバイス向きをWindowSceneから判定（取得不能時はUIDeviceでフォールバック）
    private func currentKeyboardOrientation() -> KeyboardOrientation {
        if let orientation = self.view.window?.windowScene?.interfaceOrientation {
            if orientation.isPortrait {
                return .vertical
            }
            if orientation.isLandscape {
                return .horizontal
            }
        }
        // Fallback: UIDeviceの向き
        switch UIDevice.current.orientation {
        case .landscapeLeft, .landscapeRight:
            return .horizontal
        case .portrait, .portraitUpsideDown:
            return .vertical
        default:
            // 不明時は現在値を維持
            return KeyboardViewController.variableStates.keyboardOrientation
        }
    }

    private func currentKeyboardViewSize() -> CGSize {
        let viewSize = self.view.bounds.size
        if viewSize != .zero {
            return viewSize
        }
        if let superviewSize = self.view.superview?.bounds.size, superviewSize != .zero {
            return superviewSize
        }
        return self.rootParentViewController.view.bounds.size
    }

    private func applySizeUpdate(size: CGSize, orientation overrideOrientation: KeyboardOrientation? = nil, shouldUpdateHeight: Bool = false) {
        guard size.width > 0 else {
            return
        }
        let baseOrientation = overrideOrientation ?? currentKeyboardOrientation()
        let orientation: KeyboardOrientation
        if UIDevice.current.userInterfaceIdiom == .pad, size.width < 400 {
            orientation = .vertical
        } else {
            orientation = baseOrientation
        }
        SemiStaticStates.shared.setScreenWidth(size.width)
        KeyboardViewController.variableStates.setContainerWidth(size.width, orientation: orientation)
        if shouldUpdateHeight {
            self.updateScreenHeight()
        }
    }

    override func loadView() {
        super.loadView()
        // これをやることで背景が透け透けになり、OSネイティブに近い表示になる
        self.view.backgroundColor = .clear
    }

    override func viewDidLoad() {
        debug(#function, "loadedInstanceCount:", KeyboardViewController.loadedInstanceCount)
        super.viewDidLoad()
        // The keyboard's colors come from the theme catalog, not the host app's
        // light/dark appearance. Forcing light avoids a black native base showing
        // through behind pastel themes when the host app is in dark mode.
        overrideUserInterfaceStyle = .light
        SemiStaticStates.shared.setup()
        KeyboardViewController.loadedInstanceCount += 1
        // 初期化の順序としてこの位置に置くこと
        KeyboardViewController.variableStates.initialize()

        self.setupInitialKeyboardHeight()

        KeyboardViewController.variableStates
            .$interfaceSize
            .combineLatest(
                KeyboardViewController.variableStates.$resizingState,
                KeyboardViewController.variableStates.$maximumHeight,
                KeyboardViewController.variableStates.$upsideComponent
            )
            .combineLatest(
                KeyboardViewController.variableStates.$boolStates
                    .map { $0["isTextMagnifying"] ?? false }
                    .removeDuplicates()
            )
            .combineLatest(KeyboardViewController.variableStates.$interfaceBottomOffset)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] combinedValues, bottomOffset in
                guard let self = self else { return }
                let (values, isTextMagnifying) = combinedValues
                let (interfaceSize, state, maxH, upsideComponent) = values
                // In resizing mode use the dynamic maxH; otherwise default to interfaceSize.height
                // 1. upsideComponentの高さを計算する（存在しない場合は0）
                let upsideComponentHeight = upsideComponent.map { component in
                    Design.upsideComponentHeight(
                        component,
                        context: KeyboardViewController.variableStates.layoutContext
                    )
                } ?? 0

                let currentBodyHeight = (state == .resizing)
                    ? maxH
                    : interfaceSize.height + bottomOffset
                let bodyHeight = if isTextMagnifying {
                    max(
                        currentBodyHeight,
                        Design.keyboardHeight(
                            context: KeyboardViewController.variableStates.layoutContext
                        )
                    )
                } else {
                    currentBodyHeight
                }

                // 3. 全体の高さを「本体の高さ + upsideComponentの高さ」として計算する
                let totalHeight = bodyHeight + upsideComponentHeight + Design.keyboardScreenBottomPadding
                SharedStore.setResolvedKeyboardSize(
                    CGSize(
                        width: KeyboardViewController.variableStates.containerWidth,
                        height: interfaceSize.height + bottomOffset + Design.keyboardScreenBottomPadding
                    ),
                    orientation: KeyboardViewController.variableStates.keyboardOrientation
                )

                // 4. 計算した全体の高さを制約に設定する
                self.setKeyboardHeight(to: totalHeight)
            }
            .store(in: &cancellables)
    }

    private func setupKeyboardView() {
        PositiveKeyboardTracker.shared.sensitiveInputCheck = { [weak self] in
            guard let self else { return true }
            let type = self.textDocumentProxy.textContentType ?? nil
            return (self.textDocumentProxy.isSecureTextEntry ?? false)
                || type == .password || type == .newPassword
                || type == .oneTimeCode || type == .creditCardNumber
        }
        let theme = self.getCurrentTheme()
        let host: KeyboardHostingController<Keyboard>
        if let existing = KeyboardViewController.keyboardViewHost {
            if existing.parent === self, existing.view.superview === self.view {
                existing.rootView.theme = theme
                return
            }
            // A previous controller may have been dismissed without deallocating the host.
            // Detach it first so the same hosting controller is never added twice.
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
            existing.rootView.theme = theme
            host = existing
        } else {
            host = KeyboardHostingController(rootView: Keyboard(theme: theme))
        }

        // コントロールセンターを出しにくくする。
        host.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()

        host.view.translatesAutoresizingMaskIntoConstraints = false
        self.view.translatesAutoresizingMaskIntoConstraints = true
        // 背景をOSネイティブにするのに必要
        host.view.backgroundColor = .clear
        host.overrideUserInterfaceStyle = .light

        self.addChild(host)
        self.view.addSubview(host.view)
        host.didMove(toParent: self)

        // 初期値に対してはゼロを指定しておく
        self.keyboardHeightConstraint = self.keyboardHeightConstraint ?? self.view.heightAnchor.constraint(equalToConstant: 0)
        self.keyboardHeightConstraint?.isActive = false

        self.hostViewWidthConstraint = self.hostViewWidthConstraint ?? host.view.widthAnchor.constraint(equalTo: self.view.widthAnchor)
        self.hostViewHeightConstraint = self.hostViewHeightConstraint ?? host.view.heightAnchor.constraint(equalTo: self.view.heightAnchor)
        self.hostViewBottomConstraint = self.hostViewBottomConstraint ?? host.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        NSLayoutConstraint.activate([
            self.hostViewWidthConstraint!, self.hostViewHeightConstraint!, self.hostViewBottomConstraint!
        ])
        KeyboardViewController.keyboardViewHost = host
        KeyboardViewController.action.setDelegateViewController(self)
        KeyboardViewController.action.setResultViewUpdateCallback(Self.variableStates)
    }

    private func getCurrentTheme() -> AzooKeyTheme {
        let indexManager = ThemeIndexManager.load()
        let defaultTheme = AzooKeySpecificTheme.default
        // Always use the selected catalog theme. Dark-mode overrides made pastel
        // themes fall back to the native black base in dark host apps.
        return (try? indexManager.theme(at: indexManager.selectedIndex)) ?? defaultTheme
    }

    private func setupInitialKeyboardHeight() {
        @KeyboardSetting(.keyboardHeightScale) var keyboardHeightScale: Double

        guard keyboardHeightScale != 1 else { return }

        let hasOverwritten = Self.variableStates.keyboardInternalSettingManager.oneHandedModeSetting.heightItem(orientation: Self.variableStates.keyboardOrientation).userHasOverwrittenKeyboardHeightSetting

        let heightScaleToApply = hasOverwritten ? 1.0 : keyboardHeightScale
        KeyboardViewController.variableStates.heightScaleFromKeyboardHeightSetting = heightScaleToApply
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // サイズに関する情報はこのタイミングで設定する
        if #available(iOS 26, *) {
            let size = self.currentKeyboardViewSize()
            self.applySizeUpdate(size: size)
        } else {
            let size = self.rootParentViewController.view.bounds.size
            SemiStaticStates.shared.setScreenWidth(size.width)
            KeyboardViewController.variableStates.setContainerWidth(
                size.width,
                orientation: UIScreen.main.bounds.width < UIScreen.main.bounds.height ? .vertical : .horizontal
            )
        }
        // キーボードのセットアップはこの段階で行う
        self.setupKeyboardView()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        lastJudgmentDocumentID = self.textDocumentProxy.documentIdentifier
        self.updateStates()

        // Floating Keyboardなどの一部の処理に限り、このタイミングにならないとウィンドウ幅が不明なケースが存在する
        if #available(iOS 26, *) {
            let size = self.currentKeyboardViewSize()
            self.applySizeUpdate(size: size, shouldUpdateHeight: true)
            debug(#function, size)
        } else {
            let size = self.rootParentViewController.view.bounds.size
            if size.width < SemiStaticStates.shared.screenWidth {
                SemiStaticStates.shared.setScreenWidth(size.width)
                KeyboardViewController.variableStates.setContainerWidth(
                    size.width,
                    orientation: UIScreen.main.bounds.size.width < UIScreen.main.bounds.size.height ? .vertical : .horizontal
                )
                self.updateScreenHeight()
                debug(#function, size)
            }
        }

        // viewDidAppearで実施する
        for gesture in view.window?.gestureRecognizers ?? [] {
            gesture.delaysTouchesBegan = false
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // iOS 26以上で、レイアウト確定後に向き・サイズを反映
        if #available(iOS 26, *) {
            let size = self.currentKeyboardViewSize()
            guard size != .zero, size != lastKnownContainerSize else {
                return
            }
            lastKnownContainerSize = size
            self.applySizeUpdate(size: size, shouldUpdateHeight: true)
            debug(#function, "size updated:", size, "orientation:", currentKeyboardOrientation())
        }
    }

    func updateStates() {
        // キーボードタイプはviewDidAppearのタイミングで取得できる
        KeyboardViewController.variableStates.setKeyboardType(self.textDocumentProxy.keyboardType)
        KeyboardViewController.variableStates.setTextContentType(self.textDocumentProxy.textContentType)

        // クリップボード履歴を更新する
        KeyboardViewController.variableStates.clipboardHistoryManager.reload()
        KeyboardViewController.variableStates.clipboardHistoryManager.checkUpdate()
        // A keyboard extension must never crash just because iOS created many short-lived
        // controller instances; that shows up as "the keyboard sometimes does not appear".
        // Keep the counter for diagnostics only.
        if KeyboardViewController.loadedInstanceCount > 15 {
            debug("KeyboardViewController: many instances", KeyboardViewController.loadedInstanceCount)
        }

        SemiStaticStates.shared.setNeedsInputModeSwitchKey(self.needsInputModeSwitchKey)
        SemiStaticStates.shared.setHapticsAvailable()
        SemiStaticStates.shared.setHasFullAccess(self.hasFullAccess)

        Task { [weak self] in
            guard let self else { return }
            @KeyboardSetting(.useOSUserDict) var useOSUserDict
            var dict: [DicdataElement] = []
            if useOSUserDict {
                let lexicon = await self.requestSupplementaryLexicon()
                dict = lexicon.entries.map {entry in DicdataElement(word: entry.documentText, ruby: entry.userInput.toKatakana(), cid: CIDData.固有名詞.cid, mid: MIDData.一般.mid, value: -6)}
            }
            @KeyboardSetting(.enableContactImport) var enableContactImport
            if enableContactImport && self.hasFullAccess && CNContactStore.authorizationStatus(for: .contacts) == .authorized {
                let contactStore: CNContactStore = CNContactStore()
                let keys = [
                    CNContactFamilyNameKey,
                    CNContactPhoneticFamilyNameKey,
                    CNContactMiddleNameKey,
                    CNContactPhoneticMiddleNameKey,
                    CNContactGivenNameKey,
                    CNContactPhoneticGivenNameKey,
                    CNContactOrganizationNameKey,
                    CNContactPhoneticOrganizationNameKey,
                ] as [NSString]

                struct NamePair: Hashable {
                    var name: String
                    var phoneticName: String
                    var isValid: Bool {
                        !name.isEmpty && !phoneticName.isEmpty
                    }
                }

                var familyNames: Set<NamePair> = []
                var middleNames: Set<NamePair> = []
                var givenNames: Set<NamePair> = []
                var orgNames: Set<NamePair> = []
                var fullNames: Set<NamePair> = []

                try contactStore.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
                    familyNames.update(with: NamePair(name: contact.familyName, phoneticName: contact.phoneticFamilyName))
                    middleNames.update(with: NamePair(name: contact.middleName, phoneticName: contact.phoneticMiddleName))
                    givenNames.update(with: NamePair(name: contact.givenName, phoneticName: contact.phoneticGivenName))
                    orgNames.update(with: NamePair(name: contact.organizationName, phoneticName: contact.phoneticOrganizationName))
                    fullNames.update(with: NamePair(
                        name: contact.familyName + contact.middleName + contact.givenName,
                        phoneticName: contact.phoneticFamilyName + contact.phoneticMiddleName + contact.phoneticGivenName
                    ))
                }
                for item in familyNames where item.isValid {
                    dict.append(DicdataElement(word: item.name, ruby: item.phoneticName, cid: CIDData.人名姓.cid, mid: MIDData.人名姓.mid, value: -6))
                }
                for item in middleNames where item.isValid {
                    dict.append(DicdataElement(word: item.name, ruby: item.phoneticName, cid: CIDData.人名一般.cid, mid: MIDData.一般.mid, value: -6))
                }
                for item in givenNames where item.isValid {
                    dict.append(DicdataElement(word: item.name, ruby: item.phoneticName, cid: CIDData.人名名.cid, mid: MIDData.人名名.mid, value: -6))
                }
                for item in fullNames where item.isValid {
                    dict.append(DicdataElement(word: item.name, ruby: item.phoneticName, cid: CIDData.人名一般.cid, mid: MIDData.一般.mid, value: -10))
                }
                for item in orgNames where item.isValid {
                    dict.append(DicdataElement(word: item.name, ruby: item.phoneticName, cid: CIDData.固有名詞組織.cid, mid: MIDData.組織.mid, value: -7))
                }
            }
            KeyboardViewController.action.importDynamicUserDictionary(dict)
        }
    }

    func updateResultView(_ candidates: [any ResultViewItemData]) {
        KeyboardViewController.variableStates.resultModel.setResults(candidates)
    }

    func makeChangeKeyboardButtonView<Extension: ApplicationSpecificKeyboardViewExtension>(size: CGFloat) -> ChangeKeyboardButtonView<Extension> {
        let selector = #selector(self.handleInputModeList(from:with:))
        return ChangeKeyboardButtonView(selector: selector, size: size)
    }

    override func viewWillDisappear(_ animated: Bool) {
        debug("KeyboardViewController.viewWillDisappear: キーボードが閉じられます")
        KeyboardViewController.action.closeKeyboard()
        lastJudgmentDocumentID = nil
        KeyboardViewController.variableStates.boolStates[VariableStates.BoolStates.positiveFingerSettingsKey] = false
        KeyboardViewController.variableStates.closeKeyboard()
        KeyboardViewController.loadedInstanceCount -= 1
        super.viewWillDisappear(animated)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        if #available(iOS 26, *) {
            // 幅は即時反映しておき、向きは完了時のWindowSceneから決定する
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                guard let self else { return }
                let updatedSize = self.currentKeyboardViewSize()
                let orientation = self.currentKeyboardOrientation()
                self.applySizeUpdate(size: updatedSize, orientation: orientation, shouldUpdateHeight: true)
                debug(#function, "completed with size:", updatedSize, "orientation:", orientation)
            }
            return
        }
        // 旧OS向けの従来の判定・更新ロジック
        SemiStaticStates.shared.setScreenWidth(size.width)
        if #available(iOS 18, *), UIDevice.current.userInterfaceIdiom == .phone {
            KeyboardViewController.variableStates.setContainerWidth(
                size.width,
                orientation: UIScreen.main.bounds.width < UIScreen.main.bounds.height ? .vertical : .horizontal
            )
        } else {
            KeyboardViewController.variableStates.setContainerWidth(
                size.width,
                orientation: UIScreen.main.bounds.width < UIScreen.main.bounds.height ? .horizontal : .vertical
            )
        }
        self.updateScreenHeight()
    }

    var rootParentViewController: UIViewController {
        var viewController: UIViewController = self
        while let p = viewController.parent {
            viewController = p
        }
        return viewController
    }

    func prepareScreenHeight(for component: UpsideComponent?) {
        let variableStates = KeyboardViewController.variableStates
        let componentHeight = component.map {
            Design.upsideComponentHeight($0, context: variableStates.layoutContext)
        } ?? 0
        let bodyHeight: CGFloat
        if variableStates.resizingState == .resizing {
            bodyHeight = variableStates.maximumHeight
        } else {
            bodyHeight = variableStates.interfaceSize.height + variableStates.interfaceBottomOffset
        }
        let totalHeight = bodyHeight + componentHeight + Design.keyboardScreenBottomPadding
        KeyboardViewController.variableStates.maximumHeight = max(variableStates.maximumHeight, bodyHeight)
        debug(#function, "keyboardHeight prepared as", totalHeight)
        setKeyboardHeight(to: totalHeight)
    }

    func updateScreenHeight() {
        let component = KeyboardViewController.variableStates.upsideComponent
        prepareScreenHeight(for: component)
    }

    private func setKeyboardHeight(to height: CGFloat) {
        self.keyboardHeightConstraint?.isActive = true
        self.keyboardHeightConstraint?.constant = height
        if self.view.window != nil {
            UIView.performWithoutAnimation {
                self.view.layoutIfNeeded()
                self.view.superview?.layoutIfNeeded()
            }
        } else {
            self.view.setNeedsLayout()
            self.view.superview?.layoutIfNeeded()
        }
    }

    /*
     override func selectionWillChange(_ textInput: UITextInput?) {
     super.selectionWillChange(textInput)
     debug("selectionWillChange")
     }

     override func selectionDidChange(_ textInput: UITextInput?) {
     super.selectionDidChange(textInput)
     debug("selectionDidChange")
     }
     */
    /// 引数の`textInput`は常に`nil`
    override func textWillChange(_ textInput: (any UITextInput)?) {
        super.textWillChange(textInput)

        let left = self.textDocumentProxy.documentContextBeforeInput ?? ""
        let center = self.textDocumentProxy.selectedText ?? ""
        let right = self.textDocumentProxy.documentContextAfterInput ?? ""
        debug("KeyboardViewController.textWillChange", left, center, right)

        Self.action.notifySomethingWillChange(left: left, center: center, right: right)
    }

    /// 引数の`textInput`は常に`nil`
    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)

        let documentID = self.textDocumentProxy.documentIdentifier
        if lastJudgmentDocumentID != documentID {
            PositiveKeyboardTracker.shared.discardPendingText()
            lastJudgmentDocumentID = documentID
        }
        let left = self.textDocumentProxy.documentContextBeforeInput ?? ""
        let center = self.textDocumentProxy.selectedText ?? ""
        let right = self.textDocumentProxy.documentContextAfterInput ?? ""
        debug("KeyboardViewController.textDidChange", left, center, right)

        Self.action.notifySomethingDidChange(a_left: left, a_center: center, a_right: right, variableStates: KeyboardViewController.variableStates)
        Self.action.setTextDocumentProxy(.preference(.main))
        // このタイミングでクリップボードを確認する
        KeyboardViewController.variableStates.clipboardHistoryManager.checkUpdate()
        KeyboardViewController.variableStates.setUIReturnKeyType(type: self.textDocumentProxy.returnKeyType ?? .default)
        KeyboardViewController.variableStates.setTextContentType(self.textDocumentProxy.textContentType)
    }

    /// Reference: https://stackoverflow.com/questions/79077018/unable-to-open-main-app-from-action-extension-in-ios-18-previously-working-met
    @objc @discardableResult func openURL(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        while let r = responder {
            if let application = r as? UIApplication {
                if #available(iOS 18.0, *) {
                    application.open(url, options: [:], completionHandler: nil)
                    return true
                } else {
                    return application.perform(#selector(openURL(_:)), with: url) != nil
                }
            }
            responder = r.next
        }
        return false
    }

    func openApp(scheme: String) {
        // 日本語のURLは使えないので、パーセントエンコーディングを適用する
        guard let encoded = scheme.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: encoded) else {
            debug("無効なschemeです", scheme, scheme.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? scheme)
            return
        }
        self.openURL(url)
    }
}
